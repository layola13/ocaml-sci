#!/bin/bash
# Segment N base probe: rebuild compiler at L2 head (95fcaa4),
# build slanginx from cell1 slanginx-main.sa (L2 regen), run
# directory trailing-slash battery on ours + GT baseline9.
set -u
ROOT=$HOME/workspace/ocaml-nginx
SCI=$ROOT/ocaml-sci
CELL9=$SCI/test/nginx-cell9
RUN=$ROOT/cell8-run
export PATH=$HOME/.opam/5.3.0/bin:$PATH
export SA_STD_PATH=$ROOT/sci-ref
export TMPDIR=$ROOT/tmp-build
mkdir -p "$TMPDIR"
cd "$SCI" || exit 99
echo "N dune start $(date +%T) memavail_kb=$(grep MemAvailable /proc/meminfo | awk '{print $2}')"
dune build -j1 > "$CELL9/n_dune.log" 2>&1
echo "N dune rc=$? $(date +%T)"
./_build/default/bin/main.exe build-asm "$ROOT/cell1/slanginx-main.sa" -o "$CELL9/slanginx-N-base.s" > "$CELL9/n_slangbuild.log" 2>&1 || { echo "N build FAILED"; exit 1; }
as -o "$CELL9/slanginx-N-base.o" "$CELL9/slanginx-N-base.s" && ld -o "$CELL9/slanginx-N-base" "$CELL9/slanginx-N-base.o" || { echo "N link FAILED"; exit 1; }
md5sum "$CELL9/slanginx-N-base" "$ROOT/cell1/slanginx-main.sa"
# fixture configs
cat > "$CELL9/fixture/ours.toml" <<'EOF'
[server]
host = "127.0.0.1"
port = 18091
root = "www"
index = "index.html"
access_log = "logs/ours-access.log"
max_file_bytes = 33554432
workers = 4
[shared_dict.0]
name = "stats"
capacity = 1024
EOF
cat > "$CELL9/fixture/gt.toml" <<'EOF'
[server]
host = "127.0.0.1"
port = 18092
root = "www"
index = "index.html"
access_log = "logs/gt-access.log"
max_file_bytes = 33554432
workers = 4
[shared_dict.0]
name = "stats"
capacity = 1024
EOF
cd "$CELL9/fixture" || exit 99
echo "N ours probe start $(date +%T)"
SLANGINX_CONFIG=ours.toml setsid nohup "$CELL9/slanginx-N-base" > "$CELL9/n_ours_server.log" 2>&1 &
echo $! > "$CELL9/n_ours.pid"
sleep 3
python3 "$CELL9/probe_dir301.py" 18091 ours > "$CELL9/n_probe_ours.log" 2>&1
echo "N ours probe rc=$?"
kill "$(cat "$CELL9/n_ours.pid")" 2>/dev/null; sleep 1
echo "N gt probe start $(date +%T)"
SLANGINX_CONFIG=gt.toml setsid nohup "$RUN/slanginx-gt-baseline9" > "$CELL9/n_gt_server.log" 2>&1 &
echo $! > "$CELL9/n_gt.pid"
sleep 3
python3 "$CELL9/probe_dir301.py" 18092 gt > "$CELL9/n_probe_gt.log" 2>&1
echo "N gt probe rc=$?"
kill "$(cat "$CELL9/n_gt.pid")" 2>/dev/null; sleep 1
cp "$CELL9/fixture/probe_dir301_ours.json" "$CELL9/" 2>/dev/null
cp "$CELL9/fixture/probe_dir301_gt.json" "$CELL9/" 2>/dev/null
echo "N DONE $(date +%T)"
