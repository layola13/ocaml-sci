#!/bin/bash
# usage: build-rt.sh <dir-with-main.rt>
# chain: main.rt -> rt2sla -> main.sla -> sa build-sla --dump-sa
#        -> main.sa -> sa build-js --lib -> logic.mjs
# No custom JS generator: logic.mjs is the sa build-js product;
# host/pc_host.mjs only registers pc_* externs (forwarding).
set -e
DIR=$1
SA=${SA:-$HOME/workspace/sart-trial/sart/canonical/bin/sa-cold}
ROOT=$(cd "$(dirname "$0")" && pwd)
cd "$DIR"
python3 "$ROOT/tools/rt2sla.py" main.rt main.sla
"$SA" build-sla main.sla --dump-sa -o main.s
"$SA" build-js main.sa --lib -o logic.mjs
echo "built $DIR/logic.mjs (sa build-js from main.sa)"
