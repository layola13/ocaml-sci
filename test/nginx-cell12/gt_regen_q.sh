#!/bin/bash
# Segment Q GT regen (cell9/10 sab-chain): sla check -> sab build ->
# disasm to slanginx-Q.sa -> sa build -> relink prefix2 std ->
# smoke, acceptance, range probe.
set -u
W=/media/vdb/xiaohuoji-work/nginx-cell12-gt
SA=/media/vdb/xiaohuoji-work/sci-gtbuild/zig-out/bin/sa
STD=/media/vdb/xiaohuoji-work/nginx-gt-baseline-62097/prefix2/lib/libsa_std.a
export SA_STD_PATH=/media/vdb/xiaohuoji-work/sci
export SA_PLUGIN_DEV=1
export PATH=/media/vdb/xiaohuoji-work/zig0170/zig-x86_64-linux-0.17.0:$PATH
export SA_POLICY_ALLOW_ALL=1
cd "$W/slanginx-repo" || exit 99
echo "GTQ start $(date +%T)"
md5sum src/main.sla
$SA sla check src/main.sla > ../gtq_check.log 2>&1; echo "GTQ sla check rc=$?"
tail -3 ../gtq_check.log
$SA sla sab build src/main.sla --out ../slanginx-Q.sab > ../gtq_sab.log 2>&1; echo "GTQ sab rc=$?"
tail -3 ../gtq_sab.log
$SA sla sab disasm ../slanginx-Q.sab --out ../slanginx-Q.sa > ../gtq_disasm.log 2>&1; echo "GTQ disasm rc=$?"
tail -3 ../gtq_disasm.log
md5sum ../slanginx-Q.sa ../slanginx-Q.sab 2>/dev/null
grep -c "^@" ../slanginx-Q.sa 2>/dev/null
rm -f slanginx slanginx_cgu_*.o
$SA build ../slanginx-Q.sa -o slanginx > ../gtq_build.log 2>&1; echo "GTQ build rc=$?"
ls -l slanginx_cgu_*.o 2>/dev/null
echo "--- relink prefix2 std ---"
cc -no-pie -fno-sanitize=all -O0 -Wl,--gc-sections slanginx_cgu_0.o "$STD" -licuuc -licudata slanginx_cgu_1.o slanginx_cgu_2.o slanginx_cgu_3.o /root/.local/share/sa_plugins/installed/sla/current/libsla.so -Wl,-rpath,/root/.local/share/sa_plugins/installed/sla/current -lpthread -lm -ldl -o slanginx > ../gtq_link.log 2>&1; echo "GTQ link rc=$?"
tail -5 ../gtq_link.log
ls -l slanginx 2>/dev/null
echo "--- smoke ---"
mkdir -p logs
timeout 5 ./slanginx > ../gtq_smoke.log 2>&1 &
sleep 2
curl -s -o /dev/null -w "smoke hello %{http_code}\n" http://127.0.0.1:18090/hello.txt
curl -s -D - -H "Range: bytes=0-3" http://127.0.0.1:18090/hello.txt | head -10
pkill -f "slanginx-repo/slanginx" 2>/dev/null; sleep 1
head -5 ../gtq_smoke.log
echo "--- acceptance ---"
bash scripts/acceptance.sh > ../gtq_acceptance.log 2>&1; echo "GTQ acceptance rc=$?"
grep -c "^PASS" ../gtq_acceptance.log; grep "^FAIL" ../gtq_acceptance.log | head -5
echo "--- range probe ---"
mkdir -p "$W/fixture/logs"
cd "$W/fixture" || exit 99
SLANGINX_CONFIG=gt.toml setsid nohup "$W/slanginx-repo/slanginx" > "$W/gtq_server.log" 2>&1 &
echo $! > "$W/gtq_server.pid"
sleep 3
python3 "$W/probe_range.py" 18094 gtQ > "$W/gtq_probe.log" 2>&1
echo "GTQ probe rc=$?"
kill "$(cat "$W/gtq_server.pid")" 2>/dev/null
cat "$W/gtq_probe.log"
echo "GTQ DONE $(date +%T)"
