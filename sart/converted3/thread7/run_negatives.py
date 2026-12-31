#!/usr/bin/env python3
"""Run every PROBE_CASE negative; each must trap SIGILL (shell rc=132, subprocess -4) with the
expected trap text on stderr. Writes logs/negative.log."""
import os
import subprocess
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
BIN = os.path.join(HERE, "bin", "probe_cap_referee")

CASES = [
    # round2 referee negatives (regression under real syntax+cap)
    ("double_release", "UseAfterMove"),
    ("leak", "MemoryLeak"),
    ("unknown_callee", "CapabilityMismatch"),
    ("borrow_conflict", "BorrowConflict"),
    ("duplicate_label", "DuplicateLabel"),
    ("fallthrough", "FallthroughForbidden"),
    ("phi_conflict", "PhiStateConflict"),
    ("fn_size", "FnSizeLimitExceeded"),
    ("taken_twice", "UseAfterMove"),
    # cap_contract negatives (FS/NET default ON)
    ("cap_fs_denied", "holds none but calls 'sa_fs_open' which requires cap_fs"),
    ("cap_net_via_helper", "holds cap_fs but calls 'helper' which requires cap_net"),
    ("forged_assume", "forged assume_cap cap_fs from 'contract:nope:1'"),
    ("macro_assume", "macro-generated assume_cap cap_fs"),
    ("macro_register", "macro-generated contract registration 'c1'"),
    ("register_inside", "registered inside a function body"),
    ("register_twice", "registered twice"),
    ("token_twice", "capability token 'tok' in function 'f' used more than once"),
    ("token_copy", "capability token 'tok' in function 'f' may not be copied"),
    ("indirect_annotated", "indirect call whose FS/NET requirement cannot be proven"),
    ("assert_cap_denied", "assert_cap cap_net in function 'g' which holds none"),
    ("both_hold_renounce", "both holds and renounces cap_fs"),
    ("fails_declared_escape", "declares fails none but requires fails io"),
    ("fails_via_helper", "function 'f' declares fails none"),
    ("handle_forged", "forged handle fails=io from 'contract:x:1'"),
    ("handle_after_call", "declares fails none but requires fails io"),
    ("assume_after_call", "holds none but calls 'sa_fs_open'"),
    ("pred_contradict_assume", "contradicts earlier assumed predicates"),
    ("pred_assert_contradict", "assert_pred x gt in function 'main' contradicts"),
    ("pred_ne_assume", "is not a linear constraint"),
    ("pred_undefined", "assume_pred on undefined register 'z'"),
    ("unknown_cap", "unknown capability 'cap_disk'"),
]

def main():
    lines = []
    bad = 0
    for name, want in CASES:
        env = dict(os.environ, PROBE_CASE=name)
        r = subprocess.run([BIN], capture_output=True, text=True, env=env)
        ok = r.returncode in (132, -4) and want in r.stderr
        if not ok:
            bad += 1
        lines.append(f"== {name} rc={r.returncode} "
                     f"{'OK' if ok else 'BAD want=' + want!r}")
        lines.append((r.stderr + r.stdout).strip())
    lines.append(f"negatives: {len(CASES) - bad}/{len(CASES)} trap as expected")
    out = "\n".join(lines) + "\n"
    os.makedirs(os.path.join(HERE, "logs"), exist_ok=True)
    with open(os.path.join(HERE, "logs", "negative.log"), "w") as f:
        f.write(out)
    sys.stdout.write(out)
    return 1 if bad else 0

if __name__ == "__main__":
    sys.exit(main())
