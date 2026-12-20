(* WASM backend, unit 1 (xiaohuoche-wasm branch).
   Direct SA IR -> WebAssembly binary (wasm32, bulk-memory).
   Referee: sci (Zig) src/emit_wasm/{encoder,sections,opcodes}.zig for
   section ids / opcode numbering; sci's build-wasm route itself goes
   LLVM-or-C -> zig cc, ocaml-sci emits the module directly.

   Value model: every SA register is one wasm local.  Integer / ptr /
   blob values are i64 (addresses are i64 values wrapped to i32 at
   memory accesses, so the module stays wasm32 and hosts read pointers
   as BigInt), f32/f64 registers are f32/f64 locals.  Comparisons
   (unit 20: with >= 2 alloc / owning-release sites in reachable
   functions, the alloc/release bodies are emitted once as shared
   helper functions appended after the defined functions and call
   sites shrink to a call; a single site stays inline)
   produce i64 0/1.  Function results follow the same mapping
   (i32/u32/... results are i64; void is no result).

   Assign copies are eliminated before emission (unit 23:
   producer-adjacent single-use assign/raw/assume_safe copies
   rename the producer's dst, self/dead copies drop).
   Control flow: SA labels/jumps are a general CFG.  Emission
   first tries whole-function structured lowering (unit 22:
   single-entry loop headers as block/loop, forward joins as
   blocks, fallthrough); failing that, single-entry loop extents
   become structured region units and the rest dispatch through
   a pc local + br_table over per-unit blocks, so any label
   graph the referee accepted is emitted faithfully.

   Memory: exported "memory".  @const bytes live in active data
   segments from offset 1024; text literals intern after them.
   alloc/stack_alloc use a first-fit free list over 16-byte-header
   blocks ([size][magic/next] before the user pointer), falling back
   to bump allocation from a mutable i64 heap global (memory.grow on
   demand).  The free list is address-ordered: alloc splits an
   oversized block (remainder >= header+16 stays free), release
   coalesces with physically adjacent free neighbours.  Release
   provenance is a must-owning analysis over every definition of the
   register (alloc, assign/try/raw-cast chains, ^ptr and
   must-return-owning call results, call_indirect results, untracked
   extern ptr results); borrowed/interior/load/arena/float
   releases emit nothing, and neither does releasing a register
   whose value escaped (stored to memory, passed by value/move/raw,
   transferred) since ownership then lives with the escape target.  Emitted release still validates heap
   range + header magic + block size before recycling, so
   double-release / const-pointer / stale-alias release are no-ops.
   Fallible functions return multi-value (i64 status, payload);
   a fallible call result register carries a companion status local,
   try propagates (status,payload) in a fallible caller and the bare
   status in a plain caller (asm rax/rdx convention).  @extern functions
   import from module "env".  call_indirect goes through a funcref
   table holding every defined function; vtable const slots store the
   callee's function index as i64.  Unsupported instructions
   (non-empty native asm/va_*/rdtsc/v128 ops, @sys_exit) raise
   Emit_error loudly instead of silently miscompiling; an
   empty-template native escape is a no-op, as in the interpreter
   and the asm backend. *)

open Sa_types
open Syntax

exception Emit_error of string

let error fmt = Printf.ksprintf (fun s -> raise (Emit_error s)) fmt

(* unit 22 loop audit accumulator (SA_WASM_AUDIT): per module
   funcs, segments, back edges, loop headers, single-entry loop
   candidates, candidate segments, candidates needing forward
   structuring (forward branch into the loop interior) *)
let loop_audit = ref (0, 0, 0, 0, 0, 0, 0)

(* unit 23 assign-copy audit accumulator (SA_WASM_AUDIT): assigns,
   reg-src assigns, self assigns, dead-dst assigns, producer-
   adjacent single-use assigns, eligible ones (same wty, no
   release/move of src), other copies (borrow/raw/assume/try),
   eligible producer-adjacent other copies, status copies *)
let copy_audit = ref (0, 0, 0, 0, 0, 0, 0, 0, 0)

(* unit 27 perf audit accumulator (SA_WASM_AUDIT): alloc sites by
   size kind, release sites (total / owning-emitted), producer
   dsts with zero operand uses (dead tee/set), single-use
   producers consumed by the next instruction (stack-forwarding
   candidates), branches whose cond is a single-use compare in
   the same segment (cmp-br fusion candidates) *)
(* indices: 0 alloc_const 1 alloc_reg 2 release 3 release_owning
   4 dead_dst 5 single_adj 6 br 7 br_cmp_single 8 if_br
   9 call 10 load 11 store 12 ptr_add 13 memop (unit 33)
   14 rel_fresh 15 call_defined 16 call_leaf_small 17 mul_const
   18 div_const 19 extern_call 20 tail_call_cand (unit 36)
   21 store_load_fwd 22 load_load_red 23 select_cand
   24 br_const 25 mul_pow2 26 div_pow2 27 cmp_imm_left
   (unit 38) *)
let perf_audit = Array.make 28 0

(* unit 22: raised when a candidate structured region turns out
   not to be structurable; the segments stay dispatch units *)
exception Region_fail

(* ---------- binary encoding ---------- *)

let byte b n = Buffer.add_char b (Char.chr (n land 0xff))

(* unit 96f: small-value fast paths (local indices, counts and
   small constants dominate emission) *)
let rec uleb b (n : int64) =
  if n >= 0L && n < 128L then byte b (Int64.to_int n)
  else begin
    let open Int64 in
    let low = to_int (logand n 0x7fL) in
    let rest = shift_right_logical n 7 in
    if rest = 0L then byte b low
    else begin
      byte b (low lor 0x80);
      uleb b rest
    end
  end

let uleb_int b n =
  if n >= 0 && n < 128 then byte b n
  else if n >= 0 && n < 16384 then begin
    byte b ((n land 0x7f) lor 0x80);
    byte b (n lsr 7)
  end
  else uleb b (Int64.of_int n)

let rec sleb b (n : int64) =
  if n >= -64L && n < 64L then byte b (Int64.to_int n land 0x7f)
  else begin
    let open Int64 in
    let low = to_int (logand n 0x7fL) in
    let rest = shift_right n 7 in
    let sign_bit = low land 0x40 <> 0 in
    if (rest = 0L && not sign_bit) || (rest = -1L && sign_bit)
    then byte b low
    else begin
      byte b (low lor 0x80);
      sleb b rest
    end
  end

let name b s =
  uleb_int b (String.length s);
  Buffer.add_string b s

let section b id payload =
  byte b id;
  uleb_int b (Buffer.length payload);
  Buffer.add_buffer b payload

let vec_len b n = uleb_int b n

(* ---------- wasm types ---------- *)

type wty = WI32 | WI64 | WF32 | WF64

let wty_byte = function WI32 -> 0x7f | WI64 -> 0x7e | WF32 -> 0x7d | WF64 -> 0x7c

let wty_of_prim = function
  | F32 -> WF32
  | F64 -> WF64
  | _ -> WI64

(* unit 168: top-level (was a map closure per signature) *)
let param_wty p = wty_of_prim p.pty

(* unit 185: params wty walk at top level (was List.map
   param_wty per type registration / sig type; order
   verbatim) *)
let rec pw_params_walk acc = function
  | [] -> List.rev acc
  | p :: rest -> pw_params_walk (wty_of_prim p.pty :: acc) rest

let params_wtys params = pw_params_walk [] params

let result_wtys ty = if ty = Void then [] else [ wty_of_prim ty ]

(* fallible sig: multi-value (status, payload); void payload is i64 0 *)
let sig_result_wtys (s : func_sig) =
  if s.return_fallible then
    [ WI64; (if s.return_ty = Void then WI64 else wty_of_prim s.return_ty) ]
  else result_wtys s.return_ty

(* ---------- module layout ---------- *)

type layout = {
  func_index : (string, int) Hashtbl.t;
  sig_of : (string, func_sig) Hashtbl.t;
  const_addr : (string, int) Hashtbl.t;
  text_addr : (string, int) Hashtbl.t;
  texts : (int * string) list;
  heap_base : int;
  memory_pages : int;
  has_table : bool;
  defined : func_sig list; (* reachable only (unit 28 dead elim) *)
  defined_all : func_sig list; (* pre-elim, for the audit line *)
  externs : func_sig list; (* reachable only (unit 17 trim) *)
  intrinsics : func_sig list; (* unit 98e: externs emitted as
     defined wasm bodies instead of env imports *)
  externs_all : func_sig list; (* pre-trim, for the audit line *)
  reachable : (string, bool) Hashtbl.t;
  inline_set : (string, bool) Hashtbl.t; (* unit 88d leaf inline *)
  inline_first : bool array; (* unit 159: first chars of inline
     candidate names; a clear bit proves non-membership, so
     expand's per-call-site scan skips the string hash *)
  (* unit 91b: guarded devirtualization candidates per wasm type:
     address-taken (vtable slot) defined functions, slot order *)
  devirt : (wty list * wty list, (string * int) list) Hashtbl.t;
}

(* unit 185: vtable slot walk at top level (was a List.iter
   closure + for loop per vtable const; byte order and the
   unknown-function error verbatim) *)
let rec cb_vtable_bytes b idx i =
  if i <= 7 then begin
    byte b (idx lsr (8 * i));
    cb_vtable_bytes b idx (i + 1)
  end

let rec cb_vtable_walk lay_index cname b = function
  | [] -> ()
  | (_slot, fname) :: rest ->
      let idx =
        match Hashtbl.find_opt lay_index fname with
        | Some i -> i
        | None ->
            error "vtable const %s references unknown function @%s"
              cname fname
      in
      cb_vtable_bytes b idx 0;
      cb_vtable_walk lay_index cname b rest

let const_bytes lay_index (c : const_decl) : string =
  match c.ckind with
  | Utf8 | Hex | Struct_ -> c.cbytes
  | Repeat ->
      let count = match c.crepeat_count with Some n -> n | None -> 0 in
      let by = match c.crepeat_byte with Some n -> n | None -> 0 in
      String.make count (Char.chr (by land 0xff))
  | VTable ->
      let b = Buffer.create (8 * List.length c.vtable_slots) in
      cb_vtable_walk lay_index c.cname b c.vtable_slots;
      Buffer.contents b

let align_up n a = (n + a - 1) / a * a

(* every Text_lit operand in the module, first-seen order;
   unit 179: walks at top level (was add/add_opt closures +
   Array.iter/List.iter closures per module), first-seen
   order verbatim *)
type ct_state = {
  ct_seen : (string, unit) Hashtbl.t;
  mutable ct_order : string list;
}

let ct_add st = function
  | Text_lit t ->
      if not (Hashtbl.mem st.ct_seen t) then begin
        Hashtbl.add st.ct_seen t ();
        st.ct_order <- t :: st.ct_order
      end
  | _ -> ()

let ct_add_opt st = function Some v -> ct_add st v | None -> ()

let rec ct_args st = function
  | [] -> ()
  | arg :: rest -> ct_add st arg.aval; ct_args st rest

let rec ct_walk st insts i =
  if i < Array.length insts then begin
    (match insts.(i).body with
     | Alloc { size; _ } -> ct_add st size
     | Store { value; _ } -> ct_add st value
     | Atomic_store { value; _ } -> ct_add st value
     | Cmpxchg { expected; new_value; _ } ->
         ct_add st expected; ct_add st new_value
     | Atomic_rmw { value; _ } -> ct_add st value
     | Assign { src; _ } -> ct_add st src
     | Op { a; b; c; _ } ->
         ct_add st a; ct_add_opt st b; ct_add_opt st c
     | Ptr_add { off; _ } -> ct_add st off
     | Call { args; _ } -> ct_args st args
     | Call_indirect { fn; args; _ } -> ct_add st fn; ct_args st args
     | Panic v -> ct_add st v
     | Panic_msg { code; msg; len } ->
         ct_add st code; ct_add_opt st msg; ct_add_opt st len
     | Return v -> ct_add_opt st v
     | Memcpy { dst; src; n } | Memmove { dst; src; n } ->
         ct_add st dst; ct_add st src; ct_add st n
     | Memset { dst; val_byte; n } ->
         ct_add st dst; ct_add st val_byte; ct_add st n
     | _ -> ());
    ct_walk st insts (i + 1)
  end

let collect_texts (m : module_) : string list =
  let st = { ct_seen = Hashtbl.create 16; ct_order = [] } in
  ct_walk st m.insts 0;
  List.rev st.ct_order

(* ---------- dead-function elimination (unit 16) ---------- *)

(* Reachability from roots: main, Test_func/Ffi_wrapper/Gpu defined
   functions (may be entered by the host/test harness), and every
   @const vtable slot (the sanctioned way a function index
   materializes for call_indirect / spawn / coop).  Exported
   functions are roots only when the module has no main (library
   module): sa_std marks its whole library surface @export, and in
   a program module those are link-time symbols, not host entries
   (81_kv_store: 65 of 72 defined functions were @export library
   surface, 42KB for an 878B source).  Edges: direct
   Call targets and call_indirect carried_sig names.  Unreachable
   defined functions emitted a 4-byte unreachable stub in unit 16;
   unit 28 drops them outright (5B each with the function-section
   entry, plus dead-only types): an @import of a sa_std library
   otherwise drags the whole library into the module
   (81_kv_store was 42KB for an 878B source).  Unreachable extern
   imports are trimmed the same way (unit 17): every
   function-index consumer (direct call, vtable const bytes,
   element segment, exports) goes through the layout func_index,
   so filtering both lists before indices are assigned remaps
   everything consistently; vtable slots are roots, so no vtable
   byte ever names a dropped function, and the host Proxy only
   ever sees imports that are actually called. *)
(* Unit 88d leaf inlining: process-level hot paths run under
   Liftoff until tier-up, where a defined-function call per loop
   iteration costs ~2x the inlined body (call20m net-of-hello
   74.5 -> 36.4ms hand-inlined; in-process TurboFan only 0.98x).
   Eligible callees: defined, non-fallible, <= 8 instructions, single call site,
   no calls (leaf, so one level and no recursion), no alloc /
   transfer / try / va / native (provenance and status machinery
   stay call-shaped), no borrowed params or return (an inlined
   assign chain would make a borrowed result look owning and
   emit a real release), no float params or return (param binding
   is a plain assign; int/ptr are all i64 locals).  Call sites
   expand in emit_function with renamed registers/labels;
   reachability does not mark a candidate from a direct Call
   edge (roots and vtable slots still mark it, so an exported or
   address-taken candidate keeps its body).  Corpus sample:
   157 of 278 defined calls are leaf-small. *)
let inline_budget_env name default =
  match Sys.getenv_opt name with
  | Some s -> (try int_of_string s with _ -> default)
  | None -> default

(* unit 93: SA_PROFILE=1 phase timing (stderr, CPU seconds);
   checked once at module init, off by default *)
let profile_on = Sys.getenv_opt "SA_PROFILE" <> None
let profile_last = ref 0.0
let profile_mark name =
  if profile_on then begin
    let now = Sys.time () in
    Printf.eprintf "PROFILE %-16s %8.1fms\n%!" name
      ((now -. !profile_last) *. 1000.0);
    profile_last := now
  end
(* unit 93c: per-function phase accumulators (emit_function) *)
let profile_acc = Array.make 32 0.0
let profile_cnt = Array.make 12 0
let profile_since idx t0 =
  if profile_on then profile_acc.(idx) <- profile_acc.(idx) +. (Sys.time () -. t0)

(* unit 106b: presize per-function reg tables from the inst count;
   starting at 64 buckets rehashes repeatedly on multi-thousand-reg
   functions (string_index case fns: ~2258 insts).  Iteration-order
   note: owning candidate order may change with bucket count; the
   owning set is the least fixpoint unless the 16-pass cap binds
   (examples hash + census verify no byte change). *)
let reg_tbl_size n = max 64 (min 8192 n)

(* unit 114: per-function register-name intern.  One intern per
   defined function, cached across returns_owning / site_count /
   rewrite_copies / emit_function; analyses and fctx tables are
   arrays indexed by intern id instead of string-keyed hash
   tables, so a register occurrence is string-hashed once (the
   intern lookup) instead of once per table it touches.
   Precondition for the array analyses: every register name in
   the insts is already interned (intern_ensure via collect_regs
   at the phase entry); id_of raises on a missing name rather
   than silently dropping it.  Candidate iteration order in the
   owning fixpoint becomes intern order (was hash order); the
   owning set is the least fixpoint unless the 16-pass cap
   binds, same caveat as unit 106b (hash + census verify). *)
type reg_intern = {
  itbl : (string, int) Hashtbl.t;
  mutable inames : string array;
  mutable in_ : int;
}

let intern_create cap =
  { itbl = Hashtbl.create (reg_tbl_size cap);
    inames = Array.make (max 16 cap) ""; in_ = 0 }

let intern_id it r =
  match Hashtbl.find_opt it.itbl r with
  | Some i -> i
  | None ->
      let i = it.in_ in
      if i >= Array.length it.inames then begin
        let bigger = Array.make (2 * Array.length it.inames) "" in
        Array.blit it.inames 0 bigger 0 i;
        it.inames <- bigger
      end;
      it.inames.(i) <- r;
      it.in_ <- i + 1;
      Hashtbl.add it.itbl r i;
      i

let intern_find it r = Hashtbl.find_opt it.itbl r

let id_of it r =
  match Hashtbl.find_opt it.itbl r with
  | Some i -> i
  | None -> invalid_arg ("wasm intern: unregistered register " ^ r)

let intern_size it = it.in_
let intern_name it i = it.inames.(i)
let rec intern_add_regs it = function
  | [] -> ()
  | r :: rest -> ignore (intern_id it r); intern_add_regs it rest

(* leaf shape for inlining (unit 88d criteria, site budget aside);
   unit 91c reuses it for devirt guard-branch inline, where the
   candidate may have no direct call site at all *)
let rec lso_params = function
  | [] -> true
  | p :: rest ->
      not (is_float p.pty) && p.pcap <> Borrow && lso_params rest

let rec lso_scan m i stop =
  i >= stop
  || (match m.insts.(i).body with
      | Call _ | Call_indirect _ | Alloc _ | Transfer _
      | Try_op _ | Try_bare _ | Early_return | Va_op _
      | Native _ -> false
      | _ -> lso_scan m (i + 1) stop)

let leaf_shape_ok m s max_inst =
  if s.fkind = External || s.return_fallible || s.is_variadic
     || s.should_panic || is_float s.return_ty
     || s.return_cap = Some Borrow
     || not (lso_params s.params)
  then false
  else begin
    let (start, stop) = func_range m s in
    stop - start <= max_inst && lso_scan m start stop
  end

(* unit 91c: straight-line leaf for emission-level guard-branch
   inline: no branches/labels (segment machinery), no release/move
   (renamed regs are not in owning analysis), no float ops/lits
   (renamed locals are i64), at most a trailing Return *)
(* Release/Move_inst allowed: a leaf body has no owning
   regs (params never owning, no alloc/call), so they are
   no-ops in the callee and stay no-ops renamed *)
let rec lsl_scan m start stop i =
  i >= stop
  || (match m.insts.(i).body with
      | Jmp _ | Br _ | Br_null _
      | Try_op _ | Try_bare _ | Early_return -> false
      | Label _ when i <> start -> false
      | Return _ when i <> stop - 1 -> false
      | Op { op; a; b; _ } ->
          (match op with
           | Op_fadd | Op_fsub | Op_fmul | Op_fdiv | Op_fneg
           | Op_fcmp_eq | Op_fcmp_ne | Op_fcmp_lt | Op_fcmp_le
           | Op_fcmp_gt | Op_fcmp_ge | Op_fptosi | Op_sitofp
           | Op_uitofp | Op_fptrunc | Op_fpext | Op_bitcast -> false
           | _ ->
               (match a, b with
                | Float_lit _, _ | _, Some (Float_lit _) -> false
                | _ -> lsl_scan m start stop (i + 1)))
      | _ -> lsl_scan m start stop (i + 1))

let leaf_straightline_ok m s =
  if not (leaf_shape_ok m s 24) then false
  else begin
    let (start, stop) = func_range m s in
    lsl_scan m start stop start
  end

let rec ic_sites_walk sites insts i =
  if i < Array.length insts then begin
    (match insts.(i).body with
     | Call { func; _ } ->
         Hashtbl.replace sites func
           ((match Hashtbl.find_opt sites func with
             | Some n -> n | None -> 0) + 1)
     | _ -> ());
    ic_sites_walk sites insts (i + 1)
  end

(* unit 183: inline candidate walk at top level (was List.iter
   + List.for_all params closures + ok ref/for loop per
   candidate; lso_params/lso_scan are the same predicates,
   candidate order and budget verdicts verbatim) *)
let rec ic_candidates_walk m sites set budgets = function
  | [] -> ()
  | s :: rest ->
      let (max_inst, max_sites, max_inst2, max_sites2,
           max_expanded) = budgets in
      if s.fkind <> External && not s.return_fallible
         && not s.is_variadic && not s.should_panic
         && not (is_float s.return_ty)
         && s.return_cap <> Some Borrow
         && lso_params s.params
      then begin
        let (start, stop) = func_range m s in
        let n_sites =
          match Hashtbl.find_opt sites s.fname with
          | Some n -> n | None -> 0
        in
        if n_sites >= 1
           && ((stop - start <= max_inst
                && n_sites <= max_sites)
               || (max_inst2 > 0
                   && stop - start <= max_inst2
                   && n_sites <= max_sites2))
           && (max_expanded <= 0
               || (stop - start) * n_sites <= max_expanded)
           && lso_scan m start stop
        then Hashtbl.replace set s.fname true
      end;
      ic_candidates_walk m sites set budgets rest

let inline_candidates (m : module_) defined =
  (* call-site budget: inlining a 16-inst leaf at hundreds of
     sa_std sites grew examples 644KB -> 1.39MB; cap total
     expanded instructions per candidate.  Unit 89 pricing:
     budget knobs are env-tunable for the ladder measurement
     (tools/wasm_inline_pricing.py); defaults are the landed
     budget.  MAX_EXPANDED <= 0 means no expanded cap.
     Unit 89 landed budget, priced on the ladder: tier1
     <=8 inst at <=8 sites (examples size unchanged, corpus
     sample slightly smaller; multi4 process net 75.7 ->
     16-28ms), tier2 <=24 inst at a single site (examples
     -9B, sample +2.6% median 492 -> 495; leaf13 process
     net 76 -> ~47ms).  9-24 inst at multiple sites priced
     sample +10-12% and was not taken (leaf17x4-shaped
     gains foregone); 16 inst unbounded was examples
     644KB -> 1.39MB. *)
  let max_inst =
    inline_budget_env "SA_WASM_INLINE_MAX_INST" 8 in
  let max_sites =
    inline_budget_env "SA_WASM_INLINE_MAX_SITES" 8 in
  let max_expanded =
    inline_budget_env "SA_WASM_INLINE_MAX_EXPANDED" 0 in
  (* second tier (unit 89): a larger leaf may inline at fewer
     sites; disabled when MAX_INST2 <= 0 *)
  let max_inst2 =
    inline_budget_env "SA_WASM_INLINE_MAX_INST2" 24 in
  let max_sites2 =
    inline_budget_env "SA_WASM_INLINE_MAX_SITES2" 1 in
  (* unit 154: presize by sig count (was 64, rehashing on
     sa_std-scale modules) *)
  let sites = Hashtbl.create (max 64 (List.length defined)) in
  ic_sites_walk sites m.insts 0;
  let set = Hashtbl.create (max 32 (List.length defined)) in
  ic_candidates_walk m sites set
    (max_inst, max_sites, max_inst2, max_sites2, max_expanded)
    defined;
  set

(* unit 183: layout/reachability walks at top level (were
   List.iter/filter/partition/exists/iteri + Hashtbl.iter
   closures and cursor/texts refs per module; order in every
   list and table verbatim) *)
let rec bl_has_fname name = function
  | [] -> false
  | s :: rest -> s.fname = name || bl_has_fname name rest

let rec cr_roots_walk mark has_main = function
  | [] -> ()
  | s :: rest ->
      if s.fname = "main"
         || (match s.fkind with
             | Test_func | Ffi_wrapper | Gpu -> true
             | Exported -> not has_main
             | Normal | External -> false)
      then mark s.fname;
      cr_roots_walk mark has_main rest

let rec cr_vtable_slots mark = function
  | [] -> ()
  | (_slot, fname) :: rest ->
      mark fname; cr_vtable_slots mark rest

let rec cr_vtable_walk mark = function
  | [] -> ()
  | c :: rest ->
      cr_vtable_slots mark c.vtable_slots;
      cr_vtable_walk mark rest

let rec bl_sig_fill sig_of = function
  | [] -> ()
  | s :: rest ->
      (match Hashtbl.find_opt sig_of s.fname with
       | Some _ -> ()
       | None -> Hashtbl.add sig_of s.fname s);
      bl_sig_fill sig_of rest

let rec bl_partition ext def = function
  | [] -> (List.rev ext, List.rev def)
  | s :: rest ->
      if s.fkind = External then bl_partition (s :: ext) def rest
      else bl_partition ext (s :: def) rest

let bl_inline_first_entry arr nm _ =
  if String.length nm > 0 then
    arr.(Char.code nm.[0]) <- true

let rec bl_filter_reachable reachable acc = function
  | [] -> List.rev acc
  | s :: rest ->
      bl_filter_reachable reachable
        (if Hashtbl.mem reachable s.fname then s :: acc else acc)
        rest

let rec bl_func_index_fill func_index i = function
  | [] -> i
  | s :: rest ->
      Hashtbl.replace func_index s.fname i;
      bl_func_index_fill func_index (i + 1) rest

let rec bl_alias_fill func_index = function
  | [] -> ()
  | (alias, base) :: rest ->
      Hashtbl.replace func_index alias
        (Hashtbl.find func_index base);
      bl_alias_fill func_index rest

let rec bl_any_callback callback_externs = function
  | [] -> false
  | s :: rest ->
      List.mem s.fname callback_externs
      || bl_any_callback callback_externs rest

let rec bl_any_vtable = function
  | [] -> false
  | c :: rest -> c.ckind = VTable || bl_any_vtable rest

let rec bl_const_layout func_index const_addr cursor = function
  | [] -> cursor
  | c :: rest ->
      if Hashtbl.mem const_addr c.cname then
        bl_const_layout func_index const_addr cursor rest
      else begin
        let cursor =
          match c.ckind with
          | VTable | Struct_ -> align_up cursor 8
          | Utf8 | Hex | Repeat -> cursor
        in
        Hashtbl.add const_addr c.cname cursor;
        bl_const_layout func_index const_addr
          (cursor + String.length (const_bytes func_index c))
          rest
      end

let rec bl_text_layout text_addr cursor texts = function
  | [] -> (cursor, texts)
  | t :: rest ->
      Hashtbl.add text_addr t cursor;
      bl_text_layout text_addr (cursor + String.length t)
        ((cursor, t) :: texts) rest

(* unit 188: param/fname list walks at top level (were List.map/
   exists/find_opt/filter closures per layout/intrinsic pass;
   order and first-hit verbatim) *)
let rec pw_wtys acc = function
  | [] -> List.rev acc
  | p :: rest -> pw_wtys (wty_of_prim p.pty :: acc) rest

let rec pw_ptys acc = function
  | [] -> List.rev acc
  | p :: rest -> pw_ptys (p.pty :: acc) rest

let rec sig_fname_exists name = function
  | [] -> false
  | s :: rest -> s.fname = name || sig_fname_exists name rest

let rec sig_fname_find name = function
  | [] -> None
  | s :: rest -> if s.fname = name then Some s else sig_fname_find name rest

let rec sig_filter_not_num_checked acc = function
  | [] -> List.rev acc
  | s :: rest ->
      sig_filter_not_num_checked
        (if List.mem s.fname
              [ "sa_num_add_checked"; "sa_num_sub_checked";
                "sa_num_mul_checked" ]
         then acc else s :: acc)
        rest

let rec sig_filter_num_checked acc = function
  | [] -> List.rev acc
  | s :: rest ->
      sig_filter_num_checked
        (if List.mem s.fname
              [ "sa_num_add_checked"; "sa_num_sub_checked";
                "sa_num_mul_checked" ]
         then s :: acc else acc)
        rest

let rec bl_devirt_slots sig_of func_index reachable devirt
    devirt_max seen = function
  | [] -> ()
  | (_slot, fname) :: rest ->
      if not (Hashtbl.mem seen fname) then begin
        Hashtbl.add seen fname true;
        match (Hashtbl.find_opt sig_of fname,
               Hashtbl.find_opt func_index fname) with
        | Some s, Some idx
          when s.fkind <> External && not s.is_variadic
               && Hashtbl.mem reachable fname ->
            let key =
              (pw_wtys [] s.params,
               sig_result_wtys s)
            in
            let prev =
              match Hashtbl.find_opt devirt key with
              | Some l -> l | None -> []
            in
            if List.length prev < devirt_max then
              Hashtbl.replace devirt key (prev @ [ (fname, idx) ])
        | _ -> ()
      end;
      bl_devirt_slots sig_of func_index reachable devirt
        devirt_max seen rest

let rec bl_devirt_walk sig_of func_index reachable devirt
    devirt_max seen = function
  | [] -> ()
  | c :: rest ->
      bl_devirt_slots sig_of func_index reachable devirt
        devirt_max seen c.vtable_slots;
      bl_devirt_walk sig_of func_index reachable devirt
        devirt_max seen rest

let compute_reachable (m : module_) sig_of defined inline_set =
  let reach = Hashtbl.create (max 64 (List.length defined)) in
  (* unit 118: rdtsc use among reachable defined functions,
     collected in the reachability scan (was a separate full
     insts sweep in build_layout) *)
  let uses_rdtsc = ref false in
  (* unit 154: call_indirect use among reachable defined
     functions, same fusion (build_layout's has_table check
     was a third sweep over every reachable range) *)
  let uses_indirect = ref false in
  let work = ref [] in
  let mark name =
    if Hashtbl.mem sig_of name && not (Hashtbl.mem reach name) then begin
      Hashtbl.add reach name true;
      work := name :: !work
    end
  in
  let has_main = bl_has_fname "main" defined in
  cr_roots_walk mark has_main defined;
  cr_vtable_walk mark m.consts;
  while !work <> [] do
    let name = List.hd !work in
    work := List.tl !work;
    match Hashtbl.find_opt sig_of name with
    | Some s when s.fkind <> External ->
        let (start, stop) = func_range m s in
        for i = start to stop - 1 do
          match m.insts.(i).body with
          | Call { func; _ } ->
              (* unit 88d: inlined at every direct call site *)
              if not (Hashtbl.mem inline_set func) then mark func
          | Call_indirect { carried_sig = Some nm; _ } ->
              uses_indirect := true; mark nm
          | Call_indirect _ -> uses_indirect := true
          | Rdtsc _ -> uses_rdtsc := true
          | _ -> ()
        done
    | _ -> ()
  done;
  (reach, !uses_rdtsc, !uses_indirect)


(* unit 190: const rank comparator at top level (was rank +
   sort closures per module; stable order verbatim) *)
let bl_const_rank c = match c.ckind with VTable -> 0 | Struct_ -> 1 | _ -> 2

let bl_const_rank_cmp a b = compare (bl_const_rank a) (bl_const_rank b)

let build_layout (m : module_) : layout =
  let sig_of = Hashtbl.create (max 64 (List.length m.sigs)) in
  (* unit 168: single lookup per sig (was mem + add); one
     partition pass (was two filters; partition preserves
     order in both halves) *)
  bl_sig_fill sig_of m.sigs;
  let (externs_all, defined_all) = bl_partition [] [] m.sigs in
  (* unit 17/28: trim extern imports and defined functions
     unreachable from the DCE roots before assigning function
     indices (see compute_reachable) *)
  let inline_set = inline_candidates m defined_all in
  let inline_first = Array.make 256 false in
  Hashtbl.iter (bl_inline_first_entry inline_first) inline_set;
  let (reachable, uses_rdtsc, uses_indirect) =
    compute_reachable m sig_of defined_all inline_set in
  let externs = bl_filter_reachable reachable [] externs_all in
  let defined = bl_filter_reachable reachable [] defined_all in
  (* unit 39: rdtsc lowers to the host clock (interp: wall-clock
     microseconds); synthesize the sa_time_unix_ns import when a
     reachable function uses rdtsc and the module did not declare it *)
  let externs =
    if uses_rdtsc
       && not (bl_has_fname "sa_time_unix_ns" externs)
    then
      externs
      @ [ { fid = -1; fname = "sa_time_unix_ns"; params = [];
            fkind = External; return_cap = None; return_ty = U64;
            return_nominal = None; return_fallible = false; entry = -1;
            is_variadic = false; ignored = false; should_panic = false } ]
    else externs
  in
  (* unit 98e: pure externs with exact known signatures are
     emitted as defined wasm bodies (see emit_intrinsic_body)
     instead of env imports: the JS host body costs ~10ns/byte
     on this class of machine vs ~0.7ns/byte for a wasm loop,
     and the import entry bytes are saved too.  The host keeps
     its implementations (gap audit unchanged); modules that
     declare a different signature for the name keep the
     import.  SA_WASM_INTRINSICS=0 disables for differentials. *)
  let is_intrinsic_sig (s : func_sig) =
    (* unit 168: name gate first (the set is exactly the
       shape match's names); non-intrinsic externs skip the
       params map entirely *)
    match s.fname with
    | "sa_host_is_bun" | "sa_io_stdin" | "sa_io_stdout"
    | "sa_io_stderr" | "sa_str_is_ascii" | "sa_string_starts_with"
    | "sa_string_ends_with" | "sa_str_eq_ignore_ascii_case"
    | "sa_mfind_u8" | "sa_fmt_i64_into" | "sa_fmt_u64_into"
    | "sa_num_add_checked" | "sa_num_sub_checked"
    | "sa_num_mul_checked" | "sa_string_index_of"
    | "sa_string_index_of_fold" | "sa_string_last_index_of"
    | "sa_string_index_rel" | "sa_string_index_byte"
    | "sa_string_last_byte" | "sa_str_trim_ascii_start_index"
    | "sa_str_trim_ascii_end_len" | "sa_str_utf8_char_count"
    | "sa_str_utf8_validate" | "sa_str_utf8_char_at"
    | "sa_str_utf8_char_at_byte" | "sa_str_utf8_lossy_next"
    | "sa_str_utf8_char_range_at" | "sa_mem_copy"
    | "sa_mem_copy_nonoverlapping" | "sa_fmt_bool_into"
    | "sa_b64dec" | "sa_b64dec_simd" | "sa_hexdec"
    | "sa_hexdec_simd" | "sa_esc_html" | "sa_base64url_encode"
    | "sa_base64url_decode" | "sa_crypto_timing_safe_equal"
    | "sa_mfind_u32" -> begin
    if s.return_fallible || s.is_variadic || s.should_panic then false
    else
      let ps = pw_ptys [] s.params in
      match (s.fname, ps, s.return_ty) with
      | "sa_host_is_bun", [], (I32 | I64) -> true
      | ("sa_io_stdin" | "sa_io_stdout" | "sa_io_stderr"), [],
        (I64 | U64) -> true
      | "sa_str_is_ascii", [ Ptr; U64 ], (I32 | I64) -> true
      | ("sa_string_starts_with" | "sa_string_ends_with"
         | "sa_str_eq_ignore_ascii_case"),
        [ Ptr; U64; Ptr; U64 ], (I32 | I64) -> true
      | "sa_mfind_u8", [ Ptr; I64; Ptr; I64 ], I64 -> true
      | "sa_fmt_i64_into", [ I64; (I64 | U32); Ptr; U64; Ptr ], I32 ->
          true
      | "sa_fmt_u64_into", [ U64; (I64 | U32); Ptr; U64; Ptr ], I32 ->
          true
      | ( "sa_num_add_checked" | "sa_num_sub_checked"
        | "sa_num_mul_checked" ),
        [ I64; I64 ], I64 -> true
      (* unit 104b: string_index / string_last / str_trim pure
         scans (host JS byte loops priced 200-915ns/iter at
         16-64B in unit 104a) *)
      | ( "sa_string_index_of" | "sa_string_index_of_fold"
        | "sa_string_last_index_of" ),
        [ Ptr; U64; Ptr; U64; U64 ], (I32 | I64) -> true
      | "sa_string_index_rel",
        [ Ptr; U64; Ptr; U64; U64; (I1 | U64 | I64) ],
        (I32 | I64) -> true
      | ( "sa_string_index_byte" | "sa_string_last_byte" ),
        [ Ptr; U64; U64; U64 ], (I32 | I64) -> true
      | ( "sa_str_trim_ascii_start_index"
        | "sa_str_trim_ascii_end_len" ),
        [ Ptr; U64 ], (I32 | I64 | U64) -> true
      (* unit 104c: str_utf8 pure scans (host 959-1142ns/iter
         at 64B in unit 104a) *)
      | "sa_str_utf8_char_count", [ Ptr; U64 ],
        (I32 | I64 | U64) -> true
      | "sa_str_utf8_validate", [ Ptr; U64 ], (I32 | I64) -> true
      | "sa_str_utf8_char_at", [ Ptr; U64; U64; Ptr ],
        (I32 | I64) -> true
      | ( "sa_str_utf8_char_at_byte" | "sa_str_utf8_lossy_next"
        | "sa_str_utf8_char_range_at" ),
        [ Ptr; U64; U64; Ptr; Ptr ], (I32 | I64) -> true
      (* unit 105b: mem_copy pair + fmt_bool_into (host
         229-338ns/iter in unit 105a) *)
      | ( "sa_mem_copy" | "sa_mem_copy_nonoverlapping" ),
        [ Ptr; Ptr; U64 ], Void -> true
      | "sa_fmt_bool_into", [ I64; Ptr; U64; Ptr ], (I32 | I64) ->
          true
      (* unit 105c: encoding pure loops (host 644-1796
         ns/iter at 48-64B in unit 105a) *)
      | ( "sa_b64dec" | "sa_b64dec_simd" | "sa_hexdec"
        | "sa_hexdec_simd" | "sa_esc_html" ),
        [ Ptr; U64; Ptr ], (I32 | I64) -> true
      | ( "sa_base64url_encode" | "sa_base64url_decode" ),
        [ Ptr; U64; Ptr; U64; Ptr ], (I32 | I64) -> true
      (* unit 105d: timing_safe_equal + mfind_u32 (host
         617/387 ns/iter in unit 105a) *)
      | "sa_crypto_timing_safe_equal",
        [ Ptr; U64; Ptr; U64; Ptr ], (I32 | I64) -> true
      | "sa_mfind_u32", [ Ptr; I64; I64 ], I64 -> true
      | _ -> false
    end
    | _ -> false
  in
  let (intrinsics, externs) =
    if Sys.getenv_opt "SA_WASM_INTRINSICS" = Some "0" then ([], externs)
    else List.partition is_intrinsic_sig externs
  in
  (* unit 99b: intrinsic checked arithmetic calls the host
     panic sink on overflow (Panic 9001 preserved).  Synthesize
     its import when the module did not declare it; a module
     that defines the name itself, or declares it with a
     different shape, keeps the plain host imports instead. *)
  let is_num_checked s =
    List.mem s.fname
      [ "sa_num_add_checked"; "sa_num_sub_checked";
        "sa_num_mul_checked" ]
  in
  let (intrinsics, externs) =
    if not (List.exists is_num_checked intrinsics) then
      (intrinsics, externs)
    else
      let panic = "sa_panic_arithmetic_overflow" in
      let exact s =
        s.params = [] && (s.return_ty = I64 || s.return_ty = U64)
        && not s.return_fallible && not s.is_variadic
        && not s.should_panic
      in
      if sig_fname_exists panic defined then
        ( sig_filter_not_num_checked [] intrinsics,
          externs @ sig_filter_num_checked [] intrinsics )
      else
        match sig_fname_find panic externs with
        | Some s when exact s -> (intrinsics, externs)
        | Some _ ->
            ( sig_filter_not_num_checked [] intrinsics,
              externs @ sig_filter_num_checked [] intrinsics )
        | None ->
            ( intrinsics,
              externs
              @ [ { fid = -1; fname = panic; params = [];
                    fkind = External; return_cap = None;
                    return_ty = I64; return_nominal = None;
                    return_fallible = false; entry = -1;
                    is_variadic = false; ignored = false;
                    should_panic = false } ] )
  in
  (* unit 111b: alias intrinsics whose emitted bodies are
     byte-identical to a base intrinsic (the _simd encoding
     variants share the scalar body): when both names are
     intrinsic with the same shape, emit one body and point
     the alias name at the base index (priced 9,620B of
     duplicate bodies across examples186 in unit 111a). *)
  let intrinsic_aliases =
    [ ("sa_b64dec_simd", "sa_b64dec");
      ("sa_hexdec_simd", "sa_hexdec") ]
  in
  let same_shape a b =
    pw_ptys [] a.params = pw_ptys [] b.params
    && a.return_ty = b.return_ty
  in
  let active_aliases =
    let rec go acc = function
      | [] -> List.rev acc
      | ((alias, base) as pair) :: rest ->
          go
            (match
               ( sig_fname_find alias intrinsics,
                 sig_fname_find base intrinsics )
             with
             | Some a, Some b when same_shape a b -> pair :: acc
             | _ -> acc)
            rest
    in
    go [] intrinsic_aliases
  in
  let intrinsics =
    let rec go acc = function
      | [] -> List.rev acc
      | s :: rest ->
          go
            (if List.mem_assoc s.fname active_aliases then acc
             else s :: acc)
            rest
    in
    go [] intrinsics
  in
  let func_index =
    Hashtbl.create
      (max 64
         (List.length externs + List.length intrinsics
          + List.length defined)) in
  let _next_index =
    bl_func_index_fill func_index
      (bl_func_index_fill func_index
         (bl_func_index_fill func_index 0 externs)
         intrinsics)
      defined
  in
  bl_alias_fill func_index active_aliases;
  (* unit 26: the funcref table (table+element sections and the
     "table" export, ~22B/module) is only materialized when a
     reachable function call_indirects, a vtable const materializes
     function indices, or a host-callback extern is imported (the
     host enters through table.get; list mirrors callEntry users in
     tools/wasm_host_ext.mjs + wasm_net_host.mjs).  The host already
     tolerates a missing table export (?? null). *)
  let callback_externs =
    [ "pthread_spawn"; "sa_task_spawn"; "sa_task_spawn_supervised";
      "sa_coop_run_main"; "sa_sync_once_do";
      "sa_http_server_serve_threaded" ]
  in
  (* unit 154: uses_indirect collected in compute_reachable's
     scan over the same reachable defined ranges *)
  let has_table =
    uses_indirect
    || bl_any_callback callback_externs externs
    || bl_any_vtable m.consts
  in
  let const_addr = Hashtbl.create (max 64 (List.length m.consts)) in
  (* unit 37: pack data tight -- only vtable/struct consts keep
     8-byte alignment (i64 slots/fields); byte consts and text
     literals align 1, so segments merge into one and the
     alignment gaps (183B on the corpus sample) vanish.
     Unaligned i64 loads are valid wasm; the memarg align is a
     hint only. *)
  (* aligned kinds first (vtable bytes are a multiple of 8, so
     struct follows gap-free), then byte consts and texts: the
     whole data area is one segment *)
  let consts_ordered = List.stable_sort bl_const_rank_cmp m.consts in
  let cursor =
    bl_const_layout func_index const_addr 1024 consts_ordered in
  (* text literals interned after @const bytes, same data segments *)
  let text_addr = Hashtbl.create 16 in
  let (cursor, texts) =
    bl_text_layout text_addr cursor [] (collect_texts m) in
  let heap_base = align_up cursor 16 in
  let memory_pages = max 1 ((heap_base + 65535) / 65536) in
  (* unit 91b: devirt candidates -- defined functions whose index
     materializes in a vtable const slot (the sanctioned way a
     call_indirect target value arises), grouped by wasm type.
     SA_WASM_DEVIRT_MAX caps guards per site (0 disables). *)
  let devirt = Hashtbl.create 16 in
  let devirt_max =
    match Sys.getenv_opt "SA_WASM_DEVIRT_MAX" with
    | Some s -> (try int_of_string s with _ -> 2)
    | None -> 2
  in
  if devirt_max > 0 then begin
    let seen = Hashtbl.create 32 in
    bl_devirt_walk sig_of func_index reachable devirt
      devirt_max seen m.consts
  end;
  { func_index; sig_of; const_addr; text_addr; texts = List.rev texts;
    heap_base; memory_pages; has_table; defined; defined_all;
    externs; intrinsics; externs_all; reachable; inline_set; inline_first;
    devirt }

(* ---------- per-function emission ---------- *)

type fctx = {
  m : module_;
  lay : layout;
  sig_ : func_sig;
  intern : reg_intern;
  local_index : int array; (* intern id -> local, -1 = none *)
  reg_prim : prim_type option array;
  pc_local : int;
  tmp_local : int;
  tmp32_local : int;
  aux_local : int; (* 8 i64 scratch: cur, prev, blk, rem, next, size, next_prev, rem_prev *)
  status_index : int array; (* intern id -> status local, -1 = none *)
  fallible_regs : bool array;
  owning_regs : bool array;
  fresh_regs : bool array; (* unit 36 fresh release *)
  defined_regs : bool array;
  n_segments : int;
  segment_of_label : (string, int) Hashtbl.t;
  type_index_of : (wty list * wty list, int) Hashtbl.t;
  alloc_helper : int option; (* shared $alloc func index, unit 20 *)
  release_helper : int option;
  fresh_helper : int option; (* unit 38 $release_fresh *)
  (* unit 22 structured regions: the dispatch skeleton runs over
     units (single segments or loop regions); handlers claim
     branch targets inside a region as br depths *)
  n_units : int ref;
  unit_of_seg : int array ref;
  cur_unit : int ref;
  unit_lo : int ref; (* current unit segment range [lo,hi) *)
  unit_hi : int ref;
  structured : bool ref; (* emitting inside a region unit *)
  nest : int ref; (* structured constructs enclosing emission *)
  handlers : (int * int) list ref; (* (target seg, nest outside) *)
  no_dispatch : bool ref; (* whole-function structured trial *)
}

let prim_of_reg ctx r =
  match intern_find ctx.intern r with
  | Some i when i < Array.length ctx.reg_prim ->
      (match ctx.reg_prim.(i) with Some t -> t | None -> I64)
  | _ -> I64

(* unit 114c: fctx table accessors over intern ids *)
let arr_mem it arr r =
  match intern_find it r with
  | Some i -> i < Array.length arr && arr.(i)
  | None -> false

let reg_mem ctx arr r = arr_mem ctx.intern arr r

let local_of ctx r =
  match intern_find ctx.intern r with
  | Some i when i < Array.length ctx.local_index && ctx.local_index.(i) >= 0 ->
      Some ctx.local_index.(i)
  | _ -> None

let status_of ctx r =
  match intern_find ctx.intern r with
  | Some i when i < Array.length ctx.status_index && ctx.status_index.(i) >= 0 ->
      Some ctx.status_index.(i)
  | _ -> None

let status_exn ctx r =
  match status_of ctx r with Some i -> i | None -> raise Not_found

let value_prim ctx = function
  | Reg r -> prim_of_reg ctx r
  | Const_ref _ -> Ptr
  | Imm _ | Imm_u _ -> I64
  | Float_lit _ -> F64
  | Text_lit _ -> Ptr

let emit_convert b from_w to_w =
  match (from_w, to_w) with
  | WI32, WI32 | WI64, WI64 | WF32, WF32 | WF64, WF64 -> ()
  | WI64, WI32 -> byte b 0xa7 (* i32.wrap_i64 *)
  | WI32, WI64 -> byte b 0xad (* i64.extend_i32_u *)
  | WF64, WF32 -> byte b 0xb6 (* f32.demote_f64 *)
  | WF32, WF64 -> byte b 0xbb (* f64.promote_f32 *)
  | WI64, WF64 -> byte b 0xb9 (* f64.convert_i64_s *)
  | WI64, WF32 ->
      byte b 0xb9;
      byte b 0xb6
  | WF64, WI64 -> byte b 0xb0 (* i64.trunc_f64_s *)
  | WF32, WI64 -> byte b 0xae (* i64.trunc_f32_s *)
  | WI32, WF64 ->
      byte b 0xad;
      byte b 0xb9
  | WI32, WF32 ->
      byte b 0xad;
      byte b 0xb9;
      byte b 0xb6
  | WF64, WI32 ->
      byte b 0xb0;
      byte b 0xa7
  | WF32, WI32 ->
      byte b 0xae;
      byte b 0xa7

let emit_value ctx b v =
  match v with
  | Reg r ->
      (match local_of ctx r with
       | Some i ->
           byte b 0x20;
           uleb_int b i
       | None -> error "wasm: unknown register %s in @%s" r ctx.sig_.fname)
  | Imm n | Imm_u n ->
      byte b 0x42;
      sleb b n
  | Float_lit f ->
      byte b 0x44;
      let bits = Int64.bits_of_float f in
      for i = 0 to 7 do
        byte b (Int64.to_int (Int64.shift_right_logical bits (8 * i)))
      done
  | Const_ref cname ->
      (match Hashtbl.find_opt ctx.lay.const_addr cname with
       | Some addr ->
           byte b 0x42;
           sleb b (Int64.of_int addr)
       | None -> error "wasm: unknown const &%s in @%s" cname ctx.sig_.fname)
  | Text_lit t ->
      (match Hashtbl.find_opt ctx.lay.text_addr t with
       | Some addr ->
           byte b 0x42;
           sleb b (Int64.of_int addr)
       | None -> error "wasm: text literal not interned in @%s" ctx.sig_.fname)

let emit_value_as ctx b v to_w =
  emit_value ctx b v;
  emit_convert b (wty_of_prim (value_prim ctx v)) to_w

let emit_reg_as ctx b r to_w = emit_value_as ctx b (Reg r) to_w

let set_local b i =
  byte b 0x21;
  uleb_int b i

let get_local b i =
  byte b 0x20;
  uleb_int b i

let set_reg ctx b r =
  match local_of ctx r with
  | Some i -> set_local b i
  | None -> error "wasm: unknown register %s in @%s" r ctx.sig_.fname

let i64_const b n =
  byte b 0x42;
  sleb b n

(* mask / sign-extend the i64 on the stack to [bits] (interp trunc);
   unit 20 short forms: i64.extend{8,16,32}_s (1B, was shl/shr 6B),
   u32 via wrap+extend_i32_u (2B, was mask const+and 6B) *)
let emit_trunc_to b bits signed =
  if bits < 64 then
    if signed then
      (match bits with
       | 8 -> byte b 0xc2 (* i64.extend8_s *)
       | 16 -> byte b 0xc3 (* i64.extend16_s *)
       | 32 -> byte b 0xc4 (* i64.extend32_s *)
       | _ ->
           i64_const b (Int64.of_int (64 - bits));
           byte b 0x86 (* i64.shl *);
           i64_const b (Int64.of_int (64 - bits));
           byte b 0x87 (* i64.shr_s *))
    else if bits = 32 then begin
      byte b 0xa7 (* i32.wrap_i64 *);
      byte b 0xad (* i64.extend_i32_u *)
    end
    else begin
      i64_const b (Int64.sub (Int64.shift_left 1L bits) 1L);
      byte b 0x83 (* i64.and *)
    end

let emit_target_trunc b = function
  | None -> ()
  | Some ty ->
      let bits = prim_type_bits ty in
      if bits > 0 && bits < 64 then
        emit_trunc_to b bits
          (match ty with I1 | I8 | I16 | I32 | I64 -> true | _ -> false)

let load_opcode = function
  | I8 -> (0x30, 0) (* i64.load8_s *)
  | U8 | I1 -> (0x31, 0)
  | I16 -> (0x32, 1)
  | U16 -> (0x33, 1)
  | I32 -> (0x34, 2)
  | U32 -> (0x35, 2)
  | F32 -> (0x2a, 2)
  | F64 -> (0x2b, 3)
  | _ -> (0x29, 3) (* i64.load *)

let store_opcode = function
  | I8 | U8 | I1 -> (0x3c, 0) (* i64.store8 *)
  | I16 | U16 -> (0x3d, 1)
  | I32 | U32 -> (0x3e, 2)
  | F32 -> (0x38, 2)
  | F64 -> (0x39, 3)
  | _ -> (0x37, 3) (* i64.store *)

(* unit 26: a non-negative offset folds into the memarg immediate
   instead of i64.const+i64.add before the wrap; returns the memarg
   offset to emit (0 when the add was emitted, e.g. negative) *)
let emit_addr ctx b base offset =
  emit_reg_as ctx b base WI64;
  if offset >= 0L && offset < 0x8000_0000L then begin
    byte b 0xa7 (* i32.wrap_i64 *);
    Int64.to_int offset
  end
  else begin
    if offset <> 0L then begin
      i64_const b offset;
      byte b 0x7c (* i64.add *)
    end;
    byte b 0xa7 (* i32.wrap_i64 *);
    0
  end

(* unit 27: base already on the stack as i64 (forwarded producer);
   same memarg offset folding as emit_addr *)
let emit_addr_pushed b offset =
  if offset >= 0L && offset < 0x8000_0000L then begin
    byte b 0xa7 (* i32.wrap_i64 *);
    Int64.to_int offset
  end
  else begin
    if offset <> 0L then begin
      i64_const b offset;
      byte b 0x7c (* i64.add *)
    end;
    byte b 0xa7 (* i32.wrap_i64 *);
    0
  end

let emit_load_gen ctx b dst_opt base_slot base offset ty =
  let mem_off =
    match base_slot with
    | Some f -> f WI64; emit_addr_pushed b offset
    | None -> emit_addr ctx b base offset
  in
  let (op, align) = load_opcode ty in
  byte b op;
  uleb_int b align;
  uleb_int b mem_off;
  (match dst_opt with Some dst -> set_reg ctx b dst | None -> ())

let emit_load ctx b dst base offset ty =
  emit_load_gen ctx b (Some dst) None base offset ty

let emit_store_gen ctx b base_slot base offset value_slot value ty =
  let mem_off =
    match base_slot with
    | Some f -> f WI64; emit_addr_pushed b offset
    | None -> emit_addr ctx b base offset
  in
  (match value_slot with
   | Some f -> f (wty_of_prim ty)
   | None -> emit_value_as ctx b value (wty_of_prim ty));
  let (op, align) = store_opcode ty in
  byte b op;
  uleb_int b align;
  uleb_int b mem_off

let emit_store ctx b base offset value ty =
  emit_store_gen ctx b None base offset None value ty

let unsigned_prim = function U8 | U16 | U32 | U64 -> true | _ -> false

(* call_indirect wasm type: param wtys from argument prims, result
   wty from dst prim (inferred); fallible adds leading i64 status *)
(* unit 185: indirect arg wty walk at top level (were
   prim_of/arg_wty closures + List.map per indirect site;
   wty order verbatim) *)
let it_prim_of it reg_prim r =
  match intern_find it r with
  | Some i when i < Array.length reg_prim ->
      (match reg_prim.(i) with Some t -> t | None -> I64)
  | _ -> I64

let rec it_params_walk it reg_prim acc = function
  | [] -> List.rev acc
  | arg :: rest ->
      let w =
        match arg.aval with
        | Reg r -> wty_of_prim (it_prim_of it reg_prim r)
        | Float_lit _ -> WF64
        | _ -> WI64
      in
      it_params_walk it reg_prim (w :: acc) rest

let indirect_type it lay reg_prim dst args carried_sig =
  let fallible =
    match carried_sig with
    | Some nm ->
        (match Hashtbl.find_opt lay.sig_of nm with
         | Some cs -> cs.return_fallible
         | None -> false)
    | None -> false
  in
  let params = it_params_walk it reg_prim [] args in
  let dst_wty =
    match dst with
    | Some r -> wty_of_prim (it_prim_of it reg_prim r)
    | None -> WI64
  in
  let results =
    if fallible then [ WI64; dst_wty ]
    else match dst with Some _ -> [ dst_wty ] | None -> []
  in
  (params, results, fallible)

(* unit 27: dst_opt None leaves the result on the stack (single-use
   stack forwarding); a_slot/b_slot emit an operand from a forwarded
   producer instead of a local get *)
let emit_op_gen ctx b dst_opt op a a_slot bop b_slot cop target_ty =
  let set_dst () =
    match dst_opt with Some dst -> set_reg ctx b dst | None -> ()
  in
  let emit_a w =
    match a_slot with
    | Some f -> f w
    | None -> emit_value_as ctx b a w
  in
  let emit_b w =
    match b_slot with
    | Some f -> f w
    | None -> emit_value_as ctx b (match bop with
        | Some v -> v
        | None -> error "wasm: op %s missing operand in @%s"
            (op_kind_name op) ctx.sig_.fname) w
  in
  let emit_c w =
    emit_value_as ctx b (match cop with
        | Some v -> v
        | None -> error "wasm: op %s missing third operand in @%s"
            (op_kind_name op) ctx.sig_.fname) w
  in
  let lhs_prim = value_prim ctx a in
  let int_bin opcode =
    emit_a WI64;
    emit_b WI64;
    byte b opcode;
    emit_target_trunc b target_ty;
    set_dst ()
  in
  let cmp opcode =
    emit_a WI64;
    emit_b WI64;
    byte b opcode;
    byte b 0xad (* i64.extend_i32_u *);
    set_dst ()
  in
  let float_bin opcode =
    emit_a WF64;
    emit_b WF64;
    byte b opcode;
    if target_ty = Some F32 then byte b 0xb6;
    set_dst ()
  in
  let fcmp opcode =
    emit_a WF64;
    emit_b WF64;
    byte b opcode;
    byte b 0xad;
    set_dst ()
  in
  match op with
  | Op_add -> int_bin 0x7c
  | Op_sub -> int_bin 0x7d
  | Op_mul -> int_bin 0x7e
  | Op_sdiv -> int_bin 0x7f
  | Op_udiv -> int_bin 0x80
  | Op_div -> int_bin (if unsigned_prim lhs_prim then 0x80 else 0x7f)
  | Op_srem -> int_bin 0x81
  | Op_urem -> int_bin 0x82
  | Op_rem -> int_bin (if unsigned_prim lhs_prim then 0x82 else 0x81)
  | Op_and -> int_bin 0x83
  | Op_or -> int_bin 0x84
  | Op_xor -> int_bin 0x85
  | Op_shl -> int_bin 0x86
  | Op_lshr ->
      emit_a WI64;
      emit_trunc_to b (prim_type_bits lhs_prim) false;
      emit_b WI64;
      byte b 0x88;
      set_dst ()
  | Op_ashr -> int_bin 0x87
  | Op_shr ->
      if unsigned_prim lhs_prim then begin
        emit_a WI64;
        emit_trunc_to b (prim_type_bits lhs_prim) false;
        emit_b WI64;
        byte b 0x88;
        set_dst ()
      end
      else int_bin 0x87
  | Op_neg ->
      i64_const b 0L;
      emit_a WI64;
      byte b 0x7d;
      emit_target_trunc b target_ty;
      set_dst ()
  | Op_not ->
      emit_a WI64;
      i64_const b (-1L);
      byte b 0x85;
      emit_target_trunc b target_ty;
      set_dst ()
  | Op_eq -> cmp 0x51
  | Op_ne -> cmp 0x52
  | Op_slt -> cmp 0x53
  | Op_ult -> cmp 0x54
  | Op_lt -> cmp (if unsigned_prim lhs_prim then 0x54 else 0x53)
  | Op_sgt -> cmp 0x55
  | Op_ugt -> cmp 0x56
  | Op_gt -> cmp (if unsigned_prim lhs_prim then 0x56 else 0x55)
  | Op_sle -> cmp 0x57
  | Op_ule -> cmp 0x58
  | Op_sge -> cmp 0x59
  | Op_uge -> cmp 0x5a
  | Op_fadd -> float_bin 0xa0
  | Op_fsub -> float_bin 0xa1
  | Op_fmul -> float_bin 0xa2
  | Op_fdiv -> float_bin 0xa3
  | Op_fneg ->
      emit_a WF64;
      byte b 0x9a;
      if target_ty = Some F32 then byte b 0xb6;
      set_dst ()
  | Op_fcmp_eq -> fcmp 0x61
  | Op_fcmp_ne -> fcmp 0x62
  | Op_fcmp_lt -> fcmp 0x63
  | Op_fcmp_le -> fcmp 0x65
  | Op_fcmp_gt -> fcmp 0x64
  | Op_fcmp_ge -> fcmp 0x66
  | Op_trunc ->
      emit_a WI64;
      (match target_ty with
       | Some ty ->
           emit_trunc_to b (prim_type_bits ty)
             (match ty with I1 | I8 | I16 | I32 | I64 -> true | _ -> false)
       | None -> ());
      set_dst ()
  | Op_zext ->
      emit_a WI64;
      emit_trunc_to b (prim_type_bits lhs_prim) false;
      set_dst ()
  | Op_sext ->
      emit_a WI64;
      (match target_ty with
       | Some ty -> emit_trunc_to b (prim_type_bits ty) true
       | None -> ());
      set_dst ()
  | Op_fptosi ->
      emit_a WF64;
      byte b 0xb0;
      emit_target_trunc b target_ty;
      set_dst ()
  | Op_sitofp ->
      emit_a WI64;
      byte b 0xb9;
      if target_ty = Some F32 then byte b 0xb6;
      set_dst ()
  | Op_uitofp ->
      emit_a WI64;
      byte b 0xba;
      if target_ty = Some F32 then byte b 0xb6;
      set_dst ()
  | Op_fptrunc ->
      emit_a WF64;
      if target_ty = Some F32 then byte b 0xb6;
      set_dst ()
  | Op_fpext ->
      emit_a WF64;
      set_dst ()
  | Op_bitcast ->
      (match target_ty with
       | Some F64 ->
           if is_float lhs_prim then emit_a WF64
           else begin
             emit_a WI64;
             byte b 0xbf (* f64.reinterpret_i64 *)
           end
       | Some F32 ->
           if is_float lhs_prim then emit_a WF32
           else begin
             emit_a WI64;
             byte b 0xa7;
             byte b 0xbe (* f32.reinterpret_i32 *)
           end
       | _ ->
           (match lhs_prim with
            | F32 ->
                emit_a WF32;
                byte b 0xbc (* i32.reinterpret_f32 *);
                byte b 0xad (* i64.extend_i32_u *)
            | F64 ->
                emit_a WF64;
                byte b 0xbd (* i64.reinterpret_f64 *)
            | _ -> emit_a WI64);
           emit_target_trunc b target_ty);
      set_dst ()
  | Op_ctsel | Op_ctsel_mask ->
      (* interp: ctsel a b c = if a <> 0 then c else b;
         ctsel_mask a b c = (c & mask) | (b & ~mask) with mask all-ones
         iff a <> 0 -- both are exactly select b c (a == 0). *)
      emit_b WI64;
      emit_c WI64;
      emit_a WI64;
      byte b 0x50 (* i64.eqz *);
      byte b 0x1b (* select *);
      emit_target_trunc b target_ty;
      set_dst ()
  | Op_add_v128 | Op_sub_v128 | Op_mul_v128 | Op_shuffle_v128
  | Op_extract_lane | Op_insert_lane ->
      error "wasm: op %s not supported yet in @%s" (op_kind_name op) ctx.sig_.fname


let emit_op ctx b dst op a bop cop target_ty =
  emit_op_gen ctx b (Some dst) op a None bop None cop target_ty

(* unit 22: depth of the structured construct claiming [target],
   if any (innermost handler wins) *)
(* unit 188: handler scan at top level (was List.find_opt closure
   per jump; innermost-first order verbatim) *)
let rec cd_find target = function
  | [] -> None
  | (t, base) :: rest ->
      if t = target then Some base else cd_find target rest

let claim_depth ctx target =
  match cd_find target !(ctx.handlers) with
  | Some base -> Some (!(ctx.nest) - base - 1)
  | None -> None

(* unconditional transfer to segment [target]: structured br when
   claimed, else dispatch (pc = target unit, br to dispatch loop;
   depth counts skeleton blocks above the current unit plus any
   structured nesting).  An unclaimed target inside the current
   region cannot be reached by dispatch (it lands at the region
   start), so the region is not structurable. *)
let emit_jump ctx b target =
  match claim_depth ctx target with
  | Some depth ->
      byte b 0x0c (* br *);
      uleb_int b depth
  | None ->
      if !(ctx.no_dispatch) then raise Region_fail;
      if !(ctx.structured)
         && target >= !(ctx.unit_lo) && target < !(ctx.unit_hi)
      then raise Region_fail;
      byte b 0x41 (* i32.const *);
      sleb b (Int64.of_int !(ctx.unit_of_seg).(target));
      set_local b ctx.pc_local;
      byte b 0x0c (* br *);
      uleb_int b (!(ctx.n_units) - 1 - !(ctx.cur_unit) + !(ctx.nest))

let segment_of ctx label =
  match Hashtbl.find_opt ctx.segment_of_label label with
  | Some i -> i
  | None -> error "wasm: unknown label %s in @%s" label ctx.sig_.fname

(* unit 28: 32-bit magic (sleb 5B vs 10B for the old 64-bit
   value); unit 34: -8191 (sleb 2B, 3B saved at every
   alloc/release site).  The tag only distinguishes a live
   block header from freed/stale/interior pointers alongside
   the range/size/alignment validation in emit_release;
   freeing overwrites it with the free-list link (0 or a heap
   pointer, never -8191), so double-release is caught
   regardless of tag width.  A stale/interior release whose
   header word happens to hold exactly -8191 and whose size
   word also passes validation would slip through -- the same
   residual risk class as any fixed tag, with -8191 chosen
   over a small positive for its rarer data pattern
   (0xffff...e001). *)
let heap_magic = -8191L

let global_get b i = byte b 0x23; uleb_int b i
let global_set b i = byte b 0x24; uleb_int b i

(* load i64 at [local]+off; unit 26: non-negative off folds into
   the memarg immediate *)
let load_i64_at b local off =
  get_local b local;
  if off < 0 then begin i64_const b (Int64.of_int off); byte b 0x7c end;
  byte b 0xa7;
  byte b 0x29; uleb_int b 3; uleb_int b (if off < 0 then 0 else off)

(* store the i64 pushed by [push] at [local]+off *)
let store_i64_at b local off push =
  get_local b local;
  if off < 0 then begin i64_const b (Int64.of_int off); byte b 0x7c end;
  byte b 0xa7;
  push ();
  byte b 0x37; uleb_int b 3; uleb_int b (if off < 0 then 0 else off)

(* unit 27: align16(max(size,16)) folded at compile time for
   immediate sizes (98% of sampled alloc sites); the $alloc
   helper receives the folded size too (normalize is idempotent) *)
let alloc_size_fold = function
  | Imm n | Imm_u n ->
      Some
        (if n < 16L then 16L
         else Int64.logand (Int64.add n 15L) (-16L))
  | _ -> None

let emit_alloc_gen ctx b dst size size_slot scan =
  let cur = ctx.aux_local and prev = ctx.aux_local + 1
  and blk = ctx.aux_local + 2 and rem = ctx.aux_local + 3
  and sz = ctx.aux_local + 5 in
  byte b 0x02; byte b 0x40; (* block done (unit 27 fast path) *)
  (* tmp = align16(max(size,16)); unit 36: a folded size is not
     stored to tmp until the fast path misses -- the exact-fit
     compare uses the immediate *)
  let folded =
    match (size_slot, alloc_size_fold size) with
    | None, Some folded -> Some folded
    | _ ->
        (match size_slot with
         | Some f -> f WI64
         | None -> emit_value_as ctx b size WI64);
        set_local b ctx.tmp_local;
        get_local b ctx.tmp_local;
        i64_const b 16L;
        byte b 0x53 (* i64.lt_s *);
        byte b 0x04; byte b 0x40;
        i64_const b 16L; set_local b ctx.tmp_local;
        byte b 0x0b;
        get_local b ctx.tmp_local;
        i64_const b 15L; byte b 0x7c;
        i64_const b (-16L); byte b 0x83;
        set_local b ctx.tmp_local;
        None
  in
  (* unit 33: dst = 0 deferred until the fast path misses *)
  (* unit 27 fast path: exact-fit head block (the alloc/release
     churn pattern) pops without the search loop / split checks;
     unit 36: br_if to the slow block instead of nested ifs *)
  if scan then begin
  (* unit 38: exact-fit scan over the first 4 free-list nodes
     (fresh releases link at the head without coalescing, so
     alternating size classes leave the exact block one or two
     nodes deep; the first-fit search below would split a
     larger block instead).  rem is the scan counter. *)
  byte b 0x02; byte b 0x40; (* block slow *)
  i64_const b 0L; set_local b prev;
  i64_const b 4L; set_local b rem;
  global_get b 1; set_local b cur;
  byte b 0x02; byte b 0x40; (* block scan_done *)
  byte b 0x03; byte b 0x40; (* loop scan *)
  get_local b cur; byte b 0x50 (* eqz *);
  byte b 0x0d; uleb_int b 2 (* br_if slow *);
  load_i64_at b cur 0;
  (match folded with
   | Some folded -> i64_const b folded
   | None -> get_local b ctx.tmp_local);
  byte b 0x51 (* i64.eq *);
  byte b 0x04; byte b 0x40; (* if exact fit: unlink cur *)
  get_local b prev; byte b 0x50;
  byte b 0x04; byte b 0x40;
  load_i64_at b cur 8; global_set b 1;
  byte b 0x05; (* else *)
  store_i64_at b prev 8 (fun () -> load_i64_at b cur 8);
  byte b 0x0b;
  store_i64_at b cur 8 (fun () -> i64_const b heap_magic);
  get_local b cur; i64_const b 16L; byte b 0x7c; set_reg ctx b dst;
  byte b 0x0c; uleb_int b 4 (* br done *);
  byte b 0x0b; (* end if exact *)
  get_local b rem; i64_const b 1L; byte b 0x7d;
  byte b 0x22 (* local.tee *); uleb_int b rem;
  byte b 0x50 (* eqz *);
  byte b 0x0d; uleb_int b 2 (* br_if slow *);
  get_local b cur; set_local b prev;
  load_i64_at b cur 8; set_local b cur;
  byte b 0x0c; uleb_int b 0 (* br scan *);
  byte b 0x0b; (* end loop scan *)
  byte b 0x0b; (* end block scan_done *)
  byte b 0x0b; (* end block slow *)
  global_get b 1; set_local b cur;
  end else begin
  byte b 0x02; byte b 0x40; (* block slow *)
  global_get b 1;
  byte b 0x22 (* local.tee *); uleb_int b cur;
  byte b 0x50 (* i64.eqz *);
  byte b 0x0d; uleb_int b 0 (* br_if slow *);
  load_i64_at b cur 0;
  (match folded with
   | Some folded -> i64_const b folded
   | None -> get_local b ctx.tmp_local);
  byte b 0x52 (* i64.ne *);
  byte b 0x0d; uleb_int b 0 (* br_if slow *);
  load_i64_at b cur 8; global_set b 1;
  store_i64_at b cur 8 (fun () -> i64_const b heap_magic);
  get_local b cur; i64_const b 16L; byte b 0x7c; set_reg ctx b dst;
  byte b 0x0c; uleb_int b 1 (* br done *);
  byte b 0x0b; (* end block slow *)
  global_get b 1; set_local b cur;
  end;
  (match folded with
   | Some folded -> i64_const b folded; set_local b ctx.tmp_local
   | None -> ());
  (* unit 37: no dst = 0 initializer -- the bump condition below
     tests cur (0 exactly when the search found no fit), and
     every path sets dst before it is read *)
  i64_const b 0L; set_local b prev;
  (* block search_done / loop search: first fit over the
     address-ordered free list *)
  byte b 0x02; byte b 0x40;
  byte b 0x03; byte b 0x40;
  get_local b cur; byte b 0x50 (* eqz *); byte b 0x0d; uleb_int b 1;
  load_i64_at b cur 0; set_local b sz;
  get_local b sz;
  get_local b ctx.tmp_local;
  byte b 0x59 (* i64.ge_s *);
  byte b 0x04; byte b 0x40; (* if fit *)
  (* split when the remainder holds a header + minimum payload *)
  get_local b sz; get_local b ctx.tmp_local; byte b 0x7d;
  i64_const b 32L; byte b 0x59 (* i64.ge_s *);
  byte b 0x04; byte b 0x40; (* if split *)
  get_local b cur; i64_const b 16L; byte b 0x7c;
  get_local b ctx.tmp_local; byte b 0x7c; set_local b rem;
  store_i64_at b rem 0 (fun () ->
      get_local b sz; get_local b ctx.tmp_local; byte b 0x7d;
      i64_const b 16L; byte b 0x7d);
  store_i64_at b rem 8 (fun () -> load_i64_at b cur 8);
  (* link the remainder in place of cur *)
  get_local b prev; byte b 0x50;
  byte b 0x04; byte b 0x40;
  get_local b rem; global_set b 1;
  byte b 0x05 (* else *);
  store_i64_at b prev 8 (fun () -> get_local b rem);
  byte b 0x0b;
  store_i64_at b cur 0 (fun () -> get_local b ctx.tmp_local);
  byte b 0x05 (* else: take the whole block, unlink cur *);
  get_local b prev; byte b 0x50;
  byte b 0x04; byte b 0x40;
  load_i64_at b cur 8; global_set b 1;
  byte b 0x05 (* else *);
  store_i64_at b prev 8 (fun () -> load_i64_at b cur 8);
  byte b 0x0b;
  byte b 0x0b (* end if split *);
  store_i64_at b cur 8 (fun () -> i64_const b heap_magic);
  get_local b cur; i64_const b 16L; byte b 0x7c; set_reg ctx b dst;
  byte b 0x0c; uleb_int b 2 (* br search_done *);
  byte b 0x0b (* end if fit *);
  get_local b cur; set_local b prev;
  load_i64_at b cur 8; set_local b cur;
  byte b 0x0c; uleb_int b 0 (* br search *);
  byte b 0x0b (* end loop *);
  byte b 0x0b (* end block *);
  (* cur=0 (no fit found) -> bump *)
  get_local b cur; byte b 0x50;
  byte b 0x04; byte b 0x40;
  global_get b 0; set_local b blk;
  global_get b 0; i64_const b 16L; byte b 0x7c;
  get_local b ctx.tmp_local; byte b 0x7c;
  global_set b 0;
  (* grow if heap > memory.size*65536 *)
  global_get b 0;
  byte b 0x3f; byte b 0x00; byte b 0xad;
  i64_const b 16L; byte b 0x86;
  byte b 0x55 (* gt_s *);
  byte b 0x04; byte b 0x40;
  (* unit 92: geometric growth -- delta = max(needed, current
     pages), capped at the wasm32 65536-page limit (fall back to
     needed).  Exact-fit growth made bump-heavy programs
     quadratic: V8 memory.grow copies the whole buffer, so
     growing one page at a time re-copies the heap per page
     (alloc_keep 213ns/iter).  rem = needed, sz = delta; both
     aux locals are dead on the bump path. *)
  global_get b 0;
  byte b 0x3f; byte b 0x00; byte b 0xad;
  i64_const b 16L; byte b 0x86;
  byte b 0x7d;
  i64_const b 65535L; byte b 0x7c;
  i64_const b 16L; byte b 0x88;
  set_local b rem;
  get_local b rem; set_local b sz;
  byte b 0x3f; byte b 0x00; byte b 0xad; (* cur pages *)
  get_local b sz;
  byte b 0x56 (* gt_u *);
  byte b 0x04; byte b 0x40; (* if cur > needed: delta = cur *)
  byte b 0x3f; byte b 0x00; byte b 0xad;
  set_local b sz;
  byte b 0x0b;
  byte b 0x3f; byte b 0x00; byte b 0xad;
  get_local b sz; byte b 0x7c;
  i64_const b 65536L;
  byte b 0x56 (* gt_u *);
  byte b 0x04; byte b 0x40; (* if over cap: delta = needed *)
  get_local b rem; set_local b sz;
  byte b 0x0b;
  get_local b sz;
  byte b 0xa7;
  byte b 0x40; byte b 0x00; byte b 0x1a;
  byte b 0x0b;
  store_i64_at b blk 0 (fun () -> get_local b ctx.tmp_local);
  store_i64_at b blk 8 (fun () -> i64_const b heap_magic);
  get_local b blk; i64_const b 16L; byte b 0x7c; set_reg ctx b dst;
  byte b 0x0b; (* end if bump *)
  byte b 0x0b (* end block done *)

let emit_release ctx b r =
  let cur = ctx.aux_local and prev = ctx.aux_local + 1
  and blk = ctx.aux_local + 2 and nxt = ctx.aux_local + 4
  and sz = ctx.aux_local + 5 in
  byte b 0x02; byte b 0x40; (* block done *)
  (* unit 33: no separate r == 0 check -- r < 16 wraps blk to a
     huge unsigned value the heap-top check rejects, and
     16 <= r < heap_base + 16 fails the heap-base check *)
  emit_reg_as ctx b r WI64; i64_const b 16L; byte b 0x7d; set_local b blk;
  get_local b blk; i64_const b (Int64.of_int ctx.lay.heap_base);
  byte b 0x54 (* lt_u *); byte b 0x0d; uleb_int b 0;
  (* the whole 16-byte header must lie below the heap top *)
  get_local b blk; global_get b 0; i64_const b 16L; byte b 0x7d;
  byte b 0x56 (* gt_u *); byte b 0x0d; uleb_int b 0;
  load_i64_at b blk 8; i64_const b heap_magic;
  byte b 0x52 (* ne *); byte b 0x0d; uleb_int b 0;
  load_i64_at b blk 0; set_local b sz;
  get_local b sz; i64_const b 16L;
  byte b 0x54 (* lt_u *); byte b 0x0d; uleb_int b 0;
  get_local b sz; i64_const b 15L; byte b 0x83 (* and *);
  byte b 0x50 (* i64.eqz *); byte b 0x45 (* i32.eqz *);
  byte b 0x0d; uleb_int b 0;
  (* payload must end at or below the heap top *)
  get_local b sz;
  global_get b 0; get_local b blk; byte b 0x7d;
  i64_const b 16L; byte b 0x7d;
  byte b 0x56 (* gt_u *); byte b 0x0d; uleb_int b 0;
  (* unit 38: the free list is no longer address-ordered --
     fresh releases link straight at the head (see
     emit_release_fresh), so this validated path scans the
     whole list: already-free check, physical neighbours for
     coalescing (next = blk+16+sz, prev = the node whose
     payload ends at blk), unlink each coalesced neighbour,
     then link the merged block at the head.  Alloc's
     exact-fit head check and first-fit scan are
     order-agnostic, and split remainders link in place. *)
  let rem = ctx.aux_local + 3 in
  let nxt_prev = ctx.aux_local + 6 in
  let rem_prev = ctx.aux_local + 7 in
  i64_const b 0L; set_local b nxt;
  i64_const b 0L; set_local b rem;
  i64_const b 0L; set_local b prev;
  global_get b 1; set_local b cur;
  byte b 0x02; byte b 0x40; (* block scan_done *)
  byte b 0x03; byte b 0x40; (* loop scan *)
  get_local b cur; byte b 0x50; byte b 0x0d; uleb_int b 1;
  get_local b cur; get_local b blk;
  byte b 0x51 (* eq: already on the free list *);
  byte b 0x0d; uleb_int b 2 (* br done *);
  get_local b blk; i64_const b 16L; byte b 0x7c;
  get_local b sz; byte b 0x7c;
  get_local b cur; byte b 0x51 (* eq: next neighbour *);
  byte b 0x04; byte b 0x40;
  get_local b cur; set_local b nxt;
  get_local b prev; set_local b nxt_prev;
  byte b 0x0b;
  get_local b cur; i64_const b 16L; byte b 0x7c;
  load_i64_at b cur 0; byte b 0x7c;
  get_local b blk; byte b 0x51 (* eq: prev neighbour *);
  byte b 0x04; byte b 0x40;
  get_local b cur; set_local b rem;
  get_local b prev; set_local b rem_prev;
  byte b 0x0b;
  get_local b cur; set_local b prev;
  load_i64_at b cur 8; set_local b cur;
  byte b 0x0c; uleb_int b 0 (* br scan *);
  byte b 0x0b (* end loop *);
  byte b 0x0b (* end block scan_done *);
  (* unlink [node] given its recorded predecessor (0 = head) *)
  let emit_unlink node node_prev =
    get_local b node_prev; byte b 0x50;
    byte b 0x04; byte b 0x40;
    load_i64_at b node 8; global_set b 1;
    byte b 0x05; (* else *)
    store_i64_at b node_prev 8 (fun () -> load_i64_at b node 8);
    byte b 0x0b
  in
  (* coalesce with the next neighbour *)
  get_local b nxt; byte b 0x50; byte b 0x45 (* i32.eqz *);
  byte b 0x04; byte b 0x40;
  get_local b sz; i64_const b 16L; byte b 0x7c;
  load_i64_at b nxt 0; byte b 0x7c; set_local b sz;
  emit_unlink nxt nxt_prev;
  (* if rem's recorded predecessor was nxt, it is now nxt's *)
  get_local b rem_prev; get_local b nxt;
  byte b 0x51 (* eq *);
  byte b 0x04; byte b 0x40;
  get_local b nxt_prev; set_local b rem_prev;
  byte b 0x0b;
  byte b 0x0b;
  (* coalesce into the prev neighbour *)
  get_local b rem; byte b 0x50; byte b 0x45 (* i32.eqz *);
  byte b 0x04; byte b 0x40;
  load_i64_at b rem 0; i64_const b 16L; byte b 0x7c;
  get_local b sz; byte b 0x7c; set_local b sz;
  emit_unlink rem rem_prev;
  get_local b rem; set_local b blk;
  byte b 0x0b;
  store_i64_at b blk 0 (fun () -> get_local b sz);
  store_i64_at b blk 8 (fun () -> global_get b 1);
  get_local b blk; global_set b 1;
  byte b 0x0b (* end block done *)

(* unit 36 fresh release (see fresh_regs_of), unit 38: always
   links the block straight at the head with no validation and
   no coalescing -- the block was just allocated in this
   segment, is disjoint from every free block, and nobody else
   can hold or free it.  Adjacent fresh blocks stay separate
   exact-fit entries instead of merging into a block the next
   alloc must split (the two-alloc churn pattern measured
   7x slower under address-ordered coalescing).  The validated
   release scans the whole list, so the unordered head links
   stay correct there; double-release is caught by the magic
   word the link overwrites. *)
let emit_release_fresh ctx b r =
  let blk = ctx.aux_local + 2 in
  global_get b 1;
  byte b 0x50 (* i64.eqz *);
  byte b 0x04; byte b 0x40; (* if free list empty *)
  emit_reg_as ctx b r WI64; i64_const b 16L; byte b 0x7d;
  byte b 0x22 (* local.tee *); uleb_int b blk;
  byte b 0xa7 (* i32.wrap_i64 *);
  i64_const b 0L;
  (* size word already holds sz, only the link changes *)
  byte b 0x37; uleb_int b 3; uleb_int b 8 (* i64.store offset 8 *);
  get_local b blk; global_set b 1;
  byte b 0x05; (* else: head-link, no coalescing *)
  (match ctx.fresh_helper with
   | Some idx ->
       emit_reg_as ctx b r WI64;
       byte b 0x10 (* call $release_fresh *);
       uleb_int b idx
   | None ->
       emit_reg_as ctx b r WI64; i64_const b 16L; byte b 0x7d;
       byte b 0x22 (* local.tee *); uleb_int b blk;
       byte b 0xa7 (* i32.wrap_i64 *);
       global_get b 1;
       byte b 0x37; uleb_int b 3; uleb_int b 8;
       get_local b blk; global_set b 1);
  byte b 0x0b (* end if *)

(* branch to segment [t] when the i32 pushed by [push_cond] is
   nonzero, else segment [e].  Unit 21 fallthrough when a side is
   the next segment and the br ends its segment; unit 22 claimed
   sides become br_if to the claiming construct.  A claimed side
   wins over fallthrough (loop exit is the next segment but must
   br out of the loop, not fall into the back edge). *)
(* push_cond negated: push the i32 branch condition, or its
   negation when [negated] -- compare fusion inverts the opcode,
   br/br_null drop an eqz, so a negated branch costs no extra
   i32.eqz (unit 33) *)
let emit_br2 ctx b seg_idx is_last t e push_cond =
  let fall_t = is_last && t = seg_idx + 1 && claim_depth ctx t = None in
  let fall_e = is_last && e = seg_idx + 1 && claim_depth ctx e = None in
  if t = e then begin
    if not fall_t then emit_jump ctx b t
  end
  else if fall_e then begin
    (* unit 30: claimed target folds if{br} into br_if *)
    match claim_depth ctx t with
    | Some d ->
        perf_audit.(8) <- perf_audit.(8) + 1;
        push_cond false;
        byte b 0x0d (* br_if *); uleb_int b d
    | None ->
        push_cond false;
        byte b 0x04; byte b 0x40; (* if *)
        incr ctx.nest;
        emit_jump ctx b t;
        decr ctx.nest;
        byte b 0x0b
  end
  else if fall_t then begin
    match claim_depth ctx e with
    | Some d ->
        perf_audit.(8) <- perf_audit.(8) + 1;
        push_cond true;
        byte b 0x0d (* br_if *); uleb_int b d
    | None ->
        push_cond true;
        byte b 0x04; byte b 0x40; (* if *)
        incr ctx.nest;
        emit_jump ctx b e;
        decr ctx.nest;
        byte b 0x0b
  end
  else begin
    match (claim_depth ctx t, claim_depth ctx e) with
    | Some dt, Some de ->
        push_cond false;
        byte b 0x0d (* br_if *); uleb_int b dt;
        byte b 0x0c (* br *); uleb_int b de
    | Some dt, None ->
        push_cond false;
        byte b 0x0d (* br_if *); uleb_int b dt;
        emit_jump ctx b e
    | None, Some de ->
        push_cond true;
        byte b 0x0d (* br_if *); uleb_int b de;
        emit_jump ctx b t
    | None, None ->
        if !(ctx.no_dispatch) then raise Region_fail;
        if !(ctx.structured)
           && ((t >= !(ctx.unit_lo) && t < !(ctx.unit_hi))
               || (e >= !(ctx.unit_lo) && e < !(ctx.unit_hi)))
        then raise Region_fail;
        if !(ctx.unit_of_seg).(t) = !(ctx.unit_of_seg).(e) then
          emit_jump ctx b t
        else begin
          byte b 0x41;
          sleb b (Int64.of_int !(ctx.unit_of_seg).(t));
          byte b 0x41;
          sleb b (Int64.of_int !(ctx.unit_of_seg).(e));
          push_cond false;
          byte b 0x1b (* select *);
          set_local b ctx.pc_local;
          byte b 0x0c;
          uleb_int b (!(ctx.n_units) - 1 - !(ctx.cur_unit) + !(ctx.nest))
        end
  end

(* comparison opcode for cmp+br fusion (unit 21): (opcode, float?) *)
let cmp_opcode ctx op a =
  let unsigned = unsigned_prim (value_prim ctx a) in
  match op with
  | Op_eq -> Some (0x51, false)
  | Op_ne -> Some (0x52, false)
  | Op_slt -> Some (0x53, false)
  | Op_ult -> Some (0x54, false)
  | Op_lt -> Some ((if unsigned then 0x54 else 0x53), false)
  | Op_sgt -> Some (0x55, false)
  | Op_ugt -> Some (0x56, false)
  | Op_gt -> Some ((if unsigned then 0x56 else 0x55), false)
  | Op_sle -> Some (0x57, false)
  | Op_ule -> Some (0x58, false)
  | Op_sge -> Some (0x59, false)
  | Op_uge -> Some (0x5a, false)
  | Op_fcmp_eq -> Some (0x61, true)
  | Op_fcmp_ne -> Some (0x62, true)
  | Op_fcmp_lt -> Some (0x63, true)
  | Op_fcmp_le -> Some (0x65, true)
  | Op_fcmp_gt -> Some (0x64, true)
  | Op_fcmp_ge -> Some (0x66, true)
  | _ -> None

(* negated integer compare opcode: eq<->ne lt<->ge gt<->le *)
let cmp_opcode_neg = function
  | 0x51 -> 0x52 | 0x52 -> 0x51
  | 0x53 -> 0x59 | 0x59 -> 0x53
  | 0x54 -> 0x5a | 0x5a -> 0x54
  | 0x55 -> 0x57 | 0x57 -> 0x55
  | 0x56 -> 0x58 | 0x58 -> 0x56
  | op -> op

let rename_value f = function
    | Reg r -> Reg (f r)
    | v -> v

let rename_body f lf = function
    | Alloc { dst; size; stack; arena } ->
        Alloc { dst = f dst; size = rename_value f size; stack; arena }
    | Load { dst; base; offset; ty; is_take } ->
        Load { dst = f dst; base = f base; offset; ty; is_take }
    | Store { base; offset; value; ty } ->
        Store { base = f base; offset; value = rename_value f value; ty }
    | Atomic_load { dst; base; offset; ty; ordering } ->
        Atomic_load { dst = f dst; base = f base; offset; ty; ordering }
    | Atomic_store { base; offset; value; ordering; ty } ->
        Atomic_store { base = f base; offset;
                       value = rename_value f value; ordering; ty }
    | Cmpxchg { dst; ok; base; offset; expected; new_value; ty;
                succ_ordering; fail_ordering } ->
        Cmpxchg { dst = f dst;
                  ok = (match ok with Some r -> Some (f r) | None -> None);
                  base = f base; offset;
                  expected = rename_value f expected;
                  new_value = rename_value f new_value; ty;
                  succ_ordering; fail_ordering }
    | Atomic_rmw { dst; base; offset; value; rmw_op; ordering; ty } ->
        Atomic_rmw { dst = f dst; base = f base; offset;
                     value = rename_value f value; rmw_op; ordering; ty }
    | Fence o -> Fence o
    | Borrow { dst; src; mut } -> Borrow { dst = f dst; src = f src; mut }
    | Move_inst r -> Move_inst (f r)
    | Release r -> Release (f r)
    | Assign { dst; src } -> Assign { dst = f dst; src = rename_value f src }
    | Op { dst; op; a; b; c; target_ty } ->
        Op { dst = f dst; op; a = rename_value f a;
             b = (match b with Some v -> Some (rename_value f v) | None -> None);
             c = (match c with Some v -> Some (rename_value f v) | None -> None);
             target_ty }
    | Ptr_add { dst; base; off } ->
        Ptr_add { dst = f dst; base = f base; off = rename_value f off }
    | Jmp l -> Jmp (lf l)
    | Br { cond; then_label; else_label } ->
        Br { cond = f cond; then_label = lf then_label;
             else_label = lf else_label }
    | Br_null { reg; null_label; notnull_label } ->
        Br_null { reg = f reg; null_label = lf null_label;
                  notnull_label = lf notnull_label }
    | Call _ | Call_indirect _ | Try_op _ | Try_bare _ | Early_return
    | Va_op _ | Native _ | Transfer _ as b -> b
    | Panic v -> Panic (rename_value f v)
    | Panic_msg { code; msg; len } ->
        Panic_msg { code = rename_value f code;
                    msg = (match msg with
                           | Some v -> Some (rename_value f v) | None -> None);
                    len = (match len with
                           | Some v -> Some (rename_value f v) | None -> None) }
    | Return v ->
        Return (match v with Some v -> Some (rename_value f v) | None -> None)
    | Raw_cast { dst; src } -> Raw_cast { dst = f dst; src = f src }
    | Assume_safe { dst; src } -> Assume_safe { dst = f dst; src = f src }
    | Assume_borrow { dst; src; mut } ->
        Assume_borrow { dst = f dst; src = f src; mut }
    | Memcpy { dst; src; n } ->
        Memcpy { dst = rename_value f dst; src = rename_value f src;
                 n = rename_value f n }
    | Memset { dst; val_byte; n } ->
        Memset { dst = rename_value f dst;
                 val_byte = rename_value f val_byte;
                 n = rename_value f n }
    | Memmove { dst; src; n } ->
        Memmove { dst = rename_value f dst; src = rename_value f src;
                  n = rename_value f n }
    | Rdtsc r -> Rdtsc (f r)
    | Label l -> Label (lf l)


(* unit 181: Call arg emission as a top-level zip walk over
   params+args (was List.iteri closure + List.length/List.nth
   per arg at every Call site; extra args past the params and
   unknown callees take WI64, verbatim) *)
let rec emit_call_args ctx b params args =
  match args with
  | [] -> ()
  | arg :: rest ->
      let (to_w, params') =
        match params with
        | prm :: ps -> (wty_of_prim prm.pty, ps)
        | [] -> (WI64, [])
      in
      emit_value_as ctx b arg.aval to_w;
      emit_call_args ctx b params' rest

(* unit 181: indirect arg emission zip walk (was List.iter2
   closure per site; length mismatch raises as List.iter2) *)
let rec emit_args_wty ctx b args params =
  match args, params with
  | [], [] -> ()
  | arg :: ar, w :: pr ->
      emit_value_as ctx b arg.aval w;
      emit_args_wty ctx b ar pr
  | _ -> invalid_arg "List.iter2"

(* unit 181: consumer-slot arg scans/emission at top level
   (was List.exists/exists2/iteri/iter2 closures + List.length/
   List.nth per arg in emit_consumer_slot; slot/spill choice
   and raise-on-length-mismatch verbatim) *)
let rec args_has_reg dst = function
  | [] -> false
  | arg :: rest -> arg.aval = Reg dst || args_has_reg dst rest

let rec emit_call_args_slot ctx b params args dst slot =
  match args with
  | [] -> ()
  | arg :: rest ->
      let (to_w, params') =
        match params with
        | prm :: ps -> (wty_of_prim prm.pty, ps)
        | [] -> (WI64, [])
      in
      if arg.aval = Reg dst then slot b to_w
      else emit_value_as ctx b arg.aval to_w;
      emit_call_args_slot ctx b params' rest dst slot

let rec args_slot_float dst args params =
  match args, params with
  | [], [] -> false
  | arg :: ar, w :: pr ->
      (arg.aval = Reg dst && w <> WI64)
      || args_slot_float dst ar pr
  | _ -> invalid_arg "List.exists2"

let rec emit_args_wty_slot ctx b args params dst slot spilled =
  match args, params with
  | [], [] -> ()
  | arg :: ar, w :: pr ->
      if arg.aval = Reg dst then
        if spilled then begin
          get_local b ctx.tmp_local;
          emit_convert b WI64 w
        end
        else slot b w
      else emit_value_as ctx b arg.aval w;
      emit_args_wty_slot ctx b ar pr dst slot spilled
  | _ -> invalid_arg "List.iter2"

let rec emit_inst ctx b seg_idx is_last (inst : instruction) =
  match inst.body with
  | Alloc { dst; size; stack = _; arena = _ } ->
      (match ctx.alloc_helper with
       | Some idx ->
           (match alloc_size_fold size with
            | Some folded ->
                (* unit 38: inline exact-fit head pop at helper
                   call sites (the helper body is too big for V8
                   to inline; the churn pattern hits the head),
                   miss falls back to the $alloc helper *)
                let cur = ctx.aux_local in
                let prev = ctx.aux_local + 1 in
                byte b 0x02; byte b 0x40; (* block done *)
                byte b 0x02; byte b 0x40; (* block miss *)
                global_get b 1;
                byte b 0x22 (* local.tee *); uleb_int b cur;
                byte b 0x50 (* i64.eqz *);
                byte b 0x0d; uleb_int b 0 (* br_if miss *);
                load_i64_at b cur 0;
                i64_const b folded;
                byte b 0x51 (* i64.eq *);
                byte b 0x04; byte b 0x40; (* if head exact: pop *)
                load_i64_at b cur 8; global_set b 1;
                store_i64_at b cur 8 (fun () -> i64_const b heap_magic);
                get_local b cur; i64_const b 16L; byte b 0x7c;
                set_reg ctx b dst;
                byte b 0x0c; uleb_int b 2 (* br done *);
                byte b 0x0b;
                (* second node exact (alternating size classes) *)
                get_local b cur; set_local b prev;
                load_i64_at b cur 8;
                byte b 0x22 (* local.tee *); uleb_int b cur;
                byte b 0x50 (* i64.eqz *);
                byte b 0x0d; uleb_int b 0 (* br_if miss *);
                load_i64_at b cur 0;
                i64_const b folded;
                byte b 0x52 (* i64.ne *);
                byte b 0x0d; uleb_int b 0 (* br_if miss *);
                store_i64_at b prev 8 (fun () -> load_i64_at b cur 8);
                store_i64_at b cur 8 (fun () -> i64_const b heap_magic);
                get_local b cur; i64_const b 16L; byte b 0x7c;
                set_reg ctx b dst;
                byte b 0x0c; uleb_int b 1 (* br done *);
                byte b 0x0b; (* end block miss *)
                i64_const b folded;
                byte b 0x10 (* call $alloc *);
                uleb_int b idx;
                set_reg ctx b dst;
                byte b 0x0b (* end block done *)
            | None ->
                emit_value_as ctx b size WI64;
                byte b 0x10 (* call $alloc *);
                uleb_int b idx;
                set_reg ctx b dst)
       | None -> emit_alloc_gen ctx b dst size None false)
  | Load { dst; base; offset; ty; is_take = _ } ->
      if reg_mem ctx ctx.fallible_regs base && offset = 0L then begin
        get_local b (status_exn ctx base);
        emit_convert b WI64 (wty_of_prim ty);
        set_reg ctx b dst
      end
      else if reg_mem ctx ctx.fallible_regs base && offset = 8L then begin
        emit_reg_as ctx b base (wty_of_prim ty);
        set_reg ctx b dst
      end
      else emit_load ctx b dst base offset ty
  | Store { base; offset; value; ty } ->
      emit_store ctx b base offset value (match ty with Some t -> t | None -> I64)
  | Atomic_load { dst; base; offset; ty; ordering = _ } ->
      emit_load ctx b dst base offset ty
  | Atomic_store { base; offset; value; ordering = _; ty } ->
      emit_store ctx b base offset value (match ty with Some t -> t | None -> I64)
  | Cmpxchg { dst; ok; base; offset; expected; new_value; ty; _ } ->
      let ty = match ty with Some t -> t | None -> I64 in
      emit_load ctx b dst base offset ty;
      (* if dst == expected then store new *)
      emit_reg_as ctx b dst WI64;
      emit_value_as ctx b expected WI64;
      byte b 0x51;
      (match ok with
       | Some okreg ->
           byte b 0x22 (* local.tee *);
           uleb_int b ctx.tmp32_local;
           byte b 0xad;
           set_reg ctx b okreg;
           get_local b ctx.tmp32_local
       | None -> ());
      byte b 0x04;
      byte b 0x40;
      emit_store ctx b base offset new_value ty;
      byte b 0x0b
  | Atomic_rmw { dst; base; offset; value; rmw_op; ordering = _; ty } ->
      let ty = match ty with Some t -> t | None -> I64 in
      emit_load ctx b dst base offset ty;
      let mem_off = emit_addr ctx b base offset in
      (match rmw_op with
       | Rmw_xchg -> emit_value_as ctx b value WI64
       | Rmw_add | Rmw_sub | Rmw_and | Rmw_or | Rmw_xor ->
           emit_reg_as ctx b dst WI64;
           emit_value_as ctx b value WI64;
           byte b
             (match rmw_op with
              | Rmw_add -> 0x7c
              | Rmw_sub -> 0x7d
              | Rmw_and -> 0x83
              | Rmw_or -> 0x84
              | _ -> 0x85)
       | Rmw_min | Rmw_max | Rmw_umin | Rmw_umax ->
           emit_reg_as ctx b dst WI64;
           emit_value_as ctx b value WI64;
           emit_reg_as ctx b dst WI64;
           emit_value_as ctx b value WI64;
           byte b
             (match rmw_op with
              | Rmw_min -> 0x53
              | Rmw_max -> 0x55
              | Rmw_umin -> 0x54
              | _ -> 0x56);
           byte b 0x1b (* select *));
      let (op, align) = store_opcode ty in
      byte b op;
      uleb_int b align;
      uleb_int b mem_off
  | Fence _ -> ()
  | Borrow { dst; src; mut = _ } ->
      (* `dst = &CONST` flattens to Borrow with src = const name;
         interp resolves frame first, then const table *)
      (match Hashtbl.find_opt ctx.lay.const_addr src with
       | Some addr when not (reg_mem ctx ctx.defined_regs src) ->
           i64_const b (Int64.of_int addr);
           emit_convert b WI64 (wty_of_prim (prim_of_reg ctx dst))
       | _ -> emit_reg_as ctx b src (wty_of_prim (prim_of_reg ctx dst)));
      set_reg ctx b dst;
      (match (status_of ctx src, status_of ctx dst) with
       | Some si, Some di -> get_local b si; set_local b di
       | _ -> ())
  | Release r ->
      (* must-owning provenance (see owning_regs_of): borrowed /
         interior / load / arena / float registers emit
         nothing; owning registers recycle through the runtime
         range+magic+size validation in emit_release *)
      if is_float (prim_of_reg ctx r) || not (reg_mem ctx ctx.owning_regs r)
      then ()
      else if reg_mem ctx ctx.fresh_regs r then
        emit_release_fresh ctx b r
      else
        (match ctx.release_helper with
         | Some idx ->
             emit_reg_as ctx b r WI64;
             byte b 0x10 (* call $release *);
             uleb_int b idx
         | None -> emit_release ctx b r)
  | Move_inst _ | Transfer _ -> ()
  | Assign { dst; src } ->
      emit_value_as ctx b src (wty_of_prim (prim_of_reg ctx dst));
      set_reg ctx b dst;
      (match src with
       | Reg r ->
           (match (status_of ctx r, status_of ctx dst) with
            | Some si, Some di -> get_local b si; set_local b di
            | _ -> ())
       | _ -> ())
  | Op { dst; op; a; b = bop; c = cop; target_ty } ->
      emit_op ctx b dst op a bop cop target_ty
  | Ptr_add { dst; base; off } ->
      emit_reg_as ctx b base WI64;
      emit_value_as ctx b off WI64;
      byte b 0x7c;
      set_reg ctx b dst
  | Jmp label ->
      (* unit 21 fallthrough: a tail jmp to the next segment is a
         no-op, execution falls through the block end into it
         (unless claimed, unit 22 loop exit) *)
      let target = segment_of ctx label in
      if is_last && target = seg_idx + 1 && claim_depth ctx target = None
      then ()
      else emit_jump ctx b target
  | Br { cond; then_label; else_label } ->
      emit_br2 ctx b seg_idx is_last
        (segment_of ctx then_label) (segment_of ctx else_label)
        (fun negated ->
           emit_reg_as ctx b cond WI64;
           byte b 0x50 (* i64.eqz *);
           if not negated then byte b 0x45 (* i32.eqz *))
  | Br_null { reg; null_label; notnull_label } ->
      emit_br2 ctx b seg_idx is_last
        (segment_of ctx null_label) (segment_of ctx notnull_label)
        (fun negated ->
           emit_reg_as ctx b reg WI64;
           byte b 0x50 (* i64.eqz *);
           if negated then byte b 0x45 (* i32.eqz *))
  | Call { dst; func; args } ->
      let callee = Hashtbl.find_opt ctx.lay.sig_of func in
      let idx =
        match Hashtbl.find_opt ctx.lay.func_index func with
        | Some i -> i
        | None -> error "wasm: call to unknown function @%s in @%s" func ctx.sig_.fname
      in
      emit_call_args ctx b
        (match callee with Some s -> s.params | None -> []) args;
      byte b 0x10 (* call *);
      uleb_int b idx;
      let result_ty = match callee with Some s -> s.return_ty | None -> I64 in
      let fallible = match callee with Some s -> s.return_fallible | None -> false in
      if fallible then
        (* stack: status, payload *)
        (match dst with
         | Some r ->
             set_reg ctx b r;
             (match status_of ctx r with
              | Some si -> set_local b si
              | None -> byte b 0x1a)
         | None -> byte b 0x1a; byte b 0x1a)
      else
        (match dst with
         | Some r ->
             if result_ty = Void then i64_const b 0L;
             set_reg ctx b r
         | None -> if result_ty <> Void then byte b 0x1a)
  | Call_indirect { dst; fn; args; carried_sig } ->
      let (params, results, fallible) =
        indirect_type ctx.intern ctx.lay ctx.reg_prim dst args carried_sig
      in
      let tidx =
        match Hashtbl.find_opt ctx.type_index_of (params, results) with
        | Some i -> i
        | None -> error "wasm: call_indirect type not registered in @%s" ctx.sig_.fname
      in
      emit_indirect_guarded ctx b ~params ~results ~tidx
        ~candidates:(devirt_candidates ctx params results)
        ~emit_fn:(fun w -> emit_value_as ctx b fn w)
        ~emit_args:(fun () -> emit_args_wty ctx b args params)
        ~emit_hit:(devirt_hit_emitter ctx b ~results ~args
                     ~spill:None);
      if fallible then
        (match dst with
         | Some r ->
             set_reg ctx b r;
             (match status_of ctx r with
              | Some si -> set_local b si
              | None -> byte b 0x1a)
         | None -> byte b 0x1a; byte b 0x1a)
      else (match dst with Some r -> set_reg ctx b r | None -> ())
  | Try_op { dst = _; src } | Try_bare src as try_inst ->
      let si =
        match status_of ctx src with
        | Some si -> si
        | None ->
            error "wasm: try on non-fallible register %s in @%s" src ctx.sig_.fname
      in
      get_local b si;
      byte b 0x50 (* i64.eqz *);
      byte b 0x45 (* i32.eqz *);
      byte b 0x04; byte b 0x40; (* if status <> 0 *)
      if ctx.sig_.return_fallible then begin
        get_local b si;
        let payload_w =
          if ctx.sig_.return_ty = Void then WI64
          else wty_of_prim ctx.sig_.return_ty
        in
        emit_reg_as ctx b src payload_w
      end
      else
        (match result_wtys ctx.sig_.return_ty with
         | [] -> ()
         | [ w ] -> get_local b si; emit_convert b WI64 w
         | _ -> ());
      byte b 0x0f (* return *);
      byte b 0x0b;
      (match try_inst with
       | Try_op { dst; src } ->
           emit_reg_as ctx b src (wty_of_prim (prim_of_reg ctx dst));
           set_reg ctx b dst
       | _ -> ())
  | Early_return ->
      if ctx.sig_.return_fallible then begin
        i64_const b 1L;
        (match sig_result_wtys ctx.sig_ with
         | [ _; WF64 ] -> byte b 0x44; for _ = 1 to 8 do byte b 0 done
         | [ _; WF32 ] -> byte b 0x43; for _ = 1 to 4 do byte b 0 done
         | _ -> i64_const b 0L)
      end
      else
        (match result_wtys ctx.sig_.return_ty with
         | [] -> ()
         | [ WF64 ] ->
             byte b 0x44;
             for _ = 1 to 8 do byte b 0 done
         | [ WF32 ] ->
             byte b 0x43;
             for _ = 1 to 4 do byte b 0 done
         | _ -> i64_const b 1L);
      byte b 0x0f
  | Panic _ | Panic_msg _ -> byte b 0x00 (* unreachable *)
  | Return v when ctx.sig_.return_fallible ->
      let payload_w =
        if ctx.sig_.return_ty = Void then WI64
        else wty_of_prim ctx.sig_.return_ty
      in
      (match v with
       | Some (Reg r) when reg_mem ctx ctx.fallible_regs r ->
           get_local b (status_exn ctx r);
           emit_reg_as ctx b r payload_w
       | Some value -> i64_const b 0L; emit_value_as ctx b value payload_w
       | None ->
           i64_const b 0L;
           (match payload_w with
            | WF64 -> byte b 0x44; for _ = 1 to 8 do byte b 0 done
            | WF32 -> byte b 0x43; for _ = 1 to 4 do byte b 0 done
            | _ -> i64_const b 0L));
      byte b 0x0f
  | Return v ->
      (match (v, result_wtys ctx.sig_.return_ty) with
       | Some value, [ to_w ] -> emit_value_as ctx b value to_w
       | Some value, [] ->
           emit_value ctx b value;
           byte b 0x1a
       | None, [ WF64 ] ->
           byte b 0x44;
           for _ = 1 to 8 do byte b 0 done
       | None, [ WF32 ] ->
           byte b 0x43;
           for _ = 1 to 4 do byte b 0 done
       | None, [ _ ] -> i64_const b 0L
       | None, [] -> ()
       | _, _ -> ());
      byte b 0x0f
  | Raw_cast { dst; src } | Assume_safe { dst; src } ->
      emit_reg_as ctx b src (wty_of_prim (prim_of_reg ctx dst));
      set_reg ctx b dst;
      (match (status_of ctx src, status_of ctx dst) with
       | Some si, Some di -> get_local b si; set_local b di
       | _ -> ())
  | Assume_borrow { dst; src; mut = _ } ->
      emit_reg_as ctx b src (wty_of_prim (prim_of_reg ctx dst));
      set_reg ctx b dst
  | Memcpy { dst; src; n } | Memmove { dst; src; n } ->
      emit_value_as ctx b dst WI32;
      emit_value_as ctx b src WI32;
      emit_value_as ctx b n WI32;
      byte b 0xfc;
      uleb_int b 10 (* memory.copy *);
      byte b 0x00;
      byte b 0x00
  | Memset { dst; val_byte; n } ->
      emit_value_as ctx b dst WI32;
      emit_value_as ctx b val_byte WI32;
      emit_value_as ctx b n WI32;
      byte b 0xfc;
      uleb_int b 11 (* memory.fill *);
      byte b 0x00
  | Va_op { what; _ } ->
      error "wasm: %s not supported yet in @%s" what ctx.sig_.fname
  | Rdtsc dst ->
      (match Hashtbl.find_opt ctx.lay.func_index "sa_time_unix_ns" with
       | Some idx ->
           byte b 0x10 (* call *);
           uleb_int b idx;
           byte b 0x42 (* i64.const *);
           sleb b 1000L;
           byte b 0x80 (* i64.div_u: ns -> us, interp rdtsc unit *);
           set_reg ctx b dst
       | None -> error "wasm: rdtsc without clock import in @%s" ctx.sig_.fname)
  | Label _ -> ()
  | Native text ->
      (* LLVM-style inline asm escape: an empty template is a no-op,
         matching the interpreter and the asm backend; anything else
         has no wasm translation and must fail loudly instead of
         silently dropping the instruction. *)
      let trimmed = String.trim text in
      let empty_template =
        trimmed = ""
        || (try
              let i = String.index trimmed '"' in
              let j = String.index_from trimmed (i + 1) '"' in
              j = i + 1
            with Not_found -> false)
      in
      if empty_template then ()
      else
        error "wasm: native escape with non-empty inline asm not supported \
               in @%s: %s" ctx.sig_.fname trimmed

(* unit 91b guarded devirtualization: call_indirect dispatch
   costs ~4.8ns/iter over a direct call in-process (91a pricing;
   indirect_big ~= indirect).  When address-taken candidates of
   this exact wasm type exist, compare fn against each candidate
   index and direct-call on a hit (TurboFan can then inline a
   leaf); any other fn value takes the original call_indirect,
   so semantics (incl. traps on bad index/type) are unchanged.
   emit_fn/emit_args must be re-emittable with no side effects
   (regs/consts, or a spilled tmp local in the consumer path). *)
and ei_indirect b tidx emit_fn emit_args =
  emit_args ();
  emit_fn WI32;
  byte b 0x11 (* call_indirect *);
  uleb_int b tidx;
  uleb_int b 0

and ei_blocktype ctx b results =
  match results with
  | [] -> byte b 0x40
  | [ w ] -> byte b (wty_byte w)
  | _ ->
      (match Hashtbl.find_opt ctx.type_index_of ([], results) with
       | Some i -> sleb b (Int64.of_int i)
       | None ->
           error "wasm: devirt block type not registered in @%s"
             ctx.sig_.fname)

(* unit 188: devirt guard walk at top level (was emit_indirect/
   blocktype/guard closures per guarded indirect call; byte
   order and raise points verbatim) *)
and ei_guard ctx b results tidx emit_fn emit_args emit_hit = function
  | [] -> ei_indirect b tidx emit_fn emit_args
  | (fname, idx) :: rest ->
      emit_fn WI64;
      i64_const b (Int64.of_int idx);
      byte b 0x51 (* i64.eq *);
      byte b 0x04 (* if *); ei_blocktype ctx b results;
      if not (emit_hit fname idx) then begin
        emit_args ();
        byte b 0x10 (* call *); uleb_int b idx
      end;
      byte b 0x05 (* else *);
      ei_guard ctx b results tidx emit_fn emit_args emit_hit rest;
      byte b 0x0b (* end *)

and emit_indirect_guarded ctx b ~params:_ ~results ~tidx ~candidates
    ~emit_fn ~emit_args ~emit_hit =
  match candidates with
  | [] -> ei_indirect b tidx emit_fn emit_args
  | _ -> ei_guard ctx b results tidx emit_fn emit_args emit_hit candidates

and devirt_candidates' lay params results =
  match Hashtbl.find_opt lay.devirt (params, results) with
  | Some l -> l | None -> []

and devirt_candidates ctx params results =
  devirt_candidates' ctx.lay params results

(* unit 91c: guard-hit emitter -- inline a straight-line leaf
   candidate body in the guard branch instead of direct-calling
   it (TurboFan does not inline an address-taken callee through
   the guard; Liftoff pays the call).  Renamed regs share one
   __dvi_ local set per caller (body has no calls, so reuse is
   safe); emit_function pre-registers them.  Returns false when
   the candidate is not inlineable, caller direct-calls. *)
and devirt_hit_emitter ctx b ~results ~args ~spill fname _idx =
  match Hashtbl.find_opt ctx.lay.sig_of fname with
  | Some cs
    when List.length cs.params = List.length args
         && leaf_straightline_ok ctx.m cs ->
      let f r = "__dvi_" ^ r in
      dvi_params ctx b spill cs.params args;
      let (start, stop) = func_range ctx.m cs in
      for i = start to stop - 1 do
        let ci = ctx.m.insts.(i) in
        match ci.body with
        | Label _ -> ()
        | Return v ->
            (match results, v with
             | [ w ], Some v -> emit_value_as ctx b (rename_value f v) w
             | [ w ], None -> emit_value_as ctx b (Imm 0L) w
             | [], Some v ->
                 emit_value_as ctx b (rename_value f v) WI64;
                 byte b 0x1a (* drop *)
             | _ -> ())
        | _ ->
            emit_inst ctx b 0 false
              { ci with body = rename_body f f ci.body }
      done;
      true
  | _ -> false

(* unit 182: guard-hit param/arg zip walk (was List.iteri
   closure + args_get List.nth per param); spill arg reads the
   tmp local, unregistered dvi local drops, verbatim *)
and dvi_params ctx b spill params args =
  match params, args with
  | [], _ | _, [] -> ()
  | prm :: params, arg :: args ->
      (match spill with
       | Some dst when arg.aval = Reg dst ->
           get_local b ctx.tmp_local;
           emit_convert b WI64 WI64
       | _ -> emit_value_as ctx b arg.aval WI64);
      (match local_of ctx ("__dvi_" ^ prm.pname) with
       | Some li -> set_local b li
       | None -> byte b 0x1a (* drop: unregistered, cannot happen *));
      dvi_params ctx b spill params args


(* register prim-type inference; unit 153: set/get/value_t and
   the usage/arg-float walks at top level (were closures per
   function), usage call args walked in parallel with params
   (was List.length + List.nth per argument) *)
let prim_set it tbl r t =
  let i = id_of it r in
  if tbl.(i) = None then tbl.(i) <- Some t

let prim_get it tbl r =
  match tbl.(id_of it r) with Some t -> t | None -> I64

let prim_value_t it tbl = function
  | Reg r -> prim_get it tbl r
  | Const_ref _ -> Ptr
  | Float_lit _ -> F64
  | _ -> I64

let rec prim_usage_args last args params =
  match args, params with
  | [], _ | _, [] -> last
  | arg :: args, prm :: params ->
      let last =
        match arg.aval with
        | Reg r -> (r, prm.pty) :: List.remove_assoc r last
        | _ -> last
      in
      prim_usage_args last args params

let rec prim_usage_apply it usage = function
  | [] -> ()
  | (r, t) :: rest -> prim_set it usage r t; prim_usage_apply it usage rest

let rec prim_arg_float it tbl = function
  | [] -> None
  | arg :: rest ->
      (match arg.aval with
       | Reg ar ->
           (match prim_get it tbl ar with
            | (F32 | F64) as t -> Some t
            | _ -> prim_arg_float it tbl rest)
       | Float_lit _ -> Some F64
       | _ -> prim_arg_float it tbl rest)

(* unit 157: infer walks at top level with a state record
   (was three List.iter closures + set/get/value_t partial
   applications per function); arm order and first-set-wins
   semantics verbatim, usage table still lazy *)
type prim_state = {
  pr_it : reg_intern;
  pr_lay : layout;
  pr_sig : func_sig;
  pr_insts : instruction list;
  pr_tbl : prim_type option array;
  mutable pr_usage : prim_type option array option;
}

let rec prim_params st = function
  | [] -> ()
  | p :: rest ->
      prim_set st.pr_it st.pr_tbl p.pname p.pty;
      prim_params st rest

let rec prim_usage_walk st usage = function
  | [] -> ()
  | inst :: rest ->
      (match inst.body with
       | Return (Some (Reg r)) ->
           if st.pr_sig.return_ty <> Void then
             prim_set st.pr_it usage r st.pr_sig.return_ty
       | Op { op; a; b; _ }
         when (match op with
               | Op_fadd | Op_fsub | Op_fmul | Op_fdiv
               | Op_fneg | Op_fcmp_eq | Op_fcmp_ne
               | Op_fcmp_lt | Op_fcmp_le | Op_fcmp_gt
               | Op_fcmp_ge | Op_fptosi | Op_fptrunc -> true
               | _ -> false) ->
           (match a with
            | Reg r -> prim_set st.pr_it usage r F64 | _ -> ());
           (match b with
            | Some (Reg r) -> prim_set st.pr_it usage r F64
            | _ -> ())
       | Store { value = Reg r; ty = Some t; _ } ->
           prim_set st.pr_it usage r t
       | Call { func; args; _ } ->
           (match Hashtbl.find_opt st.pr_lay.sig_of func with
            | Some cs ->
                prim_usage_apply st.pr_it usage
                  (prim_usage_args [] args cs.params)
            | None -> ())
       | Br { cond; _ } -> prim_set st.pr_it usage cond I1
       | _ -> ());
      prim_usage_walk st usage rest

let prim_usage_tys st =
  match st.pr_usage with
  | Some usage -> usage
  | None ->
      let usage = Array.make (intern_size st.pr_it) None in
      prim_usage_walk st usage st.pr_insts;
      st.pr_usage <- Some usage;
      usage

let rec prim_walk st = function
  | [] -> ()
  | inst :: rest ->
      let it = st.pr_it and tbl = st.pr_tbl in
      (match inst.body with
       | Alloc { dst; _ } -> prim_set it tbl dst Ptr
       | Load { dst; ty; _ } -> prim_set it tbl dst ty
       | Atomic_load { dst; ty; _ } -> prim_set it tbl dst ty
       | Cmpxchg { dst; ok; ty; _ } ->
           prim_set it tbl dst (match ty with Some t -> t | None -> I64);
           (match ok with Some r -> prim_set it tbl r I1 | None -> ())
       | Atomic_rmw { dst; ty; _ } ->
           prim_set it tbl dst (match ty with Some t -> t | None -> I64)
       | Borrow { dst; src; _ } -> prim_set it tbl dst (prim_get it tbl src)
       | Assign { dst; src } ->
           prim_set it tbl dst (prim_value_t it tbl src)
       | Raw_cast { dst; src } | Assume_safe { dst; src } ->
           prim_set it tbl dst (prim_get it tbl src)
       | Assume_borrow { dst; src; _ } ->
           prim_set it tbl dst (prim_get it tbl src)
       | Ptr_add { dst; _ } -> prim_set it tbl dst Ptr
       | Op { dst; op; a; target_ty; _ } ->
           let t =
             if op_is_compare op then I1
             else
               match target_ty with
               | Some t -> t
               | None ->
                   (match op with
                    | Op_fadd | Op_fsub | Op_fmul | Op_fdiv | Op_fneg
                    | Op_sitofp | Op_uitofp | Op_fpext -> F64
                    | Op_fptosi -> I64
                    | _ -> prim_value_t it tbl a)
           in
           prim_set it tbl dst t
       | Call { dst = Some r; func; _ } ->
           let t =
             match Hashtbl.find_opt st.pr_lay.sig_of func with
             | Some sg -> if sg.return_ty = Void then I64 else sg.return_ty
             | None -> I64
           in
           prim_set it tbl r t
       | Call_indirect { dst = Some r; args; carried_sig; _ } ->
           if tbl.(id_of it r) = None then begin
             let carried_ty =
               match carried_sig with
               | Some nm ->
                   (match Hashtbl.find_opt st.pr_lay.sig_of nm with
                    | Some cs -> Some cs.return_ty
                    | None -> None)
               | None -> None
             in
             let usage_ty = (prim_usage_tys st).(id_of it r) in
             let arg_float = prim_arg_float it tbl args in
             prim_set it tbl r
               (match carried_ty with
                | Some t when t <> Void -> t
                | _ ->
                    (match usage_ty, arg_float with
                     | Some F64, Some F32 -> F32
                     | Some t, _ -> t
                     | None, Some t -> t
                     | None, None -> I64))
           end
       | Try_op { dst; src } -> prim_set it tbl dst (prim_get it tbl src)
       | _ -> ());
      prim_walk st rest

let infer_reg_prims it lay (sig_ : func_sig) (insts : instruction list) =
  let st =
    { pr_it = it; pr_lay = lay; pr_sig = sig_; pr_insts = insts;
      pr_tbl = Array.make (intern_size it) None; pr_usage = None }
  in
  prim_params st sig_.params;
  (* unit 96e/153: one pass suffices (see git history) *)
  prim_walk st insts;
  st.pr_tbl

(* unit 169: top-level state walk (was add/add_value closures +
   order ref + List.iter closure per call; collect order and
   per-instruction add order verbatim) *)
type cr_state = {
  cr_seen : (string, unit) Hashtbl.t;
  mutable cr_order : string list;
}

let cr_add st r =
  (* unit 112: single lookup (was mem + add) *)
  match Hashtbl.find_opt st.cr_seen r with
  | Some () -> ()
  | None ->
      Hashtbl.add st.cr_seen r ();
      st.cr_order <- r :: st.cr_order

let cr_add_value st = function Reg r -> cr_add st r | _ -> ()

let rec cr_args st = function
  | [] -> ()
  | arg :: rest -> cr_add_value st arg.aval; cr_args st rest

let rec cr_params st = function
  | [] -> ()
  | p :: rest -> cr_add st p.pname; cr_params st rest

let rec cr_walk st = function
  | [] -> ()
  | inst :: rest ->
      (match inst.body with
       | Alloc { dst; size; _ } -> cr_add st dst; cr_add_value st size
       | Load { dst; base; _ } -> cr_add st dst; cr_add st base
       | Store { base; value; _ } -> cr_add st base; cr_add_value st value
       | Atomic_load { dst; base; _ } -> cr_add st dst; cr_add st base
       | Atomic_store { base; value; _ } -> cr_add st base; cr_add_value st value
       | Cmpxchg { dst; ok; base; expected; new_value; _ } ->
           cr_add st dst;
           (match ok with Some r -> cr_add st r | None -> ());
           cr_add st base; cr_add_value st expected; cr_add_value st new_value
       | Atomic_rmw { dst; base; value; _ } -> cr_add st dst; cr_add st base; cr_add_value st value
       | Borrow { dst; src; _ } -> cr_add st dst; cr_add st src
       | Move_inst r | Release r -> cr_add st r
       | Assign { dst; src } -> cr_add st dst; cr_add_value st src
       | Op { dst; a; b; c; _ } ->
           cr_add st dst; cr_add_value st a;
           (match b with Some v -> cr_add_value st v | None -> ());
           (match c with Some v -> cr_add_value st v | None -> ())
       | Ptr_add { dst; base; off } -> cr_add st dst; cr_add st base; cr_add_value st off
       | Br { cond; _ } -> cr_add st cond
       | Br_null { reg; _ } -> cr_add st reg
       | Call { dst; args; _ } ->
           (match dst with Some r -> cr_add st r | None -> ());
           cr_args st args
       | Call_indirect { dst; fn; args; _ } ->
           (match dst with Some r -> cr_add st r | None -> ());
           cr_add_value st fn;
           cr_args st args
       | Try_op { dst; src } -> cr_add st dst; cr_add st src
       | Try_bare r -> cr_add st r
       | Panic v -> cr_add_value st v
       | Panic_msg { code; msg; len } ->
           cr_add_value st code;
           (match msg with Some v -> cr_add_value st v | None -> ());
           (match len with Some v -> cr_add_value st v | None -> ())
       | Return (Some v) -> cr_add_value st v
       | Raw_cast { dst; src } | Assume_safe { dst; src } -> cr_add st dst; cr_add st src
       | Assume_borrow { dst; src; _ } -> cr_add st dst; cr_add st src
       | Transfer { container; value_reg } -> cr_add st container; cr_add st value_reg
       | Memcpy { dst; src; n } | Memmove { dst; src; n } ->
           cr_add_value st dst; cr_add_value st src; cr_add_value st n
       | Memset { dst; val_byte; n } ->
           cr_add_value st dst; cr_add_value st val_byte; cr_add_value st n
       | Rdtsc r -> cr_add st r
       | _ -> ());
      cr_walk st rest

let collect_regs (sig_ : func_sig) (insts : instruction list) =
  let st =
    { cr_seen = Hashtbl.create (reg_tbl_size (List.length insts));
      cr_order = [] }
  in
  cr_params st sig_.params;
  cr_walk st insts;
  List.rev st.cr_order

(* unit 114d: collect_regs order plus intern ids, seen as a
   bool array over ids (names already interned) *)
(* unit 188: collect_reg_ids walks at top level with state record
   (was add/add_value/List.iter closures per call; collect order
   verbatim.  No current caller -- kept, not deleted) *)
type cri_state = {
  cri_it : reg_intern;
  cri_seen : bool array;
  mutable cri_order : (string * int) list;
}

let cri_add st r =
  let i = id_of st.cri_it r in
  if not st.cri_seen.(i) then begin
    st.cri_seen.(i) <- true;
    st.cri_order <- (r, i) :: st.cri_order
  end

let cri_add_value st = function Reg r -> cri_add st r | _ -> ()

let rec cri_params st = function
  | [] -> ()
  | p :: rest -> cri_add st p.pname; cri_params st rest

let rec cri_args st = function
  | [] -> ()
  | arg :: rest -> cri_add_value st arg.aval; cri_args st rest

let rec cri_walk st = function
  | [] -> ()
  | inst :: rest ->
      (
       match inst.body with
       | Alloc { dst; size; _ } -> cri_add st dst; cri_add_value st size
       | Load { dst; base; _ } -> cri_add st dst; cri_add st base
       | Store { base; value; _ } -> cri_add st base; cri_add_value st value
       | Atomic_load { dst; base; _ } -> cri_add st dst; cri_add st base
       | Atomic_store { base; value; _ } -> cri_add st base; cri_add_value st value
       | Cmpxchg { dst; ok; base; expected; new_value; _ } ->
           cri_add st dst;
           (match ok with Some r -> cri_add st r | None -> ());
           cri_add st base; cri_add_value st expected; cri_add_value st new_value
       | Atomic_rmw { dst; base; value; _ } -> cri_add st dst; cri_add st base; cri_add_value st value
       | Borrow { dst; src; _ } -> cri_add st dst; cri_add st src
       | Move_inst r | Release r -> cri_add st r
       | Assign { dst; src } -> cri_add st dst; cri_add_value st src
       | Op { dst; a; b; c; _ } ->
           cri_add st dst; cri_add_value st a;
           (match b with Some v -> cri_add_value st v | None -> ());
           (match c with Some v -> cri_add_value st v | None -> ())
       | Ptr_add { dst; base; off } -> cri_add st dst; cri_add st base; cri_add_value st off
       | Br { cond; _ } -> cri_add st cond
       | Br_null { reg; _ } -> cri_add st reg
       | Call { dst; args; _ } ->
           (match dst with Some r -> cri_add st r | None -> ());
           cri_args st args
       | Call_indirect { dst; fn; args; _ } ->
           (match dst with Some r -> cri_add st r | None -> ());
           cri_add_value st fn;
           cri_args st args
       | Try_op { dst; src } -> cri_add st dst; cri_add st src
       | Try_bare r -> cri_add st r
       | Panic v -> cri_add_value st v
       | Panic_msg { code; msg; len } ->
           cri_add_value st code;
           (match msg with Some v -> cri_add_value st v | None -> ());
           (match len with Some v -> cri_add_value st v | None -> ())
       | Return (Some v) -> cri_add_value st v
       | Raw_cast { dst; src } | Assume_safe { dst; src } -> cri_add st dst; cri_add st src
       | Assume_borrow { dst; src; _ } -> cri_add st dst; cri_add st src
       | Transfer { container; value_reg } -> cri_add st container; cri_add st value_reg
       | Memcpy { dst; src; n } | Memmove { dst; src; n } ->
           cri_add_value st dst; cri_add_value st src; cri_add_value st n
       | Memset { dst; val_byte; n } ->
           cri_add_value st dst; cri_add_value st val_byte; cri_add_value st n
       | Rdtsc r -> cri_add st r
       | _ -> ());
      cri_walk st rest

let rec cri_split names ids = function
  | [] -> (names, ids)
  | (r, i) :: rest -> cri_split (r :: names) (i :: ids) rest

let collect_reg_ids it (sig_ : func_sig) (insts : instruction list) =
  let st =
    { cri_it = it;
      cri_seen = Array.make (intern_size it) false;
      cri_order = [] }
  in
  cri_params st sig_.params;
  cri_walk st insts;
  cri_split [] [] st.cri_order

(* unit 118: collect_reg_ids + use_counts + defined_regs + has_*
   flags in one insts scan (was three traversals in emit_function,
   each re-hashing every register name).  Collect order is exactly
   collect_reg_ids order; uses/defined semantics are use_counts /
   the unit 94d scan verbatim.  has_inline_release depends on
   owning/fresh/reg_prim, so release ids are collected for the
   caller to judge.  Arrays are sized at scan-time intern_size;
   consumers bounds-check (arr_mem / uses_of), and registers
   interned later (dvi extra) never occur in insts. *)
(* unit 155: collect walk at top level (was add/add_id/use/def/
   use_value closures + 7 refs allocated per call, one call per
   emitted function); state record + flags array instead *)
type cud_state = {
  cud_it : reg_intern;
  cud_seen : bool array;
  cud_uses : int array;
  cud_defined : bool array;
  mutable cud_order_names : string list;
  mutable cud_order_ids : int list;
  mutable cud_release_ids : int list;
  cud_flags : bool array; (* alloc, cmpxchg_ok, indirect, branch *)
}

let cud_add_id st r i =
  if not st.cud_seen.(i) then begin
    st.cud_seen.(i) <- true;
    st.cud_order_names <- r :: st.cud_order_names;
    st.cud_order_ids <- i :: st.cud_order_ids
  end

let cud_add st r = cud_add_id st r (id_of st.cud_it r)

let cud_use st r =
  let i = id_of st.cud_it r in
  cud_add_id st r i;
  st.cud_uses.(i) <- st.cud_uses.(i) + 1

let cud_def st r =
  let i = id_of st.cud_it r in
  cud_add_id st r i;
  st.cud_defined.(i) <- true

let cud_use_value st = function Reg r -> cud_use st r | _ -> ()

let rec cud_args st = function
  | [] -> ()
  | arg :: rest -> cud_use_value st arg.aval; cud_args st rest

let rec cud_walk st = function
  | [] -> ()
  | inst :: rest ->
      (match inst.body with
       | Alloc { dst; size; _ } ->
           st.cud_flags.(0) <- true; cud_def st dst;
           cud_use_value st size
       | Load { dst; base; _ } -> cud_def st dst; cud_use st base
       | Store { base; value; _ } ->
           cud_use st base; cud_use_value st value
       | Atomic_load { dst; base; _ } ->
           cud_def st dst; cud_use st base
       | Atomic_store { base; value; _ } ->
           cud_use st base; cud_use_value st value
       | Cmpxchg { dst; ok; base; expected; new_value; _ } ->
           cud_def st dst;
           (match ok with
            | Some r -> st.cud_flags.(1) <- true; cud_add st r
            | None -> ());
           cud_use st base; cud_use_value st expected;
           cud_use_value st new_value
       | Atomic_rmw { dst; base; value; _ } ->
           cud_def st dst; cud_use st base; cud_use_value st value
       | Borrow { dst; src; _ } -> cud_def st dst; cud_use st src
       | Move_inst r -> cud_add st r
       | Release r ->
           let i = id_of st.cud_it r in
           cud_add_id st r i;
           st.cud_release_ids <- i :: st.cud_release_ids
       | Assign { dst; src } -> cud_def st dst; cud_use_value st src
       | Op { dst; a; b; c; _ } ->
           cud_def st dst; cud_use_value st a;
           (match b with Some v -> cud_use_value st v | None -> ());
           (match c with Some v -> cud_use_value st v | None -> ())
       | Ptr_add { dst; base; off } ->
           cud_def st dst; cud_use st base; cud_use_value st off
       | Br { cond; _ } -> st.cud_flags.(3) <- true; cud_use st cond
       | Br_null { reg; _ } -> st.cud_flags.(3) <- true; cud_use st reg
       | Jmp _ -> st.cud_flags.(3) <- true
       | Call { dst; args; _ } ->
           (match dst with Some r -> cud_def st r | None -> ());
           cud_args st args
       | Call_indirect { dst; fn; args; _ } ->
           st.cud_flags.(2) <- true;
           (match dst with Some r -> cud_def st r | None -> ());
           cud_use_value st fn;
           cud_args st args
       | Try_op { dst; src } -> cud_def st dst; cud_use st src
       | Try_bare r -> cud_use st r
       | Panic v -> cud_use_value st v
       | Panic_msg { code; msg; len } ->
           cud_use_value st code;
           (match msg with Some v -> cud_use_value st v | None -> ());
           (match len with Some v -> cud_use_value st v | None -> ())
       | Return (Some v) -> cud_use_value st v
       | Raw_cast { dst; src } | Assume_safe { dst; src } ->
           cud_def st dst; cud_use st src
       | Assume_borrow { dst; src; _ } -> cud_def st dst; cud_use st src
       | Transfer { container; value_reg } ->
           cud_use st container; cud_use st value_reg
       | Memcpy { dst; src; n } | Memmove { dst; src; n } ->
           cud_use_value st dst; cud_use_value st src;
           cud_use_value st n
       | Memset { dst; val_byte; n } ->
           cud_use_value st dst; cud_use_value st val_byte;
           cud_use_value st n
       | Rdtsc r -> cud_def st r
       | _ -> ());
      cud_walk st rest

let rec cud_params st = function
  | [] -> ()
  | p :: rest ->
      let i = id_of st.cud_it p.pname in
      cud_add_id st p.pname i;
      st.cud_defined.(i) <- true;
      cud_params st rest

let collect_uses_defined it (sig_ : func_sig) (insts : instruction list) =
  let n = intern_size it in
  let st =
    { cud_it = it; cud_seen = Array.make n false;
      cud_uses = Array.make n 0; cud_defined = Array.make n false;
      cud_order_names = []; cud_order_ids = []; cud_release_ids = [];
      cud_flags = Array.make 4 false }
  in
  cud_params st sig_.params;
  cud_walk st insts;
  (List.rev st.cud_order_names, List.rev st.cud_order_ids, st.cud_uses,
   st.cud_defined, st.cud_flags.(0), st.cud_flags.(1),
   st.cud_flags.(2), st.cud_flags.(3), st.cud_release_ids)

(* unit 155: intern-ensure walk at top level (was add/add_value
   closures + List.iter closure per call; called per function
   from intern_of and rewrite_copies) *)
let ie_add it r = ignore (intern_id it r)

let ie_add_value it = function Reg r -> ie_add it r | _ -> ()

let rec ie_args it = function
  | [] -> ()
  | arg :: rest -> ie_add_value it arg.aval; ie_args it rest

let rec ie_walk it = function
  | [] -> ()
  | inst :: rest ->
      (match inst.body with
       | Alloc { dst; size; _ } -> ie_add it dst; ie_add_value it size
       | Load { dst; base; _ } -> ie_add it dst; ie_add it base
       | Store { base; value; _ } ->
           ie_add it base; ie_add_value it value
       | Atomic_load { dst; base; _ } -> ie_add it dst; ie_add it base
       | Atomic_store { base; value; _ } ->
           ie_add it base; ie_add_value it value
       | Cmpxchg { dst; ok; base; expected; new_value; _ } ->
           ie_add it dst;
           (match ok with Some r -> ie_add it r | None -> ());
           ie_add it base; ie_add_value it expected;
           ie_add_value it new_value
       | Atomic_rmw { dst; base; value; _ } ->
           ie_add it dst; ie_add it base; ie_add_value it value
       | Borrow { dst; src; _ } -> ie_add it dst; ie_add it src
       | Move_inst r | Release r -> ie_add it r
       | Assign { dst; src } -> ie_add it dst; ie_add_value it src
       | Op { dst; a; b; c; _ } ->
           ie_add it dst; ie_add_value it a;
           (match b with Some v -> ie_add_value it v | None -> ());
           (match c with Some v -> ie_add_value it v | None -> ())
       | Ptr_add { dst; base; off } ->
           ie_add it dst; ie_add it base; ie_add_value it off
       | Br { cond; _ } -> ie_add it cond
       | Br_null { reg; _ } -> ie_add it reg
       | Call { dst; args; _ } ->
           (match dst with Some r -> ie_add it r | None -> ());
           ie_args it args
       | Call_indirect { dst; fn; args; _ } ->
           (match dst with Some r -> ie_add it r | None -> ());
           ie_add_value it fn;
           ie_args it args
       | Try_op { dst; src } -> ie_add it dst; ie_add it src
       | Try_bare r -> ie_add it r
       | Panic v -> ie_add_value it v
       | Panic_msg { code; msg; len } ->
           ie_add_value it code;
           (match msg with Some v -> ie_add_value it v | None -> ());
           (match len with Some v -> ie_add_value it v | None -> ())
       | Return (Some v) -> ie_add_value it v
       | Raw_cast { dst; src } | Assume_safe { dst; src } ->
           ie_add it dst; ie_add it src
       | Assume_borrow { dst; src; _ } -> ie_add it dst; ie_add it src
       | Transfer { container; value_reg } ->
           ie_add it container; ie_add it value_reg
       | Memcpy { dst; src; n } | Memmove { dst; src; n } ->
           ie_add_value it dst; ie_add_value it src; ie_add_value it n
       | Memset { dst; val_byte; n } ->
           ie_add_value it dst; ie_add_value it val_byte;
           ie_add_value it n
       | Rdtsc r -> ie_add it r
       | _ -> ());
      ie_walk it rest

let rec ie_params it = function
  | [] -> ()
  | p :: rest -> ie_add it p.pname; ie_params it rest

let intern_ensure it (sig_ : func_sig) insts =
  (* unit 114: same register positions as collect_regs, but
     intern directly (no order list / seen table allocation) *)
  ie_params it sig_.params;
  ie_walk it insts


(* per-function intern cache, shared across phases *)
let intern_of cache (sig_ : func_sig) insts =
  match Hashtbl.find_opt cache sig_.fname with
  | Some it -> it
  | None ->
      let it = intern_create (List.length insts) in
      intern_ensure it sig_ insts;
      Hashtbl.add cache sig_.fname it;
      it

(* ---------- ownership provenance (release) ----------

   A register is owning when it is not a parameter and *every*
   definition of it produces an owned heap block: alloc (stack_alloc
   is heap-backed in this backend, so it recycles like alloc;
   arena_alloc ownership already left to the arena), assign / try /
   raw-cast / assume-safe chains from an owning register, a null
   assign, or a call result that transfers ownership.  Call results
   transfer ownership when the callee is declared ^ptr (Move), when
   a defined callee must-return-owning (every return yields an
   owning register or null; least fixpoint over the call graph, so
   recursion alone never proves ownership), or when an extern
   returns an untracked ptr (host pointers carry no wasm header, so
   the runtime magic/range check in emit_release decides).
   call_indirect results are owning (the referee binds them active);
   a carried signature naming a borrowed-return callee overrides.
   Borrow / assume-borrow / load / ptr_add / op / parameter
   definitions are never owning, so releasing those registers emits
   nothing and cannot free a borrowed or interior pointer.
   Escape: storing an owning register as a value, passing it by
   value/move/raw, or transferring it moves ownership to the escape
   target (the slot/struct/callee), so a later release of the
   register (or an assign/try/raw-cast/borrow alias of it) must not
   free the block -- SA code routinely stores a call-returned handle
   in a slot, releases the register, and loads it back later.
   Returning an owning register is the one escape that transfers
   ownership to the caller and still proves must-return-owning. *)

let call_result_owning lay returns_owning func =
  match Hashtbl.find_opt lay.sig_of func with
  | None -> false
  | Some cs ->
      if is_float cs.return_ty || cs.return_ty = Void then false
      else if cs.return_cap = Some Move && cs.return_ty = Ptr then true
      else if Hashtbl.mem returns_owning func then true
      else
        cs.fkind = External && cs.return_ty = Ptr
        && cs.return_cap <> Some Borrow

(* unit 153: per-scan memo (returns_owning is fixed for the
   duration of one owning scan, so the verdict per callee name
   cannot change inside it; was a sig_of hash lookup per call
   instruction) *)
let call_result_owning_cached cache lay returns_owning func =
  match Hashtbl.find_opt cache func with
  | Some b -> b
  | None ->
      let b = call_result_owning lay returns_owning func in
      Hashtbl.add cache func b;
      b

let def_dsts = function
  | Alloc { dst; _ } | Load { dst; _ } | Atomic_load { dst; _ }
  | Borrow { dst; _ } | Assign { dst; _ } | Op { dst; _ }
  | Ptr_add { dst; _ } | Try_op { dst; _ } | Raw_cast { dst; _ }
  | Assume_safe { dst; _ } | Assume_borrow { dst; _ }
  | Atomic_rmw { dst; _ } | Rdtsc dst -> [ dst ]
  | Cmpxchg { dst; ok; _ } ->
      dst :: (match ok with Some r -> [ r ] | None -> [])
  | Call { dst = Some dst; _ } | Call_indirect { dst = Some dst; _ } ->
      [ dst ]
  | _ -> []

(* unit 156: owning/escaped/fresh scans at top level (was
   classify/mark/taint/note_def closures + List.iter closure
   allocated per call; owning scan runs per function in
   returns_owning, site_count, rewrite_copies and
   emit_function); state records instead, arm order and
   side effects verbatim *)
type ow_state = {
  ow_it : reg_intern;
  ow_lay : layout;
  ow_returns : (string, bool) Hashtbl.t;
  ow_seen : bool array;
  ow_ok : bool array;
  ow_deps : int list array;
  ow_cro : (string, bool) Hashtbl.t;
  mutable ow_seen_ids : int list; (* unit 172 *)
}

let ow_classify st dst body =
  let i = id_of st.ow_it dst in
  if not st.ow_seen.(i) then begin
    st.ow_seen.(i) <- true;
    st.ow_seen_ids <- i :: st.ow_seen_ids
  end;
  match body with
  | Assign { src = Reg d; _ } ->
      st.ow_deps.(i) <- id_of st.ow_it d :: st.ow_deps.(i)
  | Try_op { src = d; _ } ->
      st.ow_deps.(i) <- id_of st.ow_it d :: st.ow_deps.(i)
  | Raw_cast { src = d; _ } | Assume_safe { src = d; _ } ->
      st.ow_deps.(i) <- id_of st.ow_it d :: st.ow_deps.(i)
  | Alloc { arena; _ } -> if arena then st.ow_ok.(i) <- false
  | Assign { src = Imm 0L; _ } | Assign { src = Imm_u 0L; _ } -> ()
  | Call { func; _ } ->
      if not (call_result_owning_cached st.ow_cro st.ow_lay
                st.ow_returns func)
      then st.ow_ok.(i) <- false
  | Call_indirect { carried_sig = Some nm; _ } ->
      if not (call_result_owning_cached st.ow_cro st.ow_lay
                st.ow_returns nm)
      then st.ow_ok.(i) <- false
  | Call_indirect { carried_sig = None; _ } -> ()
  | _ -> st.ow_ok.(i) <- false

let rec ow_walk st = function
  | [] -> ()
  | inst :: rest ->
      (match inst.body with
       | Alloc { dst; _ } | Load { dst; _ } | Atomic_load { dst; _ }
       | Borrow { dst; _ } | Assign { dst; _ } | Op { dst; _ }
       | Ptr_add { dst; _ } | Try_op { dst; _ } | Raw_cast { dst; _ }
       | Assume_safe { dst; _ } | Assume_borrow { dst; _ }
       | Atomic_rmw { dst; _ } | Rdtsc dst -> ow_classify st dst inst.body
       | Cmpxchg { dst; ok; _ } ->
           ow_classify st dst inst.body;
           (match ok with
            | Some r -> ow_classify st r inst.body
            | None -> ())
       | Call { dst = Some dst; _ }
       | Call_indirect { dst = Some dst; _ } ->
           ow_classify st dst inst.body
       | _ -> ());
      ow_walk st rest

(* unit 157: deps all-owning at top level (was a closure per
   candidate per pass in both owning fixpoints) *)
let rec owning_deps_all owning = function
  | [] -> true
  | d :: rest -> owning.(d) && owning_deps_all owning rest

(* unit 175: owning/escaped/fresh closure elimination --
   params marking, candidate build, escaped clear and the
   alias propagation pass at top level (was List.iter /
   List.filter closures per owning scan; candidate order is
   the sorted seen-id order, alias marking order and the
   filtered list order verbatim) *)
let rec mark_params it params = function
  | [] -> ()
  | prm :: rest ->
      params.(id_of it prm.pname) <- true;
      mark_params it params rest

let rec ow_candidates params def_ok def_deps acc = function
  | [] -> Array.of_list (List.rev acc)
  | i :: rest ->
      ow_candidates params def_ok def_deps
        (if def_ok.(i) && not params.(i)
         then (i, def_deps.(i)) :: acc else acc)
        rest

let rec clear_ids owning = function
  | [] -> ()
  | i :: rest -> owning.(i) <- false; clear_ids owning rest

let rec alias_pass escaped ids n_escaped acc = function
  | [] -> List.rev acc
  | (a, b) :: rest ->
      if escaped.(a) && not escaped.(b) then begin
        escaped.(b) <- true; incr n_escaped;
        ids := b :: !ids
      end;
      if escaped.(b) && not escaped.(a) then begin
        escaped.(a) <- true; incr n_escaped;
        ids := a :: !ids
      end;
      alias_pass escaped ids n_escaped
        (if escaped.(a) && escaped.(b) then acc else (a, b) :: acc)
        rest

(* unit 177: owning fixpoint pass at top level (was Array.iter
   closure + added ref per pass; candidate order and in-pass
   visibility verbatim) *)
let rec ow_fix_pass owning candidates k added =
  if k >= Array.length candidates then added
  else begin
    let (i, deps) = candidates.(k) in
    let added =
      if not owning.(i) && owning_deps_all owning deps
      then begin owning.(i) <- true; true end
      else added
    in
    ow_fix_pass owning candidates (k + 1) added
  end

let owning_regs_of_raw it lay returns_owning (sig_ : func_sig) insts =
  let prof_t0 = Sys.time () in
  let n = intern_size it in
  let params = Array.make n false in
  mark_params it params sig_.params;
  let owning = Array.make n false in
  (* unit 114: defs id-indexed; candidate order is intern order
     (see reg_intern note).  Unit 117: parallel arrays instead of
     a (ref, ref) cell allocated per defined register. *)
  let def_seen = Array.make n false in
  let def_ok = Array.make n true in
  let def_deps = Array.make n [] in
  (* unit 153: def_owning inlined into classify (dep patterns
     first, then the only owning-producing shapes; every other
     body is not owning) *)
  let ow_st =
    { ow_it = it; ow_lay = lay; ow_returns = returns_owning;
      ow_seen = def_seen; ow_ok = def_ok; ow_deps = def_deps;
      ow_cro = Hashtbl.create 16; ow_seen_ids = [] } in
  ow_walk ow_st insts;
  profile_since 19 prof_t0;
  let prof_t0 = Sys.time () in
  (* unit 172: candidates from the seen-id list sorted back to
     intern order (was Array.iteri over the whole intern table
     per function; candidate array identical) *)
  let candidates =
    ow_candidates params def_ok def_deps []
      (List.sort compare ow_st.ow_seen_ids) in
  let pass = ref 0 in
  let continue = ref true in
  while !continue && !pass < 16 do
    incr pass;
    if not (ow_fix_pass owning candidates 0 false)
    then continue := false
  done;
  profile_since 20 prof_t0;
  owning

(* unit 96a: owning analysis total time / call count *)
let owning_regs_of it lay returns_owning sig_ insts =
  if profile_on then begin
    profile_cnt.(4) <- profile_cnt.(4) + 1;
    let t0 = Sys.time () in
    let r = owning_regs_of_raw it lay returns_owning sig_ insts in
    profile_acc.(18) <- profile_acc.(18) +. (Sys.time () -. t0);
    r
  end else owning_regs_of_raw it lay returns_owning sig_ insts

type es_state = {
  es_it : reg_intern;
  es_escaped : bool array;
  mutable es_n : int;
  mutable es_aliases : (int * int) list;
  mutable es_ids : int list; (* unit 172 *)
}

let es_mark st r =
  let i = id_of st.es_it r in
  if not st.es_escaped.(i) then begin
    st.es_escaped.(i) <- true; st.es_n <- st.es_n + 1;
    st.es_ids <- i :: st.es_ids
  end

let es_mark_value st = function Reg r -> es_mark st r | _ -> ()

let rec es_args st = function
  | [] -> ()
  | arg :: rest ->
      (match arg.acap with
       | Borrow -> ()
       | By_value | Move | Raw -> es_mark_value st arg.aval);
      es_args st rest

let rec es_walk st = function
  | [] -> ()
  | inst :: rest ->
      (match inst.body with
       | Store { value; _ } -> es_mark_value st value
       | Atomic_store { value; _ } -> es_mark_value st value
       | Cmpxchg { expected; new_value; _ } ->
           es_mark_value st expected; es_mark_value st new_value
       | Atomic_rmw { value; _ } -> es_mark_value st value
       | Call { args; _ } | Call_indirect { args; _ } -> es_args st args
       | Transfer { value_reg; _ } -> es_mark st value_reg
       | Assign { dst; src = Reg r } ->
           st.es_aliases <-
             (id_of st.es_it dst, id_of st.es_it r) :: st.es_aliases
       | Try_op { dst; src } ->
           st.es_aliases <-
             (id_of st.es_it dst, id_of st.es_it src) :: st.es_aliases
       | Raw_cast { dst; src } | Assume_safe { dst; src }
       | Assume_borrow { dst; src; _ } | Borrow { dst; src; _ } ->
           st.es_aliases <-
             (id_of st.es_it dst, id_of st.es_it src) :: st.es_aliases
       | _ -> ());
      es_walk st rest

let escaped_regs_of it insts =
  let prof_t0 = Sys.time () in
  let escaped = Array.make (intern_size it) false in
  let n_escaped = ref 0 in
  let aliases = ref [] in
  let st =
    { es_it = it; es_escaped = escaped; es_n = 0; es_aliases = [];
      es_ids = [] } in
  es_walk st insts;
  n_escaped := st.es_n;
  aliases := st.es_aliases;
  (* unit 94d: same pass order / cap / early exit, but alias
     pairs drop out once both sides are escaped *)
  let pass = ref 0 in
  let continue = ref true in
  while !continue && !pass < 16 do
    incr pass;
    let before = !n_escaped in
    let ids = ref st.es_ids in
    let kept = alias_pass escaped ids n_escaped [] !aliases in
    st.es_ids <- !ids;
    aliases := kept;
    if !n_escaped = before then continue := false
  done;
  profile_since 21 prof_t0;
  (* unit 172: also return escaped ids (each consed once at
     its false->true transition) so callers clear owning via
     the list instead of Array.iteri over the intern table *)
  (escaped, st.es_ids)

(* unit 36 fresh release: an owning register whose every
   definition is a non-arena Alloc, with exactly one release
   site, an Alloc of the register earlier in the same segment
   (so each execution of the release is preceded, in that same
   straight-line segment execution, by a fresh allocation into
   the register), and no alias copy / call-arg / return /
   store-value / transfer use (nobody else can hold or free the
   block; owning already excludes escaped registers).  Such a
   release may skip the range/magic/size validation when the
   free list is empty and link the block straight as head --
   the header is valid by construction and the block cannot
   already be on an empty list.  A non-empty list falls back to
   the full validated release, so double-release / coalesce
   behaviour is exactly the pre-unit-36 path. *)
type fr_state = {
  fr_it : reg_intern;
  fr_defs : int array;
  fr_releases : int array;
  fr_tainted : bool array;
}

let fr_taint st r = st.fr_tainted.(id_of st.fr_it r) <- true

let fr_taint_value st = function Reg r -> fr_taint st r | _ -> ()

let rec fr_args st = function
  | [] -> ()
  | arg :: rest -> fr_taint_value st arg.aval; fr_args st rest

(* unit 107c: defs as state array (1 = all defs so far are
   non-arena Alloc, 2 = some other def) *)
let fr_note_def st dst body =
  let ok =
    match body with Alloc { arena; _ } -> not arena | _ -> false
  in
  let i = id_of st.fr_it dst in
  match st.fr_defs.(i) with
  | 1 -> if not ok then st.fr_defs.(i) <- 2
  | 0 -> st.fr_defs.(i) <- (if ok then 1 else 2)
  | _ -> ()

let rec fr_walk st = function
  | [] -> ()
  | inst :: rest ->
      (match inst.body with
       | Alloc { dst; _ } | Load { dst; _ } | Atomic_load { dst; _ }
       | Borrow { dst; _ } | Assign { dst; _ } | Op { dst; _ }
       | Ptr_add { dst; _ } | Try_op { dst; _ } | Raw_cast { dst; _ }
       | Assume_safe { dst; _ } | Assume_borrow { dst; _ }
       | Atomic_rmw { dst; _ } | Rdtsc dst -> fr_note_def st dst inst.body
       | Cmpxchg { dst; ok; _ } ->
           fr_note_def st dst inst.body;
           (match ok with
            | Some r -> fr_note_def st r inst.body
            | None -> ())
       | Call { dst = Some dst; _ }
       | Call_indirect { dst = Some dst; _ } ->
           fr_note_def st dst inst.body
       | _ -> ());
      (match inst.body with
       | Release r ->
           let i = id_of st.fr_it r in
           st.fr_releases.(i) <- st.fr_releases.(i) + 1
       | Assign { dst; src = Reg r } -> fr_taint st dst; fr_taint st r
       | Borrow { dst; src; _ } | Raw_cast { dst; src }
       | Assume_safe { dst; src } | Assume_borrow { dst; src; _ }
       | Try_op { dst; src } -> fr_taint st dst; fr_taint st src
       | Call { args; _ } | Call_indirect { args; _ } -> fr_args st args
       | Return (Some v) -> fr_taint_value st v
       | Store { value; _ } | Atomic_store { value; _ }
       | Atomic_rmw { value; _ } -> fr_taint_value st value
       | Cmpxchg { expected; new_value; _ } ->
           fr_taint_value st expected; fr_taint_value st new_value
       | Transfer { container; value_reg } ->
           fr_taint st container; fr_taint st value_reg
       | _ -> ());
      fr_walk st rest

(* unit 172: fresh segment scan at top level (was Array.iteri
   + List.iter closures per segment; stamp/verdict verbatim) *)
let rec fr_seg_walk it alloc_stamp owning_regs tainted releases
    defs fresh stamp = function
  | [] -> ()
  | inst :: rest ->
      (match inst.body with
       | Alloc { dst; _ } -> alloc_stamp.(id_of it dst) <- stamp
       | Release r ->
           let i = id_of it r in
           if alloc_stamp.(i) = stamp
              && owning_regs.(i)
              && not tainted.(i)
              && releases.(i) = 1
              && defs.(i) = 1
           then fresh.(i) <- true
       | _ -> ());
      fr_seg_walk it alloc_stamp owning_regs tainted releases
        defs fresh stamp rest

let rec fr_segs_walk it alloc_stamp owning_regs tainted releases
    defs fresh segments si =
  if si < Array.length segments then begin
    fr_seg_walk it alloc_stamp owning_regs tainted releases
      defs fresh (si + 1) segments.(si);
    fr_segs_walk it alloc_stamp owning_regs tainted releases
      defs fresh segments (si + 1)
  end

let fresh_regs_of it segments owning_regs =
  let prof_t0 = Sys.time () in
  let n = intern_size it in
  let defs = Array.make n 0 in
  let releases = Array.make n 0 in
  let tainted = Array.make n false in
  let st =
    { fr_it = it; fr_defs = defs; fr_releases = releases;
      fr_tainted = tainted } in
  Array.iter (fr_walk st) segments;
  let fresh = Array.make n false in
  (* unit 153: segment stamp instead of a per-segment alloc
     list + List.mem *)
  let alloc_stamp = Array.make n 0 in
  fr_segs_walk it alloc_stamp owning_regs tainted releases
    defs fresh segments 0;
  profile_since 22 prof_t0;
  fresh

(* unit 113: owning + escaped + fresh in one insts scan (was
   three traversals in emit_function and site_count).
   Returns (owning with escaped removed, fresh).
   Unit 114: id-indexed arrays throughout. *)
type of_state = {
  of_it : reg_intern;
  of_lay : layout;
  of_returns : (string, bool) Hashtbl.t;
  of_seen : bool array;
  of_ok : bool array;
  of_deps : int list array;
  of_cro : (string, bool) Hashtbl.t;
  of_escaped : bool array;
  mutable of_n_escaped : int;
  of_tainted : bool array;
  mutable of_aliases : (int * int) list;
  of_fdefs : int array;
  of_releases : int array;
  mutable of_cur_dst : int;
  mutable of_seen_ids : int list; (* unit 172 *)
  mutable of_escaped_ids : int list; (* unit 172 *)
}

let of_classify st i body =
  if not st.of_seen.(i) then begin
    st.of_seen.(i) <- true;
    st.of_seen_ids <- i :: st.of_seen_ids
  end;
  match body with
  | Assign { src = Reg d; _ } ->
      st.of_deps.(i) <- id_of st.of_it d :: st.of_deps.(i)
  | Try_op { src = d; _ } ->
      st.of_deps.(i) <- id_of st.of_it d :: st.of_deps.(i)
  | Raw_cast { src = d; _ } | Assume_safe { src = d; _ } ->
      st.of_deps.(i) <- id_of st.of_it d :: st.of_deps.(i)
  | Alloc { arena; _ } -> if arena then st.of_ok.(i) <- false
  | Assign { src = Imm 0L; _ } | Assign { src = Imm_u 0L; _ } -> ()
  | Call { func; _ } ->
      if not (call_result_owning_cached st.of_cro st.of_lay
                st.of_returns func)
      then st.of_ok.(i) <- false
  | Call_indirect { carried_sig = Some nm; _ } ->
      if not (call_result_owning_cached st.of_cro st.of_lay
                st.of_returns nm)
      then st.of_ok.(i) <- false
  | Call_indirect { carried_sig = None; _ } -> ()
  | _ -> st.of_ok.(i) <- false

let of_mark_id st i =
  if not st.of_escaped.(i) then begin
    st.of_escaped.(i) <- true;
    st.of_n_escaped <- st.of_n_escaped + 1;
    st.of_escaped_ids <- i :: st.of_escaped_ids
  end

let of_mark_taint_value st = function
  | Reg r ->
      let i = id_of st.of_it r in
      of_mark_id st i; st.of_tainted.(i) <- true
  | _ -> ()

let of_note_def st i body =
  let ok =
    match body with Alloc { arena; _ } -> not arena | _ -> false
  in
  match st.of_fdefs.(i) with
  | 1 -> if not ok then st.of_fdefs.(i) <- 2
  | 0 -> st.of_fdefs.(i) <- (if ok then 1 else 2)
  | _ -> ()

let of_def2 st dst body =
  let i = id_of st.of_it dst in
  st.of_cur_dst <- i;
  of_classify st i body; of_note_def st i body

let rec of_args st = function
  | [] -> ()
  | arg :: rest ->
      (match arg.aval with
       | Reg r ->
           let i = id_of st.of_it r in
           (match arg.acap with
            | Borrow -> ()
            | By_value | Move | Raw -> of_mark_id st i);
           st.of_tainted.(i) <- true
       | _ -> ());
      of_args st rest

let rec of_walk st = function
  | [] -> ()
  | inst :: rest ->
      (match inst.body with
       | Alloc { dst; _ } | Load { dst; _ } | Atomic_load { dst; _ }
       | Borrow { dst; _ } | Assign { dst; _ } | Op { dst; _ }
       | Ptr_add { dst; _ } | Try_op { dst; _ } | Raw_cast { dst; _ }
       | Assume_safe { dst; _ } | Assume_borrow { dst; _ }
       | Atomic_rmw { dst; _ } | Rdtsc dst -> of_def2 st dst inst.body
       | Cmpxchg { dst; ok; _ } ->
           of_def2 st dst inst.body;
           (match ok with
            | Some r -> of_def2 st r inst.body
            | None -> ())
       | Call { dst = Some dst; _ }
       | Call_indirect { dst = Some dst; _ } -> of_def2 st dst inst.body
       | _ -> ());
      (match inst.body with
       | Store { value; _ } -> of_mark_taint_value st value
       | Atomic_store { value; _ } -> of_mark_taint_value st value
       | Cmpxchg { expected; new_value; _ } ->
           of_mark_taint_value st expected;
           of_mark_taint_value st new_value
       | Atomic_rmw { value; _ } -> of_mark_taint_value st value
       | Call { args; _ } | Call_indirect { args; _ } -> of_args st args
       | Transfer { container; value_reg } ->
           let i = id_of st.of_it value_reg in
           of_mark_id st i;
           st.of_tainted.(id_of st.of_it container) <- true;
           st.of_tainted.(i) <- true
       | Assign { src = Reg r; _ } ->
           let j = id_of st.of_it r in
           st.of_aliases <- (st.of_cur_dst, j) :: st.of_aliases;
           st.of_tainted.(st.of_cur_dst) <- true;
           st.of_tainted.(j) <- true
       | Try_op { src; _ } ->
           let j = id_of st.of_it src in
           st.of_aliases <- (st.of_cur_dst, j) :: st.of_aliases;
           st.of_tainted.(st.of_cur_dst) <- true;
           st.of_tainted.(j) <- true
       | Raw_cast { src; _ } | Assume_safe { src; _ }
       | Assume_borrow { src; _ } | Borrow { src; _ } ->
           let j = id_of st.of_it src in
           st.of_aliases <- (st.of_cur_dst, j) :: st.of_aliases;
           st.of_tainted.(st.of_cur_dst) <- true;
           st.of_tainted.(j) <- true
       | Release r ->
           let i = id_of st.of_it r in
           st.of_releases.(i) <- st.of_releases.(i) + 1
       | Return (Some v) ->
           (match v with
            | Reg r -> st.of_tainted.(id_of st.of_it r) <- true
            | _ -> ())
       | _ -> ());
      of_walk st rest

let owning_fresh_of it lay returns_owning (sig_ : func_sig) segments insts =
  if profile_on then profile_cnt.(4) <- profile_cnt.(4) + 1;
  let prof_t0 = Sys.time () in
  let n = intern_size it in
  let params = Array.make n false in
  mark_params it params sig_.params;
  let owning = Array.make n false in
  (* unit 117: thread intern ids through the fused scan; each
     register name was hashed 2-4x per instruction (classify +
     note_def + aliases/taint/mark).  Defs as parallel arrays
     instead of a (ref, ref) cell per defined register. *)
  let def_seen = Array.make n false in
  let def_ok = Array.make n true in
  let def_deps = Array.make n [] in
  let escaped = Array.make n false in
  let n_escaped = ref 0 in
  let tainted = Array.make n false in
  let aliases = ref [] in
  let fdefs = Array.make n 0 in
  let releases = Array.make n 0 in
  let st =
    { of_it = it; of_lay = lay; of_returns = returns_owning;
      of_seen = def_seen; of_ok = def_ok; of_deps = def_deps;
      of_cro = Hashtbl.create 16; of_escaped = escaped;
      of_n_escaped = 0; of_tainted = tainted; of_aliases = [];
      of_fdefs = fdefs; of_releases = releases; of_cur_dst = -1;
      of_seen_ids = []; of_escaped_ids = [] } in
  of_walk st insts;
  n_escaped := st.of_n_escaped;
  aliases := st.of_aliases;
  profile_since 19 prof_t0;
  let prof_t0 = Sys.time () in
  (* unit 172: seen-id list sorted to intern order (was
     Array.iteri over the whole intern table; identical
     candidate array) *)
  let candidates =
    ow_candidates params def_ok def_deps []
      (List.sort compare st.of_seen_ids) in
  let pass = ref 0 in
  let continue = ref true in
  while !continue && !pass < 16 do
    incr pass;
    if not (ow_fix_pass owning candidates 0 false)
    then continue := false
  done;
  profile_since 20 prof_t0;
  let prof_t0 = Sys.time () in
  let pass = ref 0 in
  let continue = ref true in
  while !continue && !pass < 16 do
    incr pass;
    let before = !n_escaped in
    let ids = ref st.of_escaped_ids in
    let kept = alias_pass escaped ids n_escaped [] !aliases in
    st.of_escaped_ids <- !ids;
    aliases := kept;
    if !n_escaped = before then continue := false
  done;
  (* unit 172: escaped-id list (was Array.iteri over the whole
     intern table; each id consed once at its false->true
     transition, so the cleared set is identical) *)
  clear_ids owning st.of_escaped_ids;
  profile_since 21 prof_t0;
  let prof_t0 = Sys.time () in
  let fresh = Array.make n false in
  let alloc_stamp = Array.make n 0 in
  (* unit 175: reuse fr_segs_walk (was the same Array.iteri +
     List.iter closure scan inlined here; stamp/verdict
     identical to fresh_regs_of's) *)
  fr_segs_walk it alloc_stamp owning tainted releases
    fdefs fresh segments 0;
  profile_since 22 prof_t0;
  (owning, fresh)

(* unit 176: compute_returns_owning closure surfaces at top
   level (was for_all/iter/exists/iteri/List.init closures +
   refs per function per round).  Scan orders, tick points
   and verdicts identical; prescan may stop once bad and
   has_release are both set (the old loop only set flags). *)
let rec ro_scan it owning = function
  | [] -> true
  | inst :: rest ->
      (match inst.body with
       | Return (Some (Reg r)) -> owning.(id_of it r)
       | Return (Some (Imm 0L)) | Return (Some (Imm_u 0L)) -> true
       | Return None -> true (* void payload is 0 *)
       | Return (Some _) -> false
       | Early_return -> false
       | _ -> true)
      && ro_scan it owning rest

let rec ro_dirty proven_tick last = function
  | [] -> false
  | ci :: rest -> proven_tick.(ci) > last || ro_dirty proven_tick last rest

let rec ro_callees_walk index_of stamp mark acc = function
  | [] -> acc
  | inst :: rest ->
      let callee =
        match inst.body with
        | Call { func; _ } -> Some func
        | Call_indirect { carried_sig = Some nm; _ } -> Some nm
        | _ -> None
      in
      (match callee with
       | Some f ->
           (match Hashtbl.find_opt index_of f with
            | Some ci ->
                if stamp.(ci) <> mark then begin
                  stamp.(ci) <- mark;
                  ro_callees_walk index_of stamp mark (ci :: acc) rest
                end
                else ro_callees_walk index_of stamp mark acc rest
            | None -> ro_callees_walk index_of stamp mark acc rest)
       | None -> ro_callees_walk index_of stamp mark acc rest)

let rec ro_insts_slice insts k stop acc =
  if k < stop then ro_insts_slice insts (k + 1) stop (insts.(k) :: acc)
  else List.rev acc

let rec ro_prescan_scan insts k stop bad has_release =
  if k >= stop || (bad && has_release) then (bad, has_release)
  else
    match insts.(k).body with
    | Return (Some (Reg _)) | Return (Some (Imm 0L))
    | Return (Some (Imm_u 0L)) | Return None ->
        ro_prescan_scan insts (k + 1) stop bad has_release
    | Return (Some _) | Early_return ->
        ro_prescan_scan insts (k + 1) stop true has_release
    | Release _ -> ro_prescan_scan insts (k + 1) stop bad true
    | _ -> ro_prescan_scan insts (k + 1) stop bad has_release

let returns_owning_of it (sig_ : func_sig) insts owning =
  if sig_.return_ty = Void || is_float sig_.return_ty then false
  else ro_scan it owning insts

let compute_returns_owning m lay intern_cache =
  let returns_owning = Hashtbl.create 16 in
  (* unit 93c: same defined-order rounds and 16-round cap as the
     old full rescan (additions visible later in the same round),
     but a function is skipped when no direct callee / carried sig
     was proven owning since its last evaluation -- its verdict
     depends on returns_owning only through those callees, so it
     cannot flip.  Insts lists are cached across rounds. *)
  (* unit 158: per-function state in index arrays over defined
     order (was: ~6 Hashtbl lookups per function per round --
     returns_owning/skip/last_eval/never_provable/callees/
     proven_tick -- plus hash-keyed insts/owning caches).
     Callees map to defined indices; a callee outside defined
     is never proven (proofs only add defined functions), so
     dropping it from the dirty test is exact.  proven_tick 0
     means unproven (ticks start at 1); last_eval -1 means
     never evaluated.  Tick increment points unchanged. *)
  let defined = Array.of_list lay.defined in
  let ndef = Array.length defined in
  let index_of = Hashtbl.create (max 16 (ndef * 2)) in
  for i = 0 to ndef - 1 do
    Hashtbl.add index_of defined.(i).fname i
  done;
  let insts_cache = Array.make ndef None in
  let insts_of i s =
    match insts_cache.(i) with
    | Some insts -> insts
    | None ->
        let (start, stop) = func_range m s in
        let insts = ro_insts_slice m.insts start stop [] in
        insts_cache.(i) <- Some insts;
        insts
  in
  (* unit 119d: callee lists built lazily -- round 1 evaluates
     every function regardless (last < 0), so only functions
     still unproven after their first evaluation need one *)
  let callees_cache = Array.make ndef None in
  (* unit 171: stamp-array dedup (was List.mem over the
     growing callee list per call inst); first-sight cons
     order identical *)
  let callee_stamp = Array.make ndef 0 in
  let callees i s =
    match callees_cache.(i) with
    | Some cs -> cs
    | None ->
        let cs =
          ro_callees_walk index_of callee_stamp (i + 1) []
            (insts_of i s)
        in
        callees_cache.(i) <- Some cs;
        cs
  in
  let tick = ref 0 in
  let proven = Array.make ndef false in
  let proven_tick = Array.make ndef 0 in
  let last_eval_tick = Array.make ndef (-1) in
  (* unit 120: last owning array per function, for site_count
     reuse below when no callee was proven after that
     evaluation (owning depends on returns_owning only through
     callees, so the cached array then equals a fresh scan
     under the final returns_owning) *)
  let owning_cache = Array.make ndef None in
  (* unit 155: functions that can never prove returns-owning
     (Void/float return, or a return shape returns_owning_of
     rejects outright) still re-ran the owning scan on every
     dirty round.  Their verdict cannot flip, so evaluate at
     most once (for the site_count owning cache; a later callee
     proof drops that cache below and site_count recomputes,
     exactly as before), and not at all when unreachable or
     release-free, where site_count never consults the cache.
     Tick comparisons only order eval/proof events, so fewer
     increments keep every comparison's outcome. *)
  let never_provable = Array.make ndef false in
  let skip_owning = Array.make ndef false in
  (* unit 171: one fused scan for bad_shape + has_release
     (was two full inst scans + two func_range calls for
     bad-shape reachable functions; both flags independent,
     skip verdict identical).  Void/float functions still
     scan only when reachable (has_release decides skip). *)
  for i = 0 to ndef - 1 do
    let s = defined.(i) in
    let voidish = s.return_ty = Void || is_float s.return_ty in
    let reachable = Hashtbl.mem lay.reachable s.fname in
    if voidish && not reachable then begin
      never_provable.(i) <- true;
      skip_owning.(i) <- true
    end
    else begin
      let (start, stop) = func_range m s in
      let (bad, has_release) =
        ro_prescan_scan m.insts start stop voidish false
      in
      if bad then begin
        never_provable.(i) <- true;
        if not reachable || not has_release then
          skip_owning.(i) <- true
      end
    end
  done;
  let changed = ref true in
  let rounds = ref 0 in
  while !changed && !rounds < 16 do
    incr rounds;
    changed := false;
    for i = 0 to ndef - 1 do
      let s = defined.(i) in
      if not proven.(i) && not skip_owning.(i) then begin
        let last = last_eval_tick.(i) in
        let dirty =
          if last >= 0 && never_provable.(i) then false
          else last < 0 || ro_dirty proven_tick last (callees i s)
        in
        if dirty then begin
          incr tick;
          last_eval_tick.(i) <- !tick;
          let insts = insts_of i s in
          let it = intern_of intern_cache s insts in
          let owning = owning_regs_of it lay returns_owning s insts in
          owning_cache.(i) <- Some owning;
          if returns_owning_of it s insts owning then begin
            Hashtbl.add returns_owning s.fname true;
            proven.(i) <- true;
            incr tick;
            proven_tick.(i) <- !tick;
            changed := true
          end
        end
      end
    done
  done;
  (* unit 120: drop cached owning arrays a later callee proof
     could have grown *)
  let owning_cache_tbl = Hashtbl.create 64 in
  for i = 0 to ndef - 1 do
    let s = defined.(i) in
    let last = last_eval_tick.(i) in
    if last >= 0 then begin
      let stale = ro_dirty proven_tick last (callees i s) in
      if not stale then
        match owning_cache.(i) with
        | Some owning -> Hashtbl.add owning_cache_tbl s.fname owning
        | None -> ()
    end
  done;
  (returns_owning, owning_cache_tbl)

(* operand use counts over a function, excluding release/move
   (no-ops for the interior registers peephole fusion drops);
   unit 119c: released/move set collected in the same scan *)
(* unit 152: use-count walk at top level (was add/add_value/
   args closures allocated per call, one call per rewrite pass) *)
let uc_add it tbl r =
  let i = id_of it r in
  tbl.(i) <- tbl.(i) + 1

let uc_add_value it tbl = function
  | Reg r -> uc_add it tbl r
  | _ -> ()

let rec uc_args it tbl = function
  | [] -> ()
  | arg :: rest -> uc_add_value it tbl arg.aval; uc_args it tbl rest

let rec uc_walk it tbl released = function
  | [] -> ()
  | inst :: rest ->
      (match inst.body with
       | Alloc { size; _ } -> uc_add_value it tbl size
       | Load { base; _ } | Atomic_load { base; _ } -> uc_add it tbl base
       | Store { base; value; _ } | Atomic_store { base; value; _ } ->
           uc_add it tbl base; uc_add_value it tbl value
       | Cmpxchg { base; expected; new_value; _ } ->
           uc_add it tbl base; uc_add_value it tbl expected;
           uc_add_value it tbl new_value
       | Atomic_rmw { base; value; _ } ->
           uc_add it tbl base; uc_add_value it tbl value
       | Borrow { src; _ } -> uc_add it tbl src
       | Assign { src; _ } -> uc_add_value it tbl src
       | Op { a; b; c; _ } ->
           uc_add_value it tbl a;
           (match b with Some v -> uc_add_value it tbl v | None -> ());
           (match c with Some v -> uc_add_value it tbl v | None -> ())
       | Ptr_add { base; off; _ } ->
           uc_add it tbl base; uc_add_value it tbl off
       | Br { cond; _ } -> uc_add it tbl cond
       | Br_null { reg; _ } -> uc_add it tbl reg
       | Call { args; _ } -> uc_args it tbl args
       | Call_indirect { fn; args; _ } ->
           uc_add_value it tbl fn; uc_args it tbl args
       | Try_op { src; _ } -> uc_add it tbl src
       | Try_bare r -> uc_add it tbl r
       | Panic v -> uc_add_value it tbl v
       | Panic_msg { code; msg; len } ->
           uc_add_value it tbl code;
           (match msg with Some v -> uc_add_value it tbl v | None -> ());
           (match len with Some v -> uc_add_value it tbl v | None -> ())
       | Return (Some v) -> uc_add_value it tbl v
       | Raw_cast { src; _ } | Assume_safe { src; _ }
       | Assume_borrow { src; _ } -> uc_add it tbl src
       | Release r | Move_inst r -> released.(id_of it r) <- true
       | Transfer { container; value_reg } ->
           uc_add it tbl container; uc_add it tbl value_reg
       | Memcpy { dst; src; n } | Memmove { dst; src; n } ->
           uc_add_value it tbl dst; uc_add_value it tbl src;
           uc_add_value it tbl n
       | Memset { dst; val_byte; n } ->
           uc_add_value it tbl dst; uc_add_value it tbl val_byte;
           uc_add_value it tbl n
       | _ -> ());
      uc_walk it tbl released rest

let use_counts it (insts : instruction list) =
  let tbl = Array.make (intern_size it) 0 in
  let released = Array.make (intern_size it) false in
  uc_walk it tbl released insts;
  (tbl, released)

(* branch target segments of one instruction (unit 22 audit /
   structured regions); unknown labels resolve to [] here and
   error loudly at emission *)
(* unit 160: cons-accumulating form (was a fresh list + @ per
   branch instruction under List.concat_map, plus a seg closure
   per call).  Targets are pushed in reverse so List.rev of the
   segment accumulator is exactly the old concat_map order,
   duplicates included. *)
let bt_cons segment_of_label label acc =
  match Hashtbl.find_opt segment_of_label label with
  | Some i -> i :: acc
  | None -> acc

let branch_targets_acc segment_of_label acc (inst : instruction) =
  match inst.body with
  | Jmp label -> bt_cons segment_of_label label acc
  | Br { then_label; else_label; _ } ->
      bt_cons segment_of_label then_label
        (bt_cons segment_of_label else_label acc)
  | Br_null { null_label; notnull_label; _ } ->
      bt_cons segment_of_label null_label
        (bt_cons segment_of_label notnull_label acc)
  | _ -> acc

let segment_targets segment_of_label seg =
  List.rev (List.fold_left (branch_targets_acc segment_of_label) [] seg)

(* unit 22 audit: classify loop headers of one function.
   A header h (target of a branch from segment >= h, extent
   b = furthest such segment) is a structured-loop candidate
   when no branch from outside [h,b] targets the interior
   (h,b] (single entry at h; fallthrough enters h only).
   Candidates whose interior also has a forward branch to a
   non-next interior segment need forward structuring too. *)
(* unit 189: audit_loops walks at top level (were Array.map/
   Array.iteri/List.iter/Hashtbl.iter closures + refs per
   function; scan order, extent update and counts verbatim) *)
type al_state = {
  al_targets : int list array;
  al_extent : (int, int) Hashtbl.t;
  mutable al_back : int;
  mutable al_cand : int;
  mutable al_cand_segs : int;
  mutable al_cand_fwd : int;
}

let rec al_targets_walk segment_of_label segments targets i =
  if i < Array.length segments then begin
    targets.(i) <- segment_targets segment_of_label segments.(i);
    al_targets_walk segment_of_label segments targets (i + 1)
  end

let rec al_back_ts st i = function
  | [] -> ()
  | t :: rest ->
      if t <= i then begin
        st.al_back <- st.al_back + 1;
        let b =
          match Hashtbl.find_opt st.al_extent t with
          | Some b -> max b i
          | None -> i
        in
        Hashtbl.replace st.al_extent t b
      end;
      al_back_ts st i rest

let rec al_back_walk st i =
  if i < Array.length st.al_targets then begin
    al_back_ts st i st.al_targets.(i);
    al_back_walk st (i + 1)
  end

let rec al_entry_ts h b single = function
  | [] -> ()
  | t :: rest ->
      if t > h && t <= b then single := false;
      al_entry_ts h b single rest

let rec al_entry_walk st h b single i =
  if i < Array.length st.al_targets then begin
    if i < h || i > b then
      al_entry_ts h b single st.al_targets.(i);
    al_entry_walk st h b single (i + 1)
  end

let rec al_fwd_ts i b fwd = function
  | [] -> ()
  | t :: rest ->
      if t > i + 1 && t <= b then fwd := true;
      al_fwd_ts i b fwd rest

let rec al_fwd_walk st b fwd i =
  if i <= b then begin
    al_fwd_ts i b fwd st.al_targets.(i);
    al_fwd_walk st b fwd (i + 1)
  end

let al_header st h b () =
  let single_entry = ref true in
  al_entry_walk st h b single_entry 0;
  if !single_entry then begin
    st.al_cand <- st.al_cand + 1;
    st.al_cand_segs <- st.al_cand_segs + (b - h + 1);
    let fwd = ref false in
    al_fwd_walk st b fwd h;
    if !fwd then st.al_cand_fwd <- st.al_cand_fwd + 1
  end

let audit_loops segment_of_label segments =
  let n = Array.length segments in
  let targets = Array.make n [] in
  al_targets_walk segment_of_label segments targets 0;
  let st =
    { al_targets = targets; al_extent = Hashtbl.create 8;
      al_back = 0; al_cand = 0; al_cand_segs = 0; al_cand_fwd = 0 }
  in
  al_back_walk st 0;
  let headers = Hashtbl.length st.al_extent in
  Hashtbl.fold (al_header st) st.al_extent ();
  let (f, s, be, hd, c, cs, cf) = !loop_audit in
  loop_audit :=
    (f + 1, s + n, be + st.al_back, hd + headers, c + st.al_cand,
     cs + st.al_cand_segs, cf + st.al_cand_fwd)

(* producer instructions whose dst can be renamed to a following
   copy's dst (unit 23): single dst, value already in the dst
   local's wty, no extra result locals (cmpxchg ok excluded) *)
let producer_dst = function
  | Alloc { dst; _ } | Load { dst; _ } | Atomic_load { dst; _ }
  | Borrow { dst; _ } | Assign { dst; _ } | Op { dst; _ }
  | Ptr_add { dst; _ } | Try_op { dst; _ } | Raw_cast { dst; _ }
  | Assume_safe { dst; _ } | Assume_borrow { dst; _ }
  | Atomic_rmw { dst; _ } -> Some dst
  | Call { dst; _ } | Call_indirect { dst; _ } -> dst
  | _ -> None

(* unit 152: producer-dst equality without the option alloc *)
let producer_dst_is body r =
  match body with
  | Alloc { dst; _ } | Load { dst; _ } | Atomic_load { dst; _ }
  | Borrow { dst; _ } | Assign { dst; _ } | Op { dst; _ }
  | Ptr_add { dst; _ } | Try_op { dst; _ } | Raw_cast { dst; _ }
  | Assume_safe { dst; _ } | Assume_borrow { dst; _ }
  | Atomic_rmw { dst; _ } -> dst = r
  | Call { dst = Some dst; _ } | Call_indirect { dst = Some dst; _ } ->
      dst = r
  | _ -> false

(* unit 23 audit: classify copy instructions of one function.
   A copy is producer-adjacent when the immediately preceding
   instruction in the same segment defines its source and that
   source's only operand use is this copy; eligible adds same
   wty for dst/src and no release/move of the source (those are
   excluded from use counts but still read the local). *)
(* unit 189: audit_copies walks at top level (were uses_of/wty/
   classify/adjacent/go closures + List.iter/Array.iter closures
   and nine refs per function; order and counts verbatim) *)
type ac_state = {
  ac_it : reg_intern;
  ac_uses : int array;
  ac_reg_prim : prim_type option array;
  ac_fallible : bool array;
  ac_defined : bool array;
  ac_released : (string, bool) Hashtbl.t;
  mutable ac_assigns : int;
  mutable ac_reg_src : int;
  mutable ac_self_c : int;
  mutable ac_dead : int;
  mutable ac_prod_adj : int;
  mutable ac_elig : int;
  mutable ac_other : int;
  mutable ac_other_elig : int;
  mutable ac_status : int;
}

let ac_uses_of st r =
  match intern_find st.ac_it r with
  | Some i when i < Array.length st.ac_uses -> st.ac_uses.(i)
  | _ -> 0

let ac_wty st r =
  wty_of_prim
    (match intern_find st.ac_it r with
     | Some i when i < Array.length st.ac_reg_prim ->
         (match st.ac_reg_prim.(i) with Some t -> t | None -> I64)
     | _ -> I64)

let rec ac_released_walk st = function
  | [] -> ()
  | inst :: rest ->
      (match inst.body with
       | Release r | Move_inst r ->
           Hashtbl.replace st.ac_released r true
       | _ -> ());
      ac_released_walk st rest

let rec ac_adjacent dst src = function
  | [] -> false
  | p :: rest ->
      (match p.body with
       | Release x | Move_inst x when x <> dst && x <> src ->
           ac_adjacent dst src rest
       | _ -> producer_dst p.body = Some src)

let ac_classify st is_assign dst src prev =
  (* producer behind release/move of unrelated registers counts
     as adjacent, matching rewrite_copies *)
  let adjacent = ac_adjacent dst src prev in
  let eligible =
    adjacent && ac_uses_of st src = 1 && ac_wty st dst = ac_wty st src
    && not (Hashtbl.mem st.ac_released src)
  in
  if is_assign then begin
    if adjacent && ac_uses_of st src = 1 then
      st.ac_prod_adj <- st.ac_prod_adj + 1;
    if eligible then st.ac_elig <- st.ac_elig + 1
  end
  else if eligible then st.ac_other_elig <- st.ac_other_elig + 1

let rec ac_go st prev = function
  (* prev: preceding instructions, latest first *)
  | [] -> ()
  | inst :: rest ->
      (match inst.body with
       | Assign { dst; src } ->
           st.ac_assigns <- st.ac_assigns + 1;
           (match src with
            | Reg r ->
                st.ac_reg_src <- st.ac_reg_src + 1;
                if dst = r then st.ac_self_c <- st.ac_self_c + 1;
                if ac_uses_of st dst = 0 then
                  st.ac_dead <- st.ac_dead + 1;
                if arr_mem st.ac_it st.ac_fallible r then
                  st.ac_status <- st.ac_status + 1;
                ac_classify st true dst r prev
            | _ ->
                if ac_uses_of st dst = 0 then
                  st.ac_dead <- st.ac_dead + 1)
       | Borrow { dst; src; _ } ->
           st.ac_other <- st.ac_other + 1;
           if arr_mem st.ac_it st.ac_defined src then begin
             if arr_mem st.ac_it st.ac_fallible src then
               st.ac_status <- st.ac_status + 1;
             ac_classify st false dst src prev
           end
       | Raw_cast { dst; src } | Assume_safe { dst; src } ->
           st.ac_other <- st.ac_other + 1;
           if arr_mem st.ac_it st.ac_fallible src then
             st.ac_status <- st.ac_status + 1;
           ac_classify st false dst src prev
       | Assume_borrow { dst; src; _ } ->
           st.ac_other <- st.ac_other + 1;
           ac_classify st false dst src prev
       | Try_op { dst; src } ->
           st.ac_other <- st.ac_other + 1;
           ac_classify st false dst src prev
       | _ -> ());
      ac_go st (inst :: prev) rest

let rec ac_seg_walk st segments i =
  if i < Array.length segments then begin
    ac_go st [] segments.(i);
    ac_seg_walk st segments (i + 1)
  end

let audit_copies it segments uses reg_prim fallible_regs defined_regs insts =
  let st =
    { ac_it = it; ac_uses = uses; ac_reg_prim = reg_prim;
      ac_fallible = fallible_regs; ac_defined = defined_regs;
      ac_released = Hashtbl.create 8;
      ac_assigns = 0; ac_reg_src = 0; ac_self_c = 0; ac_dead = 0;
      ac_prod_adj = 0; ac_elig = 0; ac_other = 0; ac_other_elig = 0;
      ac_status = 0 }
  in
  ac_released_walk st insts;
  ac_seg_walk st segments 0;
  let (a, r, s, d, p, e, o, oe, stt) = !copy_audit in
  copy_audit :=
    (a + st.ac_assigns, r + st.ac_reg_src, s + st.ac_self_c,
     d + st.ac_dead, p + st.ac_prod_adj, e + st.ac_elig,
     o + st.ac_other, oe + st.ac_other_elig, stt + st.ac_status)

let rename_producer body new_dst =
  match body with
  | Alloc r -> Alloc { r with dst = new_dst }
  | Load r -> Load { r with dst = new_dst }
  | Atomic_load r -> Atomic_load { r with dst = new_dst }
  | Borrow r -> Borrow { r with dst = new_dst }
  | Assign r -> Assign { r with dst = new_dst }
  | Op r -> Op { r with dst = new_dst }
  | Ptr_add r -> Ptr_add { r with dst = new_dst }
  | Try_op r -> Try_op { r with dst = new_dst }
  | Raw_cast r -> Raw_cast { r with dst = new_dst }
  | Assume_safe r -> Assume_safe { r with dst = new_dst }
  | Assume_borrow r -> Assume_borrow { r with dst = new_dst }
  | Atomic_rmw r -> Atomic_rmw { r with dst = new_dst }
  | Call r -> Call { r with dst = Some new_dst }
  | Call_indirect r -> Call_indirect { r with dst = Some new_dst }
  | _ -> body

(* unit 27 perf audit: hot-pattern census of one function;
   unit 36 adds fresh-release / call-shape / const-op counters *)
(* unit 189: audit_perf walks at top level (was uses_of /
   operand_regs / select_cand / leaf_small / barrier / go
   closures + 27 counter refs + Array.iter closure per
   function; counter increments, scan order, per-segment
   state resets and trap points verbatim; the never-read
   allocs accumulator is dropped) *)
type apf_state = {
  apf_it : reg_intern;
  apf_m : module_;
  apf_lay : layout;
  apf_segment_of_label : (string, int) Hashtbl.t;
  apf_segments : instruction list array;
  apf_uses : int array;
  apf_owning : bool array;
  apf_fresh : bool array;
  mutable apf_last_store : (string * int64 * prim_type) option;
  mutable apf_loads_seen :
    (string * int64 * prim_type, unit) Hashtbl.t;
  mutable apf_imm_def : (string, bool) Hashtbl.t;
  mutable apf_ac : int;
  mutable apf_ar : int;
  mutable apf_rt : int;
  mutable apf_ro : int;
  mutable apf_dead : int;
  mutable apf_adj : int;
  mutable apf_br : int;
  mutable apf_brc : int;
  mutable apf_call : int;
  mutable apf_load : int;
  mutable apf_store : int;
  mutable apf_padd : int;
  mutable apf_memop : int;
  mutable apf_rel_fresh : int;
  mutable apf_call_def : int;
  mutable apf_call_leaf : int;
  mutable apf_mul_c : int;
  mutable apf_div_c : int;
  mutable apf_ext_call : int;
  mutable apf_tail_c : int;
  mutable apf_sl_fwd : int;
  mutable apf_ll_red : int;
  mutable apf_sel_c : int;
  mutable apf_br_const : int;
  mutable apf_mul_pow2 : int;
  mutable apf_div_pow2 : int;
  mutable apf_cmp_imm_left : int;
}

let apf_uses_of st r =
  match intern_find st.apf_it r with
  | Some i when i < Array.length st.apf_uses -> st.apf_uses.(i)
  | _ -> 0

let apf_addv acc = function Reg r -> r :: acc | _ -> acc

let rec apf_args acc = function
  | [] -> acc
  | arg :: rest -> apf_args (apf_addv acc arg.aval) rest

let apf_operand_regs inst =
  match inst.body with
  | Alloc { size; _ } -> apf_addv [] size
  | Load { base; _ } | Atomic_load { base; _ } -> [ base ]
  | Store { base; value; _ } | Atomic_store { base; value; _ } ->
      apf_addv [ base ] value
  | Cmpxchg { base; expected; new_value; _ } ->
      apf_addv (apf_addv [ base ] expected) new_value
  | Atomic_rmw { base; value; _ } -> apf_addv [ base ] value
  | Borrow { src; _ } -> [ src ]
  | Assign { src; _ } -> apf_addv [] src
  | Op { a; b; c; _ } ->
      let acc = apf_addv [] a in
      let acc =
        match b with Some v -> apf_addv acc v | None -> acc
      in
      (match c with Some v -> apf_addv acc v | None -> acc)
  | Ptr_add { base; off; _ } -> apf_addv [ base ] off
  | Br { cond; _ } -> [ cond ]
  | Br_null { reg; _ } -> [ reg ]
  | Call { args; _ } -> apf_args [] args
  | Call_indirect { fn; args; _ } -> apf_args (apf_addv [] fn) args
  | Try_op { src; _ } -> [ src ]
  | Try_bare r -> [ r ]
  | Return (Some v) -> apf_addv [] v
  | Raw_cast { src; _ } | Assume_safe { src; _ }
  | Assume_borrow { src; _ } -> [ src ]
  | Transfer { container; value_reg } -> [ value_reg; container ]
  | Memcpy { dst; src; n } | Memmove { dst; src; n } ->
      apf_addv (apf_addv (apf_addv [] dst) src) n
  | Memset { dst; val_byte; n } ->
      apf_addv (apf_addv (apf_addv [] dst) val_byte) n
  | _ -> []

let apf_is_pow2 n =
  n > 0L && Int64.logand n (Int64.sub n 1L) = 0L

let apf_imm_val = function Imm n | Imm_u n -> Some n | _ -> None

let apf_imm = function Imm _ | Imm_u _ -> true | _ -> false

let apf_pow2_imm v =
  match apf_imm_val v with
  | Some n -> apf_is_pow2 n
  | None -> false

(* select candidate: both branch targets are a single assign
   to the same dst followed by a jump to the same join
   (release/move noise ignored) *)
let rec apf_bodies acc = function
  | [] -> List.rev acc
  | inst :: rest ->
      (match inst.body with
       | Release _ | Move_inst _ -> apf_bodies acc rest
       | b -> apf_bodies (b :: acc) rest)

let apf_shape st label =
  match Hashtbl.find_opt st.apf_segment_of_label label with
  | None -> None
  | Some i ->
      (match apf_bodies [] st.apf_segments.(i) with
       | [ Assign { dst; _ }; Jmp join ] -> Some (dst, join)
       | _ -> None)

let apf_select_cand st then_label else_label =
  (* else shape bound first: the original tuple evaluated
     right-to-left; both shapes are pure lookups *)
  let else_shape = apf_shape st else_label in
  let then_shape = apf_shape st then_label in
  match (then_shape, else_shape) with
  | Some (d1, j1), Some (d2, j2) -> d1 = d2 && j1 = j2
  | _ -> false

let rec apf_leaf_go st stop i =
  i >= stop
  || (match st.apf_m.insts.(i).body with
      | Call _ | Call_indirect _ -> false
      | _ -> apf_leaf_go st stop (i + 1))

let apf_leaf_small st func =
  match Hashtbl.find_opt st.apf_lay.sig_of func with
  | Some cs when cs.fkind <> External && not cs.return_fallible ->
      let (start, stop) = func_range st.apf_m cs in
      stop - start <= 16 && apf_leaf_go st stop start
  | _ -> false

let apf_barrier st =
  st.apf_last_store <- None;
  Hashtbl.clear st.apf_loads_seen

let rec apf_go st prev = function
  | [] -> ()
  | inst :: rest ->
      (match inst.body with
       | Alloc { size = Imm _; _ } | Alloc { size = Imm_u _; _ } ->
           st.apf_ac <- st.apf_ac + 1; apf_barrier st
       | Alloc _ -> st.apf_ar <- st.apf_ar + 1; apf_barrier st
       | Release r ->
           st.apf_rt <- st.apf_rt + 1; apf_barrier st;
           if st.apf_owning.(id_of st.apf_it r) then
             st.apf_ro <- st.apf_ro + 1;
           if st.apf_fresh.(id_of st.apf_it r) then
             st.apf_rel_fresh <- st.apf_rel_fresh + 1
       | Call { dst; func; _ } ->
           st.apf_call <- st.apf_call + 1; apf_barrier st;
           (match Hashtbl.find_opt st.apf_lay.sig_of func with
            | Some cs when cs.fkind = External ->
                st.apf_ext_call <- st.apf_ext_call + 1
            | Some _ ->
                st.apf_call_def <- st.apf_call_def + 1;
                if apf_leaf_small st func then
                  st.apf_call_leaf <- st.apf_call_leaf + 1
            | None -> ());
           (match dst, rest with
            | Some d, { body = Return (Some (Reg r)); _ } :: _
              when r = d -> st.apf_tail_c <- st.apf_tail_c + 1
            | _ -> ())
       | Call_indirect _ ->
           st.apf_call <- st.apf_call + 1; apf_barrier st
       | Op { op; a; b = bop; _ } ->
           (match op with
            | Op_mul ->
                if apf_imm a
                   || (match bop with
                       | Some v -> apf_imm v | None -> false)
                then st.apf_mul_c <- st.apf_mul_c + 1;
                if apf_pow2_imm a
                   || (match bop with
                       | Some v -> apf_pow2_imm v | None -> false)
                then st.apf_mul_pow2 <- st.apf_mul_pow2 + 1
            | Op_sdiv | Op_udiv | Op_div | Op_srem | Op_urem
            | Op_rem ->
                (match bop with
                 | Some v when apf_imm v ->
                     st.apf_div_c <- st.apf_div_c + 1;
                     (match apf_imm_val v with
                      | Some n when apf_is_pow2 n ->
                          st.apf_div_pow2 <- st.apf_div_pow2 + 1
                      | _ -> ())
                 | _ -> ())
            | _ -> ());
           if op_is_compare op && apf_imm a
              && (match bop with
                  | Some (Reg _) -> true | _ -> false)
           then st.apf_cmp_imm_left <- st.apf_cmp_imm_left + 1
       | Load { base; offset; ty; _ } ->
           st.apf_load <- st.apf_load + 1;
           (match st.apf_last_store with
            | Some (b, o, t) when b = base && o = offset && t = ty ->
                st.apf_sl_fwd <- st.apf_sl_fwd + 1
            | _ ->
                if Hashtbl.mem st.apf_loads_seen (base, offset, ty)
                then st.apf_ll_red <- st.apf_ll_red + 1);
           Hashtbl.replace st.apf_loads_seen (base, offset, ty) ()
       | Atomic_load _ ->
           st.apf_load <- st.apf_load + 1; apf_barrier st
       | Store { base; offset; ty; _ } ->
           st.apf_store <- st.apf_store + 1;
           Hashtbl.clear st.apf_loads_seen;
           st.apf_last_store <-
             Some (base, offset,
                   (match ty with Some t -> t | None -> I64))
       | Atomic_store _ | Atomic_rmw _ | Cmpxchg _ ->
           st.apf_store <- st.apf_store + 1; apf_barrier st
       | Ptr_add _ -> st.apf_padd <- st.apf_padd + 1
       | Memcpy _ | Memmove _ | Memset _ ->
           st.apf_memop <- st.apf_memop + 1; apf_barrier st
       | Transfer _ -> apf_barrier st
       | Assign { dst; src } ->
           Hashtbl.replace st.apf_imm_def dst
             (apf_imm_val src <> None)
       | Br { cond; then_label; else_label } ->
           st.apf_br <- st.apf_br + 1;
           if Hashtbl.find_opt st.apf_imm_def cond = Some true
           then st.apf_br_const <- st.apf_br_const + 1;
           if apf_select_cand st then_label else_label then
             st.apf_sel_c <- st.apf_sel_c + 1;
           if apf_uses_of st cond = 1 then
             (match prev with
              | Some p ->
                  (match p.body with
                   | Op { dst; op; _ }
                     when dst = cond && op_is_compare op ->
                       st.apf_brc <- st.apf_brc + 1
                   | _ -> ())
              | None -> ())
       | _ -> ());
      (match producer_dst inst.body with
       | Some dst ->
           (match inst.body with
            | Assign _ -> ()
            | _ -> Hashtbl.replace st.apf_imm_def dst false)
       | None -> ());
      (match producer_dst inst.body with
       | Some dst ->
           if apf_uses_of st dst = 0 then
             st.apf_dead <- st.apf_dead + 1
           else if apf_uses_of st dst = 1 then
             (match rest with
              | nxt :: _ ->
                  if List.mem dst (apf_operand_regs nxt) then
                    st.apf_adj <- st.apf_adj + 1
              | [] -> ())
       | None -> ());
      apf_go st (Some inst) rest

let rec apf_seg_walk st i =
  if i < Array.length st.apf_segments then begin
    (* unit 38 per-segment state: last store (single entry,
       any other store may alias), loads since the last
       barrier, and imm-assign definitions for br_const *)
    st.apf_last_store <- None;
    st.apf_loads_seen <- Hashtbl.create 8;
    st.apf_imm_def <- Hashtbl.create 8;
    apf_go st None st.apf_segments.(i);
    apf_seg_walk st (i + 1)
  end

let audit_perf it m lay segment_of_label segments uses owning_regs =
  let fresh = fresh_regs_of it segments owning_regs in
  let st =
    { apf_it = it; apf_m = m; apf_lay = lay;
      apf_segment_of_label = segment_of_label;
      apf_segments = segments; apf_uses = uses;
      apf_owning = owning_regs; apf_fresh = fresh;
      apf_last_store = None;
      apf_loads_seen = Hashtbl.create 8;
      apf_imm_def = Hashtbl.create 8;
      apf_ac = 0; apf_ar = 0; apf_rt = 0; apf_ro = 0;
      apf_dead = 0; apf_adj = 0; apf_br = 0; apf_brc = 0;
      apf_call = 0; apf_load = 0; apf_store = 0;
      apf_padd = 0; apf_memop = 0;
      apf_rel_fresh = 0; apf_call_def = 0; apf_call_leaf = 0;
      apf_mul_c = 0; apf_div_c = 0; apf_ext_call = 0;
      apf_tail_c = 0;
      apf_sl_fwd = 0; apf_ll_red = 0; apf_sel_c = 0;
      apf_br_const = 0; apf_mul_pow2 = 0; apf_div_pow2 = 0;
      apf_cmp_imm_left = 0 }
  in
  apf_seg_walk st 0;
  perf_audit.(0) <- perf_audit.(0) + st.apf_ac;
  perf_audit.(1) <- perf_audit.(1) + st.apf_ar;
  perf_audit.(2) <- perf_audit.(2) + st.apf_rt;
  perf_audit.(3) <- perf_audit.(3) + st.apf_ro;
  perf_audit.(4) <- perf_audit.(4) + st.apf_dead;
  perf_audit.(5) <- perf_audit.(5) + st.apf_adj;
  perf_audit.(6) <- perf_audit.(6) + st.apf_br;
  perf_audit.(7) <- perf_audit.(7) + st.apf_brc;
  perf_audit.(9) <- perf_audit.(9) + st.apf_call;
  perf_audit.(10) <- perf_audit.(10) + st.apf_load;
  perf_audit.(11) <- perf_audit.(11) + st.apf_store;
  perf_audit.(12) <- perf_audit.(12) + st.apf_padd;
  perf_audit.(13) <- perf_audit.(13) + st.apf_memop;
  perf_audit.(14) <- perf_audit.(14) + st.apf_rel_fresh;
  perf_audit.(15) <- perf_audit.(15) + st.apf_call_def;
  perf_audit.(16) <- perf_audit.(16) + st.apf_call_leaf;
  perf_audit.(17) <- perf_audit.(17) + st.apf_mul_c;
  perf_audit.(18) <- perf_audit.(18) + st.apf_div_c;
  perf_audit.(19) <- perf_audit.(19) + st.apf_ext_call;
  perf_audit.(20) <- perf_audit.(20) + st.apf_tail_c;
  perf_audit.(21) <- perf_audit.(21) + st.apf_sl_fwd;
  perf_audit.(22) <- perf_audit.(22) + st.apf_ll_red;
  perf_audit.(23) <- perf_audit.(23) + st.apf_sel_c;
  perf_audit.(24) <- perf_audit.(24) + st.apf_br_const;
  perf_audit.(25) <- perf_audit.(25) + st.apf_mul_pow2;
  perf_audit.(26) <- perf_audit.(26) + st.apf_div_pow2;
  perf_audit.(27) <- perf_audit.(27) + st.apf_cmp_imm_left

(* unit 23 assign-copy elimination, as an IR rewrite before
   segmentation and every per-function analysis, so provenance /
   escape / fallible / prim inference all see the rewritten form:
   - producer-adjacent copy: P defines r, next instruction is
     dst = r (assign / raw_cast / assume_safe, the copies owning
     and fallible status already propagate through), r's only
     operand use is the copy, same wty, no release/move of r:
     rename P's dst to dst and drop the copy (the loop-carried
     acc = acc2 / i = i2 pattern; borrow / assume_borrow copies
     are excluded because renaming would make dst owning where
     the borrow made it not, try_op because it checks status);
   - self copy dst = dst drops;
   - dead copy: assign / borrow / raw / assume dst never used
     and never released/moved drops (status uses count as uses
     via try/return/copy sources, so a live status keeps it).
   Adjacency in the instruction list keeps the pair in one
   segment (a label between them breaks adjacency), so the copy
   executes exactly when the producer does.  Passes repeat so
   chains collapse and newly-dead copies drop. *)
(* unit 152: producer search at top level (was a [find] closure
   allocated per copy candidate; the owning lazy is forced at
   exactly the same point -- a Release of dst itself) *)
let rec rc_find it owning dst r skipped = function
  | [] -> None
  | prev :: rest ->
      (match prev.body with
       | Release x
         when x <> r
              && (x <> dst
                  || not (Lazy.force owning).(id_of it dst)) ->
           rc_find it owning dst r (prev :: skipped) rest
       | Move_inst x when x <> dst && x <> r ->
           rc_find it owning dst r (prev :: skipped) rest
       | _ ->
           if producer_dst_is prev.body r
           then Some (List.rev skipped, prev, rest)
           else None)

(* unit 178: rewrite_copies pass walk at top level (was
   List.iter closure + changed/out refs per pass; drop /
   rename / dead outcomes and out cons order identical) *)
(* unit 188: escaped-id clear walk at top level (was List.iter
   closure per function/pass; order verbatim) *)
let rec clear_ids arr = function
  | [] -> ()
  | i :: rest -> arr.(i) <- false; clear_ids arr rest

let rc_wty reg_prim i =
  wty_of_prim
    (match (Lazy.force reg_prim).(i) with
     | Some t -> t | None -> I64)

let rec rc_pass_walk it owning uses released reg_prim changed out =
  function
  | [] -> (changed, out)
  | inst :: rest ->
      let (dropped, changed, out) =
        match inst.body with
        | Assign { dst; src = Reg r }
        | Raw_cast { dst; src = r }
        | Assume_safe { dst; src = r } ->
            if dst = r then (true, true, out)
            else
              (* producer may sit behind release/move of
                 unrelated registers (the acc2 / !acc /
                 acc = acc2 pattern); release/move of dst
                 itself would free the new value, so those
                 block the rename *)
              (match rc_find it owning dst r [] out with
               | Some (skipped, prev, rest_out)
                 when (let ir = id_of it r in
                       uses.(ir) = 1 && not released.(ir)
                       && rc_wty reg_prim (id_of it dst) = rc_wty reg_prim ir) ->
                   (true, true,
                    skipped
                    @ ({ prev with
                         body = rename_producer prev.body dst }
                       :: rest_out))
               | _ -> (false, changed, out))
        | _ -> (false, changed, out)
      in
      if dropped then
        rc_pass_walk it owning uses released reg_prim changed out rest
      else
        (match inst.body with
         | Assign { dst; _ } | Borrow { dst; _ }
         | Raw_cast { dst; _ } | Assume_safe { dst; _ }
         | Assume_borrow { dst; _ }
           when (let i = id_of it dst in
                 uses.(i) = 0 && not released.(i)) ->
             rc_pass_walk it owning uses released reg_prim true out rest
         | _ ->
             rc_pass_walk it owning uses released reg_prim changed
               (inst :: out) rest)

(* unit 188: rewrite_copies pass recursion at top level (was
   pass/wty_id closures per function; lazy reg_prim/owning
   forcing points and pass count verbatim) *)
let rec rc_pass it lay returns_owning (sig_ : func_sig) insts =
  profile_cnt.(0) <- profile_cnt.(0) + 1;
  let (uses, released) = use_counts it insts in
  (* unit 94b: reg_prim / owning are only consulted on copy
     candidates; compute lazily on first need *)
  let reg_prim = lazy (infer_reg_prims it lay sig_ insts) in
  (* must-owning (minus escaped) for the release-of-dst rule:
     releasing a non-owning dst emits nothing, so it may sit
     between producer and copy; owning dst is invariant under
     the rename for assign/raw/assume_safe consumers *)
  let owning =
    lazy (let o = owning_regs_of it lay returns_owning sig_ insts in
          let (_, esc_ids) = escaped_regs_of it insts in
          clear_ids o esc_ids;
          o)
  in
  (* unit 152: copy/dead classification inlined (was
     copy_of/dead_copy_dst calls returning an option+tuple
     per instruction per pass); branch outcomes identical.
     Unit 178: pass walk at top level (rc_pass_walk, was
     List.iter closure + changed/out refs per pass) *)
  let (changed, out) =
    rc_pass_walk it owning uses released reg_prim false [] insts in
  if changed then rc_pass it lay returns_owning sig_ (List.rev out)
  else insts

let rewrite_copies it lay returns_owning (sig_ : func_sig) insts
    did_expand =
  (* unit 114: expanded insts may carry __inl names not in the
     raw intern; register them once (passes only rename a
     producer dst to an existing copy dst).  Unit 156: with no
     expansion the raw intern is already complete, skip the
     re-walk *)
  if did_expand then intern_ensure it sig_ insts;
  rc_pass it lay returns_owning sig_ insts

(* unit 38 store-load forwarding, as an IR rewrite after
   rewrite_copies and before segmentation/analyses: a 64-bit
   load whose (base, offset) matches the last store in the
   same segment, with no intervening barrier (call / alloc /
   release / memop / atomic / transfer / another store) and
   no redefinition of base or the stored register, becomes an
   assign of the stored value.  64-bit only: a narrower store
   truncates and the load sign/zero-extends, so the stored
   register is not the loaded value.  Fallible bases are
   excluded (load offset 0/8 reads the status/payload locals,
   not memory) and so are fallible stored registers (the
   assign would mark dst fallible); is_take loads keep their
   ownership-transfer semantics.  The stored register is
   escaped by the store itself, so the assign alias is escaped
   too and dst's release stays a no-op, exactly as for the
   load it replaces. *)
(* unit 161: top-level state-passing (was last_store ref +
   clear closure + List.map closure per function); the
   rewritten list is only materialized when a load actually
   forwards, otherwise the input list is returned as-is.
   State transitions transcribed exactly, including the
   clear-then-recheck order on a forwarded load. *)
let rec rsl_walk it fallible_regs last_store changed acc = function
  | [] -> (changed, List.rev acc)
  | inst :: rest ->
      let (out, last_store, changed) =
        match inst.body with
        | Load { dst; base; offset; ty; is_take = false }
          when ty = I64 (* U64 load: assign would lose the
                           unsigned prim (census 388/389) *)
               && not fallible_regs.(id_of it base) ->
            (match last_store with
             | Some (b, o, value)
               when b = base && o = offset
                    && (match value with
                        | Reg r -> not fallible_regs.(id_of it r)
                        | Imm _ | Imm_u _ -> true
                        | _ -> false) ->
                 let last_store =
                   if dst = base
                      || (match value with Reg r -> dst = r | _ -> false)
                   then None
                   else last_store
                 in
                 ({ inst with body = Assign { dst; src = value } },
                  last_store, true)
             | _ -> (inst, last_store, changed))
        | _ -> (inst, last_store, changed)
      in
      let last_store =
        match inst.body with
        | Store { base; offset; value; ty }
          when (match ty with
                | None | Some I64 | Some U64 -> true
                | Some _ -> false) ->
            Some (base, offset, value)
        | Store _ | Atomic_store _ | Atomic_rmw _ | Cmpxchg _
        | Atomic_load _ | Call _ | Call_indirect _ | Alloc _
        | Release _ | Memcpy _ | Memmove _ | Memset _ | Transfer _
        | Label _ | Jmp _ | Br _ | Br_null _ | Return _
        | Early_return | Panic _ | Panic_msg _ | Fence _ -> None
        | Move_inst r ->
            (match last_store with
             | Some (b, _, Reg s) when r = b || r = s -> None
             | Some (b, _, _) when r = b -> None
             | _ -> last_store)
        | _ ->
            (* redefinition of base or the stored register
               invalidates the forwarded value *)
            (match last_store with
             | Some (b, _, value) ->
                 let defs = def_dsts inst.body in
                 if List.mem b defs
                    || (match value with
                        | Reg s -> List.mem s defs
                        | _ -> false)
                 then None
                 else last_store
             | None -> None)
      in
      rsl_walk it fallible_regs last_store changed (out :: acc) rest

let rewrite_store_load it fallible_regs insts =
  let (changed, out) = rsl_walk it fallible_regs None false [] insts in
  if changed then out else insts

(* unit 27 single-use stack forwarding: a producer whose dst has
   exactly one operand use, in the next instruction (modulo
   release/move of unrelated registers when the producer cannot
   trap), emits straight into the consumer's operand slot instead
   of set/get through a local.  Owning / fallible dsts are
   excluded (a later release or status read still needs the
   local); consumer slots are positions whose other operands are
   pure local gets, so evaluation order is unchanged. *)
let producer_stackable ctx (inst : instruction) =
  match inst.body with
  | Op _ | Load _ | Atomic_load _ | Ptr_add _ -> true
  | Assign { dst; src } ->
      not ((status_of ctx dst <> None))
      && (match src with
          | Reg r -> not ((status_of ctx r <> None))
          | _ -> true)
  | Borrow { dst; src; _ } | Raw_cast { dst; src }
  | Assume_safe { dst; src } ->
      not ((status_of ctx dst <> None))
      && not ((status_of ctx src <> None))
  | Assume_borrow _ -> true
  | Call { dst = Some _; func; _ } ->
      (match Hashtbl.find_opt ctx.lay.sig_of func with
       | Some s -> not s.return_fallible && s.return_ty <> Void
       | None -> true)
  | Call_indirect { dst = Some _; carried_sig; _ } ->
      (match carried_sig with
       | Some nm ->
           (match Hashtbl.find_opt ctx.lay.sig_of nm with
            | Some s -> not s.return_fallible
            | None -> true)
       | None -> true)
  | Alloc _ -> ctx.alloc_helper <> None
  | _ -> false

let producer_traps (inst : instruction) =
  match inst.body with
  | Load _ | Atomic_load _ | Call _ | Call_indirect _ -> true
  | Op { op; _ } ->
      (match op with
       | Op_sdiv | Op_udiv | Op_div | Op_srem | Op_urem | Op_rem
       | Op_fptosi -> true
       | _ -> false)
  | _ -> false

let emit_producer_stack ctx b (inst : instruction) =
  match inst.body with
  | Op { dst = _; op; a; b = bop; c = cop; target_ty } ->
      emit_op_gen ctx b None op a None bop None cop target_ty
  | Load { base; offset; ty; _ } ->
      if reg_mem ctx ctx.fallible_regs base && offset = 0L then begin
        get_local b (status_exn ctx base);
        emit_convert b WI64 (wty_of_prim ty)
      end
      else if reg_mem ctx ctx.fallible_regs base && offset = 8L then
        emit_reg_as ctx b base (wty_of_prim ty)
      else emit_load_gen ctx b None None base offset ty
  | Atomic_load { base; offset; ty; _ } ->
      emit_load_gen ctx b None None base offset ty
  | Ptr_add { base; off; _ } ->
      emit_reg_as ctx b base WI64;
      emit_value_as ctx b off WI64;
      byte b 0x7c (* i64.add *)
  | Assign { dst; src } ->
      emit_value_as ctx b src (wty_of_prim (prim_of_reg ctx dst))
  | Borrow { dst; src; _ } ->
      (match Hashtbl.find_opt ctx.lay.const_addr src with
       | Some addr when not (reg_mem ctx ctx.defined_regs src) ->
           i64_const b (Int64.of_int addr);
           emit_convert b WI64 (wty_of_prim (prim_of_reg ctx dst))
       | _ -> emit_reg_as ctx b src (wty_of_prim (prim_of_reg ctx dst)))
  | Raw_cast { dst; src } | Assume_safe { dst; src }
  | Assume_borrow { dst; src; _ } ->
      emit_reg_as ctx b src (wty_of_prim (prim_of_reg ctx dst))
  | Call { func; args; _ } ->
      let callee = Hashtbl.find_opt ctx.lay.sig_of func in
      let idx =
        match Hashtbl.find_opt ctx.lay.func_index func with
        | Some i -> i
        | None ->
            error "wasm: call to unknown function @%s in @%s" func
              ctx.sig_.fname
      in
      emit_call_args ctx b
        (match callee with Some s -> s.params | None -> []) args;
      byte b 0x10 (* call *);
      uleb_int b idx
  | Call_indirect { dst; fn; args; carried_sig } ->
      let (params, results, _fallible) =
        indirect_type ctx.intern ctx.lay ctx.reg_prim dst args carried_sig
      in
      let tidx =
        match Hashtbl.find_opt ctx.type_index_of (params, results) with
        | Some i -> i
        | None ->
            error "wasm: call_indirect type not registered in @%s"
              ctx.sig_.fname
      in
      emit_indirect_guarded ctx b ~params ~results ~tidx
        ~candidates:(devirt_candidates ctx params results)
        ~emit_fn:(fun w -> emit_value_as ctx b fn w)
        ~emit_args:(fun () -> emit_args_wty ctx b args params)
        ~emit_hit:(devirt_hit_emitter ctx b ~results ~args
                     ~spill:None)
  | Alloc { size; _ } ->
      (match ctx.alloc_helper with
       | Some idx ->
           (match alloc_size_fold size with
            | Some folded -> i64_const b folded
            | None -> emit_value_as ctx b size WI64);
           byte b 0x10 (* call $alloc *);
           uleb_int b idx
       | None -> assert false)
  | _ -> assert false

(* emit [consumer] with its operand [dst] supplied by [slot]
   (which pushes the producer value converted to the requested
   wty); false, emitting nothing, when there is no such slot *)
(* unit 30: keep_stack leaves the consumer result on the stack
   instead of setting its dst local (chain forwarding) *)
let emit_consumer_slot ctx b seg_idx is_last consumer dst slot keep_stack =
  match consumer.body with
  | Op { dst = c; op; a; b = bop; c = cop; target_ty } ->
      let cdst = if keep_stack then None else Some c in
      if a = Reg dst then begin
        emit_op_gen ctx b cdst op a (Some (slot b)) bop None cop target_ty;
        true
      end
      else if bop = Some (Reg dst) then begin
        emit_op_gen ctx b cdst op a None bop (Some (slot b)) cop target_ty;
        true
      end
      else false
  | Load { dst = c; base; offset; ty; _ } when base = dst ->
      emit_load_gen ctx b (if keep_stack then None else Some c)
        (Some (slot b)) base offset ty;
      true
  | Atomic_load { dst = c; base; offset; ty; _ } when base = dst ->
      emit_load_gen ctx b (if keep_stack then None else Some c)
        (Some (slot b)) base offset ty;
      true
  | Store { base; offset; value; ty } ->
      let ty = match ty with Some t -> t | None -> I64 in
      if base = dst then begin
        emit_store_gen ctx b (Some (slot b)) base offset None value ty;
        true
      end
      else if value = Reg dst then begin
        emit_store_gen ctx b None base offset (Some (slot b)) value ty;
        true
      end
      else false
  | Atomic_store { base; offset; value; ty; _ } ->
      let ty = match ty with Some t -> t | None -> I64 in
      if base = dst then begin
        emit_store_gen ctx b (Some (slot b)) base offset None value ty;
        true
      end
      else if value = Reg dst then begin
        emit_store_gen ctx b None base offset (Some (slot b)) value ty;
        true
      end
      else false
  | Call { dst = c; func; args } ->
      if not (args_has_reg dst args) then false
      else begin
        let callee = Hashtbl.find_opt ctx.lay.sig_of func in
        let idx =
          match Hashtbl.find_opt ctx.lay.func_index func with
          | Some i -> i
          | None ->
              error "wasm: call to unknown function @%s in @%s" func
                ctx.sig_.fname
        in
        emit_call_args_slot ctx b
          (match callee with Some s -> s.params | None -> [])
          args dst slot;
        byte b 0x10 (* call *);
        uleb_int b idx;
        let result_ty =
          match callee with Some s -> s.return_ty | None -> I64
        in
        let fallible =
          match callee with Some s -> s.return_fallible | None -> false
        in
        if fallible then
          (match c with
           | Some r ->
               set_reg ctx b r;
               (match status_of ctx r with
                | Some si -> set_local b si
                | None -> byte b 0x1a)
           | None -> byte b 0x1a; byte b 0x1a)
        else
          (match c with
           | Some r ->
               if result_ty = Void then i64_const b 0L;
               if not keep_stack then set_reg ctx b r
           | None -> if result_ty <> Void then byte b 0x1a);
        true
      end
  | Call_indirect { dst = c; fn; args; carried_sig } ->
      if fn <> Reg dst && not (args_has_reg dst args)
      then false
      else begin
        let (params, results, fallible) =
          indirect_type ctx.intern ctx.lay ctx.reg_prim c args carried_sig
        in
        let tidx =
          match Hashtbl.find_opt ctx.type_index_of (params, results) with
          | Some i -> i
          | None ->
              error "wasm: call_indirect type not registered in @%s"
                ctx.sig_.fname
        in
        (* unit 91b: guard needs fn/args re-emittable; a slot-fed
           value is spilled to tmp_local once (i64 only -- a
           float slot arg keeps plain indirect) *)
        let candidates = devirt_candidates ctx params results in
        let slot_arg_float = args_slot_float dst args params in
        if candidates = [] || slot_arg_float then begin
          emit_args_wty_slot ctx b args params dst slot false;
          if fn = Reg dst then slot b WI32
          else emit_value_as ctx b fn WI32;
          byte b 0x11 (* call_indirect *);
          uleb_int b tidx;
          uleb_int b 0
        end
        else begin
          let spilled =
            if fn = Reg dst || args_has_reg dst args
            then begin
              slot b WI64;
              set_local b ctx.tmp_local;
              true
            end
            else false
          in
          let from_tmp w =
            get_local b ctx.tmp_local;
            emit_convert b WI64 w
          in
          emit_indirect_guarded ctx b ~params ~results ~tidx
            ~candidates
            ~emit_fn:(fun w ->
              if spilled && fn = Reg dst then from_tmp w
              else emit_value_as ctx b fn w)
            ~emit_args:(fun () ->
              emit_args_wty_slot ctx b args params dst slot spilled)
            ~emit_hit:(devirt_hit_emitter ctx b ~results ~args
                         ~spill:(if spilled then Some dst
                                 else None))
        end;
        if fallible then
          (match c with
           | Some r ->
               set_reg ctx b r;
               (match status_of ctx r with
                | Some si -> set_local b si
                | None -> byte b 0x1a)
           | None -> byte b 0x1a; byte b 0x1a)
        else (match c with
              | Some r -> if not keep_stack then set_reg ctx b r
              | None -> ());
        true
      end
  | Return (Some (Reg r)) when r = dst ->
      if ctx.sig_.return_fallible then begin
        let payload_w =
          if ctx.sig_.return_ty = Void then WI64
          else wty_of_prim ctx.sig_.return_ty
        in
        i64_const b 0L;
        slot b payload_w
      end
      else
        (match result_wtys ctx.sig_.return_ty with
         | [ w ] -> slot b w
         | [] -> slot b WI64; byte b 0x1a (* drop *)
         | _ -> slot b WI64);
      byte b 0x0f (* return *);
      true
  | Br { cond; then_label; else_label } when cond = dst ->
      emit_br2 ctx b seg_idx is_last
        (segment_of ctx then_label) (segment_of ctx else_label)
        (fun negated ->
           slot b WI64;
           byte b 0x50 (* i64.eqz *);
           if not negated then byte b 0x45 (* i32.eqz *));
      true
  | Br_null { reg; null_label; notnull_label } when reg = dst ->
      emit_br2 ctx b seg_idx is_last
        (segment_of ctx null_label) (segment_of ctx notnull_label)
        (fun negated ->
           slot b WI64; byte b 0x50 (* i64.eqz *);
           if negated then byte b 0x45 (* i32.eqz *));
      true
  | Alloc { dst = c; size = Reg r; _ } when r = dst ->
      (match ctx.alloc_helper with
       | Some idx ->
           slot b WI64;
           byte b 0x10 (* call $alloc *);
           uleb_int b idx;
           set_reg ctx b c
       | None -> emit_alloc_gen ctx b c (Reg r) (Some (slot b)) false);
      true
  | Ptr_add { dst = c; base; off } ->
      if base = dst then begin
        slot b WI64;
        emit_value_as ctx b off WI64;
        byte b 0x7c;
        if not keep_stack then set_reg ctx b c;
        true
      end
      else if off = Reg dst then begin
        emit_reg_as ctx b base WI64;
        slot b WI64;
        byte b 0x7c;
        if not keep_stack then set_reg ctx b c;
        true
      end
      else false
  | Memcpy { dst = d; src; n } | Memmove { dst = d; src; n } ->
      (* memcpy and memmove both lower to memory.copy (10);
         12 is table.init (unit 33 regression find) *)
      let opcode = 10 in
      if d <> Reg dst && src <> Reg dst && n <> Reg dst then false
      else begin
        (if d = Reg dst then slot b WI32
         else emit_value_as ctx b d WI32);
        (if src = Reg dst then slot b WI32
         else emit_value_as ctx b src WI32);
        (if n = Reg dst then slot b WI32
         else emit_value_as ctx b n WI32);
        byte b 0xfc;
        uleb_int b opcode;
        byte b 0x00;
        byte b 0x00;
        true
      end
  | Memset { dst = d; val_byte; n } ->
      if d <> Reg dst && val_byte <> Reg dst && n <> Reg dst then false
      else begin
        (if d = Reg dst then slot b WI32
         else emit_value_as ctx b d WI32);
        (if val_byte = Reg dst then slot b WI32
         else emit_value_as ctx b val_byte WI32);
        (if n = Reg dst then slot b WI32
         else emit_value_as ctx b n WI32);
        byte b 0xfc;
        uleb_int b 11 (* memory.fill *);
        byte b 0x00;
        true
      end
  | _ -> false

(* emit one segment with unit-21 peephole fusion:
   - cmp whose only use is the following br: compare straight
     into the branch condition (no extend/set/get/eqz/eqz)
   - ptr_add whose only use is the following load/store base:
     address computed inline (no set/get of the interior reg)
   unit 27 adds single-use stack forwarding (above) and dead
   pure-producer elimination *)
(* unit 184: emit_segment state walk at top level (was
   uses_of/emit_intervening/eligible/skip_from/chain closures
   + i/j/k refs allocated per segment/instruction; dead,
   consumer-scan, br-fuse, chain-forward and gap emission
   order verbatim) *)
type eseg_state = {
  eseg_ctx : fctx;
  eseg_b : Buffer.t;
  eseg_seg : int;
  eseg_uses : int array;
  eseg_arr : instruction array;
  eseg_n : int;
}

let eseg_uses_of st r =
  match intern_find st.eseg_ctx.intern r with
  | Some i when i < Array.length st.eseg_uses -> st.eseg_uses.(i)
  | _ -> 0

let eseg_eligible st r =
  eseg_uses_of st r = 1
  && not (reg_mem st.eseg_ctx st.eseg_ctx.owning_regs r)
  && not (reg_mem st.eseg_ctx st.eseg_ctx.fallible_regs r)
  && not ((status_of st.eseg_ctx r <> None))

let rec eseg_emit_range st k hi =
  if k < hi then begin
    emit_inst st.eseg_ctx st.eseg_b st.eseg_seg false st.eseg_arr.(k);
    eseg_emit_range st (k + 1) hi
  end

let rec eseg_gaps st = function
  | [] -> ()
  | (lo, hi) :: rest -> eseg_emit_range st lo hi; eseg_gaps st rest

(* consumer index: skip release/move of unrelated registers;
   an owning release may only be skipped when the producer
   cannot trap (unit 30) *)
let rec eseg_consumer_idx st inst dst j =
  if j < st.eseg_n
     && (match st.eseg_arr.(j).body with
         | Move_inst reg -> reg <> dst
         | Release reg ->
             reg <> dst
             && (is_float (prim_of_reg st.eseg_ctx reg)
                 || not (reg_mem st.eseg_ctx st.eseg_ctx.owning_regs reg)
                 || not (producer_traps inst))
         | _ -> false)
  then eseg_consumer_idx st inst dst (j + 1)
  else j

(* gaps after the first chain link may only skip no-op
   releases (see unit 30 note in git history) *)
let rec eseg_skip_from st dst k =
  if k < st.eseg_n
     && (match st.eseg_arr.(k).body with
         | Move_inst reg -> reg <> dst
         | Release reg ->
             reg <> dst
             && (is_float (prim_of_reg st.eseg_ctx reg)
                 || not (reg_mem st.eseg_ctx st.eseg_ctx.owning_regs reg))
         | _ -> false)
  then eseg_skip_from st dst (k + 1)
  else k

let eseg_chain_slot st consumer pdst slot c buf w =
  ignore (emit_consumer_slot st.eseg_ctx buf st.eseg_seg false
            consumer pdst slot true);
  emit_convert buf (wty_of_prim (prim_of_reg st.eseg_ctx c)) w

let rec eseg_chain st pdst slot cidx gaps =
  let consumer = st.eseg_arr.(cidx) in
  let extended =
    match producer_dst consumer.body with
    | Some c when eseg_eligible st c
                  && producer_stackable st.eseg_ctx consumer ->
        let probe = Buffer.create 256 in
        if not (emit_consumer_slot st.eseg_ctx probe st.eseg_seg false
                  consumer pdst slot true)
        then None
        else begin
          let k = eseg_skip_from st c (cidx + 1) in
          if k >= st.eseg_n then None
          else
            eseg_chain st c (eseg_chain_slot st consumer pdst slot c) k
              ((cidx + 1, k) :: gaps)
        end
    | _ -> None
  in
  match extended with
  | Some _ -> extended
  | None ->
      let scratch = Buffer.create 256 in
      if emit_consumer_slot st.eseg_ctx scratch st.eseg_seg
           (cidx = st.eseg_n - 1) consumer pdst slot false
      then Some (cidx, scratch, gaps)
      else None

let eseg_fwd_slot st inst dst buf w =
  emit_producer_stack st.eseg_ctx buf inst;
  emit_convert buf (wty_of_prim (prim_of_reg st.eseg_ctx dst)) w

let eseg_cmp_cond st a bop opcode is_float negated =
  let w = if is_float then WF64 else WI64 in
  emit_value_as st.eseg_ctx st.eseg_b a w;
  emit_value_as st.eseg_ctx st.eseg_b bop w;
  if negated && not is_float then
    (* integer compare negation is exact; float is not
       (NaN), keep the eqz *)
    byte st.eseg_b (cmp_opcode_neg opcode)
  else begin
    byte st.eseg_b opcode;
    if negated then byte st.eseg_b 0x45 (* i32.eqz *)
  end

let rec eseg_walk st i =
  if i < st.eseg_n then begin
    let inst = st.eseg_arr.(i) in
    (* unit 131: producer dst + its use count once per inst *)
    let dst_opt = producer_dst inst.body in
    let dst_uses =
      match dst_opt with Some d -> eseg_uses_of st d | None -> 0 in
    (* unit 27 dead pure producer *)
    let dead =
      match dst_opt with
      | Some dst
        when dst_uses = 0
             && not (reg_mem st.eseg_ctx st.eseg_ctx.owning_regs dst)
             && not ((status_of st.eseg_ctx dst <> None))
             && not (producer_traps inst)
             && producer_stackable st.eseg_ctx inst ->
          (match inst.body with
           | Call _ | Call_indirect _ | Alloc _ -> false
           | _ -> true)
      | _ -> false
    in
    if dead then eseg_walk st (i + 1)
    else begin
      let j =
        match dst_opt with
        | Some dst when dst_uses = 1 -> eseg_consumer_idx st inst dst (i + 1)
        | _ -> i + 1
      in
      let next = if j < st.eseg_n then Some st.eseg_arr.(j) else None in
      let fused =
        match inst.body, next with
        | Op { dst; op; a; b = Some bop; _ },
          Some { body = Br { cond; then_label; else_label }; _ }
          when cond = dst && dst_uses = 1 ->
            (match cmp_opcode st.eseg_ctx op a with
             | Some (opcode, is_float) ->
                 eseg_emit_range st (i + 1) j;
                 emit_br2 st.eseg_ctx st.eseg_b st.eseg_seg (j = st.eseg_n - 1)
                   (segment_of st.eseg_ctx then_label)
                   (segment_of st.eseg_ctx else_label)
                   (eseg_cmp_cond st a bop opcode is_float);
                 true
             | None -> false)
        | _ -> false
      in
      if fused then eseg_walk st (j + 1)
      else begin
        let forwarded =
          match dst_opt, next with
          | Some dst, Some _consumer
            when eseg_eligible st dst
                 && producer_stackable st.eseg_ctx inst ->
              (match eseg_chain st dst (eseg_fwd_slot st inst dst) j [] with
               | Some (end_idx, scratch, gaps) ->
                   eseg_emit_range st (i + 1) j;
                   eseg_gaps st (List.rev gaps);
                   Buffer.add_buffer st.eseg_b scratch;
                   eseg_walk st (end_idx + 1);
                   true
               | None -> false)
          | _ -> false
        in
        if forwarded then ()
        else begin
          emit_inst st.eseg_ctx st.eseg_b st.eseg_seg (i = st.eseg_n - 1) inst;
          eseg_walk st (i + 1)
        end
      end
    end
  end

let emit_segment ctx b seg_idx uses seg =
  let arr = Array.of_list seg in
  eseg_walk
    { eseg_ctx = ctx; eseg_b = b; eseg_seg = seg_idx; eseg_uses = uses;
      eseg_arr = arr; eseg_n = Array.length arr }
    0

(* unit 22 structured region emission over segment range
   [lo,hi), entered at lo, exiting by fallthrough to hi.
   - a loop header at lo (back edge from within, single-entry
     extent) wraps block{loop{...}}: back/continue branches to
     lo br the loop, exit branches to the extent end br the
     block, end-of-body fallthrough brs the block;
   - a forward branch from segment lo to t in (lo+1,hi) wraps
     the skipped range in block(s) claimed by t (join branches
     br out), then continues at t;
   - otherwise segment lo emits plainly and the range recurses.
   Branches to claimed targets are structured br/br_if; branches
   outside the current unit dispatch; an unclaimed branch into
   the unit interior raises Region_fail (dispatch cannot land
   there), and the candidate region is abandoned. *)
(* unit 184: tail walk (was List.rev allocation per call) *)
let rec seg_last = function
  | [] -> None
  | [ last ] -> Some last
  | _ :: rest -> seg_last rest

let seg_can_fallthrough seg =
  match seg_last seg with
  | None -> true
  | Some last ->
      (match last.body with
       | Jmp _ | Br _ | Br_null _ | Return _ | Panic _ | Panic_msg _
       | Early_return -> false
       | _ -> true)

(* unit 158: per-function branch-target index (was: emit_range
   and unit formation rescanned the whole targets array with
   List.mem / Array.iteri at every segment lo -- quadratic in
   segment count inside the whole-function trial).  ti_srcs.(t)
   lists sources of t in descending order (consed while walking
   sources ascending); ti_src_min/max bound them (empty:
   min = n, max = -1).  Queries below are exact restatements:
   - back extent of lo in [lo,hi): largest source of lo below
     hi, kept only when >= lo;
   - single entry [h,extent]: every target t in (h,extent] has
     all sources inside [h,extent];
   - forward claim (lo,bound): every target u in (lo,bound)
     has all sources inside [lo,bound). *)
type target_info = {
  ti_src_min : int array;
  ti_src_max : int array;
  ti_srcs : int list array;
}

(* unit 182: fill walk at top level (was Array.iteri +
   List.iter closures per function); source order verbatim *)
let rec ti_fill_ts ti j = function
  | [] -> ()
  | t :: ts ->
      if j < ti.ti_src_min.(t) then ti.ti_src_min.(t) <- j;
      if j > ti.ti_src_max.(t) then ti.ti_src_max.(t) <- j;
      ti.ti_srcs.(t) <- j :: ti.ti_srcs.(t);
      ti_fill_ts ti j ts

let rec ti_fill ti targets j =
  if j < Array.length targets then begin
    ti_fill_ts ti j targets.(j);
    ti_fill ti targets (j + 1)
  end

let target_info_of targets =
  let n = Array.length targets in
  let ti =
    { ti_src_min = Array.make n n;
      ti_src_max = Array.make n (-1);
      ti_srcs = Array.make n [] }
  in
  ti_fill ti targets 0;
  ti

(* unit 188: back-extent scan at top level (was go closure per
   region query; first-hit verbatim) *)
let rec ti_back_scan lo hi = function
  | [] -> -1
  | s :: _ when s < hi -> if s >= lo then s else -1
  | _ :: rest -> ti_back_scan lo hi rest

let ti_back_extent ti lo hi = ti_back_scan lo hi ti.ti_srcs.(lo)

let ti_single_entry ti h extent =
  let ok = ref true in
  let t = ref (h + 1) in
  while !ok && !t <= extent do
    if ti.ti_src_min.(!t) < h || ti.ti_src_max.(!t) > extent
    then ok := false
    else incr t
  done;
  !ok

let ti_fwd_ok ti lo bound =
  let ok = ref true in
  let u = ref (lo + 1) in
  while !ok && !u < bound do
    if ti.ti_src_min.(!u) < lo || ti.ti_src_max.(!u) >= bound
    then ok := false
    else incr u
  done;
  !ok

(* unit 182: emit_range forward/join walks at top level
   (were List.filter/fold_left/iter closures + cur/p refs
   per region); least fixed point and raise order verbatim *)
let rec er_fwds lo hi acc = function
  | [] -> List.sort_uniq compare acc
  | t :: ts ->
      er_fwds lo hi (if t > lo + 1 && t < hi then t :: acc else acc) ts

let rec er_fwd_check ti lo = function
  | [] -> ()
  | t :: ts ->
      if not (ti_fwd_ok ti lo t) then raise Region_fail;
      er_fwd_check ti lo ts

let rec er_max acc = function
  | [] -> acc
  | t :: ts -> er_max (max acc t) ts

let rec er_join_targets hi cur = function
  | [] -> cur
  | t :: ts ->
      er_join_targets hi (if t > cur && t <= hi then t else cur) ts

let rec er_join_scan targets hi cur p =
  if p < cur then
    er_join_scan targets hi (er_join_targets hi cur targets.(p)) (p + 1)
  else cur

let rec emit_range ctx b uses segments targets ti lo hi =
  if lo < hi then begin
    let back_extent = ti_back_extent ti lo hi in
    if back_extent >= lo
       && claim_depth ctx lo = None
       && ti_single_entry ti lo back_extent
    then begin
      let e = back_extent + 1 in
      byte b 0x02; byte b 0x40; (* block exit *)
      incr ctx.nest;
      ctx.handlers := (e, !(ctx.nest) - 1) :: !(ctx.handlers);
      byte b 0x03; byte b 0x40; (* loop *)
      incr ctx.nest;
      ctx.handlers := (lo, !(ctx.nest) - 1) :: !(ctx.handlers);
      emit_range ctx b uses segments targets ti lo e;
      if seg_can_fallthrough segments.(e - 1) then emit_jump ctx b e;
      ctx.handlers := List.tl (List.tl !(ctx.handlers));
      ctx.nest := !(ctx.nest) - 2;
      byte b 0x0b (* end loop *);
      byte b 0x0b (* end block *);
      emit_range ctx b uses segments targets ti e hi
    end
    else begin
      let fwds = er_fwds lo hi [] targets.(lo) in
      match fwds with
      | [] ->
          emit_segment ctx b lo uses segments.(lo);
          emit_range ctx b uses segments targets ti (lo + 1) hi
      | _ ->
          er_fwd_check ti lo fwds;
          (* unit 92: if/else diamond -- segments skipped by the
             forward branch may themselves branch past the join
             target to a further join j (BODY br ODD / EVEN jmp
             NEXT / ODD jmp NEXT).  Without an outer block
             claiming j that jmp is unclaimed inside the region
             and the whole region fell back to dispatch.  Compute
             the join closure over (lo, cur) and claim it. *)
          let join =
            (* unit 158: incremental closure scan -- cur only
               grows, and a scanned segment's targets are all
               <= cur once scanned, so each segment is scanned
               once (was: full rescan of (lo,cur) per growth);
               same least fixed point *)
            let fwd_max = er_max lo fwds in
            let cur = er_join_scan targets hi fwd_max (lo + 1) in
            if cur > fwd_max && claim_depth ctx cur = None
            then Some cur else None
          in
          (match join with
           | None -> er_wrap ctx b uses segments targets ti lo hi
                       (List.rev fwds)
           | Some j ->
               if not (ti_fwd_ok ti lo j) then raise Region_fail;
               byte b 0x02; byte b 0x40; (* block diamond join *)
               incr ctx.nest;
               ctx.handlers := (j, !(ctx.nest) - 1) :: !(ctx.handlers);
               er_wrap ctx b uses segments targets ti lo j
                 (List.rev fwds);
               ctx.handlers := List.tl !(ctx.handlers);
               decr ctx.nest;
               byte b 0x0b (* end block *);
               emit_range ctx b uses segments targets ti j hi)
    end
  end

(* unit 182: join-block wrap recursion at top level (was a
   local recursive closure per region); handler push/pop and
   emission order verbatim *)
and er_wrap ctx b uses segments targets ti lo hi = function
  | [] ->
      emit_segment ctx b lo uses segments.(lo);
      emit_range ctx b uses segments targets ti (lo + 1) hi
  | t :: rest ->
      byte b 0x02; byte b 0x40; (* block join *)
      incr ctx.nest;
      ctx.handlers := (t, !(ctx.nest) - 1) :: !(ctx.handlers);
      er_wrap ctx b uses segments targets ti lo t rest;
      ctx.handlers := List.tl !(ctx.handlers);
      decr ctx.nest;
      byte b 0x0b (* end block *);
      emit_range ctx b uses segments targets ti t hi

(* unit 26 peephole over an emitted function body (locals decl +
   instructions): local.set x; local.get x -> local.tee x, and
   i64.const 0; i64.eq -> i64.eqz (i64.ne -> eqz;eqz).  Adjacency
   is in the decoded instruction stream, so a pair split by
   end/else never rewrites (tee would leave a value at the block
   end).  Unknown opcodes abort the rewrite for that body. *)
(* unit 26c peephole + unit 28 local compaction over one emitted
   function body (locals declaration + code).  Peephole:
   local.set x; local.get x -> local.tee x, i64.const 0; i64.eq
   -> i64.eqz (i64.ne -> eqz;eqz).  Compaction: non-param locals
   never referenced (forwarded/dead-eliminated registers, the pc
   local in dispatch-free bodies, unused aux scratch) drop out of
   the declaration and the rest renumber; set-only locals rewrite
   local.set -> drop; get-only i32/i64 locals are the zero-init
   constant, so local.get -> const 0.  Unit 31 adds dead-code
   elimination after unconditional terminators.  Adjacency is in
   the decoded instruction stream, so a pair split by end/else
   never rewrites; unknown opcodes abort the whole pass for that
   body. *)
(* unit 94c: parallel-array decode (no per-inst tuple/list),
   in-place dead-code compaction, verbatim-run coalescing in
   the emit loop, and physical-identity return when a pass
   changes nothing.  Byte output identical to the pre-94c
   implementation (examples hash + census verified). *)
(* unit 120: decode scratch arrays reused across peephole_once
   calls (peephole is never reentrant: peephole_body is the only
   caller and emission helpers do not recurse into it), so the
   per-round alloc/zero of four cap-sized arrays disappears.
   Operands are plain ints: indices and i32 consts always fit;
   an i64 const outside (-2^62, 2^62) stores the min_int
   sentinel in operands and its exact value in a side list
   keyed by instruction index (remapped by dead-code
   compaction), consulted only by const folding.  The sentinel
   never equals 0/1/-1 or a local index, so every other
   operand test is unchanged. *)
let peep_scratch_ops = ref (Array.make 0 0)
let peep_scratch_operands = ref (Array.make 0 0)
let peep_scratch_starts = ref (Array.make 0 0)
let peep_scratch_stops = ref (Array.make 0 0)

(* unit 180: peephole mid/emit helpers at top level (was
   flush_run/verbatim/emit_local_op/const_fold/uleb_len
   closures + run refs + kept-runs fold/iter closures per
   peephole_once call; decode state machine untouched --
   unit 118 proved its state-passing form slower.  Run
   coalescing, fold values and emit order verbatim) *)
type pe_state = {
  pe_out : Buffer.t;
  pe_s : string;
  pe_starts : int array;
  pe_stops : int array;
  pe_remap : int array;
  pe_extra_tys : int array;
  pe_n_params : int;
  mutable pe_run_start : int;
  mutable pe_run_stop : int;
}

let pe_flush st =
  if st.pe_run_start >= 0 then begin
    Buffer.add_substring st.pe_out st.pe_s st.pe_run_start
      (st.pe_run_stop - st.pe_run_start);
    st.pe_run_start <- -1
  end

let pe_verbatim st k =
  if st.pe_run_start >= 0 && st.pe_run_stop = st.pe_starts.(k) then
    st.pe_run_stop <- st.pe_stops.(k)
  else begin
    pe_flush st;
    st.pe_run_start <- st.pe_starts.(k);
    st.pe_run_stop <- st.pe_stops.(k)
  end

let pe_emit_local st op idx =
  if st.pe_remap.(idx) >= 0 then begin
    pe_flush st;
    byte st.pe_out op;
    uleb_int st.pe_out st.pe_remap.(idx)
  end
  else if op = 0x21 then begin pe_flush st; byte st.pe_out 0x1a end
  else if op = 0x20 then begin
    pe_flush st;
    byte st.pe_out
      (if st.pe_extra_tys.(idx - st.pe_n_params) = 0x7f
       then 0x41 else 0x42);
    byte st.pe_out 0x00
  end
  else raise Exit

let rec pe_runs acc = function
  | [] -> List.rev acc
  | ty :: rest ->
      pe_runs
        (match acc with
         | (cnt, ty') :: r when ty' = ty -> (cnt + 1, ty) :: r
         | _ -> (1, ty) :: acc)
        rest

let rec pe_runs_emit out = function
  | [] -> ()
  | (cnt, ty) :: rest ->
      uleb_int out cnt; byte out ty; pe_runs_emit out rest

let rec pe_uleb_len v acc =
  if v < 128 then acc else pe_uleb_len (v lsr 7) (acc + 1)

(* unit 34: const;const;binop/cmp folding (no div/rem: trap
   semantics; shifts mask like the hardware) *)
let pe_const_fold ops operands m big_consts k =
  if k + 2 >= m then None
  else
    let o1 = ops.(k) and ai = operands.(k) in
    let o2 = ops.(k + 1) and bi = operands.(k + 1) in
    let o3 = ops.(k + 2) in
    if o1 <> o2 || (o1 <> 0x41 && o1 <> 0x42) then None
    else
      let a =
        if ai = min_int then List.assoc k big_consts
        else Int64.of_int ai
      in
      let b =
        if bi = min_int then List.assoc (k + 1) big_consts
        else Int64.of_int bi
      in
      let bits = if o1 = 0x41 then 32 else 64 in
      let mask = if bits = 32 then 0xffffffffL else -1L in
      let ua = Int64.logand a mask and ub = Int64.logand b mask in
      let sh = Int64.to_int b land (bits - 1) in
      let r =
        match (bits, o3) with
        | _, (0x6a | 0x7c) -> Some (false, Int64.add a b)
        | _, (0x6b | 0x7d) -> Some (false, Int64.sub a b)
        | _, (0x6c | 0x7e) -> Some (false, Int64.mul a b)
        | _, (0x71 | 0x83) -> Some (false, Int64.logand a b)
        | _, (0x72 | 0x84) -> Some (false, Int64.logor a b)
        | _, (0x73 | 0x85) -> Some (false, Int64.logxor a b)
        | _, (0x74 | 0x86) -> Some (false, Int64.shift_left a sh)
        | _, (0x75 | 0x87) -> Some (false, Int64.shift_right a sh)
        | _, (0x76 | 0x88) ->
            Some (false, Int64.shift_right_logical ua sh)
        | _, (0x77 | 0x89) ->
            Some (false, Int64.logor (Int64.shift_left ua sh)
                    (Int64.shift_right_logical ua (bits - sh)))
        | _, (0x78 | 0x8a) ->
            Some (false, Int64.logor (Int64.shift_right_logical ua sh)
                    (Int64.shift_left ua (bits - sh)))
        | _, (0x46 | 0x51) -> Some (true, if a = b then 1L else 0L)
        | _, (0x47 | 0x52) -> Some (true, if a <> b then 1L else 0L)
        | _, (0x48 | 0x53) ->
            Some (true, if Int64.compare a b < 0 then 1L else 0L)
        | _, (0x49 | 0x54) ->
            Some (true,
                  if Int64.unsigned_compare ua ub < 0 then 1L else 0L)
        | _, (0x4a | 0x55) ->
            Some (true, if Int64.compare a b > 0 then 1L else 0L)
        | _, (0x4b | 0x56) ->
            Some (true,
                  if Int64.unsigned_compare ua ub > 0 then 1L else 0L)
        | _, (0x4c | 0x57) ->
            Some (true, if Int64.compare a b <= 0 then 1L else 0L)
        | _, (0x4d | 0x58) ->
            Some (true,
                  if Int64.unsigned_compare ua ub <= 0 then 1L else 0L)
        | _, (0x4e | 0x59) ->
            Some (true, if Int64.compare a b >= 0 then 1L else 0L)
        | _, (0x4f | 0x5a) ->
            Some (true,
                  if Int64.unsigned_compare ua ub >= 0 then 1L else 0L)
        | _ -> None
      in
      match r with
      | Some (is_i32, v) ->
          let v =
            if bits = 32 && not is_i32
            then Int64.shift_right (Int64.shift_left v 32) 32
            else v
          in
          Some (is_i32 || bits = 32, v)
      | None -> None

let peephole_once (n_params : int) (s : string) : string =
  let n = String.length s in
  let get i = Char.code s.[i] in
  let i = ref 0 in
  (* unit 96d: single-byte fast paths (most operands) and
     skip variants for ignored operands (no accumulator) *)
  let read_uleb () =
    let b = get !i in
    incr i;
    if b < 0x80 then b
    else begin
      let acc = ref (b land 0x7f) in
      let shift = ref 7 in
      let cont = ref true in
      while !cont do
        let b = get !i in
        incr i;
        acc := !acc lor ((b land 0x7f) lsl !shift);
        if b land 0x80 = 0 then cont := false else shift := !shift + 7
      done;
      !acc
    end
  in
  let skip_leb () =
    while get !i >= 0x80 do incr i done;
    incr i
  in
  let read_sleb () =
    let b = get !i in
    incr i;
    if b < 0x80 then
      if b land 0x40 <> 0 then Int64.of_int (b - 0x80)
      else Int64.of_int b
    else begin
      let acc = ref (Int64.of_int (b land 0x7f)) in
      let shift = ref 7 in
      let cont = ref true in
      while !cont do
        let b = get !i in
        incr i;
        acc := Int64.logor !acc
            (Int64.shift_left (Int64.of_int (b land 0x7f)) !shift);
        if b land 0x80 = 0 then begin
          if b land 0x40 <> 0 then
            acc := Int64.sub !acc (Int64.shift_left 1L (!shift + 7));
          cont := false
        end else shift := !shift + 7
      done;
      !acc
    end
  in
  let peep_t0 = Sys.time () in
  try
    (* parse locals declaration into per-local type bytes *)
    let nruns = read_uleb () in
    let extra_tys = ref [] in
    for _ = 1 to nruns do
      let cnt = read_uleb () in
      let ty = get !i in
      for _ = 1 to cnt do extra_tys := ty :: !extra_tys done;
      incr i
    done;
    let extra_tys = Array.of_list (List.rev !extra_tys) in
    let locals_end = !i in
    (* decode to parallel arrays (unit 120 scratch reuse) *)
    let need = max 256 (min 16384 (n / 2 + 16)) in
    let cap = ref (Array.length !peep_scratch_ops) in
    if !cap < need then begin
      peep_scratch_ops := Array.make need 0;
      peep_scratch_operands := Array.make need 0;
      peep_scratch_starts := Array.make need 0;
      peep_scratch_stops := Array.make need 0;
      cap := need
    end;
    let ops = ref !peep_scratch_ops in
    let operands = ref !peep_scratch_operands in
    let starts = ref !peep_scratch_starts in
    let stops = ref !peep_scratch_stops in
    let big_consts = ref [] in
    let ninst = ref 0 in
    while !i < n do
      let start = !i in
      let op = get !i in
      incr i;
      let operand = ref 0 in
      (match op with
       | 0x02 | 0x03 | 0x04 -> skip_leb ()
       | 0x0c | 0x0d | 0x10 | 0x20 | 0x21 | 0x22 | 0x23 | 0x24
       | 0x25 | 0x26 ->
           operand := read_uleb ()
       | 0x0e ->
           let cnt = read_uleb () in
           for _ = 1 to cnt + 1 do skip_leb () done
       | 0x11 ->
           skip_leb (); skip_leb ()
       | _ when op >= 0x28 && op <= 0x3e ->
           skip_leb (); skip_leb ()
       | 0x3f | 0x40 -> incr i
       | 0x41 | 0x42 ->
           let v = read_sleb () in
           if v > -4611686018427387904L && v < 4611686018427387904L
           then operand := Int64.to_int v
           else begin
             operand := min_int;
             big_consts := (!ninst, v) :: !big_consts
           end
       | 0x43 -> i := !i + 4
       | 0x44 -> i := !i + 8
       | 0xd0 -> skip_leb ()
       | 0xd2 -> skip_leb ()
       | 0xfc ->
           let sub = read_uleb () in
           (match sub with
            (* two index operands: memory.init/copy, table.init/copy.
               One: data.drop, memory.fill, elem.drop, table.grow/
               size/fill.  Getting memory.fill wrong desyncs the
               decode and the dead-code filter then deletes the
               rest of the body (unit 33 regression find) *)
            | 8 | 10 | 12 | 14 ->
                skip_leb (); skip_leb ()
            | 9 | 11 | 13 | 15 | 16 | 17 -> skip_leb ()
            | _ -> ())
       | 0x00 | 0x01 | 0x05 | 0x0b | 0x0f | 0x1a | 0x1b -> ()
       | _ when op >= 0x45 && op <= 0xc4 -> ()
       | _ -> raise Exit);
      if !ninst = !cap then begin
        let ncap = !cap * 2 in
        let grow_int a =
          let b = Array.make ncap 0 in
          Array.blit a 0 b 0 !cap; b
        in
        ops := grow_int !ops;
        starts := grow_int !starts;
        stops := grow_int !stops;
        operands := grow_int !operands;
        cap := ncap
      end;
      (!ops).(!ninst) <- op;
      (!operands).(!ninst) <- !operand;
      (!starts).(!ninst) <- start;
      (!stops).(!ninst) <- !i;
      incr ninst
    done;
    peep_scratch_ops := !ops;
    peep_scratch_operands := !operands;
    peep_scratch_starts := !starts;
    peep_scratch_stops := !stops;
    let ops = !ops and operands = !operands
    and starts = !starts and stops = !stops in
    profile_since 15 peep_t0;
    let peep_t0 = Sys.time () in
    (* unit 31 dead-code elimination, in-place compaction:
       instructions after an unconditional terminator
       (br/br_table/return/unreachable) up to the else/end
       closing the construct at the terminator's depth are
       unreachable.  The closing else/end stays; nested
       constructs inside the dead region drop whole. *)
    let changed = ref false in
    let m =
      let depth = ref 0 in
      let dead_depth = ref (-1) in
      let w = ref 0 in
      for r = 0 to !ninst - 1 do
        let op = ops.(r) in
        let keep =
          if !dead_depth >= 0 then
            match op with
            | 0x02 | 0x03 | 0x04 -> incr depth; false
            | 0x0b when !depth = !dead_depth ->
                dead_depth := -1; decr depth; true
            | 0x05 when !depth = !dead_depth ->
                dead_depth := -1; true
            | 0x0b -> decr depth; false
            | _ -> false
          else begin
            (match op with
             | 0x02 | 0x03 | 0x04 -> incr depth
             | 0x0b -> decr depth
             | 0x00 | 0x0c | 0x0e | 0x0f -> dead_depth := !depth
             | _ -> ());
            true
          end
        in
        if keep then begin
          (* unit 120: big-const side list follows compaction *)
          if operands.(r) = min_int then
            big_consts :=
              (!w, List.assoc r !big_consts)
              :: List.remove_assoc r !big_consts;
          if !w <> r then begin
            ops.(!w) <- op;
            operands.(!w) <- operands.(r);
            starts.(!w) <- starts.(r);
            stops.(!w) <- stops.(r)
          end;
          incr w
        end else changed := true
      done;
      !w
    in
    (* unit 28 local compaction: classify each extra local.
       unit 160: this scan, the unit 34 innermost-construct
       scan and the unit 37 const0-eligibility scan were three
       full passes over the decoded arrays (two with a list
       construct stack consed per block/loop/if); fused into
       one pass with an array stack.  Per-instruction read
       order is preserved exactly: innermost and const0
       eligibility see the stack/seen state before instruction
       k updates it. *)
    let n_extra = Array.length extra_tys in
    let gets = Array.make (n_params + n_extra) false in
    let sets = Array.make (n_params + n_extra) false in
    let tees = Array.make (n_params + n_extra) false in
    let innermost = Array.make m 0 in
    let const0_elig = Array.make m false in
    let seen_ref = Array.make (n_params + n_extra) false in
    let cstack = Array.make (m + 1) 0 in
    let csp = ref 0 in
    let loop_depth = ref 0 in
    for k = 0 to m - 1 do
      let op = ops.(k) in
      let idx = operands.(k) in
      if idx < n_params + n_extra then
        (match op with
         | 0x20 -> gets.(idx) <- true
         | 0x21 -> sets.(idx) <- true
         | 0x22 -> tees.(idx) <- true
         | _ -> ());
      innermost.(k) <- (if !csp = 0 then 0 else cstack.(!csp - 1));
      (if (op = 0x41 || op = 0x42) && idx = 0
          && !loop_depth = 0 && k + 1 < m then
         let op2 = ops.(k + 1) in
         let tgt = operands.(k + 1) in
         if (op2 = 0x21 || op2 = 0x22)
            && tgt >= n_params && tgt < n_params + n_extra
            && not seen_ref.(tgt)
         then const0_elig.(k) <- true);
      (match op with
       | 0x20 | 0x21 | 0x22 ->
           if idx >= 0 && idx < n_params + n_extra then
             seen_ref.(idx) <- true
       | _ -> ());
      match op with
      | 0x02 | 0x03 | 0x04 ->
          cstack.(!csp) <- op;
          incr csp;
          if op = 0x03 then incr loop_depth
      | 0x0b ->
          if !csp > 0 then begin
            decr csp;
            if cstack.(!csp) = 0x03 then decr loop_depth
          end
      | _ -> ()
    done;
    (* remap.(idx) = new index, or -1 when the local drops out;
       params always keep their index *)
    let remap = Array.make (n_params + n_extra) (-1) in
    for idx = 0 to n_params - 1 do remap.(idx) <- idx done;
    let next_idx = ref n_params in
    let kept_tys = ref [] in
    for e = 0 to n_extra - 1 do
      let idx = n_params + e in
      let ty = extra_tys.(e) in
      let keep =
        tees.(idx)
        || (gets.(idx) && sets.(idx))
        || (gets.(idx) && ty <> 0x7e && ty <> 0x7f)
      in
      if keep then begin
        remap.(idx) <- !next_idx;
        incr next_idx;
        kept_tys := ty :: !kept_tys
      end
    done;
    let kept_tys = List.rev !kept_tys in
    let n_kept = List.length kept_tys in
    if n_kept <> n_extra then changed := true;
    let out = Buffer.create n in
    if n_kept = n_extra then
      Buffer.add_substring out s 0 locals_end
    else begin
      let runs = pe_runs [] kept_tys in
      vec_len out (List.length runs);
      pe_runs_emit out runs
    end;
    (* unit 180: verbatim run coalescing state (pe_state) *)
    let pe =
      { pe_out = out; pe_s = s; pe_starts = starts; pe_stops = stops;
        pe_remap = remap; pe_extra_tys = extra_tys;
        pe_n_params = n_params; pe_run_start = -1; pe_run_stop = -1 }
    in
    profile_since 16 peep_t0;
    let peep_t0 = Sys.time () in
    let k = ref 0 in
    while !k < m do
      let op = ops.(!k) in
      let operand = operands.(!k) in
      let has_next = !k + 1 < m in
      let op2 = if has_next then ops.(!k + 1) else -1 in
      let operand2 = if has_next then operands.(!k + 1) else 0 in
      if op = 0x0f && op2 = 0x0b && !k = m - 2 then begin
        (* unit 34: return before the function end is fallthrough *)
        changed := true;
        incr k
      end
      else if op = 0x0c && op2 = 0x0b && operand = 0
              && (innermost.(!k) = 0x02 || innermost.(!k) = 0x04) then begin
        (* unit 34: br 0 to the immediately following end *)
        changed := true;
        incr k
      end
      else if (op = 0x41 || op = 0x42) && op2 = 0x21
              && operand = 0 && const0_elig.(!k) then begin
        (* unit 37: const 0; set of a zero-init local deletes *)
        changed := true;
        k := !k + 2
      end
      else if (op = 0x41 || op = 0x42) && op2 = 0x22
              && operand = 0 && const0_elig.(!k) then begin
        changed := true;
        pe_verbatim pe !k;
        k := !k + 2
      end
      else if (op = 0x41 || op = 0x42) then
        (match pe_const_fold ops operands m !big_consts !k with
         | Some (is_i32, v) ->
             changed := true;
             pe_flush pe;
             byte out (if is_i32 then 0x41 else 0x42);
             sleb out v;
             k := !k + 3
         | None ->
             if op = 0x42 && op2 = 0x51 && operand = 0 then begin
               changed := true;
               pe_flush pe;
               byte out 0x50 (* i64.eqz *);
               k := !k + 2
             end
             else if op = 0x42 && op2 = 0x52 && operand = 0 then begin
               changed := true;
               pe_flush pe;
               byte out 0x50 (* i64.eqz *);
               byte out 0x45 (* i32.eqz *);
               k := !k + 2
             end
             else if op = 0x42 && has_next
                     && ((operand = 0
                          && (op2 = 0x7c || op2 = 0x7d || op2 = 0x84
                              || op2 = 0x85 || op2 = 0x86 || op2 = 0x87
                              || op2 = 0x88 || op2 = 0x89 || op2 = 0x8a))
                         || (operand = 1 && op2 = 0x7e)
                         || (operand = -1 && op2 = 0x83)) then begin
               (* unit 31: x+0 x-0 x|0 x^0 x<<0 x>>0 x*1 x&-1 *)
               changed := true;
               k := !k + 2
             end
             else if op = 0x41 && has_next
                     && ((operand = 0
                          && (op2 = 0x6a || op2 = 0x6b || op2 = 0x72
                              || op2 = 0x73 || op2 = 0x74 || op2 = 0x75
                              || op2 = 0x76 || op2 = 0x77 || op2 = 0x78))
                         || (operand = 1 && op2 = 0x6c)
                         || (operand = -1 && op2 = 0x71)) then begin
               changed := true;
               k := !k + 2
             end
             else if op2 = 0x1a then begin
               (* unit 31: pure producer; drop deletes both *)
               changed := true;
               k := !k + 2
             end
             else begin
               pe_verbatim pe !k;
               incr k
             end)
      else if op = 0x21 && op2 = 0x20 && operand = operand2 then begin
        (* tee target is kept by classification (get+set) *)
        changed := true;
        pe_flush pe;
        byte out 0x22 (* local.tee *);
        uleb_int out remap.(operand);
        k := !k + 2
      end
      else if (op = 0xac || op = 0xad) && op2 = 0x50 then begin
        (* unit 31: extend_i32_{s,u}; i64.eqz -> i32.eqz *)
        changed := true;
        pe_flush pe;
        byte out 0x45 (* i32.eqz *);
        k := !k + 2
      end
      else if (op = 0x43 || op = 0x44 || op = 0x20 || op = 0x23)
              && op2 = 0x1a then begin
        (* unit 31: pure producer; drop deletes both *)
        changed := true;
        k := !k + 2
      end
      else if op = 0x45 && op2 = 0x45 then begin
        (* unit 33: i32.eqz; i32.eqz cancels *)
        changed := true;
        k := !k + 2
      end
      else if op = 0x20 || op = 0x21 || op = 0x22 then begin
        let idx = operand in
        if remap.(idx) = idx
           && stops.(!k) - starts.(!k) = 1 + pe_uleb_len idx 1 then
          pe_verbatim pe !k
        else begin
          changed := true;
          pe_emit_local pe op idx
        end;
        incr k
      end
      else begin
        pe_verbatim pe !k;
        incr k
      end
    done;
    pe_flush pe;
    profile_since 17 peep_t0;
    if !changed then Buffer.contents out else s
  with Exit | Invalid_argument _ -> s

(* unit 31: iterate to a fixpoint -- one rewrite can expose the
   next adjacency (identity deletion joining extend;eqz, a
   set-only local becoming drop after a pure get) *)
(* unit 188: peephole fixpoint recursion at top level (was go
   closure per body; fuel/profile counts verbatim) *)
let rec peep_fix n_params fuel s =
  profile_cnt.(3) <- profile_cnt.(3) + 1;
  let s' = peephole_once n_params s in
  if fuel <= 0 || s' == s then s' else peep_fix n_params (fuel - 1) s'

let peephole_body (n_params : int) (s : string) : string =
  profile_cnt.(1) <- profile_cnt.(1) + 1;
  profile_cnt.(2) <- profile_cnt.(2) + String.length s;
  peep_fix n_params 3 s

(* Unit 88d: expand direct calls to inline candidates.  Registers
   and labels are renamed with a per-site prefix; params bind by
   assign (args are side-effect-free values, fresh dsts cannot
   clobber caller regs); Return becomes assign-to-dst + jmp to a
   continuation label appended after the body (fall-off-end falls
   into it).  Float args are excluded at the call site as well as
   in candidate selection, so every renamed local is i64. *)
let inline_mem lay func =
  String.length func > 0
  && lay.inline_first.(Char.code func.[0])
  && Hashtbl.mem lay.inline_set func

(* unit 178: inline-site existence scan at top level (was
   List.exists closure per function; same first hit) *)
let rec ei_exists lay = function
  | [] -> false
  | inst :: rest ->
      (match inst.body with
       | Call { func; _ } -> inline_mem lay func || ei_exists lay rest
       | _ -> ei_exists lay rest)

(* unit 179: expand_inline_calls closures at top level (was
   expand closure + List.for_all/map2/concat_map closures +
   straight go recursion + counter/expanded_any refs per
   function).  Site order, counter numbering, binds/body
   order, straight shape and profile counts verbatim. *)
type ei_state = {
  ei_m : module_;
  ei_lay : layout;
  mutable ei_counter : int;
  mutable ei_any : bool;
}

let rec ei_no_float = function
  | [] -> true
  | a :: rest ->
      (match a.aval with Float_lit _ -> false | _ -> ei_no_float rest)

let rec ei_binds inst p params args =
  match params, args with
  | [], [] -> []
  | prm :: ps, arg :: ars ->
      { inst with
        body = Assign { dst = p ^ prm.pname; src = arg.aval } }
      :: ei_binds inst p ps ars
  | _ -> []

let rec ei_straight = function
  | [] -> true
  | [ { body = Return _; _ } ] -> true
  | { body = (Jmp _ | Br _ | Br_null _ | Return _); _ } :: _ -> false
  | _ :: rest -> ei_straight rest

let rec ei_body f cont straight dst acc = function
  | [] -> List.rev acc
  | ci :: rest ->
      let acc =
        match ci.body with
        | Return v ->
            let assign =
              match dst, v with
              | Some d, Some v ->
                  [ { ci with
                      body = Assign { dst = d;
                                      src = rename_value f v } } ]
              | Some d, None ->
                  [ { ci with
                      body = Assign { dst = d; src = Imm 0L } } ]
              | None, _ -> []
            in
            if straight then List.rev_append assign acc
            else List.rev_append
                   (assign @ [ { ci with body = Jmp cont } ]) acc
        | Label _ when straight -> acc
        | _ -> { ci with body = rename_body f f ci.body } :: acc
      in
      ei_body f cont straight dst acc rest

let ei_expand st inst =
  match inst.body with
  | Call { dst; func; args }
    when inline_mem st.ei_lay func ->
      (match Hashtbl.find_opt st.ei_lay.sig_of func with
       | Some cs
         when List.length args = List.length cs.params
              && ei_no_float args ->
           st.ei_counter <- st.ei_counter + 1;
           st.ei_any <- true;
           if profile_on then profile_cnt.(9) <- profile_cnt.(9) + 1;
           let p = Printf.sprintf "__inl%d_" st.ei_counter in
           let f r = p ^ r in
           let cont = p ^ "cont" in
           let binds = ei_binds inst p cs.params args in
           let (start, stop) = func_range st.ei_m cs in
           (* unit 185: slice via ro_insts_slice (was a
              List.init closure per inline site) *)
           let callee = ro_insts_slice st.ei_m.insts start stop [] in
           if profile_on then
             profile_cnt.(10) <- profile_cnt.(10) + (stop - start);
           (* straight-line shape (no internal branches, at most
              a trailing Return): no continuation label/jmp, the
              body merges into the caller's segment -- the cont
              segment otherwise costs more bytes than the call *)
           let straight = ei_straight callee in
           let body = ei_body f cont straight dst [] callee in
           if straight then binds @ body
           else binds @ body @ [ { inst with body = Label cont } ]
       | _ -> [ inst ])
  | _ -> [ inst ]

let rec ei_walk st acc = function
  | [] -> List.rev acc
  | inst :: rest ->
      ei_walk st (List.rev_append (ei_expand st inst) acc) rest

let expand_inline_calls m lay (insts : instruction list) =
  if profile_on then profile_cnt.(8) <- profile_cnt.(8) + 1;
  (* unit 119b: no inline-candidate call site -> identity,
     skip the concat_map rebuild (si/963 have zero sites;
     expand_inline was 1.5ms of pure list copying there) *)
  (* unit 156: report whether any site actually expanded;
     with none, every register name is already in the raw
     intern and rewrite_copies skips its intern_ensure
     re-walk (hash add per register occurrence) *)
  if ei_exists lay insts
  then begin
    let st = { ei_m = m; ei_lay = lay; ei_counter = 0;
               ei_any = false } in
    let expanded = ei_walk st [] insts in
    (expanded, st.ei_any)
  end
  else (insts, false)

let rec seg_split segment_of_label segments_rev current_rev seg_count =
  function
  | [] -> List.rev current_rev :: segments_rev
  | inst :: rest ->
      (match inst.body with
       | Label label ->
           let (segments_rev, current_rev, seg_count) =
             if current_rev <> [] || seg_count > 0 then
               (List.rev current_rev :: segments_rev, [], seg_count + 1)
             else
               (* first label opens segment 0 without an empty
                  pre-segment *)
               (segments_rev, current_rev, seg_count)
           in
           if not (Hashtbl.mem segment_of_label label) then
             Hashtbl.add segment_of_label label seg_count;
           seg_split segment_of_label segments_rev
             (inst :: current_rev) seg_count rest
       | _ ->
           seg_split segment_of_label segments_rev
             (inst :: current_rev) seg_count rest)

(* unit 162: locals/status/run-length in one walk over
   regs/reg_ids (was combine+filter+map for status pairs,
   filteri+map+append chains for local wtys, fold+rev for
   runs, and a prim_of_reg string-hash lookup per extra reg
   -- reg_ids already carry the intern id prim_of_reg would
   find, so reg_prim.(id) is the same value).  Status order,
   status_index, wty order and RLE runs identical. *)
let rle_push runs n w =
  if n <= 0 then runs
  else
    match runs with
    | (m, w') :: rest when w' = w -> (m + n, w) :: rest
    | _ -> (n, w) :: runs

let rec locals_walk reg_prim fallible_regs status_index status_base
    n_params i status_count runs regs reg_ids =
  match regs, reg_ids with
  | [], [] -> (status_count, runs)
  | _ :: rs, id :: ids ->
      let (status_count) =
        if id < Array.length fallible_regs && fallible_regs.(id)
        then begin
          status_index.(id) <- status_base + status_count;
          status_count + 1
        end
        else status_count
      in
      let runs =
        if i >= n_params then
          rle_push runs 1
            (if id < Array.length reg_prim then
               match reg_prim.(id) with
               | Some t -> wty_of_prim t
               | None -> WI64
             else WI64)
        else runs
      in
      locals_walk reg_prim fallible_regs status_index status_base
        n_params (i + 1) status_count runs rs ids
  | _ -> (status_count, runs)

(* unit 176: emit_function fallible-event surfaces at top
   level (was List.iter/rev_map/Array.iter closures + refs
   per function).  Event cons order, replay order, in-pass
   visibility, early exit and 4-pass cap identical. *)
let rec fb_event_walk lay has_seed events = function
  | [] -> (has_seed, events)
  | inst :: rest ->
      (match inst.body with
       | Call { dst = Some r; func; _ } ->
           (match Hashtbl.find_opt lay.sig_of func with
            | Some cs when cs.return_fallible ->
                fb_event_walk lay true ((r, None) :: events) rest
            | _ -> fb_event_walk lay has_seed events rest)
       | Call_indirect { dst = Some r; carried_sig = Some nm; _ } ->
           (match Hashtbl.find_opt lay.sig_of nm with
            | Some cs when cs.return_fallible ->
                fb_event_walk lay true ((r, None) :: events) rest
            | _ -> fb_event_walk lay has_seed events rest)
       | Assign { dst; src = Reg r } ->
           fb_event_walk lay has_seed ((dst, Some r) :: events) rest
       | Borrow { dst; src; _ } | Raw_cast { dst; src }
       | Assume_safe { dst; src } | Assume_borrow { dst; src; _ } ->
           fb_event_walk lay has_seed ((dst, Some src) :: events) rest
       | _ -> fb_event_walk lay has_seed events rest)

let rec fb_resolve it acc = function
  | [] -> acc
  | (dst, src) :: rest ->
      fb_resolve it
        ((id_of it dst,
          (match src with Some r -> id_of it r | None -> -1)) :: acc)
        rest

let rec fb_replay fallible_regs events k n =
  if k >= Array.length events then n
  else begin
    let (dst, src) = events.(k) in
    if (src < 0 || fallible_regs.(src)) && not fallible_regs.(dst)
    then begin
      fallible_regs.(dst) <- true;
      fb_replay fallible_regs events (k + 1) (n + 1)
    end
    else fb_replay fallible_regs events (k + 1) n
  end

let rec fb_rounds fallible_regs events pass n =
  if pass >= 4 then ()
  else begin
    let n' = fb_replay fallible_regs events 0 n in
    if n' <> n then fb_rounds fallible_regs events (pass + 1) n'
  end

let rec local_index_fill local_index i = function
  | [] -> ()
  | id :: rest ->
      local_index.(id) <- i;
      local_index_fill local_index (i + 1) rest

(* unit 177: emit_function residual closures at top level
   (devirt extra-reg walks, has_inline_release exists, locals
   runs pipeline/emit, segment targets fill; orders verbatim,
   devirt Hashtbl.iter order unchanged) *)
type dv_state = {
  dv_m : module_;
  dv_lay : layout;
  dv_regs : string list;
  mutable dv_extra : string list;
}

let rec dv_add_regs st = function
  | [] -> ()
  | r :: rest ->
      let rn = "__dvi_" ^ r in
      if not (List.mem rn st.dv_regs)
         && not (List.mem rn st.dv_extra)
      then st.dv_extra <- rn :: st.dv_extra;
      dv_add_regs st rest

let rec dv_cands st = function
  | [] -> ()
  | (fname, _idx) :: rest ->
      (match Hashtbl.find_opt st.dv_lay.sig_of fname with
       | Some cs when leaf_straightline_ok st.dv_m cs ->
           let (cs_start, cs_stop) = func_range st.dv_m cs in
           let callee =
             ro_insts_slice st.dv_m.insts cs_start cs_stop []
           in
           dv_add_regs st (collect_regs cs callee)
       | _ -> ());
      dv_cands st rest

let dv_entry st _key cands = dv_cands st cands

let rec id_map it = function
  | [] -> []
  | r :: rest -> id_of it r :: id_map it rest

let rec release_inline_any reg_prim owning_regs fresh_regs
    helper_none = function
  | [] -> false
  | i :: rest ->
      (not (is_float (match reg_prim.(i) with
                      | Some t -> t | None -> I64))
       && owning_regs.(i)
       (* unit 36: a fresh release emits its inline fast
          path (aux blk local) even when the validated
          fallback is the shared helper *)
       && (helper_none || fresh_regs.(i)))
      || release_inline_any reg_prim owning_regs fresh_regs
           helper_none rest

let rec runs_emit body = function
  | [] -> ()
  | (n, w) :: rest ->
      uleb_int body n; byte body (wty_byte w);
      runs_emit body rest

let rec targets_fill segment_of_label segments targets k =
  if k >= Array.length segments then ()
  else begin
    targets.(k) <- segment_targets segment_of_label segments.(k);
    targets_fill segment_of_label segments targets (k + 1)
  end

let rec unit_seg_fill a k lo hi =
  if lo >= hi then ()
  else begin
    a.(lo) <- k;
    unit_seg_fill a k (lo + 1) hi
  end

let rec unit_segs_fill a units k =
  if k >= Array.length units then ()
  else begin
    let (lo, hi, _) = units.(k) in
    unit_seg_fill a k lo hi;
    unit_segs_fill a units (k + 1)
  end

(* unit 184: unit formation / dispatch walks at top level
   (was form_units/emit_unit closures + acc/i refs and
   dispatch for loops per function needing units; trial
   order, ctx resets and byte order verbatim) *)
type ef_state = {
  ef_ctx : fctx;
  ef_body : Buffer.t;
  ef_uses : int array;
  ef_segments : instruction list array;
  ef_targets : int list array;
  ef_ti : target_info;
  ef_nseg : int;
}

let rec ef_units_walk st acc h =
  if h >= st.ef_nseg then Array.of_list (List.rev acc)
  else begin
    let back = st.ef_ti.ti_src_max.(h) in
    let accepted =
      if back >= h then begin
        if not (ti_single_entry st.ef_ti h back) then false
        else
          try
            st.ef_ctx.unit_lo := h;
            st.ef_ctx.unit_hi := back + 1;
            st.ef_ctx.structured := true;
            st.ef_ctx.nest := 0;
            st.ef_ctx.handlers := [];
            st.ef_ctx.cur_unit := 0;
            emit_range st.ef_ctx (Buffer.create 256) st.ef_uses
              st.ef_segments st.ef_targets st.ef_ti h (back + 1);
            true
          with Region_fail -> false
      end
      else false
    in
    if accepted then
      ef_units_walk st ((h, back + 1, true) :: acc) (back + 1)
    else ef_units_walk st ((h, h + 1, false) :: acc) (h + 1)
  end

let ef_form_units st =
  let prof_t0 = Sys.time () in
  let units = ef_units_walk st [] 0 in
  let n_units = Array.length units in
  st.ef_ctx.n_units := n_units;
  st.ef_ctx.unit_of_seg :=
    (* unit 158: units partition [0,n_segments) in order *)
    (let a = Array.make st.ef_nseg 0 in
     unit_segs_fill a units 0;
     a);
  profile_since 4 prof_t0;
  st.ef_ctx.nest := 0;
  st.ef_ctx.handlers := [];
  units

let ef_emit_unit st units u =
  let (lo, hi, is_structured) = units.(u) in
  st.ef_ctx.cur_unit := u;
  st.ef_ctx.unit_lo := lo;
  st.ef_ctx.unit_hi := hi;
  st.ef_ctx.structured := is_structured;
  st.ef_ctx.nest := 0;
  st.ef_ctx.handlers := [];
  if is_structured then
    emit_range st.ef_ctx st.ef_body st.ef_uses st.ef_segments
      st.ef_targets st.ef_ti lo hi
  else emit_segment st.ef_ctx st.ef_body lo st.ef_uses st.ef_segments.(lo)

let rec ef_blocks body k =
  if k >= 0 then begin
    byte body 0x02 (* block *);
    byte body 0x40;
    ef_blocks body (k - 1)
  end

let rec ef_br_table body i n =
  if i < n then begin uleb_int body i; ef_br_table body (i + 1) n end

let rec ef_units_emit st units u n =
  if u < n then begin
    byte st.ef_body 0x0b (* end block unit u *);
    ef_emit_unit st units u;
    ef_units_emit st units (u + 1) n
  end

(* dispatch loop over units; when the last unit is a region,
   wrap in a block so region exit fallthrough reaches the
   epilogue instead of redispatching on a stale pc *)
let ef_dispatch st units pc_local =
  let n_units = Array.length units in
  let (_, _, last_structured) = units.(n_units - 1) in
  if last_structured then begin
    byte st.ef_body 0x02 (* block done *);
    byte st.ef_body 0x40
  end;
  byte st.ef_body 0x03 (* loop *);
  byte st.ef_body 0x40;
  ef_blocks st.ef_body (n_units - 1);
  get_local st.ef_body pc_local;
  byte st.ef_body 0x0e (* br_table *);
  vec_len st.ef_body n_units;
  ef_br_table st.ef_body 0 n_units;
  uleb_int st.ef_body (n_units - 1);
  ef_units_emit st units 0 n_units;
  if last_structured then begin
    byte st.ef_body 0x0c (* br done *);
    uleb_int st.ef_body 1
  end;
  byte st.ef_body 0x0b (* end loop *);
  if last_structured then byte st.ef_body 0x0b (* end block done *)

let emit_function it m lay type_index_of returns_owning alloc_helper
    release_helper fresh_helper (sig_ : func_sig) : Buffer.t =
  let prof_t0 = Sys.time () in
  let (start, stop) = func_range m sig_ in
  let (expanded, did_expand) =
    expand_inline_calls m lay (ro_insts_slice m.insts start stop [])
  in
  profile_since 8 prof_t0;
  let prof_t0 = Sys.time () in
  let insts =
    rewrite_copies it lay returns_owning sig_ expanded did_expand in
  profile_since 9 prof_t0;
  profile_since 0 prof_t0;
  let prof_t0 = Sys.time () in
  (* fallible result registers: dst of fallible call, propagated
     through assign/borrow/raw_cast/assume (computed before the
     store-load rewrite, which must not forward fallible values;
     the rewrite only turns loads into assigns of non-fallible
     values, so the set stays valid for the rewritten form) *)
  let fallible_regs = Array.make (intern_size it) false in
  (* unit 151: record seed/edge events in inst order in one pass
     (was up to 4 full passes, each re-doing the sig_of lookup
     per call and id_of per assign/borrow).  With no fallible
     seed the set is empty and no id resolution happens at all;
     otherwise ids resolve once per event and the rounds replay
     the events in the original order, so the marking sequence
     (in-pass visibility, unit 93c early exit, 4-pass cap) is
     identical. *)
  (* unit 160: seed test fused into the event pass (was a full
     List.exists scan first, re-doing every sig_of lookup);
     events buffer unconditionally and are dropped when no
     seed turned up, so the replay below is unchanged *)
  let (fb_has_seed, fb_events) = fb_event_walk lay false [] insts in
  if fb_has_seed then begin
    let events = Array.of_list (fb_resolve it [] fb_events) in
    fb_rounds fallible_regs events 0 0
  end;
  let insts = rewrite_store_load it fallible_regs insts in
  profile_since 1 prof_t0;
  let prof_t0 = Sys.time () in
  (* split into label segments; unit 161: top-level walk
     (was segments/current/seg_count refs + flush and iter
     closures per function), flush order identical *)
  let segment_of_label = Hashtbl.create 16 in
  let segments =
    Array.of_list
      (List.rev (seg_split segment_of_label [] [] 0 insts))
  in
  let n_segments = Array.length segments in
  profile_since 10 prof_t0;
  let prof_t0 = Sys.time () in
  if Sys.getenv_opt "SA_WASM_AUDIT" <> None then
    audit_loops segment_of_label segments;
  let (regs, reg_ids, uses, defined_regs, has_alloc, has_cmpxchg_ok,
       has_indirect, has_branch, release_ids) =
    collect_uses_defined it sig_ insts in
  (* unit 91c: shared __dvi_ locals for guard-branch leaf inline
     bodies (only in functions that call_indirect) *)
  let (regs, reg_ids) =
    if not has_indirect
    then (regs, reg_ids)
    else begin
      let dv =
        { dv_m = m; dv_lay = lay; dv_regs = regs; dv_extra = [] }
      in
      Hashtbl.iter (dv_entry dv) lay.devirt;
      let extra = List.rev dv.dv_extra in
      intern_add_regs it extra;
      (regs @ extra, reg_ids @ id_map it extra)
    end
  in
  let local_index = Array.make (intern_size it) (-1) in
  local_index_fill local_index 0 reg_ids;
  profile_since 12 prof_t0;
  let prof_t0 = Sys.time () in
  let reg_prim = infer_reg_prims it lay sig_ insts in
  profile_since 11 prof_t0;
  let prof_t0 = Sys.time () in
  let (owning_regs, fresh_regs) =
    owning_fresh_of it lay returns_owning sig_ segments insts in
  profile_since 13 prof_t0;
  let prof_t0 = Sys.time () in
  (* unit 118: defined_regs + has_* came from the fused
     collect_uses_defined scan; only has_inline_release (needs
     owning/fresh/reg_prim) is judged here, over release ids *)
  let has_inline_release =
    release_inline_any reg_prim owning_regs fresh_regs
      (release_helper = None) release_ids
  in
  let n_params = List.length sig_.params in
  let status_base = List.length regs in
  let status_index = Array.make (intern_size it) (-1) in
  (* unit 162: one walk fills status_index and the extra-reg
     wty runs (reversed) *)
  let (status_count, extra_runs_rev) =
    locals_walk reg_prim fallible_regs status_index status_base
      n_params 0 0 [] regs reg_ids
  in
  (* scratch locals only when this function emits the inline bodies
     that use them (unit 20: helper call sites need none) *)
  let need_aux = has_alloc || has_inline_release in
  (* unit 91b: consumer-path guard spill uses tmp_local *)
  let need_tmp =
    (alloc_helper = None && has_alloc) || has_cmpxchg_ok || has_indirect
  in
  let need_tmp32 = has_cmpxchg_ok in
  let pc_local = status_base + status_count in
  let tmp_local = pc_local + 1 in
  let tmp32_local = tmp_local + (if need_tmp then 1 else 0) in
  let aux_local = tmp32_local + (if need_tmp32 then 1 else 0) in
  let ctx =
    { m; lay; sig_; intern = it; local_index; reg_prim; pc_local; tmp_local; tmp32_local;
      aux_local; status_index; fallible_regs; owning_regs; fresh_regs;
      defined_regs;
      n_segments;
      segment_of_label; type_index_of; alloc_helper; release_helper;
      fresh_helper;
      n_units = ref n_segments;
      unit_of_seg = ref (Array.init n_segments (fun i -> i));
      cur_unit = ref 0; unit_lo = ref 0; unit_hi = ref 1;
      structured = ref false; nest = ref 0; handlers = ref [];
      no_dispatch = ref false }
  in
  let body = Buffer.create 1024 in
  (* locals: regs beyond params, status, pc (i32), scratch as needed;
     unit 20: adjacent same-type locals share one run entry;
     unit 162: extra runs from locals_walk, tail runs pushed
     onto the reversed accumulator in wty order *)
  let runs = rle_push extra_runs_rev status_count WI64 in
  let runs = rle_push runs 1 WI32 (* pc *) in
  let runs = if need_tmp then rle_push runs 1 WI64 else runs in
  let runs = if need_tmp32 then rle_push runs 1 WI32 else runs in
  let runs = if need_aux then rle_push runs 8 WI64 else runs in
  let runs = List.rev runs in
  vec_len body (List.length runs);
  runs_emit body runs;
  (* unit 21: a single segment with no branches needs no dispatch
     loop at all; straight-line code, return exits, fallthrough
     reaches the epilogue *)
  profile_since 14 prof_t0;
  profile_since 2 prof_t0;
  let prof_t0 = Sys.time () in
  (* unit 118: uses came from the fused collect_uses_defined scan *)
  if Sys.getenv_opt "SA_WASM_AUDIT" <> None then begin
    audit_copies it segments uses reg_prim fallible_regs defined_regs insts;
    audit_perf it m lay segment_of_label segments uses owning_regs
  end;
  (* unit 22: partition segments into dispatch units; a loop
     header whose single-entry extent structures cleanly (dry-run
     emission into scratch) becomes one structured region unit,
     everything else stays a single-segment dispatch unit *)
  let targets = Array.make n_segments [] in
  targets_fill segment_of_label segments targets 0;
  (* unit 158: branch-target index shared by unit formation,
     the whole-function trial and unit emission *)
  let ti = target_info_of targets in
  profile_since 3 prof_t0;
  (* unit 159: whole-function trial first -- on success the
     units formation (a dry-run emit_range per loop region
     plus the unit_of_seg fill) is pure waste, since the
     scratch body is used as-is.  The trial never reads
     unit_of_seg/n_units: under no_dispatch every dispatch
     transfer raises Region_fail before consulting them
     (emit_jump / conditional None,None), so running it
     before units exist emits identical bytes, and the
     failure path forms units exactly as before. *)
  (* whole-function structured trial: loops, forward joins and
     fallthrough only, no dispatch skeleton at all *)
  let prof_t0 = Sys.time () in
  let whole =
    try
      ctx.unit_lo := 0;
      ctx.unit_hi := n_segments;
      ctx.structured := true;
      ctx.no_dispatch := true;
      ctx.nest := 0;
      ctx.handlers := [];
      ctx.cur_unit := 0;
      let scratch = Buffer.create 1024 in
      emit_range ctx scratch uses segments targets ti 0 n_segments;
      Some scratch
    with Region_fail ->
      if profile_on then profile_cnt.(5) <- profile_cnt.(5) + 1;
      None
  in
  profile_since 5 prof_t0;
  let prof_t0 = Sys.time () in
  ctx.no_dispatch := false;
  ctx.nest := 0;
  ctx.handlers := [];
  (match whole with
   | Some scratch -> Buffer.add_buffer body scratch
   | None ->
       if n_segments = 1 && not has_branch then
         emit_segment ctx body 0 uses segments.(0)
       else begin
         let st =
           { ef_ctx = ctx; ef_body = body; ef_uses = uses;
             ef_segments = segments; ef_targets = targets;
             ef_ti = ti; ef_nseg = n_segments }
         in
         let units = ef_form_units st in
         if Array.length units = 1 then
           (* one structured region covers the function *)
           ef_emit_unit st units 0
         else ef_dispatch st units pc_local
       end);
  (* fallthrough epilogue: default result *)
  if sig_.return_fallible then i64_const body 0L;
  (match result_wtys sig_.return_ty with
   | [] when sig_.return_fallible -> i64_const body 0L
   | [] -> ()
   | [ WF64 ] ->
       byte body 0x44;
       for _ = 1 to 8 do byte body 0 done
   | [ WF32 ] ->
       byte body 0x43;
       for _ = 1 to 4 do byte body 0 done
   | _ -> i64_const body 0L);
  byte body 0x0b (* end function *);
  profile_since 6 prof_t0;
  let prof_t0 = Sys.time () in
  let body = peephole_body n_params (Buffer.contents body) in
  profile_since 7 prof_t0;
  let sized = Buffer.create (String.length body + 8) in
  uleb_int sized (String.length body);
  Buffer.add_string sized body;
  sized

(* shared $alloc/$release helpers (unit 20): the inline bodies
   emitted once with a synthetic ctx (param + scratch locals),
   appended after the defined functions; not exported, table
   slots stay null (only direct calls reach them) *)
(* unit 184: helper locals walks at top level (was List.map
   fst + List.iter closure per helper ctx; intern order and
   local_index fill order verbatim) *)
let rec hc_intern intern = function
  | [] -> ()
  | (r, _) :: rest -> ignore (intern_id intern r); hc_intern intern rest

let rec hc_fill intern local_index = function
  | [] -> ()
  | (r, i) :: rest ->
      local_index.(id_of intern r) <- i;
      hc_fill intern local_index rest

let helper_ctx m lay type_index_of sig_ locals tmp_local tmp32_local
    aux_local =
  let intern = intern_create 4 in
  hc_intern intern locals;
  let n = intern_size intern in
  let local_index = Array.make n (-1) in
  hc_fill intern local_index locals;
  { m; lay; sig_; intern; local_index; reg_prim = Array.make n None;
    pc_local = 0; tmp_local; tmp32_local; aux_local;
    status_index = Array.make n (-1); fallible_regs = Array.make n false;
    owning_regs = Array.make n false; fresh_regs = Array.make n false;
    defined_regs = Array.make n false;
    n_segments = 1; segment_of_label = Hashtbl.create 4;
    type_index_of; alloc_helper = None; release_helper = None;
    fresh_helper = None;
    n_units = ref 1; unit_of_seg = ref [| 0 |]; cur_unit = ref 0;
    unit_lo = ref 0; unit_hi = ref 1; structured = ref false;
    nest = ref 0; handlers = ref []; no_dispatch = ref false }

let sized_body body =
  (* both helpers take one i64 param *)
  let body = peephole_body 1 (Buffer.contents body) in
  let sized = Buffer.create (String.length body + 8) in
  uleb_int sized (String.length body);
  Buffer.add_string sized body;
  sized

let emit_alloc_helper m lay type_index_of sig_ : Buffer.t =
  (* locals 1..11: dst, tmp, tmp32, aux x8, all i64 one run *)
  let ctx =
    helper_ctx m lay type_index_of sig_ [ ("__size", 0); ("__dst", 1) ]
      2 3 4 in
  let body = Buffer.create 512 in
  vec_len body 1;
  uleb_int body 11;
  byte body (wty_byte WI64);
  emit_alloc_gen ctx body "__dst" (Reg "__size") None true;
  get_local body 1;
  byte body 0x0b (* end function *);
  sized_body body

let emit_release_helper m lay type_index_of sig_ : Buffer.t =
  (* locals 1..8: aux x8, all i64 one run; tmp/tmp32 unused *)
  let ctx =
    helper_ctx m lay type_index_of sig_ [ ("__ptr", 0) ] 0 0 1 in
  let body = Buffer.create 512 in
  vec_len body 1;
  uleb_int body 8;
  byte body (wty_byte WI64);
  emit_release ctx body "__ptr";
  byte body 0x0b (* end function *);
  sized_body body

(* unit 38 $release_fresh: head-link a fresh block (see
   emit_release_fresh); outlined so the inline empty-list fast
   path keeps the old code shape *)
let emit_fresh_helper m lay type_index_of sig_ : Buffer.t =
  let ctx =
    helper_ctx m lay type_index_of sig_ [ ("__ptr", 0) ] 0 0 1 in
  let body = Buffer.create 64 in
  vec_len body 1;
  uleb_int body 1;
  byte body (wty_byte WI64);
  (* blk = ptr - 16 (aux local 1); link = old head; head = blk *)
  get_local body 0; i64_const body 16L; byte body 0x7d;
  byte body 0x22 (* local.tee *); uleb_int body 1;
  byte body 0xa7 (* i32.wrap_i64 *);
  global_get body 1;
  byte body 0x37; uleb_int body 3; uleb_int body 8;
  get_local body 1; global_set body 1;
  byte body 0x0b (* end function *);
  ignore ctx;
  sized_body body


(* unit 98e: hand-emitted bodies for pure extern intrinsics.
   Semantics mirror the JS host implementations exactly,
   including suI63 length truncation (asIntN(63) = (x<<1)>>1),
   null/OOB span handling (false / raw-length returns), and
   fmt_into tail order (full length stored first, copy
   min(cap, len), OOB out traps before any partial write;
   the host throws RangeError there instead). *)
(* unit 190: esc_html SWAR special-byte step at top level (was
   a List.iter closure per special_mask call; emitted bytes
   verbatim) *)
let ei_esc_special_one b c =
  get_local b 10;
  i64_const b (Int64.mul (Int64.of_int c) 0x0101010101010101L);
  byte b 0x85 (* xor *); set_local b 14;
  get_local b 14; i64_const b 0x0101010101010101L; byte b 0x7d;
  get_local b 14; i64_const b (-1L); byte b 0x85; byte b 0x83;
  i64_const b 0x8080808080808080L; byte b 0x83;
  get_local b 15; byte b 0x84; set_local b 15

let emit_intrinsic_body (func_index : (string, int) Hashtbl.t)
    (s : func_sig) : Buffer.t =
  let b = Buffer.create 256 in
  let op n = byte b n in
  let get i = get_local b i in
  let set i = set_local b i in
  let tee i = op 0x22; uleb_int b i in
  let k n = i64_const b (Int64.of_int n) in
  let ret_const n = k n; op 0x0f (* return *) in
  let ret_local i = get i; op 0x0f in
  let if_ () = op 0x04; op 0x40 in
  let else_ () = op 0x05 in
  let end_ () = op 0x0b in
  let block_ () = op 0x02; op 0x40 in
  let loop_ () = op 0x03; op 0x40 in
  let br n = op 0x0c; uleb_int b n in
  let br_if n = op 0x0d; uleb_int b n in
  (* dst = asIntN(63, src) *)
  let as_i63 dst src =
    get src; k 1; op 0x86 (* shl *); k 1; op 0x87 (* shr_s *);
    set dst
  in
  let set_mem dst =
    op 0x3f; op 0x00 (* memory.size *); op 0xad (* extend_i32_u *);
    k 16; op 0x86; set dst
  in
  (* if n > 0 and (p = 0 or n > mem or p >u mem - n) then fail *)
  let check_span p n mem fail =
    get n; k 0; op 0x55 (* gt_s *); if_ ();
    get p; op 0x50 (* eqz *); if_ (); fail (); end_ ();
    get n; get mem; op 0x55; if_ (); fail (); end_ ();
    get p; get mem; get n; op 0x7d (* sub *); op 0x56 (* gt_u *);
    if_ (); fail (); end_ ();
    end_ ()
  in
  (* n = max(n, 0): host span length of a negative len is 0 *)
  let clamp0 n =
    get n; k 0; op 0x53 (* lt_s *); if_ (); k 0; set n; end_ ()
  in
  (* byte at local base + local idx, as i64 *)
  let load_byte base idx =
    get base; get idx; op 0x7c (* add *); op 0xa7 (* wrap *);
    op 0x2d (* load8_u *); uleb_int b 0; uleb_int b 0;
    op 0xad (* extend_i32_u *)
  in
  (* unit 104d: word at local base + local idx (caller
     guarantees 8 bytes inside the validated span) *)
  let load_word base idx =
    get base; get idx; op 0x7c; op 0xa7 (* wrap *);
    op 0x29 (* i64.load *); uleb_int b 0; uleb_int b 0
  in
  let k64 v = i64_const b v in
  (* SWAR ASCII fold in place: A-Z -> a-z per byte, other
     bytes (incl. >= 0x80) unchanged.  Masked adds avoid
     cross-byte carry; ~x clears high-bit bytes. *)
  let fold_word loc =
    get loc; k64 0x7f7f7f7f7f7f7f7fL; op 0x83;
    k64 0x3f3f3f3f3f3f3f3fL; op 0x7c;
    get loc; k64 0x7f7f7f7f7f7f7f7fL; op 0x83;
    k64 0x2525252525252525L; op 0x7c; k (-1); op 0x85 (* xor *);
    op 0x83;
    get loc; k (-1); op 0x85; op 0x83;
    k64 0x8080808080808080L; op 0x83;
    k 2; op 0x88 (* shr_u *);
    get loc; op 0x7c; set loc
  in
  (* unit 104e: SWAR memchr mask: found = haszero(w ^ bc)
     with 0x80 in each matching byte; bc is the broadcast
     byte (b * 0x0101..).  First match byte index is
     ctz(found) >> 3, last is 7 - (clz(found) >> 3). *)
  let memchr_mask w bc x found =
    get w; get bc; op 0x85 (* xor *); set x;
    get x; k64 0x0101010101010101L; op 0x7d (* sub *);
    get x; k (-1); op 0x85; op 0x83;
    k64 0x8080808080808080L; op 0x83; set found
  in
  let locals n =
    if n = 0 then vec_len b 0
    else begin
      vec_len b 1; uleb_int b n; byte b (wty_byte WI64)
    end
  in
  (* unit 104c: strict UTF-8 scalar decode mirroring host
     suScalar.  Caller guarantees 0 <= i < n and span valid.
     Sets ok (1/0), cp, w; b0..b3 scratch (b0 always set). *)
  let decode_utf8 p n i ok cp w b0 b1 b2 b3 =
    let range loc lo hi =
      get loc; k lo; op 0x59 (* ge_s *);
      get loc; k hi; op 0x57 (* le_s *);
      op 0x71 (* i32.and *)
    in
    let cont_bad loc =
      get loc; k 0x80; op 0x53 (* lt_s *);
      get loc; k 0xbf; op 0x55 (* gt_s *);
      op 0x72 (* i32.or *)
    in
    let byte_at off dst =
      get i; k off; op 0x7c; set dst (* idx scratch *);
      load_byte p dst; set dst
    in
    k 1; set ok;
    load_byte p i; set b0;
    block_ ();
    get b0; k 0x80; op 0x53 (* lt_s *); if_ ();
    get b0; set cp; k 1; set w; br 1; end_ ();
    k 0; set w;
    range b0 0xc2 0xdf; if_ (); k 2; set w; end_ ();
    range b0 0xe0 0xef; if_ (); k 3; set w; end_ ();
    range b0 0xf0 0xf4; if_ (); k 4; set w; end_ ();
    get w; op 0x50 (* eqz *); if_ ();
    k 0; set ok; br 1; end_ ();
    get i; get w; op 0x7c; get n; op 0x55 (* gt_s *); if_ ();
    k 0; set ok; br 1; end_ ();
    byte_at 1 b1;
    cont_bad b1; if_ (); k 0; set ok; br 1; end_ ();
    get w; k 2; op 0x51 (* eq *); if_ ();
    get b0; k 0x1f; op 0x83; k 6; op 0x86 (* shl *);
    get b1; k 0x3f; op 0x83; op 0x84 (* i64.or *); set cp;
    br 1; end_ ();
    byte_at 2 b2;
    cont_bad b2; if_ (); k 0; set ok; br 1; end_ ();
    get w; k 3; op 0x51 (* eq *); if_ ();
    get b0; k 0xe0; op 0x51; get b1; k 0xa0; op 0x53;
    op 0x71;
    get b0; k 0xed; op 0x51; get b1; k 0xa0; op 0x59;
    op 0x71; op 0x72 (* i32.or *); if_ ();
    k 0; set ok;
    else_ ();
    get b0; k 0x0f; op 0x83; k 12; op 0x86;
    get b1; k 0x3f; op 0x83; k 6; op 0x86; op 0x84;
    get b2; k 0x3f; op 0x83; op 0x84; set cp;
    end_ ();
    br 1; end_ ();
    byte_at 3 b3;
    cont_bad b3; if_ (); k 0; set ok; br 1; end_ ();
    get b0; k 0xf0; op 0x51; get b1; k 0x90; op 0x53;
    op 0x71;
    get b0; k 0xf4; op 0x51; get b1; k 0x90; op 0x59;
    op 0x71; op 0x72; if_ ();
    k 0; set ok;
    else_ ();
    get b0; k 0x07; op 0x83; k 18; op 0x86;
    get b1; k 0x3f; op 0x83; k 12; op 0x86; op 0x84;
    get b2; k 0x3f; op 0x83; k 6; op 0x86; op 0x84;
    get b3; k 0x3f; op 0x83; op 0x84; set cp;
    end_ ();
    end_ ()
  in
  let store_i64 ptr_loc val_loc =
    get ptr_loc; op 0xa7 (* wrap *);
    get val_loc;
    op 0x37 (* i64.store *); uleb_int b 3; uleb_int b 0
  in
  let store_zero ptr_loc =
    get ptr_loc; op 0xa7; k 0;
    op 0x37; uleb_int b 3; uleb_int b 0
  in
  (* unit 105c helpers *)
  let store_byte base idx val_loc =
    get base; get idx; op 0x7c; op 0xa7 (* wrap *);
    get val_loc; op 0xa7;
    op 0x3a (* store8 *); uleb_int b 0; uleb_int b 0
  in
  let range_if c lo hi body =
    get c; k lo; op 0x59 (* ge_s *);
    get c; k hi; op 0x57 (* le_s *);
    op 0x71 (* i32.and *); if_ (); body (); end_ ()
  in
  (* dst = base64 value of byte c, or -1; url selects the
     -_ alphabet instead of +/ *)
  let b64_val c dst url =
    k (-1); set dst;
    range_if c 65 90 (fun () -> get c; k 65; op 0x7d; set dst);
    range_if c 97 122 (fun () -> get c; k 71; op 0x7d; set dst);
    range_if c 48 57 (fun () -> get c; k 4; op 0x7c; set dst);
    if url then begin
      get c; k 45; op 0x51; if_ (); k 62; set dst; end_ ();
      get c; k 95; op 0x51; if_ (); k 63; set dst; end_ ()
    end else begin
      get c; k 43; op 0x51; if_ (); k 62; set dst; end_ ();
      get c; k 47; op 0x51; if_ (); k 63; set dst; end_ ()
    end
  in
  (* dst = base64url table char for value v in 0..63 *)
  let b64url_char v dst =
    k 95; set dst;
    get v; k 62; op 0x51; if_ (); k 45; set dst; end_ ();
    get v; k 62; op 0x53 (* lt_s *); if_ ();
    get v; k 4; op 0x7d; set dst; end_ ();
    get v; k 52; op 0x53; if_ ();
    get v; k 71; op 0x7c; set dst; end_ ();
    get v; k 26; op 0x53; if_ ();
    get v; k 65; op 0x7c; set dst; end_ ()
  in

  (* unit 110b: SWAR base64 word decode (8 chars -> 6 bytes),
     design verified exhaustively (256 byte values x 8
     positions + random words) against the scalar alphabet.
     range_mask_w: 0x80 in bytes of src inside [lo,hi]
     (masked adds, no cross-byte carry; high-bit bytes
     cleared by ~src).  eq_mask_w: exact zero-byte mask of
     src ^ broadcast c (the (x-ONES)&~x form false-positives
     on 0x01 after 0x00, so use ~((x&L7)+L7|x)). *)
  let range_mask_w src lo hi dst tmp =
    get src; k64 0x7f7f7f7f7f7f7f7fL; op 0x83; set tmp;
    get tmp;
    k64 (Int64.mul (Int64.of_int (0x80 - lo)) 0x0101010101010101L);
    op 0x7c; k64 0x8080808080808080L; op 0x83;
    get tmp;
    k64 (Int64.mul (Int64.of_int (0x7f - hi)) 0x0101010101010101L);
    op 0x7c; k64 0x8080808080808080L; op 0x83;
    k (-1); op 0x85; op 0x83;
    get src; k (-1); op 0x85; op 0x83;
    k64 0x8080808080808080L; op 0x83; set dst
  in
  let eq_mask_w src c dst tmp =
    get src;
    k64 (Int64.mul (Int64.of_int c) 0x0101010101010101L);
    op 0x85; set tmp;
    get tmp; k64 0x7f7f7f7f7f7f7f7fL; op 0x83;
    k64 0x7f7f7f7f7f7f7f7fL; op 0x7c;
    get tmp; op 0x84; k (-1); op 0x85;
    k64 0x8080808080808080L; op 0x83; set dst
  in
  (* sel = mask - ((mask >> 7) & ONES): 0x7f per set byte *)
  let sel_w mask sel =
    get mask; k 7; op 0x88 (* shr_u *);
    k64 0x0101010101010101L; op 0x83; set sel;
    get mask; get sel; op 0x7d; set sel
  in
  (* decode word wl: ok=1 iff all 8 chars in alphabet;
     dst = 6 packed bytes in low 48 bits (garbage above
     only from masked terms: zero).  Caller stores 6 bytes
     only when ok. *)
  let b64_swar_decode url wl mU mL mD mA mB vword tmp ok dst sel =
    range_mask_w wl 65 90 mU tmp;
    range_mask_w wl 97 122 mL tmp;
    range_mask_w wl 48 57 mD tmp;
    eq_mask_w wl (if url then 45 else 43) mA tmp;
    eq_mask_w wl (if url then 95 else 47) mB tmp;
    get mU; get mL; op 0x84; get mD; op 0x84;
    get mA; op 0x84; get mB; op 0x84;
    k64 0x8080808080808080L; op 0x51 (* eq *);
    op 0xad (* extend_i32_u *); set ok;
    (* letters: ((w|0x20..) + 57*ONES) & 0x3f.. = fold-71
       mod 64; upper subtract 26 *)
    get wl; k64 0x2020202020202020L; op 0x84;
    k64 0x3939393939393939L; op 0x7c;
    k64 0x3f3f3f3f3f3f3f3fL; op 0x83; set vword;
    get mU; get mL; op 0x84; set tmp;
    sel_w tmp sel;
    get vword; get sel; op 0x83; set vword;
    get mU; k 7; op 0x88;
    k64 0x0101010101010101L; op 0x83;
    k 26; op 0x7e (* mul *); set tmp;
    get vword; get tmp; op 0x7d; set vword;
    (* digits: (c + 4) & 63 *)
    get wl; k64 0x7f7f7f7f7f7f7f7fL; op 0x83;
    k64 0x0404040404040404L; op 0x7c;
    k64 0x3f3f3f3f3f3f3f3fL; op 0x83; set tmp;
    sel_w mD sel;
    get tmp; get sel; op 0x83;
    get vword; op 0x84; set vword;
    sel_w mA sel;
    k64 0x3e3e3e3e3e3e3e3eL; get sel; op 0x83;
    get vword; op 0x84; set vword;
    sel_w mB sel;
    k64 0x3f3f3f3f3f3f3f3fL; get sel; op 0x83;
    get vword; op 0x84; set vword;
    (* pack 8x6bit values (byte i = v_i) into 6 bytes *)
    k 0; set dst;
    let term dir amt mask =
      get vword; k amt; op dir;
      k64 mask; op 0x83;
      get dst; op 0x84; set dst
    in
    term 0x86 2 0x00000000000000fcL;
    term 0x88 12 0x0000000000000003L;
    term 0x86 4 0x000000000000f000L;
    term 0x88 10 0x0000000000000f00L;
    term 0x86 6 0x0000000000c00000L;
    term 0x88 8 0x00000000003f0000L;
    term 0x88 6 0x00000000fc000000L;
    term 0x88 20 0x0000000003000000L;
    term 0x88 4 0x000000f000000000L;
    term 0x88 18 0x0000000f00000000L;
    term 0x88 2 0x0000c00000000000L;
    term 0x88 16 0x00003f0000000000L
  in
  (* store low 6 bytes of dst at out+w (exact, no spill) *)
  let store6 out w dst =
    get out; get w; op 0x7c; op 0xa7 (* wrap *);
    get dst; op 0xa7;
    op 0x36 (* i32.store *); uleb_int b 2; uleb_int b 0;
    get out; get w; op 0x7c; k 4; op 0x7c; op 0xa7;
    get dst; k 32; op 0x88; op 0xa7;
    op 0x3b (* i32.store16 *); uleb_int b 1; uleb_int b 0
  in

  (* unit 110c: SWAR base64url encode word: 6 input bytes
     in low 48 bits of wl -> 8 alphabet chars in dst.
     Value pack + branchless char map (base v+65, +6 past
     'Z', -75 past 'z', -13 at 62, +36 at 63); verified
     exhaustively per value/position + random words. *)
  let b64url_swar_encode wl vword m1 m2 m62 m63 tmp sel dst =
    k 0; set vword;
    let term dir amt mask =
      get wl; k amt; op dir;
      k64 mask; op 0x83;
      get vword; op 0x84; set vword
    in
    term 0x88 2 0x000000000000003fL;
    term 0x86 12 0x0000000000003000L;
    term 0x88 4 0x0000000000000f00L;
    term 0x86 10 0x00000000003c0000L;
    term 0x88 6 0x0000000000030000L;
    term 0x86 8 0x000000003f000000L;
    term 0x86 6 0x0000003f00000000L;
    term 0x86 20 0x0000300000000000L;
    term 0x86 4 0x00000f0000000000L;
    term 0x86 18 0x003c000000000000L;
    term 0x86 2 0x0003000000000000L;
    term 0x86 16 0x3f00000000000000L;
    range_mask_w vword 26 63 m1 tmp;
    range_mask_w vword 52 63 m2 tmp;
    range_mask_w vword 62 63 m62 tmp;
    eq_mask_w vword 63 m63 tmp;
    get m62; get m63; k (-1); op 0x85; op 0x83; set m62;
    get vword; k64 0x4141414141414141L; op 0x7c; set dst;
    let adj mask c add =
      get mask; k 7; op 0x88 (* shr_u *);
      k64 0x0101010101010101L; op 0x83; set sel;
      get sel; k c; op 0x7e (* mul *); set tmp;
      get dst; get tmp; op (if add then 0x7c else 0x7d);
      set dst
    in
    adj m1 6 true;
    adj m2 75 false;
    adj m62 13 false;
    adj m63 36 true
  in
  (* if len > 0 and out span exceeds memory then fail *)
  let check_out out len mem fail =
    get len; k 0; op 0x55 (* gt_s *); if_ ();
    get out; get mem; get len; op 0x7d; op 0x56 (* gt_u *);
    if_ (); fail (); end_ ();
    end_ ()
  in
  (match s.fname with
   | "sa_host_is_bun" -> locals 0; k 0
   | "sa_io_stdin" -> locals 0; k 1
   | "sa_io_stdout" -> locals 0; k 2
   | "sa_io_stderr" -> locals 0; k 3
   | "sa_str_is_ascii" ->
       (* params p=0 len=1; locals n=2 i=3 mem=4 w=5 *)
       locals 4;
       as_i63 2 1; set_mem 4;
       get 2; k 0; op 0x57 (* le_s *); if_ (); ret_const 1; end_ ();
       check_span 0 2 4 (fun () -> ret_const 0);
       k 0; set 3;
       block_ (); loop_ ();
       get 3; k 8; op 0x7c; get 2; op 0x55 (* gt_s *); br_if 1;
       load_word 0 3; set 5;
       get 5; k64 0x8080808080808080L; op 0x83;
       op 0x50 (* eqz *); op 0x45 (* i32.eqz *); if_ ();
       ret_const 0; end_ ();
       get 3; k 8; op 0x7c; set 3;
       br 0; end_ (); end_ ();
       block_ (); loop_ ();
       get 3; get 2; op 0x59 (* ge_s *); br_if 1;
       load_byte 0 3; k 127; op 0x56 (* gt_u *);
       if_ (); ret_const 0; end_ ();
       get 3; k 1; op 0x7c; set 3;
       br 0; end_ (); end_ ();
       k 1
   | "sa_string_starts_with" | "sa_string_ends_with"
   | "sa_str_eq_ignore_ascii_case" ->
       (* params hp=0 hl=1 np=2 nl=3;
          locals hn=4 nn=5 i=6 mem=7 base=8 a=9 c=10 wa=11 wb=12 *)
       locals 9;
       as_i63 4 1; as_i63 5 3; set_mem 7;
       check_span 0 4 7 (fun () -> ret_const 0);
       check_span 2 5 7 (fun () -> ret_const 0);
       clamp0 4; clamp0 5;
       if s.fname = "sa_str_eq_ignore_ascii_case" then begin
         get 4; get 5; op 0x52 (* ne *); if_ (); ret_const 0; end_ ();
         get 0; set 8
       end else begin
         get 5; get 4; op 0x55 (* gt_s *);
         if_ (); ret_const 0; end_ ();
         if s.fname = "sa_string_ends_with" then begin
           get 0; get 4; op 0x7c; get 5; op 0x7d; set 8
         end else begin get 0; set 8 end
       end;
       k 0; set 6;
       (* unit 104d word loop *)
       block_ (); loop_ ();
       get 6; k 8; op 0x7c; get 5; op 0x55 (* gt_s *); br_if 1;
       load_word 8 6; set 11;
       load_word 2 6; set 12;
       if s.fname = "sa_str_eq_ignore_ascii_case" then begin
         fold_word 11; fold_word 12
       end;
       get 11; get 12; op 0x52 (* ne *);
       if_ (); ret_const 0; end_ ();
       get 6; k 8; op 0x7c; set 6;
       br 0; end_ (); end_ ();
       block_ (); loop_ ();
       get 6; get 5; op 0x59 (* ge_s *); br_if 1;
       load_byte 8 6; set 9;
       load_byte 2 6; set 10;
       if s.fname = "sa_str_eq_ignore_ascii_case" then begin
         let fold loc =
           get loc; k 65; op 0x59 (* ge_s *);
           get loc; k 90; op 0x57 (* le_s *);
           op 0x71 (* i32.and *); if_ ();
           get loc; k 32; op 0x7c; set loc; end_ ()
         in
         fold 9; fold 10
       end;
       get 9; get 10; op 0x52 (* ne *);
       if_ (); ret_const 0; end_ ();
       get 6; k 1; op 0x7c; set 6;
       br 0; end_ (); end_ ();
       k 1
   | "sa_mfind_u8" ->
       (* params hp=0 hl=1 np=2 nl=3;
          locals hn=4 nn=5 i=6 j=7 mem=8 first=9 limit=10
                 w=11 bc=12 x=13 mask=14 cand=15 tmp=16 *)
       locals 13;
       as_i63 4 1; set_mem 8;
       check_span 0 4 8 (fun () -> ret_local 1);
       clamp0 4;
       as_i63 5 3;
       get 5; k 0; op 0x57 (* le_s *); if_ (); ret_const 0; end_ ();
       get 5; get 4; op 0x55 (* gt_s *);
       if_ (); ret_local 4; end_ ();
       get 2; op 0x50 (* eqz *); if_ (); ret_local 4; end_ ();
       check_span 2 5 8 (fun () -> ret_local 1);
       k 0; set 7; load_byte 2 7; set 9;
       get 9; k64 0x0101010101010101L; op 0x7e; set 12;
       get 4; get 5; op 0x7d; set 10;
       k 0; set 6;
       (* unit 104e: SWAR memchr candidate skip *)
       block_ (); loop_ ();
       k (-1); set 15;
       block_ (); loop_ ();
       get 6; k 7; op 0x7c; get 10; op 0x55 (* gt_s *); br_if 1;
       load_word 0 6; set 11;
       memchr_mask 11 12 13 14;
       get 14; op 0x50 (* eqz *); op 0x45; if_ ();
       get 6; get 14; op 0x7a (* ctz *); k 3; op 0x88;
       op 0x7c; set 15; br 2 (* exit candidate block *);
       end_ ();
       get 6; k 8; op 0x7c; set 6;
       br 0; end_ (); end_ ();
       get 15; k 0; op 0x53 (* lt_s *); if_ ();
       block_ (); loop_ ();
       get 6; get 10; op 0x55 (* gt_s *); br_if 1;
       load_byte 0 6; get 9; op 0x51 (* eq *); if_ ();
       get 6; set 15; br 2 (* exit candidate block *);
       end_ ();
       get 6; k 1; op 0x7c; set 6;
       br 0; end_ (); end_ ();
       end_ ();
       get 15; k 0; op 0x53 (* lt_s *); br_if 1;
       get 15; set 6;
       k 1; set 7;
       block_ (); loop_ ();
       get 7; get 5; op 0x59 (* ge_s *);
       if_ (); ret_local 6; end_ ();
       get 0; get 6; op 0x7c; set 16;
       load_byte 16 7;
       load_byte 2 7;
       op 0x52 (* ne *); br_if 1;
       get 7; k 1; op 0x7c; set 7;
       br 0; end_ (); end_ ();
       get 6; k 1; op 0x7c; set 6;
       br 0; end_ (); end_ ();
       get 4
   | "sa_fmt_i64_into" | "sa_fmt_u64_into" ->
       (* params v=0 base=1 out=2 cap=3 lenp=4;
          locals n=5 mag=6 tmp=7 i=8 tocopy=9 mem=10 neg=11
                 total=12 div=13 d=14 capn=15 *)
       let signed = s.fname = "sa_fmt_i64_into" in
       locals 11;
       set_mem 10;
       k 0; set 11;
       get 1; k 16; op 0x51 (* eq *); if_ ();
       (* hex: mag = v bits, count nibbles *)
       get 0; set 6;
       k 1; set 5;
       get 6; set 7;
       block_ (); loop_ ();
       get 7; k 16; op 0x54 (* lt_u *); br_if 1;
       get 7; k 4; op 0x88 (* shr_u *); set 7;
       get 5; k 1; op 0x7c; set 5;
       br 0; end_ (); end_ ();
       get 5; set 12;
       else_ ();
       (* decimal *)
       if signed then begin
         get 0; k 0; op 0x53 (* lt_s *); if_ ();
         k 1; set 11; k 0; get 0; op 0x7d; set 6;
         else_ (); get 0; set 6; end_ ()
       end else begin get 0; set 6 end;
       k 1; set 5;
       get 6; set 7;
       block_ (); loop_ ();
       get 7; k 10; op 0x54 (* lt_u *); br_if 1;
       get 7; k 10; op 0x80 (* div_u *); set 7;
       get 5; k 1; op 0x7c; set 5;
       br 0; end_ (); end_ ();
       get 5; get 11; op 0x7c; set 12;
       end_ ();
       (* store full length first *)
       get 4; op 0xa7 (* wrap *);
       get 12;
       op 0x37 (* i64.store *); uleb_int b 3; uleb_int b 0;
       as_i63 15 3;
       k 0; set 9;
       get 15; k 0; op 0x55 (* gt_s *); if_ ();
       get 15; get 12; op 0x53 (* lt_s *);
       if_ (); get 15; set 9; else_ (); get 12; set 9; end_ ();
       end_ ();
       get 2; op 0x50 (* eqz *); if_ (); k 0; set 9; end_ ();
       get 9; k 0; op 0x55; if_ ();
       get 2; get 10; get 9; op 0x7d; op 0x56 (* gt_u *);
       if_ (); op 0x00 (* unreachable *); end_ ();
       end_ ();
       (* divisor / shift for most-significant digit *)
       get 1; k 16; op 0x51; if_ ();
       get 5; k 1; op 0x7d; k 4; op 0x7e (* mul *); set 13;
       else_ ();
       k 1; set 13;
       get 5; k 1; op 0x7d; set 7;
       block_ (); loop_ ();
       get 7; k 0; op 0x57 (* le_s *); br_if 1;
       get 13; k 10; op 0x7e; set 13;
       get 7; k 1; op 0x7d; set 7;
       br 0; end_ (); end_ ();
       end_ ();
       k 0; set 8;
       block_ (); loop_ ();
       get 8; get 9; op 0x59 (* ge_s *); br_if 1;
       get 11; k 1; op 0x51; get 8; op 0x50 (* eqz *);
       op 0x71 (* i32.and *); if_ ();
       k 45; set 14;
       else_ ();
       get 1; k 16; op 0x51; if_ ();
       get 6; get 13; op 0x88 (* shr_u *); k 15; op 0x83 (* and *);
       tee 14; k 10; op 0x54 (* lt_u *);
       if_ (); get 14; k 48; op 0x7c; set 14;
       else_ (); get 14; k 87; op 0x7c; set 14; end_ ();
       get 13; k 4; op 0x7d; set 13;
       else_ ();
       get 6; get 13; op 0x80 (* div_u *); k 10; op 0x82 (* rem_u *);
       k 48; op 0x7c; set 14;
       get 13; k 10; op 0x80; set 13;
       end_ ();
       end_ ();
       get 2; get 8; op 0x7c; op 0xa7 (* wrap *);
       get 14; op 0xa7 (* wrap *);
       op 0x3a (* store8 *); uleb_int b 0; uleb_int b 0;
       get 8; k 1; op 0x7c; set 8;
       br 0; end_ (); end_ ();
       k 0
   | "sa_string_index_of" | "sa_string_index_of_fold"
   | "sa_string_index_rel" | "sa_string_last_index_of" ->
       (* unit 104b.  Params hp=0 hl=1 np=2 nl=3 from=4
          (rel fold=5); locals hn=6 nn=7 fr=8 start=9 i=10
          j=11 mem=12 a=13 c=14 foldf=15 limit=16.
          Mirrors host siIndexOf / last_index_of: bad span
          -> -1; empty needle -> min(from, hl) (rel: minus
          from); needle longer than hay -> -1; index_*
          negative from with non-empty needle -> -1 (host
          throw caught); rel from > suI63(hlen) -> -1 before
          reading; fold ASCII A-Z both sides. *)
       let rel = s.fname = "sa_string_index_rel" in
       let last = s.fname = "sa_string_last_index_of" in
       locals (24 - List.length s.params);
       as_i63 6 1; as_i63 7 3; as_i63 8 4; set_mem 12;
       if rel then begin
         get 8; get 6; op 0x55 (* gt_s *);
         if_ (); ret_const (-1); end_ ();
         get 5; op 0x50 (* eqz *); op 0x45 (* i32.eqz *);
         op 0xad (* extend_i32_u *); set 15
       end;
       check_span 0 6 12 (fun () -> ret_const (-1));
       check_span 2 7 12 (fun () -> ret_const (-1));
       clamp0 6; clamp0 7;
       (* start = min(fr, hn) *)
       get 8; get 6; get 8; get 6; op 0x53 (* lt_s *);
       op 0x1b (* select *); set 9;
       get 7; op 0x50 (* eqz *); if_ ();
       if rel then begin
         (* host: r = start; r < 0 -> -1 else r - from *)
         get 9; k 0; op 0x53 (* lt_s *);
         if_ (); ret_const (-1); end_ ();
         get 9; get 8; op 0x7d; op 0x0f
       end
       else ret_local 9;
       end_ ();
       get 7; get 6; op 0x55 (* gt_s *);
       if_ (); ret_const (-1); end_ ();
       (* limit = hn - nn *)
       get 6; get 7; op 0x7d; set 16;
       if last then begin
         (* i = min(start, limit) *)
         get 9; get 16; get 9; get 16; op 0x53;
         op 0x1b; set 10
       end else begin
         get 8; k 0; op 0x53 (* lt_s *);
         if_ (); ret_const (-1); end_ ();
         get 9; get 16; op 0x55 (* gt_s *);
         if_ (); ret_const (-1); end_ ();
         get 9; set 10
       end;
       let fold loc =
         get loc; k 65; op 0x59 (* ge_s *);
         get loc; k 90; op 0x57 (* le_s *);
         op 0x71 (* i32.and *); if_ ();
         get loc; k 32; op 0x7c; set loc; end_ ()
       in
       (* scan with first-byte filter; n0=17 is the (folded)
          needle[0], nn >= 1 here.  Falls through on miss. *)
       (* unit 104e: SWAR memchr candidate skip; locals
          w=18 bc=19 bc2=20 x=21 mask=22 cand=23.  Fold
          candidates are the lower/upper pair of needle[0]. *)
       let scan folding =
         k 0; set 11; load_byte 2 11; set 17;
         if folding then fold 17;
         get 17; k64 0x0101010101010101L; op 0x7e; set 19;
         if folding then begin
           get 17; set 13;
           get 17; k 97; op 0x59; get 17; k 122; op 0x57;
           op 0x71; if_ ();
           get 17; k 32; op 0x7d; set 13; end_ ();
           get 13; k64 0x0101010101010101L; op 0x7e; set 20
         end;
         let mask_of () =
           memchr_mask 18 19 21 22;
           if folding then begin
             get 22; set 13 (* save mask *);
             memchr_mask 18 20 21 22;
             get 22; get 13; op 0x84 (* i64.or *); set 22
           end
         in
         block_ (); loop_ ();
         k (-1); set 23;
         if last then begin
           block_ (); loop_ ();
           get 10; k 7; op 0x53 (* lt_s *); br_if 1;
           get 10; k 7; op 0x7d; set 18;
           load_word 0 18; set 18;
           mask_of ();
           get 22; op 0x50 (* eqz *); op 0x45; if_ ();
           get 10; k 7; op 0x7d;
           k 7; get 22; op 0x79 (* clz *); k 3; op 0x88;
           op 0x7d; op 0x7c; set 23; br 2 (* exit candidate block *);
           end_ ();
           get 10; k 8; op 0x7d; set 10;
           br 0; end_ (); end_ ()
         end else begin
           block_ (); loop_ ();
           get 10; k 7; op 0x7c; get 16; op 0x55; br_if 1;
           load_word 0 10; set 18;
           mask_of ();
           get 22; op 0x50 (* eqz *); op 0x45; if_ ();
           get 10; get 22; op 0x7a (* ctz *); k 3; op 0x88;
           op 0x7c; set 23; br 2 (* exit candidate block *);
           end_ ();
           get 10; k 8; op 0x7c; set 10;
           br 0; end_ (); end_ ()
         end;
         get 23; k 0; op 0x53 (* lt_s *); if_ ();
         block_ (); loop_ ();
         if last then begin
           get 10; k 0; op 0x53 (* lt_s *); br_if 1
         end else begin
           get 10; get 16; op 0x55 (* gt_s *); br_if 1
         end;
         load_byte 0 10; set 13;
         if folding then fold 13;
         get 13; get 17; op 0x51 (* eq *); if_ ();
         get 10; set 23; br 2 (* exit candidate block *);
         end_ ();
         get 10; k 1;
         if last then op 0x7d else op 0x7c;
         set 10;
         br 0; end_ (); end_ ();
         end_ ();
         get 23; k 0; op 0x53 (* lt_s *); br_if 1;
         get 23; set 10;
         k 1; set 11;
         block_ (); loop_ ();
         get 11; get 7; op 0x59 (* ge_s *);
         if_ ();
         if rel then begin get 10; get 8; op 0x7d; op 0x0f end
         else ret_local 10;
         end_ ();
         get 0; get 10; op 0x7c; set 13 (* tmp base in a *);
         load_byte 13 11; set 13;
         load_byte 2 11; set 14;
         if folding then begin fold 13; fold 14 end;
         get 13; get 14; op 0x52 (* ne *); br_if 1;
         get 11; k 1; op 0x7c; set 11;
         br 0; end_ (); end_ ();
         get 10; k 1;
         if last then op 0x7d (* sub *) else op 0x7c (* add *);
         set 10;
         br 0; end_ (); end_ ()
       in
       (match s.fname with
        | "sa_string_index_of_fold" -> scan true
        | "sa_string_index_rel" ->
            get 15; op 0x50 (* eqz *); op 0x45 (* i32.eqz *);
            if_ (); scan true; else_ (); scan false; end_ ()
        | _ -> scan false);
       k (-1)
   | "sa_string_index_byte" | "sa_string_last_byte" ->
       (* unit 104b.  Params hp=0 hl=1 from=2 byte=3;
          locals hn=4 fr=5 i=6 mem=7 b=8.  index_byte:
          from > suI63(hlen) -> -1, negative from -> -1,
          returns i - from.  last_byte: from is an
          end-exclusive bound min(from, hl), returns i.
          byte masked to low 8 bits; bad span -> -1. *)
       let last = s.fname = "sa_string_last_byte" in
       locals 9;
       as_i63 4 1; as_i63 5 2; set_mem 7;
       if not last then begin
         get 5; get 4; op 0x55 (* gt_s *);
         if_ (); ret_const (-1); end_ ()
       end;
       check_span 0 4 7 (fun () -> ret_const (-1));
       clamp0 4;
       get 3; k 255; op 0x83 (* and *); set 8;
       (* broadcast byte for SWAR memchr: w=9 bc=10 x=11 mask=12 *)
       get 8; k64 0x0101010101010101L; op 0x7e (* mul *); set 10;
       if last then begin
         (* i = min(fr, hn) - 1 *)
         get 5; get 4; get 5; get 4; op 0x53 (* lt_s *);
         op 0x1b (* select *); k 1; op 0x7d; set 6;
         (* word loop backward: word covers i-7..i *)
         block_ (); loop_ ();
         get 6; k 7; op 0x53 (* lt_s *); br_if 1;
         get 6; k 7; op 0x7d; set 9 (* base idx in w *);
         load_word 0 9; set 9;
         memchr_mask 9 10 11 12;
         get 12; op 0x50 (* eqz *); op 0x45; if_ ();
         (* i = i - 7 + (7 - (clz(mask) >> 3)) *)
         get 6; k 7; op 0x7d;
         k 7; get 12; op 0x79 (* clz *); k 3; op 0x88; op 0x7d;
         op 0x7c; op 0x0f (* return *);
         end_ ();
         get 6; k 8; op 0x7d; set 6;
         br 0; end_ (); end_ ()
       end else begin
         get 5; k 0; op 0x53 (* lt_s *);
         if_ (); ret_const (-1); end_ ();
         get 5; set 6;
         block_ (); loop_ ();
         get 6; k 8; op 0x7c; get 4; op 0x55 (* gt_s *); br_if 1;
         load_word 0 6; set 9;
         memchr_mask 9 10 11 12;
         get 12; op 0x50 (* eqz *); op 0x45; if_ ();
         get 6; get 12; op 0x7a (* ctz *); k 3; op 0x88;
         op 0x7c; get 5; op 0x7d; op 0x0f;
         end_ ();
         get 6; k 8; op 0x7c; set 6;
         br 0; end_ (); end_ ()
       end;
       block_ (); loop_ ();
       if last then begin
         get 6; k 0; op 0x53 (* lt_s *); br_if 1
       end else begin
         get 6; get 4; op 0x59 (* ge_s *); br_if 1
       end;
       load_byte 0 6; get 8; op 0x51 (* eq *); if_ ();
       if last then ret_local 6
       else begin get 6; get 5; op 0x7d; op 0x0f end;
       end_ ();
       get 6; k 1;
       if last then op 0x7d else op 0x7c;
       set 6;
       br 0; end_ (); end_ ();
       k (-1)
   | "sa_str_trim_ascii_start_index" | "sa_str_trim_ascii_end_len" ->
       (* unit 104b.  Params p=0 len=1; locals n=2 i=3 mem=4
          a=5.  ws = space or \t..\r (9..13).  len <= 0 or
          bad span -> 0 (host catch-all). *)
       let start = s.fname = "sa_str_trim_ascii_start_index" in
       locals 4;
       as_i63 2 1; set_mem 4;
       get 2; k 0; op 0x57 (* le_s *); if_ (); ret_const 0; end_ ();
       check_span 0 2 4 (fun () -> ret_const 0);
       let ws () =
         (* leaves i32: a is ws *)
         get 5; k 32; op 0x51 (* eq *);
         get 5; k 9; op 0x7d; k 4; op 0x58 (* le_u *);
         op 0x72 (* i32.or *)
       in
       if start then begin
         k 0; set 3;
         block_ (); loop_ ();
         get 3; get 2; op 0x59 (* ge_s *); br_if 1;
         load_byte 0 3; set 5;
         ws (); op 0x45 (* i32.eqz *); br_if 1;
         get 3; k 1; op 0x7c; set 3;
         br 0; end_ (); end_ ()
       end else begin
         get 2; set 3;
         block_ (); loop_ ();
         get 3; k 0; op 0x57 (* le_s *); br_if 1;
         get 3; k 1; op 0x7d; set 5 (* idx in a *);
         load_byte 0 5; set 5;
         ws (); op 0x45 (* i32.eqz *); br_if 1;
         get 3; k 1; op 0x7d; set 3;
         br 0; end_ (); end_ ()
       end;
       get 3
   | "sa_str_utf8_validate" | "sa_str_utf8_char_count" ->
       (* unit 104c.  Params p=0 len=1; locals n=2 i=3 mem=4
          acc=5 ok=6 cp=7 w=8 b0=9 b1=10 b2=11 b3=12.
          Bad span: validate -> 1, count -> 0. *)
       let validate = s.fname = "sa_str_utf8_validate" in
       locals 12;
       as_i63 2 1; set_mem 4;
       check_span 0 2 4
         (fun () -> ret_const (if validate then 1 else 0));
       clamp0 2;
       k 0; set 3; k 0; set 5;
       block_ (); loop_ ();
       get 3; get 2; op 0x59 (* ge_s *); br_if 1;
       (* unit 104d: all-ASCII word skip *)
       get 3; k 8; op 0x7c; get 2; op 0x57 (* le_s *); if_ ();
       load_word 0 3; set 13;
       get 13; k64 0x8080808080808080L; op 0x83;
       op 0x50 (* eqz *); if_ ();
       get 3; k 8; op 0x7c; set 3;
       get 5; k 8; op 0x7c; set 5;
       br 2 (* continue loop *); end_ ();
       end_ ();
       decode_utf8 0 2 3 6 7 8 9 10 11 12;
       get 6; op 0x50 (* eqz *); if_ ();
       ret_const (if validate then 1 else 0); end_ ();
       get 3; get 8; op 0x7c; set 3;
       get 5; k 1; op 0x7c; set 5;
       br 0; end_ (); end_ ();
       if validate then k 0 else get 5
   | "sa_str_utf8_char_at" | "sa_str_utf8_char_range_at" ->
       (* unit 104c.  Params p=0 len=1 cidx=2 out=3
          (range outW=4); locals n=5 i=6 mem=7 cur=8 want=9
          ok=10 cp=11 w=12 b0=13 b1=14 b2=15 b3=16.
          Outs zeroed first (host order; bad out traps here,
          host throws).  Bad span / invalid / past end -> 3. *)
       let range = s.fname = "sa_str_utf8_char_range_at" in
       locals (17 - List.length s.params);
       store_zero 3;
       if range then store_zero 4;
       as_i63 5 1; as_i63 9 2; set_mem 7;
       check_span 0 5 7 (fun () -> ret_const 3);
       clamp0 5;
       k 0; set 6; k 0; set 8;
       block_ (); loop_ ();
       get 6; get 5; op 0x59 (* ge_s *); br_if 1;
       decode_utf8 0 5 6 10 11 12 13 14 15 16;
       get 10; op 0x50 (* eqz *); if_ ();
       ret_const 3; end_ ();
       get 8; get 9; op 0x51 (* eq *); if_ ();
       if range then begin
         store_i64 3 6; store_i64 4 12
       end else store_i64 3 11;
       ret_const 0; end_ ();
       get 6; get 12; op 0x7c; set 6;
       get 8; k 1; op 0x7c; set 8;
       br 0; end_ (); end_ ();
       k 3
   | "sa_str_utf8_char_at_byte" | "sa_str_utf8_lossy_next" ->
       (* unit 104c.  Params p=0 len=1 bidx=2 outCp=3 outW=4;
          locals n=5 at=6 mem=7 ok=8 cp=9 w=10 b0=11 b1=12
          b2=13 b3=14 lw=15 exp=16.
          Outs zeroed first.  char_at_byte: bad span /
          at<0 / at>=n -> 3, invalid -> 1.  lossy_next:
          bad span / at<0 / at>=n -> 1, invalid -> U+FFFD
          with host suLossyWidth. *)
       let lossy = s.fname = "sa_str_utf8_lossy_next" in
       locals 12;
       store_zero 3; store_zero 4;
       as_i63 5 1; as_i63 6 2; set_mem 7;
       check_span 0 5 7
         (fun () -> ret_const (if lossy then 1 else 3));
       clamp0 5;
       get 6; k 0; op 0x53 (* lt_s *); if_ ();
       ret_const (if lossy then 1 else 3); end_ ();
       get 6; get 5; op 0x59 (* ge_s *); if_ ();
       ret_const (if lossy then 1 else 3); end_ ();
       decode_utf8 0 5 6 8 9 10 11 12 13 14;
       get 8; op 0x50 (* eqz *); if_ ();
       if lossy then begin
         (* exp from b0 (decode set it), lw = lossy width *)
         k 1; set 16;
         get 11; k 0xc2; op 0x59; get 11; k 0xdf; op 0x57;
         op 0x71; if_ (); k 2; set 16; end_ ();
         get 11; k 0xe0; op 0x59; get 11; k 0xef; op 0x57;
         op 0x71; if_ (); k 3; set 16; end_ ();
         get 11; k 0xf0; op 0x59; get 11; k 0xf4; op 0x57;
         op 0x71; if_ (); k 4; set 16; end_ ();
         k 1; set 15;
         block_ (); loop_ ();
         get 15; get 16; op 0x59 (* ge_s *); br_if 1;
         get 6; get 15; op 0x7c; get 5; op 0x59; br_if 1;
         get 6; get 15; op 0x7c; set 12 (* idx scratch *);
         load_byte 0 12; set 12;
         get 12; k 0x80; op 0x53; br_if 1;
         get 12; k 0xbf; op 0x55; br_if 1;
         get 15; k 1; op 0x7c; set 15;
         br 0; end_ (); end_ ();
         k 65533; set 9;
         store_i64 3 9; store_i64 4 15;
         ret_const 0
       end else ret_const 1;
       end_ ();
       store_i64 3 9; store_i64 4 10;
       k 0
   | "sa_b64dec" | "sa_b64dec_simd" ->
       (* unit 105c: params data=0 len=1 out=2;
          locals n=3 i=4 acc=5 nch=6 count=7 v=8 c=9 mem=10
                 stop=11 w=12 tmp=13 fits=14.
          Mirrors host: stops at first non-alphabet incl
          '=', partial group 2->1B 3->2B 1->0B; null out
          count only; len<=0 empty; null/bad data ptr
          len>0 throws (trap); OOB out traps, no partial.
          Single-pass write when out holds the max output;
          exact two-pass otherwise.  unit 110b SWAR word
          loop (locals wl=15 mU=16 mL=17 mD=18 mA=19 mB=20
          val=21 tmp2=22 ok=23 dst=24 sel=25) ahead of the
          scalar loop; invalid word falls into scalar at
          the exact stop char. *)
       locals 23;
       as_i63 3 1; set_mem 10;
       get 3; k 0; op 0x57 (* le_s *); if_ (); ret_const 0; end_ ();
       get 0; op 0x50 (* eqz *); if_ ();
       op 0x00 (* unreachable *); end_ ();
       check_span 0 3 10 (fun () -> op 0x00);
       let decode_write () =
         k 0; set 4; k 0; set 5; k 0; set 6; k 0; set 12;
         block_ (); loop_ ();
         get 4; k 8; op 0x7c; get 11; op 0x55 (* gt_s *);
         br_if 1;
         load_word 0 4; set 15;
         b64_swar_decode false 15 16 17 18 19 20 21 22 23 24 25;
         get 23; op 0x50 (* eqz *); br_if 1;
         store6 2 12 24;
         get 12; k 6; op 0x7c; set 12;
         get 4; k 8; op 0x7c; set 4;
         br 0; end_ (); end_ ();
         block_ (); loop_ ();
         get 4; get 11; op 0x59 (* ge_s *); br_if 1;
         load_byte 0 4; set 9;
         b64_val 9 8 false;
         get 8; k 0; op 0x53 (* lt_s *); br_if 1;
         get 5; k 6; op 0x86 (* shl *); get 8; op 0x84; set 5;
         get 6; k 1; op 0x7c; set 6;
         get 6; k 4; op 0x51; if_ ();
         get 5; k 16; op 0x88 (* shr_u *); set 13;
         store_byte 2 12 13;
         get 12; k 1; op 0x7c; set 12;
         get 5; k 8; op 0x88; set 13;
         store_byte 2 12 13;
         get 12; k 1; op 0x7c; set 12;
         store_byte 2 12 5;
         get 12; k 1; op 0x7c; set 12;
         k 0; set 5; k 0; set 6; end_ ();
         get 4; k 1; op 0x7c; set 4;
         br 0; end_ (); end_ ();
         get 12; set 7;
         get 6; k 2; op 0x51; if_ ();
         get 5; k 4; op 0x88; set 13;
         store_byte 2 12 13;
         get 7; k 1; op 0x7c; set 7; end_ ();
         get 6; k 3; op 0x51; if_ ();
         get 5; k 10; op 0x88; set 13;
         store_byte 2 12 13;
         get 12; k 1; op 0x7c; set 12;
         get 5; k 2; op 0x88; set 13;
         store_byte 2 12 13;
         get 7; k 2; op 0x7c; set 7; end_ ()
       in
       (* fits = out <> 0 and out + 3*ceil(n/4) <= mem *)
       k 0; set 14;
       get 2; op 0x50; op 0x45 (* i32.eqz *); if_ ();
       get 3; k 3; op 0x7c; k 4; op 0x80 (* div_u *);
       k 3; op 0x7e; set 13;
       get 13; get 10; op 0x58 (* le_u *); if_ ();
       get 2; get 10; get 13; op 0x7d; op 0x58; if_ ();
       k 1; set 14; end_ (); end_ (); end_ ();
       get 14; op 0x50; op 0x45 (* i32.eqz *); if_ ();
       get 3; set 11;
       decode_write ();
       ret_local 7;
       end_ ();
       k 0; set 4; k 0; set 6; k 0; set 7; get 3; set 11;
       block_ (); loop_ ();
       get 4; get 3; op 0x59; br_if 1;
       load_byte 0 4; set 9;
       b64_val 9 8 false;
       get 8; k 0; op 0x53; if_ ();
       get 4; set 11; br 2; end_ ();
       get 6; k 1; op 0x7c; set 6;
       get 6; k 4; op 0x51; if_ ();
       get 7; k 3; op 0x7c; set 7; k 0; set 6; end_ ();
       get 4; k 1; op 0x7c; set 4;
       br 0; end_ (); end_ ();
       get 6; k 2; op 0x51; if_ ();
       get 7; k 1; op 0x7c; set 7; end_ ();
       get 6; k 3; op 0x51; if_ ();
       get 7; k 2; op 0x7c; set 7; end_ ();
       get 2; op 0x50; if_ (); ret_local 7; end_ ();
       check_out 2 7 10 (fun () -> op 0x00);
       decode_write ();
       get 7
   | "sa_hexdec" | "sa_hexdec_simd" ->
       (* unit 105c: params data=0 len=1 out=2;
          locals n=3 i=4 count=5 hi=6 lo=7 mem=8 c=9 w=10
                 fits=11.
          Try shape: len<=0 -> 0; len>0 null data/out -> 0;
          pairs until invalid nibble or odd tail; any span
          fault -> 0 with nothing written.  Single-pass
          when out holds n/2 bytes. *)
       locals 14;
       as_i63 3 1; set_mem 8;
       get 3; k 0; op 0x57 (* le_s *); if_ (); ret_const 0; end_ ();
       get 0; op 0x50; if_ (); ret_const 0; end_ ();
       get 2; op 0x50; if_ (); ret_const 0; end_ ();
       check_span 0 3 8 (fun () -> ret_const 0);
       let nib c dst =
         k (-1); set dst;
         range_if c 48 57 (fun () -> get c; k 48; op 0x7d; set dst);
         range_if c 97 102 (fun () -> get c; k 87; op 0x7d; set dst);
         range_if c 65 70 (fun () -> get c; k 55; op 0x7d; set dst)
       in
       (* unit 107d: SWAR word loop, 8 chars -> 4 bytes.
          locals word=12 tmp=13 md=14 ma=15 fold=16.
          Range masks use masked adds (no cross-byte carry);
          an invalid word falls into the scalar pair loop,
          which stops at the exact invalid pair. *)
       let range_mask src lo hi dst =
         get src; k64 0x7f7f7f7f7f7f7f7fL; op 0x83; set 13;
         get 13; k64 (Int64.mul (Int64.of_int (0x80 - lo))
                        0x0101010101010101L); op 0x7c;
         k64 0x8080808080808080L; op 0x83;
         get 13; k64 (Int64.mul (Int64.of_int (0x7f - hi))
                        0x0101010101010101L); op 0x7c;
         k64 0x8080808080808080L; op 0x83; k (-1); op 0x85;
         op 0x83; set dst
       in
       let pair_loop write =
         k 0; set 4; k 0; set 5;
         block_ (); loop_ ();
         get 4; k 8; op 0x7c; get 3; op 0x55 (* gt_s *); br_if 1;
         load_word 0 4; set 12;
         get 12; k64 0x2020202020202020L; op 0x84; set 16;
         range_mask 12 0x30 0x39 14;
         range_mask 16 0x61 0x66 15;
         get 14; get 15; op 0x84;
         get 12; k (-1); op 0x85; op 0x83;
         k64 0x8080808080808080L; op 0x83; set 13;
         get 13; k64 0x8080808080808080L; op 0x52 (* ne *); br_if 1;
         if write then begin
           get 12; k64 0x0f0f0f0f0f0f0f0fL; op 0x83;
           get 15; k 7; op 0x88; k 9; op 0x7e; op 0x7c; set 13;
           get 13; k64 0x0f0f0f0f0f0f0f0fL; op 0x83; k 4; op 0x86;
           get 13; k 8; op 0x88;
           k64 0x0f0f0f0f0f0f0f0fL; op 0x83; op 0x84;
           k64 0x00ff00ff00ff00ffL; op 0x83; set 13;
           get 13; get 13; k 8; op 0x88; op 0x84;
           k64 0x0000ffff0000ffffL; op 0x83; set 13;
           get 13; get 13; k 16; op 0x88; op 0x84;
           set 13;
           get 2; get 5; op 0x7c; op 0xa7 (* wrap *);
           get 13; op 0xa7;
           op 0x36 (* i32.store *); uleb_int b 2; uleb_int b 0
         end;
         get 5; k 4; op 0x7c; set 5;
         get 4; k 8; op 0x7c; set 4;
         br 0; end_ (); end_ ();
         block_ (); loop_ ();
         get 4; k 2; op 0x7c; get 3; op 0x55 (* gt_s *); br_if 1;
         load_byte 0 4; set 9; nib 9 6;
         get 4; k 1; op 0x7c; set 10;
         load_byte 0 10; set 9; nib 9 7;
         get 6; k 0; op 0x53; get 7; k 0; op 0x53;
         op 0x72 (* i32.or *); br_if 1;
         if write then begin
           get 6; k 4; op 0x86; get 7; op 0x84; set 6;
           store_byte 2 5 6
         end;
         get 5; k 1; op 0x7c; set 5;
         get 4; k 2; op 0x7c; set 4;
         br 0; end_ (); end_ ()
       in
       k 0; set 11;
       get 3; k 2; op 0x80 (* div_u *); set 10;
       get 10; get 8; op 0x58 (* le_u *); if_ ();
       get 2; get 8; get 10; op 0x7d; op 0x58; if_ ();
       k 1; set 11; end_ (); end_ ();
       get 11; op 0x50; op 0x45 (* i32.eqz *); if_ ();
       pair_loop true;
       ret_local 5;
       end_ ();
       pair_loop false;
       check_out 2 5 8 (fun () -> ret_const 0);
       pair_loop true;
       get 5
   | "sa_esc_html" ->
       (* unit 105c: params data=0 len=1 out=2;
          locals n=3 i=4 olen=5 w=6 c=7 mem=8 k=9 word=10
                 elen=11 tmp=12 fits=13.
          Try shape like hexdec; escapes five chars as
          &lt; &gt; &amp; &quot; &#39;.  Single-pass when
          out holds 6n bytes. *)
       locals 13;
       as_i63 3 1; set_mem 8;
       get 3; k 0; op 0x57; if_ (); ret_const 0; end_ ();
       get 0; op 0x50; if_ (); ret_const 0; end_ ();
       get 2; op 0x50; if_ (); ret_const 0; end_ ();
       check_span 0 3 8 (fun () -> ret_const 0);
       (* unit 107d: SWAR clean-word check (locals x=14
          found=15): found <> 0 iff word 10 holds a special *)
       let special_mask () =
         k 0; set 15;
         ei_esc_special_one b 60;
         ei_esc_special_one b 62;
         ei_esc_special_one b 38;
         ei_esc_special_one b 34;
         ei_esc_special_one b 39
       in
       let esc c =
         k 0; set 11;
         get c; k 60; op 0x51; if_ ();
         k64 0x3b746c26L; set 10; k 4; set 11; end_ ();
         get c; k 62; op 0x51; if_ ();
         k64 0x3b746726L; set 10; k 4; set 11; end_ ();
         get c; k 38; op 0x51; if_ ();
         k64 0x3b706d6126L; set 10; k 5; set 11; end_ ();
         get c; k 34; op 0x51; if_ ();
         k64 0x3b746f757126L; set 10; k 6; set 11; end_ ();
         get c; k 39; op 0x51; if_ ();
         k64 0x3b39332326L; set 10; k 5; set 11; end_ ()
       in
       let write_loop () =
         k 0; set 4; k 0; set 6;
         block_ (); loop_ ();
         get 4; get 3; op 0x59; br_if 1;
         get 4; k 8; op 0x7c; get 3; op 0x57 (* le_s *); if_ ();
         load_word 0 4; set 10;
         special_mask ();
         get 15; op 0x50; if_ ();
         get 2; get 6; op 0x7c; op 0xa7 (* wrap *);
         get 10;
         op 0x37 (* i64.store *); uleb_int b 3; uleb_int b 0;
         get 6; k 8; op 0x7c; set 6;
         get 4; k 8; op 0x7c; set 4;
         br 2;
         end_ ();
         end_ ();
         load_byte 0 4; set 7; esc 7;
         get 11; op 0x50; if_ ();
         store_byte 2 6 7;
         get 6; k 1; op 0x7c; set 6;
         else_ ();
         k 0; set 9;
         block_ (); loop_ ();
         get 9; get 11; op 0x59; br_if 1;
         get 10; get 9; k 3; op 0x86; op 0x88; set 12;
         store_byte 2 6 12;
         get 6; k 1; op 0x7c; set 6;
         get 9; k 1; op 0x7c; set 9;
         br 0; end_ (); end_ ();
         end_ ();
         get 4; k 1; op 0x7c; set 4;
         br 0; end_ (); end_ ()
       in
       k 0; set 13;
       get 3; k 6; op 0x7e; set 12;
       get 12; get 8; op 0x58 (* le_u *); if_ ();
       get 2; get 8; get 12; op 0x7d; op 0x58; if_ ();
       k 1; set 13; end_ (); end_ ();
       get 13; op 0x50; op 0x45 (* i32.eqz *); if_ ();
       write_loop ();
       ret_local 6;
       end_ ();
       k 0; set 4; k 0; set 5;
       block_ (); loop_ ();
       get 4; get 3; op 0x59; br_if 1;
       load_byte 0 4; set 7; esc 7;
       get 11; op 0x50; if_ ();
       get 5; k 1; op 0x7c; set 5;
       else_ (); get 5; get 11; op 0x7c; set 5; end_ ();
       get 4; k 1; op 0x7c; set 4;
       br 0; end_ (); end_ ();
       check_out 2 5 8 (fun () -> ret_const 0);
       write_loop ();
       get 5
   | "sa_base64url_encode" ->
       (* unit 105c: params data=0 dlen=1 out=2 cap=3
          outlen=4; locals n=5 i=6 enc=7 rem=8 b0=9 b1=10
          b2=11 mem=12 v=13 w=14 tmp=15.
          Order mirrors host: n<0/null data -> 1, outlen
          null -> 1, data span fault -> 1 (outlen
          untouched), store enc, enc >u cap -> 9, out
          null -> 1, out span fault -> 1.  unit 110c SWAR
          word loop (locals wl=16 vword=17 m1=18 m2=19
          m62=20 m63=21 tmp2=22 sel=23 dst=24); word load
          needs i+8<=n, tail stays scalar. *)
       locals 20;
       as_i63 5 1; set_mem 12;
       get 5; k 0; op 0x53 (* lt_s *); if_ (); ret_const 1; end_ ();
       get 5; k 0; op 0x55; get 0; op 0x50; op 0x71;
       if_ (); ret_const 1; end_ ();
       get 4; op 0x50; if_ (); ret_const 1; end_ ();
       check_span 0 5 12 (fun () -> ret_const 1);
       get 5; k 3; op 0x80 (* div_u *); k 4; op 0x7e; set 7;
       get 5; k 3; op 0x82 (* rem_u *); set 8;
       get 8; k 1; op 0x51; if_ ();
       get 7; k 2; op 0x7c; set 7; end_ ();
       get 8; k 2; op 0x51; if_ ();
       get 7; k 3; op 0x7c; set 7; end_ ();
       get 4; op 0xa7; get 7;
       op 0x37; uleb_int b 3; uleb_int b 0;
       get 7; get 3; op 0x56 (* gt_u *); if_ (); ret_const 9; end_ ();
       get 2; op 0x50; if_ (); ret_const 1; end_ ();
       check_out 2 7 12 (fun () -> ret_const 1);
       k 0; set 6; k 0; set 14;
       block_ (); loop_ ();
       get 6; k 6; op 0x7c; get 5; op 0x55 (* gt_s *);
       br_if 1;
       (* word load reads 2 bytes past the 6 used; only
          when they stay inside memory (values unused) *)
       get 0; get 6; op 0x7c; k 8; op 0x7c;
       get 12; op 0x56 (* gt_u *); br_if 1;
       load_word 0 6; set 16;
       b64url_swar_encode 16 17 18 19 20 21 22 23 24;
       get 2; get 14; op 0x7c; op 0xa7 (* wrap *);
       get 24;
       op 0x37 (* i64.store *); uleb_int b 3; uleb_int b 0;
       get 14; k 8; op 0x7c; set 14;
       get 6; k 6; op 0x7c; set 6;
       br 0; end_ (); end_ ();
       block_ (); loop_ ();
       get 6; get 5; op 0x59; br_if 1;
       get 5; get 6; op 0x7d; set 8;
       load_byte 0 6; set 9;
       k 0; set 10; k 0; set 11;
       get 8; k 1; op 0x55; if_ ();
       get 6; k 1; op 0x7c; set 15;
       load_byte 0 15; set 10; end_ ();
       get 8; k 2; op 0x55; if_ ();
       get 6; k 2; op 0x7c; set 15;
       load_byte 0 15; set 11; end_ ();
       get 9; k 2; op 0x88; set 13; b64url_char 13 15;
       store_byte 2 14 15;
       get 14; k 1; op 0x7c; set 14;
       get 9; k 3; op 0x83; k 4; op 0x86;
       get 10; k 4; op 0x88; op 0x84; set 13; b64url_char 13 15;
       store_byte 2 14 15;
       get 14; k 1; op 0x7c; set 14;
       get 8; k 1; op 0x55; if_ ();
       get 10; k 15; op 0x83; k 2; op 0x86;
       get 11; k 6; op 0x88; op 0x84; set 13; b64url_char 13 15;
       store_byte 2 14 15;
       get 14; k 1; op 0x7c; set 14; end_ ();
       get 8; k 2; op 0x55; if_ ();
       get 11; k 63; op 0x83; set 13; b64url_char 13 15;
       store_byte 2 14 15;
       get 14; k 1; op 0x7c; set 14; end_ ();
       get 6; k 3; op 0x7c; set 6;
       br 0; end_ (); end_ ();
       k 0
   | "sa_base64url_decode" ->
       (* unit 105c: params data=0 dlen=1 out=2 cap=3
          outlen=4; locals n=5 end_=6 need=7 i=8 bad=9
          prefix=10 mem=11 v0=12 v1=13 v2=14 v3=15 take=16
          w=17 c=18 tmp=19.
          Order mirrors host: n<0/null data -> 1, span
          fault -> 1, strip trailing '=', outlen null ->
          1, len%4=1 -> 1 (outlen untouched), store need,
          need >u cap -> 9, out null -> 1, bad group ->
          valid prefix written then 1; out span fault ->
          1 with nothing written.  unit 110b SWAR word
          loops in both passes (locals wl=20 mU=21 mL=22
          mD=23 mA=24 mB=25 val=26 tmp2=27 ok=28 dst=29
          sel=30); invalid word falls into the scalar
          group loop at the exact bad group. *)
       locals 26;
       as_i63 5 1; set_mem 11;
       get 5; k 0; op 0x53; if_ (); ret_const 1; end_ ();
       get 5; k 0; op 0x55; get 0; op 0x50; op 0x71;
       if_ (); ret_const 1; end_ ();
       check_span 0 5 11 (fun () -> ret_const 1);
       get 5; set 6;
       block_ (); loop_ ();
       get 6; k 0; op 0x57 (* le_s *); br_if 1;
       get 6; k 1; op 0x7d; set 19;
       load_byte 0 19; set 18;
       get 18; k 61; op 0x52 (* ne *); br_if 1;
       get 6; k 1; op 0x7d; set 6;
       br 0; end_ (); end_ ();
       get 4; op 0x50; if_ (); ret_const 1; end_ ();
       get 6; k 4; op 0x82 (* rem_u *); k 1; op 0x51;
       if_ (); ret_const 1; end_ ();
       get 6; k 4; op 0x80; k 3; op 0x7e; set 7;
       get 6; k 4; op 0x82; k 2; op 0x51; if_ ();
       get 7; k 1; op 0x7c; set 7; end_ ();
       get 6; k 4; op 0x82; k 3; op 0x51; if_ ();
       get 7; k 2; op 0x7c; set 7; end_ ();
       get 4; op 0xa7; get 7;
       op 0x37; uleb_int b 3; uleb_int b 0;
       get 7; get 3; op 0x56; if_ (); ret_const 9; end_ ();
       get 2; op 0x50; if_ (); ret_const 1; end_ ();
       (* pass 1: find bad group, prefix = bytes before it *)
       k 0; set 8; k 0; set 9; get 7; set 10;
       block_ (); loop_ ();
       get 8; k 8; op 0x7c; get 6; op 0x55 (* gt_s *);
       br_if 1;
       load_word 0 8; set 20;
       b64_swar_decode true 20 21 22 23 24 25 26 27 28 29 30;
       get 28; op 0x50 (* eqz *); br_if 1;
       get 8; k 8; op 0x7c; set 8;
       br 0; end_ (); end_ ();
       block_ (); loop_ ();
       get 8; get 6; op 0x59; br_if 1;
       get 6; get 8; op 0x7d; set 16;
       get 16; k 4; op 0x55; if_ (); k 4; set 16; end_ ();
       load_byte 0 8; set 18; b64_val 18 12 true;
       get 8; k 1; op 0x7c; set 19;
       load_byte 0 19; set 18; b64_val 18 13 true;
       k 0; set 14; k 0; set 15;
       get 16; k 2; op 0x55; if_ ();
       get 8; k 2; op 0x7c; set 19;
       load_byte 0 19; set 18; b64_val 18 14 true; end_ ();
       get 16; k 3; op 0x55; if_ ();
       get 8; k 3; op 0x7c; set 19;
       load_byte 0 19; set 18; b64_val 18 15 true; end_ ();
       get 12; k 0; op 0x53; get 13; k 0; op 0x53; op 0x72;
       get 16; k 2; op 0x55; get 14; k 0; op 0x53; op 0x71;
       op 0x72;
       get 16; k 3; op 0x55; get 15; k 0; op 0x53; op 0x71;
       op 0x72;
       if_ ();
       k 1; set 9;
       get 8; k 4; op 0x80; k 3; op 0x7e; set 10;
       br 2; end_ ();
       get 8; k 4; op 0x7c; set 8;
       br 0; end_ (); end_ ();
       check_out 2 10 11 (fun () -> ret_const 1);
       (* pass 2: write prefix groups *)
       k 0; set 8; k 0; set 17;
       block_ (); loop_ ();
       get 17; k 6; op 0x7c; get 10; op 0x55 (* gt_s *);
       br_if 1;
       get 8; k 8; op 0x7c; get 6; op 0x55;
       br_if 1;
       load_word 0 8; set 20;
       b64_swar_decode true 20 21 22 23 24 25 26 27 28 29 30;
       get 28; op 0x50 (* eqz *); br_if 1;
       store6 2 17 29;
       get 17; k 6; op 0x7c; set 17;
       get 8; k 8; op 0x7c; set 8;
       br 0; end_ (); end_ ();
       block_ (); loop_ ();
       get 17; get 10; op 0x59; br_if 1;
       load_byte 0 8; set 18; b64_val 18 12 true;
       get 8; k 1; op 0x7c; set 19;
       load_byte 0 19; set 18; b64_val 18 13 true;
       k 0; set 14; k 0; set 15;
       get 6; get 8; op 0x7d; set 16;
       get 16; k 2; op 0x55; if_ ();
       get 8; k 2; op 0x7c; set 19;
       load_byte 0 19; set 18; b64_val 18 14 true; end_ ();
       get 16; k 3; op 0x55; if_ ();
       get 8; k 3; op 0x7c; set 19;
       load_byte 0 19; set 18; b64_val 18 15 true; end_ ();
       get 12; k 2; op 0x86; get 13; k 4; op 0x88; op 0x84;
       set 19; store_byte 2 17 19;
       get 17; k 1; op 0x7c; set 17;
       get 17; get 10; op 0x53 (* lt_s *); if_ ();
       get 13; k 15; op 0x83; k 4; op 0x86;
       get 14; k 2; op 0x88; op 0x84; set 19;
       store_byte 2 17 19;
       get 17; k 1; op 0x7c; set 17; end_ ();
       get 17; get 10; op 0x53; if_ ();
       get 14; k 3; op 0x83; k 6; op 0x86; get 15; op 0x84;
       set 19; store_byte 2 17 19;
       get 17; k 1; op 0x7c; set 17; end_ ();
       get 8; k 4; op 0x7c; set 8;
       br 0; end_ (); end_ ();
       get 9
   | "sa_crypto_timing_safe_equal" ->
       (* unit 105d: params a=0 alen=1 b=2 blen=3 out=4;
          locals al=5 bl=6 i=7 mem=8 wa=9 wb=10.
          Mirrors host: out null -> 1; out u32 zeroed first
          (bad out traps, crash mirror); len<=0 reads
          empty; null ptr with len>0 -> 1; span fault -> 1
          with out left 0; equal iff raw lens equal and
          bytes equal. *)
       locals 6;
       get 4; op 0x50 (* eqz *); if_ (); ret_const 1; end_ ();
       get 4; op 0xa7 (* wrap *); k 0; op 0xa7;
       op 0x36 (* i32.store *); uleb_int b 2; uleb_int b 0;
       as_i63 5 1; as_i63 6 3; set_mem 8;
       get 5; k 0; op 0x55 (* gt_s *); get 0; op 0x50;
       op 0x71 (* i32.and *); if_ (); ret_const 1; end_ ();
       get 6; k 0; op 0x55; get 2; op 0x50; op 0x71;
       if_ (); ret_const 1; end_ ();
       check_span 0 5 8 (fun () -> ret_const 1);
       check_span 2 6 8 (fun () -> ret_const 1);
       get 5; get 6; op 0x52 (* ne *); if_ (); ret_const 0; end_ ();
       get 5; k 0; op 0x57 (* le_s *); if_ ();
       get 4; op 0xa7; k 1; op 0xa7;
       op 0x36; uleb_int b 2; uleb_int b 0;
       ret_const 0; end_ ();
       k 0; set 7;
       block_ (); loop_ ();
       get 7; k 8; op 0x7c; get 5; op 0x55; br_if 1;
       load_word 0 7; set 9;
       load_word 2 7; set 10;
       get 9; get 10; op 0x52; if_ (); ret_const 0; end_ ();
       get 7; k 8; op 0x7c; set 7;
       br 0; end_ (); end_ ();
       block_ (); loop_ ();
       get 7; get 5; op 0x59 (* ge_s *); br_if 1;
       load_byte 0 7; load_byte 2 7;
       op 0x52; if_ (); ret_const 0; end_ ();
       get 7; k 1; op 0x7c; set 7;
       br 0; end_ (); end_ ();
       get 4; op 0xa7; k 1; op 0xa7;
       op 0x36; uleb_int b 2; uleb_int b 0;
       k 0
   | "sa_mfind_u32" ->
       (* unit 105d: params ptr=0 cnt=1 needle=2;
          locals c=3 i=4 mem=5 bc=6 w=7 x=8 bytes=9.
          Try shape: cnt i63; cnt<=0 -> cnt; null ptr
          cnt>0 -> cnt; span fault -> raw cnt arg; needle
          masked u32; LE words; not found -> cnt. *)
       locals 7;
       as_i63 3 1; set_mem 5;
       get 3; k 0; op 0x57 (* le_s *); if_ (); ret_local 3; end_ ();
       get 0; op 0x50; if_ (); ret_local 3; end_ ();
       get 3; get 5; k 2; op 0x88 (* shr_u *); op 0x56 (* gt_u *);
       if_ (); ret_local 1; end_ ();
       get 3; k 4; op 0x7e; set 9;
       check_span 0 9 5 (fun () -> ret_local 1);
       get 2; k64 0xffffffffL; op 0x83;
       get 2; k 32; op 0x86 (* shl *); op 0x84; set 6;
       k 0; set 4;
       block_ (); loop_ ();
       get 4; k 2; op 0x7c; get 3; op 0x55 (* gt_s *); br_if 1;
       get 4; k 4; op 0x7e; set 9;
       load_word 0 9; set 7;
       get 7; get 6; op 0x85 (* xor *); set 8;
       get 8; k64 0xffffffffL; op 0x83; op 0x50 (* eqz *);
       if_ (); ret_local 4; end_ ();
       get 8; k 32; op 0x88; op 0x50;
       if_ (); get 4; k 1; op 0x7c; op 0x0f; end_ ();
       get 4; k 2; op 0x7c; set 4;
       br 0; end_ (); end_ ();
       block_ (); loop_ ();
       get 4; get 3; op 0x59 (* ge_s *); br_if 1;
       get 4; k 4; op 0x7e; set 9;
       get 0; get 9; op 0x7c; op 0xa7 (* wrap *);
       op 0x28 (* i32.load *); uleb_int b 2; uleb_int b 0;
       op 0xad (* extend_i32_u *);
       get 2; k64 0xffffffffL; op 0x83;
       op 0x51 (* eq *); if_ (); ret_local 4; end_ ();
       get 4; k 1; op 0x7c; set 4;
       br 0; end_ (); end_ ();
       get 3
   | "sa_mem_copy" | "sa_mem_copy_nonoverlapping" ->
       (* unit 105b: params dst=0 src=1 count=2; local n=3.
          Mirrors host: count i63, <=0 no-op even null ptrs;
          null src count>0 throws (trap here); null dst with
          valid src silently drops; overlap acts as memmove
          (memory.copy).  OOB traps (host RangeError). *)
       locals 1;
       as_i63 3 2;
       get 3; k 0; op 0x55 (* gt_s *); if_ ();
       get 1; op 0x50 (* eqz *); if_ ();
       op 0x00 (* unreachable *); end_ ();
       get 0; op 0x50; op 0x45 (* i32.eqz *); if_ ();
       get 0; op 0xa7 (* wrap *);
       get 1; op 0xa7;
       get 3; op 0xa7;
       op 0xfc; uleb_int b 10 (* memory.copy *);
       op 0x00; op 0x00;
       end_ (); end_ ()
   | "sa_fmt_bool_into" ->
       (* unit 105b: params v=0 out=1 cap=2 lenp=3;
          locals total=4 tocopy=5 mem=6 capn=7 word=8 i=9.
          Mirrors fmtInto: full length stored first, copy
          min(cap, len), cap<=0/null out copies nothing,
          OOB out traps before any partial write. *)
       locals 6;
       set_mem 6;
       get 0; op 0x50 (* eqz *); if_ ();
       k 5; set 4; k64 0x65736c6166L; set 8;
       else_ ();
       k 4; set 4; k64 0x65757274L; set 8;
       end_ ();
       get 3; op 0xa7 (* wrap *); get 4;
       op 0x37 (* i64.store *); uleb_int b 3; uleb_int b 0;
       as_i63 7 2;
       k 0; set 5;
       get 7; k 0; op 0x55 (* gt_s *); if_ ();
       get 7; get 4; op 0x53 (* lt_s *);
       if_ (); get 7; set 5; else_ (); get 4; set 5; end_ ();
       end_ ();
       get 1; op 0x50; if_ (); k 0; set 5; end_ ();
       get 5; k 0; op 0x55; if_ ();
       get 1; get 6; get 5; op 0x7d; op 0x56 (* gt_u *);
       if_ (); op 0x00 (* unreachable *); end_ ();
       end_ ();
       k 0; set 9;
       block_ (); loop_ ();
       get 9; get 5; op 0x59 (* ge_s *); br_if 1;
       get 1; get 9; op 0x7c; op 0xa7 (* wrap *);
       get 8; get 9; k 3; op 0x86 (* shl *); op 0x88 (* shr_u *);
       op 0xa7;
       op 0x3a (* store8 *); uleb_int b 0; uleb_int b 0;
       get 9; k 1; op 0x7c; set 9;
       br 0; end_ (); end_ ();
       k 0
   | "sa_num_add_checked" | "sa_num_sub_checked"
   | "sa_num_mul_checked" ->
       (* unit 99b: params a=0 b=1; local r=2.  Pure overflow
          check; overflow calls the host panic sink (Panic
          9001, stderr + exit 169, never returns). *)
       locals 1;
       let panic () =
         op 0x10 (* call *);
         uleb_int b
           (Hashtbl.find func_index "sa_panic_arithmetic_overflow");
         op 0x1a (* drop *)
       in
       (match s.fname with
        | "sa_num_add_checked" ->
            get 0; get 1; op 0x7c (* add *); tee 2; op 0x1a;
            (* ((a^r) & (b^r)) < 0 *)
            get 0; get 2; op 0x85 (* xor *);
            get 1; get 2; op 0x85; op 0x83 (* and *);
            k 0; op 0x53 (* lt_s *); if_ (); panic (); end_ ()
        | "sa_num_sub_checked" ->
            get 0; get 1; op 0x7d (* sub *); tee 2; op 0x1a;
            (* ((a^b) & (a^r)) < 0 *)
            get 0; get 1; op 0x85;
            get 0; get 2; op 0x85; op 0x83;
            k 0; op 0x53; if_ (); panic (); end_ ()
        | _ ->
            get 0; get 1; op 0x7e (* mul *); tee 2; op 0x1a;
            get 0; op 0x50 (* eqz *); op 0x45 (* i32.eqz *);
            if_ ();
            (* a=-1, b=INT_MIN: r/a would trap, panic first *)
            get 0; k (-1); op 0x51 (* eq *);
            get 1; i64_const b Int64.min_int; op 0x51;
            op 0x71 (* i32.and *); if_ (); panic (); end_ ();
            get 2; get 0; op 0x7f (* div_s *);
            get 1; op 0x52 (* ne *); if_ (); panic (); end_ ();
            end_ ());
       get 2
   | _ -> error "wasm: no intrinsic body for %s" s.fname);
  op 0x0b (* end function *);
  let body = peephole_body (List.length s.params) (Buffer.contents b) in
  let sized = Buffer.create (String.length body + 8) in
  uleb_int sized (String.length body);
  Buffer.add_string sized body;
  sized


(* ---------- module assembly ---------- *)

(* unit 173: site_count / indirect_types walks at top level
   (was List.iter/List.fold_left closures + segment refs per
   reachable function; candidate cons order, segment split
   points, fresh counting and type registration order are
   transcribed exactly) *)
let rec sc_cand_walk it reg_prim owning acc = function
  | [] -> acc
  | inst :: rest ->
      let acc =
        match inst.body with
        | Release r ->
            let i = id_of it r in
            if not (is_float (match reg_prim.(i) with
                              | Some t -> t | None -> I64))
               && owning.(i)
            then i :: acc
            else acc
        | _ -> acc
      in
      sc_cand_walk it reg_prim owning acc rest

let rec sc_seg_walk segs cur = function
  | [] -> Array.of_list (List.rev (List.rev cur :: segs))
  | inst :: rest ->
      (match inst.body with
       | Label _ ->
           if cur <> [] then
             sc_seg_walk (List.rev cur :: segs) [ inst ] rest
           else sc_seg_walk segs (inst :: cur) rest
       | _ -> sc_seg_walk segs (inst :: cur) rest)

let rec sc_count_fresh fresh nr nf = function
  | [] -> (nr, nf)
  | i :: rest ->
      if fresh.(i) then sc_count_fresh fresh nr (nf + 1) rest
      else sc_count_fresh fresh (nr + 1) nf rest

let rec it_register_walk lay register_type it reg_prim = function
  | [] -> ()
  | inst :: rest ->
      (match inst.body with
       | Call_indirect { dst; args; carried_sig; _ } ->
           let (params, results, _fallible) =
             indirect_type it lay reg_prim dst args carried_sig
           in
           ignore (register_type params results);
           (* unit 91b: multi-value guard block type *)
           if List.length results > 1
              && Hashtbl.mem lay.devirt (params, results)
           then ignore (register_type [] results)
       | _ -> ());
      it_register_walk lay register_type it reg_prim rest

(* unit 178: type registration walk at top level (was
   sig_type + List.iter closures over externs @ intrinsics
   @ defined; registration order identical) *)
let rec ty_register_walk register_type = function
  | [] -> ()
  | s :: rest ->
      ignore
        (register_type (params_wtys s.params)
           (sig_result_wtys s));
      ty_register_walk register_type rest

(* unit 178: site_count alloc/release range count at top
   level (was for loop + refs per reachable function) *)
let rec sc_count_range m i stop na n_release =
  if i >= stop then (na, n_release)
  else
    (match m.insts.(i).body with
     | Alloc _ -> sc_count_range m (i + 1) stop (na + 1) n_release
     | Release _ ->
         sc_count_range m (i + 1) stop na (n_release + 1)
     | _ -> sc_count_range m (i + 1) stop na n_release)

(* unit 178: site_count fold at top level (was List.fold_left
   closure over defined; per-function order, profile counts,
   owning cache reuse and candidate classification
   transcribed exactly) *)
let rec sc_site_walk m lay reachable intern_cache raw_reg_prim_of
    returns_owning owning_cache na nr nf = function
  | [] -> (na, nr, nf)
  | s :: rest ->
      if not (Hashtbl.mem reachable s.fname) then
        sc_site_walk m lay reachable intern_cache raw_reg_prim_of
          returns_owning owning_cache na nr nf rest
      else begin
        if profile_on then begin
          profile_cnt.(6) <- profile_cnt.(6) + 1;
          if na < 2 || nr < 2 || nf < 1 then
            profile_cnt.(7) <- profile_cnt.(7) + 1
        end;
        let (start, stop) = func_range m s in
        (* unit 96b: one scan for alloc/release counts; a
           function with no Release site cannot contribute to
           nr/nf, so skip the owning/escaped/fresh analyses
           (and the raw reg_prim inference) for it entirely.
           Unit 154: count over the insts array range directly;
           the insts list is only built when a Release site
           exists *)
        let (na, n_release) = sc_count_range m start stop na 0 in
        if n_release = 0 then
          sc_site_walk m lay reachable intern_cache raw_reg_prim_of
            returns_owning owning_cache na nr nf rest
        else begin
          let insts =
            ro_insts_slice m.insts start stop [] in
          let it = intern_of intern_cache s insts in
          let reg_prim = raw_reg_prim_of s insts in
          (* unit 120: reuse compute_returns_owning's owning
             array when still exact (copy: escaped clearing
             below mutates) *)
          let owning =
            match Hashtbl.find_opt owning_cache s.fname with
            | Some cached when Array.length cached = intern_size it ->
                Array.copy cached
            | _ -> owning_regs_of it lay returns_owning s insts
          in
          let (_, esc_ids) = escaped_regs_of it insts in
          clear_ids owning esc_ids;
          (* unit 150: collect owning non-float release
             candidates first; segments+fresh only classify
             them, so a function with none skips the segment
             build and fresh_regs_of entirely *)
          let cand = sc_cand_walk it reg_prim owning [] insts in
          let (nr, nf) =
            match cand with
            | [] -> (nr, nf)
            | cand ->
                let segments = sc_seg_walk [] [] insts in
                let fresh = fresh_regs_of it segments owning in
                sc_count_fresh fresh nr nf cand
          in
          sc_site_walk m lay reachable intern_cache raw_reg_prim_of
            returns_owning owning_cache na nr nf rest
        end
      end

(* unit 183: module assembly walks at top level (were
   List.iter/Array.iter/filter_map/fold_left/concat_map
   closures + refs in emit_wasm's indirect-types scan and
   section/data emission; registration, section and segment
   order verbatim) *)
let rec em_has_indirect m i stop =
  i < stop
  && (match m.insts.(i).body with
      | Call_indirect _ -> true
      | _ -> em_has_indirect m (i + 1) stop)

let rec em_indirect_walk m lay reachable register_type
    intern_cache raw_reg_prim_of = function
  | [] -> ()
  | s :: rest ->
      if Hashtbl.mem reachable s.fname then begin
        let (start, stop) = func_range m s in
        if em_has_indirect m start stop then begin
          let insts =
            ro_insts_slice m.insts start stop [] in
          let reg_prim = raw_reg_prim_of s insts in
          it_register_walk lay register_type
            (intern_of intern_cache s insts) reg_prim insts
        end
      end;
      em_indirect_walk m lay reachable register_type
        intern_cache raw_reg_prim_of rest

let em_sig_type s =
  (params_wtys s.params, sig_result_wtys s)

let rec em_uleb_len n acc =
  if n < 128 then acc else em_uleb_len (n lsr 7) (acc + 1)

let em_entry_bytes type_index_of s =
  let (p, r) = em_sig_type s in
  let tidx =
    match Hashtbl.find_opt type_index_of (p, r) with
    | Some i -> em_uleb_len i 1
    | None -> 1
  in
  4 + em_uleb_len (String.length s.fname) 1
  + String.length s.fname + 1 + tidx

let rec em_entry_sum type_index_of acc = function
  | [] -> acc
  | s :: rest ->
      em_entry_sum type_index_of
        (acc + em_entry_bytes type_index_of s) rest

let rec em_wty_bytes sec = function
  | [] -> ()
  | t :: rest -> byte sec (wty_byte t); em_wty_bytes sec rest

let rec em_types_walk sec types i =
  if i < Array.length types then begin
    let (params, results) = types.(i) in
    byte sec 0x60;
    vec_len sec (List.length params);
    em_wty_bytes sec params;
    vec_len sec (List.length results);
    em_wty_bytes sec results;
    em_types_walk sec types (i + 1)
  end

let rec em_imports_walk sec type_index_of = function
  | [] -> ()
  | s :: rest ->
      name sec "env";
      name sec s.fname;
      byte sec 0x00;
      let (p, r) = em_sig_type s in
      uleb_int sec (Hashtbl.find type_index_of (p, r));
      em_imports_walk sec type_index_of rest

let rec em_func_section_walk sec type_index_of = function
  | [] -> ()
  | s :: rest ->
      let (p, r) = em_sig_type s in
      uleb_int sec (Hashtbl.find type_index_of (p, r));
      em_func_section_walk sec type_index_of rest

let rec em_exports_collect reachable func_index acc = function
  | [] -> acc
  | s :: rest ->
      em_exports_collect reachable func_index
        (if (s.fname = "main" || s.fkind = Exported)
            && Hashtbl.mem reachable s.fname
         then (s.fname, 0x00, Hashtbl.find func_index s.fname)
              :: acc
         else acc)
        rest

let rec em_exports_walk sec = function
  | [] -> ()
  | (nm, kind, idx) :: rest ->
      name sec nm;
      byte sec kind;
      uleb_int sec idx;
      em_exports_walk sec rest

let rec em_element_walk sec func_index = function
  | [] -> ()
  | s :: rest ->
      uleb_int sec (Hashtbl.find func_index s.fname);
      em_element_walk sec func_index rest

let rec em_code_intrinsics sec func_index = function
  | [] -> ()
  | s :: rest ->
      Buffer.add_buffer sec (emit_intrinsic_body func_index s);
      em_code_intrinsics sec func_index rest

let rec em_code_defined sec m lay type_index_of returns_owning
    alloc_helper release_helper fresh_helper intern_cache
    = function
  | [] -> ()
  | s :: rest ->
      let (start, stop) = func_range m s in
      let raw =
        ro_insts_slice m.insts start stop [] in
      Buffer.add_buffer sec
        (emit_function (intern_of intern_cache s raw)
           m lay type_index_of returns_owning
           alloc_helper release_helper fresh_helper s);
      em_code_defined sec m lay type_index_of returns_owning
        alloc_helper release_helper fresh_helper intern_cache rest

let rec em_data_const_segs func_index const_addr acc = function
  | [] -> acc
  | c :: rest ->
      em_data_const_segs func_index const_addr
        (match Hashtbl.find_opt const_addr c.cname with
         | Some addr ->
             let bytes = const_bytes func_index c in
             if bytes = "" then acc else (addr, bytes) :: acc
         | None -> acc)
        rest

let rec em_data_text_segs acc = function
  | [] -> acc
  | (addr, t) :: rest ->
      em_data_text_segs
        (if t = "" then acc else (addr, t) :: acc) rest

let rec em_sleb_len n acc =
  let sign = n land 0x40 <> 0 in
  let rest = n asr 7 in
  if (rest = 0 && not sign) || (rest = -1 && sign) then acc
  else em_sleb_len rest (acc + 1)

let rec em_data_merge acc = function
  | [] -> List.rev acc
  | (addr, bytes) :: rest ->
      em_data_merge
        (match acc with
         | (paddr, pbytes) :: tl
           when addr >= paddr + String.length pbytes
                && addr - (paddr + String.length pbytes)
                   < 3 + em_sleb_len addr 1
                     + em_uleb_len (String.length bytes) 1 ->
             let gap = addr - (paddr + String.length pbytes) in
             (paddr, pbytes ^ String.make gap '\x00' ^ bytes) :: tl
         | _ -> (addr, bytes) :: acc)
        rest

let rec em_zero_run bytes n j =
  if j < n && bytes.[j] = '\x00'
  then em_zero_run bytes n (j + 1) else j

let rec em_split_walk addr bytes n start i chunks =
  if i >= n then
    List.rev
      (if n > start
       then (addr + start, String.sub bytes start (n - start))
            :: chunks
       else chunks)
  else if bytes.[i] = '\x00' then begin
    let j = em_zero_run bytes n i in
    let run = j - i in
    let header =
      3 + em_sleb_len (addr + j) 1 + em_uleb_len (n - j) 1 in
    if run > header then
      em_split_walk addr bytes n j j
        (if i > start
         then (addr + start, String.sub bytes start (i - start))
              :: chunks
         else chunks)
    else em_split_walk addr bytes n start j chunks
  end else em_split_walk addr bytes n start (i + 1) chunks

let rec em_data_split_all acc = function
  | [] -> List.rev acc
  | (addr, bytes) :: rest ->
      em_data_split_all
        (List.rev_append
           (em_split_walk addr bytes (String.length bytes) 0 0 [])
           acc)
        rest

let rec em_data_walk sec = function
  | [] -> ()
  | (addr, bytes) :: rest ->
      uleb_int sec 0;
      byte sec 0x41;
      sleb sec (Int64.of_int addr);
      byte sec 0x0b;
      uleb_int sec (String.length bytes);
      Buffer.add_string sec bytes;
      em_data_walk sec rest

let emit_wasm (m : module_) : string =
  loop_audit := (0, 0, 0, 0, 0, 0, 0);
  copy_audit := (0, 0, 0, 0, 0, 0, 0, 0, 0);
  profile_last := Sys.time ();
  let lay = build_layout m in
  profile_mark "layout";
  let reachable = lay.reachable in
  let intern_cache = Hashtbl.create 64 in
  let (returns_owning, owning_cache) =
    compute_returns_owning m lay intern_cache in
  profile_mark "returns_owning";
  (* collect function types *)
  let types = ref [] in
  (* unit 168: counter (was List.length per new type) *)
  let n_types = ref 0 in
  let type_index_of = Hashtbl.create 16 in
  let register_type params results =
    match Hashtbl.find_opt type_index_of (params, results) with
    | Some i -> i
    | None ->
        let i = !n_types in
        incr n_types;
        types := (params, results) :: !types;
        Hashtbl.add type_index_of (params, results) i;
        i
  in
  (* unit 178: type registration walk at top level (was
     List.iter closure over an appended list;
     externs/intrinsics/defined order identical) *)
  ty_register_walk register_type lay.externs;
  ty_register_walk register_type lay.intrinsics;
  ty_register_walk register_type lay.defined;
  (* unit 20: shared alloc/release helpers when a body would be
     inlined at >= 2 reachable sites (one site stays inline: the
     helper body plus call overhead would grow the module) *)
  (* unit 93c: raw-insts reg_prim shared by site_count and the
     call_indirect type scan below (same insts, same table) *)
  let raw_reg_prim = Hashtbl.create 64 in
  let raw_reg_prim_of s insts =
    match Hashtbl.find_opt raw_reg_prim s.fname with
    | Some tbl -> tbl
    | None ->
        let tbl =
          infer_reg_prims (intern_of intern_cache s insts) lay s insts in
        Hashtbl.add raw_reg_prim s.fname tbl;
        tbl
  in
  let (alloc_sites, release_sites, fresh_sites) =
    sc_site_walk m lay reachable intern_cache raw_reg_prim_of
      returns_owning owning_cache 0 0 0 lay.defined
  in
  profile_mark "site_count";
  let helper_base =
    List.length lay.externs + List.length lay.intrinsics
    + List.length lay.defined in
  let alloc_helper =
    if alloc_sites >= 2 then Some helper_base else None
  in
  let release_helper =
    if release_sites >= 2
    then Some (helper_base + (if alloc_helper <> None then 1 else 0))
    else None
  in
  let fresh_helper =
    if fresh_sites >= 1
    then Some (helper_base
               + (if alloc_helper <> None then 1 else 0)
               + (if release_helper <> None then 1 else 0))
    else None
  in
  let n_helpers =
    (if alloc_helper <> None then 1 else 0)
    + (if release_helper <> None then 1 else 0)
    + (if fresh_helper <> None then 1 else 0)
  in
  if alloc_helper <> None then ignore (register_type [ WI64 ] [ WI64 ]);
  if release_helper <> None then ignore (register_type [ WI64 ] []);
  if fresh_helper <> None then ignore (register_type [ WI64 ] []);
  (* call_indirect types, typed like emission (float params/results);
     reachable functions only (lay.defined is post-DCE, unit 28) *)
  (* unit 154: gate on an actual Call_indirect in the array
     range; type registration order unchanged *)
  em_indirect_walk m lay reachable register_type
    intern_cache raw_reg_prim_of lay.defined;
  profile_mark "indirect_types";
  let types = Array.of_list (List.rev !types) in
  (* unit 17 audit: SA_WASM_AUDIT=1 prints one stderr line with the
     extern import census (total vs reachable-from-roots, entry
     bytes as emitted) for tools/wasm_import_audit.py *)
  (match Sys.getenv_opt "SA_WASM_AUDIT" with
   | None -> ()
   | Some _ ->
       let used = lay.externs (* post-trim: reachable only *) in
       let sum = em_entry_sum type_index_of 0 in
       let dead_defined =
         List.length lay.defined_all - List.length lay.defined
       in
       Printf.eprintf
         "WASM_AUDIT imports=%d used=%d import_bytes=%d used_bytes=%d \
          defined=%d dead_defined=%d\n%!"
         (List.length lay.externs_all) (List.length used)
         (sum lay.externs_all)
         (sum used) (List.length lay.defined_all) dead_defined);
  let out = Buffer.create 4096 in
  Buffer.add_string out "\x00asm\x01\x00\x00\x00";
  (* type section *)
  let sec = Buffer.create 256 in
  vec_len sec (Array.length types);
  em_types_walk sec types 0;
  section out 1 sec;
  (* import section *)
  if lay.externs <> [] then begin
    let sec = Buffer.create 256 in
    vec_len sec (List.length lay.externs);
    em_imports_walk sec type_index_of lay.externs;
    section out 2 sec
  end;
  (* function section *)
  let sec = Buffer.create 256 in
  vec_len sec
    (List.length lay.intrinsics + List.length lay.defined + n_helpers);
  em_func_section_walk sec type_index_of lay.intrinsics;
  em_func_section_walk sec type_index_of lay.defined;
  if alloc_helper <> None then
    uleb_int sec (Hashtbl.find type_index_of ([ WI64 ], [ WI64 ]));
  if release_helper <> None then
    uleb_int sec (Hashtbl.find type_index_of ([ WI64 ], []));
  if fresh_helper <> None then
    uleb_int sec (Hashtbl.find type_index_of ([ WI64 ], []));
  section out 3 sec;
  (* table section: only when lay.has_table (unit 26) *)
  if lay.has_table then begin
    let sec = Buffer.create 32 in
    vec_len sec 1;
    byte sec 0x70 (* funcref *);
    byte sec 0x00 (* limits: min only *);
    uleb_int sec
      (List.length lay.externs + List.length lay.intrinsics
       + List.length lay.defined + n_helpers);
    section out 4 sec
  end;
  (* memory section *)
  let sec = Buffer.create 16 in
  vec_len sec 1;
  byte sec 0x00;
  uleb_int sec lay.memory_pages;
  section out 5 sec;
  (* global section: heap pointer, free-list head *)
  let sec = Buffer.create 32 in
  vec_len sec 2;
  byte sec (wty_byte WI64);
  byte sec 0x01 (* mutable *);
  i64_const sec (Int64.of_int lay.heap_base);
  byte sec 0x0b;
  byte sec (wty_byte WI64);
  byte sec 0x01;
  i64_const sec 0L;
  byte sec 0x0b;
  section out 6 sec;
  (* export section *)
  let sec = Buffer.create 256 in
  let exports = ref [ ("memory", 0x02, 0); ("heap", 0x03, 0) ] in
  if lay.has_table then exports := !exports @ [ ("table", 0x01, 0) ];
  let exports =
    List.rev
      (em_exports_collect reachable lay.func_index !exports
         lay.defined)
  in
  vec_len sec (List.length exports);
  em_exports_walk sec exports;
  section out 7 sec;
  (* element section: only with the table (unit 26) *)
  if lay.has_table then begin
    let sec = Buffer.create 256 in
    vec_len sec 1;
    uleb_int sec 0 (* active, table 0, offset expr *);
    byte sec 0x41;
    (* table index = function index: defined funcs sit after imports *)
    sleb sec
      (Int64.of_int
         (List.length lay.externs + List.length lay.intrinsics));
    byte sec 0x0b;
    vec_len sec (List.length lay.defined);
    em_element_walk sec lay.func_index lay.defined;
    section out 9 sec
  end;
  profile_mark "sections_pre";
  (* code section *)
  let sec = Buffer.create 4096 in
  vec_len sec
    (List.length lay.intrinsics + List.length lay.defined + n_helpers);
  em_code_intrinsics sec lay.func_index lay.intrinsics;
  em_code_defined sec m lay type_index_of returns_owning
    alloc_helper release_helper fresh_helper intern_cache
    lay.defined;
  (match lay.defined with
   | dummy :: _ ->
       if alloc_helper <> None then
         Buffer.add_buffer sec (emit_alloc_helper m lay type_index_of dummy);
       if release_helper <> None then
         Buffer.add_buffer sec (emit_release_helper m lay type_index_of dummy);
       if fresh_helper <> None then
         Buffer.add_buffer sec (emit_fresh_helper m lay type_index_of dummy)
   | [] -> ());
  section out 10 sec;
  profile_mark "code";
  (* data section *)
  let data_segs =
    List.sort (fun (a, _) (b, _) -> compare a b)
      (List.rev
         (em_data_text_segs
            (em_data_const_segs lay.func_index lay.const_addr []
               m.consts)
            lay.texts))
  in
  (* unit 20: merge a segment into the previous one (zero-filling
     the alignment gap) when the gap is smaller than the segment
     header it saves; order preserved, overlaps never merged *)
  let data_segs = em_data_merge [] data_segs in
  (* unit 111c: memory is zero-initialized, so long zero runs
     inside a segment need no bytes: trim leading/trailing
     zeros and split at interior runs longer than the segment
     header they cost (priced 1,649B of >=8B runs in 111a). *)
  let data_segs = em_data_split_all [] data_segs in
  if data_segs <> [] then begin
    let sec = Buffer.create 1024 in
    vec_len sec (List.length data_segs);
    em_data_walk sec data_segs;
    section out 11 sec
  end;
  (match Sys.getenv_opt "SA_WASM_AUDIT" with
   | None -> ()
   | Some _ ->
       let (f, s, be, hd, c, cs, cf) = !loop_audit in
       Printf.eprintf
         "WASM_LOOP_AUDIT funcs=%d segs=%d back_edges=%d headers=%d \
          cand=%d cand_segs=%d cand_fwd=%d\n%!"
         f s be hd c cs cf;
       let (a, r, sf, d, p, e, o, oe, st) = !copy_audit in
       Printf.eprintf
         "WASM_COPY_AUDIT assigns=%d reg_src=%d self=%d dead_dst=%d \
          prod_adj=%d elig=%d other=%d other_elig=%d status=%d\n%!"
         a r sf d p e o oe st;
       Printf.eprintf
         "WASM_PERF_AUDIT alloc_const=%d alloc_reg=%d release=%d \
          release_owning=%d dead_dst=%d single_adj=%d br=%d \
          br_cmp_single=%d if_br=%d call=%d load=%d store=%d \
          ptr_add=%d memop=%d rel_fresh=%d call_defined=%d \
          call_leaf_small=%d mul_const=%d div_const=%d \
          extern_call=%d tail_call_cand=%d store_load_fwd=%d \
          load_load_red=%d select_cand=%d br_const=%d \
          mul_pow2=%d div_pow2=%d cmp_imm_left=%d\n%!"
         perf_audit.(0) perf_audit.(1) perf_audit.(2) perf_audit.(3)
         perf_audit.(4) perf_audit.(5) perf_audit.(6) perf_audit.(7)
         perf_audit.(8) perf_audit.(9) perf_audit.(10) perf_audit.(11)
         perf_audit.(12) perf_audit.(13) perf_audit.(14) perf_audit.(15)
         perf_audit.(16) perf_audit.(17) perf_audit.(18) perf_audit.(19)
         perf_audit.(20) perf_audit.(21) perf_audit.(22) perf_audit.(23)
         perf_audit.(24) perf_audit.(25) perf_audit.(26) perf_audit.(27));
  profile_mark "data";
  if profile_on then begin
    Printf.eprintf
      "PROFILE fn_phases expand=%.1f fallible=%.1f analyses=%.1f \
       uses=%.1f units=%.1f whole=%.1f emit=%.1f peephole=%.1f ms\n%!"
      ((profile_acc.(8) +. profile_acc.(9)) *. 1000.0) (profile_acc.(1) *. 1000.0)
      ((profile_acc.(10) +. profile_acc.(11) +. profile_acc.(12)
        +. profile_acc.(13) +. profile_acc.(14)) *. 1000.0)
      (profile_acc.(3) *. 1000.0)
      (profile_acc.(4) *. 1000.0) (profile_acc.(5) *. 1000.0)
      (profile_acc.(6) *. 1000.0) (profile_acc.(7) *. 1000.0);
    Printf.eprintf
      "PROFILE sub expand_inline=%.1f rewrite_copies=%.1f seg=%.1f \
       prims=%.1f collect=%.1f owning=%.1f defscan=%.1f \
       peep_decode=%.1f peep_mid=%.1f peep_emit=%.1f ms\n%!"
      (profile_acc.(8) *. 1000.0) (profile_acc.(9) *. 1000.0)
      (profile_acc.(10) *. 1000.0) (profile_acc.(11) *. 1000.0)
      (profile_acc.(12) *. 1000.0) (profile_acc.(13) *. 1000.0)
      (profile_acc.(14) *. 1000.0) (profile_acc.(15) *. 1000.0)
      (profile_acc.(16) *. 1000.0) (profile_acc.(17) *. 1000.0);
    Printf.eprintf
      "PROFILE counts rewrite_passes=%d peephole_bodies=%d \
       peephole_bytes=%d peephole_once=%d owning_calls=%d \
       owning_ms=%.1f whole_fail=%d site_fns=%d site_needed=%d \
       expand_fns=%d expand_sites=%d expand_callee_insts=%d\n%!"
      profile_cnt.(0) profile_cnt.(1) profile_cnt.(2) profile_cnt.(3)
      profile_cnt.(4) (profile_acc.(18) *. 1000.0) profile_cnt.(5)
      profile_cnt.(6) profile_cnt.(7) profile_cnt.(8) profile_cnt.(9)
      profile_cnt.(10);
    Printf.eprintf
      "PROFILE sub2 owning_scan=%.1f owning_fix=%.1f escaped=%.1f fresh=%.1f ms\n%!"
      (profile_acc.(19) *. 1000.0) (profile_acc.(20) *. 1000.0)
      (profile_acc.(21) *. 1000.0) (profile_acc.(22) *. 1000.0)
  end;
  Buffer.contents out
