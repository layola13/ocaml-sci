#!/usr/bin/env python3
"""sart round7 thread2 (base round6 thread5 whole chain): inline/
constprop/dce/dataflow wired at default caliber. Assemble whole ASM chain into src/app.rt and
build bin/sa with rattle + precompiled std .rti reuse (--unproved),
obj_parse/obj_encode as separate crates from source.

Assembly transforms (all mechanical, asserted):
- parts 01-13 (sa_types/util/trap/capability/syntax/cap_contract/
  referee, round3 thread7) verbatim.
- 14 flattener (round3 thread1) wrapped in pub mod flattener.
- 15 emit_function (round4 thread1: Alloc arms + fused peepholes)
  wrapped in pub mod emit_function;
  emit_function return widened to (String, texts) so text literals
  survive; dispatch Op/Call STUB arms replaced by real arms.
- 16 emit_op (round3 thread2): only op-only fns extracted (helpers
  already in emit_function are not duplicated); load_op/load_arg_op/
  emit_mov_imm/emit_load/emit_store call sites gain the imm32 flag
  argument emit_function's versions take. Appended inside
  pub mod emit_function, followed by 16b emit_call glue.
- 17 builtins prelude (round4 thread3 superset gates + thread4
  exists_names/emit_ascii): Sig/Env changed from &'static slices to
  owned String/Vec so a runtime Module can build the env; batch1+2
  (18, round4 thread3) + batch3 (18b, round4 thread4) inserted at
  the @@BATCH123@@ marker. make_env second gate pass adapted to
  owned sigs (env.sigs[i].name clone).
- 19 CLI glue, 20 tail const.
- round7: 21 dce + 22 constprop + 23 inline (round6 thread3 parts
  16/17/18 verbatim, already pub mod), 24 dataflow1 mem2reg/
  coalesce (round5 thread5) wrapped pub mod dataflow, 25 dataflow2
  cse/mirror/index/tmp_color/move_elide/compute_out_cov (round6
  thread4) wrapped pub mod dataflow2. Glue selects DCE full /
  inline plan / constprop by default env caliber and runs the
  emit_function head-pass pipeline in source order; constprop runs
  inside emit_function after prescan.
"""
import pathlib, re, subprocess, sys, time

B = pathlib.Path(__file__).parent
P = B / "src/parts"
RATTLE = str(pathlib.Path.home()
             / "workspace/bear-ocaml/rattle-compare-20261227/pkg/rattle")
PRE = pathlib.Path.home() / "workspace/bear-ocaml/rt-refactor-pilot-20261231/pre"
LIB = "core,alloc,os,access,heap,global,std"
DEPS = [("core", []), ("os", ["core"]), ("access", ["core", "os"]),
        ("global", ["core"]), ("heap", ["core", "access", "os"]),
        ("alloc", ["core", "global"]),
        ("std", ["core", "access", "alloc", "global", "heap", "os"])]

def read(n):
    return (P / n).read_text()

def extract_fns(text, keep):
    """Extract top-level fn definitions by brace counting (strings and
    char literals skipped crudely but sufficient for this source)."""
    out = []
    for m in re.finditer(r"(?m)^(pub )?fn ([a-z_0-9]+)", text):
        name = m.group(2)
        if name not in keep:
            continue
        i = text.index("{", m.start())
        depth, j, instr, esc = 0, i, False, False
        while j < len(text):
            c = text[j]
            if instr:
                if esc:
                    esc = False
                elif c == "\\":
                    esc = True
                elif c == '"':
                    instr = False
            elif c == '"':
                instr = True
            elif c == "{":
                depth += 1
            elif c == "}":
                depth -= 1
                if depth == 0:
                    break
            j += 1
        assert depth == 0, name
        out.append(text[m.start():j + 1])
    assert len(out) == len(keep), (len(out), keep)
    return "\n\n".join(out)

def add_arg(text, fname, arg):
    """Insert `, arg` before the closing paren of every fname(...) call."""
    out, i = [], 0
    pat = re.compile(r"\b" + fname + r"\(")
    while True:
        m = pat.search(text, i)
        if not m:
            out.append(text[i:])
            break
        j, depth, instr, esc = m.end(), 1, False, False
        while j < len(text) and depth:
            c = text[j]
            if instr:
                if esc:
                    esc = False
                elif c == "\\":
                    esc = True
                elif c == '"':
                    instr = False
            elif c == '"':
                instr = True
            elif c == "(":
                depth += 1
            elif c == ")":
                depth -= 1
            j += 1
        assert depth == 0, fname
        out.append(text[i:j - 1])
        out.append(", " + arg + ")")
        i = j
    return "".join(out)

def assemble():
    parts = []
    for n in ["01_sa_types.rtfrag", "02_util.rtfrag", "03_trap_head.rtfrag",
              "04_trap_table.rtfrag", "05_trap_tail.rtfrag",
              "06_capability.rtfrag", "07_syntax.rtfrag",
              "08_cap_contract.rtfrag", "09_referee_a.rtfrag",
              "10_referee_process.rtfrag", "11_referee_join_setup.rtfrag",
              "12_referee_verify_func.rtfrag",
              "13_referee_precheck_verify.rtfrag"]:
        parts.append(read(n))
    # flattener wrapped
    parts.append("\npub mod flattener {\n" + read("14_flattener_body.rtfrag")
                 + "\n}\n")
    # emit_function + emit_op + emit_call glue, one module
    ef = read("15_emit_function_body.rtfrag")
    # round7: signature carries prepared insts (owned/lo/hi)
    old = ("pub fn emit_function(m: &Module, fsig: &FuncSig,\n"
           "                     texts: HashMap<String, String>, opts: &EmitOpts,\n"
           "                     owned_in: Option<Vec<Instruction>>, lo_in: i64,\n"
           "                     hi_in: i64) -> String {")
    new = ("pub fn emit_function(m: &Module, fsig: &FuncSig,\n"
           "                     texts: HashMap<String, String>, opts: &EmitOpts,\n"
           "                     owned_in: Option<Vec<Instruction>>, lo_in: i64,\n"
           "                     hi_in: i64)"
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
        "            dispatch_call(ctx, pre, m, opts, dst, func, args, imm32, lo, hi, idx),")
    # compare_cc/is_int_compare now in emit_function (round4 thread1)
    keep = ["emit_error", "rax_cached", "imm32_mov_on", "mask_imm", "mask_imm_of_bits",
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
    # builtins prelude owned-env transform + batch1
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
        ("            let n = sigs[i].name;", "            let n = env.sigs[i].name.clone();"),
        ("            if !defined(&env, n) {", "            if !defined(&env, &n) {"),
    ]
    for a, b in subs:
        assert a in pre, a[:60]
        pre = pre.replace(a, b)
    # gate pass: n is now owned String; borrow at every use
    pre = pre.replace("starts_with(n,", "starts_with(&n,")
    pre = pre.replace("ends_with(n,", "ends_with(&n,")
    pre = pre.replace("|| n ==", "|| n.as_str() ==")
    assert "//@@BATCH123@@" in pre
    # round6: batch4 (56199..79496, incl. unconditional b64url tables),
    # batch5 (79497..97615), batch6 (105328..125548; gap
    # 97616..105327 mega gate and tail 125549..145492 not yet
    # converted) from round5 thread1/2/3 verbatim, plus HPACK helper
    # (round5 thread3 prelude manual pattern). Prelude Env is a
    # superset of batch4-6 gate fields; no top-level name collisions.
    pre = pre.replace("    //@@BATCH123@@",
                      read("17b_hpack_helper.rtfrag")
                      + "\n" + read("18_builtins_batch12.rtfrag")
                      + "\n" + read("18b_builtins_batch3.rtfrag")
                      + "\n" + read("18c_builtins_batch4.rtfrag")
                      + "\n" + read("18d_builtins_batch5.rtfrag")
                      + "\n" + read("18e_builtins_batch6.rtfrag"))
    parts.append(pre)
    parts.append(read("21_dce.rtfrag"))
    parts.append(read("22_constprop.rtfrag"))
    parts.append(read("23_inline.rtfrag"))
    parts.append("\npub mod dataflow {\n" + read("24_dataflow1.rtfrag")
                 + "\n}\n")
    parts.append("\npub mod dataflow2 {\n" + read("25_dataflow2.rtfrag")
                 + "\n}\n")
    parts.append(read("20_tail.rtfrag"))
    parts.append(read("19_glue_cli.rtfrag"))
    app = "\n".join(parts)
    (B / "src/app.rt").write_text(app)
    return app

def build():
    app = assemble()
    print(f"app.rt lines={app.count(chr(10))} bytes={len(app)}")
    (B / "bin").mkdir(exist_ok=True)
    (B / "logs").mkdir(exist_ok=True)
    crates = [n + "=" + str(PRE / f"{n}.rti")
              + ("," + ",".join(ds) if ds else "") for n, ds in DEPS]
    crates += ["obj_parse=src/obj_parse.rt,core,std",
               "obj_encode=src/obj_encode.rt,core,std,obj_parse",
               "app=src/app.rt,core,std,obj_parse,obj_encode"]
    cmd = [RATTLE, "build"] + crates + ["--crate-name", "app",
           "--output", "bin/sa", "--unproved", "--library-crates", LIB]
    t = time.perf_counter()
    p = subprocess.run(cmd, cwd=B, capture_output=True, text=True)
    dt = time.perf_counter() - t
    (B / "logs/build.log").write_text(p.stdout + p.stderr)
    print(f"build rc={p.returncode} compile_s={dt:.3f}")
    if p.returncode:
        print((p.stdout + p.stderr)[-8000:])
    else:
        print(f"bin/sa size={(B / 'bin/sa').stat().st_size}")
    return p.returncode

if __name__ == "__main__":
    sys.exit(build())
