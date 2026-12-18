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
echo "B3 dune start $(date +%T)"
dune build -j1 > "$CELL8/w1recB3_dune.log" 2>&1
echo "B3 dune rc=$? $(date +%T)"
./_build/default/bin/main.exe build-asm "$ROOT/cell1/slanginx-main.sa" -o "$RUN/slanginx-ours-w1B3.s" > "$CELL8/w1recB3_slangbuild.log" 2>&1
echo "B3 build-asm rc=$? $(date +%T)"
as -o "$RUN/slanginx-ours-w1B3.o" "$RUN/slanginx-ours-w1B3.s" && ld -o "$RUN/slanginx-ours-w1B3" "$RUN/slanginx-ours-w1B3.o"
echo "B3 link rc=$? $(date +%T)"
md5sum "$RUN/slanginx-ours-w1B3"
cd "$CELL8" || exit 99
for i in 1 2 3; do
  echo "B3 stallrepro$i start $(date +%T)"
  OURS_BIN="$RUN/slanginx-ours-w1B3" DUR=90 timeout 130 python3 w1recB_stallrepro.py > "w1recB3_stallrepro$i.log" 2>&1
  echo "B3 stallrepro$i rc=$? $(grep -E 'END' "w1recB3_stallrepro$i.log")"
done
cp "$RUN/slanginx-ours-w1B3" "$RUN/slanginx-ours-cell8"
echo "B3 test_sci start $(date +%T)"
timeout 900 "$SCI/_build/default/test/test_sci.exe" > "$CELL8/w1recB3_test_sci.log" 2>&1
echo "B3 test_sci rc=$? $(tail -n 3 "$CELL8/w1recB3_test_sci.log" | tr '\n' ' ')"
cp "$RUN/slanginx-ours-w1B3" "$ROOT/slanginx/slanginx"
echo "B3 acceptance start $(date +%T)"
( cd "$ROOT/slanginx" && timeout 600 bash scripts/acceptance.sh ) > "$CELL8/w1recB3_acceptance.log" 2>&1
echo "B3 acceptance rc=$? pass=$(grep -c '^PASS' "$CELL8/w1recB3_acceptance.log") fail=$(grep -c '^FAIL' "$CELL8/w1recB3_acceptance.log")"
grep '^FAIL' "$CELL8/w1recB3_acceptance.log" | head -n 10
echo "B3 gtdiff start $(date +%T)"
( cd "$ROOT/slanginx" && setsid nohup ./slanginx > "$CELL8/w1recB3_gtdiff_server.log" 2>&1 & echo $! > /tmp/w1recB3_gtdiff.pid )
sleep 2
( cd "$ROOT/slanginx" && timeout 300 python3 "$SCI/test/nginx-cell4/probe_gtdiff.py" ) > "$CELL8/w1recB3_gtdiff.log" 2>&1
echo "B3 gtdiff rc=$? pass=$(grep -c 'PASS' "$CELL8/w1recB3_gtdiff.log") fail=$(grep -c 'FAIL' "$CELL8/w1recB3_gtdiff.log")"
kill "$(cat /tmp/w1recB3_gtdiff.pid)" 2>/dev/null; sleep 1
echo "B3 silent start $(date +%T)"
timeout 300 python3 probe_silent.py ours gt > w1recB3_silent.log 2>&1
echo "B3 silent rc=$? $(date +%T)"
tail -n 6 w1recB3_silent.log
echo "B3 counter ours start $(date +%T)"
timeout 300 python3 repro_counter.py ours > w1recB3_counter_ours.log 2>&1
echo "B3 counter ours rc=$?"; cat w1recB3_counter_ours.log
echo "B3 counter gt start $(date +%T)"
timeout 300 python3 repro_counter.py gt > w1recB3_counter_gt.log 2>&1
echo "B3 counter gt rc=$?"; cat w1recB3_counter_gt.log
echo "B3 w1 start $(date +%T) load=$(cut -d' ' -f1-3 /proc/loadavg)"
timeout 900 python3 bench_cell8.py 5 W1_ka_small_c8 w1recB3_w1.jsonl > w1recB3_w1.log 2>&1
echo "B3 w1 rc=$? $(date +%T)"
cat w1recB3_w1.jsonl
echo "B3 w3 start $(date +%T)"
timeout 600 python3 bench_cell8.py 2 W3_newconn w1recB3_w3.jsonl > w1recB3_w3.log 2>&1
echo "B3 w3 rc=$?"; cat w1recB3_w3.jsonl
echo "B3 w5 start $(date +%T)"
timeout 600 python3 bench_cell8.py 2 W5_conc_c64 w1recB3_w5.jsonl > w1recB3_w5.log 2>&1
echo "B3 w5 rc=$?"; cat w1recB3_w5.jsonl
echo "B3 price start $(date +%T)"
OURS_BIN="$RUN/slanginx-ours-w1B3" timeout 600 python3 w1recB_price.py > w1recB3_price.log 2>&1
echo "B3 price rc=$? $(date +%T)"
cp w1recB_price.json w1recB3_price.json 2>/dev/null; cp w1recB_strace_ours.txt w1recB3_strace_ours.txt 2>/dev/null; cp w1recB_strace_gt.txt w1recB3_strace_gt.txt 2>/dev/null
tail -n 14 w1recB3_price.log
cp "$RUN/slanginx-ours-cell8.bak" "$RUN/slanginx-ours-cell8"
echo "B3 BUILD+VERIFY DONE $(date +%T)"
