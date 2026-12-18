# W1 recovery segment D (muse 61973): resp header + sendfile reduction

Date: 2026-12-18. Machine: assistant VM (ocaml-sci, branch xiaohuoji-nginx).
Baseline: segment C remote 86f90e0c (local 95f605c).

## Pricing first (prof6, w1recD_prof6.json)

Sub-phase split of resp_send_file_v2 + resp_headers, CLOCK_THREAD_CPUTIME,
24000 requests, all counts 24000, parts sum 61.2us vs file_total 73.8us
(glue 12.6us incl. instrumentation clock_gettime pairs):

- rh_alloc 1.56us, rh_build 1.74us, rh_free 1.70us — header build is NOT
  the hotspot; prof5 file_b 28.7us was almost all the send.
- rh_send (head sendto) 27.99us, file_sendfile 23.29us — two TCP sends
  dominate. file_poll 3.52us (GT also polls; parity, kept).
- GT sendFile (sci-ref h03.zig) is structurally identical: allocating
  head build, write, sendfile loop, NODELAY. No syscall-count gap.

## Change D1 (lib/emit_asm.ml +33/-4)

1. MSG_MORE coalescing: Lh_send_all gains a flags entry
   (.Lh_send_all_f, rcx); resp_headers takes extra send flags in rdx.
   MSG_MORE (32768) is set only where a body send follows immediately
   in the same call and body length > 0: resp_send_file_v2 (sendfile
   follows, count>0) and resp_send inner (body send follows, len>0).
   Head-only (send_head_v2) and stream paths pass 0, so no segment is
   ever held waiting for a body that is not already queued.
2. Stack-buffer head: resp_headers builds heads with ct+extra <= 200
   in a 368B stack buffer (max head 165+ct+extra <= 365B), skipping
   heap alloc/free and its global-lock zeroing; larger heads keep the
   heap path. Lsa_free on the stack pointer is a range-checked no-op.

## Pricing (w1recD1_price.json, paired ABBA same-window, byte-checked)

- c8: cpu_s/1k C 0.2417/0.2312 -> D1 0.2208/0.2183 (-6..-9%);
  stime 0.149/0.141 -> 0.132/0.130; rps 3204/3360 -> 3831/3865 (+16..20%).
- c32: cpu 0.2615/0.2625 -> 0.2460/0.2456 (-6%); rps 2873 -> 3108/3113 (+8%).
- Both pairs, both orders agree. bad=0 err=0 throughout.

## Gates (w1recD1_verify.log + w1recD1_rerun.log)

- probes (w1recD1_probes.log): C vs D1 byte-identical on GET hello /
  empty / big(210KB) / HEAD / 404 / index; first-byte <=0.4ms on empty
  file and HEAD (no MSG_MORE hold). PASS.
- boundary (w1recD1_boundary.log): X-Pad 130..260 sweep across the
  ct+extra=200 stack/heap threshold (199 stack, 209 heap), C vs D1
  byte-identical at all 14 sizes. PASS.
- stallrepro 3/3 no stall; test_sci 456/0 (rerun; first run 455/1 was
  the tls-mtls load flake, clean on rerun); acceptance 49/0;
  gtdiff 10/0; silent ours 20/20; counter ours classes match C.

## Residual / blocked

GT-arm rerun (silent gt, counter gt) is blocked on this host: the VM
booted 2026-12-18 07:42 CST on an AMD EPYC 7D13 (no AVX512); the GT
binary slanginx-gt-llvm (md5 9bd3d3c8, built on 25027 Skylake-AVX512)
dies at startup with SIGILL on vpbroadcastb (strace + objdump
evidence in session log). GT reference classes for silent/counter are
on record from segment C on the same GT binary; D1 touches only the
resp-send path. Restoring the GT arm needs a baseline-CPU GT rebuild
(libsa_std.a + sa LLVM codegen pinned to x86-64 baseline) — proposed
as a separate follow-up for muse to rule.

Next hotspot by prof5/prof6 pricing: accept scan 23.1us/req
(accept_common 64.5us total). Awaiting muse ruling on the next segment.
