#!/bin/sh
# Build segment oracle: round3 verbatim emit_builtins oracle copy
# (oracle/src, manifest.json) with two marker emits inserted at the
# batch4 interval boundaries (src emit_asm.ml 56199 and 79497), so
# gate.py can extract the exact oracle bytes for 56199..79496 from
# the full emit_builtins output. Markers are the only change;
# insertion points are verified unique exact-line matches.
set -e
cd "$(dirname "$0")"
python3 - <<'PY'
import pathlib
B = pathlib.Path.cwd()
src = (pathlib.Path.home() /
       "workspace/bear-ocaml/sart-wt/lib/emit_asm.ml").read_text().split("\n")
ora = (B / "src/emit_builtins.ml").read_text().split("\n")
start_line, after_line = src[56199 - 1], src[79497 - 1]
assert ora.count(start_line) == 1, ora.count(start_line)
assert ora.count(after_line) == 1, ora.count(after_line)
out = []
for l in ora:
    if l == start_line:
        out.append('  e "@@BATCH4_START@@";')
    if l == after_line:
        out.append('  e "@@BATCH4_END@@";')
    out.append(l)
(B / "build_src").mkdir(exist_ok=True)
(B / "build_src/emit_builtins.ml").write_text("\n".join(out))
print("markers inserted at oracle lines",
      ora.index(start_line) + 1, ora.index(after_line) + 1)
PY
mkdir -p ../bin
ocamlopt -w -a -I src -I build_src -o ../bin/oracle_seg \
  src/sa_types.ml src/util.ml src/syntax.ml src/unicode_data.ml \
  src/tui_asm.ml src/hpack.ml src/dlcodec_asm.ml src/quic_h3_asm.ml \
  src/dyn_loader_asm.ml src/sa_regalloc.ml build_src/emit_builtins.ml main.ml
echo "oracle_seg built: ../bin/oracle_seg"
