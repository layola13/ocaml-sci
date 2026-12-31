#!/bin/sh
# Build segment oracle: round3 verbatim emit_builtins oracle copy
# (oracle/src, manifest.json) with two marker emits inserted at the
# gap interval boundaries (src emit_asm.ml 97616 and 105328), so
# gate.py can extract the exact oracle bytes for 97616..105327
# from the full emit_builtins output. Markers are the only change.
# START anchor: src line 97735 (outer-gate condition end) is a
# unique exact line in the oracle copy; START goes 119 lines
# before it, and the whole 7,712-line gap slice is verified
# byte-equal to source before insertion. END anchor: src line
# 105328 is unique; END goes just before it (after the 105327
# `end;`, still inside the outer gate). START is unconditional
# at that point (fires with no sigs: the interval is not inside
# the gate_http_mega block 28786..30988); outer-off scenarios
# emit START only (gate.py treats that as an empty segment).
set -e
cd "$(dirname "$0")"
python3 - <<'PY'
import pathlib
B = pathlib.Path.cwd()
src = (pathlib.Path.home() /
       "workspace/bear-ocaml/sart-wt/lib/emit_asm.ml").read_text().split("\n")
ora = (B / "src/emit_builtins.ml").read_text().split("\n")
cond_end = src[97735 - 1]
after_line = src[105328 - 1]
assert ora.count(cond_end) == 1, ora.count(cond_end)
assert ora.count(after_line) == 1, ora.count(after_line)
start = ora.index(cond_end) - (97735 - 97616)
end = ora.index(after_line)
assert ora[start:end] == src[97616 - 1:105327], "gap slice mismatch"
helper = ora.index(src[6968 - 1])
assert ora[helper:helper + 2673] == src[6968 - 1:9640], "helper slice"
out = (ora[:start] + ['  e "@@GAP_START@@";'] + ora[start:end]
       + ['    e "@@GAP_END@@";'] + ora[end:])
(B / "build_src").mkdir(exist_ok=True)
(B / "build_src/emit_builtins.ml").write_text("\n".join(out))
print("markers inserted at oracle lines", start + 1, end + 2,
      "gap slice verified", end - start, "lines")
PY
mkdir -p ../bin
ocamlopt -w -a -I src -I build_src -o ../bin/oracle_seg \
  src/sa_types.ml src/util.ml src/syntax.ml src/unicode_data.ml \
  src/tui_asm.ml src/hpack.ml src/dlcodec_asm.ml src/quic_h3_asm.ml \
  src/dyn_loader_asm.ml src/sa_regalloc.ml build_src/emit_builtins.ml main.ml
echo "oracle_seg built: ../bin/oracle_seg"
