# Segment AC: assets fixture case closure

The three t3 diffs (get/head/post_assets_root: GT 404
vs ours 301) were a stale GT baseline, not a code
divergence. The recorded t3 GT baseline predates
www-assets/index.html (added 2026-12-19 02:42 on 27);
with the index present, real nginx answers GET /assets
with 301 to /assets/, matching ours.

Fresh GT probe (t3_gt2.json, probe_t3.py against nginx
18096, 2026-12-19 ~10:25 CST) vs the AB binary's t3
run: 0 code diffs across all t3 cases.

No code change. Remaining known gaps vs nginx: none
on the current probe surface.
