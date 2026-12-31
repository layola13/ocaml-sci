#!/usr/bin/env python3
import pathlib, subprocess, sys, time
B = pathlib.Path(__file__).parent
R = str(pathlib.Path.home()/"workspace/bear-ocaml/rattle-compare-20261227/pkg/rattle")
PRE = pathlib.Path.home()/"workspace/bear-ocaml/rt-refactor-pilot-20261231/pre"
LIB = "core,alloc,os,access,heap,global,std"
DEPS = [("core",[]),("os",["core"]),("access",["core","os"]),("global",["core"]),
        ("heap",["core","access","os"]),("alloc",["core","global"]),
        ("std",["core","access","alloc","global","heap","os"])]
def build():
    part = (B/"../src/parts/21_sa_regalloc.rtfrag").read_text()
    main = (B/"src/main_tail.rt").read_text()
    (B/"src/main.rt").write_text("pub mod sa_regalloc {\n"+part+"\n}\n"+main)
    crates=[n+"="+str(PRE/f"{n}.rti")+(","+",".join(ds) if ds else "") for n,ds in DEPS]
    crates.append("app=src/main.rt,core,std")
    cmd=[R,"build"]+crates+["--crate-name","app","--output","bin/probe","--unproved","--library-crates",LIB]
    t=time.perf_counter(); p=subprocess.run(cmd,cwd=B,capture_output=True,text=True); dt=time.perf_counter()-t
    (B/"../logs/probe_build.log").write_text(p.stdout+p.stderr)
    print(f"probe build rc={p.returncode} compile_s={dt:.3f}")
    if p.returncode: print((p.stdout+p.stderr)[-8000:])
    else: print(f"bin/probe size={(B/'bin/probe').stat().st_size}")
    return p.returncode
if __name__=="__main__": sys.exit(build())
