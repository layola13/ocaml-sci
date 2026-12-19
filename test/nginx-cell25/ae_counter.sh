#!/bin/bash
set -u
SCI=$HOME/workspace/ocaml-nginx/ocaml-sci
C25=$SCI/test/nginx-cell25
C24=$SCI/test/nginx-cell24
FIX=$C24/fixture
cd "$FIX" || exit 99
python3 "$C24/echo_upstream.py" 18098 > "$C25/ae_upstream2.log" 2>&1 &
UPID=$!
# arm 1: uri route (current ours.toml)
SLANGINX_CONFIG=ours.toml setsid nohup "$C25/slanginx-AE" > "$C25/ae_server2.log" 2>&1 &
SPID=$!
sleep 3
python3 -u "$C25/ae_counter.py" 18093 > "$C25/ae_counter_uri.json" 2>&1
echo "counter-uri rc=$?"
kill $SPID 2>/dev/null; sleep 1
# arm 2: no-uri route (default full-path, 3000ms) - AB semantics preserved
sed '/^uri = /d; /^timeout_ms = /d' ours.toml > "$C25/ours_nouri.toml"
cp "$C25/ours_nouri.toml" "$FIX/ours_nouri.toml"
SLANGINX_CONFIG=ours_nouri.toml setsid nohup "$C25/slanginx-AE" > "$C25/ae_server3.log" 2>&1 &
SPID=$!
sleep 3
python3 -u "$C24/probe_ad.py" 18093 "$C25/ae_ours_nouri.json" > "$C25/ae_probe_nouri.log" 2>&1
echo "probe-nouri rc=$?"
kill $SPID 2>/dev/null
kill $UPID 2>/dev/null
rm -f "$FIX/ours_nouri.toml"
python3 - "$C25/ae_ours_nouri.json" <<'PYEOF'
import json,sys
o=json.load(open(sys.argv[1]))
body=o["echo_plain"]["body"]
print("nouri echo first line:", body.split("\n")[0])
print("nouri slow wall:", o["slow"]["wall"], o["slow"]["status"])
ok = body.startswith("GET /p2/echo") and abs(o["slow"]["wall"]-3.0)<=0.6
print("nouri default preserved:", ok)
PYEOF
