#!/bin/sh
# Build segment oracle: round3 verbatim emit_builtins oracle copy
# (oracle/src, manifest.json) with two marker emits inserted at the
# batch5 interval boundaries (src emit_asm.ml 79497 and 97616), so
# gate.py can extract the exact oracle bytes for 79497..97615 from
# the full emit_builtins output. Markers are the only change;
# start line unique; end line is 4th of 6 occurrences,
# context-verified.
set -e
cd "$(dirname "$0")"
python3 - <<'PY'
import pathlib
B = pathlib.Path.cwd()
src = (pathlib.Path.home() /
       "workspace/bear-ocaml/sart-wt/lib/emit_asm.ml").read_text().split("\n")
ora = (B / "src/emit_builtins.ml").read_text().split("\n")
start_line, after_line = src[79497 - 1], src[97616 - 1]
assert ora.count(start_line) == 1, ora.count(start_line)
# after_line occurs 6x in both src and oracle; batch5 end is the
# 4th occurrence (src 97616). Verify surrounding context matches.
occ_src = [i for i, x in enumerate(src) if x == after_line]
occ_ora = [i for i, x in enumerate(ora) if x == after_line]
assert len(occ_src) == len(occ_ora) == 6
assert occ_src[3] == 97616 - 1
oi = occ_ora[3]
assert ora[oi - 1] == src[97615 - 1] and ora[oi + 1] == src[97617 - 1]
out = []
for idx, l in enumerate(ora):
    if l == start_line:
        out.append('  e "@@BATCH5_START@@";')
    if idx == oi:
        out.append('  e "@@BATCH5_END@@";')
    out.append(l)
(B / "build_src").mkdir(exist_ok=True)
(B / "build_src/emit_builtins.ml").write_text("\n".join(out))
print("markers inserted at oracle lines",
      ora.index(start_line) + 1, oi + 1)
PY
mkdir -p ../bin
ocamlopt -w -a -I src -I build_src -o ../bin/oracle_seg \
  src/sa_types.ml src/util.ml src/syntax.ml src/unicode_data.ml \
  src/tui_asm.ml src/hpack.ml src/dlcodec_asm.ml src/quic_h3_asm.ml \
  src/dyn_loader_asm.ml src/sa_regalloc.ml build_src/emit_builtins.ml main.ml
echo "oracle_seg built: ../bin/oracle_seg"
