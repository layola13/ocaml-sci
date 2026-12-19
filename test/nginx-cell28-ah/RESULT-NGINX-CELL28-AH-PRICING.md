# Segment AH pricing — large body window (2026-12-19 14:24 round)

Self-taken after AG (landing report sent 67133). GT: real nginx on 27
(18196, prefix /tmp/xhj_ag2_gt, default client_max_body_size 1m),
upstream2 echo on 18199. Ours: slanginx-AG (md5 6993fc35) local
18086, upstream 18097. Probe: probe_ah.py (md5 12d19d3a on 27),
evidence ah_gt.json / ah_gt2.json / ah_gt_static2.json (27
/media/vdb/xiaohuoji-work/ah-gt/), ah_ours.json (partial, server
died mid-run) / ah_isolate.json / ah_ours2.json (local).

## Priced table (proxy POST /p3/echo unless noted)

| case | GT nginx | ours AG |
|---|---|---|
| chunked 300KB/1KB | 200 full echo 307296 | 400 |
| chunked 1.1MB/1KB | 413, upstream untouched | 400 |
| chunked 2MB/64KB | 413 | 400 |
| single chunk 300KB | 200 | 400 |
| single chunk 2MB | 413 | 413 ok |
| CL 300KB | 200 full | 200 head-only truncated / crash in sequence |
| CL 2MB | 413 | 200 partial echo 98304 |
| CL 1m exact | 200 body 1048673 | 200 body 253959 truncated, conn hung |
| chunked 1m exact | 200 | 400 |
| chunked 1m+1 | 413 | 400 |
| static POST chunked 300KB/2MB | 405 (body drained) | 405 but early close (sent_ok false) |
| static POST CL 300KB | 405 | 405 ok |
| static POST CL 2MB | 413 | 405 |
| pipelined static cum300k + GET | 405 + 200 | 405 only, second unanswered |
| pipelined proxy cum300k + GET | 200 + 200 | 400 only |
| CL sweep 200KB/250KB | (200 class) | 200KB ok; 250KB server crash |

## Root causes (emit_asm runtime, all 256KB-window class)

1. Server req buffer 262144 (alloc at accept, head recv stops
   253952); fetch fill (.Lh_fb_fill) appends to tail, fails at
   262144, no compaction of consumed framing. Chunked dechunk is
   in-place toward headend but the read side never reclaims space,
   so cumulative raw chunked past ~256KB fails as framing 400.
   No cumulative dechunked-size counter (only per-chunk declared
   size vs 1m), so 1m+1 cumulative would not 413 even if it fit.
2. CL fetch: loop needs buflen-headend >= CL inside the 256KB
   window; CL past the window fails or, when the head read already
   buffered enough, forwards a body the client send then mangles.
3. Client req send (.Lh_req_send_once): send buffer alloc 32768,
   head+headers+body rep-movsb copied with no bounds check.
   Bodies past ~32KB overflow the alloc (arena corruption);
   ~250KB proxied CL body crashes the server (sweep: 204800 ok,
   256000 empty response then connection refused).
4. Client resp read: alloc 262144, recv loop stops at 253952 —
   upstream response bodies past ~248KB truncated (cl1m echo
   relayed 253959 of 1048673, connection hung with declared CL
   unfulfilled).
5. No head-time declared-CL 413: static CL 2MB answers 405
   (nginx 413s at head time on every handler).
6. Discard path shares the window: pipelined request after a
   >256KB discarded body is unanswered (carry broken by window
   overflow).

## Fix plan (segment AH implementation)

- Client send: size the send alloc to head+headers+body (or send
  head and body separately); no unbounded copy into 32KB.
- Client resp: grow the resp buffer (double, cap 32MB) while the
  response is incomplete; past cap keep AF incomplete-class
  semantics.
- Server fetch: per-slot body spill buffer (1m + slack). CL:
  copy buffered part, recv the remainder directly into spill
  (recv capped at remaining, pipelined bytes never over-read).
  Chunked: dechunk into spill with cumulative counter, >1m ->
  413; req window compacts (shift unconsumed to headend) so
  framing overhead never exhausts the window. Carry offsets
  recomputed from window consumption only.
- Discard: sliding-window drain with framing validation, no size
  413 (GT static prices 405 for 2MB chunked), pipelining intact.
- Head-time: declared CL > 1m -> 413 before handler dispatch
  (no 100 emitted), matching GT on static and proxy alike.
- Counterexamples to price after fix: 1-byte chunks to 1m,
  chunked exactly 1m in 1KB chunks, CL 1m pipelined + GET,
  upstream 20MB response relay, slow-drip large chunked body
  (deadline class), Expect 100 with 2MB CL (413 no 100) and with
  300KB chunked (100 then 200), HEAD with CL 2MB.
