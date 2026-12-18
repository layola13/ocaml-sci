#!/bin/bash
set -u
W=/media/vdb/xiaohuoji-work/nginx-cell9-gt
SA=/media/vdb/xiaohuoji-work/sci-gtbuild/zig-out/bin/sa
STD=/media/vdb/xiaohuoji-work/nginx-gt-baseline-62097/prefix2/lib/libsa_std.a
export SA_STD_PATH=/media/vdb/xiaohuoji-work/sci
export PATH=/media/vdb/xiaohuoji-work/zig0170/zig-x86_64-linux-0.17.0:$PATH
cd "$W/slanginx-repo" || exit 99
echo "GTN7 start $(date +%T)"
rm -f slanginx slanginx_cgu_*.o slanginx-N.o
$SA build-obj ../slanginx-N.sa -o slanginx-N.o > ../gtn7_obj.log 2>&1; echo "GTN7 obj rc=$?"
tail -3 ../gtn7_obj.log
ls -l *.o 2>/dev/null | head
echo "--- link ---"
cc -no-pie -fno-sanitize=all -O0 -Wl,--gc-sections slanginx_cgu_0.o "$STD" -licuuc -licudata slanginx_cgu_1.o slanginx_cgu_2.o slanginx_cgu_3.o /root/.local/share/sa_plugins/installed/sla/current/libsla.so -Wl,-rpath,/root/.local/share/sa_plugins/installed/sla/current -lpthread -lm -ldl -o slanginx > ../gtn7_link.log 2>&1; echo "GTN7 link rc=$?"
tail -5 ../gtn7_link.log
ls -l slanginx 2>/dev/null
echo "--- smoke ---"
mkdir -p logs
timeout 5 ./slanginx > ../gtn7_smoke.log 2>&1 &
sleep 2
curl -s -o /dev/null -w "smoke hello %{http_code}\n" http://127.0.0.1:18090/hello.txt
curl -s -D - http://127.0.0.1:18090/sub -o /dev/null | head -8
curl -s -D - "http://127.0.0.1:18090/sub?x=1" -o /dev/null | head -8
pkill -f "slanginx-repo/slanginx" 2>/dev/null; sleep 1
head -5 ../gtn7_smoke.log
echo "--- acceptance ---"
bash scripts/acceptance.sh > ../gtn7_acceptance.log 2>&1; echo "GTN7 acceptance rc=$?"
grep -c "^PASS" ../gtn7_acceptance.log; grep "^FAIL" ../gtn7_acceptance.log | head -5
echo "--- dir301 probe ---"
cd "$W/fixture" || exit 99
SLANGINX_CONFIG=gt.toml setsid nohup "$W/slanginx-repo/slanginx" > "$W/gtn7_server.log" 2>&1 &
echo $! > "$W/gtn7_server.pid"
sleep 3
python3 "$W/probe_dir301.py" 18092 gtN > "$W/gtn7_probe.log" 2>&1
echo "GTN7 probe rc=$?"
kill "$(cat "$W/gtn7_server.pid")" 2>/dev/null
cat "$W/gtn7_probe.log"
echo "GTN7 DONE $(date +%T)"
