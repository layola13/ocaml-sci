#!/bin/sh
# rt2sa.sh input.rt [output-binary]
# Chain with Rattle translator (OCaml version kept as rt2sa_ocaml.sh.bak):
#   .rt -> (Rattle rt2sla_rt/rt2sla_rt) -> .sla -> OCaml SLA frontend
#       -> SA -> sart build-asm -> as/ld -> binary. No proof.
# RT2SLA_P0=1 passes --p0 to the translator (trailing, so argv1/argv2 stay
# in/out exactly as the OCaml rt2sla; main integration: verify this order
# against the rt2sla_rt CLI when it lands). Under --p0 the input first
# goes through the file-mod assembler (rt2sla_rt/assemble_rt, Rattle):
# `mod foo;` is recursively inlined as `mod foo { ... }` into
# $BASE.assembled.rt, which the translator's R5 flatten+mangle then
# consumes. A single-file input assembles byte-identical, so --p0
# single-file behavior is unchanged. Default mode never assembles.
# Assembler rejects (missing/ambiguous/cyclic file mod, unknown cfg on
# mod) are loud P0-REJECT file:line and stop the chain; translator
# reject lines under --p0 refer to $BASE.assembled.rt, whose
# // rt2sa-file: markers map back to the original files.
# Under --p0 the frontend-emitted .sa also goes through SAUTF8
# (rt2sla_rt/sa_utf8, shard2): raw bytes >=0x80 in @const utf8 strings
# are rewritten to \xNN before sart, which otherwise fails reading
# the .sa as UTF-8. Default mode never escapes.
# Main integration: move this file to the rt2sa root (as rt2sa.sh or
# rt2sa_rt.sh); RT2SA_DIR resolution below works both there and from
# work/rt_shard8/. RT2SA_DIR may be preset in the environment to override.
set -eu
SCRIPT_DIR=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
if [ -n "${RT2SA_DIR:-}" ]; then
    : # caller override (e.g. stub test)
elif [ -d "$SCRIPT_DIR/sla-frontend" ]; then
    RT2SA_DIR=$SCRIPT_DIR            # integrated location: rt2sa root
elif [ -d "$SCRIPT_DIR/../../sla-frontend" ]; then
    RT2SA_DIR=$(CDPATH= cd -- "$SCRIPT_DIR/../.." && pwd)  # draft: work/rt_shard8/
else
    RT2SA_DIR=$SCRIPT_DIR
fi
if [ $# -lt 1 ]; then
    echo "usage: rt2sa_rt.sh input.rt [output-binary]" >&2
    exit 2
fi
IN=$1
OUT=${2:-${IN%.rt}_bin}
BASE=${IN%.rt}
SLA=$BASE.sla
SA=$BASE.sa
TRANSLATOR="$RT2SA_DIR/rt2sla_rt/rt2sla_rt"
if [ ! -x "$TRANSLATOR" ]; then
    echo "rt2sa_rt: Rattle translator not ready: $TRANSLATOR (missing or not executable)" >&2
    exit 127
fi
if [ "${RT2SLA_P0:-}" = "1" ]; then
    ASSEMBLER="$RT2SA_DIR/rt2sla_rt/assemble_rt"
    if [ ! -x "$ASSEMBLER" ]; then
        echo "rt2sa_rt: file-mod assembler not ready: $ASSEMBLER (missing or not executable)" >&2
        exit 127
    fi
    ASSEMBLED=$BASE.assembled.rt
    "$ASSEMBLER" "$IN" "$ASSEMBLED"
    "$TRANSLATOR" "$ASSEMBLED" "$SLA" --p0
else
    "$TRANSLATOR" "$IN" "$SLA"
fi
"${RT2SA_FRONTEND:-$RT2SA_DIR/sla-frontend/_build/default/bin/main.exe}" build "$SLA" --dump-sa -o "$BASE.frontend_bin"
# frontend writes SA next to input as $BASE.sa (dump-sa); sart compiles it
if [ "${RT2SLA_P0:-}" = "1" ]; then
    SAUTF8="$RT2SA_DIR/rt2sla_rt/sa_utf8"
    if [ ! -x "$SAUTF8" ]; then
        echo "rt2sa_rt: SAUTF8 helper not ready: $SAUTF8 (missing or not executable)" >&2
        exit 127
    fi
    "$SAUTF8" "$SA" "$SA.esc"
    mv "$SA.esc" "$SA"
fi
"$HOME/workspace/projects/sart-build/bin/sa-cold" build-asm "$SA" -o "$BASE.s"
as "$BASE.s" -o "$BASE.o"
ld "$BASE.o" -o "$OUT"
echo "rt2sa_rt: $IN -> $OUT ($(wc -c < "$OUT") bytes)"
