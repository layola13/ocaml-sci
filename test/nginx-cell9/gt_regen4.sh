#!/bin/bash
set -u
W=/media/vdb/xiaohuoji-work/nginx-cell9-gt
SA=/media/vdb/xiaohuoji-work/sci-gtbuild/zig-out/bin/sa
export SA_STD_PATH=/media/vdb/xiaohuoji-work/sci
export SA_PLUGIN_DEV=1
export PATH=/media/vdb/xiaohuoji-work/zig0170/zig-x86_64-linux-0.17.0:$PATH
cd "$W/slanginx-repo" || exit 99
echo "GTN4 start $(date +%T)"
rm -f slanginx slanginx_cgu_*.o
$SA build src/main.sla -o slanginx > ../gtn4_build.log 2>&1; echo "GTN4 build rc=$?"
tail -4 ../gtn4_build.log
ls -l slanginx 2>/dev/null
cp src/main.sa ../slanginx-N.sa
md5sum ../slanginx-N.sa src/main.sa
grep -c "^@" ../slanginx-N.sa
$SA check ../slanginx-N.sa > ../gtn4_sacheck.log 2>&1; echo "GTN4 sa check rc=$?"
tail -2 ../gtn4_sacheck.log
echo "--- acceptance ---"
mkdir -p logs
bash scripts/acceptance.sh > ../gtn4_acceptance.log 2>&1; echo "GTN4 acceptance rc=$?"
grep -c "^PASS" ../gtn4_acceptance.log; grep "^FAIL" ../gtn4_acceptance.log | head -5
echo "--- dir301 probe ---"
cd "$W/fixture" || exit 99
SLANGINX_CONFIG=gt.toml setsid nohup "$W/slanginx-repo/slanginx" > "$W/gtn4_server.log" 2>&1 &
echo $! > "$W/gtn4_server.pid"
sleep 3
python3 "$W/probe_dir301.py" 18092 gtN > "$W/gtn4_probe.log" 2>&1
echo "GTN4 probe rc=$?"
kill "$(cat "$W/gtn4_server.pid")" 2>/dev/null
cat "$W/gtn4_probe.log"
echo "GTN4 DONE $(date +%T)"
