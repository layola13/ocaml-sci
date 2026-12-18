#!/usr/bin/env python3
"""WASM perf-pattern audit (unit 27).

Builds examples + corpus sample (every 8th demo, same set as
wasm_bench.py size) with SA_WASM_AUDIT=1; the emitter prints one
WASM_PERF_AUDIT stderr line per module counting hot patterns in
reachable defined functions: alloc sites by size kind, release
sites (total / owning-emitted), producer dsts with zero operand
uses (dead tee/set), single-use producers consumed by the next
instruction (stack-forwarding candidates), and branches whose
cond is a single-use compare in the same segment (cmp-br fusion
candidates).

Usage: wasm_perf_audit.py [corpus_root]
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
TMP = tempfile.mkdtemp(prefix="wasm_perf_audit_")
AUDIT = re.compile(
    r"WASM_PERF_AUDIT alloc_const=(\d+) alloc_reg=(\d+) release=(\d+) "
    r"release_owning=(\d+) dead_dst=(\d+) single_adj=(\d+) br=(\d+) "
    r"br_cmp_single=(\d+) if_br=(\d+) call=(\d+) load=(\d+) "
    r"store=(\d+) ptr_add=(\d+) memop=(\d+) rel_fresh=(\d+) "
    r"call_defined=(\d+) call_leaf_small=(\d+) mul_const=(\d+) "
    r"div_const=(\d+) extern_call=(\d+) tail_call_cand=(\d+) "
    r"store_load_fwd=(\d+) load_load_red=(\d+) select_cand=(\d+) "
    r"br_const=(\d+) mul_pow2=(\d+) div_pow2=(\d+) "
    r"cmp_imm_left=(\d+)")
KEYS = ("alloc_const", "alloc_reg", "release", "release_owning",
        "dead_dst", "single_adj", "br", "br_cmp_single", "if_br",
        "call", "load", "store", "ptr_add", "memop", "rel_fresh",
        "call_defined", "call_leaf_small", "mul_const", "div_const",
        "extern_call", "tail_call_cand", "store_load_fwd",
        "load_load_red", "select_cand", "br_const", "mul_pow2",
        "div_pow2", "cmp_imm_left")


def audit(name, src):
    out = os.path.join(TMP, name.replace("/", "_") + ".wasm")
    p = subprocess.run([SA, "build-wasm", src, "-o", out], env=ENV,
                       stdout=subprocess.PIPE, stderr=subprocess.PIPE)
    if p.returncode != 0:
        return None
    m = AUDIT.search(p.stderr.decode(errors="replace"))
    if not m:
        raise SystemExit(f"no WASM_PERF_AUDIT line for {name}: {p.stderr[:200]}")
    row = dict(zip(KEYS, (int(x) for x in m.groups())))
    row.update(name=name, wasm=os.path.getsize(out))
    return row


def report(label, rows, fails):
    tot = {k: sum(r[k] for r in rows) for k in KEYS}
    print(f"\n== {label}: built {len(rows)} build_fail {fails} ==")
    print(f"alloc const={tot['alloc_const']} reg={tot['alloc_reg']} "
          f"release={tot['release']} owning={tot['release_owning']}")
    print(f"dead_dst={tot['dead_dst']} single_adj={tot['single_adj']} "
          f"br={tot['br']} br_cmp_single={tot['br_cmp_single']} if_br={tot['if_br']}")
    print(f"call={tot['call']} load={tot['load']} store={tot['store']} "
          f"ptr_add={tot['ptr_add']} memop={tot['memop']}")
    print(f"rel_fresh={tot['rel_fresh']} call_defined={tot['call_defined']} "
          f"call_leaf_small={tot['call_leaf_small']} "
          f"mul_const={tot['mul_const']} div_const={tot['div_const']} "
          f"extern_call={tot['extern_call']} "
          f"tail_call_cand={tot['tail_call_cand']}")
    print(f"store_load_fwd={tot['store_load_fwd']} "
          f"load_load_red={tot['load_load_red']} "
          f"select_cand={tot['select_cand']} br_const={tot['br_const']} "
          f"mul_pow2={tot['mul_pow2']} div_pow2={tot['div_pow2']} "
          f"cmp_imm_left={tot['cmp_imm_left']}")
    for r in sorted(rows, key=lambda r: -r["single_adj"])[:10]:
        if r["single_adj"] == 0:
            break
        print(f"  {r['name']}: wasm={r['wasm']} alloc_c={r['alloc_const']} "
              f"alloc_r={r['alloc_reg']} rel_own={r['release_owning']} "
              f"dead={r['dead_dst']} single_adj={r['single_adj']} "
              f"br_cmp={r['br_cmp_single']}")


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
