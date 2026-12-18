#!/bin/bash
set -u
ROOT=$HOME/workspace/ocaml-nginx
SCI=$ROOT/ocaml-sci
CELL8=$SCI/test/nginx-cell8
RUN=$ROOT/cell8-run
export SA_STD_PATH=$ROOT/sci-ref
export TMPDIR=$ROOT/tmp-build
mkdir -p "$TMPDIR"
cd "$SCI" || exit 99

echo "CLKV probe start $(date +%T)"
/tmp/clock-probe; echo "CLKV probe rc=$?"

echo "CLKV test_sci start $(date +%T) load=$(cut -d' ' -f1-3 /proc/loadavg)"
timeout 900 ./_build/default/test/test_sci.exe > "$CELL8/w1recClock_test_sci.log" 2>&1
echo "CLKV test_sci rc=$? $(tail -n 3 "$CELL8/w1recClock_test_sci.log" | tr '\n' ' ')"

cp "$RUN/slanginx-ours-clock" "$RUN/slanginx-ours-cell8.clockbak"
cp "$RUN/slanginx-ours-cell8" "$RUN/slanginx-ours-cell8.hbak"
cp "$RUN/slanginx-ours-clock" "$RUN/slanginx-ours-cell8"

echo "CLKV acceptance start $(date +%T)"
cp "$RUN/slanginx-ours-clock" "$ROOT/slanginx/slanginx"
( cd "$ROOT/slanginx" && timeout 600 bash scripts/acceptance.sh ) > "$CELL8/w1recClock_acceptance.log" 2>&1
echo "CLKV acceptance rc=$? pass=$(grep -c '^PASS' "$CELL8/w1recClock_acceptance.log") fail=$(grep -c '^FAIL' "$CELL8/w1recClock_acceptance.log")"

echo "CLKV gtdiff start $(date +%T)"
( cd "$ROOT/slanginx" && setsid nohup ./slanginx > "$CELL8/w1recClock_gtdiff_server.log" 2>&1 & echo $! > /tmp/clock_gtdiff.pid )
sleep 2
( cd "$ROOT/slanginx" && timeout 300 python3 "$SCI/test/nginx-cell4/probe_gtdiff.py" ) > "$CELL8/w1recClock_gtdiff.log" 2>&1
echo "CLKV gtdiff rc=$? pass=$(grep -c 'PASS' "$CELL8/w1recClock_gtdiff.log") fail=$(grep -c 'FAIL' "$CELL8/w1recClock_gtdiff.log")"
kill "$(cat /tmp/clock_gtdiff.pid)" 2>/dev/null; sleep 1

cd "$CELL8" || exit 99
echo "CLKV silent start $(date +%T)"
timeout 300 python3 probe_silent.py ours gt > w1recClock_silent.log 2>&1
echo "CLKV silent rc=$? $(date +%T)"; tail -n 6 w1recClock_silent.log

echo "CLKV stallrepro start $(date +%T)"
timeout 300 python3 repro_stall.py ours > w1recClock_stallrepro.log 2>&1
echo "CLKV stallrepro rc=$? $(date +%T)"; tail -n 6 w1recClock_stallrepro.log

echo "CLKV counter start $(date +%T)"
timeout 300 python3 repro_counter.py ours > w1recClock_counter_ours.log 2>&1
echo "CLKV counter ours rc=$?"; tail -n 8 w1recClock_counter_ours.log
timeout 300 python3 repro_counter.py gt > w1recClock_counter_gt.log 2>&1
echo "CLKV counter gt rc=$?"; tail -n 8 w1recClock_counter_gt.log

cp "$RUN/slanginx-ours-cell8.hbak" "$RUN/slanginx-ours-cell8"
echo "CLKV price start $(date +%T) load=$(cut -d' ' -f1-3 /proc/loadavg)"
timeout 900 python3 w1recClock_price.py > w1recClock_price.log 2>&1
echo "CLKV price rc=$? $(date +%T)"; tail -n 12 w1recClock_price.log

echo "CLKV strace start $(date +%T)"
cp "$RUN/slanginx-ours-clock" "$RUN/slanginx-ours-cell8"
timeout 120 python3 - <<'PY' > w1recClock_strace.log 2>&1
import subprocess, sys, os
sys.path.insert(0, os.path.dirname(os.path.abspath("w1recClock_price.py")))
import bench_cell8 as B
from w1recC_price import fixed_workload
p = B.start_server("ours")
try:
    out = subprocess.run(["ss", "-tlnp"], capture_output=True, text=True).stdout
    spid = p.pid
    for line in out.splitlines():
        if f":{B.ARMS['ours']['port']}" in line and "pid=" in line:
            spid = int(line.split("pid=")[1].split(",")[0])
    print("serving pid", spid, flush=True)
    st = subprocess.Popen(["strace", "-f", "-p", str(spid), "-e", "trace=clock_gettime", "-c", "-o", "w1recClock_strace_c.txt"], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
    import time; time.sleep(1)
    r = fixed_workload(B.ARMS["ours"]["port"], 8, 3000)
    print("workload", r, flush=True)
    st.terminate(); st.wait(timeout=10)
finally:
    B.stop_server(p)
PY
echo "CLKV strace rc=$?"; cat w1recClock_strace_c.txt 2>/dev/null | tail -8
cp "$RUN/slanginx-ours-cell8.hbak" "$RUN/slanginx-ours-cell8"
echo "CLKV DONE $(date +%T)"
