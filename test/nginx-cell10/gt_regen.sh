#!/bin/bash
# Segment O GT regen on 25027: build patched slanginx with the
# GT sa toolchain, run acceptance + dir403 probe, locate the
# flattened .sa for the ours arm.
set -u
W=/media/vdb/xiaohuoji-work/nginx-cell10-gt
SA=/media/vdb/xiaohuoji-work/sci-gtbuild/zig-out/bin/sa
export SA_STD_PATH=/media/vdb/xiaohuoji-work/sci
export SA_PLUGIN_DEV=1
export PATH=/media/vdb/xiaohuoji-work/zig0170/zig-x86_64-linux-0.17.0:$PATH
export SA_POLICY_ALLOW_ALL=1
mkdir -p "$W"
cd "$W" || exit 99
echo "GTO start $(date +%T)"
if [ ! -d slanginx-repo ]; then
  cp -r /media/vdb/xiaohuoji-work/nginx-cell9-gt/slanginx-repo slanginx-repo
fi
cp main.sla.patched slanginx-repo/src/main.sla
md5sum slanginx-repo/src/main.sla
touch marker
cd slanginx-repo || exit 99
rm -f slanginx slanginx_cgu_*.o
$SA check src/main.sla > ../gto_check.log 2>&1; echo "GTO check rc=$?"
tail -3 ../gto_check.log
$SA build src/main.sla -o slanginx -P @dev > ../gto_build.log 2>&1; echo "GTO build rc=$? $(date +%T)"
tail -4 ../gto_build.log
ls -l slanginx 2>/dev/null
echo "--- new .sa artifacts ---"
find "$W" -newer "$W/marker" -name "*.sa" 2>/dev/null | head -10
find . -name "*.sa" -newer "$W/marker" 2>/dev/null | head -10
ls .sa_cache 2>/dev/null | head
echo "--- acceptance ---"
mkdir -p logs
bash scripts/acceptance.sh > ../gto_acceptance.log 2>&1; echo "GTO acceptance rc=$?"
grep -c "^PASS" ../gto_acceptance.log; grep "^FAIL" ../gto_acceptance.log | head -5
echo "--- dir403 probe ---"
mkdir -p "$W/fixture/logs"
cd "$W/fixture" || exit 99
SLANGINX_CONFIG=gt.toml setsid nohup "$W/slanginx-repo/slanginx" > "$W/gto_server.log" 2>&1 &
echo $! > "$W/gto_server.pid"
sleep 3
python3 "$W/probe_dir403.py" 18094 gtO > "$W/gto_probe.log" 2>&1
echo "GTO probe rc=$?"
kill "$(cat "$W/gto_server.pid")" 2>/dev/null
cat "$W/gto_probe.log"
echo "GTO DONE $(date +%T)"
