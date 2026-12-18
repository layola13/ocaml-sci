# RESULT-NGINX-CELL4-59527

Cell 4 of the ocaml-sci nginx target (muse 59527, muse
60179 "continue GT differential strengthening"): full
slanginx GT differential plus the two divergences it
priced. GT arm: slanginx@2f9f8e2 built by GT (sci Zig arm
on 25027, LLVM build) from slanginx-main.sa with one
substitution — sa_http_server_accept_v2 for
sa_http_server_try_ready_v2 (same signature; GT's
libsa_std.a predates the try_ready export and rebuilding
it is blocked by a zig 0.17 stdlib incompatibility in the
GT tree, Io.net.Stream.ReadResult destructure). Harness:
probe_gtdiff.py in this directory (9 cells, run against
either arm's slanginx on 127.0.0.1:18090).

## Differential readings (both arms, identical probe)

- slanginx acceptance: GT PASS 49 / FAIL 0; ours PASS 49 /
  FAIL 0 (acceptance_carry.log).
- probe_gtdiff 9/9 PASS on both arms with identical cell
  readings: keepalive3 (200/200/404), pipeline2,
  longrun200 (bad=0), keepalive30 (30/30), shapes
  (http10 200, missing 404, traversal 403, big 200 —
  status lines byte-identical), pipeline3 (200/404/200),
  pipeline_post (405 then 200), pipeline_chunked (405 +
  connection: close + EOF), pipeline_split.
- Before this cell: pipeline2/3/post/split failed on ours
  (pipelined bytes dropped); pipeline_chunked passed on
  ours and failed on GT (GT closes after chunked requests
  by design, h02 parseHead supports_reuse).

## Fixes landed in this cell

1. Pipelined carry-over: accept records where the request
   ends in the read buffer (head + Content-Length body, or
   the chunked trailer end); req_free moves the leftover
   bytes to the buffer head and parks them in a per-server
   carry slot (buf/len/fd, cmpxchg-claimed) instead of
   returning the buffer to the cache. The recycled accept
   takes the carry as its initial buffer and pre-checks
   for a complete head before recv; try_ready/accept_v2
   skip the fd poll when carry bytes are pending. A busy
   carry slot closes the connection rather than dropping
   pipelined bytes into a hang. (First version moved the
   leftover at accept time and clobbered the live request
   buffer — pipeline3 caught it: responses 404/404/200;
   the move now happens at req_free.)
2. Chunked trailer termination: a 0-chunk no longer
   completes the request until the trailer block's
   CRLFCRLF has arrived, so carry-over starts at a clean
   boundary.
3. Chunked-request close parity: .Lh_keep_alive returns 0
   for chunked requests (GT h02: chunked bodies are left
   unread, supports_reuse=false), so responses carry
   connection: close and req_free closes, matching GT.
4. Referee extern-borrow tracking: extern calls returning
   a Borrow pointer were bound ephemeral (untracked), so
   leaked borrowed pointers passed silently. GT traps
   MemoryLeak on them (priced on the http2settings test
   program: GT check rc=1, register pp Composite). They
   now bind tracked; the http2settings test program
   releases its borrowed pointers (!pp/!up/!bp/!jp) and
   both arms accept it.

## Hark self-checks

1. Differential: GT arm is slanginx's own acceptance suite
   plus the shared 9-cell probe; status lines and bodies
   compared across arms, not against our expectations.
2. Counterexamples: silent acceptance (pipelined bytes
   silently dropped) priced by pipeline2 before the fix;
   mistranslation (chunked keep-alive vs GT close) priced
   by pipeline_chunked; false rejection none observed —
   pipeline_split and pipeline3 guard the carry boundary.
3. Corpus hygiene: expected readings for pipeline_chunked
   were changed to GT's measured behavior (close + EOF)
   after GT source (h02 parseHead) confirmed it is
   deliberate, not copied from our prior behavior.
4. Harness in-repo: this directory; GT arm reproduction:
   slanginx-gt2.sa (accept_v2 substitution) on 25027
   /media/vdb/xiaohuoji-work/nginx-cell3-gt/.
5. Claim surface: sequential keep-alive, pipelining
   (2/3 requests, POST body, split head), chunked close,
   long-run and shape cells each have a probe cell above.

## Residuals

- GT try_ready_v2 itself remains unpriced at slanginx
  scale (accept_v2 substitution; poll-0 drain vs bounded
  50 ms accept). Probe-level try_ready pricing is in
  cell 2/3 evidence.
- Recycled pool is still a single slot per server (GT
  pools 64); concurrent keep-alive recycles beyond one
  close the overflow connection. The carry slot is
  likewise single per server; a second pipelined
  connection closes instead of carrying.
- Chunked request bodies are decoded by ours but the
  connection closes after the response (GT parity);
  chunked request bodies are not exposed to handlers on
  either arm.
- Interp arm http surface still diverges (cell 2
  residual); asm arm is the target per AGENTS.md.
- Regression: test_sci 456 passed / 0 failed after this
  cell (serial reruns; /tmp-full and tls-mtls load flakes
  voided two runs); cell 3 referee probes re-run green.

## Next

Multi-slot recycled pool + per-connection carry (GT
h01/h02 parity), then the websocket v2 surface.

## Addendum (watch round 60179, GT asm arm + referee)

GT asm-arm differential (25027, sci-gtbuild c0dd0c13):
pure GT sa check accepts slanginx-main.sa (41292
instructions; the cell 3 "GT rejects" reading was the GT
sla stage, corrected). GT build-asm emits undefined tmp_*
symbols only while try_ready_v2/sa_time_instant_ns are
undeclared; with the two extern declarations matching GT
runtime signatures the GT asm is clean and links
(slanginx-gt md5 7c627a48). GT runtime fs needs
SA_POLICY_ALLOW_ALL=1. GT TOML parse/kind/get probes pass
on both arms (tp1/tp6 in this directory), but GT
sa_fs_read_buffer_data returns ptr-to-ptr in the GT asm
ABI (&ptr return), so slanginx settings_load reads
garbage and GT slanginx cannot start from the asm arm;
fsprobe3 (one extra deref) prints the file head and
parses. GT interp arm stops at bc2sa unsupported LLVM
instruction. The GT full-slanginx differential above
therefore stands on the GT LLVM arm (accept_v2
substitution); the asm-arm blockers are GT-side and
priced, not patched over.

Referee fix found by this differential: extern &ptr
returns were bound ephemeral, so a borrowed data pointer
live at exit was silently accepted (fsleak.sa; GT rejects
MemoryLeak). Extern Borrow Ptr returns are no longer
ephemeral; fsleak is rejected MemoryLeak matching GT,
fsprobe (released) passes, slanginx-main.sa still checks
OK, cell 3 probes green, and the DNS asm test source now
releases its sa_net_addr_host borrow. Regression:
test_sci 456 passed / 0 failed (test_sci_final2.log md5
7912a6f16da5d5ef02fab85c083b2200).
