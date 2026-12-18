#!/bin/bash
set -u
W=/media/vdb/xiaohuoji-work/nginx-cell9-gt
SA=/media/vdb/xiaohuoji-work/sci-gtbuild/zig-out/bin/sa
export SA_STD_PATH=/media/vdb/xiaohuoji-work/sci
export SA_PLUGIN_DEV=1
export PATH=/media/vdb/xiaohuoji-work/zig0170/zig-x86_64-linux-0.17.0:$PATH
cd "$W/slanginx-repo" || exit 99
echo "GTN5 start $(date +%T)"
$SA build --help 2>&1 | grep -i "permission" | head -3
rm -f slanginx slanginx_cgu_*.o
$SA build src/main.sla -o slanginx -P @dev > ../gtn5_build.log 2>&1; echo "GTN5 build rc=$?"
tail -4 ../gtn5_build.log
ls -l slanginx 2>/dev/null
echo "--- smoke ---"
mkdir -p logs
timeout 4 ./slanginx > ../gtn5_smoke.log 2>&1 &
sleep 2
curl -s -o /dev/null -w "smoke hello %{http_code}\n" http://127.0.0.1:18090/hello.txt
curl -s -D - http://127.0.0.1:18090/sub -o /dev/null | head -8
pkill -f "slanginx-repo/slanginx" 2>/dev/null; sleep 1
cat ../gtn5_smoke.log | head -5
echo "--- acceptance ---"
bash scripts/acceptance.sh > ../gtn5_acceptance.log 2>&1; echo "GTN5 acceptance rc=$?"
grep -c "^PASS" ../gtn5_acceptance.log; grep "^FAIL" ../gtn5_acceptance.log | head -5
echo "--- dir301 probe ---"
cd "$W/fixture" || exit 99
SLANGINX_CONFIG=gt.toml setsid nohup "$W/slanginx-repo/slanginx" > "$W/gtn5_server.log" 2>&1 &
echo $! > "$W/gtn5_server.pid"
sleep 3
python3 "$W/probe_dir301.py" 18092 gtN > "$W/gtn5_probe.log" 2>&1
echo "GTN5 probe rc=$?"
kill "$(cat "$W/gtn5_server.pid")" 2>/dev/null
cat "$W/gtn5_probe.log"
echo "GTN5 DONE $(date +%T)"
