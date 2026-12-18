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
echo "G1 dune start $(date +%T) memavail_kb=$(grep MemAvailable /proc/meminfo | awk '{print $2}')"
dune build -j1 > "$CELL8/w1recG1_dune.log" 2>&1
echo "G1 dune rc=$? $(date +%T)"
./_build/default/bin/main.exe build-asm "$ROOT/cell1/slanginx-main.sa" -o "$RUN/slanginx-ours-w1G1.s" > "$CELL8/w1recG1_slangbuild.log" 2>&1
echo "G1 build-asm rc=$? $(date +%T)"
as -o "$RUN/slanginx-ours-w1G1.o" "$RUN/slanginx-ours-w1G1.s" && ld -o "$RUN/slanginx-ours-w1G1" "$RUN/slanginx-ours-w1G1.o"
echo "G1 link rc=$? $(date +%T)"
md5sum "$RUN/slanginx-ours-w1G1"
cd "$CELL8" || exit 99
for i in 1 2 3; do
  echo "G1 stallrepro$i start $(date +%T)"
  OURS_BIN="$RUN/slanginx-ours-w1G1" DUR=90 timeout 130 python3 w1recB_stallrepro.py > "w1recG1_stallrepro$i.log" 2>&1
  echo "G1 stallrepro$i rc=$? $(grep -E 'END' "w1recG1_stallrepro$i.log")"
done
cp "$RUN/slanginx-ours-w1G1" "$RUN/slanginx-ours-cell8"
echo "G1 test_sci start $(date +%T)"
timeout 900 "$SCI/_build/default/test/test_sci.exe" > "$CELL8/w1recG1_test_sci.log" 2>&1
echo "G1 test_sci rc=$? $(tail -n 3 "$CELL8/w1recG1_test_sci.log" | tr '\n' ' ')"
cp "$RUN/slanginx-ours-w1G1" "$ROOT/slanginx/slanginx"
echo "G1 acceptance start $(date +%T)"
( cd "$ROOT/slanginx" && timeout 600 bash scripts/acceptance.sh ) > "$CELL8/w1recG1_acceptance.log" 2>&1
echo "G1 acceptance rc=$? pass=$(grep -c '^PASS' "$CELL8/w1recG1_acceptance.log") fail=$(grep -c '^FAIL' "$CELL8/w1recG1_acceptance.log")"
grep '^FAIL' "$CELL8/w1recG1_acceptance.log" | head -n 10
echo "G1 gtdiff start $(date +%T)"
( cd "$ROOT/slanginx" && setsid nohup ./slanginx > "$CELL8/w1recG1_gtdiff_server.log" 2>&1 & echo $! > /tmp/w1recG1_gtdiff.pid )
sleep 2
( cd "$ROOT/slanginx" && timeout 300 python3 "$SCI/test/nginx-cell4/probe_gtdiff.py" ) > "$CELL8/w1recG1_gtdiff.log" 2>&1
echo "G1 gtdiff rc=$? pass=$(grep -c 'PASS' "$CELL8/w1recG1_gtdiff.log") fail=$(grep -c 'FAIL' "$CELL8/w1recG1_gtdiff.log")"
kill "$(cat /tmp/w1recG1_gtdiff.pid)" 2>/dev/null; sleep 1
echo "G1 silent start $(date +%T)"
timeout 300 python3 probe_silent.py ours gt > w1recG1_silent.log 2>&1
echo "G1 silent rc=$? $(date +%T)"; tail -n 6 w1recG1_silent.log
echo "G1 counter ours start $(date +%T)"
timeout 300 python3 repro_counter.py ours > w1recG1_counter_ours.log 2>&1
echo "G1 counter ours rc=$?"; cat w1recG1_counter_ours.log
echo "G1 counter gt start $(date +%T)"
timeout 300 python3 repro_counter.py gt > w1recG1_counter_gt.log 2>&1
echo "G1 counter gt rc=$?"; cat w1recG1_counter_gt.log
echo "G1 VERIFY DONE $(date +%T)"
