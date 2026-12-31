#!/usr/bin/env python3
"""Differential vs original OCaml cap_contract: build oracle from
copies of sart-wt/lib/{sa_types,syntax,trap,cap_contract}.ml in /tmp
(sart-wt untouched, bob/sci untouched), compare dump_text+dump_json
byte-for-byte with rattle probe PROBE_CASE=diff_dump, and check trap
messages for cap_fs_denied / fails_declared_escape / covered."""
import os
import shutil
import subprocess
import sys
import tempfile

HERE = os.path.dirname(os.path.abspath(__file__))
LIB = os.path.expanduser("~/workspace/bear-ocaml/sart-wt/lib")
BIN = os.path.join(HERE, "bin", "probe_cap_referee")


def main():
    tmp = tempfile.mkdtemp(prefix="cap-diff-")
    for f in ["sa_types.ml", "syntax.ml", "syntax.mli", "trap.ml",
              "trap.mli", "cap_contract.ml"]:
        shutil.copy(os.path.join(LIB, f), tmp)
    shutil.copy(os.path.join(HERE, "diff", "ocaml_diff.ml"), tmp)
    build = subprocess.run(
        ["ocamlc", "-o", "ocaml_diff", "sa_types.ml", "trap.mli",
         "trap.ml", "syntax.mli", "syntax.ml", "cap_contract.ml",
         "ocaml_diff.ml"],
        cwd=tmp, capture_output=True, text=True)
    if build.returncode != 0:
        sys.stdout.write(build.stdout + build.stderr)
        print("ocaml oracle build FAILED")
        return 1
    oracle = subprocess.run([os.path.join(tmp, "ocaml_diff")],
                            capture_output=True, text=True)
    rattle = subprocess.run([BIN], capture_output=True, text=True,
                            env=dict(os.environ, PROBE_CASE="diff_dump"))
    lines = oracle.stdout.splitlines(keepends=True)
    # last 3 lines are check_case results; dump is everything before
    dump_oracle = "".join(lines[:-3])
    checks = "".join(lines[-3:])
    ok = True
    if rattle.returncode != 0:
        ok = False
        print(f"rattle diff_dump rc={rattle.returncode}")
    if dump_oracle == rattle.stdout:
        print(f"dump_text+dump_json byte-identical "
              f"({len(dump_oracle.encode())} bytes)")
    else:
        ok = False
        print("DUMP DIFF oracle vs rattle:")
        print("--- oracle ---\n" + dump_oracle)
        print("--- rattle ---\n" + rattle.stdout)
    print("ocaml check oracle:\n" + checks, end="")
    # rattle trap messages for the same two cases must match oracle
    for name in ["cap_fs_denied", "fails_declared_escape"]:
        want = [l for l in checks.splitlines()
                if l.startswith(name + " TRAP ")][0].split(" TRAP ", 1)[1]
        r = subprocess.run([BIN], capture_output=True, text=True,
                           env=dict(os.environ, PROBE_CASE=name))
        match = want in r.stderr
        print(f"{name}: trap message {'identical' if match else 'DIFFERS'}")
        ok = ok and match
    log = os.path.join(HERE, "logs", "diff.log")
    with open(log, "w") as f:
        f.write("== oracle dump\n" + dump_oracle)
        f.write("== rattle dump\n" + rattle.stdout)
        f.write("== ocaml checks\n" + checks)
        f.write(f"result: {'PASS' if ok else 'FAIL'}\n")
    print("diff result:", "PASS" if ok else "FAIL")
    return 0 if ok else 1


if __name__ == "__main__":
    sys.exit(main())
