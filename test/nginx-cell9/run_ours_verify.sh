#!/bin/bash
# Segment N ours verify: build slanginx from regenerated
# slanginx-N.sa (GT sla frontend, md5 f0bc8cbb), dir301 probe,
# full gates (test_sci, acceptance, gtdiff, silent, stallrepro,
# counter).
set -u
ROOT=$HOME/workspace/ocaml-nginx
SCI=$ROOT/ocaml-sci
CELL9=$SCI/test/nginx-cell9
CELL8=$SCI/test/nginx-cell8
RUN=$ROOT/cell8-run
export PATH=$HOME/.opam/5.3.0/bin:$PATH
export SA_STD_PATH=$ROOT/sci-ref
export TMPDIR=$ROOT/tmp-build
mkdir -p "$TMPDIR"
cd "$SCI" || exit 99
echo "NV dune start $(date +%T) memavail_kb=$(grep MemAvailable /proc/meminfo | awk '{print $2}')"
dune build -j1 > "$CELL9/nv_dune.log" 2>&1
echo "NV dune rc=$? $(date +%T)"
./_build/default/bin/main.exe check "$CELL9/slanginx-N.sa" > "$CELL9/nv_check.log" 2>&1; echo "NV check rc=$?"
tail -2 "$CELL9/nv_check.log"
./_build/default/bin/main.exe build-asm "$CELL9/slanginx-N.sa" -o "$CELL9/slanginx-N.s" > "$CELL9/nv_slangbuild.log" 2>&1 || { echo "NV build FAILED"; exit 1; }
as -o "$CELL9/slanginx-N.o" "$CELL9/slanginx-N.s" && ld -o "$CELL9/slanginx-N" "$CELL9/slanginx-N.o" || { echo "NV link FAILED"; exit 1; }
md5sum "$CELL9/slanginx-N" "$CELL9/slanginx-N.sa"
echo "NV probe start $(date +%T)"
cd "$CELL9/fixture" || exit 99
SLANGINX_CONFIG=ours.toml setsid nohup "$CELL9/slanginx-N" > "$CELL9/nv_server.log" 2>&1 &
echo $! > "$CELL9/nv_server.pid"
sleep 3
python3 "$CELL9/probe_dir301.py" 18091 oursN > "$CELL9/nv_probe.log" 2>&1
echo "NV probe rc=$?"
kill "$(cat "$CELL9/nv_server.pid")" 2>/dev/null; sleep 1
cat "$CELL9/nv_probe.log"
cp "$CELL9/fixture/probe_dir301_oursN.json" "$CELL9/" 2>/dev/null
cd "$SCI" || exit 99
echo "NV test_sci start $(date +%T)"
timeout 900 ./_build/default/test/test_sci.exe > "$CELL9/nv_test_sci.log" 2>&1
echo "NV test_sci rc=$? $(tail -n 3 "$CELL9/nv_test_sci.log" | tr '\n' ' ')"
cp "$CELL9/slanginx-N" "$ROOT/slanginx/slanginx"
echo "NV acceptance start $(date +%T)"
( cd "$ROOT/slanginx" && timeout 600 bash scripts/acceptance.sh ) > "$CELL9/nv_acceptance.log" 2>&1
echo "NV acceptance rc=$? pass=$(grep -c '^PASS' "$CELL9/nv_acceptance.log") fail=$(grep -c '^FAIL' "$CELL9/nv_acceptance.log")"
grep '^FAIL' "$CELL9/nv_acceptance.log" | head -5
echo "NV gtdiff start $(date +%T)"
( cd "$ROOT/slanginx" && setsid nohup ./slanginx > "$CELL9/nv_gtdiff_server.log" 2>&1 & echo $! > /tmp/nv_gtdiff.pid )
sleep 2
( cd "$ROOT/slanginx" && timeout 300 python3 "$SCI/test/nginx-cell4/probe_gtdiff.py" ) > "$CELL9/nv_gtdiff.log" 2>&1
echo "NV gtdiff rc=$? pass=$(grep -c 'PASS' "$CELL9/nv_gtdiff.log") fail=$(grep -c 'FAIL' "$CELL9/nv_gtdiff.log")"
pkill -f "^\./slanginx$" 2>/dev/null; sleep 1
cd "$CELL8" || exit 99
echo "NV silent start $(date +%T)"
timeout 300 python3 probe_silent.py ours gt > "$CELL9/nv_silent.log" 2>&1
echo "NV silent rc=$?"; tail -3 "$CELL9/nv_silent.log"
echo "NV stallrepro start $(date +%T)"
timeout 300 python3 repro_stall.py ours > "$CELL9/nv_stallrepro.log" 2>&1
echo "NV stallrepro rc=$?"; tail -3 "$CELL9/nv_stallrepro.log"
echo "NV counter start $(date +%T)"
timeout 300 python3 repro_counter.py ours > "$CELL9/nv_counter_ours.log" 2>&1
echo "NV counter ours rc=$?"; tail -4 "$CELL9/nv_counter_ours.log"
timeout 300 python3 repro_counter.py gt > "$CELL9/nv_counter_gt.log" 2>&1
echo "NV counter gt rc=$?"; tail -4 "$CELL9/nv_counter_gt.log"
echo "NV DONE $(date +%T)"
