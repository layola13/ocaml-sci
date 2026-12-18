#!/usr/bin/env python3
"""wasm startup segment bench (unit 18).

External wall: ABAB-interleaved process medians so machine drift
hits every case alike. In-process: one node profile script times
host-module import, makeNetEnv construction, wasm compile /
instantiate / main for hello and a large module, each repeated.

Usage: python3 tools/wasm_startup.py [--reps N] [--big prog.wasm]
Needs examples/hello.wasm built first (or builds it via main.exe).
"""
import argparse, json, os, statistics, subprocess, sys, tempfile, time

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))

PROFILE = r"""
import { readFileSync } from "node:fs";
import vm from "node:vm";
const [helloPath, bigPath] = process.argv.slice(2);
const med = (xs) => xs.sort((a, b) => a - b)[xs.length >> 1];
async function timed(label, fn, reps = 30) {
  const xs = [];
  for (let i = 0; i < reps; i++) {
    const t = performance.now(); await fn(); xs.push(performance.now() - t);
  }
  console.log(`${label}\t${med(xs).toFixed(3)}`);
}
// parse-only cost of each host script (unit 25: after the unit 18
// lazy net load, wasm_run's own parse is the largest controllable
// slice of the remaining ~1.4ms host overhead)
for (const [label, path] of [["wasm_run", process.env.WASM_RUN],
                             ["net_host", process.env.NET_HOST],
                             ["net_bridge", process.env.NET_BRIDGE],
                             ["host_ext", process.env.HOST_EXT],
                             ["host_pure", process.env.HOST_PURE]]) {
  if (!path) continue;
  const src = readFileSync(path, "utf8");
  console.log(`parse_${label}_bytes\t${src.length}`);
  await timed(`parse_${label}`, () => new vm.SourceTextModule(src), 50);
}
// first dynamic import of the net host (parse + eval, 4754 lines)
let t = performance.now();
const net = await import(process.env.NET_HOST);
console.log(`import_net_host_first\t${(performance.now() - t).toFixed(3)}`);
t = performance.now();
await import("node:zlib");
console.log(`import_zlib_first\t${(performance.now() - t).toFixed(3)}`);
const H = { memBytes: () => Buffer.alloc(0), memStr: () => "",
  hostAlloc: () => 0n, storeU64: () => {}, storeU32: () => {},
  loadU64: () => 0n, allocHandle: () => 1, allocFmt: () => 0n,
  callEntry: () => null, sleepMs: () => 0n,
  dataView: () => new DataView(new ArrayBuffer(8)),
  writeMem: () => {}, stdoutWrite: () => {} };
await timed("makeNetEnv", () => net.makeNetEnv(H));
// unit 29: core env construction pieces (proxy wrapper creation,
// createRequire) and first ext import, to bound what a further
// core split could save on the hello path
import { createRequire } from "node:module";
await timed("createRequire", () => createRequire(import.meta.url));
await timed("proxy_env", () => new Proxy({}, { get: (t, n) => t[n] }));
t = performance.now();
const ext = await import(process.env.HOST_EXT);
console.log(`import_host_ext_first\t${(performance.now() - t).toFixed(3)}`);
await timed("makeExtEnv", () => ext.makeExtEnv(H));
// unit 32: pure surface first import (split out in 29b)
if (process.env.HOST_PURE) {
  t = performance.now();
  const pure = await import(process.env.HOST_PURE);
  console.log(`import_host_pure_first\t${(performance.now() - t).toFixed(3)}`);
  await timed("makePureEnv", () => pure.makePureEnv(H));
}
for (const [name, path] of [["hello", helloPath], ["big", bigPath]]) {
  if (!path) continue;
  const bytes = readFileSync(path);
  console.log(`${name}_bytes\t${bytes.length}`);
  await timed(`${name}_read`, () => readFileSync(path));
  await timed(`${name}_compile_sync`, () => new WebAssembly.Module(bytes));
  await timed(`${name}_compile_async`, () => WebAssembly.compile(bytes));
  const mod = new WebAssembly.Module(bytes);
  const env = new Proxy({}, { get: (_t, n) => (...a) => 0n });
  await timed(`${name}_instantiate_sync`,
    () => new WebAssembly.Instance(mod, { env }));
  await timed(`${name}_instantiate_async`,
    () => WebAssembly.instantiate(mod, { env }));
  await timed(`${name}_compile_instantiate_async`,
    () => WebAssembly.instantiate(bytes, { env }));
}
"""

def external(cases, reps):
    """ABAB interleave: round-robin cases, median per case."""
    times = {k: [] for k in cases}
    for r in range(reps + 2):
        for k, cmd in cases.items():
            t = time.perf_counter()
            subprocess.run(cmd, cwd=ROOT, stdout=subprocess.DEVNULL,
                           stderr=subprocess.DEVNULL)
            if r >= 2:
                times[k].append((time.perf_counter() - t) * 1000)
    return {k: (statistics.median(v), min(v)) for k, v in times.items()}

def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--reps", type=int, default=21)
    ap.add_argument("--big", default="")
    a = ap.parse_args()
    hello = os.path.join(tempfile.gettempdir(), "wasm_startup_hello.wasm")
    subprocess.run([os.path.join(ROOT, "_build/default/bin/main.exe"),
                    "build-wasm", "examples/hello.sa", "-o", hello],
                   cwd=ROOT, check=True, capture_output=True)
    print(f"# node {subprocess.run(['node','--version'],capture_output=True,text=True).stdout.strip()}"
          f" reps={a.reps} load={os.getloadavg()[0]:.2f}")
    # unit 29: ext/net first-call paths and node flag variants.
    # Each example built once; ext = host_text (fmt surface),
    # net = std_net_misc (sa_std_ surface -> net host parse).
    built = {}
    for name in ["host_text", "std_net_misc", "http2_misc",
                 "quic_misc", "std_net_tcp", "fib"]:
        p = os.path.join(tempfile.gettempdir(), f"wasm_startup_{name}.wasm")
        subprocess.run([os.path.join(ROOT, "_build/default/bin/main.exe"),
                        "build-wasm", f"examples/{name}.sa", "-o", p],
                       cwd=ROOT, check=True, capture_output=True)
        built[name] = p
        print(f"# {name}_wasm_bytes {os.path.getsize(p)}")
    cases = {
        "node_empty": ["node", "-e", ""],
        "node_empty_nowarn": ["node", "--no-warnings", "-e", ""],
        "node_import_net_host": ["node", "--input-type=module", "-e",
                                 "import './tools/wasm_net_host.mjs';"],
        "wasm_run_hello": ["node", "tools/wasm_run.mjs", hello],
        "wasm_run_hello_nowarn": ["node", "--no-warnings",
                                  "tools/wasm_run.mjs", hello],
        "wasm_run_host_text": ["node", "tools/wasm_run.mjs",
                               built["host_text"]],
        "wasm_run_std_net_misc": ["node", "tools/wasm_run.mjs",
                                  built["std_net_misc"]],
        "wasm_run_http2_misc": ["node", "tools/wasm_run.mjs",
                                built["http2_misc"]],
        "wasm_run_quic_misc": ["node", "tools/wasm_run.mjs",
                               built["quic_misc"]],
        "wasm_run_std_net_tcp": ["node", "tools/wasm_run.mjs",
                                 built["std_net_tcp"]],
        "wasm_run_fib": ["node", "tools/wasm_run.mjs", built["fib"]],
        "sa_run_hello": ["./_build/default/bin/main.exe", "run",
                         "examples/hello.sa"],
    }
    for k, (m, mn) in external(cases, a.reps).items():
        print(f"ext_{k}\tmedian {m:.1f}ms min {mn:.1f}ms")
    # unit 35: eager bridge spawn A/B per path. host_text imports
    # only core names but sa_std_println matches the net-name
    # pattern, so it may pay a worker spawn it never uses;
    # std_net_misc/tcp are true net paths that should gain.
    eager_env = dict(os.environ, WASM_NET_EAGER="0")
    times = {}
    for name, p in [("hello", hello), ("host_text", built["host_text"]),
                    ("std_net_misc", built["std_net_misc"]),
                    ("std_net_tcp", built["std_net_tcp"])]:
        for tag, env in [("eager1", None), ("eager0", eager_env)]:
            times[f"{name}_{tag}"] = (["node", "tools/wasm_run.mjs", p], env)
    vals = {k: [] for k in times}
    for r in range(a.reps + 2):
        for k, (cmd, env) in times.items():
            t = time.perf_counter()
            subprocess.run(cmd, cwd=ROOT, env=env,
                           stdout=subprocess.DEVNULL,
                           stderr=subprocess.DEVNULL)
            if r >= 2:
                vals[k].append((time.perf_counter() - t) * 1000)
    for k, v in vals.items():
        print(f"ext_{k}\tmedian {statistics.median(v):.1f}ms "
              f"min {min(v):.1f}ms")
    # unit 25: V8 compile cache (NODE_COMPILE_CACHE) on the same
    # hello, warmed once, ABAB against the plain run
    cc_dir = os.path.join(tempfile.gettempdir(), "wasm_node_ccache")
    cc_env = dict(os.environ, NODE_COMPILE_CACHE=cc_dir)
    subprocess.run(["node", "tools/wasm_run.mjs", hello], cwd=ROOT,
                   env=cc_env, stdout=subprocess.DEVNULL,
                   stderr=subprocess.DEVNULL)
    times = {"plain": [], "ccache": []}
    for r in range(a.reps + 2):
        for k, env in [("plain", None), ("ccache", cc_env)]:
            t = time.perf_counter()
            subprocess.run(["node", "tools/wasm_run.mjs", hello],
                           cwd=ROOT, env=env, stdout=subprocess.DEVNULL,
                           stderr=subprocess.DEVNULL)
            if r >= 2:
                times[k].append((time.perf_counter() - t) * 1000)
    for k, v in times.items():
        print(f"ext_hello_{k}\tmedian {statistics.median(v):.1f}ms "
              f"min {min(v):.1f}ms")
    with tempfile.NamedTemporaryFile("w", suffix=".mjs", delete=False) as f:
        f.write(PROFILE); prof = f.name
    env = dict(os.environ,
               NET_HOST=os.path.join(ROOT, "tools/wasm_net_host.mjs"),
               NET_BRIDGE=os.path.join(ROOT, "tools/wasm_net_bridge.mjs"),
               WASM_RUN=os.path.join(ROOT, "tools/wasm_run.mjs"))
    ext = os.path.join(ROOT, "tools/wasm_host_ext.mjs")
    if os.path.exists(ext):
        env["HOST_EXT"] = ext
    pure = os.path.join(ROOT, "tools/wasm_host_pure.mjs")
    if os.path.exists(pure):
        env["HOST_PURE"] = pure
    out = subprocess.run(["node", "--experimental-vm-modules", prof,
                          hello, a.big], cwd=ROOT, env=env,
                         capture_output=True, text=True)
    sys.stdout.write(out.stdout)
    if out.returncode:
        sys.stderr.write(out.stderr); return out.returncode
    return 0

if __name__ == "__main__":
    sys.exit(main())
