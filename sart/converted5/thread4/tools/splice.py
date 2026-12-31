#!/usr/bin/env python3
"""sart round5 thread4: build src/emit_function.rt by splicing
round4 thread1 emit_function.rt (alloc/fusion) + round4 thread2
emit_op tail (op-only) + emit_call, and clearing every remaining
dispatch stub (Call/Panic/Release_prov/areas/call_args stack).

Mechanical transforms only, each asserted:
- emit_op tail: load_op(ctx,X,Y) -> load_op(ctx,X,Y,imm32);
  imm_val -> imm_val_op (name already in emit_function);
  emit_op signature gains imm32: bool (thread1 explicit-flag
  convention instead of OCaml imm32_mov_on global read).
- emit_call: load_arg_op(ctx,X,Y) -> +imm32; the four entry
  signatures gain imm32: bool; duplicate AllocStMode enum and
  alloc_st_shape dropped (already in emit_function, same shapes).
- dispatch/prescan/alloc_roots/EmitOpts edits are exact-string
  replacements, each required to match exactly once.
"""
import pathlib, re, sys

HERE = pathlib.Path(__file__).resolve().parent.parent
R4 = HERE.parent.parent / "sart-round4-20261231"
base = (R4 / "thread1/src/emit_function.rt").read_text()
emit_op_src = (R4 / "thread2/emit_op.rt").read_text()
emit_call_src = (R4 / "thread2/emit_call.rt").read_text()

def rep(s, old, new, what):
    n = s.count(old)
    assert n == 1, f"{what}: {n} matches"
    return s.replace(old, new)

# ---------- header ----------
base = rep(base, """// Stubs (marked STUB, panic if hit): head passes inline/mem2reg/cse/
//   mirror/index/coalesce/tmp_color/move_elide + constprop (identity),
//   Release_prov.extend, Op arm (emit_op, other thread),
//   Call arm (emit_call/modify/alloc_st inline).""",
"""// Round5 thread4: remaining dispatch cleared -- Call arm
//   (5976-6038: modify/alloc_st inline selection, slow_label
//   synthesis, census writes) wired to emit_call/emit_modify_inline/
//   emit_alloc_st_inline (round4 thread2, spliced at file end),
//   Op arm (5936-5937) wired to emit_op (round4 thread2 op-only
//   tail, spliced at file end), Panic imm32/panic-stub arms
//   (6090-6106) + panic_stubs global + stub tail emitter
//   (146309-146326), Release_prov.extend (lib/release_prov.ml,
//   src/release_prov.rt) in alloc_roots, Sa_regalloc.areas write
//   (4085-4086) as a module global, Call_indirect stack args via
//   real emit_call_args (1510-1583) + rsp cleanup.
// Stubs remaining (identity, other modules): head passes
//   inline/mem2reg/cse/mirror/index/coalesce/tmp_color/move_elide
//   (3565-3630) + constprop (4092-4122) -- those passes live in
//   inline_asm/constprop_asm/dataflow modules, not emit_function.""",
"header")

# ---------- EmitOpts: panic_stub_on ----------
base = rep(base, """// SA_PIN_CENSUS/SA_SLOT_SHARE/SA_IMM32_MOV/SA_MEMCPY_CALL and
// cs_preserve_all (685) are caller-passed bools here.""",
"""// SA_PIN_CENSUS/SA_SLOT_SHARE/SA_IMM32_MOV/SA_MEMCPY_CALL/
// SA_PANIC_STUB (1956: on unless ="0") and
// cs_preserve_all (685) are caller-passed bools here.""",
"opts comment")
base = rep(base, """    pub slot_share: bool, pub imm32_mov_on: bool,
    pub memcpy_call_on: bool,""",
"""    pub slot_share: bool, pub imm32_mov_on: bool,
    pub memcpy_call_on: bool, pub panic_stub_on: bool,""",
"opts field")
base = rep(base, """        slot_share: false, imm32_mov_on: false, memcpy_call_on: false,""",
"""        slot_share: false, imm32_mov_on: false, memcpy_call_on: false,
        panic_stub_on: true,""",
"opts default")

# ---------- prescan: Sa_regalloc.areas write (4085-4086) ----------
base = rep(base, """    // STUB: Sa_regalloc.areas global write (4085-4086) not ported.
    (frame_size(pre.sa.next_slot), off)""",
"""    // Sa_regalloc.areas := fold (fun _ v acc -> v :: acc)
    // stack_area_off [] (4085-4086); fold order unspecified in
    // OCaml, consumers only test frame-slot membership.
    let mut area_vals: Vec<(i64, i64)> = Vec::new();
    for (_k, v) in off.iter() { area_vals.push(*v); }
    set_sa_regalloc_areas(area_vals);
    (frame_size(pre.sa.next_slot), off)""",
"areas write")

# ---------- alloc_roots: Release_prov.extend ----------
base = rep(base, """// is_alloc_root base (4123-4142); STUB: Release_prov.extend not ported.
pub fn alloc_roots(pre: &Pre) -> HashMap<String, bool> {
    let mut roots: HashMap<String, bool> = HashMap::new();
    let mut i: usize = 0;
    while i < pre.alloc_dsts.len() {
        let dst = &pre.alloc_dsts[i];
        let single = match pre.sa.reg_info.get(dst) {
            Some(info) => info.defs == 1, None => false,
        };
        if single { roots.insert(dst.clone(), true); }
        i += 1;
    }
    roots
}""",
"""// is_alloc_root (4123-4142): lazy -- no heap alloc dsts means
// no root set at all (and no Release_prov prune); otherwise
// single-definition heap Alloc roots extended by
// Release_prov.extend (home-slot provenance + multi-release
// prune; src/release_prov.rt, full lib/release_prov.ml).
// Note: constprop removed_uses/removed_br_uses subtraction
// (4118-4125) rides with the constprop module (identity here,
// so both lists are empty and the subtraction is a no-op).
pub fn alloc_roots(pre: &Pre, insts: &Vec<Instruction>,
                   lo: i64, hi: i64) -> HashMap<String, bool> {
    let mut roots: HashMap<String, bool> = HashMap::new();
    if pre.alloc_dsts.len() == 0 { return roots; }
    let mut i: usize = 0;
    while i < pre.alloc_dsts.len() {
        let dst = &pre.alloc_dsts[i];
        let single = match pre.sa.reg_info.get(dst) {
            Some(info) => info.defs == 1, None => false,
        };
        if single { roots.insert(dst.clone(), true); }
        i += 1;
    }
    // OCaml ~single closure -> exactly-once-defined set
    let mut single_set: HashMap<String, bool> = HashMap::new();
    for (name, info) in pre.sa.reg_info.iter() {
        if info.defs == 1 { single_set.insert(name.clone(), true); }
    }
    crate::release_prov::extend(&single_set, &mut roots, insts, lo, hi);
    roots
}""",
"alloc_roots")
base = rep(base, "    let roots = alloc_roots(&pre);",
           "    let roots = alloc_roots(&pre, insts, lo, hi);",
           "alloc_roots call")

# ---------- dispatch: Op + Call arms ----------
base = rep(base, """// main-loop dispatch subset (5788-6280); Alloc arm real since
// round4. STUB arms panic: Op->emit_op (5936-5937), Call (5976-6038).""",
"""// main-loop dispatch (5788-6280), all arms real since round5:
// Alloc (round4), Op->emit_op (5936-5937), Call (5976-6038).""",
"dispatch comment")
base = rep(base, """        Body::Op { .. } => panic!("STUB Op arm: emit_op other thread (5936)"),
        Body::Call { .. } => panic!("STUB Call arm: emit_call not translated (5976-6038)"),""",
"""        Body::Op { dst, op, a, b, c, target_ty } => {
            let bb = match b { Some(v) => Some(v), None => None };
            let cc = match c { Some(v) => Some(v), None => None };
            emit_op(ctx, dst, *op, a, bb, cc, *target_ty, imm32);
        }
        Body::Call { dst, func, args } => {
            // Call arm (5976-6038): modify inline, else alloc_st
            // inline when shape+callee+selection all agree, else
            // plain emit_call.  Census: eligible/selected/loop/
            // small (alloc_st_selected reason 1=Loop 2=Small,
            // 0=All counts as selected only).
            if ctx.modify_inline && func == "ocaml_modify_st"
                && dst.is_none() && args.len() == 3 {
                // The slow call is synthesized here, so the chunk
                // text may never mention ocaml_modify_slow (komodo
                // 79183: separate hello, chunk declares only
                // @extern ocaml_modify_st).  An undeclared slow is
                // the cross-unit SA sibling definition, which
                // since the dual-alias phase 1 exports
                // sa_f_ocaml_modify_slow only -- defaulting to the
                // bare name left it undefined at link.  A declared
                // slow keeps its declared contract: body/@export
                // decl -> sa_f_ name, explicit @extern -> bare
                // foreign name.
                let slow_label = match find_sig(m, "ocaml_modify_slow") {
                    Some(_) => {
                        let (_fa, _rt, label, _p) =
                            callee_info(pre, m, opts, "ocaml_modify_slow");
                        label
                    }
                    None => String::from("sa_f_ocaml_modify_slow"),
                };
                emit_modify_inline(ctx, args, &slow_label, imm32);
            } else {
                let shape = if func == "ocaml_alloc_st" && dst.is_some() {
                    alloc_st_shape(args)
                } else {
                    None
                };
                let mut inlined = false;
                match shape {
                    Some((n, tag)) => {
                        let (fallible, ret_ty, slow_label, _preserve) =
                            callee_info(pre, m, opts, func);
                        let callee_ok = !fallible
                            && ret_ty != PrimType::F32
                            && ret_ty != PrimType::F64
                            && ret_ty != PrimType::Void;
                        let selected = alloc_st_selected(
                            opts, loop_bonus, lo, hi - lo, idx, n);
                        if callee_ok && selected.is_some() {
                            if alloc_st_census_on() {
                                alloc_st_census_incr(0);
                                alloc_st_census_incr(1);
                                match selected {
                                    Some(1) => alloc_st_census_incr(2),
                                    Some(2) => alloc_st_census_incr(3),
                                    _ => {}
                                }
                            }
                            let d = match dst {
                                Some(d) => d.clone(),
                                None => panic!("alloc_st dst"),
                            };
                            emit_alloc_st_inline(ctx, &d, args, n, tag,
                                                 &slow_label, imm32);
                            inlined = true;
                        }
                    }
                    None => {}
                }
                if !inlined {
                    if alloc_st_census_on() && func == "ocaml_alloc_st"
                        && dst.is_some() && alloc_st_shape(args).is_some() {
                        alloc_st_census_incr(0);
                    }
                    let (fallible, ret_ty, target_label, preserve_pins) =
                        callee_info(pre, m, opts, func);
                    let dst_ref = match dst {
                        Some(d) => Some(d.as_str()),
                        None => None,
                    };
                    emit_call(ctx, dst_ref, &target_label, args,
                              fallible, ret_ty, preserve_pins, imm32);
                }
            }
        }""",
"call arm")

# ---------- Call_indirect: real emit_call_args + cleanup ----------
base = rep(base, """            let preserve_pins = ctx.flush_elide && opts.cs_preserve_all;
            if !preserve_pins { flush_pins(ctx); }
            // STUB: emit_call_args (1512-) simplified to reg args only;
            // >6 args panic rather than silently mis-emit.
            if args.len() > 6 { panic!("STUB emit_call_args stack args"); }
            let arg_regs: Vec<&'static str> = vec!["rdi", "rsi", "rdx", "rcx", "r8", "r9"];
            let mut i: usize = 0;
            while i < args.len() {
                load_arg_op(ctx, arg_regs[i], &args[i].aval, imm32);
                i += 1;
            }""",
"""            let preserve_pins = ctx.flush_elide && opts.cs_preserve_all;
            if !preserve_pins { flush_pins(ctx); }
            // emit_call_args (1510-1583): stack args pushed
            // right-to-left, dynamic odd-extra alignment pad;
            // returns rsp cleanup.  Arg loads never write pins
            // or slots, and stack-arg pushes are rbp-relative,
            // so the fn operand below is still valid here.
            let cleanup = emit_call_args(ctx, args, imm32);""",
"call_indirect args")
base = rep(base, """                _ => {
                    load_op(ctx, "rax", fn_, imm32);
                    emit(ctx, "    call rax");
                }
            }
            if preserve_pins { ctx.reload_hint = HashMap::new(); }""",
"""                _ => {
                    load_op(ctx, "rax", fn_, imm32);
                    emit(ctx, "    call rax");
                }
            }
            if cleanup > 0 { emit_imm(ctx, "    add rsp, ", cleanup); }
            if preserve_pins { ctx.reload_hint = HashMap::new(); }""",
"call_indirect cleanup")

# ---------- Panic imm32 / panic-stub arms (6090-6106) ----------
base = rep(base, """        Body::Panic(code) => {
            // imm32_mov panic-stub arms (6090-6106) need panic_stubs
            // global: STUB, fall through to generic arm text when on
            // is NOT byte-identical; panic instead if imm32 requested.
            if imm32 && imm_val(code).is_some() {
                panic!("STUB Panic imm32/panic_stub arms (6090-6106)");
            }
            load_op(ctx, "rax", code, imm32);""",
"""        Body::Panic(code) => {
            // Panic imm32 arms (6089-6106): constant code folds
            // to exit status (code & 127) + 128.  With panic
            // stubs on (default, SA_PANIC_STUB<>"0") one shared
            // [sa_pk_<status>: mov edi,status; mov eax,231;
            // syscall; ud2] per status is emitted at the tail
            // (emit_panic_stubs), reached by jmp; the status is
            // registered in the panic_stubs global here.
            let imm_code = if imm32 { imm_val(code) } else { None };
            match imm_code {
                Some(n) if opts.panic_stub_on => {
                    ctx.rax_cache = None;
                    let st = (n & 127) + 128;
                    panic_stubs_insert(st);
                    emit(ctx, &format!("    jmp sa_pk_{}", st));
                }
                Some(n) => {
                    ctx.rax_cache = None;
                    emit_imm(ctx, "    mov edi, ", (n & 127) + 128);
                    emit(ctx, "    mov eax, 231");
                    emit(ctx, "    syscall");
                    emit(ctx, "    ud2");
                }
                None => {
            load_op(ctx, "rax", code, imm32);""",
"panic arms head")
base = rep(base, """            emit(ctx, "    mov edi, eax");
            emit(ctx, "    mov eax, 231");
            emit(ctx, "    syscall");
            emit(ctx, "    ud2");
        }
        Body::Panic_msg { code, msg, len } => {""",
"""            emit(ctx, "    mov edi, eax");
            emit(ctx, "    mov eax, 231");
            emit(ctx, "    syscall");
            emit(ctx, "    ud2");
                }
            }
        }
        Body::Panic_msg { code, msg, len } => {""",
"panic arms tail")

# ---------- wildcard: exhaustive in OCaml, keep loud ----------
base = rep(base, '        _ => panic!("STUB dispatch arm not translated"),',
           '        _ => panic!("dispatch: unhandled Body variant (OCaml match is exhaustive)"),',
           "wildcard")

base = rep(base, """// STUB head passes: inline_plan/mem2reg/cse_copy/mirror_copy/
// index_disp/coalesce/tmp_color/move_elide (3568-3610) and
// Constprop_asm.transform (4092-4100) are identity here; insts are""",
"""// Head passes inline_plan/mem2reg/cse_copy/mirror_copy/
// index_disp/coalesce/tmp_color/move_elide (3568-3610) and
// Constprop_asm.transform (4092-4100) are identity here (those
// passes are other modules); insts are""",
"head passes comment")
assert 'panic!("STUB' not in base
assert "// STUB" not in base, [l for l in base.splitlines() if "// STUB" in l]

# ---------- emit_op tail splice ----------
op_lines = emit_op_src.splitlines()
# trunc_op starts the op-only tail; helpers before it already
# exist in emit_function (load/store/compare_cc/width/reg_low...)
start = next(i for i, l in enumerate(op_lines)
             if l.startswith("fn trunc_op"))
op_tail = "\n".join(op_lines[start:]) + "\n"
op_tail, n_load = re.subn(
    r'load_op\(ctx, ("[^"]+"|[a-z_]+), (&?[a-z_]+)\)',
    r'load_op(ctx, \1, \2, imm32)', op_tail)
assert n_load == 34, n_load
for call in re.findall(r'load_op\(ctx,[^)]*\)', op_tail):
    assert call.endswith(", imm32)"), call
op_tail = op_tail.replace("fn imm_val(", "fn imm_val_op(")
op_tail = op_tail.replace("imm_val(b_required", "imm_val_op(b_required")
assert op_tail.count("imm_val_op") == 2
op_tail = rep(op_tail, """pub fn emit_op(
    ctx: &mut FnCtx,
    dst: &str,
    op: OpKind,
    a: &Value,
    b: Option<&Value>,
    c: Option<&Value>,
    target_ty: Option<PrimType>,
) {""",
"""pub fn emit_op(
    ctx: &mut FnCtx,
    dst: &str,
    op: OpKind,
    a: &Value,
    b: Option<&Value>,
    c: Option<&Value>,
    target_ty: Option<PrimType>,
    imm32: bool,
) {""", "emit_op signature")

op_section = """
// =====================================================================
// Round5 splice: emit_op (lib/emit_asm.ml 931-1508) from round4
// thread2 emit_op.rt op-only tail (trunc_op..end), same module so
// FnCtx/load_op/store_op are emit_function's own.  Helpers above
// trunc_op in that file (mov_reg/load/store/compare_cc/width/
// reg_low/emit_load/emit_store) already exist in this file and
// are not duplicated.  Transforms: load_op gains the explicit
// imm32 flag (34 call sites), imm_val renamed imm_val_op.
// =====================================================================
pub fn emit_error(msg: &str) -> ! {
    panic!("{}", msg)
}
fn rax_cached(ctx: &FnCtx, name: &str) -> bool {
    match &ctx.rax_cache {
        Some(s) => s == name,
        None => false,
    }
}
pub fn mask_imm(ty: PrimType) -> i64 {
    (1i64 << prim_type_bits(ty)) - 1
}
pub fn mask_imm_of_bits(bits: i64) -> i64 {
    (1i64 << bits) - 1
}
pub fn needs_truncation(ty: PrimType, bits: i64) -> bool {
    prim_type_bits(ty) < bits
}
""" + op_tail

# ---------- emit_call splice ----------
call_lines = emit_call_src.splitlines()
def find(pred, what):
    hits = [i for i, l in enumerate(call_lines) if pred(l)]
    assert len(hits) == 1, (what, hits)
    return hits[0]
i_arg = find(lambda l: l.startswith("pub fn arg_reg"), "arg_reg")
i_enum = find(lambda l: l.startswith("pub enum AllocStMode"), "enum")
i_census = find(lambda l: l.startswith("// OCaml: let alloc_st_census_on"),
                "census")
i_shape = find(lambda l: l.startswith("pub fn alloc_st_shape"), "shape")
i_inline = find(lambda l: l.startswith("pub fn emit_alloc_st_inline"),
                "inline")
# arg_reg..emit_modify_inline (enum comment block sits right
# before the enum; back up over its comment lines)
i_enum_comment = i_enum
while call_lines[i_enum_comment - 1].startswith("//") or \
        call_lines[i_enum_comment - 1].startswith("#[derive"):
    i_enum_comment -= 1
part1 = "\n".join(call_lines[i_arg - 1:i_enum_comment]) + "\n"
part2 = "\n".join(call_lines[i_census:i_shape - 3]) + "\n"
# emit_alloc_st_inline with its comment block
i_inline_comment = i_inline
while call_lines[i_inline_comment - 1].startswith("//"):
    i_inline_comment -= 1
part3 = "\n".join(call_lines[i_inline_comment:]) + "\n"
call_section_body = part1 + "\n" + part2 + "\n" + part3
assert "pub enum AllocStMode" not in call_section_body
assert "pub fn alloc_st_shape" not in call_section_body
call_section_body, n_arg = re.subn(
    r'load_arg_op\(ctx, (arg_reg\(i\)|"rax"), (&args\[i as usize\]\.aval|v)\)',
    r'load_arg_op(ctx, \1, \2, imm32)', call_section_body)
assert n_arg == 3, n_arg
call_section_body = rep(call_section_body,
    "pub fn emit_call_args(ctx: &mut FnCtx, args: &Vec<CallArg>) -> i64 {",
    "pub fn emit_call_args(ctx: &mut FnCtx, args: &Vec<CallArg>,\n                      imm32: bool) -> i64 {",
    "emit_call_args sig")
call_section_body = rep(call_section_body,
    """pub fn emit_call(ctx: &mut FnCtx, dst: Option<&str>, target_label: &str,
                 args: &Vec<CallArg>, fallible: bool, ret_ty: PrimType,
                 preserve_pins: bool) {""",
    """pub fn emit_call(ctx: &mut FnCtx, dst: Option<&str>, target_label: &str,
                 args: &Vec<CallArg>, fallible: bool, ret_ty: PrimType,
                 preserve_pins: bool, imm32: bool) {""",
    "emit_call sig")
call_section_body = rep(call_section_body,
    "pub fn emit_modify_inline(ctx: &mut FnCtx, args: &Vec<CallArg>, slow_label: &str) {",
    "pub fn emit_modify_inline(ctx: &mut FnCtx, args: &Vec<CallArg>,\n                          slow_label: &str, imm32: bool) {",
    "emit_modify_inline sig")
call_section_body = rep(call_section_body,
    """pub fn emit_alloc_st_inline(ctx: &mut FnCtx, dst: &str, args: &Vec<CallArg>,
                            n: i64, tag: i64, slow_label: &str) {""",
    """pub fn emit_alloc_st_inline(ctx: &mut FnCtx, dst: &str, args: &Vec<CallArg>,
                            n: i64, tag: i64, slow_label: &str,
                            imm32: bool) {""",
    "emit_alloc_st_inline sig")
call_section_body, n_inner = re.subn(
    r'emit_call_args\(ctx, args\)', 'emit_call_args(ctx, args, imm32)',
    call_section_body)
assert n_inner == 3, n_inner

call_section = """
// =====================================================================
// Round5 splice: emit_call / modify_slow / alloc_st
// (lib/emit_asm.ml 1509-1836) from round4 thread2 emit_call.rt,
// same module so FnCtx/pin machine are emit_function's own.
// Duplicate AllocStMode enum + alloc_st_shape dropped (already
// above, identical shapes).  Transforms: load_arg_op gains the
// explicit imm32 flag (3 call sites), four entry signatures
// gain imm32: bool.  Census globals/accessors verbatim; the
// Call arm above is their writer, emit_asm_to census print
// (146303-146307) reads via alloc_st_census_get.
// =====================================================================
""" + call_section_body

# ---------- panic_stubs + Sa_regalloc.areas globals ----------
globals_section = """
// =====================================================================
// Round5: module globals written by emit_function.
// panic_stubs (1957): statuses registered by the Panic stub arm;
// emit_asm_to emits one shared stub per status at the tail
// (146309-146326) and resets the table.  Sa_regalloc.areas
// (4085-4086): frame stack areas of the function just emitted,
// read by the Sa_regalloc text pass; reset at 146265.
// =====================================================================
static PANIC_STUBS: LazyLock<Mutex<HashMap<i64, bool>>> =
    LazyLock::new(|| Mutex::new(HashMap::new()));
static SA_REGALLOC_AREAS: LazyLock<Mutex<Vec<(i64, i64)>>> =
    LazyLock::new(|| Mutex::new(Vec::new()));

pub fn panic_stubs_insert(st: i64) {
    let mut g = PANIC_STUBS.lock();
    g.insert(st, true);
}
pub fn panic_stubs_list() -> Vec<i64> {
    let g = PANIC_STUBS.lock();
    let mut sts: Vec<i64> = Vec::new();
    for (k, _v) in g.iter() { sts.push(*k); }
    sts.sort();
    sts
}
pub fn panic_stubs_reset() {
    let mut g = PANIC_STUBS.lock();
    g.clear();
}
// Tail emission (146309-146326): sorted statuses, COMDAT
// section per stub in object mode, table reset afterwards.
pub fn emit_panic_stubs(object_mode: bool) -> String {
    let sts = panic_stubs_list();
    let mut out = String::from("");
    let mut i: usize = 0;
    while i < sts.len() {
        let l = format!("sa_pk_{}", sts[i]);
        if object_mode {
            out += &format!(
                "    .pushsection .text.{},\\"axG\\",@progbits,{},comdat\\n",
                l, l);
            out += &format!("    .globl {}\\n", l);
            out += &format!("    .hidden {}\\n", l);
        }
        out += &l;
        out += ":\\n";
        out += &format!("    mov edi, {}\\n", sts[i]);
        out += "    mov eax, 231\\n";
        out += "    syscall\\n";
        out += "    ud2\\n";
        if object_mode { out += "    .popsection\\n"; }
        i += 1;
    }
    panic_stubs_reset();
    out
}
pub fn set_sa_regalloc_areas(areas: Vec<(i64, i64)>) {
    let mut g = SA_REGALLOC_AREAS.lock();
    *g = areas;
}
pub fn sa_regalloc_areas() -> Vec<(i64, i64)> {
    let g = SA_REGALLOC_AREAS.lock();
    g.clone()
}
pub fn reset_sa_regalloc_areas() {
    let mut g = SA_REGALLOC_AREAS.lock();
    g.clear();
}
"""

out = base.rstrip("\n") + "\n" + op_section + call_section + globals_section
dest = HERE / "src/emit_function.rt"
dest.write_text(out)
print(f"wrote {dest} lines={out.count(chr(10))} bytes={len(out.encode())}")
print(f"emit_op load_op sites={n_load} emit_call load_arg_op sites={n_arg} inner={n_inner}")
