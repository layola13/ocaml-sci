#!/usr/bin/env python3
"""WASM runtime pricing round 2 (unit 104a): the host extern
families left after unit 98e/99 intrinsics -- string_index /
string_last / str_trim / str_utf8 (pure host, JS byte loops,
the sagrep scan core) -- plus larger-size shapes of the
existing intrinsic scans (is_ascii / eq_ignore / mfind) to
price a word-at-a-time (SWAR) rewrite of their byte loops.
Same loop skeleton and process-net-of-hello caliber as
tools/wasm_runtime_bench.py (unit 98a).

Usage: wasm_runtime_pricing104.py [reps]
Env: SA_STD_PATH defaults to ~/workspace/sci-corpus/sa_std.
"""
import os
import statistics
import subprocess
import sys
import tempfile
import time

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
SA = os.path.join(ROOT, "_build/default/bin/sa_wasm.exe")
HOST = os.path.join(ROOT, "tools/wasm_run.mjs")
CORPUS = os.path.expanduser("~/workspace/sci-corpus")
ENV = dict(os.environ, SA_STD_PATH=os.environ.get(
    "SA_STD_PATH", os.path.join(CORPUS, "sa_std")))
N = 2_000_000
SUM_I = N * (N - 1) // 2

A63B = "a" * 63 + "b"
A255B = "a" * 255 + "b"
HEAD = f"""@extern sa_print_bytes(&msg: ptr, len: u64) -> void
@const OK_MSG = utf8:"ok\\n"
@const ERR_MSG = utf8:"err\\n"
@const S64 = utf8:"{A63B}"
@const S256 = utf8:"{A255B}"
@const NDL = utf8:"b"
@const NDLB = utf8:"B"
@const NDLC = utf8:"c"
@const NDLAA = utf8:"aa"
@const WSL = utf8:"    abcdefghijkl"
@const WSR = utf8:"abcdefghijkl    "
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
    # string_index family (pure host)
    "index_of64": HEAD
        + "@extern sa_string_index_of(h: ptr, hlen: u64, n: ptr,"
          " nlen: u64, from: u64) -> i64\n" + loop(
            "    h = call @sa_string_index_of(&S64, 64, &NDL, 1, 0)\n"
            + ACC, 63 * N),
    "index_of_miss64": HEAD
        + "@extern sa_string_index_of(h: ptr, hlen: u64, n: ptr,"
          " nlen: u64, from: u64) -> i64\n" + loop(
            "    r = call @sa_string_index_of(&S64, 64, &NDLC, 1, 0)\n"
            "    h = add r, 64\n    !r\n" + ACC, 63 * N),
    "index_of_fold64": HEAD
        + "@extern sa_string_index_of_fold(h: ptr, hlen: u64,"
          " n: ptr, nlen: u64, from: u64) -> i64\n" + loop(
            "    h = call @sa_string_index_of_fold(&S64, 64,"
            " &NDLB, 1, 0)\n" + ACC, 63 * N),
    "index_rel64": HEAD
        + "@extern sa_string_index_rel(h: ptr, hlen: u64, n: ptr,"
          " nlen: u64, from: u64, fold: u64) -> i64\n" + loop(
            "    h = call @sa_string_index_rel(&S64, 64, &NDL, 1,"
            " 0, 0)\n" + ACC, 63 * N),
    "index_byte64": HEAD
        + "@extern sa_string_index_byte(h: ptr, hlen: u64,"
          " from: u64, byte: u64) -> i64\n" + loop(
            "    h = call @sa_string_index_byte(&S64, 64, 0, 98)\n"
            + ACC, 63 * N),
    # string_last family (pure host)
    "last_byte64": HEAD
        + "@extern sa_string_last_byte(h: ptr, hlen: u64,"
          " from: u64, byte: u64) -> i64\n" + loop(
            "    h = call @sa_string_last_byte(&S64, 64, 64, 97)\n"
            + ACC, 62 * N),
    "last_index_of64": HEAD
        + "@extern sa_string_last_index_of(h: ptr, hlen: u64,"
          " n: ptr, nlen: u64, from: u64) -> i64\n" + loop(
            "    h = call @sa_string_last_index_of(&S64, 64,"
            " &NDLAA, 2, 64)\n" + ACC, 61 * N),
    # str_trim family (pure host); ws run is 4 bytes
    "trim_start16": HEAD
        + "@extern sa_str_trim_ascii_start_index(p: ptr,"
          " len: u64) -> i64\n" + loop(
            "    h = call @sa_str_trim_ascii_start_index(&WSL, 16)\n"
            + ACC, 4 * N),
    "trim_end16": HEAD
        + "@extern sa_str_trim_ascii_end_len(p: ptr, len: u64)"
          " -> i64\n" + loop(
            "    h = call @sa_str_trim_ascii_end_len(&WSR, 16)\n"
            + ACC, 12 * N),
    # str_utf8 family (pure host)
    "utf8_validate64": HEAD
        + "@extern sa_str_utf8_validate(p: ptr, len: u64) -> i32\n"
        + loop(
            "    r = call @sa_str_utf8_validate(&S64, 64)\n"
            "    h = add r, 1\n    !r\n" + ACC, N),
    "utf8_count64": HEAD
        + "@extern sa_str_utf8_char_count(p: ptr, len: u64) -> u64\n"
        + loop(
            "    h = call @sa_str_utf8_char_count(&S64, 64)\n"
            + ACC, 64 * N),
    # existing intrinsic scans at larger sizes (SWAR pricing)
    "is_ascii64": HEAD
        + "@extern sa_str_is_ascii(p: ptr, len: u64) -> i64\n" + loop(
            "    h = call @sa_str_is_ascii(&S64, 64)\n" + ACC, N),
    "is_ascii256": HEAD
        + "@extern sa_str_is_ascii(p: ptr, len: u64) -> i64\n" + loop(
            "    h = call @sa_str_is_ascii(&S256, 256)\n" + ACC, N),
    "eq_ignore64": HEAD
        + "@extern sa_str_eq_ignore_ascii_case(a: ptr, alen: u64,"
          " b: ptr, blen: u64) -> i64\n" + loop(
            "    h = call @sa_str_eq_ignore_ascii_case(&S64, 64,"
            " &S64, 64)\n" + ACC, N),
    "mfind_u8_256": HEAD
        + "@extern sa_mfind_u8(hay: ptr, hlen: i64, ndl: ptr,"
          " nlen: i64) -> i64\n" + loop(
            "    h = call @sa_mfind_u8(&S256, 256, &NDL, 1)\n"
            + ACC, 255 * N),
    "starts_with64": HEAD
        + "@extern sa_string_starts_with(p: ptr, len: u64, q: ptr,"
          " qlen: u64) -> i64\n" + loop(
            "    h = call @sa_string_starts_with(&S64, 64, &S64,"
            " 64)\n" + ACC, N),
}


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
    p = subprocess.run(
        [SA, "build-wasm",
         os.path.join(ROOT, "examples", "hello.sa"),
         "-o", os.path.join(outdir, "start_hello.wasm")],
        env=ENV, stdout=subprocess.PIPE, stderr=subprocess.PIPE)
    if p.returncode != 0:
        sys.exit(f"build hello failed: {p.stderr.decode()[:300]}")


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
    tmp = tempfile.mkdtemp(prefix="wasm_pricing104_")
    build(tmp)
    print(f"dir={tmp} reps={reps} load={os.getloadavg()[0]:.2f}")
    hello, _ = proc(os.path.join(tmp, "start_hello.wasm"), reps,
                    b"hello, saasm\n")
    print(f"hello process median={hello:.1f}ms")
    base_net = None
    for name in CASES:
        med, _ = proc(os.path.join(tmp, name + ".wasm"), reps, b"ok\n")
        net = med - hello
        if base_net is None:
            base_net = net
        print(f"{name:18s} net={net:8.1f}ms ns/iter={net*1e6/N:7.2f} "
              f"delta-vs-base={(net-base_net)*1e6/N:7.2f} "
              f"size={os.path.getsize(os.path.join(tmp, name+'.wasm'))}B")


if __name__ == "__main__":
    main()
