#!/bin/bash
set -u
SCI=$HOME/workspace/ocaml-nginx/ocaml-sci
CELL14=$SCI/test/nginx-cell14
FIX=$SCI/test/nginx-cell12/fixture
export PATH=$HOME/.opam/5.3.0/bin:$PATH
export SA_STD_PATH=$HOME/workspace/ocaml-nginx/sci-ref
export TMPDIR=$HOME/workspace/ocaml-nginx/tmp-build
LOG=$CELL14/sfix_run.log
echo "SFIX start $(date +%T) memavail_kb=$(grep MemAvailable /proc/meminfo | awk '{print $2}')" > "$LOG"
cd "$SCI" || exit 99
./_build/default/bin/main.exe build-asm "$CELL14/slanginx-Sfix.sa" -o "$CELL14/slanginx-Sfix.s" > "$CELL14/sfix_build.log" 2>&1; echo "build-asm rc=$?" >> "$LOG"
as -o "$CELL14/slanginx-Sfix.o" "$CELL14/slanginx-Sfix.s" && ld -o "$CELL14/slanginx-Sfix" "$CELL14/slanginx-Sfix.o"; echo "link rc=$?" >> "$LOG"
md5sum "$CELL14/slanginx-Sfix" >> "$LOG" 2>&1
cd "$FIX" || exit 99
SLANGINX_CONFIG=ours.toml setsid nohup "$CELL14/slanginx-Sfix" > "$CELL14/sfix_server.log" 2>&1 & echo $! > "$CELL14/sfix.pid"
sleep 3
python3 "$CELL14/probe_s_fix.py" 18093 "$CELL14/sfix_probe.json" > "$CELL14/sfix_probe.log" 2>&1; echo "probe rc=$?" >> "$LOG"
kill "$(cat "$CELL14/sfix.pid")" 2>/dev/null; sleep 1
md5sum "$CELL14/sfix_probe.json" >> "$LOG" 2>&1
echo "SFIX DONE $(date +%T)" >> "$LOG"
