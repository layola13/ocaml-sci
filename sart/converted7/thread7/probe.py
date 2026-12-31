import subprocess,time,pathlib,hashlib,os
H=pathlib.Path.home(); W=H/"workspace/bear-ocaml/sart-round7-20261231/thread7/work"
SA_SRC=str(W/"big2000.sa")
cands={
 "ocaml":"/tmp/sart-r4t6-ocaml/_build/default/bin/main.exe",
 "sart-t5":str(H/"workspace/bear-ocaml/sart-round6-20261231/thread5/bin/sa"),
 "sart-t6":str(H/"workspace/bear-ocaml/sart-round6-20261231/thread6/bin/sa"),
 "sart-t7":str(H/"workspace/bear-ocaml/sart-round6-20261231/thread7/bin/sa"),
 "sart-t8":str(H/"workspace/bear-ocaml/sart-round6-20261231/thread8/bin/sa"),
}
def run(cmd,env=None,cwd=None):
    e=dict(os.environ); e.update(env or {})
    t=time.perf_counter(); p=subprocess.run(cmd,capture_output=True,text=True,env=e,cwd=cwd)
    return time.perf_counter()-t,p
for name,exe in cands.items():
    for mode,extra in [("default",[]),("noopt",{"SA_NO_INLINE":"1","SA_NO_CONSTPROP":"1","SA_DCE":"no"})]:
        out=W/f"probe-{name}-{mode}.s"
        t,p=run([exe,"build-asm",SA_SRC,"-o",str(out)],env=extra if isinstance(extra,dict) else None)
        sz=out.stat().st_size if out.exists() else -1
        sha=hashlib.sha256(out.read_bytes()).hexdigest()[:16] if out.exists() else "-"
        print(f"{name} {mode} .s rc={p.returncode} {t*1000:.0f}ms size={sz} sha={sha} err={p.stderr[-200:]!r}",flush=True)
    # emit-obj default
    o=W/f"probe-{name}.o"; exe_out=W/f"probe-{name}.exe"
    t,p=run([exe,"build-asm","--emit-obj",SA_SRC,"-o",str(o)])
    print(f"{name} emit-obj rc={p.returncode} {t*1000:.0f}ms osize={o.stat().st_size if o.exists() else -1} err={p.stderr[-200:]!r}",flush=True)
    if p.returncode==0 and o.exists():
        t2,p2=run(["ld","-o",str(exe_out),str(o)])
        t3,p3=run([str(exe_out)])
        print(f"  ld rc={p2.returncode} {t2*1000:.0f}ms exesize={exe_out.stat().st_size if exe_out.exists() else -1} run_rc={p3.returncode} out={p3.stdout[:50]!r}",flush=True)
# rattle
R=str(H/"workspace/bear-ocaml/rattle-compare-20261227/pkg/rattle")
for label,opt in [("dev",[]),("dev1",["--threads","1"]),("O3",["-O3"])]:
    t,p=run([R,"build","bench=big2000/src/main.rt","--crate-name","bench","--output",f"probe-rattle-{label}","--unproved"]+opt,cwd=W)
    out=W/f"probe-rattle-{label}"
    t3,p3=run([str(out)]) if out.exists() else (0,None)
    print(f"rattle {label} rc={p.returncode} {t*1000:.0f}ms size={out.stat().st_size if out.exists() else -1} run_rc={p3.returncode if p3 else '-'} err={p.stderr[-200:]!r}",flush=True)
print("load",os.getloadavg())
