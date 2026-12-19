#!/usr/bin/env python3
"""WASM hot-path pricing bench round 2 (unit 92a): price the
non-call hot shapes left after unit 91 (call edges priced there):
alloc/release churn, byte/word memory loops, pointer chase, store
loop, guarded devirt with two alternating candidates / big
candidate, dispatch-CFG loop vs structured loop. Same skeleton
self-check style as wasm_call_bench.py; in-process (TurboFan) and
process-level net (Liftoff) ns/iter.

Usage: wasm_hot_bench.py [reps]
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
HELPER = """@helper(x: i64) -> i64:
L_ENTRY:
    t = mul x, 3
    u = add t, 1
    !t
    !x
    return u
@helper2(x: i64) -> i64:
L_ENTRY:
    t = mul x, 5
    u = add t, 2
    !t
    !x
    return u
"""


def loop(n, body, check, pre="", check_pre=""):
    return f"""@main() -> i32:
L_ENTRY:
{pre}    i = 0
    acc = 0
    jmp L_LOOP
L_LOOP:
    done = sge i, {n}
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
{check_pre}    ok = eq acc, {check}
    !acc
    br ok -> L_OK, L_ERR
""" + TAIL


def cases():
    n5 = 5_000_000
    sum5 = n5 * (n5 - 1) // 2
    big = "@big(x: i64) -> i64:\nL_ENTRY:\n    t0 = add x, 1\n"
    for k in range(1, 30):
        big += f"    t{k} = add t{k-1}, 1\n"
    big += "    !x\n    return t29\n"
    # guard_two: fn alternates helper/helper2 by i&1 via vtable slots
    # acc = sum over even i of 3i+1 + odd i of 5i+2
    n20 = 20_000_000
    ev = sum(3 * i + 1 for i in range(0, n20, 2))
    od = sum(5 * i + 2 for i in range(1, n20, 2))
    return {
        # name: (source, iters)
        "alloc_rel": (HEAD + loop(n5,
            "    buf = alloc 64\n    store buf+0, i as i64\n"
            "    v = load buf+0 as i64\n"
            "    acc2 = add acc, v\n    !acc\n    !v\n"
            "    acc = acc2\n    !buf\n", sum5), n5),
        "alloc_rel256": (HEAD + loop(n5,
            "    buf = alloc 256\n    store buf+248, i as i64\n"
            "    v = load buf+248 as i64\n"
            "    acc2 = add acc, v\n    !acc\n    !v\n"
            "    acc = acc2\n    !buf\n", sum5), n5),
        "alloc_keep": (HEAD + loop(2_000_000,
            "    buf = alloc 64\n    store buf+0, i as i64\n"
            "    acc2 = add acc, i\n    !acc\n    acc = acc2\n",
            2_000_000 * 1_999_999 // 2), 2_000_000),
        "byte_sum": (HEAD + loop(n20,
            "    off = and i, 1048575\n"
            "    cell = ptr_add buf, off\n    !off\n"
            "    v = load cell+0 as u8\n    !cell\n"
            "    acc2 = add acc, v\n    !acc\n    !v\n"
            "    acc = acc2\n", 7 * n20,
            pre="    buf = alloc 1048576\n"
                "    memset buf, 7, 1048576\n", check_pre="    !buf\n"), n20),
        "word_sum": (HEAD + loop(n20,
            "    off0 = and i, 131071\n"
            "    off = shl off0, 3\n    !off0\n"
            "    cell = ptr_add buf, off\n    !off\n"
            "    v = load cell+0 as i64\n    !cell\n"
            "    acc2 = add acc, v\n    !acc\n    !v\n"
            "    acc = acc2\n",
            ((n20 * 0x0707070707070707 + (1 << 63)) % (1 << 64))
            - (1 << 63),
            pre="    buf = alloc 1048576\n"
                "    memset buf, 7, 1048576\n", check_pre="    !buf\n"), n20),
        "store_loop": (HEAD + loop(n20,
            "    off0 = and i, 131071\n"
            "    off = shl off0, 3\n    !off0\n"
            "    cell = ptr_add buf, off\n    !off\n"
            "    store cell+0, i as i64\n    !cell\n"
            "    acc2 = add acc, 1\n    !acc\n    acc = acc2\n",
            n20, pre="    buf = alloc 1048576\n",
            check_pre="    !buf\n"), n20),
        "chase": (HEAD + f"""@main() -> i32:
L_ENTRY:
    buf = alloc 8192
    i = 0
    jmp L_INIT
L_INIT:
    done = sge i, 1024
    br done -> L_RUN, L_IBODY
L_IBODY:
    !done
    off = shl i, 3
    cell = ptr_add buf, off
    !off
    nxt0 = add i, 1
    nxt = and nxt0, 1023
    !nxt0
    noff = shl nxt, 3
    !nxt
    ncell = ptr_add buf, noff
    !noff
    store cell+0, ncell as ptr
    !cell
    !ncell
    i2 = add i, 1
    !i
    i = i2
    jmp L_INIT
L_RUN:
    !done
    !i
    p = load buf+0 as ptr
    acc = 0
    i = 0
    jmp L_LOOP
L_LOOP:
    done2 = sge i, {n20}
    br done2 -> L_CHECK, L_BODY
L_BODY:
    !done2
    p2 = load p+0 as ptr
    !p
    p = p2
    acc2 = add acc, 1
    !acc
    acc = acc2
    i2 = add i, 1
    !i
    i = i2
    jmp L_LOOP
L_CHECK:
    !done2
    !i
    !p
    !buf
    ok = eq acc, {n20}
    !acc
    br ok -> L_OK, L_ERR
""" + TAIL, n20),
        "guard_two": (HEAD
            + "@const VT2 = vtable { a = @helper, b = @helper2 }\n"
            + HELPER + loop(n20,
            "    sel = and i, 1\n"
            "    foff = shl sel, 3\n    !sel\n"
            "    fcell = ptr_add vt, foff\n    !foff\n"
            "    fn = load fcell+0 as ptr\n    !fcell\n"
            "    h = call_indirect fn(i)\n    !fn\n"
            "    acc2 = add acc, h\n    !acc\n    !h\n"
            "    acc = acc2\n", ev + od,
            pre="    vt = &VT2\n"), n20),
        "guard_big": (HEAD
            + "@const VTB = vtable { call = @big }\n" + big
            + loop(n20,
            "    h = call_indirect fn(i)\n"
            "    acc2 = add acc, h\n    !acc\n    !h\n"
            "    acc = acc2\n",
            n20 * (n20 - 1) // 2 + 30 * n20,
            pre="    vt = &VTB\n    fn = load vt+0 as ptr\n"), n20),
        # dispatch CFG: data-dependent branch rejoining, two entries
        # into loop body region
        "cfg_loop": (HEAD + f"""@main() -> i32:
L_ENTRY:
    i = 0
    acc = 0
    jmp L_LOOP
L_LOOP:
    done = sge i, {n20}
    br done -> L_CHECK, L_BODY
L_BODY:
    !done
    odd = and i, 1
    br odd -> L_ODD, L_EVEN
L_EVEN:
    !odd
    a2 = add acc, i
    !acc
    acc = a2
    jmp L_NEXT
L_ODD:
    !odd
    a3 = add acc, 1
    !acc
    acc = a3
    jmp L_NEXT
L_NEXT:
    i2 = add i, 1
    !i
    i = i2
    jmp L_LOOP
L_CHECK:
    !done
    !i
    ok = eq acc, {sum(range(0, n20, 2)) + n20 // 2}
    !acc
    br ok -> L_OK, L_ERR
""" + TAIL, n20),
        "divmod": (HEAD + loop(5_000_000,
            "    q = sdiv i, 7\n    r = srem i, 7\n"
            "    s = add q, r\n    !q\n    !r\n"
            "    acc2 = add acc, s\n    !acc\n    !s\n"
            "    acc = acc2\n",
            sum(i // 7 + i % 7 for i in range(5_000_000))), 5_000_000),
    }


RUNNER = """
import { readFileSync } from "node:fs";
const dir = process.argv[2], reps = parseInt(process.argv[3]);
const names = process.argv[4].split(",");
const median = xs => [...xs].sort((a,b)=>a-b)[xs.length>>1];
for (const name of names) {
  const mod = new WebAssembly.Module(readFileSync(dir+"/"+name+".wasm"));
  const run = () => {
    let out = "", memory = null;
    const env = new Proxy({
      sa_print_bytes: (p,l)=>{ out += Buffer.from(memory.buffer,Number(p),Number(l)).toString(); },
    }, { get:(t,k)=> k in t ? t[k] : ()=>{ throw new Error("import "+String(k)); } });
    const t0 = performance.now();
    const inst = new WebAssembly.Instance(mod, { env });
    memory = inst.exports.memory;
    const rc = Number(inst.exports.main());
    const ms = performance.now()-t0;
    if (rc !== 0 || out !== "ok\\n") throw new Error(name+" check rc="+rc+" out="+JSON.stringify(out));
    return ms;
  };
  run(); run();
  const ts = [];
  for (let i=0;i<reps;i++) ts.push(run());
  console.log(name+" "+median(ts).toFixed(2)+" "+Math.min(...ts).toFixed(2));
}
"""


def build(outdir):
    cs = cases()
    for name, (src, _n) in cs.items():
        sp = os.path.join(outdir, name + ".sa")
        open(sp, "w").write(src)
        p = subprocess.run([SA, "build-wasm", sp, "-o",
                            os.path.join(outdir, name + ".wasm")],
                           env=ENV, stdout=subprocess.PIPE,
                           stderr=subprocess.PIPE)
        if p.returncode != 0:
            sys.exit(f"build {name} failed: {p.stderr.decode()[:400]}")
    p = subprocess.run([SA, "build-wasm",
                        os.path.join(ROOT, "examples/hello.sa"),
                        "-o", os.path.join(outdir, "hello.wasm")],
                       env=ENV, stdout=subprocess.PIPE,
                       stderr=subprocess.PIPE)
    if p.returncode != 0:
        sys.exit(f"build hello failed: {p.stderr.decode()[:300]}")
    return cs


def main():
    reps = int(sys.argv[1]) if len(sys.argv) > 1 else 15
    tmp = tempfile.mkdtemp(prefix="wasm_hot_")
    cs = build(tmp)
    names = list(cs)
    print(f"dir={tmp} reps={reps} load={os.getloadavg()[0]:.2f}")
    for n in names:
        print(f"  size {n}: {os.path.getsize(os.path.join(tmp, n+'.wasm'))}B")
    runner = os.path.join(tmp, "runner.mjs")
    open(runner, "w").write(RUNNER)
    p = subprocess.run(["node", runner, tmp, str(reps), ",".join(names)],
                       stdout=subprocess.PIPE, stderr=subprocess.PIPE)
    if p.returncode != 0:
        sys.exit("in-process failed: " + p.stderr.decode()[:500])
    inproc = {}
    for line in p.stdout.decode().strip().splitlines():
        n, med, mn = line.split()
        inproc[n] = float(med)

    def proc(path, want):
        ts = []
        for _ in range(11):
            t0 = time.perf_counter()
            r = subprocess.run(["node", HOST, path], env=ENV,
                               stdout=subprocess.PIPE,
                               stderr=subprocess.PIPE)
            ts.append((time.perf_counter() - t0) * 1000)
            if r.returncode != 0 or r.stdout != want:
                sys.exit(f"proc {path}: rc={r.returncode} out={r.stdout!r}")
        return statistics.median(ts)

    hello = proc(os.path.join(tmp, "hello.wasm"), b"hello, saasm\n")
    print(f"hello process median={hello:.1f}ms")
    print(f"{'case':14s} {'iters':>9s} {'inproc':>8s} {'ns/it':>7s} "
          f"{'proc-net':>9s} {'ns/it':>7s}")
    for n in names:
        it = cs[n][1]
        net = proc(os.path.join(tmp, n + ".wasm"), b"ok\n") - hello
        print(f"{n:14s} {it:9d} {inproc[n]:8.2f} "
              f"{inproc[n]*1e6/it:7.2f} {net:9.1f} {net*1e6/it:7.2f}")


if __name__ == "__main__":
    main()
