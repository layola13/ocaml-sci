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
python3 "$CELL8/w1recI1-apply.py" || exit 98
echo "I1V dune start $(date +%T) memavail_kb=$(grep MemAvailable /proc/meminfo | awk '{print $2}')"
dune build -j1 > "$CELL8/w1recI1_dune.log" 2>&1
echo "I1V dune rc=$? $(date +%T)"
./_build/default/bin/main.exe build-asm "$ROOT/cell1/slanginx-main.sa" -o "$RUN/slanginx-ours-w1I1.s" > "$CELL8/w1recI1_slangbuild.log" 2>&1
echo "I1V build-asm rc=$? $(date +%T)"
as -o "$RUN/slanginx-ours-w1I1.o" "$RUN/slanginx-ours-w1I1.s" && ld -o "$RUN/slanginx-ours-w1I1" "$RUN/slanginx-ours-w1I1.o"
echo "I1V link rc=$? $(date +%T)"
md5sum "$RUN/slanginx-ours-w1I1"

echo "I1V pipefin start $(date +%T)"
cd "$CELL8" || exit 99
timeout 300 python3 w1recI_probe_pipefin.py "$RUN/slanginx-ours-w1I1" > w1recI1_pipefin.log 2>&1
echo "I1V pipefin rc=$?"; cat w1recI1_pipefin.log

cd "$SCI" || exit 99
echo "I1V test_sci start $(date +%T) load=$(cut -d' ' -f1-3 /proc/loadavg)"
timeout 900 ./_build/default/test/test_sci.exe > "$CELL8/w1recI1_test_sci.log" 2>&1
echo "I1V test_sci rc=$? $(tail -n 3 "$CELL8/w1recI1_test_sci.log" | tr '\n' ' ')"

cp "$RUN/slanginx-ours-cell8" "$RUN/slanginx-ours-cell8.ibak"
cp "$RUN/slanginx-ours-w1I1" "$RUN/slanginx-ours-cell8"
cp "$RUN/slanginx-ours-w1I1" "$ROOT/slanginx/slanginx"
echo "I1V acceptance start $(date +%T)"
( cd "$ROOT/slanginx" && timeout 600 bash scripts/acceptance.sh ) > "$CELL8/w1recI1_acceptance.log" 2>&1
echo "I1V acceptance rc=$? pass=$(grep -c '^PASS' "$CELL8/w1recI1_acceptance.log") fail=$(grep -c '^FAIL' "$CELL8/w1recI1_acceptance.log")"

echo "I1V gtdiff start $(date +%T)"
( cd "$ROOT/slanginx" && setsid nohup ./slanginx > "$CELL8/w1recI1_gtdiff_server.log" 2>&1 & echo $! > /tmp/i1_gtdiff.pid )
sleep 2
( cd "$ROOT/slanginx" && timeout 300 python3 "$SCI/test/nginx-cell4/probe_gtdiff.py" ) > "$CELL8/w1recI1_gtdiff.log" 2>&1
echo "I1V gtdiff rc=$? pass=$(grep -c 'PASS' "$CELL8/w1recI1_gtdiff.log") fail=$(grep -c 'FAIL' "$CELL8/w1recI1_gtdiff.log")"
kill "$(cat /tmp/i1_gtdiff.pid)" 2>/dev/null; sleep 1

cd "$CELL8" || exit 99
echo "I1V silent start $(date +%T)"
timeout 300 python3 probe_silent.py ours gt > w1recI1_silent.log 2>&1
echo "I1V silent rc=$? $(date +%T)"; tail -n 6 w1recI1_silent.log

echo "I1V stallrepro start $(date +%T)"
timeout 300 python3 repro_stall.py ours > w1recI1_stallrepro.log 2>&1
echo "I1V stallrepro rc=$? $(date +%T)"; tail -n 6 w1recI1_stallrepro.log

echo "I1V counter start $(date +%T)"
timeout 300 python3 repro_counter.py ours > w1recI1_counter_ours.log 2>&1
echo "I1V counter ours rc=$?"; tail -n 8 w1recI1_counter_ours.log
timeout 300 python3 repro_counter.py gt > w1recI1_counter_gt.log 2>&1
echo "I1V counter gt rc=$?"; tail -n 8 w1recI1_counter_gt.log

cp "$RUN/slanginx-ours-cell8.ibak" "$RUN/slanginx-ours-cell8"
echo "I1V price start $(date +%T) load=$(cut -d' ' -f1-3 /proc/loadavg)"
timeout 900 python3 w1recI1_price.py > w1recI1_price.log 2>&1
echo "I1V price rc=$? $(date +%T)"; tail -n 12 w1recI1_price.log

echo "I1V strace start $(date +%T)"
timeout 180 python3 w1recI1_strace.py > w1recI1_strace.log 2>&1
echo "I1V strace rc=$?"; tail -n 30 w1recI1_strace.log
echo "I1V DONE $(date +%T)"
