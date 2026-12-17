#!/usr/bin/env python3
"""WASM size/perf bench: wasm (node host) vs interp oracle.

Size: every examples/*.sa + corpus sample (every 8th demo, sorted)
built with `sa build-wasm`; reports wasm bytes, gzip-9 bytes and
wasm/source ratio distribution (min/median/p90/max) + largest 10.
Build failures (expected-reject demos) are counted, not sized.

Perf: process wall time, median of N reps after 1 warmup.
  baselines: `node -e ''`, node host on hello.wasm, `sa run hello.sa`,
             `sa build-wasm hello.sa` (compile time).
  examples as-is (startup-dominated) + synthetic compute cases
  (fib recursion / loop sum / alloc churn / mem scan) generated
  below; stdout+rc cross-checked wasm vs interp before timing.
Network examples are excluded from perf (peer-dependent); they are
in the size set. Net = median - own-runtime hello baseline.

Usage: wasm_bench.py [corpus_root] [reps]
Env: SA_STD_PATH defaults to <corpus>/sa_std.
"""
import gzip
import os
import statistics
import subprocess
import sys
import tempfile
import time

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
SA = os.path.join(ROOT, "_build/default/bin/main.exe")
HOST = os.path.join(ROOT, "tools/wasm_run.mjs")
CORPUS = sys.argv[1] if len(sys.argv) > 1 else os.path.expanduser("~/workspace/sci-corpus")
REPS = int(sys.argv[2]) if len(sys.argv) > 2 else 9
ENV = dict(os.environ, SA_STD_PATH=os.path.join(CORPUS, "sa_std"),
           # unit 25: V8 compile cache for the node host scripts
           NODE_COMPILE_CACHE=os.path.join(
               tempfile.gettempdir(), "wasm_node_ccache"))
TMP = tempfile.mkdtemp(prefix="wasm_bench_")


def run(cmd, timeout=120):
    p = subprocess.run(cmd, env=ENV, timeout=timeout,
                       stdout=subprocess.PIPE, stderr=subprocess.PIPE)
    return p.returncode, p.stdout, p.stderr


def build(src, name):
    out = os.path.join(TMP, name + ".wasm")
    rc, _, err = run([SA, "build-wasm", src, "-o", out])
    return (out if rc == 0 else None), err


def pct(xs, q):
    xs = sorted(xs)
    return xs[min(len(xs) - 1, int(q * len(xs)))]


def dist(label, xs, fmt="{:.0f}"):
    print(f"{label}: n={len(xs)} min={fmt.format(min(xs))} "
          f"median={fmt.format(statistics.median(xs))} "
          f"p90={fmt.format(pct(xs, 0.9))} max={fmt.format(max(xs))}")


def size_set(label, items):
    rows, fails = [], 0
    for name, src in items:
        wasm, _ = build(src, label + "_" + name.replace("/", "_"))
        if wasm is None:
            fails += 1
            continue
        data = open(wasm, "rb").read()
        rows.append((name, os.path.getsize(src), len(data),
                     len(gzip.compress(data, 9))))
    print(f"\n== size: {label} (built {len(rows)}, build_fail {fails}) ==")
    dist("wasm bytes", [r[2] for r in rows])
    dist("gzip bytes", [r[3] for r in rows])
    dist("wasm/src  ", [r[2] / r[1] for r in rows], "{:.2f}")
    for r in sorted(rows, key=lambda r: -r[2])[:10]:
        print(f"  {r[0]}: src={r[1]} wasm={r[2]} gzip={r[3]} ratio={r[2]/r[1]:.2f}")
    return rows


def timed(cmd, reps=REPS):
    run(cmd)  # warmup
    ts = []
    for _ in range(reps):
        t0 = time.perf_counter()
        run(cmd)
        ts.append((time.perf_counter() - t0) * 1000)
    return statistics.median(ts), min(ts)


SYNTH = {
    "fib26": """
@extern sa_print_bytes(&msg: ptr, len: u64) -> void
@const OK_MSG = utf8:"ok\\n"
@const ERR_MSG = utf8:"err\\n"
@fib(n: i64) -> i64:
L_ENTRY:
    small = slt n, 2
    br small -> L_BASE, L_REC
L_BASE:
    !small
    return n
L_REC:
    !small
    n1 = sub n, 1
    a = call @fib(n1)
    !n1
    n2 = sub n, 2
    b = call @fib(n2)
    !n2
    !n
    s = add a, b
    !a
    !b
    return s
@main() -> i32:
L_ENTRY:
    r = call @fib(26)
    ok = eq r, 121393
    !r
    br ok -> L_OK, L_ERR
L_OK:
    !ok
    call @sa_print_bytes(&OK_MSG, 3)
    return 0
L_ERR:
    !ok
    call @sa_print_bytes(&ERR_MSG, 4)
    return 1
""",
    "loop_sum": """
@extern sa_print_bytes(&msg: ptr, len: u64) -> void
@const OK_MSG = utf8:"ok\\n"
@const ERR_MSG = utf8:"err\\n"
@main() -> i32:
L_ENTRY:
    i = 0
    acc = 0
    jmp L_LOOP
L_LOOP:
    done = sge i, 2000000
    br done -> L_CHECK, L_BODY
L_BODY:
    !done
    sq = mul i, i
    acc2 = add acc, sq
    !acc
    !sq
    acc = acc2
    i2 = add i, 1
    !i
    i = i2
    jmp L_LOOP
L_CHECK:
    !done
    !i
    ok = eq acc, ACCVAL
    !acc
    br ok -> L_OK, L_ERR
L_OK:
    !ok
    call @sa_print_bytes(&OK_MSG, 3)
    return 0
L_ERR:
    !ok
    call @sa_print_bytes(&ERR_MSG, 4)
    return 1
""",
    "alloc_churn": """
@extern sa_print_bytes(&msg: ptr, len: u64) -> void
@const OK_MSG = utf8:"ok\\n"
@const ERR_MSG = utf8:"err\\n"
@main() -> i32:
L_ENTRY:
    i = 0
    acc = 0
    jmp L_LOOP
L_LOOP:
    done = sge i, 50000
    br done -> L_CHECK, L_BODY
L_BODY:
    !done
    buf = alloc 256
    store buf+0, i as i64
    v = load buf+0 as i64
    acc2 = add acc, v
    !acc
    !v
    acc = acc2
    !buf
    i2 = add i, 1
    !i
    i = i2
    jmp L_LOOP
L_CHECK:
    !done
    !i
    ok = eq acc, 1249975000
    !acc
    br ok -> L_OK, L_ERR
L_OK:
    !ok
    call @sa_print_bytes(&OK_MSG, 3)
    return 0
L_ERR:
    !ok
    call @sa_print_bytes(&ERR_MSG, 4)
    return 1
""",
    "mem_scan": """
@extern sa_print_bytes(&msg: ptr, len: u64) -> void
@const OK_MSG = utf8:"ok\\n"
@const ERR_MSG = utf8:"err\\n"
@main() -> i32:
L_ENTRY:
    buf = alloc 1048576
    memset buf, 7, 1048576
    round = 0
    acc = 0
    jmp L_RLOOP
L_RLOOP:
    rdone = sge round, 2
    br rdone -> L_CHECK, L_RBODY
L_RBODY:
    !rdone
    i = 0
    jmp L_LOOP
L_LOOP:
    done = sge i, 1048576
    br done -> L_RDONE, L_BODY
L_BODY:
    !done
    cell = ptr_add buf, i
    v = load cell+0 as u8
    !cell
    acc2 = add acc, v
    !acc
    !v
    acc = acc2
    i2 = add i, 1
    !i
    i = i2
    jmp L_LOOP
L_RDONE:
    !done
    !i
    r2 = add round, 1
    !round
    round = r2
    jmp L_RLOOP
L_CHECK:
    !rdone
    !round
    !buf
    ok = eq acc, 14680064
    !acc
    br ok -> L_OK, L_ERR
L_OK:
    !ok
    call @sa_print_bytes(&OK_MSG, 3)
    return 0
L_ERR:
    !ok
    call @sa_print_bytes(&ERR_MSG, 4)
    return 1
""",
}


def main():
    print(f"machine: {os.uname().machine} cpus={os.cpu_count()} "
          f"node={subprocess.check_output(['node', '--version']).decode().strip()} reps={REPS}")
    ex = sorted(f[:-3] for f in os.listdir(os.path.join(ROOT, "examples"))
                if f.endswith(".sa"))
    size_set("examples", [(n, os.path.join(ROOT, "examples", n + ".sa")) for n in ex])

    demos = []
    for suite in ("rosetta", "js"):
        base = os.path.join(CORPUS, "demos", suite)
        for name in sorted(os.listdir(base)):
            p = os.path.join(base, name, "main.sa")
            if os.path.exists(p):
                demos.append((f"{suite}/{name}", p))
    size_set("corpus-sample-every8", demos[::8])

    if os.environ.get("SIZE_ONLY"):
        return
    hello_src = os.path.join(ROOT, "examples/hello.sa")
    hello_wasm, _ = build(hello_src, "hello")
    print("\n== perf baselines (median/min ms) ==")
    base = {}
    for label, cmd in [
            ("node -e ''", ["node", "-e", ""]),
            ("node host hello.wasm", ["node", HOST, hello_wasm]),
            ("sa run hello.sa", [SA, "run", hello_src]),
            ("sa build-wasm hello.sa", [SA, "build-wasm", hello_src, "-o",
                                        os.path.join(TMP, "hello2.wasm")])]:
        med, mn = timed(cmd)
        base[label] = med
        print(f"  {label}: {med:.1f}/{mn:.1f}")

    print("\n== perf examples as-is (median ms, wasm vs interp) ==")
    for n in ("hello", "fib", "vtable", "loop_mem", "host_text",
              "try_release", "release_provenance"):
        src = os.path.join(ROOT, "examples", n + ".sa")
        wasm, _ = build(src, "perf_" + n)
        w = timed(["node", HOST, wasm])[0]
        i = timed([SA, "run", src])[0]
        print(f"  {n}: wasm={w:.1f} interp={i:.1f} ratio={w/i:.2f}")

    acc = sum(i * i for i in range(2_000_000)) % (1 << 64)
    if acc >= (1 << 63):
        acc -= 1 << 64
    print("\n== perf synthetic compute (median ms; net = median - hello baseline) ==")
    for name, text in SYNTH.items():
        src = os.path.join(TMP, name + ".sa")
        open(src, "w").write(text.replace("ACCVAL", str(acc)))
        wasm, err = build(src, name)
        if wasm is None:
            print(f"  {name}: BUILD FAIL {err.decode()[:200]}")
            continue
        rcw, outw, _ = run(["node", HOST, wasm])
        rci, outi, _ = run([SA, "run", src])
        ok = (rcw, outw) == (rci, outi) and rcw == 0
        w = timed(["node", HOST, wasm])[0]
        i = timed([SA, "run", src])[0]
        wn = w - base["node host hello.wasm"]
        in_ = i - base["sa run hello.sa"]
        print(f"  {name}: check={'ok' if ok else f'MISMATCH wasm={rcw,outw} interp={rci,outi}'} "
              f"wasm={w:.1f} (net {wn:.1f}) interp={i:.1f} (net {in_:.1f}) "
              f"net_ratio={wn/in_:.3f} speedup={in_/wn:.1f}x wasm_bytes={os.path.getsize(wasm)}")


if __name__ == "__main__":
    main()
