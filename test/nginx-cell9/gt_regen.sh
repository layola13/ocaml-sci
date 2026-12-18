#!/bin/bash
# Segment N GT regen on 25027: build patched slanginx with the
# GT sa toolchain, locate the sla-frontend flattened .sa,
# run acceptance + dir301 probe.
set -u
W=/media/vdb/xiaohuoji-work/nginx-cell9-gt
SA=/media/vdb/xiaohuoji-work/sci-gtbuild/zig-out/bin/sa
export SA_STD_PATH=/media/vdb/xiaohuoji-work/sci
mkdir -p "$W"
cd "$W" || exit 99
echo "GTN start $(date +%T)"
if [ ! -d slanginx-repo ]; then
  cp -r /media/vdb/xiaohuoji-work/nginx-cell3-gt/slanginx-repo slanginx-repo
fi
cp main.sla.patched slanginx-repo/src/main.sla
md5sum slanginx-repo/src/main.sla
touch marker
cd slanginx-repo || exit 99
rm -f slanginx slanginx_cgu_*.o
$SA build src/main.sla -o slanginx > ../gtn_build.log 2>&1
echo "GTN sa build rc=$? $(date +%T)"
tail -5 ../gtn_build.log
ls -l slanginx 2>/dev/null
echo "--- new .sa artifacts ---"
find "$W" -newer "$W/marker" -name "*.sa" 2>/dev/null | head -10
find . -name "*.sa" -newer "$W/marker" 2>/dev/null | head -10
ls .sa_cache 2>/dev/null | head
echo "--- check ---"
$SA check src/main.sla > ../gtn_check.log 2>&1; echo "GTN check rc=$?"
tail -3 ../gtn_check.log
echo "--- acceptance ---"
mkdir -p logs
bash scripts/acceptance.sh > ../gtn_acceptance.log 2>&1; echo "GTN acceptance rc=$?"
grep -c "^PASS" ../gtn_acceptance.log; grep "^FAIL" ../gtn_acceptance.log | head -5
echo "--- dir301 probe ---"
mkdir -p "$W/fixture/logs"
cd "$W/fixture" || exit 99
SLANGINX_CONFIG=gt.toml setsid nohup "$W/slanginx-repo/slanginx" > "$W/gtn_server.log" 2>&1 &
echo $! > "$W/gtn_server.pid"
sleep 3
python3 "$W/probe_dir301.py" 18092 gtN > "$W/gtn_probe.log" 2>&1
echo "GTN probe rc=$?"
kill "$(cat "$W/gtn_server.pid")" 2>/dev/null
cat "$W/gtn_probe.log"
echo "GTN DONE $(date +%T)"
