#!/bin/sh
# Build segment oracle: round3 verbatim emit_builtins oracle copy
# (oracle/src, manifest.json; copied via round5 thread3) with
# three marker emits, so gate.py can extract the exact oracle
# bytes for emit_asm.ml 125549..145492 from full emit_builtins
# output. Markers are the only change; insertion points located
# by unique exact context sequences from the source:
#   START before src 125549 (inside src 97616 enclosing gate:
#     absent when that gate is off, gated part then empty)
#   MID before src 135359 (first top-level dispatch statement,
#     right after enclosing gate `end;` src 135358)
#   END before src 145492 `!tui_needed` (return value, no bytes)
set -e
cd "$(dirname "$0")"
python3 - <<'PY'
import pathlib
B = pathlib.Path.cwd()
src = (pathlib.Path.home() /
       "workspace/bear-ocaml/sart-wt/lib/emit_asm.ml").read_text().split("\n")
ora = (B / "src/emit_builtins.ml").read_text().split("\n")
# (context src range, insert-before src line, marker)
specs = [((125547, 125551), 125549, '@@BATCH7_START@@'),
         ((135356, 135362), 135359, '@@BATCH7_MID@@'),
         ((145489, 145493), 145492, '@@BATCH7_END@@')]
inserts = {}  # oracle index -> marker line
for (a, b), at, mark in specs:
    seq = src[a - 1:b]
    hits = [i for i in range(len(ora) - len(seq) + 1)
            if ora[i:i + len(seq)] == seq]
    assert len(hits) == 1, (a, b, hits)
    inserts[hits[0] + (at - a)] = f'    e "{mark}";'
out = []
for i, l in enumerate(ora):
    if i in inserts:
        out.append(inserts[i])
    out.append(l)
(B / "build_src").mkdir(exist_ok=True)
(B / "build_src/emit_builtins.ml").write_text("\n".join(out))
print("markers inserted before oracle lines",
      sorted(i + 1 for i in inserts))
PY
mkdir -p ../bin
ocamlopt -w -a -I src -I build_src -o ../bin/oracle_seg \
  src/sa_types.ml src/util.ml src/syntax.ml src/unicode_data.ml \
  src/tui_asm.ml src/hpack.ml src/dlcodec_asm.ml src/quic_h3_asm.ml \
  src/dyn_loader_asm.ml src/sa_regalloc.ml build_src/emit_builtins.ml main.ml
echo "oracle_seg built: ../bin/oracle_seg"
