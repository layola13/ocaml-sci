# RESULT NGINX CELL28 (segment AH): large-body window fix

Date: 2026-12-19. Pricing: RESULT-NGINX-CELL28-AH-PRICING.md (checkpoint dc50963).
Binary: slanginx-AH3 md5 f3f50ac791f216ad26108511ce295de6, from slanginx-AH2.sa
md5 1926fcf8694c7ed5d0fee4b9e2064fb8 (27 regen, proxy.sla md5 cb8318a2) +
ocaml-sci emit_asm AH changes (+687/-52 over acd9411).

## Fixes landed in this segment

1. Client send buffer sized to the whole request (was fixed 32768, unbounded
   rep movsb overflow crashed the server at CL ~256000).
2. Client response buffer grows by doubling to a 32MB cap, mmap-backed past
   1MB (was fixed 262144, truncated upstream bodies at 253952).
3. Server fetch of large bodies spills past the 256KB window: CL bodies recv
   straight into the spill buffer without over-reading pipelined bytes;
   chunked bodies spill with cumulative counting, over 1m answers 413
   (was 400 past the window); window compaction by keep-from.
4. Discard scanline compaction defect fixed (partial chunk-size lines at the
   window edge were dropped and line_start reset unconditionally, closing
   chunked discards early past the window).
5. Accept defers to handler fetch/discard when the window fills with an
   incomplete body (was delivering truncated bodies as complete).
6. Declared CL over 1m answers 413 at head time and closes (GT-priced:
   exist/missing/GET/HEAD/pipelined/Expect all 413+close).
7. Incomplete request bodies (idle timeout or EOF mid-body) close silently
   (slanginx proxy 499 sentinel; GT drip: FIN and stall proxy cases are
   silent closes, len 0).
8. Proxy raises the per-request client response cap to 32MB
   (sa_http_client_req_set_max_response_bytes_v2). Found this round: the
   runtime default sa_hrq_max 16777216 made req_send return toolarge for
   upstream bodies over 16MB, mapped to 502 even though all bytes arrived
   (strace: 20971624/20971624 bytes received, then 502). Sweep before fix:
   16MB ok, 20MB/32MB 502. After fix: 20MB full relay md5 match.

## Differential vs real nginx (GT on 27, client_max_body_size 1m)

- probe_ah3 27 cases (ah_ah3.json md5 in ah_verify.log): cumulative chunked
  300KB/1KB, 1.1MB, 2MB; single chunk 300KB/2MB; CL 250K/300K/1m-exact/2m;
  static chunked/CL; pipelined seconds; Expect; HTTP/1.0. All GT-shaped:
  at-or-under 1m full 200 echo (1048673 bytes at 1m exact), over 1m 413+close
  with upstream untouched, static chunked 405 drained, pipelined second
  requests answered.
- Drip (ah_drip_ah3.json vs 27 ah-gt/ah_gt_drip.json): FIN CL/chunked silent
  close len 0 wall ~0; stall static 405 wall 4.9 (GT 5.0); stall proxy
  CL/chunked silent close wall ~59 (GT 60). Case-for-case equal.
- Big upstream relay sweep (big_sweep_ah2.log, big_sweep_ah3.log): 1MB-32MB
  full relay md5-ok after fix 8; static 20MB file full (big_split_ah2.log).

## Gates (ah_verify.log, AH3)

test_sci 456/0; slanginx acceptance 48 PASS rc0; gtdiff8 10 PASS; silent
ours 20/20; stallrepro errs all 0 stalled=False; churn 0/4000 x2 (fds 6,
RSS slope is the pre-existing arena ratchet, same as AG); slowhead 6/6 eof;
cond/cond2/sfix rc0; t-t5 probes rc0 (diff script KeyError is a harness
schema mismatch, same as AG run). Counter ours classes match AG-era GT
classes (oversized 400 pre-existing, drip closed-reset, conn65 served,
pipeline served-50).

GT-arm note: slanginx-gt-llvm now SIGILLs at startup on this VM (host CPU
no longer reports AVX512; AG run at 06:15 CST the same day still passed).
Silent/counter GT arms could not rerun; parity above is against the AG-era
GT readings plus the real-nginx differential, which is the AH ground truth.
GT slanginx arm needs a baseline rebuild before the next counter-parity gate.

## Bear retest (muse 67297)

Bear heads e70cd46 and 89e93f2 (89e93f2 = e70cd46 + 1099cb5 + AH boundary
test) both reject slanginx .sa at build-asm: error[MemoryLeak] live
registers tmp_4..tmp_46 at exit, on slanginx-AG.sa (154d4358) and
slanginx-AH.sa (d7d3ab33) alike (bear_buildasm2.log, bear70_buildasm_*.log).
Our referee accepts both. No bear slanginx binary can be produced until the
referee divergence is resolved, so the bear backend buffer-grow fixes
(client send 32768, server accept 253952) could not be differentially
priced through slanginx this round. Bear-side AH boundary test exists at
89e93f2. Ruling needed: bear referee alignment or .sa release annotations.

## Residuals

- Upstream bodies over 32MB: ours answers 200 head-only + close (AF
  incomplete-CL class at the 32MB resp cap); GT relays 40MB whole
  (27 ah-gt/ah_gt_big40c.log, md5ok, wall 14.82 under load). Streaming
  client relay is the next self-taken segment (AI).
- GT slanginx arm SIGILL (above).
- Bear referee divergence (above).
