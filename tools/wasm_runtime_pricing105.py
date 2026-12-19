#!/usr/bin/env python3
"""WASM runtime pricing round 3 (unit 105a): surfaces left after
unit 104 intrinsics+SWAR -- core mem_copy / fmt_bool_into (JS
host), pure encoding loops (b64dec / hexdec / base64url_encode /
esc_html), parse_float, timing_safe_equal, mfind_u32, and
sha256 (node crypto) as a host-floor reference. Same loop
skeleton and process-net-of-hello caliber as unit 104a.

Usage: wasm_runtime_pricing105.py [reps]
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
B64 = "QUJDREVGR0hJSktMTU5PUFFSU1RVVldYWVphYmNkZWZnaGlqa2xtbm9wcXJz"  # 60
HEX = "0123456789abcdef" * 4  # 64
HEAD = f"""@extern sa_print_bytes(&msg: ptr, len: u64) -> void
@const OK_MSG = utf8:"ok\\n"
@const ERR_MSG = utf8:"err\\n"
@const S64 = utf8:"{A63B}"
@const S256 = utf8:"{A255B}"
@const DST = utf8:"{"." * 256}"
@const B64S = utf8:"{B64}"
@const HEXS = utf8:"{HEX}"
@const FLT = utf8:"3.14159265358979"
@const OUTB = utf8:"{"." * 512}"
@const LENB = utf8:"........"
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
# dst+63 byte after copy of S64 is 'b' (98); load each iter
LOAD63 = "    h = load dstp+63 as u8\n"

CASES = {
    "base": HEAD + loop(
        "    acc2 = add acc, i\n    !acc\n    acc = acc2\n", SUM_I),
    "mem_copy64": HEAD
        + "@extern sa_mem_copy(dst: ptr, src: ptr, count: u64)"
          " -> void\n" + loop(
            "    call @sa_mem_copy(dstp, &S64, 64)\n" + LOAD63 + ACC,
            98 * N, pre="    dstp = &DST\n"),
    "mem_copy256": HEAD
        + "@extern sa_mem_copy(dst: ptr, src: ptr, count: u64)"
          " -> void\n" + loop(
            "    call @sa_mem_copy(dstp, &S256, 256)\n"
            "    h = load dstp+255 as u8\n" + ACC,
            98 * N, pre="    dstp = &DST\n"),
    "mem_copy_nonoverlap64": HEAD
        + "@extern sa_mem_copy_nonoverlapping(dst: ptr, src: ptr,"
          " count: u64) -> void\n" + loop(
            "    call @sa_mem_copy_nonoverlapping(dstp, &S64, 64)\n"
            + LOAD63 + ACC, 98 * N, pre="    dstp = &DST\n"),
    "fmt_bool_into": HEAD
        + "@extern sa_fmt_bool_into(v: i64, out: ptr, cap: u64,"
          " lenp: ptr) -> i32\n" + loop(
            "    r = call @sa_fmt_bool_into(1, outp, 512, lenp)\n"
            "    h = load lenp+0 as u64\n    !r\n" + ACC,
            4 * N, pre="    outp = &OUTB\n    lenp = &LENB\n"),
    "b64dec60": HEAD
        + "@extern sa_b64dec(data: ptr, len: u64, out: ptr) -> i64\n"
        + loop(
            "    h = call @sa_b64dec(&B64S, 60, outp)\n" + ACC,
            45 * N, pre="    outp = &OUTB\n"),
    "hexdec64": HEAD
        + "@extern sa_hexdec(data: ptr, len: u64, out: ptr) -> i64\n"
        + loop(
            "    h = call @sa_hexdec(&HEXS, 64, outp)\n" + ACC,
            32 * N, pre="    outp = &OUTB\n"),
    "base64url_enc48": HEAD
        + "@extern sa_base64url_encode(data: ptr, len: u64,"
          " out: ptr, cap: u64, out_len: ptr) -> i64\n" + loop(
            "    r = call @sa_base64url_encode(&S64, 48, outp,"
            " 512, lenp)\n"
            "    h = load lenp+0 as u64\n    !r\n" + ACC,
            64 * N, pre="    outp = &OUTB\n    lenp = &LENB\n"),
    "esc_html64": HEAD
        + "@extern sa_esc_html(data: ptr, len: u64, out: ptr)"
          " -> i64\n" + loop(
            "    h = call @sa_esc_html(&S64, 64, outp)\n" + ACC,
            64 * N, pre="    outp = &OUTB\n"),
    "parse_float": HEAD
        + "@extern sa_parse_float(p: ptr, len: u64) -> f64\n"
        + "@extern sa_fmt_f64_into(v: f64, prec: i64, out: ptr,"
          " cap: u64, lenp: ptr) -> i32\n" + loop(
            "    f = call @sa_parse_float(&FLT, 16)\n"
            "    r = call @sa_fmt_f64_into(f, 2, outp, 512, lenp)\n"
            "    h = load lenp+0 as u64\n    !f\n    !r\n" + ACC,
            4 * N, pre="    outp = &OUTB\n    lenp = &LENB\n"),
    "timing_safe64": HEAD
        + "@extern sa_crypto_timing_safe_equal(a: ptr, alen: u64,"
          " b: ptr, blen: u64, out: ptr) -> i32\n" + loop(
            "    r = call @sa_crypto_timing_safe_equal(&S64, 64,"
            " &S64, 64, outp)\n"
            "    h = load outp+0 as u32\n    !r\n" + ACC,
            N, pre="    outp = &OUTB\n"),
    "mfind_u32_miss16": HEAD
        + "@extern sa_mfind_u32(ptr: ptr, cnt: i64, needle: i64)"
          " -> i64\n" + loop(
            "    h = call @sa_mfind_u32(&S64, 16, 305419896)\n"
            + ACC, 16 * N),
    "sha256_64": HEAD
        + "@extern sa_sha256(data: ptr, len: u64, out: ptr)"
          " -> i32\n" + loop(
            "    r = call @sa_sha256(&S64, 64, outp)\n"
            "    h = add r, 32\n    !r\n" + ACC,
            32 * N, pre="    outp = &OUTB\n"),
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
    tmp = tempfile.mkdtemp(prefix="wasm_pricing105_")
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
        print(f"{name:24s} net={net:8.1f}ms ns/iter={net*1e6/N:7.2f} "
              f"delta-vs-base={(net-base_net)*1e6/N:7.2f} "
              f"size={os.path.getsize(os.path.join(tmp, name+'.wasm'))}B")


if __name__ == "__main__":
    main()
