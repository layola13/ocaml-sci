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
echo "K1V dune start $(date +%T) memavail_kb=$(grep MemAvailable /proc/meminfo | awk '{print $2}')"
dune build -j1 > "$CELL8/w1recK1_dune.log" 2>&1
echo "K1V dune rc=$? $(date +%T)"
./_build/default/bin/main.exe build-asm "$ROOT/cell1/slanginx-main.sa" -o "$RUN/slanginx-ours-w1K1.s" > "$CELL8/w1recK1_slangbuild.log" 2>&1
echo "K1V build-asm rc=$? $(date +%T)"
as -o "$RUN/slanginx-ours-w1K1.o" "$RUN/slanginx-ours-w1K1.s" && ld -o "$RUN/slanginx-ours-w1K1" "$RUN/slanginx-ours-w1K1.o"
echo "K1V link rc=$? $(date +%T)"
md5sum "$RUN/slanginx-ours-w1K1"

echo "K1V pipefin start $(date +%T)"
cd "$CELL8" || exit 99
timeout 300 python3 w1recI_probe_pipefin.py "$RUN/slanginx-ours-w1K1" > w1recK1_pipefin.log 2>&1
echo "K1V pipefin rc=$?"; cat w1recK1_pipefin.log

cd "$SCI" || exit 99
echo "K1V test_sci start $(date +%T) load=$(cut -d' ' -f1-3 /proc/loadavg)"
timeout 900 ./_build/default/test/test_sci.exe > "$CELL8/w1recK1_test_sci.log" 2>&1
echo "K1V test_sci rc=$? $(tail -n 3 "$CELL8/w1recK1_test_sci.log" | tr '\n' ' ')"

cp "$RUN/slanginx-ours-cell8" "$RUN/slanginx-ours-cell8.ibak"
cp "$RUN/slanginx-ours-w1K1" "$RUN/slanginx-ours-cell8"
cp "$RUN/slanginx-ours-w1K1" "$ROOT/slanginx/slanginx"
echo "K1V acceptance start $(date +%T)"
( cd "$ROOT/slanginx" && timeout 600 bash scripts/acceptance.sh ) > "$CELL8/w1recK1_acceptance.log" 2>&1
echo "K1V acceptance rc=$? pass=$(grep -c '^PASS' "$CELL8/w1recK1_acceptance.log") fail=$(grep -c '^FAIL' "$CELL8/w1recK1_acceptance.log")"

echo "K1V gtdiff start $(date +%T)"
( cd "$ROOT/slanginx" && setsid nohup ./slanginx > "$CELL8/w1recK1_gtdiff_server.log" 2>&1 & echo $! > /tmp/i1_gtdiff.pid )
sleep 2
( cd "$ROOT/slanginx" && timeout 300 python3 "$SCI/test/nginx-cell4/probe_gtdiff.py" ) > "$CELL8/w1recK1_gtdiff.log" 2>&1
echo "K1V gtdiff rc=$? pass=$(grep -c 'PASS' "$CELL8/w1recK1_gtdiff.log") fail=$(grep -c 'FAIL' "$CELL8/w1recK1_gtdiff.log")"
kill "$(cat /tmp/i1_gtdiff.pid)" 2>/dev/null; sleep 1

cd "$CELL8" || exit 99
echo "K1V silent start $(date +%T)"
timeout 300 python3 probe_silent.py ours gt > w1recK1_silent.log 2>&1
echo "K1V silent rc=$? $(date +%T)"; tail -n 6 w1recK1_silent.log

echo "K1V stallrepro start $(date +%T)"
timeout 300 python3 repro_stall.py ours > w1recK1_stallrepro.log 2>&1
echo "K1V stallrepro rc=$? $(date +%T)"; tail -n 6 w1recK1_stallrepro.log

echo "K1V counter start $(date +%T)"
timeout 300 python3 repro_counter.py ours > w1recK1_counter_ours.log 2>&1
echo "K1V counter ours rc=$?"; tail -n 8 w1recK1_counter_ours.log
timeout 300 python3 repro_counter.py gt > w1recK1_counter_gt.log 2>&1
echo "K1V counter gt rc=$?"; tail -n 8 w1recK1_counter_gt.log

cp "$RUN/slanginx-ours-cell8.ibak" "$RUN/slanginx-ours-cell8"
echo "K1V DONE $(date +%T)"
