# Segment V — multi-range multipart/byteranges

Date: 2026-12-19. Ground truth: real nginx 1.24 on 25027
(/media/vdb/xiaohuoji-work/nginx-cell15-gt, port 18096).
Ours binary slanginx-V md5 b53b5ee3fc0ed893947da4ef126835b0,
built from slanginx (branch xiaohuoji-q-range) via .sa
5a6cd06f96cd1601aceb5d5111e3ee44 flattened on 25027 and
ocaml-sci emit_asm at c7b787d (unchanged runtime).

## Scope (self-defined per muse 65288)

Multi-range `Range` parity with real nginx, plus the two
range-adjacent rules the differential exposed: nginx
default_type for unknown extensions, and the nginx
If-Modified-Since equality rule.

## nginx range rules (probed, v*_gt.json)

- Unit is case-insensitive "bytes" with '=' glued to it;
  any other unit declines to a plain 200.
- Spaces (0x20 only) are skipped before each element,
  between the start and '-', and between '-' and the end
  digits — but not after a suffix '-'.
- A syntactically invalid element (non-digit junk,
  missing '-', empty element, trailing comma, i64
  overflow by value) makes the whole header a 416.
  `bytes=` with no elements declines to 200.
- Semantically empty elements (reversed, zero suffix,
  start at/past EOF) are dropped; 416 when none survive.
- One survivor answers a single 206 (even when it covers
  the whole file). Two or more answer
  multipart/byteranges, unless their lengths sum past
  the file length, which nginx declines to a plain 200.
- A zero-length file answers 200 for any surviving
  range; invalid syntax still answers 416.
- Multipart body: leading CRLF, `--` + 20-digit
  zero-padded counter boundary per part, part headers
  Content-Type then Content-Range, closing `--B--`.
  Content-Length is the exact framed total; HEAD
  carries the same length with no body.
- If-Range gates every non-decline outcome (mismatch
  answers plain 200, including would-be 416s).
- If-Modified-Since answers 304 only when it exactly
  equals the mtime; If-Unmodified-Since keeps the RFC
  comparison. If-None-Match still wins over Range.

## Implementation (slanginx src/main.sla, src/webpath.sla)

- `range_scan` parses the header in two passes: a
  classify pass (decline / single / multipart / 416,
  multipart total length) and, for multipart, an emit
  pass that writes each part through the stream face
  (seek + read_exact in 4096-byte chunks).
- Multipart bodies up to 16MB are framed with the exact
  Content-Length nginx sends; past that the stream
  flushes per chunk (chunked framing). Registered wire
  difference for very large multipart bodies: nginx
  still frames by length; the body bytes are identical
  (probe_huge hash-equal both arms).
- The multipart Content-Type lives in a dedicated
  Outcome buffer: the server face renders header values
  from the caller's pointer at send time, and the emit
  pass reuses the part-header scratch before the head
  goes out (first build rendered a corrupted CT from
  the reused scratch; caught by the smoke probe).
- Unknown extensions answer text/plain (nginx
  default_type); the acceptance blob.bin expectation
  was updated to match. Extension-table residuals
  remain (e.g. .md: ours text/markdown, nginx
  mime.types has no md entry and answers text/plain).
- If-Modified-Since comparison changed to exact
  equality with the mtime (was `mtime <= ims`, the
  RFC/sci-GT rule from segment S).

## Differential (ours vs real nginx)

- probe_v/v2/v3/v4/v5: 145 cases compared, status
  codes all equal. Remaining 44 diffs are the
  registered error-body gap (416/404/405/301 short
  text vs nginx HTML error pages, content-length
  follows the body) plus one pre-existing segment-S
  residual: our 304 carries the runtime's default
  `content-type: text/plain`, GT sends none.
- probe_v6 counterexamples: 18/18 OK — full-body
  md5 hashes equal (boundary-normalized) for two-range,
  overlapping, suffix-mixed, query-string, index,
  keep-alive-after-multipart; semicolon and obs-fold
  forms 416/400 on both arms; 1000-range head 400 on
  both arms; If-Match/If-Unmodified-Since failures
  412 with Range present on both arms.
- probe_huge: 18MB multipart body hash-equal both arms
  (ours chunked, GT content-length framed — registered
  framing residual above); 9MB single range hash-equal.

## Gates (slanginx-V b53b5ee3)

- acceptance 49/0 (after the blob.bin expectation
  update above; first run 48/49 on that expectation)
- test_sci 456/0, gtdiff 10 PASS
- churn 0/4000 x2 (fds flat 6, RSS slope ~0.28KB/req,
  the pre-existing heap behavior from segment U)
- slowhead 6/6 eof, silent 20/20 both arms,
  stallrepro pass, counter GT-class parity
  (oversized_head ours 400 vs GT closed-reset, the
  registered pre-T class gap)

## Remaining gaps vs nginx

- Error-page body text (nginx HTML vs short text).
- 304 carries runtime default content-type.
- Multipart framing past 16MB total: chunked vs
  content-length.
- Extension mime table residuals (e.g. .md).
- Multi-range is closed; RFC850/asctime date forms
  remain from the earlier residual list.

Evidence in test/nginx-cell16/: probe_v*.py,
v*_gt.json, v*_ours.json, v6_*.json, probe_huge.py,
diff_v.py, v_verify.log, vv_*.log, slanginx-V.sa.
GT rule probes on 25027: /media/vdb/xiaohuoji-work/nginx-cell16/.
