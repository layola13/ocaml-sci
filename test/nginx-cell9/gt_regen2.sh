#!/bin/bash
set -u
W=/media/vdb/xiaohuoji-work/nginx-cell9-gt
SA=/media/vdb/xiaohuoji-work/sci-gtbuild/zig-out/bin/sa
export SA_STD_PATH=/media/vdb/xiaohuoji-work/sci
cd "$W/slanginx-repo" || exit 99
echo "GTN2 start $(date +%T)"
touch "$W/marker2"
$SA sla check src/main.sla > ../gtn2_check.log 2>&1; echo "GTN2 sla check rc=$?"
tail -3 ../gtn2_check.log
rm -f slanginx slanginx_cgu_*.o
$SA sla build src/main.sla --out slanginx > ../gtn2_build.log 2>&1; echo "GTN2 sla build rc=$?"
tail -5 ../gtn2_build.log
ls -l slanginx 2>/dev/null
echo "--- new .sa/.sab artifacts ---"
find "$W" -newer "$W/marker2" \( -name "*.sa" -o -name "*.sab" \) 2>/dev/null | head -10
ls .sla-cache 2>/dev/null | head -5
echo "--- sab route ---"
$SA sla sab build src/main.sla --out ../slanginx-N.sab > ../gtn2_sab.log 2>&1; echo "GTN2 sab rc=$?"
tail -3 ../gtn2_sab.log
$SA sla sab disasm ../slanginx-N.sab --out ../slanginx-N.sa > ../gtn2_disasm.log 2>&1; echo "GTN2 disasm rc=$?"
tail -3 ../gtn2_disasm.log
md5sum ../slanginx-N.sa ../slanginx-N.sab 2>/dev/null
grep -c "^@" ../slanginx-N.sa 2>/dev/null
echo "--- acceptance ---"
mkdir -p logs
bash scripts/acceptance.sh > ../gtn2_acceptance.log 2>&1; echo "GTN2 acceptance rc=$?"
grep -c "^PASS" ../gtn2_acceptance.log; grep "^FAIL" ../gtn2_acceptance.log | head -5
echo "--- dir301 probe ---"
cd "$W/fixture" || exit 99
SLANGINX_CONFIG=gt.toml setsid nohup "$W/slanginx-repo/slanginx" > "$W/gtn2_server.log" 2>&1 &
echo $! > "$W/gtn2_server.pid"
sleep 3
python3 "$W/probe_dir301.py" 18092 gtN > "$W/gtn2_probe.log" 2>&1
echo "GTN2 probe rc=$?"
kill "$(cat "$W/gtn2_server.pid")" 2>/dev/null
cat "$W/gtn2_probe.log"
echo "GTN2 DONE $(date +%T)"
