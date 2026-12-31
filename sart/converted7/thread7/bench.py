#!/usr/bin/env python3
"""sart round7 thread7: compile-time benchmark, big2000 same caliber.
Caliber (muse sync 2026-12-31): rattle side passes seven precompiled std
crate .rti roots (reuse), not std source roots; --unproved. No-std rattle
kept as reference row only. SA side: build-asm default posture.
Original big2000 main has 14007 instr > fn-size guard 5000: OCaml needs
--fn-size-warn/--fn-size-error raised; sart chains do not wire those flags
(probe2.log), so primary full-compile table uses big2000split (f0..f1999
byte-identical, main split into 20 g helpers x100 calls, same total work).
Wall ms, interleaved rounds, median."""
import subprocess, time, statistics, pathlib, hashlib, os, json
H = pathlib.Path.home(); B = pathlib.Path(__file__).parent; W = B / "work"
SART = str(B / "bin/sa")  # rebuilt from round6-t5 source via .rti caliber
OCAML = "/tmp/sart-r4t6-ocaml/_build/default/bin/main.exe"
RATTLE = str(H / "workspace/bear-ocaml/rattle-compare-20261227/pkg/rattle")
PRE = H / "workspace/bear-ocaml/rt-refactor-pilot-20261231/pre"
DEPS = [("core",[]),("os",["core"]),("access",["core","os"]),("global",["core"]),
        ("heap",["core","access","os"]),("alloc",["core","global"]),
        ("std",["core","access","alloc","global","heap","os"])]
CRATES = [f"{n}={PRE}/{n}.rti" + (","+",".join(d) if d else "") for n,d in DEPS]
LIB = "core,alloc,os,access,heap,global,std"
FLAGS = ["--fn-size-warn","20000","--fn-size-error","100000"]
res = {"load_start": os.getloadavg()}

def run(cmd, cwd=None, timeout=300):
    t = time.perf_counter()
    try:
        p = subprocess.run(cmd, capture_output=True, text=True, cwd=cwd, timeout=timeout)
        return time.perf_counter()-t, p.returncode, p.stdout, p.stderr
    except subprocess.TimeoutExpired:
        return time.perf_counter()-t, "TIMEOUT", "", ""
def med(ts): return round(statistics.median(ts)*1000, 1)
def rec(name, ts, rc, out=None):
    d = {"runs_ms": [round(t*1000,1) for t in ts], "median_ms": med(ts), "rc": rc}
    if out and out.exists():
        d["out_size"] = out.stat().st_size
        d["out_sha256_16"] = hashlib.sha256(out.read_bytes()).hexdigest()[:16]
    res[name] = d; print(name, d, "load", [round(x,2) for x in os.getloadavg()], flush=True)

def rattle_cmd(src_rt, out, reuse=True, extra=None):
    if reuse:
        return [RATTLE,"build"]+CRATES+[f"bench={src_rt},core,std","--crate-name","bench",
                "--output",out,"--unproved","--library-crates",LIB]+(extra or [])
    return [RATTLE,"build",f"bench={src_rt}","--crate-name","bench",
            "--output",out,"--unproved"]+(extra or [])

SPLIT_SA = str(W/"big2000split.sa"); ORIG_SA = str(W/"big2000.sa")

# ---- primary: big2000split, 5 interleaved rounds (rotated order) ----
jobs = {
 "split_sart_s":      ([SART,"build-asm",SPLIT_SA,"-o",str(W/"b-sart.s")], None, W/"b-sart.s"),
 "split_ocaml_s":     ([OCAML,"build-asm",SPLIT_SA,"-o",str(W/"b-ocaml.s")], None, W/"b-ocaml.s"),
 "split_rattle_reuse":(rattle_cmd("big2000split/src/main.rt","b-rattle-reuse"), W, W/"b-rattle-reuse"),
 "split_rattle_nostd":(rattle_cmd("big2000split/src/main.rt","b-rattle-nostd",reuse=False), W, W/"b-rattle-nostd"),
}
ts = {k: [] for k in jobs}; rcs = {}
keys = list(jobs)
for rnd in range(5):
    order = keys[rnd % len(keys):] + keys[:rnd % len(keys)]
    for k in order:
        cmd, cwd, out = jobs[k]
        t, rc, so, se = run(cmd, cwd=cwd); ts[k].append(t); rcs[k] = rc
        print(f"round{rnd} {k} rc={rc} {t*1000:.0f}ms", flush=True)
for k in keys: rec(k, ts[k], rcs[k], jobs[k][2])

# ---- emit-obj + ld totals (3 rounds ocaml, 1 round sart: ~40s each) ----
for name, exe, rounds in [("split_ocaml_emitobj_ld", OCAML, 3), ("split_sart_emitobj_ld", SART, 1)]:
    tot, comp, link = [], [], []
    for _ in range(rounds):
        t, rc, so, se = run([exe,"build-asm","--emit-obj",SPLIT_SA,"-o",str(W/"b.o")])
        t2, rc2, so2, se2 = run(["ld","-o",str(W/"b.exe"),str(W/"b.o")])
        comp.append(t); link.append(t2); tot.append(t+t2)
        print(name, f"rc={rc}/{rc2} compile {t*1000:.0f}ms ld {t2*1000:.0f}ms err={se[-200:]!r}", flush=True)
    rec(name, tot, rc, W/"b.exe")
    res[name]["compile_median_ms"] = med(comp); res[name]["ld_median_ms"] = med(link)

# ---- correctness: assemble sart/ocaml .s, run all, compare rc ----
for name, s in [("sart", W/"b-sart.s"), ("ocaml", W/"b-ocaml.s")]:
    t, rc, so, se = run(["bash","-c",f"as -o {W}/b-{name}.o {s} && ld -o {W}/b-{name}.exe {W}/b-{name}.o"])
    t2, rc2, so2, se2 = run([str(W/f"b-{name}.exe")])
    res[f"run_split_{name}"] = {"asld_rc": rc, "run_rc": rc2, "exe_size": (W/f"b-{name}.exe").stat().st_size if (W/f"b-{name}.exe").exists() else -1}
    print("run", name, res[f"run_split_{name}"], flush=True)
t, rc, so, se = run([str(W/"b-rattle-reuse")])
res["run_split_rattle"] = {"run_rc": rc, "exe_size": (W/"b-rattle-reuse").stat().st_size}
print("run rattle", res["run_split_rattle"], flush=True)

# ---- stage: check only (flatten+verify) ----
for name, exe, rounds in [("split_ocaml_check", OCAML, 5), ("split_sart_check", SART, 1)]:
    tt = []
    for _ in range(rounds):
        t, rc, so, se = run([exe,"check",SPLIT_SA]); tt.append(t)
    rec(name, tt, rc)

# ---- scaling gradient N=200/500/1000 (split shape, g per 100) ----
def gen(n):
    sa = []
    for i in range(n):
        sa.append(f"@f{i}(x: i64) -> i64:\nL_ENTRY:\n    t = mul x, 3\n    a = add t, {i}\n    !t\n    !x\n    u = shl a, 7\n    b = xor a, u\n    !u\n    !a\n    v = ashr b, 3\n    c = add b, v\n    !v\n    !b\n    w = mul c, 5\n    !c\n    r = sub w, {i}\n    !w\n    return r\n")
    G = n//100
    for g in range(G):
        body = [f"@g{g}() -> i64:\nL_ENTRY:\n    s_slot = stack_alloc 8\n    store s_slot+0, 0 as i64"]
        for k in range(100):
            i = g*100+k
            body.append(f"    v{k} = call @f{i}({i})\n    s{k} = load s_slot+0 as i64\n    n{k} = add s{k}, v{k}\n    store s_slot+0, n{k} as i64\n    !v{k}\n    !s{k}\n    !n{k}")
        body.append("    s = load s_slot+0 as i64\n    return s\n"); sa.append("\n".join(body))
    body = ["@main() -> i32:\nL_ENTRY:\n    s_slot = stack_alloc 8\n    store s_slot+0, 0 as i64"]
    for g in range(G):
        body.append(f"    v{g} = call @g{g}()\n    s{g} = load s_slot+0 as i64\n    n{g} = add s{g}, v{g}\n    store s_slot+0, n{g} as i64\n    !v{g}\n    !s{g}\n    !n{g}")
    body.append("    s = load s_slot+0 as i64\n    r = and s, 255\n    !s\n    return r\n"); sa.append("\n".join(body))
    (W/f"big{n}split.sa").write_text("\n".join(sa))
    rt = [f"fn f{i}(x:i64)->i64 {{ let a=x*3+{i}; let b=a^(a<<7); let c=b+(b>>3); c*5-{i} }}" for i in range(n)]
    for g in range(G):
        rt.append(f"fn g{g}()->i64 {{ let mut s:i64=0; " + "".join(f"s+=f{g*100+k}({g*100+k});" for k in range(100)) + " s }")
    rt.append("fn main() -> u8 { let mut s:i64=0; " + "".join(f"s+=g{g}();" for g in range(G)) + "(s & 255) as u8 }")
    d = W/f"big{n}split/src"; d.mkdir(parents=True, exist_ok=True)
    (d/"main.rt").write_text("\n".join(rt)+"\n")
for n in [200, 500, 1000]:
    gen(n)
    for name, cmd, cwd, rounds in [
        (f"scale{n}_sart_s", [SART,"build-asm",str(W/f"big{n}split.sa"),"-o",str(W/f"b{n}-sart.s")], None, 1),
        (f"scale{n}_ocaml_s", [OCAML,"build-asm",str(W/f"big{n}split.sa"),"-o",str(W/f"b{n}-ocaml.s")], None, 3),
        (f"scale{n}_rattle_reuse", rattle_cmd(f"big{n}split/src/main.rt", f"b{n}-rattle"), W, 3)]:
        tt = []
        for _ in range(rounds):
            t, rc, so, se = run(cmd, cwd=cwd); tt.append(t)
        rec(name, tt, rc)

# ---- original big2000 ----
for name, cmd, cwd, rounds, out in [
    ("orig_ocaml_s_flags", [OCAML,"build-asm"]+FLAGS+[ORIG_SA,"-o",str(W/"b-orig-ocaml.s")], None, 5, W/"b-orig-ocaml.s"),
    ("orig_ocaml_reject_default", [OCAML,"build-asm",ORIG_SA,"-o",str(W/"b-orig-rej.s")], None, 3, None),
    ("orig_rattle_reuse", rattle_cmd("big2000/src/main.rt","b-orig-rattle-reuse"), W, 5, W/"b-orig-rattle-reuse"),
    ("orig_rattle_nostd", rattle_cmd("big2000/src/main.rt","b-orig-rattle-nostd",reuse=False), W, 5, W/"b-orig-rattle-nostd"),
    ("orig_rattle_reuse_O3", rattle_cmd("big2000/src/main.rt","b-orig-rattle-O3",extra=["-O3"]), W, 3, W/"b-orig-rattle-O3")]:
    tt = []
    for _ in range(rounds):
        t, rc, so, se = run(cmd, cwd=cwd); tt.append(t)
    rec(name, tt, rc, out)
# sart original: one clean run (expected fn-size reject + abort)
t, rc, so, se = run([SART,"build-asm",ORIG_SA,"-o",str(W/"b-orig-sart.s")])
rec("orig_sart_default", [t], rc)
res["orig_sart_default"]["stderr_tail"] = se[-400:]
res["load_end"] = os.getloadavg()
(B/"results.json").write_text(json.dumps(res, indent=1))
print("DONE load", res["load_end"])
