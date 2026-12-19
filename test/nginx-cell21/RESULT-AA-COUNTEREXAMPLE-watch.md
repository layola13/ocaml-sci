# Segment AA counterexample (watch round 2026-12-19 08:57-09:07 CST)

Binary: slanginx-AA-watch md5 d3138324d53b96b324b4431234c38878,
built from slanginx-AA.sa md5 ac9350df3a2b78fda2fabaeec8d0f066
(27 nginx-cell15-gt, calls sa_http_server_resp_stream_set_length_v2)
with ocaml-sci emit_asm AA diff (+56/-1 on aa4c118, pre-setlen-rename).
GT: real nginx 1.24 on 27 (port 18096), aa_gt2_watch.json
(boundary-normalized body md5), fixture huge.bin md5
50c4f208b0b65a273f6c4fb143fd525a (20000000 bytes).

## Counterexample (landing held)

GET multipart segfaults (rc -11) with zero response at any
size: huge_multi, huge_multi3, small_multi (bytes=0-99,200-299),
edge_16mb all crash; over_16mb wedges (process alive, listener
refused). HEAD multipart OK (206, CL 19000226, GT-equal);
single-range OK (20000000 bytes, md5 GT-equal).
Evidence: aa_ours_iso_watch.json (per-case fresh server),
aav_strace.log.

## Root cause 1: slot field collision at +88

Resp slot (sa_http_sresps, stride 96): +80 header blob ptr,
+88 header blob len (resp_add_header_v2 appends via
append_blob(&slot+80, ..., &slot+88)). AA set_length writes
the declared body length into [slot+88], clobbering the
header length. Next add_header calls append_blob with
ptr=NULL, len=declared (411 / 19000226): rep movsb from
NULL. strace: SIGSEGV si_addr=NULL at IP 0x4087ff
(append_blob first copy), immediately after
open("www/huge.bin")=7. No free qword exists in the
96-byte slot (fields +0..+88 all used).

## Root cause 2: 1MB flush check misplaced

The AA stream_write 1MB flush check was inserted into
sa_http_client_req_add_header (client req slot, stride 64),
not v1 sa_http_server_resp_stream_write. It reads
[slot+88]/[slot+32] of a client slot and jumps to
.Lh_sw_fail, which is undefined in client-only programs:
test_sci 446 passed / 9 failed, all as/ld failed
(httpjoined, httpv2, httpwsv2, httpwsunix, httpsse,
httpsseturn, http retry, wss v2, wss bad101).
Evidence: aav_test_sci.log. Acceptance 49/0 still passes
(acceptance exercises the server face).

## Name mismatch risk (main session mid-edit)

At 09:03 CST emit_asm renamed the new extern/function to
sa_http_server_resp_stream_setlen_v2, while slanginx-AA.sa
(ac9350df) calls sa_http_server_resp_stream_set_length_v2
and the 27 GT stub setlen_stub.c defines set_length.
Linking AA.sa against setlen-only emit fails unless
slanginx + .sa are regenerated to match.

## Priced fix (watch recommendation)

- Declared length moves to a side table
  sa_hs_resp_declared[64] indexed by (resp_id-1)&63
  (segment Z close412 side-table precedent): set_length
  writes it; stream_new and resp_new claims clear it;
  flush_inner and end_inner read it for header-length
  choice and raw-vs-chunked choice (4 sites).
- The 1MB flush check moves to the tail of v1
  sa_http_server_resp_stream_write (after append_blob,
  declared!=0 and [slot+32]>=1048576 -> flush_inner),
  and sa_http_client_req_add_header is restored to its
  pre-AA form.
- Re-verify: probe_aa2 differential vs aa_gt2_watch.json
  (7 cases, boundary-normalized), probe_range, cond,
  cond2, acceptance 49/0, test_sci 456/0, churn,
  slowhead, silent, counter, gtdiff; then commit/push
  and landing report.

State: AA not landed. slanginx 4043571 committed locally,
emit_asm AA diff uncommitted; main session actively
editing emit_asm at 09:03 CST, watch read-only to avoid
dual-writing, will re-verify the fix binary.
