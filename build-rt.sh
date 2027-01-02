#!/bin/bash
# usage: build-rt.sh <dir-with-main.rt>
# chain: main.rt -> rt2sla -> main.sla -> sart build-sla --dump-sa
#        (SLA/SA validation) and main.rt + host/pc.rt -> gen_js.rt
#        (RT generator, compiled rt->sla->sa->js) -> logic.mjs with
#        direct PlayCanvas API calls inlined, no wrapper/host file.
set -e
DIR=$1
SA=${SA:-$HOME/workspace/sart-trial/sart/canonical/bin/sa-cold}
ROOT=$(cd "$(dirname "$0")" && pwd)
cd "$DIR"
python3 "$ROOT/tools/rt2sla.py" main.rt main.sla
"$SA" build-sla main.sla --dump-sa -o main.s
python3 "$ROOT/tools/rt2sla.py" "$ROOT/tools/gen_js.rt" "$ROOT/tools/gen_js.sla"
"$SA" build-sla "$ROOT/tools/gen_js.sla" --dump-sa -o "$ROOT/tools/gen_js.s"
"$SA" build-js "$ROOT/tools/gen_js.sa" --lib -o "$ROOT/tools/gen_js.logic.mjs"
node "$ROOT/tools/run_gen_js.mjs" "$PWD"
echo "built $DIR/logic.mjs"
