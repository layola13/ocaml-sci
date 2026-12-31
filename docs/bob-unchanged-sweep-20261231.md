# Unchanged bob GHA acceptance sweep

`.github/workflows/bob-unchanged-sweep.yml` cold-builds the pinned upstream
`layola13/slabob@689603988d84789473f795b675bbe93106859ee0`, without modifying
its sources or tests. Four independent shards execute original
`bench/test_*.py` scripts; separate jobs run every task's full JSON and
every handmade case's original fuzz assertions, plus six fresh paired
GLB/OBJ geometry checks and a decoded non-black emissive PNG.

Each subprocess is bounded and writes complete stdout/stderr. Timeout kills
its process group. Failures do not stop the remaining cases; report.json and
logs are uploaded even when a job fails. No failing case is rewritten or
declared XFAIL. Local verification only runs the seven artifact checks,
Python AST and workflow YAML parsing; the full sweep belongs in GHA.

Optional FBX-build and OCP/bob_cad-only test scripts are explicitly skipped.
Sculta comparison, seeded external-oracle fuzz and downloaded HDR examples
are not provisioned and explicitly recorded as acceptance gaps. Optional
checks skipped by original Python tests remain visible in their logs. Thus
even a green run means the documented scope, not all optional integrations.

The six geometry checks decode OBJ coordinates/indices and nonzero area,
and use upstream's structural GLB accessor/index/normal validator; command
exit and full JSON must also succeed. The PNG check decodes RGB pixels and
requires actual red emission; it is not an oracle parity claim. Local
epoch138 five-scene oracle parity is recorded separately.
