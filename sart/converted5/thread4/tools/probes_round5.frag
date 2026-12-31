    // ================= round5: Call/Panic/Release/Op =================
    // ---- plain Call arm: body callee -> sa_f_ label, reg args ----
    let gsig = sig("g", 1000, vec![], false);
    let caller = sig("cf", 0, vec![param("x", PrimType::I64)], false);
    let t = run_mod(&caller, vec![gsig.clone()], vec![
        call_inst(Some("r"), "g", vec![arg(reg("x")), arg(Value::Imm(7))]),
        inst(Body::Return(Some(reg("r"))))], &opts);
    if !contains(&t, "    call sa_f_g\n")
        || !contains(&t, "    mov rsi, 7\n") { eprintln!("call_plain {}", t); return 50; }
    checks += 2;
    // dst None + extern callee -> bare label
    let esig = sig_kind("ext_fn", 1000, FuncKind::External, PrimType::I64, false);
    let t = run_mod(&caller, vec![esig], vec![
        call_inst(None, "ext_fn", vec![arg(Value::Imm(1))]),
        inst(Body::Return(None))], &opts);
    if !contains(&t, "    call ext_fn\n") { eprintln!("call_ext {}", t); return 51; }
    checks += 1;
    // 8 args: stack args pushed right-to-left, cleanup 16
    let mut args8: Vec<CallArg> = Vec::new();
    let mut ai: i64 = 1;
    while ai <= 8 { args8.push(arg(Value::Imm(ai))); ai += 1; }
    let t = run_mod(&caller, vec![gsig.clone()], vec![
        call_inst(Some("r"), "g", args8),
        inst(Body::Return(Some(reg("r"))))], &opts);
    if !contains(&t, "    push 8\n") || !contains(&t, "    push 7\n")
        || !contains(&t, "    add rsp, 16\n") { eprintln!("call8 {}", t); return 52; }
    checks += 3;
    // dynamic 7 args: odd extra -> 8B alignment pad, cleanup 16
    let mut odyn = emit_opts_default(); odyn.dynamic = true;
    let mut args7: Vec<CallArg> = Vec::new();
    let mut ai: i64 = 1;
    while ai <= 7 { args7.push(arg(Value::Imm(ai))); ai += 1; }
    let t = run_mod(&caller, vec![gsig.clone()], vec![
        call_inst(Some("r"), "g", args7),
        inst(Body::Return(Some(reg("r"))))], &odyn);
    if !contains(&t, "    sub rsp, 8\n") || !contains(&t, "    push 7\n")
        || !contains(&t, "    add rsp, 16\n") { eprintln!("call7dyn {}", t); return 53; }
    checks += 3;
    // fallible callee: status slot + movsxd, Try_op consumes
    let fsig_g = sig("gf", 1000, vec![], true);
    let t = run_mod(&caller, vec![fsig_g], vec![
        call_inst(Some("r"), "gf", vec![]),
        inst(Body::Try_op { dst: String::from("r2"), src: String::from("r") }),
        inst(Body::Return(Some(reg("r2"))))], &opts);
    if !contains(&t, "    call sa_f_gf\n")
        || !contains(&t, "    movsxd rax, eax\n")
        || !contains(&t, "try_ok") { eprintln!("call_fallible {}", t); return 54; }
    checks += 3;
    // F64 callee: xmm0 -> rax
    let dsig = sig_kind("gd", 1000, FuncKind::Normal, PrimType::F64, false);
    let t = run_mod(&caller, vec![dsig], vec![
        call_inst(Some("r"), "gd", vec![]),
        inst(Body::Return(Some(reg("r"))))], &opts);
    if !contains(&t, "    movq rax, xmm0\n") { eprintln!("call_f64 {}", t); return 55; }
    checks += 1;
    // ---- modify inline: undeclared slow -> sa_f_ocaml_modify_slow ----
    let mcaller = sig("mf", 0, vec![param("st", PrimType::Ptr),
        param("slot", PrimType::Ptr), param("val", PrimType::I64)], false);
    let mod_args = vec![arg(reg("st")), arg(reg("slot")), arg(reg("val"))];
    let mut omod = emit_opts_default(); omod.modify_inline = true;
    let t = run_mod(&mcaller, vec![], vec![
        call_inst(None, "ocaml_modify_st", mod_args.clone()),
        inst(Body::Return(None))], &omod);
    if !contains(&t, "    mov [rsi], rdx\n")
        || !contains(&t, "    test rdx, 1\n")
        || !contains(&t, "    call sa_f_ocaml_modify_slow\n")
        || contains(&t, "    call ocaml_modify_st\n") {
        eprintln!("modify_inline {}", t); return 56;
    }
    checks += 4;
    // declared @extern slow -> bare foreign name
    let slow_ext = sig_kind("ocaml_modify_slow", 1000,
        FuncKind::External, PrimType::I64, false);
    let t = run_mod(&mcaller, vec![slow_ext], vec![
        call_inst(None, "ocaml_modify_st", mod_args.clone()),
        inst(Body::Return(None))], &omod);
    if !contains(&t, "    call ocaml_modify_slow\n")
        || contains(&t, "sa_f_ocaml_modify_slow") {
        eprintln!("modify_slow_ext {}", t); return 57;
    }
    checks += 2;
    // modify_inline off -> plain call
    let t = run_mod(&mcaller, vec![], vec![
        call_inst(None, "ocaml_modify_st", mod_args.clone()),
        inst(Body::Return(None))], &opts);
    if !contains(&t, "    call ocaml_modify_st\n")
        || contains(&t, "    mov [rsi], rdx\n") {
        eprintln!("modify_off {}", t); return 58;
    }
    checks += 2;
    // ---- alloc_st inline (All) + census ----
    let acaller = sig("af2", 0, vec![param("st", PrimType::Ptr)], false);
    let alloc_args = vec![arg(reg("st")), arg(Value::Imm(3)),
        arg(Value::Imm(5)), arg(Value::Imm(0))];
    let mut oall = emit_opts_default(); oall.alloc_st_mode = AllocStMode::All;
    alloc_st_census_reset(); set_alloc_st_census_on(true);
    let t = run_mod(&acaller, vec![], vec![
        call_inst(Some("p"), "ocaml_alloc_st", alloc_args.clone()),
        inst(Body::Return(Some(reg("p"))))], &oall);
    if !contains(&t, "    cmp qword ptr [rdi+232], 0\n")
        || !contains(&t, "    mov r9d, 3077\n")
        || !contains(&t, "alloc_st_slow")
        || !contains(&t, "    call ocaml_alloc_st\n") {
        eprintln!("alloc_st_all {}", t); return 59;
    }
    checks += 4;
    if alloc_st_census_get(0) != 1 || alloc_st_census_get(1) != 1
        || alloc_st_census_get(2) != 0 || alloc_st_census_get(3) != 0 {
        eprintln!("census all"); return 60;
    }
    checks += 4;
    // alloc_st Off: plain call, census eligible only
    alloc_st_census_reset();
    let t = run_mod(&acaller, vec![], vec![
        call_inst(Some("p"), "ocaml_alloc_st", alloc_args.clone()),
        inst(Body::Return(Some(reg("p"))))], &opts);
    if !contains(&t, "    call ocaml_alloc_st\n")
        || contains(&t, "alloc_st_slow") { eprintln!("alloc_st_off {}", t); return 61; }
    checks += 2;
    if alloc_st_census_get(0) != 1 || alloc_st_census_get(1) != 0 {
        eprintln!("census off"); return 62;
    }
    checks += 2;
    // alloc_st Hot small: selected=Small census[3]
    let mut ohot = emit_opts_default(); ohot.alloc_st_mode = AllocStMode::Hot;
    alloc_st_census_reset();
    let t = run_mod(&acaller, vec![], vec![
        call_inst(Some("p"), "ocaml_alloc_st", alloc_args.clone()),
        inst(Body::Return(Some(reg("p"))))], &ohot);
    if !contains(&t, "alloc_st_slow") || alloc_st_census_get(3) != 1
        || alloc_st_census_get(2) != 0 { eprintln!("alloc_st_hot {}", t); return 63; }
    checks += 3;
    // alloc_st Loop: call inside back-edge interval, census[2]
    let mut oloop = emit_opts_default(); oloop.alloc_st_mode = AllocStMode::Loop;
    alloc_st_census_reset();
    let t = run_mod(&acaller, vec![], vec![
        inst(Body::Label(String::from("L"))),
        call_inst(Some("p"), "ocaml_alloc_st", alloc_args.clone()),
        inst(Body::Br { cond: String::from("p"),
            then_label: String::from("L"), else_label: String::from("done") }),
        inst(Body::Label(String::from("done"))),
        inst(Body::Return(Some(reg("p"))))], &oloop);
    if !contains(&t, "alloc_st_slow") || alloc_st_census_get(2) != 1 {
        eprintln!("alloc_st_loop {} census2={}", t, alloc_st_census_get(2));
        return 64;
    }
    checks += 2;
    set_alloc_st_census_on(false); alloc_st_census_reset();
    // alloc_st bad shape (tag 251) under All -> plain call
    let bad_args = vec![arg(reg("st")), arg(Value::Imm(3)),
        arg(Value::Imm(251)), arg(Value::Imm(0))];
    let t = run_mod(&acaller, vec![], vec![
        call_inst(Some("p"), "ocaml_alloc_st", bad_args),
        inst(Body::Return(Some(reg("p"))))], &oall);
    if !contains(&t, "    call ocaml_alloc_st\n")
        || contains(&t, "alloc_st_slow") { eprintln!("alloc_st_bad {}", t); return 65; }
    checks += 2;
    // alloc_st fallible callee under All -> plain fallible call
    let alloc_fall = sig("ocaml_alloc_st", 1000, vec![], true);
    let t = run_mod(&acaller, vec![alloc_fall], vec![
        call_inst(Some("p"), "ocaml_alloc_st", alloc_args.clone()),
        inst(Body::Return(Some(reg("p"))))], &oall);
    if !contains(&t, "    call sa_f_ocaml_alloc_st\n")
        || !contains(&t, "    movsxd rax, eax\n")
        || contains(&t, "alloc_st_slow") { eprintln!("alloc_st_fall {}", t); return 66; }
    checks += 3;
    // ---- Call_indirect stack args + cleanup ----
    let icaller = sig("icf", 0, vec![param("fp", PrimType::Ptr)], false);
    let mut args8: Vec<CallArg> = Vec::new();
    let mut ai: i64 = 1;
    while ai <= 8 { args8.push(arg(Value::Imm(ai))); ai += 1; }
    let t = run_mod(&icaller, vec![], vec![
        inst(Body::Call_indirect { dst: Some(String::from("r")),
            fn_: reg("fp"), args: args8, carried_sig: None }),
        inst(Body::Return(Some(reg("r"))))], &opts);
    if !contains(&t, "    push 8\n") || !contains(&t, "    add rsp, 16\n")
        || !contains(&t, "    call ") { eprintln!("call_indirect8 {}", t); return 67; }
    checks += 3;
    let mut args7: Vec<CallArg> = Vec::new();
    let mut ai: i64 = 1;
    while ai <= 7 { args7.push(arg(Value::Imm(ai))); ai += 1; }
    let t = run_mod(&icaller, vec![], vec![
        inst(Body::Call_indirect { dst: Some(String::from("r")),
            fn_: reg("fp"), args: args7, carried_sig: None }),
        inst(Body::Return(Some(reg("r"))))], &odyn);
    if !contains(&t, "    sub rsp, 8\n") || !contains(&t, "    add rsp, 16\n") {
        eprintln!("call_indirect7dyn {}", t); return 68;
    }
    checks += 2;
    // ---- Op arm (unfused) ----
    let t = run1("opadd", vec![param("x", PrimType::I64)], vec![
        op_inst("y", OpKind::Op_add, reg("x"), Some(Value::Imm(3))),
        inst(Body::Return(Some(reg("y"))))], &opts);
    if !contains(&t, "    add rax, 3\n") { eprintln!("op_add {}", t); return 69; }
    checks += 1;
    let t = run1("opdiv", vec![param("x", PrimType::I64)], vec![
        op_inst("y", OpKind::Op_sdiv, reg("x"), Some(Value::Imm(3))),
        inst(Body::Return(Some(reg("y"))))], &opts);
    if !contains(&t, "idiv") { eprintln!("op_sdiv {}", t); return 70; }
    checks += 1;
    let t = run1("opfadd", vec![param("x", PrimType::F64)], vec![
        op_inst("y", OpKind::Op_fadd, reg("x"), Some(reg("x"))),
        inst(Body::Return(Some(reg("y"))))], &opts);
    if !contains(&t, "addsd") { eprintln!("op_fadd {}", t); return 71; }
    checks += 1;
    // ---- Panic arms ----
    panic_stubs_reset();
    let mut opan = emit_opts_default(); opan.imm32_mov_on = true;
    let t = run1("pan1", vec![], vec![
        inst(Body::Panic(Value::Imm(5)))], &opan);
    if !contains(&t, "    jmp sa_pk_133\n") { eprintln!("panic_stub {}", t); return 72; }
    checks += 1;
    let sts = panic_stubs_list();
    if sts.len() != 1 || sts[0] != 133 { eprintln!("panic_stubs_list"); return 73; }
    checks += 2;
    let tail = emit_panic_stubs(false);
    if !contains(&tail, "sa_pk_133:\n    mov edi, 133\n    mov eax, 231\n")
        || panic_stubs_list().len() != 0 { eprintln!("panic_tail {}", tail); return 74; }
    checks += 2;
    // object mode tail: COMDAT section per stub
    let t = run1("pan2", vec![], vec![
        inst(Body::Panic(Value::Imm_u(5)))], &opan);
    let tail = emit_panic_stubs(true);
    if !contains(&t, "    jmp sa_pk_133\n")
        || !contains(&tail, ".pushsection .text.sa_pk_133")
        || !contains(&tail, "comdat")
        || !contains(&tail, "    .popsection\n") {
        eprintln!("panic_obj {}", tail); return 75;
    }
    checks += 4;
    // imm32 on, stub off: inline status
    let mut opan2 = emit_opts_default();
    opan2.imm32_mov_on = true; opan2.panic_stub_on = false;
    let t = run1("pan3", vec![], vec![
        inst(Body::Panic(Value::Imm(5)))], &opan2);
    if !contains(&t, "    mov edi, 133\n") || contains(&t, "sa_pk_") {
        eprintln!("panic_imm32 {}", t); return 76;
    }
    checks += 2;
    // imm32 off: generic arm; reg code under imm32: generic arm
    let t = run1("pan4", vec![], vec![
        inst(Body::Panic(Value::Imm(5)))], &opts);
    if !contains(&t, "    and eax, 127\n") || contains(&t, "sa_pk_") {
        eprintln!("panic_generic {}", t); return 77;
    }
    checks += 2;
    let t = run1("pan5", vec![param("c", PrimType::I64)], vec![
        inst(Body::Panic(reg("c")))], &opan);
    if !contains(&t, "    and eax, 127\n") || contains(&t, "sa_pk_") {
        eprintln!("panic_reg {}", t); return 78;
    }
    checks += 2;
    // ---- Release provenance ----
    let free = "    call .Lsa_heap_free_root\n";
    // heap root released once -> free
    let t = run1("rel1", vec![], vec![
        alloc_inst("p", Value::Imm(32), false, false, false),
        inst(Body::Release(String::from("p"))),
        inst(Body::Return(Some(Value::Imm(0))))], &opts);
    if count_occ(&t, free) != 1 { eprintln!("rel_root {}", t); return 79; }
    checks += 1;
    // arena / stack roots -> no free
    let t = run1("rel2", vec![], vec![
        alloc_inst("p", Value::Imm(32), false, true, false),
        inst(Body::Release(String::from("p"))),
        inst(Body::Return(Some(Value::Imm(0))))], &opts);
    if contains(&t, free) { eprintln!("rel_arena {}", t); return 80; }
    checks += 1;
    let t = run1("rel3", vec![], vec![
        alloc_inst("buf", Value::Imm(32), true, false, false),
        inst(Body::Release(String::from("buf"))),
        inst(Body::Return(Some(Value::Imm(0))))], &opts);
    if contains(&t, free) { eprintln!("rel_stack {}", t); return 81; }
    checks += 1;
    // assign alias -> no free
    let t = run1("rel4", vec![], vec![
        alloc_inst("p", Value::Imm(32), false, false, false),
        inst(Body::Assign { dst: String::from("q"), src: reg("p") }),
        inst(Body::Release(String::from("q"))),
        inst(Body::Return(Some(Value::Imm(0))))], &opts);
    if contains(&t, free) { eprintln!("rel_alias {}", t); return 82; }
    checks += 1;
    // double release of root -> pruned, no free at all
    let t = run1("rel5", vec![], vec![
        alloc_inst("p", Value::Imm(32), false, false, false),
        inst(Body::Release(String::from("p"))),
        inst(Body::Release(String::from("p"))),
        inst(Body::Return(Some(Value::Imm(0))))], &opts);
    if contains(&t, free) { eprintln!("rel_double {}", t); return 83; }
    checks += 1;
    // home-slot: buf stored into home, loaded, released -> free once
    let home_insts = vec![
        alloc_inst("home", Value::Imm(16), false, false, false),
        alloc_inst("buf", Value::Imm(32), false, false, false),
        inst(Body::Store { base: String::from("home"), offset: 0,
            value: reg("buf"), ty: Some(PrimType::Ptr), move_: false }),
        inst(Body::Load { dst: String::from("v"),
            base: String::from("home"), offset: 0,
            ty: PrimType::Ptr, is_take: false }),
        inst(Body::Release(String::from("v"))),
        inst(Body::Return(Some(Value::Imm(0))))];
    let t = run1("rel6", vec![], home_insts.clone(), &opts);
    if count_occ(&t, free) != 1 { eprintln!("rel_home {}", t); return 84; }
    checks += 1;
    // alias group released twice (buf + v) -> whole group pruned
    let mut gi = home_insts.clone();
    gi.insert(5, inst(Body::Release(String::from("buf"))));
    let t = run1("rel7", vec![], gi, &opts);
    if contains(&t, free) { eprintln!("rel_group2 {}", t); return 85; }
    checks += 1;
    // escaped home (passed to call) -> load loses provenance
    let hcaller = sig("rel8", 0, vec![], false);
    let t = run_mod(&hcaller, vec![gsig.clone()], vec![
        alloc_inst("home", Value::Imm(16), false, false, false),
        alloc_inst("buf", Value::Imm(32), false, false, false),
        inst(Body::Store { base: String::from("home"), offset: 0,
            value: reg("buf"), ty: Some(PrimType::Ptr), move_: false }),
        call_inst(None, "g", vec![arg(reg("home"))]),
        inst(Body::Load { dst: String::from("v"),
            base: String::from("home"), offset: 0,
            ty: PrimType::Ptr, is_take: false }),
        inst(Body::Release(String::from("v"))),
        inst(Body::Return(Some(Value::Imm(0))))], &opts);
    if contains(&t, free) { eprintln!("rel_escaped {}", t); return 86; }
    checks += 1;
    // only 0 stored -> ungrounded, no free
    let t = run1("rel9", vec![], vec![
        alloc_inst("home", Value::Imm(16), false, false, false),
        alloc_inst("buf", Value::Imm(32), false, false, false),
        inst(Body::Store { base: String::from("home"), offset: 0,
            value: Value::Imm(0), ty: Some(PrimType::Ptr), move_: false }),
        inst(Body::Load { dst: String::from("v"),
            base: String::from("home"), offset: 0,
            ty: PrimType::Ptr, is_take: false }),
        inst(Body::Release(String::from("v"))),
        inst(Body::Release(String::from("buf"))),
        inst(Body::Return(Some(Value::Imm(0))))], &opts);
    if count_occ(&t, free) != 1 { eprintln!("rel_zero {}", t); return 87; }
    checks += 1;
    // narrow overlapping store disqualifies the slot
    let t = run1("rel10", vec![], vec![
        alloc_inst("home", Value::Imm(16), false, false, false),
        alloc_inst("buf", Value::Imm(32), false, false, false),
        inst(Body::Store { base: String::from("home"), offset: 0,
            value: reg("buf"), ty: Some(PrimType::Ptr), move_: false }),
        inst(Body::Store { base: String::from("home"), offset: 4,
            value: Value::Imm(1), ty: Some(PrimType::I32), move_: false }),
        inst(Body::Load { dst: String::from("v"),
            base: String::from("home"), offset: 0,
            ty: PrimType::Ptr, is_take: false }),
        inst(Body::Release(String::from("v"))),
        inst(Body::Return(Some(Value::Imm(0))))], &opts);
    if contains(&t, free) { eprintln!("rel_narrow {}", t); return 88; }
    checks += 1;
    // ---- Sa_regalloc.areas global write ----
    let t = run1("area1", vec![], vec![
        alloc_inst("buf", Value::Imm(100), true, false, false),
        inst(Body::Return(Some(reg("buf"))))], &opts);
    let areas = sa_regalloc_areas();
    let mut area_ok = false;
    let mut aidx: usize = 0;
    while aidx < areas.len() {
        if areas[aidx].1 == 112 { area_ok = true; }
        aidx += 1;
    }
    if !area_ok { eprintln!("areas {:?}", areas); return 89; }
    checks += 1;
    let t = run1("area2", vec![param("x", PrimType::I64)], vec![
        inst(Body::Return(Some(reg("x"))))], &opts);
    if sa_regalloc_areas().len() != 0 { eprintln!("areas empty"); return 90; }
    checks += 1;
