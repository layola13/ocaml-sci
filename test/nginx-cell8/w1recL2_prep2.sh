#!/bin/bash
# L2 candidate prep v2: .sa-route builds (baseline rebuild + L2), price, acceptance, gtdiff.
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
MAIN=$SCI/_build/default/bin/main.exe
echo "L2P2 build base start $(date +%T) memavail_kb=$(grep MemAvailable /proc/meminfo | awk '{print $2}')"
timeout 900 $MAIN build-asm "$ROOT/cell1/slanginx-main.sa" -o "$RUN/slanginx-ours-w1L2base.s" > "$CELL8/w1recL2_base_slangbuild.log" 2>&1 || { echo "L2P2 base build FAILED"; tail -3 "$CELL8/w1recL2_base_slangbuild.log"; exit 1; }
as -o "$RUN/slanginx-ours-w1L2base.o" "$RUN/slanginx-ours-w1L2base.s" && ld -o "$RUN/slanginx-ours-w1L2base" "$RUN/slanginx-ours-w1L2base.o" || { echo "L2P2 base link FAILED"; exit 1; }
echo "L2P2 base ok $(date +%T)"
timeout 900 $MAIN build-asm "$CELL8/w1recL2-main.sa" -o "$RUN/slanginx-ours-w1L2.s" > "$CELL8/w1recL2_slangbuild.log" 2>&1 || { echo "L2P2 L2 build FAILED"; tail -3 "$CELL8/w1recL2_slangbuild.log"; exit 1; }
as -o "$RUN/slanginx-ours-w1L2.o" "$RUN/slanginx-ours-w1L2.s" && ld -o "$RUN/slanginx-ours-w1L2" "$RUN/slanginx-ours-w1L2.o" || { echo "L2P2 L2 link FAILED"; exit 1; }
echo "L2P2 L2 ok $(date +%T)"
md5sum "$RUN/slanginx-ours-w1L2base" "$RUN/slanginx-ours-w1L2" "$RUN/slanginx-ours-w1L1"
echo "L2P2 asm diff lines base-vs-L2: $(diff "$RUN/slanginx-ours-w1L2base.s" "$RUN/slanginx-ours-w1L2.s" | wc -l)"

cd "$CELL8" || exit 99
echo "L2P2 price start $(date +%T) load=$(cut -d' ' -f1-3 /proc/loadavg)"
timeout 1200 python3 w1recL2_price.py > w1recL2_price.log 2>&1
echo "L2P2 price rc=$?"; cat w1recL2_price.log

cp "$RUN/slanginx-ours-cell8" "$RUN/slanginx-ours-cell8.l2bak"
cp "$RUN/slanginx-ours-w1L2" "$RUN/slanginx-ours-cell8" || { echo "L2P2 cp cell8 FAILED"; exit 1; }
cp "$RUN/slanginx-ours-w1L2" "$ROOT/slanginx/slanginx" || { echo "L2P2 cp slanginx FAILED"; exit 1; }
md5sum "$ROOT/slanginx/slanginx"
echo "L2P2 acceptance start $(date +%T)"
( cd "$ROOT/slanginx" && timeout 600 bash scripts/acceptance.sh ) > "$CELL8/w1recL2_acceptance.log" 2>&1
echo "L2P2 acceptance rc=$? pass=$(grep -c '^PASS' "$CELL8/w1recL2_acceptance.log") fail=$(grep -c '^FAIL' "$CELL8/w1recL2_acceptance.log")"

echo "L2P2 gtdiff start $(date +%T)"
( cd "$ROOT/slanginx" && setsid nohup ./slanginx > "$CELL8/w1recL2_gtdiff_server.log" 2>&1 & echo $! > /tmp/l2_gtdiff.pid )
sleep 2
( cd "$ROOT/slanginx" && timeout 300 python3 "$SCI/test/nginx-cell4/probe_gtdiff.py" ) > "$CELL8/w1recL2_gtdiff.log" 2>&1
echo "L2P2 gtdiff rc=$? pass=$(grep -c 'PASS' "$CELL8/w1recL2_gtdiff.log") fail=$(grep -c 'FAIL' "$CELL8/w1recL2_gtdiff.log")"
kill "$(cat /tmp/l2_gtdiff.pid)" 2>/dev/null; sleep 1

echo "L2P2 silent start $(date +%T)"
timeout 300 python3 probe_silent.py ours gt > w1recL2_silent.log 2>&1
echo "L2P2 silent rc=$?"; tail -4 w1recL2_silent.log

cp "$RUN/slanginx-ours-cell8.l2bak" "$RUN/slanginx-ours-cell8"
cp "$RUN/slanginx-ours-w1L1" "$ROOT/slanginx/slanginx"
echo "L2P2 DONE $(date +%T)"
