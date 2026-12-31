#!/usr/bin/env python3
"""sart round6 thread6 probe differential: sa_regalloc::optimize
(rattle) vs OCaml Sa_regalloc.optimize (oracle/oracle, built from
lib/sa_regalloc.ml verbatim) on function chunks.

Chunks: (a) pre-regalloc function text extracted from the OCaml
oracle whole-chain output with the density emit gates on but
SA_REGALLOC=0 (cs/zero-elide forced on) -- optimizing it with
SA_REGALLOC=1 must reproduce the oracle --strip / regalloc-only
function chunk; (b) self-written synthetic chunks in cases/.

Env matrix per chunk: regalloc (cs on via SA_REGALLOC=1),
regalloc+xmm15, cs off (SA_CS_PRESERVE=0), push_imm off,
promote off, frame_sort off.  Stub tables compared normalized.
"""
import os, pathlib, re, subprocess, sys, difflib

B = pathlib.Path(__file__).parent
WT_ORACLE = pathlib.Path("/tmp/sart-r4t6-ocaml/_build/default/bin/main.exe")
PROBE = B / "probe/bin/probe"
ORACLE = B / "oracle/oracle"
BASE = {k: v for k, v in os.environ.items() if not k.startswith("SA_")}
BASE.update(SA_NO_INLINE="1", SA_NO_CONSTPROP="1", SA_DCE="no")
BUNDLE = dict(SA_REGALLOC="1", SA_SLOT_SHARE="1", SA_IMM32_MOV="1",
              SA_ALLOC_DIE="1", SA_MEMCPY_CALL="1",
              SA_FUNCTION_SECTIONS="1", SA_INLINE_MAX_BODY="32",
              SA_XMM15_ZERO="1", SA_STRIP_DENSITY="1")

def run(cmd, env):
    return subprocess.run(cmd, capture_output=True, text=True, env=env)

def fn_chunk(asm, label):
    lines = asm.splitlines(keepends=True)
    start = None
    for i, l in enumerate(lines):
        if l.rstrip("\n") == label + ":":
            start = i
            while start > 0 and lines[start - 1].startswith(
                    ("    .globl ", "    .weak ", "    .type ")):
                start -= 1
            break
    if start is None:
        return None
    for j in range(start, len(lines)):
        if lines[j].rstrip("\n") == "    ret":
            return "".join(lines[start:j + 1])
        # strip mode: epilogue may be jmp sa_ep_* with no ret in
        # the chunk; stop before the next function / text end
        if j > start and (lines[j].startswith("    .globl sa_f_")
                          or lines[j].rstrip("\n") == "sa_text_end:"):
            return "".join(lines[start:j])
    return None

def oracle_asm(sample, extra_args, env_extra):
    env = dict(BASE); env.update(env_extra)
    out = B / f"diff/probe2_{sample}_{abs(hash((tuple(extra_args), tuple(sorted(env_extra.items())))))%99999}.s"
    p = run([str(WT_ORACLE), "build-asm", str(B / f"samples/{sample}.sa"),
             "-o", str(out)] + extra_args, env)
    assert p.returncode == 0, (sample, p.stderr[:500])
    return out.read_text()

def norm_stubs(stderr):
    # PRO key=[...] / EPI key=[...] both sides; sart {:?} may differ
    rows = []
    for l in stderr.splitlines():
        m = re.match(r'(PRO|EPI) (\S+?)=(.+)', l)
        if m:
            items = re.findall(r'"([^"]*)"', m.group(3))
            rows.append(f"{m.group(1)} {m.group(2)}={items}")
    return sorted(rows)

def check(name, chunk, env_extra, expect=None):
    (B / "diff").mkdir(exist_ok=True)
    cf = B / f"diff/chunk_{name}.s"
    cf.write_text(chunk)
    env = dict(BASE); env.update(env_extra)
    p1 = run([str(PROBE), str(cf)], env)
    p2 = run([str(ORACLE), str(cf)], env)
    ok = (p1.returncode == 0 and p2.returncode == 0
          and p1.stdout == p2.stdout
          and norm_stubs(p1.stderr) == norm_stubs(p2.stderr))
    exp_ok = True
    if expect is not None:
        exp_ok = (p2.stdout == expect)
    status = "PASS" if (ok and exp_ok) else "FAIL"
    print(f"[{status}] {name} env={env_extra} sart={len(p1.stdout)}B "
          f"oracle={len(p2.stdout)}B stubs={norm_stubs(p2.stderr)}"
          + ("" if expect is None else f" expect_match={exp_ok}"))
    if not ok:
        d = list(difflib.unified_diff(p2.stdout.splitlines(),
                                      p1.stdout.splitlines(),
                                      "oracle", "sart", lineterm=""))
        for l in d[:60]:
            print("   ", l)
        if norm_stubs(p1.stderr) != norm_stubs(p2.stderr):
            print("    sart stubs", norm_stubs(p1.stderr),
                  "oracle stubs", norm_stubs(p2.stderr))
        if p1.returncode != 0:
            print("    sart rc", p1.returncode, p1.stderr[:400])
    if expect is not None and not exp_ok:
        d = list(difflib.unified_diff(expect.splitlines(),
                                      p2.stdout.splitlines(),
                                      "strip-chunk", "oracle-opt",
                                      lineterm=""))
        for l in d[:40]:
            print("   E", l)
    return ok and exp_ok

def main():
    fails = 0
    total = 0
    samples = [("hello", ["sa_f_main"]), ("fib", ["sa_f_fib", "sa_f_main"]),
               ("args8", ["sa_f_sum8", "sa_f_main"]),
               ("alloc", ["sa_f_main"]),
               ("big", ["sa_f_sink", "sa_f_poly", "sa_f_work",
                        "sa_f_main"])]
    fn_env = {"sa_f_sink": dict(RA_RET_VOID="1"),
              "sa_f_work": dict(RA_AREAS="128:64"),
              "sa_f_poly": dict(RA_AREAS="480:256")}
    # strip pre-image: bundle emit gates, regalloc off, cs+zero forced
    pre_env = dict(BUNDLE, SA_REGALLOC="0", SA_CS_PRESERVE="1",
                   SA_ZERO_ELIDE="1")
    for sample, fns in samples:
        pre = oracle_asm(sample, [], pre_env)
        strip = oracle_asm(sample, ["--strip"], {})
        for fn in fns:
            total += 1
            if not check(f"{sample}_{fn}_strip", fn_chunk(pre, fn),
                         dict(SA_REGALLOC="1", SA_XMM15_ZERO="1",
                              **fn_env.get(fn, {})),
                         expect=fn_chunk(strip, fn)):
                fails += 1
    # regalloc-only pre-image
    pre_env2 = dict(SA_REGALLOC="0", SA_CS_PRESERVE="1",
                    SA_ZERO_ELIDE="1")
    for sample, fns in samples:
        pre = oracle_asm(sample, [], pre_env2)
        reg = oracle_asm(sample, [], dict(SA_REGALLOC="1"))
        for fn in fns:
            total += 1
            if not check(f"{sample}_{fn}_regalloc", fn_chunk(pre, fn),
                         dict(SA_REGALLOC="1", **fn_env.get(fn, {})),
                         expect=fn_chunk(reg, fn)):
                fails += 1
    # synthetic chunks x env matrix
    envs = [("regalloc", dict(SA_REGALLOC="1")),
            ("xmm15", dict(SA_REGALLOC="1", SA_XMM15_ZERO="1")),
            ("csoff", dict(SA_REGALLOC="1", SA_CS_PRESERVE="0")),
            ("nopushimm", dict(SA_REGALLOC="1", SA_PUSH_IMM="0")),
            ("nopromote", dict(SA_REGALLOC="1", SA_REGALLOC_PROMOTE="0")),
            ("noframesort", dict(SA_REGALLOC="1", SA_FRAME_SORT="0")),
            ("abs32", dict(SA_REGALLOC="1", SA_ABS32_K="1"))]
    for cf in sorted((B / "cases").glob("*.s")):
        chunk = cf.read_text()
        for ename, env in envs:
            total += 1
            if not check(f"{cf.stem}_{ename}", chunk, env):
                fails += 1
    # areas / ret_void variants on zero case
    zero = (B / "cases/zero.s").read_text()
    for name, env in [
            ("zero_areas", dict(SA_REGALLOC="1", RA_AREAS="48:40,16:16")),
            ("zero_retvoid", dict(SA_REGALLOC="1", RA_RET_VOID="1"))]:
        total += 1
        if not check(name, zero, env):
            fails += 1
    print(f"probe differential: {total - fails}/{total} PASS")
    return 1 if fails else 0

if __name__ == "__main__":
    sys.exit(main())
