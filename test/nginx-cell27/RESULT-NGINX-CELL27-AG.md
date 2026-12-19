# Segment AG — proxy response head fidelity + chunked request-body validation

Assignment: muse 66866 (AF booked; next segment with differential, push,
report numbers). Watch round 2026-12-19 13:24 CST claimed the round
(marker agchunk-xhj1324) after a counterexample on the AG candidate.

## Counterexample that held the first AG candidate

`ag2/COUNTEREXAMPLE-chunkbad.md`: a chunked request with an invalid
chunk-size line (`zz`) produced no response until the ~60s body
deadline. Root cause: the accept-side chunked completeness walk treated
an invalid hex char as need-more-data. Same hang for `;` chunk
extensions, trailing spaces and LF-only framing; chunk-data CRLF was
never verified; an empty size line was read as a 0-chunk.

Fix: chunked bodies now defer at accept to the handler fetch/discard
paths, which validate framing (at least one size digit, spaces/tabs
skipped, `;` extensions accepted, size over 1m -> 413, data terminator
verified CRLF or bare LF, trailers end on an empty line, LF-aware
scanline). Framing failure -> 400 with Connection: close; over-limit
-> 413; a Content-Length past 1m answers 413 without a preceding 100.
get_body returns 2 (framing) / 3 (over limit); the proxy maps them to
400 / 413 error pages with no upstream retry.

## AG scope landed

- Proxy response heads keep upstream header order (pxord mark via
  stream_setlen bit63; bit62 declares a Content-Length even when 0).
  Classified slots (ETag / Last-Modified / Accept-Ranges /
  Content-Range) emit canonically in bag order for marked responses;
  unmarked (static) responses keep the segment-X slot order.
- Location: proxy_redirect-rewritten values emit before Connection
  (name-case mark `Location`), unrewritten after (`LOCATION`, emitted
  canonically as `Location: `). Static 301 Location stays before
  Connection.
- 205 is a normal body status; only the no-CL / no-TE / zero-body
  case answers Content-Length: 0 with Content-Type dropped.
- Full reason table 101-511 (103 Early Hints added); Content-Type
  cleared when the upstream sends none.
- Client request order to upstream: request line, Host, Connection:
  close, Content-Length (when present), then forwarded headers in
  client order.

## Differential evidence (real nginx 1.24.0 on 25027 as GT)

- ag (19 cases, fixture arm): 0 diffs — ag2/run1324/ag_ours6.json
- ag2 (21 cases): 0 diffs — ag2/run1324/ag2_ours5.json
- ag3 (10 cases): 0 diffs — ag2/run1324/ag3_ours.json
- ag4 (7 cases, fresh GT reprice): 0 diffs — ag2/run1324/ag4_gt2.json
- ag6b (11 cases): 0 diffs — ag2/run1324/ag6_ours.json
- chunk edges (17 cases: extensions, empty/`;`-first size, huge size
  413, leading zeros, trailing space, bad data CRLF, LF-only, garbage
  trailer, Expect+bad, static bad/Expect, pipelined bad chunk, CL 413
  without 100): 0 diffs — ag2/run1324/chunk_ours6.json vs chunk_gt.json
- pipeline_chunked (chunked POST + trailer + pipelined GET): ours
  byte-matches real nginx (405 keep-alive, then 200). The cell4
  probe_gtdiff expectation (close + EOF) is stale against real
  nginx; the cell8 gtdiff8 gate carries the updated expectation.

Binary: slanginx-AG6 md5 d50ff339bf2e03d3e34bd54c0ba87535,
slanginx-AG.sa md5 154d4358880ad44335f857d47963453d.

## Gates

- XV rerun (ag_verify.log, XV DONE 06:15:38 UTC on slanginx-AG
  6993fc35, same .sa 154d4358 as AG6): test_sci 456 passed / 0
  failed, acceptance FAIL count = 0, gtdiff8 ALLPASS (10 cells),
  silent 20/20 both arms, stallrepro clean, churn 0/4000 x2,
  slowhead 6/6 eof, cond/cond2/sfix rc=0, probe t-t5 status-diffs 0.
- counter: ours oversized_head 400 vs GT closed-reset, identical
  class on the AF binary (cell26 afv_counter logs) — pre-existing,
  not an AG regression. Other counter classes GT-equal.
- range: ag_verify.sh omitted the probe tag argument (harness
  error, also present in AF afv_range.log). Rerun correctly this
  round: agv_range.json (md5 1b1aaf24) on slanginx-AG is
  byte-identical to the AF binary's range output (0 diffs), so AG
  introduces no range change. Diffs vs the Q-era GT json are the
  landed T/U/V/W/X changes (HTML error bodies, multipart, reason
  phrases, invalid-range 416).
- Earlier gate logs: ag2/run1324/g_*.log.

## Residuals

- Chunked / Content-Length request bodies over the 256KB buffer
  window keep the pre-existing residual (declared-size cap prices
  413; cumulative chunked over the window is not yet 413-priced).
- Fetch timeout / EOF maps to 400; GT answers 408 for a drip timeout
  (known divergence, unchanged from earlier segments).
- GT-arm (sci) bad-upstream relay stubs and GT-arm whitelist
  forwarding remain GT-arm-only residuals from AF.
