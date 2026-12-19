#!/usr/bin/env python3
"""WASM call-edge pricing bench (unit 91a): price the per-iteration
cost of each call shape on the hot path, same loop skeleton (20M
iters, acc self-check) so deltas vs the bare loop are the call cost.

Shapes: bare loop / direct leaf (inline on vs env-disabled) /
direct big leaf (>24 inst, never inlined) / direct 8-arg /
call_indirect (fn loaded once) / call_indirect (fn reloaded from
vtable per iter) / host import (sa_host_is_bun, cheapest core
extern). Each case timed in-process (fresh instance per rep,
compile once: TurboFan steady state) and process-level via
tools/wasm_run.mjs (Liftoff, net of hello median).

Usage: wasm_call_bench.py [reps]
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
N = 20_000_000
SUM_I = N * (N - 1) // 2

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


def acc_add(expr_regs):
    # acc2 = add acc, h ; !acc ; !h ; acc = acc2  (h precomputed)
    return ("    acc2 = add acc, h\n    !acc\n    !h\n    acc = acc2\n")


def cases():
    big = "@big(x: i64) -> i64:\nL_ENTRY:\n    t0 = add x, 1\n"
    for k in range(1, 30):
        big += f"    t{k} = add t{k-1}, 1\n"
    big += "    !x\n    return t29\n"
    args8 = """@sum8(a: i64, b: i64, c: i64, d: i64, e: i64, f: i64, g: i64, h2: i64) -> i64:
L_ENTRY:
    s1 = add a, b
    s2 = add c, d
    s3 = add e, f
    s4 = add g, h2
    s5 = add s1, s2
    s6 = add s3, s4
    s7 = add s5, s6
    return s7
"""
    vt = "@const VT = vtable { call = @helper }\n"
    return {
        # name: (source, inline_env_or_None)
        "base": (HEAD + loop(
            "    acc2 = add acc, i\n    !acc\n    acc = acc2\n",
            SUM_I), None),
        "leaf_inline": (HEAD + HELPER + loop(
            "    h = call @helper(i)\n" + acc_add(None),
            3 * SUM_I + N), None),
        "leaf_call": (HEAD + HELPER + loop(
            "    h = call @helper(i)\n" + acc_add(None),
            3 * SUM_I + N), {"SA_WASM_INLINE_MAX_INST": "0",
                              "SA_WASM_INLINE_MAX_INST2": "0"}),
        "big_call": (HEAD + big + loop(
            "    h = call @big(i)\n" + acc_add(None),
            SUM_I + 30 * N), None),
        "args8_call": (HEAD + args8 + loop(
            "    h = call @sum8(i, i, i, i, i, i, i, i)\n"
            + acc_add(None), 8 * SUM_I),
            {"SA_WASM_INLINE_MAX_INST": "0",
             "SA_WASM_INLINE_MAX_INST2": "0"}),
        "indirect": (HEAD + vt + HELPER + loop(
            "    h = call_indirect fn(i)\n" + acc_add(None),
            3 * SUM_I + N,
            pre="    vt = &VT\n    fn = load vt+0 as ptr\n"), None),
        "indirect_reload": (HEAD + vt + HELPER + loop(
            "    fn = load vt+0 as ptr\n"
            "    h = call_indirect fn(i)\n    !fn\n"
            + acc_add(None), 3 * SUM_I + N,
            pre="    vt = &VT\n"), None),
        "fallible_call": (HEAD + """@fhelper(x: i64) -> i64!:
L_ENTRY:
    t = mul x, 3
    u = add t, 1
    !t
    !x
    return u
""" + loop(
            "    r = call @fhelper(i)\n    h = ? r\n    !r\n"
            + acc_add(None), 3 * SUM_I + N), None),
        "indirect_big": (HEAD + "@const VTB = vtable { call = @big }\n"
                         + big + loop(
            "    h = call_indirect fn(i)\n" + acc_add(None),
            SUM_I + 30 * N,
            pre="    vt = &VTB\n    fn = load vt+0 as ptr\n"), None),
        "host_import": (HEAD + "@extern sa_host_is_bun() -> i64\n"
                        + loop(
            "    r = call @sa_host_is_bun()\n"
            "    h = add r, 1\n    !r\n" + acc_add(None), N), None),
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
      sa_host_is_bun: () => 0n,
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
    names = []
    for name, (src, extra) in cases().items():
        sp = os.path.join(outdir, name + ".sa")
        open(sp, "w").write(src)
        env = dict(ENV, **(extra or {}))
        p = subprocess.run([SA, "build-wasm", sp, "-o",
                            os.path.join(outdir, name + ".wasm")],
                           env=env, stdout=subprocess.PIPE,
                           stderr=subprocess.PIPE)
        if p.returncode != 0:
            sys.exit(f"build {name} failed: {p.stderr.decode()[:400]}")
        names.append(name)
    p = subprocess.run([SA, "build-wasm",
                        os.path.join(ROOT, "examples/hello.sa"),
                        "-o", os.path.join(outdir, "hello.wasm")],
                       env=ENV, stdout=subprocess.PIPE,
                       stderr=subprocess.PIPE)
    if p.returncode != 0:
        sys.exit(f"build hello failed: {p.stderr.decode()[:300]}")
    return names


def main():
    reps = int(sys.argv[1]) if len(sys.argv) > 1 else 15
    tmp = tempfile.mkdtemp(prefix="wasm_call_")
    names = build(tmp)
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
    # process level, net of hello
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
    print(f"{'case':18s} {'inproc':>8s} {'ns/iter':>8s} "
          f"{'proc-net':>9s} {'ns/iter':>8s}")
    for n in names:
        net = proc(os.path.join(tmp, n + ".wasm"), b"ok\n") - hello
        print(f"{n:18s} {inproc[n]:8.2f} {inproc[n]*0.05:8.2f} "
              f"{net:9.1f} {net*0.05:8.2f}")


if __name__ == "__main__":
    main()
