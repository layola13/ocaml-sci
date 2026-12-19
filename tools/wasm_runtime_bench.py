#!/usr/bin/env python3
"""WASM runtime hot-surface pricing (unit 98a): the surfaces left
after units 88-92 (call edges / alloc / guard / cfg priced) and
93-97 (compile speed): host extern calls (corpus audit: 11845
extern_call sites in examples vs 16 mul_const / 2 div_const) and
process startup by host surface (core / pure / ext / net first
touch). Host cases share one loop skeleton (5M iters, acc
self-check) run process-level via tools/wasm_run.mjs, net of the
hello median; delta vs the base loop is the per-call cost.
Startup cases are existing examples timed whole-process.

Usage: wasm_runtime_bench.py [reps]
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
N = 5_000_000
SUM_I = N * (N - 1) // 2

HEAD = """@extern sa_print_bytes(&msg: ptr, len: u64) -> void
@const OK_MSG = utf8:"ok\\n"
@const ERR_MSG = utf8:"err\\n"
@const S16 = utf8:"abcdefghijklmnop"
@const S64 = utf8:"aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaab"
@const NDL = utf8:"b"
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


def loop(body, check, pre=""):
    return f"""@main() -> i32:
L_ENTRY:
{pre}    i = 0
    acc = 0
    jmp L_LOOP
L_LOOP:
    done = sge i, {N}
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


ACC = "    acc2 = add acc, h\n    !acc\n    !h\n    acc = acc2\n"

CASES = {
    "base": HEAD + loop(
        "    acc2 = add acc, i\n    !acc\n    acc = acc2\n", SUM_I),
    # core trivial getters (constant / state read)
    "host_is_bun": HEAD + "@extern sa_host_is_bun() -> i64\n" + loop(
        "    r = call @sa_host_is_bun()\n    h = add r, 1\n    !r\n"
        + ACC, N),
    "io_stdout": HEAD + "@extern sa_io_stdout() -> i64\n" + loop(
        "    h = call @sa_io_stdout()\n" + ACC, 2 * N),
    "last_errno": HEAD + "@extern sa_last_errno() -> i64\n" + loop(
        "    r = call @sa_last_errno()\n    h = add r, 1\n    !r\n"
        + ACC, N),
    # core checked arithmetic (BigInt range check host-side)
    "num_add_checked": HEAD
        + "@extern sa_num_add_checked(a: i64, b: i64) -> i64\n" + loop(
            "    h = call @sa_num_add_checked(i, 1)\n" + ACC,
            SUM_I + N),
    "num_sub_checked": HEAD
        + "@extern sa_num_sub_checked(a: i64, b: i64) -> i64\n" + loop(
            "    h = call @sa_num_sub_checked(i, 1)\n" + ACC,
            SUM_I - N),
    "num_mul_checked": HEAD
        + "@extern sa_num_mul_checked(a: i64, b: i64) -> i64\n" + loop(
            "    h = call @sa_num_mul_checked(i, 2)\n" + ACC,
            2 * SUM_I),
    # pure small-string scans (lazy pure host file)
    "str_is_ascii16": HEAD
        + "@extern sa_str_is_ascii(p: ptr, len: u64) -> i64\n" + loop(
            "    h = call @sa_str_is_ascii(&S16, 16)\n" + ACC, N),
    "starts_with": HEAD
        + "@extern sa_string_starts_with(p: ptr, len: u64, q: ptr,"
          " qlen: u64) -> i64\n" + loop(
            "    h = call @sa_string_starts_with(&S16, 16, &S16, 4)\n"
            + ACC, N),
    "eq_ignore16": HEAD
        + "@extern sa_str_eq_ignore_ascii_case(a: ptr, alen: u64,"
          " b: ptr, blen: u64) -> i64\n" + loop(
            "    h = call @sa_str_eq_ignore_ascii_case(&S16, 16,"
            " &S16, 16)\n" + ACC, N),
    "mfind_u8_64": HEAD
        + "@extern sa_mfind_u8(hay: ptr, hlen: i64, ndl: ptr,"
          " nlen: i64) -> i64\n" + loop(
            "    h = call @sa_mfind_u8(&S64, 64, &NDL, 1)\n" + ACC,
            63 * N),
    # ext formatting into caller buffer
    "fmt_i64_into": HEAD
        + "@extern sa_fmt_i64_into(v: i64, base: i64, out: ptr,"
          " cap: u64, lenp: ptr) -> i32\n" + loop(
            "    st = call @sa_fmt_i64_into(i, 10, buf, 32, lenp)\n"
            "    !st\n    h = load lenp+0 as i64\n" + ACC,
            sum(len(str(i)) for i in range(N)),
            pre="    buf = alloc 64\n    lenp = alloc 8\n"),
}

STARTUP = ["hello", "toml", "env_get", "sha1_sha256", "std_net_misc"]


def build(outdir):
    for name, src in CASES.items():
        sp = os.path.join(outdir, name + ".sa")
        open(sp, "w").write(src)
        p = subprocess.run([SA, "build-wasm", sp, "-o",
                            os.path.join(outdir, name + ".wasm")],
                           env=ENV, stdout=subprocess.PIPE,
                           stderr=subprocess.PIPE)
        if p.returncode != 0:
            sys.exit(f"build {name} failed: {p.stderr.decode()[:400]}")
    for name in STARTUP:
        p = subprocess.run(
            [SA, "build-wasm",
             os.path.join(ROOT, "examples", name + ".sa"),
             "-o", os.path.join(outdir, "start_" + name + ".wasm")],
            env=ENV, stdout=subprocess.PIPE, stderr=subprocess.PIPE)
        if p.returncode != 0:
            sys.exit(f"build {name} failed: {p.stderr.decode()[:300]}")


def proc(path, reps, want=None):
    ts, out = [], None
    for _ in range(reps):
        t0 = time.perf_counter()
        r = subprocess.run(["node", HOST, path], env=ENV,
                           stdout=subprocess.PIPE,
                           stderr=subprocess.PIPE)
        ts.append((time.perf_counter() - t0) * 1000)
        out = r.stdout
        if r.returncode != 0:
            sys.exit(f"proc {path}: rc={r.returncode} "
                     f"err={r.stderr.decode()[:300]}")
        if want is not None and out != want:
            sys.exit(f"proc {path}: out={out!r} want={want!r}")
    return statistics.median(ts), out


def main():
    reps = int(sys.argv[1]) if len(sys.argv) > 1 else 11
    tmp = tempfile.mkdtemp(prefix="wasm_runtime_")
    build(tmp)
    print(f"dir={tmp} reps={reps} load={os.getloadavg()[0]:.2f}")
    hello, _ = proc(os.path.join(tmp, "start_hello.wasm"), reps,
                    b"hello, saasm\n")
    print(f"hello process median={hello:.1f}ms")
    print("== host extern shapes (process net of hello) ==")
    base_net = None
    for name in CASES:
        med, _ = proc(os.path.join(tmp, name + ".wasm"), reps, b"ok\n")
        net = med - hello
        if base_net is None:
            base_net = net
        print(f"{name:18s} net={net:8.1f}ms ns/iter={net*1e6/N:7.2f} "
              f"delta-vs-base={(net-base_net)*1e6/N:7.2f} "
              f"size={os.path.getsize(os.path.join(tmp, name+'.wasm'))}B")
    print("== startup by host surface (whole process) ==")
    for name in STARTUP:
        med, out = proc(os.path.join(tmp, "start_" + name + ".wasm"),
                        reps)
        print(f"{name:18s} median={med:8.1f}ms "
              f"net-of-hello={med-hello:7.1f}ms out={out[:40]!r}")


if __name__ == "__main__":
    main()
