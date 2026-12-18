#!/usr/bin/env python3
"""WASM completeness gap audit (unit 39).

Diffs the interpreter's extern dispatch names (quoted sa_* strings in
lib/interp.ml) against names literally provided by the wasm host
(tools/wasm_*.mjs). Names the host builds dynamically are not seen;
treat the missing list as an upper bound and verify per family.
"""
import collections
import os
import re
import sys

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))


def interp_names():
    src = open(os.path.join(ROOT, "lib/interp.ml")).read()
    return set(re.findall(r'"(sa_[a-z0-9_]+)"', src))


def host_names():
    names = set()
    for f in os.listdir(os.path.join(ROOT, "tools")):
        if f.startswith("wasm") and f.endswith(".mjs"):
            src = open(os.path.join(ROOT, "tools", f)).read()
            names |= set(re.findall(r"\b(sa_[a-z0-9_]+)\b", src))
    return names


def main():
    interp, host = interp_names(), host_names()
    missing = sorted(interp - host)
    print(f"interp extern names: {len(interp)}")
    print(f"host provided names: {len(host & interp)} of interp set")
    print(f"missing: {len(missing)}")
    fam = collections.Counter(
        "_".join(n.split("_")[:3]) for n in missing)
    for name, count in fam.most_common():
        print(f"  {count:4d} {name}")
    if "--list" in sys.argv:
        for n in missing:
            print(n)


if __name__ == "__main__":
    main()
