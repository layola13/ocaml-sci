#!/usr/bin/env python3
"""Generate batch-2 mega scenarios 10..14: every name gated on in
emit_asm.ml 15468..36154 (declared/defined/called literals,
exists_declared/exists_undef raw lists, simple/install/thr_stub
args, List.iter nm lists) as sigs, in extern / defined / mixed
postures x static / dynamic / runtime. Template interiors and
comments are excluded from name extraction."""
import pathlib, re

B = pathlib.Path(__file__).resolve().parent.parent
SRC = pathlib.Path.home() / "workspace/bear-ocaml/sart-wt/lib/emit_asm.ml"
lines = SRC.read_text(encoding="utf-8").split("\n")
START, END = 15468, 36154

names, seen = [], set()
def add(n):
    if n not in seen and re.fullmatch(r'[A-Za-z_][A-Za-z0-9_]*', n):
        seen.add(n); names.append(n)

inraw = incomment = False
raw_is_names = False
for i in range(START, END + 1):
    l = lines[i - 1]; t = l.strip()
    if inraw:
        if raw_is_names:
            head = l.split("|}", 1)[0]
            for w in head.split(): add(w)
        if "|}" in l:
            inraw = False; raw_is_names = False
        continue
    if incomment:
        if "*)" in l: incomment = False
        continue
    if t.startswith("(*"):
        if "*)" not in t[2:]: incomment = True
        continue
    for m in re.finditer(r'\b(?:declared|defined|called)\s+"([^"]*)"', l):
        add(m.group(1))
    for m in re.finditer(r'\b(?:simple|install|thr_stub)\s+"([^"]*)"', l):
        add(m.group(1))
    if "exists_declared {|" in l or "exists_undef {|" in l or \
       t == "let unix_names =" or t.startswith("{|sa_unix_"):
        # raw name list: words until |}
        seg = l.split("{|", 1)[1] if "{|" in l else ""
        if "|}" in seg:
            for w in seg.split("|}", 1)[0].split(): add(w)
        else:
            for w in seg.split(): add(w)
            inraw = True; raw_is_names = True
        continue
    if t.startswith("[ \"npm_"):
        for m in re.finditer(r'"([^"]*)"', l): add(m.group(1))
        continue
    if t.startswith("e {|"):
        if "|}" not in l.split("{|", 1)[1]: inraw = True
        continue

print(f"batch2 gated names: {len(names)}")

def write(fname, link, mode, xmm, kind_fn, main_kind="normal"):
    out = [f"link {link}", f"mode {mode}", f"env xmm15 {xmm}",
           f"sig main {main_kind} 0 i64 0"]
    for idx, n in enumerate(names):
        if n == "main": continue
        out.append(f"sig {n} {kind_fn(idx, n)} 1 i64 0")
    (B / "scenarios" / fname).write_text("\n".join(out) + "\n")
    print(fname, len(out) - 3, "sigs")

write("10_mega_static_extern.txt", "static", "whole", 0, lambda i, n: "extern")
write("11_mega_dynamic_extern.txt", "dynamic", "whole", 0, lambda i, n: "extern")
write("12_mega_runtime_extern.txt", "static", "runtime", 0,
      lambda i, n: "extern", main_kind="extern")
write("13_mega_static_defined.txt", "static", "whole", 0, lambda i, n: "normal")
write("14_mega_mixed_xmm15.txt", "static", "whole", 1,
      lambda i, n: "normal" if i % 2 == 0 else "extern")
