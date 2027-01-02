#!/usr/bin/env python3
# Adapted from sart/canonical/build.py (BEAR) for ruili machine:
# RATTLE + PRE_STD point to local prebuilt; SRC=canonical/src.
import hashlib, json, os, pathlib, shutil, subprocess, sys, time
ROOT = pathlib.Path.home() / "workspace/rattle-refactor"
B = ROOT / "sart/sart/canonical"
RATTLE = str(ROOT / "tools/rattle")
SRC = B / "src"
PRE_STD = ROOT / "std-prebuilt-3237c1496"
LIB = "core,alloc,os,access,heap,global,std"
STD = ["core", "os", "access", "global", "heap", "alloc", "std"]
CRATES = [
    ("sa_base", ["core", "std"]), ("sa_front", ["core", "std", "sa_base"]),
    ("sa_opt", ["core", "std", "sa_base"]),
    ("sa_emit", ["core", "std", "sa_base", "sa_opt"]),
    ("sa_interp", ["core", "std", "sa_base", "sa_emit"]),
    ("obj_parse", ["core", "std"]),
    ("obj_encode", ["core", "std", "obj_parse"]),
    ("sa_sla", ["core", "std", "sa_base"]),
    ("sa_wasm", ["core", "std", "sa_base"]),
    ("sa_ec_a", ["core", "std", "sa_base"]),
    ("sa_ec_b", ["core", "std", "sa_base", "sa_ec_a"]),
    ("sa_ec_c", ["core", "std", "sa_base", "sa_ec_b"]),
    ("sa_ec_d", ["core", "std", "sa_base", "sa_ec_c"]),
    ("sa_ej_a", ["core", "std", "sa_base"]),
    ("sa_ej_b", ["core", "std", "sa_base", "sa_ej_a"]),
    ("sa_ej_c", ["core", "std", "sa_base", "sa_ej_b"]),
    ("app", ["core", "std", "sa_base", "sa_front", "sa_opt", "sa_emit",
             "sa_interp", "obj_encode", "sa_sla", "sa_wasm", "sa_ec_d", "sa_ej_c"]),
]
DEPS = dict(CRATES); TH = ["--threads", "4"]
PRE = ROOT / "sart-build/pre"; BIN = ROOT / "sart-build/bin"; LOGS = ROOT / "sart-build/logs"
for d in (PRE, BIN, LOGS): d.mkdir(parents=True, exist_ok=True)
# std exports/objects under BEAR naming
for n in STD:
    shutil.copyfile(PRE_STD / f"{n}.rtg", PRE_STD / f"{n}.export")
    shutil.copyfile(PRE_STD / f"{n}.rts", PRE_STD / f"{n}.o")

def run(cmd, log, timeout=600):
    assert "rattle/library" not in " ".join(cmd), cmd  # no std source root
    t = time.perf_counter()
    p = subprocess.run(cmd, cwd=B, capture_output=True, text=True, timeout=timeout)
    dt = time.perf_counter() - t
    (LOGS / log).write_text("$ " + " ".join(cmd) + f"\nrc={p.returncode} s={dt:.3f}\n" + p.stdout + p.stderr)
    print(f"{log}: rc={p.returncode} {dt:.1f}s", flush=True)
    if p.returncode: print((p.stdout + p.stderr)[-4000:], flush=True)
    return p.returncode, dt

def dep_args(deps):
    a = []
    for d in deps:
        base = PRE_STD if d in STD else PRE
        a += ["--interface", str(base / f"{d}.rti"), "--codegen-interface", str(base / f"{d}.rtc")]
    return a

def exports_below(name):
    below = [n for n, _ in CRATES if n != name]
    idx = [n for n, _ in CRATES].index(name); below = [n for n, _ in CRATES[:idx]]
    return [str(PRE_STD / f"{d}.export") for d in STD] + [str(PRE / f"{d}.export") for d in below]

t0 = time.perf_counter(); cold = {}
for name, _ in CRATES:
    root = str(SRC / name / f"{name}.rt"); da = dep_args(DEPS[name]); tot = 0
    steps = [
        ("interface", [RATTLE, "interface", root, "--crate-name", name, "--output", str(PRE / f"{name}.rti"), "--codegen-output", str(PRE / f"{name}.rtc"), "--library-crates", LIB] + TH + da),
        ("bodies", [RATTLE, "bodies", root, "--crate-name", name, "--output", str(PRE / f"{name}.bodies"), "--library-crates", LIB] + TH + da),
        ("export", [RATTLE, "export", str(PRE / f"{name}.bodies"), "--crate-name", name, "--output", str(PRE / f"{name}.export"), "--library-crates", LIB] + TH + da),
        ("object", [RATTLE, "object", str(PRE / f"{name}.bodies")] + exports_below(name) + ["--crate-name", name, "--output", str(PRE / f"{name}.o"), "--library-crates", LIB] + TH + da),
    ]
    rc = 0
    for step, cmd in steps:
        rc, dt = run(cmd, f"cold_{name}_{step}.log"); tot += dt
        if rc: break
    cold[name] = {"rc": rc, "s": round(tot, 3)}
    if rc: break
result = {"cold": cold, "cold_pass": sum(1 for v in cold.values() if v["rc"] == 0)}
if result["cold_pass"] == len(CRATES):
    objs = [str(PRE_STD / f"{d}.o") for d in STD] + [str(PRE / f"{n}.o") for n, _ in CRATES]
    rc, _ = run([RATTLE, "imports"] + objs + ["--crate-name", "app", "--output", str(PRE / "imports.o"), "--library-crates", LIB] + TH, "cold_imports.log")
    if rc == 0:
        rc, _ = run(["cc", "-o", str(PRE / "image"), str(PRE / "imports.o"), "-lssl", "-lcrypto"], "cold_cc.log")
    if rc == 0:
        rc, _ = run([RATTLE, "link"] + objs + ["--crate-name", "app", "--output", str(BIN / "sa-cold"), "--unproved", "--image", str(PRE / "image"), "--library-crates", LIB] + TH, "cold_link.log")
    result["link_rc"] = rc
    if rc == 0:
        result["bin_size"] = (BIN / "sa-cold").stat().st_size
        result["bin_sha256"] = hashlib.sha256((BIN / "sa-cold").read_bytes()).hexdigest()
result["cold_total_s"] = round(time.perf_counter() - t0, 3)
(LOGS / "build.json").write_text(json.dumps(result, indent=1) + "\n")
print(json.dumps({k: result.get(k) for k in ("cold_pass", "cold_total_s", "link_rc", "bin_size", "bin_sha256")}, indent=1))
