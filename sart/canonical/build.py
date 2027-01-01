#!/usr/bin/env python3
"""sart round17 line5: independent multi-crate build of the
regenerated layout (layout/src, 8 sart crates) with precompiled
std .rti reuse (std family artifacts copied from round16 line1
work/build into pre_std/; no std source root ever passed,
asserted per command).

Phases:
  cold : compile 7 lib crates + app from layout source, link
         bin/sa-cold. Each crate in its own rattle invocations
         (interface/bodies/export/object); dependencies only
         via .rti/.rtc/.export artifacts.
  hot  : .rti reuse -- libs consumed from pre/, only app
         recompiled + link, 3 runs; sha must equal cold.
  indep: each crate recompiled alone into pre2/ against
         dependency .rti only; artifact sha (.rti/.rtc/
         .export/.o) must equal cold pre/ artifacts.
Timings/sizes/sha/loadavg -> logs/build.json.
"""
import hashlib
import json
import os
import pathlib
import shutil
import subprocess
import sys
import time

B = pathlib.Path(__file__).parent
RATTLE = str(pathlib.Path.home()
             / "workspace/bear-ocaml/rattle-compare-20261227/pkg/rattle")
SRC = B / "layout" / "src"
PRE_STD = B / "pre_std"
LIB = "core,alloc,os,access,heap,global,std"
STD = ["core", "os", "access", "global", "heap", "alloc", "std"]
CRATES = [
    ("sa_base", ["core", "std"]),
    ("sa_front", ["core", "std", "sa_base"]),
    ("sa_opt", ["core", "std", "sa_base"]),
    ("sa_emit", ["core", "std", "sa_base", "sa_opt"]),
    ("sa_interp", ["core", "std", "sa_base", "sa_emit"]),
    ("obj_parse", ["core", "std"]),
    ("obj_encode", ["core", "std", "obj_parse"]),
    ("app", ["core", "std", "sa_base", "sa_front", "sa_opt",
             "sa_emit", "sa_interp", "obj_parse", "obj_encode"]),
]
DEPS = dict(CRATES)


def sha(p):
    return hashlib.sha256(pathlib.Path(p).read_bytes()).hexdigest()


def loadavg():
    return [round(x, 2) for x in os.getloadavg()]


def run(cmd, log, timeout=900):
    assert "rattle-std" not in " ".join(cmd), cmd
    t = time.perf_counter()
    try:
        p = subprocess.run(cmd, cwd=B, capture_output=True, text=True,
                           timeout=timeout)
        rc, out = p.returncode, p.stdout + p.stderr
    except subprocess.TimeoutExpired as e:
        rc, out = -99, f"TIMEOUT {timeout}s\n{e.stdout or ''}{e.stderr or ''}"
    dt = time.perf_counter() - t
    (B / "logs" / log).write_text(
        "$ " + " ".join(cmd) + f"\nrc={rc} s={dt:.3f}\n" + out)
    print(f"{log}: rc={rc} {dt:.1f}s", flush=True)
    if rc:
        print(out[-6000:], flush=True)
    return rc, dt


def dep_args(deps, pre):
    args = []
    for d in deps:
        base = PRE_STD if d in STD else pre
        args += ["--interface", str(base / f"{d}.rti"),
                 "--codegen-interface", str(base / f"{d}.rtc")]
    return args


def exports_below(name, pre):
    """Exports of every crate below `name` in build order."""
    below = []
    for n, _ in CRATES:
        if n == name:
            break
        below.append(n)
    return [str(PRE_STD / f"{d}.export") for d in STD] + \
           [str(pre / f"{d}.export") for d in below]


def compile_crate(name, tag, pre, dep_pre=None):
    dep_pre = dep_pre or pre
    deps = DEPS[name]
    root = str(SRC / name / f"{name}.rt")
    da = dep_args(deps, dep_pre)
    steps = [
        ("interface", [RATTLE, "interface", root, "--crate-name", name,
                       "--output", str(pre / f"{name}.rti"),
                       "--codegen-output", str(pre / f"{name}.rtc"),
                       "--library-crates", LIB] + da),
        ("bodies", [RATTLE, "bodies", root, "--crate-name", name,
                    "--output", str(pre / f"{name}.bodies"),
                    "--library-crates", LIB] + da),
        ("export", [RATTLE, "export", str(pre / f"{name}.bodies"),
                    "--crate-name", name,
                    "--output", str(pre / f"{name}.export"),
                    "--library-crates", LIB] + da),
        ("object", [RATTLE, "object", str(pre / f"{name}.bodies")]
         + exports_below(name, dep_pre)
         + ["--crate-name", name, "--output", str(pre / f"{name}.o"),
            "--library-crates", LIB] + da),
    ]
    total, per = 0.0, {}
    for step, cmd in steps:
        rc, dt = run(cmd, f"{tag}_{name}_{step}.log")
        per[step] = round(dt, 3)
        total += dt
        if rc:
            return rc, total, per
    return 0, total, per


def link_app(out, tag, pre):
    objs = [str(PRE_STD / f"{d}.o") for d in STD] + \
           [str(pre / f"{n}.o") for n, _ in CRATES]
    rc, dt = run([RATTLE, "imports"] + objs
                 + ["--crate-name", "app",
                    "--output", str(pre / "imports.o"),
                    "--library-crates", LIB], f"{tag}_imports.log")
    if rc:
        return rc, dt
    rc2, dt2 = run(["cc", "-o", str(pre / "image"),
                    str(pre / "imports.o"), "-lssl", "-lcrypto"],
                   f"{tag}_cc.log")
    if rc2:
        return rc2, dt + dt2
    rc3, dt3 = run([RATTLE, "link"] + objs
                   + ["--crate-name", "app", "--output", out,
                      "--unproved", "--image", str(pre / "image"),
                      "--library-crates", LIB], f"{tag}_link.log")
    return rc3, dt + dt2 + dt3


def main():
    for d in ("bin", "logs", "pre", "pre2", "pre_std"):
        (B / d).mkdir(exist_ok=True)
    # std precompiled family from round16 line1 work/build
    for n in STD:
        for ext in ("rti", "rtc", "export", "o"):
            src = B / "work" / "build" / f"{n}.{ext}"
            assert src.exists(), src
            shutil.copyfile(src, PRE_STD / f"{n}.{ext}")
    result = {"loadavg_start": loadavg()}
    phases = sys.argv[1:] or ["cold", "hot", "indep"]

    if "cold" in phases:
        for f in (B / "pre").iterdir():
            f.unlink()
        result["cold_loadavg"] = loadavg()
        t0 = time.perf_counter()
        cold = {}
        for name, _ in CRATES:
            rc, dt, steps = compile_crate(name, "cold", B / "pre")
            cold[name] = {"rc": rc, "s": round(dt, 3), "steps": steps}
            if rc:
                result["cold"] = cold
                (B / "logs/build.json").write_text(
                    json.dumps(result, indent=1) + "\n")
                return rc
        rc, dt = link_app("bin/sa-cold", "cold", B / "pre")
        cold["link"] = {"rc": rc, "s": round(dt, 3)}
        result["cold"] = cold
        result["cold_total_s"] = round(time.perf_counter() - t0, 3)
        result["cold_pass"] = sum(1 for n, _ in CRATES
                                  if cold[n]["rc"] == 0)
        if rc:
            (B / "logs/build.json").write_text(
                json.dumps(result, indent=1) + "\n")
            return rc
        result["bin_cold_size"] = (B / "bin/sa-cold").stat().st_size
        result["bin_cold_sha256"] = sha(B / "bin/sa-cold")
        print(f"COLD total={result['cold_total_s']}s "
              f"pass={result['cold_pass']}/8 "
              f"bin={result['bin_cold_size']}B "
              f"sha={result['bin_cold_sha256'][:16]}", flush=True)

    if "hot" in phases:
        if "bin_cold_sha256" not in result:
            result["bin_cold_sha256"] = sha(B / "bin/sa-cold")
            result["bin_cold_size"] = (B / "bin/sa-cold").stat().st_size
        result["hot_loadavg"] = loadavg()
        hot = []
        for i in range(3):
            t0 = time.perf_counter()
            rc, dt, steps = compile_crate("app", f"hot{i}", B / "pre")
            if rc == 0:
                rc, dt2 = link_app("bin/sa-hot", f"hot{i}", B / "pre")
                dt += dt2
            hot.append({"rc": rc, "s": round(time.perf_counter() - t0, 3),
                        "sha256": sha(B / "bin/sa-hot") if rc == 0
                        else None})
            if rc:
                break
        result["hot_runs"] = hot
        ok = sorted(h["s"] for h in hot if h["rc"] == 0)
        result["hot_median_s"] = ok[len(ok) // 2] if ok else None
        result["hot_eq_cold"] = bool(hot) and all(
            h["sha256"] == result["bin_cold_sha256"] for h in hot)
        print(f"HOT median={result['hot_median_s']}s "
              f"eq_cold={result['hot_eq_cold']}", flush=True)

    if "indep" in phases:
        result["indep_loadavg"] = loadavg()
        indep = {}
        for name, _ in CRATES:
            for f in (B / "pre2").iterdir():
                f.unlink()
            rc, dt, steps = compile_crate(name, "indep", B / "pre2",
                                          dep_pre=B / "pre")
            eq = {}
            if rc == 0:
                for e in ("rti", "rtc", "export", "o"):
                    eq[e] = sha(B / f"pre2/{name}.{e}") == \
                        sha(B / f"pre/{name}.{e}")
            indep[name] = {"rc": rc, "s": round(dt, 3),
                           "steps": steps, "artifact_eq_cold": eq}
            print(f"INDEP {name}: rc={rc} {dt:.1f}s eq={eq}",
                  flush=True)
        result["indep"] = indep
        result["indep_pass"] = sum(
            1 for v in indep.values()
            if v["rc"] == 0 and all(v["artifact_eq_cold"].values()))

    rc, _ = run([str(B / "bin/sa-cold"), "--version"],
                "smoke_version.log", timeout=30)
    result["smoke_version_rc"] = rc
    result["loadavg_end"] = loadavg()
    # merge with prior build.json if partial phases
    prev = {}
    if (B / "logs/build.json").exists() and len(phases) < 3:
        prev = json.loads((B / "logs/build.json").read_text())
    prev.update(result)
    (B / "logs/build.json").write_text(
        json.dumps(prev, indent=1) + "\n")
    print(json.dumps({k: prev.get(k) for k in
                      ("cold_total_s", "cold_pass", "bin_cold_size",
                       "hot_median_s", "hot_eq_cold", "indep_pass",
                       "smoke_version_rc")}, indent=1))
    return 0


if __name__ == "__main__":
    sys.exit(main())
