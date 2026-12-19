# Segment AC: assets fixture alignment + alias parity (muse 66351, ruling 66355)

Binary: slanginx-AC md5 f96a8a250baade5136dc6139c061a6ff,
.sa md5 99fb7edf1ed6c9680b7664b4df947d28 (regen on 27,
SA_PLUGIN_DEV=1 sa sla build, whole src/ synced).
Slanginx: 377be22. GT: real nginx 1.24.0 on 27 (port
18096, nginx-cell15-gt fixture).

## Fixture alignment

The three t3 diffs (get/head/post_assets_root: GT 404
vs ours 301) were a stale GT baseline recorded before
www-assets/index.html existed on 27 (added 2026-12-19
02:42 CST). With the fixture aligned (www-assets md5s
equal both arms: a.txt 7beb14fc, index.html 38964699),
real nginx answers /assets with 301, matching ours.
Fresh GT t3 baseline: t3_gt2.json.

## Alias parity differential

probe_ac/ac2/ac3/ac4 vs real nginx: 69 cases, 0 diffs
(status, Content-Length, Content-Type, Location path,
body length and md5; pipelined case compared on status
pair and length). Surface: exact/slash/file/index/
missing, methods GET/HEAD/POST/PUT/BREW/DELETE,
prefix siblings, query, double slash, dot segments,
encoded dot/slash, uppercase, absolute-form, Range,
If-Match/If-None-Match/IMS/If-Range, pipelined.

## Counterexamples found and fixed (slanginx 377be22)

- Trailing dot segment: /assets/. (and /sub/., /noidx/.,
  encoded %2e, with query, POST/HEAD) answered 301
  ours vs GT slash-form semantics (200 index / 403
  no-index / 405 POST). /hello.txt/. served the file
  ours vs GT 404. Fix in webpath.sla: a decoded path
  ending in "/." or "/.." sets ended_with_slash (RFC
  3986 dot-segment removal yields the slash form).
- Dot-segment escape above the root (/.., /../hello.txt,
  encoded and mixed forms): ours 403 vs GT 400. Fix in
  main.sla: webpath_resolve rc 1 answers 400.
  acceptance.sh traversal cases now accept 400 as
  blocked (nginx parity).

Pre-fix readings: ac3_ours_prefix.json,
ac4_ours_prefix.json.

## Gates

t/t2/t3/t4/t5 0 diffs (t3 vs fresh t3_gt2 baseline;
41/52/41/27/43 cases), range2 rc0 (206/416/200),
cond/cond2/sfix regression-equal (cond Date header
only), churn 0/4000 x2, slowhead rc0, acceptance FAIL
count 0 (traversal now blocked 400), test_sci 456/0,
gtdiff 10 PASS, silent 20/20 both arms, stallrepro
rc0 errs 0, counter GT-equal classes.

Residuals: none on the alias/normalization surface.
