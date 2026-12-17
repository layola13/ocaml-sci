# PLAN-NGINX-CELL6-WSV2 (muse 60337: websocket v2 unit)

Scope survey (2026-12-17 20:16 round):

- slanginx src has no websocket usage (config/main match only
  the slanginx binary), so this unit prices the runtime
  websocket v2 surface differentially, cell2-style, not at
  slanginx scale.
- GT declaration surface (25027 sci-clxxi sa_std):
  server: sa_http_server_websocket_upgrade_v2 / poll_v2 /
  read_v2 / write_v2 / close_v2 / free_v2
  (sa_std/http/server/http_server.sai:95-100);
  client: connect_v2 / connect_unix_v2 / req_connect_v2 /
  req_connect_unix_v2 / poll_v2 / read_v2 / write_v2 /
  close_v2 / free_v2 (sa_std/http/client/http_client.sai:90-99).
  Signatures match our test_sci decls.
- Existing coverage: test_sci httpwsv2 / httpwsunix /
  httpsrvws price null-arg and closed-port statuses only;
  live client-v2 peer test exists (test_sci ~14140). Gap:
  server-side live upgrade path (real 101 + frames through
  upgrade_v2/read_v2/write_v2/poll_v2/close_v2) has no
  differential pricing yet.

Probe (this directory):

- wsv2.sa: fixed-sequence server on 127.0.0.1:18094.
  req1 plain GET: upgrade_v2 on a non-ws request (status
  reported as X-Up x-run header on a 200 response).
  req2 ws: upgrade_v2, poll_v2(1,5000), read/write echo
  text, write invalid opcode 3, read ping (opcode priced),
  read+echo 300-byte binary (16-bit length path), read
  close, close_v2(1000), write-after-close, read-after-close,
  free_v2. req3 plain GET reports every status as X-Sn
  x-run headers (status+1, cell2 wire convention).
- probe_wsv2.py: raw-socket WS client. Verifies 101 +
  Sec-WebSocket-Accept for the RFC sample key, sends masked
  text/ping/binary/close frames, checks echo bytes, pong,
  close echo code, then reads the status headers.

Differential plan:

1. Build wsv2.sa with ours (dune -j1), run probe, record.
2. Build same .sa with GT arm on 25027 (libsa_asm/libsa_std
   link as in cell2), run same probe, record.
3. Diff: 101 head bytes, echo frame bytes, pong/close
   behavior, every X-Sn status. Fix divergences in
   emit_asm .Lws_* runtime; re-run both arms.
4. Counterexample hunt: unmasked client frame (must close
   1002 per RFC), fragmented message, RSV bits set,
   oversized frame vs max_len, upgrade missing key,
   Sec-WebSocket-Version mismatch, read with max_len 0,
   poll timeout 0 with no data, close code 1005/1006 on
   wire, text frame with invalid UTF-8.
5. Regression: test_sci full run; cell2/cell4 probes
   re-run green. Evidence in this directory; RESULT file
   with Hark five self-checks before reporting landing.

Blocker this round: own-VM MemAvailable ~84MB; builds wait
for memory recovery or run the GT arm on 25027 first
(12.7G available). Probe files checkpoint-committed.
