#!/usr/bin/env python3
"""Machine audit: OCaml top-level lets vs rattle pub fns per module."""
import os, re
HERE = os.path.dirname(os.path.abspath(__file__))
LIB = os.path.expanduser("~/workspace/bear-ocaml/sart-wt/lib")
MODS = [("dce", "16_dce.rtfrag"), ("constprop_asm", "17_constprop.rtfrag"),
        ("inline_asm", "18_inline.rtfrag")]
for mod, frag in MODS:
    ml = open(os.path.join(LIB, mod + ".ml")).read()
    rt = open(os.path.join(HERE, "parts", frag)).read()
    lets = [x for x in re.findall(r"^(?:let|and) (?:rec )?([a-z_][a-z0-9_]*)", ml, re.M)]
    fns = re.findall(r"(?:pub )?(?:fn|const) ([a-z_][a-z0-9_]*)", rt)
    missing = [x for x in lets if x not in fns]
    print(f"{mod}: ocaml_top_lets={len(lets)} rattle_pub_fns={len(fns)} "
          f"missing={missing}")
    print(f"  ocaml_lines={ml.count(chr(10))+1} rtfrag_lines={rt.count(chr(10))+1}")
