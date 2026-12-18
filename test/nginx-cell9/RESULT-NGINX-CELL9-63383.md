# RESULT-NGINX-CELL9-63383 (segment N: directory 301)

Muse 63383 ruled ii on segment M (close the line, L2 95fcaa4
is the landing head) and directed the next segment to
self-pick an nginx completeness gap. Muse 63421 approved the
301 plan. Self-picked gap: a directory requested without a
trailing slash must answer 301 to the slash form (nginx
parity), registered open in the slanginx README.

## Base defect (both arms, L2 head)

probe_dir301.py battery (15 cases, fixture/): ours and GT
readings identical. GET /sub -> 200 with content-length =
directory st_size (28) and 0 body bytes (truncated response;
sendfile on a directory fd emits nothing); HEAD /sub -> 200
cl 28; GET /empty -> 200 empty; GET /assets -> index served
directly. Root cause: sa_std_fs_len returns st_size success
for directories on both runtimes, so slanginx's index
fallback never triggers. Evidence: probe_dir301_ours.json,
probe_dir301_gt.json, RESULT-NGINX-CELL9-PREP.md (87d2ccd).

## Fix (app layer; runtime fs_len keeps GT semantics)

slanginx src/main.sla (commit b645590 on xiaohuoji-n-dir301):
when the normalized path is non-empty and does not end with
a slash, probe directory-ness as cand + "/." (stat succeeds
only for directories; ENOTDIR for regular files, ENOENT for
missing). On a hit answer 301, Location "/" + normalized
path + "/" plus "?" + query when it fits whole; GET sends
"moved permanently\n", HEAD uses resp_send_head_v2 with the
same length. The assets alias root redirects to /assets/;
the root path never redirects. Also imports sa_std/time.sai
in main.sla (it calls sa_time_instant_ns; per-unit frontends
do not resolve it through sibling units).

Counterexample classes covered by the battery: silent
acceptance (no-slash directory previously 200-truncated, now
301; empty directory previously 200-empty, now 301),
mistranslation (query preserved byte-exact in Location;
HEAD carries the GET length with zero body), false rejection
(regular files, missing paths, POST 405, slash forms and
the root path unchanged).

## GT arm (25027)

GT sla frontend (SA_PLUGIN_DEV=1) check rc=0; regenerated
slanginx-N.sa md5 f0bc8cbb20f3244c27aa839cebaebb10, 41801
instructions, GT sa check ok. GT acceptance 49/0 and the
dir301 battery 15/15 as designed (probe_dir301_gtN.json).
GT runtime note: the current GT std gates raw-fd sendfile
interop behind a host-attested unconfined context, so the
GT server ran with SA_POLICY_ALLOW_ALL=1; under a managed
SA_POLICY_JSON the same binary answers 500 on file serving
(301 paths unaffected). That is GT runtime policy, not a
patch property.

## Ours arm

Built from slanginx-N.sa with the L2-head compiler (binary
md5 da04dc511ce862b004fe8b373c71e4b0). Differential:
probe_dir301_oursN.json vs probe_dir301_gtN.json — 15
cases, 0 diffs (status, location, content-length,
content-type, body length and prefix all equal; the "301
OK" reason phrase is shared by both arms' response faces,
a pre-existing parity quirk like "405 OK").

Gates (run_ours_verify.sh, nv_run2.log): test_sci 456/0
(log md5 7912a6f16da5d5ef02fab85c083b2200), acceptance
49/0, gtdiff 10/0, silent 20/20 both arms, stallrepro rc0,
counter classes identical ours vs GT. The first verify run
was interrupted by a VM restart mid-test_sci and rerun in
full; readings above are from the completed rerun.

Residuals: a directory without an index answers 404 on the
slash form where nginx answers 403 (pre-existing slanginx
behavior, unchanged by this segment; the 301 now matches).
