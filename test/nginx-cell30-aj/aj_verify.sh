#!/bin/bash
set -u
SCI=$HOME/workspace/ocaml-nginx/ocaml-sci
C27=$SCI/test/nginx-cell30-aj
C29=$SCI/test/nginx-cell30-aj
C15=$SCI/test/nginx-cell15
C14=$SCI/test/nginx-cell14
C12=$SCI/test/nginx-cell12
C11=$SCI/test/nginx-cell11
C8=$SCI/test/nginx-cell8
FIX=$SCI/test/nginx-cell10/fixture
RUN=$HOME/workspace/ocaml-nginx/cell8-run
export PATH=$HOME/.opam/5.3.0/bin:$PATH
export SA_STD_PATH=$HOME/workspace/ocaml-nginx/sci-ref
export TMPDIR=$HOME/workspace/tmpdir
mkdir -p "$TMPDIR" "$FIX/logs"
LOG=$C29/aj_verify.log
echo "XV start $(date +%T) memavail_kb=$(grep MemAvailable /proc/meminfo | awk '{print $2}')" > "$LOG"
md5sum "$C29/slanginx-AJ" "$C29/slanginx-AJ.sa" >> "$LOG" 2>&1
cp "$RUN/slanginx-ours-cell8" "$RUN/slanginx-ours-cell8.preX" 2>/dev/null
cp "$C29/slanginx-AJ" "$RUN/slanginx-ours-cell8"
cd "$FIX" || exit 99
SLANGINX_CONFIG=ours.toml setsid nohup "$C29/slanginx-AJ" > "$C27/ajv_server.log" 2>&1 & echo $! > "$C27/ajv_server.pid"
sleep 3
QPID=$(cat "$C27/ajv_server.pid")
for n in t t2 t3 t4 t5; do python3 -u "$C15/probe_$n.py" 18093 "$C27/ajv_${n}_ours.json" > "$C27/ajv_${n}.log" 2>&1; echo "probe_$n rc=$?" >> "$LOG"; done
for n in t t2 t3 t4 t5; do python3 - "$C15/${n}_gt_nginx.json" "$C27/ajv_${n}_ours.json" > "$C27/ajv_${n}_diff.txt" 2>&1 <<'PYEOF'
import json,sys
g={r["name"]:r for r in json.load(open(sys.argv[1]))}
o={r["name"]:r for r in json.load(open(sys.argv[2]))}
d=0
for k in g:
    gs=[h["status"] for h in g[k]["heads"]]; os_=[h["status"] for h in o[k]["heads"]] if k in o else []
    if gs!=os_: d+=1; print("DIFF",k,gs,os_)
print("total",len(g),"status-diffs",d)
PYEOF
tail -1 "$C27/ajv_${n}_diff.txt" >> "$LOG"; done
python3 -u "$C12/probe_range.py" 18093 > "$C27/ajv_range.log" 2>&1; echo "range rc=$?" >> "$LOG"; tail -2 "$C27/ajv_range.log" >> "$LOG"
python3 -u "$C14/probe_cond.py" 18093 "$C27/ajv_cond.json" > "$C27/ajv_cond.log" 2>&1; echo "cond rc=$?" >> "$LOG"
python3 -u "$C14/probe_cond2.py" 18093 "$C27/ajv_cond2.json" > "$C27/ajv_cond2.log" 2>&1; echo "cond2 rc=$?" >> "$LOG"
python3 -u "$C14/probe_s_fix.py" 18093 "$C27/ajv_sfix.json" > "$C27/ajv_sfix.log" 2>&1; echo "sfix rc=$?" >> "$LOG"
python3 "$C11/churn_repro.py" 18093 "$QPID" 4000 "$C27/ajv_churn1.json" > "$C27/ajv_churn1.log" 2>&1; echo "churn1 rc=$?" >> "$LOG"; tail -1 "$C27/ajv_churn1.log" >> "$LOG"
python3 "$C11/churn_repro.py" 18093 "$QPID" 4000 "$C27/ajv_churn2.json" > "$C27/ajv_churn2.log" 2>&1; echo "churn2 rc=$?" >> "$LOG"; tail -1 "$C27/ajv_churn2.log" >> "$LOG"
python3 "$C11/slowhead_probe.py" 18093 8 "$C27/ajv_slowhead.json" > "$C27/ajv_slowhead.log" 2>&1; echo "slowhead rc=$?" >> "$LOG"; cat "$C27/ajv_slowhead.json" >> "$LOG" 2>&1
kill "$QPID" 2>/dev/null
cd "$HOME/workspace/ocaml-nginx/slanginx" || exit 99
mkdir -p logs
cp "$C29/slanginx-AJ" ./slanginx; bash scripts/acceptance.sh > "$C27/ajv_acceptance.log" 2>&1; echo "acceptance rc=$?" >> "$LOG"; grep -c "^PASS" "$C27/ajv_acceptance.log" >> "$LOG"; grep "^FAIL" "$C27/ajv_acceptance.log" >> "$LOG" 2>&1
cd "$SCI" || exit 99
echo "test_sci start $(date +%T)" >> "$LOG"
TMPDIR=$HOME/workspace/tmpdir ./_build/default/test/test_sci.exe > "$C27/ajv_test_sci.log" 2>&1; echo "test_sci rc=$?" >> "$LOG"; tail -2 "$C27/ajv_test_sci.log" >> "$LOG"
cd "$C8" || exit 99
python3 run_gtdiff8.py > "$C27/ajv_gtdiff.log" 2>&1; echo "gtdiff rc=$?" >> "$LOG"; grep -c PASS "$C27/ajv_gtdiff.log" >> "$LOG"; grep FAIL "$C27/ajv_gtdiff.log" >> "$LOG" 2>&1
python3 probe_silent.py > "$C27/ajv_silent.log" 2>&1; echo "silent rc=$?" >> "$LOG"; grep SILENT "$C27/ajv_silent.log" >> "$LOG"
OURS_BIN="$RUN/slanginx-ours-cell8" DUR=30 python3 w1recB_stallrepro.py > "$C27/ajv_stallrepro.log" 2>&1; echo "stallrepro rc=$?" >> "$LOG"; tail -2 "$C27/ajv_stallrepro.log" >> "$LOG"
python3 repro_counter.py ours > "$C27/ajv_counter_ours.log" 2>&1; echo "counter ours rc=$?" >> "$LOG"; grep COUNTER "$C27/ajv_counter_ours.log" >> "$LOG"
python3 repro_counter.py gt > "$C27/ajv_counter_gt.log" 2>&1; echo "counter gt rc=$?" >> "$LOG"; grep COUNTER "$C27/ajv_counter_gt.log" >> "$LOG"
cp "$RUN/slanginx-ours-cell8.preX" "$RUN/slanginx-ours-cell8" 2>/dev/null
echo "XV DONE $(date +%T)" >> "$LOG"
