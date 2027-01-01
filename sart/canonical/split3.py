#!/usr/bin/env python3
"""sart round21 line3: split app glue ec/ej items into finer crates.

Graph fact (graph.py): ec_* items reference no cli/ej items, ej_*
reference no cli/ec items; cli references only ec_emit_module,
ec_opt_on, ec_stream_env_error, ej_emit_module. ec/ej use only
sa_base::{sa_types,syntax} (+std/core) from the old header.
Partition each family by topo order (deps first, original order
tie-break) into balanced sequential chunks: sa_ec_a..d, sa_ej_a..c.
Downstream crate root re-exports upstream (`pub use sa_ec_a::*;`),
pieces keep `use super::*;`. cli items stay in app with the
original header; app root additionally re-exports ec/ej crates.
Item texts are moved byte-identical (incl lead comments).
"""
import json, pathlib, re, shutil
import items as I

B = pathlib.Path(__file__).parent
SRC = B / "layout2/src"
DST = B / "layout3/src"
EC = ["sa_ec_a", "sa_ec_b", "sa_ec_c", "sa_ec_d"]
EJ = ["sa_ej_a", "sa_ej_b", "sa_ej_c"]
CLI_HEADER = """use super::*;
use std::collections::HashMap;
use sa_base::{capability, release_prov,
              sa_types, syntax, trap, util};
use sa_front::{cap_contract, flattener,
               referee};
use sa_opt::{constprop_asm, dataflow,
             dataflow2, dce, inline_asm};
use sa_emit::{builtins, emit_function,
              sa_regalloc, ALLOC_OUTLINE_ASM,
              BUILTIN_EXTERNS_RAW,
              CLEAR_OUTLINE_ASM,
              RUNTIME_ALIAS_ASM, TAIL_ASM,
              USAGE_TEXT, VERSION_STRING};
use sa_interp::interp;
use crate::{emit_wasm, sla_front};
"""
LEAF_HEADER = """use super::*;
use sa_base::{sa_types, syntax};
"""


def cls(n):
    if n.startswith(("ec_", "EC_")):
        return "ec"
    if n.startswith(("ej_", "EJ_", "Ej")):
        return "ej"
    return "cli"


def partition(fam_items, crates):
    names = {i["name"] for i in fam_items}
    deps = {}
    for i in fam_items:
        ids = set(re.findall(r"[A-Za-z_][A-Za-z0-9_]*",
                             I.strip_strings(i["text"])))
        deps[i["name"]] = (ids & names) - {i["name"]}
    order, done, pending = [], set(), list(fam_items)
    while pending:
        ready = [i for i in pending if deps[i["name"]] <= done]
        assert ready, "cycle"
        for i in ready:
            order.append(i)
            done.add(i["name"])
            pending.remove(i)
    remaining = sum(len(i["text"]) for i in order)
    chunks, cur, cur_bytes = [], [], 0
    for i in order:
        target = remaining / (len(crates) - len(chunks))
        if cur and cur_bytes + len(i["text"]) > target \
                and len(chunks) < len(crates) - 1:
            chunks.append(cur)
            remaining -= cur_bytes
            cur, cur_bytes = [], 0
        cur.append(i)
        cur_bytes += len(i["text"])
    chunks.append(cur)
    assert len(chunks) == len(crates), [len(c) for c in chunks]
    return dict(zip(crates, chunks))


def write_crate(name, fam_items, upstream, header):
    d = DST / name
    d.mkdir(parents=True)
    pieces, cur, cur_lines = [], [], 0
    for i in fam_items:
        lines = i["text"].count("\n") + 1
        if cur and cur_lines + lines > 900:
            pieces.append(cur)
            cur, cur_lines = [], 0
        cur.append(i)
        cur_lines += lines
    if cur:
        pieces.append(cur)
    for idx, piece in enumerate(pieces, 1):
        txt = (f"// sart round21 line3: {name} piece "
               f"{idx}/{len(pieces)} (item-level move from "
               f"app::glue)\n" + header + "\n"
               + "\n".join(i["text"] for i in piece))
        (d / f"p{idx:02d}.rt").write_text(txt)
    root = [f"// sart round21 line3: crate {name} "
            f"(glue split, item-level move)"]
    root += [f"pub use {upstream[-1]}::*;"] if upstream else []
    root += [f"pub mod p{idx:02d};"
             for idx in range(1, len(pieces) + 1)]
    root += [f"pub use p{idx:02d}::*;"
             for idx in range(1, len(pieces) + 1)]
    (d / f"{name}.rt").write_text("\n".join(root) + "\n")
    return len(pieces)


def main():
    if (B / "layout3").exists():
        shutil.rmtree(B / "layout3")
    DST.mkdir(parents=True)
    for crate in ("sa_base", "sa_front", "sa_opt", "sa_emit",
                  "sa_interp", "obj_parse", "obj_encode",
                  "sa_sla", "sa_wasm"):
        shutil.copytree(SRC / crate, DST / crate)
    items = I.load()
    fam = {c: [i for i in items if cls(i["name"]) == c]
           for c in ("cli", "ec", "ej")}
    manifest = {}
    for crates, key in ((EC, "ec"), (EJ, "ej")):
        parts = partition(fam[key], crates)
        for idx, name in enumerate(crates):
            npieces = write_crate(name, parts[name],
                                  crates[:idx], LEAF_HEADER)
            manifest[name] = {
                "items": [i["name"] for i in parts[name]],
                "bytes": sum(len(i["text"])
                             for i in parts[name]),
                "pieces": npieces, "upstream": crates[:idx]}
    # app = cli items only, original header, root re-exports ec/ej
    npieces = write_crate("app", fam["cli"], [], CLI_HEADER)
    # write_crate put pieces at app/p*.rt; app root needs main +
    # module re-exports like layout2 app.rt. Rewrite root, move
    # pieces under app/glue/ to keep cli header super::* meaning.
    app = DST / "app"
    glue = app / "glue"
    glue.mkdir()
    for p in sorted(app.glob("p*.rt")):
        p.rename(glue / p.name)
    mods = "\n".join(f"    pub mod p{idx:02d};"
                     for idx in range(1, npieces + 1))
    uses = "\n".join(f"    pub use p{idx:02d}::*;"
                     for idx in range(1, npieces + 1))
    (app / "app.rt").write_text(f"""// sart round21 line3: crate app = cli items only
// (ec/ej split into sa_ec_*/sa_ej_* crates)
pub use sa_sla as sla_front;
pub use sa_wasm as emit_wasm;
pub use sa_base::{{capability, release_prov, sa_types,
                   syntax, trap, util}};
pub use sa_front::{{cap_contract, flattener, referee}};
pub use sa_opt::{{constprop_asm, dataflow, dataflow2,
                 dce, inline_asm}};
pub use sa_emit::{{builtins, emit_function, sa_regalloc,
                  ALLOC_OUTLINE_ASM, BUILTIN_EXTERNS_RAW,
                  CLEAR_OUTLINE_ASM, RUNTIME_ALIAS_ASM,
                  TAIL_ASM, USAGE_TEXT, VERSION_STRING}};
pub use sa_interp::interp;
pub use sa_ec_d::*;
pub use sa_ej_c::*;
fn main() -> u8 {{ glue::main_impl() }}
pub mod glue {{
    pub use sa_ec_d::*;
    pub use sa_ej_c::*;
{mods}
{uses}
}}
pub use glue::*;
""")
    manifest["app"] = {"items": [i["name"] for i in fam["cli"]],
                       "bytes": sum(len(i["text"])
                                    for i in fam["cli"]),
                       "pieces": npieces,
                       "upstream": EC + EJ}
    (B / "logs").mkdir(exist_ok=True)
    (B / "logs/manifest.json").write_text(
        json.dumps(manifest, indent=1) + "\n")
    rt = list(DST.rglob("*.rt"))
    print("layout3 .rt", len(rt), "max lines",
          max(len(p.read_text().splitlines()) for p in rt))
    for name, m in manifest.items():
        print(name, len(m["items"]), "items", m["bytes"],
              "bytes", m["pieces"], "pieces")


if __name__ == "__main__":
    main()
