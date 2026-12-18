#!/bin/bash
set -u
SCI=$HOME/workspace/ocaml-nginx/ocaml-sci
CELL=$SCI/test/nginx-cell18
CELL17=$SCI/test/nginx-cell17
CELL16=$SCI/test/nginx-cell16
CELL14=$SCI/test/nginx-cell14
CELL11=$SCI/test/nginx-cell11
CELL8=$SCI/test/nginx-cell8
RUN=$HOME/workspace/ocaml-nginx/cell8-run
export PATH=$HOME/.opam/5.3.0/bin:$PATH
export SA_STD_PATH=$HOME/workspace/ocaml-nginx/sci-ref
export TMPDIR=$HOME/workspace/tmpdir
mkdir -p "$TMPDIR"
LOG=$CELL/x_verify5.log
echo "X verify start $(date +%T) memavail_kb=$(grep MemAvailable /proc/meminfo | awk '{print $2}')" > "$LOG"
md5sum "$CELL/slanginx-X5" >> "$LOG" 2>&1
QPID=$(cat "$CELL/ours.pid")
echo "server pid $QPID" >> "$LOG"
# X differential summary (already run, record)
echo "x: $(tail -1 $CELL/x_diff6.txt)" >> "$LOG"; echo "x2: $(tail -1 $CELL/x2_diff6.txt)" >> "$LOG"; for f in x3 x4 x5; do echo "$f: $(tail -1 $CELL/${f}_diff6.txt)" >> "$LOG"; done
# W regression: probe_w/w2 vs GT json from cell17
python3 "$CELL17/probe_w.py" 18093 "$CELL/xreg_w.json" > "$CELL/xreg_w.log" 2>&1; echo "probe_w rc=$?" >> "$LOG"
python3 "$CELL17/diff_w.py" "$CELL17/w_gt.json" "$CELL/xreg_w.json" > "$CELL/xreg_wdiff.txt" 2>&1; tail -1 "$CELL/xreg_wdiff.txt" >> "$LOG"
python3 "$CELL17/probe_w2.py" 18093 "$CELL/xreg_w2.json" > "$CELL/xreg_w2.log" 2>&1; echo "probe_w2 rc=$?" >> "$LOG"
python3 "$CELL17/diff_w.py" "$CELL17/w2_gt.json" "$CELL/xreg_w2.json" > "$CELL/xreg_w2diff.txt" 2>&1; tail -1 "$CELL/xreg_w2diff.txt" >> "$LOG"
# V regression
for v in v v2 v3 v4 v5 v6; do
  python3 "$CELL16/probe_$v.py" 18093 "$CELL/xreg_$v.json" > "$CELL/xreg_$v.log" 2>&1; echo "probe_$v rc=$?" >> "$LOG"
done
python3 "$CELL16/diff_v.py" "$CELL/xreg_v.json" "$CELL/xreg_v2.json" "$CELL/xreg_v3.json" "$CELL/xreg_v4.json" "$CELL/xreg_v5.json" > "$CELL/xreg_diffv.txt" 2>&1; echo "diff_v rc=$?" >> "$LOG"; tail -3 "$CELL/xreg_diffv.txt" >> "$LOG"
# S regression
python3 "$CELL14/probe_cond.py" 18093 "$CELL/xreg_cond.json" > "$CELL/xreg_cond.log" 2>&1; echo "probe_cond rc=$?" >> "$LOG"
python3 "$CELL14/probe_cond2.py" 18093 "$CELL/xreg_cond2.json" > "$CELL/xreg_cond2.log" 2>&1; echo "probe_cond2 rc=$?" >> "$LOG"
python3 "$CELL14/probe_s_fix.py" 18093 "$CELL/xreg_sfix.json" > "$CELL/xreg_sfix.log" 2>&1; echo "probe_s_fix rc=$?" >> "$LOG"
python3 - "$CELL14/s_probe_gt.json" "$CELL/xreg_cond.json" >> "$LOG" 2>&1 <<'PYEOF'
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
# churn / slowhead
python3 "$CELL11/churn_repro.py" 18093 "$QPID" 4000 "$CELL/xv_churn1.json" > "$CELL/xv_churn1.log" 2>&1; echo "churn1 rc=$?" >> "$LOG"; tail -1 "$CELL/xv_churn1.log" >> "$LOG"
python3 "$CELL11/churn_repro.py" 18093 "$QPID" 4000 "$CELL/xv_churn2.json" > "$CELL/xv_churn2.log" 2>&1; echo "churn2 rc=$?" >> "$LOG"; tail -1 "$CELL/xv_churn2.log" >> "$LOG"
python3 "$CELL11/slowhead_probe.py" 18093 8 "$CELL/xv_slowhead.json" > "$CELL/xv_slowhead.log" 2>&1; echo "slowhead rc=$?" >> "$LOG"; cat "$CELL/xv_slowhead.json" >> "$LOG" 2>&1
kill "$QPID" 2>/dev/null; sleep 2
cp "$HOME/workspace/ocaml-nginx/slanginx/slanginx" "$CELL/slanginx.preX" 2>/dev/null
cp "$CELL/slanginx-X5" "$HOME/workspace/ocaml-nginx/slanginx/slanginx"
cd "$HOME/workspace/ocaml-nginx/slanginx" && bash scripts/acceptance.sh > "$CELL/xv_acceptance.log" 2>&1; echo "acceptance rc=$?" >> "$LOG"; grep -c "^PASS" "$CELL/xv_acceptance.log" >> "$LOG"; grep "^FAIL" "$CELL/xv_acceptance.log" >> "$LOG" 2>&1
cp "$CELL/slanginx.preX" "$HOME/workspace/ocaml-nginx/slanginx/slanginx" 2>/dev/null
cd "$SCI" || exit 99
echo "test_sci start $(date +%T)" >> "$LOG"
TMPDIR=$HOME/workspace/tmpdir ./_build/default/test/test_sci.exe > "$CELL/xv_test_sci.log" 2>&1; echo "test_sci rc=$?" >> "$LOG"; tail -2 "$CELL/xv_test_sci.log" >> "$LOG"
cp "$RUN/slanginx-ours-cell8" "$RUN/slanginx-ours-cell8.preX" 2>/dev/null
cp "$CELL/slanginx-X5" "$RUN/slanginx-ours-cell8"
cd "$CELL8" || exit 99
python3 run_gtdiff8.py > "$CELL/xv_gtdiff.log" 2>&1; echo "gtdiff rc=$?" >> "$LOG"; grep -c PASS "$CELL/xv_gtdiff.log" >> "$LOG"; grep FAIL "$CELL/xv_gtdiff.log" >> "$LOG" 2>&1
python3 probe_silent.py > "$CELL/xv_silent.log" 2>&1; echo "silent rc=$?" >> "$LOG"; grep SILENT "$CELL/xv_silent.log" >> "$LOG"
OURS_BIN="$RUN/slanginx-ours-cell8" DUR=30 python3 w1recB_stallrepro.py > "$CELL/xv_stallrepro.log" 2>&1; echo "stallrepro rc=$?" >> "$LOG"; tail -2 "$CELL/xv_stallrepro.log" >> "$LOG"
python3 repro_counter.py ours > "$CELL/xv_counter_ours.log" 2>&1; echo "counter ours rc=$?" >> "$LOG"; grep COUNTER "$CELL/xv_counter_ours.log" >> "$LOG"
cp "$RUN/slanginx-ours-cell8.preX" "$RUN/slanginx-ours-cell8" 2>/dev/null
echo "X verify DONE $(date +%T)" >> "$LOG"
