#!/usr/bin/env python3
"""Rebuild sart (round6 thread5 whole-chain source, copied verbatim to src/)
per muse caliber: std precompiled once, daily build passes the seven std
crate .rti roots (rt-refactor-pilot pre/), NOT std source roots.
obj_parse/obj_encode/app are own crates from source."""
import pathlib, subprocess, time, statistics, json, os
B = pathlib.Path(__file__).parent
H = pathlib.Path.home()
RATTLE = str(H / "workspace/bear-ocaml/rattle-compare-20261227/pkg/rattle")
PRE = H / "workspace/bear-ocaml/rt-refactor-pilot-20261231/pre"
LIB = "core,alloc,os,access,heap,global,std"
DEPS = [("core", []), ("os", ["core"]), ("access", ["core", "os"]),
        ("global", ["core"]), ("heap", ["core", "access", "os"]),
        ("alloc", ["core", "global"]),
        ("std", ["core", "access", "alloc", "global", "heap", "os"])]
crates = [n + "=" + str(PRE / f"{n}.rti") + ("," + ",".join(ds) if ds else "")
          for n, ds in DEPS]
crates += ["obj_parse=src/obj_parse.rt,core,std",
           "obj_encode=src/obj_encode.rt,core,std,obj_parse",
           "app=src/app.rt,core,std,obj_parse,obj_encode"]
cmd = [RATTLE, "build"] + crates + ["--crate-name", "app",
       "--output", "bin/sa", "--unproved", "--library-crates", LIB]
(B / "bin").mkdir(exist_ok=True); (B / "logs").mkdir(exist_ok=True)
ts = []
for i in range(3):
    t = time.perf_counter()
    p = subprocess.run(cmd, cwd=B, capture_output=True, text=True)
    dt = time.perf_counter() - t; ts.append(dt)
    print(f"build{i} rc={p.returncode} {dt*1000:.0f}ms load={os.getloadavg()}", flush=True)
    if p.returncode:
        print((p.stdout + p.stderr)[-4000:]); raise SystemExit(1)
(B / "logs/build_sart.log").write_text(" ".join(cmd) + "\n" + p.stdout + p.stderr)
res = {"cmd": cmd, "build_ms": [round(t*1000,1) for t in ts],
       "median_ms": round(statistics.median(ts)*1000,1),
       "bin_size": (B/"bin/sa").stat().st_size}
print(json.dumps(res, indent=1))
(B / "logs/build_sart.json").write_text(json.dumps(res, indent=1))
