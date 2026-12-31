(* Oracle dump mirroring parts/19_main_probe.rtfrag dump() exactly.
   Built from verbatim copies of sart-wt/lib (see diff_check.py). *)
open Syntax
open Sa_types

let vtext = function
  | Reg r -> r
  | Const_ref c -> "&" ^ c
  | Imm n -> Int64.to_string n
  | Imm_u n -> Int64.to_string n ^ "u"
  | Float_lit _ -> "float"
  | Text_lit t -> "text:" ^ t

let otext = function Some v -> vtext v | None -> "-"
let tytext = function Some t -> prim_type_name t | None -> "-"
let argtext args = String.concat "," (List.map (fun a -> vtext a.aval) args)
let opt_str = function Some s -> s | None -> "-"

let body_text = function
  | Alloc { dst; size; stack; arena; nozero } ->
      Printf.sprintf "alloc %s %s stack=%b arena=%b nozero=%b"
        dst (vtext size) stack arena nozero
  | Load { dst; base; offset; ty; is_take } ->
      Printf.sprintf "load %s %s+%Ld %s take=%b" dst base offset
        (prim_type_name ty) is_take
  | Store { base; offset; value; ty; move } ->
      Printf.sprintf "store %s+%Ld %s %s move=%b" base offset
        (vtext value) (tytext ty) move
  | Atomic_load { dst; base; offset; ty; ordering } ->
      Printf.sprintf "atomic_load %s %s+%Ld %s %s" dst base offset
        (prim_type_name ty) (ordering_name ordering)
  | Atomic_store { base; offset; value; ordering; ty; move } ->
      Printf.sprintf "atomic_store %s+%Ld %s %s %s move=%b" base offset
        (vtext value) (ordering_name ordering) (tytext ty) move
  | Cmpxchg { dst; ok; base; offset; expected; new_value; ty;
              succ_ordering; fail_ordering } ->
      Printf.sprintf "cmpxchg %s ok=%s %s+%Ld %s %s %s succ=%s fail=%s"
        dst (opt_str ok) base offset (vtext expected) (vtext new_value)
        (tytext ty)
        (match succ_ordering with Some o -> ordering_name o | None -> "-")
        (match fail_ordering with Some o -> ordering_name o | None -> "-")
  | Atomic_rmw { dst; base; offset; value; rmw_op; ordering; ty } ->
      Printf.sprintf "atomic_rmw %s %s+%Ld %s %s %s %s" dst base offset
        (vtext value) (rmw_name rmw_op) (ordering_name ordering)
        (tytext ty)
  | Fence o ->
      "fence " ^ (match o with Some x -> ordering_name x | None -> "-")
  | Borrow { dst; src; mut } ->
      Printf.sprintf "borrow %s %s mut=%b" dst src mut
  | Move_inst r -> "move " ^ r
  | Release r -> "release " ^ r
  | Assign { dst; src } -> Printf.sprintf "assign %s = %s" dst (vtext src)
  | Op { dst; op; a; b; c; target_ty } ->
      Printf.sprintf "op %s = %s %s %s %s ty=%s" dst (op_kind_name op)
        (vtext a) (otext b) (otext c) (tytext target_ty)
  | Ptr_add { dst; base; off } ->
      Printf.sprintf "ptr_add %s %s %s" dst base (vtext off)
  | Jmp l -> "jmp " ^ l
  | Br { cond; then_label; else_label } ->
      Printf.sprintf "br %s %s %s" cond then_label else_label
  | Br_null { reg; null_label; notnull_label } ->
      Printf.sprintf "br_null %s %s %s" reg null_label notnull_label
  | Call { dst; func; args } ->
      Printf.sprintf "call %s @%s(%s)" (opt_str dst) func (argtext args)
  | Call_indirect { dst; fn; args; carried_sig } ->
      Printf.sprintf "call_indirect %s %s(%s) sig=%s" (opt_str dst)
        (vtext fn) (argtext args) (opt_str carried_sig)
  | Try_op { dst; src } -> Printf.sprintf "try_op %s %s" dst src
  | Try_bare src -> "try_bare " ^ src
  | Early_return -> "early_return"
  | Panic v -> "panic " ^ vtext v
  | Panic_msg { code; msg; len } ->
      Printf.sprintf "panic_msg %s %s %s" (vtext code) (otext msg)
        (otext len)
  | Return v -> "return " ^ otext v
  | Raw_cast { dst; src } -> Printf.sprintf "raw_cast %s %s" dst src
  | Assume_safe { dst; src } ->
      Printf.sprintf "assume_safe %s %s" dst src
  | Assume_borrow { dst; src; mut } ->
      Printf.sprintf "assume_borrow %s %s mut=%b" dst src mut
  | Assume_cap { cap; source } ->
      Printf.sprintf "assume_cap %s %s" cap source
  | Assert_cap { cap } -> "assert_cap " ^ cap
  | Register_contract { id; kind; line } ->
      Printf.sprintf "register_contract %s %s %d" id kind line
  | Assume_pred { reg; op; bound; source } ->
      Printf.sprintf "assume_pred %s %s %s %s" reg op (vtext bound) source
  | Assert_pred { reg; op; bound } ->
      Printf.sprintf "assert_pred %s %s %s" reg op (vtext bound)
  | Handle_fails { mask; source } ->
      Printf.sprintf "handle_fails %d %s" mask source
  | Transfer { container; value_reg } ->
      Printf.sprintf "transfer %s %s" container value_reg
  | Memcpy { dst; src; n } ->
      Printf.sprintf "memcpy %s %s %s" (vtext dst) (vtext src) (vtext n)
  | Memset { dst; val_byte; n } ->
      Printf.sprintf "memset %s %s %s" (vtext dst) (vtext val_byte)
        (vtext n)
  | Memmove { dst; src; n } ->
      Printf.sprintf "memmove %s %s %s" (vtext dst) (vtext src) (vtext n)
  | Va_op { what; operands } ->
      "va_op " ^ what
      ^ String.concat "" (List.map (fun o -> " " ^ o) operands)
  | Rdtsc d -> "rdtsc " ^ d
  | Label l -> "label " ^ l
  | Native t -> "native " ^ t

let join = String.concat ","

let dump_dce tag m =
  List.iter
    (fun mode ->
       let r = Dce.analyze m mode in
       let dead_sigs =
         List.filter (fun s -> Hashtbl.mem r.Dce.dead_fids s.fid) m.sigs in
       let dead_const_names =
         List.filter_map
           (fun c ->
              if Hashtbl.mem r.Dce.dead_consts c.cname then Some c.cname
              else None)
           m.consts in
       Printf.printf
         "DCE %s %s live=%d dead=%d dead_insts=%d dead_consts=%d \
          dead_fids=[%s] dead_names=[%s] dead_const_names=[%s]\n"
         tag (Dce.mode_name mode) r.Dce.live_funcs r.Dce.dead_funcs
         r.Dce.dead_insts r.Dce.dead_const_count
         (join (List.map (fun s -> string_of_int s.fid) dead_sigs))
         (join (List.map (fun s -> s.fname) dead_sigs))
         (join dead_const_names))
    [ Dce.Off; Dce.Std; Dce.Full ]

let dump_constprop tag m =
  List.iter
    (fun s ->
       if has_body s then begin
         let (lo, hi) = func_range m s in
         let ty_map =
           List.map (fun p -> (p.pname, p.pty)) s.params
           @ [ ("a", U32); ("g", I32); ("u", U8) ] in
         let ty_of_reg r =
           match List.assoc_opt r ty_map with Some t -> t | None -> I64 in
         let (a, lo', hi', stats, removed, removed_br) =
           Constprop_asm.transform ~params:s.params
             ~return_fallible:s.return_fallible ~ty_of_reg
             ~enabled:true m.insts lo hi in
         let changed = a != m.insts in
         Printf.printf
           "CP %s %s changed=%b lo=%d hi=%d folded=%d replaced=%d \
            branches=%d removed=[%s] removed_br=[%s]\n"
           tag s.fname changed lo' hi' stats.Constprop_asm.folded
           stats.Constprop_asm.replaced stats.Constprop_asm.branches
           (join (List.rev removed)) (join (List.rev removed_br));
         if changed then
           Array.iteri
             (fun i inst ->
                Printf.printf "CPBODY %s %s %d %s\n" tag s.fname i
                  (body_text inst.body))
             a;
         let (a2, lo2, hi2, stats2, _, _) =
           Constprop_asm.transform ~params:s.params
             ~return_fallible:s.return_fallible ~ty_of_reg
             ~enabled:false m.insts lo hi in
         Printf.printf "CPOFF %s %s changed=%b lo=%d hi=%d folded=%d\n"
           tag s.fname (a2 != m.insts) lo2 hi2 stats2.Constprop_asm.folded
       end)
    m.sigs

let dump_inline tag m =
  let plan = Inline_asm.prepare m in
  let recursive =
    Hashtbl.fold (fun n () acc -> n :: acc) plan.Inline_asm.recursive []
    |> List.sort compare in
  Printf.printf
    "PLAN %s counting=%b depth2=%b max_body=%d max_added=%d max_inner=%d \
     single=%b multi=%b fallible=%b exported=%b indirect=%b \
     recursive=[%s] profile=[%s]\n"
    tag plan.Inline_asm.counting plan.Inline_asm.depth2
    plan.Inline_asm.max_body plan.Inline_asm.max_added
    plan.Inline_asm.max_inner plan.Inline_asm.single_call
    plan.Inline_asm.multi_call plan.Inline_asm.fallible
    plan.Inline_asm.exported plan.Inline_asm.indirect
    (join recursive) (String.trim (Inline_asm.profile_line plan));
  List.iter
    (fun s ->
       match Inline_asm.inlineable plan s.fname with
       | (Some (callee, inners, has_try), _) ->
           Printf.printf
             "VERDICT %s %s ok callee=%s inners=[%s] has_try=%b \
              stack_bytes=%d\n"
             tag s.fname callee.fname (join inners) has_try
             (Inline_asm.stack_bytes_of plan s)
       | (None, reason) ->
           Printf.printf "VERDICT %s %s reject %s stack_bytes=%d\n"
             tag s.fname (opt_str reason)
             (Inline_asm.stack_bytes_of plan s))
    m.sigs;
  (match Inline_asm.inlineable plan "no_such_fn" with
   | (_, reason) ->
       Printf.printf "VERDICT %s no_such_fn reject %s\n" tag
         (opt_str reason));
  let allowed =
    Array.fold_left
      (fun acc inst ->
         if Inline_asm.body_allowed inst.body then acc + 1 else acc)
      0 m.insts in
  Printf.printf "BODYALLOWED %s %d/%d\n" tag allowed
    (Array.length m.insts)

let dump_eval () =
  let ops =
    [ Op_add; Op_sub; Op_mul; Op_and; Op_or; Op_xor; Op_neg; Op_not;
      Op_shl; Op_lshr; Op_ashr; Op_shr; Op_sdiv; Op_div; Op_udiv;
      Op_srem; Op_rem; Op_urem; Op_eq; Op_ne; Op_slt; Op_sle; Op_sgt;
      Op_sge; Op_ult; Op_ule; Op_ugt; Op_uge; Op_gt; Op_lt; Op_trunc;
      Op_zext; Op_sext; Op_bitcast; Op_ctsel; Op_fadd ] in
  let lhs_tys = [ I64; I32; U32; U8; F64 ] in
  let a_vals =
    [ 0L; 1L; -1L; 511L; Int64.min_int; Int64.max_int; 4294967295L;
      -128L ] in
  let b_vals = [ None; Some 0L; Some 1L; Some (-1L); Some 63L; Some 64L ] in
  let targets = [ None; Some I8; Some I32; Some U32; Some F64 ] in
  List.iter
    (fun op ->
       List.iter
         (fun lhs_ty ->
            List.iter
              (fun a ->
                 List.iter
                   (fun b ->
                      List.iter
                        (fun target ->
                           let r =
                             Constprop_asm.eval_op ~lhs_ty op a b
                               (Some 777L) target in
                           Printf.printf "EVAL %s %s %Ld %s %s = %s\n"
                             (op_kind_name op) (prim_type_name lhs_ty) a
                             (match b with
                              | Some v -> Int64.to_string v
                              | None -> "-")
                             (tytext target)
                             (match r with
                              | Some v -> Int64.to_string v
                              | None -> "none"))
                        targets)
                   b_vals)
              a_vals)
         lhs_tys)
    ops;
  List.iter
    (fun c ->
       let r =
         Constprop_asm.eval_op ~lhs_ty:I64 Op_ctsel 0L (Some 111L) c None in
       Printf.printf "EVALCTSEL c=%s = %s\n"
         (match c with Some v -> Int64.to_string v | None -> "-")
         (match r with Some v -> Int64.to_string v | None -> "none"))
    [ None; Some 0L; Some (-5L) ];
  List.iter
    (fun bits ->
       Printf.printf "MASK %d %Ld %Ld\n" bits
         (Constprop_asm.mask_of_bits bits)
         (Constprop_asm.sign_extend bits 511L))
    [ 0; 1; 8; 32; 63; 64 ]

let mk_sig fid fname fkind return_ty entry =
  { fid; fname; params = []; fkind; return_cap = None; return_ty;
    return_nominal = None; return_fallible = false; fails_declared = None;
    entry; is_variadic = false; ignored = false; should_panic = false }

let mk_inst body raw_text origin_file =
  { body; source_line = 0; expanded_line = 0; upstream = None;
    origin_file; raw_text; from_macro = false }

let synthetic_module () =
  let sigs = ref [] and insts = ref [] in
  let add fid name kind ret bodies raw origin =
    let entry = List.length !insts in
    sigs := !sigs @ [ mk_sig fid name kind ret entry ];
    List.iter (fun b -> insts := !insts @ [ mk_inst b raw origin ]) bodies
  in
  add 0 "main" Normal I64
    [ Label "L_M"; Native "call sa_f_native_kept";
      Assign { dst = "p"; src = Const_ref "LIVE_C" };
      Return (Some (Imm 0L)) ]
    "x = raw_kept" "user.sa";
  add 1 "native_kept" Normal I64 [ Return (Some (Imm 1L)) ] "" "user.sa";
  add 2 "raw_kept" Normal I64 [ Return (Some (Imm 2L)) ] ""
    "x/sa_std/lib.sa";
  add 3 "bytes_kept" Normal I64 [ Return (Some (Imm 3L)) ] "" "user.sa";
  add 4 "std_dead" Normal I64 [ Return (Some (Imm 4L)) ] ""
    "x/sa_std/lib.sa";
  add 5 "user_dead" Normal I64 [ Return (Some (Imm 5L)) ] "" "user.sa";
  add 6 "ffi_root" Ffi_wrapper I64 [ Return (Some (Imm 6L)) ] ""
    "x/sa_std/lib.sa";
  add 7 "gpu_root" Gpu I64 [ Return (Some (Imm 7L)) ] "" "x/sa_std/lib.sa";
  add 8 "dup" Normal I64 [ Return (Some (Imm 8L)) ] "" "user.sa";
  add 9 "dup" Normal I64 [ Return (Some (Imm 9L)) ] "" "user.sa";
  add 10 "ocaml_alloc_st" Normal I64 [ Return (Some (Imm 0L)) ] ""
    "user.sa";
  add 11 "__sla_deepcopy_T" Normal I64 [ Return (Some (Imm 0L)) ] ""
    "user.sa";
  let entry = List.length !insts in
  sigs :=
    !sigs
    @ [ { (mk_sig 12 "variadic_fn" Normal I64 entry) with
          is_variadic = true } ];
  insts := !insts @ [ mk_inst (Return (Some (Imm 0L))) "" "user.sa" ];
  let entry = List.length !insts in
  sigs :=
    !sigs
    @ [ { (mk_sig 13 "v128_fn" Normal V128 entry) with
          params =
            [ { pname = "v"; pty = V128; pcap = By_value;
                pnominal = None } ] } ];
  insts := !insts @ [ mk_inst (Return (Some (Reg "v"))) "" "user.sa" ];
  add 14 "stacky" Normal I64
    [ Alloc { dst = "buf"; size = Imm 100L; stack = true; arena = false;
              nozero = false };
      Alloc { dst = "buf"; size = Imm 33L; stack = true; arena = false;
              nozero = false };
      Alloc { dst = "buf2"; size = Imm 16L; stack = true; arena = false;
              nozero = false };
      Return (Some (Imm 0L)) ]
    "" "user.sa";
  add 15 "try_bad" Normal I64
    [ Try_op { dst = "t"; src = "q" }; Return (Some (Reg "t")) ]
    "" "user.sa";
  let entry = List.length !insts in
  sigs :=
    !sigs
    @ [ { (mk_sig 16 "fallible_fn" Normal I64 entry) with
          return_fallible = true } ];
  insts := !insts @ [ mk_inst (Return (Some (Imm 1L))) "" "user.sa" ];
  add 17 "try_wrap" Normal I64
    [ Call { dst = Some "r"; func = "fallible_fn"; args = [] };
      Try_op { dst = "t"; src = "r" }; Return (Some (Reg "t")) ]
    "" "user.sa";
  add 19 "inner_i32" Normal I32 [ Return (Some (Imm 3L)) ] "" "user.sa";
  add 20 "pass_bad" Normal I64
    [ Call { dst = Some "r"; func = "inner_i32"; args = [] };
      Return (Some (Reg "r")) ]
    "" "user.sa";
  let entry = List.length !insts in
  sigs := !sigs @ [ mk_sig 18 "empty_fn" Normal I64 entry ];
  let mk_const cname cbytes =
    { cname; literal_text = ""; ckind = Utf8; cbytes;
      crepeat_count = None; crepeat_byte = None; vtable_slots = [];
      const_source_line = 0; const_expanded_line = 0 } in
  { sigs = !sigs;
    consts =
      [ mk_const "LIVE_C" "see bytes_kept end";
        mk_const "DEAD_C" "nothing" ];
    insts = Array.of_list !insts }

let read_file path =
  let ic = open_in_bin path in
  let n = in_channel_length ic in
  let s = really_input_string ic n in
  close_in ic;
  s

let () =
  List.iter
    (fun s ->
       Printf.printf "MODE %s = %s\n" s
         (match Dce.mode_of_string s with
          | Some m -> Dce.mode_name m
          | None -> "none"))
    [ "off"; "no"; "0"; "none"; "std"; "full"; "1"; "all"; "bogus"; "" ];
  Printf.printf "CPENABLED %b\n" (Constprop_asm.enabled ());
  Printf.printf "SLACOPY %b %b %b\n"
    (Inline_asm.is_sla_copy_helper "__sla_deepcopy_T")
    (Inline_asm.is_sla_copy_helper "__sla_deepcopy_")
    (Inline_asm.is_sla_copy_helper "plain");
  dump_eval ();
  List.iter
    (fun case ->
       let src = read_file ("cases/" ^ case) in
       let m = Compile.load_source ~filename:case src in
       Printf.printf "CASE %s sigs=%d consts=%d insts=%d\n" case
         (List.length m.sigs) (List.length m.consts)
         (Array.length m.insts);
       dump_dce case m;
       dump_constprop case m;
       dump_inline case m)
    [ "case1.sa"; "case2.sa"; "case3.sa" ];
  let src = read_file "cases/case1.sa" in
  let m = Compile.load_source ~filename:"x/sa_std/case1.sa" src in
  dump_dce "case1_stdorigin" m;
  let lib_src =
    "@a(x: i64) -> i64:\nL_E:\n    return x\n\
     @b(x: i64) -> i64:\nL_E:\n    r = call @a(x)\n    return r\n" in
  let m = Compile.load_source ~filename:"lib.sa" lib_src in
  dump_dce "libunit" m;
  dump_inline "libunit" m;
  let m = synthetic_module () in
  Printf.printf "CASE synthetic sigs=%d consts=%d insts=%d\n"
    (List.length m.sigs) (List.length m.consts) (Array.length m.insts);
  dump_dce "synthetic" m;
  dump_constprop "synthetic" m;
  dump_inline "synthetic" m
