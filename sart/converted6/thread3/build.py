#!/usr/bin/env python3
"""Assemble parts/*.rtfrag (sorted) into src/app.rt and build with
rattle + precompiled .rti std reuse (rt-refactor-pilot bench.py
reuse recipe, same as round1 thread1/2/5)."""
import glob
import os
import subprocess
import sys
import time

HERE = os.path.dirname(os.path.abspath(__file__))
PRE = os.path.expanduser("~/workspace/bear-ocaml/rt-refactor-pilot-20261231/pre")
RATTLE = os.path.expanduser(
    "~/workspace/bear-ocaml/rattle-compare-20261227/pkg/rattle")


def assemble():
    parts = sorted(glob.glob(os.path.join(HERE, "parts", "*.rtfrag")))
    out = os.path.join(HERE, "src", "app.rt")
    os.makedirs(os.path.dirname(out), exist_ok=True)
    with open(out, "w") as f:
        for p in parts:
            f.write(open(p).read())
            f.write("\n")
    return out


def build(src, out):
    cmd = [RATTLE, "build",
           f"core={PRE}/core.rti",
           f"os={PRE}/os.rti,core",
           f"access={PRE}/access.rti,core,os",
           f"global={PRE}/global.rti,core",
           f"heap={PRE}/heap.rti,core,access,os",
           f"alloc={PRE}/alloc.rti,core,global",
           f"std={PRE}/std.rti,core,access,alloc,global,heap,os",
           f"app={src},core,std",
           "--crate-name", "app", "--output", out, "--unproved",
           "--library-crates", "core,alloc,os,access,heap,global,std"]
    t0 = time.time()
    r = subprocess.run(cmd, capture_output=True, text=True)
    wall = time.time() - t0
    sys.stdout.write(r.stdout)
    sys.stderr.write(r.stderr)
    errs = (r.stdout + r.stderr).count("error")
    print(f"build rc={r.returncode} error_mentions={errs} wall={wall:.2f}s")
    return r.returncode


if __name__ == "__main__":
    src = assemble()
    lines = sum(1 for _ in open(src))
    print(f"app.rt lines={lines}")
    out = os.path.join(HERE, "bin", "probe_inline_constprop_dce")
    os.makedirs(os.path.dirname(out), exist_ok=True)
    rc = build(src, out)
    if rc == 0:
        r = subprocess.run([out], capture_output=True, text=True)
        sys.stdout.write(r.stdout)
        sys.stderr.write(r.stderr)
        print(f"probe run rc={r.returncode} (42=all pass) "
              f"bin_size={os.path.getsize(out)}")
    sys.exit(rc)
