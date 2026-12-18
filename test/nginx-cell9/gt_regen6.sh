#!/bin/bash
set -u
W=/media/vdb/xiaohuoji-work/nginx-cell9-gt
SA=/media/vdb/xiaohuoji-work/sci-gtbuild/zig-out/bin/sa
export SA_STD_PATH=/media/vdb/xiaohuoji-work/sci
export PATH=/media/vdb/xiaohuoji-work/zig0170/zig-x86_64-linux-0.17.0:$PATH
cd "$W/slanginx-repo" || exit 99
echo "GTN6 start $(date +%T)"
rm -f slanginx slanginx_cgu_*.o
$SA build ../slanginx-N.sa -o slanginx -P @dev > ../gtn6_build.log 2>&1; echo "GTN6 buildP rc=$?"
tail -4 ../gtn6_build.log
if [ ! -x slanginx ]; then
  $SA build ../slanginx-N.sa -o slanginx --allow-env --allow-net --allow-read --allow-write --allow-run > ../gtn6_build2.log 2>&1; echo "GTN6 buildAllow rc=$?"
  tail -4 ../gtn6_build2.log
fi
ls -l slanginx 2>/dev/null
echo "--- smoke ---"
mkdir -p logs
timeout 5 ./slanginx > ../gtn6_smoke.log 2>&1 &
sleep 2
curl -s -o /dev/null -w "smoke hello %{http_code}\n" http://127.0.0.1:18090/hello.txt
curl -s -D - http://127.0.0.1:18090/sub -o /dev/null | head -8
curl -s -D - "http://127.0.0.1:18090/sub?x=1" -o /dev/null | head -8
pkill -f "slanginx-repo/slanginx" 2>/dev/null; sleep 1
head -5 ../gtn6_smoke.log
echo "--- acceptance ---"
bash scripts/acceptance.sh > ../gtn6_acceptance.log 2>&1; echo "GTN6 acceptance rc=$?"
grep -c "^PASS" ../gtn6_acceptance.log; grep "^FAIL" ../gtn6_acceptance.log | head -5
echo "--- dir301 probe ---"
cd "$W/fixture" || exit 99
SLANGINX_CONFIG=gt.toml setsid nohup "$W/slanginx-repo/slanginx" > "$W/gtn6_server.log" 2>&1 &
echo $! > "$W/gtn6_server.pid"
sleep 3
python3 "$W/probe_dir301.py" 18092 gtN > "$W/gtn6_probe.log" 2>&1
echo "GTN6 probe rc=$?"
kill "$(cat "$W/gtn6_server.pid")" 2>/dev/null
cat "$W/gtn6_probe.log"
echo "GTN6 DONE $(date +%T)"
