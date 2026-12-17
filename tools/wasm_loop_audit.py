#!/usr/bin/env python3
"""WASM structured-loop audit (unit 22).

Builds examples + corpus sample (every 8th demo, same set as
wasm_bench.py size) with SA_WASM_AUDIT=1; the emitter prints one
WASM_LOOP_AUDIT stderr line per module classifying loop headers
(back-edge targets) in reachable defined functions: a header is a
structured-loop candidate when its extent [header, furthest
back-edge segment] is single-entry (no branch from outside into
the interior); candidates with a forward branch to a non-next
interior segment additionally need forward structuring.

Usage: wasm_loop_audit.py [corpus_root]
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
TMP = tempfile.mkdtemp(prefix="wasm_loop_audit_")
AUDIT = re.compile(
    r"WASM_LOOP_AUDIT funcs=(\d+) segs=(\d+) back_edges=(\d+) "
    r"headers=(\d+) cand=(\d+) cand_segs=(\d+) cand_fwd=(\d+)")


def audit(name, src):
    out = os.path.join(TMP, name.replace("/", "_") + ".wasm")
    p = subprocess.run([SA, "build-wasm", src, "-o", out], env=ENV,
                       stdout=subprocess.PIPE, stderr=subprocess.PIPE)
    if p.returncode != 0:
        return None
    m = AUDIT.search(p.stderr.decode(errors="replace"))
    if not m:
        raise SystemExit(f"no WASM_LOOP_AUDIT line for {name}: {p.stderr[:200]}")
    f, s, be, hd, c, cs, cf = (int(x) for x in m.groups())
    return dict(name=name, wasm=os.path.getsize(out), funcs=f, segs=s,
                back_edges=be, headers=hd, cand=c, cand_segs=cs,
                cand_fwd=cf)


def report(label, rows, fails):
    tot = {k: sum(r[k] for r in rows) for k in
           ("funcs", "segs", "back_edges", "headers", "cand",
            "cand_segs", "cand_fwd")}
    with_loop = [r for r in rows if r["headers"] > 0]
    print(f"\n== {label}: built {len(rows)} build_fail {fails} ==")
    print(f"funcs={tot['funcs']} segs={tot['segs']} "
          f"back_edges={tot['back_edges']} headers={tot['headers']} "
          f"modules_with_loops={len(with_loop)}/{len(rows)}")
    print(f"single-entry candidates={tot['cand']} "
          f"({100.0 * tot['cand'] / max(tot['headers'], 1):.1f}% of headers), "
          f"candidate segs={tot['cand_segs']} "
          f"({100.0 * tot['cand_segs'] / max(tot['segs'], 1):.1f}% of segs, "
          f"nested extents double-counted)")
    print(f"candidates needing forward structuring={tot['cand_fwd']}, "
          f"clean={tot['cand'] - tot['cand_fwd']}, "
          f"multi-entry headers={tot['headers'] - tot['cand']}")
    for r in sorted(rows, key=lambda r: -r["headers"])[:10]:
        if r["headers"] == 0:
            break
        print(f"  {r['name']}: wasm={r['wasm']} funcs={r['funcs']} "
              f"segs={r['segs']} headers={r['headers']} cand={r['cand']} "
              f"cand_fwd={r['cand_fwd']}")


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
