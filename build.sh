#!/bin/bash
# usage: build.sh <example>   (examples/<example>/<example>.sla -> logic.mjs)
set -e
EX=$1
SA=${SA:-$HOME/workspace/sart-trial/sart/canonical/bin/sa-cold}
cd "$(dirname "$0")/examples/$EX"
"$SA" build-sla "$EX.sla" --dump-sa -o "$EX.s"
"$SA" build-js "$EX.sa" --lib -o logic.mjs
echo "built examples/$EX/logic.mjs"
