#!/bin/bash
set -u
SCI=$HOME/workspace/ocaml-nginx/ocaml-sci
CELL=$SCI/test/nginx-cell17
CELL16=$SCI/test/nginx-cell16
CELL14=$SCI/test/nginx-cell14
CELL11=$SCI/test/nginx-cell11
CELL8=$SCI/test/nginx-cell8
RUN=$HOME/workspace/ocaml-nginx/cell8-run
export PATH=$HOME/.opam/5.3.0/bin:$PATH
export SA_STD_PATH=$HOME/workspace/ocaml-nginx/sci-ref
export TMPDIR=$HOME/workspace/tmpdir
mkdir -p "$TMPDIR"
LOG=$CELL/w_verify.log
echo "W verify start $(date +%T) memavail_kb=$(grep MemAvailable /proc/meminfo | awk '{print $2}')" > "$LOG"
md5sum "$CELL/slanginx-W" "$CELL/slanginx-W.sa" >> "$LOG" 2>&1
QPID=$(cat "$CELL/ours.pid")
echo "server pid $QPID" >> "$LOG"
# V regression: range probes against W server (cell17 fixture is a superset of cell16 www)
for v in v v2 v3 v4 v5 v6; do
  python3 "$CELL16/probe_$v.py" 18093 "$CELL/wreg_$v.json" > "$CELL/wreg_$v.log" 2>&1; echo "probe_$v rc=$?" >> "$LOG"
done
python3 "$CELL16/diff_v.py" "$CELL/wreg_v.json" "$CELL/wreg_v2.json" "$CELL/wreg_v3.json" "$CELL/wreg_v4.json" "$CELL/wreg_v5.json" > "$CELL/wreg_diffv.txt" 2>&1; echo "diff_v rc=$?" >> "$LOG"; tail -3 "$CELL/wreg_diffv.txt" >> "$LOG"
# S regression: conditional probes, compare status+body_len vs GT json
python3 "$CELL14/probe_cond.py" 18093 "$CELL/wreg_cond.json" > "$CELL/wreg_cond.log" 2>&1; echo "probe_cond rc=$?" >> "$LOG"
python3 "$CELL14/probe_cond2.py" 18093 "$CELL/wreg_cond2.json" > "$CELL/wreg_cond2.log" 2>&1; echo "probe_cond2 rc=$?" >> "$LOG"
python3 "$CELL14/probe_s_fix.py" 18093 "$CELL/wreg_sfix.json" > "$CELL/wreg_sfix.log" 2>&1; echo "probe_s_fix rc=$?" >> "$LOG"
python3 - "$CELL14/s_probe_gt.json" "$CELL/wreg_cond.json" >> "$LOG" 2>&1 <<'PYEOF'
import json,sys
def load(p):
    d=json.load(open(p))
    return d if isinstance(d,dict) else {r.get("case") or r.get("name"):r for r in d}
g=load(sys.argv[1]); o=load(sys.argv[2])
bad=0
for k in g:
    if k not in o: print("cond missing",k); bad+=1; continue
    gs=str(g[k].get("status","")).split(" ")[1] if " " in str(g[k].get("status","")) else g[k].get("status")
    os_=str(o[k].get("status","")).split(" ")[1] if " " in str(o[k].get("status","")) else o[k].get("status")
    if gs!=os_ or g[k].get("body_len")!=o[k].get("body_len"):
        print("cond DIFF",k,gs,os_,g[k].get("body_len"),o[k].get("body_len")); bad+=1
print("cond compared",len(g),"bad",bad)
PYEOF
python3 "$CELL11/churn_repro.py" 18093 "$QPID" 4000 "$CELL/wv_churn1.json" > "$CELL/wv_churn1.log" 2>&1; echo "churn1 rc=$?" >> "$LOG"; tail -1 "$CELL/wv_churn1.log" >> "$LOG"
python3 "$CELL11/churn_repro.py" 18093 "$QPID" 4000 "$CELL/wv_churn2.json" > "$CELL/wv_churn2.log" 2>&1; echo "churn2 rc=$?" >> "$LOG"; tail -1 "$CELL/wv_churn2.log" >> "$LOG"
python3 "$CELL11/slowhead_probe.py" 18093 8 "$CELL/wv_slowhead.json" > "$CELL/wv_slowhead.log" 2>&1; echo "slowhead rc=$?" >> "$LOG"; cat "$CELL/wv_slowhead.json" >> "$LOG" 2>&1
kill "$QPID" 2>/dev/null; sleep 2
cp "$HOME/workspace/ocaml-nginx/slanginx/slanginx" "$CELL/slanginx.preW" 2>/dev/null
cp "$CELL/slanginx-W" "$HOME/workspace/ocaml-nginx/slanginx/slanginx"
cd "$HOME/workspace/ocaml-nginx/slanginx" && bash scripts/acceptance.sh > "$CELL/wv_acceptance.log" 2>&1; echo "acceptance rc=$?" >> "$LOG"; grep -c "^PASS" "$CELL/wv_acceptance.log" >> "$LOG"; grep "^FAIL" "$CELL/wv_acceptance.log" >> "$LOG" 2>&1
cp "$CELL/slanginx.preW" "$HOME/workspace/ocaml-nginx/slanginx/slanginx" 2>/dev/null
cd "$SCI" || exit 99
echo "test_sci start $(date +%T)" >> "$LOG"
TMPDIR=$HOME/workspace/tmpdir ./_build/default/test/test_sci.exe > "$CELL/wv_test_sci.log" 2>&1; echo "test_sci rc=$?" >> "$LOG"; tail -2 "$CELL/wv_test_sci.log" >> "$LOG"
cp "$RUN/slanginx-ours-cell8" "$RUN/slanginx-ours-cell8.preW" 2>/dev/null
cp "$CELL/slanginx-W" "$RUN/slanginx-ours-cell8"
cd "$CELL8" || exit 99
python3 run_gtdiff8.py > "$CELL/wv_gtdiff.log" 2>&1; echo "gtdiff rc=$?" >> "$LOG"; grep -c PASS "$CELL/wv_gtdiff.log" >> "$LOG"; grep FAIL "$CELL/wv_gtdiff.log" >> "$LOG" 2>&1
python3 probe_silent.py > "$CELL/wv_silent.log" 2>&1; echo "silent rc=$?" >> "$LOG"; grep SILENT "$CELL/wv_silent.log" >> "$LOG"
OURS_BIN="$RUN/slanginx-ours-cell8" DUR=30 python3 w1recB_stallrepro.py > "$CELL/wv_stallrepro.log" 2>&1; echo "stallrepro rc=$?" >> "$LOG"; tail -2 "$CELL/wv_stallrepro.log" >> "$LOG"
python3 repro_counter.py ours > "$CELL/wv_counter_ours.log" 2>&1; echo "counter ours rc=$?" >> "$LOG"; grep COUNTER "$CELL/wv_counter_ours.log" >> "$LOG"
python3 repro_counter.py gt > "$CELL/wv_counter_gt.log" 2>&1; echo "counter gt rc=$?" >> "$LOG"; grep COUNTER "$CELL/wv_counter_gt.log" >> "$LOG"
cp "$RUN/slanginx-ours-cell8.preW" "$RUN/slanginx-ours-cell8" 2>/dev/null
echo "W verify DONE $(date +%T)" >> "$LOG"
