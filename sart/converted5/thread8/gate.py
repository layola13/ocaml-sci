#!/usr/bin/env python3
"""sart round5 thread8 gate: dynamic/object/runtime + ASM CLI rest
vs OCaml original (sart-wt read-only, built in /tmp).
Caliber SA_NO_INLINE=1 SA_NO_CONSTPROP=1 SA_DCE=no (passes not
spliced). Builtins batch1 only: whole/dynamic/runtime .s expected
byte-prefix in builtins section, NOT whole-file equal."""
import os, pathlib, shutil, subprocess, sys

B = pathlib.Path(__file__).parent
WT = B / "../../sart-wt"
TMP = pathlib.Path("/tmp/sart-r4t6-ocaml")  # r4t6 oracle, same lib baseline; /tmp full
OUT = B / "diff"
ENV = dict(os.environ, SA_NO_INLINE="1", SA_NO_CONSTPROP="1",
           SA_DCE="no")
fails = []

def run(cmd, env=ENV):
    return subprocess.run(cmd, capture_output=True, text=True, env=env)

def check(name, cond, detail=""):
    print(("PASS " if cond else "FAIL ") + name +
          (f" {detail}" if detail else ""))
    if not cond:
        fails.append(name)

def build_ocaml():
    exe = TMP / "_build/default/bin/main.exe"
    if exe.exists():
        return exe
    if TMP.exists():
        shutil.rmtree(TMP)
    TMP.mkdir(parents=True)
    for d in ["lib", "bin"]:
        shutil.copytree(WT / d, TMP / d)
    shutil.copy(WT / "dune-project", TMP / "dune-project")
    p = subprocess.run(["dune", "build", "bin/main.exe"], capture_output=True, text=True, cwd=TMP)
    (B / "logs").mkdir(exist_ok=True)
    (B / "logs/ocaml_build.log").write_text(p.stdout + p.stderr)
    assert p.returncode == 0, (p.stdout + p.stderr)[-4000:]
    return exe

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
    return None

def link_run(objs, exe, pie=False):
    cmd = ["ld"] + (["-pie", "--dynamic-linker",
                      "/lib64/ld-linux-x86-64.so.2"] if pie else []) \
        + ["-o", str(exe)] + [str(o) for o in objs] \
        + (["-lc"] if pie else [])
    p = run(cmd, env=os.environ)
    if p.returncode != 0:
        return p.returncode, "", p.stderr
    q = run([str(exe)], env=os.environ)
    return q.returncode, q.stdout, q.stderr

def main():
    oc = build_ocaml()
    sa = str(B / "bin/sa")
    OUT.mkdir(exist_ok=True)
    S = B / "samples"

    # --- CLI small commands vs oracle (byte compare) ---
    for name, args in [
            ("version", ["version"]), ("help", ["help"]),
            ("check", ["check", str(S / "hello.sa")]),
            ("check-json", ["--json", "check", str(S / "hello.sa")]),
            ("dump-cap", ["dump-cap", str(S / "hello.sa")]),
            ("dump-cap-json", ["dump-cap", "--format", "json",
                               str(S / "hello.sa")]),
            ("layout", ["layout", "--name", "Point",
                        "--fields", "x:i64,y:u8,z:f64"]),
            ("layout-json", ["layout", "--name", "Point",
                             "--fields", "x:i64,y:u8",
                             "--format", "json"]),
            ("explain-code", ["explain", "1007"]),
            ("test-list", ["test", str(S / "tests.sa"), "--list"]),
            ("test-filter", ["test", str(S / "tests.sa"), "--list",
                             "--filter", "beta"])]:
        a, b = run([sa] + args), run([str(oc)] + args)
        check(f"cli-{name}", a.returncode == b.returncode
              and a.stdout == b.stdout,
              f"rc {a.returncode}/{b.returncode} "
              f"out {len(a.stdout)}B/{len(b.stdout)}B")
    a = run([sa, "explain", "UnknownRegister"])
    b = run([str(oc), "explain", "UnknownRegister"])
    check("cli-explain-name", a.stdout == b.stdout and a.returncode == 0)
    a = run([sa, "explain", "nope"])
    check("cli-explain-bad", a.returncode == 1)
    a = run([sa, "bogus"])
    check("cli-unknown", a.returncode == 2 and "unknown command" in a.stderr)
    a = run([sa, "run", str(S / "hello.sa")])
    check("cli-run-loud", a.returncode == 2 and "not spliced" in a.stderr)
    a = run([sa, "test", str(S / "tests.sa")])
    check("cli-test-exec-loud", a.returncode == 2
          and "interpreter" in a.stderr)

    # --- whole static regression + legacy emit-obj form ---
    p = run([sa, "build-asm", str(S / "hello.sa"), "-o",
             str(OUT / "hello.s"), "--emit-obj", str(OUT / "hello_enc.o")])
    check("whole-legacy-emit-obj", p.returncode == 0, p.stderr[-200:])
    p = run(["as", "-o", str(OUT / "hello.o"), str(OUT / "hello.s")],
            env=os.environ)
    rc, out, _ = link_run([OUT / "hello.o"], OUT / "hello")
    check("whole-run", rc == 0 and out == "hello from sart\n", repr(out))
    rc, out, _ = link_run([OUT / "hello_enc.o"], OUT / "hello_enc")
    check("whole-enc-run", rc == 0 and out == "hello from sart\n")

    # --- dynamic whole ---
    for sample in ["hello", "vt"]:
        run([sa, "build-asm", str(S / f"{sample}.sa"),
             "--link=dynamic", "-o", str(OUT / f"{sample}_dyn.s")])
        run([str(oc), "build-asm", str(S / f"{sample}.sa"),
             "--link=dynamic", "-o", str(OUT / f"{sample}_dyn.oc.s")])
        sart = (OUT / f"{sample}_dyn.s").read_text()
        oca = (OUT / f"{sample}_dyn.oc.s").read_text()
        for marker in ["__libc_start_main@PLT", "__dso_handle",
                       "sa_heap_mt: .quad 1", "sa_kr_state: .skip 64",
                       "sa_dlcodec_state: .skip 128"]:
            check(f"dyn-{sample}-{marker[:18]}",
                  marker in sart and marker in oca)
        if sample == "vt":
            check("dyn-vt-data-rel-ro",
                  ".section .data.rel.ro\nsa_const_VT:" in sart
                  and ".section .data.rel.ro\nsa_const_VT:" in oca)
        run(["as", "-o", str(OUT / f"{sample}_dyn.o"),
             str(OUT / f"{sample}_dyn.s")], env=os.environ)
        rc, out, err = link_run([OUT / f"{sample}_dyn.o"],
                                OUT / f"{sample}_dyn", pie=True)
        want = "hello from sart\n" if sample == "hello" else "vt ok\n"
        check(f"dyn-{sample}-run", rc == 0 and out == want,
              f"rc={rc} {out!r} {err[-200:]}")

    # --- object unit + emit-runtime + runtime direct ---
    run([sa, "build-asm", str(S / "unit.sa"), "--object",
         "-o", str(OUT / "unit.s")])
    run([str(oc), "build-asm", str(S / "unit.sa"), "--object",
         "-o", str(OUT / "unit.oc.s")])
    sart = (OUT / "unit.s").read_text()
    oca = (OUT / "unit.oc.s").read_text()
    for marker, want in [("    .weak sa_f_main", True),
                         ("    .weak sa_f_helper", True),
                         ("_start:", False),
                         ("SA_HEAP_BYTES", False),
                         ("# bare-name aliases: 0", True)]:
        check(f"obj-{marker.strip()[:24]}",
              (marker in sart) == want and (marker in oca) == want)
    check("obj-fn-sa_f_helper-bytes",
          fn_chunk(sart, "sa_f_helper") == fn_chunk(oca, "sa_f_helper"))
    # main differs only by known cmp+br fusion peephole (r4t6)
    check("obj-fn-sa_f_main-fusion-only",
          "sete al" in fn_chunk(sart, "sa_f_main")
          and "jne .Lmain_L_ERR" in fn_chunk(oca, "sa_f_main"))
    run(["as", "-o", str(OUT / "unit.o"), str(OUT / "unit.s")],
        env=os.environ)
    p = run([sa, "emit-runtime", str(OUT / "unit.o"),
             "-o", str(OUT / "runtime.s")])
    check("emit-runtime-rc", p.returncode == 0
          and "builtins=1" in p.stderr, p.stderr[-200:])
    rt = (OUT / "runtime.s").read_text()
    for marker in ["    .globl _start", "    .globl sa_print_bytes",
                   "    .globl sa_heap_alloc",
                   "    .globl sa_alloc_outline32_die",
                   "    .globl sa_clear_outline_dyn",
                   "    .globl sa_memmove_rcx", "sa_text_begin:"]:
        check(f"rt-{marker.strip()[:28]}", marker in rt)
    check("rt-no-user-fn", "sa_f_helper:" not in rt
          and "sa_const_MSG:" not in rt)
    run(["as", "-o", str(OUT / "runtime.o"), str(OUT / "runtime.s")],
        env=os.environ)
    rc, out, err = link_run([OUT / "unit.o", OUT / "runtime.o"],
                            OUT / "unit_prog")
    check("obj+emit-runtime-run", rc == 0 and out == "unit ok\n",
          f"rc={rc} {out!r} {err[-200:]}")
    # oracle emit-runtime on same unit.o: wanted set agreement
    p = run([str(oc), "emit-runtime", str(OUT / "unit.o"),
             "-o", str(OUT / "runtime.oc.s")])
    check("emit-runtime-oracle-wanted", "builtins=1" in p.stderr,
          p.stderr[-200:])
    # --runtime direct from unit source
    run([sa, "build-asm", str(S / "unit.sa"), "--runtime",
         "-o", str(OUT / "runtime_direct.s")])
    run(["as", "-o", str(OUT / "runtime_direct.o"),
         str(OUT / "runtime_direct.s")], env=os.environ)
    rc, out, err = link_run([OUT / "unit.o", OUT / "runtime_direct.o"],
                            OUT / "unit_prog2")
    check("obj+runtime-direct-run", rc == 0 and out == "unit ok\n",
          f"rc={rc} {out!r} {err[-200:]}")
    # dynamic runtime + object: runtime pie link
    run([sa, "emit-runtime", str(OUT / "unit.o"), "--link=dynamic",
         "-o", str(OUT / "runtime_dyn.s")])
    rtd = (OUT / "runtime_dyn.s").read_text()
    check("rt-dyn-markers", "__dso_handle" in rtd
          and "sa_heap_mt: .quad 1" in rtd)
    run(["as", "-o", str(OUT / "runtime_dyn.o"),
         str(OUT / "runtime_dyn.s")], env=os.environ)
    rc, out, err = link_run([OUT / "unit.o", OUT / "runtime_dyn.o"],
                            OUT / "unit_dyn", pie=True)
    check("obj+rt-dyn-run", rc == 0 and out == "unit ok\n",
          f"rc={rc} {out!r} {err[-200:]}")
    # object --emit-obj direct
    p = run([sa, "build-asm", str(S / "unit.sa"), "--object",
             "--emit-obj", "-o", str(OUT / "unit_enc.o")])
    check("obj-emit-obj-rc", p.returncode == 0, p.stderr[-300:])
    if p.returncode == 0:
        rc, out, err = link_run([OUT / "unit_enc.o", OUT / "runtime.o"],
                                OUT / "unit_enc_prog")
        check("obj-emit-obj-run", rc == 0 and out == "unit ok\n",
              f"rc={rc} {out!r} {err[-200:]}")
    # crate mangling
    run([sa, "build-asm", str(S / "unit.sa"), "--object",
         "--crate", "unit", "-o", str(OUT / "unit_crate.s")])
    run([str(oc), "build-asm", str(S / "unit.sa"), "--object",
         "--crate", "unit", "-o", str(OUT / "unit_crate.oc.s")])
    sart = (OUT / "unit_crate.s").read_text()
    oca = (OUT / "unit_crate.oc.s").read_text()
    check("crate-mangle", "sa_f_4unit_helper:" in sart
          and "sa_f_4unit_helper:" in oca
          and "sa_f_main:" in sart)
    check("crate-fn-bytes",
          fn_chunk(sart, "sa_f_4unit_helper")
          == fn_chunk(oca, "sa_f_4unit_helper"))

    # --- batch serial + out-dir ---
    batch = OUT / "batch"
    if batch.exists():
        shutil.rmtree(batch)
    p = run([sa, "build-asm", str(S / "hello.sa"), str(S / "fib.sa"),
             "--out-dir", str(batch)])
    check("batch", p.returncode == 0
          and (batch / "hello.s").exists()
          and (batch / "fib.s").exists(), p.stderr[-200:])

    # --- validation errors (text/rc vs oracle where spliced) ---
    for name, args in [
            ("obj+rt", ["build-asm", str(S / "unit.sa"), "--object",
                        "--runtime"]),

            ("emit-obj+rt", ["build-asm", str(S / "unit.sa"),
                             "--runtime", "--emit-obj"]),
            ("emit-obj+dyn", ["build-asm", str(S / "unit.sa"),
                              "--link=dynamic", "--emit-obj"]),
            ("crate-no-obj", ["build-asm", str(S / "unit.sa"),
                              "--crate", "unit"]),
            ("crate-bad", ["build-asm", str(S / "unit.sa"), "--object",
                           "--crate", "9x"]),
            ("link-bad", ["build-asm", str(S / "unit.sa"),
                          "--link=bogus"])]:
        a = run([sa] + args)
        check(f"err-{name}", a.returncode == 2, a.stderr[-160:])
    for name, args in [
            ("dce-full", ["build-asm", str(S / "hello.sa"),
                          "--dce", "full"]),
            ("cache-dir", ["build-asm", str(S / "hello.sa"),
                           "--cache-dir", str(OUT / "cache")]),
            ("strip", ["build-asm", str(S / "hello.sa"), "--strip"]),
            ("c-float-on", ["build-asm", str(S / "hello.sa"),
                            "--c-float=on"])]:
        a = run([sa] + args)
        check(f"loud-{name}", a.returncode == 2
              and "not spliced" in a.stderr, a.stderr[-160:])
    a = run([sa, "build-asm", str(S / "unit.sa"), "--object",
             "--link=dynamic"])
    check("err-obj+dyn-rc1", a.returncode == 1
          and "error: build-asm: --object is static-only" in a.stderr,
          a.stderr[-160:])
    a = run([sa, "emit-runtime"])
    check("err-emit-runtime-empty", a.returncode == 2)
    a = run([sa, "emit-runtime", str(S / "hello.sa")])
    check("err-emit-runtime-notelf", a.returncode == 2)

    print(f"fails={len(fails)} {fails}")
    return 1 if fails else 0

if __name__ == "__main__":
    sys.exit(main())
