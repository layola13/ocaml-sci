#!/bin/bash
set -u
SCI=$HOME/workspace/ocaml-nginx/ocaml-sci
CELL12=$SCI/test/nginx-cell12
FIX=$SCI/test/nginx-cell10/fixture
export PATH=$HOME/.opam/5.3.0/bin:$PATH
export SA_STD_PATH=$HOME/workspace/ocaml-nginx/sci-ref
export TMPDIR=$HOME/workspace/ocaml-nginx/tmp-build
mkdir -p "$TMPDIR" "$FIX/logs"
LOG=$CELL12/q_run.log
echo "Q start $(date +%T) memavail_kb=$(grep MemAvailable /proc/meminfo | awk '{print $2}')" > "$LOG"
cd "$SCI" || exit 99
dune build -j1 > "$CELL12/q_dune.log" 2>&1; echo "dune rc=$?" >> "$LOG"
./_build/default/bin/main.exe build-asm "$CELL12/slanginx-Q.sa" -o "$CELL12/slanginx-Q.s" > "$CELL12/q_build.log" 2>&1; echo "build-asm rc=$?" >> "$LOG"
as -o "$CELL12/slanginx-Q.o" "$CELL12/slanginx-Q.s" && ld -o "$CELL12/slanginx-Q" "$CELL12/slanginx-Q.o"; echo "link rc=$?" >> "$LOG"
md5sum "$CELL12/slanginx-Q" >> "$LOG" 2>&1
cd "$FIX" || exit 99
SLANGINX_CONFIG=ours.toml setsid nohup "$CELL12/slanginx-Q" > "$CELL12/q_server.log" 2>&1 & echo $! > "$CELL12/q_server.pid"
sleep 3
python3 "$CELL12/probe_range.py" 18093 oursQ > "$CELL12/q_probe.log" 2>&1; echo "probe rc=$?" >> "$LOG"
kill "$(cat "$CELL12/q_server.pid")" 2>/dev/null
mv "$FIX/probe_range_oursQ.json" "$CELL12/" 2>/dev/null
python3 - "$CELL12" >> "$LOG" 2>&1 <<'PY'
import json,sys
d=sys.argv[1]
o=json.load(open(f"{d}/probe_range_oursQ.json")); g=json.load(open(f"{d}/probe_range_gtQ.json"))
nd=0
for k in sorted(o):
    if o[k]!=g[k]:
        nd+=1; print("DIFF",k); print(" ours:",o[k]); print(" gt  :",g[k])
print(f"probe diffs={nd}/{len(o)}")
PY
cp "$CELL12/slanginx-Q" "$HOME/workspace/ocaml-nginx/slanginx/slanginx-Q-bin"
cd "$HOME/workspace/ocaml-nginx/slanginx" || exit 99
cp slanginx slanginx-preQ-backup 2>/dev/null
cp slanginx-Q-bin slanginx
bash scripts/acceptance.sh > "$CELL12/q_acceptance.log" 2>&1; echo "acceptance rc=$?" >> "$LOG"
grep -c "^PASS" "$CELL12/q_acceptance.log" >> "$LOG"; grep "^FAIL" "$CELL12/q_acceptance.log" >> "$LOG" 2>&1
cp slanginx-preQ-backup slanginx 2>/dev/null
echo "Q DONE $(date +%T)" >> "$LOG"
