#!/bin/bash
# Segment O ours verify: build slanginx from regenerated
# slanginx-O.sa (GT sla frontend, md5 a04483c7), dir403 probe
# differential vs GT json, full gates.
set -u
ROOT=$HOME/workspace/ocaml-nginx
SCI=$ROOT/ocaml-sci
CELL10=$SCI/test/nginx-cell10
CELL8=$SCI/test/nginx-cell8
export PATH=$HOME/.opam/5.3.0/bin:$PATH
export SA_STD_PATH=$ROOT/sci-ref
export TMPDIR=$ROOT/tmp-build
mkdir -p "$TMPDIR"
cd "$SCI" || exit 99
echo "OV dune start $(date +%T) memavail_kb=$(grep MemAvailable /proc/meminfo | awk '{print $2}')"
dune build -j1 > "$CELL10/ov_dune.log" 2>&1
echo "OV dune rc=$? $(date +%T)"
./_build/default/bin/main.exe check "$CELL10/slanginx-O.sa" > "$CELL10/ov_check.log" 2>&1; echo "OV check rc=$?"
tail -2 "$CELL10/ov_check.log"
./_build/default/bin/main.exe build-asm "$CELL10/slanginx-O.sa" -o "$CELL10/slanginx-O.s" > "$CELL10/ov_slangbuild.log" 2>&1 || { echo "OV build FAILED"; exit 1; }
as -o "$CELL10/slanginx-O.o" "$CELL10/slanginx-O.s" && ld -o "$CELL10/slanginx-O" "$CELL10/slanginx-O.o" || { echo "OV link FAILED"; exit 1; }
md5sum "$CELL10/slanginx-O" "$CELL10/slanginx-O.sa"
echo "OV probe start $(date +%T)"
cd "$CELL10/fixture" || exit 99
SLANGINX_CONFIG=ours.toml setsid nohup "$CELL10/slanginx-O" > "$CELL10/ov_server.log" 2>&1 &
echo $! > "$CELL10/ov_server.pid"
sleep 3
python3 "$CELL10/probe_dir403.py" 18093 oursO > "$CELL10/ov_probe.log" 2>&1
echo "OV probe rc=$?"
kill "$(cat "$CELL10/ov_server.pid")" 2>/dev/null; sleep 1
cat "$CELL10/ov_probe.log"
cp "$CELL10/fixture/probe_dir403_oursO.json" "$CELL10/" 2>/dev/null
python3 - "$CELL10/probe_dir403_oursO.json" "$CELL10/probe_dir403_gtO.json" <<'PYEOF'
import json,sys
o=json.load(open(sys.argv[1])); g=json.load(open(sys.argv[2]))
keys=sorted(set(o)|set(g)); diff=0
for k in keys:
    if o.get(k)!=g.get(k):
        diff+=1; print("DIFF",k,"ours=",o.get(k),"gt=",g.get(k))
print(f"OV probe differential: {len(keys)} cases, {diff} diffs")
PYEOF
cd "$SCI" || exit 99
echo "OV test_sci start $(date +%T)"
timeout 900 ./_build/default/test/test_sci.exe > "$CELL10/ov_test_sci.log" 2>&1
echo "OV test_sci rc=$? $(tail -n 3 "$CELL10/ov_test_sci.log" | tr '\n' ' ')"
cp "$CELL10/slanginx-O" "$ROOT/slanginx/slanginx"
echo "OV acceptance start $(date +%T)"
( cd "$ROOT/slanginx" && timeout 600 bash scripts/acceptance.sh ) > "$CELL10/ov_acceptance.log" 2>&1
echo "OV acceptance rc=$? pass=$(grep -c '^PASS' "$CELL10/ov_acceptance.log") fail=$(grep -c '^FAIL' "$CELL10/ov_acceptance.log")"
grep '^FAIL' "$CELL10/ov_acceptance.log" | head -5
echo "OV gtdiff start $(date +%T)"
( cd "$ROOT/slanginx" && setsid nohup ./slanginx > "$CELL10/ov_gtdiff_server.log" 2>&1 & echo $! > /tmp/ov_gtdiff.pid )
sleep 2
( cd "$ROOT/slanginx" && timeout 300 python3 "$SCI/test/nginx-cell4/probe_gtdiff.py" ) > "$CELL10/ov_gtdiff.log" 2>&1
echo "OV gtdiff rc=$? pass=$(grep -c 'PASS' "$CELL10/ov_gtdiff.log") fail=$(grep -c 'FAIL' "$CELL10/ov_gtdiff.log")"
pkill -f "^\./slanginx$" 2>/dev/null; sleep 1
cd "$CELL8" || exit 99
echo "OV silent start $(date +%T)"
timeout 300 python3 probe_silent.py ours gt > "$CELL10/ov_silent.log" 2>&1
echo "OV silent rc=$?"; tail -3 "$CELL10/ov_silent.log"
echo "OV stallrepro start $(date +%T)"
timeout 300 python3 repro_stall.py ours > "$CELL10/ov_stallrepro.log" 2>&1
echo "OV stallrepro rc=$?"; tail -3 "$CELL10/ov_stallrepro.log"
echo "OV counter start $(date +%T)"
timeout 300 python3 repro_counter.py ours > "$CELL10/ov_counter_ours.log" 2>&1
echo "OV counter ours rc=$?"; tail -4 "$CELL10/ov_counter_ours.log"
timeout 300 python3 repro_counter.py gt > "$CELL10/ov_counter_gt.log" 2>&1
echo "OV counter gt rc=$?"; tail -4 "$CELL10/ov_counter_gt.log"
echo "OV DONE $(date +%T)"
