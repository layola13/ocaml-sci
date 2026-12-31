import subprocess,time,pathlib,hashlib,os
H=pathlib.Path.home(); W=H/"workspace/bear-ocaml/sart-round7-20261231/thread7/work"
SRC=str(W/"big2000split.sa")
def run(cmd,cwd=None,timeout=300):
    t=time.perf_counter()
    try:
        p=subprocess.run(cmd,capture_output=True,text=True,cwd=cwd,timeout=timeout)
        return time.perf_counter()-t,p.returncode,p.stdout,p.stderr
    except subprocess.TimeoutExpired:
        return time.perf_counter()-t,"TIMEOUT","",""
def show(name,cmd,cwd=None,out=None):
    t,rc,so,se=run(cmd,cwd=cwd)
    sz=out.stat().st_size if out and out.exists() else -1
    sha=hashlib.sha256(out.read_bytes()).hexdigest()[:16] if out and out.exists() and sz>0 else "-"
    print(f"{name} rc={rc} {t*1000:.0f}ms outsize={sz} sha={sha} stderr_tail={se[-300:]!r}",flush=True)
show("ocaml split .s",["/tmp/sart-r4t6-ocaml/_build/default/bin/main.exe","build-asm",SRC,"-o",str(W/"p3-ocaml.s")],out=W/"p3-ocaml.s")
show("ocaml split check",["/tmp/sart-r4t6-ocaml/_build/default/bin/main.exe","check",SRC])
R=str(H/"workspace/bear-ocaml/rattle-compare-20261227/pkg/rattle")
PRE=H/"workspace/bear-ocaml/rt-refactor-pilot-20261231/pre"
DEPS=[("core",[]),("os",["core"]),("access",["core","os"]),("global",["core"]),("heap",["core","access","os"]),("alloc",["core","global"]),("std",["core","access","alloc","global","heap","os"])]
crates=[f"{n}={PRE}/{n}.rti"+(","+",".join(d) if d else "") for n,d in DEPS]
show("rattle-reuse split",[R,"build"]+crates+["bench=big2000split/src/main.rt,core,std","--crate-name","bench","--output","p3-rattle-reuse","--unproved","--library-crates","core,alloc,os,access,heap,global,std"],cwd=W,out=W/"p3-rattle-reuse")
show("rattle-nostd split",[R,"build","bench=big2000split/src/main.rt","--crate-name","bench","--output","p3-rattle-nostd","--unproved"],cwd=W,out=W/"p3-rattle-nostd")
for tname in ["thread5","thread6","thread7","thread8"]:
    exe=str(H/f"workspace/bear-ocaml/sart-round6-20261231/{tname}/bin/sa")
    out=W/f"p3-sart-{tname}.s"
    show(f"sart-{tname} split .s",[exe,"build-asm",SRC,"-o",str(out)],out=out)
print("load",os.getloadavg())
