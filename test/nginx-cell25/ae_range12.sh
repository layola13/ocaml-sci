#!/bin/bash
set -u
SCI=$HOME/workspace/ocaml-nginx/ocaml-sci
C25=$SCI/test/nginx-cell25
cd "$SCI/test/nginx-cell12/fixture" || exit 99
SLANGINX_CONFIG=ours.toml setsid nohup "$C25/slanginx-AE" > "$C25/ae_server_range12.log" 2>&1 &
SPID=$!
sleep 3
cd "$C25" || exit 99
python3 -u "$SCI/test/nginx-cell12/probe_range.py" 18093 ae12 > "$C25/ae_range12.log" 2>&1
echo "range rc=$?"
kill $SPID 2>/dev/null
python3 - "$C25/probe_range_gtAE.json" "$C25/probe_range_ae12.json" <<'PYEOF'
import json,sys
g=json.load(open(sys.argv[1])); o=json.load(open(sys.argv[2]))
d=0
for k in sorted(g):
    if g[k]!=o.get(k):
        d+=1; print("DIFF",k); print(" gt=",g[k]); print(" ours=",o.get(k))
print("range(cell12 fixture) vs real nginx total",len(g),"diffs",d)
PYEOF
