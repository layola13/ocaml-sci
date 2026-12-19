#!/bin/bash
set -u
SCI=$HOME/workspace/ocaml-nginx/ocaml-sci
C23=$SCI/test/nginx-cell23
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
LOG=$C23/ac_verify.log
echo "ACV start $(date +%T) memavail_kb=$(grep MemAvailable /proc/meminfo | awk '{print $2}')" > "$LOG"
md5sum "$C23/slanginx-AC" "$C23/slanginx-AC.sa" >> "$LOG" 2>&1
cp "$RUN/slanginx-ours-cell8" "$RUN/slanginx-ours-cell8.preAC" 2>/dev/null
cp "$C23/slanginx-AC" "$RUN/slanginx-ours-cell8"
cd "$FIX" || exit 99
SLANGINX_CONFIG=ours.toml setsid nohup "$C23/slanginx-AC" > "$C23/acv_server.log" 2>&1 &
sleep 3
QPID=$(ss -tlnp 2>/dev/null | grep 18093 | grep -o 'pid=[0-9]*' | head -1 | cut -d= -f2)
echo "server pid=$QPID" >> "$LOG"
for n in t t2 t3 t4 t5; do python3 -u "$C15/probe_$n.py" 18093 "$C23/acv_${n}_ours.json" > "$C23/acv_${n}.log" 2>&1; echo "probe_$n rc=$?" >> "$LOG"; done
python3 - > "$C23/acv_tdiff.txt" 2>&1 <<'PYEOF'
import json
C15='/home/hatch/workspace/ocaml-nginx/ocaml-sci/test/nginx-cell15/'
C23='/home/hatch/workspace/ocaml-nginx/ocaml-sci/test/nginx-cell23/'
def locpath(loc):
    if not loc: return None
    rest=loc.split('://',1)[-1]
    return '/'+rest.split('/',1)[-1] if '/' in rest else rest
for n in ['t','t2','t3','t4','t5']:
    gf = C23+'t3_gt2.json' if n=='t3' else C15+n+'_gt_nginx.json'
    g={r['case']:r for r in json.load(open(gf))}
    o={r['case']:r for r in json.load(open(C23+'acv_'+n+'_ours.json'))}
    d=0
    for k in g:
        gv=(g[k].get('code'), locpath(g[k].get('location')), g[k].get('content_length'), g[k].get('body_len'))
        ov=(o[k].get('code'), locpath(o[k].get('location')), o[k].get('content_length'), o[k].get('body_len')) if k in o else None
        if gv!=ov:
            d+=1; print('DIFF',n,k,gv,ov)
    print(n,'total',len(g),'diffs',d)
PYEOF
cat "$C23/acv_tdiff.txt" >> "$LOG"
python3 -u "$C12/probe_range.py" 18093 > "$C23/acv_range.log" 2>&1; echo "range rc=$?" >> "$LOG"; tail -2 "$C23/acv_range.log" >> "$LOG"
python3 -u "$C14/probe_cond.py" 18093 "$C23/acv_cond.json" > "$C23/acv_cond.log" 2>&1; echo "cond rc=$?" >> "$LOG"
python3 -u "$C14/probe_cond2.py" 18093 "$C23/acv_cond2.json" > "$C23/acv_cond2.log" 2>&1; echo "cond2 rc=$?" >> "$LOG"
python3 -u "$C14/probe_s_fix.py" 18093 "$C23/acv_sfix.json" > "$C23/acv_sfix.log" 2>&1; echo "sfix rc=$?" >> "$LOG"
python3 "$C11/churn_repro.py" 18093 "$QPID" 4000 "$C23/acv_churn1.json" > "$C23/acv_churn1.log" 2>&1; echo "churn1 rc=$?" >> "$LOG"; tail -1 "$C23/acv_churn1.log" >> "$LOG"
python3 "$C11/churn_repro.py" 18093 "$QPID" 4000 "$C23/acv_churn2.json" > "$C23/acv_churn2.log" 2>&1; echo "churn2 rc=$?" >> "$LOG"; tail -1 "$C23/acv_churn2.log" >> "$LOG"
python3 "$C11/slowhead_probe.py" 18093 8 "$C23/acv_slowhead.json" > "$C23/acv_slowhead.log" 2>&1; echo "slowhead rc=$?" >> "$LOG"; grep -o '"slow_outcomes": \[[^]]*\]' "$C23/acv_slowhead.json" >> "$LOG" 2>&1
kill "$QPID" 2>/dev/null; sleep 2
cd "$HOME/workspace/ocaml-nginx/slanginx" || exit 99
mkdir -p logs
cp "$C23/slanginx-AC" ./slanginx; bash scripts/acceptance.sh > "$C23/acv_acceptance.log" 2>&1; echo "acceptance rc=$?" >> "$LOG"; grep -c "^PASS" "$C23/acv_acceptance.log" >> "$LOG"; grep "^FAIL" "$C23/acv_acceptance.log" >> "$LOG" 2>&1
cd "$SCI" || exit 99
echo "test_sci start $(date +%T)" >> "$LOG"
TMPDIR=$HOME/workspace/tmpdir ./_build/default/test/test_sci.exe > "$C23/acv_test_sci.log" 2>&1; echo "test_sci rc=$?" >> "$LOG"; tail -2 "$C23/acv_test_sci.log" >> "$LOG"
cd "$C8" || exit 99
python3 run_gtdiff8.py > "$C23/acv_gtdiff.log" 2>&1; echo "gtdiff rc=$?" >> "$LOG"; grep -c PASS "$C23/acv_gtdiff.log" >> "$LOG"; grep FAIL "$C23/acv_gtdiff.log" >> "$LOG" 2>&1
python3 probe_silent.py > "$C23/acv_silent.log" 2>&1; echo "silent rc=$?" >> "$LOG"; grep SILENT "$C23/acv_silent.log" >> "$LOG"
OURS_BIN="$RUN/slanginx-ours-cell8" DUR=30 python3 w1recB_stallrepro.py > "$C23/acv_stallrepro.log" 2>&1; echo "stallrepro rc=$?" >> "$LOG"; tail -2 "$C23/acv_stallrepro.log" >> "$LOG"
python3 repro_counter.py ours > "$C23/acv_counter_ours.log" 2>&1; echo "counter ours rc=$?" >> "$LOG"; grep COUNTER "$C23/acv_counter_ours.log" >> "$LOG"
python3 repro_counter.py gt > "$C23/acv_counter_gt.log" 2>&1; echo "counter gt rc=$?" >> "$LOG"; grep COUNTER "$C23/acv_counter_gt.log" >> "$LOG"
cp "$RUN/slanginx-ours-cell8.preAC" "$RUN/slanginx-ours-cell8" 2>/dev/null
echo "ACV DONE $(date +%T)" >> "$LOG"
