#!/usr/bin/env python3
"""Supplement: sart emit-obj correct arg order, rattle -O3 diag,
cleaner rerun of non-sart split rows (load lower than bench.py rounds)."""
import subprocess, time, statistics, pathlib, os, json, hashlib
H=pathlib.Path.home(); B=pathlib.Path(__file__).parent; W=B/"work"
SART=str(B/"bin/sa"); OCAML="/tmp/sart-r4t6-ocaml/_build/default/bin/main.exe"
RATTLE=str(H/"workspace/bear-ocaml/rattle-compare-20261227/pkg/rattle")
PRE=H/"workspace/bear-ocaml/rt-refactor-pilot-20261231/pre"
DEPS=[("core",[]),("os",["core"]),("access",["core","os"]),("global",["core"]),
      ("heap",["core","access","os"]),("alloc",["core","global"]),
      ("std",["core","access","alloc","global","heap","os"])]
CRATES=[f"{n}={PRE}/{n}.rti"+(","+",".join(d) if d else "") for n,d in DEPS]
LIB="core,alloc,os,access,heap,global,std"
def run(cmd,cwd=None,timeout=300):
    t=time.perf_counter()
    p=subprocess.run(cmd,capture_output=True,text=True,cwd=cwd,timeout=timeout)
    return time.perf_counter()-t,p.returncode,p.stdout,p.stderr
res={}
# sart emit-obj: usage is build-asm <file.sa> [--emit-obj out.o]
t,rc,so,se=run([SART,"build-asm",str(W/"big2000split.sa"),"--emit-obj",str(W/"b-sart.o")])
t2,rc2,so2,se2=run(["ld","-o",str(W/"b-sart-obj.exe"),str(W/"b-sart.o")]) if rc==0 else (0,-1,"","")
t3,rc3,so3,se3=run([str(W/"b-sart-obj.exe")]) if rc2==0 else (0,-1,"","")
res["split_sart_emitobj_ld"]={"compile_ms":round(t*1000,1),"rc":rc,"ld_ms":round(t2*1000,1),
  "ld_rc":rc2,"run_rc":rc3,"o_size":(W/"b-sart.o").stat().st_size if (W/"b-sart.o").exists() else -1,
  "exe_size":(W/"b-sart-obj.exe").stat().st_size if (W/"b-sart-obj.exe").exists() else -1,
  "stderr_tail":se[-300:]}
print(res["split_sart_emitobj_ld"],flush=True)
# rattle -O3 diag (reuse + nostd)
for label,cmd in [("reuse_O3",[RATTLE,"build"]+CRATES+["bench=big2000/src/main.rt,core,std","--crate-name","bench","--output","b-orig-rattle-O3","--unproved","--library-crates",LIB,"-O3"]),
                  ("nostd_O3",[RATTLE,"build","bench=big2000/src/main.rt","--crate-name","bench","--output","b-orig-rattle-nostdO3","--unproved","-O3"])]:
    tt=[]
    for _ in range(3):
        t,rc,so,se=run(cmd,cwd=W); tt.append(t)
    out=W/cmd[cmd.index("--output")+1]
    res[f"orig_rattle_{label}"]={"runs_ms":[round(x*1000,1) for x in tt],
      "median_ms":round(statistics.median(tt)*1000,1),"rc":rc,
      "out_size":out.stat().st_size if out.exists() else -1,"stderr_tail":se[-400:]}
    print(label,res[f"orig_rattle_{label}"],flush=True)
# rerun split non-sart rows, 7 interleaved rounds
jobs={
 "split_ocaml_s_rerun":([OCAML,"build-asm",str(W/"big2000split.sa"),"-o",str(W/"b-ocaml.s")],None),
 "split_rattle_reuse_rerun":([RATTLE,"build"]+CRATES+["bench=big2000split/src/main.rt,core,std","--crate-name","bench","--output","b-rattle-reuse","--unproved","--library-crates",LIB],W),
 "split_rattle_nostd_rerun":([RATTLE,"build","bench=big2000split/src/main.rt","--crate-name","bench","--output","b-rattle-nostd","--unproved"],W),
 "orig_ocaml_s_flags_rerun":([OCAML,"build-asm","--fn-size-warn","20000","--fn-size-error","100000",str(W/"big2000.sa"),"-o",str(W/"b-orig-ocaml.s")],None),
}
ts={k:[] for k in jobs}; rcs={}
keys=list(jobs)
for rnd in range(7):
    order=keys[rnd%len(keys):]+keys[:rnd%len(keys)]
    for k in order:
        cmd,cwd=jobs[k]; t,rc,so,se=run(cmd,cwd=cwd); ts[k].append(t); rcs[k]=rc
for k in keys:
    res[k]={"runs_ms":[round(x*1000,1) for x in ts[k]],
            "median_ms":round(statistics.median(ts[k])*1000,1),"rc":rcs[k]}
    print(k,res[k],"load",[round(x,2) for x in os.getloadavg()],flush=True)
res["load_end"]=os.getloadavg()
(B/"results2.json").write_text(json.dumps(res,indent=1))
print("DONE")
