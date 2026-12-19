#!/bin/bash
set -u
W=/media/vdb/xiaohuoji-work/nginx-cell10-gt
SA=/media/vdb/xiaohuoji-work/sci-gtbuild/zig-out/bin/sa
export SA_STD_PATH=/media/vdb/xiaohuoji-work/sci
export SA_PLUGIN_DEV=1
export PATH=/media/vdb/xiaohuoji-work/zig0170/zig-x86_64-linux-0.17.0:$PATH
export SA_POLICY_ALLOW_ALL=1
cd "$W/slanginx-repo" || exit 99
echo "AGREGEN start $(date +%T)"
md5sum src/proxy.sla src/main.sla
rm -rf .sla-cache
touch ../ag_marker
$SA check src/main.sla > ../ag_check.log 2>&1; echo "check rc=$?"
tail -3 ../ag_check.log
$SA build src/main.sla -o slanginx > ../ag_build.log 2>&1; echo "build rc=$?"
tail -3 ../ag_build.log
echo "--- emitted .sa ---"
find "$W" -newer ../ag_marker -name "*.sa" 2>/dev/null | head -5
NEWSA=$(find "$W" -newer ../ag_marker -name "*.sa" 2>/dev/null | head -1)
if [ -n "$NEWSA" ]; then cp "$NEWSA" ../slanginx-AG.sa; fi
md5sum ../slanginx-AG.sa 2>/dev/null
ls -l slanginx 2>/dev/null
echo "AGREGEN DONE $(date +%T)"
