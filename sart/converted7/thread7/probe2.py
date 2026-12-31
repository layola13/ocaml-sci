import subprocess,time,pathlib,hashlib,os,sys
H=pathlib.Path.home(); W=H/"workspace/bear-ocaml/sart-round7-20261231/thread7/work"
SRC=str(W/"big2000.sa"); FLAGS=["--fn-size-warn","20000","--fn-size-error","100000"]
def run(cmd,cwd=None,timeout=300):
    t=time.perf_counter()
    try:
        p=subprocess.run(cmd,capture_output=True,text=True,cwd=cwd,timeout=timeout)
        return time.perf_counter()-t,p.returncode,p.stdout,p.stderr
    except subprocess.TimeoutExpired as e:
        return time.perf_counter()-t,"TIMEOUT",(e.stdout or b"").decode() if isinstance(e.stdout,bytes) else (e.stdout or ""),(e.stderr or b"").decode() if isinstance(e.stderr,bytes) else (e.stderr or "")
def show(name,cmd,cwd=None,out=None):
    t,rc,so,se=run(cmd,cwd=cwd)
    sz=out.stat().st_size if out and out.exists() else -1
    sha=hashlib.sha256(out.read_bytes()).hexdigest()[:16] if out and out.exists() and sz>0 else "-"
    print(f"{name} rc={rc} {t*1000:.0f}ms outsize={sz} sha={sha}\n  stdout_tail={so[-300:]!r}\n  stderr_tail={se[-500:]!r}",flush=True)
    return t,rc
# OCaml
show("ocaml .s",["/tmp/sart-r4t6-ocaml/_build/default/bin/main.exe","build-asm"]+FLAGS+[SRC,"-o",str(W/"p2-ocaml.s")],out=W/"p2-ocaml.s")
show("ocaml emit-obj",["/tmp/sart-r4t6-ocaml/_build/default/bin/main.exe","build-asm"]+FLAGS+["--emit-obj",SRC,"-o",str(W/"p2-ocaml.o")],out=W/"p2-ocaml.o")
# rattle reuse .rti (muse caliber) + nostd reference
R=str(H/"workspace/bear-ocaml/rattle-compare-20261227/pkg/rattle")
PRE=H/"workspace/bear-ocaml/rt-refactor-pilot-20261231/pre"
DEPS=[("core",[]),("os",["core"]),("access",["core","os"]),("global",["core"]),("heap",["core","access","os"]),("alloc",["core","global"]),("std",["core","access","alloc","global","heap","os"])]
crates=[f"{n}={PRE}/{n}.rti"+(","+",".join(d) if d else "") for n,d in DEPS]
show("rattle-reuse-rti",[R,"build"]+crates+["bench=big2000/src/main.rt,core,std","--crate-name","bench","--output","p2-rattle-reuse","--unproved","--library-crates","core,alloc,os,access,heap,global,std"],cwd=W,out=W/"p2-rattle-reuse")
show("rattle-nostd",[R,"build","bench=big2000/src/main.rt","--crate-name","bench","--output","p2-rattle-nostd","--unproved"],cwd=W,out=W/"p2-rattle-nostd")
show("rattle-nostd-1thr",[R,"build","bench=big2000/src/main.rt","--crate-name","bench","--output","p2-rattle-nostd1","--unproved","--threads","1"],cwd=W,out=W/"p2-rattle-nostd1")
for exe in ["p2-ocaml.o"]:
    pass
t,rc,so,se=run(["ld","-o",str(W/"p2-ocaml.exe"),str(W/"p2-ocaml.o")]); print(f"ocaml ld rc={rc} {t*1000:.0f}ms size={(W/'p2-ocaml.exe').stat().st_size if (W/'p2-ocaml.exe').exists() else -1}",flush=True)
for name in ["p2-ocaml.exe","p2-rattle-reuse","p2-rattle-nostd"]:
    t,rc,so,se=run([str(W/name)]); print(f"run {name} rc={rc} {t*1000:.1f}ms out={so[:50]!r}",flush=True)
# sart chains
for tname in ["thread8","thread7","thread5","thread6"]:
    exe=str(H/f"workspace/bear-ocaml/sart-round6-20261231/{tname}/bin/sa")
    out=W/f"p2-sart-{tname}.s"
    show(f"sart-{tname} .s",[exe,"build-asm"]+FLAGS+[SRC,"-o",str(out)],out=out)
print("load",os.getloadavg())
