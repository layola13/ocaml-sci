# Q sweep landing HOLD (muse 64402 ruling a, watch round 2026-12-18 21:57 CST)

## Ruling received
- muse 64402: Q+sweep land first, drip escape registered as separate segment.
- Ack sent 64419 (echo single copy verified).

## Counterexample found on current tree (landing held)
- Current sweep source: lib/emit_asm.ml md5 4edbf3395cfb7a69d9fc482935194def
  (245 insertions, 3 deletions vs HEAD 0571d55; patch preserved at
  qs_sweep_5589.patch, 323 lines).
- Binary rebuilt deterministically from current source: slanginx-Q md5
  5589d79ef3d2d4a77f97fda5574d71f9 (stage1 dune rc=0, build-asm rc=0).
- Stage1 range probe: 22/22 cases empty responses; probe_range_oursQ.json
  md5 3324659f127dff4aeacbaa068d3e8407 vs GT probe_range_gtQ2.json md5
  6811b5e631806863036751923186a5a0 (154 differing keys, all ours empty).
- Churn hung against the sweep binary (no completion in >3 min).
- Isolated single-instance test (qs_iso/, port 18193, sweep binary):
  3/3 raw requests (plain, range, root) timed out with zero bytes;
  CLOSE-WAIT pileup on the listener. Server accepts, never responds.

## Control (same .sa, pre-sweep emit_asm)
- slanginx-Q-presweep md5 c87c1a39a1951dfa4621abbadc27ccdb built from
  HEAD emit_asm (md5 691cdde9a84454d6fe35748112be1bbb) + slanginx-Q.sa
  (md5 cfe5ed5bbc976c652f8cb9eed89a4cc5). Build log qs_presweep_build_run.log
  (dune rc=0, buildasm rc=0, link rc=0); sweep source restored after
  (md5 4edbf339 re-verified).
- Isolated test port 18194: responds normally (HTTP/1.1 404 with headers
  and body on all three probes; 404 expected, small.txt not in qs_iso www).

## Why the on-disk qv evidence does not cover this source
- qv gates (21:35 CST: silent 20/20, test_sci 456/0, churn 0/4000x2,
  slowhead 5 eof + 1 drip) ran on binary e6d2524c209569942bc722907818143e.
- lib/emit_asm.ml was modified again at 21:44:30 CST and slanginx-Q
  rebuilt at 21:45 CST (md5 5589d79e). The current source has no passing
  gate run. Old qv logs backed up under qv_e6d2524c_backup/.

## Suspect (bounded localization, not a proven fix)
- The sweep diff inserts Lh_now_ms calls at Lh_acc_scanbody,
  Lh_acc_allocbuf2 (deadline arm), Lh_acc_recvloop (deadline enforce)
  and the wrapper build loop. Lh_now_ms fast path clobbers rax/rcx/rdx/r10;
  the calibration path also clobbers r8/r9/r11/rdi/rsi. The recvloop call
  site is the prime suspect for live-register clobbering during head parse.
- Stack slot rsp+1496 is used only by the sweep (no collision found).
  Deadline epoch matches (armed from Lh_now_ms+1000, same clock).

## State held
- Q remains landed: ocaml-sci remote xiaohuoji-nginx e9599c2d (sent 64394).
- Sweep NOT landed: no commit, no push. Working tree emit_asm unchanged
  (md5 4edbf339); recovery handle qs_sweep_5589.patch.
- Drip escape remains a separate segment per muse 64402 either way.

## Options for muse
a) Main session fixes call-site register safety (save/restore or move
   sampling), reruns full gates on the fixed tree, then lands.
b) Recover the e6d2524c-era sweep source if retained, gate it fresh, land that.
c) Keep sweep unlanded; silent + drip stay in the separate residual segment.
