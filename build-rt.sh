#!/bin/bash
# usage: build-rt.sh <dir-with-main.rt>
# chain: main.rt -> rt2sla -> main.sla -> sart build-sla --dump-sa
#        -> main.sa -> sart build-js --lib -> logic.mjs
set -e
DIR=$1
SA=${SA:-$HOME/workspace/sart-trial/sart/canonical/bin/sa-cold}
ROOT=$(cd "$(dirname "$0")" && pwd)
cd "$DIR"
python3 "$ROOT/tools/rt2sla.py" main.rt main.sla
"$SA" build-sla main.sla --dump-sa -o main.s
"$SA" build-js main.sa --lib -o logic.mjs
echo "built $DIR/logic.mjs"
