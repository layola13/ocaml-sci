#!/bin/bash
set -u
W=/media/vdb/xiaohuoji-work/nginx-cell9-gt
SA=/media/vdb/xiaohuoji-work/sci-gtbuild/zig-out/bin/sa
export SA_STD_PATH=/media/vdb/xiaohuoji-work/sci
export SA_PLUGIN_DEV=1
cp "$W/main.sla.patched" "$W/slanginx-repo/src/main.sla"
md5sum "$W/slanginx-repo/src/main.sla"
cd "$W/slanginx-repo" || exit 99
echo "GTN3 start $(date +%T)"
touch "$W/marker3"
$SA check src/main.sla > ../gtn3_check.log 2>&1; echo "GTN3 check rc=$?"
tail -3 ../gtn3_check.log
rm -f slanginx slanginx_cgu_*.o
$SA build src/main.sla -o slanginx > ../gtn3_build.log 2>&1; echo "GTN3 build rc=$?"
tail -5 ../gtn3_build.log
ls -l slanginx 2>/dev/null
echo "--- new .sa/.sab artifacts ---"
find "$W" -newer "$W/marker3" \( -name "*.sa" -o -name "*.sab" \) 2>/dev/null | head -10
find . -newer "$W/marker3" -name "*.sa" 2>/dev/null | head -5
echo "--- acceptance ---"
mkdir -p logs
bash scripts/acceptance.sh > ../gtn3_acceptance.log 2>&1; echo "GTN3 acceptance rc=$?"
grep -c "^PASS" ../gtn3_acceptance.log; grep "^FAIL" ../gtn3_acceptance.log | head -5
echo "--- dir301 probe ---"
cd "$W/fixture" || exit 99
SLANGINX_CONFIG=gt.toml setsid nohup "$W/slanginx-repo/slanginx" > "$W/gtn3_server.log" 2>&1 &
echo $! > "$W/gtn3_server.pid"
sleep 3
python3 "$W/probe_dir301.py" 18092 gtN > "$W/gtn3_probe.log" 2>&1
echo "GTN3 probe rc=$?"
kill "$(cat "$W/gtn3_server.pid")" 2>/dev/null
cat "$W/gtn3_probe.log"
echo "GTN3 DONE $(date +%T)"
