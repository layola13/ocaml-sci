#!/bin/bash
# Segment O base probe: no-index directory slash-form battery on
# ours (slanginx-N, N-landed binary da04dc51) + GT baseline9.
set -u
ROOT=$HOME/workspace/ocaml-nginx
SCI=$ROOT/ocaml-sci
CELL10=$SCI/test/nginx-cell10
RUN=$ROOT/cell8-run
cat > "$CELL10/fixture/ours.toml" <<'EOF'
[server]
host = "127.0.0.1"
port = 18093
root = "www"
index = "index.html"
access_log = "logs/ours-access.log"
max_file_bytes = 33554432
workers = 4
[shared_dict.0]
name = "stats"
capacity = 1024
EOF
cat > "$CELL10/fixture/gt.toml" <<'EOF'
[server]
host = "127.0.0.1"
port = 18094
root = "www"
index = "index.html"
access_log = "logs/gt-access.log"
max_file_bytes = 33554432
workers = 4
[shared_dict.0]
name = "stats"
capacity = 1024
EOF
cd "$CELL10/fixture" || exit 99
echo "O ours probe start $(date +%T)"
SLANGINX_CONFIG=ours.toml setsid nohup "$SCI/test/nginx-cell9/slanginx-N" > "$CELL10/o_ours_server.log" 2>&1 &
echo $! > "$CELL10/o_ours.pid"
sleep 3
python3 "$CELL10/probe_dir403.py" 18093 ours > "$CELL10/o_probe_ours.log" 2>&1
echo "O ours probe rc=$?"
kill "$(cat "$CELL10/o_ours.pid")" 2>/dev/null; sleep 1
echo "O gt probe start $(date +%T)"
SLANGINX_CONFIG=gt.toml setsid nohup "$RUN/slanginx-gt-baseline9" > "$CELL10/o_gt_server.log" 2>&1 &
echo $! > "$CELL10/o_gt.pid"
sleep 3
python3 "$CELL10/probe_dir403.py" 18094 gt > "$CELL10/o_probe_gt.log" 2>&1
echo "O gt probe rc=$?"
kill "$(cat "$CELL10/o_gt.pid")" 2>/dev/null; sleep 1
cp "$CELL10/fixture/probe_dir403_ours.json" "$CELL10/" 2>/dev/null
cp "$CELL10/fixture/probe_dir403_gt.json" "$CELL10/" 2>/dev/null
echo "O DONE $(date +%T)"
