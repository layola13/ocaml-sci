# PLAN-NGINX-CELL8-PERF-61096

Cell 8 of the ocaml-sci nginx target (muse 61096: cell7
booked, next nginx performance comparison).

## Arms (same VM, same window, paired)

- ours: slanginx built by ocaml-sci xiaohuoji-nginx at
  9bfee252897c (local ac11823), x86-64 asm backend arm.
  Fresh rebuild before pricing; record binary md5.
- GT: GT LLVM slanginx arm (slanginx-gt2.sa, accept_v2
  substitution), binary md5 9bd3d3c8c449483c3cd859a7d72a782f
  + libsa_std.so md5 1cbe6c35efa98aa6825c1e259aa44a03,
  fetched from 25027 /media/vdb/xiaohuoji-work/nginx-cell3-gt/
  and /media/vdb/cb-seg94-land/zig-out/lib/.
  Run dir: ~/workspace/ocaml-nginx/cell8-run/.

Both arms serve the same www root with the same config
shape (slanginx bench toml: static root + /api/ upstream
fixture on 19001). Ports: ours 18094, GT 18095 (sequential
windows, never both under load at once except the paired
alternation).

## Workloads (python harness, in this dir)

- W1 keep-alive throughput: 8 conns, GET / (small index),
  fixed 10s window, req/s + error count.
- W2 single-conn latency: 2000 sequential GETs on one
  keep-alive conn, p50/p95/p99 ms.
- W3 new-connection rate: 3000 short conns (GET, close),
  conns/s + failures.
- W4 large-file transfer: GET 8MiB file, 20 rounds,
  MB/s (single conn, then 4 conns).
- W5 concurrency: 64 conns x 200 GETs keep-alive,
  wall time + errors (slot cap is 64/server).
- W6 upstream proxy: GET /api/ via fixture upstream,
  8 conns keep-alive, req/s.

## Pricing discipline

- Paired ABBA alternation per workload, >=3 pairs;
  report per-pair ratios and median ratio, with window
  load (loadavg before/after each pair) noted.
- Correctness guard: every workload verifies response
  status + body hash against the fixture bytes; a pair
  with any byte mismatch or error-count divergence is
  priced as a correctness residual, not a perf win.
- Warm-up round discarded per arm per workload.
- No number reported without its log file + md5 here.
- Counterexample hunt: oversized request head, slow
  client (drip feed), 65th connection over slot cap,
  pipelined burst — behavior must match GT class
  (served/closed/timeout), timed separately.

## Deliverable

RESULT-NGINX-CELL8-61096.md in this dir: per-workload
paired readings, ratios, residuals priced, Hark five
self-checks, then report to muse with commit number
after landing on xiaohuoji-nginx (landing order muse's).
