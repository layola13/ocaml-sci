#!/usr/bin/env python3
"""sart round7 thread3: assemble whole ASM chain (r6t8 parts incl 22_interp extern fs/io/env/proc) and build bin/sa with foreign calls.

Foreign code (fork/execvp/waitpid/pipe/stat/chmod for c-float,
rattle-float and the fork batch pool) needs a rattle --image
link, and only `link`/`verdict` take --image, so this is the
multi-step build: interface/bodies/export/object per crate
(std crates rebuilt from ~/workspace/bear-ocaml/rattle-std
source, commit 3237c1496), imports for app.o, cc image from
imports.o, final link --image --unproved.

Std crate artifacts cache in build/std/ (delete or --clean to
rebuild); app/obj crates rebuild every run.
"""
import pathlib, subprocess, sys, time

B = pathlib.Path(__file__).parent
P = B / "src/parts"
RATTLE = str(pathlib.Path.home()
             / "workspace/bear-ocaml/rattle-compare-20261227/pkg/rattle")
STD_SRC = pathlib.Path.home() / "workspace/bear-ocaml/rattle-std"
LIB = "core,alloc,os,access,heap,global,std"
BUILD = B / "build"
# (name, source, direct deps)
CRATES = [
    ("core", STD_SRC / "core/src/lib.rt", []),
    ("os", STD_SRC / "os/src/lib.rt", ["core"]),
    ("access", STD_SRC / "access/src/lib.rt", ["core", "os"]),
    ("global", STD_SRC / "global/src/lib.rt", ["core"]),
    ("heap", STD_SRC / "heap/src/lib.rt", ["core", "access", "os"]),
    ("alloc", STD_SRC / "alloc/src/lib.rt", ["core", "global"]),
    ("std", STD_SRC / "std/src/lib.rt",
     ["core", "access", "alloc", "global", "heap", "os"]),
    ("obj_parse", B / "src/obj_parse.rt", ["core", "std"]),
    ("obj_encode", B / "src/obj_encode.rt", ["core", "std", "obj_parse"]),
    ("app", B / "src/app.rt", ["core", "std", "obj_parse", "obj_encode"]),
]
STD_NAMES = {"core", "os", "access", "global", "heap", "alloc", "std"}


def read(n):
    return (P / n).read_text()


def assemble():
    # r5t8 assemble() verbatim except 22 inserted before 19 glue;
    # reuse its code by importing the saved copy would rebuild, so
    # the transform lives here (kept in sync by gate regression).
    import re
    parts = []
    for n in ["01_sa_types.rtfrag", "02_util.rtfrag", "03_trap_head.rtfrag",
              "04_trap_table.rtfrag", "05_trap_tail.rtfrag",
              "06_capability.rtfrag", "07_syntax.rtfrag",
              "08_cap_contract.rtfrag", "09_referee_a.rtfrag",
              "10_referee_process.rtfrag", "11_referee_join_setup.rtfrag",
              "12_referee_verify_func.rtfrag",
              "13_referee_precheck_verify.rtfrag"]:
        parts.append(read(n))
    parts.append("\npub mod flattener {\n" + read("14_flattener_body.rtfrag")
                 + "\n}\n")
    ef = read("15_emit_function_body.rtfrag")
    old = ("pub fn emit_function(m: &Module, fsig: &FuncSig,\n"
           "                     texts: HashMap<String, String>, opts: &EmitOpts) -> String {")
    new = ("pub fn emit_function(m: &Module, fsig: &FuncSig,\n"
           "                     texts: HashMap<String, String>, opts: &EmitOpts)"
           " -> (String, HashMap<String, String>) {")
    assert old in ef
    ef = ef.replace(old, new)
    assert ef.count("    buf_text(&ctx)\n}") == 1
    ef = ef.replace("    buf_text(&ctx)\n}",
                    "    let out = buf_text(&ctx);\n    (out, ctx.texts)\n}")
    op_arm = '        Body::Op { .. } => panic!("STUB Op arm: emit_op other thread (5936)"),'
    assert op_arm in ef
    ef = ef.replace(op_arm,
        "        Body::Op { dst, op, a, b, c, target_ty } =>\n"
        "            emit_op(ctx, dst, *op, a, b.as_ref(), c.as_ref(), *target_ty),")
    call_arm = '        Body::Call { .. } => panic!("STUB Call arm: emit_call not translated (5976-6038)"),'
    assert call_arm in ef
    ef = ef.replace(call_arm,
        "        Body::Call { dst, func, args } =>\n"
        "            dispatch_call(ctx, pre, m, opts, dst, func, args, imm32),")
    # extract emit_op fns (same list as r5t8)
    sys.path.insert(0, str(B))
    from build_r5 import extract_fns, add_arg  # noqa: E402
    keep = ["emit_error", "rax_cached", "imm32_mov_on", "compare_cc",
            "is_int_compare", "mask_imm", "mask_imm_of_bits",
            "needs_truncation", "emit_store_mem", "trunc_op", "b_required",
            "pow2_k", "emit_and_mask", "binop_mnemonic", "emit_op"]
    op = extract_fns(read("16_emit_op_src.rtfrag"), keep)
    for f in ["load_op", "load_arg_op", "emit_mov_imm", "emit_load",
              "emit_store"]:
        op = add_arg(op, f, "imm32_mov_on()")
    static_imm = ("static IMM32_MOV_ON: std::sync::LazyLock<bool> =\n"
                  "    std::sync::LazyLock::new(|| {\n"
                  "        match std::env::var(\"SA_IMM32_MOV\") {\n"
                  "            Ok(v) => v == \"1\", Err(_) => false } });\n")
    parts.append("\npub mod emit_function {\n" + ef
                 + "\n// ---- emit_op (round3 thread2, op-only fns) ----\n"
                 + static_imm + op
                 + "\n" + read("16b_emit_call_glue.rtfrag") + "\n}\n")
    pre = read("17_builtins_prelude.rtfrag")
    subs = [
        ("    #[derive(Clone, Copy)]\n    pub struct Sig {\n"
         "        pub name: &'static str,",
         "    #[derive(Clone, Drop)]\n    pub struct Sig {\n"
         "        pub name: String,"),
        ("    #[derive(Clone, Copy)]\n    pub struct Env {\n"
         "        pub sigs: &'static [Sig],\n"
         "        pub called: &'static [&'static str],",
         "    #[derive(Clone, Drop)]\n    pub struct Env {\n"
         "        pub sigs: Vec<Sig>,\n"
         "        pub called: Vec<String>,"),
        ("        pub main_label: &'static str,",
         "        pub main_label: String,"),
        ("pub fn make_env(sigs: &'static [Sig], called: &'static [&'static str],\n"
         "                    dynamic: bool, runtime_mode: bool, xmm15_zero: bool,\n"
         "                    main_label: &'static str) -> Env {",
         "pub fn make_env(sigs: Vec<Sig>, called: Vec<String>,\n"
         "                    dynamic: bool, runtime_mode: bool, xmm15_zero: bool,\n"
         "                    main_label: String) -> Env {"),
        ("            let s = sigs[i];", "            let s = &env.sigs[i];"),
        ("        while i < sigs.len() {", "        while i < env.sigs.len() {"),
    ]
    for a, b in subs:
        assert a in pre, a[:60]
        pre = pre.replace(a, b)
    assert "//@@BATCH1@@" in pre
    pre = pre.replace(
        "    //@@BATCH1@@ (tools/transform.py inserts templates + emit_batch1 here)",
        read("18_builtins_batch1.rtfrag"))
    parts.append(pre)
    parts.append(read("20_tail.rtfrag"))
    parts.append(read("21_modes_consts.rtfrag"))
    interp = read("22_interp.rtfrag")
    marker = "\npub fn run_module"
    assert interp.count(marker) == 1
    interp = interp.replace(marker, "\n" + read("23_interp_extern_r7.rtfrag") + marker)
    parts.append(interp)
    parts.append(read("19_glue_cli.rtfrag"))
    app = "\n".join(parts)
    (B / "src/app.rt").write_text(app)
    return app


def run(cmd, log):
    p = subprocess.run(cmd, cwd=BUILD, capture_output=True, text=True)
    log.append("$ " + " ".join(cmd) + f"\nrc={p.returncode}\n"
               + p.stdout + p.stderr)
    return p


def build_crate(name, src, deps, done, log):
    dep_args = []
    for d in deps:
        dep_args += ["--interface", f"{d}.rti",
                     "--codegen-interface", f"{d}.rtc"]
    steps = [
        ["interface", str(src), "--crate-name", name,
         "--output", f"{name}.rti", "--codegen-output", f"{name}.rtc"],
        ["bodies", str(src), "--crate-name", name,
         "--output", f"{name}.bodies"],
        ["export", f"{name}.bodies", "--crate-name", name,
         "--output", f"{name}.export"],
        ["object", f"{name}.bodies"]
        + [f"{d}.export" for d in done]
        + ["--crate-name", name, "--output", f"{name}.o"],
    ]
    for st in steps:
        cmd = [RATTLE] + st + ["--library-crates", LIB] + dep_args
        p = run(cmd, log)
        if p.returncode:
            print((p.stdout + p.stderr)[-8000:])
            return p.returncode
    return 0


def build(clean=False):
    app = assemble()
    print(f"app.rt lines={app.count(chr(10))} bytes={len(app)}")
    BUILD.mkdir(exist_ok=True)
    (B / "bin").mkdir(exist_ok=True)
    (B / "logs").mkdir(exist_ok=True)
    if clean:
        for f in BUILD.iterdir():
            f.unlink()
    log = []
    t = time.perf_counter()
    done = []
    for name, src, deps in CRATES:
        if (name in STD_NAMES and not clean
                and (BUILD / f"{name}.o").exists()
                and (BUILD / f"{name}.rti").exists()):
            print(f"crate {name}: cached")
            done.append(name)
            continue
        tc = time.perf_counter()
        rc = build_crate(name, src, deps, done, log)
        print(f"crate {name}: rc={rc} {time.perf_counter()-tc:.1f}s")
        if rc:
            (B / "logs/build.log").write_text("\n".join(log))
            return rc
        done.append(name)
    p = run([RATTLE, "imports", "app.o", "--crate-name", "app",
             "--output", "imports.o", "--library-crates", LIB], log)
    if p.returncode:
        print((p.stdout + p.stderr)[-4000:])
        (B / "logs/build.log").write_text("\n".join(log))
        return p.returncode
    p = run(["cc", "-o", "image", "imports.o"], log)
    if p.returncode:
        print((p.stdout + p.stderr)[-4000:])
        (B / "logs/build.log").write_text("\n".join(log))
        return p.returncode
    objs = [f"{n}.o" for n, _, _ in CRATES]
    p = run([RATTLE, "link"] + objs
            + ["--crate-name", "app", "--output", str(B / "bin/sa"),
               "--unproved", "--image", "image",
               "--library-crates", LIB], log)
    (B / "logs/build.log").write_text("\n".join(log))
    print(f"link rc={p.returncode} total_s={time.perf_counter()-t:.1f}")
    if p.returncode:
        print((p.stdout + p.stderr)[-8000:])
    else:
        print(f"bin/sa size={(B / 'bin/sa').stat().st_size}")
    return p.returncode


if __name__ == "__main__":
    sys.exit(build(clean="--clean" in sys.argv))
