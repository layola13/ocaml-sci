#!/bin/bash
set -u
SCI=$HOME/workspace/ocaml-nginx/ocaml-sci
C25=$SCI/test/nginx-cell25
C24=$SCI/test/nginx-cell24
FIX=$C24/fixture
cd "$FIX" || exit 99
python3 "$C24/echo_upstream.py" 18098 > "$C25/ae_upstream.log" 2>&1 &
UPID=$!
echo $UPID > "$C25/ae_upstream.pid"
SLANGINX_CONFIG=ours.toml setsid nohup "$C25/slanginx-AE" > "$C25/ae_server.log" 2>&1 &
echo $! > "$C25/ae_server.pid"
sleep 3
python3 -u "$C24/probe_ad.py" 18093 "$C25/ae_ours.json" > "$C25/ae_probe.log" 2>&1
echo "probe rc=$?"
kill $(cat "$C25/ae_server.pid") 2>/dev/null
kill $UPID 2>/dev/null
python3 - "$C24/ad_gt.json" "$C25/ae_ours.json" <<'PYEOF'
import json,sys
g=json.load(open(sys.argv[1])); o=json.load(open(sys.argv[2]))
d=0
for k in g:
    if k not in o:
        print("MISSING",k); d+=1; continue
    diffs=[]
    for f in ("status","cl","te","loc","body_len","md5","body"):
        if g[k].get(f)!=o[k].get(f): diffs.append(f)
    if abs(g[k].get("wall",0)-o[k].get("wall",0))>0.6: diffs.append("wall(gt=%s,ours=%s)"%(g[k].get("wall"),o[k].get("wall")))
    if diffs:
        d+=1; print("DIFF",k,diffs)
    else:
        print("EQUAL",k)
print("total",len(g),"diffs",d)
PYEOF
