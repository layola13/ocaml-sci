#!/bin/bash
set -u
ROOT=$HOME/workspace/ocaml-nginx
SCI=$ROOT/ocaml-sci
CELL8=$SCI/test/nginx-cell8
RUN=$ROOT/cell8-run
export PATH=$HOME/.opam/5.3.0/bin:$PATH
export SA_STD_PATH=$ROOT/sci-ref
export TMPDIR=$ROOT/tmp-build
mkdir -p "$TMPDIR"
cd "$SCI" || exit 99
CAP=16 WAKE_ONCE=1 python3 "$CELL8/w1recJ-apply.py" || exit 98
echo "J2V dune start $(date +%T) memavail_kb=$(grep MemAvailable /proc/meminfo | awk '{print $2}')"
dune build -j1 > "$CELL8/w1recJ2_dune.log" 2>&1
echo "J2V dune rc=$? $(date +%T)"
./_build/default/bin/main.exe build-asm "$ROOT/cell1/slanginx-main.sa" -o "$RUN/slanginx-ours-w1J2.s" > "$CELL8/w1recJ2_slangbuild.log" 2>&1
echo "J2V build-asm rc=$? $(date +%T)"
as -o "$RUN/slanginx-ours-w1J2.o" "$RUN/slanginx-ours-w1J2.s" && ld -o "$RUN/slanginx-ours-w1J2" "$RUN/slanginx-ours-w1J2.o"
echo "J2V link rc=$? $(date +%T)"
md5sum "$RUN/slanginx-ours-w1J2"

echo "J2V pipefin start $(date +%T)"
cd "$CELL8" || exit 99
timeout 300 python3 w1recI_probe_pipefin.py "$RUN/slanginx-ours-w1J2" > w1recJ2_pipefin.log 2>&1
echo "J2V pipefin rc=$?"; cat w1recJ2_pipefin.log

cd "$SCI" || exit 99
echo "J2V test_sci start $(date +%T) load=$(cut -d' ' -f1-3 /proc/loadavg)"
timeout 900 ./_build/default/test/test_sci.exe > "$CELL8/w1recJ2_test_sci.log" 2>&1
echo "J2V test_sci rc=$? $(tail -n 3 "$CELL8/w1recJ2_test_sci.log" | tr '\n' ' ')"

cp "$RUN/slanginx-ours-cell8" "$RUN/slanginx-ours-cell8.ibak"
cp "$RUN/slanginx-ours-w1J2" "$RUN/slanginx-ours-cell8"
cp "$RUN/slanginx-ours-w1J2" "$ROOT/slanginx/slanginx"
echo "J2V acceptance start $(date +%T)"
( cd "$ROOT/slanginx" && timeout 600 bash scripts/acceptance.sh ) > "$CELL8/w1recJ2_acceptance.log" 2>&1
echo "J2V acceptance rc=$? pass=$(grep -c '^PASS' "$CELL8/w1recJ2_acceptance.log") fail=$(grep -c '^FAIL' "$CELL8/w1recJ2_acceptance.log")"

echo "J2V gtdiff start $(date +%T)"
( cd "$ROOT/slanginx" && setsid nohup ./slanginx > "$CELL8/w1recJ2_gtdiff_server.log" 2>&1 & echo $! > /tmp/i1_gtdiff.pid )
sleep 2
( cd "$ROOT/slanginx" && timeout 300 python3 "$SCI/test/nginx-cell4/probe_gtdiff.py" ) > "$CELL8/w1recJ2_gtdiff.log" 2>&1
echo "J2V gtdiff rc=$? pass=$(grep -c 'PASS' "$CELL8/w1recJ2_gtdiff.log") fail=$(grep -c 'FAIL' "$CELL8/w1recJ2_gtdiff.log")"
kill "$(cat /tmp/i1_gtdiff.pid)" 2>/dev/null; sleep 1

cd "$CELL8" || exit 99
echo "J2V silent start $(date +%T)"
timeout 300 python3 probe_silent.py ours gt > w1recJ2_silent.log 2>&1
echo "J2V silent rc=$? $(date +%T)"; tail -n 6 w1recJ2_silent.log

echo "J2V stallrepro start $(date +%T)"
timeout 300 python3 repro_stall.py ours > w1recJ2_stallrepro.log 2>&1
echo "J2V stallrepro rc=$? $(date +%T)"; tail -n 6 w1recJ2_stallrepro.log

echo "J2V counter start $(date +%T)"
timeout 300 python3 repro_counter.py ours > w1recJ2_counter_ours.log 2>&1
echo "J2V counter ours rc=$?"; tail -n 8 w1recJ2_counter_ours.log
timeout 300 python3 repro_counter.py gt > w1recJ2_counter_gt.log 2>&1
echo "J2V counter gt rc=$?"; tail -n 8 w1recJ2_counter_gt.log

cp "$RUN/slanginx-ours-cell8.ibak" "$RUN/slanginx-ours-cell8"
echo "J2V DONE $(date +%T)"
