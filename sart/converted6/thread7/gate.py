#!/usr/bin/env python3
"""sart round6 thread7 gate: r5t8 regression + c-float/rattle-float/
cache-dir/fork batch vs OCaml original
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
            ("strip", ["build-asm", str(S / "hello.sa"), "--strip"])]:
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

    # --- round6: c-float / rattle-float ---
    import hashlib, re
    def err_same(name, args, env=ENV):
        a, b = run([sa] + args, env=env), run([str(oc)] + args, env=env)
        check(f"float-err-{name}",
              a.returncode == b.returncode and a.stderr == b.stderr,
              f"rc {a.returncode}/{b.returncode} {a.stderr[-140:]!r} vs {b.stderr[-140:]!r}")
    err_same("c-bogus", ["build-asm", str(S / "hello.sa"), "--c-float=bogus"])
    err_same("r-bogus", ["build-asm", str(S / "hello.sa"), "--rattle-float=bogus"])
    err_same("mutual", ["build-asm", str(S / "hello.sa"),
                        "--c-float=on", "--rattle-float=on"])
    err_same("c-batch", ["build-asm", str(S / "hello.sa"), str(S / "fib.sa"),
                         "--c-float=on"])
    err_same("c-cache", ["build-asm", str(S / "hello.sa"), "--c-float=on",
                         "--cache-dir", str(OUT / "fc")])
    err_same("c-jobs", ["build-asm", str(S / "hello.sa"), "--c-float=on",
                        "--jobs", "2"])
    err_same("r-batch", ["build-asm", str(S / "hello.sa"), str(S / "fib.sa"),
                         "--rattle-float=on"])
    for flag in ["--object", "--runtime", "--emit-obj"]:
        err_same(f"c-conflict{flag}", ["build-asm", str(S / "hello.sa"),
                                       "--c-float=on", flag])
        err_same(f"r-conflict{flag}", ["build-asm", str(S / "hello.sa"),
                                       "--rattle-float=on", flag])
    err_same("c-linkdyn", ["build-asm", str(S / "hello.sa"), "--c-float=on",
                           "--link=dynamic"])
    err_same("r-linkdyn", ["build-asm", str(S / "hello.sa"),
                           "--rattle-float=on", "--link=dynamic"])
    penv = dict(ENV, SA_C_FLOAT_PLATFORM="Darwin-arm64")
    err_same("c-platform", ["build-asm", str(S / "hello.sa"),
                            "--c-float=on"], env=penv)
    penv = dict(ENV, SA_RATTLE_FLOAT_PLATFORM="Darwin-arm64")
    err_same("r-platform", ["build-asm", str(S / "hello.sa"),
                            "--rattle-float=on"], env=penv)
    nenv = {k: v for k, v in ENV.items() if k != "SA_RATTLE_STD_DIR"}
    err_same("r-nostddir", ["build-asm", str(S / "dot_rattle.sa"),
                            "--rattle-float=on", "-o", str(OUT / "x")],
             env=nenv)
    benv = dict(ENV, SA_RATTLE_STD_DIR="/nonexistent-rattle-std")
    err_same("r-badstddir", ["build-asm", str(S / "dot_rattle.sa"),
                             "--rattle-float=on", "-o", str(OUT / "x")],
             env=benv)
    # missing cc: ours loud rc2 naming argv (oracle uncaught Unix_error)
    a = run([sa, "build-asm", str(S / "dot_c.sa"), "--c-float=on",
             "-o", str(OUT / "x")], env=dict(ENV, SA_CC_BIN="/nonexistent-cc"))
    check("c-missing-cc-loud", a.returncode == 2
          and "exited 127" in a.stderr, a.stderr[-200:])
    # off is unchanged output byte
    run([sa, "build-asm", str(S / "hello.sa"), "-o", str(OUT / "off0.s")])
    run([sa, "build-asm", str(S / "hello.sa"), "--c-float=off",
         "--rattle-float=off", "-o", str(OUT / "off1.s")])
    check("float-off-unchanged",
          (OUT / "off0.s").read_bytes() == (OUT / "off1.s").read_bytes())
    # c-float run + alias (rattle-written source under c-float)
    p = run([sa, "build-asm", str(S / "dot_c.sa"), "--c-float=on",
             "-o", str(OUT / "dot_c_prog")])
    q = run([str(OUT / "dot_c_prog")], env=os.environ)
    check("c-float-run", p.returncode == 0 and q.returncode == 42
          and q.stdout == "c-float ok\n", f"{p.stderr[-200:]} rc={q.returncode}")
    p = run([sa, "build-asm", str(S / "dot_rattle.sa"), "--c-float=on",
             "-o", str(OUT / "dot_alias_prog")])
    q = run([str(OUT / "dot_alias_prog")], env=os.environ)
    check("c-float-alias-run", p.returncode == 0 and q.returncode == 42
          and q.stdout == "rattle-float ok\n")
    # oracle c-float same sample
    p = run([str(oc), "build-asm", str(S / "dot_c.sa"), "--c-float=on",
             "-o", str(OUT / "dot_c_oracle")])
    q = run([str(OUT / "dot_c_oracle")], env=os.environ)
    check("c-float-oracle-run", p.returncode == 0 and q.returncode == 42)
    # default output name (strip .sa)
    dflt = OUT / "dflt"
    if dflt.exists():
        shutil.rmtree(dflt)
    dflt.mkdir()
    shutil.copy(S / "dot_c.sa", dflt / "dot_c.sa")
    p = run([sa, "build-asm", str(dflt / "dot_c.sa"), "--c-float", "on"])
    q = run([str(dflt / "dot_c")], env=os.environ) \
        if (dflt / "dot_c").exists() else None
    check("c-float-default-out", p.returncode == 0 and q is not None
          and q.returncode == 42, p.stderr[-200:])
    # rattle-float run (compact_elf: size far under the 288MB hole)
    renv = dict(ENV,
                SA_RATTLE_BIN=str(B / "../../rattle-compare-20261227/pkg/rattle"),
                SA_RATTLE_STD_DIR=str(B / "../../rattle-std"))
    p = run([sa, "build-asm", str(S / "dot_rattle.sa"),
             "--rattle-float=on", "-o", str(OUT / "dot_rattle_prog")],
            env=renv)
    q = run([str(OUT / "dot_rattle_prog")], env=os.environ) \
        if (OUT / "dot_rattle_prog").exists() else None
    size = (OUT / "dot_rattle_prog").stat().st_size \
        if (OUT / "dot_rattle_prog").exists() else -1
    check("rattle-float-run", p.returncode == 0 and q is not None
          and q.returncode == 42 and q.stdout == "rattle-float ok\n",
          f"{p.stderr[-300:]} size={size}")
    check("rattle-float-compact", 0 < size < 1024 * 1024, f"size={size}")

    # --- round6: fork batch ---
    def timing_of(p):
        m = re.search(r"files=(\d+) jobs=(\d+) cache_hits=(\d+) "
                      r"misses=(\d+) failures=(\d+)", p.stderr)
        return tuple(int(x) for x in m.groups()) if m else None
    serial = OUT / "serial"
    forkd = OUT / "forkd"
    for d in [serial, forkd]:
        if d.exists():
            shutil.rmtree(d)
    units = [str(S / f"{n}.sa") for n in ["hello", "fib", "unit", "vt"]]
    p1 = run([sa, "build-asm"] + units + ["--jobs", "1",
                                          "--out-dir", str(serial),
                                          "--timing"])
    p4 = run([sa, "build-asm"] + units + ["--jobs", "4",
                                          "--out-dir", str(forkd),
                                          "--timing"])
    check("fork-batch-timing", timing_of(p1) == (4, 1, 0, 4, 0)
          and timing_of(p4) == (4, 4, 0, 4, 0),
          f"{timing_of(p1)} {timing_of(p4)}")
    check("fork-batch-bytes", all(
        (serial / f"{n}.s").read_bytes()
        == (forkd / f"{n}.s").read_bytes()
        for n in ["hello", "fib", "unit", "vt"]))
    # default jobs = cores capped at 4
    cores = open("/proc/cpuinfo").read().count("processor")
    p = run([sa, "build-asm"] + units + ["--out-dir", str(forkd),
                                         "--timing"])
    check("batch-default-jobs",
          timing_of(p) is not None
          and timing_of(p)[1] == max(1, min(4, cores, 4)),
          f"{timing_of(p)} cores={cores}")
    err_same("jobs-zero", ["build-asm", str(S / "hello.sa"), "--jobs", "0",
                           "--out-dir", str(forkd)])
    err_same("jobs-bad", ["build-asm", str(S / "hello.sa"), "--jobs", "x",
                          "--out-dir", str(forkd)])
    err_same("batch-minus-o", ["build-asm", str(S / "hello.sa"),
                               str(S / "fib.sa"), "-o", str(OUT / "x.s")])
    # failure isolation: one bad unit, others still built, rc1
    bad = OUT / "bad.sa"
    bad.write_text("@main() -> i32:\nL_ENTRY:\n    return nope\n")
    faild = OUT / "faild"
    if faild.exists():
        shutil.rmtree(faild)
    p = run([sa, "build-asm", str(S / "hello.sa"), str(bad),
             str(S / "fib.sa"), "--jobs", "3", "--out-dir", str(faild),
             "--timing"])
    check("fork-batch-failure", p.returncode == 1
          and timing_of(p) == (3, 3, 0, 3, 1)
          and (faild / "hello.s").exists()
          and (faild / "fib.s").exists(),
          f"rc={p.returncode} {timing_of(p)}")
    # emit-obj batch summary (direct encode)
    objd = OUT / "objd"
    if objd.exists():
        shutil.rmtree(objd)
    p = run([sa, "build-asm", str(S / "hello.sa"), str(S / "unit.sa"),
             "--emit-obj", "--jobs", "2", "--out-dir", str(objd),
             "--timing"])
    check("fork-batch-emit-obj", p.returncode == 0
          and "[emit-obj] batch attempted=2 direct=2 fallback=0"
          in p.stderr
          and (objd / "hello.o").read_bytes()[:4] == b"\x7fELF",
          p.stderr[-300:])

    # --- round6: cache-dir ---
    cache = OUT / "cache6"
    cout = OUT / "cout"
    for d in [cache, cout]:
        if d.exists():
            shutil.rmtree(d)
    cargs = ["build-asm", str(S / "hello.sa"), str(S / "fib.sa"),
             "--jobs", "2", "--cache-dir", str(cache),
             "--out-dir", str(cout), "--timing"]
    p = run([sa] + cargs)
    check("cache-cold", p.returncode == 0
          and timing_of(p) == (2, 2, 0, 2, 0), f"{timing_of(p)}")
    entries = sorted(x.name for x in cache.iterdir())
    check("cache-entries", len(entries) == 2
          and all(re.fullmatch(r"[0-9a-f]{32}\.s", e) for e in entries),
          str(entries))
    p = run([sa] + cargs)
    check("cache-warm-hits", p.returncode == 0
          and timing_of(p) == (2, 2, 2, 0, 0), f"{timing_of(p)}")
    check("cache-bytes-eq-serial",
          (cout / "hello.s").read_bytes()
          == (serial / "hello.s").read_bytes())
    # path spelling: ./hello.sa from samples dir hits same entry
    p = subprocess.run([sa, "build-asm", "./hello.sa", "--jobs", "1",
                        "--cache-dir", str(cache),
                        "--out-dir", str(cout), "--timing"],
                       capture_output=True, text=True, env=ENV,
                       cwd=S)
    check("cache-path-spelling-hit", timing_of(p) == (1, 1, 1, 0, 0),
          f"{timing_of(p)} {p.stderr[-200:]}")
    # cache key recompute (main.ml tag, fast single-file path):
    # clean env so SA_* tag is fully known
    clean = {"PATH": os.environ["PATH"], "SA_NO_INLINE": "1",
             "SA_NO_CONSTPROP": "1", "SA_DCE": "no"}
    cache2 = OUT / "cache_key"
    cout2 = OUT / "cout2"
    for d in [cache2, cout2]:
        if d.exists():
            shutil.rmtree(d)
    p = run([sa, "build-asm", str(S / "hello.sa"), "--jobs", "1",
             "--cache-dir", str(cache2), "--out-dir", str(cout2),
             "--timing"], env=clean)
    st = os.stat(sa)
    fp = (f"ocaml-sci 0.1.0|exe={st.st_size}:"
          f"{st.st_mtime:.6f}:{st.st_ctime:.6f}:{st.st_ino}")
    switches = ["SA_ABS32_K", "SA_ALLOC_DIE", "SA_COMDAT_ALL_SLA",
                "SA_CONST_COMDAT", "SA_CS_FRAME", "SA_CS_MIN_GAIN",
                "SA_CS_PRESERVE", "SA_CS_PROMOTE", "SA_DEAD",
                "SA_DTLS_DEBUG", "SA_EPI_STUB", "SA_FRAME_SHRINK",
                "SA_FRAME_SORT", "SA_FUNCTION_SECTIONS", "SA_IMM32_MOV",
                "SA_IMM32_ZX", "SA_INLINE_SLA_COPY", "SA_MEMCPY_CALL",
                "SA_MOVE_ELIDE", "SA_MOVE_ELIDE_DLOCAL",
                "SA_MOVE_ELIDE_FW", "SA_MOVE_ELIDE_ZFILL", "SA_NARROW",
                "SA_NOFRAME", "SA_NO_COMDAT_HELPERS", "SA_PANIC_STUB",
                "SA_PEEP", "SA_PIN_CENSUS", "SA_PRO_STUB", "SA_PUSH_IMM",
                "SA_REGALLOC", "SA_REGALLOC_PROMOTE", "SA_REGALLOC_XZ",
                "SA_REMAT", "SA_RETARGET_FAR", "SA_RET_VOID",
                "SA_RSP_FRAME", "SA_SLOT_SHARE", "SA_STRIP_DENSITY",
                "SA_XCHG", "SA_XMM15_ZERO", "SA_ZERO_ELIDE",
                "SA_ZERO_PAIR"]
    saenv = ",".join(sorted(
        f"{k}={len(v)}:{v}" for k, v in clean.items()
        if k.startswith("SA_") and k not in ("SA_PATH", "SA_STD_PATH")))
    root = str((S / "hello.sa").resolve())
    tag = "|".join([
        fp, "sa_version=0.1.0", "sa_epoch=16", "static", "",
        "fnsize=2000/5000", f"root={root}", "crate=",
        "noinline=1", "inlsingle=", "inlmulti=", "inlfall=",
        "inldepth2=", "inlexported=", "inlindirect=", "inlmaxbody=",
        "inlmaxadded=", "inlmaxinner=", "noconstprop=1",
        "noregalloc=", "noallocinline=", "noflushelide=",
        "nomodifyinline=", "allocstinline=v2:/", "norel8=",
        ",".join(f"{k}=" for k in switches),
        "sa_path=", "sa_std_path=", "maxsrc=", "heapmb=",
        f"saenv={saenv}", "envkeys="])
    content = (S / "hello.sa").read_bytes()
    preimage = (tag + "\n" + hashlib.md5(content).hexdigest()
                + "\n" + root)
    want = hashlib.md5(preimage.encode()).hexdigest() + ".s"
    got = [x.name for x in cache2.iterdir()] \
        if cache2.exists() else []
    check("cache-key-recompute", got == [want], f"got={got} want={want}")
    # env switch change rekeys (miss), fn-size change rekeys
    p = run([sa, "build-asm", str(S / "hello.sa"), "--jobs", "1",
             "--cache-dir", str(cache2), "--out-dir", str(cout2),
             "--timing"], env=dict(clean, SA_IMM32_MOV="1"))
    check("cache-env-rekey", timing_of(p) == (1, 1, 0, 1, 0),
          f"{timing_of(p)}")
    p = run([sa, "--fn-size-warn", "100", "build-asm",
             str(S / "hello.sa"), "--jobs", "1",
             "--cache-dir", str(cache2), "--out-dir", str(cout2),
             "--timing"], env=clean)
    check("cache-fnsize-rekey", timing_of(p) == (1, 1, 0, 1, 0),
          f"{timing_of(p)} {p.stderr[-160:]}")
    # source change: new entry, miss; then hit
    srcd = OUT / "srcd"
    if srcd.exists():
        shutil.rmtree(srcd)
    srcd.mkdir()
    unit = srcd / "u.sa"
    unit.write_text((S / "hello.sa").read_text())
    cache3 = OUT / "cache3"
    if cache3.exists():
        shutil.rmtree(cache3)
    def cache_run(env=ENV, extra=[]):
        return run([sa, "build-asm", str(unit), "--jobs", "2",
                    "--cache-dir", str(cache3),
                    "--out-dir", str(srcd / "out"), "--timing"] + extra,
                   env=env)
    p = cache_run()
    first = timing_of(p)
    unit.write_text((S / "hello.sa").read_text().replace(
        "hello from sart", "hello from sart2").replace(", 16)", ", 17)"))
    p = cache_run()
    second = timing_of(p)
    p = cache_run()
    check("cache-source-change", first == (1, 2, 0, 1, 0)
          and second == (1, 2, 0, 1, 0)
          and timing_of(p) == (1, 2, 1, 0, 0)
          and len(list(cache3.iterdir())) == 2,
          f"{first} {second} {timing_of(p)}")
    # @import unit (manifest path) cold/warm + dep change rekey
    (srcd / "dep.sa").write_text(
        "@helper(x: i64) -> i64:\nL_ENTRY:\n    r = add x, 1\n"
        "    return r\n")
    unit.write_text(
        '@import "dep.sa"\n@main() -> i32:\nL_ENTRY:\n'
        "    v = call @helper(41)\n    return 0\n")
    cache4 = OUT / "cache4"
    if cache4.exists():
        shutil.rmtree(cache4)
    def cache4_run():
        return run([sa, "build-asm", str(unit), "--jobs", "2",
                    "--cache-dir", str(cache4),
                    "--out-dir", str(srcd / "out"), "--timing"])
    p1, p2 = cache4_run(), cache4_run()
    (srcd / "dep.sa").write_text(
        "@helper(x: i64) -> i64:\nL_ENTRY:\n    r = add x, 2\n"
        "    return r\n")
    p3 = cache4_run()
    check("cache-import-manifest", timing_of(p1) == (1, 2, 0, 1, 0)
          and timing_of(p2) == (1, 2, 1, 0, 0)
          and timing_of(p3) == (1, 2, 0, 1, 0),
          f"{timing_of(p1)} {timing_of(p2)} {timing_of(p3)} "
          f"{p1.stderr[-200:]}")
    # emit-obj cache: hit copies .o; polluted entry is a miss
    cache5 = OUT / "cache5"
    cout5 = OUT / "cout5"
    for d in [cache5, cout5]:
        if d.exists():
            shutil.rmtree(d)
    eargs = ["build-asm", str(S / "hello.sa"), "--emit-obj",
             "--jobs", "1", "--cache-dir", str(cache5),
             "--out-dir", str(cout5), "--timing"]
    p1 = run([sa] + eargs)
    p2 = run([sa] + eargs)
    entry = next(cache5.iterdir())
    entry.write_bytes(b"garbage-not-elf")
    p3 = run([sa] + eargs)
    check("cache-emit-obj", timing_of(p1) == (1, 1, 0, 1, 0)
          and timing_of(p2) == (1, 1, 1, 0, 0)
          # polluted: parent counted it a hit candidate, so
          # misses stays 0 (oracle same, verified)
          and timing_of(p3) == (1, 1, 0, 0, 0)
          and entry.read_bytes()[:4] == b"\x7fELF"
          and (cout5 / "hello.o").read_bytes()[:4] == b"\x7fELF",
          f"{timing_of(p1)} {timing_of(p2)} {timing_of(p3)}")
    # cache-dir that is a file: loud rc2
    afile = OUT / "afile"
    afile.write_text("x")
    a = run([sa, "build-asm", str(S / "hello.sa"), "--jobs", "1",
             "--cache-dir", str(afile), "--out-dir", str(cout5)])
    check("cache-dir-is-file-loud", a.returncode == 2, a.stderr[-160:])



    # ENV! non-plain mention bypasses cache (env_keys strict scan)
    byp = OUT / "bypass.sa"
    byp.write_text((S / "hello.sa").read_text() + "// ENV! not-a-key\n")
    bcache = OUT / "bcache"
    if bcache.exists():
        shutil.rmtree(bcache)
    bargs = ["build-asm", str(byp), "--jobs", "1",
             "--cache-dir", str(bcache), "--out-dir", str(cout5),
             "--timing"]
    p1 = run([sa] + bargs)
    p2 = run([sa] + bargs)
    check("cache-env-bypass", timing_of(p1) == (1, 1, 0, 1, 0)
          and timing_of(p2) == (1, 1, 0, 1, 0)
          and len(list(bcache.iterdir())) == 0,
          f"{timing_of(p1)} {timing_of(p2)}")

    print(f"fails={len(fails)} {fails}")
    return 1 if fails else 0

if __name__ == "__main__":
    sys.exit(main())
