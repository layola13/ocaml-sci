#!/usr/bin/env python3
"""sart round7 thread1: whole-link ALL builtins batch1-7+gap+dtls.

Base: round6 thread5 whole chain (batch1-6, whole .s delta 0 under
SA_NO_INLINE/SA_NO_CONSTPROP/SA_DCE=no; b6/gate_v2 delta was pure
gap+tail inserts 312,675B/312,836B). This round splices, in source
order, round6 thread1 gap+dtls (97616..105327 + helper
6968..9640) between batch5 and batch6, and round6 thread2 batch7
(125549..145492) after batch6, plus its prelude helpers and the
round4 thread8 external dyn/tui bodies batch7 calls. Glue calls
emit_batch1..5, emit_mega_gap, emit_batch6, emit_batch7 and splices
the tui_needed tail slots. Mechanical transforms, all asserted:
- external T0001..T0201 -> TX0001.. (collide with batch1/2 T names;
  201 defs + 201 uses, no template-text occurrences).
- batch7 ENCLOSING_UNDEF_1/2 deduped against batch6 (literals
  byte-identical, asserted).
- Sig gains kind/fid (batch7 stub loop / fn_label); glue maps
  FuncKind to round6-thread2 kind codes (0 normal 1 extern
  2 export_decl 3 test 4 exported 5 ffi 6 gpu).
- batch7 helpers adapted to owned-String Sig (&Sig, &name).
- TAIL_ASM split at sa_mp_pcount anchor for tui slots.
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
        ("        pub fallible: bool, // return_fallible",
         "        pub fallible: bool, // return_fallible\n"
         "        pub kind: i64, // r6t2 codes: 0 normal 1 extern 2 export_decl 3 test 4 exported 5 ffi 6 gpu\n"
         "        pub fid: i64,"),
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
    # round7: ALL builtins in source order batch1..5, gap+dtls
    # (97616..105327 + 6968..9640), batch6, batch7 helpers +
    # external dyn/tui, batch7 (125549..145492). Prelude Env is a
    # superset of gap/batch7 gate fields (dynamic,
    # gate_http_server_v2, gate_ecdsa_pfx_undef).
    gap = read("18f_builtins_gap_dtls.rtfrag")
    helpers = read("18g2_batch7_helpers.rtfrag")
    # owned-String Sig adaptation for r6t2 helpers (asserted)
    hadapt = [
        ("            let n = env.sigs[i].name;\n"
         "            if n.len() > 11 && starts_with(n, \"sa_std_tui_\")\n"
         "                && n != \"sa_std_tui_supported\" { return true; }",
         "            let n = &env.sigs[i].name;\n"
         "            if n.len() > 11 && starts_with(n, \"sa_std_tui_\")\n"
         "                && n.as_str() != \"sa_std_tui_supported\" { return true; }"),
        ("    pub fn fn_label(s: Sig) -> String {\n"
         "        if s.kind == 3 { format!(\"_sa_test_{}\", s.fid) }\n"
         "        else { format!(\"sa_f_{}\", sanitize(s.name)) }\n"
         "    }",
         "    pub fn fn_label(s: &Sig) -> String {\n"
         "        if s.kind == 3 { format!(\"_sa_test_{}\", s.fid) }\n"
         "        else { format!(\"sa_f_{}\", sanitize(&s.name)) }\n"
         "    }"),
        ("            let fsig = env.sigs[i];",
         "            let fsig = &env.sigs[i];"),
        ("!is_builtin(fsig.name)", "!is_builtin(&fsig.name)"),
        ("                && !defined(env, fsig.name) {",
         "                && !defined(env, &fsig.name) {"),
        ("e(buf, &format!(\"# ocaml-sci stub for cross-unit @export {}: exits 99 (link a real runtime to replace)\", fsig.name));",
         "e(buf, &format!(\"# ocaml-sci stub for cross-unit @export {}: exits 99 (link a real runtime to replace)\", &fsig.name));"),
        ("e(buf, &format!(\"# ocaml-sci stub for extern {}: exits 99 (link a real runtime to replace)\", fsig.name));",
         "e(buf, &format!(\"# ocaml-sci stub for extern {}: exits 99 (link a real runtime to replace)\", &fsig.name));"),
        ("e(buf, &format!(\"{}:\", sanitize(fsig.name)));",
         "e(buf, &format!(\"{}:\", sanitize(&fsig.name)));"),
    ]
    for a, b in hadapt:
        assert a in helpers, a[:70]
        helpers = helpers.replace(a, b)
    ext = read("18g_external_dyn_tui.rtfrag")
    # T0001..T0201 collide with batch1/2 template consts: rename
    # defs+uses only (402 occurrences, asserted; no asm-text hits)
    assert len(re.findall(r"\bT\d{4}\b", ext)) == 402
    ext = re.sub(r"\bT(\d{4})\b", r"TX\1", ext)
    assert not re.search(r"\bT\d{4}\b", ext)
    b6 = read("18e_builtins_batch6.rtfrag")
    b7 = read("18h_builtins_batch7.rtfrag")
    # ENCLOSING_UNDEF_1/2 in batch7 are byte-identical to batch6:
    # drop batch7 copies, references resolve to batch6 consts
    for nm in ["ENCLOSING_UNDEF_1", "ENCLOSING_UNDEF_2"]:
        pat = re.compile(r"    pub const " + nm + r": &str = \"(?:[^\"\\]|\\.)*\";[^\n]*\n")
        m6, m7 = pat.search(b6), pat.search(b7)
        assert m6 and m7 and m6.group(0) == m7.group(0), nm
        b7 = b7[:m7.start()] + b7[m7.end():]
    pre = pre.replace("    //@@BATCH123@@",
                      read("17b_hpack_helper.rtfrag")
                      + "\n" + read("18_builtins_batch12.rtfrag")
                      + "\n" + read("18b_builtins_batch3.rtfrag")
                      + "\n" + read("18c_builtins_batch4.rtfrag")
                      + "\n" + read("18d_builtins_batch5.rtfrag")
                      + "\n" + gap
                      + "\n" + b6
                      + "\n" + helpers
                      + "\n" + ext
                      + "\n" + b7)
    parts.append(pre)
    # tail split for tui_needed slots (src 146577..146580, between
    # sa_term_next and sa_mp_pcount)
    tail = read("20_tail.rtfrag")
    anchor = "sa_mp_pcount: .skip 2048\n"
    assert tail.count(anchor) == 1
    assert "sa_tui_slots" not in tail
    tail = tail.replace("pub const TAIL_ASM: &str = r#\"",
                        "pub const TAIL_ASM_A: &str = r#\"", 1)
    tail = tail.replace(anchor,
                        "\"#;\npub const TAIL_ASM_B: &str = r#\"" + anchor, 1)
    parts.append(tail)
    glue = read("19_glue_cli.rtfrag")
    gadapt = [
        # Sig kind/fid fill (FuncKind -> r6t2 kind codes)
        ("            fallible: s.return_fallible,\n        });",
         "            fallible: s.return_fallible,\n"
         "            kind: match s.fkind {\n"
         "                sa_types::FuncKind::Normal => 0,\n"
         "                sa_types::FuncKind::External => 1,\n"
         "                sa_types::FuncKind::Exported_decl => 2,\n"
         "                sa_types::FuncKind::Test_func => 3,\n"
         "                sa_types::FuncKind::Exported => 4,\n"
         "                sa_types::FuncKind::Ffi_wrapper => 5,\n"
         "                sa_types::FuncKind::Gpu => 6,\n"
         "            },\n"
         "            fid: s.fid,\n        });"),
        # source-order emit: gap between batch5 and batch6, batch7 last
        ("    builtins::emit_batch5(&mut buf, &env);\n"
         "    builtins::emit_batch6(&mut buf, &env);",
         "    builtins::emit_batch5(&mut buf, &env);\n"
         "    builtins::emit_mega_gap(&mut buf, &env);\n"
         "    builtins::emit_batch6(&mut buf, &env);\n"
         "    let tui_needed = builtins::emit_batch7(&mut buf, &env);"),
        # tui tail slots
        ("    buf.push_str(TAIL_ASM);",
         "    buf.push_str(TAIL_ASM_A);\n"
         "    if tui_needed {\n"
         "        buf.push_str(\"sa_tui_slots: .skip 131072\\n\");\n"
         "        buf.push_str(\"sa_tui_next: .skip 8\\n\");\n"
         "    }\n"
         "    buf.push_str(TAIL_ASM_B);"),
    ]
    for a, b in gadapt:
        assert a in glue, a[:70]
        glue = glue.replace(a, b)
    parts.append(glue)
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
