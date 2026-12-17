#!/usr/bin/env python3
"""WASM assign-copy audit (unit 23).

Builds examples + corpus sample (every 8th demo, same set as
wasm_bench.py size) with SA_WASM_AUDIT=1; the emitter prints one
WASM_COPY_AUDIT stderr line per module classifying copy
instructions in reachable defined functions: assigns (reg-src /
self / dead-dst), producer-adjacent single-use assigns (previous
instruction in the segment defines the source, whose only operand
use is the copy) and the eligible subset (same wty, no
release/move of the source), other copies (borrow/raw_cast/
assume_safe/assume_borrow/try) with their eligible subset, and
fallible status copies riding along.

Usage: wasm_copy_audit.py [corpus_root]
Env: SA_STD_PATH defaults to <corpus>/sa_std.
"""
import os
import re
import subprocess
import sys
import tempfile

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
SA = os.path.join(ROOT, "_build/default/bin/main.exe")
CORPUS = sys.argv[1] if len(sys.argv) > 1 else os.path.expanduser("~/workspace/sci-corpus")
ENV = dict(os.environ, SA_STD_PATH=os.path.join(CORPUS, "sa_std"),
           SA_WASM_AUDIT="1")
TMP = tempfile.mkdtemp(prefix="wasm_copy_audit_")
AUDIT = re.compile(
    r"WASM_COPY_AUDIT assigns=(\d+) reg_src=(\d+) self=(\d+) "
    r"dead_dst=(\d+) prod_adj=(\d+) elig=(\d+) other=(\d+) "
    r"other_elig=(\d+) status=(\d+)")
KEYS = ("assigns", "reg_src", "self", "dead_dst", "prod_adj",
        "elig", "other", "other_elig", "status")


def audit(name, src):
    out = os.path.join(TMP, name.replace("/", "_") + ".wasm")
    p = subprocess.run([SA, "build-wasm", src, "-o", out], env=ENV,
                       stdout=subprocess.PIPE, stderr=subprocess.PIPE)
    if p.returncode != 0:
        return None
    m = AUDIT.search(p.stderr.decode(errors="replace"))
    if not m:
        raise SystemExit(f"no WASM_COPY_AUDIT line for {name}: {p.stderr[:200]}")
    row = dict(zip(KEYS, (int(x) for x in m.groups())))
    row["name"] = name
    row["wasm"] = os.path.getsize(out)
    return row


def report(label, rows, fails):
    tot = {k: sum(r[k] for r in rows) for k in KEYS}
    copies = tot["reg_src"] + tot["other"]
    elim = tot["elig"] + tot["other_elig"] + tot["self"] + tot["dead_dst"]
    print(f"\n== {label}: built {len(rows)} build_fail {fails} ==")
    print(f"assigns={tot['assigns']} reg_src={tot['reg_src']} "
          f"self={tot['self']} dead_dst={tot['dead_dst']} "
          f"prod_adj={tot['prod_adj']} elig={tot['elig']}")
    print(f"other_copies={tot['other']} other_elig={tot['other_elig']} "
          f"status_copies={tot['status']}")
    print(f"reg copies total={copies} eliminable~{elim} "
          f"({100.0 * elim / max(copies, 1):.1f}%), "
          f"~{4 * elim}B of get/set pairs at 2B each")
    for r in sorted(rows, key=lambda r: -(r["elig"] + r["other_elig"]))[:10]:
        if r["elig"] + r["other_elig"] == 0:
            break
        print(f"  {r['name']}: wasm={r['wasm']} assigns={r['assigns']} "
              f"reg_src={r['reg_src']} elig={r['elig']} "
              f"other={r['other']} other_elig={r['other_elig']}")


def main():
    ex = sorted(f[:-3] for f in os.listdir(os.path.join(ROOT, "examples"))
                if f.endswith(".sa"))
    rows, fails = [], 0
    for n in ex:
        r = audit("examples/" + n, os.path.join(ROOT, "examples", n + ".sa"))
        if r is None:
            fails += 1
        else:
            rows.append(r)
    report("examples", rows, fails)

    demos = []
    for suite in ("rosetta", "js"):
        base = os.path.join(CORPUS, "demos", suite)
        for name in sorted(os.listdir(base)):
            p = os.path.join(base, name, "main.sa")
            if os.path.exists(p):
                demos.append((f"{suite}/{name}", p))
    rows, fails = [], 0
    for name, src in demos[::8]:
        r = audit(name, src)
        if r is None:
            fails += 1
        else:
            rows.append(r)
    report("corpus-sample-every8", rows, fails)


if __name__ == "__main__":
    main()
