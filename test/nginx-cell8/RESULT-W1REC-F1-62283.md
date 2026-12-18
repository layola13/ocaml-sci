# RESULT W1 recovery F1 (muse 62283): sendto/sendfile deadline-resume

Base: bb1e4fb (E head c24aa8e + F pricing evidence).
Binary: slanginx-ours-w1F1 md5 f27fa31b80d06700789087be710044a3
(E4 md5 0f0cfaab777b71e0cacd8f34c8e66d52).

## Change (lib/emit_asm.ml only)

- .Lh_now_ms: clock_gettime MONOTONIC ms helper.
- .Lh_send_all_dl: sendto loop with single absolute deadline;
  EAGAIN/EINTR -> poll(remaining) -> resume; EPIPE at sent==0
  classified by poll(0): ERR/POLLOUT -> io(2), HUP alone ->
  peerclosed(4); poll HUP at sent>0 -> io; revents other ->
  would(1) legacy parity; timeout==0 -> would(1); deadline
  expiry -> timeout(3); sendto 0 -> io (legacy parity).
- .Lh_resp_headers_dl: deadline entry sharing the header build;
  dl send maps io->6, peerclosed->2, passes 0/1/3; [slot+16]=1
  only on full send (legacy mode unchanged via .Lh_resp_headers).
- resp_send_file_v2: upfront poll removed; one deadline =
  now + clamped timeout; closed checks first (legacy _go
  parity); headers via resp_headers_dl (1->rc1, 2->rc2,
  3->rc3, else io6); sendfile EAGAIN -> poll-resume on same
  deadline (spin-capped), expiry -> rc3 (timeout>0) / rc1
  (timeout==0) with sent recorded + mark_sent; sent==count
  wins over expiry.

## Gates (w1recF1_verify.log)

- stallrepro 3/3 stalled=False errs all 0
- test_sci 456 passed / 0 failed
- acceptance 49 pass / 0 fail
- gtdiff 10 pass / 0 fail
- silent ours 20/20 = GT 20/20
- counter ours = GT on all 4 classes

## Counterexamples (w1recF1_probes.log, w1recF1_gtpause.log)

- Byte-identity F1 vs E4: hello/empty/big/HEAD/404/index
  6/6 same, first-byte <0.4ms.
- Peer FIN mid-big-file then next GET served 200.
- Keepalive: big.txt then hello.txt same conn byte-exact.
- Slow reader (RCVBUF 4096, pause 6s at 200KB, 35s window):
  E4 1064852B, F1 1064852B, GT 1064960B (diff = head len);
  no arm closes at the 5s arg timeout — accepted sockets
  block in sendfile, so the EAGAIN-resume path is latent at
  HTTP level; F1 preserves the GT class exactly and the
  resume/deadline semantics bite on nonblocking/SNDTIMEO
  paths and partial-header EAGAIN (legacy: would->io6).

## Price (w1recF1_price.json, same-window ABBA, bad=0 all)

- c8 cpu_s/1k: F1 0.1946/0.1979 vs E4 0.2042/0.2004
  (pair0 -4.7%, pair1 -1.2%; rps 4481/4383 vs 4243/4420)
- c32 cpu_s/1k: F1 0.2338/0.2398 vs E4 0.2309/0.2381
  (neutral within pair variance; E4 err=2/1 with ok
  45000/46500 of 48000, F1 err=0 48000/48000 both pairs)
- ctxt/1k ~2700 c8 both arms; removed upfront poll offset
  by clock_gettime + deadline math.

Verdict: semantics-preserving, c8 marginal win, c32 neutral,
robustness gain on EAGAIN paths. Next: F2 pread+writev
(prof8: sendfile syscall 27.1us/req of 59.7 file_total).
