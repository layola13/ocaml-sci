#!/usr/bin/env python3
"""WASM perf bench (unit 21): scaled synthetic compute cases timed
through the node host, ABAB-interleaved across wasm variants.

wasm_bench.py's synthetic cases are startup-dominated at process
level (net fib26 ~ms); this tool scales them up (fib28 / loop 20M /
alloc 500k / mem-scan 20 rounds) so net compute is tens-to-hundreds
of ms and emitter changes are measurable. Each case self-checks
(stdout "ok", rc 0) on every timed run.

Usage:
  wasm_perf.py [reps]                 build with _build main.exe, time
  wasm_perf.py [reps] --ab DIR_A DIR_B
      time prebuilt <case>.wasm in two dirs interleaved ABAB
      (hello.wasm in each dir is the startup baseline)
Env: SA_STD_PATH defaults to ~/workspace/sci-corpus/sa_std.
"""
import os
import statistics
import subprocess
import sys
import tempfile
import time

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
SA = os.path.join(ROOT, "_build/default/bin/main.exe")
HOST = os.path.join(ROOT, "tools/wasm_run.mjs")
CORPUS = os.path.expanduser("~/workspace/sci-corpus")
ENV = dict(os.environ, SA_STD_PATH=os.environ.get(
    "SA_STD_PATH", os.path.join(CORPUS, "sa_std")))

HEAD = """@extern sa_print_bytes(&msg: ptr, len: u64) -> void
@const OK_MSG = utf8:"ok\\n"
@const ERR_MSG = utf8:"err\\n"
"""
TAIL = """L_OK:
    !ok
    call @sa_print_bytes(&OK_MSG, 3)
    return 0
L_ERR:
    !ok
    call @sa_print_bytes(&ERR_MSG, 4)
    return 1
"""


def loop_case(body, limit, check):
    return HEAD + f"""@main() -> i32:
L_ENTRY:
    i = 0
    acc = 0
    jmp L_LOOP
L_LOOP:
    done = sge i, {limit}
    br done -> L_CHECK, L_BODY
L_BODY:
    !done
{body}    i2 = add i, 1
    !i
    i = i2
    jmp L_LOOP
L_CHECK:
    !done
    !i
    ok = eq acc, {check}
    !acc
    br ok -> L_OK, L_ERR
""" + TAIL


def synth():
    acc = sum(i * i for i in range(20_000_000)) % (1 << 64)
    if acc >= (1 << 63):
        acc -= 1 << 64
    return {
        "fib28": HEAD + """@fib(n: i64) -> i64:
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
    r = call @fib(28)
    ok = eq r, 317811
    !r
    br ok -> L_OK, L_ERR
""" + TAIL,
        "loop20m": loop_case(
            "    sq = mul i, i\n    acc2 = add acc, sq\n"
            "    !acc\n    !sq\n    acc = acc2\n",
            20_000_000, acc),
        # unit 36: leaf-call overhead (small defined helper per iter)
        "call20m": HEAD + """@helper(x: i64) -> i64:
L_ENTRY:
    t = mul x, 3
    u = add t, 1
    !t
    !x
    return u
@main() -> i32:
L_ENTRY:
    i = 0
    acc = 0
    jmp L_LOOP
L_LOOP:
    done = sge i, 20000000
    br done -> L_CHECK, L_BODY
L_BODY:
    !done
    h = call @helper(i)
    acc2 = add acc, h
    !acc
    !h
    acc = acc2
    i2 = add i, 1
    !i
    i = i2
    jmp L_LOOP
L_CHECK:
    !done
    !i
    ok = eq acc, %d
    !acc
    br ok -> L_OK, L_ERR
""" % (3 * (19_999_999 * 20_000_000 // 2) + 20_000_000) + TAIL,
        "alloc500k": loop_case(
            "    buf = alloc 256\n    store buf+0, i as i64\n"
            "    v = load buf+0 as i64\n    acc2 = add acc, v\n"
            "    !acc\n    !v\n    acc = acc2\n    !buf\n",
            500_000, sum(range(500_000))),
        "mem20": HEAD + """@main() -> i32:
L_ENTRY:
    buf = alloc 1048576
    memset buf, 7, 1048576
    round = 0
    acc = 0
    jmp L_RLOOP
L_RLOOP:
    rdone = sge round, 20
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
    !acc\n    !v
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
    ok = eq acc, 146800640
    !acc
    br ok -> L_OK, L_ERR
""" + TAIL,
    }


def run_host(path):
    t0 = time.perf_counter()
    p = subprocess.run(["node", HOST, path], env=ENV,
                       stdout=subprocess.PIPE, stderr=subprocess.PIPE)
    return (time.perf_counter() - t0) * 1000, p.returncode, p.stdout


def build_all(outdir):
    os.makedirs(outdir, exist_ok=True)
    for name, text in synth().items():
        src = os.path.join(outdir, name + ".sa")
        open(src, "w").write(text)
        p = subprocess.run([SA, "build-wasm", src, "-o",
                            os.path.join(outdir, name + ".wasm")],
                           env=ENV, stdout=subprocess.PIPE,
                           stderr=subprocess.PIPE)
        if p.returncode != 0:
            sys.exit(f"build {name} failed: {p.stderr.decode()[:300]}")
    p = subprocess.run([SA, "build-wasm",
                        os.path.join(ROOT, "examples/hello.sa"),
                        "-o", os.path.join(outdir, "hello.wasm")],
                       env=ENV, stdout=subprocess.PIPE,
                       stderr=subprocess.PIPE)
    if p.returncode != 0:
        sys.exit(f"build hello failed: {p.stderr.decode()[:300]}")


def main():
    args = sys.argv[1:]
    reps = 9
    if args and args[0].isdigit():
        reps = int(args.pop(0))
    load = os.getloadavg()
    print(f"machine: {os.uname().machine} cpus={os.cpu_count()} "
          f"node={subprocess.check_output(['node', '--version']).decode().strip()} "
          f"reps={reps} load={load[0]:.2f}/{load[1]:.2f}/{load[2]:.2f}")
    if args[:1] == ["--ab"]:
        dirs = [("A", args[1]), ("B", args[2])]
    else:
        tmp = tempfile.mkdtemp(prefix="wasm_perf_")
        build_all(tmp)
        dirs = [("wasm", tmp)]
    cases = ["hello"] + list(synth())
    for _, d in dirs:
        for c in cases:
            run_host(os.path.join(d, c + ".wasm"))  # warmup
    ts = {(l, c): [] for l, _ in dirs for c in cases}
    for i in range(reps):
        order = dirs if i % 2 == 0 else dirs[::-1]
        for label, d in order:
            for c in cases:
                t, rc, out = run_host(os.path.join(d, c + ".wasm"))
                want = b"hello, saasm\n" if c == "hello" else b"ok\n"
                if rc != 0 or out != want:
                    sys.exit(f"{label}/{c}: rc={rc} out={out!r}")
                ts[(label, c)].append(t)
    for label, d in dirs:
        base = statistics.median(ts[(label, "hello")])
        print(f"[{label}] {d} hello median={base:.1f}ms")
        for c in cases[1:]:
            v = ts[(label, c)]
            med = statistics.median(v)
            size = os.path.getsize(os.path.join(d, c + ".wasm"))
            print(f"  {c}: median={med:.1f} min={min(v):.1f} "
                  f"net={med - base:.1f} wasm_bytes={size}")
    if len(dirs) == 2:
        for c in cases[1:]:
            a = statistics.median(ts[("A", c)]) - statistics.median(ts[("A", "hello")])
            b = statistics.median(ts[("B", c)]) - statistics.median(ts[("B", "hello")])
            print(f"  net {c}: A={a:.1f} B={b:.1f} B/A={b / a:.3f}")


if __name__ == "__main__":
    main()
