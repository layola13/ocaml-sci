#!/bin/bash
set -u
SCI=$HOME/workspace/ocaml-nginx/ocaml-sci
C21=$SCI/test/nginx-cell21
C14=$SCI/test/nginx-cell14
C12=$SCI/test/nginx-cell12
FIX=$SCI/test/nginx-cell10/fixture
export PATH=$HOME/.opam/5.3.0/bin:$PATH
export SA_STD_PATH=$HOME/workspace/ocaml-nginx/sci-ref
export TMPDIR=$HOME/workspace/tmpdir
mkdir -p "$TMPDIR" "$FIX/logs"
LOG=$C21/aa_verify_watch.log
echo "AA_VERIFY start $(date +%T) memavail_kb=$(grep MemAvailable /proc/meminfo | awk '{print $2}')" > "$LOG"
md5sum "$C21/slanginx-AA-watch" >> "$LOG"
cd "$FIX" || exit 99
SLANGINX_CONFIG=ours.toml setsid nohup "$C21/slanginx-AA-watch" > "$C21/aav_server.log" 2>&1 & echo $! > "$C21/aav_server.pid"
sleep 3
QPID=$(cat "$C21/aav_server.pid")
echo "server pid=$QPID alive=$(kill -0 $QPID 2>/dev/null && echo yes || echo no)" >> "$LOG"
python3 -u "$C21/probe_aa2.py" 18093 "$C21/aa_ours_watch.json" > "$C21/aav_probe.log" 2>&1; echo "probe_aa2 rc=$?" >> "$LOG"; cat "$C21/aav_probe.log" >> "$LOG"
python3 -u "$C12/probe_range.py" 18093 > "$C21/aav_range.log" 2>&1; echo "range rc=$?" >> "$LOG"; tail -3 "$C21/aav_range.log" >> "$LOG"
python3 -u "$C14/probe_cond.py" 18093 "$C21/aav_cond.json" > "$C21/aav_cond.log" 2>&1; echo "cond rc=$?" >> "$LOG"
python3 -u "$C14/probe_cond2.py" 18093 "$C21/aav_cond2.json" > "$C21/aav_cond2.log" 2>&1; echo "cond2 rc=$?" >> "$LOG"
kill "$QPID" 2>/dev/null
sleep 1
cd "$HOME/workspace/ocaml-nginx/slanginx" || exit 99
mkdir -p logs
cp "$C21/slanginx-AA-watch" ./slanginx; bash scripts/acceptance.sh > "$C21/aav_acceptance.log" 2>&1; echo "acceptance rc=$?" >> "$LOG"; grep -c "^PASS" "$C21/aav_acceptance.log" >> "$LOG"; grep "^FAIL" "$C21/aav_acceptance.log" >> "$LOG" 2>&1
cd "$SCI" || exit 99
echo "test_sci start $(date +%T)" >> "$LOG"
TMPDIR=$HOME/workspace/tmpdir ./_build/default/test/test_sci.exe > "$C21/aav_test_sci.log" 2>&1; echo "test_sci rc=$?" >> "$LOG"; tail -2 "$C21/aav_test_sci.log" >> "$LOG"
echo "AA_VERIFY DONE $(date +%T)" >> "$LOG"
