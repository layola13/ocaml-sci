#!/bin/bash
set -u
W=/media/vdb/xiaohuoji-work/nginx-cell9-gt
export SA_POLICY_JSON='{"permissions":{"net":{"mode":"allow"},"fs":{"mode":"allow"},"env":{"mode":"allow"},"run":{"mode":"allow"},"time":{"mode":"allow"},"random":{"mode":"allow"}}}'
cd "$W/slanginx-repo" || exit 99
echo "GTN9 start $(date +%T)"
ls -l slanginx
echo "--- smoke ---"
mkdir -p logs
timeout 5 ./slanginx > ../gtn9_smoke.log 2>&1 &
sleep 2
curl -s -o /dev/null -w "smoke hello %{http_code}\n" http://127.0.0.1:18090/hello.txt
curl -s -D - http://127.0.0.1:18090/sub -o /dev/null | head -8
curl -s -D - "http://127.0.0.1:18090/sub?x=1" -o /dev/null | head -8
pkill -f "slanginx-repo/slanginx" 2>/dev/null; sleep 1
head -5 ../gtn9_smoke.log
echo "--- acceptance ---"
bash scripts/acceptance.sh > ../gtn9_acceptance.log 2>&1; echo "GTN9 acceptance rc=$?"
grep -c "^PASS" ../gtn9_acceptance.log; grep "^FAIL" ../gtn9_acceptance.log | head -5
echo "--- dir301 probe ---"
cd "$W/fixture" || exit 99
SLANGINX_CONFIG=gt.toml setsid nohup "$W/slanginx-repo/slanginx" > "$W/gtn9_server.log" 2>&1 &
echo $! > "$W/gtn9_server.pid"
sleep 3
python3 "$W/probe_dir301.py" 18092 gtN > "$W/gtn9_probe.log" 2>&1
echo "GTN9 probe rc=$?"
kill "$(cat "$W/gtn9_server.pid")" 2>/dev/null
cat "$W/gtn9_probe.log"
echo "GTN9 DONE $(date +%T)"
