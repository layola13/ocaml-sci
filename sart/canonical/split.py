#!/usr/bin/env python3
"""sart round19 line5: split app::{sla_front,emit_wasm} into own
crates sa_sla / sa_wasm (layout2/). Evidence: sla pieces use only
super::*+std; wasm pieces super::*+sa_base; glue references them
only as crate::{emit_wasm,sla_front} and calls emit_wasm::emit /
sla_front::compile. Mechanical move, no source edits inside pieces.
"""
import pathlib, shutil

B = pathlib.Path(__file__).parent
SRC, DST = B / "layout/src", B / "layout2/src"
if DST.parent.exists():
    shutil.rmtree(DST.parent)
shutil.copytree(SRC, DST)

for mod, crate in (("sla_front", "sa_sla"), ("emit_wasm", "sa_wasm")):
    pieces = sorted((DST / "app" / mod).glob("p*.rt"))
    root = DST / crate
    root.mkdir()
    for p in pieces:
        shutil.move(str(p), str(root / p.name))
    shutil.rmtree(DST / "app" / mod)
    lines = [f"// sart round19 line5: crate {crate} split from "
             f"app::{mod} (mechanical move)"]
    lines += [f"pub mod {p.stem};" for p in pieces]
    lines += [f"pub use {p.stem}::*;" for p in pieces]
    (root / f"{crate}.rt").write_text("\n".join(lines) + "\n")
    print(crate, len(pieces), "pieces")

app = (DST / "app/app.rt").read_text()
# drop the two inline mod blocks, re-export the new crates under
# the old names so glue's `use crate::{emit_wasm, sla_front}` and
# emit_wasm::emit / sla_front::compile keep resolving.
out, skip = [], False
for ln in app.splitlines():
    if ln.startswith("pub mod emit_wasm") or \
            ln.startswith("pub mod sla_front"):
        skip = True
    if skip:
        if ln == "}":
            skip = False
        continue
    out.append(ln)
out.insert(1, "pub use sa_sla as sla_front;")
out.insert(2, "pub use sa_wasm as emit_wasm;")
(DST / "app/app.rt").write_text("\n".join(out) + "\n")
print("app.rt lines", len(out))
for d in sorted(DST.iterdir()):
    files = list(d.rglob("*.rt"))
    print(d.name, len(files), "files",
          sum(len(f.read_text().splitlines()) for f in files),
          "lines", sum(f.stat().st_size for f in files), "bytes")
