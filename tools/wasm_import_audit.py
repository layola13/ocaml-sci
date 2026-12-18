#!/usr/bin/env python3
"""WASM extern-import audit (unit 17).

Builds examples + corpus sample (every 8th demo, same set as
wasm_bench.py size) plus the two known import-heavy cases with
SA_WASM_AUDIT=1; the emitter prints one WASM_AUDIT stderr line per
module (imports total vs reachable-from-roots, entry bytes as
emitted). Aggregates unused-import count/bytes share.

Usage: wasm_import_audit.py [corpus_root]
Env: SA_STD_PATH defaults to <corpus>/sa_std.
"""
import os
import re
import statistics
import subprocess
import sys
import tempfile

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
SA = os.path.join(ROOT, "_build/default/bin/main.exe")
CORPUS = sys.argv[1] if len(sys.argv) > 1 else os.path.expanduser("~/workspace/sci-corpus")
ENV = dict(os.environ, SA_STD_PATH=os.path.join(CORPUS, "sa_std"),
           SA_WASM_AUDIT="1")
TMP = tempfile.mkdtemp(prefix="wasm_import_audit_")
AUDIT = re.compile(
    r"WASM_AUDIT imports=(\d+) used=(\d+) import_bytes=(\d+) "
    r"used_bytes=(\d+) defined=(\d+) dead_defined=(\d+)")


def audit(name, src):
    out = os.path.join(TMP, name.replace("/", "_") + ".wasm")
    p = subprocess.run([SA, "build-wasm", src, "-o", out], env=ENV,
                       stdout=subprocess.PIPE, stderr=subprocess.PIPE)
    if p.returncode != 0:
        return None
    m = AUDIT.search(p.stderr.decode(errors="replace"))
    if not m:
        raise SystemExit(f"no WASM_AUDIT line for {name}: {p.stderr[:200]}")
    imp, used, ib, ub, defined, dead = (int(x) for x in m.groups())
    return dict(name=name, wasm=os.path.getsize(out), imports=imp,
                used=used, import_bytes=ib, used_bytes=ub,
                defined=defined, dead=dead)


def report(label, rows, fails):
    tot_i = sum(r["imports"] for r in rows)
    tot_u = sum(r["used"] for r in rows)
    tot_ib = sum(r["import_bytes"] for r in rows)
    tot_ub = sum(r["used_bytes"] for r in rows)
    tot_w = sum(r["wasm"] for r in rows)
    with_unused = [r for r in rows if r["imports"] > r["used"]]
    print(f"\n== {label}: built {len(rows)} build_fail {fails} ==")
    print(f"imports total={tot_i} used={tot_u} unused={tot_i - tot_u} "
          f"({100.0 * (tot_i - tot_u) / max(tot_i, 1):.1f}% of imports)")
    print(f"import entry bytes total={tot_ib} used={tot_ub} "
          f"unused={tot_ib - tot_ub} "
          f"({100.0 * (tot_ib - tot_ub) / max(tot_w, 1):.2f}% of wasm bytes)")
    print(f"modules with unused imports: {len(with_unused)}/{len(rows)}; "
          f"median imports/module={statistics.median([r['imports'] for r in rows]):.0f} "
          f"median unused/module={statistics.median([r['imports'] - r['used'] for r in rows]):.0f}")
    for r in sorted(rows, key=lambda r: -(r["import_bytes"] - r["used_bytes"]))[:10]:
        if r["imports"] == r["used"]:
            break
        print(f"  {r['name']}: wasm={r['wasm']} imports={r['imports']} "
              f"used={r['used']} unused_bytes={r['import_bytes'] - r['used_bytes']}")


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

    print("\n== import-heavy cases ==")
    for name, src in [
            ("rosetta/81_kv_store",
             os.path.join(CORPUS, "demos/rosetta/81_kv_store/main.sa")),
            ("js/963_stringbuf_mem_free",
             os.path.join(CORPUS, "demos/js/963_stringbuf_mem_free/main.sa"))]:
        r = audit(name, src)
        print(f"  {name}: {r}")


if __name__ == "__main__":
    main()
