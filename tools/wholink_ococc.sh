#!/bin/sh
# Whole-program link + run smoke for the ococ SLA corpus
# (AZ whole-link, 2026-12-24): cold-build every crate entry
# unit to a --object --emit-obj .o (tools/coldbuild_ococc.sh),
# synthesize the runtime unit from the objects' undefined
# builtins (sa emit-runtime), assemble it, compile a smoke
# entry unit (fn main over str_util + json), and link all
# crate objects + smoke + runtime into one static binary
# with plain ld -- no --allow-multiple-definition.  That
# works because object-mode function symbols are weak: each
# crate textually @imports its dependency closure, so shared
# functions exist once per importing crate and the linker
# keeps the first weak copy (docs/OBJECT_MODE.md).
#
# Usage: tools/wholink_ococc.sh <ococ-sla-dir> <work-dir> [jobs] [sa-exe]
#   <ococ-sla-dir>  directory holding crates/*/crate.toml
#   <work-dir>      fresh directory for units/, runtime, prog
#   [jobs]          cold-build fork-pool width (default 4)
#   [sa-exe]        sa binary (default ./_build/default/bin/main.exe)
#
# The smoke binary must print "az-wholink-ok" and exit 0.
# Native only; never --run-file.
set -eu

corpus=${1:?usage: wholink_ococc.sh <ococ-sla-dir> <work-dir> [jobs] [sa-exe]}
work=${2:?usage: wholink_ococc.sh <ococ-sla-dir> <work-dir> [jobs] [sa-exe]}
jobs=${3:-4}
sa_exe=${4:-./_build/default/bin/main.exe}
here=$(dirname "$0")

if [ ! -x "$sa_exe" ]; then
  echo "error: sa executable not found/executable: $sa_exe (dune build bin/main.exe first)" >&2
  exit 2
fi
if [ -d "$work" ] && [ -n "$(ls -A "$work")" ]; then
  echo "error: work-dir $work is not empty; a whole-link proof needs a fresh directory" >&2
  exit 2
fi
mkdir -p "$work/units"
corpus_abs=$(cd "$corpus" && pwd)
work_abs=$(cd "$work" && pwd)

if command -v python3 >/dev/null 2>&1; then
  python3 "$here/wholink_audit.py" "$corpus_abs" || true
fi

echo "wholink: cold-build phase" >&2
"$here/coldbuild_ococc.sh" "$corpus_abs" "$work_abs/units" "$jobs" "$sa_exe"
units=$(ls "$work_abs/units"/*.o | wc -l)
echo "wholink: units=$units" >&2

# Smoke entry: exercises str_util + json code that also lives
# in the crate objects (weak duplicates; the crate copies come
# first on the ld line and win), plus heap + print builtins.
cat > "$work_abs/wholink_smoke.sla" <<EOF
@import "$corpus_abs/crates/str_util/src/str_util.sla";
@import "$corpus_abs/crates/json/src/json.sla";
fn main() -> i32 {
    let s: Str = str_cat(str_from_string("az-wholink"), str_from_string("-ok"));
    let v: JVal = jstr("az-wholink-ok");
    let got: Str = match jval_as_string(v) {
        Some(x) => { x },
        None => { str_empty() }
    };
    if str_equal(s, got) {
        str_println(s);
        return 0;
    };
    str_println(str_from_string("az-wholink-MISMATCH"));
    return 1;
}
EOF
"$sa_exe" build-sla --cold --object --emit-obj \
  -o "$work_abs/wholink_smoke.o" "$work_abs/wholink_smoke.sla"

echo "wholink: runtime synthesis phase" >&2
# shellcheck disable=SC2046
"$sa_exe" emit-runtime -o "$work_abs/runtime.s" \
  "$work_abs/units"/*.o "$work_abs/wholink_smoke.o"
as -o "$work_abs/runtime.o" "$work_abs/runtime.s"

echo "wholink: link phase (plain ld, no --allow-multiple-definition)" >&2
# shellcheck disable=SC2046
ld -o "$work_abs/prog" \
  "$work_abs/units"/*.o "$work_abs/wholink_smoke.o" "$work_abs/runtime.o"
ls -la "$work_abs/prog" >&2

echo "wholink: run smoke" >&2
out=$("$work_abs/prog")
echo "wholink: smoke output: $out" >&2
if [ "$out" != "az-wholink-ok" ]; then
  echo "error: smoke output mismatch: '$out'" >&2
  exit 1
fi
echo "wholink: OK units=$units prog=$work_abs/prog" >&2
