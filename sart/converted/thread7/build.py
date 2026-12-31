#!/usr/bin/env python3
"""Build+run thread7 probe with rattle, reusing precompiled .rti std.

Pattern copied from rt-refactor-pilot-20261231/bench.py rt_cmd(mode='reuse'):
crates core/os/access/global/heap/alloc/std from pre/<n>.rti beside their
.rtc/.rts/.rtg, app depends on core,std, --library-crates, --unproved.
Also re-runs the original (verbatim OCaml) files for the error census.
"""
import pathlib, subprocess, sys, time

B = pathlib.Path(__file__).parent
HOME = pathlib.Path.home()
R = str(HOME / "workspace/bear-ocaml/rattle-compare-20261227/pkg/rattle")
PRE = HOME / "workspace/bear-ocaml/rt-refactor-pilot-20261231/pre"
SRC = HOME / "workspace/bear-ocaml/sart-wt/sart/thread7"
LIB = "core,alloc,os,access,heap,global,std"
DEPS = [("core", []), ("os", ["core"]), ("access", ["core", "os"]),
        ("global", ["core"]), ("heap", ["core", "access", "os"]),
        ("alloc", ["core", "global"]),
        ("std", ["core", "access", "alloc", "global", "heap", "os"])]


def run(cmd, log):
    t = time.perf_counter()
    p = subprocess.run(cmd, cwd=B, capture_output=True, text=True)
    dt = time.perf_counter() - t
    (B / "logs" / log).write_text(
        "$ " + " ".join(cmd) + f"\nrc={p.returncode} wall={dt:.3f}s\n"
        + p.stdout + p.stderr)
    return dt, p


def main():
    (B / "bin").mkdir(exist_ok=True)
    (B / "logs").mkdir(exist_ok=True)
    crates = []
    for n, ds in DEPS:
        crates.append(f"{n}={PRE}/{n}.rti" + ("," + ",".join(ds) if ds else ""))
    crates.append("app=probe.rt,core,std")
    cmd = [R, "build"] + crates + ["--crate-name", "app", "--output",
                                   "bin/probe", "--unproved",
                                   "--library-crates", LIB]
    dt, p = run(cmd, "probe_build.log")
    print(f"probe build rc={p.returncode} wall={dt:.3f}s")
    if p.returncode:
        print((p.stdout + p.stderr)[-4000:])
        return 1
    size = (B / "bin/probe").stat().st_size
    dt, p = run([str(B / "bin/probe")], "probe_run.log")
    print(f"probe run rc={p.returncode} (42=all checks pass) size={size}B wall={dt:.3f}s")
    # original verbatim files: error census (expected to fail parse)
    for f in ["emit_js", "emit_c", "emit_wasm"]:
        dt, p = run([R, "build", f"app={SRC}/{f}.rt", "--crate-name", "app",
                     "--output", f"bin/orig_{f}", "--unproved"],
                    f"orig_{f}.log")
        tail = (p.stdout + p.stderr).strip().splitlines()[-1:]
        print(f"orig {f}: rc={p.returncode} wall={dt:.3f}s {tail}")
    return 0 if p.returncode else 0


if __name__ == "__main__":
    sys.exit(main())
