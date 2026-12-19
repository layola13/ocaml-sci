#!/usr/bin/env python3
"""wasm startup floor pricing (unit 100).

Muse DM 67011: price the ~89ms startup floor, then optimize.
External wall: ABAB-interleaved process medians (machine drift
hits every case alike). Cases split the floor into node本体
(empty -e / empty .mjs / flag variants), wasm_run hello (core
only), and first-import programs per host family (pure=toml,
ext=env_get, net=std_net_misc), compile cache on/off.
In-process profile: first-import cost of node builtins the host
touches, parse cost of each host file, require() first load with
warm compile cache, env construction, wasm compile/instantiate,
worker isolate boot.

Usage: python3 tools/wasm_startup_floor.py [--reps N]
Needs _build/default/bin/main.exe (dune build) for examples.
"""
import argparse, os, statistics, subprocess, sys, tempfile, time

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))

PROFILE = r"""
import { readFileSync } from "node:fs";
import { createRequire, enableCompileCache } from "node:module";
import vm from "node:vm";
const require = createRequire(import.meta.url);
const med = (xs) => xs.sort((a, b) => a - b)[xs.length >> 1];
async function timed(label, fn, reps = 30) {
  const xs = [];
  for (let i = 0; i < reps; i++) {
    const t = performance.now(); await fn(); xs.push(performance.now() - t);
  }
  console.log(`${label}\t${med(xs).toFixed(3)}`);
}
const once = async (label, fn) => {
  const t = performance.now(); const r = await fn();
  console.log(`${label}\t${(performance.now() - t).toFixed(3)}`);
  return r;
};
// node builtin first-import costs (what a host family drags in)
for (const m of ["node:os", "node:zlib", "node:crypto",
                 "node:worker_threads", "node:net", "node:http",
                 "node:dgram", "node:child_process", "node:util"]) {
  await once(`import_first_${m.slice(5)}`, () => import(m));
}
// host file parse-only (vm.SourceTextModule, no compile cache)
for (const [label, rel] of [["wasm_run", "tools/wasm_run.mjs"],
                            ["host_pure", "tools/wasm_host_pure.mjs"],
                            ["host_ext", "tools/wasm_host_ext.mjs"],
                            ["net_host", "tools/wasm_net_host.mjs"],
                            ["net_bridge", "tools/wasm_net_bridge.mjs"]]) {
  const src = readFileSync(rel, "utf8");
  console.log(`parse_${label}_bytes\t${src.length}`);
  await timed(`parse_${label}`,
    () => new vm.SourceTextModule(src), 30);
}
// require() first load with warm V8 compile cache (88b path)
try { enableCompileCache(`${process.env.TMPDIR || "/tmp"}/ocaml-sci-wasm-ccache`); } catch {}
const H = { memBytes: () => Buffer.alloc(0), memView: () => Buffer.alloc(0),
  memU8: () => new Uint8Array(8), memStr: () => "",
  hostAlloc: () => 0n, storeU64: () => {}, storeU32: () => {},
  loadU64: () => 0n, loadU32: () => 0, allocHandle: () => 1,
  allocFmt: () => 0n, callEntry: () => null, sleepMs: () => 0n,
  dataView: () => new DataView(new ArrayBuffer(8)),
  writeMem: () => {}, stdoutWrite: () => {}, writeOut: () => {},
  fmtHandle: () => 0n, hostMalloc: () => 0n, handles: new Map(),
  finishStd: () => {}, noteErrno: () => {}, getStdLastError: () => 0n,
  env: {}, Z: () => require("node:zlib"), OS: () => require("node:os"),
  FS: () => require("node:fs"), fsFiles: new Map(),
  getMemory: () => null, procRpc: () => null,
  probeAlloc: () => 1, probeEntry: () => null, probeDelete: () => {},
  packSettings: () => 0n };
const pure = await once("require_host_pure_first",
  () => require(process.cwd() + "/tools/wasm_host_pure.mjs"));
await timed("makePureEnv", () => pure.makePureEnv(H));
const ext = await once("require_host_ext_first",
  () => require(process.cwd() + "/tools/wasm_host_ext.mjs"));
await timed("makeExtEnv", () => ext.makeExtEnv(H));
const net = await once("require_net_host_first",
  () => require(process.cwd() + "/tools/wasm_net_host.mjs"));
await timed("makeNetEnv", () => net.makeNetEnv(H));
// wasm compile / instantiate for hello + toml
for (const name of ["hello", "toml"]) {
  const bytes = readFileSync(process.env[`WASM_${name.toUpperCase()}`]);
  console.log(`${name}_bytes\t${bytes.length}`);
  await timed(`${name}_module_sync`, () => new WebAssembly.Module(bytes));
  const mod = new WebAssembly.Module(bytes);
  const env = new Proxy({}, { get: () => (...a) => 0n });
  await timed(`${name}_instantiate_sync`,
    () => new WebAssembly.Instance(mod, { env }));
}
// worker isolate boot (net bridge floor, unit 90d: 73.4ms)
const { Worker } = await import("node:worker_threads");
for (let i = 0; i < 3; i++) {
  const t = performance.now();
  const w = new Worker("require('node:worker_threads').parentPort.postMessage(1)",
    { eval: true });
  await new Promise((res) => w.once("message", res));
  console.log(`worker_boot_msg_${i}\t${(performance.now() - t).toFixed(3)}`);
  await w.terminate();
}
"""

def external(cases, reps):
    """ABAB interleave: round-robin cases, median+min per case.
    cases: name -> (cmd, env-or-None)."""
    times = {k: [] for k in cases}
    for r in range(reps + 2):
        for k, (cmd, env) in cases.items():
            t = time.perf_counter()
            subprocess.run(cmd, cwd=ROOT, env=env,
                           stdout=subprocess.DEVNULL,
                           stderr=subprocess.DEVNULL)
            if r >= 2:
                times[k].append((time.perf_counter() - t) * 1000)
    return {k: (statistics.median(v), min(v)) for k, v in times.items()}

def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--reps", type=int, default=21)
    ap.add_argument("--profile-only", action="store_true")
    a = ap.parse_args()
    tmp = tempfile.mkdtemp(prefix="wasm_floor_")
    built = {}
    for name in ["hello", "toml", "env_get", "std_net_misc",
                 "sha1_sha256", "host_text"]:
        p = os.path.join(tmp, f"{name}.wasm")
        subprocess.run([os.path.join(ROOT, "_build/default/bin/main.exe"),
                        "build-wasm", f"examples/{name}.sa", "-o", p],
                       cwd=ROOT, check=True, capture_output=True)
        built[name] = p

    # one-call probes per host family: first-import cost without
    # program work (toml/sha examples do real work on top)
    probe_src = {
      "pure_probe": "@extern sa_toml_new() -> u64\n"
        "@extern sa_toml_free(doc: u64) -> i32\n"
        "@main() -> i32:\nL_ENTRY:\n"
        "    doc = call @sa_toml_new()\n"
        "    rc = call @sa_toml_free(doc)\n"
        "    return rc\n",
      "ext_probe": "@extern sa_growvec_new(elem_size: u64, max_elems: u64) -> ptr\n"
        "@main() -> i32:\nL_ENTRY:\n"
        "    gv = call @sa_growvec_new(8, 4)\n"
        "    return 0\n",
      "net_probe": "@extern sa_std_last_error() -> i32\n"
        "@main() -> i32:\nL_ENTRY:\n"
        "    rc = call @sa_std_last_error()\n"
        "    return 0\n",
    }
    for name, src in probe_src.items():
        sp = os.path.join(tmp, f"{name}.sa")
        open(sp, "w").write(src)
        p = os.path.join(tmp, f"{name}.wasm")
        subprocess.run([os.path.join(ROOT, "_build/default/bin/main.exe"),
                        "build-wasm", sp, "-o", p],
                       cwd=ROOT, check=True, capture_output=True)
        built[name] = p
    empty_mjs = os.path.join(tmp, "empty.mjs")
    open(empty_mjs, "w").write("")
    empty_cjs = os.path.join(tmp, "empty.cjs")
    open(empty_cjs, "w").write("")
    nocache = dict(os.environ, WASM_COMPILE_CACHE="0")
    lazy0 = dict(os.environ, WASM_NET_EAGER="0")
    run = lambda p: ["node", "tools/wasm_run.mjs", p]
    print(f"# node {subprocess.run(['node','--version'],capture_output=True,text=True).stdout.strip()}"
          f" reps={a.reps} load={os.getloadavg()[0]:.2f}")
    cases = {
        "node_empty_e": (["node", "-e", ""], None),
        "node_empty_e_nowarn": (["node", "--no-warnings", "-e", ""], None),
        "node_empty_mjs": (["node", empty_mjs], None),
        "node_empty_cjs": (["node", empty_cjs], None),
        "node_import_fs": (["node", "--input-type=module", "-e",
                            "import 'node:fs';"], None),
        "node_import_os": (["node", "--input-type=module", "-e",
                            "import 'node:os';"], None),
        "hello": (run(built["hello"]), None),
        "hello_nocache": (run(built["hello"]), nocache),
        "hello_nowarn": (["node", "--no-warnings",
                          "tools/wasm_run.mjs", built["hello"]], None),
        "host_text": (run(built["host_text"]), None),
        "toml_pure": (run(built["toml"]), None),
        "toml_pure_nocache": (run(built["toml"]), nocache),
        "sha_pure": (run(built["sha1_sha256"]), None),
        "env_get_ext": (run(built["env_get"]), None),
        "env_get_ext_nocache": (run(built["env_get"]), nocache),
        "std_net_misc": (run(built["std_net_misc"]), None),
        "std_net_misc_lazy": (run(built["std_net_misc"]), lazy0),

        "pure_probe": (run(built["pure_probe"]), None),
        "pure_probe_nocache": (run(built["pure_probe"]), nocache),
        "ext_probe": (run(built["ext_probe"]), None),
        "ext_probe_nocache": (run(built["ext_probe"]), nocache),
        "net_probe_eager": (run(built["net_probe"]), None),
        "net_probe_lazy": (run(built["net_probe"]), lazy0),
        "node_empty_jitless": (["node", "--jitless", "-e", ""], None),
        "hello_jitless": (["node", "--jitless",
                           "tools/wasm_run.mjs", built["hello"]], None),
        "hello_ccache_env": (run(built["hello"]),
            dict(os.environ, NODE_COMPILE_CACHE=os.path.join(
                tempfile.gettempdir(), "ocaml-sci-wasm-ccache"))),
        "sa_run_hello": (["./_build/default/bin/main.exe", "run",
                          "examples/hello.sa"], None),
    }
    for k, (m, mn) in ({} if a.profile_only else external(cases, a.reps)).items():
        print(f"ext_{k}\tmedian {m:.1f}ms min {mn:.1f}ms")
    with tempfile.NamedTemporaryFile("w", suffix=".mjs", delete=False) as f:
        f.write(PROFILE); prof = f.name
    env = dict(os.environ, WASM_HELLO=built["hello"],
               WASM_TOML=built["toml"])
    out = subprocess.run(["node", "--experimental-vm-modules", prof],
                         cwd=ROOT, env=env,
                         capture_output=True, text=True)
    sys.stdout.write(out.stdout)
    if out.returncode:
        sys.stderr.write(out.stderr); return out.returncode
    return 0

if __name__ == "__main__":
    sys.exit(main())
