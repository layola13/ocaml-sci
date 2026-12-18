# RESULT-NGINX-CELL9-PREP (segment N, muse 63383)

Muse 63383 ruled ii on segment M: close the line, L2 (95fcaa4)
is the landing head; M1/M2 checkpoints preserved on local branch
m-checkpoint-5c35bde, working branch xiaohuoji-nginx reset to
95fcaa4. Next segment self-picks an nginx completeness gap.

## Self-picked gap

Directory requested without a trailing slash: nginx issues a
301 redirect to the slash form. slanginx README registers this
as an open gap ("served its index directly; nginx's 301
redirect is not issued").

## Base probe (both arms, L2 head)

Harness: probe_dir301.py, fixture/ (www/sub/index.html,
www/sub/deep/index.html, www/empty/ with no index,
www-assets/index.html). Ours: slanginx-N-base rebuilt from
cell1 slanginx-main.sa (md5 2c725076) with the L2-head
compiler (binary md5 f86dcb79). GT: slanginx-gt-baseline9.
Evidence: probe_dir301_ours.json, probe_dir301_gt.json —
15 cases, byte-identical readings on both arms (no runtime
divergence; sa_std_fs_len returns st_size for directories on
both arms, so the app-layer index fallback never triggers).

Current behavior (both arms):

- GET /sub -> 200, content-length 28 (directory st_size),
  body 0 bytes: a truncated response (sendfile on a directory
  fd emits nothing). Worse than the README wording: the index
  is not served.
- HEAD /sub -> 200, content-length 28.
- GET /sub?x=1&y=2 -> same truncated 200.
- GET /sub/deep -> 200, content-length 20, body 0.
- GET /empty -> 200, content-length 0, body 0 (silent empty
  200; nginx: 301 then 403).
- GET /empty/ -> 404 (nginx: 403; separate residual).
- GET /assets -> 200 ASSETS-INDEX served directly (nginx:
  301 to /assets/).
- Controls all correct: /, /hello.txt, /sub/, /assets/,
  /assets/a.txt, missing paths 404, POST /sub 405
  (reason phrase reads "405 OK" on both arms; pre-existing
  quirk, noted only).

## Fix design (app layer only)

Runtime fs_len keeps GT semantics (stat size, directories
included) — changing it would diverge from GT. In slanginx
src/main.sla static path, before serving: when the normalized
path does not end with a slash and is non-empty, probe
directory-ness with existing faces: cand + "/" + index exists,
or cand + "/." exists (stat succeeds only for directories;
ENOTDIR for regular files, ENOENT for missing). On a hit,
answer 301 with Location "/" + normalized path + "/" plus
"?" + query when present; GET sends a short text body, HEAD
uses resp_send_head_v2 with the same length. The /assets
alias root (normalized "assets") takes the same redirect.
Root "/" (empty normalized path) never redirects.

Regeneration route: patch slanginx src/main.sla, regenerate
slanginx-main.sa with the GT sla frontend on 25027, build the
GT arm there for the differential, then build ours from the
regenerated .sa and run the full gate set (test_sci,
acceptance, gtdiff, silent, stallrepro, counter, plus this
probe battery expecting 301s).
