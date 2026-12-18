#!/bin/bash
# L2 landing verify: regenerate cell1 slanginx-main.sa from apply
# script, rebuild, full gates (test_sci, acceptance, gtdiff,
# silent, stallrepro, counter, pipefin, staletail).
set -u
ROOT=$HOME/workspace/ocaml-nginx
SCI=$ROOT/ocaml-sci
CELL8=$SCI/test/nginx-cell8
RUN=$ROOT/cell8-run
export PATH=$HOME/.opam/5.3.0/bin:$PATH
export SA_STD_PATH=$ROOT/sci-ref
export TMPDIR=$ROOT/tmp-build
mkdir -p "$TMPDIR"
cp "$ROOT/cell1/slanginx-main.sa" "$ROOT/cell1/slanginx-main.sa.preL2"
python3 "$CELL8/w1recL2_apply.py" "$ROOT/cell1/slanginx-main.sa.preL2" "$ROOT/cell1/slanginx-main.sa" || { echo "L2V apply FAILED"; exit 1; }
md5sum "$ROOT/cell1/slanginx-main.sa" "$CELL8/w1recL2-main.sa"
cd "$SCI" || exit 99
echo "L2V dune start $(date +%T) memavail_kb=$(grep MemAvailable /proc/meminfo | awk '{print $2}')"
dune build -j1 > "$CELL8/w1recL2_dune.log" 2>&1
echo "L2V dune rc=$? $(date +%T)"
./_build/default/bin/main.exe build-asm "$ROOT/cell1/slanginx-main.sa" -o "$RUN/slanginx-ours-w1L2f.s" > "$CELL8/w1recL2f_slangbuild.log" 2>&1 || { echo "L2V build FAILED"; exit 1; }
as -o "$RUN/slanginx-ours-w1L2f.o" "$RUN/slanginx-ours-w1L2f.s" && ld -o "$RUN/slanginx-ours-w1L2f" "$RUN/slanginx-ours-w1L2f.o" || { echo "L2V link FAILED"; exit 1; }
md5sum "$RUN/slanginx-ours-w1L2f" "$RUN/slanginx-ours-w1L2"
echo "L2V pipefin start $(date +%T)"
cd "$CELL8" || exit 99
timeout 300 python3 w1recI_probe_pipefin.py "$RUN/slanginx-ours-w1L2f" > w1recL2_pipefin.log 2>&1
echo "L2V pipefin rc=$?"; cat w1recL2_pipefin.log
cd "$SCI" || exit 99
echo "L2V test_sci start $(date +%T) load=$(cut -d' ' -f1-3 /proc/loadavg)"
timeout 900 ./_build/default/test/test_sci.exe > "$CELL8/w1recL2_test_sci.log" 2>&1
echo "L2V test_sci rc=$? $(tail -n 3 "$CELL8/w1recL2_test_sci.log" | tr '\n' ' ')"
cp "$RUN/slanginx-ours-w1L2f" "$RUN/slanginx-ours-cell8"
cp "$RUN/slanginx-ours-w1L2f" "$ROOT/slanginx/slanginx"
echo "L2V acceptance start $(date +%T)"
( cd "$ROOT/slanginx" && timeout 600 bash scripts/acceptance.sh ) > "$CELL8/w1recL2f_acceptance.log" 2>&1
echo "L2V acceptance rc=$? pass=$(grep -c '^PASS' "$CELL8/w1recL2f_acceptance.log") fail=$(grep -c '^FAIL' "$CELL8/w1recL2f_acceptance.log")"
echo "L2V gtdiff start $(date +%T)"
( cd "$ROOT/slanginx" && setsid nohup ./slanginx > "$CELL8/w1recL2f_gtdiff_server.log" 2>&1 & echo $! > /tmp/l2f_gtdiff.pid )
sleep 2
( cd "$ROOT/slanginx" && timeout 300 python3 "$SCI/test/nginx-cell4/probe_gtdiff.py" ) > "$CELL8/w1recL2f_gtdiff.log" 2>&1
echo "L2V gtdiff rc=$? pass=$(grep -c 'PASS' "$CELL8/w1recL2f_gtdiff.log") fail=$(grep -c 'FAIL' "$CELL8/w1recL2f_gtdiff.log")"
pkill -f "^\./slanginx$" 2>/dev/null; sleep 1
cd "$CELL8" || exit 99
echo "L2V silent start $(date +%T)"
timeout 300 python3 probe_silent.py ours gt > w1recL2f_silent.log 2>&1
echo "L2V silent rc=$?"; tail -3 w1recL2f_silent.log
echo "L2V stallrepro start $(date +%T)"
timeout 300 python3 repro_stall.py ours > w1recL2f_stallrepro.log 2>&1
echo "L2V stallrepro rc=$?"; tail -3 w1recL2f_stallrepro.log
echo "L2V counter start $(date +%T)"
timeout 300 python3 repro_counter.py ours > w1recL2f_counter_ours.log 2>&1
echo "L2V counter ours rc=$?"; tail -4 w1recL2f_counter_ours.log
timeout 300 python3 repro_counter.py gt > w1recL2f_counter_gt.log 2>&1
echo "L2V counter gt rc=$?"; tail -4 w1recL2f_counter_gt.log
echo "L2V staletail start $(date +%T)"
timeout 120 python3 w1recL2_staletail.py > w1recL2f_staletail.log 2>&1
echo "L2V staletail rc=$?"; tail -2 w1recL2f_staletail.log
echo "L2V DONE $(date +%T)"
