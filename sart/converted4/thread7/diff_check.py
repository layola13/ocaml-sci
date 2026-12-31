#!/usr/bin/env python3
"""Differential: rattle probe PROBE_DUMP vs OCaml oracle dump.
Oracle built from verbatim copies of sart-wt/lib subset in /tmp
(sart-wt read-only). Byte-identical stdout required."""
import os, shutil, subprocess, sys, tempfile

HERE = os.path.dirname(os.path.abspath(__file__))
LIB = os.path.expanduser("~/workspace/bear-ocaml/sart-wt/lib")
MODULES = ["sa_types", "trap", "util", "syntax", "capability",
           "cap_contract", "flattener", "referee", "sab", "compile"]

def main():
    tmp = tempfile.mkdtemp(prefix="sart_r4t7_oracle_")
    for m in MODULES:
        shutil.copy(os.path.join(LIB, m + ".ml"), tmp)
    for m in ["trap", "syntax"]:
        shutil.copy(os.path.join(LIB, m + ".mli"), tmp)
    shutil.copy(os.path.join(HERE, "diff", "ocaml_diff.ml"), tmp)
    srcs = []
    for m in MODULES:
        if os.path.exists(os.path.join(tmp, m + ".mli")):
            srcs.append(m + ".mli")
        srcs.append(m + ".ml")
    srcs.append("ocaml_diff.ml")
    cmd = ["ocamlopt", "-o", "oracle", "unix.cmxa"] + srcs
    r = subprocess.run(cmd, cwd=tmp, capture_output=True, text=True)
    print("+", " ".join(cmd), "rc=", r.returncode)
    if r.returncode != 0:
        print(r.stdout[-4000:]); print(r.stderr[-4000:]); return 1
    oracle = subprocess.run([os.path.join(tmp, "oracle")], cwd=HERE,
                            capture_output=True)
    env = dict(os.environ, PROBE_DUMP="1")
    rattle = subprocess.run([os.path.join(HERE, "bin", "probe_trap_compile")],
                            cwd=HERE, capture_output=True, env=env)
    print(f"oracle rc={oracle.returncode} bytes={len(oracle.stdout)} "
          f"stderr={len(oracle.stderr)}")
    print(f"rattle rc={rattle.returncode} bytes={len(rattle.stdout)} "
          f"stderr={len(rattle.stderr)}")
    os.makedirs(os.path.join(HERE, "logs"), exist_ok=True)
    open(os.path.join(HERE, "logs", "dump_oracle.txt"), "wb").write(oracle.stdout)
    open(os.path.join(HERE, "logs", "dump_rattle.txt"), "wb").write(rattle.stdout)
    if oracle.stdout == rattle.stdout and oracle.returncode == 0 \
            and rattle.returncode == 0:
        print(f"DIFF OK byte-identical {len(oracle.stdout)}B "
              f"lines={oracle.stdout.count(bytes([10]))}")
        return 0
    a = oracle.stdout.decode(errors="replace").splitlines()
    b = rattle.stdout.decode(errors="replace").splitlines()
    for i in range(max(len(a), len(b))):
        x = a[i] if i < len(a) else "<missing>"
        y = b[i] if i < len(b) else "<missing>"
        if x != y:
            print(f"line {i+1}:\n  oracle: {x}\n  rattle: {y}")
    return 1

if __name__ == "__main__":
    sys.exit(main())
