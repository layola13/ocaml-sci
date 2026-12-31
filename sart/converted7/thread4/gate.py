#!/usr/bin/env python3
"""sart round7 thread4 gate: interp extern families
json/toml/yaml/regex vs OCaml oracle (sart-wt read-only; oracle
exe reused from /tmp/sart-r4t6-ocaml), plus round6 interp
run/test + whole-chain regression. Samples self-written
(tools/gen_samples.py). Byte-compare stdout+stderr+rc."""
import os, pathlib, subprocess, sys

B = pathlib.Path(__file__).parent
OC = "/tmp/sart-r4t6-ocaml/_build/default/bin/main.exe"
SA = str(B / "bin/sa")
S = B / "samples"
ENV = dict(os.environ, SART_T8="envval")
fails = []
count = 0

def run(cmd, env=ENV):
    return subprocess.run(cmd, capture_output=True, env=env)

def check(name, cond, detail=""):
    global count
    count += 1
    print(("PASS " if cond else "FAIL ") + name +
          (f" {detail}" if detail else ""))
    if not cond:
        fails.append(name)

def diff(name, args, env=ENV):
    a = run([SA] + args, env)
    b = run([OC] + args, env)
    ok = (a.returncode == b.returncode and a.stdout == b.stdout
          and a.stderr == b.stderr)
    check(name, ok,
          f"rc {a.returncode}/{b.returncode} "
          f"out {a.stdout!r} err {a.stderr!r} "
          f"oracle out {b.stdout!r} err {b.stderr!r}" if not ok else
          f"rc={a.returncode} out={a.stdout!r}")

def main():
    assert pathlib.Path(OC).exists(), "oracle exe missing"
    for f in ["hello", "fib", "args8", "unit", "vt", "mem", "ops",
              "fallible", "vtable2", "envbuf", "misc"]:
        diff(f"run {f}", ["run", str(S / f"{f}.sa")])
    for f in ["json", "toml", "yaml", "regex"]:
        diff(f"run {f}", ["run", str(S / f"{f}.sa")])
    diff("run argv hello", ["run", str(S / "argv.sa"), "hello"])
    diff("run argv two args",
         ["run", str(S / "argv.sa"), "x", "y"])
    for f in ["panic", "divzero", "unknown_extern", "exit",
              "nomain", "deep"]:
        diff(f"run {f}", ["run", str(S / f"{f}.sa")])
    diff("run gas", ["run", "--gas", "1000",
                     str(S / "loop_gas.sa")])
    diff("run gas json", ["--json", "run", "--gas", "1000",
                          str(S / "loop_gas.sa")])
    diff("run gas enough", ["run", "--gas", "100000",
                            str(S / "fib.sa")])
    diff("run missing file arg", ["run"])
    diff("test tests", ["test", str(S / "tests.sa")])
    diff("test tests2", ["test", str(S / "tests2.sa")])
    diff("test list", ["test", "--list", str(S / "tests2.sa")])
    diff("test filter alpha",
         ["test", "--filter", "alpha", str(S / "tests2.sa")])
    diff("test filter none",
         ["test", "--filter", "zzz", str(S / "tests2.sa")])
    diff("test missing file arg", ["test"])
    diff("version", ["version"])
    diff("check hello", ["check", str(S / "hello.sa")])
    out_s = B / "diff_hello.s"
    p = run([SA, "build-asm", str(S / "hello.sa"), "-o", str(out_s)])
    check("build-asm hello rc", p.returncode == 0,
          p.stderr.decode(errors="replace")[:200])
    exe = B / "diff_hello"
    obj = B / "diff_hello.o"
    q = run(["as", "-o", str(obj), str(out_s)])
    r = run(["ld", "-o", str(exe), str(obj)]) if q.returncode == 0 \
        else q
    s = run([str(exe)]) if r.returncode == 0 else r
    check("build-asm hello runs",
          s.returncode == 0 and s.stdout == b"hello from sart\n",
          f"rc={s.returncode} out={s.stdout!r}")
    print(f"{count - len(fails)}/{count} PASS"
          + (f" fails={fails}" if fails else ""))
    return 1 if fails else 0

if __name__ == "__main__":
    sys.exit(main())
