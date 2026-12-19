#!/bin/bash
set -u
SCI=$HOME/workspace/ocaml-nginx/ocaml-sci
C25=$SCI/test/nginx-cell25
C15=$SCI/test/nginx-cell15
C14=$SCI/test/nginx-cell14
C12=$SCI/test/nginx-cell12
C11=$SCI/test/nginx-cell11
FIX=$SCI/test/nginx-cell10/fixture
RUN=$HOME/workspace/ocaml-nginx/cell8-run
export PATH=$HOME/.opam/5.3.0/bin:$PATH
export SA_STD_PATH=$HOME/workspace/ocaml-nginx/sci-ref
export TMPDIR=$HOME/workspace/tmpdir
LOG=$C25/ae_rerun.log
echo "RERUN start $(date +%T)" > "$LOG"
ss -ltnp 2>/dev/null | grep 18093 >> "$LOG" 2>&1
cp "$RUN/slanginx-ours-cell8" "$RUN/slanginx-ours-cell8.preAE" 2>/dev/null
cp "$C25/slanginx-AE" "$RUN/slanginx-ours-cell8"
cd "$FIX" || exit 99
SLANGINX_CONFIG=ours.toml setsid nohup "$C25/slanginx-AE" > "$C25/ae_server_rerun.log" 2>&1 & echo $! > "$C25/ae_server_rerun.pid"
sleep 3
QPID=$(cat "$C25/ae_server_rerun.pid")
ss -ltnp 2>/dev/null | grep 18093 >> "$LOG" 2>&1
for n in t t2 t3 t4 t5; do python3 -u "$C15/probe_$n.py" 18093 "$C25/ae_${n}_ours2.json" > "$C25/ae_${n}2.log" 2>&1; echo "probe_$n rc=$?" >> "$LOG"; done
for n in t t2 t3 t4 t5; do python3 - "$C15/${n}_gt_nginx.json" "$C25/ae_${n}_ours2.json" > "$C25/ae_${n}_diff2.txt" 2>&1 <<'PYEOF'
import json,sys
g={r["name"]:r for r in json.load(open(sys.argv[1]))}
o={r["name"]:r for r in json.load(open(sys.argv[2]))}
d=0
for k in g:
    gs=[h["status"] for h in g[k]["heads"]]; os_=[h["status"] for h in o[k]["heads"]] if k in o else []
    if gs!=os_: d+=1; print("DIFF",k,gs,os_)
print("total",len(g),"status-diffs",d)
PYEOF
tail -1 "$C25/ae_${n}_diff2.txt" >> "$LOG"; done
python3 -u "$C12/probe_range.py" 18093 > "$C25/ae_range2.log" 2>&1; echo "range rc=$?" >> "$LOG"; tail -2 "$C25/ae_range2.log" >> "$LOG"
python3 -u "$C14/probe_cond.py" 18093 "$C25/ae_cond_2.json" > "$C25/ae_cond2run.log" 2>&1; echo "cond rc=$?" >> "$LOG"
python3 -u "$C14/probe_cond2.py" 18093 "$C25/ae_cond2_2.json" > "$C25/ae_cond2run2.log" 2>&1; echo "cond2 rc=$?" >> "$LOG"
python3 -u "$C14/probe_s_fix.py" 18093 "$C25/ae_sfix2.json" > "$C25/ae_sfix2.log" 2>&1; echo "sfix rc=$?" >> "$LOG"
python3 "$C11/churn_repro.py" 18093 "$QPID" 4000 "$C25/ae_churn1_2.json" > "$C25/ae_churn1_2.log" 2>&1; echo "churn1 rc=$?" >> "$LOG"; tail -1 "$C25/ae_churn1_2.log" >> "$LOG"
python3 "$C11/churn_repro.py" 18093 "$QPID" 4000 "$C25/ae_churn2_2.json" > "$C25/ae_churn2_2.log" 2>&1; echo "churn2 rc=$?" >> "$LOG"; tail -1 "$C25/ae_churn2_2.log" >> "$LOG"
python3 "$C11/slowhead_probe.py" 18093 8 "$C25/ae_slowhead2.json" > "$C25/ae_slowhead2.log" 2>&1; echo "slowhead rc=$?" >> "$LOG"; cat "$C25/ae_slowhead2.json" >> "$LOG" 2>&1
kill "$QPID" 2>/dev/null
sleep 1
cd "$HOME/workspace/ocaml-nginx/slanginx" || exit 99
cp "$C25/slanginx-AE" ./slanginx; bash scripts/acceptance.sh > "$C25/ae_acceptance2.log" 2>&1; echo "acceptance rc=$?" >> "$LOG"; grep -c "^PASS" "$C25/ae_acceptance2.log" >> "$LOG"; grep "^FAIL" "$C25/ae_acceptance2.log" >> "$LOG" 2>&1
cp "$RUN/slanginx-ours-cell8.preAE" "$RUN/slanginx-ours-cell8" 2>/dev/null
echo "RERUN DONE $(date +%T)" >> "$LOG"
