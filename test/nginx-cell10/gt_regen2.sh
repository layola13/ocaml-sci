#!/bin/bash
# Segment O GT regen v2 (cell9 working chain): sla check ->
# sab build -> disasm to slanginx-O.sa -> sa build -> relink
# prefix2 std -> smoke, acceptance, dir403 probe.
set -u
W=/media/vdb/xiaohuoji-work/nginx-cell10-gt
SA=/media/vdb/xiaohuoji-work/sci-gtbuild/zig-out/bin/sa
STD=/media/vdb/xiaohuoji-work/nginx-gt-baseline-62097/prefix2/lib/libsa_std.a
export SA_STD_PATH=/media/vdb/xiaohuoji-work/sci
export SA_PLUGIN_DEV=1
export PATH=/media/vdb/xiaohuoji-work/zig0170/zig-x86_64-linux-0.17.0:$PATH
export SA_POLICY_ALLOW_ALL=1
cd "$W/slanginx-repo" || exit 99
echo "GTO2 start $(date +%T)"
md5sum src/main.sla
$SA sla check src/main.sla > ../gto2_check.log 2>&1; echo "GTO2 sla check rc=$?"
tail -3 ../gto2_check.log
$SA sla sab build src/main.sla --out ../slanginx-O.sab > ../gto2_sab.log 2>&1; echo "GTO2 sab rc=$?"
tail -3 ../gto2_sab.log
$SA sla sab disasm ../slanginx-O.sab --out ../slanginx-O.sa > ../gto2_disasm.log 2>&1; echo "GTO2 disasm rc=$?"
tail -3 ../gto2_disasm.log
md5sum ../slanginx-O.sa ../slanginx-O.sab 2>/dev/null
grep -c "^@" ../slanginx-O.sa 2>/dev/null
rm -f slanginx slanginx_cgu_*.o
$SA build ../slanginx-O.sa -o slanginx > ../gto2_build.log 2>&1; echo "GTO2 build rc=$?"
ls -l slanginx_cgu_*.o 2>/dev/null
echo "--- relink prefix2 std ---"
cc -no-pie -fno-sanitize=all -O0 -Wl,--gc-sections slanginx_cgu_0.o "$STD" -licuuc -licudata slanginx_cgu_1.o slanginx_cgu_2.o slanginx_cgu_3.o /root/.local/share/sa_plugins/installed/sla/current/libsla.so -Wl,-rpath,/root/.local/share/sa_plugins/installed/sla/current -lpthread -lm -ldl -o slanginx > ../gto2_link.log 2>&1; echo "GTO2 link rc=$?"
tail -5 ../gto2_link.log
ls -l slanginx 2>/dev/null
echo "--- smoke ---"
mkdir -p logs
timeout 5 ./slanginx > ../gto2_smoke.log 2>&1 &
sleep 2
curl -s -o /dev/null -w "smoke hello %{http_code}\n" http://127.0.0.1:18090/hello.txt
curl -s -D - http://127.0.0.1:18090/noidx/ -o /dev/null | head -8
pkill -f "slanginx-repo/slanginx" 2>/dev/null; sleep 1
head -5 ../gto2_smoke.log
echo "--- acceptance ---"
bash scripts/acceptance.sh > ../gto2_acceptance.log 2>&1; echo "GTO2 acceptance rc=$?"
grep -c "^PASS" ../gto2_acceptance.log; grep "^FAIL" ../gto2_acceptance.log | head -5
echo "--- dir403 probe ---"
mkdir -p "$W/fixture/logs"
cd "$W/fixture" || exit 99
SLANGINX_CONFIG=gt.toml setsid nohup "$W/slanginx-repo/slanginx" > "$W/gto2_server.log" 2>&1 &
echo $! > "$W/gto2_server.pid"
sleep 3
python3 "$W/probe_dir403.py" 18094 gtO > "$W/gto2_probe.log" 2>&1
echo "GTO2 probe rc=$?"
kill "$(cat "$W/gto2_server.pid")" 2>/dev/null
cat "$W/gto2_probe.log"
echo "GTO2 DONE $(date +%T)"
