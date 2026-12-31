#!/usr/bin/env python3
"""Negative probe cases: each must trap (SIGILL, shell rc=132) and
stderr must equal the OCaml oracle's caught trap_human exactly
(diff/ocaml_neg.ml, lib subset copied verbatim to /tmp).
sab_deferred: OCaml raises Sab.Deferred(msg); rattle panic is
silent, so only rc is asserted and the message is oracle-side."""
import os, shutil, subprocess, sys, tempfile

HERE = os.path.dirname(os.path.abspath(__file__))
LIB = os.path.expanduser("~/workspace/bear-ocaml/sart-wt/lib")
MODULES = ["sa_types", "trap", "util", "syntax", "capability",
           "cap_contract", "flattener", "referee", "sab", "compile"]
CASES = ["forbidden_syntax", "duplicate_def", "unknown_register",
         "memory_leak", "fn_size_limit", "import_missing",
         "import_unresolved", "sab_deferred"]

def build_oracle():
    tmp = tempfile.mkdtemp(prefix="sart_r4t7_neg_")
    for m in MODULES:
        shutil.copy(os.path.join(LIB, m + ".ml"), tmp)
    for m in ["trap", "syntax"]:
        shutil.copy(os.path.join(LIB, m + ".mli"), tmp)
    shutil.copy(os.path.join(HERE, "diff", "ocaml_neg.ml"), tmp)
    srcs = []
    for m in MODULES:
        if os.path.exists(os.path.join(tmp, m + ".mli")):
            srcs.append(m + ".mli")
        srcs.append(m + ".ml")
    srcs.append("ocaml_neg.ml")
    r = subprocess.run(["ocamlopt", "-o", "oracle_neg", "unix.cmxa"] + srcs,
                       cwd=tmp, capture_output=True, text=True)
    if r.returncode != 0:
        print(r.stdout[-3000:]); print(r.stderr[-3000:]); sys.exit(1)
    return os.path.join(tmp, "oracle_neg")

def main():
    oracle = subprocess.run([build_oracle()], cwd=HERE,
                            capture_output=True, text=True)
    want = {}
    for line in oracle.stdout.splitlines():
        case, _, rest = line.partition(" ")
        want[case] = rest
    bad = 0
    lines = []
    for case in CASES:
        env = dict(os.environ, PROBE_CASE=case)
        r = subprocess.run([os.path.join(HERE, "bin", "probe_trap_compile")],
                           cwd=HERE, capture_output=True, text=True, env=env)
        err = r.stderr.strip().replace("\n", "\\n")
        trapped = r.returncode in (132, -4) and "did NOT trap" not in r.stdout
        if case == "sab_deferred":
            ok = trapped and want.get(case, "").startswith("DEFERRED ")
            detail = f"oracle={want.get(case)!r} rattle_stderr={err!r} (panic silent)"
        else:
            ok = trapped and err == want.get(case)
            detail = f"stderr={err!r}"
            if not ok:
                detail += f" oracle={want.get(case)!r}"
        lines.append(f"{case}: rc={r.returncode} ok={ok} {detail}")
        print(lines[-1])
        if not ok:
            bad += 1
    print(f"negatives {len(CASES)-bad}/{len(CASES)}")
    lines.append(f"negatives {len(CASES)-bad}/{len(CASES)}")
    os.makedirs(os.path.join(HERE, "logs"), exist_ok=True)
    open(os.path.join(HERE, "logs", "negative.log"), "w").write(
        "\n".join(lines) + "\n")
    return 1 if bad else 0

if __name__ == "__main__":
    sys.exit(main())
