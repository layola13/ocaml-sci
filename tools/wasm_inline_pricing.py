#!/usr/bin/env python3
"""Leaf-inline budget ladder pricing (unit 89).

Builds examples/*.sa + corpus sample (every 8th demo, same口径
as wasm_size_audit.py) and synthetic hot cases under each
SA_WASM_INLINE_* budget rung, reporting size totals/medians and
process-level net-of-hello medians (interleaved rounds).

Rungs: (max_inst, max_sites, max_expanded); expanded<=0 = no cap.
Hot cases: call20m (5-inst leaf, 1 site, from wasm_perf),
multi4 (5-inst leaf, 4 sites in loop, 5M iters),
leaf12 (12-inst leaf, 1 site, 20M), leaf16x4 (16-inst leaf,
4 sites, 5M).  Each case self-checks ok/rc0 on every run.

Usage: wasm_inline_pricing.py [reps]
"""
import importlib.util
import os
import statistics
import subprocess
import sys
import tempfile
import time

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
SA = os.path.join(ROOT, "_build/default/bin/main.exe")
HOST = os.path.join(ROOT, "tools/wasm_run.mjs")
CORPUS = os.path.expanduser("~/workspace/sci-corpus")
ENV = dict(os.environ, SA_STD_PATH=os.path.join(CORPUS, "sa_std"))

spec = importlib.util.spec_from_file_location(
    "wp", os.path.join(ROOT, "tools/wasm_perf.py"))
wp = importlib.util.module_from_spec(spec)
spec.loader.exec_module(wp)
HEAD, TAIL = wp.HEAD, wp.TAIL

RUNGS = [
    (8, 1, 0),      # landed unit 88d budget
    (8, 2, 0),
    (8, 4, 0),
    (8, 8, 0),
    (8, 16, 0),
    (8, 9999, 0),
    (12, 1, 0),
    (12, 4, 0),
    (16, 1, 0),
    (16, 4, 0),
    (16, 9999, 0),
    (24, 4, 0),
    (16, 9999, 64),   # expanded cap: inst*sites <= 64
    (16, 9999, 128),
    (24, 9999, 128),
    # two-tier combos (inst, sites, exp, inst2, sites2)
    (8, 8, 0, 16, 1),
    (8, 9999, 0, 16, 1),
    (8, 8, 0, 12, 1),
    (8, 8, 0, 24, 1),
    (8, 4, 0, 16, 2),
]


def leaf(nops):
    # helper with nops arithmetic insts + releases + return;
    # total insts = nops + (nops-1 releases) + !x + return
    lines = ["@helper(x: i64) -> i64:", "L_ENTRY:",
             "    t0 = mul x, 3"]
    for k in range(1, nops):
        lines.append(f"    t{k} = add t{k-1}, {k}")
    for k in range(nops - 1):
        lines.append(f"    !t{k}")
    lines.append("    !x")
    lines.append(f"    return t{nops-1}")
    # value: 3x + sum(1..nops-1)
    return "\n".join(lines) + "\n", nops * (nops - 1) // 2


def loop_main(calls, limit, check):
    body = ""
    for j, off in enumerate(calls):
        body += (f"    a{j} = add i, {off}\n"
                 f"    h{j} = call @helper(a{j})\n"
                 f"    !a{j}\n"
                 f"    acc{j} = add acc, h{j}\n"
                 f"    !acc\n    !h{j}\n    acc = acc{j}\n")
    return HEAD + "{helper}" + f"""@main() -> i32:
L_ENTRY:
    i = 0
    acc = 0
    jmp L_LOOP
L_LOOP:
    done = sge i, {limit}
    br done -> L_CHECK, L_BODY
L_BODY:
    !done
{body}    i2 = add i, 1
    !i
    i = i2
    jmp L_LOOP
L_CHECK:
    !done
    !i
    ok = eq acc, {check}
    !acc
    br ok -> L_OK, L_ERR
""" + TAIL


def hot_cases():
    cases = {"call20m": wp.synth()["call20m"]}
    # multi4: helper 5 inst (t,u,!t,!x,return), 4 sites, 5M iters
    # per iter sum_j 3(i+j)+1 = 12i+22
    n = 5_000_000
    chk = 12 * (n - 1) * n // 2 + 22 * n
    cases["multi4"] = loop_main([0, 1, 2, 3], n, chk).replace(
        "{helper}", "@helper(x: i64) -> i64:\nL_ENTRY:\n"
        "    t = mul x, 3\n    u = add t, 1\n    !t\n    !x\n"
        "    return u\n")
    # leaf12: nops=6 -> 6+5+1+1=13 insts; value 3x+15, 20M iters
    h, c = leaf(6)
    n = 20_000_000
    chk = 3 * (n - 1) * n // 2 + c * n
    cases["leaf13"] = loop_main([0], n, chk).replace("{helper}", h)
    # leaf16x4: nops=8 -> 8+7+1+1=17 insts; value 3x+28, 4 sites 5M
    h, c = leaf(8)
    n = 5_000_000
    chk = sum(3 * ((n - 1) * n // 2 + j * n) + c * n for j in range(4))
    cases["leaf17x4"] = loop_main([0, 1, 2, 3], n, chk).replace(
        "{helper}", h)
    return cases


def build(src, out, rung):
    env = dict(ENV, SA_WASM_INLINE_MAX_INST=str(rung[0]),
               SA_WASM_INLINE_MAX_SITES=str(rung[1]),
               SA_WASM_INLINE_MAX_EXPANDED=str(rung[2]),
               SA_WASM_INLINE_MAX_INST2=str(rung[3] if len(rung) > 3 else 0),
               SA_WASM_INLINE_MAX_SITES2=str(rung[4] if len(rung) > 4 else 0))
    p = subprocess.run([SA, "build-wasm", src, "-o", out], env=env,
                       stdout=subprocess.PIPE, stderr=subprocess.PIPE)
    return p.returncode == 0


def size_set(paths, rung, tmp):
    sizes = []
    for i, p in enumerate(paths):
        out = os.path.join(tmp, f"s{i}.wasm")
        if build(p, out, rung):
            sizes.append(os.path.getsize(out))
    return sizes


def main():
    reps = int(sys.argv[1]) if len(sys.argv) > 1 else 9
    tmp = tempfile.mkdtemp(prefix="wasm_inline_pricing_")
    examples = sorted(
        os.path.join(ROOT, "examples", f)
        for f in os.listdir(os.path.join(ROOT, "examples"))
        if f.endswith(".sa"))
    demos = []
    for suite in ("rosetta", "js"):
        base = os.path.join(CORPUS, "demos", suite)
        for name in sorted(os.listdir(base)):
            p = os.path.join(base, name, "main.sa")
            if os.path.exists(p):
                demos.append(p)
    sample = demos[::8]
    cases = hot_cases()
    case_src = {}
    for name, text in cases.items():
        p = os.path.join(tmp, name + ".sa")
        open(p, "w").write(text)
        case_src[name] = p
    hello_src = os.path.join(ROOT, "examples/hello.sa")

    print(f"examples {len(examples)} sample {len(sample)} "
          f"reps {reps} tmp {tmp}")
    built = {}
    hot_only = "--hot" in sys.argv
    if "--combos" in sys.argv:
        RUNGS[:] = [r for r in RUNGS if len(r) > 3]
    for rung in RUNGS:
        ex = [] if hot_only else size_set(examples, rung, tmp)
        sm = [] if hot_only else size_set(sample, rung, tmp)
        hot = {}
        for name in list(cases) + ["hello"]:
            src = hello_src if name == "hello" else case_src[name]
            out = os.path.join(tmp, f"{name}_{rung[0]}_{rung[1]}_{rung[2]}"
                                     f"_{rung[3] if len(rung)>3 else 0}"
                                     f"_{rung[4] if len(rung)>4 else 0}.wasm")
            ok = build(src, out, rung)
            hot[name] = out if ok else None
        built[rung] = hot
        hs = " ".join(
            f"{n}={os.path.getsize(hot[n]) if hot[n] else 'FAIL'}"
            for n in cases)
        if not hot_only:
            print(f"rung inst<={rung[0]} sites<={rung[1]} "
                  f"exp<={rung[2]}: examples {sum(ex)}B/{len(ex)} "
                  f"med {int(statistics.median(ex))} | sample "
                  f"{sum(sm)}B/{len(sm)} med "
                  f"{int(statistics.median(sm))} | {hs}", flush=True)

    # process timing, interleaved across rungs per case
    for name in cases:
        times = {r: [] for r in RUNGS}
        hello_t = {r: [] for r in RUNGS}
        for _ in range(reps):
            for rung in RUNGS:
                for nm, store in ((name, times), ("hello", hello_t)):
                    path = built[rung][nm]
                    if not path:
                        continue
                    t0 = time.perf_counter()
                    p = subprocess.run(["node", HOST, path], env=ENV,
                                       stdout=subprocess.PIPE,
                                       stderr=subprocess.PIPE)
                    dt = (time.perf_counter() - t0) * 1000
                    if p.returncode != 0 or (nm != "hello"
                                             and b"ok" not in p.stdout):
                        print(f"  {name} rung {rung} RUN FAIL "
                              f"rc={p.returncode} {p.stdout[:40]}")
                        store[rung] = None
                    elif store[rung] is not None:
                        store[rung].append(dt)
        print(f"case {name} process net-of-hello median{reps} ms:")
        for rung in RUNGS:
            if times[rung] and hello_t[rung]:
                net = (statistics.median(times[rung])
                       - statistics.median(hello_t[rung]))
                print(f"  inst<={rung[0]} sites<={rung[1]} "
                      f"exp<={rung[2]}: net {net:.1f}")


if __name__ == "__main__":
    main()
