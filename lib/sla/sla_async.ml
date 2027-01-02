(* BA async: true-suspension async/await, modelled on the
   original Zig SLA semantics (sa_plugin_sla 0679f0f, read as
   text only):

   - [async fn f(...) -> T] does not run its body at the call;
     the call constructs a future state machine.  Polling runs
     the body until it awaits a pending future (suspend,
     poll = false) or completes (poll = true).  Awaiting a
     ready future does not suspend.
   - [future::ready(v)] is ready on the first poll,
     [future::pending::<T>()] never becomes ready, and
     [future::defer_ready(v)] is pending on its first poll and
     ready on the second (so N sequential defer_ready awaits
     complete on poll N+1).
   - [future::join2] completes when both children are ready
     (polling both each time); [future::select2] completes
     with the first ready side (left polled first).
   - [task::new/poll/is_ready/state/result]: [task::poll]
     returns true only on the poll that transitions the task
     to ready; later polls return false and keep the result.
   - [executor::new/poll_one/poll_ready_count] over an array
     or [Vec<Task<T>>] of tasks.
   - [poll::ready/pending/is_ready/is_pending/value].
   - [.await] (or prefix [await]) inside an [async fn]
     suspends; in a sync function it block-on polls to
     completion (the original's sync await).
   - BE: [delay_ms(ms)] is a timer future (element [i32],
     value 0): construction stamps the deadline
     (monotonic [sa_time_instant_ns] + ms), polls before the
     deadline are pending, the first poll at/after it is
     ready -- so [select2] over two delays picks the earlier
     deadline and a task-driven delay completes only after
     real time passes (original
     test_unit_async_await_loop_future).
   - BE: [thread_sleep(Duration::from_millis(n))] and
     [thread::sleep(Duration::from_millis(n))] block the
     calling thread ([sa_time_sleep_ms]); inside an async fn
     the sleep runs in the poll segment that reaches it
     (original block_on_direct / rosetta 09 shape).
   - BE: [vec(f1, f2, ...)] builds a [Vec<future<T>>] queue
     and [queue.pop()] yields [Option<future<T>>], so the
     original [while let Some(task) = queue.pop()] drain
     (parser-desugared to a match loop) block-on awaits each
     future in LIFO order.

   Implementation: a whole-program AST transform run before
   monomorphization.  Every future is the runtime struct
   [__SlaFut] (kind/stage/value, 16 scalar state slots, two
   child-future vectors).  Each async function becomes a
   constructor (capturing parameters into slots/child slots)
   plus one poll segment function per suspension point; the
   segment graph is the state machine, [stage] is the resume
   segment id, and locals live in slots across suspension.
   Two interleaved tasks of one async fn hold independent
   [__SlaFut] values, so their state cannot interfere.

   BT tail (async/Rc): Pin/waker/Box block_on surface
   ([stack_alloc]/[PIN_MUT_NEW]/[PIN_MUT_GET_MUT]/
   [FUTURE_READY_POLL_STATE]/[POLL_IS_READY]/[POLL_VALUE]/
   [PTR_NULL]/[RAW_WAKER_NEW]/[WAKER_FROM_RAW]/
   [CONTEXT_FROM_WAKER]/[THREAD_SLEEP_MS], [Box::new(future)]
   + [*boxed]); generic [async fn] monomorphized per call
   site; Rc/Arc/Weak/Box parameters and locals carried in
   scalar slots across await and dropped on completion;
   [Rc<dyn Trait>]/[Box<dyn Trait>]/[&dyn Trait] dispatch
   over a generated fat pointer; [thread::spawn(^|| ...)]
   on a real OS thread (sa_thr_create) with
   [Arc<Mutex<T>>] lock guards.
   - face4 go/Chan/select (original goroutine syntax):
     [go f(args)] / [go supervised f(args)] spawn a sync
     fn on a real OS thread (the BT [sa_thr_create]
     intrinsic) and yield a [u64] task handle joined by
     [sa_task_join(h)]; spawning an [async fn] is rejected
     (original R1).  [Chan<T>] is a blocking channel over
     a generated state block (mutex + 64-slot ring of
     16-byte payload words, cap 0 = rendezvous): [send]
     blocks while full, [recv] blocks while empty and
     reports [(value, closed)] once closed and drained,
     send-on-closed traps 1 and close-of-closed traps 4
     (original trap codes).  [select] tries arms in
     written order (recv ready = value or closed, send
     ready = room / waiting receiver), then [default],
     then [timeout(ns)]; with neither it blocks.  Inside
     an [async fn] only the non-blocking select-with-
     default form is legal (original R2).  [monitor(h)]
     yields a [Chan<(u64, i32)>] delivering [(h, 0)] on
     exit; [sched_block_on_timeout(fut, ms)] block-on
     polls; [done_new/done_signal/is_done] is the ctx
     done-channel shape.  The backend [sa_chan_*] /
     [sa_task_spawn] synchronous model cannot express
     blocking rendezvous, so the frontend owns this
     runtime; supervised traps are held in the task
     (join status 100, [sa_task_trap_info] code/message
     readback consuming the handle, monitor delivering
     the trap code): a [panic]/chan trap in a supervised
     worker records into the TLS-armed task and exits the
     thread instead of panicking the process.  Traps
     emitted directly by lowering (bounds, division) are
     not captured and still panic.  Subset (loud errors
   outside it): future element types are
   integer/bool/void (plus the join2 pair / select2 either
   results); async parameters and locals that live across an
   await are scalar or future-typed (at most 16 scalar slots
   and 2 child futures); awaits appear in statement position
   after hoisting out of plain expressions (not in loop/if
   conditions, short-circuit operands, closures or macros). *)

open Sla_ast

let err span msg = Sla_error.error span ("async: " ^ msg)

let dummy = Sla_error.dummy_span
let expr ?(span = dummy) edesc = { edesc; espan = span }
let stmt ?(span = dummy) sdesc = { sdesc; sspan = span }
let ident ?span name = expr ?span (Ident name)
let int_lit ?span n = expr ?span (Int_lit (string_of_int n, None))
let bool_lit ?span b = expr ?span (Bool_lit b)
let i64_ty = Prim Sa_types.I64
let bool_ty = Prim Sa_types.I1
let fut_struct_ty = Struct_ty "__SlaFut"
let task_struct_ty = Struct_ty "__SlaTask"

let is_int_prim = function
  | Sa_types.I8 | Sa_types.I16 | Sa_types.I32 | Sa_types.I64
  | Sa_types.U8 | Sa_types.U16 | Sa_types.U32 | Sa_types.U64 -> true
  | _ -> false

(* Element type of a future: scalar prim, void, or the
   join2/select2 result structs. *)
let check_elem span = function
  | Prim p when is_int_prim p || p = Sa_types.I1 || p = Sa_types.Void -> ()
  | Struct_ty ("__SlaPair" | "__SlaEither") -> ()
  | Rc_ty (_, elem) | Box_ty elem ->
      (* BT: a handle element rides the value slot as its
         alloc base; ownership transfers to the awaiter. *)
      (match elem with
       | Prim p when is_int_prim p || p = Sa_types.I1 -> ()
       | Struct_ty _ -> ()
       | _ ->
           err span
             "future element handle payload is not in the \
              async subset")
  | _ ->
      err span
        "future element type is not in the async subset \
         (integer/bool/void futures only)"

let is_dyn_struct = function
  | Struct_ty name ->
      String.length name > 8 && String.sub name 0 8 = "__BtDyn_"
  | _ -> false

let dyn_trait_of = function
  | Struct_ty name when is_dyn_struct (Struct_ty name) ->
      String.sub name 8 (String.length name - 8)
  | _ -> ""

(* slabob r7e: Mutex<T>/guard struct names mangle the
   (rewritten) element type, so distinct non-scalar elements
   (tuple/Vec/String/Result/struct payloads) never share the
   old "__BtMutex_other" shape.  The registry lets
   [vty_of_ty] recover the element from a generated struct
   name; it is reset per program transform with
   [pair_structs].  The naming functions themselves live in
   the [rewrite_ty] recursion group below. *)
let mutex_elem_registry : (string * ty) list ref = ref []

(* shardL: a Condvar type annotation alone (no construction
   in this program) still needs the __BtCondvar decl. *)
let bt_condvar_seen = ref false

(* face4: generated pair structs for tuple types
   [(A, B)] (fields ["0"]/["1"]); registered by
   [rewrite_ty], reset per program transform.  slabob P0-C
   generalises the registry to n-ary tuples [(A, B, C)] and
   to fixed arrays in element position ([Vec<[T; n]>],
   [&[[T; n]]]): both become a generated struct with numeric
   fields ["0"]..["n-1"], so element index/field access,
   push of an array/tuple literal (converted in
   monomorphization) and destructuring share one shape.
   A standalone [[T; n]] variable/field stays a fixed array. *)
let pair_structs : (string * (string * ty) list) list ref = ref []

let pair_struct_name a b =
  "__SlaPair2_" ^ ty_mangle a ^ "_" ^ ty_mangle b

let tuple_struct_name tys =
  match tys with
  | [ a; b ] -> pair_struct_name a b
  | _ ->
      Printf.sprintf "__SlaTuple%d_%s" (List.length tys)
        (String.concat "_" (List.map ty_mangle tys))

let register_numeric_struct name fields =
  if not (List.mem_assoc name !pair_structs) then
    pair_structs := (name, fields) :: !pair_structs;
  Struct_ty name

let tuple_struct_ty tys =
  register_numeric_struct (tuple_struct_name tys)
    (List.mapi (fun i t -> (string_of_int i, t)) tys)

let arr_struct_ty elem n =
  register_numeric_struct
    (Printf.sprintf "__SlaArr%d_%s" n (ty_mangle elem))
    (List.init n (fun i -> (string_of_int i, elem)))

(* slabob r8c GHA fix round 3: type aliases whose RHS fully
   resolves to declared types expand in [rewrite_ty], like
   monomorphization already expands them.  Without this a
   [&Mutex<Film>] parameter (bob's film tuple alias) named
   [__BtMutex_Film] while the [Mutex::new((..))] construction
   inferred the tuple element and named the tuple mutex, so
   passing the construction to the parameter mismatched.
   An alias over undeclared (cross-module opaque) names
   keeps its written form (the r8a rule).  Registries are
   reset per program transform with [pair_structs]. *)
let type_aliases : (string * string list * ty) list ref = ref []
let declared_ty_names : string list ref = ref []
let struct_enum_names : string list ref = ref []
let alias_expand_depth = ref 0

let rec alias_rhs_declared = function
  | Prim _ | Raw_ptr | Map_ty _ | Set_ty _ | Ty_var _ -> true
  | Struct_ty n | Enum_ty n -> List.mem n !declared_ty_names
  | Generic_ty (n, args) ->
      (List.mem n
         [ "Option"; "Result"; "__SlaTuple"; "Mutex"; "Chan" ]
       || List.mem n !declared_ty_names)
      && List.for_all alias_rhs_declared args
  | Vec_ty t | Iter_ty t | Slice_ty t | Ref_ty t
  | Mut_ref_ty t | Box_ty t | Refcell_ty t | Future_ty t
  | Task_ty t | Rc_ty (_, t) | Array_ty (t, _) ->
      alias_rhs_declared t
  | Closure_ty (ps, r) ->
      List.for_all alias_rhs_declared ps && alias_rhs_declared r

let rec subst_ty_vars subst = function
  | Ty_var n -> (
      match List.assoc_opt n subst with
      | Some t -> t
      | None -> Ty_var n)
  | Array_ty (t, n) -> Array_ty (subst_ty_vars subst t, n)
  | Vec_ty t -> Vec_ty (subst_ty_vars subst t)
  | Iter_ty t -> Iter_ty (subst_ty_vars subst t)
  | Slice_ty t -> Slice_ty (subst_ty_vars subst t)
  | Ref_ty t -> Ref_ty (subst_ty_vars subst t)
  | Mut_ref_ty t -> Mut_ref_ty (subst_ty_vars subst t)
  | Box_ty t -> Box_ty (subst_ty_vars subst t)
  | Refcell_ty t -> Refcell_ty (subst_ty_vars subst t)
  | Future_ty t -> Future_ty (subst_ty_vars subst t)
  | Task_ty t -> Task_ty (subst_ty_vars subst t)
  | Rc_ty (k, t) -> Rc_ty (k, subst_ty_vars subst t)
  | Generic_ty (n, args) ->
      Generic_ty (n, List.map (subst_ty_vars subst) args)
  | Closure_ty (ps, r) ->
      Closure_ty
        (List.map (subst_ty_vars subst) ps, subst_ty_vars subst r)
  | ty -> ty

(* The unrewritten expansion of an alias application, or
   [None] when the name is not an expandable alias (unknown,
   opaque RHS, or a recursive expansion past the cap).
   Lifetime parameters carry no type argument (the parser
   drops them), so a shorter argument list still expands
   when the remaining parameters are lifetimes. *)
let expand_alias_ty name args : ty option =
  if List.mem name !struct_enum_names then None
  else
  match
    List.find_opt (fun (n, _, _) -> n = name) !type_aliases
  with
  | Some (_, tparams, rhs)
    when alias_rhs_declared rhs && !alias_expand_depth < 32 ->
      let rec pair ps args =
        match (ps, args) with
        | [], [] -> Some []
        | p :: ps, a :: args -> (
            match pair ps args with
            | Some rest -> Some ((p, a) :: rest)
            | None -> None)
        | p :: ps, [] ->
            if String.length p > 0 && p.[0] = '\'' then
              pair ps []
            else None
        | [], _ :: _ -> None
      in
      (match pair tparams args with
       | Some subst -> Some (subst_ty_vars subst rhs)
       | None -> None)
  | _ -> None

let rec mutex_struct_name elem =
  let elem = rewrite_ty elem in
  let name =
    match elem with
    | Prim p -> "__BtMutex_" ^ Sa_types.prim_type_name p
    | ty -> "__BtMutex_" ^ ty_mangle ty
  in
  if not (List.mem_assoc name !mutex_elem_registry) then
    mutex_elem_registry := (name, elem) :: !mutex_elem_registry;
  name

and mutex_payload_name elem =
  "__BtMutexPayload_" ^ ty_mangle (rewrite_ty elem)

and guard_struct_name elem =
  let elem = rewrite_ty elem in
  let name =
    match elem with
    | Prim p -> "__BtGuard_" ^ Sa_types.prim_type_name p
    | ty -> "__BtGuard_" ^ ty_mangle ty
  in
  if not (List.mem_assoc name !mutex_elem_registry) then
    mutex_elem_registry := (name, elem) :: !mutex_elem_registry;
  name

and rewrite_ty = function
  | Generic_ty ("Chan", [ _elem ]) -> Prim Sa_types.U64
  | Generic_ty ("__SlaTuple", tys) ->
      tuple_struct_ty (List.map rewrite_ty tys)
  | Future_ty elem -> check_elem dummy elem; fut_struct_ty
  | Task_ty elem -> check_elem dummy elem; task_struct_ty
  | Vec_ty (Array_ty (elem, n)) ->
      Vec_ty (arr_struct_ty (rewrite_ty elem) n)
  | Vec_ty elem -> Vec_ty (rewrite_ty elem)
  | Array_ty (elem, n) -> Array_ty (rewrite_ty elem, n)
  | Box_ty elem when is_dyn_struct elem ->
      (* BT: [Box<dyn T>] shares the Rc<dyn T> fat-pointer
         representation (drop decrements the count; the
         concrete payload behind [data] is not dropped). *)
      Rc_ty (Rc, elem)
  | Box_ty (Array_ty (elem, n)) ->
      Box_ty (arr_struct_ty (rewrite_ty elem) n)
  | Box_ty elem -> Box_ty (rewrite_ty elem)
  | Rc_ty (kind, Array_ty (elem, n)) ->
      Rc_ty (kind, arr_struct_ty (rewrite_ty elem) n)
  | Rc_ty (kind, elem) -> Rc_ty (kind, rewrite_ty elem)
  | Refcell_ty (Array_ty (elem, n)) ->
      Refcell_ty (arr_struct_ty (rewrite_ty elem) n)
  | Refcell_ty elem -> Refcell_ty (rewrite_ty elem)
  | Slice_ty (Array_ty (elem, n)) ->
      Slice_ty (arr_struct_ty (rewrite_ty elem) n)
  | Slice_ty elem -> Slice_ty (rewrite_ty elem)
  | Mut_ref_ty (Slice_ty (Array_ty (elem, n))) ->
      Mut_ref_ty (Slice_ty (arr_struct_ty (rewrite_ty elem) n))
  | Mut_ref_ty elem -> Mut_ref_ty (rewrite_ty elem)
  | Ref_ty elem when is_dyn_struct elem -> elem
  | Ref_ty elem -> Ref_ty (rewrite_ty elem)
  | Iter_ty elem -> Iter_ty (rewrite_ty elem)
  | Generic_ty ("Mutex", [ elem ]) ->
      Struct_ty (mutex_struct_name (rewrite_ty elem))
  | Generic_ty (("Condvar" | "std::sync::Condvar"), _) ->
      bt_condvar_seen := true;
      Struct_ty "__BtCondvar"
  | Generic_ty (("JoinHandle" | "std::thread::JoinHandle"), _) ->
      i64_ty
  | Struct_ty ("Condvar" | "std::sync::Condvar") ->
      bt_condvar_seen := true;
      Struct_ty "__BtCondvar"
  | Struct_ty ("JoinHandle" | "std::thread::JoinHandle") -> i64_ty
  | Struct_ty name -> (
      match expand_alias_ty name [] with
      | Some rhs ->
          incr alias_expand_depth;
          let r =
            try rewrite_ty rhs
            with e ->
              decr alias_expand_depth;
              raise e
          in
          decr alias_expand_depth;
          r
      | None -> Struct_ty name)
  | Generic_ty (name, args)
    when expand_alias_ty name args <> None -> (
      match expand_alias_ty name args with
      | Some rhs ->
          incr alias_expand_depth;
          let r =
            try rewrite_ty rhs
            with e ->
              decr alias_expand_depth;
              raise e
          in
          decr alias_expand_depth;
          r
      | None -> assert false)
  | Generic_ty (name, args) ->
      Generic_ty
        ( name,
          List.map
            (function
             | Array_ty (elem, n) -> arr_struct_ty (rewrite_ty elem) n
             | t -> rewrite_ty t)
            args )
  | Closure_ty (params, ret) ->
      Closure_ty (List.map rewrite_ty params, rewrite_ty ret)
  | ty -> ty

(* Value classification for the transform's light typing. *)
type vty =
  | VScalar of ty
  | VFut of ty (* element type *)
  | VTask of ty
  | VPair
  | VEither
  | VPoll of ty
  | VExec
  | VVecFut of ty (* Vec<future<elem>> queue (BE) *)
  | VOptFut of ty (* Option<future<elem>> (BE) *)
  | VPinned of ty (* BT: Pin<&mut future<elem>> slot *)
  | VBoxFut of ty (* BT: Box<future<elem>> (value itself) *)
  | VDyn of string (* BT: dyn Trait fat pointer *)
  | VMutex of ty (* BT: Mutex<elem> *)
  | VGuard of ty (* BT: Mutex guard *)
  | VTryGuard of ty (* slabob r7e: Result<guard, _> of try_lock *)
  | VMutexRef of ty
      (* slabob r7e: [&Mutex<T>] parameter (the parser splits
         the reference into [pref], so the binding records it;
         [into_inner] through it rejects loudly) *)
  | VJoin (* BT: thread JoinHandle *)
  | VCondvar (* shardL: std::sync::Condvar *)
  | VChan of ty (* face4: Chan<payload> handle *)
  | VChanRecv of ty (* face4: (payload, closed) pair *)
  | VGoHandle (* face4: go task handle *)
  | VOther of ty

let rec vty_of_ty = function
  | Future_ty elem -> VFut elem
  | Task_ty elem -> VTask elem
  | Vec_ty (Future_ty elem) -> VVecFut elem
  | Vec_ty (Struct_ty "__SlaFut") -> VVecFut i64_ty
  | Generic_ty ("Option", [ Future_ty elem ]) -> VOptFut elem
  | Generic_ty ("Option", [ Struct_ty "__SlaFut" ]) -> VOptFut i64_ty
  | Struct_ty "__SlaPair" -> VPair
  | Struct_ty "__SlaEither" -> VEither
  | Struct_ty "__SlaFut" -> VFut i64_ty
  | Struct_ty "__SlaTask" -> VTask i64_ty
  | Struct_ty "__SlaExec" -> VExec
  | Struct_ty "__SlaPoll" -> VPoll i64_ty
  | Struct_ty name when is_dyn_struct (Struct_ty name) ->
      VDyn (dyn_trait_of (Struct_ty name))
  | Ref_ty elem when is_dyn_struct elem -> VDyn (dyn_trait_of elem)
  | Generic_ty ("Chan", [ elem ]) -> VChan elem
  | Generic_ty ("__SlaTuple", tys) ->
      VOther (tuple_struct_ty (List.map rewrite_ty tys))
  | Generic_ty ("Mutex", [ elem ]) -> VMutex elem
  | Generic_ty (("Condvar" | "std::sync::Condvar"), _) -> VCondvar
  | Struct_ty ("Condvar" | "std::sync::Condvar" | "__BtCondvar") ->
      VCondvar
  | Generic_ty (("JoinHandle" | "std::thread::JoinHandle"), _) ->
      VJoin
  | Struct_ty name
    when String.length name > 10
         && String.sub name 0 10 = "__BtMutex_" ->
      VMutex
        (match List.assoc_opt name !mutex_elem_registry with
         | Some elem -> elem
         | None -> (
             match String.sub name 10 (String.length name - 10) with
             | "i32" -> Prim Sa_types.I32
             | "u64" -> Prim Sa_types.U64
             | "u32" -> Prim Sa_types.U32
             | _ -> i64_ty))
  | Struct_ty name
    when String.length name > 10
         && String.sub name 0 10 = "__BtGuard_" ->
      VGuard
        (match List.assoc_opt name !mutex_elem_registry with
         | Some elem -> elem
         | None -> (
             match String.sub name 10 (String.length name - 10) with
             | "i32" -> Prim Sa_types.I32
             | "u64" -> Prim Sa_types.U64
             | "u32" -> Prim Sa_types.U32
             | _ -> i64_ty))
  (* Alias to a modelled type classifies like the expansion
     (bob cli [type Files<'a> = Mutex<(..)>]: a match binder
     or parameter of type [&Files] must lock like
     [&Mutex<(..)>], not fall to [VOther] and lose the guard
     payload type at [g.0]). *)
  | Struct_ty name when expand_alias_ty name [] <> None -> (
      match expand_alias_ty name [] with
      | Some rhs ->
          incr alias_expand_depth;
          let r =
            try vty_of_ty rhs
            with e ->
              decr alias_expand_depth;
              raise e
          in
          decr alias_expand_depth;
          r
      | None -> VOther (Struct_ty name))
  | Generic_ty (name, args) when expand_alias_ty name args <> None -> (
      match expand_alias_ty name args with
      | Some rhs ->
          incr alias_expand_depth;
          let r =
            try vty_of_ty rhs
            with e ->
              decr alias_expand_depth;
              raise e
          in
          decr alias_expand_depth;
          r
      | None -> VOther (Generic_ty (name, args)))
  | Ref_ty inner -> (
      match vty_of_ty inner with
      | VMutex elem -> VMutexRef elem
      | _ -> VOther (Ref_ty inner))
  | Mut_ref_ty inner -> (
      match vty_of_ty inner with
      | VMutex elem -> VMutexRef elem
      | _ -> VOther (Mut_ref_ty inner))
  | Prim _ as ty -> VScalar ty
  | ty -> VOther ty

let ty_of_vty = function
  | VScalar ty -> ty
  | VFut _ -> fut_struct_ty
  | VTask _ -> task_struct_ty
  | VPair -> Struct_ty "__SlaPair"
  | VEither -> Struct_ty "__SlaEither"
  | VPoll _ -> Struct_ty "__SlaPoll"
  | VExec -> Struct_ty "__SlaExec"
  | VVecFut _ -> Vec_ty fut_struct_ty
  | VOptFut _ -> Generic_ty ("Option", [ fut_struct_ty ])
  | VPinned _ | VBoxFut _ -> fut_struct_ty
  | VDyn t -> Struct_ty ("__BtDyn_" ^ t)
  | VMutex elem -> Struct_ty (mutex_struct_name elem)
  | VMutexRef elem -> Ref_ty (Struct_ty (mutex_struct_name elem))
  | VGuard elem -> Struct_ty (guard_struct_name elem)
  | VTryGuard elem ->
      Generic_ty
        ("Result", [ Struct_ty (guard_struct_name elem); i64_ty ])
  | VJoin -> i64_ty
  | VCondvar -> Struct_ty "__BtCondvar"
  | VChan _ -> Prim Sa_types.U64
  | VChanRecv elem ->
      Struct_ty ("__SlaChanRecv_" ^ ty_mangle (rewrite_ty elem))
  | VGoHandle -> Prim Sa_types.U64
  | VOther ty -> ty

(* rt2sa shardB: top-level [static] items of the program
   being transformed, name -> classification of the declared
   type.  A static reference is not a local binding (no slot,
   no capture), so [rw_expr]/[infer_ty] fall back to this
   table when the name is not in [env]: that is what lets
   [STORE.lock()] classify as [VMutex _] and rewrite to the
   guard shape, exactly like a let-bound Mutex.  Reset per
   program transform in [transform_program]. *)
let static_vtys : (string * vty) list ref = ref []

(* slabob r7e payload place: the element rides in a
   generated holder struct behind [Rc::into_raw] in the
   [data] word (Box<T> aggregate payloads are a later
   lowering slice, Rc<holder> is modelled), so every guard
   access is the [v] field of the dereferenced holder.
   Each access re-reads the [data] word, so the Rc cast
   consumes only that copy. *)
let mutex_payload_place span elem base =
  expr ~span
    (Field
       ( expr ~span
           (Deref
              (expr ~span
                 (Cast
                    ( expr ~span (Field (base, "data")),
                      Rc_ty (Rc, Struct_ty (mutex_payload_name elem))
                    )))),
         "v" ))

(* Cast an i64 slot/value to [ty] (bool is 0/1 in slots). *)
let of_i64 span ty e =
  match ty with
  | Prim Sa_types.I1 -> expr ~span (Binary (Ne, e, int_lit ~span 0))
  | Prim Sa_types.Void -> int_lit ~span 0
  | Prim Sa_types.I64 -> e
  | Prim _ -> expr ~span (Cast (e, ty))
  | Rc_ty _ | Box_ty _ | Refcell_ty _ -> expr ~span (Cast (e, ty))
  | _ -> e

let to_i64 span ty e =
  match ty with
  | Prim Sa_types.I1 ->
      expr ~span
        (If_expr
           ( e,
             { stmts = []; tail = Some (int_lit ~span 1) },
             Some { stmts = []; tail = Some (int_lit ~span 0) } ))
  | Prim Sa_types.Void -> int_lit ~span 0
  | Prim Sa_types.I64 -> e
  | Prim _ -> expr ~span (Cast (e, i64_ty))
  | Rc_ty _ | Box_ty _ | Refcell_ty _ ->
      expr ~span (Cast (e, i64_ty))
  | _ -> e

let slot_name i = Printf.sprintf "s%d" i
let n_slots = 16

(* A future struct literal with the given kind/stage/value and
   child expressions (already rewritten). *)
let fut_lit span ~kind ~stage ~value ~slots ~child ~child2 =
  let slot_fields =
    List.init n_slots (fun i ->
        ( slot_name i,
          match List.assoc_opt i slots with
          | Some e -> e
          | None -> int_lit ~span 0 ))
  in
  let child_field = function
    | Some e -> expr ~span (Call ("__sla_fut_vec1", [ e ]))
    | None ->
        expr ~span
          (Assoc_call ("Vec", "new", []))
  in
  expr ~span
    (Struct_lit
       ( "__SlaFut",
         [ ("kind", int_lit ~span kind); ("stage", int_lit ~span stage);
           ("value", value) ]
         @ slot_fields
         @ [ ("child", child_field child);
             ("child2", child_field child2) ],
         None ))

type fn_info = {
  async_ret : ty option; (* Some elem = async fn *)
  sync_ret : vty;
  kind_id : int;
}

(* Binding identity is also used for lexical loop-exit guard cleanup. *)
type loc =
  | LSlot of int (* scalar slot *)
  | LChild of int (* 0 = child, 1 = child2 *)
  | LPair of int * int (* two scalar slots *)
  | LStruct of (string * int * ty) list
      (* struct local with scalar fields in slots *)
  | LPlain (* sync context: a plain local *)
  | LGuardAlias
      (* An alias never owns the original guard's unlock. *)

type binding = { bname : string; bvty : vty; bloc : loc }

type ctx = {
  fns : (string, fn_info) Hashtbl.t;
  methods : (string * string, fn_info) Hashtbl.t;
  structs : (string, (string * ty) list) Hashtbl.t;
  enums : (string, enum_decl) Hashtbl.t;
  mutable fresh : int;
  (* BT: trait name -> (method, params, ret) signatures *)
  traits :
    (string, (string * param list * ty * string) list) Hashtbl.t;
      (* method name, params, return, declaring trait (Z1
         supertrait origin for dyn dispatch) *)
  (* BT: (trait, concrete type) -> dispatch tag (1-based) *)
  dyn_tags : (string * string, int) Hashtbl.t;
  mutable dyn_tag_counter : (string, int) Hashtbl.t;
  (* BT: generated decls (spawn entries/arg structs) *)
  mutable bt_decls : decl list;
  mutable bt_condvar_used : bool;
  mutable bt_thread_used : bool;
  mutable bt_mutex_elems : ty list;
  mutable bt_mutex_hint : ty option;
  (* slabob r7f: cross-use-site field type hints for a
     let-bound [Mutex::new((.., Vec::new(), ..))] /
     [[(..), (..)].map(Mutex::new)] whose tuple fields are
     not inferable at the construction site; computed by
     scanning the rest of the enclosing block for guard
     assignments ([job.3 = split(..)]) and pushes, keyed by
     tuple field index.  Set only while rewriting that
     let's initializer. *)
  mutable bt_mutex_field_hints : (int * ty) list;
  mutable bt_dyn_used : string list;
  (* Z1 supertraits: trait -> direct supertraits, and the
     (sub, super) dyn upcast pairs used in this program *)
  trait_supers : (string, string list) Hashtbl.t;
  mutable bt_dyn_upcasts : (string * string) list;
  (* face4 go/Chan/select *)
  fn_sigs : (string, param list * ty * bool * bool) Hashtbl.t;
  (* RattleDemos 100: (receiver type, method) -> (params,
     is_async), so a method call coerces concrete arguments
     against [&dyn Trait] / [impl Trait] parameters exactly
     like a free-fn call ([fn_sigs] above). *)
  method_sigs : (string * string, param list * bool) Hashtbl.t;
  (* RattleDemos 101: the sync fn/method currently being
     rewritten returns [impl Trait] / [dyn Trait] (by value,
     [Some (trait, false)]) or [&dyn Trait] (compat-only
     heap-copy downgrade, [Some (trait, true)]); its tail
     and [return] values coerce to the fat pointer.
     [ret_tail_armed] is consumed by the function body's
     own block so a nested block tail (a let initializer, a
     branch value) never coerces.  Cleared inside closures
     and async bodies. *)
  mutable cur_ret_dyn : (string * bool) option;
  mutable ret_tail_armed : bool;
  (* Nearest-loop entry bindings: only guards born inside it die on
     break/continue; pre-existing guards remain locked. *)
  mutable loop_guard_envs : binding list list;
  mutable chan_payloads : ty list;
  mutable chan_hint : ty option;
  mutable go_chan_used : bool;
  (* Z2 supervised trap: the program spawns a supervised
     task, so [panic] calls rewrite to the trap-or-panic
     form (see [__sla_trap_or_panic] in the runtime). *)
  supervised_used : bool;
}

let fresh ctx prefix =
  let n = ctx.fresh in
  ctx.fresh <- n + 1;
  Printf.sprintf "__ba_%s%d" prefix n

(* ---- face4 go/Chan/select helpers ---- *)

let chan_slot_name elem =
  "__SlaChanSlot_" ^ ty_mangle (rewrite_ty elem)

let chan_recv_name elem =
  "__SlaChanRecv_" ^ ty_mangle (rewrite_ty elem)

(* Payload word size: the runtime slot is 16 bytes (the
   original fixed slot).  [None] = outside the subset. *)
let rec chan_payload_size ctx span ty =
  match ty with
  | Prim Sa_types.Ptr -> 16 (* String: ptr + len *)
  | Prim _ -> 8
  | Raw_ptr -> 8
  | Generic_ty ("Chan", [ _ ]) -> 8
  | Box_ty _ | Rc_ty _ | Refcell_ty _ -> 8
  | Generic_ty ("__SlaTuple", tys) ->
      List.fold_left
        (fun acc t -> acc + chan_payload_size ctx span t)
        0 tys
  | Struct_ty name -> (
      match Hashtbl.find_opt ctx.structs name with
      | Some fields ->
          List.fold_left
            (fun acc (_, fty) -> acc + chan_payload_size ctx span fty)
            0 fields
      | None ->
          err span
            (Printf.sprintf
               "Chan payload struct %s is not declared" name))
  | _ ->
      err span
        "Chan payload type is not in the go/Chan subset \
         (scalar/bool/String/Chan/handle, a struct of \
         those totalling at most 16 bytes, or a pair)"

let register_chan_payload ctx span elem =
  let size = chan_payload_size ctx span elem in
  if size > 16 then
    err span
      "Chan payload exceeds the 16-byte runtime slot in \
       the go/Chan subset";
  ctx.go_chan_used <- true;
  if not (List.mem elem ctx.chan_payloads) then
    ctx.chan_payloads <- elem :: ctx.chan_payloads;
  size

let rec chan_zero_expr ctx span ty =
  match ty with
  | Prim Sa_types.I1 -> bool_lit ~span false
  | Prim Sa_types.Ptr ->
      expr ~span (Call ("format", [ expr ~span (String_lit "") ]))
  | Prim Sa_types.F64 | Prim Sa_types.F32 ->
      expr ~span (Float_lit (0.0, None))
  | Prim _ -> int_lit ~span 0
  | Raw_ptr -> expr ~span (Cast (int_lit ~span 0, Raw_ptr))
  | Generic_ty ("Chan", [ _ ]) -> int_lit ~span 0
  | Box_ty _ | Rc_ty _ | Refcell_ty _ ->
      expr ~span (Cast (int_lit ~span 0, rewrite_ty ty))
  | Generic_ty ("__SlaTuple", tys) ->
      let tys' = List.map rewrite_ty tys in
      ignore (tuple_struct_ty tys');
      expr ~span
        (Struct_lit
           ( tuple_struct_name tys',
             List.mapi
               (fun i t -> (string_of_int i, chan_zero_expr ctx span t))
               tys,
             None ))
  | Struct_ty name -> (
      match Hashtbl.find_opt ctx.structs name with
      | Some fields ->
          expr ~span
            (Struct_lit
               ( name,
                 List.map
                   (fun (fname, fty) ->
                      (fname, chan_zero_expr ctx span fty))
                   fields,
                 None ))
      | None -> int_lit ~span 0)
  | _ -> int_lit ~span 0

(* Pack a payload value into two runtime words through a
   generated slot struct (16-byte copy); [pre] binds the
   slot and the words, the slot value is forgotten so its
   drop cannot release the transferred payload. *)
let chan_pack ctx span elem value' =
  ignore (register_chan_payload ctx span elem);
  let value' =
    match (elem, value'.edesc) with
    | Generic_ty ("__SlaTuple", tys), Array_lit elems
      when List.length elems = List.length tys ->
        let tys' = List.map rewrite_ty tys in
        ignore (tuple_struct_ty tys');
        expr ~span
          (Struct_lit
             ( tuple_struct_name tys',
               List.mapi (fun i e -> (string_of_int i, e)) elems,
               None ))
    | _ -> value'
  in
  let w0 = fresh ctx "chanw0" in
  let w1 = fresh ctx "chanw1" in
  let let_word name e =
    stmt ~span (Let (name, Some (Prim Sa_types.U64), e))
  in
  match elem with
  | Prim (Sa_types.Ptr | Sa_types.F64 | Sa_types.F32)
  | Struct_ty _ | Generic_ty ("__SlaTuple", _) ->
      (* Aggregate/float: stage through a generated slot
         struct { pad, v } and read the two payload words
         at pad+8 / pad+16 (16-byte slot copy). *)
      let slot = fresh ctx "chanslot" in
      let slot_ty = Struct_ty (chan_slot_name elem) in
      let read_word name off =
        let_word name
          (expr ~span
             (Unsafe_expr
                { stmts = [];
                  tail =
                    Some
                      (expr ~span
                         (Call
                            ( "PTR_READ_U64",
                              [ expr ~span
                                  (Call
                                     ( "PTR_BYTE_ADD",
                                       [ expr ~span
                                           (Ref
                                              (expr ~span
                                                 (Field
                                                    ( ident ~span slot,
                                                      "pad" ))));
                                         int_lit ~span off ] )) ]
                            ))) } ))
      in
      let pre =
        [ stmt ~span
            (Let
               ( slot, Some slot_ty,
                 expr ~span
                   (Struct_lit
                      ( chan_slot_name elem,
                        [ ("pad", int_lit ~span 0); ("v", value') ],
                        None )) ));
          read_word w0 8;
          read_word w1 16;
          stmt ~span
            (Expr_stmt
               (expr ~span
                  (Assoc_call
                     ("mem", "forget", [ ident ~span slot ])))) ]
      in
      (pre, ident ~span w0, ident ~span w1)
  | _ ->
      (* Scalar/handle word. *)
      let pre =
        [ let_word w0
            (expr ~span
               (Cast
                  (to_i64 span elem value', Prim Sa_types.U64)));
          let_word w1 (int_lit ~span 0) ]
      in
      (pre, ident ~span w0, ident ~span w1)

(* Unpack two runtime words (expressions) into a payload
   value; [pre] binds the result. *)
let chan_unpack ctx span elem w0 w1 =
  ignore (register_chan_payload ctx span elem);
  match elem with
  | Prim _ when elem <> Prim Sa_types.Ptr
                && elem <> Prim Sa_types.F64
                && elem <> Prim Sa_types.F32 ->
      ([], of_i64 span elem (expr ~span (Cast (w0, i64_ty))))
  | Raw_ptr | Generic_ty ("Chan", [ _ ]) | Box_ty _ | Rc_ty _
  | Refcell_ty _ ->
      ([], expr ~span (Cast (w0, rewrite_ty elem)))
  | _ ->
      let slot = fresh ctx "chanslot" in
      let res = fresh ctx "chanval" in
      let slot_ty = Struct_ty (chan_slot_name elem) in
      let write_word off w =
        stmt ~span
          (Expr_stmt
             (expr ~span
                (Call
                   ( "PTR_WRITE_U64",
                     [ expr ~span
                         (Call
                            ( "PTR_BYTE_ADD",
                              [ expr ~span
                                  (Ref
                                     (expr ~span
                                        (Field
                                           (ident ~span slot, "pad"))));
                                int_lit ~span off ] ));
                       w ] ))))
      in
      let pre =
        [ stmt ~span
            (Let
               ( slot, Some slot_ty,
                 expr ~span
                   (Struct_lit
                      ( chan_slot_name elem,
                        [ ("pad", int_lit ~span 0);
                          ("v", chan_zero_expr ctx span elem) ],
                        None )) ));
          stmt ~span
            (Expr_stmt
               (expr ~span
                  (Unsafe_expr
                     { stmts = [ write_word 8 w0; write_word 16 w1 ];
                       tail = None })));
          stmt ~span
            (Let
               ( res, Some (rewrite_ty elem),
                 expr ~span (Field (ident ~span slot, "v")) ));
          stmt ~span
            (Expr_stmt
               (expr ~span
                  (Assoc_call
                     ("mem", "forget", [ ident ~span slot ])))) ]
      in
      (pre, ident ~span res)

let lookup env name = List.find_opt (fun b -> b.bname = name) env

(* ---- slabob r7f: array [.map] expansion + cross-use
   Mutex tuple field inference helpers ---- *)

(* A pure copy expression may be duplicated or dropped by
   the array-map expansion (the closure parameter used
   zero or several times); anything else must be used
   exactly once, so element side effects and moves happen
   exactly once, in element order. *)
let rec pure_copy_expr (e : expr) =
  match e.edesc with
  | Int_lit _ | Float_lit _ | String_lit _ | Bool_lit _
  | Ident _ | None_ctor -> true
  | Field (a, _) -> pure_copy_expr a
  | Index (a, i) -> pure_copy_expr a && pure_copy_expr i
  | Cast (a, _) | Unary (_, a) | Deref a -> pure_copy_expr a
  | Binary (_, a, b) -> pure_copy_expr a && pure_copy_expr b
  | _ -> false

let pattern_binder_names (pat : pattern) =
  let clean n =
    match String.index_opt n '\x00' with
    | Some i -> String.sub n (i + 1) (String.length n - i - 1)
    | None -> n
  in
  match pat.pdesc with
  | PEnum (_, _, names) | PSome names | POk names | PErr names
  | PGenericEnum (_, _, _, names) ->
      List.map clean names
  | PWildcard | PNone -> []

(* Substitute [repl] for free occurrences of [name] in a
   closure body, respecting shadowing binders (inner
   closure parameters, block lets after their initializer,
   match-arm binders, for variables).  Returns the
   rewritten expression and the number of substitutions. *)
let subst_ident name repl (body : expr) : expr * int =
  let uses = ref 0 in
  let rec go shadowed (e : expr) : expr =
    let mk edesc = { e with edesc } in
    match e.edesc with
    | Ident n when n = name && not shadowed ->
        incr uses; repl
    | Ident _ | Int_lit _ | Float_lit _ | String_lit _
    | Bool_lit _ | None_ctor -> e
    | Call (f, args) -> mk (Call (f, List.map (go shadowed) args))
    | Apply (f, args) ->
        mk (Apply (go shadowed f, List.map (go shadowed) args))
    | Generic_call (f, targs, args) ->
        mk (Generic_call (f, targs, List.map (go shadowed) args))
    | Method_call (r, m, args) ->
        mk
          (Method_call
             (go shadowed r, m, List.map (go shadowed) args))
    | Assoc_call (t, m, args) ->
        mk (Assoc_call (t, m, List.map (go shadowed) args))
    | Binary (op, a, b) ->
        mk (Binary (op, go shadowed a, go shadowed b))
    | Unary (op, a) -> mk (Unary (op, go shadowed a))
    | Cast (a, ty) -> mk (Cast (go shadowed a, ty))
    | Ref a -> mk (Ref (go shadowed a))
    | Ref_mut a -> mk (Ref_mut (go shadowed a))
    | Borrow a -> mk (Borrow (go shadowed a))
    | Deref a -> mk (Deref (go shadowed a))
    | Try a -> mk (Try (go shadowed a))
    | Await a -> mk (Await (go shadowed a))
    | Some_ctor a -> mk (Some_ctor (go shadowed a))
    | Ok_ctor a -> mk (Ok_ctor (go shadowed a))
    | Err_ctor a -> mk (Err_ctor (go shadowed a))
    | Array_lit es -> mk (Array_lit (List.map (go shadowed) es))
    | Array_repeat (a, n) -> mk (Array_repeat (go shadowed a, n))
    | Index (a, i) -> mk (Index (go shadowed a, go shadowed i))
    | Field (a, f) -> mk (Field (go shadowed a, f))
    | Struct_lit (n, fields, update) ->
        mk
          (Struct_lit
             ( n,
               List.map (fun (f, fe) -> (f, go shadowed fe)) fields,
               Option.map (go shadowed) update ))
    | Generic_struct_lit (n, targs, fields, update) ->
        mk
          (Generic_struct_lit
             ( n, targs,
               List.map (fun (f, fe) -> (f, go shadowed fe)) fields,
               Option.map (go shadowed) update ))
    | Enum_lit (n, v, fields) ->
        mk
          (Enum_lit
             ( n, v,
               List.map (fun (f, fe) -> (f, go shadowed fe)) fields ))
    | Generic_enum_lit (n, targs, v, fields) ->
        mk
          (Generic_enum_lit
             ( n, targs, v,
               List.map (fun (f, fe) -> (f, go shadowed fe)) fields ))
    | If_expr (c, t, el) ->
        mk
          (If_expr
             ( go shadowed c, go_block shadowed t,
               Option.map (go_block shadowed) el ))
    | Match_expr (s, arms) ->
        mk
          (Match_expr
             ( go shadowed s,
               List.map
                 (fun (arm : match_arm) ->
                    let sh =
                      shadowed
                      || List.mem name (pattern_binder_names arm.pat)
                    in
                    { arm with
                      guard = Option.map (go sh) arm.guard;
                      body = go_block sh arm.body })
                 arms ))
    | Switch_expr (s, cases) ->
        mk
          (Switch_expr
             ( go shadowed s,
               List.map
                 (fun c -> { c with sbody = go_block shadowed c.sbody })
                 cases ))
    | Closure (params, _cret, b) ->
        let sh =
          shadowed
          || List.exists (fun p -> p.cpname = name) params
        in
        mk (Closure (params, _cret, go sh b))
    | Opt_chain (r, ph, template) ->
        mk (Opt_chain (go shadowed r, ph, go shadowed template))
    | Nullish (a, b) -> mk (Nullish (go shadowed a, go shadowed b))
    | Unsafe_expr b -> mk (Unsafe_expr (go_block shadowed b))
    | Go_spawn (sup, call) -> mk (Go_spawn (sup, go shadowed call))
  and go_block shadowed (b : block) : block =
    let (stmts, sh) =
      List.fold_left
        (fun (acc, sh) (s : stmt) ->
           let (s', sh') = go_stmt sh s in
           (acc @ [ s' ], sh'))
        ([], shadowed) b.stmts
    in
    { stmts; tail = Option.map (go sh) b.tail }
  and go_stmt shadowed (s : stmt) : stmt * bool =
    let mk sdesc = { s with sdesc } in
    match s.sdesc with
    | Let (n, ann, init) ->
        ( mk (Let (n, ann, go shadowed init)),
          shadowed || n = name )
    | Let_const (n, ann, init) ->
        ( mk (Let_const (n, ann, go shadowed init)),
          shadowed || n = name )
    | Place_assign (p, op, v) ->
        ( mk (Place_assign (go shadowed p, op, go shadowed v)),
          shadowed )
    | Nullish_assign (p, v) ->
        ( mk (Nullish_assign (go shadowed p, go shadowed v)),
          shadowed )
    | Return v -> (mk (Return (Option.map (go shadowed) v)), shadowed)
    | Expr_stmt e -> (mk (Expr_stmt (go shadowed e)), shadowed)
    | Defer e -> (mk (Defer (go shadowed e)), shadowed)
    | Block_stmt b -> (mk (Block_stmt (go_block shadowed b)), shadowed)
    | Arena_block b ->
        (mk (Arena_block (go_block shadowed b)), shadowed)
    | While (c, b) ->
        ( mk (While (go shadowed c, go_block shadowed b)), shadowed )
    | For (n, lo, hi, b) ->
        ( mk
            (For
               ( n, go shadowed lo, go shadowed hi,
                 go_block (shadowed || n = name) b )),
          shadowed )
    | For_keys (n, r, b) ->
        ( mk
            (For_keys
               (n, go shadowed r, go_block (shadowed || n = name) b)),
          shadowed )
    | Select_stmt arms ->
        ( mk
            (Select_stmt
               (List.map
                  (fun arm ->
                     let sh =
                       shadowed
                       ||
                       match arm.skind with
                       | Sel_recv (_, names) -> List.mem name names
                       | _ -> false
                     in
                     { arm with selbody = go_block sh arm.selbody })
                  arms)),
          shadowed )
    | Break | Continue | Handle_fails _ | Using_stmt _ ->
        (s, shadowed)
  in
  let body' = go false body in
  (body', !uses)

(* Generic AST walk for the cross-use scan. *)
let rec walk_expr f_expr f_stmt (e : expr) =
  f_expr e;
  let w = walk_expr f_expr f_stmt in
  let wb = walk_block f_expr f_stmt in
  match e.edesc with
  | Call (_, args) | Apply (_, args) -> List.iter w args
  | Generic_call (_, _, args) -> List.iter w args
  | Method_call (r, _, args) -> w r; List.iter w args
  | Assoc_call (_, _, args) -> List.iter w args
  | Binary (_, a, b) -> w a; w b
  | Unary (_, a) | Cast (a, _) | Ref a | Ref_mut a | Borrow a
  | Deref a | Try a | Await a | Some_ctor a | Ok_ctor a
  | Err_ctor a -> w a
  | Array_lit es -> List.iter w es
  | Array_repeat (a, _) -> w a
  | Index (a, i) -> w a; w i
  | Field (a, _) -> w a
  | Struct_lit (_, fields, update) ->
      List.iter (fun (_, fe) -> w fe) fields;
      Option.iter w update
  | Generic_struct_lit (_, _, fields, update) ->
      List.iter (fun (_, fe) -> w fe) fields;
      Option.iter w update
  | Enum_lit (_, _, fields) | Generic_enum_lit (_, _, _, fields) ->
      List.iter (fun (_, fe) -> w fe) fields
  | If_expr (c, t, el) -> w c; wb t; Option.iter wb el
  | Match_expr (s, arms) ->
      w s;
      List.iter
        (fun (arm : match_arm) ->
           Option.iter w arm.guard; wb arm.body)
        arms
  | Switch_expr (s, cases) ->
      w s; List.iter (fun c -> wb c.sbody) cases
  | Closure (_, _cret, b) -> w b
  | Opt_chain (r, _, template) -> w r; w template
  | Nullish (a, b) -> w a; w b
  | Unsafe_expr b -> wb b
  | Go_spawn (_, call) -> w call
  | Int_lit _ | Float_lit _ | String_lit _ | Bool_lit _
  | Ident _ | None_ctor -> ()

and walk_block f_expr f_stmt (b : block) =
  List.iter (walk_stmt f_expr f_stmt) b.stmts;
  Option.iter (walk_expr f_expr f_stmt) b.tail

and walk_stmt f_expr f_stmt (s : stmt) =
  f_stmt s;
  let w = walk_expr f_expr f_stmt in
  let wb = walk_block f_expr f_stmt in
  match s.sdesc with
  | Let (_, _, e) | Let_const (_, _, e) | Expr_stmt e | Defer e ->
      w e
  | Place_assign (p, _, v) -> w p; w v
  | Nullish_assign (p, v) -> w p; w v
  | Return v -> Option.iter w v
  | Block_stmt b | Arena_block b -> wb b
  | While (c, b) -> w c; wb b
  | For (_, lo, hi, b) -> w lo; w hi; wb b
  | For_keys (_, r, b) -> w r; wb b
  | Select_stmt arms ->
      List.iter
        (fun arm ->
           (match arm.skind with
            | Sel_recv (e, _) -> w e
            | Sel_send (a, b) -> w a; w b
            | Sel_default | Sel_timeout _ -> ());
           wb arm.selbody)
        arms
  | Break | Continue | Handle_fails _ | Using_stmt _ -> ()

(* Keep variant payload identity before mono. The parser also emits small
   identity matches to extract nested patterns; losing their result type
   loses borrowed tuple fields (notably Mutex receivers) in the next let. *)
let match_payload_bindings ctx sv (pat : pattern) =
  let rec plain_ty = function
    | Ref_ty t | Mut_ref_ty t -> plain_ty t
    | t -> t
  in
  let sty = plain_ty (ty_of_vty sv) in
  let enum_fields name targs variant =
    match Hashtbl.find_opt ctx.enums name with
    | Some ed -> (
        match List.find_opt (fun v -> v.vname = variant) ed.evariants with
        | Some v ->
            (* Lifetime parameters ride in [etparams] with
               no type argument at the use site ([Share<'a,
               'b>] match binders, bob render among_all);
               substitute what pairs up and keep the rest. *)
            let rec zip_subst ps args =
              match (ps, args) with
              | p :: ps, a :: args -> (p, a) :: zip_subst ps args
              | _ -> []
            in
            let subst = zip_subst ed.etparams targs in
            List.map (fun (n, t) -> (n, subst_ty_vars subst t)) v.vfields
        | None -> [])
    | _ -> []
  in
  let fields_for name variant =
    match sty with
    | Generic_ty ("Option", [ elem ]) when variant = "Some" ->
        [ ("0", elem) ]
    | Generic_ty ("Result", [ ok; _ ]) when variant = "Ok" ->
        [ ("0", ok) ]
    | Generic_ty ("Result", [ _; error ]) when variant = "Err" ->
        [ ("0", error) ]
    | Generic_ty (ename, targs) -> enum_fields ename targs variant
    | Enum_ty ename -> enum_fields ename [] variant
    | _ -> enum_fields name [] variant
  in
  let names, fields =
    match pat.pdesc with
    | PSome names -> (names, fields_for "Option" "Some")
    | POk names -> (names, fields_for "Result" "Ok")
    | PErr names -> (names, fields_for "Result" "Err")
    | PEnum (name, variant, names) ->
        (names, fields_for name variant)
    | PGenericEnum (name, args, variant, names) ->
        (names, enum_fields name args variant)
    | PWildcard | PNone -> ([], [])
  in
  List.filter_map
    (fun (i, encoded) ->
       let field, name =
         match String.index_opt encoded '\000' with
         | Some at ->
             (String.sub encoded 0 at,
              String.sub encoded (at + 1) (String.length encoded - at - 1))
         | None -> (encoded, encoded)
       in
       if name = "_" then None
       else
         let ty =
           match List.assoc_opt field fields with
           | Some ty -> Some ty
           | None -> Option.map snd (List.nth_opt fields i)
         in
         Option.map
           (fun ty -> { bname = name; bvty = vty_of_ty ty; bloc = LPlain })
           ty)
    (List.mapi (fun i name -> (i, name)) names)

(* Light type inference for cross-use hint values and
   tuple field classification. [None] is "not inferable
   here" (the [VOther i64] placeholder convention); it
   never guesses a concrete type. *)
let rec infer_ty ctx env (e : expr) : ty option =
  let known = function
    | Some ty when ty <> i64_ty -> Some ty
    | _ -> None
  in
  match e.edesc with
  | Int_lit (_, Some p) -> Some (Prim p)
  | Int_lit _ -> Some i64_ty
  | Float_lit (_, suf) ->
      Some (Prim (Option.value suf ~default:Sa_types.F64))
  | String_lit _ -> Some (Prim Sa_types.Ptr)
  | Bool_lit _ -> Some bool_ty
  | Ident name -> (
      match lookup env name with
      | Some b -> (
          match b.bvty with
          | VOther ty when ty = i64_ty -> None
          | v -> Some (ty_of_vty v))
      | None -> (
          (* rt2sa shardB: static reference (see [rw_expr]). *)
          match List.assoc_opt name !static_vtys with
          | Some v -> Some (ty_of_vty v)
          | None -> None))
  | Call ("__str_slice", base :: _) -> (
      match infer_ty ctx env base with
      | Some (Vec_ty e) -> Some (Slice_ty e)
      | Some (Array_ty (e, _)) -> Some (Slice_ty e)
      | Some (Slice_ty e) -> Some (Slice_ty e)
      | Some (Ref_ty (Vec_ty e)) | Some (Mut_ref_ty (Vec_ty e))
      | Some (Ref_ty (Array_ty (e, _)))
      | Some (Mut_ref_ty (Array_ty (e, _)))
      | Some (Ref_ty (Slice_ty e)) | Some (Mut_ref_ty (Slice_ty e)) ->
          Some (Slice_ty e)
      | Some (Prim Sa_types.Ptr) -> Some (Slice_ty (Prim Sa_types.U8))
      | _ -> None)
  | Call (name, _) -> (
      match Hashtbl.find_opt ctx.fns name with
      | Some info -> (
          match info.sync_ret with
          | VOther ty when ty = i64_ty -> None
          | v -> Some (ty_of_vty v))
      | None -> None)
  | Assoc_call ("String", ("new" | "from" | "with_capacity"), _) ->
      (* slabob r8c GHA fix round 2: [String::from(..)] is a
         String like [String::new()]; without this a tuple
         literal [(String::from(..), 40)] inferred no tuple
         type and [Box::new] fell back to an array reading
         that expected the [40] to be a string. *)
      Some (Prim Sa_types.Ptr)
  | Assoc_call ("Box", "new", [ a ]) ->
      Option.map (fun t -> Box_ty t) (infer_ty ctx env a)
  | Assoc_call
      (("Rc" | "Arc" | "std::rc::Rc" | "std::sync::Arc" as k), "new", [ a ]) ->
      Option.map
        (fun t ->
           Rc_ty
             ((if k = "Arc" || k = "std::sync::Arc" then Arc else Rc), t))
        (infer_ty ctx env a)
  | Assoc_call (tname, "new", [ _ ])
    when atomic_prim_of_name tname <> None ->
      Some (Struct_ty tname)
  | Assoc_call
      ( "Ordering",
        ("Relaxed" | "Acquire" | "Release" | "AcqRel" | "SeqCst"),
        [] ) ->
      Some (Prim Sa_types.U64)
  | Assoc_call (("Mutex" | "std::sync::Mutex"), "new", [ a ]) ->
      Option.map
        (fun t -> Generic_ty ("Mutex", [ t ]))
        (infer_ty ctx env a)
  | Assoc_call (tname, ("new" | "with_capacity"), _) -> (
      (* slabob r9j: builtin container turbofish
         ([Vec::<u8>::new()], bob render.rt:5394) names
         its element type in the encoded qualifier. *)
      match builtin_turbofish_ty tname with
      | Some (_, ty) -> Some ty
      | None -> None)
  | Assoc_call
      ( tname,
        ("MAX" | "MIN" | "INFINITY" | "NEG_INFINITY" | "NAN"
        | "EPSILON" | "MIN_POSITIVE"),
        [] ) ->
      (* clusters (merged bob-next): primitive assoc consts
         ([usize::MAX] in bob cli Mutex tuple) carry the
         prim type. *)
      (match tname with
       | "u8" -> Some (Prim Sa_types.U8)
       | "u16" -> Some (Prim Sa_types.U16)
       | "u32" -> Some (Prim Sa_types.U32)
       | "u64" | "usize" -> Some (Prim Sa_types.U64)
       | "i8" -> Some (Prim Sa_types.I8)
       | "i16" -> Some (Prim Sa_types.I16)
       | "i32" -> Some (Prim Sa_types.I32)
       | "i64" | "isize" -> Some (Prim Sa_types.I64)
       | "f32" -> Some (Prim Sa_types.F32)
       | "f64" -> Some (Prim Sa_types.F64)
       | _ -> None)
  | Assoc_call _ -> None
  | Struct_lit (name, _, _) -> Some (Struct_ty name)
  | Enum_lit (name, _, _) -> Some (Enum_ty name)
  | Generic_struct_lit (name, targs, _, _) ->
      Some (Generic_ty (name, targs))
  | Generic_enum_lit (name, targs, _, _) ->
      Some (Generic_ty (name, targs))
  | Cast (_, ty) -> Some ty
  | Binary ((Eq | Ne | Lt | Le | Gt | Ge | And | Or), _, _) ->
      Some bool_ty
  | Binary (_, a, b) -> (
      match known (infer_ty ctx env a) with
      | Some _ as t -> t
      | None -> infer_ty ctx env b)
  | Unary (Not, _) -> Some bool_ty
  | Unary (_, a) -> infer_ty ctx env a
  | Ref a | Ref_mut a
    when (match a.edesc with
          | Call ("__str_slice", _) -> true
          | _ -> false) ->
      (* slabob r8c GHA fix round 2: [&stat[..16]] is the
         slice value itself (the parser desugar already
         yields the borrow pair), not a borrow of a slice. *)
      infer_ty ctx env a
  | Ref a -> Option.map (fun t -> Ref_ty t) (infer_ty ctx env a)
  | Ref_mut a ->
      Option.map (fun t -> Mut_ref_ty t) (infer_ty ctx env a)
  | Borrow a -> infer_ty ctx env a
  | Deref a -> (
      match infer_ty ctx env a with
      | Some (Ref_ty t | Mut_ref_ty t | Box_ty t | Rc_ty (_, t)
             | Refcell_ty t) -> Some t
      | Some (Struct_ty name)
        when String.length name > 10
             && String.sub name 0 10 = "__BtGuard_" -> (
          match List.assoc_opt name !mutex_elem_registry with
          | Some elem -> Some elem
          | None -> None)
      | _ -> None)
  | Some_ctor a ->
      Option.map
        (fun t -> Generic_ty ("Option", [ t ]))
        (known (infer_ty ctx env a))
  | Ok_ctor a ->
      (* clusters (merged bob-next): [Ok(())] unit is
         Int_lit 0, so i64 payload is the correct zero-word
         type; do not filter it. *)
      Option.map
        (fun t -> Generic_ty ("Result", [ t; i64_ty ]))
        (infer_ty ctx env a)
  | Err_ctor a ->
      Option.map
        (fun t -> Generic_ty ("Result", [ i64_ty; t ]))
        (infer_ty ctx env a)
  | Array_lit [] -> Some (Prim Sa_types.Void)
  | Array_lit elems -> (
      let tys = List.map (infer_ty ctx env) elems in
      if List.exists (fun t -> t = None) tys then None
      else
        let tys = List.map Option.get tys in
        match tys with
        | [] -> None
        | t :: rest when List.for_all (fun u -> u = t) rest ->
            Some (Array_ty (t, List.length tys))
        | _ -> Some (Generic_ty ("__SlaTuple", tys)))
  | Array_repeat (a, n) ->
      Option.map (fun t -> Array_ty (t, n)) (infer_ty ctx env a)
  | Index (a, i) -> (
      match (infer_ty ctx env a, i.edesc) with
      | Some (Vec_ty elem | Array_ty (elem, _) | Slice_ty elem), _
        -> Some elem
      | Some (Ref_ty t | Mut_ref_ty t), _ ->
          (match t with
           | Vec_ty elem | Array_ty (elem, _) | Slice_ty elem ->
               Some elem
           | Generic_ty ("__SlaTuple", tys) -> (
               match i.edesc with
               | Int_lit (lex, _) -> (
                   match int_of_string_opt lex with
                   | Some n -> List.nth_opt tys n
                   | None -> None)
               | _ -> None)
           | _ -> None)
      | Some (Generic_ty ("__SlaTuple", tys)), Int_lit (lex, _) -> (
          match int_of_string_opt lex with
          | Some n -> List.nth_opt tys n
          | None -> None)
      | Some (Struct_ty name), Int_lit (lex, _)
        when List.mem_assoc name !pair_structs ->
          List.assoc_opt lex (List.assoc name !pair_structs)
      | _ -> None)
  | Field (a, fname) -> (
      match infer_ty ctx env a with
      | Some (Generic_ty ("__SlaTuple", tys)) -> (
          match int_of_string_opt fname with
          | Some n -> List.nth_opt tys n
          | None -> None)
      | Some (Struct_ty name)
        when List.mem_assoc name !pair_structs ->
          List.assoc_opt fname (List.assoc name !pair_structs)
      | Some (Struct_ty name) -> (
          match Hashtbl.find_opt ctx.structs name with
          | Some fields -> List.assoc_opt fname fields
          | None -> None)
      | Some (Array_ty (elem, _)) ->
          if
            String.length fname > 0
            && String.for_all
                 (fun c -> c >= '0' && c <= '9')
                 fname
          then Some elem
          else None
      | Some (Ref_ty t | Mut_ref_ty t | Box_ty t | Rc_ty (_, t)) ->
          (match t with
           | Struct_ty name -> (
               match Hashtbl.find_opt ctx.structs name with
               | Some fields -> List.assoc_opt fname fields
               | None -> None)
           | Generic_ty ("__SlaTuple", tys) -> (
               match int_of_string_opt fname with
               | Some n -> List.nth_opt tys n
               | None -> None)
           | _ -> None)
      | _ -> None)
  | Method_call (recv, mname, _) -> (
      match mname with
      | "clone" -> infer_ty ctx env recv
      | "len" -> Some (Prim Sa_types.U64)
      | "is_empty" | "is_ok" | "is_err" | "is_some" | "is_none" ->
          Some bool_ty
      | "into_inner" -> (
          match infer_ty ctx env recv with
          | Some (Generic_ty ("Mutex", [ elem ])) -> Some elem
          | Some (Struct_ty name)
            when String.length name > 10
                 && String.sub name 0 10 = "__BtMutex_" ->
              List.assoc_opt name !mutex_elem_registry
          | _ -> None)
      | "lock" | "try_lock" -> (
          match infer_ty ctx env recv with
          | Some (Generic_ty ("Mutex", [ elem ])) ->
              Some (Struct_ty (guard_struct_name elem))
          | _ -> None)
      | "split_at_mut" -> (
          match infer_ty ctx env recv with
          | Some
              ( Slice_ty elem | Vec_ty elem | Array_ty (elem, _)
              | Mut_ref_ty (Slice_ty elem)
              | Ref_ty (Slice_ty elem) ) ->
              let half = Mut_ref_ty (Slice_ty elem) in
              Some (Generic_ty ("__SlaTuple", [ half; half ]))
          | _ -> None)
      | "split_at" -> (
          match infer_ty ctx env recv with
          | Some
              ( Slice_ty elem | Vec_ty elem | Array_ty (elem, _)
              | Mut_ref_ty (Slice_ty elem)
              | Ref_ty (Slice_ty elem) ) ->
              let half = Ref_ty (Slice_ty elem) in
              Some (Generic_ty ("__SlaTuple", [ half; half ]))
          | _ -> None)
      | _ -> (
          match infer_ty ctx env recv with
          | Some (Struct_ty tname | Enum_ty tname) -> (
              match Hashtbl.find_opt ctx.methods (tname, mname) with
              | Some info -> (
                  match info.sync_ret with
                  | VOther ty when ty = i64_ty -> None
                  | v -> Some (ty_of_vty v))
              | None -> None)
          | Some (Vec_ty elem) when mname = "pop" ->
              Some (Generic_ty ("Option", [ elem ]))
          | Some
              ( Vec_ty elem | Slice_ty elem | Array_ty (elem, _)
              | Ref_ty (Vec_ty elem) | Mut_ref_ty (Vec_ty elem)
              | Ref_ty (Slice_ty elem) | Mut_ref_ty (Slice_ty elem) )
            when mname = "at" || mname = "first" || mname = "last" ->
              (* slabob r9r: [px.at(i).map(..)] (bob mesh.rt:39)
                 -- the array-map expansion needs the element
                 shape of a borrowed container element. *)
              Some (Ref_ty elem)
          | Some
              ( Vec_ty elem | Slice_ty elem | Array_ty (elem, _)
              | Ref_ty (Vec_ty elem) | Mut_ref_ty (Vec_ty elem)
              | Ref_ty (Slice_ty elem) | Mut_ref_ty (Slice_ty elem) )
            when mname = "at_mut" ->
              Some (Mut_ref_ty elem)
          | Some
              ( Vec_ty elem | Slice_ty elem | Array_ty (elem, _)
              | Ref_ty (Vec_ty elem) | Mut_ref_ty (Vec_ty elem)
              | Ref_ty (Slice_ty elem) | Mut_ref_ty (Slice_ty elem)
              | Ref_ty (Array_ty (elem, _))
              | Mut_ref_ty (Array_ty (elem, _)) )
            when mname = "get" || mname = "get_mut" ->
              (* rt2sa bob-next: [jobs.get(i)] over
                 [&[Half; 2]] binds [job: &Half] in the
                 let-else, so [job.lock()] classifies as a
                 guard and [job.1] rewrites to the payload
                 place (bob render among_all). *)
              Some
                (Generic_ty
                   ( "Option",
                     [ (if mname = "get_mut" then Mut_ref_ty elem
                        else Ref_ty elem) ] ))
          | Some (Generic_ty ("Option", [ elem ]))
            when mname = "unwrap" -> Some elem
          | Some (Generic_ty ("Result", [ ok; _ ]))
            when mname = "unwrap" -> Some ok
          | _ -> None))
  | If_expr (_, t, el) -> (
      (* clusters (merged bob-next): [vec![..]] desugar
         block tail is the __slabob_v ident (not in env);
         infer Vec<elem> from the first push/resize value
         so [Mutex::new(vec![1,2,3])] classifies. *)
      let vec_block_ty =
        match t.tail with
        | Some { edesc = Ident "__slabob_v"; _ } ->
            let rec scan = function
              | [] -> None
              | { sdesc =
                    Expr_stmt
                      { edesc =
                          Method_call
                            ( { edesc = Ident "__slabob_v"; _ },
                              "push", [ v ] );
                        _ };
                  _ }
                :: _ ->
                  Option.map (fun ty -> Vec_ty ty)
                    (infer_ty ctx env v)
              | { sdesc =
                    Expr_stmt
                      { edesc =
                          Method_call
                            ( { edesc = Ident "__slabob_v"; _ },
                              "resize", [ _; v ] );
                        _ };
                  _ }
                :: _ ->
                  Option.map (fun ty -> Vec_ty ty)
                    (infer_ty ctx env v)
              | _ :: rest -> scan rest
            in
            scan t.stmts
        | _ -> None
      in
      match vec_block_ty with
      | Some _ as ty -> ty
      | None ->
      let tail_ty b =
        match b.tail with
        | Some x -> infer_ty ctx env x
        | None -> None
      in
      match known (tail_ty t) with
      | Some _ as ty -> ty
      | None -> (
          match el with Some b -> tail_ty b | None -> None))
  | _ -> None

(* Cross-use-site hints for a let-bound Mutex construction:
   scan the rest of the enclosing block for guards taken
   from [name] (or [name[i]]) and for assignments / pushes
   through those guards ([job.3 = split(..)],
   [g.1.push(x)], [*g = v] for a direct element).  The
   hint type comes from [infer_ty] on the assigned value;
   conflicting hints for one field reject loudly. *)
let mutex_field_hints ctx env name rest =
  let guards = ref [] in
  let is_mutex_place (e : expr) =
    match e.edesc with
    | Ident n -> n = name
    | Index ({ edesc = Ident n; _ }, _) -> n = name
    | _ -> false
  in
  let collect_guard (s : stmt) =
    match s.sdesc with
    | Let (g, _, init) | Let_const (g, _, init) -> (
        match init.edesc with
        | Method_call (recv, "lock", []) when is_mutex_place recv ->
            guards := g :: !guards
        | Ident src when List.mem src !guards ->
            guards := g :: !guards
        | _ -> ())
    | _ -> ()
  in
  List.iter (walk_stmt (fun _ -> ()) collect_guard) rest;
  (* Annotated locals later in the block help [infer_ty]
     on hint values; they never shadow the outer env. *)
  let extra_env = ref [] in
  let collect_ann (s : stmt) =
    match s.sdesc with
    | Let (n, Some ty, _) | Let_const (n, Some ty, _)
      when lookup env n = None
           && not (List.exists (fun b -> b.bname = n) !extra_env) ->
        extra_env :=
          { bname = n; bvty = vty_of_ty ty; bloc = LPlain }
          :: !extra_env
    | _ -> ()
  in
  List.iter (walk_stmt (fun _ -> ()) collect_ann) rest;
  let env = !extra_env @ env in
  let hints = ref [] in
  let add_hint span idx ty =
    match List.assoc_opt idx !hints with
    | Some old when old <> ty ->
        err span
          "conflicting cross-use types for a Mutex tuple \
           field in the async subset (annotate the Mutex \
           element type)"
    | Some _ -> ()
    | None -> hints := (idx, ty) :: !hints
  in
  let numeric_field fname =
    if
      String.length fname > 0
      && String.for_all (fun c -> c >= '0' && c <= '9') fname
    then int_of_string_opt fname
    else None
  in
  (* [g.1] desugars to an index in the parser, so both
     place shapes name a tuple field. *)
  let guard_field (e : expr) =
    match e.edesc with
    | Field ({ edesc = Ident g; _ }, fname)
      when List.mem g !guards -> numeric_field fname
    | Index ({ edesc = Ident g; _ }, { edesc = Int_lit (lex, _); _ })
      when List.mem g !guards -> int_of_string_opt lex
    | _ -> None
  in
  let scan_expr (e : expr) =
    match e.edesc with
    | Method_call (recv, "push", [ x ]) -> (
        let idx =
          match guard_field recv with
          | Some _ as idx -> idx
          | None -> (
              match recv.edesc with
              | Deref { edesc = Ident g; _ }
                when List.mem g !guards -> Some 0
              | _ -> None)
        in
        match (idx, infer_ty ctx env x) with
        | Some idx, Some ty -> add_hint e.espan idx (Vec_ty ty)
        | _ -> ())
    | _ -> ()
  in
  let scan_stmt (s : stmt) =
    match s.sdesc with
    | Place_assign (place, None, value) -> (
        match place.edesc with
        | Field _ | Index _ -> (
            match (guard_field place, infer_ty ctx env value) with
            | Some idx, Some ty -> add_hint s.sspan idx ty
            | _ -> ())
        | Deref { edesc = Ident g; _ }
          when List.mem g !guards -> (
            match infer_ty ctx env value with
            | Some ty -> add_hint s.sspan 0 ty
            | None -> ())
        | _ -> ())
    | _ -> ()
  in
  List.iter (walk_stmt scan_expr scan_stmt) rest;
  !hints

(* slabob r8c GHA fix round 3: cross-use element hint for a
   let-bound [Mutex::new((..))] passed to a function whose
   parameter is [&Mutex<Film>] (bob's film shape): the
   parameter's element type (alias expanded) fixes the
   construction element, so the inferred tuple fields
   ([3] as i64, [Ok(..)] err as i64) do not name a different
   mutex struct than the parameter.  Conflicting hints
   reject loudly like the field hints. *)
let mutex_elem_hint ctx name rest : ty option =
  let hint = ref None in
  let rec find_mutex = function
    | Generic_ty ("Mutex", [ elem ]) -> Some elem
    | Rc_ty (_, t) | Box_ty t | Vec_ty t | Ref_ty t
    | Mut_ref_ty t | Slice_ty t | Array_ty (t, _) ->
        find_mutex t
    | Struct_ty n | Enum_ty n -> (
        match expand_alias_ty n [] with
        | Some rhs -> find_mutex rhs
        | None -> None)
    | Generic_ty (n, args) -> (
        (* rt2sa cluster8: a lifetime-only alias application
           ([Half] / [Files], lifetime params dropped so
           [args = []]) expands to [Mutex<(..)>]; expansion
           must be tried before scanning [args], which are
           empty for such aliases and hid the Mutex. *)
        match expand_alias_ty n args with
        | Some rhs -> find_mutex rhs
        | None -> List.find_map find_mutex args)
    | _ -> None
  in
  let expand_elem elem =
    match elem with
    | Struct_ty n -> (
        match expand_alias_ty n [] with
        | Some rhs -> rhs
        | None -> elem)
    | Generic_ty (n, args) -> (
        match expand_alias_ty n args with
        | Some rhs -> rhs
        | None -> elem)
    | _ -> elem
  in
  let is_name_arg (e : expr) =
    match e.edesc with
    | Ident n -> n = name
    | Ref { edesc = Ident n; _ }
    | Ref_mut { edesc = Ident n; _ }
    | Borrow { edesc = Ident n; _ } ->
        n = name
    | _ -> false
  in
  let add_hint span elem =
    let elem = expand_elem elem in
    match !hint with
    | Some old when old <> elem ->
        err span
          "conflicting cross-use Mutex element types in \
           the async subset (annotate the Mutex element \
           type)"
    | Some _ -> ()
    | None -> hint := Some elem
  in
  (* rt2sa cluster8: the binding need not be a direct call
     argument.  Bob passes it nested in an enum constructor
     ([among_all(.., &Share::Fetch(.., &all))] /
     [&Share::Split(&jobs, ..)]), where the variant field
     type ([&Files] / [&[Half; 2]]) carries the Mutex
     element.  Walk the argument against its parameter type,
     descending through borrow / enum / struct / array /
     tuple / Option / Result constructors, and record the
     element wherever the binding itself sits.  Positions
     whose type is unknown contribute no hint (the loud
     construction-site error stands). *)
  let rec walk_typed span (e : expr) ty =
    if is_name_arg e then
      match find_mutex ty with
      | Some elem -> add_hint span elem
      | None -> ()
    else
      match e.edesc with
      | Ref inner | Ref_mut inner | Borrow inner ->
          let inner_ty =
            match ty with
            | Ref_ty t | Mut_ref_ty t -> t
            | t -> t
          in
          walk_typed span inner inner_ty
      | Enum_lit (ename, vname, fields) ->
          walk_fields span fields
            (variant_fields ename [] vname ty)
      | Generic_enum_lit (ename, targs, vname, fields) ->
          walk_fields span fields
            (variant_fields ename targs vname ty)
      | Struct_lit (sname, fields, _)
      | Generic_struct_lit (sname, _, fields, _) ->
          walk_fields span fields (struct_fields sname)
      | Array_lit elems -> (
          match ty with
          | Array_ty (elem, _) | Vec_ty elem | Slice_ty elem ->
              List.iter
                (fun el -> walk_typed span el elem)
                elems
          | Generic_ty ("__SlaTuple", tys) ->
              List.iteri
                (fun i el ->
                   match List.nth_opt tys i with
                   | Some t -> walk_typed span el t
                   | None -> ())
                elems
          | _ -> ())
      | Some_ctor inner -> (
          match ty with
          | Generic_ty ("Option", [ t ]) ->
              walk_typed span inner t
          | _ -> ())
      | Ok_ctor inner -> (
          match ty with
          | Generic_ty ("Result", [ t; _ ]) ->
              walk_typed span inner t
          | _ -> ())
      | Err_ctor inner -> (
          match ty with
          | Generic_ty ("Result", [ _; t ]) ->
              walk_typed span inner t
          | _ -> ())
      | Cast (inner, t) -> walk_typed span inner t
      | _ -> ()
  and walk_fields span fields tys =
    List.iter
      (fun (fname, fe) ->
         match List.assoc_opt fname tys with
         | Some fty -> walk_typed span fe fty
         | None -> ())
      fields
  and variant_fields ename targs vname ty =
    let targs =
      match (targs, ty) with
      | [], Generic_ty (n, args) when n = ename -> args
      | _ -> targs
    in
    match Hashtbl.find_opt ctx.enums ename with
    | Some ed -> (
        match
          List.find_opt
            (fun v -> v.vname = vname)
            ed.evariants
        with
        | Some v ->
            let subst =
              if
                List.length ed.etparams
                = List.length targs
              then List.combine ed.etparams targs
              else []
            in
            List.map
              (fun (n, t) -> (n, subst_ty_vars subst t))
              v.vfields
        | None -> [])
    | None -> []
  and struct_fields sname =
    match Hashtbl.find_opt ctx.structs sname with
    | Some fields -> fields
    | None -> []
  in
  let scan_expr (e : expr) =
    match e.edesc with
    | Call (fname, args) -> (
        match Hashtbl.find_opt ctx.fn_sigs fname with
        | Some (params, _, _, _) ->
            List.iteri
              (fun i arg ->
                 match List.nth_opt params i with
                 | Some p -> walk_typed e.espan arg p.pty
                 | None -> ())
              args
        | None -> ())
    | _ -> ()
  in
  List.iter (walk_stmt scan_expr (fun _ -> ())) rest;
  !hint

(* Is this initializer a Mutex construction whose tuple
   fields may need cross-use hints? *)
let mutex_hint_shape (e : expr) =
  match e.edesc with
  | Assoc_call (("Mutex" | "std::sync::Mutex"), "new", [ _ ]) -> true
  | Method_call
      ( { edesc = Array_lit _; _ }, "map",
        [ { edesc =
              Closure
                ( [ p ], _,
                  { edesc =
                      Assoc_call
                        ( ("Mutex" | "std::sync::Mutex"),
                          "new",
                          [ { edesc = Ident n; _ } ] );
                    _ } );
            _ } ] ) ->
      n = p.cpname
  | _ -> false

let child_field_name = function 0 -> "child" | _ -> "child2"

(* Read a binding as an expression.  [in_async] reads go
   through the state struct [st]. *)
let read_binding span b =
  match b.bloc with
  | LPlain | LGuardAlias -> ident ~span b.bname
  | LSlot i ->
      let ty =
        match b.bvty with
        | VScalar ty -> ty
        | VOther (Rc_ty _ | Box_ty _ | Refcell_ty _ as ty) -> ty
        | _ -> i64_ty
      in
      of_i64 span ty (expr ~span (Field (ident ~span "st", slot_name i)))
  | LChild c ->
      expr ~span
        (Index
           ( expr ~span (Field (ident ~span "st", child_field_name c)),
             int_lit ~span 0 ))
  | LStruct fields ->
      let sname =
        match b.bvty with VOther (Struct_ty n) -> n | _ -> "__SlaPair"
      in
      expr ~span
        (Struct_lit
           ( sname,
             List.map
               (fun (fname, i, fty) ->
                  ( fname,
                    of_i64 span fty
                      (expr ~span
                         (Field (ident ~span "st", slot_name i))) ))
               fields,
             None ))
  | LPair (i, j) ->
      let f1, f2 =
        match b.bvty with
        | VEither -> ("side", "value")
        | VDyn _ -> ("tag", "data")
        | _ -> ("left", "right")
      in
      let sname =
        match b.bvty with
        | VEither -> "__SlaEither"
        | VDyn t -> "__BtDyn_" ^ t
        | _ -> "__SlaPair"
      in
      expr ~span
        (Struct_lit
           ( sname,
             [ (f1, expr ~span (Field (ident ~span "st", slot_name i)));
               (f2, expr ~span (Field (ident ~span "st", slot_name j))) ],
             None ))

(* Extract a completed future's result.  [fut] is an expression
   denoting the future value (a place or a plain local). *)
let extract span elem fut =
  match elem with
  | Struct_ty "__SlaPair" ->
      expr ~span
        (Struct_lit
           ( "__SlaPair",
             [ ("left", expr ~span (Field (fut, "value")));
               ( "right",
                 expr ~span (Field (fut, slot_name 0)) ) ],
             None ))
  | Struct_ty "__SlaEither" ->
      expr ~span
        (Struct_lit
           ( "__SlaEither",
             [ ("side", expr ~span (Field (fut, slot_name 0)));
               ("value", expr ~span (Field (fut, "value"))) ],
             None ))
  | ty -> of_i64 span ty (expr ~span (Field (fut, "value")))

let elem_of_vty span = function
  | VFut elem -> elem
  | _ -> err span "await of a non-future value"

(* Async state-machine builder state (one per async fn). *)
type terminator =
  | TJump of int
  | TReturn of expr
  | TAwait of int * stmt list * int
      (* child slot, bind statements reading [__ba_c], cont *)
  | TBranch of expr * int * int

type segment = {
  sid : int;
  mutable sstmts : stmt list;
  mutable term : terminator;
}

type astate = {
  actx : ctx;
  afname : string;
  aret : ty;
  mutable next_slot : int;
  child_used : bool array;
  mutable segments : segment list;
  mutable seg_counter : int;
  (* BT: owned handle slots (Rc/Arc/Weak/Box params and
     locals) dropped when the async fn completes. *)
  mutable owned : (int * ty) list;
}

(* BT: drop the owned handle in slot [i] (guarded: a slot
   never written is 0).  The if-block scope exit runs the
   BF drop elaboration exactly once. *)
let drop_slot_stmts span (i, ty) =
  let slot = expr ~span (Field (ident ~span "st", slot_name i)) in
  [ stmt ~span
      (Expr_stmt
         (expr ~span
            (If_expr
               ( expr ~span (Binary (Ne, slot, int_lit ~span 0)),
                 { stmts =
                     [ stmt ~span
                         (Let
                            ( "__bt_drop", Some ty,
                              expr ~span (Cast (slot, ty)) ));
                       stmt ~span
                         (Place_assign (slot, None, int_lit ~span 0)) ];
                   tail = None },
                 None )))) ]

let drop_owned_stmts span ast except_slots =
  List.concat_map
    (fun (i, ty) ->
       if List.mem i except_slots then [] else drop_slot_stmts span (i, ty))
    ast.owned

type mode = Sync | Async of astate

let alloc_slot ast span =
  if ast.next_slot >= n_slots then
    err span
      "async function needs more than 16 scalar state slots \
       (too many parameters/locals live across await)";
  let i = ast.next_slot in
  ast.next_slot <- i + 1;
  i

let alloc_child ast span =
  if not ast.child_used.(0) then begin
    ast.child_used.(0) <- true; 0
  end else if not ast.child_used.(1) then begin
    ast.child_used.(1) <- true; 1
  end else
    err span
      "async function holds more than 2 child futures at once \
       (not in the async subset)"

let is_place e =
  match e.edesc with
  | Ident _ | Field _ | Index _ -> true
  | _ -> false

(* BE: blocking sleep statement for [thread_sleep] /
   [thread::sleep]; [ms] is the rewritten millisecond value
   ([Duration::from_millis] rewrites to a plain u64 count). *)
let sleep_stmt span ms =
  stmt ~span
    (Expr_stmt
       (expr ~span
          (Call
             ( "sa_time_sleep_ms",
               [ expr ~span (Cast (ms, Prim Sa_types.U64)) ] ))))

(* fix7-c (RattleDemos 90/91): unsizing coercion to a
   [dyn Trait] / [impl Trait] fat pointer at call and let
   sites.  The parser desugars both [dyn Trait] and
   [impl Trait] to the generated [__BtDyn_<Trait>] struct,
   and the BT dispatch fns expect [data] to hold the base
   of an inner [Rc<Concrete>] (see the [Rc<dyn T>]
   construction in [rw_stmts_plain]); previously only
   [let o: Rc<dyn T> = Rc::new(Concrete)] built that fat
   pointer, so [&Concrete] against a [&dyn Trait]
   parameter and [Concrete] against an [impl Trait]
   parameter reached lowering as a plain type mismatch.
   [dyn_coerce_payload] builds the same fat pointer from a
   rewritten concrete struct payload.  It returns [None]
   when the payload already is a fat pointer (forwarding
   a [&dyn T] / [Rc<dyn T>] value keeps its existing
   path, ownership included) or when its type is unknown
   here (lowering then rejects loudly as before); a known
   concrete type with no trait impl, and non-struct
   concrete types, reject loudly here instead of silently
   mismatching.  A borrowed coercion ([&dyn Trait] from
   [&Concrete]) heap-copies the concrete value behind the
   inner Rc, so writes through the trait object do not
   alias the original place: that downgrade warns.  A
   by-value coercion ([impl Trait]) moves the value into
   the inner Rc and dispatches through the vtable, which
   is the full semantics for the method shapes the BT
   dispatch supports. *)
let dyn_coerce_payload ctx span trait payload payload_vty ~borrowed :
    expr option =
  match payload_vty with
  | VDyn _ -> None
  | VOther (Rc_ty (_, elem)) when is_dyn_struct elem -> None
  | VOther (Box_ty elem) when is_dyn_struct elem -> None
  | VOther (Struct_ty concrete)
    when not (is_dyn_struct (Struct_ty concrete)) ->
      let tag =
        match Hashtbl.find_opt ctx.dyn_tags (trait, concrete) with
        | Some tag -> tag
        | None ->
            err span
              (Printf.sprintf
                 "no impl %s for %s (dyn/impl Trait coercion                   needs a declared trait and impl)"
                 trait concrete)
      in
      if not (List.mem trait ctx.bt_dyn_used) then
        ctx.bt_dyn_used <- trait :: ctx.bt_dyn_used;
      if borrowed then
        Sla_error.warn span
          (Printf.sprintf
             "&dyn %s argument heap-copies the %s value               behind the trait object (downgrade: writes               through the trait object do not alias the               original place)"
             trait concrete);
      Some
        (expr ~span
           (Struct_lit
              ( "__BtDyn_" ^ trait,
                [ ("tag", int_lit ~span tag);
                  ( "data",
                    expr ~span
                      (Cast
                         ( expr ~span
                             (Assoc_call
                                ( "Rc", "into_raw",
                                  [ expr ~span
                                      (Assoc_call
                                         ("Rc", "new", [ payload ])) ] )),
                           i64_ty )) ) ],
                None )))
  | VOther (Enum_ty _ | Generic_ty _) | VScalar _ ->
      err span
        (Printf.sprintf
           "dyn/impl Trait coercion to dyn %s from a             non-struct concrete value is not in the async             subset (concrete struct payloads only)"
           trait)
  | _ -> None

(* fix7-c / RattleDemos 100: coerce concrete arguments
   against [&dyn Trait] / [impl Trait] (fat-pointer)
   parameters of a known sync callee -- a free fn
   ([fn_sigs]) or a method ([method_sigs] / a dyn dispatch
   trait signature).  An [&dyn T] local forwarded bare
   ([via(d)]) takes the address of its fat-pointer home,
   no copy.  [Rc<dyn T>] parameters accept
   [Rc::new(Concrete)] the way the let construction does.
   Arity mismatches keep their existing loud paths in
   lowering, so the caller checks lengths first. *)
let coerce_dyn_args ctx span env (params : param list) pre args'
    arg_vtys : stmt list * expr list =
  let (pre, acc) =
    List.fold_left
      (fun (pre, acc) ((p : param), (arg', av)) ->
         let (extra, arg'') =
           if is_dyn_struct p.pty then
             let trait = dyn_trait_of p.pty in
             if p.pref then
               match (av, arg'.edesc) with
               | VDyn _, Ident _ -> ([], expr ~span (Ref arg'))
               | VDyn _, _ -> ([], arg')
               | _ ->
                   let payload =
                     match arg'.edesc with
                     | Ref a | Ref_mut a | Borrow a -> a
                     | _ -> arg'
                   in
                   (match
                      dyn_coerce_payload ctx span trait payload av
                        ~borrowed:true
                    with
                    | Some fat ->
                        let tmp = fresh ctx "dyntmp" in
                        ( [ stmt ~span
                              (Let (tmp, Some p.pty, fat)) ],
                          expr ~span (Ref (ident ~span tmp)) )
                    | None -> ([], arg'))
             else if p.pborrow then ([], arg')
             else
               match
                 dyn_coerce_payload ctx span trait arg' av
                   ~borrowed:false
               with
               | Some fat -> ([], fat)
               | None -> ([], arg')
           else
             match p.pty with
             | (Rc_ty (_, elem) | Box_ty elem)
               when is_dyn_struct elem && not p.pref -> (
                 let outer =
                   match p.pty with
                   | Rc_ty (Arc, _) -> "Arc"
                   | _ -> "Rc"
                 in
                 match arg'.edesc with
                 | Assoc_call
                     (("Rc" | "Box" | "Arc"), "new", [ payload ]) ->
                     let pvty =
                       match payload.edesc with
                       | Struct_lit (n, _, _) ->
                           VOther (Struct_ty n)
                       | Ident n -> (
                           match lookup env n with
                           | Some b -> b.bvty
                           | None -> VOther i64_ty)
                       | _ -> VOther i64_ty
                     in
                     (match
                        dyn_coerce_payload ctx span
                          (dyn_trait_of elem) payload pvty
                          ~borrowed:false
                      with
                      | Some fat ->
                          ( [],
                            expr ~span
                              (Assoc_call (outer, "new", [ fat ])) )
                      | None -> ([], arg'))
                 | _ -> ([], arg'))
             | _ -> ([], arg')
         in
         (pre @ extra, arg'' :: acc))
      (pre, [])
      (List.combine params (List.combine args' arg_vtys))
  in
  (pre, List.rev acc)

(* RattleDemos 101: coerce a rewritten return-position
   value (function tail / [return]) to the [impl Trait] /
   [dyn Trait] fat pointer.  [borrowed] is the [&dyn Trait]
   return, compat-only at the arming site: the payload's
   written [&] is stripped and the value heap-copies behind
   the trait object ([dyn_coerce_payload] warns).  An
   [if]/[match]/[unsafe] tail recurses into its branch
   tails, classifying a branch payload syntactically
   (struct literal, or a local of known type), extending
   the environment with each branch's sequential local bindings;
   anything else keeps its existing loud lowering mismatch.  A
   value that already is a fat pointer forwards unchanged. *)
let rec coerce_dyn_ret ctx span env trait ~borrowed (e : expr)
    (ev : vty) : expr =
  let rec payload_vty_of (x : expr) =
    match x.edesc with
    | Struct_lit (n, _, _) -> VOther (Struct_ty n)
    | Enum_lit (n, _, _) -> VOther (Enum_ty n)
    | Ident n -> (
        match lookup env n with
        | Some b -> b.bvty
        | None -> VOther i64_ty)
    | Ref a | Borrow a -> payload_vty_of a
    | _ -> VOther i64_ty
  in
  let coerce_block (b : block) =
    (* The block has already been rewritten, but its local bindings
       are not present in the enclosing return environment. Rebuild
       their type scope in source order, including aliases and
       shadowing, without rewriting or evaluating initializers twice. *)
    let block_env =
      List.fold_left
        (fun env (s : stmt) ->
           match s.sdesc with
           | Let (name, ann, init) | Let_const (name, ann, init) ->
               let ty =
                 match ann with
                 | Some ty -> Some ty
                 | None -> infer_ty ctx env init
               in
               { bname = name;
                 bvty = vty_of_ty (Option.value ty ~default:i64_ty);
                 bloc = LPlain } :: env
           | _ -> env)
        env b.stmts
    in
    match b.tail with
    | Some t ->
        let tv =
          match infer_ty ctx block_env t with
          | Some ty -> vty_of_ty ty
          | None -> VOther i64_ty
        in
        { b with
          tail =
            Some
              (coerce_dyn_ret ctx span block_env trait ~borrowed t tv) }
    | None -> b
  in
  match e.edesc with
  | If_expr (cond, then_b, else_b) ->
      { e with
        edesc =
          If_expr
            ( cond, coerce_block then_b,
              Option.map coerce_block else_b ) }
  | Match_expr (scrut, arms) ->
      { e with
        edesc =
          Match_expr
            ( scrut,
              List.map
                (fun (arm : match_arm) ->
                   { arm with body = coerce_block arm.body })
                arms ) }
  | Unsafe_expr b -> { e with edesc = Unsafe_expr (coerce_block b) }
  | _ ->
      let (payload, pv) =
        if borrowed then
          match e.edesc with
          | Ref a | Borrow a -> (a, payload_vty_of a)
          | _ -> (
              match ev with
              | VOther (Ref_ty (Struct_ty n)) ->
                  (e, VOther (Struct_ty n))
              | _ -> (e, ev))
        else (e, ev)
      in
      let pv =
        match pv with
        | VOther ty when ty = i64_ty -> payload_vty_of payload
        | _ -> pv
      in
      (match
         dyn_coerce_payload ctx span trait payload pv ~borrowed
       with
       | Some fat -> fat
       | None -> e)

let rec rw_expr ctx mode env ~allow_await (e : expr) :
    stmt list * expr * vty =
  let span = e.espan in
  let rw = rw_expr ctx mode env ~allow_await in
  let rw_noawait = rw_expr ctx mode env ~allow_await:false in
  let rw_list es =
    let (pre, es', vtys) =
      List.fold_left
        (fun (pre, es', vtys) e ->
           let (p, e', v) = rw e in
           (pre @ p, es' @ [ e' ], vtys @ [ v ]))
        ([], [], []) es
    in
    (pre, es', vtys)
  in
  match e.edesc with
  | Int_lit (_, Some p) -> ([], e, VScalar (Prim p))
  | Int_lit _ -> ([], e, VScalar i64_ty)
  | Float_lit (_, suf) ->
      ([], e, VScalar (Prim (Option.value suf ~default:Sa_types.F64)))
  | String_lit _ -> ([], e, VScalar (Prim Sa_types.Ptr))
  | Bool_lit _ -> ([], e, VScalar bool_ty)
  | Ident name -> (
      match lookup env name with
      | Some b -> ([], read_binding span b, b.bvty)
      | None -> (
          (* rt2sa shardB: a top-level static reference keeps
             its declared classification (Mutex lock, guard
             payload, ...); the lowering materialises the
             unique storage behind the bare name. *)
          match List.assoc_opt name !static_vtys with
          | Some v -> ([], e, v)
          | None
            when name = "UNIX_EPOCH"
                 && Sla_error.is_rattle_compat () ->
              (* shardP: bare [UNIX_EPOCH] (the
                 [use std::time::UNIX_EPOCH] shape) is the
                 generated [__SlaSystemTime] at zero unix ns.
                 A local binding or static of the same name
                 shadows it above. *)
              ( [],
                expr ~span
                  (Struct_lit
                     ( "__SlaSystemTime",
                       [ ("ns", int_lit ~span 0) ],
                       None )),
                VOther (Struct_ty "__SlaSystemTime") )
          | None -> ([], e, VOther i64_ty)))
  | Await inner ->
      if not allow_await then
        err span
          "await in this position is not in the async subset \
           (await a future in statement position)";
      let (pre, inner', v) = rw_noawait inner in
      let elem = elem_of_vty span v in
      (* Sync block-on: poll until ready, then extract. *)
      let fname = fresh ctx "f" in
      let poll_call =
        expr ~span
          (Call ("__sla_fut_poll", [ expr ~span (Borrow (ident ~span fname)) ]))
      in
      let pre =
        pre
        @ [ stmt ~span (Let (fname, Some fut_struct_ty, inner'));
            stmt ~span
              (While
                 ( expr ~span (Unary (Not, poll_call)),
                   { stmts = []; tail = None } )) ]
      in
      (pre, extract span elem (ident ~span fname),
       (match elem with
        | Struct_ty "__SlaPair" -> VPair
        | Struct_ty "__SlaEither" -> VEither
        | ty -> VScalar ty))
  | Go_spawn (supervised, call) ->
      rw_go_spawn ctx mode env span supervised call
  | Call (name, args) -> (
      let user_defined = Hashtbl.mem ctx.fns name in
      match (name, args) with
      | ("monitor", [ h ]) when not user_defined ->
          let (pre, h', hv) = rw h in
          (match hv with
           | VGoHandle -> ()
           | _ ->
               err span
                 "monitor takes a go task handle in the \
                  go/Chan subset");
          ctx.go_chan_used <- true;
          let elem =
            Generic_ty
              ("__SlaTuple", [ Prim Sa_types.U64; Prim Sa_types.I32 ])
          in
          ignore (register_chan_payload ctx span elem);
          let chname = fresh ctx "monchan" in
          let spawn_call =
            expr ~span
              (Call
                 ( "__sla_monitor_worker",
                   [ h'; ident ~span chname ] ))
          in
          let (pre2, _handle, _) =
            rw_go_spawn ctx mode env span false spawn_call
          in
          ( pre
            @ [ stmt ~span
                  (Let
                     ( chname, Some (Prim Sa_types.U64),
                       expr ~span
                         (Call
                            ( "__sla_chan_make",
                              [ int_lit ~span 1 ] )) )) ]
            @ pre2,
            ident ~span chname, VChan elem )
      | ("monitor", _) when not user_defined ->
          err span "monitor takes one go task handle"
      | ("sched_block_on_timeout", [ fut; ms ]) when not user_defined ->
          let (pre, fut', fv) = rw fut in
          let elem = elem_of_vty span fv in
          let (pre2, ms', _) = rw ms in
          ctx.go_chan_used <- true;
          let fname = fresh ctx "f" in
          let deadline = fresh ctx "deadline" in
          let poll_call =
            expr ~span
              (Call
                 ("__sla_fut_poll", [ expr ~span (Borrow (ident ~span fname)) ]))
          in
          let pre =
            pre @ pre2
            @ [ stmt ~span (Let (fname, Some fut_struct_ty, fut'));
                stmt ~span
                  (Let
                     ( deadline, Some i64_ty,
                       expr ~span
                         (Binary
                            ( Add,
                              expr ~span
                                (Cast
                                   ( expr ~span
                                       (Call
                                          ("sa_time_instant_ns", [])),
                                     i64_ty )),
                              expr ~span
                                (Binary
                                   ( Mul,
                                     expr ~span (Cast (ms', i64_ty)),
                                     int_lit ~span 1000000 )) )) ));
                stmt ~span
                  (While
                     ( expr ~span (Unary (Not, poll_call)),
                       { stmts =
                           [ stmt ~span
                               (Expr_stmt
                                  (expr ~span
                                     (If_expr
                                        ( expr ~span
                                            (Binary
                                               ( Gt,
                                                 expr ~span
                                                   (Cast
                                                      ( expr ~span
                                                          (Call
                                                             ( "sa_time_instant_ns",
                                                               [] )),
                                                        i64_ty )),
                                                 ident ~span deadline )),
                                          { stmts =
                                              [ stmt ~span
                                                  (Expr_stmt
                                                     (expr ~span
                                                        (Call
                                                           ( "panic",
                                                             [ int_lit
                                                                 ~span
                                                                 9405 ] )))) ];
                                            tail = None },
                                          None ))));
                             stmt ~span
                               (Expr_stmt
                                  (expr ~span
                                     (Call
                                        ( "sa_task_sleep_ns",
                                          [ int_lit ~span 100000 ] )))) ];
                         tail = None } )) ]
          in
          ( pre, extract span elem (ident ~span fname),
            (match elem with
             | Struct_ty "__SlaPair" -> VPair
             | Struct_ty "__SlaEither" -> VEither
             | ty -> VScalar ty) )
      | ("sched_block_on_timeout", _) when not user_defined ->
          err span
            "sched_block_on_timeout takes a future and a \
             millisecond budget"
      | ("done_new", []) when not user_defined ->
          ctx.go_chan_used <- true;
          ignore
            (register_chan_payload ctx span (Prim Sa_types.U64));
          ( [],
            expr ~span
              (Call ("__sla_chan_make", [ int_lit ~span 1 ])),
            VChan (Prim Sa_types.U64) )
      | ("done_signal", [ ch ]) when not user_defined ->
          let (pre, ch', cv) = rw ch in
          (match cv with
           | VChan _ -> ()
           | _ -> err span "done_signal takes a done channel");
          ctx.go_chan_used <- true;
          ( pre,
            expr ~span (Call ("__sla_chan_close_quiet", [ ch' ])),
            VScalar (Prim Sa_types.Void) )
      | ("is_done", [ ch ]) when not user_defined ->
          let (pre, ch', cv) = rw ch in
          (match cv with
           | VChan _ -> ()
           | _ -> err span "is_done takes a done channel");
          ctx.go_chan_used <- true;
          ( pre,
            expr ~span
              (Field
                 ( expr ~span (Call ("__sla_chan_try_recv", [ ch' ])),
                   "ready" )),
            VScalar bool_ty )
      | ("panic", [ arg ])
        when ctx.supervised_used && not user_defined ->
          (* Z2 supervised trap: [panic(code)] /
             [panic("msg")] becomes the two-argument
             trap-or-panic form.  Lowering calls
             [__sla_trap_or_panic], which records the trap
             in the supervised task armed in TLS and exits
             the thread, or panics exactly as before when no
             supervised task is armed (main thread, plain
             [go] worker).  The call keeps the name [panic]
             so never-returning detection is unchanged. *)
          let (pre, arg', _) = rw arg in
          let (code, msg) =
            match arg.edesc with
            | String_lit _ -> (int_lit ~span 101, arg')
            | _ ->
                ( arg',
                  expr ~span (String_lit "") )
          in
          ( pre,
            expr ~span (Call ("panic", [ code; msg ])),
            VOther i64_ty )
      | ("sa_task_trap_info", [ h; a_code; a_ptr; a_len ]) ->
          (* Z2: supervised trap readback (original
             [sa_task_trap_info(handle, &code, &msg_ptr,
             &msg_len)]): writes the held trap code/message
             through the out places and consumes the handle;
             a second read, a clean task, or an unfinished
             task returns nonzero. *)
          let (pre, h', _hv) = rw h in
          ctx.go_chan_used <- true;
          let out_place a =
            match a.edesc with
            | Borrow e | Ref e | Ref_mut e -> e
            | _ ->
                err span
                  "sa_task_trap_info out arguments must be &place (e.g. &code, &msg_ptr, &msg_len)"
          in
          let (pre2, outs) =
            List.fold_left
              (fun (pre, acc) a ->
                 let (p, e', _) = rw (out_place a) in
                 (pre @ p, acc @ [ expr ~span (Ref_mut e') ]))
              (pre, []) [ a_code; a_ptr; a_len ]
          in
          ( pre2,
            expr ~span
              (Call ("__sla_go_trap_info", h' :: outs)),
            VScalar (Prim Sa_types.I32) )
      | ("sa_task_trap_info", _) ->
          err span
            "sa_task_trap_info takes a task handle and three out places (&code, &msg_ptr, &msg_len)"
      | ("sa_task_join", [ h ]) ->
          let (pre, h', hv) = rw h in
          (match hv with
           | VGoHandle ->
               ctx.go_chan_used <- true;
               ( pre,
                 expr ~span (Call ("__sla_go_join", [ h' ])),
                 VScalar (Prim Sa_types.I32) )
           | _ ->
               ( pre,
                 expr ~span (Call ("sa_task_join", [ h' ])),
                 VScalar (Prim Sa_types.I32) ))
      | _ -> (
      match (name, args) with
      | ("delay_ms", [ ms ]) when not user_defined ->
          (* BE timer future: deadline stamped at
             construction into slot 0 (monotonic ns). *)
          let (pre, ms', _) = rw ms in
          let deadline =
            expr ~span
              (Binary
                 ( Add,
                   expr ~span
                     (Cast
                        ( expr ~span
                            (Call ("sa_time_instant_ns", [])),
                          i64_ty )),
                   expr ~span
                     (Binary
                        ( Mul,
                          expr ~span (Cast (ms', i64_ty)),
                          int_lit ~span 1000000 )) ))
          in
          ( pre,
            fut_lit span ~kind:5 ~stage:0 ~value:(int_lit ~span 0)
              ~slots:[ (0, deadline) ] ~child:None ~child2:None,
            VFut (Prim Sa_types.I32) )
      | ("delay_ms", _) when not user_defined ->
          err span "delay_ms takes one argument (milliseconds)"
      | ("thread_sleep", [ ms ]) when not user_defined ->
          let (pre, ms', _) = rw ms in
          ( pre @ [ sleep_stmt span ms' ],
            int_lit ~span 0,
            VScalar (Prim Sa_types.Void) )
      | ("thread_sleep", _) when not user_defined ->
          err span "thread_sleep takes one argument (a Duration)"
      | ("vec", _ :: _) when not user_defined -> (
          let (pre, args', vtys) = rw_list args in
          match vtys with
          | VFut elem :: _
            when List.for_all
                   (function VFut _ -> true | _ -> false)
                   vtys ->
              (* BE future queue: [vec(f1, f2, ...)] is a
                 [Vec<future<T>>] pushed in written order
                 (pop therefore drains LIFO, as the
                 original while-let queue test observes
                 only the sum). *)
              let vname = fresh ctx "queue" in
              let pushes =
                List.map
                  (fun a' ->
                     stmt ~span
                       (Expr_stmt
                          (expr ~span
                             (Method_call
                                (ident ~span vname, "push", [ a' ])))))
                  args'
              in
              ( pre
                @ [ stmt ~span
                      (Let
                         ( vname, Some (Vec_ty fut_struct_ty),
                           expr ~span
                             (Assoc_call ("Vec", "new", [])) )) ]
                @ pushes,
                ident ~span vname,
                VVecFut elem )
          | _ ->
              (pre, expr ~span (Call (name, args')), VOther i64_ty))
      | ("stack_alloc", []) when not user_defined ->
          (* BT Pin: the pinned slot is the future value
             itself; PIN_MUT_NEW assigns into it. *)
          ( [],
            fut_lit span ~kind:1 ~stage:0 ~value:(int_lit ~span 0)
              ~slots:[] ~child:None ~child2:None,
            VPinned i64_ty )
      | ("PIN_MUT_GET_MUT", [ a ]) when not user_defined -> (
          let (pre, a', av) = rw a in
          match av with
          | VPinned elem -> (pre, a', VFut elem)
          | _ ->
              err span
                "PIN_MUT_GET_MUT takes a pinned future slot \
                 (stack_alloc + PIN_MUT_NEW)")
      | ("PIN_MUT_NEW", _) when not user_defined ->
          err span
            "PIN_MUT_NEW is a statement form in the async \
             subset (pin a future local, then poll it)"
      | ("FUTURE_READY_POLL_STATE", [ a ]) when not user_defined -> (
          let (pre, a', av) = rw a in
          let elem = elem_of_vty span av in
          if not (is_place a') then
            err span
              "FUTURE_READY_POLL_STATE needs a future place \
               (a pinned local)";
          let rname = fresh ctx "pollr" in
          let pre =
            pre
            @ [ stmt ~span
                  (Let
                     ( rname, Some bool_ty,
                       expr ~span
                         (Call
                            ( "__sla_fut_poll",
                              [ expr ~span (Borrow a') ] )) )) ]
          in
          ( pre,
            expr ~span
              (Struct_lit
                 ( "__SlaPoll",
                   [ ( "ready",
                       expr ~span
                         (If_expr
                            ( ident ~span rname,
                              { stmts = [];
                                tail = Some (int_lit ~span 1) },
                              Some
                                { stmts = [];
                                  tail = Some (int_lit ~span 0) } )) );
                     ("value", expr ~span (Field (a', "value"))) ],
                   None )),
            VPoll elem ))
      | ("FUTURE_READY_POLL_STATE", _) when not user_defined ->
          err span "FUTURE_READY_POLL_STATE takes one argument"
      | (("POLL_IS_READY" | "POLL_IS_PENDING" | "POLL_VALUE"), [ a ])
        when not user_defined -> (
          let (pre, a', av) = rw a in
          let elem = match av with VPoll t -> t | _ -> i64_ty in
          match name with
          | "POLL_VALUE" ->
              ( pre,
                of_i64 span elem (expr ~span (Field (a', "value"))),
                (match elem with
                 | Rc_ty _ | Box_ty _ -> VOther elem
                 | ty -> VScalar ty) )
          | "POLL_IS_READY" ->
              ( pre,
                expr ~span
                  (Binary
                     (Eq, expr ~span (Field (a', "ready")),
                      int_lit ~span 1)),
                VScalar bool_ty )
          | _ ->
              ( pre,
                expr ~span
                  (Binary
                     (Ne, expr ~span (Field (a', "ready")),
                      int_lit ~span 1)),
                VScalar bool_ty ))
      | ("PTR_NULL", []) when not user_defined ->
          ( [],
            expr ~span (Cast (int_lit ~span 0, Raw_ptr)),
            VOther Raw_ptr )
      | ("RAW_WAKER_NEW", [ a; b ]) when not user_defined ->
          let (pre, _, _) = rw_list [ a; b ] in
          (pre, int_lit ~span 0, VScalar i64_ty)
      | (("WAKER_FROM_RAW" | "CONTEXT_FROM_WAKER"), [ a ])
        when not user_defined ->
          let (pre, _, _) = rw a in
          (pre, int_lit ~span 0, VScalar i64_ty)
      | ("THREAD_SLEEP_MS", [ a ]) when not user_defined ->
          let (pre, a', _) = rw a in
          ( pre @ [ sleep_stmt span a' ],
            int_lit ~span 0,
            VScalar (Prim Sa_types.Void) )
      | _ when
          (not user_defined)
          && (match lookup env name with
              | Some { bvty = VGuard _; _ } -> true
              | _ -> false) ->
          (* rt2sa shardI: a bound guard called by name
             ([let g = emit.lock(); g(line)], try_lock's
             [Ok(guard) => guard(line)]) parses as a plain
             [Call]; it is the payload callable through
             DerefMut, like the [Apply] guard callee. *)
          let elem =
            match lookup env name with
            | Some { bvty = VGuard elem; _ } -> elem
            | _ -> i64_ty
          in
          let base =
            match lookup env name with
            | Some b -> read_binding span b
            | None -> ident ~span name
          in
          let (pre, args', _) = rw_list args in
          ( pre,
            expr ~span
              (Apply (mutex_payload_place span elem base, args')),
            VOther i64_ty )
      | _ ->
          let (pre, args', arg_vtys) = rw_list args in
          (* shardO: the translator's string helpers
             ([__rt2sa_ends_with_str] etc. from p0d str
             rewrites) take [&str]; a [Cow<str>] argument
             ([path.to_string_lossy().ends_with(..)])
             materialises through [into_owned] first. *)
          let args' =
            if
              String.length name > 8
              && String.sub name 0 8 = "__rt2sa_"
            then
              List.map2
                (fun a' av ->
                   match av with
                   | VOther (Struct_ty "__SlaCowStr") ->
                       expr ~span
                         (Method_call (a', "into_owned", []))
                   | VOther
                       ( Ref_ty (Struct_ty "__SlaCowStr")
                       | Mut_ref_ty (Struct_ty "__SlaCowStr") ) ->
                       let inner =
                         match a'.edesc with
                         | Ref i | Ref_mut i | Borrow i -> i
                         | _ -> a'
                       in
                       expr ~span
                         (Method_call (inner, "into_owned", []))
                   | _ -> a')
                args' arg_vtys
            else args'
          in
          (* fix7-c (RattleDemos 90/91): coerce concrete
             arguments against [&dyn Trait] / [impl Trait]
             parameters of a known sync fn; see
             [coerce_dyn_args].  Extern/async callees and
             arity mismatches keep their existing loud
             paths. *)
          let (pre, args') =
            match Hashtbl.find_opt ctx.fn_sigs name with
            | Some (params, _, false, false)
              when List.length params = List.length args' ->
                coerce_dyn_args ctx span env params pre args'
                  arg_vtys
            | _ -> (pre, args')
          in
          let v =
            match Hashtbl.find_opt ctx.fns name with
            | Some { async_ret = Some elem; _ } -> VFut elem
            | Some info -> info.sync_ret
            | None -> VOther i64_ty
          in
          (pre, expr ~span (Call (name, args')), v)))
  | Method_call (recv, mname, args) -> (
      (* slabob r7f: array [.map] expansion.  A fixed array
         (literal, repeat, or a place/call of array type)
         mapped with a one-parameter closure -- including a
         constructor/associated-function value, which the
         parser already turned into [|x| Mutex::new(x)], and
         a plain function name ([.map(rl)]) -- expands to
         the array literal of per-element applications, in
         element order.  Substituting the element expression
         for the parameter is what lets [Mutex::new] see
         each tuple literal and infer its element type
         (with cross-use hints for [Vec::new()] fields);
         a parameter used zero times evaluates and drops
         the element, several times requires a pure-copy
         element or binds it once to a temporary (a tuple
         literal used several times rejects loudly, as it
         cannot be bound without a tuple type).  Option /
         Result / iterator [.map] receivers are not arrays
         and keep their existing paths. *)
      let array_map =
        match (mname, args) with
        | "map", [ arg ] -> (
            let closure =
              match arg.edesc with
              | Closure ([ p ], _cret, body) ->
                  (match p.cpty with
                   | Some _ ->
                       Sla_error.warn arg.espan
                         "array map closure parameter type                           annotation is not checked against                           the element type (proof omitted)"
                   | None -> ());
                  Some (p.cpname, body)
              | Ident f when lookup env f = None ->
                  let p =
                    Printf.sprintf "__sla_mapfn%d"
                      span.Sla_error.start
                  in
                  Some
                    ( p,
                      expr ~span
                        (Call (f, [ ident ~span p ])) )
              | _ -> None
            in
            match closure with
            | None -> None
            | Some (pname, body) -> (
                let elems_opt =
                  match recv.edesc with
                  | Array_lit elems -> Some ([], env, elems)
                  | Array_repeat (v, n) ->
                      if n > 1 && not (pure_copy_expr v) then
                        err span
                          "array repeat element is not a pure \
                           copy in the array map subset \
                           ([v; n].map(..) would evaluate v \
                           n times)";
                      Some ([], env, List.init n (fun _ -> v))
                  | _ -> (
                      (* slabob r9r: the receiver may be a
                         container element struct
                         ([__SlaArr3_f32] from [px.at(i)],
                         bob mesh.rt:39) or a borrow of one /
                         of a plain array; element reads are
                         numeric fields there, indices on a
                         plain array.  The result is the array
                         literal of mapped elements either
                         way. *)
                      let recv_ty = infer_ty ctx env recv in
                      let shape =
                        match recv_ty with
                        | Some (Array_ty (elem_ty, n)) ->
                            Some (Array_ty (elem_ty, n), n, false)
                        | Some
                            ( Ref_ty (Array_ty (elem_ty, n))
                            | Mut_ref_ty (Array_ty (elem_ty, n)) ) ->
                            (* A borrow produced by [at]/index
                               into a container is the element
                               struct in mono/lowering, however
                               this light typing spells it
                               [[T; n]]; a named array borrow
                               stays a plain array. *)
                            let numeric =
                              match recv.edesc with
                              | Method_call _ | Index _ -> true
                              | _ -> false
                            in
                            Some (Array_ty (elem_ty, n), n, numeric)
                        | Some
                            ( Struct_ty name
                            | Ref_ty (Struct_ty name)
                            | Mut_ref_ty (Struct_ty name) )
                          when String.length name > 8
                               && String.sub name 0 8 = "__SlaArr"
                               && List.mem_assoc name
                                    !pair_structs ->
                            let fields =
                              List.assoc name !pair_structs
                            in
                            Some
                              ( Struct_ty name,
                                List.length fields, true )
                        | _ -> None
                      in
                      match shape with
                      | Some (_ann_ty, n, numeric_fields) ->
                          if n = 0 then
                            err span
                              "cannot infer the array map \
                               result element type of an empty \
                               array in the async subset";
                          let elem_read base i =
                            if numeric_fields then
                              expr ~span
                                (Field (base, string_of_int i))
                            else
                              expr ~span
                                (Index (base, int_lit ~span i))
                          in
                          (match recv.edesc with
                           | Ident _ | Field _ | Index _
                           | Method_call
                               (_, ("at" | "at_mut"), [ _ ]) ->
                               (* [at(i)] is a place read; reading
                                  its fields directly avoids a
                                  synthetic binding, whose pre
                                  statements a closure body would
                                  drop (bob mesh.rt:39 closure). *)
                               Some
                                 ( [], env,
                                   List.init n (elem_read recv) )
                           | _ ->
                               let (pre, recv', rv) = rw recv in
                               let tmp = fresh ctx "maparr" in
                               Some
                                 ( pre
                                   @ [ stmt ~span
                                         (Let
                                            ( tmp, recv_ty,
                                              recv' )) ],
                                   { bname = tmp; bvty = rv;
                                     bloc = LPlain }
                                   :: env,
                                   List.init n
                                     (elem_read (ident ~span tmp)) ))
                      | None -> None)
                in
                match elems_opt with
                | None -> None
                | Some (_, _, []) ->
                    err span
                      "cannot infer the array map result \
                       element type of an empty array in the \
                       async subset"
                | Some (pre0, env', elems) ->
                    let (pre, results, vtys) =
                      List.fold_left
                        (fun (pre, results, vtys) elem ->
                           let (body', uses) =
                             if pname = "_" then (body, 0)
                             else subst_ident pname elem body
                           in
                           let (pre1, env'', body'') =
                             if uses = 1 || pure_copy_expr elem
                             then ([], env', body')
                             else if uses = 0 then
                               (* Evaluate and drop the element,
                                  as Rust does. *)
                               let (p, elem', _) =
                                 rw_expr ctx mode env'
                                   ~allow_await:false elem
                               in
                               ( p
                                 @ [ stmt ~span
                                       (Expr_stmt elem') ],
                                 env', body' )
                             else
                               match elem.edesc with
                               | Array_lit _ -> (
                                   (* Bind the tuple once under
                                      its tuple type so field
                                      reads share one value. *)
                                   let tys =
                                     match infer_ty ctx env' elem with
                                     | Some
                                         (Generic_ty
                                            ("__SlaTuple", tys)) ->
                                         Some tys
                                     | Some (Array_ty (t, n)) ->
                                         Some
                                           (List.init n
                                              (fun _ -> t))
                                     | _ -> None
                                   in
                                   match tys with
                                   | None ->
                                       err span
                                         "array map closure uses \
                                          a tuple element \
                                          several times in the \
                                          async subset and its \
                                          field types are not \
                                          inferable (bind the \
                                          fields first)"
                                   | Some tys ->
                                       let (p, elem', _) =
                                         rw_expr ctx mode env'
                                           ~allow_await:false elem
                                       in
                                       let tmp =
                                         fresh ctx "mapelem"
                                       in
                                       let ann =
                                         Generic_ty
                                           ("__SlaTuple", tys)
                                       in
                                       let (body'', _) =
                                         subst_ident pname
                                           (ident ~span tmp) body
                                       in
                                       ( p
                                         @ [ stmt ~span
                                               (Let
                                                  ( tmp,
                                                    Some
                                                      (rewrite_ty
                                                         ann),
                                                    elem' )) ],
                                         { bname = tmp;
                                           bvty = vty_of_ty ann;
                                           bloc = LPlain }
                                         :: env',
                                         body'' ))
                               | _ ->
                                   let (p, elem', ev) =
                                     rw_expr ctx mode env'
                                       ~allow_await:false elem
                                   in
                                   let tmp =
                                     fresh ctx "mapelem"
                                   in
                                   let ann =
                                     match ev with
                                     | VOther ty when ty = i64_ty ->
                                         None
                                     | _ ->
                                         Some
                                           (rewrite_ty
                                              (ty_of_vty ev))
                                   in
                                   let (body'', _) =
                                     subst_ident pname
                                       (ident ~span tmp) body
                                   in
                                   ( p
                                     @ [ stmt ~span
                                           (Let
                                              (tmp, ann, elem')) ],
                                     { bname = tmp; bvty = ev;
                                       bloc = LPlain }
                                     :: env',
                                     body'' )
                           in
                           let (p, result, v) =
                             rw_expr ctx mode env''
                               ~allow_await:false body''
                           in
                           ( pre @ pre1 @ p,
                             results @ [ result ], vtys @ [ v ] ))
                        (pre0, [], []) elems
                    in
                    let concrete =
                      List.filter_map
                        (function
                          | VOther ty when ty = i64_ty -> None
                          | v -> Some (ty_of_vty v))
                        vtys
                    in
                    let elem_ty =
                      match concrete with
                      | [] ->
                          Sla_error.warn span
                            "array map result element type                              not inferable; classified as i64                              (proof omitted)";
                          i64_ty
                      | t :: rest ->
                          if List.for_all (fun u -> u = t) rest
                          then t
                          else
                            err span
                              "array map closure returns \
                               inconsistent element types in \
                               the async subset"
                    in
                    Some
                      ( pre,
                        expr ~span (Array_lit results),
                        VOther
                          (Array_ty (elem_ty, List.length elems)) )))
        | _ -> None
      in
      match array_map with
      | Some result -> result
      | None -> (
      let (pre, recv', rv) = rw recv in
      let (pre2, args', arg_vtys) = rw_list args in
      (* BT dyn dispatch: [obj.m()] on a fat pointer, an
         [Rc<dyn T>] or a [Box<dyn T>] (same representation)
         calls the generated dispatch fn with (tag, data). *)
      let dyn_trait =
        match rv with
        | VDyn t -> Some (t, recv')
        | VOther (Rc_ty (_, elem)) when is_dyn_struct elem ->
            Some (dyn_trait_of elem, recv')
        | _ -> None
      in
      match dyn_trait with
      | Some (t, base)
        when (match Hashtbl.find_opt ctx.traits t with
              | Some ms -> List.exists (fun (n, _, _, _) -> n = mname) ms
              | None -> false) ->
          if not (List.mem t ctx.bt_dyn_used) then
            ctx.bt_dyn_used <- t :: ctx.bt_dyn_used;
          let ret =
            match Hashtbl.find_opt ctx.traits t with
            | Some ms -> (
                match List.find_opt (fun (n, _, _, _) -> n = mname) ms with
                | Some (_, _, r, _) -> r
                | None -> i64_ty)
            | None -> i64_ty
          in
          (* RattleDemos 100: a trait method's own
             [&dyn Trait] / [impl Trait] arguments coerce
             against the trait signature, like a free fn. *)
          let (pre2, args') =
            match Hashtbl.find_opt ctx.traits t with
            | Some ms -> (
                match
                  List.find_opt (fun (n, _, _, _) -> n = mname) ms
                with
                | Some (_, params, _, _)
                  when List.length params = List.length args' ->
                    coerce_dyn_args ctx span env params pre2 args'
                      arg_vtys
                | _ -> (pre2, args'))
            | None -> (pre2, args')
          in
          ( pre @ pre2,
            expr ~span
              (Call
                 ( "__bt_dyn_" ^ t ^ "_" ^ mname ^ "_dispatch",
                   expr ~span (Field (base, "tag"))
                   :: expr ~span (Field (base, "data"))
                   :: args' )),
            vty_of_ty ret )
      | _ -> (
          (* slabob r7e receiver normalisation: [&Mutex<T>]
             locks like [Mutex<T>] (field access goes through
             the reference), and a guard method call is a
             method call on the payload place
             [the dereferenced payload box], so [guard.at_mut(i)] /
             [guard.push(x)] / [guard.is_err()] resolve on T.
             [guard.unwrap()] stays the Rust-style identity. *)
          let (recv', rv, mutex_ref) =
            match (rv, mname) with
            | VGuard _, "unwrap" -> (recv', rv, false)
            | VGuard elem, _ ->
                ( mutex_payload_place span elem recv',
                  vty_of_ty elem, false )
            | VMutexRef elem, _ -> (recv', VMutex elem, true)
            | VOther (Ref_ty (Generic_ty ("Mutex", [ elem ]))), _
            | VOther (Mut_ref_ty (Generic_ty ("Mutex", [ elem ]))), _ ->
                (recv', VMutex elem, true)
            | VOther (Ref_ty (Struct_ty name)), _
            | VOther (Mut_ref_ty (Struct_ty name)), _
              when String.length name > 10
                   && String.sub name 0 10 = "__BtMutex_" -> (
                match vty_of_ty (Struct_ty name) with
                | VMutex elem -> (recv', VMutex elem, true)
                | _ -> (recv', rv, false))
            (* rt2sa shardI: [Arc<Mutex<T>>.lock()] (sqrequest
               Channel: [(self.inner.lock().read)(...)], the dyn
               FnMut field call).  The mutex struct rides inline
               in the Rc payload, so the guard construction below
               reads [handle]/[data] through one deref of the
               handle; the receiver expression is duplicated
               into those two field reads exactly as a plain
               [Mutex] receiver already is.  [Weak] is excluded:
               it must [upgrade] first.  Only [lock]/[try_lock]
               take this path, so [clone] and the rest of the
               handle surface keep their [VOther (Rc_ty ..)]
               classification; [into_inner] through an [Arc]
               stays a loud error downstream. *)
            | VOther (Rc_ty ((Rc | Arc), Struct_ty name)),
              ("lock" | "try_lock")
              when String.length name > 10
                   && String.sub name 0 10 = "__BtMutex_" -> (
                match vty_of_ty (Struct_ty name) with
                | VMutex elem ->
                    ( expr ~span (Deref recv'), VMutex elem, true )
                | _ -> (recv', rv, false))
            | VOther (Rc_ty ((Rc | Arc), Generic_ty ("Mutex", [ elem ]))),
              ("lock" | "try_lock") ->
                (expr ~span (Deref recv'), VMutex elem, true)
            | VOther
                ( (Ref_ty (Rc_ty ((Rc | Arc), Struct_ty name))
                  | Mut_ref_ty (Rc_ty ((Rc | Arc), Struct_ty name))) ),
              ("lock" | "try_lock")
              when String.length name > 10
                   && String.sub name 0 10 = "__BtMutex_" -> (
                match vty_of_ty (Struct_ty name) with
                | VMutex elem ->
                    ( expr ~span
                        (Deref (expr ~span (Deref recv'))),
                      VMutex elem, true )
                | _ -> (recv', rv, false))
            (* shardL: [Arc<Mutex<T>>.lock()] derefs like Rust
               Deref; the guard fields read through the Arc
               handle exactly like the explicit deref form. *)
            | VOther (Rc_ty (_, Struct_ty name)), ("lock" | "try_lock" | "into_inner")
              when String.length name > 10
                   && String.sub name 0 10 = "__BtMutex_" -> (
                match vty_of_ty (Struct_ty name) with
                | VMutex elem ->
                    (expr ~span (Deref recv'), VMutex elem, false)
                | _ -> (recv', rv, false))
            | VOther (Rc_ty (_, Generic_ty ("Mutex", [ elem ]))), ("lock" | "try_lock" | "into_inner") ->
                (expr ~span (Deref recv'), VMutex elem, false)
            (* shardL: Condvar behind Arc/& (tuple destructure
               [&*queue] binds [&Condvar]). *)
            | VOther (Struct_ty "__BtCondvar"), ("wait" | "notify_one" | "notify_all") ->
                (recv', VCondvar, false)
            | VOther
                (Rc_ty (_, Struct_ty "__BtCondvar")
                | Ref_ty (Struct_ty "__BtCondvar")
                | Mut_ref_ty (Struct_ty "__BtCondvar")), ("wait" | "notify_one" | "notify_all") ->
                (recv', VCondvar, false)
            | _ -> (recv', rv, false)
          in
          match (rv, mname) with
          | (VChan elem, "send") -> (
              match args' with
              | [ v' ] ->
                  (match mode with
                   | Async _ ->
                       err span
                         "blocking ch.send inside an async fn \
                          is not in the go/Chan subset (original \
                          R2: use select with default)"
                   | Sync -> ());
                  let (pack_pre, w0, w1) =
                    chan_pack ctx span elem v'
                  in
                  ( pre @ pre2 @ pack_pre,
                    expr ~span
                      (Call
                         ("__sla_chan_send_words", [ recv'; w0; w1 ])),
                    VScalar (Prim Sa_types.Void) )
              | _ -> err span "ch.send takes one argument")
          | (VChan elem, "recv") -> (
              match args' with
              | [] ->
                  (match mode with
                   | Async _ ->
                       err span
                         "blocking ch.recv inside an async fn \
                          is not in the go/Chan subset (original \
                          R2: use select with default)"
                   | Sync -> ());
                  ignore (register_chan_payload ctx span elem);
                  let words = fresh ctx "chanwords" in
                  let (unpack_pre, value') =
                    chan_unpack ctx span elem
                      (expr ~span (Field (ident ~span words, "w0")))
                      (expr ~span (Field (ident ~span words, "w1")))
                  in
                  ( pre @ pre2
                    @ [ stmt ~span
                          (Let
                             ( words,
                               Some (Struct_ty "__SlaChanWords"),
                               expr ~span
                                 (Call
                                    ( "__sla_chan_recv_words",
                                      [ recv' ] )) )) ]
                    @ unpack_pre,
                    expr ~span
                      (Struct_lit
                         ( chan_recv_name elem,
                           [ ("0", value');
                             ( "1",
                               expr ~span
                                 (Field (ident ~span words, "closed")) )
                           ],
                           None )),
                    VChanRecv elem )
              | _ -> err span "ch.recv takes no arguments")
          | (VChan _, "close") ->
              ctx.go_chan_used <- true;
              ( pre @ pre2,
                expr ~span (Call ("__sla_chan_close", [ recv' ])),
                VScalar (Prim Sa_types.Void) )
          | (VChan _, "destroy") ->
              ctx.go_chan_used <- true;
              ( pre @ pre2,
                expr ~span (Call ("__sla_chan_destroy", [ recv' ])),
                VScalar (Prim Sa_types.Void) )
          | (VChan _, "len") ->
              ctx.go_chan_used <- true;
              ( pre @ pre2,
                expr ~span (Call ("__sla_chan_len", [ recv' ])),
                VScalar (Prim Sa_types.U64) )
          | (VChan _, "cap") ->
              ctx.go_chan_used <- true;
              ( pre @ pre2,
                expr ~span (Call ("__sla_chan_cap", [ recv' ])),
                VScalar (Prim Sa_types.U64) )
          | (VChan _, _) ->
              err span
                (Printf.sprintf
                   "Chan has no method '%s' in the go/Chan \
                    subset (send/recv/close/destroy/len/cap)"
                   mname)
          | (VMutex elem, "lock") ->
              (* BT: lock + guard value; unlock is emitted at
                 the guard binding's block exit / return. *)
              if args' <> [] then
                err span "Mutex::lock takes no arguments";
              if
                not
                  (List.exists
                     (fun e ->
                        mutex_struct_name e = mutex_struct_name elem)
                     ctx.bt_mutex_elems)
              then ctx.bt_mutex_elems <- elem :: ctx.bt_mutex_elems;
              let gname = fresh ctx "guard" in
              let pre3 =
                [ stmt ~span
                    (Let
                       ( gname,
                         Some (Struct_ty (guard_struct_name elem)),
                         expr ~span
                           (Struct_lit
                              ( guard_struct_name elem,
                                [ ( "handle",
                                    expr ~span
                                      (Field (recv', "handle")) );
                                  ( "data",
                                    expr ~span
                                      (Field (recv', "data")) ) ],
                                None )) ));
                  stmt ~span
                    (Expr_stmt
                       (expr ~span
                          (Call
                             ( "sa_sync_mutex_lock",
                               [ expr ~span
                                   (Field (recv', "handle")) ] )))) ]
              in
              (pre @ pre2 @ pre3, ident ~span gname, VGuard elem)
          | (VMutex elem, "try_lock") ->
              (* slabob r7e: [try_lock] is a real non-blocking
                 acquire; the result is [Ok(guard)] exactly when
                 the runtime reports acquisition, [Err(0)]
                 otherwise.  The guard unlocks at its binding's
                 block exit like a [lock] guard. *)
              if args' <> [] then
                err span "Mutex::try_lock takes no arguments";
              if
                not
                  (List.exists
                     (fun e ->
                        mutex_struct_name e = mutex_struct_name elem)
                     ctx.bt_mutex_elems)
              then ctx.bt_mutex_elems <- elem :: ctx.bt_mutex_elems;
              let acq = fresh ctx "tryacq" in
              let rname = fresh ctx "tryres" in
              let guard_lit =
                expr ~span
                  (Struct_lit
                     ( guard_struct_name elem,
                       [ ( "handle",
                           expr ~span (Field (recv', "handle")) );
                         ( "data",
                           expr ~span (Field (recv', "data")) ) ],
                       None ))
              in
              let pre3 =
                [ stmt ~span (Let (acq, Some i64_ty, int_lit ~span 0));
                  stmt ~span
                    (Expr_stmt
                       (expr ~span
                          (Call
                             ( "sa_sync_mutex_try_lock",
                               [ expr ~span
                                   (Field (recv', "handle"));
                                 expr ~span (Ref (ident ~span acq)) ]
                             ))));
                  stmt ~span
                    (Let
                       ( rname,
                         Some
                           (Generic_ty
                              ( "Result",
                                [ Struct_ty (guard_struct_name elem);
                                  i64_ty ] )),
                         expr ~span
                           (If_expr
                              ( expr ~span
                                  (Binary
                                     ( Ne, ident ~span acq,
                                       int_lit ~span 0 )),
                                { stmts = [];
                                  tail =
                                    Some
                                      (expr ~span
                                         (Ok_ctor guard_lit)) },
                                Some
                                  { stmts = [];
                                    tail =
                                      Some
                                        (expr ~span
                                           (Err_ctor
                                              (int_lit ~span 0)))
                                  } )) )) ]
              in
              (pre @ pre2 @ pre3, ident ~span rname, VTryGuard elem)
          | (VMutex elem, "into_inner") ->
              (* Consume the mutex by taking the payload from its holder.
                 Copying left an entire second Rows allocation trapped
                 behind raw data. The empty holder/handle remain the
                 existing runtime boundary. Through a
                 reference this would alias a live mutex, so it
                 rejects loudly. *)
              if args' <> [] then
                err span "Mutex::into_inner takes no arguments";
              if mutex_ref then
                err span
                  "Mutex::into_inner through a reference is \
                   not in the async subset (it consumes the \
                   mutex)";
              (match rewrite_ty elem with
               | Vec_ty _ ->
                   Sla_error.warn span
                     "Mutex::into_inner takes the Vec payload out; the empty payload holder and mutex handle are not reclaimed (downgrade)";
                   let value = fresh ctx "mutex_value" in
                   ( pre @ pre2
                     @ [ stmt ~span
                           (Let
                              ( value, Some (rewrite_ty elem),
                                expr ~span
                                  (Assoc_call
                                     ( "std::mem", "take",
                                       [ expr ~span
                                           (Ref_mut
                                              (mutex_payload_place span elem recv')) ] )) )) ],
                     ident ~span value,
                     vty_of_ty elem )
               | _ ->
                   (* Result/other enum payloads do not necessarily have
                      a Default; retain the existing copy boundary here. *)
                   Sla_error.warn span
                     "Mutex::into_inner copies the non-Vec payload out; the payload holder and mutex handle are not reclaimed (downgrade)";
                   (pre @ pre2, mutex_payload_place span elem recv',
                    vty_of_ty elem))
          | (VMutex _, _) ->
              err span
                (Printf.sprintf
                   "Mutex has no method '%s' in the async \
                    subset (lock/try_lock/into_inner)"
                   mname)
          | (VTryGuard _, ("is_ok" | "is_err")) ->
              ( pre @ pre2,
                expr ~span (Method_call (recv', mname, args')),
                VScalar bool_ty )
          | (VTryGuard _, _) ->
              err span
                (Printf.sprintf
                   "try_lock result has no method '%s' in the \
                    async subset (match/if-let Ok(guard), \
                    is_ok/is_err)"
                   mname)
          | (VGuard elem, "unwrap") -> (pre @ pre2, recv', VGuard elem)
          | (VJoin, "join") ->
              ( pre @ pre2,
                expr ~span (Call ("__bt_thr_join", [ recv' ])),
                VScalar i64_ty )
          (* shardL: a JoinHandle stored through
             [Option<JoinHandle<T>>] (Mutex tuple state) comes
             back as the bare i64 handle; [join()] on it is the
             same __bt_thr_join. *)
          | ((VScalar (Prim Sa_types.I64) | VOther (Prim Sa_types.I64)),
             "join")
            when args' = [] && Sla_error.is_rattle_compat () ->
              ( pre @ pre2,
                expr ~span (Call ("__bt_thr_join", [ recv' ])),
                VScalar i64_ty )
          (* shardL Condvar: [wait(guard)] unlocks the guard's
             mutex, sleeps 1ms and re-locks, returning the
             guard.  Notify is a no-op: waiters poll, which is
             a legal spurious-wakeup model (callers re-check
             their predicate in a loop, as Rust requires).
             The returned guard is the same lock acquisition
             duty as the argument guard: assign it back to
             the same binding ([g = cv.wait(g)]); binding it
             to a second live guard name would unlock twice
             at block exit. *)
          | (VCondvar, "wait") -> (
              ctx.bt_condvar_used <- true;
              match (args', arg_vtys) with
              | [ g' ], [ VGuard elem ] ->
                  let gname = fresh ctx "waitguard" in
                  let handle =
                    expr ~span (Field (ident ~span gname, "handle"))
                  in
                  let pre3 =
                    [ stmt ~span
                        (Let
                           ( gname,
                             Some
                               (Struct_ty (guard_struct_name elem)),
                             g' ));
                      stmt ~span
                        (Expr_stmt
                           (expr ~span
                              (Call
                                 ("sa_sync_mutex_unlock", [ handle ]))));
                      stmt ~span
                        (Expr_stmt
                           (expr ~span
                              (Call
                                 ( "sa_task_sleep_ns",
                                   [ int_lit ~span 1000000 ] ))));
                      stmt ~span
                        (Expr_stmt
                           (expr ~span
                              (Call
                                 ("sa_sync_mutex_lock", [ handle ])))) ]
                  in
                  (pre @ pre2 @ pre3, ident ~span gname, VGuard elem)
              | _ ->
                  err span
                    "Condvar::wait takes one Mutex guard in the \
                     async subset")
          | (VCondvar, ("notify_one" | "notify_all")) ->
              ctx.bt_condvar_used <- true;
              if args' <> [] then
                err span "Condvar::notify takes no arguments";
              ( pre @ pre2,
                int_lit ~span 0,
                VScalar (Prim Sa_types.Void) )
          | (VCondvar, _) ->
              err span
                (Printf.sprintf
                   "Condvar has no method '%s' in the async \
                    subset (wait/notify_one/notify_all)"
                   mname)
          (* shardL thread::current() handle. *)
          | (VOther (Struct_ty "__BtThread"), "id") ->
              ( pre @ pre2,
                expr ~span
                  (Struct_lit
                     ( "__BtThreadId",
                       [ ("id", expr ~span (Field (recv', "id"))) ],
                       None )),
                VOther (Struct_ty "__BtThreadId") )
          | (VOther (Struct_ty "__BtThread"), "name") ->
              ( pre @ pre2,
                expr ~span None_ctor,
                VOther
                  (Generic_ty ("Option", [ Prim Sa_types.Ptr ])) )
          (* shardL: [cur.name().is_none()] -- the typed None
             above has no payload for mono to infer from, so
             answer the Option query here. *)
          | ( VOther (Generic_ty ("Option", _)),
              ("is_none" | "is_some") )
            when (match recv'.edesc with
                  | None_ctor | Some_ctor _ -> true
                  | _ -> false) ->
              let is_none =
                match recv'.edesc with None_ctor -> true | _ -> false
              in
              ( pre @ pre2,
                expr ~span
                  (Bool_lit
                     (if mname = "is_none" then is_none
                      else not is_none)),
                VScalar (Prim Sa_types.I1) )
          | (VScalar _, "unwrap") -> (pre @ pre2, recv', rv)
          | (_, "raw_ns") -> (pre @ pre2, recv', VScalar (Prim Sa_types.U64))
          (* shardO: modelled std::fs handle/value method
             classification (the runtime impls are injected
             after this transform, so [ctx.methods] does not
             know them; without this a match scrutinee like
             [f.read_exact(..)] or [m.permissions()] cannot
             classify), plus the [AsRef<Path>] argument
             shapes [opts.open(path_buf)] and
             [path.join(&str)] / [path.push(&str)]. *)
          | (VOther (Struct_ty "__SlaIoOpenOptions"), "open")
            when (match arg_vtys with
                  | [ VOther
                        ( Struct_ty "__SlaPathBuf"
                        | Struct_ty "__SlaOsString"
                        | Ref_ty (Struct_ty "__SlaPathBuf")
                        | Ref_ty (Struct_ty "__SlaOsString")
                        | Mut_ref_ty (Struct_ty "__SlaPathBuf")
                        | Mut_ref_ty (Struct_ty "__SlaOsString") ) ]
                    -> true
                  | _ -> false) ->
              let bytes =
                match (args', arg_vtys) with
                | [ a' ],
                  [ VOther
                      ( Struct_ty
                          ("__SlaPathBuf" | "__SlaOsString") ) ] ->
                    expr ~span
                      (Ref (expr ~span (Field (a', "bytes"))))
                | [ a' ], _ ->
                    expr ~span
                      (Ref
                         (expr ~span
                            (Field
                               (expr ~span (Deref a'), "bytes"))))
                | _ -> assert false
              in
              ( pre @ pre2,
                expr ~span
                  (Method_call (recv', "open_bytes", [ bytes ])),
                VOther
                  (Generic_ty
                     ( "Result",
                       [ Struct_ty "__SlaIoFile";
                         Struct_ty "__SlaIoError" ] )) )
          | ( VOther (Struct_ty "__SlaPathBuf"),
              ("join" | "push") )
            when (match arg_vtys with
                  | [ (VScalar (Prim Sa_types.Ptr)
                      | VOther (Prim Sa_types.Ptr)
                      | VOther (Ref_ty (Prim Sa_types.Ptr))
                      | VOther (Mut_ref_ty (Prim Sa_types.Ptr))) ]
                    -> true
                  | _ -> false) ->
              let wrapped =
                match args' with
                | [ a' ] ->
                    expr ~span
                      (Call ("__sla_path_buf_from", [ a' ]))
                | _ -> assert false
              in
              ( pre @ pre2,
                expr ~span
                  (Method_call (recv', mname, [ wrapped ])),
                (if mname = "join" then
                   VOther (Struct_ty "__SlaPathBuf")
                 else VScalar (Prim Sa_types.Void)) )
          | ( VOther
                (Struct_ty
                   ( "__SlaIoFile" | "__SlaFsMetadata"
                   | "__SlaFsPermissions" | "__SlaFsFileType"
                   | "__SlaFsDirEntry" | "__SlaFsReadDir"
                   | "__SlaPathBuf" | "__SlaSystemTime"
                   | "__SlaIoOpenOptions" )
                | Enum_ty "__SlaIoSeekFrom"),
              _ )
            when Sla_error.is_rattle_compat () ->
              let result ty =
                VOther
                  (Generic_ty
                     ("Result", [ ty; Struct_ty "__SlaIoError" ]))
              in
              let v =
                match (rv, mname) with
                | ( VOther (Struct_ty "__SlaIoOpenOptions"),
                    ( "read" | "write" | "create" | "truncate"
                    | "append" | "create_new" | "custom_flags"
                    | "mode" ) ) ->
                    VOther (Struct_ty "__SlaIoOpenOptions")
                | (_, mname) -> (
                match mname with
                | "read" | "write" | "read_to_end"
                | "read_to_string" | "seek"
                | "stream_position" ->
                    result (Prim Sa_types.U64)
                | "read_exact" | "write_all" | "flush"
                | "sync_all" | "sync_data" | "set_len"
                | "rewind" ->
                    result (Prim Sa_types.Void)
                | "metadata" | "symlink_metadata" ->
                    result (Struct_ty "__SlaFsMetadata")
                | "try_clone" | "open" | "open_bytes" ->
                    result (Struct_ty "__SlaIoFile")
                | "canonicalize" ->
                    result (Struct_ty "__SlaPathBuf")
                | "read_dir" ->
                    result (Struct_ty "__SlaFsReadDir")
                | "file_type" ->
                    result (Struct_ty "__SlaFsFileType")
                | "try_exists" -> result bool_ty
                | "duration_since" | "elapsed" ->
                    VOther
                      (Generic_ty
                         ( "Result",
                           [ Struct_ty "__SlaDuration";
                             Struct_ty "__SlaSystemTimeError" ] ))
                | "checked_add" | "checked_sub" ->
                    VOther
                      (Generic_ty
                         ( "Option",
                           [ Struct_ty "__SlaSystemTime" ] ))
                | "modified" | "accessed" | "created" ->
                    result (Struct_ty "__SlaSystemTime")
                | "next" ->
                    VOther
                      (Generic_ty
                         ( "Option",
                           [ Generic_ty
                               ( "Result",
                                 [ Struct_ty "__SlaFsDirEntry";
                                   Struct_ty "__SlaIoError" ] )
                           ] ))
                | "collect" ->
                    VOther
                      (Vec_ty
                         (Generic_ty
                            ( "Result",
                              [ Struct_ty "__SlaFsDirEntry";
                                Struct_ty "__SlaIoError" ] )))
                | "at" ->
                    result (Struct_ty "__SlaFsDirEntry")
                | "file_name" | "extension" | "file_stem" ->
                    VOther
                      (Generic_ty
                         ( "Option",
                           [ Struct_ty "__SlaOsString" ] ))
                | "parent" ->
                    VOther
                      (Generic_ty
                         ( "Option",
                           [ Struct_ty "__SlaPathBuf" ] ))
                | "to_str" ->
                    VOther
                      (Generic_ty
                         ("Option", [ Prim Sa_types.Ptr ]))
                | "to_string_lossy" ->
                    VOther (Struct_ty "__SlaCowStr")
                | "into_os_string" | "as_os_str" ->
                    VOther (Struct_ty "__SlaOsString")
                | "permissions" ->
                    VOther (Struct_ty "__SlaFsPermissions")
                | "path" | "join" | "with_file_name"
                | "with_extension" | "to_path_buf" ->
                    VOther (Struct_ty "__SlaPathBuf")
                | "clone" -> rv
                | "mode" -> VScalar (Prim Sa_types.U32)
                | "len" | "dev" | "ino" | "nlink" | "rdev"
                | "blksize" | "blocks" | "count" ->
                    VScalar (Prim Sa_types.U64)
                | "uid" | "gid" ->
                    VScalar (Prim Sa_types.U32)
                | "atime" | "atime_nsec" | "mtime"
                | "mtime_nsec" | "ctime" | "ctime_nsec" ->
                    VScalar i64_ty
                | "as_raw_fd" | "into_raw_fd" ->
                    VScalar (Prim Sa_types.I32)
                | "is_file" | "is_dir" | "is_symlink"
                | "is_block_device" | "is_char_device"
                | "is_fifo" | "is_socket" | "exists"
                | "is_absolute" | "is_relative" | "readonly"
                | "pop" | "set_extension" ->
                    VScalar bool_ty
                | "debug" | "display" -> VOther (Prim Sa_types.Ptr)
                | "push" | "set_file_name" | "set_readonly"
                | "set_mode" ->
                    VScalar (Prim Sa_types.Void)
                | _ -> VOther i64_ty)
              in
              ( pre @ pre2,
                expr ~span (Method_call (recv', mname, args')),
                v )
          | _ ->
              let v =
                match (rv, mname) with
                | (VVecFut elem, "pop") -> VOptFut elem
                | (VOptFut elem, "unwrap") -> VFut elem
                | (VVecFut _, "len") -> VScalar (Prim Sa_types.U64)
                | (VVecFut _, "push") -> VScalar (Prim Sa_types.Void)
                | ( VOther
                      ( Slice_ty elem | Vec_ty elem
                      | Array_ty (elem, _)
                      | Ref_ty (Slice_ty elem)
                      | Mut_ref_ty (Slice_ty elem) ),
                    "split_at_mut" ) ->
                    (* slabob r7f: classification only; the
                       lowering of [split_at_mut] is its own
                       loud wall.  The receiver borrow
                       mutability is not tracked in [vty], so
                       a shared receiver is classified as the
                       mutable halves Rust would reject --
                       the tuple field types are what the
                       Mutex construction needs. *)
                    (match rv with
                     | VOther (Mut_ref_ty (Slice_ty _)) -> ()
                     | _ ->
                         Sla_error.warn span
                           "split_at_mut receiver mutability                             is not tracked; halves classified                             as &mut [T] (proof omitted)");
                    let half = Mut_ref_ty (Slice_ty elem) in
                    VOther (Generic_ty ("__SlaTuple", [ half; half ]))
                | ( VOther
                      ( Slice_ty elem | Vec_ty elem
                      | Array_ty (elem, _)
                      | Ref_ty (Slice_ty elem)
                      | Mut_ref_ty (Slice_ty elem) ),
                    "split_at" ) ->
                    let half = Ref_ty (Slice_ty elem) in
                    VOther (Generic_ty ("__SlaTuple", [ half; half ]))
                | (VOther (Vec_ty elem), "pop") ->
                    VOther (Generic_ty ("Option", [ elem ]))
                | ( VOther
                      ( Vec_ty elem | Slice_ty elem
                      | Array_ty (elem, _)
                      | Ref_ty (Vec_ty elem)
                      | Mut_ref_ty (Vec_ty elem)
                      | Ref_ty (Slice_ty elem)
                      | Mut_ref_ty (Slice_ty elem)
                      | Ref_ty (Array_ty (elem, _))
                      | Mut_ref_ty (Array_ty (elem, _)) ),
                    ("get" | "get_mut") ) ->
                    (* rt2sa bob-next: classification twin of
                       the infer_ty get arm, so a let-else
                       binder over [jobs.get(i)] keeps
                       [&Half] and [job.lock()] is a guard. *)
                    VOther
                      (Generic_ty
                         ( "Option",
                           [ (if mname = "get_mut"
                              then Mut_ref_ty elem
                              else Ref_ty elem) ] ))
                | (VOther (Generic_ty ("Option", [ elem ])), "unwrap") ->
                    vty_of_ty elem
                | (VOther (Rc_ty (kind, elem)), "clone") ->
                    VOther (Rc_ty (kind, elem))
                | (VOther (Rc_ty (_, elem)), "downgrade") ->
                    VOther (Rc_ty (Weak, elem))
                | (VOther (Rc_ty (_, elem)), "upgrade") ->
                    VOther
                      (Generic_ty ("Option", [ Rc_ty (Rc, elem) ]))
                | (VOther (Rc_ty _), ("strong_count" | "weak_count")) ->
                    VScalar (Prim Sa_types.I32)
                | (VOther (Struct_ty _), _)
                | (VOther (Enum_ty _), _)
                | (VScalar (Prim _), _) -> (
                    (* Slabob P0-D: trait-renamed impl methods
                       ([__bt_dyn_<Trait>_<m>]) and primitive
                       receivers classify by the impl return
                       type, so chained concrete trait calls
                       ([a.plus(b).up()], [x.f64_in()]) keep
                       their receiver type. *)
                    let tname =
                      match rv with
                      | VOther (Struct_ty n) | VOther (Enum_ty n) ->
                          n
                      | VScalar (Prim t) ->
                          Sa_types.prim_type_name t
                      | _ -> ""
                    in
                    let info =
                      match
                        Hashtbl.find_opt ctx.methods (tname, mname)
                      with
                      | Some _ as hit -> hit
                      | None ->
                          Hashtbl.fold
                            (fun (tt, m) v acc ->
                               if
                                 tt = tname
                                 && String.length m
                                    > String.length mname + 9
                                 && String.sub m 0 9 = "__bt_dyn_"
                                 && String.sub m
                                      (String.length m
                                       - String.length mname - 1)
                                      (String.length mname + 1)
                                    = "_" ^ mname
                               then Some v
                               else acc)
                            ctx.methods None
                    in
                    match info with
                    | Some { async_ret = Some elem; _ } -> VFut elem
                    | Some info -> info.sync_ret
                    | None -> VOther i64_ty)
                | _ -> VOther i64_ty
              in
              (* BT: a trait method called on a concrete
                 value (including [self] inside another trait
                 method) resolves to the renamed impl method. *)
              let char_receiver =
                match recv.edesc with
                | Cast (_, Prim Sa_types.U32) -> is_char_cast recv.espan
                | Int_lit (txt, _) -> String.ends_with ~suffix:"char" txt
                | _ -> false
              in
              let orig_mname = mname in
              let mname =
                (* Slabob P0-D: primitive and enum concrete
                   receivers rename the same way ([x.f64()] on
                   a [u8] with [impl ToF64 for u8]). *)
                let concrete_tname =
                  match rv with
                  | VOther (Struct_ty tname)
                  | VOther (Enum_ty tname) -> Some tname
                  | VScalar (Prim _) when char_receiver -> Some "char"
                  | VScalar (Prim Sa_types.U32) ->
                      (* u32 also represents char. Alias / iterator / branch
                         identity is resolved by lowering, so do not commit
                         an unresolved receiver to the numeric trait here. *)
                      None
                  | VScalar (Prim t) ->
                      Some (Sa_types.prim_type_name t)
                  | _ -> None
                in
                match concrete_tname with
                | Some tname
                  when not (Hashtbl.mem ctx.methods (tname, mname)) ->
                    (* Slabob P0-D: rename only a unique trait
                       candidate (canonical primitive name
                       first, then its [usize]/[isize] alias);
                       several candidates stay unrenamed so
                       lowering reports the ambiguity loudly. *)
                    let tnames =
                      tname
                      :: (match tname with
                          | "u64" -> [ "usize" ]
                          | "i64" -> [ "isize"; "int" ]
                          | "f64" -> [ "float" ]
                          | "i1" -> [ "bool" ]
                          | _ -> [])
                    in
                    let found_for tname =
                      Hashtbl.fold
                        (fun (t, m) _ acc ->
                           if
                             t = tname
                             && String.length m > String.length mname + 1
                             && String.sub m
                                  (String.length m - String.length mname - 1)
                                  (String.length mname + 1)
                                = "_" ^ mname
                             && String.length m > 9
                             && String.sub m 0 9 = "__bt_dyn_"
                           then m :: acc
                           else acc)
                        ctx.methods []
                    in
                    let rec pick = function
                      | [] -> mname
                      | t :: rest -> (
                          match found_for t with
                          | [ m ] -> m
                          | [] -> pick rest
                          | _ -> mname)
                    in
                    pick tnames
                | _ -> mname
              in
              (* RattleDemos 100: method-argument unsizing
                 coercion.  The receiver's concrete type
                 names the impl whose signature the
                 arguments coerce against ([&dyn Trait] /
                 [impl Trait] parameters, [coerce_dyn_args]);
                 a receiver of unknown type, an async
                 method, or an arity mismatch keeps the
                 existing loud lowering path.  The renamed
                 trait-impl name is tried first, then the
                 written name. *)
              let (pre2, args') =
                let rec sig_tname = function
                  | VOther (Struct_ty n) | VOther (Enum_ty n) ->
                      Some n
                  | VOther
                      ( Ref_ty t | Mut_ref_ty t | Box_ty t
                      | Rc_ty (_, t) ) ->
                      sig_tname (VOther t)
                  | VScalar (Prim t) ->
                      Some (Sa_types.prim_type_name t)
                  | _ -> None
                in
                match sig_tname rv with
                | None -> (pre2, args')
                | Some tname -> (
                    let sig_of name =
                      match
                        Hashtbl.find_opt ctx.method_sigs
                          (tname, name)
                      with
                      | Some (params, false)
                        when List.length params
                             = List.length args' ->
                          Some params
                      | _ -> None
                    in
                    match
                      (match sig_of mname with
                       | Some _ as hit -> hit
                       | None -> sig_of orig_mname)
                    with
                    | Some params ->
                        coerce_dyn_args ctx span env params pre2
                          args' arg_vtys
                    | None -> (pre2, args'))
              in
              ( pre @ pre2,
                expr ~span (Method_call (recv', mname, args')),
                v ))))
  | Assoc_call (tname, member, args) ->
      rw_assoc ctx mode env ~allow_await span tname member args
  | Binary ((And | Or) as op, a, b) ->
      let (pre, a', _) = rw a in
      let (pre2, b', _) = rw_noawait b in
      if pre2 = [] then
        (pre, expr ~span (Binary (op, a', b')), VScalar bool_ty)
      else
        (match mode with
         | Async _ ->
             err span
               "await in a short-circuit operand is not in the async subset"
         | Sync ->
             (* rt2sa bob-next: the RHS pre is not an await
                (rw_noawait already rejects those loudly); it
                is sync pre such as a Mutex lock guard
                ([lines || !all.lock().0.iter().any(..)],
                bob cli among_all).  Hoisting it would lock
                unconditionally, so desugar to an if-expr
                that runs the pre only on the evaluated
                edge, materialises the bool, then unlocks
                any temporary guard the pre created. *)
             let unlocks =
               List.filter_map
                 (fun (s : stmt) ->
                    match s.sdesc with
                    | Let
                        ( gname,
                          Some (Struct_ty tname),
                          { edesc = Struct_lit (lname, _, _); _ } )
                      when tname = lname
                           && String.length tname > 10
                           && String.sub tname 0 10 = "__BtGuard_" ->
                        Some
                          (stmt ~span
                             (Expr_stmt
                                (expr ~span
                                   (Call
                                      ( "sa_sync_mutex_unlock",
                                        [ expr ~span
                                            (Field
                                               ( ident ~span gname,
                                                 "handle" )) ] )))))
                    | _ -> None)
                 pre2
             in
             let tmp = fresh ctx "sc" in
             let rhs_block =
               { stmts =
                   pre2
                   @ [ stmt ~span (Let (tmp, None, b')) ]
                   @ unlocks;
                 tail = Some (ident ~span tmp) }
             in
             let lit v =
               { stmts = [];
                 tail =
                   Some (expr ~span (Bool_lit v)) }
             in
             let (then_b, else_b) =
               match op with
               | Or -> (lit true, rhs_block)
               | _ -> (rhs_block, lit false)
             in
             ( pre,
               expr ~span (If_expr (a', then_b, Some else_b)),
               VScalar bool_ty ))
  | Binary (op, a, b) ->
      let (pre, a', av) = rw a in
      let (pre2, b', _) = rw b in
      let v =
        match op with
        | Eq | Ne | Lt | Le | Gt | Ge | And | Or -> VScalar bool_ty
        | _ -> av
      in
      (pre @ pre2, expr ~span (Binary (op, a', b')), v)
  | Unary (op, a) ->
      let (pre, a', av) = rw a in
      (pre, expr ~span (Unary (op, a')),
       if op = Not then VScalar bool_ty else av)
  | If_expr (cond, then_b, else_b) ->
      (* Sync: an await in the condition block-on polls once,
         hoisted before the enclosing statement.  Async mode
         passes [allow_await=false] here (the segment compiler
         owns branch awaits). *)
      let (pre, cond', _) = rw cond in
      let then_b' = rw_block ctx mode env then_b in
      let else_b' = Option.map (rw_block ctx mode env) else_b in
      (* rt2sa bob-next: classify the if value from its
         branch tails ([jobs.get(i)] desugars to an if
         yielding [Some(&Half)] / [None]); returning the
         i64 placeholder lost the let-else binder type, so
         [job.lock()] never classified as a guard and
         [job.1] reached lowering unrewritten (bob render
         among_all). *)
      let v =
        match infer_ty ctx env e with
        | Some ty -> vty_of_ty ty
        | None -> VOther i64_ty
      in
      (pre, expr ~span (If_expr (cond', then_b', else_b')), v)
  | Array_lit elems ->
      let (pre, elems', vtys) = rw_list elems in
      (* slabob r7f: an array of tuple literals classifies
         its element as the tuple struct type, so
         [pairs[i].0] and a tuple field taken from
         [sides[0]] carry the tuple type instead of a
         nested-array placeholder.  The literal itself is
         unchanged; lowering a nested array literal stays
         its own loud wall. *)
      let tuple_elem_ty =
        let tys_of (e : expr) =
          match e.edesc with
          | Array_lit fields when fields <> [] -> (
              match infer_ty ctx env e with
              | Some (Generic_ty ("__SlaTuple", tys)) -> Some tys
              | Some (Array_ty (t, n)) ->
                  Some (List.init n (fun _ -> t))
              | _ -> None)
          | _ -> None
        in
        match List.map tys_of elems with
        | Some tys :: rest
          when List.for_all (fun t -> t = Some tys) rest ->
            Sla_error.warn span
              "array of tuple literals classified with a                tuple element type; a genuine nested array                would be misread (ambiguous form)";
            Some (tuple_struct_ty (List.map rewrite_ty tys))
        | _ -> None
      in
      let elem_ty =
        match tuple_elem_ty with
        | Some ty -> ty
        | None -> (
            match vtys with v :: _ -> ty_of_vty v | [] -> i64_ty)
      in
      (pre, expr ~span (Array_lit elems'),
       VOther (Array_ty (elem_ty, List.length elems)))
  | Array_repeat (v, n) ->
      let (pre, v', vv) = rw v in
      let elem_ty =
        match v.edesc with
        | Array_lit fields when fields <> [] -> (
            match infer_ty ctx env v with
            | Some (Generic_ty ("__SlaTuple", tys)) ->
                Sla_error.warn span
                  "array repeat of a tuple literal                    classified with a tuple element type; a                    genuine nested array would be misread                    (ambiguous form)";
                tuple_struct_ty (List.map rewrite_ty tys)
            | Some (Array_ty (t, m)) ->
                Sla_error.warn span
                  "array repeat of a tuple literal                    classified with a tuple element type; a                    genuine nested array would be misread                    (ambiguous form)";
                tuple_struct_ty
                  (List.init m (fun _ -> rewrite_ty t))
            | _ -> ty_of_vty vv)
        | _ -> ty_of_vty vv
      in
      (pre, expr ~span (Array_repeat (v', n)),
       VOther (Array_ty (elem_ty, n)))
  | Index (a, ({ edesc = Int_lit (lexeme, _); _ } as i))
    when String.length lexeme > 0
         && String.for_all (fun c -> c >= '0' && c <= '9') lexeme -> (
      let (pre, a', av) = rw a in
      match av with
      | VGuard elem ->
          (* [guard.0] desugared to an index: payload field. *)
          let place =
            mutex_payload_place span elem a'
          in
          let v =
            match elem with
            | Generic_ty ("__SlaTuple", tys) -> (
                match List.nth_opt tys (int_of_string lexeme) with
                | Some ty -> vty_of_ty ty
                | None -> VOther i64_ty)
            | Vec_ty e | Array_ty (e, _) -> vty_of_ty e
            | _ -> VOther i64_ty
          in
          (pre, expr ~span (Field (place, lexeme)), v)
      | VChanRecv elem ->
          ( pre,
            expr ~span (Field (a', lexeme)),
            if lexeme = "0" then vty_of_ty elem
            else VScalar bool_ty )
      | VOther (Struct_ty tname)
        when List.mem_assoc tname !pair_structs ->
          let v =
            match
              List.assoc_opt lexeme (List.assoc tname !pair_structs)
            with
            | Some ty -> vty_of_ty ty
            | None -> VOther i64_ty
          in
          (pre, expr ~span (Field (a', lexeme)), v)
      | _ ->
          let (pre2, i', _) = rw i in
          ( pre @ pre2,
            expr ~span (Index (a', i')),
            (match av with
             | VVecFut elem -> VFut elem
             | VOther (Vec_ty elem) -> vty_of_ty elem
             | VOther (Array_ty (elem, _)) -> vty_of_ty elem
             | VOther (Generic_ty ("__SlaTuple", tys)) -> (
                 (* slabob r7f: destructuring a tuple value
                    ([let (b1, b2) = boxes.split_at_mut(at)])
                    binds each field type. *)
                 match List.nth_opt tys (int_of_string lexeme) with
                 | Some ty -> vty_of_ty ty
                 | None -> VOther i64_ty)
             | VOther (Slice_ty elem) -> vty_of_ty elem
             | VOther
                 ( Ref_ty
                     (Slice_ty elem | Vec_ty elem
                     | Array_ty (elem, _))
                 | Mut_ref_ty
                     (Slice_ty elem | Vec_ty elem
                     | Array_ty (elem, _)) ) ->
                 vty_of_ty elem
             (* shardL: tuple index through Arc/& classifies
                by the tuple field type ([queue[1]] Condvar,
                destructure tmp[0] Mutex). *)
             | VOther
                 ( Rc_ty (_, Generic_ty ("__SlaTuple", tys))
                 | Ref_ty (Generic_ty ("__SlaTuple", tys))
                 | Mut_ref_ty (Generic_ty ("__SlaTuple", tys)) ) -> (
                 match List.nth_opt tys (int_of_string lexeme) with
                 | Some ty -> vty_of_ty ty
                 | None -> VOther i64_ty)
             | VOther
                 ( Rc_ty (_, Struct_ty tname)
                 | Ref_ty (Struct_ty tname)
                 | Mut_ref_ty (Struct_ty tname) ) -> (
                 let fields =
                   match Hashtbl.find_opt ctx.structs tname with
                   | Some fields -> Some fields
                   | None -> List.assoc_opt tname !pair_structs
                 in
                 match fields with
                 | Some fields -> (
                     match List.assoc_opt lexeme fields with
                     | Some ty -> vty_of_ty ty
                     | None -> VOther i64_ty)
                 | None -> VOther i64_ty)
             | _ -> VOther i64_ty) ))
  | Index (a, i) ->
      let (pre, a', av) = rw a in
      let (pre2, i', _) = rw i in
      let (a', av) =
        match av with
        | VGuard elem ->
            ( mutex_payload_place span elem a',
              vty_of_ty elem )
        | _ -> (a', av)
      in
      let v =
        match av with
        | VVecFut elem -> VFut elem
        | VOther (Vec_ty (Struct_ty "__SlaTask")) -> VTask i64_ty
        | VOther (Vec_ty elem) -> vty_of_ty elem
        | VOther (Array_ty (elem, _)) -> vty_of_ty elem
        | VOther (Slice_ty elem) -> vty_of_ty elem
        | VOther
            ( Ref_ty
                (Slice_ty elem | Vec_ty elem | Array_ty (elem, _))
            | Mut_ref_ty
                (Slice_ty elem | Vec_ty elem | Array_ty (elem, _)) )
          ->
            (* rt2sa bob-next: the let-else get desugar binds
               [&jobs[idx]] over [&[Half; 2]]; classifying
               the index element keeps [job] a Mutex
               reference so [job.lock()] is a guard (bob
               render among_all). *)
            vty_of_ty elem
        (* shardL: tuple index through Arc/& ([queue[1]]
           Condvar, destructure [&tmp[0]] Mutex) classifies
           by the tuple field type. *)
        | VOther
            ( Rc_ty (_, Generic_ty ("__SlaTuple", tys))
            | Ref_ty (Generic_ty ("__SlaTuple", tys))
            | Mut_ref_ty (Generic_ty ("__SlaTuple", tys))
            | Generic_ty ("__SlaTuple", tys) ) -> (
            match i.edesc with
            | Int_lit (n, _) -> (
                match List.nth_opt tys (int_of_string n) with
                | Some ty -> vty_of_ty ty
                | None -> VOther i64_ty)
            | _ -> VOther i64_ty)
        | VOther
            ( Rc_ty (_, Struct_ty tname)
            | Ref_ty (Struct_ty tname)
            | Mut_ref_ty (Struct_ty tname)
            | Struct_ty tname ) -> (
            match i.edesc with
            | Int_lit (n, _) -> (
                let fields =
                  match Hashtbl.find_opt ctx.structs tname with
                  | Some fields -> Some fields
                  | None -> List.assoc_opt tname !pair_structs
                in
                match fields with
                | Some fields -> (
                    match List.assoc_opt n fields with
                    | Some ty -> vty_of_ty ty
                    | None -> VOther i64_ty)
                | None -> VOther i64_ty)
            | _ -> VOther i64_ty)
        | _ -> VOther i64_ty
      in
      (pre @ pre2, expr ~span (Index (a', i')), v)
  | Struct_lit (name, fields, update) ->
      let (pre, fields') =
        List.fold_left
          (fun (pre, fields') (fname, fe) ->
             (* shardL: a Mutex field initializer
                ([close_fn: Mutex::new(None)]) takes its
                element hint from the declared field type. *)
             let saved_hint = ctx.bt_mutex_hint in
             (match Hashtbl.find_opt ctx.structs name with
              | Some decl_fields -> (
                  match List.assoc_opt fname decl_fields with
                  | Some (Generic_ty ("Mutex", [ elem ])) ->
                      ctx.bt_mutex_hint <- Some elem
                  | Some (Rc_ty (_, Generic_ty ("Mutex", [ elem ]))) ->
                      ctx.bt_mutex_hint <- Some elem
                  | _ -> ())
              | None -> ());
             let (p, fe', _) = rw fe in
             ctx.bt_mutex_hint <- saved_hint;
             (pre @ p, fields' @ [ (fname, fe') ]))
          ([], []) fields
      in
      let (pre2, update') =
        match update with
        | Some u ->
            let (p, u', _) = rw u in
            (p, Some u')
        | None -> ([], None)
      in
      (pre @ pre2, expr ~span (Struct_lit (name, fields', update')),
       VOther (Struct_ty name))
  | Enum_lit (name, variant, fields) ->
      let (pre, fields') =
        List.fold_left
          (fun (pre, fields') (fname, fe) ->
             let (p, fe', _) = rw fe in
             (pre @ p, fields' @ [ (fname, fe') ]))
          ([], []) fields
      in
      (pre, expr ~span (Enum_lit (name, variant, fields')),
       VOther (Enum_ty name))
  | Field (a, fname) -> (
      match a.edesc with
      | Ident base -> (
          match lookup env (base ^ "." ^ fname) with
          | Some b -> ([], read_binding span b, b.bvty)
          | None -> rw_field ctx mode env ~allow_await span a fname)
      | _ -> rw_field ctx mode env ~allow_await span a fname)
  | Match_expr (scrut, arms) ->
      let (pre, scrut', sv) = rw_noawait scrut in
      (* BE: a [Some(name)] binder over an
         [Option<future<T>>] (the while-let queue drain) is
         future-typed in the arm, so [name.await] resolves;
         scalar Option binders keep their element type. *)
      let arm_bindings (arm : match_arm) =
        match (sv, arm.pat.pdesc) with
        | VOptFut elem, PSome [ name ] when name <> "_" ->
            [ { bname = name; bvty = VFut elem; bloc = LPlain } ]
        | _ -> match_payload_bindings ctx sv arm.pat
      in
      let arms' =
        List.map
          (fun (arm : match_arm) ->
             let env' =
               arm_bindings arm @ env
             in
             { arm with
               guard =
                 Option.map
                   (fun g ->
                      let (_, g', _) =
                        rw_expr ctx mode env' ~allow_await:false g
                      in
                      g')
                   arm.guard;
               body = rw_block ctx mode env' arm.body })
          arms
      in
      let result_vty =
        (* Preserve parser-generated payload extraction. An arbitrary
           match is not an extraction merely because one arm returns a
           binder: every other arm must trap, not produce another value. *)
        match sv with
        | VTryGuard elem
          when List.exists
                 (fun (arm : match_arm) ->
                    match (arm.pat.pdesc, arm.body.tail) with
                    | POk [ name ], Some { edesc = Ident n; _ } ->
                        name = n
                    | _ -> false)
                 arms ->
            VGuard elem
        | _ ->
            let extracted =
              List.map
                (fun (arm : match_arm) ->
                   match (arm.body.stmts, arm.body.tail) with
                   | [], Some { edesc = Ident name; _ } ->
                       Option.map (fun b -> Some b.bvty)
                         (lookup (arm_bindings arm) name)
                   | [], Some { edesc = Call ("panic", _); _ } ->
                       Some None
                   | _ -> None)
                arms
            in
            if List.exists (( = ) None) extracted then VOther i64_ty
            else
              match List.filter_map Option.get extracted with
              | v :: rest when List.for_all (( = ) v) rest -> v
              | _ -> VOther i64_ty
      in
      (pre, expr ~span (Match_expr (scrut', arms')), result_vty)
  | Switch_expr (scrut, cases) ->
      let (pre, scrut', _) = rw_noawait scrut in
      let cases' =
        List.map
          (fun c -> { c with sbody = rw_block ctx mode env c.sbody })
          cases
      in
      (pre, expr ~span (Switch_expr (scrut', cases')), VOther i64_ty)
  | Cast (a, ty) ->
      let (pre, a', _) = rw a in
      (pre, expr ~span (Cast (a', rewrite_ty ty)), vty_of_ty ty)
  | Ref a -> (
      (* BT: [&*obj] on an [Rc<dyn T>] is the fat pointer
         value itself. *)
      match a.edesc with
      | Deref inner ->
          let (pre, inner', iv) = rw inner in
          (match iv with
           | VOther (Rc_ty (_, elem)) when is_dyn_struct elem ->
               let t = dyn_trait_of elem in
               if not (List.mem t ctx.bt_dyn_used) then
                 ctx.bt_dyn_used <- t :: ctx.bt_dyn_used;
               ( pre,
                 expr ~span
                   (Struct_lit
                      ( "__BtDyn_" ^ t,
                        [ ("tag", expr ~span (Field (inner', "tag")));
                          ("data", expr ~span (Field (inner', "data"))) ],
                        None )),
                 VDyn t )
           | _ -> (pre, expr ~span (Ref (expr ~span (Deref inner'))), iv))
      | _ ->
          let (pre, a', av) = rw a in
          (pre, expr ~span (Ref a'), av))
  | Ref_mut a ->
      let (pre, a', av) = rw a in
      (pre, expr ~span (Ref_mut a'), av)
  | Borrow a ->
      let (pre, a', av) = rw a in
      (pre, expr ~span (Borrow a'), av)
  | Deref a -> (
      let (pre, a', av) = rw a in
      match av with
      | VBoxFut elem -> (pre, a', VFut elem)
      | VGuard elem ->
          ( pre,
            mutex_payload_place span elem a',
            vty_of_ty elem )
      | VOther (Rc_ty (_, elem)) when is_dyn_struct elem ->
          let t = dyn_trait_of elem in
          if not (List.mem t ctx.bt_dyn_used) then
            ctx.bt_dyn_used <- t :: ctx.bt_dyn_used;
          ( pre,
            expr ~span
              (Struct_lit
                 ( "__BtDyn_" ^ t,
                   [ ("tag", expr ~span (Field (a', "tag")));
                     ("data", expr ~span (Field (a', "data"))) ],
                   None )),
            VDyn t )
      | VOther (Rc_ty (_, elem)) ->
          (pre, expr ~span (Deref a'), vty_of_ty elem)
      | VOther (Box_ty elem) ->
          (pre, expr ~span (Deref a'), vty_of_ty elem)
      | VOther (Refcell_ty elem) ->
          (pre, expr ~span (Deref a'), vty_of_ty elem)
      | _ -> (pre, expr ~span (Deref a'), av))
  | Try a ->
      let (pre, a', av) = rw a in
      (pre, expr ~span (Try a'), av)
  | Closure (params, _cret, body) ->
      let env' =
        List.map
          (fun p ->
             { bname = p.cpname;
               bvty = (match p.cpty with Some ty -> vty_of_ty ty | None -> VOther i64_ty);
               bloc = LPlain })
          params
        @ env
      in
      (* RattleDemos 101: a closure body is not the
         enclosing fn's return position. *)
      let saved_ret_dyn = ctx.cur_ret_dyn in
      let saved_armed = ctx.ret_tail_armed in
      let saved_loop_guards = ctx.loop_guard_envs in
      ctx.cur_ret_dyn <- None;
      ctx.ret_tail_armed <- false;
      ctx.loop_guard_envs <- [];
      let (_, body', bv) =
        rw_expr ctx mode env' ~allow_await:false body
      in
      ctx.cur_ret_dyn <- saved_ret_dyn;
      ctx.ret_tail_armed <- saved_armed;
      ctx.loop_guard_envs <- saved_loop_guards;
      ( [],
        expr ~span
          (Closure
             ( List.map
                 (fun p ->
                    { p with cpty = Option.map rewrite_ty p.cpty })
                 params,
               Option.map rewrite_ty _cret,
               body' )),
        bv )
  | Apply (f, args) ->
      let (pre, f', fv) = rw f in
      (* rt2sa shardI: a guard itself as callee
         ([(emit.lock())(line)], [Mutex<Box<dyn FnMut..>>])
         calls through DerefMut to the payload callable, so
         the callee becomes the payload place and mono's dyn
         dispatch sees the [Box<dyn Fn>] type.  A non-callable
         payload still fails mono's dyn-callee check loudly. *)
      let f' =
        match fv with
        | VGuard elem -> mutex_payload_place span elem f'
        | _ -> f'
      in
      let (pre2, args', _) = rw_list args in
      (pre @ pre2, expr ~span (Apply (f', args')), VOther i64_ty)
  | Generic_call (("None" | "Some" | "Ok" | "Err") as name, targs, args) ->
      (* shardL: ctor turbofish; keep the payload type in the
         classification so [Mutex::new(None::<String>)]
         infers its element. *)
      let (pre, args', _) = rw_list args in
      let elem =
        match targs with [ t ] -> rewrite_ty t | _ -> i64_ty
      in
      let (e', v) =
        match (name, args') with
        | "None", [] ->
            ( expr ~span None_ctor,
              VOther (Generic_ty ("Option", [ elem ])) )
        | "Some", [ a' ] ->
            ( expr ~span (Some_ctor a'),
              VOther (Generic_ty ("Option", [ elem ])) )
        | "Ok", [ a' ] ->
            ( expr ~span (Ok_ctor a'),
              VOther (Generic_ty ("Result", [ elem; i64_ty ])) )
        | "Err", [ a' ] ->
            ( expr ~span (Err_ctor a'),
              VOther (Generic_ty ("Result", [ i64_ty; elem ])) )
        | _ ->
            err span
              (Printf.sprintf
                 "%s turbofish constructor takes %s argument(s)"
                 name
                 (if name = "None" then "no" else "one"))
      in
      (pre, e', v)
  | Generic_call (name, targs, args) ->
      let (pre, args', _) = rw_list args in
      ( pre,
        expr ~span
          (Generic_call (name, List.map rewrite_ty targs, args')),
        VOther i64_ty )
  | Generic_struct_lit (name, targs, fields, update) ->
      let (pre, fields') =
        List.fold_left
          (fun (pre, fields') (fname, fe) ->
             let (p, fe', _) = rw fe in
             (pre @ p, fields' @ [ (fname, fe') ]))
          ([], []) fields
      in
      let (pre2, update') =
        match update with
        | Some u -> let (p, u', _) = rw u in (p, Some u')
        | None -> ([], None)
      in
      ( pre @ pre2,
        expr ~span
          (Generic_struct_lit
             (name, List.map rewrite_ty targs, fields', update')),
        VOther (Struct_ty name) )
  | Generic_enum_lit (name, targs, variant, fields) ->
      let (pre, fields') =
        List.fold_left
          (fun (pre, fields') (fname, fe) ->
             let (p, fe', _) = rw fe in
             (pre @ p, fields' @ [ (fname, fe') ]))
          ([], []) fields
      in
      ( pre,
        expr ~span
          (Generic_enum_lit
             (name, List.map rewrite_ty targs, variant, fields')),
        VOther (Enum_ty name) )
  | Some_ctor a ->
      let (pre, a', av) = rw a in
      ( pre, expr ~span (Some_ctor a'),
        VOther (Generic_ty ("Option", [ ty_of_vty av ])) )
  | None_ctor -> ([], e, VOther i64_ty)
  | Ok_ctor a ->
      let (pre, a', av) = rw a in
      ( pre, expr ~span (Ok_ctor a'),
        VOther (Generic_ty ("Result", [ ty_of_vty av; i64_ty ])) )
  | Err_ctor a ->
      let (pre, a', av) = rw a in
      ( pre, expr ~span (Err_ctor a'),
        VOther (Generic_ty ("Result", [ i64_ty; ty_of_vty av ])) )
  | Opt_chain (recv, ph, template) ->
      (* Template runs only on the Some edge: await inside it
         cannot hoist out, so rewrite it await-free (loud). *)
      let (pre, recv', _) = rw recv in
      let (pre2, template', _) =
        rw_expr ctx mode env ~allow_await:false template
      in
      (pre @ pre2, expr ~span (Opt_chain (recv', ph, template')),
       VOther i64_ty)
  | Nullish (a, b) ->
      let (pre, a', _) = rw a in
      let (pre2, b', _) = rw_expr ctx mode env ~allow_await:false b in
      (pre @ pre2, expr ~span (Nullish (a', b')), VOther i64_ty)
  | Unsafe_expr b ->
      ([], expr ~span (Unsafe_expr (rw_block ctx mode env b)),
       VOther i64_ty)

and rw_assoc ctx mode env ~allow_await span tname member args =
  let rw = rw_expr ctx mode env ~allow_await in
  let rw_args () =
    List.fold_left
      (fun (pre, args', vtys) a ->
         let (p, a', v) = rw a in
         (pre @ p, args' @ [ a' ], vtys @ [ v ]))
      ([], [], []) args
  in
  let split_turbo member =
    match String.index_opt member '@' with
    | Some i ->
        ( String.sub member 0 i,
          Some (String.sub member (i + 1) (String.length member - i - 1)) )
    | None -> (member, None)
  in
  let (member, turbo) = split_turbo member in
  (* shardL: qualified std::sync names classify like the bare
     imported names (sqrequest writes [std::sync::Mutex::new]
     / [std::sync::Arc::ptr_eq] everywhere). *)
  let tname =
    match tname with
    | "std::sync::Arc" -> "Arc"
    | "std::sync::Mutex" -> "Mutex"
    | "std::sync::Condvar" -> "Condvar"
    | "std::rc::Rc" -> "Rc"
    | other -> other
  in
  let turbo_elem () =
    match turbo with
    | Some "i32" -> Prim Sa_types.I32
    | Some "i64" -> i64_ty
    | Some "u64" -> Prim Sa_types.U64
    | Some "u32" -> Prim Sa_types.U32
    | Some "i1" -> bool_ty
    | Some other ->
        err span
          (Printf.sprintf
             "future::pending::<%s> is not in the async subset" other)
    | None -> i64_ty
  in
  (* shardO: a path argument ([AsRef<Path>] in Rust)
     becomes path bytes for the generated fs runtime:
     [&str]/[String] through [.as_bytes()], a
     [PathBuf]/[OsString] through its byte field, so
     non-UTF-8 paths survive. *)
  let rw_path a =
    let (pre, a', v) = rw a in
    let bytes =
      match v with
      | VOther (Struct_ty ("__SlaPathBuf" | "__SlaOsString")) ->
          expr ~span (Ref (expr ~span (Field (a', "bytes"))))
      | VOther
          ( Ref_ty (Struct_ty ("__SlaPathBuf" | "__SlaOsString"))
          | Mut_ref_ty
              (Struct_ty ("__SlaPathBuf" | "__SlaOsString")) ) ->
          expr ~span
            (Ref
               (expr ~span
                  (Field (expr ~span (Deref a'), "bytes"))))
      | _ -> (
          match a'.edesc with
          | Method_call (_, "as_bytes", []) -> a'
          | Ref inner | Ref_mut inner | Borrow inner ->
              expr ~span (Method_call (inner, "as_bytes", []))
          | _ -> expr ~span (Method_call (a', "as_bytes", [])))
    in
    (pre, bytes)
  in
  let fs_result ty =
    VOther
      (Generic_ty ("Result", [ ty; Struct_ty "__SlaIoError" ]))
  in
  match (tname, member) with
  | (("std::io" | "io"), ("stdin" | "stdout" | "stderr"))
    when Sla_error.is_rattle_compat () -> (
      (* slabob r8a: [std::io::stdout()] is the generated
         handle struct over fd 1 (likewise stdin/stderr). *)
      match args with
      | [] ->
          let ty =
            Struct_ty
              ("__SlaIo"
               ^ String.capitalize_ascii member)
          in
          ( [],
            expr ~span
              (Call ("__sla_io_" ^ member, [])),
            VOther ty )
      | _ ->
          err span
            (Printf.sprintf "std::io::%s takes no arguments"
               member))
  | ( ( "std::fs::OpenOptions" | "fs::OpenOptions"
      | "OpenOptions" ),
      "new" )
    when Sla_error.is_rattle_compat ()
         && not (List.mem "OpenOptions" !declared_ty_names) -> (
      match args with
      | [] ->
          ( [],
            expr ~span
              (Assoc_call ("__SlaIoOpenOptions", "new", [])),
            VOther (Struct_ty "__SlaIoOpenOptions") )
      | _ -> err span "OpenOptions::new takes no arguments")
  | ( ( "std::fs::File" | "fs::File" | "File" ),
      (("open" | "create") as member) )
    when Sla_error.is_rattle_compat ()
         && not (List.mem "File" !declared_ty_names) -> (
      (* shardO: [File::open]/[File::create] over the
         generated OpenOptions runtime (read-only /
         write+create+truncate), path as bytes. *)
      match args with
      | [ path ] ->
          let (pre, path') = rw_path path in
          ( pre,
            expr ~span
              (Call
                 ( "__sla_fs_file_" ^ member ^ "_bytes",
                   [ path' ] )),
            fs_result (Struct_ty "__SlaIoFile") )
      | _ ->
          err span
            (Printf.sprintf
               "std::fs::File::%s takes a path in the \
                slabob subset"
               member))
  | (("std::fs::File" | "fs::File" | "File"), "options")
    when Sla_error.is_rattle_compat ()
         && not (List.mem "File" !declared_ty_names) -> (
      match args with
      | [] ->
          ( [],
            expr ~span
              (Assoc_call ("__SlaIoOpenOptions", "new", [])),
            VOther (Struct_ty "__SlaIoOpenOptions") )
      | _ -> err span "File::options takes no arguments")
  | (("std::fs::File" | "fs::File" | "File"), "from_raw_fd")
    when Sla_error.is_rattle_compat ()
         && not (List.mem "File" !declared_ty_names) -> (
      match args with
      | [ a ] ->
          let (pre, a', _) = rw a in
          ( pre,
            expr ~span
              (Assoc_call ("__SlaIoFile", "from_raw_fd", [ a' ])),
            VOther (Struct_ty "__SlaIoFile") )
      | _ -> err span "File::from_raw_fd takes one argument")
  | ( ( "std::io::SeekFrom" | "io::SeekFrom" | "SeekFrom" ),
      (("Start" | "End" | "Current") as variant) )
    when Sla_error.is_rattle_compat ()
         && not (List.mem "SeekFrom" !declared_ty_names) -> (
      match args with
      | [ a ] ->
          let (pre, a', _) = rw a in
          ( pre,
            expr ~span
              (Enum_lit
                 ("__SlaIoSeekFrom", variant, [ ("0", a') ])),
            VOther (Enum_ty "__SlaIoSeekFrom") )
      | _ ->
          err span
            (Printf.sprintf
               "SeekFrom::%s takes one argument" variant))
  | ( ( "std::time::SystemTime" | "time::SystemTime"
      | "SystemTime" ),
      (("UNIX_EPOCH" | "now") as member) )
    when Sla_error.is_rattle_compat ()
         && not (List.mem "SystemTime" !declared_ty_names) -> (
      match args with
      | [] ->
          ( [],
            expr ~span
              (Call
                 ( (if member = "now" then
                      "__sla_system_time_now"
                    else "__sla_system_time_epoch"),
                   [] )),
            VOther (Struct_ty "__SlaSystemTime") )
      | _ ->
          err span
            (Printf.sprintf
               "SystemTime::%s takes no arguments" member))
  | (("std::io::ErrorKind" | "io::ErrorKind"), variant)
    when Sla_error.is_rattle_compat () -> (
      match args with
      | [] ->
          ( [],
            expr ~span
              (Enum_lit ("__SlaIoErrorKind", variant, [])),
            VOther (Enum_ty "__SlaIoErrorKind") )
      | _ ->
          err span
            "std::io::ErrorKind variants take no arguments in \
             the slabob subset")
  | ( ( "std::io::Write" | "io::Write" | "Write" | "std::io::Read"
        | "io::Read" | "Read" | "std::io::Seek" | "io::Seek"
        | "Seek" ),
      ( "write_all" | "write" | "read_to_end"
      | "read_to_string" | "read" | "read_exact" | "flush"
      | "seek" | "stream_position" | "rewind" ) )
    when Sla_error.is_rattle_compat () -> (
      (* slabob r8a: trait-qualified [Write::write_all(&mut
         w, bytes)] / [Read::read_to_end(&mut r, buf)] is the
         inherent method on the generated handle; the [&mut]
         receiver temporary is stripped (the handle is a
         by-copy fd struct). *)
      match args with
      | recv :: rest ->
          let recv =
            match recv.edesc with
            | Ref_mut inner | Ref inner | Borrow inner -> inner
            | _ -> recv
          in
          let (pre, recv', rv) = rw recv in
          let (pre2, rest', _) =
            List.fold_left
              (fun (pre, args', vtys) a ->
                 let (p, a', v) = rw a in
                 (pre @ p, args' @ [ a' ], vtys @ [ v ]))
              ([], [], []) rest
          in
          let v =
            match member with
            | "read_to_end" | "read_to_string" | "read"
            | "write" | "seek" | "stream_position" ->
                fs_result (Prim Sa_types.U64)
            | _ -> fs_result (Prim Sa_types.Void)
          in
          ignore rv;
          ( pre @ pre2,
            expr ~span (Method_call (recv', member, rest')),
            v )
      | [] ->
          err span
            (Printf.sprintf
               "std::io trait call %s needs a receiver" member))
  | ((("std::fs" | "fs") as tname), member)
    when Sla_error.is_rattle_compat () -> (
      (* shardO: the modelled std::fs free-function
         surface over the generated io runtime.  Paths go
         as bytes ([rw_path]); errors carry errno/kind.
         [metadata] follows symlinks (the sart lstat
         handle does not), [remove_dir_all] recurses in
         the runtime (the sart extern deletes plain
         files, Rust errors), [copy] returns the
         destination length.  Unknown members stay loud. *)
      let one_path helper result_ty =
        match args with
        | [ path ] ->
            let (pre, path') = rw_path path in
            ( pre,
              expr ~span (Call (helper, [ path' ])),
              fs_result result_ty )
        | _ ->
            err span
              (Printf.sprintf
                 "%s::%s takes a path in the slabob subset"
                 tname member)
      in
      let two_paths helper result_ty =
        match args with
        | [ a; b ] ->
            let (pre, a') = rw_path a in
            let (pre2, b') = rw_path b in
            ( pre @ pre2,
              expr ~span (Call (helper, [ a'; b' ])),
              fs_result result_ty )
        | _ ->
            err span
              (Printf.sprintf
                 "%s::%s takes two paths in the slabob \
                  subset"
                 tname member)
      in
      match member with
      | "read" ->
          one_path "__sla_fs_read_bytes"
            (Vec_ty (Prim Sa_types.U8))
      | "read_to_string" ->
          one_path "__sla_fs_read_to_string_bytes"
            (Prim Sa_types.Ptr)
      | "metadata" ->
          one_path "__sla_fs_metadata_bytes"
            (Struct_ty "__SlaFsMetadata")
      | "symlink_metadata" ->
          one_path "__sla_fs_symlink_metadata_bytes"
            (Struct_ty "__SlaFsMetadata")
      | "canonicalize" ->
          one_path "__sla_fs_canonicalize_bytes"
            (Struct_ty "__SlaPathBuf")
      | "read_link" ->
          one_path "__sla_fs_read_link_bytes"
            (Struct_ty "__SlaPathBuf")
      | "read_dir" ->
          one_path "__sla_fs_read_dir_bytes"
            (Struct_ty "__SlaFsReadDir")
      | "exists" ->
          one_path "__sla_fs_exists_bytes"
            (Prim Sa_types.I1)
      | "create_dir" ->
          one_path "__sla_fs_create_dir_bytes"
            (Prim Sa_types.Void)
      | "create_dir_all" ->
          one_path "__sla_fs_create_dir_all_bytes"
            (Prim Sa_types.Void)
      | "remove_file" ->
          one_path "__sla_fs_remove_file_bytes"
            (Prim Sa_types.Void)
      | "remove_dir" ->
          one_path "__sla_fs_remove_dir_bytes"
            (Prim Sa_types.Void)
      | "remove_dir_all" ->
          one_path "__sla_fs_remove_dir_all_bytes"
            (Prim Sa_types.Void)
      | "rename" ->
          two_paths "__sla_fs_rename_bytes"
            (Prim Sa_types.Void)
      | "hard_link" ->
          two_paths "__sla_fs_hard_link_bytes"
            (Prim Sa_types.Void)
      | "copy" ->
          two_paths "__sla_fs_copy_bytes"
            (Prim Sa_types.U64)
      | "write" -> (
          (* gapfix-a contents handling: [AsRef<[u8]>], a
             string value goes through [.as_bytes()]. *)
          match args with
          | [ path; contents ] ->
              let contents =
                match contents.edesc with
                | Method_call (_, "as_bytes", []) -> contents
                | _ -> (
                    match infer_ty ctx env contents with
                    | Some (Prim Sa_types.Ptr) ->
                        expr ~span
                          (Method_call
                             (contents, "as_bytes", []))
                    | _ -> contents)
              in
              let (pre, path') = rw_path path in
              let (pre2, contents', _) = rw contents in
              ( pre @ pre2,
                expr ~span
                  (Call
                     ( "__sla_fs_write_bytes",
                       [ path'; contents' ] )),
                fs_result (Prim Sa_types.Void) )
          | _ ->
              err span
                "std::fs::write takes a path and contents \
                 in the slabob subset")
      | "set_permissions" -> (
          match args with
          | [ path; perm ] ->
              let (pre, path') = rw_path path in
              let (pre2, perm', _) = rw perm in
              ( pre @ pre2,
                expr ~span
                  (Call
                     ( "__sla_fs_set_permissions_bytes",
                       [ path'; perm' ] )),
                fs_result (Prim Sa_types.Void) )
          | _ ->
              err span
                "std::fs::set_permissions takes a path and \
                 Permissions in the slabob subset")
      | _ ->
          err span
            (Printf.sprintf
               "%s::%s is not modelled in the slabob subset"
               tname member))
  | (("std::os::unix::fs" | "os::unix::fs"), "symlink")
    when Sla_error.is_rattle_compat () -> (
      match args with
      | [ a; b ] ->
          let (pre, a') = rw_path a in
          let (pre2, b') = rw_path b in
          ( pre @ pre2,
            expr ~span
              (Call ("__sla_fs_symlink_bytes", [ a'; b' ])),
            fs_result (Prim Sa_types.Void) )
      | _ ->
          err span
            "std::os::unix::fs::symlink takes two paths in \
             the slabob subset")
  | (("std::env" | "env"), "args")
    when Sla_error.is_rattle_compat () -> (
      (* slabob r8c-b: [std::env::args()] materialises the
         whole argv as a [Vec<String>] (see mono). *)
      Sla_error.warn span
        "std::env::args is materialised as a Vec<String> \
         in the slabob subset (non-UTF-8 arguments \
         become empty strings)";
      match args with
      | [] ->
          ( [],
            expr ~span (Call ("__sla_env_args", [])),
            VOther (Vec_ty (Prim Sa_types.Ptr)) )
      | _ -> err span "std::env::args takes no arguments")
  | (("std::env" | "env"), ("var" | "var_os" as member))
    when Sla_error.is_rattle_compat () -> (
      (* shardE: [std::env::var(key)] over the generated
         runtime helper ([sa_env_get] buffer surface):
         unset is [Err(NotPresent)], a non-UTF-8 value is
         [Err(NotUnicode(OsString))] with the raw bytes
         preserved, an empty value is [Ok("")].  [var_os]
         is the same lookup without the UTF-8 check. *)
      match args with
      | [ key ] ->
          let (pre, key', _) = rw key in
          ( pre,
            expr ~span
              (Call ("__sla_env_" ^ member, [ key' ])),
            VOther
              (if member = "var" then
                 Generic_ty
                   ( "Result",
                     [ Prim Sa_types.Ptr;
                       Enum_ty "__SlaVarError" ] )
               else
                 Generic_ty
                   ("Option", [ Struct_ty "__SlaOsString" ])) )
      | _ ->
          err span
            (Printf.sprintf
               "std::env::%s takes one key argument in the \
                slabob subset"
               member))
  | ( ("std::env" | "env"),
      ("current_exe" | "current_dir" | "temp_dir" | "home_dir"
       as member) )
    when Sla_error.is_rattle_compat () -> (
      (* shardE: [current_exe]/[current_dir] are
         [io::Result<PathBuf>], [temp_dir] a plain
         [PathBuf] (TMPDIR, else /tmp), [home_dir] an
         [Option<PathBuf>] over [$HOME] only -- the
         getpwuid fallback of the deprecated Rust
         [home_dir] is not modelled, so an unset HOME is
         [None] here where Rattle returns the passwd
         entry (warned, not silent). *)
      if member = "home_dir" then
        Sla_error.warn span
          "std::env::home_dir reads $HOME only in the \
           slabob subset (no getpwuid fallback; unset \
           HOME is None)";
      match args with
      | [] ->
          ( [],
            expr ~span
              (Call ("__sla_env_" ^ member, [])),
            VOther
              (match member with
               | "temp_dir" -> Struct_ty "__SlaPathBuf"
               | "home_dir" ->
                   Generic_ty
                     ("Option", [ Struct_ty "__SlaPathBuf" ])
               | _ ->
                   Generic_ty
                     ( "Result",
                       [ Struct_ty "__SlaPathBuf";
                         Struct_ty "__SlaIoError" ] )) )
      | _ ->
          err span
            (Printf.sprintf
               "std::env::%s takes no arguments" member))
  | (("std::env::consts" | "env::consts"), member)
    when Sla_error.is_rattle_compat () -> (
      (* shardE: [std::env::consts::*] for the one hosted
         target (linux/x86_64, as the sqrequest source
         itself notes: this std only hosts linux).  An
         unknown const is loud, never a guessed value. *)
      let value =
        match member with
        | "OS" -> Some "linux"
        | "FAMILY" -> Some "unix"
        | "ARCH" -> Some "x86_64"
        | "EXE_SUFFIX" | "EXE_EXTENSION" -> Some ""
        | "DLL_PREFIX" -> Some "lib"
        | "DLL_SUFFIX" -> Some ".so"
        | "DLL_EXTENSION" -> Some "so"
        | _ -> None
      in
      match (value, args) with
      | Some v, [] ->
          ([], expr ~span (String_lit v), VOther (Prim Sa_types.Ptr))
      | Some _, _ ->
          err span
            (Printf.sprintf
               "std::env::consts::%s is a constant, not a \
                function"
               member)
      | None, _ ->
          err span
            (Printf.sprintf
               "std::env::consts::%s is not modelled in the \
                slabob subset (OS/FAMILY/ARCH/EXE_SUFFIX/\
                EXE_EXTENSION/DLL_PREFIX/DLL_SUFFIX/\
                DLL_EXTENSION are)"
               member))
  | (("std::env::VarError" | "env::VarError"), member)
    when Sla_error.is_rattle_compat () -> (
      (* shardE: [VarError] variant construction reads as
         the generated [__SlaVarError] enum literal. *)
      match (member, args) with
      | "NotPresent", [] ->
          ( [],
            expr ~span
              (Enum_lit ("__SlaVarError", "NotPresent", [])),
            VOther (Enum_ty "__SlaVarError") )
      | "NotUnicode", [ a ] ->
          let (pre, a', _) = rw a in
          ( pre,
            expr ~span
              (Enum_lit
                 ("__SlaVarError", "NotUnicode", [ ("0", a') ])),
            VOther (Enum_ty "__SlaVarError") )
      | _ ->
          err span
            (Printf.sprintf
               "std::env::VarError has no constructor '%s' \
                in the slabob subset (NotPresent and \
                NotUnicode(OsString) are the variants)"
               member))
  | ( ( "std::path::PathBuf" | "path::PathBuf" | "PathBuf"
      | "std::ffi::OsString" | "ffi::OsString" | "OsString" ),
      ("from" | "new" as member) )
    when Sla_error.is_rattle_compat () -> (
      (* shardE: [PathBuf::from(s)] / [OsString::from(s)]
         copy the string bytes into the generated
         byte-string struct.  [new] takes no argument in
         Rust and yields the empty value. *)
      let is_path =
        match tname with
        | "std::path::PathBuf" | "path::PathBuf" | "PathBuf" ->
            true
        | _ -> false
      in
      let helper =
        if is_path then "__sla_path_buf_from"
        else "__sla_os_string_from"
      in
      let ty =
        Struct_ty
          (if is_path then "__SlaPathBuf" else "__SlaOsString")
      in
      match (member, args) with
      | "from", [ a ] ->
          let (pre, a', _) = rw a in
          (pre, expr ~span (Call (helper, [ a' ])), VOther ty)
      | "new", [] ->
          ( [],
            expr ~span
              (Call (helper, [ expr ~span (String_lit "") ])),
            VOther ty )
      | _ ->
          err span
            (Printf.sprintf
               "%s::%s takes %s in the slabob subset" tname
               member
               (if member = "from" then "one string argument"
                else "no arguments")))
  | (("std::thread" | "thread"), "available_parallelism")
    when Sla_error.is_rattle_compat () ->
      ( [],
        expr ~span (Call ("__sla_available_parallelism", [])),
        VOther
          (Generic_ty
             ( "Result",
               [ Struct_ty "__SlaNonZeroUsize";
                 Struct_ty "__SlaIoError" ] )) )
  | (("std::time::Instant" | "time::Instant" | "Instant"), "now")
    when Sla_error.is_rattle_compat () ->
      ( [],
        expr ~span (Call ("__sla_instant_now", [])),
        VOther (Struct_ty "__SlaInstant") )
  | ( ("std::time::SystemTime" | "time::SystemTime"
      | "SystemTime"),
      "now" )
    when Sla_error.is_rattle_compat () ->
      (* shardP: wall clock over [sa_time_unix_ns] (the
         sqrequest [now_unix]/[gettimeofday] shape). *)
      ( [],
        expr ~span (Call ("__sla_system_time_now", [])),
        VOther (Struct_ty "__SlaSystemTime") )
  | ( ("std::time::SystemTime" | "time::SystemTime"
      | "SystemTime"),
      "default" )
    when Sla_error.is_rattle_compat () -> (
      (* Rust [SystemTime::default()] is [UNIX_EPOCH]. *)
      match args with
      | [] ->
          ( [],
            expr ~span
              (Struct_lit
                 ("__SlaSystemTime", [ ("ns", int_lit ~span 0) ], None)),
            VOther (Struct_ty "__SlaSystemTime") )
      | _ -> err span "SystemTime::default takes no arguments")
  | (("std::time" | "time"), "UNIX_EPOCH")
    when Sla_error.is_rattle_compat () -> (
      match args with
      | [] ->
          ( [],
            expr ~span
              (Struct_lit
                 ("__SlaSystemTime", [ ("ns", int_lit ~span 0) ], None)),
            VOther (Struct_ty "__SlaSystemTime") )
      | _ ->
          err span
            "std::time::UNIX_EPOCH is a constant, not a function")
  | ( ("std::time::Duration" | "time::Duration" | "Duration"),
      ( "from_millis" | "from_secs" | "from_micros" | "from_nanos"
      | "from_secs_f64" | "from_secs_f32" | "new" | "ZERO" | "MAX"
      | "default" ) )
    when Sla_error.is_rattle_compat () -> (
      (* shardP: [new(secs, nanos)], the [ZERO]/[MAX] assoc
         constants and [default()] join the from_* family.
         [MAX] is the u64-ns representation ceiling (about
         584 years), not Rust's secs+nanos pair maximum. *)
      match (member, args) with
      | ("ZERO" | "default"), [] ->
          ( [],
            expr ~span
              (Struct_lit
                 ("__SlaDuration", [ ("ns", int_lit ~span 0) ], None)),
            VOther (Struct_ty "__SlaDuration") )
      | "MAX", [] ->
          ( [],
            expr ~span
              (Struct_lit
                 ( "__SlaDuration",
                   [ ( "ns",
                       expr ~span
                         (Int_lit
                            ( "18446744073709551615",
                              Some Sa_types.U64 )) ) ],
                   None )),
            VOther (Struct_ty "__SlaDuration") )
      | ("ZERO" | "MAX" | "default"), _ ->
          err span
            (Printf.sprintf
               "Duration::%s takes no arguments" member)
      | "new", [ a; b ] ->
          let (pre, a', _) = rw a in
          let (pre2, b', _) = rw b in
          ( pre @ pre2,
            expr ~span
              (Assoc_call ("__SlaDuration", "new", [ a'; b' ])),
            VOther (Struct_ty "__SlaDuration") )
      | "new", _ ->
          err span "Duration::new takes (secs, nanos)"
      | _, [ a ] ->
          let (pre, a', _) = rw a in
          ( pre,
            expr ~span
              (Assoc_call ("__SlaDuration", member, [ a' ])),
            VOther (Struct_ty "__SlaDuration") )
      | _ -> err span "Duration constructor takes one argument")
  | ( ("std::net::Shutdown" | "net::Shutdown" | "Shutdown"),
      (("Read" | "Write" | "Both") as variant) )
    when Sla_error.is_rattle_compat () -> (
      (* shardJ: [std::net::Shutdown::Both] is the generated
         [__SlaNetShutdown] enum literal. *)
      match args with
      | [] ->
          ( [],
            expr ~span (Enum_lit ("__SlaNetShutdown", variant, [])),
            VOther (Enum_ty "__SlaNetShutdown") )
      | _ -> err span "Shutdown variants take no arguments")
  | ( ("std::net::IpAddr" | "net::IpAddr" | "IpAddr"),
      (("V4" | "V6") as variant) )
    when Sla_error.is_rattle_compat () -> (
      (* shardJ: [IpAddr::V4(ipv4)] wraps the modelled
         [__SlaNetIpv4Addr] into the translator's
         [__Rt2saIpAddr] value enum. *)
      match args with
      | [ a ] ->
          let (pre, a', _) = rw a in
          ( pre,
            expr ~span
              (Call
                 ( (if variant = "V4" then "__sla_net_ip_from_v4"
                    else "__sla_net_ip_from_v6"),
                   [ a' ] )),
            VOther (Enum_ty "__Rt2saIpAddr") )
      | _ -> err span "IpAddr::V4/V6 take one argument")
  | ( ( "std::net::TcpStream" | "net::TcpStream" | "TcpStream"
      | "std::net::TcpListener" | "net::TcpListener"
      | "TcpListener" | "std::net::UdpSocket" | "net::UdpSocket"
      | "UdpSocket" | "std::net::SocketAddr" | "net::SocketAddr"
      | "SocketAddr" | "std::net::Ipv4Addr" | "net::Ipv4Addr"
      | "Ipv4Addr" | "std::net::Ipv6Addr" | "net::Ipv6Addr"
      | "Ipv6Addr" ),
      _ )
    when Sla_error.is_rattle_compat () -> (
      (* shardJ: associated constructors of the modelled
         std::net types rewrite to the generated
         [__SlaNet*] struct's impl.  [connect]/[bind] pick
         the [SocketAddr] or [&str] arm by the argument's
         rewritten type; other [ToSocketAddrs] shapes
         (tuple, slice) stay loud. *)
      let base =
        match String.rindex_opt tname ':' with
        | Some i ->
            String.sub tname (i + 1) (String.length tname - i - 1)
        | None -> tname
      in
      let gen = "__SlaNet" ^ base in
      let result_ty =
        Generic_ty
          ("Result", [ Struct_ty gen; Struct_ty "__SlaIoError" ])
      in
      let rw_args () =
        List.fold_left
          (fun (pre, args', vtys) a ->
             let (p, a', v) = rw a in
             (pre @ p, args' @ [ a' ], vtys @ [ v ]))
          ([], [], []) args
      in
      match (base, member) with
      | ( ("TcpStream" | "TcpListener" | "UdpSocket"),
          ("connect" | "bind") ) -> (
          match args with
          | [ a ] ->
              let (pre, a', v) = rw a in
              let m =
                match v with
                | VOther (Struct_ty "__SlaNetSocketAddr") -> member
                | VOther (Prim Sa_types.Ptr)
                | VScalar (Prim Sa_types.Ptr) ->
                    member ^ "_str"
                | _ ->
                    err span
                      (Printf.sprintf
                         "%s::%s takes a SocketAddr or &str in \
                          the slabob subset"
                         base member)
              in
              ( pre,
                expr ~span (Assoc_call (gen, m, [ a' ])),
                VOther result_ty )
          | _ ->
              err span
                (Printf.sprintf "%s::%s takes one argument" base
                   member))
      | "TcpStream", "connect_timeout" -> (
          match args with
          | [ a; d ] ->
              let (pre, a', v) = rw a in
              let (pre2, d', _) = rw d in
              let m =
                match v with
                | VOther (Struct_ty "__SlaNetSocketAddr") ->
                    "connect_timeout"
                | VOther (Prim Sa_types.Ptr)
                | VScalar (Prim Sa_types.Ptr) ->
                    "connect_timeout_str"
                | _ ->
                    err span
                      "TcpStream::connect_timeout takes a \
                       SocketAddr or &str in the slabob subset"
              in
              ( pre @ pre2,
                expr ~span (Assoc_call (gen, m, [ a'; d' ])),
                VOther result_ty )
          | _ ->
              err span
                "TcpStream::connect_timeout takes an address \
                 and a Duration")
      | ( ("TcpStream" | "TcpListener" | "UdpSocket"),
          "from_raw_fd" ) -> (
          match args with
          | [ a ] ->
              let (pre, a', _) = rw a in
              ( pre,
                expr ~span
                  (Assoc_call (gen, "from_raw_fd", [ a' ])),
                VOther (Struct_ty gen) )
          | _ -> err span "from_raw_fd takes one argument")
      | "SocketAddr", "new" -> (
          match args with
          | [ ip; port ] ->
              let (pre, ip', _) = rw ip in
              let (pre2, port', _) = rw port in
              ( pre @ pre2,
                expr ~span
                  (Assoc_call (gen, "new", [ ip'; port' ])),
                VOther (Struct_ty gen) )
          | _ -> err span "SocketAddr::new takes an IpAddr and a port")
      | ("Ipv4Addr" | "Ipv6Addr"), "new" ->
          let (pre, args', _) = rw_args () in
          ( pre,
            expr ~span (Assoc_call (gen, "new", args')),
            VOther (Struct_ty gen) )
      | ("Ipv4Addr" | "Ipv6Addr"), ("LOCALHOST" | "UNSPECIFIED" | "BROADCAST") ->
          let (pre, args', _) = rw_args () in
          ( pre,
            expr ~span
              (Assoc_call
                 ( gen,
                   String.lowercase_ascii member,
                   args' )),
            VOther (Struct_ty gen) )
      | _ ->
          err span
            (Printf.sprintf
               "%s::%s is not modelled in the slabob subset"
               base member))
  | (("std::mem" | "mem"), ("size_of" | "align_of"))
    when Sla_error.is_rattle_compat () -> (
      (* demo-95: mem::size_of::<T>() / align_of::<T>() for
         primitive T, folded to the byte count. *)
      let size =
        match turbo with
        | Some ("i8" | "u8" | "bool" | "i1") -> 1
        | Some ("i16" | "u16") -> 2
        | Some ("i32" | "u32" | "f32" | "char") -> 4
        | Some ("i64" | "u64" | "f64" | "usize" | "isize" | "ptr") -> 8
        | Some ("u128" | "i128") -> 16
        | Some other ->
            err span
              (Printf.sprintf
                 "mem::%s::<%s> is not modelled for                   non-primitive types in the slabob subset"
                 member other)
        | None ->
            err span
              (Printf.sprintf
                 "mem::%s needs a turbofish type in the                   slabob subset" member)
      in
      ( [],
        expr ~span (Int_lit (string_of_int size, None)),
        VOther (Prim Sa_types.U64) ))
  | ( ("std::cmp::Ordering" | "cmp::Ordering" | "Ordering"),
      ("Less" | "Equal" | "Greater") )
    when Sla_error.is_rattle_compat () ->
      (* demo-95: cmp::Ordering as an i64 tag (-1/0/1).
         shardP: [Less] must be a unary negation, not the
         int literal "-1": mono/lower read that literal's
         magnitude only, so [Ordering::Less] evaluated to
         1 whenever the async transform ran (measured with
         a Duration in the same program; without the
         transform the lower assoc arm's Imm "-1" was
         correct). *)
      ( [],
        (match member with
         | "Less" ->
             expr ~span (Unary (Neg, int_lit ~span 1))
         | "Greater" -> int_lit ~span 1
         | _ -> int_lit ~span 0),
        VOther i64_ty )
  | (("std::path::Path" | "path::Path" | "Path"), "new")
    when Sla_error.is_rattle_compat ()
         && not (List.mem "Path" !declared_ty_names) -> (
      (* shardO: [Path::new(s)] is the modelled
         [__SlaPathBuf] byte string (was the bare string
         view with Path methods unmodelled); the Path
         method surface (exists/is_file/metadata/
         canonicalize/join/parent/file_name/...) lives
         on the generated struct. *)
      match args with
      | [ a ] ->
          let (pre, a') = rw_path a in
          ( pre,
            expr ~span
              (Call ("__sla_path_buf_from_bytes", [ a' ])),
            VOther (Struct_ty "__SlaPathBuf") )
      | _ -> err span "Path::new takes one argument")
  | (("std::thread" | "thread"), "sleep") when Sla_error.is_rattle_compat () -> (
      match args with
      | [ a ] ->
          let (pre, a', _) = rw a in
          ( pre,
            expr ~span (Call ("__sla_thread_sleep", [ a' ])),
            VScalar (Prim Sa_types.Void) )
      | _ -> err span "thread::sleep takes one argument")
  | (("std::process" | "process"), "exit") when Sla_error.is_rattle_compat () -> (
      match args with
      | [ a ] ->
          let (pre, a', _) = rw a in
          ( pre,
            expr ~span (Call ("__sla_process_exit", [ a' ])),
            VScalar (Prim Sa_types.Void) )
      | _ -> err span "process::exit takes one argument")
  | ("future", ("ready" | "defer_ready")) -> (
      match args with
      | [ a ] ->
          let (pre, a', av) = rw a in
          let elem =
            match av with
            | VScalar ty -> ty
            | VOther (Rc_ty _ | Box_ty _ as ty) -> ty
            | _ -> i64_ty
          in
          check_elem span elem;
          let kind = if member = "ready" then 0 else 2 in
          let stage = if member = "ready" then 2 else 0 in
          ( pre,
            fut_lit span ~kind ~stage
              ~value:(to_i64 span elem a') ~slots:[] ~child:None
              ~child2:None,
            VFut elem )
      | _ -> err span ("future::" ^ member ^ " takes one argument"))
  | ("future", "pending") ->
      let elem = turbo_elem () in
      ( [],
        fut_lit span ~kind:1 ~stage:0 ~value:(int_lit ~span 0)
          ~slots:[] ~child:None ~child2:None,
        VFut elem )
  | ("future", ("join2" | "select2")) -> (
      match args with
      | [ a; b ] ->
          let (pre, a', av) = rw a in
          let (pre2, b', _) = rw b in
          ignore (elem_of_vty span av);
          let kind = if member = "join2" then 3 else 4 in
          let elem =
            if member = "join2" then Struct_ty "__SlaPair"
            else Struct_ty "__SlaEither"
          in
          ( pre @ pre2,
            fut_lit span ~kind ~stage:0 ~value:(int_lit ~span 0)
              ~slots:[] ~child:(Some a') ~child2:(Some b'),
            VFut elem )
      | _ -> err span ("future::" ^ member ^ " takes two arguments"))
  | ("future", ("pair_left" | "pair_right" | "either_side"
                | "either_left" | "either_right")) -> (
      match args with
      | [ a ] ->
          let (pre, a', _) = rw a in
          let field =
            match member with
            | "pair_left" | "either_left" -> "left"
            | "pair_right" -> "right"
            | "either_side" -> "side"
            | _ -> "value"
          in
          (* either_left/right read the either value field *)
          let a'' =
            if member = "either_left" || member = "either_right" then
              expr ~span (Field (a', "value"))
            else expr ~span (Field (a', field))
          in
          (pre, a'', VScalar i64_ty)
      | _ -> err span ("future::" ^ member ^ " takes one argument"))
  | ("poll", "ready") -> (
      match args with
      | [ a ] ->
          let (pre, a', av) = rw a in
          let elem = match av with VScalar ty -> ty | _ -> i64_ty in
          ( pre,
            expr ~span
              (Struct_lit
                 ( "__SlaPoll",
                   [ ("ready", int_lit ~span 1);
                     ("value", to_i64 span elem a') ],
                   None )),
            VPoll elem )
      | _ -> err span "poll::ready takes one argument")
  | ("poll", "pending") ->
      ( [],
        expr ~span
          (Struct_lit
             ( "__SlaPoll",
               [ ("ready", int_lit ~span 0);
                 ("value", int_lit ~span 0) ],
               None )),
        VPoll (turbo_elem ()) )
  | ("poll", ("is_ready" | "is_pending" | "value")) -> (
      match args with
      | [ a ] ->
          let (pre, a', av) = rw a in
          let elem = match av with VPoll t -> t | _ -> i64_ty in
          (match member with
           | "value" ->
               (pre, of_i64 span elem (expr ~span (Field (a', "value"))),
                VScalar elem)
           | "is_ready" ->
               ( pre,
                 expr ~span
                   (Binary
                      (Eq, expr ~span (Field (a', "ready")),
                       int_lit ~span 1)),
                 VScalar bool_ty )
           | _ ->
               ( pre,
                 expr ~span
                   (Binary
                      (Ne, expr ~span (Field (a', "ready")),
                       int_lit ~span 1)),
                 VScalar bool_ty ))
      | _ -> err span ("poll::" ^ member ^ " takes one argument"))
  | ("task", "new") -> (
      match args with
      | [ a ] ->
          let (pre, a', av) = rw a in
          let elem = elem_of_vty span av in
          ( pre,
            expr ~span
              (Struct_lit
                 ( "__SlaTask",
                   [ ("fut", a'); ("ready", int_lit ~span 0);
                     ("result", int_lit ~span 0) ],
                   None )),
            VTask elem )
      | _ -> err span "task::new takes one argument")
  | ("task", ("poll" | "is_ready" | "state" | "result")) -> (
      match args with
      | [ a ] ->
          let (pre, a', av) = rw a in
          let elem = match av with VTask t -> t | _ -> i64_ty in
          (match member with
           | "poll" ->
               if not (is_place a') then
                 err span "task::poll needs a task place (a variable)";
               ( pre,
                 expr ~span
                   (Call
                      ( "__sla_task_poll",
                        [ expr ~span (Borrow a') ] )),
                 VScalar bool_ty )
           | "is_ready" ->
               ( pre,
                 expr ~span
                   (Binary
                      (Eq, expr ~span (Field (a', "ready")),
                       int_lit ~span 1)),
                 VScalar bool_ty )
           | "state" ->
               (pre, expr ~span (Field (a', "ready")), VScalar i64_ty)
           | _ ->
               ( pre,
                 extract span elem (expr ~span (Field (a', "fut"))),
                 (match elem with
                  | Struct_ty "__SlaPair" -> VPair
                  | Struct_ty "__SlaEither" -> VEither
                  | ty -> VScalar ty) ))
      | _ -> err span ("task::" ^ member ^ " takes one argument"))
  | ("executor", "new") -> (
      match args with
      | [ a ] -> (
          match a.edesc with
          | Array_lit elems ->
              let vname = fresh ctx "tasks" in
              let pre =
                [ stmt ~span
                    (Let
                       ( vname,
                         Some (Vec_ty task_struct_ty),
                         expr ~span (Assoc_call ("Vec", "new", [])) )) ]
              in
              let (pre2, pushes) =
                List.fold_left
                  (fun (pre, pushes) el ->
                     let (p, el', _) = rw el in
                     ( pre @ p,
                       pushes
                       @ [ stmt ~span
                             (Expr_stmt
                                (expr ~span
                                   (Method_call
                                      (ident ~span vname, "push",
                                       [ el' ])))) ] ))
                  ([], []) elems
              in
              ( pre @ pre2 @ pushes,
                expr ~span
                  (Struct_lit
                     ("__SlaExec", [ ("tasks", ident ~span vname) ],
                      None)),
                VExec )
          | Ident name -> (
              match lookup env name with
              | Some { bvty = VOther (Array_ty (_, n)); _ } ->
                  (* [let tasks = [t1, t2]; executor::new(tasks)] *)
                  let vname = fresh ctx "tasks" in
                  let pre =
                    [ stmt ~span
                        (Let
                           ( vname, Some (Vec_ty task_struct_ty),
                             expr ~span
                               (Assoc_call ("Vec", "new", [])) )) ]
                    @ List.init n (fun i ->
                          stmt ~span
                            (Expr_stmt
                               (expr ~span
                                  (Method_call
                                     ( ident ~span vname, "push",
                                       [ expr ~span
                                           (Index
                                              ( ident ~span name,
                                                int_lit ~span i )) ] )))))
                  in
                  ( pre,
                    expr ~span
                      (Struct_lit
                         ("__SlaExec", [ ("tasks", ident ~span vname) ],
                          None)),
                    VExec )
              | _ ->
                  let (pre, a', _) = rw a in
                  ( pre,
                    expr ~span
                      (Struct_lit
                         ("__SlaExec", [ ("tasks", a') ], None)),
                    VExec ))
          | _ ->
              let (pre, a', _) = rw a in
              ( pre,
                expr ~span
                  (Struct_lit
                     ("__SlaExec", [ ("tasks", a') ], None)),
                VExec ))
      | _ -> err span "executor::new takes one argument")
  | ("executor", "poll_one") -> (
      match args with
      | [ a; i ] ->
          let (pre, a', _) = rw a in
          let (pre2, i', _) = rw i in
          if not (is_place a') then
            err span "executor::poll_one needs an executor place";
          ( pre @ pre2,
            expr ~span
              (Call
                 ( "__sla_exec_poll_one",
                   [ expr ~span (Borrow a');
                     expr ~span (Cast (i', i64_ty)) ] )),
            VScalar bool_ty )
      | _ -> err span "executor::poll_one takes two arguments")
  | ("executor", "poll_ready_count") -> (
      match args with
      | [ a ] ->
          let (pre, a', _) = rw a in
          if not (is_place a') then
            err span "executor::poll_ready_count needs an executor place";
          ( pre,
            expr ~span
              (Call
                 ( "__sla_exec_poll_ready_count",
                   [ expr ~span (Borrow a') ] )),
            VScalar (Prim Sa_types.U64) )
      | _ -> err span "executor::poll_ready_count takes one argument")
  | ("Duration", "from_millis") -> (
      match args with
      | [ a ] ->
          let (pre, a', _) = rw a in
          ( pre,
            expr ~span (Cast (a', Prim Sa_types.U64)),
            VScalar (Prim Sa_types.U64) )
      | _ -> err span "Duration::from_millis takes one argument")
  | ("thread", "sleep") -> (
      match args with
      | [ a ] ->
          let (pre, a', _) = rw a in
          ( pre @ [ sleep_stmt span a' ],
            int_lit ~span 0,
            VScalar (Prim Sa_types.Void) )
      | _ -> err span "thread::sleep takes one argument (a Duration)")
  | ("Instant", "now") ->
      ( [],
        expr ~span
          (Cast
             ( expr ~span (Call ("sa_time_instant_ns", [])),
               Prim Sa_types.U64 )),
        VScalar (Prim Sa_types.U64) )
  | ("Box", "new") -> (
      match args with
      | [ a ] -> (
          (* slabob r8c GHA fix: a heterogeneous tuple literal
             payload is the generated tuple struct (the
             [Mutex::new] shape), not an array of the first
             element type. *)
          match (a.edesc, infer_ty ctx env a) with
          | Array_lit elems, Some (Generic_ty ("__SlaTuple", tys))
            when List.length elems = List.length tys ->
              let (pre, elems', _) =
                List.fold_left
                  (fun (pre, es, vs) e ->
                     let (p, e', v) = rw e in
                     (pre @ p, es @ [ e' ], vs @ [ v ]))
                  ([], [], []) elems
              in
              let tys' = List.map rewrite_ty tys in
              ignore (tuple_struct_ty tys');
              ( pre,
                expr ~span
                  (Assoc_call
                     ( "Box", "new",
                       [ expr ~span
                           (Struct_lit
                              ( tuple_struct_name tys',
                                List.mapi
                                  (fun i e ->
                                     (string_of_int i, e))
                                  elems',
                                None )) ] )),
                VOther (Box_ty (tuple_struct_ty tys')) )
          | _ -> (
              let (pre, a', av) = rw a in
              match av with
              | VFut elem ->
                  (* BT: Box<future<T>> is the future value
                     itself (the state struct is already a
                     heap-shaped aggregate; *boxed copies it
                     out). *)
                  (pre, a', VBoxFut elem)
              | _ ->
                  ( pre,
                    expr ~span (Assoc_call ("Box", "new", [ a' ])),
                    VOther (Box_ty (ty_of_vty av)) )))
      | _ -> err span "Box::new takes one argument")
  | (("Rc" | "Arc" | "std::rc::Rc" | "std::sync::Arc"), "new") -> (
      match args with
      | [ a ] -> (
          (* rt2sa shardI: qualified spellings read as the bare
             builtin, and the emitted Assoc_call is normalised
             to the bare name mono/lowering already resolve. *)
          let kind =
            if tname = "Rc" || tname = "std::rc::Rc" then Rc else Arc
          in
          let tname = if kind = Rc then "Rc" else "Arc" in
          match (a.edesc, infer_ty ctx env a) with
          | Array_lit elems, Some (Generic_ty ("__SlaTuple", tys))
            when List.length elems = List.length tys ->
              let (pre, elems', _) =
                List.fold_left
                  (fun (pre, es, vs) e ->
                     let (p, e', v) = rw e in
                     (pre @ p, es @ [ e' ], vs @ [ v ]))
                  ([], [], []) elems
              in
              let tys' = List.map rewrite_ty tys in
              ignore (tuple_struct_ty tys');
              ( pre,
                expr ~span
                  (Assoc_call
                     ( tname, "new",
                       [ expr ~span
                           (Struct_lit
                              ( tuple_struct_name tys',
                                List.mapi
                                  (fun i e ->
                                     (string_of_int i, e))
                                  elems',
                                None )) ] )),
                VOther (Rc_ty (kind, tuple_struct_ty tys')) )
          | _ ->
              let (pre, a', av) = rw a in
              ( pre,
                expr ~span (Assoc_call (tname, "new", [ a' ])),
                VOther (Rc_ty (kind, rewrite_ty (ty_of_vty av))) ))
      | _ -> err span (tname ^ "::new takes one argument"))
  | ("Chan", "new") -> (
      match args with
      | [ cap ] ->
          let elem =
            match ctx.chan_hint with
            | Some elem -> elem
            | None ->
                err span
                  "cannot infer the Chan element type of \
                   Chan::new (annotate the binding, e.g. \
                   let ch: Chan<u64> = Chan::new(1);)"
          in
          ignore (register_chan_payload ctx span elem);
          let (pre, cap', _) = rw cap in
          ( pre,
            expr ~span
              (Call
                 ( "__sla_chan_make",
                   [ expr ~span
                       (Cast (cap', Prim Sa_types.U64)) ] )),
            VChan elem )
      | _ -> err span "Chan::new takes one capacity argument")
  | ("String", "new") -> (
      match args with
      | [] ->
          ( [],
            expr ~span (Assoc_call ("String", "new", [])),
            VScalar (Prim Sa_types.Ptr) )
      | _ -> err span "String::new takes no arguments")
  | ("Condvar", "new") ->
      ctx.bt_condvar_used <- true;
      if args <> [] then err span "Condvar::new takes no arguments";
      ( [],
        expr ~span
          (Struct_lit ("__BtCondvar", [ ("gen", int_lit ~span 0) ], None)),
        VCondvar )
  | (("std::thread" | "thread"), "current")
    when Sla_error.is_rattle_compat () ->
      ctx.bt_thread_used <- true;
      if args <> [] then
        err span "thread::current takes no arguments";
      ( [],
        expr ~span
          (Struct_lit
             ( "__BtThread",
               [ ( "id",
                   expr ~span
                     (Cast
                        ( expr ~span
                            (Call ("sa_thread_current_id", [])),
                          i64_ty )) ) ],
               None )),
        VOther (Struct_ty "__BtThread") )
  | (("Mutex" | "std::sync::Mutex"), "new") -> (
      match args with
      | [ a ] ->
          (* slabob r7e: Mutex<T> for non-scalar T.  The
             payload rides in a generated holder behind
             [Rc::into_raw] in the [data] word, so
             tuple/Vec/String/Result/
             struct elements need only element-type modelling:
             the annotation hint wins, a tuple literal infers
             a tuple element from its fields, other values
             infer from their classification.  Uninferrable
             or unmodelled elements reject loudly instead of
             silently boxing them as an i64 word. *)
          let elem_ty_of_vty = function
            | VScalar ty -> ty
            | VOther ty when ty <> i64_ty -> ty
            | VMutex e -> Generic_ty ("Mutex", [ e ])
            | VJoin -> i64_ty
            | VCondvar -> Struct_ty "__BtCondvar"
            | VChan e -> Generic_ty ("Chan", [ e ])
            | VDyn t -> Struct_ty ("__BtDyn_" ^ t)
            | _ ->
                err span
                  "cannot infer the Mutex element type in the \
                   async subset (annotate the binding, e.g. \
                   let m: Mutex<Vec<i64>> = Mutex::new(v); \
                   future/task/guard elements are not modelled)"
          in
          let mutex_hint =
            match ctx.bt_mutex_hint with
            | Some (Struct_ty n) -> (
                match expand_alias_ty n [] with
                | Some rhs -> Some rhs
                | None -> ctx.bt_mutex_hint)
            | Some (Generic_ty (n, args)) -> (
                match expand_alias_ty n args with
                | Some rhs -> Some rhs
                | None -> ctx.bt_mutex_hint)
            | hint -> hint
          in
          let (pre, a', elem) =
            match (mutex_hint, a.edesc) with
            | Some (Generic_ty ("__SlaTuple", tys)), Array_lit elems
              when List.length elems = List.length tys ->
                let (pre, elems', _) =
                  List.fold_left
                    (fun (pre, es, vs) e ->
                       let (p, e', v) = rw e in
                       (pre @ p, es @ [ e' ], vs @ [ v ]))
                    ([], [], []) elems
                in
                let tys' = List.map rewrite_ty tys in
                ignore (tuple_struct_ty tys');
                ( pre,
                  expr ~span
                    (Struct_lit
                       ( tuple_struct_name tys',
                         List.mapi
                           (fun i e -> (string_of_int i, e))
                           elems',
                         None )),
                  Generic_ty ("__SlaTuple", tys) )
            | Some (Array_ty _ as hint), Array_lit _ ->
                let (pre, a', _) = rw a in
                (pre, a', hint)
            | Some _, Array_lit _ ->
                err span
                  "Mutex::new tuple literal element type is \
                   not a tuple type in the async subset \
                   (an opaque type-alias element does not \
                   expand; annotate Mutex<(...)> with the \
                   tuple type)"
            | None, Array_lit elems ->
                (* slabob r7f: each tuple field infers from
                   its own classification, a nested tuple
                   literal recurses, and a field that is not
                   inferable at the construction site
                   ([Vec::new()], [None], an unknown-typed
                   value) takes its type from a cross-use
                   hint ([job.3 = split(..)] in the rest of
                   the block) or rejects loudly naming the
                   field. *)
                let rec rw_field idx (e : expr) =
                  let hint =
                    match idx with
                    | Some i ->
                        List.assoc_opt i ctx.bt_mutex_field_hints
                    | None -> None
                  in
                  let field_err what =
                    err e.espan
                      (Printf.sprintf
                         "cannot infer the Mutex tuple field \
                          %s type in the async subset (%s; \
                          annotate the binding, e.g. let m: \
                          Mutex<(i64, Vec<i64>)> = \
                          Mutex::new((0, Vec::new())); a \
                          later guard assignment \
                          [g.%s = value] or push also fixes \
                          the type)"
                         (match idx with
                          | Some i -> string_of_int i
                          | None -> "nested")
                         what
                         (match idx with
                          | Some i -> string_of_int i
                          | None -> "N"))
                  in
                  match e.edesc with
                  | Array_lit fields when fields <> [] ->
                      Sla_error.warn e.espan
                        "nested tuple/array literal in a                          Mutex element read as a tuple                          (ambiguous form)";
                      let (pre, fields', tys) =
                        List.fold_left
                          (fun (pre, es, tys) fe ->
                             let (p, fe', ty) =
                               rw_field None fe
                             in
                             (pre @ p, es @ [ fe' ], tys @ [ ty ]))
                          ([], [], []) fields
                      in
                      let tys' = List.map rewrite_ty tys in
                      ignore (tuple_struct_ty tys');
                      ( pre,
                        expr ~span
                          (Struct_lit
                             ( tuple_struct_name tys',
                               List.mapi
                                 (fun i fe ->
                                    (string_of_int i, fe))
                                 fields',
                               None )),
                        Generic_ty ("__SlaTuple", tys) )
                  | Assoc_call ("Vec", ("new" | "with_capacity"), _)
                  | None_ctor -> (
                      match hint with
                      | Some ty ->
                          Sla_error.warn e.espan
                            "Mutex tuple field type inferred                              from a later guard assignment/push                              (cross-use inference; other array                              elements assumed the same type)";
                          let (pre, e', _) = rw e in
                          (pre, e', ty)
                      | None ->
                          field_err
                            "an empty Vec/None carries no \
                             element type")
                  | Some_ctor { edesc = Ident n; _ }
                    when (match lookup env n with
                          | Some b -> b.bvty = VJoin
                          | None -> false) ->
                      (* shardL: [Some(worker)] JoinHandle field
                         of a Mutex tuple state: the handle is
                         the bare i64. *)
                      let (pre, e', _) = rw e in
                      (pre, e', Generic_ty ("Option", [ i64_ty ]))
                  | Some_ctor _ | Ok_ctor _ | Err_ctor _
                    when infer_ty ctx env e = None -> (
                      match hint with
                      | Some ty ->
                          let (pre, e', _) = rw e in
                          (pre, e', ty)
                      | None ->
                          field_err
                            "the constructor payload type is \
                             not inferable")
                  | _ ->
                      let (pre, e', v) = rw e in
                      let ty =
                        match v with
                        | VScalar ty -> ty
                        | VOther ty when ty <> i64_ty -> ty
                        | VMutex elem ->
                            Generic_ty ("Mutex", [ elem ])
                        | VChan elem -> Generic_ty ("Chan", [ elem ])
                        | VDyn t -> Struct_ty ("__BtDyn_" ^ t)
                        | _ -> (
                            match infer_ty ctx env e with
                            | Some ty when ty <> i64_ty -> ty
                            | _ -> (
                                match hint with
                                | Some ty -> ty
                                | None ->
                                    field_err
                                      "the field value type is \
                                       not inferable; \
                                       future/task/guard \
                                       elements are not \
                                       modelled"))
                      in
                      (* slabob r8c GHA fix round 2: the
                         [rw] classification of a [&]/[&mut]
                         field is the pointee's, so re-wrap
                         it: bob's [Mutex<(usize, &mut
                         Vec<..>, ..)>] field is one borrow
                         word, not an inline Vec home (the
                         guard side already lays it out as
                         the borrow word). *)
                      let ty =
                        match (e.edesc, ty) with
                        | Ref _, (Ref_ty _ | Mut_ref_ty _) -> ty
                        | Ref _, _ -> Ref_ty ty
                        | Ref_mut _, (Ref_ty _ | Mut_ref_ty _) -> ty
                        | Ref_mut _, _ -> Mut_ref_ty ty
                        | _ -> ty
                      in
                      (pre, e', ty)
                in
                let (pre, elems', tys) =
                  List.fold_left
                    (fun (pre, es, tys) (i, e) ->
                       let (p, e', ty) = rw_field (Some i) e in
                       (pre @ p, es @ [ e' ], tys @ [ ty ]))
                    ([], [], [])
                    (List.mapi (fun i e -> (i, e)) elems)
                in
                let tys' = List.map rewrite_ty tys in
                ignore (tuple_struct_ty tys');
                ( pre,
                  expr ~span
                    (Struct_lit
                       ( tuple_struct_name tys',
                         List.mapi
                           (fun i e -> (string_of_int i, e))
                           elems',
                         None )),
                  Generic_ty ("__SlaTuple", tys) )
            | Some hint, _ ->
                let (pre, a', _) = rw a in
                (pre, a', hint)
            | None, Assoc_call ("Vec", ("new" | "with_capacity"), _)
            | None, None_ctor -> (
                (* slabob r7f: a direct empty-Vec element
                   takes a cross-use hint ([*g = value] /
                   [g.push(x)] through a guard) when the
                   binding is let-bound; otherwise the r7e
                   loud boundary stands. *)
                match
                  List.assoc_opt 0 ctx.bt_mutex_field_hints
                with
                | Some ty ->
                    Sla_error.warn span
                      "Mutex element type inferred from a                        later guard assignment/push (cross-use                        inference)";
                    let (pre, a', _) = rw a in
                    (pre, a', ty)
                | None ->
                    err span
                      "cannot infer the Mutex element type of \
                       Mutex::new(Vec::new()) in the async \
                       subset (annotate the binding, e.g. \
                       let m: Mutex<Vec<i64>> = \
                       Mutex::new(Vec::new());)")
            | None, _ ->
                let (pre, a', av) = rw a in
                let elem =
                  match av with
                  | VOther ty when ty = i64_ty -> (
                      match infer_ty ctx env a with
                      | Some ty when ty <> i64_ty -> ty
                      | _ -> elem_ty_of_vty av)
                  | _ -> elem_ty_of_vty av
                in
                let elem =
                  match (a.edesc, elem) with
                  | Ref _, (Ref_ty _ | Mut_ref_ty _) -> elem
                  | Ref _, _ -> Ref_ty elem
                  | Ref_mut _, (Ref_ty _ | Mut_ref_ty _) -> elem
                  | Ref_mut _, _ -> Mut_ref_ty elem
                  | _ -> elem
                in
                (pre, a', elem)
          in
          (match elem with
           | Ty_var _ | Closure_ty _ ->
               err span
                 "Mutex element type is not modelled in the \
                  async subset (generic/closure element)"
           | _ -> ());
          if
            not
              (List.exists
                 (fun e ->
                    mutex_struct_name e = mutex_struct_name elem)
                 ctx.bt_mutex_elems)
          then ctx.bt_mutex_elems <- elem :: ctx.bt_mutex_elems;
          let hname = fresh ctx "mutexh" in
          let pre =
            pre
            @ [ stmt ~span (Let (hname, Some i64_ty, int_lit ~span 0));
                stmt ~span
                  (Expr_stmt
                     (expr ~span
                        (Call
                           ( "sa_sync_mutex_new",
                             [ expr ~span (Ref (ident ~span hname)) ] )))) ]
          in
          ( pre,
            expr ~span
              (Struct_lit
                 ( mutex_struct_name elem,
                   [ ("handle", ident ~span hname);
                     ( "data",
                       expr ~span
                         (Cast
                            ( expr ~span
                                (Assoc_call
                                   ( "Rc", "into_raw",
                                     [ expr ~span
                                         (Assoc_call
                                            ( "Rc", "new",
                                              [ expr ~span
                                                  (Struct_lit
                                                     ( mutex_payload_name
                                                         elem,
                                                       [ ("v", a') ],
                                                       None )) ] ))
                                     ] )),
                              i64_ty )) ) ],
                   None )),
            VMutex elem )
      | _ -> err span "Mutex::new takes one argument")
  | (("thread" | "std::thread"), "spawn")
    when (match args with
          | [ { edesc = Borrow { edesc = Closure _; _ }; _ } ] -> true
          (* shardL: rattle-compat [std::thread::spawn(move ||
             ...)] is a real OS thread, not the lower serial
             model (which stays for native [thread::spawn(||)]
             without the move marker). *)
          | [ { edesc = Closure _; _ } ]
            when Sla_error.is_rattle_compat () ->
              true
          | _ -> false) -> (
      match args with
      | [ clo ] ->
          let (cparams, cbody) =
            match clo.edesc with
            | Closure (ps, _cret, body) -> (ps, body)
            | Borrow { edesc = Closure (ps, _cret, body); _ } -> (ps, body)
            | _ ->
                err span
                  "thread::spawn takes a move closure \
                   (^|| ...) in the async subset"
          in
          if cparams <> [] then
            err span "thread::spawn closure takes no parameters";
          (* Captures: idents in the body bound in [env].
             shardL: walk every expr/stmt shape (block bodies,
             match arms, nested closures, apply callees); the
             old walker only saw tails, so a compat block body
             captured nothing and its captures were undefined
             in the entry fn.  Names declared inside the body
             that shadow an outer binding are still captured
             (pre-existing boundary). *)
          let rec idents (e : expr) acc =
            match e.edesc with
            | Ident n -> if List.mem n acc then acc else n :: acc
            | Call (_, es) | Assoc_call (_, _, es)
            | Generic_call (_, _, es) ->
                List.fold_left (fun a x -> idents x a) acc es
            | Apply (f, es) ->
                List.fold_left (fun a x -> idents x a) (idents f acc) es
            | Method_call (r, _, es) ->
                List.fold_left (fun a x -> idents x a) (idents r acc) es
            | Binary (_, a, b) -> idents b (idents a acc)
            | Unary (_, a) | Cast (a, _) | Ref a | Ref_mut a | Borrow a
            | Deref a | Try a | Await a | Some_ctor a | Ok_ctor a
            | Err_ctor a | Array_repeat (a, _) -> idents a acc
            | Field (a, _) -> idents a acc
            | Index (a, i) -> idents i (idents a acc)
            | Struct_lit (_, fs, u) | Generic_struct_lit (_, _, fs, u) ->
                let acc =
                  List.fold_left (fun a (_, x) -> idents x a) acc fs
                in
                (match u with Some u -> idents u acc | None -> acc)
            | Enum_lit (_, _, fs) | Generic_enum_lit (_, _, _, fs) ->
                List.fold_left (fun a (_, x) -> idents x a) acc fs
            | Array_lit es ->
                List.fold_left (fun a x -> idents x a) acc es
            | If_expr (c, t, el) ->
                let acc = idents_block t (idents c acc) in
                (match el with
                 | Some b -> idents_block b acc
                 | None -> acc)
            | Match_expr (s, arms) ->
                List.fold_left
                  (fun a (arm : match_arm) ->
                     let a =
                       match arm.guard with
                       | Some g -> idents g a
                       | None -> a
                     in
                     idents_block arm.body a)
                  (idents s acc) arms
            | Switch_expr (s, cases) ->
                List.fold_left
                  (fun a c -> idents_block c.sbody a)
                  (idents s acc) cases
            | Closure (_, _cret, body) -> idents body acc
            | Opt_chain (r, _, template) ->
                idents template (idents r acc)
            | Nullish (a, b) -> idents b (idents a acc)
            | Unsafe_expr b -> idents_block b acc
            | Go_spawn (_, call) -> idents call acc
            | Int_lit _ | Float_lit _ | String_lit _ | Bool_lit _
            | None_ctor ->
                acc
          and idents_block (b : block) acc =
            let acc =
              List.fold_left (fun a s -> idents_stmt s a) acc b.stmts
            in
            match b.tail with Some t -> idents t acc | None -> acc
          and idents_stmt (s : stmt) acc =
            match s.sdesc with
            | Let (_, _, e) | Let_const (_, _, e) | Expr_stmt e
            | Defer e ->
                idents e acc
            | Place_assign (p, _, v) -> idents v (idents p acc)
            | Nullish_assign (p, v) -> idents v (idents p acc)
            | Return (Some e) -> idents e acc
            | Block_stmt b | Arena_block b -> idents_block b acc
            | While (c, b) -> idents_block b (idents c acc)
            | For (_, lo, hi, b) ->
                idents_block b (idents hi (idents lo acc))
            | For_keys (_, recv, b) -> idents_block b (idents recv acc)
            | Select_stmt arms ->
                List.fold_left
                  (fun a (arm : select_arm) ->
                     let a =
                       match arm.skind with
                       | Sel_recv (ch, _) -> idents ch a
                       | Sel_send (ch, v) -> idents v (idents ch a)
                       | Sel_timeout ns -> idents ns a
                       | Sel_default -> a
                     in
                     idents_block arm.selbody a)
                  acc arms
            | Return None | Break | Continue | Handle_fails _
            | Using_stmt _ ->
                acc
          in
          let caps =
            List.filter_map
              (fun n ->
                 match lookup env n with
                 | Some b -> Some b
                 | None -> None)
              (List.rev (idents cbody []))
          in
          let entry = fresh ctx "spawn_entry" in
          let arg_struct = fresh ctx "SpawnArg" in
          let cap_fields =
            List.map
              (fun b ->
                 ("cap_" ^ b.bname, rewrite_ty (ty_of_vty b.bvty)))
              caps
          in
          ctx.bt_decls <-
            Struct
              { sname = arg_struct; stparams = []; sopaque = false; sunion = false;
                sfields = cap_fields; sspan = span }
            :: ctx.bt_decls;
          let entry_env =
            List.map (fun b -> { b with bloc = LPlain }) caps
          in
          let (body_pre, body', body_vty) =
            rw_expr ctx Sync entry_env ~allow_await:false cbody
          in
          (* shardL: an integer closure result rides the join
             handle back ([h.join()] is that i64); a unit/other
             result joins as 0. *)
          let body_tail_ty =
            let tail =
              match cbody.edesc with
              | If_expr (_, t, None) -> t.tail
              | Unsafe_expr b -> b.tail
              | _ -> Some cbody
            in
            match tail with
            | Some te -> infer_ty ctx entry_env te
            | None -> None
          in
          let (body_stmts, entry_tail) =
            match (body_vty, body_tail_ty) with
            | ( VScalar
                  (Prim
                     ( Sa_types.I8 | Sa_types.I16 | Sa_types.I32
                     | Sa_types.I64 | Sa_types.U8 | Sa_types.U16
                     | Sa_types.U32 | Sa_types.U64 | Sa_types.I1 )),
                _ )
            | ( _,
                Some
                  (Prim
                     ( Sa_types.I8 | Sa_types.I16 | Sa_types.I32
                     | Sa_types.I64 | Sa_types.U8 | Sa_types.U16
                     | Sa_types.U32 | Sa_types.U64 | Sa_types.I1 )) ) ->
                ( [ stmt ~span
                      (Let
                         ( "__bt_result",
                           Some i64_ty,
                           expr ~span (Cast (body', i64_ty)) )) ],
                  ident ~span "__bt_result" )
            | _ -> ([ stmt ~span (Expr_stmt body') ], int_lit ~span 0)
          in
          let entry_stmts =
            [ stmt ~span
                (Let
                   ( "__bt_packed",
                     Some (Rc_ty (Rc, Struct_ty arg_struct)),
                     expr ~span
                       (Cast
                          ( ident ~span "__bt_arg",
                            Rc_ty (Rc, Struct_ty arg_struct) )) )) ]
            @ List.map
                (fun b ->
                   stmt ~span
                     (Let
                        ( b.bname,
                          Some (rewrite_ty (ty_of_vty b.bvty)),
                          expr ~span
                            (Field
                               (ident ~span "__bt_packed",
                                "cap_" ^ b.bname)) )))
                caps
            @ body_pre @ body_stmts
          in
          ctx.bt_decls <-
            Func
              { fname = entry; ftparams = [];
                params =
                  [ { pname = "__bt_arg"; pty = i64_ty;
                      pborrow = false; pref = false; pmut = false; pstr = false } ];
                ret_ty = i64_ty; ret_borrow_origin = None;
                body =
                  { stmts = entry_stmts; tail = Some entry_tail };
                is_extern = false; is_proto = false;
                is_variadic = false; va_name = None; fcaps = None;
                ffails = None; is_async = false; fpub = false; fno_mangle = false; fspan = span }
            :: ctx.bt_decls;
          let packed = fresh ctx "packed" in
          let cap_exprs =
            List.map
              (fun b ->
                 let (_, e', _) =
                   rw_expr ctx mode env ~allow_await:false
                     (ident ~span b.bname)
                 in
                 ("cap_" ^ b.bname, e'))
              caps
          in
          let pre =
            [ stmt ~span
                (Let
                   ( packed,
                     Some (Rc_ty (Rc, Struct_ty arg_struct)),
                     expr ~span
                       (Assoc_call
                          ( "Rc", "new",
                            [ expr ~span
                                (Struct_lit (arg_struct, cap_exprs, None)) ] )) ));
              ]
          in
          ( pre,
            expr ~span
              (Call
                 ( "__bt_thr_spawn_" ^ entry,
                   [ expr ~span
                       (Cast
                          ( expr ~span
                              (Assoc_call
                                 ( "Rc", "into_raw",
                                   [ ident ~span packed ] )),
                            i64_ty )) ] )),
            VJoin )
      | _ -> err span "thread::spawn takes one argument")
  | _ ->
      let (pre, args', arg_vtys) = rw_args () in
      (* RattleDemos 100: a qualified method call
         ([Holder::take_dyn(&h, &Sq { .. })]) coerces its
         non-self arguments against the impl signature,
         like the method-call form.  An arity that matches
         neither [self :: params] nor [params] keeps the
         existing loud lowering path. *)
      let (pre, args') =
        match Hashtbl.find_opt ctx.method_sigs (tname, member) with
        | Some (params, false)
          when List.length args' = List.length params + 1 -> (
            match (args', arg_vtys) with
            | self_arg :: rest, _ :: rest_vtys ->
                let (pre, rest) =
                  coerce_dyn_args ctx span env params pre rest
                    rest_vtys
                in
                (pre, self_arg :: rest)
            | _ -> (pre, args'))
        | Some (params, false)
          when List.length args' = List.length params ->
            coerce_dyn_args ctx span env params pre args' arg_vtys
        | _ -> (pre, args')
      in
      (pre, expr ~span (Assoc_call (tname, member, args')), VOther i64_ty)

and rw_go_spawn ctx mode env span supervised call =
  (match mode with
   | Async _ ->
       err span
         "go spawn inside an async fn is not in the \\
          go/Chan subset"
   | Sync -> ());
  ctx.go_chan_used <- true;
  let (name, args) =
    match call.edesc with
    | Call (name, args) -> (name, args)
    | Apply _ ->
        err span
          "go spawn through a function value is not in the \\
           go/Chan subset yet"
    | Method_call _ ->
        err span
          "go spawn of a method call is not in the go/Chan \\
           subset yet"
    | _ -> err span "go operand is not a call expression"
  in
  let (params, _ret, is_async, is_extern) =
    if name = "__sla_monitor_worker" then
      ( [ { pname = "h"; pty = Prim Sa_types.U64;
            pborrow = false; pref = false; pmut = false; pstr = false };
          { pname = "ch"; pty = Prim Sa_types.U64;
            pborrow = false; pref = false; pmut = false; pstr = false } ],
        Prim Sa_types.Void, false, false )
    else
      match Hashtbl.find_opt ctx.fn_sigs name with
      | Some sig_ -> sig_
      | None ->
          err span
            (Printf.sprintf
               "go spawn target '%s' is not a declared \\
                function in the go/Chan subset" name)
  in
  if is_async then
    err span
      "go spawn of an async fn is rejected (original R1: \\
       drive it with sched_block_on_timeout inside a sync \\
       goroutine entry)";
  if is_extern then
    err span "go spawn of an extern fn is not in the go/Chan subset";
  if List.length params <> List.length args then
    err span
      (Printf.sprintf "go spawn of %s takes %d arguments" name
         (List.length params));
  List.iter
    (fun (prm : param) ->
       if prm.pborrow || prm.pref then
         err span
           "go spawn target takes a borrowed parameter \
            (GoNonWordParam)")
    params;
  List.iter
    (fun a ->
       match a.edesc with
       | Borrow _ | Ref _ | Ref_mut _ ->
           err span
             "go spawn argument is a borrow crossing the \\
              goroutine boundary (GoNonWordParam)"
       | _ -> ())
    args;
  let (pre, args') =
    List.fold_left
      (fun (pre, acc) a ->
         let (p, a', _) =
           rw_expr ctx mode env ~allow_await:true a
         in
         (pre @ p, acc @ [ a' ]))
      ([], []) args
  in
  let entry = fresh ctx "go_entry" in
  let arg_struct = fresh ctx "GoArg" in
  let arg_fields =
    List.mapi
      (fun i (prm : param) ->
         (Printf.sprintf "a%d" i, rewrite_ty prm.pty))
      params
    @ [ ("task", Prim Sa_types.U64) ]
  in
  ctx.bt_decls <-
    Struct
      { sname = arg_struct; stparams = []; sopaque = false; sunion = false;
        sfields = arg_fields;
        sspan = span }
    :: ctx.bt_decls;
  let entry_stmts =
    [ stmt ~span
        (Let
           ( "__go_packed",
             Some (Rc_ty (Rc, Struct_ty arg_struct)),
             expr ~span
               (Cast
                  ( ident ~span "__go_arg",
                    Rc_ty (Rc, Struct_ty arg_struct) )) )) ]
    @ List.mapi
        (fun i (prm : param) ->
           stmt ~span
             (Let
                ( prm.pname, Some (rewrite_ty prm.pty),
                  expr ~span
                    (Field
                       ( ident ~span "__go_packed",
                         Printf.sprintf "a%d" i )) )))
        params
    @ [ stmt ~span
          (Let
             ( "__go_prev_trap", Some (Prim Sa_types.U64),
               expr ~span
                 (Call
                    ( "__sla_go_trap_arm",
                      [ if supervised then
                          expr ~span
                            (Field
                               ( ident ~span "__go_packed", "task" ))
                        else int_lit ~span 0 ] )) ));
        stmt ~span
          (Expr_stmt
             (expr ~span
                (Call
                   ( name,
                     List.map
                       (fun (prm : param) -> ident ~span prm.pname)
                       params ))));
        stmt ~span
          (Expr_stmt
             (expr ~span
                (Call
                   ( "__sla_go_trap_disarm",
                     [ ident ~span "__go_prev_trap" ] ))));
        stmt ~span
          (Expr_stmt
             (expr ~span
                (Call
                   ( "__sla_go_done",
                     [ expr ~span
                         (Field (ident ~span "__go_packed", "task")) ]
                   )))) ]
  in
  ctx.bt_decls <-
    Func
      { fname = entry; ftparams = [];
        params =
          [ { pname = "__go_arg"; pty = i64_ty; pborrow = false;
              pref = false; pmut = false; pstr = false } ];
        ret_ty = i64_ty; ret_borrow_origin = None;
        body = { stmts = entry_stmts; tail = Some (int_lit ~span 0) };
        is_extern = false; is_proto = false; is_variadic = false;
        va_name = None; fcaps = None; ffails = None;
        is_async = false; fpub = false; fno_mangle = false;
        fspan = span }
    :: ctx.bt_decls;
  let task = fresh ctx "gotask" in
  let packed = fresh ctx "gopacked" in
  let thr = fresh ctx "gothr" in
  let pre =
    pre
    @ [ stmt ~span
          (Let
             ( task, Some (Prim Sa_types.U64),
               expr ~span
                 (Call
                    ( "__sla_go_task_new",
                      [ int_lit ~span (if supervised then 1 else 0) ]
                    )) ));
        stmt ~span
          (Let
             ( packed, Some (Rc_ty (Rc, Struct_ty arg_struct)),
               expr ~span
                 (Assoc_call
                    ( "Rc", "new",
                      [ expr ~span
                          (Struct_lit
                             ( arg_struct,
                               List.mapi
                                 (fun i a' ->
                                    (Printf.sprintf "a%d" i, a'))
                                 args'
                               @ [ ("task", ident ~span task) ],
                               None )) ] )) ));
        stmt ~span
          (Let
             ( thr, Some i64_ty,
               expr ~span
                 (Call
                    ( "__bt_thr_spawn_" ^ entry,
                      [ expr ~span
                          (Cast
                             ( expr ~span
                                 (Assoc_call
                                    ( "Rc", "into_raw",
                                      [ ident ~span packed ] )),
                               i64_ty )) ] )) ));
        stmt ~span
          (Expr_stmt
             (expr ~span
                (Call
                   ( "__sla_go_task_set_thr",
                     [ ident ~span task; ident ~span thr ] )))) ]
  in
  (pre, ident ~span task, VGoHandle)

and rw_select ctx mode env span arms : stmt list =
  ctx.go_chan_used <- true;
  let defaults =
    List.filter (fun a -> a.skind = Sel_default) arms
  in
  let timeouts =
    List.filter_map
      (fun a ->
         match a.skind with Sel_timeout e -> Some e | _ -> None)
      arms
  in
  if List.length defaults > 1 then
    err span "select with more than one default arm";
  if List.length timeouts > 1 then
    err span "select with more than one timeout arm";
  (match mode with
   | Async _ ->
       if defaults = [] then
         err span
           "blocking select inside an async fn is not in \\
            the go/Chan subset (original R2: only select \\
            with default is non-blocking)";
       if timeouts <> [] then
         err span
           "select timeout inside an async fn is not in \\
            the go/Chan subset"
   | Sync -> ());
  let chosen = fresh ctx "selchosen" in
  let if_stmt cond stmts =
    stmt ~span
      (Expr_stmt
         (expr ~span
            (If_expr (cond, { stmts; tail = None }, None))))
  in
  let chosen_is n =
    expr ~span (Binary (Eq, ident ~span chosen, int_lit ~span n))
  in
  (* Per-arm prepared state. *)
  let arm_infos =
    List.mapi
      (fun i (arm : select_arm) ->
         match arm.skind with
         | Sel_recv (ch, names) ->
             let (pre, ch', cv) =
               rw_expr ctx mode env ~allow_await:false ch
             in
             let elem =
               match cv with
               | VChan elem -> elem
               | _ ->
                   err span
                     "select recv case channel is not a \\
                      Chan<T> in the go/Chan subset"
             in
             ignore (register_chan_payload ctx span elem);
             let chname = fresh ctx "selchan" in
             let valname = fresh ctx "selval" in
             let closedname = fresh ctx "selclosed" in
             let pre =
               pre
               @ [ stmt ~span
                     (Let (chname, Some (Prim Sa_types.U64), ch'));
                   stmt ~span
                     (Let
                        ( valname, Some (rewrite_ty elem),
                          chan_zero_expr ctx span elem ));
                   stmt ~span
                     (Let
                        ( closedname, Some bool_ty,
                          bool_lit ~span false )) ]
             in
             (i, arm, Some elem, names, pre, chname, valname,
              closedname, None)
         | Sel_send (ch, value) ->
             let (pre, ch', cv) =
               rw_expr ctx mode env ~allow_await:false ch
             in
             let elem =
               match cv with
               | VChan elem -> elem
               | _ ->
                   err span
                     "select send case channel is not a \\
                      Chan<T> in the go/Chan subset"
             in
             let (pre2, value', _) =
               rw_expr ctx mode env ~allow_await:false value
             in
             let (pack_pre, w0, w1) =
               chan_pack ctx span elem value'
             in
             let chname = fresh ctx "selchan" in
             let pre =
               pre @ pre2
               @ [ stmt ~span
                     (Let (chname, Some (Prim Sa_types.U64), ch')) ]
               @ pack_pre
             in
             (i, arm, Some elem, [], pre, chname, "", "",
              Some (w0, w1))
         | Sel_default | Sel_timeout _ ->
             (i, arm, None, [], [], "", "", "", None))
      arms
  in
  let pre =
    List.concat_map (fun (_, _, _, _, pre, _, _, _, _) -> pre) arm_infos
  in
  let deadline_pre, deadline_name =
    match timeouts with
    | [ ns ] ->
        let (pre, ns', _) =
          rw_expr ctx mode env ~allow_await:false ns
        in
        let dname = fresh ctx "seldeadline" in
        ( pre
          @ [ stmt ~span
                (Let
                   ( dname, Some i64_ty,
                     expr ~span
                       (Binary
                          ( Add,
                            expr ~span
                              (Cast
                                 ( expr ~span
                                     (Call ("sa_time_instant_ns", [])),
                                   i64_ty )),
                            expr ~span (Cast (ns', i64_ty)) )) )) ],
          Some dname )
    | _ -> ([], None)
  in
  let try_stmts =
    List.concat_map
      (fun (i, arm, elem, _names, _pre, chname, valname, closedname,
            words) ->
         match (arm.skind, elem) with
         | Sel_recv _, Some elem ->
             let words_name = fresh ctx "selwords" in
             let (unpack_pre, value') =
               chan_unpack ctx span elem
                 (expr ~span (Field (ident ~span words_name, "w0")))
                 (expr ~span (Field (ident ~span words_name, "w1")))
             in
             [ if_stmt (chosen_is (-3))
                 [ stmt ~span
                     (Let
                        ( words_name,
                          Some (Struct_ty "__SlaChanWords"),
                          expr ~span
                            (Call
                               ( "__sla_chan_try_recv",
                                 [ ident ~span chname ] )) ));
                   if_stmt
                     (expr ~span
                        (Field (ident ~span words_name, "ready")))
                     (unpack_pre
                      @ [ stmt ~span
                            (Place_assign
                               (ident ~span valname, None, value'));
                          stmt ~span
                            (Place_assign
                               ( ident ~span closedname, None,
                                 expr ~span
                                   (Field
                                      ( ident ~span words_name,
                                        "closed" )) ));
                          stmt ~span
                            (Place_assign
                               ( ident ~span chosen, None,
                                 int_lit ~span i )) ]) ] ]
         | Sel_send _, Some _ -> (
             match words with
             | Some (w0, w1) ->
                 [ if_stmt (chosen_is (-3))
                     [ if_stmt
                         (expr ~span
                            (Binary
                               ( Eq,
                                 expr ~span
                                   (Call
                                      ( "__sla_chan_try_send",
                                        [ ident ~span chname; w0; w1 ]
                                      )),
                                 int_lit ~span 1 )))
                         [ stmt ~span
                             (Place_assign
                                ( ident ~span chosen, None,
                                  int_lit ~span i )) ] ] ]
             | None -> [])
         | _ -> [])
      arm_infos
  in
  let wait_stmts =
    [ if_stmt (chosen_is (-3))
        (match (defaults, deadline_name) with
         | _ :: _, _ ->
             [ stmt ~span
                 (Place_assign
                    (ident ~span chosen, None, int_lit ~span (-1))) ]
         | [], Some dname ->
             [ if_stmt
                 (expr ~span
                    (Binary
                       ( Ge,
                         expr ~span
                           (Cast
                              ( expr ~span
                                  (Call ("sa_time_instant_ns", [])),
                                i64_ty )),
                         ident ~span dname )))
                 [ stmt ~span
                     (Place_assign
                        ( ident ~span chosen, None,
                          int_lit ~span (-2) )) ];
               if_stmt (chosen_is (-3))
                 [ stmt ~span
                     (Expr_stmt
                        (expr ~span
                           (Call
                              ( "sa_task_sleep_ns",
                                [ int_lit ~span 100000 ] )))) ] ]
         | [], None ->
             [ stmt ~span
                 (Expr_stmt
                    (expr ~span
                       (Call
                          ( "sa_task_sleep_ns",
                            [ int_lit ~span 100000 ] )))) ]) ]
  in
  let dispatch =
    List.concat_map
      (fun (i, arm, elem, names, _pre, chname, valname, closedname,
            _words) ->
         let (code, binder_stmts, binder_env) =
           match (arm.skind, elem) with
           | Sel_recv _, Some elem ->
               let stmts =
                 match names with
                 | [ v ] when v <> "_" ->
                     [ stmt ~span
                         (Let (v, Some (rewrite_ty elem),
                               ident ~span valname)) ]
                 | [ v; c ] ->
                     (if v = "_" then []
                      else
                        [ stmt ~span
                            (Let (v, Some (rewrite_ty elem),
                                  ident ~span valname)) ])
                     @ (if c = "_" then []
                        else
                          [ stmt ~span
                              (Let (c, Some bool_ty,
                                    ident ~span closedname)) ])
                 | _ -> []
               in
               let env' =
                 (match names with
                  | [ v ] when v <> "_" ->
                      [ { bname = v; bvty = vty_of_ty elem;
                          bloc = LPlain } ]
                  | [ v; c ] ->
                      (if v = "_" then []
                       else
                         [ { bname = v; bvty = vty_of_ty elem;
                             bloc = LPlain } ])
                      @ (if c = "_" then []
                         else
                           [ { bname = c;
                               bvty = VScalar bool_ty;
                               bloc = LPlain } ])
                  | _ -> [])
                 @ env
               in
               (i, stmts, env')
           | Sel_default, _ -> (-1, [], env)
           | Sel_timeout _, _ -> (-2, [], env)
           | Sel_send _, _ ->
               ( i,
                 [ stmt ~span
                     (Expr_stmt
                        (expr ~span
                           (Call
                              ( "__sla_chan_rendezvous_ack",
                                [ ident ~span chname ] )))) ],
                 env )
           | _ -> (i, [], env)
         in
         let body' = rw_block ctx mode binder_env arm.selbody in
         [ if_stmt (chosen_is code)
             (binder_stmts
              @ [ stmt ~span (Block_stmt body') ]) ])
      arm_infos
  in
  let arm_exits (a : select_arm) =
    match List.rev a.selbody.stmts with
    | { sdesc = Return _ | Break | Continue; _ } :: _ -> true
    | _ -> false
  in
  let tail_guard =
    if arms <> [] && List.for_all arm_exits arms then
      [ stmt ~span
          (Expr_stmt
             (expr ~span (Call ("panic", [ int_lit ~span 9406 ])))) ]
    else []
  in
  pre @ deadline_pre
  @ [ stmt ~span (Let (chosen, Some i64_ty, int_lit ~span (-3)));
      stmt ~span
        (While
           ( chosen_is (-3),
             { stmts = try_stmts @ wait_stmts; tail = None } )) ]
  @ dispatch @ tail_guard

and rw_loop_block ctx mode outer_env body_env body =
  let saved = ctx.loop_guard_envs in
  ctx.loop_guard_envs <- outer_env :: saved;
  Fun.protect
    ~finally:(fun () -> ctx.loop_guard_envs <- saved)
    (fun () -> rw_block ctx mode body_env body)

and rw_block ctx mode env (b : block) : block =
  match mode with
  | Async _ ->
      (* Plain (await-free) block inside a segment: rewrite
         statements with slot locations. *)
      let (stmts, env') = rw_stmts_plain ctx mode env b.stmts in
      let tail =
        match b.tail with
        | Some t ->
            let (pre, t', _) =
              rw_expr ctx mode env' ~allow_await:false t
            in
            Some (pre, t')
        | None -> None
      in
      (match tail with
       | Some (pre, t') -> { stmts = stmts @ pre; tail = Some t' }
       | None -> { stmts; tail = None })
  | Sync ->
      (* RattleDemos 101: only the function body's own block
         tail is a return position; consume the arming
         before rewriting statements so a nested block
         tail never coerces. *)
      let ret_armed = ctx.ret_tail_armed in
      ctx.ret_tail_armed <- false;
      let (stmts, env') = rw_stmts_plain ctx mode env b.stmts in
      (* BT: guards declared in this block unlock at block
         exit (after the tail value is materialised). *)
      let guards =
        List.filter
          (fun b ->
             (match b.bvty with VGuard _ -> true | _ -> false)
             && b.bloc = LPlain
             && not
                  (List.exists
                     (fun o -> o.bname = b.bname && o.bvty = b.bvty)
                     env))
          env'
      in
      let unlocks =
        List.map
          (fun b ->
             stmt
               (Expr_stmt
                  (expr
                     (Call
                        ( "sa_sync_mutex_unlock",
                          [ expr (Field (ident b.bname, "handle")) ] )))))
          guards
      in
      (match b.tail with
       | Some t ->
           let (pre, t', tv) =
             rw_expr ctx mode env' ~allow_await:true t
           in
           let t' =
             match (ret_armed, ctx.cur_ret_dyn) with
             | true, Some (trait, borrowed) ->
                 coerce_dyn_ret ctx t.espan env' trait ~borrowed
                   t' tv
             | _ -> t'
           in
           if unlocks = [] then { stmts = stmts @ pre; tail = Some t' }
           else if
             (* A void tail (an [if] without [else] as the
                block tail, a void call) cannot be materialised
                into a binding; run it as a statement, then
                unlock.  This is the guard-block shape
                [{ let g = m.lock(); if c { return; } }]. *)
             (let rec void_block (b : block) =
                match b.tail with
                | None -> true
                | Some x -> void_expr x
              and void_expr (x : expr) =
                match x.edesc with
                | If_expr (_, then_b, None) -> void_block then_b
                | If_expr (_, then_b, Some else_b) ->
                    void_block then_b && void_block else_b
                | Match_expr (_, arms) ->
                    List.for_all
                      (fun (a : match_arm) -> void_block a.body)
                      arms
                | Switch_expr (_, cases) ->
                    List.for_all
                      (fun c -> void_block c.sbody)
                      cases
                | Unsafe_expr b -> void_block b
                | Call (("panic" | "abort"), _) -> true
                | Call (name, _) -> (
                    match Hashtbl.find_opt ctx.fns name with
                    | Some { sync_ret = VScalar (Prim Sa_types.Void); _ } ->
                        true
                    | _ -> false)
                | Method_call (recv, mname, _) ->
                    List.mem mname
                      [ "push"; "insert"; "extend"; "clear";
                        "truncate"; "sort"; "sort_by";
                        "sort_unstable"; "sort_unstable_by";
                        "retain"; "fill"; "swap"; "reverse";
                        "dedup"; "send"; "close"; "destroy" ]
                    || (let infos =
                          Hashtbl.fold
                            (fun (_, m) info acc ->
                               if m = mname then info :: acc
                               else acc)
                            ctx.methods []
                        in
                        infos <> []
                        && List.for_all
                             (fun info ->
                                info.sync_ret
                                = VScalar (Prim Sa_types.Void))
                             infos)
                    || (match infer_ty ctx env' recv with
                        | Some ty ->
                            let rec tname_of = function
                              | Struct_ty n | Enum_ty n -> Some n
                              | Ref_ty t | Mut_ref_ty t
                              | Box_ty t | Rc_ty (_, t)
                              | Refcell_ty t -> tname_of t
                              | Generic_ty (n, _) -> Some n
                              | _ -> None
                            in
                            (match tname_of ty with
                             | Some tname ->
                                 let void_info info =
                                   info.sync_ret
                                   = VScalar (Prim Sa_types.Void)
                                 in
                                 (match
                                    Hashtbl.find_opt ctx.methods
                                      (tname, mname)
                                  with
                                  | Some info -> void_info info
                                  | None ->
                                      Hashtbl.fold
                                        (fun (tt, m) info acc ->
                                           acc
                                           || (tt = tname
                                               && String.length m
                                                  > String.length
                                                      mname
                                                    + 1
                                               && String.sub m
                                                    (String.length m
                                                     - String.length
                                                         mname
                                                     - 1)
                                                    (String.length
                                                       mname
                                                     + 1)
                                                  = "_" ^ mname
                                               && void_info info))
                                        ctx.methods false)
                             | None -> false)
                        | None -> false)
                | _ -> false
              in
              (* rt2sa bob-next: an if/match whose branches
                 are all void is void too, even when the
                 light typing classified it i64 (bob render
                 guard blocks ending in a void if/match). *)
              tv = VScalar (Prim Sa_types.Void)
              || void_expr t'
              || infer_ty ctx env' t = Some (Prim Sa_types.Void))
           then
             { stmts =
                 stmts @ pre @ [ stmt (Expr_stmt t') ] @ unlocks;
               tail = None }
           else
             let tname = fresh ctx "tail" in
             { stmts =
                 stmts @ pre
                 @ [ stmt (Let (tname, None, t')) ] @ unlocks;
               tail = Some (ident tname) }
       | None -> { stmts = stmts @ unlocks; tail = None })

(* Rewrite a statement list in a plain context: sync code, or
   an await-free region of an async segment.  Returns the
   rewritten statements and the extended environment. *)
and rw_stmts_plain ctx mode env stmts : stmt list * binding list =
  let allow_await = match mode with Sync -> true | Async _ -> false in
  let rec go env acc = function
    | [] -> (List.rev acc, env)
    | (s : stmt) :: rest ->
        let span = s.sspan in
        (match s.sdesc with
         | Let (name, ann, init) | Let_const (name, ann, init) ->
             (* BT dyn construction: [let o: Rc<dyn T> =
                Rc::new(Concrete { ... })] (Box<dyn T> same,
                Arc<dyn T> with an Arc outer handle since the
                face3 ownership audit) builds the fat pointer;
                the concrete payload is heap-copied behind an
                Rc whose base rides in [data] and is released
                by the generated per-trait drop fn when the
                outer handle's count reaches zero.  A Weak<dyn
                T> annotation is not a construction site: it
                falls through to the ordinary lowering, which
                rejects it loudly. *)
             let dyn_ctor =
               match (ann, init.edesc) with
               | ( Some (Rc_ty (kind, elem)),
                   Assoc_call (("Rc" | "Box" | "Arc"), "new", [ payload ]) )
                 when is_dyn_struct elem && kind <> Weak ->
                   Some (kind, dyn_trait_of elem, payload)
               | ( Some (Box_ty elem),
                   Assoc_call (("Rc" | "Box" | "Arc"), "new", [ payload ]) )
                 when is_dyn_struct elem ->
                   Some (Rc, dyn_trait_of elem, payload)
               | _ -> None
             in
             let (pre, init', iv) =
               match dyn_ctor with
               | Some (outer_kind, trait, payload) ->
                   let concrete =
                     match payload.edesc with
                     | Struct_lit (n, _, _) -> n
                     | Generic_struct_lit (n, _, _, _) -> n
                     | Ident n -> (
                         match lookup env n with
                         | Some { bvty = VOther (Struct_ty sn); _ } -> sn
                         | _ ->
                             err span
                               "dyn construction payload type is \
                                not a known struct in the async \
                                subset")
                     | _ ->
                         err span
                           "dyn construction payload is not a \
                            struct value in the async subset"
                   in
                   let tag =
                     match Hashtbl.find_opt ctx.dyn_tags (trait, concrete) with
                     | Some tag -> tag
                     | None ->
                         err span
                           (Printf.sprintf
                              "no impl %s for %s (trait impls need \
                               a declared trait and impl)"
                              trait concrete)
                   in
                   if not (List.mem trait ctx.bt_dyn_used) then
                     ctx.bt_dyn_used <- trait :: ctx.bt_dyn_used;
                   let (pre, payload', _) =
                     rw_expr ctx mode env ~allow_await:false payload
                   in
                   ( pre,
                     expr ~span
                       (Assoc_call
                          ( (match outer_kind with
                             | Arc -> "Arc"
                             | Rc | Weak -> "Rc"),
                            "new",
                            [ expr ~span
                                (Struct_lit
                                   ( "__BtDyn_" ^ trait,
                                     [ ("tag", int_lit ~span tag);
                                       ( "data",
                                         expr ~span
                                             (Cast
                                                ( expr ~span
                                                    (Assoc_call
                                                       ( "Rc",
                                                         "into_raw",
                                                         [ expr ~span
                                                             (Assoc_call
                                                                ( "Rc",
                                                                  "new",
                                                                  [ payload' ] )) ] )),
                                                  i64_ty )) ) ],
                                     None )) ] )),
                     VOther
                       (Rc_ty (outer_kind, Struct_ty ("__BtDyn_" ^ trait))) )
               | None ->
                   let rec find_mutex = function
                     | Generic_ty ("Mutex", [ elem ]) -> Some elem
                     | Rc_ty (_, t) | Box_ty t | Vec_ty t | Ref_ty t
                     | Mut_ref_ty t | Slice_ty t | Array_ty (t, _) ->
                         find_mutex t
                     | Struct_ty n | Enum_ty n -> (
                         (* rt2sa cluster8: an alias annotation
                            ([let all: Files = Mutex::new(..)])
                            carries the element through the
                            alias expansion, like the explicit
                            [Mutex<(..)>] spelling. *)
                         match expand_alias_ty n [] with
                         | Some rhs -> find_mutex rhs
                         | None -> None)
                     | Generic_ty (n, args) -> (
                         match expand_alias_ty n args with
                         | Some rhs -> find_mutex rhs
                         | None ->
                             List.find_map find_mutex args)
                     | _ -> None
                   in
                   let saved_hint = ctx.bt_mutex_hint in
                   let saved_chan_hint = ctx.chan_hint in
                   let saved_field_hints =
                     ctx.bt_mutex_field_hints
                   in
                   (match ann with
                    | Some ty ->
                        ctx.bt_mutex_hint <- find_mutex ty;
                        (match ty with
                         | Generic_ty ("Chan", [ elem ]) ->
                             ctx.chan_hint <- Some elem
                         | _ -> ())
                    | None -> ());
                   (* slabob r7f: cross-use-site field hints
                      from the rest of this block for a
                      let-bound Mutex tuple construction
                      ([let jobs = [(..), (..)].map(Mutex::new)]
                      with [job.3 = split(..)] later). *)
                   if mutex_hint_shape init then begin
                     ctx.bt_mutex_field_hints <-
                       mutex_field_hints ctx env name rest;
                     (* slabob r8c GHA fix round 3: a later
                        call passing this binding to a
                        [&Mutex<T>] parameter fixes the
                        element type when the binding itself
                        is unannotated. *)
                     if ann = None then
                       match mutex_elem_hint ctx name rest with
                       | Some elem ->
                           Sla_error.warn span
                             "Mutex element type inferred                              from a later call argument                              (cross-use inference)";
                           ctx.bt_mutex_hint <- Some elem
                       | None -> ()
                   end;
                   let r = rw_expr ctx mode env ~allow_await init in
                   ctx.bt_mutex_hint <- saved_hint;
                   ctx.chan_hint <- saved_chan_hint;
                   ctx.bt_mutex_field_hints <- saved_field_hints;
                   r
             in
             (* Z1 dyn upcast: [let up: &dyn A = borrowed]
                where [borrowed: &dyn B] and [trait B: A]
                rewrites through a generated tag-translation
                function (dispatch tags are per-trait).  The
                fat pointer is non-owning, so copying it is
                sound; [Rc<dyn B>] -> [Rc<dyn A>] ownership
                transfer is not modelled and stays a loud
                type mismatch in the lowering. *)
             let (init', iv) =
               match (ann, iv) with
               | Some ty, VDyn sub when vty_of_ty ty <> iv -> (
                   match vty_of_ty ty with
                   | VDyn super_name ->
                       let rec is_super seen t =
                         t = super_name
                         || (not (List.mem t seen))
                            && List.exists
                                 (is_super (t :: seen))
                                 (match
                                    Hashtbl.find_opt
                                      ctx.trait_supers t
                                  with
                                  | Some ss -> ss
                                  | None -> [])
                       in
                       if not (is_super [] sub) then
                         err span
                           (Printf.sprintf
                              "cannot upcast dyn %s to dyn %s:                                '%s' is not a supertrait of '%s'"
                              sub super_name super_name sub);
                       List.iter
                         (fun t ->
                            if not (List.mem t ctx.bt_dyn_used)
                            then
                              ctx.bt_dyn_used <-
                                t :: ctx.bt_dyn_used)
                         [ sub; super_name ];
                       if
                         not
                           (List.mem (sub, super_name)
                              ctx.bt_dyn_upcasts)
                       then
                         ctx.bt_dyn_upcasts <-
                           (sub, super_name)
                           :: ctx.bt_dyn_upcasts;
                       ( expr ~span
                           (Call
                              ( "__bt_dyn_upcast_" ^ sub ^ "_"
                                ^ super_name,
                                [ init' ] )),
                         VDyn super_name )
                   | _ -> (init', iv))
               | _ -> (init', iv)
             in
             (* fix7-c (RattleDemos 90/91): let-site unsizing
                coercion, the [let] twin of the call-site one
                ([let d: &dyn Shape = &sq], [let v: impl Val
                = W { .. }], [let o: Rc<dyn T> = Concrete]).
                Already-fat initializers ([&*obj], an
                [Rc<dyn T>] construction above) return [None]
                from [dyn_coerce_payload] and keep their
                existing path. *)
             let (init', iv) =
               match ann with
               | Some (Ref_ty elem) when is_dyn_struct elem ->
                   let payload =
                     match init'.edesc with
                     | Ref a | Ref_mut a | Borrow a -> a
                     | _ -> init'
                   in
                   (match
                      dyn_coerce_payload ctx span
                        (dyn_trait_of elem) payload iv
                        ~borrowed:true
                    with
                    | Some fat -> (fat, VDyn (dyn_trait_of elem))
                    | None -> (init', iv))
               | Some elem when is_dyn_struct elem -> (
                   match
                     dyn_coerce_payload ctx span
                       (dyn_trait_of elem) init' iv
                       ~borrowed:false
                   with
                   | Some fat -> (fat, VDyn (dyn_trait_of elem))
                   | None -> (init', iv))
               | Some (Rc_ty (kind, elem)) when is_dyn_struct elem -> (
                   match
                     dyn_coerce_payload ctx span
                       (dyn_trait_of elem) init' iv
                       ~borrowed:false
                   with
                   | Some fat ->
                       ( expr ~span
                           (Assoc_call
                              ( (match kind with
                                 | Arc -> "Arc"
                                 | Rc | Weak -> "Rc"),
                                "new", [ fat ] )),
                         VOther (Rc_ty (kind, elem)) )
                   | None -> (init', iv))
               | Some (Box_ty elem) when is_dyn_struct elem -> (
                   match
                     dyn_coerce_payload ctx span
                       (dyn_trait_of elem) init' iv
                       ~borrowed:false
                   with
                   | Some fat ->
                       ( expr ~span
                           (Assoc_call ("Rc", "new", [ fat ])),
                         VOther (Rc_ty (Rc, elem)) )
                   | None -> (init', iv))
               | _ -> (init', iv)
             in
             let bvty =
               match ann with
               | Some (Future_ty elem) -> VFut elem
               | Some (Task_ty elem) -> VTask elem
               | Some (Box_ty (Future_ty elem)) -> VBoxFut elem
               | Some (Box_ty elem) when is_dyn_struct elem ->
                   VOther (Rc_ty (Rc, elem))
               | Some ty -> vty_of_ty ty
               | None -> iv
             in
             (* [let g2 = g] aliases a guard: [g] keeps the
                unlock duty (see [LGuardAlias]). *)
             let guard_alias =
               match (bvty, init.edesc) with
               | VGuard _, Ident src -> (
                   match lookup env src with
                   | Some { bvty = VGuard _; _ } -> true
                   | _ -> false)
               | _ -> false
             in
             (match mode with
              | Async ast -> (
                  match bvty with
                  | VScalar ty ->
                      let i = alloc_slot ast span in
                      let assign =
                        stmt ~span
                          (Place_assign
                             ( expr ~span
                                 (Field (ident ~span "st", slot_name i)),
                               None, to_i64 span ty init' ))
                      in
                      let b = { bname = name; bvty; bloc = LSlot i } in
                      go (b :: env) (assign :: List.rev_append pre acc) rest
                  | VOther (Rc_ty _ | Box_ty _ as ty) ->
                      (* BT: handle local in a scalar slot,
                         dropped on async completion. *)
                      let i = alloc_slot ast span in
                      ast.owned <- (i, rewrite_ty ty) :: ast.owned;
                      let assign =
                        stmt ~span
                          (Place_assign
                             ( expr ~span
                                   (Field
                                      (ident ~span "st", slot_name i)),
                               None, to_i64 span ty init' ))
                      in
                      (* Move from another handle slot: zero the
                         source so its completion drop is a
                         no-op (ownership transferred). *)
                      let zero_src =
                        match init.edesc with
                        | Ident src -> (
                            match lookup env src with
                            | Some
                                { bloc = LSlot si;
                                  bvty = VOther (Rc_ty _ | Box_ty _); _ }
                              when si <> i ->
                                [ stmt ~span
                                    (Place_assign
                                       ( expr ~span
                                           (Field
                                              ( ident ~span "st",
                                                slot_name si )),
                                         None, int_lit ~span 0 )) ]
                            | _ -> [])
                        | _ -> []
                      in
                      let b = { bname = name; bvty; bloc = LSlot i } in
                      go (b :: env)
                        (List.rev_append (assign :: zero_src)
                           (List.rev_append pre acc))
                        rest
                  | VPair | VEither | VDyn _ ->
                      let i = alloc_slot ast span in
                      let j = alloc_slot ast span in
                      let tname = fresh ctx "p" in
                      let (f1, f2) =
                        match bvty with
                        | VEither -> ("side", "value")
                        | VDyn _ -> ("tag", "data")
                        | _ -> ("left", "right")
                      in
                      let stmts =
                        [ stmt ~span
                            (Let (tname, Some (ty_of_vty bvty), init'));
                          stmt ~span
                            (Place_assign
                               ( expr ~span
                                   (Field (ident ~span "st", slot_name i)),
                                 None,
                                 expr ~span
                                   (Field (ident ~span tname, f1)) ));
                          stmt ~span
                            (Place_assign
                               ( expr ~span
                                   (Field (ident ~span "st", slot_name j)),
                                 None,
                                 expr ~span
                                   (Field (ident ~span tname, f2)) )) ]
                      in
                      let b =
                        { bname = name; bvty; bloc = LPair (i, j) }
                      in
                      go (b :: env)
                        (List.rev_append stmts (List.rev_append pre acc))
                        rest
                  | VOther (Struct_ty sname) -> (
                      match init'.edesc with
                      | Struct_lit (_, fields, None)
                        when List.for_all
                               (fun (_, fe) ->
                                  match fe.edesc with
                                  | Int_lit _ | Bool_lit _ | Ident _
                                  | Field _ | Binary _ | Unary _
                                  | Cast _ -> true
                                  | _ -> false)
                               fields -> (
                          match Hashtbl.find_opt ctx.structs sname with
                          | Some decl_fields
                            when List.for_all
                                   (fun (_, fty) ->
                                      match fty with
                                      | Prim prim ->
                                          is_int_prim prim
                                          || prim = Sa_types.I1
                                      | _ -> false)
                                   decl_fields ->
                              let field_slots =
                                List.map
                                  (fun (fname, fty) ->
                                     (fname, alloc_slot ast span, fty))
                                  decl_fields
                              in
                              let assigns =
                                List.map
                                  (fun (fname, i, fty) ->
                                     let fe =
                                       List.assoc fname fields
                                     in
                                     stmt ~span
                                       (Place_assign
                                          ( expr ~span
                                              (Field
                                                 (ident ~span "st",
                                                  slot_name i)),
                                            None,
                                            to_i64 span fty fe )))
                                  field_slots
                              in
                              let b =
                                { bname = name; bvty;
                                  bloc = LStruct field_slots }
                              in
                              let field_bindings =
                                List.map
                                  (fun (fname, i, fty) ->
                                     { bname = name ^ "." ^ fname;
                                       bvty = VScalar fty;
                                       bloc = LSlot i })
                                  field_slots
                              in
                              go (field_bindings @ (b :: env))
                                (List.rev_append assigns
                                   (List.rev_append pre acc))
                                rest
                          | _ ->
                              let ann' = Option.map rewrite_ty ann in
                              let b =
                                { bname = name; bvty; bloc = LPlain }
                              in
                              go (b :: env)
                                (stmt ~span (Let (name, ann', init'))
                                 :: List.rev_append pre acc)
                                rest)
                      | _ ->
                          let ann' = Option.map rewrite_ty ann in
                          let b =
                            { bname = name; bvty; bloc = LPlain }
                          in
                          go (b :: env)
                            (stmt ~span (Let (name, ann', init'))
                             :: List.rev_append pre acc)
                            rest)
                  | VFut _ ->
                      let c = alloc_child ast span in
                      let set =
                        stmt ~span
                          (Expr_stmt
                             (expr ~span
                                (Call
                                   ( "__sla_fut_set_child",
                                     [ ident ~span "st";
                                       int_lit ~span c; init' ] ))))
                      in
                      let b = { bname = name; bvty; bloc = LChild c } in
                      go (b :: env) (set :: List.rev_append pre acc) rest
                  | _ ->
                      (* Other locals (task/executor/struct) stay
                         plain segment locals; they may not live
                         across an await (checked by the segment
                         compiler, which only reaches here for
                         await-free regions). *)
                      let ann' = Option.map rewrite_ty ann in
                      let b =
                        { bname = name; bvty;
                          bloc =
                            (if guard_alias then LGuardAlias
                             else LPlain) }
                      in
                      go (b :: env)
                        (stmt ~span (Let (name, ann', init'))
                         :: List.rev_append pre acc)
                        rest)
              | Sync ->
                  let ann' = Option.map rewrite_ty ann in
                  let b =
                    { bname = name; bvty;
                      bloc =
                        (if guard_alias then LGuardAlias else LPlain) }
                  in
                  go (b :: env)
                    (stmt ~span (Let (name, ann', init'))
                     :: List.rev_append pre acc)
                    rest)
         | Nullish_assign (place, value) ->
             let (pre, value', _) =
               rw_expr ctx mode env ~allow_await:false value
             in
             go env
               (stmt ~span (Nullish_assign (place, value'))
                :: List.rev_append pre acc)
               rest
         | Place_assign (place, op, value) ->
             let (pre, value', vv) =
               rw_expr ctx mode env ~allow_await value
             in
             let guard_place =
               match place.edesc with
               | Deref { edesc = Ident gname; _ } -> (
                   match lookup env gname with
                   | Some { bvty = VGuard elem; _ } -> Some (gname, elem)
                   | _ -> None)
               | _ -> None
             in
             (match guard_place with
              | Some (gname, elem) ->
                  let place' =
                    mutex_payload_place span elem (ident ~span gname)
                  in
                  go env
                    (stmt ~span (Place_assign (place', op, value'))
                     :: List.rev_append pre acc)
                    rest
              | None ->
             (match (mode, place.edesc) with
              | (Async _, Ident name)
                when (match lookup env name with
                      | Some
                          { bloc = LSlot _;
                            bvty = VOther (Rc_ty _ | Box_ty _); _ } ->
                          true
                      | _ -> false) -> (
                  match lookup env name with
                  | Some ({ bloc = LSlot i; bvty = VOther ty; _ }) ->
                      if op <> None then
                        err span "compound assignment to a handle";
                      let stmts =
                        drop_slot_stmts span (i, rewrite_ty ty)
                        @ [ stmt ~span
                              (Place_assign
                                 ( expr ~span
                                     (Field
                                        (ident ~span "st", slot_name i)),
                                   None, to_i64 span ty value' )) ]
                      in
                      go env
                        (List.rev_append stmts (List.rev_append pre acc))
                        rest
                  | _ -> assert false)
              | (Async _, Ident name) -> (
                  match lookup env name with
                  | Some ({ bloc = LSlot i; bvty = VScalar ty; _ } ) ->
                      let value'' =
                        match op with
                        | None -> to_i64 span ty value'
                        | Some binop ->
                            to_i64 span ty
                              (expr ~span
                                 (Binary
                                    ( binop,
                                      of_i64 span ty
                                        (expr ~span
                                           (Field
                                              (ident ~span "st",
                                               slot_name i))),
                                      value' )))
                      in
                      let assign =
                        stmt ~span
                          (Place_assign
                             ( expr ~span
                                 (Field (ident ~span "st", slot_name i)),
                               None, value'' ))
                      in
                      go env (assign :: List.rev_append pre acc) rest
                  | Some ({ bloc = LChild c; bvty = VFut _; _ }) ->
                      if op <> None then
                        err span "compound assignment to a future";
                      let set =
                        stmt ~span
                          (Expr_stmt
                             (expr ~span
                                (Call
                                   ( "__sla_fut_set_child",
                                     [ ident ~span "st";
                                       int_lit ~span c; value' ] ))))
                      in
                      go env (set :: List.rev_append pre acc) rest
                  | _ ->
                      let (pre2, place', _) =
                        rw_expr ctx mode env ~allow_await:false place
                      in
                      go env
                        (stmt ~span (Place_assign (place', op, value'))
                         :: List.rev_append (pre2 @ pre) acc)
                        rest)
              | _ ->
                  let (pre2, place', _) =
                    rw_expr ctx mode env ~allow_await:false place
                  in
                  ignore vv;
                  go env
                    (stmt ~span (Place_assign (place', op, value'))
                     :: List.rev_append (pre2 @ pre) acc)
                    rest))
         | Return value ->
             let (pre, value') =
               match value with
               | Some v ->
                   let (p, v', vv) =
                     rw_expr ctx mode env ~allow_await v
                   in
                   (* RattleDemos 101: [return Concrete] in an
                      [impl Trait] / [dyn Trait] fn coerces
                      like the tail. *)
                   let v' =
                     match (mode, ctx.cur_ret_dyn) with
                     | Sync, Some (trait, borrowed) ->
                         coerce_dyn_ret ctx span env trait
                           ~borrowed v' vv
                     | _ -> v'
                   in
                   (p, Some v')
               | None -> ([], None)
             in
             (* BT: unlock live guards before returning
                (materialise the value first). *)
             let guards =
               match mode with
               | Sync ->
                   List.filter
                     (fun b ->
                        (match b.bvty with
                         | VGuard _ -> true
                         | _ -> false)
                        && b.bloc = LPlain)
                     env
               | Async _ -> []
             in
             let unlocks =
               List.map
                 (fun b ->
                    stmt ~span
                      (Expr_stmt
                         (expr ~span
                            (Call
                               ( "sa_sync_mutex_unlock",
                                 [ expr ~span
                                     (Field
                                        (ident ~span b.bname, "handle")) ] )))))
                 guards
             in
             let stmts =
               match (unlocks, value') with
               | ([], _) -> [ stmt ~span (Return value') ]
               | (_, Some v) ->
                   let tname = fresh ctx "ret" in
                   [ stmt ~span (Let (tname, None, v)) ]
                   @ unlocks
                   @ [ stmt ~span (Return (Some (ident ~span tname))) ]
               | (_, None) -> unlocks @ [ stmt ~span (Return None) ]
             in
             go env
               (List.rev_append stmts (List.rev_append pre acc))
               rest
         | Expr_stmt
             { edesc = Call ("PIN_MUT_NEW", [ { edesc = Ident pname; _ }; fr ]);
               _ } ->
             (* BT Pin: assign the future into the pinned slot
                and refine its element type. *)
             let (pre, fr', fv) = rw_expr ctx mode env ~allow_await:false fr in
             let elem = elem_of_vty span fv in
             let env' =
               List.map
                 (fun b ->
                    if b.bname = pname then
                      { b with bvty = VPinned elem }
                    else b)
                 env
             in
             if not (List.exists (fun b -> b.bname = pname) env) then
               err span "PIN_MUT_NEW target is not a local";
             go env'
               (stmt ~span
                  (Place_assign (ident ~span pname, None, fr'))
                :: List.rev_append pre acc)
               rest
         | Expr_stmt
             { edesc = Call ("drop", [ { edesc = Ident gname; _ } ]); _ }
           when (match lookup env gname with
                 | Some b ->
                     (match b.bvty with VGuard _ -> true | _ -> false)
                     && b.bloc = LPlain
                 | None -> false) ->
             (* shardL: explicit [drop(guard)] unlocks here and
                cancels the block-exit unlock duty. *)
             let env' =
               List.map
                 (fun b ->
                    if b.bname = gname then { b with bloc = LGuardAlias }
                    else b)
                 env
             in
             go env'
               (stmt ~span
                  (Expr_stmt
                     (expr ~span
                        (Call
                           ( "sa_sync_mutex_unlock",
                             [ expr ~span
                                 (Field (ident ~span gname, "handle")) ]
                           ))))
                :: acc)
               rest
         | Expr_stmt e ->
             let (pre, e', _) = rw_expr ctx mode env ~allow_await e in
             go env
               (stmt ~span (Expr_stmt e') :: List.rev_append pre acc)
               rest
         | Block_stmt b ->
             let b' = rw_block ctx mode env b in
             go env (stmt ~span (Block_stmt b') :: acc) rest
         | Arena_block b ->
             (* BT: an arena root may not live across a suspension
                point (its domain ends at block exit); await-free
                arena blocks rewrite like plain blocks. *)
             (* await inside errors via allow_await=false above *)
             let b' = rw_block ctx mode env b in
             go env (stmt ~span (Arena_block b') :: acc) rest
         | While (cond, body) ->
             let (_, cond', _) =
               rw_expr ctx mode env ~allow_await:false cond
             in
             let body' = rw_loop_block ctx mode env env body in
             go env (stmt ~span (While (cond', body')) :: acc) rest
         | For (name, lo, hi, body) ->
             let (_, lo', _) =
               rw_expr ctx mode env ~allow_await:false lo
             in
             let (_, hi', _) =
               rw_expr ctx mode env ~allow_await:false hi
             in
             let env' =
               { bname = name; bvty = VScalar i64_ty; bloc = LPlain }
               :: env
             in
             let body' = rw_loop_block ctx mode env env' body in
             go env (stmt ~span (For (name, lo', hi', body')) :: acc) rest
         | For_keys (name, recv, body) ->
             let (_, recv', _) =
               rw_expr ctx mode env ~allow_await:false recv
             in
             let env' =
               { bname = name; bvty = VOther i64_ty; bloc = LPlain }
               :: env
             in
             let body' = rw_loop_block ctx mode env env' body in
             go env (stmt ~span (For_keys (name, recv', body')) :: acc)
               rest
         | (Break | Continue) as edge ->
             let unlocks =
               match mode, ctx.loop_guard_envs with
               | Sync, outer :: _ ->
                   List.filter_map
                     (fun b ->
                        if b.bloc = LPlain
                           && (match b.bvty with VGuard _ -> true | _ -> false)
                           && not (List.exists (fun o -> o == b) outer)
                        then Some
                          (stmt ~span
                             (Expr_stmt
                                (expr ~span
                                   (Call
                                      ("sa_sync_mutex_unlock",
                                       [expr ~span
                                          (Field (ident ~span b.bname, "handle"))])))))
                        else None)
                     env
               | _ -> []
             in
             go env (List.rev_append (unlocks @ [stmt ~span edge]) acc) rest
         | Handle_fails kinds ->
             go env (stmt ~span (Handle_fails kinds) :: acc) rest
         | Using_stmt _ as sd -> go env (stmt ~span sd :: acc) rest
         | Select_stmt arms ->
             let stmts = rw_select ctx mode env span arms in
             go env (List.rev_append stmts acc) rest
         | Defer _ ->
             err span
               "internal: defer was not desugared before the \
                async transform")
  in
  go env [] stmts

and rw_field ctx mode env ~allow_await span a fname =
  let (pre, a', av) = rw_expr ctx mode env ~allow_await a in
  (* slabob r7e: [guard.0] / [guard.field] is the payload
     place: field of the dereferenced payload box. *)
  let (a', av) =
    match av with
    | VGuard elem ->
        ( mutex_payload_place span elem a',
          vty_of_ty elem )
    | _ -> (a', av)
  in
  let v =
    match (av, fname) with
    | (VOther (Generic_ty ("__SlaTuple", tys)), fname)
      when String.length fname > 0
           && String.for_all (fun c -> c >= '0' && c <= '9') fname -> (
        match List.nth_opt tys (int_of_string fname) with
        | Some ty -> vty_of_ty ty
        | None -> VOther i64_ty)
    | (VChanRecv elem, "0") -> vty_of_ty elem
    | (VChanRecv _, "1") -> VScalar bool_ty
    | (VOther (Struct_ty tname), fname)
      when String.length fname > 0
           && String.for_all (fun c -> c >= '0' && c <= '9') fname
           && List.mem_assoc tname !pair_structs -> (
        match List.assoc_opt fname (List.assoc tname !pair_structs) with
        | Some ty -> vty_of_ty ty
        | None -> VOther i64_ty)
    | (VOther (Array_ty (elem, _)), fname)
      when String.length fname > 0
           && String.for_all (fun c -> c >= '0' && c <= '9') fname ->
        vty_of_ty elem
    | (VPair, ("left" | "right")) -> VScalar i64_ty
    | (VEither, ("side" | "value")) -> VScalar i64_ty
    | (VOther (Struct_ty tname), _) -> (
        match Hashtbl.find_opt ctx.structs tname with
        | Some fields -> (
            match List.assoc_opt fname fields with
            | Some ty -> vty_of_ty ty
            | None -> VOther i64_ty)
        | None -> VOther i64_ty)
    (* shardL: field of an Arc/& struct or tuple
       ([queue.1] Condvar, [self.inner] Arc<Mutex<T>>,
       [entry.close_fn] Mutex) classifies by the declared
       field type, not the i64 placeholder. *)
    | ( VOther
          ( Rc_ty (_, Struct_ty tname)
          | Ref_ty (Struct_ty tname)
          | Mut_ref_ty (Struct_ty tname) ),
        _ ) -> (
        let fields =
          match Hashtbl.find_opt ctx.structs tname with
          | Some fields -> Some fields
          | None -> List.assoc_opt tname !pair_structs
        in
        match fields with
        | Some fields -> (
            match List.assoc_opt fname fields with
            | Some ty -> vty_of_ty ty
            | None -> VOther i64_ty)
        | None -> VOther i64_ty)
    | (VOther (Rc_ty (_, Generic_ty ("__SlaTuple", tys))), fname)
      when String.length fname > 0
           && String.for_all (fun c -> c >= '0' && c <= '9') fname -> (
        match List.nth_opt tys (int_of_string fname) with
        | Some ty -> vty_of_ty ty
        | None -> VOther i64_ty)
    | _ -> VOther i64_ty
  in
  (pre, expr ~span (Field (a', fname)), v)

(* ---- await hoisting (ANF) for async statement position ---- *)

let rec contains_await (e : expr) =
  match e.edesc with
  | Await _ -> true
  | Call (_, args) | Apply (_, args) -> List.exists contains_await args
  | Method_call (r, _, args) ->
      contains_await r || List.exists contains_await args
  | Assoc_call (_, _, args) -> List.exists contains_await args
  | Binary (_, a, b) -> contains_await a || contains_await b
  | Unary (_, a) | Cast (a, _) | Ref a | Ref_mut a | Borrow a | Deref a | Try a
  | Some_ctor a | Ok_ctor a | Err_ctor a -> contains_await a
  | If_expr (c, t, el) ->
      contains_await c || contains_await_block t
      || (match el with Some b -> contains_await_block b | None -> false)
  | Array_lit es -> List.exists contains_await es
  | Array_repeat (a, _) -> contains_await a
  | Index (a, i) -> contains_await a || contains_await i
  | Struct_lit (_, fields, update) ->
      List.exists (fun (_, fe) -> contains_await fe) fields
      || (match update with Some u -> contains_await u | None -> false)
  | Enum_lit (_, _, fields) ->
      List.exists (fun (_, fe) -> contains_await fe) fields
  | Field (a, _) -> contains_await a
  | Match_expr (s, arms) ->
      contains_await s
      || List.exists (fun (arm : match_arm) -> contains_await_block arm.body) arms
  | Switch_expr (s, cases) ->
      contains_await s
      || List.exists (fun c -> contains_await_block c.sbody) cases
  | Generic_call (_, _, args) -> List.exists contains_await args
  | Generic_struct_lit (_, _, fields, update) ->
      List.exists (fun (_, fe) -> contains_await fe) fields
      || (match update with Some u -> contains_await u | None -> false)
  | Generic_enum_lit (_, _, _, fields) ->
      List.exists (fun (_, fe) -> contains_await fe) fields
  | Opt_chain (recv, _, template) ->
      contains_await recv || contains_await template
  | Nullish (a, b) -> contains_await a || contains_await b
  | Unsafe_expr b -> contains_await_block b
  | Closure _ -> false
  | Go_spawn (_, call) -> contains_await call
  | Int_lit _ | Float_lit _ | String_lit _ | Bool_lit _ | Ident _
  | None_ctor -> false

and contains_await_block (b : block) =
  List.exists contains_await_stmt b.stmts
  || (match b.tail with Some t -> contains_await t | None -> false)

and contains_await_stmt (s : stmt) =
  match s.sdesc with
  | Let (_, _, e) | Let_const (_, _, e) | Expr_stmt e | Defer e -> contains_await e
  | Place_assign (p, _, v) -> contains_await p || contains_await v
  | Nullish_assign (p, v) -> contains_await p || contains_await v
  | Return (Some e) -> contains_await e
  | Return None | Break | Continue | Handle_fails _ | Using_stmt _ -> false
  | Block_stmt b | Arena_block b -> contains_await_block b
  | While (c, b) -> contains_await c || contains_await_block b
  | For (_, lo, hi, b) ->
      contains_await lo || contains_await hi || contains_await_block b
  | For_keys (_, recv, b) ->
      contains_await recv || contains_await_block b
  | Select_stmt arms ->
      List.exists
        (fun (a : select_arm) -> contains_await_block a.selbody)
        arms

let rec contains_control_stmt (s : stmt) =
  match s.sdesc with
  | Break | Continue | Return _ -> true
  | Block_stmt b | Arena_block b -> contains_control_block b
  | Expr_stmt { edesc = If_expr (_, then_b, else_b); _ } ->
      contains_control_block then_b
      || (match else_b with
          | Some b -> contains_control_block b
          | None -> false)
  | Expr_stmt { edesc = Unsafe_expr b; _ } -> contains_control_block b
  | Select_stmt arms ->
      List.exists
        (fun (a : select_arm) -> contains_control_block a.selbody)
        arms
  | _ -> false

and contains_control_block (b : block) =
  List.exists contains_control_stmt b.stmts

(* Extract awaits from a plain expression into preceding
   [let __ba_aN = e.await] statements. *)
let hoist_awaits ctx (e : expr) : stmt list * expr =
  let pre = ref [] in
  let rec go (e : expr) : expr =
    let span = e.espan in
    match e.edesc with
    | Await inner ->
        let inner' = go inner in
        let name = fresh ctx "a" in
        pre :=
          stmt ~span (Let (name, None, expr ~span (Await inner')))
          :: !pre;
        ident ~span name
    | If_expr _ | Match_expr _ | Switch_expr _ | Closure _
    | Unsafe_expr _ ->
        if contains_await e then
          err span
            "await inside an if/match/closure expression is not \
             in the async subset (bind it in a statement first)"
        else e
    | Binary ((And | Or) as op, a, b) ->
        if contains_await b then
          err span
            "await in a short-circuit operand is not in the \
             async subset";
        expr ~span (Binary (op, go a, b))
    | Call (name, args) -> expr ~span (Call (name, List.map go args))
    | Method_call (r, m, args) ->
        expr ~span (Method_call (go r, m, List.map go args))
    | Assoc_call (t, m, args) ->
        expr ~span (Assoc_call (t, m, List.map go args))
    | Binary (op, a, b) -> expr ~span (Binary (op, go a, go b))
    | Unary (op, a) -> expr ~span (Unary (op, go a))
    | Array_lit es -> expr ~span (Array_lit (List.map go es))
    | Array_repeat (a, n) -> expr ~span (Array_repeat (go a, n))
    | Index (a, i) -> expr ~span (Index (go a, go i))
    | Struct_lit (name, fields, update) ->
        expr ~span
          (Struct_lit
             ( name,
               List.map (fun (f, fe) -> (f, go fe)) fields,
               Option.map go update ))
    | Enum_lit (name, v, fields) ->
        expr ~span
          (Enum_lit (name, v, List.map (fun (f, fe) -> (f, go fe)) fields))
    | Field (a, f) -> expr ~span (Field (go a, f))
    | Cast (a, ty) -> expr ~span (Cast (go a, ty))
    | Ref a -> expr ~span (Ref (go a))
    | Ref_mut a -> expr ~span (Ref_mut (go a))
    | Borrow a -> expr ~span (Borrow (go a))
    | Deref a -> expr ~span (Deref (go a))
    | Try a -> expr ~span (Try (go a))
    | Some_ctor a -> expr ~span (Some_ctor (go a))
    | Ok_ctor a -> expr ~span (Ok_ctor (go a))
    | Err_ctor a -> expr ~span (Err_ctor (go a))
    | Apply (f, args) -> expr ~span (Apply (go f, List.map go args))
    | Generic_call (name, targs, args) ->
        expr ~span (Generic_call (name, targs, List.map go args))
    | Generic_struct_lit (name, targs, fields, update) ->
        expr ~span
          (Generic_struct_lit
             ( name, targs,
               List.map (fun (f, fe) -> (f, go fe)) fields,
               Option.map go update ))
    | Generic_enum_lit (name, targs, v, fields) ->
        expr ~span
          (Generic_enum_lit
             (name, targs, v, List.map (fun (f, fe) -> (f, go fe)) fields))
    | Opt_chain (recv, ph, template) ->
        if contains_await template then
          err span
            "await in an optional-chain step is not in the \
             async subset";
        expr ~span (Opt_chain (go recv, ph, template))
    | Nullish (a, b) ->
        if contains_await b then
          err span
            "await in a nullish-coalescing right operand is \
             not in the async subset";
        expr ~span (Nullish (go a, b))
    | Go_spawn (supervised, call) ->
        expr ~span (Go_spawn (supervised, go call))
    | Int_lit _ | Float_lit _ | String_lit _ | Bool_lit _ | Ident _
    | None_ctor -> e
  in
  let e' = go e in
  (List.rev !pre, e')

let rec hoist_block_awaits ctx (b : block) : block =
  { stmts = List.concat_map (hoist_stmt_awaits ctx) b.stmts;
    tail = b.tail }

and hoist_stmt_awaits ctx (s : stmt) : stmt list =
  match s.sdesc with
  | Let (name, ann, init) | Let_const (name, ann, init) ->
      let (pre, init') = hoist_awaits ctx init in
      pre @ [ { s with sdesc = Let (name, ann, init') } ]
  | Place_assign (place, op, value) ->
      let (pre, value') = hoist_awaits ctx value in
      pre @ [ { s with sdesc = Place_assign (place, op, value') } ]
  | Return (Some e) ->
      let (pre, e') = hoist_awaits ctx e in
      pre @ [ { s with sdesc = Return (Some e') } ]
  | Expr_stmt ({ edesc = If_expr (cond, then_b, else_b); _ } as e) ->
      [ { s with
          sdesc =
            Expr_stmt
              { e with
                edesc =
                  If_expr
                    ( cond, hoist_block_awaits ctx then_b,
                      Option.map (hoist_block_awaits ctx) else_b ) } } ]
  | Expr_stmt ({ edesc = Unsafe_expr b; _ } as e) ->
      [ { s with
          sdesc =
            Expr_stmt
              { e with edesc = Unsafe_expr (hoist_block_awaits ctx b) } } ]
  | Expr_stmt e ->
      let (pre, e') = hoist_awaits ctx e in
      pre @ [ { s with sdesc = Expr_stmt e' } ]
  | While (cond, body) ->
      [ { s with sdesc = While (cond, hoist_block_awaits ctx body) } ]
  | Block_stmt b ->
      [ { s with sdesc = Block_stmt (hoist_block_awaits ctx b) } ]
  | Arena_block b when contains_await_block b ->
      err s.sspan "await inside an arena block is not in the async subset"
  | Arena_block b ->
      [ { s with sdesc = Arena_block (hoist_block_awaits ctx b) } ]
  | For (name, lo, hi, body) ->
      [ { s with
          sdesc = For (name, lo, hi, hoist_block_awaits ctx body) } ]
  | _ -> [ s ]

(* Identifiers referenced by a statement list (for the
   plain-local-across-await check). *)
let idents_of_stmts stmts =
  let acc = ref [] in
  let rec go_e (e : expr) =
    match e.edesc with
    | Ident name -> acc := name :: !acc
    | Call (_, args) | Apply (_, args) -> List.iter go_e args
    | Method_call (r, _, args) -> go_e r; List.iter go_e args
    | Assoc_call (_, _, args) -> List.iter go_e args
    | Binary (_, a, b) -> go_e a; go_e b
    | Unary (_, a) | Cast (a, _) | Ref a | Ref_mut a | Borrow a | Deref a | Try a
    | Some_ctor a | Ok_ctor a | Err_ctor a | Await a -> go_e a
    | If_expr (c, t, el) ->
        go_e c; go_b t;
        (match el with Some b -> go_b b | None -> ())
    | Array_lit es -> List.iter go_e es
    | Array_repeat (a, _) -> go_e a
    | Index (a, i) -> go_e a; go_e i
    | Struct_lit (_, fields, update) ->
        List.iter (fun (_, fe) -> go_e fe) fields;
        (match update with Some u -> go_e u | None -> ())
    | Enum_lit (_, _, fields) ->
        List.iter (fun (_, fe) -> go_e fe) fields
    | Field (a, _) -> go_e a
    | Match_expr (s, arms) ->
        go_e s; List.iter (fun (arm : match_arm) -> go_b arm.body) arms
    | Switch_expr (s, cases) ->
        go_e s; List.iter (fun c -> go_b c.sbody) cases
    | Generic_call (_, _, args) -> List.iter go_e args
    | Generic_struct_lit (_, _, fields, update) ->
        List.iter (fun (_, fe) -> go_e fe) fields;
        (match update with Some u -> go_e u | None -> ())
    | Generic_enum_lit (_, _, _, fields) ->
        List.iter (fun (_, fe) -> go_e fe) fields
    | Closure (_, _cret, body) -> go_e body
    | Opt_chain (recv, _, template) -> go_e recv; go_e template
    | Go_spawn (_, call) -> go_e call
    | Nullish (a, b) -> go_e a; go_e b
    | Unsafe_expr b -> go_b b
    | Int_lit _ | Float_lit _ | String_lit _ | Bool_lit _
    | None_ctor -> ()
  and go_b (b : block) =
    List.iter go_s b.stmts;
    (match b.tail with Some t -> go_e t | None -> ())
  and go_s (s : stmt) =
    match s.sdesc with
    | Let (_, _, e) | Let_const (_, _, e) | Expr_stmt e | Defer e -> go_e e
    | Place_assign (p, _, v) -> go_e p; go_e v
    | Nullish_assign (p, v) -> go_e p; go_e v
    | Return (Some e) -> go_e e
    | Block_stmt b | Arena_block b -> go_b b
    | While (c, b) -> go_e c; go_b b
    | For (_, lo, hi, b) -> go_e lo; go_e hi; go_b b
    | For_keys (_, recv, b) -> go_e recv; go_b b
    | Select_stmt arms ->
        List.iter
          (fun (a : select_arm) ->
             (match a.skind with
              | Sel_recv (ch, _) -> go_e ch
              | Sel_send (ch, v) -> go_e ch; go_e v
              | Sel_timeout ns -> go_e ns
              | Sel_default -> ());
             go_b a.selbody)
          arms
    | Return None | Break | Continue | Handle_fails _ | Using_stmt _ -> ()
  in
  List.iter go_s stmts;
  !acc

(* ---- segment compiler ---- *)

let new_segment ast =
  let sid = ast.seg_counter in
  ast.seg_counter <- sid + 1;
  let seg = { sid; sstmts = []; term = TReturn (bool_lit false) } in
  ast.segments <- seg :: ast.segments;
  seg

let seg_name ast sid = Printf.sprintf "__sla_seg_%s_%d" ast.afname sid

let check_plain_across span env rest =
  let plain =
    List.filter_map
      (fun b -> match b.bloc with LPlain -> Some b.bname | _ -> None)
      env
  in
  let used = idents_of_stmts rest in
  List.iter
    (fun name ->
       if List.mem name used then
         err span
           (Printf.sprintf
              "local '%s' does not live across an await in the \
               async subset (only scalar/future locals are \
               carried in the future state)" name))
    plain

(* Bind statements assigning the completed child [__ba_c]
   result (element type [elem]) to a target described by
   [target]: [Some binding] for a fresh let, [None] to
   discard.  Returns statements and the binding. *)
let bind_stmts span elem target =
  let c = ident ~span "__ba_c" in
  match target with
  | None -> ([], None)
  | Some b -> (
      match (b.bloc, b.bvty) with
      | (LSlot i, _) ->
          ( [ stmt ~span
                (Place_assign
                   ( expr ~span (Field (ident ~span "st", slot_name i)),
                     None, expr ~span (Field (c, "value")) )) ],
            Some b )
      | (LPair (i, j), VEither) ->
          ( [ stmt ~span
                (Place_assign
                   ( expr ~span (Field (ident ~span "st", slot_name i)),
                     None, expr ~span (Field (c, slot_name 0)) ));
              stmt ~span
                (Place_assign
                   ( expr ~span (Field (ident ~span "st", slot_name j)),
                     None, expr ~span (Field (c, "value")) )) ],
            Some b )
      | (LPair (i, j), _) ->
          ( [ stmt ~span
                (Place_assign
                   ( expr ~span (Field (ident ~span "st", slot_name i)),
                     None, expr ~span (Field (c, "value")) ));
              stmt ~span
                (Place_assign
                   ( expr ~span (Field (ident ~span "st", slot_name j)),
                     None, expr ~span (Field (c, slot_name 0)) )) ],
            Some b )
      | _ ->
          ignore elem;
          err span "await result bound to a non-scalar local")

let vty_of_elem = function
  | Struct_ty "__SlaPair" -> VPair
  | Struct_ty "__SlaEither" -> VEither
  | Rc_ty _ | Box_ty _ as ty -> VOther ty
  | ty -> VScalar ty

let alloc_binding ast span name bvty =
  match bvty with
  | VScalar _ ->
      { bname = name; bvty; bloc = LSlot (alloc_slot ast span) }
  | VOther (Rc_ty _ | Box_ty _ as ty) ->
      let i = alloc_slot ast span in
      ast.owned <- (i, rewrite_ty ty) :: ast.owned;
      { bname = name; bvty; bloc = LSlot i }
  | VPair | VEither | VDyn _ ->
      let i = alloc_slot ast span in
      let j = alloc_slot ast span in
      { bname = name; bvty; bloc = LPair (i, j) }
  | VFut _ ->
      { bname = name; bvty; bloc = LChild (alloc_child ast span) }
  | _ -> { bname = name; bvty; bloc = LPlain }

let rec compile_seq ast env loop_ctx stmts cont_id : int =
  match stmts with
  | [] -> cont_id
  | (s : stmt) :: rest ->
      let span = s.sspan in
      let entry = new_segment ast in
      (match s.sdesc with
       | Break -> (
           match loop_ctx with
           | Some (break_id, _) ->
               entry.term <- TJump break_id;
               entry.sid
           | None -> err span "break outside a loop in an async fn")
       | Continue -> (
           match loop_ctx with
           | Some (_, cont_loop_id) ->
               entry.term <- TJump cont_loop_id;
               entry.sid
           | None -> err span "continue outside a loop in an async fn")
       | Return value ->
           let (pre, value') =
             match value with
             | Some v ->
                 let (p, v', _) =
                   rw_expr ast.actx (Async ast) env
                     ~allow_await:false v
                 in
                 (p, Some v')
             | None -> ([], None)
           in
           let value_i64 =
             match value' with
             | Some v -> to_i64 span ast.aret v
             | None -> int_lit ~span 0
           in
           (* BT: drop owned handles on completion, except a
              handle moved out as the return value. *)
           let except_slots =
             match value with
             | Some { edesc = Ident name; _ } -> (
                 match lookup env name with
                 | Some { bloc = LSlot i; bvty = VOther _; _ } -> [ i ]
                 | _ -> [])
             | _ -> []
           in
           entry.sstmts <-
             pre
             @ [ stmt ~span
                   (Place_assign
                      ( expr ~span (Field (ident ~span "st", "value")),
                        None, value_i64 )) ]
             @ drop_owned_stmts span ast except_slots
             @ [ stmt ~span
                   (Place_assign
                      ( expr ~span (Field (ident ~span "st", "stage")),
                        None, int_lit ~span 2 )) ];
           entry.term <- TReturn (bool_lit ~span true);
           entry.sid
       | While (cond, body)
         when contains_await_block body || contains_await cond ->
           if contains_await cond then
             err span "await in a while condition is not in the async subset";
           let rest_id = compile_seq ast env loop_ctx rest cont_id in
           let cond_seg = new_segment ast in
           let body_stmts =
             body.stmts
             @ (match body.tail with
                | Some t -> [ stmt ~span (Expr_stmt t) ]
                | None -> [])
           in
           let body_id =
             compile_seq ast env (Some (rest_id, cond_seg.sid))
               body_stmts cond_seg.sid
           in
           let (_, cond', _) =
             rw_expr ast.actx (Async ast) env ~allow_await:false cond
           in
           cond_seg.term <- TBranch (cond', body_id, rest_id);
           entry.term <- TJump cond_seg.sid;
           entry.sid
       | Expr_stmt { edesc = If_expr (cond, then_b, else_b); _ }
         when contains_await_block then_b
              || contains_control_block then_b
              || (match else_b with
                  | Some b ->
                      contains_await_block b
                      || contains_control_block b
                  | None -> false) ->
           if contains_await cond then
             err span "await in an if condition is not in the async subset";
           let rest_id = compile_seq ast env loop_ctx rest cont_id in
           let block_stmts b =
             b.stmts
             @ (match b.tail with
                | Some t -> [ stmt ~span (Expr_stmt t) ]
                | None -> [])
           in
           let then_id =
             compile_seq ast env loop_ctx (block_stmts then_b) rest_id
           in
           let else_id =
             match else_b with
             | Some b ->
                 compile_seq ast env loop_ctx (block_stmts b) rest_id
             | None -> rest_id
           in
           let (_, cond', _) =
             rw_expr ast.actx (Async ast) env ~allow_await:false cond
           in
           entry.term <- TBranch (cond', then_id, else_id);
           entry.sid
       | Block_stmt b
         when contains_await_block b || contains_control_block b ->
           let rest_id = compile_seq ast env loop_ctx rest cont_id in
           let inner =
             b.stmts
             @ (match b.tail with
                | Some t -> [ stmt ~span (Expr_stmt t) ]
                | None -> [])
           in
           let inner_id = compile_seq ast env loop_ctx inner rest_id in
           entry.term <- TJump inner_id;
           entry.sid
       | Select_stmt arms ->
           (* face4: expand select to its polling loop +
              dispatch if-chain, then segment-compile the
              expansion so arm [return]/[break]/[continue]
              get segment treatment. *)
           let expanded =
             rw_select ast.actx (Async ast) env span arms
           in
           entry.term <-
             TJump (compile_seq ast env loop_ctx (expanded @ rest)
                      cont_id);
           entry.sid
       | For _ when contains_await_stmt s ->
           err span
             "await inside a for loop is not in the async subset \
              (use a while loop)"
       | _ -> (
           (* Await statement or plain run. *)
           let await_target =
             match s.sdesc with
             | Let (name, ann, { edesc = Await inner; _ }) | Let_const (name, ann, { edesc = Await inner; _ }) ->
                 Some (inner, `Let (name, ann))
             | Place_assign (place, None, { edesc = Await inner; _ }) ->
                 Some (inner, `Assign place)
             | Expr_stmt { edesc = Await inner; _ } ->
                 Some (inner, `Discard)
             | _ -> None
           in
           match await_target with
           | Some (inner, target) ->
               check_plain_across span env rest;
               (* Resolve the child slot and element type. *)
               let (pre, child, elem, env_after_consume) =
                 match inner.edesc with
                 | Ident name -> (
                     match lookup env name with
                     | Some ({ bloc = LChild c; bvty = VFut elem; _ }) ->
                         ast.child_used.(c) <- false;
                         let env' =
                           List.filter (fun b -> b.bname <> name) env
                         in
                         ([], c, elem, env')
                     | _ ->
                         err span
                           "await of a non-future local in an async fn")
                 | _ ->
                     let (pre, inner', iv) =
                       rw_expr ast.actx (Async ast) env
                         ~allow_await:false inner
                     in
                     let elem = elem_of_vty span iv in
                     let c = alloc_child ast span in
                     let set =
                       stmt ~span
                         (Expr_stmt
                            (expr ~span
                               (Call
                                  ( "__sla_fut_set_child",
                                    [ ident ~span "st";
                                      int_lit ~span c; inner' ] ))))
                     in
                     (pre @ [ set ], c, elem, env)
               in
               let (binding, env') =
                 match target with
                 | `Let (name, ann) ->
                     let bvty =
                       match ann with
                       | Some (Future_ty _) ->
                           err span "await result is not a future"
                       | Some ty -> vty_of_ty ty
                       | None -> vty_of_elem elem
                     in
                     let b = alloc_binding ast span name bvty in
                     (Some b, b :: env_after_consume)
                 | `Assign place -> (
                     match place.edesc with
                     | Ident name -> (
                         match lookup env name with
                         | Some b -> (Some b, env_after_consume)
                         | None ->
                             err span
                               "assignment to an unknown local in \
                                an async fn")
                     | _ ->
                         err span
                           "await assigned to a non-local place is \
                            not in the async subset (bind a local \
                            first)")
                 | `Discard -> (None, env_after_consume)
               in
               (* The child slot is free again once this await
                  completes, so [rest] may reuse it. *)
               ast.child_used.(child) <- false;
               let rest_id =
                 compile_seq ast env' loop_ctx rest cont_id
               in
               let (bind, _) = bind_stmts span elem binding in
               let await_seg = new_segment ast in
               await_seg.term <- TAwait (child, bind, rest_id);
               entry.sstmts <- pre;
               entry.term <- TJump await_seg.sid;
               entry.sid
           | None ->
               (* Plain run: consume consecutive plain statements. *)
               let rec take_plain acc = function
                 | [] -> (List.rev acc, [])
                 | (s' :: rest') as all ->
                     if contains_await_stmt s'
                        || contains_control_stmt s'
                     then (List.rev acc, all)
                     else
                       (match s'.sdesc with
                        | Return _ | Break | Continue ->
                            (List.rev acc, all)
                        | _ -> take_plain (s' :: acc) rest')
               in
               let (plain, rest') = take_plain [] (s :: rest) in
               let (plain', env') =
                 rw_stmts_plain ast.actx (Async ast) env plain
               in
               let rest_id =
                 compile_seq ast env' loop_ctx rest' cont_id
               in
               entry.sstmts <- plain';
               entry.term <- TJump rest_id;
               entry.sid))

let segment_decl ast seg =
  let span = dummy in
  let call_seg sid =
    expr ~span (Call (seg_name ast sid, [ ident ~span "st" ]))
  in
  let (stmts, tail) =
    match seg.term with
    | TJump sid -> (seg.sstmts, Some (call_seg sid))
    | TReturn e -> (seg.sstmts, Some e)
    | TBranch (cond, then_id, else_id) ->
        ( seg.sstmts,
          Some
            (expr ~span
               (If_expr
                  ( cond,
                    { stmts = []; tail = Some (call_seg then_id) },
                    Some { stmts = []; tail = Some (call_seg else_id) } ))) )
    | TAwait (child, bind, cont_id) ->
        let field = child_field_name child in
        let poll_stmts =
          [ stmt ~span
              (Let
                 ( "__ba_c", Some fut_struct_ty,
                   expr ~span
                     (Index
                        ( expr ~span
                            (Field (ident ~span "st", field)),
                          int_lit ~span 0 )) ));
            stmt ~span
              (Let
                 ( "__ba_r", Some bool_ty,
                   expr ~span
                     (Call
                        ( "__sla_fut_poll",
                          [ expr ~span (Borrow (ident ~span "__ba_c")) ] )) ));
            stmt ~span
              (Place_assign
                 ( expr ~span
                     (Index
                        ( expr ~span
                            (Field (ident ~span "st", field)),
                          int_lit ~span 0 )),
                   None, ident ~span "__ba_c" )) ]
        in
        let branch =
          stmt ~span
            (Expr_stmt
               (expr ~span
                  (If_expr
                     ( ident ~span "__ba_r",
                       { stmts =
                           bind
                           @ [ stmt ~span
                                 (Return (Some (call_seg cont_id))) ];
                         tail = None },
                       Some
                         { stmts =
                             [ stmt ~span
                                 (Place_assign
                                    ( expr ~span
                                        (Field
                                           (ident ~span "st", "stage")),
                                      None, int_lit ~span seg.sid ));
                               stmt ~span
                                 (Return
                                    (Some (bool_lit ~span false))) ];
                           tail = None } ))))
        in
        (seg.sstmts @ poll_stmts @ [ branch ], None)
  in
  { fname = seg_name ast seg.sid;
    ftparams = [];
    params =
      [ { pname = "st"; pty = fut_struct_ty; pborrow = true;
          pref = false; pmut = false; pstr = false } ];
    ret_ty = bool_ty;
    ret_borrow_origin = None;
    body = { stmts; tail };
    is_extern = false; is_proto = false; is_variadic = false;
    va_name = None; fcaps = None; ffails = None; is_async = false; fpub = false; fno_mangle = false;
    fspan = span }

(* ---- async function / method transform ---- *)

let sanitize name =
  String.map
    (fun c ->
       if (c >= 'a' && c <= 'z') || (c >= 'A' && c <= 'Z')
          || (c >= '0' && c <= '9') || c = '_'
       then c else '_')
    name

(* Returns (constructor decl body parts, segment decls,
   entry segment id).  [self_fields] is [Some fields] for an
   async method. *)
let transform_async_body ctx ~kind_id ~seg_prefix ~params ~ret_ty
    ~body ~self_fields span =
  check_elem span ret_ty;
  let ast =
    { actx = ctx; afname = seg_prefix; aret = ret_ty;
      next_slot = 0; child_used = [| false; false |];
      segments = []; seg_counter = 0; owned = [] }
  in
  let slot_inits = ref [] in
  let child_inits = [| None; None |] in
  let env = ref [] in
  (match self_fields with
   | Some fields ->
       List.iter
         (fun (fname, fty) ->
            match fty with
            | Prim p when is_int_prim p || p = Sa_types.I1 ->
                let i = alloc_slot ast span in
                slot_inits :=
                  ( i,
                    to_i64 span fty
                      (expr ~span (Field (ident ~span "self", fname))) )
                  :: !slot_inits;
                env :=
                  { bname = "self." ^ fname; bvty = VScalar fty;
                    bloc = LSlot i }
                  :: !env
            | _ ->
                if List.mem "self" (idents_of_stmts body.stmts) then
                  err span
                    "async method self field is not scalar (not \
                     in the async subset)")
         fields
   | None -> ());
  List.iter
    (fun (p : param) ->
       if p.pborrow || p.pref then
         err span "borrow parameters on an async fn are not in the async subset";
       match p.pty with
       | Future_ty elem ->
           check_elem span elem;
           let c = alloc_child ast span in
           child_inits.(c) <- Some (ident ~span p.pname);
           env :=
             { bname = p.pname; bvty = VFut elem; bloc = LChild c }
             :: !env
       | Prim prim when is_int_prim prim || prim = Sa_types.I1 ->
           let i = alloc_slot ast span in
           slot_inits :=
             (i, to_i64 span p.pty (ident ~span p.pname)) :: !slot_inits;
           env :=
             { bname = p.pname; bvty = VScalar p.pty; bloc = LSlot i }
             :: !env
       | Rc_ty _ | Box_ty _ ->
           (* BT: handle parameter carried in a slot, dropped
              on completion (the constructor moves it in). *)
           let i = alloc_slot ast span in
           ast.owned <- (i, rewrite_ty p.pty) :: ast.owned;
           (* into_raw consumes the constructor parameter so
              its scope-exit drop does not decrement the
              handle the future now owns. *)
           let raw =
             match p.pty with
             | Rc_ty (Rc, _) ->
                 expr ~span
                   (Assoc_call ("Rc", "into_raw", [ ident ~span p.pname ]))
             | Rc_ty (Arc, _) ->
                 expr ~span
                   (Assoc_call ("Arc", "into_raw", [ ident ~span p.pname ]))
             | Rc_ty (Weak, _) ->
                 expr ~span
                   (Assoc_call ("Weak", "into_raw", [ ident ~span p.pname ]))
             | _ ->
                 expr ~span
                   (Assoc_call ("Box", "into_raw", [ ident ~span p.pname ]))
           in
           slot_inits :=
             (i, expr ~span (Cast (raw, i64_ty))) :: !slot_inits;
           env :=
             { bname = p.pname; bvty = VOther p.pty; bloc = LSlot i }
             :: !env
       | Generic_ty ("Chan", [ elem ]) ->
           (* face4: channel handle carried in a slot (u64),
              not owned by the future. *)
           let i = alloc_slot ast span in
           slot_inits :=
             ( i,
               expr ~span
                 (Cast (ident ~span p.pname, i64_ty)) )
             :: !slot_inits;
           env :=
             { bname = p.pname; bvty = VChan elem; bloc = LSlot i }
             :: !env
       | Struct_ty name when is_dyn_struct (Struct_ty name) ->
           err span
             "dyn parameter on an async fn is not in the \
              async subset"
       | _ ->
           if List.mem p.pname (idents_of_stmts body.stmts) then
             err span
               (Printf.sprintf
                  "async fn parameter '%s' is not scalar/future \
                   (not in the async subset)" p.pname)
           else
             env :=
               { bname = p.pname; bvty = vty_of_ty p.pty;
                 bloc = LPlain }
               :: !env)
    params;
  let stmts =
    List.concat_map (hoist_stmt_awaits ctx) body.stmts
    @ (match body.tail with
       | Some t ->
           let (pre, t') = hoist_awaits ctx t in
           pre
           @ [ stmt ~span
                 (if ret_ty = Prim Sa_types.Void then Expr_stmt t'
                  else Return (Some t')) ]
       | None -> [])
  in
  let fallthrough = new_segment ast in
  fallthrough.term <- TReturn (bool_lit ~span true);
  let entry_id = compile_seq ast !env None stmts fallthrough.sid in
  fallthrough.sstmts <-
    drop_owned_stmts span ast []
    @ [ stmt ~span
          (Place_assign
             (expr ~span (Field (ident ~span "st", "stage")), None,
              int_lit ~span 2)) ];
  let fut =
    fut_lit span ~kind:kind_id ~stage:0 ~value:(int_lit ~span 0)
      ~slots:!slot_inits ~child:child_inits.(0) ~child2:child_inits.(1)
  in
  let seg_decls = List.map (segment_decl ast) (List.rev ast.segments) in
  let await_seg_ids =
    List.filter_map
      (fun seg ->
         match seg.term with TAwait _ -> Some seg.sid | _ -> None)
      ast.segments
  in
  (fut, seg_decls, entry_id, await_seg_ids, seg_prefix)

(* ---- runtime declarations ---- *)

let mk_param pname pty = { pname; pty; pborrow = false; pref = false; pmut = false; pstr = false }
let mk_borrow_param pname pty =
  { pname; pty; pborrow = true; pref = false; pmut = false; pstr = false }

let mk_fn fname params ret_ty stmts tail =
  { fname; ftparams = []; params; ret_ty; ret_borrow_origin = None;
    body = { stmts; tail }; is_extern = false; is_proto = false;
    is_variadic = false; va_name = None; fcaps = None;
    ffails = None; is_async = false; fpub = false; fno_mangle = false; fspan = dummy }

let runtime_structs =
  let slot_fields =
    List.init n_slots (fun i -> (slot_name i, i64_ty))
  in
  [ Struct
      { sname = "__SlaFut"; stparams = []; sopaque = false; sunion = false;
        sfields =
          [ ("kind", i64_ty); ("stage", i64_ty); ("value", i64_ty) ]
          @ slot_fields
          @ [ ("child", Vec_ty fut_struct_ty);
              ("child2", Vec_ty fut_struct_ty) ];
        sspan = dummy };
    Struct
      { sname = "__SlaTask"; stparams = []; sopaque = false; sunion = false;
        sfields =
          [ ("fut", fut_struct_ty); ("ready", i64_ty);
            ("result", i64_ty) ];
        sspan = dummy };
    Struct
      { sname = "__SlaExec"; stparams = []; sopaque = false; sunion = false;
        sfields = [ ("tasks", Vec_ty task_struct_ty) ];
        sspan = dummy };
    Struct
      { sname = "__SlaPair"; stparams = []; sopaque = false; sunion = false;
        sfields = [ ("left", i64_ty); ("right", i64_ty) ];
        sspan = dummy };
    Struct
      { sname = "__SlaEither"; stparams = []; sopaque = false; sunion = false;
        sfields = [ ("side", i64_ty); ("value", i64_ty) ];
        sspan = dummy };
    Struct
      { sname = "__SlaPoll"; stparams = []; sopaque = false; sunion = false;
        sfields = [ ("ready", i64_ty); ("value", i64_ty) ];
        sspan = dummy } ]

let if_stmt cond then_stmts else_stmts =
  stmt
    (Expr_stmt
       (expr
          (If_expr
             ( cond,
               { stmts = then_stmts; tail = None },
               (match else_stmts with
                | [] -> None
                | _ -> Some { stmts = else_stmts; tail = None }) ))))

let assign_field base field value =
  stmt
    (Place_assign (expr (Field (ident base, field)), None, value))

let runtime_helpers async_kinds =
  (* async_kinds: (kind_id, seg_prefix, entry_id, await_seg_ids) *)
  let vec1 =
    mk_fn "__sla_fut_vec1" [ mk_param "f" fut_struct_ty ]
      (Vec_ty fut_struct_ty)
      [ stmt
          (Let
             ( "v", Some (Vec_ty fut_struct_ty),
               expr (Assoc_call ("Vec", "new", [])) ));
        stmt
          (Expr_stmt
             (expr (Method_call (ident "v", "push", [ ident "f" ])))) ]
      (Some (ident "v"))
  in
  let set_child =
    let set field =
      if_stmt
        (expr
           (Binary
              ( Eq,
                expr (Method_call (expr (Field (ident "st", field)),
                                   "len", [])),
                int_lit 0 )))
        [ stmt
            (Expr_stmt
               (expr
                  (Method_call
                     (expr (Field (ident "st", field)), "push",
                      [ ident "f" ])))) ]
        [ stmt
            (Place_assign
               ( expr
                   (Index (expr (Field (ident "st", field)),
                           int_lit 0)),
                 None, ident "f" )) ]
    in
    mk_fn "__sla_fut_set_child"
      [ mk_borrow_param "st" fut_struct_ty; mk_param "idx" i64_ty;
        mk_param "f" fut_struct_ty ]
      i64_ty
      [ if_stmt
          (expr (Binary (Eq, ident "idx", int_lit 0)))
          [ set "child" ] [ set "child2" ] ]
      (Some (int_lit 0))
  in
  let poll_child_stmts field cname rname =
    [ stmt
        (Let
           ( cname, Some fut_struct_ty,
             expr
               (Index (expr (Field (ident "f", field)), int_lit 0)) ));
      stmt
        (Let
           ( rname, Some bool_ty,
             expr
               (Call ("__sla_fut_poll",
                      [ expr (Borrow (ident cname)) ])) ));
      stmt
        (Place_assign
           ( expr (Index (expr (Field (ident "f", field)), int_lit 0)),
             None, ident cname )) ]
  in
  let kind_is k = expr (Binary (Eq, expr (Field (ident "f", "kind")), int_lit k)) in
  let dispatch =
    List.map
      (fun (kind_id, seg_prefix, entry_id, await_ids) ->
         let seg_call sid =
           expr
             (Call
                ( Printf.sprintf "__sla_seg_%s_%d" seg_prefix sid,
                  [ ident "f" ] ))
         in
         let stage_is n =
           expr
             (Binary (Eq, expr (Field (ident "f", "stage")), int_lit n))
         in
         let resume =
           List.fold_left
             (fun acc sid ->
                expr
                  (If_expr
                     ( stage_is sid,
                       { stmts = []; tail = Some (seg_call sid) },
                       Some { stmts = []; tail = Some acc } )))
             (seg_call entry_id) await_ids
         in
         if_stmt (kind_is kind_id)
           [ stmt (Return (Some resume)) ] [])
      async_kinds
  in
  let fut_poll =
    mk_fn "__sla_fut_poll" [ mk_borrow_param "f" fut_struct_ty ]
      bool_ty
      ([ if_stmt
           (expr
              (Binary
                 (Eq, expr (Field (ident "f", "stage")), int_lit 2)))
           [ stmt (Return (Some (bool_lit true))) ] [];
         if_stmt (kind_is 0)
           [ assign_field "f" "stage" (int_lit 2);
             stmt (Return (Some (bool_lit true))) ] [];
         if_stmt (kind_is 1)
           [ stmt (Return (Some (bool_lit false))) ] [];
         if_stmt (kind_is 2)
           [ if_stmt
               (expr
                  (Binary
                     (Eq, expr (Field (ident "f", "stage")),
                      int_lit 0)))
               [ assign_field "f" "stage" (int_lit 1);
                 stmt (Return (Some (bool_lit false))) ]
               [ assign_field "f" "stage" (int_lit 2);
                 stmt (Return (Some (bool_lit true))) ] ]
           [];
         if_stmt (kind_is 3)
           (poll_child_stmts "child" "lc" "lr"
            @ poll_child_stmts "child2" "rc" "rr"
            @ [ if_stmt
                  (expr (Binary (And, ident "lr", ident "rr")))
                  [ assign_field "f" "value"
                      (expr (Field (ident "lc", "value")));
                    assign_field "f" (slot_name 0)
                      (expr (Field (ident "rc", "value")));
                    assign_field "f" "stage" (int_lit 2);
                    stmt (Return (Some (bool_lit true))) ]
                  [ stmt (Return (Some (bool_lit false))) ] ])
           [];
         if_stmt (kind_is 4)
           (poll_child_stmts "child" "lc" "lr"
            @ [ if_stmt (ident "lr")
                  [ assign_field "f" "value"
                      (expr (Field (ident "lc", "value")));
                    assign_field "f" (slot_name 0) (int_lit 1);
                    assign_field "f" "stage" (int_lit 2);
                    stmt (Return (Some (bool_lit true))) ]
                  [] ]
            @ poll_child_stmts "child2" "rc" "rr"
            @ [ if_stmt (ident "rr")
                  [ assign_field "f" "value"
                      (expr (Field (ident "rc", "value")));
                    assign_field "f" (slot_name 0) (int_lit 2);
                    assign_field "f" "stage" (int_lit 2);
                    stmt (Return (Some (bool_lit true))) ]
                  [ stmt (Return (Some (bool_lit false))) ] ])
           [];
         (* BE kind 5: delay_ms timer.  Slot 0 is the
            monotonic deadline in ns stamped at construction;
            pending before it, ready (value 0) at/after it. *)
         if_stmt (kind_is 5)
           [ if_stmt
               (expr
                  (Binary
                     ( Ge,
                       expr
                         (Cast
                            ( expr
                                (Call ("sa_time_instant_ns", [])),
                              i64_ty )),
                       expr (Field (ident "f", slot_name 0)) )))
               [ assign_field "f" "value" (int_lit 0);
                 assign_field "f" "stage" (int_lit 2);
                 stmt (Return (Some (bool_lit true))) ]
               [ stmt (Return (Some (bool_lit false))) ] ]
           [] ]
       @ dispatch)
      (Some (bool_lit false))
  in
  let task_poll =
    mk_fn "__sla_task_poll" [ mk_borrow_param "t" task_struct_ty ]
      bool_ty
      [ if_stmt
          (expr
             (Binary (Eq, expr (Field (ident "t", "ready")), int_lit 1)))
          [ stmt (Return (Some (bool_lit false))) ] [];
        stmt (Let ("f", Some fut_struct_ty, expr (Field (ident "t", "fut"))));
        stmt
          (Let
             ( "r", Some bool_ty,
               expr
                 (Call ("__sla_fut_poll",
                        [ expr (Borrow (ident "f")) ])) ));
        assign_field "t" "fut" (ident "f");
        if_stmt (ident "r")
          [ assign_field "t" "ready" (int_lit 1);
            assign_field "t" "result"
              (expr (Field (ident "f", "value")));
            stmt (Return (Some (bool_lit true))) ]
          [ stmt (Return (Some (bool_lit false))) ] ]
      None
  in
  let exec_poll_one =
    mk_fn "__sla_exec_poll_one"
      [ mk_borrow_param "e" (Struct_ty "__SlaExec");
        mk_param "idx" i64_ty ]
      bool_ty
      [ stmt
          (Let
             ( "t", Some task_struct_ty,
               expr
                 (Index
                    (expr (Field (ident "e", "tasks")), ident "idx")) ));
        stmt
          (Let
             ( "r", Some bool_ty,
               expr
                 (Call ("__sla_task_poll",
                        [ expr (Borrow (ident "t")) ])) ));
        stmt
          (Place_assign
             ( expr
                 (Index (expr (Field (ident "e", "tasks")), ident "idx")),
               None, ident "t" )) ]
      (Some (ident "r"))
  in
  let exec_poll_ready_count =
    mk_fn "__sla_exec_poll_ready_count"
      [ mk_borrow_param "e" (Struct_ty "__SlaExec") ]
      (Prim Sa_types.U64)
      [ stmt (Let ("i", Some i64_ty, int_lit 0));
        stmt (Let ("c", Some (Prim Sa_types.U64), int_lit 0));
        stmt
          (While
             ( expr
                 (Binary
                    ( Lt, ident "i",
                      expr
                        (Cast
                           ( expr
                               (Method_call
                                  ( expr
                                      (Field (ident "e", "tasks")),
                                    "len", [] )),
                             i64_ty )) )),
               { stmts =
                   [ stmt
                       (Let
                          ( "t", Some task_struct_ty,
                            expr
                              (Index
                                 ( expr
                                     (Field (ident "e", "tasks")),
                                   ident "i" )) ));
                     stmt
                       (Expr_stmt
                          (expr
                             (Call
                                ( "__sla_task_poll",
                                  [ expr (Borrow (ident "t")) ] ))));
                     stmt
                       (Place_assign
                          ( expr
                              (Index
                                 ( expr
                                     (Field (ident "e", "tasks")),
                                   ident "i" )),
                            None, ident "t" ));
                     if_stmt
                       (expr
                          (Binary
                             ( Eq,
                               expr (Field (ident "t", "ready")),
                               int_lit 1 )))
                       [ stmt
                           (Place_assign
                              ( ident "c", None,
                                expr
                                  (Binary (Add, ident "c", int_lit 1)) )) ]
                       [];
                     stmt
                       (Place_assign
                          ( ident "i", None,
                            expr (Binary (Add, ident "i", int_lit 1)) )) ];
                 tail = None } )) ]
      (Some (ident "c"))
  in
  List.map
    (fun f -> Func f)
    [ vec1; set_child; fut_poll; task_poll; exec_poll_one;
      exec_poll_ready_count ]

(* ---- program transform ---- *)

(* slabob r8a: modelled std io/fs surface.  The parser maps
   [std::io::Result<T>]/[std::io::Error]/[std::fs::File]/
   [std::fs::OpenOptions]/[std::io::Stdin|Stdout|Stderr]/
   [std::io::ErrorKind] (rattle only) to generated
   [__SlaIo*] types; [transform_program] injects their
   declarations, method impls and the fd/open externs, and
   [rw_assoc] rewrites [std::io::stdout()] etc. and the
   [Write::write_all]/[Read::read_to_end] trait-qualified
   forms to ordinary method calls.  Semantics are real:
   open goes through [sa_std_fs_open_options] (flags
   read=1/write=2/create=4/truncate=8/append=16, custom
   flags passed through, handle = fd + 1000000), write/read
   loop over [sa_fd_write]/[sa_fd_read] with EINTR retry,
   and errors carry the raw errno from [sa_last_errno]
   plus the [ErrorKind] discriminant (0 code = a library
   error with no OS number, e.g. WriteZero/InvalidInput).
   Builder methods return [Self] by value over a shared
   [Rc] inner (shardO): the Rust [&mut Self] return is
   frozen in SLA, and both the chained form and the
   statement form ([opts.read(true);]) mutate the shared
   inner, so both read as Rust; [clone] copies it. *)
let io_ty_name name =
  (String.length name > 7 && String.sub name 0 7 = "__SlaIo")
  || (String.length name > 7 && String.sub name 0 7 = "__SlaFs")
  || (String.length name > 8 && String.sub name 0 8 = "__SlaNet")
  || List.mem name
       [ "__SlaInstant"; "__SlaDuration"; "__SlaSystemTime";
         "__SlaSystemTimeError"; "__SlaNonZeroUsize";
         "__SlaUtf8Error"; "__SlaTryFromSliceError";
         "__SlaTryFromIntError"; "__SlaInfallible";
         (* shardE: std::env modelled types *)
         "__SlaVarError"; "__SlaOsString"; "__SlaPathBuf";
         "__SlaCowStr"; "__SlaSystemTime";
         "__SlaSystemTimeError";
         (* shardJ: std::net::IpAddr is the translator's
            value enum; the io runtime carries its methods
            and (when absent) its declaration. *)
         "__Rt2saIpAddr" ]

(* The modelled-std runtime is spliced in when the program
   uses that surface.  The io/fs surface is rattle-only, but
   [try_into] (whose [Err] payloads are the modelled
   [__SlaTryFrom*Error] structs) is native SLA too, so its
   detection is not gated on rattle-compat. *)
let program_uses_io (prog : program) =
    let rattle = Sla_error.is_rattle_compat () in
    let rec ty_uses = function
      | Struct_ty name | Enum_ty name -> io_ty_name name
      | Vec_ty t | Slice_ty t | Ref_ty t | Mut_ref_ty t
      | Box_ty t | Refcell_ty t | Future_ty t | Task_ty t
      | Iter_ty t ->
          ty_uses t
      | Rc_ty (_, t) -> ty_uses t
      | Array_ty (t, _) -> ty_uses t
      | Generic_ty (_, args) -> List.exists ty_uses args
      | Closure_ty (ps, r) -> List.exists ty_uses ps || ty_uses r
      | _ -> false
    in
    let rec expr_uses (e : expr) =
      match e.edesc with
      | Assoc_call
          ( ( "std::io" | "io" | "std::io::Write" | "io::Write"
            | "std::io::Read" | "io::Read" | "std::io::ErrorKind"
            | "io::ErrorKind" | "std::fs::OpenOptions"
            | "fs::OpenOptions" | "std::fs::File" | "fs::File"
            | "std::fs" | "fs"
            | "std::thread" | "thread" | "std::time::Instant"
            | "time::Instant" | "Instant" | "std::time::Duration"
            | "time::Duration" | "Duration"
            (* shardP: std::time wall-clock surface;
               [std::time::UNIX_EPOCH] arrives as the assoc
               form below, bare [UNIX_EPOCH] as an Ident. *)
            | "std::time::SystemTime" | "time::SystemTime"
            | "SystemTime" | "std::time" | "time"
            | "std::process"
            | "process" | "std::env" | "env" | "std::str" | "str"
            (* shardE: std::env modelled surface *)
            | "std::env::VarError" | "env::VarError"
            | "std::path::PathBuf" | "path::PathBuf" | "PathBuf"
            | "std::ffi::OsString" | "ffi::OsString" | "OsString"
            | "std::os::linux" | "os::linux" | "linux"
            | "std::os" | "os"
            (* shardJ: std::net modelled surface *)
            | "std::net::TcpStream" | "net::TcpStream"
            | "TcpStream" | "std::net::TcpListener"
            | "net::TcpListener" | "TcpListener"
            | "std::net::UdpSocket" | "net::UdpSocket"
            | "UdpSocket" | "std::net::SocketAddr"
            | "net::SocketAddr" | "SocketAddr"
            | "std::net::IpAddr" | "net::IpAddr" | "IpAddr"
            | "std::net::Ipv4Addr" | "net::Ipv4Addr"
            | "Ipv4Addr" | "std::net::Ipv6Addr"
            | "net::Ipv6Addr" | "Ipv6Addr"
            | "std::net::Shutdown" | "net::Shutdown"
            | "Shutdown" | "std::net" | "net"
            (* shardO: std::fs modelled surface (bare
               [use]d names included) *)
            | "File" | "OpenOptions" | "Metadata"
            | "FileType" | "Permissions" | "ReadDir"
            | "DirEntry" | "std::fs::Metadata"
            | "fs::Metadata" | "std::io::SeekFrom"
            | "io::SeekFrom" | "SeekFrom"
            | "std::io::Seek" | "io::Seek" | "Seek"
            | "std::path::Path"
            | "path::Path" | "Path"
            | "std::os::unix::fs" | "os::unix::fs" ),
            _,
            _ ) ->
          rattle
      | Call ("fstat", args) ->
          (* slabob r8c-b: bare [fstat] from [std::os::linux]
             needs the io runtime helper spliced in *)
          ignore args;
          rattle
      | Call (_, args) | Apply (_, args) | Assoc_call (_, _, args)
      | Generic_call (_, _, args) ->
          List.exists expr_uses args
      | Method_call (r, mname, args) ->
          (* [try_into] desugars in mono to a [Result] whose
             [Err] payload is a modelled error struct from
             this runtime (native and rattle alike). *)
          mname = "try_into"
          || (String.length mname > 9
              && String.sub mname 0 9 = "try_into<")
          || expr_uses r || List.exists expr_uses args
      | Binary (_, a, b) -> expr_uses a || expr_uses b
      | Unary (_, a) | Cast (a, _) | Ref a | Ref_mut a | Borrow a
      | Deref a | Try a | Await a | Some_ctor a | Ok_ctor a
      | Err_ctor a ->
          expr_uses a
          || (match e.edesc with
              | Cast (_, ty) -> ty_uses ty
              | _ -> false)
      | If_expr (c, t, el) ->
          expr_uses c || block_uses t
          || Option.fold ~none:false ~some:block_uses el
      | Array_lit es -> List.exists expr_uses es
      | Array_repeat (a, _) -> expr_uses a
      | Index (a, i) -> expr_uses a || expr_uses i
      | Struct_lit (name, fields, update) ->
          io_ty_name name
          || List.exists (fun (_, fe) -> expr_uses fe) fields
          || Option.fold ~none:false ~some:expr_uses update
      | Enum_lit (name, _, fields) ->
          io_ty_name name
          || List.exists (fun (_, fe) -> expr_uses fe) fields
      | Generic_struct_lit (name, targs, fields, update) ->
          io_ty_name name || List.exists ty_uses targs
          || List.exists (fun (_, fe) -> expr_uses fe) fields
          || Option.fold ~none:false ~some:expr_uses update
      | Generic_enum_lit (name, targs, _, fields) ->
          io_ty_name name || List.exists ty_uses targs
          || List.exists (fun (_, fe) -> expr_uses fe) fields
      | Field (a, _) -> expr_uses a
      | Match_expr (s, arms) ->
          expr_uses s
          || List.exists
               (fun (arm : match_arm) ->
                  (match arm.pat.pdesc with
                   | PEnum (name, _, _) -> io_ty_name name
                   | _ -> false)
                  || Option.fold ~none:false ~some:expr_uses
                       arm.guard
                  || block_uses arm.body)
               arms
      | Switch_expr (s, cases) ->
          expr_uses s
          || List.exists (fun c -> block_uses c.sbody) cases
      | Closure (ps, _cret, body) ->
          List.exists
            (fun p ->
               Option.fold ~none:false ~some:ty_uses p.cpty)
            ps
          || Option.fold ~none:false ~some:ty_uses _cret
          || expr_uses body
      | Opt_chain (recv, _, template) ->
          expr_uses recv || expr_uses template
      | Nullish (a, b) -> expr_uses a || expr_uses b
      | Unsafe_expr b -> block_uses b
      | Go_spawn (_, call) -> expr_uses call
      | Ident "UNIX_EPOCH" -> rattle
      | Int_lit _ | Float_lit _ | String_lit _ | Bool_lit _
      | Ident _ | None_ctor ->
          false
    and block_uses (b : block) =
      List.exists stmt_uses b.stmts
      || Option.fold ~none:false ~some:expr_uses b.tail
    and stmt_uses (s : stmt) =
      match s.sdesc with
      | Let (_, ann, e) | Let_const (_, ann, e) ->
          Option.fold ~none:false ~some:ty_uses ann
          || expr_uses e
      | Place_assign (p, _, v) -> expr_uses p || expr_uses v
      | Nullish_assign (p, v) -> expr_uses p || expr_uses v
      | Return (Some e) -> expr_uses e
      | Expr_stmt e -> expr_uses e
      | Defer e -> expr_uses e
      | Block_stmt b | Arena_block b -> block_uses b
      | While (c, b) -> expr_uses c || block_uses b
      | For (_, lo, hi, b) ->
          expr_uses lo || expr_uses hi || block_uses b
      | For_keys (_, recv, b) -> expr_uses recv || block_uses b
      | Return None | Break | Continue | Handle_fails _
      | Using_stmt _ | Select_stmt _ ->
          false
    in
    List.exists
      (function
        | Func f ->
            ty_uses f.ret_ty
            || List.exists (fun p -> ty_uses p.pty) f.params
            || block_uses f.body
        | Impl im ->
            io_ty_name im.itype
            || List.exists ty_uses im.itype_args
            || List.exists
                 (fun (m, _) ->
                    ty_uses m.ret_ty
                    || List.exists (fun p -> ty_uses p.pty) m.params
                    || block_uses m.body)
                 im.imethods
        | Test t -> block_uses t.tbody
        | Struct s ->
            io_ty_name s.sname
            || List.exists (fun (_, ty) -> ty_uses ty) s.sfields
        | Enum e ->
            io_ty_name e.ename
            || List.exists
                 (fun v ->
                    List.exists (fun (_, ty) -> ty_uses ty) v.vfields)
                 e.evariants
        | Const c -> ty_uses c.cty || expr_uses c.cvalue
        | Macro m -> block_uses m.mbody
        | Type_alias ad -> ty_uses ad.arhs
        | Import _ | Using _ | Sublanguage_reg _ | Shader _
        | Check_hook _ ->
            false)
      prog.decls

let supervised_seen = ref false

let uses_async_surface_inner (prog : program) =
  let rec ty_uses = function
    | Future_ty _ | Task_ty _ -> true
    | Struct_ty name when is_dyn_struct (Struct_ty name) -> true
    | Generic_ty ("Mutex", _) -> true
    | Generic_ty
        (("Condvar" | "std::sync::Condvar" | "JoinHandle"
         | "std::thread::JoinHandle"), _) ->
        true
    | Struct_ty ("Condvar" | "std::sync::Condvar") -> true
    | Generic_ty ("Chan", _) -> true
    | Generic_ty ("__SlaTuple", _) -> true
    (* slabob P0-C: element-position fixed arrays rewrite to
       numeric-field structs in [rewrite_ty]. *)
    | Vec_ty (Array_ty _) | Slice_ty (Array_ty _)
    | Box_ty (Array_ty _) | Refcell_ty (Array_ty _)
    | Rc_ty (_, Array_ty _) -> true
    | Vec_ty t | Array_ty (t, _) | Box_ty t | Refcell_ty t
    | Rc_ty (_, t) | Slice_ty t | Ref_ty t | Mut_ref_ty t
    | Iter_ty t -> ty_uses t
    | Generic_ty (_, args) ->
        List.exists
          (function Array_ty _ -> true | t -> ty_uses t)
          args
    | Closure_ty (ps, r) -> List.exists ty_uses ps || ty_uses r
    | _ -> false
  in
  let rec expr_uses (e : expr) =
    match e.edesc with
    | Await _ -> true
    | Go_spawn (supervised, call) ->
        if supervised then supervised_seen := true;
        ignore call;
        true
    | Assoc_call (("future" | "task" | "executor" | "poll" | "Chan"), _, _) ->
        true
    | Call
        ( ( "monitor" | "sched_block_on_timeout" | "done_new"
          | "done_signal" | "is_done" | "sa_task_trap_info" ),
          _ ) ->
        true
    | Assoc_call
        ( ("thread" | "std::thread" | "Duration" | "Mutex"
          | "std::sync::Mutex" | "Condvar" | "std::sync::Condvar"
          | "Instant"),
          _,
          args ) ->
        ignore args; true
    | Call
        ( ( "delay_ms" | "thread_sleep" | "stack_alloc" | "PIN_MUT_NEW"
          | "PIN_MUT_GET_MUT" | "FUTURE_READY_POLL_STATE"
          | "POLL_IS_READY" | "POLL_IS_PENDING" | "POLL_VALUE"
          | "PTR_NULL" | "RAW_WAKER_NEW" | "WAKER_FROM_RAW"
          | "CONTEXT_FROM_WAKER" | "THREAD_SLEEP_MS" ),
          _ ) ->
        true
    | Call (_, args) | Apply (_, args) -> List.exists expr_uses args
    | Method_call (_, "map", [ { edesc = Closure _; _ } ]) ->
        (* slabob r7f: array [.map] expansion lives in this
           transform; Option/Result/iterator maps pass
           through unchanged. *)
        true
    | Method_call (r, _, args) ->
        expr_uses r || List.exists expr_uses args
    | Assoc_call (_, _, args) -> List.exists expr_uses args
    | Binary (_, a, b) -> expr_uses a || expr_uses b
    | Unary (_, a) | Cast (a, _) | Ref a | Ref_mut a | Borrow a | Deref a
    | Try a | Some_ctor a | Ok_ctor a | Err_ctor a -> expr_uses a
    | If_expr (c, t, el) ->
        expr_uses c || block_uses t
        || (match el with Some b -> block_uses b | None -> false)
    | Array_lit es -> List.exists expr_uses es
    | Array_repeat (a, _) -> expr_uses a
    | Index (a, i) -> expr_uses a || expr_uses i
    | Struct_lit (_, fields, update) ->
        List.exists (fun (_, fe) -> expr_uses fe) fields
        || (match update with Some u -> expr_uses u | None -> false)
    | Enum_lit (_, _, fields) ->
        List.exists (fun (_, fe) -> expr_uses fe) fields
    | Field (a, _) -> expr_uses a
    | Match_expr (s, arms) ->
        expr_uses s || List.exists (fun (arm : match_arm) -> block_uses arm.body) arms
    | Switch_expr (s, cases) ->
        expr_uses s
        || List.exists (fun c -> block_uses c.sbody) cases
    | Generic_call (("None" | "Some" | "Ok" | "Err"), _, _) -> true
    | Generic_call (_, _, args) -> List.exists expr_uses args
    | Generic_struct_lit (_, _, fields, update) ->
        List.exists (fun (_, fe) -> expr_uses fe) fields
        || (match update with Some u -> expr_uses u | None -> false)
    | Generic_enum_lit (_, _, _, fields) ->
        List.exists (fun (_, fe) -> expr_uses fe) fields
    | Closure (_, _cret, body) -> expr_uses body
    | Opt_chain (recv, _, template) ->
        expr_uses recv || expr_uses template
    | Nullish (a, b) -> expr_uses a || expr_uses b
    | Unsafe_expr b -> block_uses b
    | Int_lit _ | Float_lit _ | String_lit _ | Bool_lit _ | Ident _
    | None_ctor -> false
  and block_uses (b : block) =
    List.exists stmt_uses b.stmts
    || (match b.tail with Some t -> expr_uses t | None -> false)
  and stmt_uses (s : stmt) =
    match s.sdesc with
    | Let (_, ann, e) | Let_const (_, ann, e) ->
        (match ann with Some ty -> ty_uses ty | None -> false)
        || expr_uses e
    | Place_assign (p, _, v) -> expr_uses p || expr_uses v
    | Nullish_assign (p, v) -> expr_uses p || expr_uses v
    | Return (Some e) -> expr_uses e
    | Expr_stmt e -> expr_uses e
    | Defer e -> expr_uses e
    | Block_stmt b | Arena_block b -> block_uses b
    | While (c, b) -> expr_uses c || block_uses b
    | For (_, lo, hi, b) ->
        expr_uses lo || expr_uses hi || block_uses b
    | For_keys (_, recv, b) -> expr_uses recv || block_uses b
    | Select_stmt _ -> true
    | Return None | Break | Continue | Handle_fails _ | Using_stmt _ -> false
  in
  List.exists
    (fun x -> x)
    (List.map
       (function
      | Func f ->
          f.is_async || ty_uses f.ret_ty
          || List.exists (fun p -> ty_uses p.pty) f.params
          || block_uses f.body
      | Impl im ->
          (String.length im.itype > 10
           && String.sub im.itype 0 10 = "__BtTrait_")
          || List.exists
               (fun (m, _) ->
                  m.is_async || block_uses m.body
                  || ty_uses m.ret_ty
                  || List.exists (fun p -> ty_uses p.pty) m.params
                  || (String.length m.fname > 9
                      && String.sub m.fname 0 9 = "__bt_dyn_"))
               im.imethods
      | Test t -> block_uses t.tbody
      | Struct s -> List.exists (fun (_, ty) -> ty_uses ty) s.sfields
      | Enum e ->
          List.exists
            (fun v -> List.exists (fun (_, ty) -> ty_uses ty) v.vfields)
            e.evariants
      | Const c -> ty_uses c.cty || expr_uses c.cvalue
      | Macro m -> block_uses m.mbody
      | Type_alias ad -> ty_uses ad.arhs
      | Import _ | Using _ | Sublanguage_reg _ | Shader _ | Check_hook _ -> false)
       prog.decls)

let uses_async_surface (prog : program) =
  program_uses_io prog || uses_async_surface_inner prog

(* BT generic async: monomorphize [async fn f<T>(...)] per
   call site before the state-machine transform.  Type
   arguments come from turbofish or from scalar/struct
   argument inference; anything else is a loud error. *)
let bt_generic_async (prog : program) : program =
  let generics =
    List.filter_map
      (function
        | Func f when f.is_async && f.ftparams <> [] -> Some f
        | _ -> None)
      prog.decls
  in
  if generics = [] then prog
  else begin
    let subst_ty subst =
      let rec go = function
        | Ty_var n -> (
            match List.assoc_opt n subst with Some t -> t | None -> Ty_var n)
        | Vec_ty t -> Vec_ty (go t)
        | Array_ty (t, n) -> Array_ty (go t, n)
        | Box_ty t -> Box_ty (go t)
        | Rc_ty (k, t) -> Rc_ty (k, go t)
        | Refcell_ty t -> Refcell_ty (go t)
        | Slice_ty t -> Slice_ty (go t)
        | Ref_ty t -> Ref_ty (go t)
        | Future_ty t -> Future_ty (go t)
        | Task_ty t -> Task_ty (go t)
        | Generic_ty (n, args) -> Generic_ty (n, List.map go args)
        | Closure_ty (ps, r) -> Closure_ty (List.map go ps, go r)
        | ty -> ty
      in
      go
    in
    let rec subst_expr subst (e : expr) : expr =
      let go = subst_expr subst in
      let edesc =
        match e.edesc with
        | Cast (a, ty) -> Cast (go a, subst_ty subst ty)
        | Call (n, args) -> Call (n, List.map go args)
        | Generic_call (n, targs, args) ->
            Generic_call (n, List.map (subst_ty subst) targs, List.map go args)
        | Method_call (r, m, args) -> Method_call (go r, m, List.map go args)
        | Assoc_call (t, m, args) -> Assoc_call (t, m, List.map go args)
        | Binary (op, a, b) -> Binary (op, go a, go b)
        | Unary (op, a) -> Unary (op, go a)
        | Await a -> Await (go a)
        | Ref a -> Ref (go a)
        | Ref_mut a -> Ref_mut (go a)
        | Borrow a -> Borrow (go a)
        | Deref a -> Deref (go a)
        | Try a -> Try (go a)
        | Field (a, f) -> Field (go a, f)
        | Index (a, i) -> Index (go a, go i)
        | Array_lit es -> Array_lit (List.map go es)
        | Array_repeat (a, n) -> Array_repeat (go a, n)
        | Struct_lit (n, fs, u) ->
            Struct_lit (n, List.map (fun (f, x) -> (f, go x)) fs, Option.map go u)
        | Generic_struct_lit (n, targs, fs, u) ->
            Generic_struct_lit
              ( n, List.map (subst_ty subst) targs,
                List.map (fun (f, x) -> (f, go x)) fs, Option.map go u )
        | Enum_lit (n, v, fs) ->
            Enum_lit (n, v, List.map (fun (f, x) -> (f, go x)) fs)
        | Generic_enum_lit (n, targs, v, fs) ->
            Generic_enum_lit
              ( n, List.map (subst_ty subst) targs, v,
                List.map (fun (f, x) -> (f, go x)) fs )
        | If_expr (c, t, el) ->
            If_expr (go c, subst_block subst t, Option.map (subst_block subst) el)
        | Match_expr (scrut, arms) ->
            Match_expr
              ( go scrut,
                List.map
                  (fun (arm : match_arm) ->
                     { arm with
                       guard = Option.map go arm.guard;
                       body = subst_block subst arm.body })
                  arms )
        | Switch_expr (scrut, cases) ->
            Switch_expr
              ( go scrut,
                List.map
                  (fun c -> { c with sbody = subst_block subst c.sbody })
                  cases )
        | Closure (ps, _cret, body) ->
            Closure
              ( List.map
                  (fun p -> { p with cpty = Option.map (subst_ty subst) p.cpty })
                  ps,
                Option.map (subst_ty subst) _cret,
                go body )
        | Apply (f, args) -> Apply (go f, List.map go args)
        | Some_ctor a -> Some_ctor (go a)
        | Ok_ctor a -> Ok_ctor (go a)
        | Err_ctor a -> Err_ctor (go a)
        | other -> other
      in
      { e with edesc }
    and subst_block subst (b : block) : block =
      { stmts = List.map (subst_stmt subst) b.stmts;
        tail = Option.map (subst_expr subst) b.tail }
    and subst_stmt subst (s : stmt) : stmt =
      let sdesc =
        match s.sdesc with
        | Let (n, ann, e) | Let_const (n, ann, e) ->
            Let (n, Option.map (subst_ty subst) ann, subst_expr subst e)
        | Place_assign (p, op, v) ->
            Place_assign (subst_expr subst p, op, subst_expr subst v)
        | Return v -> Return (Option.map (subst_expr subst) v)
        | Expr_stmt e -> Expr_stmt (subst_expr subst e)
        | Defer e -> Defer (subst_expr subst e)
        | Block_stmt b -> Block_stmt (subst_block subst b)
        | Arena_block b -> Arena_block (subst_block subst b)
        | While (c, b) -> While (subst_expr subst c, subst_block subst b)
        | For (n, lo, hi, b) ->
            For (n, subst_expr subst lo, subst_expr subst hi, subst_block subst b)
        | other -> other
      in
      { s with sdesc }
    in
    let clones = ref [] in
    let clone_for (f : func_decl) subst span =
      let missing =
        List.filter (fun t -> not (List.mem_assoc t subst)) f.ftparams
      in
      if missing <> [] then
        err span
          (Printf.sprintf
             "cannot infer type argument(s) %s for generic async fn '%s' \
              (write %s::<T>(...))"
             (String.concat ", " missing) f.fname f.fname);
      let name =
        f.fname ^ "__bt_"
        ^ String.concat "_"
            (List.map
               (fun t -> ty_mangle (List.assoc t subst))
               f.ftparams)
      in
      if not (List.exists (fun (c : func_decl) -> c.fname = name) !clones)
      then
        clones :=
          { f with
            fname = name;
            ftparams = [];
            params =
              List.map
                (fun p -> { p with pty = subst_ty subst p.pty })
                f.params;
            ret_ty = subst_ty subst f.ret_ty;
            body = subst_block subst f.body }
          :: !clones;
      name
    in
    let infer_arg env (e : expr) : ty option =
      match e.edesc with
      | Int_lit (_, Some p) -> Some (Prim p)
      | Int_lit _ -> Some i64_ty
      | Bool_lit _ -> Some bool_ty
      | Float_lit (_, suf) ->
          Some (Prim (Option.value suf ~default:Sa_types.F64))
      | Ident n -> List.assoc_opt n env
      | Cast (_, ty) -> Some ty
      | Struct_lit (n, _, _) -> Some (Struct_ty n)
      | _ -> None
    in
    (* Rewrite calls in one function body; [env] maps locals
       to annotated types for inference. *)
    let rec rw_calls env (e : expr) : expr =
      let go = rw_calls env in
      let edesc =
        match e.edesc with
        | Call (name, args) -> (
            match List.find_opt (fun (f : func_decl) -> f.fname = name) generics with
            | Some f ->
                let subst =
                  List.filter_map
                    (fun ((p : param), a) ->
                       match p.pty with
                       | Ty_var t -> (
                           match infer_arg env a with
                           | Some ty -> Some (t, ty)
                           | None -> None)
                       | _ -> None)
                    (List.combine f.params args)
                in
                Call (clone_for f subst e.espan, List.map go args)
            | None -> Call (name, List.map go args))
        | Generic_call (name, targs, args) -> (
            match List.find_opt (fun (f : func_decl) -> f.fname = name) generics with
            | Some f ->
                if List.length targs <> List.length f.ftparams then
                  err e.espan
                    (Printf.sprintf
                       "generic async fn '%s' takes %d type argument(s)"
                       name (List.length f.ftparams));
                Call
                  ( clone_for f (List.combine f.ftparams targs) e.espan,
                    List.map go args )
            | None -> Generic_call (name, targs, List.map go args))
        | Method_call (r, m, args) -> Method_call (go r, m, List.map go args)
        | Assoc_call (t, m, args) -> Assoc_call (t, m, List.map go args)
        | Binary (op, a, b) -> Binary (op, go a, go b)
        | Unary (op, a) -> Unary (op, go a)
        | Await a -> Await (go a)
        | Ref a -> Ref (go a)
        | Ref_mut a -> Ref_mut (go a)
        | Borrow a -> Borrow (go a)
        | Deref a -> Deref (go a)
        | Try a -> Try (go a)
        | Cast (a, ty) -> Cast (go a, ty)
        | Field (a, f) -> Field (go a, f)
        | Index (a, i) -> Index (go a, go i)
        | Array_lit es -> Array_lit (List.map go es)
        | Array_repeat (a, n) -> Array_repeat (go a, n)
        | Struct_lit (n, fs, u) ->
            Struct_lit (n, List.map (fun (f, x) -> (f, go x)) fs, Option.map go u)
        | Generic_struct_lit (n, targs, fs, u) ->
            Generic_struct_lit
              (n, targs, List.map (fun (f, x) -> (f, go x)) fs, Option.map go u)
        | Enum_lit (n, v, fs) ->
            Enum_lit (n, v, List.map (fun (f, x) -> (f, go x)) fs)
        | Generic_enum_lit (n, targs, v, fs) ->
            Generic_enum_lit
              (n, targs, v, List.map (fun (f, x) -> (f, go x)) fs)
        | If_expr (c, t, el) ->
            If_expr (go c, rw_block_calls env t, Option.map (rw_block_calls env) el)
        | Match_expr (scrut, arms) ->
            Match_expr
              ( go scrut,
                List.map
                  (fun (arm : match_arm) ->
                     { arm with
                       guard = Option.map go arm.guard;
                       body = rw_block_calls env arm.body })
                  arms )
        | Switch_expr (scrut, cases) ->
            Switch_expr
              ( go scrut,
                List.map
                  (fun c -> { c with sbody = rw_block_calls env c.sbody })
                  cases )
        | Closure (ps, _cret, body) -> Closure (ps, _cret, go body)
        | Apply (f, args) -> Apply (go f, List.map go args)
        | Some_ctor a -> Some_ctor (go a)
        | Ok_ctor a -> Ok_ctor (go a)
        | Err_ctor a -> Err_ctor (go a)
        | other -> other
      in
      { e with edesc }
    and rw_block_calls env (b : block) : block =
      let env = ref env in
      let stmts =
        List.map
          (fun (s : stmt) ->
             let sdesc =
               match s.sdesc with
               | Let (n, ann, e) | Let_const (n, ann, e) ->
                   let e' = rw_calls !env e in
                   (match ann with
                    | Some ty -> env := (n, ty) :: !env
                    | None -> ());
                   Let (n, ann, e')
               | Place_assign (p, op, v) ->
                   Place_assign (rw_calls !env p, op, rw_calls !env v)
               | Return v -> Return (Option.map (rw_calls !env) v)
               | Expr_stmt e -> Expr_stmt (rw_calls !env e)
               | Defer e -> Defer (rw_calls !env e)
               | Block_stmt b -> Block_stmt (rw_block_calls !env b)
               | Arena_block b -> Arena_block (rw_block_calls !env b)
               | While (c, b) -> While (rw_calls !env c, rw_block_calls !env b)
               | For (n, lo, hi, b) ->
                   For
                     ( n, rw_calls !env lo, rw_calls !env hi,
                       rw_block_calls ((n, i64_ty) :: !env) b )
               | other -> other
             in
             { s with sdesc })
          b.stmts
      in
      { stmts; tail = Option.map (rw_calls !env) b.tail }
    in
    let rw_func (f : func_decl) =
      let env = List.map (fun (p : param) -> (p.pname, p.pty)) f.params in
      { f with body = rw_block_calls env f.body }
    in
    (* Iterate: clones may call other generic async fns. *)
    let decls = ref prog.decls in
    for _round = 1 to 8 do
      let before = List.length !clones in
      decls :=
        List.filter_map
          (function
            | Func f
              when f.is_async && f.ftparams <> []
                   && List.exists
                        (fun (g : func_decl) -> g.fname = f.fname)
                        generics ->
                None
            | Func f -> Some (Func (rw_func f))
            | Impl im ->
                Some
                  (Impl
                     { im with
                       imethods =
                         List.map (fun (m, hs) -> (rw_func m, hs)) im.imethods })
            | Test t -> Some (Test { t with tbody = rw_block_calls [] t.tbody })
            | other -> Some other)
          !decls;
      let new_clones =
        List.filter
          (fun (c : func_decl) ->
             not
               (List.exists
                  (function Func f -> f.fname = c.fname | _ -> false)
                  !decls))
          !clones
      in
      decls := !decls @ List.map (fun c -> Func c) new_clones;
      if List.length !clones = before && new_clones = [] then ()
    done;
    { decls = !decls }
  end

(* face4 runtime: generated SLA source parsed once per
   program that uses go/Chan/select.  The state block is
   an [Rc] allocation whose raw base is the channel
   handle; every access casts the handle back and forgets
   the cast binding so the count never moves. *)
let go_chan_runtime_src =
  {|
struct __SlaChanState {
    cap: u64, len: u64, head: u64, tail: u64,
    closed: u64, alive: u64, reserved: u64, recv_wait: u64,
    mutex: i64, buf: Vec<u64>
}
struct __SlaChanWords { w0: u64, w1: u64, closed: bool, ready: bool }
struct __SlaGoTask {
    thr: i64, done: u64, joined: u64, supervised: u64,
    trap_code: i64, trap_msg: String, consumed: u64
}

fn __sla_chan_make(cap: u64) -> u64 {
    let h: i64 = 0;
    let rc = sa_sync_mutex_new(&h);
    if rc != 0 { panic(9401); };
    let buf: Vec<u64> = Vec::new();
    let slots: u64 = if cap == 0 { 2 } else { cap * 2 };
    let i = 0 as u64;
    while i < slots {
        buf.push(0);
        i = i + 1;
    }
    let st = Rc::new(__SlaChanState {
        cap: cap, len: 0, head: 0, tail: 0, closed: 0,
        alive: 1, reserved: 0, recv_wait: 0, mutex: h,
        buf: buf
    });
    return Rc::into_raw(st) as u64;
}

fn __sla_chan_try_send(ch: u64, w0: u64, w1: u64) -> u64 {
    let st: Rc<__SlaChanState> = ch as Rc<__SlaChanState>;
    if (*st).alive == 0 { panic(9402); };
    sa_sync_mutex_lock((*st).mutex);
    if (*st).closed != 0 {
        sa_sync_mutex_unlock((*st).mutex);
        __sla_trap_or_panic(1, format("send on closed channel"));
    };
    let room: bool = false;
    if (*st).cap == 0 {
        if (*st).len == 0 && (*st).reserved == 0 && (*st).recv_wait > 0 {
            room = true;
        };
    } else if (*st).len < (*st).cap {
        room = true;
    };
    if !room {
        sa_sync_mutex_unlock((*st).mutex);
        mem::forget(st);
        return 0;
    };
    let eff = if (*st).cap == 0 { 1 } else { (*st).cap };
    let idx = ((*st).tail % eff) * 2;
    (*st).buf[idx] = w0;
    (*st).buf[idx + 1] = w1;
    (*st).tail = (*st).tail + 1;
    (*st).len = (*st).len + 1;
    if (*st).cap == 0 { (*st).reserved = 1; };
    sa_sync_mutex_unlock((*st).mutex);
    mem::forget(st);
    return 1;
}

fn __sla_chan_send_words(ch: u64, w0: u64, w1: u64) {
    let st: Rc<__SlaChanState> = ch as Rc<__SlaChanState>;
    let cap = (*st).cap;
    mem::forget(st);
    if cap != 0 {
        while __sla_chan_try_send(ch, w0, w1) == 0 {
            sa_task_sleep_ns(100000);
        }
        return;
    };
    // Rendezvous: reserve the single slot, put, then wait
    // until a receiver takes it.
    let put: bool = false;
    while !put {
        let s2: Rc<__SlaChanState> = ch as Rc<__SlaChanState>;
        sa_sync_mutex_lock((*s2).mutex);
        if (*s2).closed != 0 {
            sa_sync_mutex_unlock((*s2).mutex);
            __sla_trap_or_panic(1, format("send on closed channel"));
        };
        if (*s2).len == 0 && (*s2).reserved == 0 {
            let idx = ((*s2).tail % 1) * 2;
            (*s2).buf[idx] = w0;
            (*s2).buf[idx + 1] = w1;
            (*s2).tail = (*s2).tail + 1;
            (*s2).len = 1;
            (*s2).reserved = 1;
            put = true;
        };
        sa_sync_mutex_unlock((*s2).mutex);
        mem::forget(s2);
        if !put { sa_task_sleep_ns(100000); };
    }
    let taken: bool = false;
    while !taken {
        let s3: Rc<__SlaChanState> = ch as Rc<__SlaChanState>;
        sa_sync_mutex_lock((*s3).mutex);
        if (*s3).len == 0 {
            (*s3).reserved = 0;
            taken = true;
        };
        sa_sync_mutex_unlock((*s3).mutex);
        mem::forget(s3);
        if !taken { sa_task_sleep_ns(100000); };
    }
}

fn __sla_chan_rendezvous_ack(ch: u64) {
    let taken: bool = false;
    while !taken {
        let chc: u64 = ch;
        let s2: Rc<__SlaChanState> = chc as Rc<__SlaChanState>;
        if (*s2).cap != 0 {
            mem::forget(s2);
            return;
        };
        sa_sync_mutex_lock((*s2).mutex);
        if (*s2).len == 0 {
            (*s2).reserved = 0;
            taken = true;
        };
        sa_sync_mutex_unlock((*s2).mutex);
        mem::forget(s2);
        if !taken { sa_task_sleep_ns(100000); };
    }
}

fn __sla_chan_try_recv(ch: u64) -> __SlaChanWords {
    let st: Rc<__SlaChanState> = ch as Rc<__SlaChanState>;
    if (*st).alive == 0 { panic(9402); };
    sa_sync_mutex_lock((*st).mutex);
    if (*st).len > 0 {
        let eff = if (*st).cap == 0 { 1 } else { (*st).cap };
        let idx = ((*st).head % eff) * 2;
        let w0 = (*st).buf[idx];
        let w1 = (*st).buf[idx + 1];
        (*st).head = (*st).head + 1;
        (*st).len = (*st).len - 1;
        sa_sync_mutex_unlock((*st).mutex);
        mem::forget(st);
        return __SlaChanWords { w0: w0, w1: w1, closed: false, ready: true };
    };
    let closed = (*st).closed != 0;
    sa_sync_mutex_unlock((*st).mutex);
    mem::forget(st);
    return __SlaChanWords { w0: 0, w1: 0, closed: closed, ready: closed };
}

fn __sla_chan_recv_words(ch: u64) -> __SlaChanWords {
    let st: Rc<__SlaChanState> = ch as Rc<__SlaChanState>;
    sa_sync_mutex_lock((*st).mutex);
    (*st).recv_wait = (*st).recv_wait + 1;
    sa_sync_mutex_unlock((*st).mutex);
    mem::forget(st);
    let out = __SlaChanWords { w0: 0, w1: 0, closed: false, ready: false };
    let done: bool = false;
    while !done {
        let w = __sla_chan_try_recv(ch);
        if w.ready {
            out = w;
            done = true;
        } else {
            sa_task_sleep_ns(100000);
        };
    }
    let s2: Rc<__SlaChanState> = ch as Rc<__SlaChanState>;
    sa_sync_mutex_lock((*s2).mutex);
    (*s2).recv_wait = (*s2).recv_wait - 1;
    sa_sync_mutex_unlock((*s2).mutex);
    mem::forget(s2);
    return out;
}

fn __sla_chan_close(ch: u64) {
    let st: Rc<__SlaChanState> = ch as Rc<__SlaChanState>;
    if (*st).alive == 0 { panic(9402); };
    sa_sync_mutex_lock((*st).mutex);
    if (*st).closed != 0 {
        sa_sync_mutex_unlock((*st).mutex);
        __sla_trap_or_panic(4, format("close of closed channel"));
    };
    (*st).closed = 1;
    sa_sync_mutex_unlock((*st).mutex);
    mem::forget(st);
}

fn __sla_chan_close_quiet(ch: u64) {
    let st: Rc<__SlaChanState> = ch as Rc<__SlaChanState>;
    sa_sync_mutex_lock((*st).mutex);
    (*st).closed = 1;
    sa_sync_mutex_unlock((*st).mutex);
    mem::forget(st);
}

fn __sla_chan_destroy(ch: u64) {
    let st: Rc<__SlaChanState> = ch as Rc<__SlaChanState>;
    sa_sync_mutex_lock((*st).mutex);
    if (*st).alive == 0 {
        sa_sync_mutex_unlock((*st).mutex);
        panic(9402);
    };
    (*st).alive = 0;
    sa_sync_mutex_unlock((*st).mutex);
    mem::forget(st);
}

fn __sla_chan_len(ch: u64) -> u64 {
    let st: Rc<__SlaChanState> = ch as Rc<__SlaChanState>;
    sa_sync_mutex_lock((*st).mutex);
    let n = (*st).len;
    sa_sync_mutex_unlock((*st).mutex);
    mem::forget(st);
    return n;
}

fn __sla_chan_cap(ch: u64) -> u64 {
    let st: Rc<__SlaChanState> = ch as Rc<__SlaChanState>;
    let n = (*st).cap;
    mem::forget(st);
    return n;
}

fn __sla_go_task_new(supervised: u64) -> u64 {
    let t = Rc::new(__SlaGoTask {
        thr: 0, done: 0, joined: 0, supervised: supervised,
        trap_code: 0, trap_msg: format(""), consumed: 0
    });
    return Rc::into_raw(t) as u64;
}

// Z2 supervised trap: the armed task handle lives in TLS.
// A supervised entry arms its own task, a plain entry arms
// 0 (so a plain worker spawned from a supervised one does
// not inherit the sink), and the previous value is
// restored on clean exit for nested spawns.
fn __sla_go_trap_arm(h: u64) -> u64 {
    let prev = sa_thr_tls_get() as u64;
    sa_thr_tls_set(h as i64);
    return prev;
}

fn __sla_go_trap_disarm(prev: u64) {
    sa_thr_tls_set(prev as i64);
}

// Record a trap in the armed supervised task and exit the
// thread (skipping drops exactly as a panic would, so no
// owned value is released twice); with no task armed this
// is the ordinary panic: message printed, panic(code).
fn __sla_trap_or_panic(code: i64, msg: String) -> i32 {
    let h = sa_thr_tls_get() as u64;
    if h != 0 {
        let t: Rc<__SlaGoTask> = h as Rc<__SlaGoTask>;
        (*t).trap_code = code;
        if len(msg) > 0 {
            (*t).trap_msg = msg;
        } else if code == 1 {
            (*t).trap_msg = format("send on closed channel");
        } else if code == 4 {
            (*t).trap_msg = format("close of closed channel");
        } else {
            (*t).trap_msg = format("panic");
        };
        (*t).done = 1;
        mem::forget(t);
        sa_thr_tls_set(0);
        sa_thr_exit(0);
        return 0;
    };
    if len(msg) > 0 {
        println("{}", msg);
    };
    panic(code);
    return 0;
}

fn __sla_go_trap_info(h: u64, code: &mut i32, msg_ptr: &mut ptr,
                      msg_len: &mut u64) -> i32 {
    let t: Rc<__SlaGoTask> = h as Rc<__SlaGoTask>;
    if (*t).done == 0 || (*t).trap_code == 0 || (*t).consumed != 0 {
        mem::forget(t);
        return -1;
    };
    (*t).consumed = 1;
    *code = (*t).trap_code as i32;
    *msg_ptr = (*t).trap_msg as ptr;
    *msg_len = len((*t).trap_msg) as u64;
    mem::forget(t);
    return 0;
}

fn __sla_go_task_set_thr(h: u64, thr: i64) {
    let t: Rc<__SlaGoTask> = h as Rc<__SlaGoTask>;
    (*t).thr = thr;
    mem::forget(t);
}

fn __sla_go_done(h: u64) {
    let t: Rc<__SlaGoTask> = h as Rc<__SlaGoTask>;
    (*t).done = 1;
    mem::forget(t);
}

fn __sla_go_join(h: u64) -> i32 {
    // Held trap: joining a trapped supervised task reports
    // 100 every time until trap_info consumes it (and the
    // trap code stays readable by monitor after that).
    let t: Rc<__SlaGoTask> = h as Rc<__SlaGoTask>;
    if (*t).joined != 0 {
        let trapped = (*t).trap_code != 0;
        mem::forget(t);
        if trapped { return 100; };
        return 0;
    };
    (*t).joined = 1;
    let thr = (*t).thr;
    mem::forget(t);
    if thr != 0 {
        let r = __bt_thr_join(thr);
        if r == 999999 { panic(9403); };
    };
    let t2: Rc<__SlaGoTask> = h as Rc<__SlaGoTask>;
    let trapped = (*t2).trap_code != 0;
    mem::forget(t2);
    if trapped { return 100; };
    return 0;
}

fn __sla_monitor_worker(h: u64, ch: u64) {
    let done: bool = false;
    while !done {
        let t: Rc<__SlaGoTask> = h as Rc<__SlaGoTask>;
        if (*t).done != 0 { done = true; };
        mem::forget(t);
        if !done { sa_task_sleep_ns(100000); };
    }
    let t: Rc<__SlaGoTask> = h as Rc<__SlaGoTask>;
    let code = (*t).trap_code as u64;
    mem::forget(t);
    __sla_chan_send_words(ch, h, code);
}
|}

(* slabob r8a generated std io/fs runtime (native SLA,
   parsed and spliced like [go_chan_runtime_src]; the fd/open
   externs are declared in [transform_program]).  ErrorKind
   discriminants follow the Rust std variant order; [kind]
   in [__SlaIoError] is that discriminant, [code] the raw
   errno (0 for library errors: WriteZero, InvalidInput
   from an embedded NUL, InvalidData). *)
let io_runtime_src =
  {|
struct __SlaIoError { code: i32, kind: i32 }
enum __SlaIoErrorKind {
    NotFound, PermissionDenied, ConnectionRefused,
    ConnectionReset, HostUnreachable, NetworkUnreachable,
    ConnectionAborted, NotConnected, AddrInUse,
    AddrNotAvailable, NetworkDown, BrokenPipe, AlreadyExists,
    WouldBlock, NotADirectory, IsADirectory, DirectoryNotEmpty,
    ReadOnlyFilesystem, FilesystemLoop, StaleNetworkFileHandle,
    InvalidInput, InvalidData, TimedOut, WriteZero, StorageFull,
    NotSeekable, QuotaExceeded, FileTooLarge, ResourceBusy,
    ExecutableFileBusy, Deadlock, CrossesDevices, TooManyLinks,
    InvalidFilename, ArgumentListTooLong, Interrupted,
    Unsupported, UnexpectedEof, OutOfMemory, Other,
    Uncategorized
}
// shardO: [File] wraps its fd in an [Rc] payload so SLA
// copy semantics share ownership and the last drop closes
// the fd (release hook in sla_lower, like the net
// handles); [into_raw_fd] disarms by storing -1.
// [OpenOptions] likewise: builder methods mutate the
// shared inner and return [self], so both the chained
// form and the Rust statement form ([opts.read(true);])
// take effect; [clone] copies the inner.
struct __SlaIoFileFd { fd: i64 }
struct __SlaIoFile { inner: Rc<__SlaIoFileFd> }
struct __SlaIoStdin { fd: i64 }
struct __SlaIoStdout { fd: i64 }
struct __SlaIoStderr { fd: i64 }
struct __SlaIoOpenOptionsInner {
    flags: u32, custom: u32, mode: u32
}
struct __SlaIoOpenOptions {
    inner: Rc<__SlaIoOpenOptionsInner>
}
enum __SlaIoSeekFrom {
    Start(u64), End(i64), Current(i64)
}
impl __SlaIoSeekFrom {
    fn debug(self) -> String {
        match self {
            __SlaIoSeekFrom::Start(n) => {
                let out: Vec<u8> = Vec::new();
                __sla_push_bytes(&mut out, "Start(".as_bytes());
                __sla_fs_push_u64(&mut out, n);
                out.push(41);
                return __sla_str_from_bytes(&out);
            },
            __SlaIoSeekFrom::End(n) => {
                let out: Vec<u8> = Vec::new();
                __sla_push_bytes(&mut out, "End(".as_bytes());
                __sla_fs_push_i64(&mut out, n);
                out.push(41);
                return __sla_str_from_bytes(&out);
            },
            __SlaIoSeekFrom::Current(n) => {
                let out: Vec<u8> = Vec::new();
                __sla_push_bytes(
                    &mut out, "Current(".as_bytes());
                __sla_fs_push_i64(&mut out, n);
                out.push(41);
                return __sla_str_from_bytes(&out);
            },
        };
        return "Start(0)";
    }
}

fn __sla_io_kind_of(code: i32) -> i32 {
    match code {
        2 => 0, 13 => 1, 1 => 1, 111 => 2, 104 => 3,
        113 => 4, 101 => 5, 103 => 6, 107 => 7, 98 => 8,
        99 => 9, 100 => 10, 32 => 11, 17 => 12, 11 => 13,
        20 => 14, 21 => 15, 39 => 16, 30 => 17, 40 => 18,
        116 => 19, 22 => 20, 110 => 22, 28 => 24, 29 => 25,
        122 => 26, 27 => 27, 16 => 28, 26 => 29, 35 => 30,
        18 => 31, 31 => 32, 36 => 33, 7 => 34, 4 => 35,
        95 => 36, 12 => 38, _ => 40,
    }
}

fn __sla_io_last_error() -> __SlaIoError {
    let c = sa_last_errno();
    return __SlaIoError { code: c, kind: __sla_io_kind_of(c) };
}

fn __sla_io_write_all(fd: i64, buf: &[u8]) -> Result<(), __SlaIoError> {
    let off: u64 = 0;
    let total = buf.len() as u64;
    while off < total {
        let rest = buf[off as usize..];
        let n = unsafe {
            sa_fd_write(fd as i32, rest.as_ptr(), total - off)
        };
        if n > 0 {
            off = off + n as u64;
        } else if n == 0 {
            return Err(__SlaIoError { code: 0, kind: 23 });
        } else {
            let e = sa_last_errno();
            if e != 4 {
                return Err(__SlaIoError {
                    code: e, kind: __sla_io_kind_of(e)
                });
            };
        };
    }
    return Ok(());
}

fn __sla_io_read_to_end(fd: i64, buf: &mut Vec<u8>) -> Result<u64, __SlaIoError> {
    let start = buf.len() as u64;
    let chunk: [u8; 8192] = [0; 8192];
    let done: bool = false;
    while !done {
        let n = unsafe {
            sa_fd_read(fd as i32, chunk.as_ptr(), 8192)
        };
        if n > 0 {
            // work-a 61: byte-push loop, not the slice
            // form of extend_from_slice, which silently
            // reads garbage today (recorded residual);
            // that made read_to_end return empty.
            let j: u64 = 0;
            while j < n as u64 {
                buf.push(chunk[j as usize]);
                j = j + 1;
            }
        } else if n == 0 {
            done = true;
        } else {
            let e = sa_last_errno();
            if e != 4 {
                return Err(__SlaIoError {
                    code: e, kind: __sla_io_kind_of(e)
                });
            };
        };
    }
    return Ok(buf.len() as u64 - start);
}

fn __sla_io_stdin() -> __SlaIoStdin {
    return __SlaIoStdin { fd: 0 };
}

fn __sla_io_stdout() -> __SlaIoStdout {
    return __SlaIoStdout { fd: 1 };
}

fn __sla_io_stderr() -> __SlaIoStderr {
    return __SlaIoStderr { fd: 2 };
}

impl __SlaIoError {
    fn debug(self) -> String {
        // shardE: [{:?}] on an io error (e.g. the Err arm
        // of env::current_dir).  Shape follows Rust
        // [Os { code, kind, message }] minus the OS
        // message text, which this runtime does not carry.
        let kind_name = match self.kind {
            0 => "NotFound",
            1 => "PermissionDenied",
            2 => "ConnectionRefused",
            3 => "ConnectionReset",
            4 => "HostUnreachable",
            5 => "NetworkUnreachable",
            6 => "ConnectionAborted",
            7 => "NotConnected",
            8 => "AddrInUse",
            9 => "AddrNotAvailable",
            10 => "NetworkDown",
            11 => "BrokenPipe",
            12 => "AlreadyExists",
            13 => "WouldBlock",
            14 => "NotADirectory",
            15 => "IsADirectory",
            16 => "DirectoryNotEmpty",
            17 => "ReadOnlyFilesystem",
            18 => "FilesystemLoop",
            19 => "StaleNetworkFileHandle",
            20 => "InvalidInput",
            21 => "InvalidData",
            22 => "TimedOut",
            23 => "WriteZero",
            24 => "StorageFull",
            25 => "NotSeekable",
            26 => "QuotaExceeded",
            27 => "FileTooLarge",
            28 => "ResourceBusy",
            29 => "ExecutableFileBusy",
            30 => "Deadlock",
            31 => "CrossesDevices",
            32 => "TooManyLinks",
            33 => "InvalidFilename",
            34 => "ArgumentListTooLong",
            35 => "Interrupted",
            36 => "Unsupported",
            37 => "UnexpectedEof",
            38 => "OutOfMemory",
            39 => "Other",
            _ => "Uncategorized",
        };
        let out: Vec<u8> = Vec::new();
        __sla_push_bytes(&mut out, "Os { code: ".as_bytes());
        let code = self.code as i64;
        if code < 0 {
            out.push(45);
            code = 0 - code;
        };
        let digits: Vec<u8> = Vec::new();
        if code == 0 {
            digits.push(48);
        };
        while code > 0 {
            digits.push((48 + (code % 10)) as u8);
            code = code / 10;
        }
        let di = digits.len() as i64 - 1;
        while di >= 0 {
            out.push(digits[di as usize]);
            di = di - 1;
        }
        __sla_push_bytes(&mut out, ", kind: ".as_bytes());
        __sla_push_bytes(&mut out, kind_name.as_bytes());
        __sla_push_bytes(&mut out, " }".as_bytes());
        return __sla_str_from_bytes(&out);
    }
    fn raw_os_error(self) -> Option<i32> {
        if self.code == 0 { return None; };
        return Some(self.code);
    }
    fn kind(self) -> __SlaIoErrorKind {
        match self.kind {
            0 => __SlaIoErrorKind::NotFound,
            1 => __SlaIoErrorKind::PermissionDenied,
            2 => __SlaIoErrorKind::ConnectionRefused,
            3 => __SlaIoErrorKind::ConnectionReset,
            4 => __SlaIoErrorKind::HostUnreachable,
            5 => __SlaIoErrorKind::NetworkUnreachable,
            6 => __SlaIoErrorKind::ConnectionAborted,
            7 => __SlaIoErrorKind::NotConnected,
            8 => __SlaIoErrorKind::AddrInUse,
            9 => __SlaIoErrorKind::AddrNotAvailable,
            10 => __SlaIoErrorKind::NetworkDown,
            11 => __SlaIoErrorKind::BrokenPipe,
            12 => __SlaIoErrorKind::AlreadyExists,
            13 => __SlaIoErrorKind::WouldBlock,
            14 => __SlaIoErrorKind::NotADirectory,
            15 => __SlaIoErrorKind::IsADirectory,
            16 => __SlaIoErrorKind::DirectoryNotEmpty,
            17 => __SlaIoErrorKind::ReadOnlyFilesystem,
            18 => __SlaIoErrorKind::FilesystemLoop,
            19 => __SlaIoErrorKind::StaleNetworkFileHandle,
            20 => __SlaIoErrorKind::InvalidInput,
            21 => __SlaIoErrorKind::InvalidData,
            22 => __SlaIoErrorKind::TimedOut,
            23 => __SlaIoErrorKind::WriteZero,
            24 => __SlaIoErrorKind::StorageFull,
            25 => __SlaIoErrorKind::NotSeekable,
            26 => __SlaIoErrorKind::QuotaExceeded,
            27 => __SlaIoErrorKind::FileTooLarge,
            28 => __SlaIoErrorKind::ResourceBusy,
            29 => __SlaIoErrorKind::ExecutableFileBusy,
            30 => __SlaIoErrorKind::Deadlock,
            31 => __SlaIoErrorKind::CrossesDevices,
            32 => __SlaIoErrorKind::TooManyLinks,
            33 => __SlaIoErrorKind::InvalidFilename,
            34 => __SlaIoErrorKind::ArgumentListTooLong,
            35 => __SlaIoErrorKind::Interrupted,
            36 => __SlaIoErrorKind::Unsupported,
            37 => __SlaIoErrorKind::UnexpectedEof,
            38 => __SlaIoErrorKind::OutOfMemory,
            39 => __SlaIoErrorKind::Other,
            _ => __SlaIoErrorKind::Uncategorized,
        }
    }
}

impl __SlaIoErrorKind {
    fn debug(self) -> String {
        match self {
            __SlaIoErrorKind::NotFound => { return "NotFound".to_string(); },
            __SlaIoErrorKind::PermissionDenied => { return "PermissionDenied".to_string(); },
            __SlaIoErrorKind::ConnectionRefused => { return "ConnectionRefused".to_string(); },
            __SlaIoErrorKind::ConnectionReset => { return "ConnectionReset".to_string(); },
            __SlaIoErrorKind::HostUnreachable => { return "HostUnreachable".to_string(); },
            __SlaIoErrorKind::NetworkUnreachable => { return "NetworkUnreachable".to_string(); },
            __SlaIoErrorKind::ConnectionAborted => { return "ConnectionAborted".to_string(); },
            __SlaIoErrorKind::NotConnected => { return "NotConnected".to_string(); },
            __SlaIoErrorKind::AddrInUse => { return "AddrInUse".to_string(); },
            __SlaIoErrorKind::AddrNotAvailable => { return "AddrNotAvailable".to_string(); },
            __SlaIoErrorKind::NetworkDown => { return "NetworkDown".to_string(); },
            __SlaIoErrorKind::BrokenPipe => { return "BrokenPipe".to_string(); },
            __SlaIoErrorKind::AlreadyExists => { return "AlreadyExists".to_string(); },
            __SlaIoErrorKind::WouldBlock => { return "WouldBlock".to_string(); },
            __SlaIoErrorKind::NotADirectory => { return "NotADirectory".to_string(); },
            __SlaIoErrorKind::IsADirectory => { return "IsADirectory".to_string(); },
            __SlaIoErrorKind::DirectoryNotEmpty => { return "DirectoryNotEmpty".to_string(); },
            __SlaIoErrorKind::ReadOnlyFilesystem => { return "ReadOnlyFilesystem".to_string(); },
            __SlaIoErrorKind::FilesystemLoop => { return "FilesystemLoop".to_string(); },
            __SlaIoErrorKind::StaleNetworkFileHandle => { return "StaleNetworkFileHandle".to_string(); },
            __SlaIoErrorKind::InvalidInput => { return "InvalidInput".to_string(); },
            __SlaIoErrorKind::InvalidData => { return "InvalidData".to_string(); },
            __SlaIoErrorKind::TimedOut => { return "TimedOut".to_string(); },
            __SlaIoErrorKind::WriteZero => { return "WriteZero".to_string(); },
            __SlaIoErrorKind::StorageFull => { return "StorageFull".to_string(); },
            __SlaIoErrorKind::NotSeekable => { return "NotSeekable".to_string(); },
            __SlaIoErrorKind::QuotaExceeded => { return "QuotaExceeded".to_string(); },
            __SlaIoErrorKind::FileTooLarge => { return "FileTooLarge".to_string(); },
            __SlaIoErrorKind::ResourceBusy => { return "ResourceBusy".to_string(); },
            __SlaIoErrorKind::ExecutableFileBusy => { return "ExecutableFileBusy".to_string(); },
            __SlaIoErrorKind::Deadlock => { return "Deadlock".to_string(); },
            __SlaIoErrorKind::CrossesDevices => { return "CrossesDevices".to_string(); },
            __SlaIoErrorKind::TooManyLinks => { return "TooManyLinks".to_string(); },
            __SlaIoErrorKind::InvalidFilename => { return "InvalidFilename".to_string(); },
            __SlaIoErrorKind::ArgumentListTooLong => { return "ArgumentListTooLong".to_string(); },
            __SlaIoErrorKind::Interrupted => { return "Interrupted".to_string(); },
            __SlaIoErrorKind::Unsupported => { return "Unsupported".to_string(); },
            __SlaIoErrorKind::UnexpectedEof => { return "UnexpectedEof".to_string(); },
            __SlaIoErrorKind::OutOfMemory => { return "OutOfMemory".to_string(); },
            __SlaIoErrorKind::Other => { return "Other".to_string(); },
            __SlaIoErrorKind::Uncategorized => { return "Uncategorized".to_string(); },
        };
        return "Other".to_string();
    }
}

impl __SlaIoFile {
    fn open(path: &str) -> Result<__SlaIoFile, __SlaIoError> {
        return __SlaIoOpenOptions::new().read(true).open(path);
    }
    fn create(path: &str) -> Result<__SlaIoFile, __SlaIoError> {
        return __SlaIoOpenOptions::new().write(true)
            .create(true).truncate(true).open(path);
    }
    fn options() -> __SlaIoOpenOptions {
        return __SlaIoOpenOptions::new();
    }
    fn from_raw_fd(fd: i32) -> __SlaIoFile {
        return __SlaIoFile {
            inner: Rc::new(__SlaIoFileFd { fd: fd as i64 })
        };
    }
    fn raw_fd_val(self) -> i64 {
        return (*self.inner).fd;
    }
    fn write_all(self, buf: &[u8]) -> Result<(), __SlaIoError> {
        return __sla_io_write_all(self.raw_fd_val(), buf);
    }
    fn write(self, buf: &[u8]) -> Result<u64, __SlaIoError> {
        if buf.len() == 0 {
            return Ok(0);
        };
        let n = sa_fd_write(
            self.raw_fd_val() as i32, buf.as_ptr(),
            buf.len() as u64);
        if n < 0 {
            return Err(__sla_io_last_error());
        };
        return Ok(n as u64);
    }
    fn read(self, buf: &mut [u8]) -> Result<u64, __SlaIoError> {
        if buf.len() == 0 {
            return Ok(0);
        };
        let n = sa_fd_read(
            self.raw_fd_val() as i32, buf.as_ptr(),
            buf.len() as u64);
        if n < 0 {
            return Err(__sla_io_last_error());
        };
        return Ok(n as u64);
    }
    fn read_exact(
        self, buf: &mut [u8]
    ) -> Result<(), __SlaIoError> {
        let off: u64 = 0;
        let total = buf.len() as u64;
        while off < total {
            let rest = buf[off as usize..];
            match self.read(&mut rest) {
                Ok(0) => {
                    return Err(__SlaIoError {
                        code: 0, kind: 37
                    });
                },
                Ok(n) => {
                    off = off + n;
                },
                Err(e) => {
                    if e.kind != 35 {
                        return Err(e);
                    };
                },
            };
        }
        return Ok(());
    }
    fn read_to_end(self, buf: &mut Vec<u8>) -> Result<u64, __SlaIoError> {
        return __sla_io_read_to_end(self.raw_fd_val(), buf);
    }
    fn read_to_string(
        self, buf: &mut String
    ) -> Result<u64, __SlaIoError> {
        let bytes: Vec<u8> = Vec::new();
        match self.read_to_end(&mut bytes) {
            Ok(n) => {
                match __sla_from_utf8(&bytes) {
                    Ok(s) => {
                        buf.push_str(s.as_str());
                        return Ok(n);
                    },
                    Err(_) => {
                        return Err(__SlaIoError {
                            code: 0, kind: 21
                        });
                    },
                };
            },
            Err(e) => {
                return Err(e);
            },
        };
        return Err(__SlaIoError { code: 0, kind: 21 });
    }
    fn flush(self) -> Result<(), __SlaIoError> {
        return Ok(());
    }
    fn sync_all(self) -> Result<(), __SlaIoError> {
        let fd = self.raw_fd_val();
        if fd < 0 {
            return Err(__SlaIoError { code: 9, kind: 39 });
        };
        return __sla_fs_status(
            sa_fs_file_sync((fd + 1000000) as u64));
    }
    fn sync_data(self) -> Result<(), __SlaIoError> {
        let fd = self.raw_fd_val();
        if fd < 0 {
            return Err(__SlaIoError { code: 9, kind: 39 });
        };
        return __sla_fs_status(
            sa_fs_file_sync_data((fd + 1000000) as u64));
    }
    fn set_len(self, n: u64) -> Result<(), __SlaIoError> {
        let fd = self.raw_fd_val();
        if fd < 0 {
            return Err(__SlaIoError { code: 9, kind: 39 });
        };
        return __sla_fs_status(sa_fs_file_truncate(
            (fd + 1000000) as u64, n));
    }
    fn seek(
        self, pos: __SlaIoSeekFrom
    ) -> Result<u64, __SlaIoError> {
        let fd = self.raw_fd_val();
        if fd < 0 {
            return Err(__SlaIoError { code: 9, kind: 39 });
        };
        let whence: u32 = 0;
        let off: i64 = 0;
        match pos {
            __SlaIoSeekFrom::Start(n) => {
                whence = 0;
                off = n as i64;
            },
            __SlaIoSeekFrom::Current(n) => {
                whence = 1;
                off = n;
            },
            __SlaIoSeekFrom::End(n) => {
                whence = 2;
                off = n;
            },
        };
        let out: u64 = 0;
        let rc = sa_std_fs_file_seek(
            (fd + 1000000) as u64, whence, off, &out);
        if rc != 0 {
            return Err(__sla_io_last_error());
        };
        return Ok(out);
    }
    fn stream_position(self) -> Result<u64, __SlaIoError> {
        return self.seek(__SlaIoSeekFrom::Current(0));
    }
    fn rewind(self) -> Result<(), __SlaIoError> {
        match self.seek(__SlaIoSeekFrom::Start(0)) {
            Ok(_) => { return Ok(()); },
            Err(e) => { return Err(e); },
        };
        return Ok(());
    }
    fn metadata(
        self
    ) -> Result<__SlaFsMetadata, __SlaIoError> {
        let fd = self.raw_fd_val();
        if fd < 0 {
            return Err(__SlaIoError { code: 9, kind: 39 });
        };
        let buf: [u8; 144] = [0; 144];
        let rc = unsafe { sa_fstat(fd as i32, buf.as_ptr()) };
        if rc != 0 {
            return Err(__sla_io_last_error());
        };
        // x86-64 struct stat layout (measured: mode at
        // 24, size at 48, ino at 8).
        let mode = buf[24] as u32
            | ((buf[25] as u32) << 8)
            | ((buf[26] as u32) << 16)
            | ((buf[27] as u32) << 24);
        let kind: u32 = 0;
        match mode & 61440 {
            32768 => { kind = 1; },
            16384 => { kind = 2; },
            40960 => { kind = 3; },
            24576 => { kind = 4; },
            8192 => { kind = 5; },
            4096 => { kind = 6; },
            49152 => { kind = 7; },
            _ => { kind = 0; },
        };
        return Ok(__SlaFsMetadata {
            kind: kind,
            mode: mode,
            len: __sla_fs_stat_u64(&buf, 48),
            ino: __sla_fs_stat_u64(&buf, 8),
            nlink: __sla_fs_stat_u64(&buf, 16),
            uid: buf[28] as u32 | ((buf[29] as u32) << 8)
                | ((buf[30] as u32) << 16)
                | ((buf[31] as u32) << 24),
            gid: buf[32] as u32 | ((buf[33] as u32) << 8)
                | ((buf[34] as u32) << 16)
                | ((buf[35] as u32) << 24),
            dev: __sla_fs_stat_u64(&buf, 0),
            rdev: __sla_fs_stat_u64(&buf, 40),
            blksize: __sla_fs_stat_u64(&buf, 56),
            blocks: __sla_fs_stat_u64(&buf, 64),
            atime: __sla_fs_stat_u64(&buf, 72) as i64,
            atime_nsec: __sla_fs_stat_u64(&buf, 80) as i64,
            mtime: __sla_fs_stat_u64(&buf, 88) as i64,
            mtime_nsec: __sla_fs_stat_u64(&buf, 96) as i64,
            ctime: __sla_fs_stat_u64(&buf, 104) as i64,
            ctime_nsec: __sla_fs_stat_u64(&buf, 112) as i64,
            btime_ms: 0
        });
    }
    fn try_clone(self) -> Result<__SlaIoFile, __SlaIoError> {
        let fd = self.raw_fd_val();
        if fd < 0 {
            return Err(__SlaIoError { code: 9, kind: 39 });
        };
        let h: u64 = 0;
        let rc = sa_std_fd_dup((fd + 1000000) as u64, &h);
        if rc != 0 {
            return Err(__sla_io_last_error());
        };
        return Ok(__SlaIoFile {
            inner: Rc::new(__SlaIoFileFd {
                fd: h as i64 - 1000000
            })
        });
    }
    fn as_raw_fd(self) -> i32 {
        return self.raw_fd_val() as i32;
    }
    fn into_raw_fd(self) -> i32 {
        let fd = (*self.inner).fd;
        (*self.inner).fd = -1;
        return fd as i32;
    }
    fn debug(self) -> String {
        let out: Vec<u8> = Vec::new();
        __sla_push_bytes(&mut out, "File { fd: ".as_bytes());
        __sla_fs_push_i64(&mut out, self.raw_fd_val());
        __sla_push_bytes(&mut out, ", .. }".as_bytes());
        return __sla_str_from_bytes(&out);
    }
}
fn __sla_fs_stat_u64(buf: &[u8], off: u64) -> u64 {
    let v: u64 = 0;
    let i: u64 = 0;
    while i < 8 {
        v = v | ((buf[(off + i) as usize] as u64) << (8 * i));
        i = i + 1;
    }
    return v;
}
fn __sla_io_file_close_fd(fd: i64) {
    if fd >= 0 {
        let rc = sa_fd_close(fd as i32);
        if rc != 0 {
            // drop-close is best-effort, like Rust Drop
        };
    };
}

impl __SlaIoStdin {
    fn read_to_end(self, buf: &mut Vec<u8>) -> Result<u64, __SlaIoError> {
        return __sla_io_read_to_end(self.fd, buf);
    }
    fn read(self, buf: &mut [u8]) -> Result<u64, __SlaIoError> {
        if buf.len() == 0 {
            return Ok(0);
        };
        let n = sa_fd_read(
            self.fd as i32, buf.as_ptr(), buf.len() as u64);
        if n < 0 {
            return Err(__sla_io_last_error());
        };
        return Ok(n as u64);
    }
    fn read_exact(
        self, buf: &mut [u8]
    ) -> Result<(), __SlaIoError> {
        let off: u64 = 0;
        let total = buf.len() as u64;
        while off < total {
            let rest = buf[off as usize..];
            match self.read(&mut rest) {
                Ok(0) => {
                    return Err(__SlaIoError {
                        code: 0, kind: 37
                    });
                },
                Ok(n) => {
                    off = off + n;
                },
                Err(e) => {
                    if e.kind != 35 {
                        return Err(e);
                    };
                },
            };
        }
        return Ok(());
    }
    fn read_to_string(
        self, buf: &mut String
    ) -> Result<u64, __SlaIoError> {
        let bytes: Vec<u8> = Vec::new();
        match self.read_to_end(&mut bytes) {
            Ok(n) => {
                match __sla_from_utf8(&bytes) {
                    Ok(s) => {
                        buf.push_str(s.as_str());
                        return Ok(n);
                    },
                    Err(_) => {
                        return Err(__SlaIoError {
                            code: 0, kind: 21
                        });
                    },
                };
            },
            Err(e) => {
                return Err(e);
            },
        };
        return Err(__SlaIoError { code: 0, kind: 21 });
    }
    fn lock(self) -> __SlaIoStdin {
        // shardJ: the modelled handle is a by-copy fd
        // struct; locking is the identity (no other
        // modelled code interleaves on the fd).
        return self;
    }
    fn as_raw_fd(self) -> i32 {
        return self.fd as i32;
    }
}

impl __SlaIoStdout {
    fn write_all(self, buf: &[u8]) -> Result<(), __SlaIoError> {
        return __sla_io_write_all(self.fd, buf);
    }
    fn write(self, buf: &[u8]) -> Result<u64, __SlaIoError> {
        if buf.len() == 0 {
            return Ok(0);
        };
        let n = sa_fd_write(
            self.fd as i32, buf.as_ptr(), buf.len() as u64);
        if n < 0 {
            return Err(__sla_io_last_error());
        };
        return Ok(n as u64);
    }
    fn flush(self) -> Result<(), __SlaIoError> {
        return Ok(());
    }
    fn lock(self) -> __SlaIoStdout {
        return self;
    }
    fn as_raw_fd(self) -> i32 {
        return self.fd as i32;
    }
}

impl __SlaIoStderr {
    fn write_all(self, buf: &[u8]) -> Result<(), __SlaIoError> {
        return __sla_io_write_all(self.fd, buf);
    }
    fn write(self, buf: &[u8]) -> Result<u64, __SlaIoError> {
        if buf.len() == 0 {
            return Ok(0);
        };
        let n = sa_fd_write(
            self.fd as i32, buf.as_ptr(), buf.len() as u64);
        if n < 0 {
            return Err(__sla_io_last_error());
        };
        return Ok(n as u64);
    }
    fn flush(self) -> Result<(), __SlaIoError> {
        return Ok(());
    }
    fn lock(self) -> __SlaIoStderr {
        return self;
    }
    fn as_raw_fd(self) -> i32 {
        return self.fd as i32;
    }
}

impl __SlaIoOpenOptions {
    fn new() -> __SlaIoOpenOptions {
        return __SlaIoOpenOptions {
            inner: Rc::new(__SlaIoOpenOptionsInner {
                flags: 0, custom: 0, mode: 438
            })
        };
    }
    fn read(self, on: bool) -> __SlaIoOpenOptions {
        if on {
            (*self.inner).flags = (*self.inner).flags | 1;
        } else {
            (*self.inner).flags =
                (*self.inner).flags & 4294967294;
        };
        return self;
    }
    fn write(self, on: bool) -> __SlaIoOpenOptions {
        if on {
            (*self.inner).flags = (*self.inner).flags | 2;
        } else {
            (*self.inner).flags =
                (*self.inner).flags & 4294967293;
        };
        return self;
    }
    fn create(self, on: bool) -> __SlaIoOpenOptions {
        if on {
            (*self.inner).flags = (*self.inner).flags | 4;
        } else {
            (*self.inner).flags =
                (*self.inner).flags & 4294967291;
        };
        return self;
    }
    fn truncate(self, on: bool) -> __SlaIoOpenOptions {
        if on {
            (*self.inner).flags = (*self.inner).flags | 8;
        } else {
            (*self.inner).flags =
                (*self.inner).flags & 4294967287;
        };
        return self;
    }
    fn append(self, on: bool) -> __SlaIoOpenOptions {
        if on {
            (*self.inner).flags = (*self.inner).flags | 16;
        } else {
            (*self.inner).flags =
                (*self.inner).flags & 4294967279;
        };
        return self;
    }
    fn create_new(self, on: bool) -> __SlaIoOpenOptions {
        if on {
            (*self.inner).flags = (*self.inner).flags | 32;
        } else {
            (*self.inner).flags =
                (*self.inner).flags & 4294967263;
        };
        return self;
    }
    fn custom_flags(self, flags: i32) -> __SlaIoOpenOptions {
        (*self.inner).custom = flags as u32;
        return self;
    }
    fn mode(self, mode: u32) -> __SlaIoOpenOptions {
        (*self.inner).mode = mode;
        return self;
    }
    fn clone(self) -> __SlaIoOpenOptions {
        return __SlaIoOpenOptions {
            inner: Rc::new(__SlaIoOpenOptionsInner {
                flags: (*self.inner).flags,
                custom: (*self.inner).custom,
                mode: (*self.inner).mode
            })
        };
    }
    fn debug(self) -> String {
        let f = (*self.inner).flags;
        let out: Vec<u8> = Vec::new();
        __sla_push_bytes(
            &mut out, "OpenOptions { read: ".as_bytes());
        __sla_fs_push_bool(&mut out, (f & 1) != 0);
        __sla_push_bytes(&mut out, ", write: ".as_bytes());
        __sla_fs_push_bool(&mut out, (f & 2) != 0);
        __sla_push_bytes(&mut out, ", append: ".as_bytes());
        __sla_fs_push_bool(&mut out, (f & 16) != 0);
        __sla_push_bytes(&mut out, ", truncate: ".as_bytes());
        __sla_fs_push_bool(&mut out, (f & 8) != 0);
        __sla_push_bytes(&mut out, ", create: ".as_bytes());
        __sla_fs_push_bool(&mut out, (f & 4) != 0);
        __sla_push_bytes(&mut out, ", create_new: ".as_bytes());
        __sla_fs_push_bool(&mut out, (f & 32) != 0);
        __sla_push_bytes(&mut out, ", mode: ".as_bytes());
        __sla_fs_push_u64(&mut out, (*self.inner).mode as u64);
        __sla_push_bytes(&mut out, ", custom: ".as_bytes());
        __sla_fs_push_u64(
            &mut out, (*self.inner).custom as u64);
        __sla_push_bytes(&mut out, " }".as_bytes());
        return __sla_str_from_bytes(&out);
    }
    fn open(self, path: &str) -> Result<__SlaIoFile, __SlaIoError> {
        return self.open_bytes(path.as_bytes());
    }
    fn open_bytes(
        self, bytes: &[u8]
    ) -> Result<__SlaIoFile, __SlaIoError> {
        match __sla_fs_check_path(bytes) {
            Ok(()) => {},
            Err(e) => return Err(e),
        };
        let flags = (*self.inner).flags;
        let custom = (*self.inner).custom;
        if (flags & 32) != 0 {
            // create_new rides its own bit so [create] and
            // [create_new] stay independent like Rust; the
            // sart surface wants create + O_EXCL custom.
            flags = (flags & 4294967263) | 4;
            custom = custom | 128;
        };
        let h: u64 = 0;
        let rc = sa_std_fs_open_options(
            bytes.as_ptr(), bytes.len() as u64,
            flags, (*self.inner).mode, custom, &h);
        if rc != 0 {
            return Err(__sla_io_last_error());
        };
        return Ok(__SlaIoFile {
            inner: Rc::new(__SlaIoFileFd {
                fd: h as i64 - 1000000
            })
        });
    }
}

// ---- shardO: modelled std::fs surface ----
// Free functions take path bytes ([&[u8]]): [rw_assoc]
// turns [&str]/[String] into [.as_bytes()] and a
// [PathBuf]/[OsString] into its byte field, so non-UTF-8
// paths survive.  The sart [sa_std_fs_metadata] handle is
// an [lstat] (measured: a symlink reports [is_symlink]
// and the target-path length), so [fs::metadata] follows
// links itself (read_link + lexical resolve, 40 hops,
// then ELOOP) and [symlink_metadata] is the raw lstat.
// [sa_fs_remove_dir_all] deletes a plain file (measured),
// where Rust errors [NotADirectory], so remove_dir_all
// recurses here over [read_dir] instead.  Status externs
// return 0 on success and a nonzero category otherwise;
// the raw errno is in [sa_last_errno] either way.
fn __sla_fs_push_u64(out: &mut Vec<u8>, v: u64) {
    if v == 0 {
        out.push(48);
        return;
    };
    let digits: Vec<u8> = Vec::new();
    let n = v;
    while n > 0 {
        digits.push((48 + (n % 10)) as u8);
        n = n / 10;
    }
    let i = digits.len() as i64 - 1;
    while i >= 0 {
        out.push(digits[i as usize]);
        i = i - 1;
    }
}
fn __sla_fs_push_i64(out: &mut Vec<u8>, v: i64) {
    if v < 0 {
        out.push(45);
        __sla_fs_push_u64(out, (0 - v) as u64);
    } else {
        __sla_fs_push_u64(out, v as u64);
    };
}
fn __sla_fs_push_bool(out: &mut Vec<u8>, v: bool) {
    if v {
        __sla_push_bytes(out, "true".as_bytes());
    } else {
        __sla_push_bytes(out, "false".as_bytes());
    };
}
fn __sla_fs_check_path(bytes: &[u8]) -> Result<(), __SlaIoError> {
    let i: u64 = 0;
    while i < bytes.len() as u64 {
        if bytes[i as usize] == 0 {
            return Err(__SlaIoError { code: 0, kind: 20 });
        };
        i = i + 1;
    }
    if bytes.len() > 4095 {
        return Err(__SlaIoError { code: 36, kind: 33 });
    };
    return Ok(());
}
fn __sla_fs_status(rc: i32) -> Result<(), __SlaIoError> {
    if rc == 0 {
        return Ok(());
    };
    return Err(__sla_io_last_error());
}
fn __sla_fs_buf_bytes(h: u64) -> Vec<u8> {
    let p = sa_fs_read_buffer_data(h);
    let n = sa_fs_read_buffer_len(h);
    let bytes: Vec<u8> = Vec::new();
    let i: u64 = 0;
    while i < n {
        bytes.push(unsafe { PTR_BYTE_AT(p, i as i64) });
        i = i + 1;
    }
    let fr = sa_fs_read_buffer_free(h);
    if fr != 0 {
        // buffer release is best-effort; the bytes are
        // already copied out
    };
    return bytes;
}
struct __SlaFsFileType { kind: u32 }
impl __SlaFsFileType {
    fn is_file(self) -> bool { return self.kind == 1; }
    fn is_dir(self) -> bool { return self.kind == 2; }
    fn is_symlink(self) -> bool { return self.kind == 3; }
    fn is_block_device(self) -> bool { return self.kind == 4; }
    fn is_char_device(self) -> bool { return self.kind == 5; }
    fn is_fifo(self) -> bool { return self.kind == 6; }
    fn is_socket(self) -> bool { return self.kind == 7; }
    fn debug(self) -> String {
        let out: Vec<u8> = Vec::new();
        __sla_push_bytes(&mut out, "FileType { is_file: ".as_bytes());
        __sla_fs_push_bool(&mut out, self.is_file());
        __sla_push_bytes(&mut out, ", is_dir: ".as_bytes());
        __sla_fs_push_bool(&mut out, self.is_dir());
        __sla_push_bytes(&mut out, ", is_symlink: ".as_bytes());
        __sla_fs_push_bool(&mut out, self.is_symlink());
        __sla_push_bytes(&mut out, ", .. }".as_bytes());
        return __sla_str_from_bytes(&out);
    }
}
struct __SlaFsPermissions { mode: u32 }
impl __SlaFsPermissions {
    fn readonly(self) -> bool {
        return (self.mode & 146) == 0;
    }
    fn set_readonly(&mut self, on: bool) {
        if on {
            self.mode = self.mode & 4294967149;
        } else {
            self.mode = self.mode | 146;
        };
    }
    fn mode(self) -> u32 { return self.mode; }
    fn set_mode(&mut self, mode: u32) { self.mode = mode; }
    fn clone(self) -> __SlaFsPermissions {
        return __SlaFsPermissions { mode: self.mode };
    }
    fn debug(self) -> String {
        let out: Vec<u8> = Vec::new();
        __sla_push_bytes(&mut out, "Permissions { mode: ".as_bytes());
        __sla_fs_push_u64(&mut out, self.mode as u64);
        __sla_push_bytes(&mut out, " }".as_bytes());
        return __sla_str_from_bytes(&out);
    }
}
struct __SlaSystemTime { secs: i64, nanos: u32 }
struct __SlaSystemTimeError { secs: i64, nanos: u32 }
impl __SlaSystemTimeError {
    fn duration(self) -> __SlaDuration {
        return __SlaDuration {
            ns: (self.secs as u64) * 1000000000
                + self.nanos as u64
        };
    }
    fn debug(self) -> String {
        let out: Vec<u8> = Vec::new();
        __sla_push_bytes(
            &mut out, "SystemTimeError(".as_bytes());
        __sla_fs_push_i64(&mut out, self.secs);
        __sla_push_bytes(&mut out, ".".as_bytes());
        __sla_fs_push_u64(&mut out, self.nanos as u64);
        __sla_push_bytes(&mut out, "s)".as_bytes());
        return __sla_str_from_bytes(&out);
    }
}
fn __sla_system_time_epoch() -> __SlaSystemTime {
    return __SlaSystemTime { secs: 0, nanos: 0 };
}
fn __sla_system_time_now() -> __SlaSystemTime {
    let ns = sa_time_unix_ns();
    return __SlaSystemTime {
        secs: ns / 1000000000,
        nanos: (ns % 1000000000) as u32
    };
}
impl __SlaSystemTime {
    fn duration_since(
        self, earlier: __SlaSystemTime
    ) -> Result<__SlaDuration, __SlaSystemTimeError> {
        let d = (self.secs - earlier.secs) * 1000000000
            + (self.nanos as i64 - earlier.nanos as i64);
        if d < 0 {
            let a = 0 - d;
            return Err(__SlaSystemTimeError {
                secs: a / 1000000000,
                nanos: (a % 1000000000) as u32
            });
        };
        return Ok(__SlaDuration { ns: d as u64 });
    }
    fn elapsed(self) -> Result<__SlaDuration, __SlaSystemTimeError> {
        return __sla_system_time_now().duration_since(self);
    }
    fn checked_add(
        self, d: __SlaDuration
    ) -> Option<__SlaSystemTime> {
        let total = self.nanos as u64 + (d.ns % 1000000000);
        return Some(__SlaSystemTime {
            secs: self.secs + (d.ns / 1000000000) as i64
                + (total / 1000000000) as i64,
            nanos: (total % 1000000000) as u32
        });
    }
    fn checked_sub(
        self, d: __SlaDuration
    ) -> Option<__SlaSystemTime> {
        let total = self.secs * 1000000000
            + self.nanos as i64 - d.ns as i64;
        if total < 0 {
            return None;
        };
        return Some(__SlaSystemTime {
            secs: total / 1000000000,
            nanos: (total % 1000000000) as u32
        });
    }
    fn clone(self) -> __SlaSystemTime {
        return __SlaSystemTime {
            secs: self.secs, nanos: self.nanos
        };
    }
    fn debug(self) -> String {
        let out: Vec<u8> = Vec::new();
        __sla_push_bytes(
            &mut out, "SystemTime { tv_sec: ".as_bytes());
        __sla_fs_push_i64(&mut out, self.secs);
        __sla_push_bytes(&mut out, ", tv_nsec: ".as_bytes());
        __sla_fs_push_u64(&mut out, self.nanos as u64);
        __sla_push_bytes(&mut out, " }".as_bytes());
        return __sla_str_from_bytes(&out);
    }
}
struct __SlaFsMetadata {
    kind: u32, mode: u32, len: u64, ino: u64, nlink: u64,
    uid: u32, gid: u32, dev: u64, rdev: u64, blksize: u64,
    blocks: u64, atime: i64, atime_nsec: i64, mtime: i64,
    mtime_nsec: i64, ctime: i64, ctime_nsec: i64,
    btime_ms: i64
}
fn __sla_fs_kind_type_bits(kind: u32) -> u32 {
    match kind {
        1 => { return 32768; },
        2 => { return 16384; },
        3 => { return 40960; },
        4 => { return 24576; },
        5 => { return 8192; },
        6 => { return 4096; },
        7 => { return 49152; },
        _ => { return 0; },
    };
    return 0;
}
fn __sla_fs_metadata_from_handle(h: u64) -> __SlaFsMetadata {
    let kind: u32 = 0;
    if sa_fs_metadata_is_file(h) != 0 {
        kind = 1;
    } else if sa_fs_metadata_is_directory(h) != 0 {
        kind = 2;
    } else if sa_fs_metadata_is_symlink(h) != 0 {
        kind = 3;
    } else if sa_fs_metadata_is_block_device(h) != 0 {
        kind = 4;
    } else if sa_fs_metadata_is_char_device(h) != 0 {
        kind = 5;
    } else if sa_fs_metadata_is_fifo(h) != 0 {
        kind = 6;
    } else if sa_fs_metadata_is_socket(h) != 0 {
        kind = 7;
    };
    // The sart mode getters report permission bits only
    // (measured 0o660 for a regular file); synthesise the
    // file-type bits Rust's st_mode carries.
    let perm = sa_fs_metadata_mode(h) & 4095;
    return __SlaFsMetadata {
        kind: kind,
        mode: __sla_fs_kind_type_bits(kind) | perm,
        len: sa_fs_metadata_len(h),
        ino: sa_fs_metadata_ino(h),
        nlink: sa_fs_metadata_nlink(h),
        uid: sa_fs_metadata_uid(h),
        gid: sa_fs_metadata_gid(h),
        dev: sa_fs_metadata_dev(h),
        rdev: sa_fs_metadata_rdev(h),
        blksize: sa_fs_metadata_blksize(h),
        blocks: sa_fs_metadata_blocks(h),
        atime: sa_fs_metadata_st_atime(h),
        atime_nsec: sa_fs_metadata_st_atime_nsec(h),
        mtime: sa_fs_metadata_st_mtime(h),
        mtime_nsec: sa_fs_metadata_st_mtime_nsec(h),
        ctime: sa_fs_metadata_st_ctime(h),
        ctime_nsec: sa_fs_metadata_st_ctime_nsec(h),
        btime_ms: sa_fs_metadata_created_ms(h)
    };
}
fn __sla_fs_lstat_bytes(
    bytes: &[u8]
) -> Result<__SlaFsMetadata, __SlaIoError> {
    match __sla_fs_check_path(bytes) {
        Ok(()) => {},
        Err(e) => return Err(e),
    };
    let h: u64 = 0;
    let rc = sa_std_fs_metadata(
        bytes.as_ptr(), bytes.len() as u64, &h);
    if rc != 0 {
        return Err(__sla_io_last_error());
    };
    let m = __sla_fs_metadata_from_handle(h);
    let fr = sa_std_fs_metadata_free(h);
    if fr != 0 {
        // best-effort release, values already copied out
    };
    return Ok(m);
}
fn __sla_fs_parent_bytes(bytes: &[u8]) -> Vec<u8> {
    let n = bytes.len() as u64;
    let end = n;
    while end > 1 && bytes[(end - 1) as usize] == 47 {
        end = end - 1;
    }
    let i = end;
    while i > 0 && bytes[(i - 1) as usize] != 47 {
        i = i - 1;
    }
    if i == 0 {
        return __sla_bytes_of_str(".");
    };
    if i == 1 {
        return __sla_bytes_of_str("/");
    };
    let out: Vec<u8> = Vec::new();
    let j: u64 = 0;
    while j < i - 1 {
        out.push(bytes[j as usize]);
        j = j + 1;
    }
    return out;
}
fn __sla_fs_join_bytes(dir: &[u8], name: &[u8]) -> Vec<u8> {
    if name.len() > 0 && name[0] == 47 {
        let out: Vec<u8> = Vec::new();
        __sla_push_bytes(&mut out, name);
        return out;
    };
    let out: Vec<u8> = Vec::new();
    __sla_push_bytes(&mut out, dir);
    if dir.len() == 0
        || dir[(dir.len() as u64 - 1) as usize] != 47 {
        out.push(47);
    };
    __sla_push_bytes(&mut out, name);
    return out;
}
fn __sla_fs_read_link_bytes(
    bytes: &[u8]
) -> Result<__SlaPathBuf, __SlaIoError> {
    match __sla_fs_check_path(bytes) {
        Ok(()) => {},
        Err(e) => return Err(e),
    };
    let h: u64 = 0;
    let rc = sa_std_fs_read_link(
        bytes.as_ptr(), bytes.len() as u64, &h);
    if rc != 0 {
        return Err(__sla_io_last_error());
    };
    return Ok(__SlaPathBuf { bytes: __sla_fs_buf_bytes(h) });
}
fn __sla_fs_stat_bytes(
    bytes: &[u8]
) -> Result<__SlaFsMetadata, __SlaIoError> {
    let cur: Vec<u8> = Vec::new();
    __sla_push_bytes(&mut cur, bytes);
    let hops: u64 = 0;
    while hops <= 40 {
        let m = match __sla_fs_lstat_bytes(&cur) {
            Ok(m) => m,
            Err(e) => return Err(e),
        };
        if m.kind != 3 {
            return Ok(m);
        };
        let target = match __sla_fs_read_link_bytes(&cur) {
            Ok(t) => t,
            Err(e) => return Err(e),
        };
        let parent = __sla_fs_parent_bytes(&cur);
        cur = __sla_fs_join_bytes(&parent, &target.bytes);
        hops = hops + 1;
    }
    return Err(__SlaIoError { code: 40, kind: 18 });
}
impl __SlaFsMetadata {
    fn len(self) -> u64 { return self.len; }
    fn is_file(self) -> bool { return self.kind == 1; }
    fn is_dir(self) -> bool { return self.kind == 2; }
    fn is_symlink(self) -> bool { return self.kind == 3; }
    fn file_type(self) -> __SlaFsFileType {
        return __SlaFsFileType { kind: self.kind };
    }
    fn permissions(self) -> __SlaFsPermissions {
        return __SlaFsPermissions { mode: self.mode };
    }
    fn modified(
        self
    ) -> Result<__SlaSystemTime, __SlaIoError> {
        return Ok(__SlaSystemTime {
            secs: self.mtime,
            nanos: self.mtime_nsec as u32
        });
    }
    fn accessed(
        self
    ) -> Result<__SlaSystemTime, __SlaIoError> {
        return Ok(__SlaSystemTime {
            secs: self.atime,
            nanos: self.atime_nsec as u32
        });
    }
    fn created(
        self
    ) -> Result<__SlaSystemTime, __SlaIoError> {
        if self.btime_ms <= 0 {
            return Err(__SlaIoError { code: 0, kind: 36 });
        };
        return Ok(__SlaSystemTime {
            secs: self.btime_ms / 1000,
            nanos: ((self.btime_ms % 1000) * 1000000) as u32
        });
    }
    fn dev(self) -> u64 { return self.dev; }
    fn ino(self) -> u64 { return self.ino; }
    fn mode(self) -> u32 { return self.mode; }
    fn nlink(self) -> u64 { return self.nlink; }
    fn uid(self) -> u32 { return self.uid; }
    fn gid(self) -> u32 { return self.gid; }
    fn rdev(self) -> u64 { return self.rdev; }
    fn blksize(self) -> u64 { return self.blksize; }
    fn blocks(self) -> u64 { return self.blocks; }
    fn atime(self) -> i64 { return self.atime; }
    fn atime_nsec(self) -> i64 { return self.atime_nsec; }
    fn mtime(self) -> i64 { return self.mtime; }
    fn mtime_nsec(self) -> i64 { return self.mtime_nsec; }
    fn ctime(self) -> i64 { return self.ctime; }
    fn ctime_nsec(self) -> i64 { return self.ctime_nsec; }
    fn clone(self) -> __SlaFsMetadata { return self; }
    fn debug(self) -> String {
        let out: Vec<u8> = Vec::new();
        __sla_push_bytes(
            &mut out, "Metadata { file_type: ".as_bytes());
        __sla_push_bytes(
            &mut out, self.file_type().debug().as_bytes());
        __sla_push_bytes(
            &mut out, ", permissions: ".as_bytes());
        __sla_push_bytes(
            &mut out, self.permissions().debug().as_bytes());
        __sla_push_bytes(&mut out, ", len: ".as_bytes());
        __sla_fs_push_u64(&mut out, self.len);
        __sla_push_bytes(&mut out, ", .. }".as_bytes());
        return __sla_str_from_bytes(&out);
    }
}
fn __sla_fs_metadata_bytes(
    bytes: &[u8]
) -> Result<__SlaFsMetadata, __SlaIoError> {
    return __sla_fs_stat_bytes(bytes);
}
fn __sla_fs_symlink_metadata_bytes(
    bytes: &[u8]
) -> Result<__SlaFsMetadata, __SlaIoError> {
    return __sla_fs_lstat_bytes(bytes);
}
fn __sla_fs_canonicalize_bytes(
    bytes: &[u8]
) -> Result<__SlaPathBuf, __SlaIoError> {
    match __sla_fs_check_path(bytes) {
        Ok(()) => {},
        Err(e) => return Err(e),
    };
    // shardO: sart canonicalize reports success on a
    // missing path; Rust errors.  A follow-stat first
    // gives the right error for missing/dangling/loop.
    match __sla_fs_metadata_bytes(bytes) {
        Ok(_) => {},
        Err(e) => return Err(e),
    };
    let h: u64 = 0;
    let rc = sa_std_fs_canonicalize(
        bytes.as_ptr(), bytes.len() as u64, &h);
    if rc != 0 {
        return Err(__sla_io_last_error());
    };
    return Ok(__SlaPathBuf { bytes: __sla_fs_buf_bytes(h) });
}
fn __sla_fs_exists_bytes(
    bytes: &[u8]
) -> Result<bool, __SlaIoError> {
    match __sla_fs_stat_bytes(bytes) {
        Ok(_) => { return Ok(true); },
        Err(e) => {
            if e.code == 2 {
                return Ok(false);
            };
            return Err(e);
        },
    };
    return Ok(false);
}
fn __sla_fs_create_dir_bytes(
    bytes: &[u8]
) -> Result<(), __SlaIoError> {
    match __sla_fs_check_path(bytes) {
        Ok(()) => {},
        Err(e) => return Err(e),
    };
    return __sla_fs_status(sa_fs_create_dir(
        bytes.as_ptr(), bytes.len() as u64));
}
fn __sla_fs_create_dir_all_bytes(
    bytes: &[u8]
) -> Result<(), __SlaIoError> {
    if bytes.len() == 0 {
        return Ok(());
    };
    match __sla_fs_create_dir_bytes(bytes) {
        Ok(()) => { return Ok(()); },
        Err(e) => {
            if e.code == 17 {
                match __sla_fs_stat_bytes(bytes) {
                    Ok(m) => {
                        if m.is_dir() {
                            return Ok(());
                        };
                        return Err(e);
                    },
                    Err(_) => { return Err(e); },
                };
            };
            if e.code != 2 {
                return Err(e);
            };
        },
    };
    let parent = __sla_fs_parent_bytes(bytes);
    if parent.len() == bytes.len() {
        return Err(__SlaIoError { code: 2, kind: 0 });
    };
    match __sla_fs_create_dir_all_bytes(&parent) {
        Ok(()) => {},
        Err(e) => return Err(e),
    };
    match __sla_fs_create_dir_bytes(bytes) {
        Ok(()) => { return Ok(()); },
        Err(e) => {
            if e.code == 17 {
                match __sla_fs_stat_bytes(bytes) {
                    Ok(m) => {
                        if m.is_dir() {
                            return Ok(());
                        };
                        return Err(e);
                    },
                    Err(_) => { return Err(e); },
                };
            };
            return Err(e);
        },
    };
    return Ok(());
}
fn __sla_fs_remove_file_bytes(
    bytes: &[u8]
) -> Result<(), __SlaIoError> {
    match __sla_fs_check_path(bytes) {
        Ok(()) => {},
        Err(e) => return Err(e),
    };
    return __sla_fs_status(sa_fs_remove_file(
        bytes.as_ptr(), bytes.len() as u64));
}
fn __sla_fs_remove_dir_bytes(
    bytes: &[u8]
) -> Result<(), __SlaIoError> {
    match __sla_fs_check_path(bytes) {
        Ok(()) => {},
        Err(e) => return Err(e),
    };
    return __sla_fs_status(sa_fs_remove_dir(
        bytes.as_ptr(), bytes.len() as u64));
}
struct __SlaFsDirEntry {
    path_bytes: Vec<u8>, name_bytes: Vec<u8>,
    kind: u32, ino: u64
}
impl __SlaFsDirEntry {
    fn path(self) -> __SlaPathBuf {
        return __SlaPathBuf { bytes: self.path_bytes };
    }
    fn file_name(self) -> __SlaOsString {
        return __SlaOsString { bytes: self.name_bytes };
    }
    fn file_type(
        self
    ) -> Result<__SlaFsFileType, __SlaIoError> {
        if self.kind != 0 {
            return Ok(__SlaFsFileType { kind: self.kind });
        };
        match __sla_fs_lstat_bytes(&self.path_bytes) {
            Ok(m) => {
                return Ok(__SlaFsFileType { kind: m.kind });
            },
            Err(e) => { return Err(e); },
        };
        return Err(__SlaIoError { code: 0, kind: 39 });
    }
    fn metadata(
        self
    ) -> Result<__SlaFsMetadata, __SlaIoError> {
        // DirEntry::metadata does not traverse symlinks.
        return __sla_fs_lstat_bytes(&self.path_bytes);
    }
    fn ino(self) -> u64 { return self.ino; }
    fn clone(self) -> __SlaFsDirEntry { return self; }
    fn debug(self) -> String {
        let out: Vec<u8> = Vec::new();
        __sla_push_bytes(&mut out, "DirEntry(".as_bytes());
        __sla_push_bytes(
            &mut out, __sla_os_debug(&self.path_bytes).as_bytes());
        out.push(41);
        return __sla_str_from_bytes(&out);
    }
}
struct __SlaFsReadDirInner {
    entries: Vec<Result<__SlaFsDirEntry, __SlaIoError>>,
    idx: u64, for_base: u64, dir_bytes: Vec<u8>
}
struct __SlaFsReadDir { inner: Rc<__SlaFsReadDirInner> }
impl __SlaFsReadDir {
    fn next(
        self
    ) -> Option<Result<__SlaFsDirEntry, __SlaIoError>> {
        let i = (*self.inner).idx;
        if i >= (*self.inner).entries.len() as u64 {
            return None;
        };
        (*self.inner).idx = i + 1;
        return Some((*self.inner).entries[i as usize]);
    }
    fn len(self) -> u64 {
        // For-loop desugar bound: remaining entries, and
        // the base the index reads below are relative to.
        (*self.inner).for_base = (*self.inner).idx;
        return (*self.inner).entries.len() as u64
            - (*self.inner).idx;
    }
    fn at(
        self, i: u64
    ) -> Result<__SlaFsDirEntry, __SlaIoError> {
        let pos = (*self.inner).for_base + i;
        (*self.inner).idx = pos + 1;
        return (*self.inner).entries[pos as usize];
    }
    fn collect(
        self
    ) -> Vec<Result<__SlaFsDirEntry, __SlaIoError>> {
        let out: Vec<Result<__SlaFsDirEntry, __SlaIoError>>
            = Vec::new();
        let done: bool = false;
        while !done {
            match self.next() {
                Some(e) => { out.push(e); },
                None => { done = true; },
            };
        }
        return out;
    }
    fn count(self) -> u64 {
        let n = (*self.inner).entries.len() as u64
            - (*self.inner).idx;
        (*self.inner).idx =
            (*self.inner).entries.len() as u64;
        return n;
    }
    fn debug(self) -> String {
        let out: Vec<u8> = Vec::new();
        __sla_push_bytes(&mut out, "ReadDir(".as_bytes());
        __sla_push_bytes(
            &mut out,
            __sla_os_debug(&(*self.inner).dir_bytes).as_bytes());
        out.push(41);
        return __sla_str_from_bytes(&out);
    }
}
fn __sla_fs_read_dir_bytes(
    bytes: &[u8]
) -> Result<__SlaFsReadDir, __SlaIoError> {
    match __sla_fs_check_path(bytes) {
        Ok(()) => {},
        Err(e) => return Err(e),
    };
    let h: u64 = 0;
    let rc = sa_std_fs_read_dir_entries(
        bytes.as_ptr(), bytes.len() as u64, 1048576, &h);
    if rc != 0 {
        return Err(__sla_io_last_error());
    };
    let n = sa_fs_dir_entries_len(h);
    let entries: Vec<Result<__SlaFsDirEntry, __SlaIoError>>
        = Vec::new();
    let i: u64 = 0;
    while i < n {
        let en: u64 = 0;
        let grc = sa_std_fs_dir_entries_get(h, i, &en);
        if grc != 0 {
            entries.push(Err(__sla_io_last_error()));
        } else {
            let np = sa_fs_dir_entry_file_name_ptr(en);
            let nn = sa_fs_dir_entry_file_name_len(en);
            let name: Vec<u8> = Vec::new();
            let j: u64 = 0;
            while j < nn {
                name.push(unsafe { PTR_BYTE_AT(np, j as i64) });
                j = j + 1;
            }
            let kind = sa_fs_dir_entry_kind(en);
            let ino = sa_fs_dir_entry_ino(en);
            let fr = sa_fs_dir_entry_free(en);
            if fr != 0 {
                // best-effort release
            };
            entries.push(Ok(__SlaFsDirEntry {
                path_bytes: __sla_fs_join_bytes(bytes, &name),
                name_bytes: name,
                kind: kind,
                ino: ino
            }));
        };
        i = i + 1;
    }
    let fr = sa_fs_dir_entries_free(h);
    if fr != 0 {
        // best-effort release
    };
    let dir_copy: Vec<u8> = Vec::new();
    __sla_push_bytes(&mut dir_copy, bytes);
    return Ok(__SlaFsReadDir {
        inner: Rc::new(__SlaFsReadDirInner {
            entries: entries, idx: 0, for_base: 0,
            dir_bytes: dir_copy
        })
    });
}
fn __sla_fs_remove_dir_all_bytes(
    bytes: &[u8]
) -> Result<(), __SlaIoError> {
    let m = match __sla_fs_lstat_bytes(bytes) {
        Ok(m) => m,
        Err(e) => return Err(e),
    };
    if m.kind != 2 {
        return Err(__SlaIoError { code: 20, kind: 14 });
    };
    let rd = match __sla_fs_read_dir_bytes(bytes) {
        Ok(r) => r,
        Err(e) => return Err(e),
    };
    let done: bool = false;
    while !done {
        match rd.next() {
            Some(Ok(en)) => {
                if en.kind == 2 {
                    match __sla_fs_remove_dir_all_bytes(
                        &en.path_bytes) {
                        Ok(()) => {},
                        Err(e) => return Err(e),
                    };
                } else {
                    match __sla_fs_remove_file_bytes(
                        &en.path_bytes) {
                        Ok(()) => {},
                        Err(e) => return Err(e),
                    };
                };
            },
            Some(Err(e)) => { return Err(e); },
            None => { done = true; },
        };
    }
    return __sla_fs_remove_dir_bytes(bytes);
}
fn __sla_fs_rename_bytes(
    a: &[u8], b: &[u8]
) -> Result<(), __SlaIoError> {
    match __sla_fs_check_path(a) {
        Ok(()) => {},
        Err(e) => return Err(e),
    };
    match __sla_fs_check_path(b) {
        Ok(()) => {},
        Err(e) => return Err(e),
    };
    return __sla_fs_status(sa_fs_rename(
        a.as_ptr(), a.len() as u64,
        b.as_ptr(), b.len() as u64));
}
fn __sla_fs_copy_bytes(
    a: &[u8], b: &[u8]
) -> Result<u64, __SlaIoError> {
    match __sla_fs_check_path(a) {
        Ok(()) => {},
        Err(e) => return Err(e),
    };
    match __sla_fs_check_path(b) {
        Ok(()) => {},
        Err(e) => return Err(e),
    };
    let rc = sa_fs_copy_file(
        a.as_ptr(), a.len() as u64,
        b.as_ptr(), b.len() as u64);
    if rc != 0 {
        return Err(__sla_io_last_error());
    };
    // The extern reports no byte count; the destination
    // length after the copy is the count Rust returns
    // (copy onto itself truncates first, yielding 0).
    match __sla_fs_lstat_bytes(b) {
        Ok(m) => { return Ok(m.len); },
        Err(e) => { return Err(e); },
    };
    return Ok(0);
}
fn __sla_fs_hard_link_bytes(
    a: &[u8], b: &[u8]
) -> Result<(), __SlaIoError> {
    match __sla_fs_check_path(a) {
        Ok(()) => {},
        Err(e) => return Err(e),
    };
    match __sla_fs_check_path(b) {
        Ok(()) => {},
        Err(e) => return Err(e),
    };
    return __sla_fs_status(sa_fs_hard_link(
        a.as_ptr(), a.len() as u64,
        b.as_ptr(), b.len() as u64));
}
fn __sla_fs_symlink_bytes(
    a: &[u8], b: &[u8]
) -> Result<(), __SlaIoError> {
    match __sla_fs_check_path(a) {
        Ok(()) => {},
        Err(e) => return Err(e),
    };
    match __sla_fs_check_path(b) {
        Ok(()) => {},
        Err(e) => return Err(e),
    };
    return __sla_fs_status(sa_fs_symlink(
        a.as_ptr(), a.len() as u64,
        b.as_ptr(), b.len() as u64));
}
fn __sla_fs_set_permissions_bytes(
    bytes: &[u8], perm: __SlaFsPermissions
) -> Result<(), __SlaIoError> {
    match __sla_fs_check_path(bytes) {
        Ok(()) => {},
        Err(e) => return Err(e),
    };
    return __sla_fs_status(sa_fs_set_permissions(
        bytes.as_ptr(), bytes.len() as u64,
        perm.mode & 4095));
}
fn __sla_fs_write_bytes(
    bytes: &[u8], contents: &[u8]
) -> Result<(), __SlaIoError> {
    let f = match __SlaIoOpenOptions::new().write(true)
        .create(true).truncate(true).open_bytes(bytes) {
        Ok(f) => f,
        Err(e) => return Err(e),
    };
    return f.write_all(contents);
}
fn __sla_fs_read_bytes(
    bytes: &[u8]
) -> Result<Vec<u8>, __SlaIoError> {
    let f = match __SlaIoOpenOptions::new().read(true)
        .open_bytes(bytes) {
        Ok(f) => f,
        Err(e) => return Err(e),
    };
    let buf: Vec<u8> = Vec::new();
    match f.read_to_end(&mut buf) {
        Ok(_) => {},
        Err(e) => return Err(e),
    };
    return Ok(buf);
}
fn __sla_fs_read_to_string_bytes(
    bytes: &[u8]
) -> Result<String, __SlaIoError> {
    let data = match __sla_fs_read_bytes(bytes) {
        Ok(b) => b,
        Err(e) => return Err(e),
    };
    match __sla_from_utf8(&data) {
        Ok(s) => return Ok(s),
        Err(_) => return Err(__SlaIoError { code: 0, kind: 21 }),
    };
    return Err(__SlaIoError { code: 0, kind: 21 });
}
fn __sla_fs_file_open_bytes(
    bytes: &[u8]
) -> Result<__SlaIoFile, __SlaIoError> {
    return __SlaIoOpenOptions::new().read(true)
        .open_bytes(bytes);
}
fn __sla_fs_file_create_bytes(
    bytes: &[u8]
) -> Result<__SlaIoFile, __SlaIoError> {
    return __SlaIoOpenOptions::new().write(true)
        .create(true).truncate(true).open_bytes(bytes);
}
fn __sla_path_buf_from_bytes(bytes: &[u8]) -> __SlaPathBuf {
    let out: Vec<u8> = Vec::new();
    __sla_push_bytes(&mut out, bytes);
    return __SlaPathBuf { bytes: out };
}
fn __sla_path_lossy_string(p: __SlaPathBuf) -> String {
    return __sla_utf8_lossy(&p.bytes);
}
struct __SlaNonZeroUsize { v: u64 }
impl __SlaNonZeroUsize {
    fn get(self) -> u64 { return self.v; }
}
fn __sla_available_parallelism()
    -> Result<__SlaNonZeroUsize, __SlaIoError> {
    let opts = __SlaIoOpenOptions::new().read(true);
    let f = match opts.open("/proc/cpuinfo") {
        Ok(f) => f,
        Err(e) => return Err(e),
    };
    let buf: Vec<u8> = Vec::new();
    match f.read_to_end(&mut buf) {
        Ok(_) => {},
        Err(e) => return Err(e),
    };
    let count: u64 = 0;
    let i: u64 = 0;
    while i + 9 < buf.len() as u64 {
        if buf[i as usize] == 112 && buf[(i + 1) as usize] == 114
            && buf[(i + 2) as usize] == 111
            && buf[(i + 3) as usize] == 99
            && buf[(i + 4) as usize] == 101
            && buf[(i + 5) as usize] == 115
            && buf[(i + 6) as usize] == 115
            && buf[(i + 7) as usize] == 111
            && buf[(i + 8) as usize] == 114
            && buf[(i + 9) as usize] == 9 {
            count = count + 1;
        };
        i = i + 1;
    }
    if count < 1 {
        return Err(__SlaIoError { code: 0, kind: 36 });
    };
    return Ok(__SlaNonZeroUsize { v: count });
}
// shardP: modelled std::time surface.  [__SlaDuration] is a
// u64 nanosecond count (ceiling about 584 years; Rust's
// secs+nanos pair goes further, so constructors past the
// ceiling panic loudly instead of wrapping), [__SlaInstant]
// an i64 monotonic ns count over [sa_time_instant_ns], and
// [__SlaSystemTime] an i64 unix ns count over
// [sa_time_unix_ns] (negative before 1970).  Operator
// overloads ride the existing mono/lower dispatch:
// [op_add]/[op_sub]/[op_mul]/[op_div] (mixed-rhs forms
// under [op_add____SlaDuration] etc.), [eq]/[lt]/[le]/
// [gt]/[ge] for comparisons, and compound assignment
// desugars through [op_add]/[op_sub] (no [add_assign], so
// mono rewrites [a += b] to [a = a + b]).
fn __sla_duration_max_ns() -> u64 {
    return 18446744073709551615u64;
}
fn __sla_time_checked_add_ns(base: i64, d: u64) -> Option<i64> {
    if d <= 9223372036854775807 {
        if base > 9223372036854775807 - d as i64 {
            return None;
        };
        return Some(base + d as i64);
    };
    let k = (d - 9223372036854775807 - 1) as i64;
    if base >= 0 - k { return None; };
    return Some((base as u64 + d) as i64);
}
fn __sla_time_checked_sub_ns(base: i64, d: u64) -> Option<i64> {
    if d <= 9223372036854775807 {
        if base < 0 - 9223372036854775807 - 1 + d as i64 {
            return None;
        };
        return Some(base - d as i64);
    };
    let k = (d - 9223372036854775807 - 1) as i64;
    if base < k { return None; };
    return Some((base as u64 - d) as i64);
}
fn __sla_time_push_u64(out: &mut Vec<u8>, v: u64) {
    let digits: Vec<u8> = Vec::new();
    if v == 0 { digits.push(48); };
    while v > 0 {
        digits.push((48 + (v % 10)) as u8);
        v = v / 10;
    }
    let di = digits.len() as i64 - 1;
    while di >= 0 {
        out.push(digits[di as usize]);
        di = di - 1;
    }
}
fn __sla_time_push_i64(out: &mut Vec<u8>, v: i64) {
    if v < 0 {
        out.push(45);
        __sla_time_push_u64(out, (0 - v) as u64);
    } else {
        __sla_time_push_u64(out, v as u64);
    };
}
fn __sla_time_debug(name: &str, ns: i64) -> String {
    // Rust Instant/SystemTime Debug shape:
    // [Instant { tv_sec: 937, tv_nsec: 34419481 }]
    let sec = ns / 1000000000;
    let rem = ns % 1000000000;
    if rem < 0 {
        sec = sec - 1;
        rem = rem + 1000000000;
    };
    let out: Vec<u8> = Vec::new();
    __sla_push_bytes(&mut out, name.as_bytes());
    __sla_push_bytes(&mut out, " { tv_sec: ".as_bytes());
    __sla_time_push_i64(&mut out, sec);
    __sla_push_bytes(&mut out, ", tv_nsec: ".as_bytes());
    __sla_time_push_i64(&mut out, rem);
    __sla_push_bytes(&mut out, " }".as_bytes());
    return __sla_str_from_bytes(&out);
}
struct __SlaDuration { ns: u64 }
impl __SlaDuration {
    fn new(secs: u64, nanos: u32) -> __SlaDuration {
        if secs > 18446744073 { panic(0); };
        let base = secs * 1000000000;
        if nanos as u64 > __sla_duration_max_ns() - base {
            panic(0);
        };
        return __SlaDuration { ns: base + nanos as u64 };
    }
    fn from_millis(ms: u64) -> __SlaDuration {
        if ms > 18446744073709 { panic(0); };
        return __SlaDuration { ns: ms * 1000000 };
    }
    fn from_secs(secs: u64) -> __SlaDuration {
        if secs > 18446744073 { panic(0); };
        return __SlaDuration { ns: secs * 1000000000 };
    }
    fn from_micros(us: u64) -> __SlaDuration {
        if us > 18446744073709551 { panic(0); };
        return __SlaDuration { ns: us * 1000 };
    }
    fn from_nanos(ns: u64) -> __SlaDuration {
        return __SlaDuration { ns: ns };
    }
    fn from_secs_f64(secs: f64) -> __SlaDuration {
        // shardJ: Rust panics on negative, NaN or
        // overflowing input; keep that loud.
        if !(secs >= 0.0) || secs > 18446744073.0 {
            panic(0);
        };
        return __SlaDuration {
            ns: (secs * 1000000000.0) as u64
        };
    }
    fn from_secs_f32(secs: f32) -> __SlaDuration {
        if !(secs >= 0.0) || secs > 18446744073.0 {
            panic(0);
        };
        return __SlaDuration {
            ns: (secs as f64 * 1000000000.0) as u64
        };
    }
    fn is_zero(self) -> bool {
        return self.ns == 0;
    }
    fn as_secs_f64(self) -> f64 {
        return self.ns as f64 / 1000000000.0;
    }
    fn as_millis(self) -> u64 { return self.ns / 1000000; }
    fn as_secs(self) -> u64 { return self.ns / 1000000000; }
    fn as_micros(self) -> u64 { return self.ns / 1000; }
    fn as_nanos(self) -> u64 { return self.ns; }
    fn subsec_millis(self) -> u32 {
        return ((self.ns / 1000000) % 1000) as u32;
    }
    fn subsec_micros(self) -> u32 {
        return ((self.ns / 1000) % 1000000) as u32;
    }
    fn subsec_nanos(self) -> u32 {
        return (self.ns % 1000000000) as u32;
    }
    fn as_secs_f32(self) -> f32 {
        return (self.ns as f64 / 1000000000.0) as f32;
    }
    fn checked_add(self, other: __SlaDuration)
        -> Option<__SlaDuration> {
        if other.ns > __sla_duration_max_ns() - self.ns {
            return None;
        };
        return Some(__SlaDuration { ns: self.ns + other.ns });
    }
    fn checked_sub(self, other: __SlaDuration)
        -> Option<__SlaDuration> {
        if other.ns > self.ns { return None; };
        return Some(__SlaDuration { ns: self.ns - other.ns });
    }
    fn checked_mul(self, rhs: u32) -> Option<__SlaDuration> {
        if rhs != 0
            && self.ns > __sla_duration_max_ns() / rhs as u64 {
            return None;
        };
        return Some(__SlaDuration { ns: self.ns * rhs as u64 });
    }
    fn checked_div(self, rhs: u32) -> Option<__SlaDuration> {
        if rhs == 0 { return None; };
        return Some(__SlaDuration { ns: self.ns / rhs as u64 });
    }
    fn saturating_add(self, other: __SlaDuration)
        -> __SlaDuration {
        match self.checked_add(other) {
            Some(v) => { return v; },
            None => {
                return __SlaDuration {
                    ns: __sla_duration_max_ns()
                };
            },
        }
        return __SlaDuration { ns: 0 };
    }
    fn saturating_sub(self, other: __SlaDuration)
        -> __SlaDuration {
        if other.ns > self.ns {
            return __SlaDuration { ns: 0 };
        };
        return __SlaDuration { ns: self.ns - other.ns };
    }
    fn saturating_mul(self, rhs: u32) -> __SlaDuration {
        match self.checked_mul(rhs) {
            Some(v) => { return v; },
            None => {
                return __SlaDuration {
                    ns: __sla_duration_max_ns()
                };
            },
        }
        return __SlaDuration { ns: 0 };
    }
    fn mul_f64(self, rhs: f64) -> __SlaDuration {
        let v = self.ns as f64 * rhs;
        if !(v >= 0.0) || v >= 18446744073709551616.0 {
            panic(0);
        };
        return __SlaDuration { ns: v as u64 };
    }
    fn div_f64(self, rhs: f64) -> __SlaDuration {
        let v = self.ns as f64 / rhs;
        if !(v >= 0.0) || v >= 18446744073709551616.0 {
            panic(0);
        };
        return __SlaDuration { ns: v as u64 };
    }
    fn mul_f32(self, rhs: f32) -> __SlaDuration {
        return self.mul_f64(rhs as f64);
    }
    fn div_f32(self, rhs: f32) -> __SlaDuration {
        return self.div_f64(rhs as f64);
    }
    fn op_add(self, other: __SlaDuration) -> __SlaDuration {
        match self.checked_add(other) {
            Some(v) => { return v; },
            None => { panic(0); },
        }
        return __SlaDuration { ns: 0 };
    }
    fn op_sub(self, other: __SlaDuration) -> __SlaDuration {
        match self.checked_sub(other) {
            Some(v) => { return v; },
            None => { panic(0); },
        }
        return __SlaDuration { ns: 0 };
    }
    fn op_mul(self, rhs: u32) -> __SlaDuration {
        match self.checked_mul(rhs) {
            Some(v) => { return v; },
            None => { panic(0); },
        }
        return __SlaDuration { ns: 0 };
    }
    fn op_div(self, rhs: u32) -> __SlaDuration {
        match self.checked_div(rhs) {
            Some(v) => { return v; },
            None => { panic(0); },
        }
        return __SlaDuration { ns: 0 };
    }
    fn eq(self, other: __SlaDuration) -> bool {
        return self.ns == other.ns;
    }
    fn lt(self, other: __SlaDuration) -> bool {
        return self.ns < other.ns;
    }
    fn le(self, other: __SlaDuration) -> bool {
        return self.ns <= other.ns;
    }
    fn gt(self, other: __SlaDuration) -> bool {
        return self.ns > other.ns;
    }
    fn ge(self, other: __SlaDuration) -> bool {
        return self.ns >= other.ns;
    }
    fn cmp(self, other: &__SlaDuration) -> i64 {
        if self.ns < other.ns { return 0 - 1; };
        if self.ns > other.ns { return 1; };
        return 0;
    }
    fn min(self, other: __SlaDuration) -> __SlaDuration {
        if other.ns < self.ns { return other; };
        return self;
    }
    fn max(self, other: __SlaDuration) -> __SlaDuration {
        if other.ns > self.ns { return other; };
        return self;
    }
    fn clone(self) -> __SlaDuration { return self; }
    fn debug(self) -> String {
        // Rust Duration Debug: largest unit at or above 1,
        // fractional part trimmed ([2.5s], [500ms],
        // [1.5µs], [0ns]).
        let whole: u64 = 0;
        let frac: u64 = 0;
        let digits: u64 = 0;
        let suffix = "ns";
        if self.ns >= 1000000000 {
            whole = self.ns / 1000000000;
            frac = self.ns % 1000000000;
            digits = 9;
            suffix = "s";
        } else if self.ns >= 1000000 {
            whole = self.ns / 1000000;
            frac = self.ns % 1000000;
            digits = 6;
            suffix = "ms";
        } else if self.ns >= 1000 {
            whole = self.ns / 1000;
            frac = self.ns % 1000;
            digits = 3;
            suffix = "µs";
        } else {
            whole = self.ns;
        };
        while digits > 0 && frac % 10 == 0 {
            frac = frac / 10;
            digits = digits - 1;
        }
        let out: Vec<u8> = Vec::new();
        __sla_time_push_u64(&mut out, whole);
        if digits > 0 {
            out.push(46);
            let div: u64 = 1;
            let i: u64 = 1;
            while i < digits {
                div = div * 10;
                i = i + 1;
            }
            while div > 0 {
                out.push((48 + (frac / div) % 10) as u8);
                div = div / 10;
            }
        };
        __sla_push_bytes(&mut out, suffix.as_bytes());
        return __sla_str_from_bytes(&out);
    }
}
struct __SlaInstant { ns: i64 }
fn __sla_instant_now() -> __SlaInstant {
    return __SlaInstant { ns: sa_time_instant_ns() as i64 };
}
impl __SlaInstant {
    fn elapsed(self) -> __SlaDuration {
        let now = sa_time_instant_ns() as i64;
        let d = now - self.ns;
        if d < 0 { return __SlaDuration { ns: 0 }; };
        return __SlaDuration { ns: d as u64 };
    }
    fn duration_since(self, earlier: __SlaInstant)
        -> __SlaDuration {
        // Rattle saturates here (measured: reverse
        // duration_since is 0, no panic).
        let d = self.ns - earlier.ns;
        if d < 0 { return __SlaDuration { ns: 0 }; };
        return __SlaDuration { ns: d as u64 };
    }
    fn saturating_duration_since(self, earlier: __SlaInstant)
        -> __SlaDuration {
        return self.duration_since(earlier);
    }
    fn checked_duration_since(self, earlier: __SlaInstant)
        -> Option<__SlaDuration> {
        if self.ns < earlier.ns { return None; };
        return Some(__SlaDuration {
            ns: (self.ns - earlier.ns) as u64
        });
    }
    fn checked_add(self, d: __SlaDuration)
        -> Option<__SlaInstant> {
        match __sla_time_checked_add_ns(self.ns, d.ns) {
            Some(v) => {
                return Some(__SlaInstant { ns: v });
            },
            None => { return None; },
        }
        return None;
    }
    fn checked_sub(self, d: __SlaDuration)
        -> Option<__SlaInstant> {
        match __sla_time_checked_sub_ns(self.ns, d.ns) {
            Some(v) => {
                return Some(__SlaInstant { ns: v });
            },
            None => { return None; },
        }
        return None;
    }
    fn op_add____SlaDuration(self, d: __SlaDuration)
        -> __SlaInstant {
        match self.checked_add(d) {
            Some(v) => { return v; },
            None => { panic(0); },
        }
        return self;
    }
    fn op_sub____SlaDuration(self, d: __SlaDuration)
        -> __SlaInstant {
        match self.checked_sub(d) {
            Some(v) => { return v; },
            None => { panic(0); },
        }
        return self;
    }
    fn op_sub(self, earlier: __SlaInstant) -> __SlaDuration {
        return self.duration_since(earlier);
    }
    fn eq(self, other: __SlaInstant) -> bool {
        return self.ns == other.ns;
    }
    fn lt(self, other: __SlaInstant) -> bool {
        return self.ns < other.ns;
    }
    fn le(self, other: __SlaInstant) -> bool {
        return self.ns <= other.ns;
    }
    fn gt(self, other: __SlaInstant) -> bool {
        return self.ns > other.ns;
    }
    fn ge(self, other: __SlaInstant) -> bool {
        return self.ns >= other.ns;
    }
    fn cmp(self, other: &__SlaInstant) -> i64 {
        if self.ns < other.ns { return 0 - 1; };
        if self.ns > other.ns { return 1; };
        return 0;
    }
    fn min(self, other: __SlaInstant) -> __SlaInstant {
        if other.ns < self.ns { return other; };
        return self;
    }
    fn max(self, other: __SlaInstant) -> __SlaInstant {
        if other.ns > self.ns { return other; };
        return self;
    }
    fn clone(self) -> __SlaInstant { return self; }
    fn debug(self) -> String {
        return __sla_time_debug("Instant", self.ns);
    }
}
struct __SlaSystemTimeError { dur: __SlaDuration }
impl __SlaSystemTimeError {
    fn duration(self) -> __SlaDuration { return self.dur; }
    fn clone(self) -> __SlaSystemTimeError { return self; }
    fn debug(self) -> String {
        let out: Vec<u8> = Vec::new();
        __sla_push_bytes(
            &mut out, "SystemTimeError(".as_bytes());
        __sla_push_bytes(
            &mut out, self.dur.debug().as_bytes());
        __sla_push_bytes(&mut out, ")".as_bytes());
        return __sla_str_from_bytes(&out);
    }
}
struct __SlaSystemTime { ns: i64 }
fn __sla_system_time_now() -> __SlaSystemTime {
    return __SlaSystemTime { ns: sa_time_unix_ns() };
}
impl __SlaSystemTime {
    fn duration_since(self, earlier: __SlaSystemTime)
        -> Result<__SlaDuration, __SlaSystemTimeError> {
        if self.ns >= earlier.ns {
            return Ok(__SlaDuration {
                ns: (self.ns - earlier.ns) as u64
            });
        };
        return Err(__SlaSystemTimeError {
            dur: __SlaDuration {
                ns: (earlier.ns - self.ns) as u64
            }
        });
    }
    fn elapsed(self)
        -> Result<__SlaDuration, __SlaSystemTimeError> {
        return __sla_system_time_now().duration_since(self);
    }
    fn checked_add(self, d: __SlaDuration)
        -> Option<__SlaSystemTime> {
        match __sla_time_checked_add_ns(self.ns, d.ns) {
            Some(v) => {
                return Some(__SlaSystemTime { ns: v });
            },
            None => { return None; },
        }
        return None;
    }
    fn checked_sub(self, d: __SlaDuration)
        -> Option<__SlaSystemTime> {
        match __sla_time_checked_sub_ns(self.ns, d.ns) {
            Some(v) => {
                return Some(__SlaSystemTime { ns: v });
            },
            None => { return None; },
        }
        return None;
    }
    fn op_add____SlaDuration(self, d: __SlaDuration)
        -> __SlaSystemTime {
        match self.checked_add(d) {
            Some(v) => { return v; },
            None => { panic(0); },
        }
        return self;
    }
    fn op_sub____SlaDuration(self, d: __SlaDuration)
        -> __SlaSystemTime {
        match self.checked_sub(d) {
            Some(v) => { return v; },
            None => { panic(0); },
        }
        return self;
    }
    fn eq(self, other: __SlaSystemTime) -> bool {
        return self.ns == other.ns;
    }
    fn lt(self, other: __SlaSystemTime) -> bool {
        return self.ns < other.ns;
    }
    fn le(self, other: __SlaSystemTime) -> bool {
        return self.ns <= other.ns;
    }
    fn gt(self, other: __SlaSystemTime) -> bool {
        return self.ns > other.ns;
    }
    fn ge(self, other: __SlaSystemTime) -> bool {
        return self.ns >= other.ns;
    }
    fn cmp(self, other: &__SlaSystemTime) -> i64 {
        if self.ns < other.ns { return 0 - 1; };
        if self.ns > other.ns { return 1; };
        return 0;
    }
    fn min(self, other: __SlaSystemTime) -> __SlaSystemTime {
        if other.ns < self.ns { return other; };
        return self;
    }
    fn max(self, other: __SlaSystemTime) -> __SlaSystemTime {
        if other.ns > self.ns { return other; };
        return self;
    }
    fn clone(self) -> __SlaSystemTime { return self; }
    fn debug(self) -> String {
        return __sla_time_debug("SystemTime", self.ns);
    }
}
fn __sla_thread_sleep(d: __SlaDuration) {
    // shardP: ns precision (was ms truncation, so a
    // sub-ms sleep slept 0).
    sa_time_sleep_ns(d.ns);
}
fn __sla_process_exit(code: i32) {
    sys_exit(code);
}
fn __sla_env_args() -> Vec<String> {
    let out: Vec<String> = Vec::new();
    let n = sys_argc();
    let i: i64 = 0;
    while i < n {
        let p = sys_argv(i);
        let bytes: Vec<u8> = Vec::new();
        let j: i64 = 0;
        while unsafe { PTR_BYTE_AT(p, j) } != 0 {
            bytes.push(unsafe { PTR_BYTE_AT(p, j) });
            j = j + 1;
        }
        match __sla_from_utf8(&bytes) {
            Ok(s) => { out.push(s); },
            Err(_) => { out.push(""); },
        };
        i = i + 1;
    }
    return out;
}
// shardE: std::env modelled surface.  [__SlaVarError]
// mirrors Rust [env::VarError]: [NotPresent] when the
// variable is unset, [NotUnicode(OsString)] with the raw
// value bytes when it is not valid UTF-8.  [__SlaOsString]
// and [__SlaPathBuf] are byte strings; [to_string_lossy]
// yields the [__SlaCowStr] whose [into_owned] is the
// lossy String (U+FFFD per maximal invalid subpart, the
// Rust [String::from_utf8_lossy] rule).  The lookup goes
// through the SA [sa_env_*] buffer externs: a zero buffer
// handle is "not present", a present-but-empty value is
// a live buffer of length 0 (measured on the raw extern
// surface), so [Ok("")] and [Err(NotPresent)] stay
// distinct.
enum __SlaVarError {
    NotPresent,
    NotUnicode(__SlaOsString)
}
struct __SlaOsString { bytes: Vec<u8> }
struct __SlaPathBuf { bytes: Vec<u8> }
struct __SlaCowStr { s: String }
impl __SlaCowStr {
    fn display(self) -> String {
        return self.s;
    }
    fn debug(self) -> String {
        return __sla_os_debug(self.s.as_bytes());
    }
    fn into_owned(self) -> String {
        return self.s;
    }
    fn len(self) -> u64 {
        return self.s.len() as u64;
    }
    fn is_empty(self) -> bool {
        return self.s.len() == 0;
    }
}
fn __sla_utf8_lossy(bytes: &[u8]) -> String {
    let out: Vec<u8> = Vec::new();
    let n = bytes.len() as u64;
    let i: u64 = 0;
    while i < n {
        let b = bytes[i as usize] as u32;
        let need: u64 = 0;
        let lo2: u32 = 128;
        let hi2: u32 = 191;
        if b < 128 {
            need = 1;
        } else if b >= 194 && b <= 223 {
            need = 2;
        } else if b == 224 {
            need = 3;
            lo2 = 160;
        } else if b >= 225 && b <= 236 {
            need = 3;
        } else if b == 237 {
            need = 3;
            hi2 = 159;
        } else if b >= 238 && b <= 239 {
            need = 3;
        } else if b == 240 {
            need = 4;
            lo2 = 144;
        } else if b >= 241 && b <= 243 {
            need = 4;
        } else if b == 244 {
            need = 4;
            hi2 = 143;
        };
        if need == 1 {
            out.push(bytes[i as usize]);
            i = i + 1;
        } else if need == 0 {
            out.push(239);
            out.push(191);
            out.push(189);
            i = i + 1;
        } else {
            // maximal subpart: lead plus each following
            // byte that still fits the sequence shape
            let ok: u64 = 1;
            if i + 1 < n {
                let b2 = bytes[(i + 1) as usize] as u32;
                if b2 >= lo2 && b2 <= hi2 {
                    ok = 2;
                    if need >= 3 && i + 2 < n {
                        let b3 = bytes[(i + 2) as usize] as u32;
                        if b3 >= 128 && b3 <= 191 {
                            ok = 3;
                            if need == 4 && i + 3 < n {
                                let b4 =
                                    bytes[(i + 3) as usize] as u32;
                                if b4 >= 128 && b4 <= 191 {
                                    ok = 4;
                                };
                            };
                        };
                    };
                };
            };
            if ok == need {
                let k: u64 = 0;
                while k < need {
                    out.push(bytes[(i + k) as usize]);
                    k = k + 1;
                }
                i = i + need;
            } else {
                out.push(239);
                out.push(191);
                out.push(189);
                i = i + ok;
            };
        };
    }
    return __sla_str_from_bytes(&out);
}
impl __SlaOsString {
    fn debug(self) -> String {
        return __sla_os_debug(&self.bytes);
    }
    fn to_string_lossy(self) -> __SlaCowStr {
        return __SlaCowStr { s: __sla_utf8_lossy(&self.bytes) };
    }
    fn into_string(self) -> Result<String, __SlaOsString> {
        match __sla_from_utf8(&self.bytes) {
            Ok(s) => { return Ok(s); },
            Err(_) => {
                return Err(__SlaOsString { bytes: self.bytes });
            },
        };
        return Err(__SlaOsString { bytes: self.bytes });
    }
    fn len(self) -> u64 {
        return self.bytes.len() as u64;
    }
    fn is_empty(self) -> bool {
        return self.bytes.len() == 0;
    }
}
impl __SlaPathBuf {
    fn debug(self) -> String {
        return __sla_os_debug(&self.bytes);
    }
    fn to_string_lossy(self) -> __SlaCowStr {
        return __SlaCowStr { s: __sla_utf8_lossy(&self.bytes) };
    }
    fn to_str(self) -> Option<String> {
        match __sla_from_utf8(&self.bytes) {
            Ok(s) => { return Some(s); },
            Err(_) => { return None; },
        };
        return None;
    }
    fn into_os_string(self) -> __SlaOsString {
        return __SlaOsString { bytes: self.bytes };
    }
    fn as_os_str(self) -> __SlaOsString {
        return __SlaOsString { bytes: self.bytes };
    }
    fn clone(self) -> __SlaPathBuf {
        let out: Vec<u8> = Vec::new();
        __sla_push_bytes(&mut out, &self.bytes);
        return __SlaPathBuf { bytes: out };
    }
    fn to_path_buf(self) -> __SlaPathBuf {
        return self.clone();
    }
    fn is_absolute(self) -> bool {
        return self.bytes.len() > 0 && self.bytes[0] == 47;
    }
    fn is_relative(self) -> bool {
        return !self.is_absolute();
    }
    fn exists(self) -> bool {
        match __sla_fs_stat_bytes(&self.bytes) {
            Ok(_) => { return true; },
            Err(_) => { return false; },
        };
        return false;
    }
    fn try_exists(self) -> Result<bool, __SlaIoError> {
        return __sla_fs_exists_bytes(&self.bytes);
    }
    fn is_file(self) -> bool {
        match __sla_fs_stat_bytes(&self.bytes) {
            Ok(m) => { return m.is_file(); },
            Err(_) => { return false; },
        };
        return false;
    }
    fn is_dir(self) -> bool {
        match __sla_fs_stat_bytes(&self.bytes) {
            Ok(m) => { return m.is_dir(); },
            Err(_) => { return false; },
        };
        return false;
    }
    fn is_symlink(self) -> bool {
        match __sla_fs_lstat_bytes(&self.bytes) {
            Ok(m) => { return m.is_symlink(); },
            Err(_) => { return false; },
        };
        return false;
    }
    fn metadata(self) -> Result<__SlaFsMetadata, __SlaIoError> {
        return __sla_fs_stat_bytes(&self.bytes);
    }
    fn symlink_metadata(
        self
    ) -> Result<__SlaFsMetadata, __SlaIoError> {
        return __sla_fs_lstat_bytes(&self.bytes);
    }
    fn canonicalize(self) -> Result<__SlaPathBuf, __SlaIoError> {
        return __sla_fs_canonicalize_bytes(&self.bytes);
    }
    fn read_dir(self) -> Result<__SlaFsReadDir, __SlaIoError> {
        return __sla_fs_read_dir_bytes(&self.bytes);
    }
    fn file_name(self) -> Option<__SlaOsString> {
        let name = __sla_path_file_name(&self.bytes);
        match name {
            Some(b) => {
                return Some(__SlaOsString { bytes: b });
            },
            None => { return None; },
        };
        return None;
    }
    fn parent(self) -> Option<__SlaPathBuf> {
        if self.bytes.len() == 0 {
            return None;
        };
        let end = self.bytes.len() as u64;
        while end > 1 && self.bytes[(end - 1) as usize] == 47 {
            end = end - 1;
        }
        // shardO: a trailing [/.] component is not a
        // component in Rust ([foo/.] is [foo], whose
        // parent is the empty path; [/.] is the root).
        while end > 2
            && self.bytes[(end - 2) as usize] == 47
            && self.bytes[(end - 1) as usize] == 46
        {
            end = end - 2;
            while end > 1
                && self.bytes[(end - 1) as usize] == 47
            {
                end = end - 1;
            }
        }
        if end == 2 && self.bytes[0] == 47
            && self.bytes[1] == 46
        {
            return None;
        };
        if end == 1 && self.bytes[0] == 47 {
            return None;
        };
        let i = end;
        while i > 0 && self.bytes[(i - 1) as usize] != 47 {
            i = i - 1;
        }
        if i == 0 {
            return Some(__SlaPathBuf {
                bytes: Vec::new()
            });
        };
        let pend = i - 1;
        while pend > 1 && self.bytes[(pend - 1) as usize] == 47 {
            pend = pend - 1;
        }
        let out: Vec<u8> = Vec::new();
        let j: u64 = 0;
        while j < pend {
            out.push(self.bytes[j as usize]);
            j = j + 1;
        }
        if out.len() == 0 && self.bytes[0] == 47 {
            out.push(47);
        };
        return Some(__SlaPathBuf { bytes: out });
    }
    fn extension(self) -> Option<__SlaOsString> {
        match __sla_path_file_name(&self.bytes) {
            Some(name) => {
                let dot = __sla_path_ext_dot(&name);
                if dot < 0 {
                    return None;
                };
                let out: Vec<u8> = Vec::new();
                let j = dot as u64 + 1;
                while j < name.len() as u64 {
                    out.push(name[j as usize]);
                    j = j + 1;
                }
                return Some(__SlaOsString { bytes: out });
            },
            None => { return None; },
        };
        return None;
    }
    fn file_stem(self) -> Option<__SlaOsString> {
        match __sla_path_file_name(&self.bytes) {
            Some(name) => {
                let dot = __sla_path_ext_dot(&name);
                let stop = name.len() as u64;
                if dot >= 0 {
                    stop = dot as u64;
                };
                let out: Vec<u8> = Vec::new();
                let j: u64 = 0;
                while j < stop {
                    out.push(name[j as usize]);
                    j = j + 1;
                }
                return Some(__SlaOsString { bytes: out });
            },
            None => { return None; },
        };
        return None;
    }
    fn join(self, other: __SlaPathBuf) -> __SlaPathBuf {
        if other.is_absolute() {
            return other;
        };
        if other.bytes.len() == 0 {
            return self.clone();
        };
        if self.bytes.len() == 0 {
            return other;
        };
        return __SlaPathBuf {
            bytes: __sla_fs_join_bytes(
                &self.bytes, &other.bytes)
        };
    }
    fn push(&mut self, other: __SlaPathBuf) {
        let joined = self.clone().join(other);
        self.bytes = joined.bytes;
    }
    fn pop(&mut self) -> bool {
        match self.clone().parent() {
            Some(p) => {
                if p.bytes.len() == self.bytes.len() {
                    return false;
                };
                self.bytes = p.bytes;
                return true;
            },
            None => { return false; },
        };
        return false;
    }
    fn set_file_name(&mut self, name: &str) {
        let base = match self.clone().parent() {
            Some(p) => p,
            None => __SlaPathBuf { bytes: Vec::new() },
        };
        self.bytes = base.join(
            __sla_path_buf_from(name)).bytes;
    }
    fn with_file_name(self, name: &str) -> __SlaPathBuf {
        let out = self.clone();
        out.set_file_name(name);
        return out;
    }
    fn set_extension(&mut self, ext: &str) -> bool {
        match __sla_path_file_name(&self.bytes) {
            Some(name) => {
                let dot = __sla_path_ext_dot(&name);
                let stem_len = name.len() as u64;
                if dot >= 0 {
                    stem_len = dot as u64;
                };
                let parent = match self.clone().parent() {
                    Some(p) => p,
                    None => __SlaPathBuf {
                        bytes: Vec::new()
                    },
                };
                let stem: Vec<u8> = Vec::new();
                let j: u64 = 0;
                while j < stem_len {
                    stem.push(name[j as usize]);
                    j = j + 1;
                }
                if ext.len() > 0 {
                    stem.push(46);
                    __sla_push_bytes(&mut stem, ext.as_bytes());
                };
                self.bytes = parent.join(
                    __SlaPathBuf { bytes: stem }).bytes;
                return true;
            },
            None => { return false; },
        };
        return false;
    }
    fn with_extension(self, ext: &str) -> __SlaPathBuf {
        let out = self.clone();
        let ok = out.set_extension(ext);
        if ok {
            return out;
        };
        return self.clone();
    }
}
fn __sla_path_file_name(bytes: &[u8]) -> Option<Vec<u8>> {
    let end = bytes.len() as u64;
    while end > 0 && bytes[(end - 1) as usize] == 47 {
        end = end - 1;
    }
    if end == 0 {
        return None;
    };
    let i = end;
    while i > 0 && bytes[(i - 1) as usize] != 47 {
        i = i - 1;
    }
    // A trailing [.] component names the parent directory
    // itself in Rust ([foo/.] has file_name [foo]).
    if end - i == 1 && bytes[i as usize] == 46 {
        if i == 0 {
            return None;
        };
        let head: Vec<u8> = Vec::new();
        let j: u64 = 0;
        while j < i - 1 {
            head.push(bytes[j as usize]);
            j = j + 1;
        }
        return __sla_path_file_name(&head);
    };
    if end - i == 2 && bytes[i as usize] == 46
        && bytes[(i + 1) as usize] == 46 {
        return None;
    };
    let out: Vec<u8> = Vec::new();
    let j = i;
    while j < end {
        out.push(bytes[j as usize]);
        j = j + 1;
    }
    return Some(out);
}
fn __sla_path_ext_dot(name: &[u8]) -> i64 {
    let i = name.len() as i64 - 1;
    while i > 0 {
        if name[i as usize] == 46 {
            return i;
        };
        i = i - 1;
    }
    return -1;
}

fn __sla_push_bytes(dst: &mut Vec<u8>, src: &[u8]) {
    let i: u64 = 0;
    while i < src.len() as u64 {
        dst.push(src[i as usize]);
        i = i + 1;
    }
}
fn __sla_os_debug(bytes: &[u8]) -> String {
    // Rust OsString/PathBuf Debug: quoted, valid UTF-8
    // printed as-is (quote/backslash/control escaped),
    // each invalid byte as \xNN with uppercase hex.
    let out: Vec<u8> = Vec::new();
    out.push(34);
    let n = bytes.len() as u64;
    let i: u64 = 0;
    while i < n {
        let b = bytes[i as usize] as u32;
        let need: u64 = 0;
        let lo2: u32 = 128;
        let hi2: u32 = 191;
        if b < 128 {
            need = 1;
        } else if b >= 194 && b <= 223 {
            need = 2;
        } else if b == 224 {
            need = 3;
            lo2 = 160;
        } else if b >= 225 && b <= 236 {
            need = 3;
        } else if b == 237 {
            need = 3;
            hi2 = 159;
        } else if b >= 238 && b <= 239 {
            need = 3;
        } else if b == 240 {
            need = 4;
            lo2 = 144;
        } else if b >= 241 && b <= 243 {
            need = 4;
        } else if b == 244 {
            need = 4;
            hi2 = 143;
        };
        let ok: u64 = 0;
        if need >= 1 {
            ok = 1;
            if need >= 2 && i + 1 < n {
                let b2 = bytes[(i + 1) as usize] as u32;
                if b2 >= lo2 && b2 <= hi2 {
                    ok = 2;
                    if need >= 3 && i + 2 < n {
                        let b3 = bytes[(i + 2) as usize] as u32;
                        if b3 >= 128 && b3 <= 191 {
                            ok = 3;
                            if need == 4 && i + 3 < n {
                                let b4 =
                                    bytes[(i + 3) as usize] as u32;
                                if b4 >= 128 && b4 <= 191 {
                                    ok = 4;
                                };
                            };
                        };
                    };
                };
            };
        };
        if need == 0 || ok != need {
            let hex = "0123456789ABCDEF".as_bytes();
            out.push(92);
            out.push(120);
            out.push(hex[(b / 16) as usize]);
            out.push(hex[(b % 16) as usize]);
            i = i + 1;
        } else if need == 1 && b == 34 {
            out.push(92);
            out.push(34);
            i = i + 1;
        } else if need == 1 && b == 92 {
            out.push(92);
            out.push(92);
            i = i + 1;
        } else if need == 1 && b == 10 {
            out.push(92);
            out.push(110);
            i = i + 1;
        } else if need == 1 && b == 13 {
            out.push(92);
            out.push(114);
            i = i + 1;
        } else if need == 1 && b == 9 {
            out.push(92);
            out.push(116);
            i = i + 1;
        } else if need == 1 && (b < 32 || b == 127) {
            let hex = "0123456789ABCDEF".as_bytes();
            out.push(92);
            out.push(117);
            out.push(123);
            if b >= 16 {
                out.push(hex[(b / 16) as usize]);
            };
            out.push(hex[(b % 16) as usize]);
            out.push(125);
            i = i + 1;
        } else {
            let k: u64 = 0;
            while k < need {
                out.push(bytes[(i + k) as usize]);
                k = k + 1;
            }
            i = i + need;
        };
    }
    out.push(34);
    return __sla_str_from_bytes(&out);
}
impl __SlaVarError {
    fn debug(self) -> String {
        match self {
            __SlaVarError::NotPresent => {
                return "NotPresent";
            },
            __SlaVarError::NotUnicode(s) => {
                let out: Vec<u8> = Vec::new();
                __sla_push_bytes(
                    &mut out, "NotUnicode(".as_bytes());
                __sla_push_bytes(
                    &mut out, s.debug().as_bytes());
                out.push(41);
                return __sla_str_from_bytes(&out);
            },
        };
        return "NotPresent";
    }
}
fn __sla_bytes_of_str(s: &str) -> Vec<u8> {
    let src = s.as_bytes();
    let out: Vec<u8> = Vec::new();
    let i: u64 = 0;
    while i < src.len() as u64 {
        out.push(src[i as usize]);
        i = i + 1;
    }
    return out;
}
fn __sla_path_buf_from(s: &str) -> __SlaPathBuf {
    return __SlaPathBuf { bytes: __sla_bytes_of_str(s) };
}
fn __sla_os_string_from(s: &str) -> __SlaOsString {
    return __SlaOsString { bytes: __sla_bytes_of_str(s) };
}
fn __sla_env_buf_bytes(buf: u64) -> Option<Vec<u8>> {
    if buf == 0 {
        return None;
    };
    let p = sa_env_buffer_data(buf);
    let n = sa_env_buffer_len(buf);
    let bytes: Vec<u8> = Vec::new();
    let j: i64 = 0;
    while j < n as i64 {
        bytes.push(unsafe { PTR_BYTE_AT(p, j) });
        j = j + 1;
    }
    let fr = sa_env_buffer_free(buf);
    if fr != 0 {
        // buffer release is best-effort; the bytes are
        // already copied out
    };
    return Some(bytes);
}
fn __sla_env_var(key: &str) -> Result<String, __SlaVarError> {
    match __sla_env_buf_bytes(
        sa_env_get(STR_PTR(key), key.len() as u64)) {
        None => { return Err(__SlaVarError::NotPresent); },
        Some(bytes) => {
            match __sla_from_utf8(&bytes) {
                Ok(s) => { return Ok(s); },
                Err(_) => {
                    return Err(__SlaVarError::NotUnicode(
                        __SlaOsString { bytes: bytes }));
                },
            };
        },
    };
    return Err(__SlaVarError::NotPresent);
}
fn __sla_env_var_os(key: &str) -> Option<__SlaOsString> {
    match __sla_env_buf_bytes(
        sa_env_get(STR_PTR(key), key.len() as u64)) {
        None => { return None; },
        Some(bytes) => {
            return Some(__SlaOsString { bytes: bytes });
        },
    };
    return None;
}
fn __sla_env_current_exe()
    -> Result<__SlaPathBuf, __SlaIoError> {
    match __sla_env_buf_bytes(sa_env_current_exe()) {
        None => {
            return Err(__SlaIoError { code: 0, kind: 39 });
        },
        Some(bytes) => {
            return Ok(__SlaPathBuf { bytes: bytes });
        },
    };
    return Err(__SlaIoError { code: 0, kind: 39 });
}
fn __sla_env_current_dir()
    -> Result<__SlaPathBuf, __SlaIoError> {
    match __sla_env_buf_bytes(sa_env_current_dir()) {
        None => {
            return Err(__SlaIoError { code: 0, kind: 39 });
        },
        Some(bytes) => {
            return Ok(__SlaPathBuf { bytes: bytes });
        },
    };
    return Err(__SlaIoError { code: 0, kind: 39 });
}
fn __sla_env_temp_dir() -> __SlaPathBuf {
    match __sla_env_buf_bytes(sa_env_temp_dir()) {
        None => {
            return __SlaPathBuf {
                bytes: __sla_bytes_of_str("/tmp")
            };
        },
        Some(bytes) => {
            return __SlaPathBuf { bytes: bytes };
        },
    };
    return __SlaPathBuf { bytes: __sla_bytes_of_str("/tmp") };
}
fn __sla_env_home_dir() -> Option<__SlaPathBuf> {
    match __sla_env_buf_bytes(sa_env_home_dir()) {
        None => { return None; },
        Some(bytes) => {
            if bytes.len() == 0 {
                return None;
            };
            return Some(__SlaPathBuf { bytes: bytes });
        },
    };
    return None;
}
fn __sla_fstat(fd: u32, buf: &[u8]) -> i32 {
    if buf.len() < 144 { return -22; };
    return unsafe { sa_fstat(fd as i32, buf.as_ptr()) };
}
struct __SlaTryFromSliceError { code: u64 }
struct __SlaTryFromIntError { code: u64 }
struct __SlaInfallible { code: u64 }
struct __SlaUtf8Error { valid_up_to: u64 }
impl __SlaUtf8Error {
    fn valid_up_to(self) -> u64 { return self.valid_up_to; }
}
fn __sla_from_utf8(buf: &[u8])
    -> Result<String, __SlaUtf8Error> {
    let i: u64 = 0;
    let n = buf.len() as u64;
    while i < n {
        let b = buf[i as usize] as u32;
        let cp: u32 = 0;
        let adv: u64 = 0;
        if b < 128 {
            cp = b; adv = 1;
        } else if b >= 194 && b < 224 && i + 1 < n
            && buf[(i + 1) as usize] >= 128
            && buf[(i + 1) as usize] < 192 {
            cp = ((b & 31) << 6)
                | (buf[(i + 1) as usize] as u32 & 63);
            adv = 2;
        } else if b >= 224 && b < 240 && i + 2 < n
            && buf[(i + 1) as usize] >= 128
            && buf[(i + 1) as usize] < 192
            && buf[(i + 2) as usize] >= 128
            && buf[(i + 2) as usize] < 192 {
            cp = ((b & 15) << 12)
                | ((buf[(i + 1) as usize] as u32 & 63) << 6)
                | (buf[(i + 2) as usize] as u32 & 63);
            adv = 3;
            if cp < 2048 || (cp >= 55296 && cp < 57344) {
                return Err(__SlaUtf8Error { valid_up_to: i });
            };
        } else if b >= 240 && b < 245 && i + 3 < n
            && buf[(i + 1) as usize] >= 128
            && buf[(i + 1) as usize] < 192
            && buf[(i + 2) as usize] >= 128
            && buf[(i + 2) as usize] < 192
            && buf[(i + 3) as usize] >= 128
            && buf[(i + 3) as usize] < 192 {
            cp = ((b & 7) << 18)
                | ((buf[(i + 1) as usize] as u32 & 63) << 12)
                | ((buf[(i + 2) as usize] as u32 & 63) << 6)
                | (buf[(i + 3) as usize] as u32 & 63);
            adv = 4;
            if cp < 65536 || cp > 1114111 {
                return Err(__SlaUtf8Error { valid_up_to: i });
            };
        } else {
            return Err(__SlaUtf8Error { valid_up_to: i });
        };
        i = i + adv;
    }
    return Ok(__sla_str_from_bytes(buf));
}
// ---- shardJ: modelled std::net surface ----
// Handle types wrap the sart sa_std_net_* runtime handles
// (heap handles over real fds; as_raw_fd recovers the fd for
// the ocsh_* C shim).  The handle lives behind an Rc payload
// struct so SLA copy semantics share ownership and the last
// drop closes the socket (release hook in sla_lower calls
// __sla_net_close_* on the payload).  Errors are the modelled
// io error: the externs return a nonzero status and leave the
// raw errno in sa_last_errno.  Read/write timeouts go through
// setsockopt(SO_RCVTIMEO/SO_SNDTIMEO) because the runtime's
// set_*_timeout externs only record the value without
// applying it to the fd (measured: a 100ms read timeout set
// that way never fired; the setsockopt form fires with
// EAGAIN, which is also what Rust reports as WouldBlock).
enum __Rt2saIpAddr {
    V4(u8, u8, u8, u8),
    V6(u16, u16, u16, u16, u16, u16, u16, u16)
}
enum __SlaNetShutdown { Read, Write, Both }
struct __SlaNetIpv4Addr { a: u8, b: u8, c: u8, d: u8 }
struct __SlaNetIpv6Addr {
    g0: u16, g1: u16, g2: u16, g3: u16,
    g4: u16, g5: u16, g6: u16, g7: u16
}
struct __SlaNetSocketAddr { ip: __Rt2saIpAddr, port: u16 }
struct __SlaNetStreamFd {
    handle: u64, fd: i32, ttl: u32, read_timeout_ns: u64, write_timeout_ns: u64
}
struct __SlaNetListenerFd { handle: u64, fd: i32, ttl: u32 }
struct __SlaNetUdpFd {
    handle: u64, fd: i32, ttl: u32, read_timeout_ns: u64, write_timeout_ns: u64
}
struct __SlaNetTcpStream { inner: Rc<__SlaNetStreamFd> }
struct __SlaNetTcpListener { inner: Rc<__SlaNetListenerFd> }
struct __SlaNetUdpSocket { inner: Rc<__SlaNetUdpFd> }

fn __sla_net_close_stream(handle: u64) {
    if handle != 0 {
        let rc = sa_net_tcp_stream_close(handle);
        if rc != 0 {
            // close on drop is best-effort, as in Rust
        };
    };
}
fn __sla_net_close_listener(handle: u64) {
    if handle != 0 {
        let rc = sa_net_tcp_listener_close(handle);
        if rc != 0 {
        };
    };
}
fn __sla_net_close_udp(handle: u64) {
    if handle != 0 {
        let rc = sa_net_udp_close(handle);
        if rc != 0 {
        };
    };
}
fn __sla_net_invalid_input() -> __SlaIoError {
    return __SlaIoError { code: 0, kind: 20 };
}
fn __sla_net_not_connected() -> __SlaIoError {
    return __SlaIoError { code: 107, kind: 7 };
}
fn __sla_net_status(rc: i32) -> Result<(), __SlaIoError> {
    if rc == 0 {
        return Ok(());
    };
    return Err(__sla_io_last_error());
}
fn __sla_net_push_u64(out: &mut Vec<u8>, v: u64) {
    if v == 0 {
        out.push(48);
        return;
    };
    let digits: Vec<u8> = Vec::new();
    let n = v;
    while n > 0 {
        digits.push((48 + (n % 10)) as u8);
        n = n / 10;
    }
    let i = digits.len() as i64 - 1;
    while i >= 0 {
        out.push(digits[i as usize]);
        i = i - 1;
    }
}
fn __sla_net_push_hex16(out: &mut Vec<u8>, v: u16) {
    let hex = "0123456789abcdef".as_bytes();
    let n = v as u32;
    if n == 0 {
        out.push(48);
        return;
    };
    let started: bool = false;
    let shift: i64 = 12;
    while shift >= 0 {
        let d = (n >> (shift as u32)) & 15;
        if d != 0 || started {
            out.push(hex[d as usize]);
            started = true;
        };
        shift = shift - 4;
    }
}
fn __sla_net_push_ipv6(out: &mut Vec<u8>, g: &[u16]) {
    // Rust Ipv6Addr Display: lowercase hex, the longest run
    // of two or more zero groups (first on a tie) becomes
    // "::".
    let best_start: i64 = -1;
    let best_len: i64 = 0;
    let cur_start: i64 = -1;
    let cur_len: i64 = 0;
    let i: i64 = 0;
    while i < 8 {
        if g[i as usize] == 0 {
            if cur_start < 0 {
                cur_start = i;
                cur_len = 1;
            } else {
                cur_len = cur_len + 1;
            };
            if cur_len > best_len {
                best_len = cur_len;
                best_start = cur_start;
            };
        } else {
            cur_start = -1;
            cur_len = 0;
        };
        i = i + 1;
    }
    if best_len < 2 {
        best_start = -1;
    };
    i = 0;
    let suppress_sep: bool = false;
    while i < 8 {
        if i == best_start {
            out.push(58);
            out.push(58);
            suppress_sep = true;
            i = i + best_len;
            if i >= 8 {
                return;
            };
        } else {
            if i > 0 && !suppress_sep {
                out.push(58);
            };
            suppress_sep = false;
            __sla_net_push_hex16(out, g[i as usize]);
            i = i + 1;
        };
    }
}
fn __sla_net_push_ip(out: &mut Vec<u8>, ip: __Rt2saIpAddr) {
    match ip {
        __Rt2saIpAddr::V4(a, b, c, d) => {
            __sla_net_push_u64(out, a as u64);
            out.push(46);
            __sla_net_push_u64(out, b as u64);
            out.push(46);
            __sla_net_push_u64(out, c as u64);
            out.push(46);
            __sla_net_push_u64(out, d as u64);
        },
        __Rt2saIpAddr::V6(g0, g1, g2, g3, g4, g5, g6, g7) => {
            let g: Vec<u16> = Vec::new();
            g.push(g0);
            g.push(g1);
            g.push(g2);
            g.push(g3);
            g.push(g4);
            g.push(g5);
            g.push(g6);
            g.push(g7);
            __sla_net_push_ipv6(out, &g);
        },
    };
}
fn __sla_net_ip_string(ip: __Rt2saIpAddr) -> String {
    let out: Vec<u8> = Vec::new();
    __sla_net_push_ip(&mut out, ip);
    return __sla_str_from_bytes(&out);
}
fn __sla_net_parse_ipv4_bytes(
    b: &[u8], lo: u64, hi: u64
) -> Result<__Rt2saIpAddr, __SlaIoError> {
    let parts: Vec<u64> = Vec::new();
    let i = lo;
    while i < hi {
        let start = i;
        let v: u64 = 0;
        while i < hi && b[i as usize] >= 48 && b[i as usize] <= 57 {
            v = v * 10 + (b[i as usize] as u64 - 48);
            if v > 255 {
                return Err(__sla_net_invalid_input());
            };
            i = i + 1;
        }
        if i == start {
            return Err(__sla_net_invalid_input());
        };
        if i - start > 1 && b[start as usize] == 48 {
            // Rust rejects leading zeros in IPv4 parts
            return Err(__sla_net_invalid_input());
        };
        parts.push(v);
        if i < hi {
            if b[i as usize] != 46 {
                return Err(__sla_net_invalid_input());
            };
            i = i + 1;
            if i >= hi {
                return Err(__sla_net_invalid_input());
            };
        };
    }
    if parts.len() != 4 {
        return Err(__sla_net_invalid_input());
    };
    return Ok(__Rt2saIpAddr::V4(
        parts[0] as u8, parts[1] as u8,
        parts[2] as u8, parts[3] as u8));
}
fn __sla_net_parse_v6_side(
    b: &[u8], lo: u64, hi: u64, out: &mut Vec<u16>
) -> bool {
    if lo >= hi {
        return true;
    };
    let i = lo;
    while i < hi {
        let start = i;
        let has_dot: bool = false;
        while i < hi && b[i as usize] != 58 {
            if b[i as usize] == 46 {
                has_dot = true;
            };
            i = i + 1;
        }
        if has_dot {
            // embedded IPv4 tail counts as two groups and
            // must end the address
            if i != hi {
                return false;
            };
            match __sla_net_parse_ipv4_bytes(b, start, i) {
                Ok(__Rt2saIpAddr::V4(a, bb, c, d)) => {
                    out.push(((a as u16) << 8) | (bb as u16));
                    out.push(((c as u16) << 8) | (d as u16));
                },
                _ => {
                    return false;
                },
            };
            return true;
        };
        if i == start || i - start > 4 {
            return false;
        };
        let v: u32 = 0;
        let j = start;
        while j < i {
            let c = b[j as usize];
            let d: u32 = 0;
            if c >= 48 && c <= 57 {
                d = c as u32 - 48;
            } else if c >= 97 && c <= 102 {
                d = c as u32 - 87;
            } else if c >= 65 && c <= 70 {
                d = c as u32 - 55;
            } else {
                return false;
            };
            v = (v << 4) | d;
            j = j + 1;
        }
        out.push(v as u16);
        if i < hi {
            i = i + 1;
            if i >= hi {
                return false;
            };
        };
    }
    return true;
}
fn __sla_net_parse_ip(s: &str) -> Result<__Rt2saIpAddr, __SlaIoError> {
    let b = s.as_bytes();
    let n = b.len() as u64;
    let has_colon: bool = false;
    let dc: i64 = -1;
    let i: u64 = 0;
    while i < n {
        if b[i as usize] == 58 {
            has_colon = true;
            if dc < 0 && i + 1 < n && b[i as usize + 1] == 58 {
                dc = i as i64;
            };
        };
        i = i + 1;
    }
    if !has_colon {
        return __sla_net_parse_ipv4_bytes(b, 0, n);
    };
    let head: Vec<u16> = Vec::new();
    let tail: Vec<u16> = Vec::new();
    if dc < 0 {
        if !__sla_net_parse_v6_side(b, 0, n, &mut head) {
            return Err(__sla_net_invalid_input());
        };
        if head.len() != 8 {
            return Err(__sla_net_invalid_input());
        };
    } else {
        if !__sla_net_parse_v6_side(
            b, 0, dc as u64, &mut head) {
            return Err(__sla_net_invalid_input());
        };
        if !__sla_net_parse_v6_side(
            b, dc as u64 + 2, n, &mut tail) {
            return Err(__sla_net_invalid_input());
        };
        if head.len() + tail.len() > 7 {
            return Err(__sla_net_invalid_input());
        };
    };
    let g: Vec<u16> = Vec::new();
    let k: u64 = 0;
    while k < head.len() as u64 {
        g.push(head[k as usize]);
        k = k + 1;
    }
    let zeros = 8 - head.len() - tail.len();
    let z: u64 = 0;
    while z < zeros as u64 {
        g.push(0);
        z = z + 1;
    }
    k = 0;
    while k < tail.len() as u64 {
        g.push(tail[k as usize]);
        k = k + 1;
    }
    return Ok(__Rt2saIpAddr::V6(
        g[0], g[1], g[2], g[3], g[4], g[5], g[6], g[7]));
}
fn __sla_net_parse_socket_addr(
    s: &str
) -> Result<__SlaNetSocketAddr, __SlaIoError> {
    let b = s.as_bytes();
    let n = b.len() as u64;
    if n == 0 {
        return Err(__sla_net_invalid_input());
    };
    if b[0] == 91 {
        // [v6]:port
        let close: i64 = -1;
        let i: u64 = 1;
        while i < n {
            if b[i as usize] == 93 {
                close = i as i64;
                i = n;
            } else {
                i = i + 1;
            };
        }
        if close < 0 || close as u64 + 1 >= n
            || b[close as usize + 1] != 58 {
            return Err(__sla_net_invalid_input());
        };
        let ip_str = __sla_str_from_bytes(&__sla_net_slice_bytes(
            b, 1, close as u64));
        let port = __sla_net_parse_port(
            b, close as u64 + 2, n);
        if port < 0 {
            return Err(__sla_net_invalid_input());
        };
        match __sla_net_parse_ip(&ip_str) {
            Ok(ip) => {
                return Ok(__SlaNetSocketAddr {
                    ip: ip, port: port as u16
                });
            },
            Err(e) => {
                return Err(e);
            },
        };
    };
    let colon: i64 = -1;
    let i: u64 = 0;
    while i < n {
        if b[i as usize] == 58 {
            colon = i as i64;
        };
        i = i + 1;
    }
    if colon <= 0 {
        return Err(__sla_net_invalid_input());
    };
    let ip_str = __sla_str_from_bytes(
        &__sla_net_slice_bytes(b, 0, colon as u64));
    let port = __sla_net_parse_port(b, colon as u64 + 1, n);
    if port < 0 {
        return Err(__sla_net_invalid_input());
    };
    match __sla_net_parse_ip(&ip_str) {
        Ok(ip) => {
            return Ok(__SlaNetSocketAddr {
                ip: ip, port: port as u16
            });
        },
        Err(e) => {
            return Err(e);
        },
    };
    return Err(__sla_net_invalid_input());
}
fn __sla_net_slice_bytes(b: &[u8], lo: u64, hi: u64) -> Vec<u8> {
    let out: Vec<u8> = Vec::new();
    let i = lo;
    while i < hi {
        out.push(b[i as usize]);
        i = i + 1;
    }
    return out;
}
fn __sla_net_parse_port(b: &[u8], lo: u64, hi: u64) -> i64 {
    if lo >= hi {
        return -1;
    };
    let v: u64 = 0;
    let i = lo;
    while i < hi {
        let c = b[i as usize];
        if c < 48 || c > 57 {
            return -1;
        };
        v = v * 10 + (c as u64 - 48);
        if v > 65535 {
            return -1;
        };
        i = i + 1;
    }
    return v as i64;
}
// Split a "host:port" / "[v6]:port" string for the *_str
// arms, which hand the host part to the runtime externs
// (so hostnames resolve in the runtime, as Rust's
// ToSocketAddrs for &str does).
fn __sla_net_split_host_port(
    s: &str
) -> Result<(String, u32), __SlaIoError> {
    let b = s.as_bytes();
    let n = b.len() as u64;
    if n == 0 {
        return Err(__sla_net_invalid_input());
    };
    if b[0] == 91 {
        let close: i64 = -1;
        let i: u64 = 1;
        while i < n {
            if b[i as usize] == 93 {
                close = i as i64;
                i = n;
            } else {
                i = i + 1;
            };
        }
        if close < 0 || close as u64 + 1 >= n
            || b[close as usize + 1] != 58 {
            return Err(__sla_net_invalid_input());
        };
        let port = __sla_net_parse_port(
            b, close as u64 + 2, n);
        if port < 0 {
            return Err(__sla_net_invalid_input());
        };
        let host = __sla_str_from_bytes(
            &__sla_net_slice_bytes(b, 1, close as u64));
        return Ok((host, port as u32));
    };
    let colon: i64 = -1;
    let i: u64 = 0;
    while i < n {
        if b[i as usize] == 58 {
            colon = i as i64;
        };
        i = i + 1;
    }
    if colon <= 0 {
        return Err(__sla_net_invalid_input());
    };
    let port = __sla_net_parse_port(b, colon as u64 + 1, n);
    if port < 0 {
        return Err(__sla_net_invalid_input());
    };
    let host = __sla_str_from_bytes(
        &__sla_net_slice_bytes(b, 0, colon as u64));
    return Ok((host, port as u32));
}
fn __sla_net_addr_from_handle(
    h: u64
) -> Result<__SlaNetSocketAddr, __SlaIoError> {
    if h == 0 {
        return Err(__sla_net_invalid_input());
    };
    let port = sa_net_addr_port(h);
    let p = sa_net_addr_host(h);
    let n = sa_net_addr_host_len(h);
    let bytes: Vec<u8> = Vec::new();
    let j: i64 = 0;
    while j < n as i64 {
        bytes.push(unsafe { PTR_BYTE_AT(p, j) });
        j = j + 1;
    }
    let host = __sla_str_from_bytes(&bytes);
    let frc = sa_net_addr_free(h);
    if frc != 0 {
    };
    match __sla_net_parse_ip(&host) {
        Ok(ip) => {
            return Ok(__SlaNetSocketAddr {
                ip: ip, port: port as u16
            });
        },
        Err(e) => {
            return Err(e);
        },
    };
    return Err(__sla_net_invalid_input());
}
fn __sla_net_set_timeout(
    handle: u64, optname: u32, timeout: Option<__SlaDuration>
) -> Result<(), __SlaIoError> {
    if handle == 0 {
        return Err(__sla_net_not_connected());
    };
    let sec: i64 = 0;
    let usec: i64 = 0;
    match timeout {
        Some(d) => {
            if d.ns == 0 {
                // Rust: a zero timeout is InvalidInput
                return Err(__sla_net_invalid_input());
            };
            sec = (d.ns / 1000000000) as i64;
            usec = ((d.ns % 1000000000) / 1000) as i64;
        },
        None => {
        },
    };
    let tv: [i64; 2] = [sec, usec];
    let rc = sa_std_net_socket_setsockopt(
        handle, 1, optname, tv.as_ptr(), 16);
    return __sla_net_status(rc);
}
fn __sla_net_timeout_ns(
    timeout: Option<__SlaDuration>
) -> u64 {
    match timeout {
        Some(d) => {
            return d.ns;
        },
        None => {
            return 0;
        },
    };
    return 0;
}
fn __sla_net_as_raw(handle: u64) -> i32 {
    if handle == 0 {
        return -1;
    };
    let raw: i32 = -1;
    let rc = sa_std_fd_as_raw(handle, &raw);
    if rc != 0 {
        return -1;
    };
    return raw;
}
fn __sla_net_ip_from_v4(a: __SlaNetIpv4Addr) -> __Rt2saIpAddr {
    return __Rt2saIpAddr::V4(a.a, a.b, a.c, a.d);
}
fn __sla_net_ip_from_v6(a: __SlaNetIpv6Addr) -> __Rt2saIpAddr {
    return __Rt2saIpAddr::V6(
        a.g0, a.g1, a.g2, a.g3, a.g4, a.g5, a.g6, a.g7);
}
impl __SlaNetShutdown {
    fn debug(self) -> String {
        match self {
            __SlaNetShutdown::Read => {
                return "Read";
            },
            __SlaNetShutdown::Write => {
                return "Write";
            },
            __SlaNetShutdown::Both => {
                return "Both";
            },
        };
        return "Both";
    }
}
impl __SlaNetIpv4Addr {
    fn new(a: u8, b: u8, c: u8, d: u8) -> __SlaNetIpv4Addr {
        return __SlaNetIpv4Addr { a: a, b: b, c: c, d: d };
    }
    fn localhost() -> __SlaNetIpv4Addr {
        return __SlaNetIpv4Addr { a: 127, b: 0, c: 0, d: 1 };
    }
    fn unspecified() -> __SlaNetIpv4Addr {
        return __SlaNetIpv4Addr { a: 0, b: 0, c: 0, d: 0 };
    }
    fn broadcast() -> __SlaNetIpv4Addr {
        return __SlaNetIpv4Addr {
            a: 255, b: 255, c: 255, d: 255
        };
    }
    fn octets(self) -> [u8; 4] {
        return [self.a, self.b, self.c, self.d];
    }
    fn is_loopback(self) -> bool {
        return self.a == 127;
    }
    fn is_unspecified(self) -> bool {
        return self.a == 0 && self.b == 0
            && self.c == 0 && self.d == 0;
    }
    fn is_private(self) -> bool {
        if self.a == 10 {
            return true;
        };
        if self.a == 172 && self.b >= 16 && self.b <= 31 {
            return true;
        };
        if self.a == 192 && self.b == 168 {
            return true;
        };
        return false;
    }
    fn is_broadcast(self) -> bool {
        return self.a == 255 && self.b == 255
            && self.c == 255 && self.d == 255;
    }
    fn is_multicast(self) -> bool {
        return self.a >= 224 && self.a <= 239;
    }
    fn display(self) -> String {
        return __sla_net_ip_string(
            __Rt2saIpAddr::V4(self.a, self.b, self.c, self.d));
    }
    fn debug(self) -> String {
        return self.display();
    }
    fn to_string(self) -> String {
        return self.display();
    }
}
impl __SlaNetIpv6Addr {
    fn new(
        g0: u16, g1: u16, g2: u16, g3: u16,
        g4: u16, g5: u16, g6: u16, g7: u16
    ) -> __SlaNetIpv6Addr {
        return __SlaNetIpv6Addr {
            g0: g0, g1: g1, g2: g2, g3: g3,
            g4: g4, g5: g5, g6: g6, g7: g7
        };
    }
    fn localhost() -> __SlaNetIpv6Addr {
        return __SlaNetIpv6Addr {
            g0: 0, g1: 0, g2: 0, g3: 0,
            g4: 0, g5: 0, g6: 0, g7: 1
        };
    }
    fn unspecified() -> __SlaNetIpv6Addr {
        return __SlaNetIpv6Addr {
            g0: 0, g1: 0, g2: 0, g3: 0,
            g4: 0, g5: 0, g6: 0, g7: 0
        };
    }
    fn segments(self) -> [u16; 8] {
        return [
            self.g0, self.g1, self.g2, self.g3,
            self.g4, self.g5, self.g6, self.g7
        ];
    }
    fn is_loopback(self) -> bool {
        return self.g0 == 0 && self.g1 == 0 && self.g2 == 0
            && self.g3 == 0 && self.g4 == 0 && self.g5 == 0
            && self.g6 == 0 && self.g7 == 1;
    }
    fn is_unspecified(self) -> bool {
        return self.g0 == 0 && self.g1 == 0 && self.g2 == 0
            && self.g3 == 0 && self.g4 == 0 && self.g5 == 0
            && self.g6 == 0 && self.g7 == 0;
    }
    fn is_multicast(self) -> bool {
        return (self.g0 & 65280) == 65280;
    }
    fn display(self) -> String {
        return __sla_net_ip_string(__Rt2saIpAddr::V6(
            self.g0, self.g1, self.g2, self.g3,
            self.g4, self.g5, self.g6, self.g7));
    }
    fn debug(self) -> String {
        return self.display();
    }
    fn to_string(self) -> String {
        return self.display();
    }
}
impl __Rt2saIpAddr {
    fn is_ipv4(self) -> bool {
        match self {
            __Rt2saIpAddr::V4(a, b, c, d) => {
                return true;
            },
            __Rt2saIpAddr::V6(g0, g1, g2, g3, g4, g5, g6, g7) => {
                return false;
            },
        };
        return false;
    }
    fn is_ipv6(self) -> bool {
        return !self.is_ipv4();
    }
    fn is_loopback(self) -> bool {
        match self {
            __Rt2saIpAddr::V4(a, b, c, d) => {
                return a == 127;
            },
            __Rt2saIpAddr::V6(g0, g1, g2, g3, g4, g5, g6, g7) => {
                return g0 == 0 && g1 == 0 && g2 == 0 && g3 == 0
                    && g4 == 0 && g5 == 0 && g6 == 0 && g7 == 1;
            },
        };
        return false;
    }
    fn is_unspecified(self) -> bool {
        match self {
            __Rt2saIpAddr::V4(a, b, c, d) => {
                return a == 0 && b == 0 && c == 0 && d == 0;
            },
            __Rt2saIpAddr::V6(g0, g1, g2, g3, g4, g5, g6, g7) => {
                return g0 == 0 && g1 == 0 && g2 == 0 && g3 == 0
                    && g4 == 0 && g5 == 0 && g6 == 0 && g7 == 0;
            },
        };
        return false;
    }
    fn is_multicast(self) -> bool {
        match self {
            __Rt2saIpAddr::V4(a, b, c, d) => {
                return a >= 224 && a <= 239;
            },
            __Rt2saIpAddr::V6(g0, g1, g2, g3, g4, g5, g6, g7) => {
                return (g0 & 65280) == 65280;
            },
        };
        return false;
    }
    fn display(self) -> String {
        return __sla_net_ip_string(self);
    }
    fn debug(self) -> String {
        return self.display();
    }
    fn to_string(self) -> String {
        return self.display();
    }
}
impl __SlaNetSocketAddr {
    fn new(ip: __Rt2saIpAddr, port: u16) -> __SlaNetSocketAddr {
        return __SlaNetSocketAddr { ip: ip, port: port };
    }
    fn ip(self) -> __Rt2saIpAddr {
        return self.ip;
    }
    fn port(self) -> u16 {
        return self.port;
    }
    fn set_ip(&mut self, ip: __Rt2saIpAddr) {
        self.ip = ip;
    }
    fn set_port(&mut self, port: u16) {
        self.port = port;
    }
    fn is_ipv4(self) -> bool {
        return self.ip.is_ipv4();
    }
    fn is_ipv6(self) -> bool {
        return self.ip.is_ipv6();
    }
    fn display(self) -> String {
        let out: Vec<u8> = Vec::new();
        if self.ip.is_ipv6() {
            out.push(91);
            __sla_net_push_ip(&mut out, self.ip);
            out.push(93);
        } else {
            __sla_net_push_ip(&mut out, self.ip);
        };
        out.push(58);
        __sla_net_push_u64(&mut out, self.port as u64);
        return __sla_str_from_bytes(&out);
    }
    fn debug(self) -> String {
        return self.display();
    }
    fn to_string(self) -> String {
        return self.display();
    }
}
impl __SlaIoError {
    fn display(self) -> String {
        // Rust io::Error Display for an OS error:
        // "<strerror> (os error <errno>)".  The modelled
        // error carries no custom message, so library
        // errors (code 0) render by kind.
        let msg = "";
        if self.code == 0 {
            match self.kind {
                20 => {
                    msg = "invalid input parameter";
                },
                21 => {
                    msg = "invalid data";
                },
                23 => {
                    msg = "failed to write whole buffer";
                },
                37 => {
                    msg = "failed to fill whole buffer";
                },
                _ => {
                    msg = "other error";
                },
            };
            return msg;
        };
        match self.code {
            1 => { msg = "Operation not permitted"; },
            2 => { msg = "No such file or directory"; },
            4 => { msg = "Interrupted system call"; },
            5 => { msg = "Input/output error"; },
            9 => { msg = "Bad file descriptor"; },
            11 => { msg = "Resource temporarily unavailable"; },
            13 => { msg = "Permission denied"; },
            17 => { msg = "File exists"; },
            22 => { msg = "Invalid argument"; },
            24 => { msg = "Too many open files"; },
            32 => { msg = "Broken pipe"; },
            36 => { msg = "File name too long"; },
            39 => { msg = "Directory not empty"; },
            40 => { msg = "Too many levels of symbolic links"; },
            61 => { msg = "No data available"; },
            89 => { msg = "Destination address required"; },
            95 => { msg = "Operation not supported"; },
            98 => { msg = "Address already in use"; },
            99 => { msg = "Cannot assign requested address"; },
            100 => { msg = "Network is down"; },
            101 => { msg = "Network is unreachable"; },
            103 => {
                msg = "Software caused connection abort";
            },
            104 => { msg = "Connection reset by peer"; },
            107 => {
                msg = "Transport endpoint is not connected";
            },
            110 => { msg = "Connection timed out"; },
            111 => { msg = "Connection refused"; },
            113 => { msg = "No route to host"; },
            _ => { msg = "OS error"; },
        };
        let out: Vec<u8> = Vec::new();
        __sla_push_bytes(&mut out, msg.as_bytes());
        __sla_push_bytes(&mut out, " (os error ".as_bytes());
        if self.code < 0 {
            out.push(45);
            __sla_net_push_u64(
                &mut out, (0 - self.code) as u64);
        } else {
            __sla_net_push_u64(&mut out, self.code as u64);
        };
        out.push(41);
        return __sla_str_from_bytes(&out);
    }
    fn to_string(self) -> String {
        return self.display();
    }
}
impl __SlaNetTcpStream {
    fn connect(
        addr: __SlaNetSocketAddr
    ) -> Result<__SlaNetTcpStream, __SlaIoError> {
        let host = __sla_net_ip_string(addr.ip);
        let h: u64 = 0;
        let rc = sa_std_net_tcp_connect(
            STR_PTR(host), host.len() as u64,
            addr.port as u32, &h);
        if rc != 0 {
            return Err(__sla_io_last_error());
        };
        return Ok(__SlaNetTcpStream {
            inner: Rc::new(__SlaNetStreamFd {
                handle: h, fd: __sla_net_as_raw(h), ttl: 64,
                read_timeout_ns: 0,
                write_timeout_ns: 0
            })
        });
    }
    fn connect_str(
        s: &str
    ) -> Result<__SlaNetTcpStream, __SlaIoError> {
        match __sla_net_split_host_port(s) {
            Ok((host, port)) => {
                let h: u64 = 0;
                let rc = sa_std_net_tcp_connect(
                    STR_PTR(host), host.len() as u64,
                    port, &h);
                if rc != 0 {
                    return Err(__sla_io_last_error());
                };
                return Ok(__SlaNetTcpStream {
                    inner: Rc::new(__SlaNetStreamFd {
                        handle: h, fd: __sla_net_as_raw(h), ttl: 64,
                        read_timeout_ns: 0,
                        write_timeout_ns: 0
                    })
                });
            },
            Err(e) => {
                return Err(e);
            },
        };
        return Err(__sla_net_invalid_input());
    }
    fn connect_timeout(
        addr: __SlaNetSocketAddr, timeout: __SlaDuration
    ) -> Result<__SlaNetTcpStream, __SlaIoError> {
        let host = __sla_net_ip_string(addr.ip);
        let h: u64 = 0;
        let rc = sa_std_net_tcp_connect_timeout(
            STR_PTR(host), host.len() as u64,
            addr.port as u32, timeout.ns, &h);
        if rc != 0 {
            return Err(__sla_io_last_error());
        };
        return Ok(__SlaNetTcpStream {
            inner: Rc::new(__SlaNetStreamFd {
                handle: h, fd: __sla_net_as_raw(h), ttl: 64,
                read_timeout_ns: 0,
                write_timeout_ns: 0
            })
        });
    }
    fn connect_timeout_str(
        s: &str, timeout: __SlaDuration
    ) -> Result<__SlaNetTcpStream, __SlaIoError> {
        match __sla_net_split_host_port(s) {
            Ok((host, port)) => {
                let h: u64 = 0;
                let rc = sa_std_net_tcp_connect_timeout(
                    STR_PTR(host), host.len() as u64,
                    port, timeout.ns, &h);
                if rc != 0 {
                    return Err(__sla_io_last_error());
                };
                return Ok(__SlaNetTcpStream {
                    inner: Rc::new(__SlaNetStreamFd {
                        handle: h, fd: __sla_net_as_raw(h), ttl: 64,
                        read_timeout_ns: 0,
                        write_timeout_ns: 0
                    })
                });
            },
            Err(e) => {
                return Err(e);
            },
        };
        return Err(__sla_net_invalid_input());
    }
    fn from_raw_fd(fd: i32) -> __SlaNetTcpStream {
        let h: u64 = 0;
        let rc = sa_std_net_tcp_stream_from_raw_fd(fd, &h);
        if rc != 0 {
            h = 0;
        };
        return __SlaNetTcpStream {
            inner: Rc::new(__SlaNetStreamFd {
                handle: h, fd: fd, ttl: 64,
                read_timeout_ns: 0,
                write_timeout_ns: 0
            })
        };
    }
    fn as_raw_fd(&self) -> i32 {
        let raw = __sla_net_as_raw((*self.inner).handle); if raw < 0 { return (*self.inner).fd; }; return raw;
    }
    fn into_raw_fd(&self) -> i32 {
        let fd = self.as_raw_fd();
        (*self.inner).handle = 0;
        return fd;
    }
    fn try_clone(
        &self
    ) -> Result<__SlaNetTcpStream, __SlaIoError> {
        let handle = (*self.inner).handle;
        if handle == 0 {
            return Err(__sla_net_not_connected());
        };
        let h: u64 = 0;
        let rc = sa_std_net_tcp_stream_try_clone(handle, &h);
        if rc != 0 {
            return Err(__sla_io_last_error());
        };
        return Ok(__SlaNetTcpStream {
            inner: Rc::new(__SlaNetStreamFd {
                handle: h, fd: __sla_net_as_raw(h), ttl: 64,
                read_timeout_ns: (*self.inner).read_timeout_ns,
                write_timeout_ns: (*self.inner).write_timeout_ns
            })
        });
    }
    fn read(
        &self, buf: &mut [u8]
    ) -> Result<u64, __SlaIoError> {
        let handle = (*self.inner).handle;
        if handle == 0 {
            return Err(__sla_net_not_connected());
        };
        if buf.len() == 0 {
            return Ok(0);
        };
        let n: u64 = 0;
        let rc = sa_std_net_tcp_stream_read(
            handle, buf.as_ptr(), buf.len() as u64, &n);
        if rc != 0 {
            return Err(__sla_io_last_error());
        };
        return Ok(n);
    }
    fn peek(
        &self, buf: &mut [u8]
    ) -> Result<u64, __SlaIoError> {
        let handle = (*self.inner).handle;
        if handle == 0 {
            return Err(__sla_net_not_connected());
        };
        if buf.len() == 0 {
            return Ok(0);
        };
        let n: u64 = 0;
        let rc = sa_std_net_tcp_stream_peek(
            handle, buf.as_ptr(), buf.len() as u64, &n);
        if rc != 0 {
            return Err(__sla_io_last_error());
        };
        return Ok(n);
    }
    fn read_exact(
        &self, buf: &mut [u8]
    ) -> Result<(), __SlaIoError> {
        let off: u64 = 0;
        let total = buf.len() as u64;
        while off < total {
            let rest = buf[off as usize..];
            match self.read(&mut rest) {
                Ok(0) => {
                    return Err(__SlaIoError {
                        code: 0, kind: 37
                    });
                },
                Ok(n) => {
                    off = off + n;
                },
                Err(e) => {
                    if e.kind != 35 {
                        return Err(e);
                    };
                },
            };
        }
        return Ok(());
    }
    fn read_to_end(
        &self, buf: &mut Vec<u8>
    ) -> Result<u64, __SlaIoError> {
        let start = buf.len() as u64;
        let chunk: [u8; 8192] = [0; 8192];
        let done: bool = false;
        while !done {
            match self.read(&mut chunk) {
                Ok(0) => {
                    done = true;
                },
                Ok(n) => {
                    let j: u64 = 0;
                    while j < n {
                        buf.push(chunk[j as usize]);
                        j = j + 1;
                    }
                },
                Err(e) => {
                    if e.kind != 35 {
                        return Err(e);
                    };
                },
            };
        }
        return Ok(buf.len() as u64 - start);
    }
    fn write(
        &self, buf: &[u8]
    ) -> Result<u64, __SlaIoError> {
        let handle = (*self.inner).handle;
        if handle == 0 {
            return Err(__sla_net_not_connected());
        };
        if buf.len() == 0 {
            return Ok(0);
        };
        let n: u64 = 0;
        let rc = sa_std_net_tcp_stream_write(
            handle, buf.as_ptr(), buf.len() as u64, &n);
        if rc != 0 {
            return Err(__sla_io_last_error());
        };
        return Ok(n);
    }
    fn write_all(
        &self, buf: &[u8]
    ) -> Result<(), __SlaIoError> {
        let off: u64 = 0;
        let total = buf.len() as u64;
        while off < total {
            let rest = buf[off as usize..];
            match self.write(rest) {
                Ok(0) => {
                    return Err(__SlaIoError {
                        code: 0, kind: 23
                    });
                },
                Ok(n) => {
                    off = off + n;
                },
                Err(e) => {
                    if e.kind != 35 {
                        return Err(e);
                    };
                },
            };
        }
        return Ok(());
    }
    fn flush(&self) -> Result<(), __SlaIoError> {
        return Ok(());
    }
    fn shutdown(
        &self, how: __SlaNetShutdown
    ) -> Result<(), __SlaIoError> {
        let handle = (*self.inner).handle;
        if handle == 0 {
            return Err(__sla_net_not_connected());
        };
        let code: u32 = 2;
        match how {
            __SlaNetShutdown::Read => {
                code = 0;
            },
            __SlaNetShutdown::Write => {
                code = 1;
            },
            __SlaNetShutdown::Both => {
                code = 2;
            },
        };
        let rc = sa_net_tcp_stream_shutdown(handle, code);
        return __sla_net_status(rc);
    }
    fn set_nonblocking(
        &self, nonblocking: bool
    ) -> Result<(), __SlaIoError> {
        let handle = (*self.inner).handle;
        if handle == 0 {
            return Err(__sla_net_not_connected());
        };
        let on: i32 = 0;
        if nonblocking {
            on = 1;
        };
        let rc = sa_std_net_tcp_stream_set_nonblocking(
            handle, on);
        return __sla_net_status(rc);
    }
    fn set_read_timeout(
        &self, timeout: Option<__SlaDuration>
    ) -> Result<(), __SlaIoError> {
        let handle = (*self.inner).handle;
        match __sla_net_set_timeout(handle, 20, timeout) {
            Ok(()) => {
                (*self.inner).read_timeout_ns =
                    __sla_net_timeout_ns(timeout);
                return Ok(());
            },
            Err(e) => {
                return Err(e);
            },
        };
        return Ok(());
    }
    fn set_write_timeout(
        &self, timeout: Option<__SlaDuration>
    ) -> Result<(), __SlaIoError> {
        let handle = (*self.inner).handle;
        match __sla_net_set_timeout(handle, 21, timeout) {
            Ok(()) => {
                (*self.inner).write_timeout_ns =
                    __sla_net_timeout_ns(timeout);
                return Ok(());
            },
            Err(e) => {
                return Err(e);
            },
        };
        return Ok(());
    }
    fn read_timeout(
        &self
    ) -> Result<Option<__SlaDuration>, __SlaIoError> {
        let ns = (*self.inner).read_timeout_ns;
        if ns == 0 {
            return Ok(None);
        };
        return Ok(Some(__SlaDuration { ns: ns }));
    }
    fn write_timeout(
        &self
    ) -> Result<Option<__SlaDuration>, __SlaIoError> {
        let ns = (*self.inner).write_timeout_ns;
        if ns == 0 {
            return Ok(None);
        };
        return Ok(Some(__SlaDuration { ns: ns }));
    }
    fn set_nodelay(
        &self, nodelay: bool
    ) -> Result<(), __SlaIoError> {
        let handle = (*self.inner).handle;
        if handle == 0 {
            return Err(__sla_net_not_connected());
        };
        let on: i32 = 0;
        if nodelay {
            on = 1;
        };
        let rc = sa_std_net_tcp_stream_set_nodelay(handle, on);
        return __sla_net_status(rc);
    }
    fn nodelay(&self) -> Result<bool, __SlaIoError> {
        let handle = (*self.inner).handle;
        if handle == 0 {
            return Err(__sla_net_not_connected());
        };
        let enabled: i32 = 0;
        let rc = sa_std_net_tcp_stream_nodelay(
            handle, &enabled);
        if rc != 0 {
            return Err(__sla_io_last_error());
        };
        return Ok(enabled != 0);
    }
    fn set_ttl(&self, ttl: u32) -> Result<(), __SlaIoError> {
        let handle = (*self.inner).handle;
        if handle == 0 {
            return Err(__sla_net_not_connected());
        };
        let rc = sa_std_net_tcp_stream_set_ttl(handle, ttl); if rc == 0 { (*self.inner).ttl = ttl; };
        return __sla_net_status(rc);
    }
    fn ttl(&self) -> Result<u32, __SlaIoError> {
        let handle = (*self.inner).handle;
        if handle == 0 {
            return Err(__sla_net_not_connected());
        };
        return Ok((*self.inner).ttl);
    }
    fn peer_addr(
        &self
    ) -> Result<__SlaNetSocketAddr, __SlaIoError> {
        let handle = (*self.inner).handle;
        if handle == 0 {
            return Err(__sla_net_not_connected());
        };
        let h: u64 = 0;
        let rc = sa_std_net_tcp_stream_peer_addr(handle, &h);
        if rc != 0 {
            return Err(__sla_io_last_error());
        };
        return __sla_net_addr_from_handle(h);
    }
    fn local_addr(
        &self
    ) -> Result<__SlaNetSocketAddr, __SlaIoError> {
        let handle = (*self.inner).handle;
        if handle == 0 {
            return Err(__sla_net_not_connected());
        };
        let h: u64 = 0;
        let rc = sa_std_net_tcp_stream_local_addr(handle, &h);
        if rc != 0 {
            return Err(__sla_io_last_error());
        };
        return __sla_net_addr_from_handle(h);
    }
    fn take_error(
        &self
    ) -> Result<Option<__SlaIoError>, __SlaIoError> {
        let handle = (*self.inner).handle;
        if handle == 0 {
            return Err(__sla_net_not_connected());
        };
        let code: i32 = 0;
        let rc = sa_std_net_tcp_stream_take_error(
            handle, &code);
        if rc != 0 {
            return Err(__sla_io_last_error());
        };
        if code == 0 {
            return Ok(None);
        };
        return Ok(Some(__SlaIoError {
            code: code, kind: __sla_io_kind_of(code)
        }));
    }
    fn debug(&self) -> String {
        let out: Vec<u8> = Vec::new();
        __sla_push_bytes(
            &mut out, "TcpStream { addr: ".as_bytes());
        match self.local_addr() {
            Ok(a) => {
                __sla_push_bytes(
                    &mut out, a.display().as_bytes());
            },
            Err(e) => {
                __sla_push_bytes(&mut out, "?".as_bytes());
            },
        };
        __sla_push_bytes(&mut out, ", peer: ".as_bytes());
        match self.peer_addr() {
            Ok(a) => {
                __sla_push_bytes(
                    &mut out, a.display().as_bytes());
            },
            Err(e) => {
                __sla_push_bytes(&mut out, "?".as_bytes());
            },
        };
        __sla_push_bytes(&mut out, " }".as_bytes());
        return __sla_str_from_bytes(&out);
    }
}
impl __SlaNetTcpListener {
    fn bind(
        addr: __SlaNetSocketAddr
    ) -> Result<__SlaNetTcpListener, __SlaIoError> {
        let host = __sla_net_ip_string(addr.ip);
        let h: u64 = 0;
        let bound: u32 = 0;
        let rc = sa_std_net_tcp_listen(
            STR_PTR(host), host.len() as u64,
            addr.port as u32, &h, &bound);
        if rc != 0 {
            return Err(__sla_io_last_error());
        };
        return Ok(__SlaNetTcpListener {
            inner: Rc::new(__SlaNetListenerFd { handle: h, fd: __sla_net_as_raw(h), ttl: 64 })
        });
    }
    fn bind_str(
        s: &str
    ) -> Result<__SlaNetTcpListener, __SlaIoError> {
        match __sla_net_split_host_port(s) {
            Ok((host, port)) => {
                let h: u64 = 0;
                let bound: u32 = 0;
                let rc = sa_std_net_tcp_listen(
                    STR_PTR(host), host.len() as u64,
                    port, &h, &bound);
                if rc != 0 {
                    return Err(__sla_io_last_error());
                };
                return Ok(__SlaNetTcpListener {
                    inner: Rc::new(
                        __SlaNetListenerFd { handle: h, fd: __sla_net_as_raw(h), ttl: 64 })
                });
            },
            Err(e) => {
                return Err(e);
            },
        };
        return Err(__sla_net_invalid_input());
    }
    fn from_raw_fd(fd: i32) -> __SlaNetTcpListener {
        let h: u64 = 0;
        let rc = sa_std_net_tcp_listener_from_raw_fd(fd, &h);
        if rc != 0 {
            h = 0;
        };
        return __SlaNetTcpListener {
            inner: Rc::new(__SlaNetListenerFd { handle: h, fd: fd, ttl: 64 })
        };
    }
    fn as_raw_fd(&self) -> i32 {
        let raw = __sla_net_as_raw((*self.inner).handle); if raw < 0 { return (*self.inner).fd; }; return raw;
    }
    fn into_raw_fd(&self) -> i32 {
        let fd = self.as_raw_fd();
        (*self.inner).handle = 0;
        return fd;
    }
    fn try_clone(
        &self
    ) -> Result<__SlaNetTcpListener, __SlaIoError> {
        let handle = (*self.inner).handle;
        if handle == 0 {
            return Err(__sla_net_not_connected());
        };
        let h: u64 = 0;
        let rc = sa_std_net_tcp_listener_try_clone(handle, &h);
        if rc != 0 {
            return Err(__sla_io_last_error());
        };
        return Ok(__SlaNetTcpListener {
            inner: Rc::new(__SlaNetListenerFd { handle: h, fd: __sla_net_as_raw(h), ttl: 64 })
        });
    }
    fn accept(
        &self
    ) -> Result<
        (__SlaNetTcpStream, __SlaNetSocketAddr), __SlaIoError
    > {
        let handle = (*self.inner).handle;
        if handle == 0 {
            return Err(__sla_net_not_connected());
        };
        let h: u64 = 0;
        let rc = sa_std_net_tcp_accept(handle, &h);
        if rc != 0 {
            return Err(__sla_io_last_error());
        };
        let stream = __SlaNetTcpStream {
            inner: Rc::new(__SlaNetStreamFd {
                handle: h, fd: __sla_net_as_raw(h), ttl: 64,
                read_timeout_ns: 0,
                write_timeout_ns: 0
            })
        };
        match stream.peer_addr() {
            Ok(peer) => {
                return Ok((stream, peer));
            },
            Err(e) => {
                return Err(e);
            },
        };
        return Err(__sla_net_not_connected());
    }
    fn local_addr(
        &self
    ) -> Result<__SlaNetSocketAddr, __SlaIoError> {
        let handle = (*self.inner).handle;
        if handle == 0 {
            return Err(__sla_net_not_connected());
        };
        let h: u64 = 0;
        let rc = sa_std_net_tcp_listener_local_addr(
            handle, &h);
        if rc != 0 {
            return Err(__sla_io_last_error());
        };
        return __sla_net_addr_from_handle(h);
    }
    fn set_nonblocking(
        &self, nonblocking: bool
    ) -> Result<(), __SlaIoError> {
        let handle = (*self.inner).handle;
        if handle == 0 {
            return Err(__sla_net_not_connected());
        };
        let on: i32 = 0;
        if nonblocking {
            on = 1;
        };
        let rc = sa_std_net_tcp_listener_set_nonblocking(
            handle, on);
        return __sla_net_status(rc);
    }
    fn set_ttl(&self, ttl: u32) -> Result<(), __SlaIoError> {
        let handle = (*self.inner).handle;
        if handle == 0 {
            return Err(__sla_net_not_connected());
        };
        let rc = sa_std_net_tcp_listener_set_ttl(handle, ttl);
        if rc == 0 {
            (*self.inner).ttl = ttl;
        };
        return __sla_net_status(rc);
    }
    fn ttl(&self) -> Result<u32, __SlaIoError> {
        // sart listener ttl getter returns 0; the stored
        // value (default 64, updated by set_ttl) is the
        // modelled reading.
        if (*self.inner).handle == 0 {
            return Err(__sla_net_not_connected());
        };
        return Ok((*self.inner).ttl);
    }
    fn debug(&self) -> String {
        let out: Vec<u8> = Vec::new();
        __sla_push_bytes(
            &mut out, "TcpListener { addr: ".as_bytes());
        match self.local_addr() {
            Ok(a) => {
                __sla_push_bytes(
                    &mut out, a.display().as_bytes());
            },
            Err(e) => {
                __sla_push_bytes(&mut out, "?".as_bytes());
            },
        };
        __sla_push_bytes(&mut out, " }".as_bytes());
        return __sla_str_from_bytes(&out);
    }
}
impl __SlaNetUdpSocket {
    fn bind(
        addr: __SlaNetSocketAddr
    ) -> Result<__SlaNetUdpSocket, __SlaIoError> {
        let host = __sla_net_ip_string(addr.ip);
        let h: u64 = 0;
        let rc = sa_std_net_udp_bind(
            STR_PTR(host), host.len() as u64,
            addr.port as u32, &h);
        if rc != 0 {
            return Err(__sla_io_last_error());
        };
        return Ok(__SlaNetUdpSocket {
            inner: Rc::new(__SlaNetUdpFd {
                handle: h, fd: __sla_net_as_raw(h), ttl: 64,
                read_timeout_ns: 0,
                write_timeout_ns: 0
            })
        });
    }
    fn bind_str(
        s: &str
    ) -> Result<__SlaNetUdpSocket, __SlaIoError> {
        match __sla_net_split_host_port(s) {
            Ok((host, port)) => {
                let h: u64 = 0;
                let rc = sa_std_net_udp_bind(
                    STR_PTR(host), host.len() as u64,
                    port, &h);
                if rc != 0 {
                    return Err(__sla_io_last_error());
                };
                return Ok(__SlaNetUdpSocket {
                    inner: Rc::new(__SlaNetUdpFd {
                        handle: h, fd: __sla_net_as_raw(h), ttl: 64,
                        read_timeout_ns: 0,
                        write_timeout_ns: 0
                    })
                });
            },
            Err(e) => {
                return Err(e);
            },
        };
        return Err(__sla_net_invalid_input());
    }
    fn from_raw_fd(fd: i32) -> __SlaNetUdpSocket {
        let h: u64 = 0;
        let rc = sa_std_net_udp_from_raw_fd(fd, &h);
        if rc != 0 {
            h = 0;
        };
        return __SlaNetUdpSocket {
            inner: Rc::new(__SlaNetUdpFd {
                handle: h, fd: fd, ttl: 64,
                read_timeout_ns: 0,
                write_timeout_ns: 0
            })
        };
    }
    fn as_raw_fd(&self) -> i32 {
        let raw = __sla_net_as_raw((*self.inner).handle); if raw < 0 { return (*self.inner).fd; }; return raw;
    }
    fn into_raw_fd(&self) -> i32 {
        let fd = self.as_raw_fd();
        (*self.inner).handle = 0;
        return fd;
    }
    fn try_clone(
        &self
    ) -> Result<__SlaNetUdpSocket, __SlaIoError> {
        let handle = (*self.inner).handle;
        if handle == 0 {
            return Err(__sla_net_not_connected());
        };
        let h: u64 = 0;
        let rc = sa_std_net_udp_try_clone(handle, &h);
        if rc != 0 {
            return Err(__sla_io_last_error());
        };
        return Ok(__SlaNetUdpSocket {
            inner: Rc::new(__SlaNetUdpFd {
                handle: h, fd: __sla_net_as_raw(h), ttl: 64,
                read_timeout_ns: (*self.inner).read_timeout_ns,
                write_timeout_ns: (*self.inner).write_timeout_ns
            })
        });
    }
    fn connect(
        &self, addr: __SlaNetSocketAddr
    ) -> Result<(), __SlaIoError> {
        let handle = (*self.inner).handle;
        if handle == 0 {
            return Err(__sla_net_not_connected());
        };
        let host = __sla_net_ip_string(addr.ip);
        let rc = sa_std_net_udp_connect(
            handle, STR_PTR(host), host.len() as u64,
            addr.port as u32);
        return __sla_net_status(rc);
    }
    fn send(
        &self, buf: &[u8]
    ) -> Result<u64, __SlaIoError> {
        let handle = (*self.inner).handle;
        if handle == 0 {
            return Err(__sla_net_not_connected());
        };
        let n: u64 = 0;
        let rc = sa_std_net_udp_send(
            handle, buf.as_ptr(), buf.len() as u64, &n);
        if rc != 0 {
            return Err(__sla_io_last_error());
        };
        return Ok(n);
    }
    fn recv(
        &self, buf: &mut [u8]
    ) -> Result<u64, __SlaIoError> {
        let handle = (*self.inner).handle;
        if handle == 0 {
            return Err(__sla_net_not_connected());
        };
        let n: u64 = 0;
        let rc = sa_std_net_udp_recv(
            handle, buf.as_ptr(), buf.len() as u64, &n);
        if rc != 0 {
            return Err(__sla_io_last_error());
        };
        return Ok(n);
    }
    fn peek(
        &self, buf: &mut [u8]
    ) -> Result<u64, __SlaIoError> {
        let handle = (*self.inner).handle;
        if handle == 0 {
            return Err(__sla_net_not_connected());
        };
        let n: u64 = 0;
        let rc = sa_std_net_udp_peek(
            handle, buf.as_ptr(), buf.len() as u64, &n);
        if rc != 0 {
            return Err(__sla_io_last_error());
        };
        return Ok(n);
    }
    fn send_to(
        &self, buf: &[u8], addr: __SlaNetSocketAddr
    ) -> Result<u64, __SlaIoError> {
        let handle = (*self.inner).handle;
        if handle == 0 {
            return Err(__sla_net_not_connected());
        };
        let host = __sla_net_ip_string(addr.ip);
        let n: u64 = 0;
        let rc = sa_std_net_udp_send_to(
            handle, buf.as_ptr(), buf.len() as u64,
            STR_PTR(host), host.len() as u64,
            addr.port as u32, &n);
        if rc != 0 {
            return Err(__sla_io_last_error());
        };
        return Ok(n);
    }
    fn recv_from(
        &self, buf: &mut [u8]
    ) -> Result<(u64, __SlaNetSocketAddr), __SlaIoError> {
        let handle = (*self.inner).handle;
        if handle == 0 {
            return Err(__sla_net_not_connected());
        };
        let n: u64 = 0;
        let h: u64 = 0;
        let rc = sa_std_net_udp_recv_from(
            handle, buf.as_ptr(), buf.len() as u64, &n, &h);
        if rc != 0 {
            return Err(__sla_io_last_error());
        };
        match __sla_net_addr_from_handle(h) {
            Ok(addr) => {
                return Ok((n, addr));
            },
            Err(e) => {
                return Err(e);
            },
        };
        return Err(__sla_net_invalid_input());
    }
    fn peek_from(
        &self, buf: &mut [u8]
    ) -> Result<(u64, __SlaNetSocketAddr), __SlaIoError> {
        let handle = (*self.inner).handle;
        if handle == 0 {
            return Err(__sla_net_not_connected());
        };
        let n: u64 = 0;
        let h: u64 = 0;
        let rc = sa_std_net_udp_peek_from(
            handle, buf.as_ptr(), buf.len() as u64, &n, &h);
        if rc != 0 {
            return Err(__sla_io_last_error());
        };
        match __sla_net_addr_from_handle(h) {
            Ok(addr) => {
                return Ok((n, addr));
            },
            Err(e) => {
                return Err(e);
            },
        };
        return Err(__sla_net_invalid_input());
    }
    fn local_addr(
        &self
    ) -> Result<__SlaNetSocketAddr, __SlaIoError> {
        let handle = (*self.inner).handle;
        if handle == 0 {
            return Err(__sla_net_not_connected());
        };
        let h: u64 = 0;
        let rc = sa_std_net_udp_local_addr(handle, &h);
        if rc != 0 {
            return Err(__sla_io_last_error());
        };
        return __sla_net_addr_from_handle(h);
    }
    fn peer_addr(
        &self
    ) -> Result<__SlaNetSocketAddr, __SlaIoError> {
        let handle = (*self.inner).handle;
        if handle == 0 {
            return Err(__sla_net_not_connected());
        };
        let h: u64 = 0;
        let rc = sa_std_net_udp_peer_addr(handle, &h);
        if rc != 0 {
            return Err(__sla_io_last_error());
        };
        return __sla_net_addr_from_handle(h);
    }
    fn set_nonblocking(
        &self, nonblocking: bool
    ) -> Result<(), __SlaIoError> {
        let handle = (*self.inner).handle;
        if handle == 0 {
            return Err(__sla_net_not_connected());
        };
        let on: i32 = 0;
        if nonblocking {
            on = 1;
        };
        let rc = sa_std_net_udp_set_nonblocking(handle, on);
        return __sla_net_status(rc);
    }
    fn set_read_timeout(
        &self, timeout: Option<__SlaDuration>
    ) -> Result<(), __SlaIoError> {
        let handle = (*self.inner).handle;
        match __sla_net_set_timeout(handle, 20, timeout) {
            Ok(()) => {
                (*self.inner).read_timeout_ns =
                    __sla_net_timeout_ns(timeout);
                return Ok(());
            },
            Err(e) => {
                return Err(e);
            },
        };
        return Ok(());
    }
    fn set_write_timeout(
        &self, timeout: Option<__SlaDuration>
    ) -> Result<(), __SlaIoError> {
        let handle = (*self.inner).handle;
        match __sla_net_set_timeout(handle, 21, timeout) {
            Ok(()) => {
                (*self.inner).write_timeout_ns =
                    __sla_net_timeout_ns(timeout);
                return Ok(());
            },
            Err(e) => {
                return Err(e);
            },
        };
        return Ok(());
    }
    fn read_timeout(
        &self
    ) -> Result<Option<__SlaDuration>, __SlaIoError> {
        let ns = (*self.inner).read_timeout_ns;
        if ns == 0 {
            return Ok(None);
        };
        return Ok(Some(__SlaDuration { ns: ns }));
    }
    fn write_timeout(
        &self
    ) -> Result<Option<__SlaDuration>, __SlaIoError> {
        let ns = (*self.inner).write_timeout_ns;
        if ns == 0 {
            return Ok(None);
        };
        return Ok(Some(__SlaDuration { ns: ns }));
    }
    fn set_broadcast(
        &self, broadcast: bool
    ) -> Result<(), __SlaIoError> {
        let handle = (*self.inner).handle;
        if handle == 0 {
            return Err(__sla_net_not_connected());
        };
        let on: i32 = 0;
        if broadcast {
            on = 1;
        };
        let rc = sa_std_net_udp_set_broadcast(handle, on);
        return __sla_net_status(rc);
    }
    fn broadcast(&self) -> Result<bool, __SlaIoError> {
        let handle = (*self.inner).handle;
        if handle == 0 {
            return Err(__sla_net_not_connected());
        };
        let enabled: i32 = 0;
        let rc = sa_std_net_udp_broadcast(handle, &enabled);
        if rc != 0 {
            return Err(__sla_io_last_error());
        };
        return Ok(enabled != 0);
    }
    fn set_ttl(&self, ttl: u32) -> Result<(), __SlaIoError> {
        let handle = (*self.inner).handle;
        if handle == 0 {
            return Err(__sla_net_not_connected());
        };
        let rc = sa_std_net_udp_set_ttl(handle, ttl); if rc == 0 { (*self.inner).ttl = ttl; };
        return __sla_net_status(rc);
    }
    fn ttl(&self) -> Result<u32, __SlaIoError> {
        let handle = (*self.inner).handle;
        if handle == 0 {
            return Err(__sla_net_not_connected());
        };
        return Ok((*self.inner).ttl);
    }
    fn debug(&self) -> String {
        let out: Vec<u8> = Vec::new();
        __sla_push_bytes(
            &mut out, "UdpSocket { addr: ".as_bytes());
        match self.local_addr() {
            Ok(a) => {
                __sla_push_bytes(
                    &mut out, a.display().as_bytes());
            },
            Err(e) => {
                __sla_push_bytes(&mut out, "?".as_bytes());
            },
        };
        __sla_push_bytes(&mut out, " }".as_bytes());
        return __sla_str_from_bytes(&out);
    }
}
|}


(* Z1 supertrait validation (2026-12-28, user order: every
   original Zig feature).  The parser records [trait B: A]
   as [__bt_super_A] marker methods on the trait marker
   impl; this pass runs on the whole merged program before
   the async transform strips those markers, so it covers
   programs with and without dyn/async surface alike.
   Checks, mirroring the referee trait registry
   (type_checker traitExtendsTrait/findTraitMethod):
   - every supertrait is declared (modelled std traits and
     marker traits Sized/Send/Sync excepted: they carry no
     method surface here);
   - the supertrait graph is acyclic;
   - [impl B for T] requires [impl A for T] for every
     (transitive) declared supertrait [A] of [B] -- a
     blanket impl over a type variable is exempt, its
     bound is the caller's obligation;
   - a trait impl provides every required method of its
     own trait (default-bodied methods and associated
     items excepted; supertrait methods come from the
     supertrait impl, never from the subtrait impl). *)
let validate_supertraits (prog : program) =
  let starts_with pre str =
    String.length str >= String.length pre
    && String.sub str 0 (String.length pre) = pre
  in
  let std_traits =
    [ "Add"; "Sub"; "Mul"; "Div"; "Rem"; "Neg"; "Not";
      "AddAssign"; "SubAssign"; "MulAssign"; "DivAssign";
      "RemAssign"; "BitAnd"; "BitOr"; "BitXor"; "Shl"; "Shr";
      "Display"; "Debug"; "Default"; "Clone"; "Copy";
      "PartialEq"; "Eq"; "PartialOrd"; "Ord"; "Hash"; "Drop";
      "From"; "Into"; "Iterator"; "Deref"; "DerefMut";
      "Index"; "IndexMut"; "Sized"; "Send"; "Sync" ]
  in
  (* trait name -> (supers, required method names, span) *)
  let traits = Hashtbl.create 8 in
  List.iter
    (function
      | Impl im ->
          let tname =
            if starts_with "__BtTrait_" im.itype then
              Some
                (String.sub im.itype 10
                   (String.length im.itype - 10))
            else if starts_with "__SlabobTrait_" im.itype then
              Some
                (String.sub im.itype 14
                   (String.length im.itype - 14))
            else None
          in
          (match tname with
           | None -> ()
           | Some t ->
               let supers =
                 List.filter_map
                   (fun ((m : func_decl), _) ->
                      if starts_with "__bt_super_" m.fname then
                        Some
                          (String.sub m.fname 11
                             (String.length m.fname - 11))
                      else None)
                   im.imethods
               in
               let required =
                 List.filter_map
                   (fun ((m : func_decl), _) ->
                      if
                        starts_with "__" m.fname
                        || m.body.stmts <> []
                        || m.body.tail <> None
                      then None
                      else Some m.fname)
                   im.imethods
               in
               Hashtbl.replace traits t (supers, required, im.ispan))
      | _ -> ())
    prog.decls;
  if Hashtbl.length traits > 0 then begin
    (* declared + acyclic *)
    let rec visit path t =
      if List.mem t path then
        Sla_error.error
          (let (_, _, sp) = Hashtbl.find traits t in sp)
          (Printf.sprintf
             "supertrait cycle: trait '%s' extends itself \
              through %s"
             t (String.concat " -> " (List.rev (t :: path))));
      match Hashtbl.find_opt traits t with
      | None -> ()
      | Some (supers, _, sp) ->
          List.iter
            (fun super_name ->
               if
                 (not (Hashtbl.mem traits super_name))
                 && not (List.mem super_name std_traits)
               then
                 Sla_error.error sp
                   (Printf.sprintf
                      "supertrait '%s' of trait '%s' is not \
                       declared in this program"
                      super_name t);
               visit (t :: path) super_name)
            supers
    in
    Hashtbl.iter (fun t _ -> visit [] t) traits;
    let rec transitive_supers seen t =
      match Hashtbl.find_opt traits t with
      | None -> seen
      | Some (supers, _, _) ->
          List.fold_left
            (fun seen super_name ->
               if List.mem super_name seen then seen
               else
                 transitive_supers (super_name :: seen) super_name)
            seen supers
    in
    (* (trait, target) -> provided method names *)
    let impls = Hashtbl.create 16 in
    let split_encoded pre sep fname =
      if not (starts_with pre fname) then None
      else
        let rest =
          String.sub fname (String.length pre)
            (String.length fname - String.length pre)
        in
        Hashtbl.fold
          (fun t _ acc ->
             if starts_with (t ^ sep) rest then
               match acc with
               | Some (o, _) when String.length o >= String.length t ->
                   acc
               | _ ->
                   Some
                     ( t,
                       String.sub rest
                         (String.length t + String.length sep)
                         (String.length rest - String.length t
                          - String.length sep) )
             else acc)
          traits None
    in
    List.iter
      (function
        | Impl im
          when not
                 (starts_with "__BtTrait_" im.itype
                  || starts_with "__SlabobTrait_" im.itype) ->
            List.iter
              (fun ((m : func_decl), _) ->
                 let decoded =
                   match split_encoded "__bt_dyn_" "_" m.fname with
                   | Some _ as d -> d
                   | None ->
                       split_encoded "__slabob_trait_" "__" m.fname
                 in
                 match decoded with
                 | None -> ()
                 | Some (t, mname) ->
                     let key = (t, im.itype) in
                     let prev =
                       match Hashtbl.find_opt impls key with
                       | Some (names, ftparams, sp) ->
                           (names, ftparams, sp)
                       | None -> ([], [], im.ispan)
                     in
                     let (names, ftparams, sp) = prev in
                     Hashtbl.replace impls key
                       ( mname :: names,
                         m.ftparams @ ftparams, sp ))
              im.imethods
        | _ -> ())
      prog.decls;
    Hashtbl.iter
      (fun (t, target) (provided, ftparams, sp) ->
         let (_, required, _) = Hashtbl.find traits t in
         List.iter
           (fun mname ->
              if not (List.mem mname provided) then
                Sla_error.error sp
                  (Printf.sprintf
                     "impl of trait '%s' for '%s' is missing \
                      required method '%s'"
                     t target mname))
           required;
         if not (List.mem target ftparams) then
           List.iter
             (fun super_name ->
                if
                  Hashtbl.mem traits super_name
                  && not (Hashtbl.mem impls (super_name, target))
                then
                  Sla_error.error sp
                    (Printf.sprintf
                       "impl of trait '%s' for '%s' requires \
                        'impl %s for %s' (supertrait of '%s')"
                       t target super_name target t))
             (transitive_supers [] t))
      impls
  end

let transform_program (prog : program) : program =
  pair_structs := [];
  static_vtys := [];
  mutex_elem_registry := [];
  bt_condvar_seen := false;
  type_aliases := [];
  declared_ty_names := [];
  struct_enum_names := [];
  alias_expand_depth := 0;
  let prog = bt_generic_async prog in
  validate_supertraits prog;
  type_aliases :=
    List.filter_map
      (function
        | Type_alias ad -> Some (ad.aname, ad.atparams, ad.arhs)
        | _ -> None)
      prog.decls;
  declared_ty_names :=
    List.filter_map
      (function
        | Struct s -> Some s.sname
        | Enum e -> Some e.ename
        | Type_alias ad -> Some ad.aname
        | _ -> None)
      prog.decls;
  struct_enum_names :=
    List.filter_map
      (function
        | Struct s -> Some s.sname
        | Enum e -> Some e.ename
        | _ -> None)
      prog.decls;
  (* rt2sa shardB: register statics for reference
     classification (after [type_aliases], so an alias-typed
     static classifies through its expansion). *)
  static_vtys :=
    List.filter_map
      (function
        | Const c when c.cis_static ->
            Some (c.cname, vty_of_ty c.cty)
        | _ -> None)
      prog.decls;
  supervised_seen := false;
  if not (uses_async_surface prog) then prog
  else begin
    let ctx =
      { fns = Hashtbl.create 16; methods = Hashtbl.create 16;
        structs = Hashtbl.create 16; enums = Hashtbl.create 16; fresh = 0;
        traits = Hashtbl.create 8; dyn_tags = Hashtbl.create 16;
        dyn_tag_counter = Hashtbl.create 8; bt_decls = [];
        bt_condvar_used = false; bt_thread_used = false;
        bt_mutex_elems = []; bt_mutex_hint = None;
        bt_mutex_field_hints = []; bt_dyn_used = [];
        trait_supers = Hashtbl.create 8; bt_dyn_upcasts = [];
        fn_sigs = Hashtbl.create 16;
        method_sigs = Hashtbl.create 16;
        cur_ret_dyn = None; ret_tail_armed = false;
        loop_guard_envs = [];
        chan_payloads = [];
        chan_hint = None; go_chan_used = false;
        supervised_used = !supervised_seen }
    in
    (* BT trait registry: marker impls carry signatures;
       [__bt_dyn_<T>_<m>] methods register dispatch tags.
       Z1: the dyn method table expands supertraits first
       (referee traitMethodCount/dynMethodSlot order), so
       [dyn B] dispatches supertrait methods too; a name
       declared in both keeps the supertrait slot
       (findTraitMethod order).  The dispatch branch calls
       [__bt_dyn_B_<m>] on the concrete value, which the
       lowering resolves to the supertrait impl's method. *)
    let raw_traits = Hashtbl.create 8 in
    List.iter
      (function
        | Impl im
          when String.length im.itype > 10
               && String.sub im.itype 0 10 = "__BtTrait_" ->
            let t =
              String.sub im.itype 10 (String.length im.itype - 10)
            in
            Hashtbl.replace raw_traits t im.imethods
        | _ -> ())
      prog.decls;
    Hashtbl.iter
      (fun t methods ->
         Hashtbl.replace ctx.trait_supers t
           (List.filter_map
              (fun ((m : func_decl), _) ->
                 if
                   String.length m.fname > 11
                   && String.sub m.fname 0 11 = "__bt_super_"
                 then
                   Some
                     (String.sub m.fname 11
                        (String.length m.fname - 11))
                 else None)
              methods))
      raw_traits;
    let rec expand_trait seen t =
      if List.mem t seen then []
      else
        match Hashtbl.find_opt raw_traits t with
        | None -> []
        | Some methods ->
            let supers =
              List.filter_map
                (fun ((m : func_decl), _) ->
                   if
                     String.length m.fname > 11
                     && String.sub m.fname 0 11 = "__bt_super_"
                   then
                     Some
                       (String.sub m.fname 11
                          (String.length m.fname - 11))
                   else None)
                methods
            in
            let own =
              List.filter_map
                (fun ((m : func_decl), _) ->
                   if
                     String.length m.fname >= 2
                     && String.sub m.fname 0 2 = "__"
                   then None
                   else Some (m.fname, m.params, m.ret_ty, t))
                methods
            in
            List.concat_map (expand_trait (t :: seen)) supers @ own
    in
    Hashtbl.iter
      (fun t _ ->
         let expanded = expand_trait [] t in
         let seen = ref [] in
         let deduped =
           List.filter
             (fun (mname, _, _, _) ->
                if List.mem mname !seen then false
                else begin
                  seen := mname :: !seen;
                  true
                end)
             expanded
         in
         Hashtbl.replace ctx.traits t deduped)
      raw_traits;
    List.iter
      (function
        | Impl im ->
            List.iter
              (fun ((m : func_decl), _) ->
                 if
                   String.length m.fname > 9
                   && String.sub m.fname 0 9 = "__bt_dyn_"
                 then begin
                   let rest =
                     String.sub m.fname 9 (String.length m.fname - 9)
                   in
                   (* trait name is the longest declared trait
                      that prefixes [rest ^ "_"] *)
                   let trait =
                     Hashtbl.fold
                       (fun t _ acc ->
                          if
                            String.length rest > String.length t
                            && String.sub rest 0 (String.length t + 1)
                               = t ^ "_"
                          then
                            match acc with
                            | Some o when String.length o >= String.length t ->
                                acc
                            | _ -> Some t
                          else acc)
                       ctx.traits None
                   in
                   match trait with
                   | None ->
                       err m.fspan
                         "trait impls (impl Trait for T) need a \
                          declared trait in the async subset"
                   | Some t ->
                       if not (Hashtbl.mem ctx.dyn_tags (t, im.itype))
                       then begin
                         let n =
                           (match Hashtbl.find_opt ctx.dyn_tag_counter t with
                            | Some n -> n
                            | None -> 0)
                           + 1
                         in
                         Hashtbl.replace ctx.dyn_tag_counter t n;
                         Hashtbl.replace ctx.dyn_tags (t, im.itype) n
                       end
                 end)
              im.imethods
        | _ -> ())
      prog.decls;
    (* BT: mutex/dyn surfaces referenced only in types. *)
    let rec scan_ty = function
      | Generic_ty ("Mutex", [ elem ]) ->
          if
            not
              (List.exists
                 (fun e ->
                    mutex_struct_name e = mutex_struct_name elem)
                 ctx.bt_mutex_elems)
          then ctx.bt_mutex_elems <- elem :: ctx.bt_mutex_elems;
          scan_ty elem
      | Struct_ty name when is_dyn_struct (Struct_ty name) ->
          let t = dyn_trait_of (Struct_ty name) in
          if not (List.mem t ctx.bt_dyn_used) then
            ctx.bt_dyn_used <- t :: ctx.bt_dyn_used
      | Vec_ty t | Array_ty (t, _) | Box_ty t | Rc_ty (_, t)
      | Refcell_ty t | Slice_ty t | Ref_ty t | Mut_ref_ty t
      | Future_ty t | Task_ty t | Iter_ty t ->
          scan_ty t
      | Generic_ty (_, args) -> List.iter scan_ty args
      | Closure_ty (ps, r) -> List.iter scan_ty ps; scan_ty r
      | _ -> ()
    in
    List.iter
      (function
        | Func f ->
            scan_ty f.ret_ty;
            List.iter (fun (p : param) -> scan_ty p.pty) f.params
        | Impl im ->
            List.iter
              (fun ((m : func_decl), _) ->
                 scan_ty m.ret_ty;
                 List.iter (fun (p : param) -> scan_ty p.pty) m.params)
              im.imethods
        | Struct st -> List.iter (fun (_, ty) -> scan_ty ty) st.sfields
        | _ -> ())
      prog.decls;
    let kind_counter = ref 100 in
    let next_kind () =
      let k = !kind_counter in
      kind_counter := k + 1;
      k
    in
    List.iter
      (function
        | Struct s -> Hashtbl.replace ctx.structs s.sname s.sfields
        | Enum e -> Hashtbl.replace ctx.enums e.ename e
        | Func f ->
            let kind_id = if f.is_async then next_kind () else 0 in
            Hashtbl.replace ctx.fn_sigs f.fname
              (f.params, f.ret_ty, f.is_async, f.is_extern);
            Hashtbl.replace ctx.fns f.fname
              { async_ret =
                  (if f.is_async then Some f.ret_ty else None);
                sync_ret = vty_of_ty f.ret_ty; kind_id }
        | Impl im ->
            List.iter
              (fun (m, _) ->
                 let kind_id = if m.is_async then next_kind () else 0 in
                 Hashtbl.replace ctx.methods (im.itype, m.fname)
                   { async_ret =
                       (if m.is_async then Some m.ret_ty else None);
                     sync_ret = vty_of_ty m.ret_ty; kind_id };
                 Hashtbl.replace ctx.method_sigs
                   (im.itype, m.fname) (m.params, m.is_async))
              im.imethods
        | _ -> ())
      prog.decls;
    let async_kinds = ref [] in
    let seg_decls = ref [] in
    let sync_env_of_params params =
      List.map
        (fun (p : param) ->
           { bname = p.pname;
             bvty =
               (match
                  ( p.pty,
                    match p.pty with
                    | Struct_ty n -> expand_alias_ty n []
                    | Generic_ty (n, args) ->
                        expand_alias_ty n args
                    | _ -> None )
                with
                | Generic_ty ("Mutex", [ elem ]), _
                  when p.pref || p.pborrow ->
                    VMutexRef elem
                | _, Some (Generic_ty ("Mutex", [ elem ]))
                  when p.pref || p.pborrow ->
                    (* [&Files] with [type Files = Mutex<T>] *)
                    VMutexRef elem
                | _ -> vty_of_ty p.pty);
             bloc = LPlain })
        params
    in
    let rewrite_params params =
      List.map (fun p -> { p with pty = rewrite_ty p.pty }) params
    in
    (* RattleDemos 101: rewrite a sync body, arming the
       return-position dyn coercion ([cur_ret_dyn]) when the
       declared return is [impl Trait] / [dyn Trait] by
       value, or [&dyn Trait] in a rattle-compat program
       (the borrowed return heap-copies behind the trait
       object and warns; native [&dyn Trait] returns keep
       their existing loud path, so no borrow escape is
       widened).  An annotated borrow return
       ([ret_borrow_origin]) never arms. *)
    let rw_sync_body (f : func_decl) env =
      let saved = ctx.cur_ret_dyn in
      let saved_armed = ctx.ret_tail_armed in
      let saved_loop_guards = ctx.loop_guard_envs in
      ctx.loop_guard_envs <- [];
      ctx.cur_ret_dyn <-
        (match (f.ret_ty, f.ret_borrow_origin) with
         | ty, None when is_dyn_struct ty ->
             Some (dyn_trait_of ty, false)
         | Ref_ty ty, None
           when is_dyn_struct ty && Sla_error.is_rattle_compat () ->
             Some (dyn_trait_of ty, true)
         | _ -> None);
      ctx.ret_tail_armed <- ctx.cur_ret_dyn <> None;
      let body = rw_block ctx Sync env f.body in
      ctx.cur_ret_dyn <- saved;
      ctx.ret_tail_armed <- saved_armed;
      ctx.loop_guard_envs <- saved_loop_guards;
      body
    in
    let transform_func (f : func_decl) =
      if f.is_extern then begin
        if f.is_async then
          err f.fspan "extern async fn is not in the async subset";
        { f with params = rewrite_params f.params;
                 ret_ty = rewrite_ty f.ret_ty }
      end else if f.is_async then begin
        if f.ftparams <> [] then
          err f.fspan "generic async fn is not in the async subset";
        let info = Hashtbl.find ctx.fns f.fname in
        let seg_prefix = sanitize f.fname in
        let (fut, segs, entry_id, await_ids, _) =
          transform_async_body ctx ~kind_id:info.kind_id ~seg_prefix
            ~params:f.params ~ret_ty:f.ret_ty ~body:f.body
            ~self_fields:None f.fspan
        in
        async_kinds :=
          (info.kind_id, seg_prefix, entry_id, await_ids)
          :: !async_kinds;
        seg_decls := segs @ !seg_decls;
        { f with
          params = rewrite_params f.params;
          ret_ty = fut_struct_ty;
          body = { stmts = []; tail = Some fut };
          is_async = false }
      end else
        { f with
          params = rewrite_params f.params;
          ret_ty = rewrite_ty f.ret_ty;
          body = rw_sync_body f (sync_env_of_params f.params) }
    in
    let transform_method itype ((m : func_decl), has_self) =
      if m.is_async then begin
        let info = Hashtbl.find ctx.methods (itype, m.fname) in
        let seg_prefix = sanitize (itype ^ "_" ^ m.fname) in
        let self_fields =
          if has_self <> No_self then
            match Hashtbl.find_opt ctx.structs itype with
            | Some fields -> Some fields
            | None ->
                err m.fspan
                  "async method on a non-struct type is not in \
                   the async subset"
          else None
        in
        let (fut, segs, entry_id, await_ids, _) =
          transform_async_body ctx ~kind_id:info.kind_id ~seg_prefix
            ~params:m.params ~ret_ty:m.ret_ty ~body:m.body
            ~self_fields m.fspan
        in
        async_kinds :=
          (info.kind_id, seg_prefix, entry_id, await_ids)
          :: !async_kinds;
        seg_decls := segs @ !seg_decls;
        ( { m with
            params = rewrite_params m.params;
            ret_ty = fut_struct_ty;
            body = { stmts = []; tail = Some fut };
            is_async = false },
          has_self )
      end else
        let env =
          (if has_self <> No_self then
             [ { bname = "self";
                 bvty =
                   (* Slabob P0-D: primitive impl target
                      ([impl ToF64 for u8]): [self] is the
                      scalar value, so [self.f64_in()] /
                      [self.checked_add(..)] classify as
                      primitive method calls. *)
                   (match itype with
                    | "i1" -> VScalar (Prim Sa_types.I1)
                    | "i8" -> VScalar (Prim Sa_types.I8)
                    | "i16" -> VScalar (Prim Sa_types.I16)
                    | "i32" -> VScalar (Prim Sa_types.I32)
                    | "i64" | "isize" | "int" -> VScalar (Prim Sa_types.I64)
                    | "u8" -> VScalar (Prim Sa_types.U8)
                    | "u16" -> VScalar (Prim Sa_types.U16)
                    | "u32" -> VScalar (Prim Sa_types.U32)
                    | "u64" | "usize" -> VScalar (Prim Sa_types.U64)
                    | "f32" -> VScalar (Prim Sa_types.F32)
                    | "f64" | "float" -> VScalar (Prim Sa_types.F64)
                    | _ -> VOther (Struct_ty itype));
                 bloc = LPlain } ]
           else [])
          @ sync_env_of_params m.params
        in
        ( { m with
            params = rewrite_params m.params;
            ret_ty = rewrite_ty m.ret_ty;
            body = rw_sync_body m env },
          has_self )
    in
    (* slabob r8a GHA fix: a type alias whose right-hand
       side mentions an undeclared (cross-module opaque)
       name keeps its written form: rewriting a tuple RHS
       would register a pair struct over the opaque name
       and lowering then rejects the undeclared field
       type, where the historic reading keeps the alias
       itself opaque (monomorphization warns the
       downgrade).  Declared RHSs rewrite as before so
       tuple aliases stay usable. *)
    let declared_ty_names =
      List.filter_map
        (function
          | Struct s -> Some s.sname
          | Enum e -> Some e.ename
          | Type_alias ad -> Some ad.aname
          | _ -> None)
        prog.decls
    in
    let rec alias_rhs_declared = function
      | Prim _ | Raw_ptr | Map_ty _ | Set_ty _ | Ty_var _ -> true
      | Struct_ty n | Enum_ty n -> List.mem n declared_ty_names
      | Generic_ty (n, args) ->
          (List.mem n
             [ "Option"; "Result"; "__SlaTuple"; "Mutex"; "Chan" ]
           || List.mem n declared_ty_names)
          && List.for_all alias_rhs_declared args
      | Vec_ty t | Iter_ty t | Slice_ty t | Ref_ty t
      | Mut_ref_ty t | Box_ty t | Refcell_ty t | Future_ty t
      | Task_ty t | Rc_ty (_, t) | Array_ty (t, _) ->
          alias_rhs_declared t
      | Closure_ty (ps, r) ->
          List.for_all alias_rhs_declared ps
          && alias_rhs_declared r
    in
    let transform_decl =
        (function
          | Impl im
            when String.length im.itype > 10
                 && String.sub im.itype 0 10 = "__BtTrait_" ->
              None
          | Func f -> Some (Func (transform_func f))
          | Impl im ->
              Some
                (Impl
                { im with
                  imethods =
                    List.map (transform_method im.itype) im.imethods })
          | Test t ->
              Some (Test { t with tbody = rw_block ctx Sync [] t.tbody })
          | Struct s ->
              Some
                (Struct
                { s with
                  sfields =
                    List.map
                      (fun (n, ty) -> (n, rewrite_ty ty))
                      s.sfields })
          | Enum e ->
              Some
                (Enum
                { e with
                  evariants =
                    List.map
                      (fun v ->
                         { v with
                           vfields =
                             List.map
                               (fun (n, ty) -> (n, rewrite_ty ty))
                               v.vfields })
                      e.evariants })
          | Const c ->
              (* rt2sa shardB: a static initializer is runtime
                 code.  Its declared type is the annotation a
                 let-bound construction would carry, so it
                 seeds the Mutex element hint ([Mutex::new(None)]
                 has no inferable element otherwise), and the
                 rewrite's [pre] statements (the
                 [sa_sync_mutex_new] handle creation) must run
                 at initialisation time instead of being
                 discarded like a const's: they ride inside an
                 [unsafe { .. }] block expression that the
                 lowering evaluates once, lazily. *)
              let saved_hint = ctx.bt_mutex_hint in
              if c.cis_static then
                ctx.bt_mutex_hint <-
                  (match c.cty with
                   | Generic_ty ("Mutex", [ elem ]) -> Some elem
                   | Struct_ty n -> (
                       match expand_alias_ty n [] with
                       | Some (Generic_ty ("Mutex", [ elem ])) ->
                           Some elem
                       | _ -> None)
                   | _ -> None);
              let (pre, value', _) =
                rw_expr ctx Sync [] ~allow_await:false c.cvalue
              in
              ctx.bt_mutex_hint <- saved_hint;
              let value' =
                if c.cis_static && pre <> [] then
                  { edesc =
                      Unsafe_expr
                        { stmts = pre; tail = Some value' };
                    espan = c.cvalue.espan }
                else value'
              in
              Some (Const { c with cty = rewrite_ty c.cty; cvalue = value' })
          | Macro m ->
              if contains_await_block m.mbody then
                err m.mspan
                  "await inside a macro is not in the async subset";
              Some (Macro m)
          | Import _ as d -> Some d
          | Using _ as d -> Some d
          | Sublanguage_reg _ as d -> Some d
          | Shader _ as d -> Some d
          | Type_alias ad ->
              Some
                (Type_alias
                   (if alias_rhs_declared ad.arhs then
                      { ad with arhs = rewrite_ty ad.arhs }
                    else ad))
          | Check_hook _ as d -> Some d)
    in
    let decls = List.filter_map transform_decl prog.decls in
    (* BE: time externs for the delay_ms timer and blocking
       sleep.  Skipped when the program already declares the
       name (e.g. via the modelled sa_std/time.sai surface),
       so no duplicate extern reaches monomorphization. *)
    let existing =
      List.filter_map
        (function Func f -> Some f.fname | _ -> None)
        prog.decls
    in
    let mk_extern fname params ret_ty =
      Func
        { fname; ftparams = []; params; ret_ty;
          ret_borrow_origin = None;
          body = { stmts = []; tail = None };
          is_extern = true; is_proto = true; is_variadic = false;
          va_name = None; fcaps = None; ffails = None;
          is_async = false; fpub = false; fno_mangle = false; fspan = dummy }
    in
    let time_externs =
      List.filter
        (fun d ->
           match d with
           | Func f -> not (List.mem f.fname existing)
           | _ -> true)
        [ mk_extern "sa_time_instant_ns" [] (Prim Sa_types.U64);
          mk_extern "sa_time_sleep_ms"
            [ mk_param "ms" (Prim Sa_types.U64) ]
            (Prim Sa_types.I32);
          (* shardP: wall clock + ns-precision sleep for the
             modelled std::time surface. *)
          mk_extern "sa_time_unix_ns" [] i64_ty;
          mk_extern "sa_time_sleep_ns"
            [ mk_param "ns" (Prim Sa_types.U64) ]
            (Prim Sa_types.I32) ]
    in
    let bt_externs =
      List.filter
        (fun d ->
           match d with
           | Func f -> not (List.mem f.fname existing)
           | _ -> true)
        (if
           ctx.bt_mutex_elems = [] && not ctx.bt_condvar_used
           && not ctx.bt_thread_used
         then []
         else
           [ mk_extern "sa_task_sleep_ns"
               [ mk_param "ns" (Prim Sa_types.U64) ]
               (Prim Sa_types.I32);
             mk_extern "sa_thread_current_id" [] (Prim Sa_types.U64);
             mk_extern "sa_sync_mutex_new"
               [ { pname = "out"; pty = i64_ty; pborrow = false;
                   pref = true; pmut = false; pstr = false } ]
               (Prim Sa_types.I32);
             mk_extern "sa_sync_mutex_lock"
               [ mk_param "handle" i64_ty ] (Prim Sa_types.I32);
             mk_extern "sa_sync_mutex_unlock"
               [ mk_param "handle" i64_ty ] (Prim Sa_types.I32);
             mk_extern "sa_sync_mutex_try_lock"
               [ mk_param "handle" i64_ty;
                 { pname = "out"; pty = i64_ty; pborrow = false;
                   pref = true; pmut = false; pstr = false } ]
               (Prim Sa_types.I32) ])
    in
    (* BT generated dyn fat-pointer structs + dispatch fns. *)
    let bt_dyn_decls =
      List.concat_map
        (fun trait ->
           match Hashtbl.find_opt ctx.traits trait with
           | None ->
               err dummy
                 (Printf.sprintf
                    "dyn %s used but trait %s is not declared" trait
                    trait)
           | Some methods ->
               let impls =
                 Hashtbl.fold
                   (fun (t, concrete) tag acc ->
                      if t = trait then (tag, concrete) :: acc else acc)
                   ctx.dyn_tags []
                 |> List.sort compare
               in
               Struct
                 { sname = "__BtDyn_" ^ trait; stparams = []; sopaque = false; sunion = false;
                   sfields = [ ("tag", i64_ty); ("data", i64_ty) ];
                   sspan = dummy }
               :: List.map
                    (fun (mname, mparams, mret, origin) ->
                       let branches =
                         List.map
                           (fun (tag, concrete) ->
                              let call =
                                expr
                                  (Method_call
                                     ( ident "__bt_o",
                                       "__bt_dyn_" ^ origin ^ "_" ^ mname,
                                       List.map
                                         (fun (p : param) -> ident p.pname)
                                         mparams ))
                              in
                              stmt
                                (Expr_stmt
                                   (expr
                                      (If_expr
                                         ( expr
                                             (Binary
                                                ( Eq, ident "__bt_tag",
                                                  int_lit tag )),
                                           { stmts =
                                               [ stmt
                                                   (Let
                                                      ( "__bt_o",
                                                        Some
                                                          (Rc_ty
                                                             ( Rc,
                                                               Struct_ty
                                                                 concrete )),
                                                        expr
                                                          (Cast
                                                             ( ident
                                                                 "__bt_data",
                                                               Rc_ty
                                                                 ( Rc,
                                                                   Struct_ty
                                                                     concrete ) )) ));
                                                 stmt
                                                   (Let
                                                      ( "__bt_r", None,
                                                        call ));
                                                 stmt
                                                   (Let
                                                      ( "__bt_f",
                                                        Some
                                                          (Prim
                                                             Sa_types.U64),
                                                        expr
                                                          (Assoc_call
                                                             ( "Rc",
                                                               "into_raw",
                                                               [ ident
                                                                   "__bt_o" ] )) ));
                                                 stmt
                                                   (Return
                                                      (Some
                                                         (ident "__bt_r"))) ];
                                             tail = None },
                                           None )))))
                           impls
                       in
                       Func
                         { fname =
                             "__bt_dyn_" ^ trait ^ "_" ^ mname
                             ^ "_dispatch";
                           ftparams = [];
                           params =
                             mk_param "__bt_tag" i64_ty
                             :: mk_param "__bt_data" i64_ty
                             :: List.map
                                  (fun (p : param) ->
                                     { p with pty = rewrite_ty p.pty })
                                  mparams;
                           ret_ty = rewrite_ty mret;
                           ret_borrow_origin = None;
                           body =
                             { stmts =
                                 branches
                                 @ [ stmt
                                       (Expr_stmt
                                          (expr
                                             (Call
                                                ("panic", [ int_lit 9601 ])))) ];
                               tail =
                                 (match mret with
                                  | Prim Sa_types.Void -> None
                                  | Prim Sa_types.I1 ->
                                      Some (bool_lit false)
                                  | _ -> Some (int_lit 0)) };
                           is_extern = false; is_proto = false;
                           is_variadic = false; va_name = None;
                           fcaps = None; ffails = None;
                           is_async = false; fpub = false; fno_mangle = false; fspan = dummy })
                    methods
               @ [ (* dyn payload drop (2026-12-26): the fat
                      pointer's [data] holds the inner
                      Rc<Concrete> base (into_raw at
                      construction); without this, dropping the
                      outer Rc leaked payload + owned fields.
                      Rebind as Rc<Concrete> and let scope-end
                      drop release it; unknown tag is a no-op,
                      matching dispatch fall-through. *)
                   Func
                     { fname = "__bt_dyn_" ^ trait ^ "_drop";
                       ftparams = [];
                       params =
                         [ mk_param "__bt_tag" i64_ty;
                           mk_param "__bt_data" i64_ty ];
                       ret_ty = i64_ty;
                       ret_borrow_origin = None;
                       body =
                         { stmts =
                             List.map
                               (fun (tag, concrete) ->
                                  stmt
                                    (Expr_stmt
                                       (expr
                                          (If_expr
                                             ( expr
                                                 (Binary
                                                    ( Eq,
                                                      ident "__bt_tag",
                                                      int_lit tag )),
                                               { stmts =
                                                   [ stmt
                                                       (Let
                                                          ( "__bt_o",
                                                            Some
                                                              (Rc_ty
                                                                 ( Rc,
                                                                   Struct_ty
                                                                     concrete )),
                                                            expr
                                                              (Cast
                                                                 ( ident
                                                                     "__bt_data",
                                                                   Rc_ty
                                                                     ( Rc,
                                                                       Struct_ty
                                                                         concrete ) )) ));
                                                     stmt
                                                       (Return
                                                          (Some
                                                             (int_lit 0))) ];
                                                 tail = None },
                                               None )))))
                               impls;
                           tail = Some (int_lit 0) };
                       is_extern = false; is_proto = false;
                       is_variadic = false; va_name = None;
                       fcaps = None; ffails = None;
                       is_async = false; fpub = false;
                       fno_mangle = false; fspan = dummy } ])
        ctx.bt_dyn_used
    in
    (* Z1 dyn upcast tag translation (see the let rewrite):
       [__bt_dyn_upcast_B_A(fat) -> __BtDyn_A] maps each
       concrete type's B dispatch tag to its A tag, data
       word unchanged.  An unknown tag panics like dispatch
       fall-through. *)
    let bt_upcast_decls =
      List.map
        (fun (sub, super_name) ->
           let branches =
             Hashtbl.fold
               (fun (t, concrete) tag acc ->
                  if t <> sub then acc
                  else
                    match
                      Hashtbl.find_opt ctx.dyn_tags
                        (super_name, concrete)
                    with
                    | None ->
                        err dummy
                          (Printf.sprintf
                             "dyn upcast %s -> %s: no impl %s for %s"
                             sub super_name super_name concrete)
                    | Some super_tag ->
                        stmt
                          (Expr_stmt
                             (expr
                                (If_expr
                                   ( expr
                                       (Binary
                                          ( Eq,
                                            expr
                                              (Field
                                                 ( ident "__bt_fat",
                                                   "tag" )),
                                            int_lit tag )),
                                     { stmts =
                                         [ stmt
                                             (Return
                                                (Some
                                                   (expr
                                                      (Struct_lit
                                                         ( "__BtDyn_"
                                                           ^ super_name,
                                                           [ ( "tag",
                                                               int_lit
                                                                 super_tag );
                                                             ( "data",
                                                               expr
                                                                 (Field
                                                                    ( ident
                                                                        "__bt_fat",
                                                                      "data" )) ) ],
                                                           None ))))) ];
                                       tail = None },
                                     None ))))
                        :: acc)
               ctx.dyn_tags []
           in
           Func
             { fname =
                 "__bt_dyn_upcast_" ^ sub ^ "_" ^ super_name;
               ftparams = [];
               params =
                 [ mk_param "__bt_fat"
                     (Struct_ty ("__BtDyn_" ^ sub)) ];
               ret_ty = Struct_ty ("__BtDyn_" ^ super_name);
               ret_borrow_origin = None;
               body =
                 { stmts =
                     branches
                     @ [ stmt
                           (Expr_stmt
                              (expr
                                 (Call ("panic", [ int_lit 9602 ])))) ];
                   tail =
                     Some
                       (expr
                          (Struct_lit
                             ( "__BtDyn_" ^ super_name,
                               [ ("tag", int_lit 0);
                                 ("data", int_lit 0) ],
                               None ))) };
               is_extern = false; is_proto = false;
               is_variadic = false; va_name = None;
               fcaps = None; ffails = None;
               is_async = false; fpub = false;
               fno_mangle = false; fspan = dummy })
        ctx.bt_dyn_upcasts
    in
    let bt_mutex_decls =
      let seen = Hashtbl.create 16 in
      List.concat_map
        (fun elem ->
           if Hashtbl.mem seen (mutex_struct_name elem) then []
           else begin
             Hashtbl.add seen (mutex_struct_name elem) ();
             (fun elem ->
           [ Struct
               { sname = mutex_struct_name elem; stparams = []; sopaque = false; sunion = false;
                 sfields = [ ("handle", i64_ty); ("data", i64_ty) ];
                 sspan = dummy };
             Struct
               { sname = guard_struct_name elem; stparams = []; sopaque = false; sunion = false;
                 sfields = [ ("handle", i64_ty); ("data", i64_ty) ];
                 sspan = dummy };
             Struct
               { sname = mutex_payload_name elem; stparams = [];
                 sopaque = false; sunion = false;
                 sfields = [ ("v", rewrite_ty elem) ];
                 sspan = dummy } ])
               elem
           end)
        ctx.bt_mutex_elems
      @ (if ctx.bt_condvar_used || !bt_condvar_seen then
           [ Struct
               { sname = "__BtCondvar"; stparams = []; sopaque = false;
                 sunion = false; sfields = [ ("gen", i64_ty) ];
                 sspan = dummy } ]
         else [])
      @ (if ctx.bt_thread_used then
           [ Struct
               { sname = "__BtThread"; stparams = []; sopaque = false;
                 sunion = false; sfields = [ ("id", i64_ty) ];
                 sspan = dummy };
             Struct
               { sname = "__BtThreadId"; stparams = [];
                 sopaque = false; sunion = false;
                 sfields = [ ("id", i64_ty) ]; sspan = dummy } ]
         else [])
    in
    let go_chan_externs =
      List.filter
        (fun d ->
           match d with
           | Func f -> not (List.mem f.fname existing)
           | _ -> true)
        (if not ctx.go_chan_used then []
         else
           [ mk_extern "sa_sync_mutex_new"
               [ { pname = "out"; pty = i64_ty; pborrow = false;
                   pref = true; pmut = false; pstr = false } ]
               (Prim Sa_types.I32);
             mk_extern "sa_sync_mutex_lock"
               [ mk_param "handle" i64_ty ] (Prim Sa_types.I32);
             mk_extern "sa_sync_mutex_unlock"
               [ mk_param "handle" i64_ty ] (Prim Sa_types.I32);
             mk_extern "sa_task_sleep_ns"
               [ mk_param "ns" (Prim Sa_types.U64) ]
               (Prim Sa_types.I32);
             mk_extern "sa_task_yield" [] (Prim Sa_types.I32);
             mk_extern "sa_task_sleep_ms"
               [ mk_param "ms" (Prim Sa_types.U64) ]
               (Prim Sa_types.I32);
             mk_extern "sa_task_join"
               [ mk_param "handle" (Prim Sa_types.U64) ]
               (Prim Sa_types.I32);
             mk_extern "sa_task_detach"
               [ mk_param "handle" (Prim Sa_types.U64) ]
               (Prim Sa_types.I32);
             mk_extern "sa_thr_tls_get" [] i64_ty;
             mk_extern "sa_thr_tls_set"
               [ mk_param "v" i64_ty ] i64_ty;
             mk_extern "sa_thr_exit"
               [ mk_param "r" i64_ty ] i64_ty ])
    in
    let go_chan_decls =
      if not ctx.go_chan_used && !pair_structs = [] then []
      else
        let runtime =
          if ctx.go_chan_used then
            (Sla_parser.parse_source go_chan_runtime_src).decls
          else []
        in
        let pair_decls =
          List.map
            (fun (name, fields) ->
               Struct
                 { sname = name; stparams = []; sopaque = false; sunion = false;
                   sfields = fields;
                   sspan = dummy })
            !pair_structs
        in
        let payload_decls =
          if not ctx.go_chan_used then []
          else
          List.concat_map
            (fun elem ->
               let slot_fields =
                 [ ("pad", Prim Sa_types.U64);
                   ("v", rewrite_ty elem) ]
               in
               [ Struct
                   { sname = chan_slot_name elem; stparams = [];
                     sopaque = false; sunion = false;
                     sfields = slot_fields; sspan = dummy };
                 Struct
                   { sname = chan_recv_name elem; stparams = [];
                     sopaque = false; sunion = false;
                     sfields =
                       [ ("0", rewrite_ty elem); ("1", bool_ty) ];
                     sspan = dummy } ])
            ctx.chan_payloads
        in
        (* Chan<T> rewrites to a u64 handle, so its slot/recv
           struct names can collide with the u64 payload's;
           the shapes are identical, keep the first. *)
        let seen = Hashtbl.create 16 in
        let payload_decls =
          List.filter
            (fun d ->
               match d with
               | Struct st ->
                   if Hashtbl.mem seen st.sname then false
                   else begin
                     Hashtbl.add seen st.sname ();
                     true
                   end
               | _ -> true)
            payload_decls
        in
        pair_decls @ payload_decls @ runtime
    in
    (* slabob r8a: generated std io/fs runtime + fd/open
       externs, only when the program uses that surface.
       Extern shapes mirror sla_import's modelled surfaces:
       [sa_fd_read]/[sa_fd_write] return the byte count or
       -1 with the raw errno in [sa_last_errno];
       [sa_std_fs_open_options] returns a status and stores
       handle = fd + 1000000 through the out parameter. *)
    let io_decls =
      if not (program_uses_io prog) then []
      else
        (* shardJ: out-parameter shapes for the net externs
           below (the runtime passes [&local]). *)
        let out_param pname pty =
          { pname; pty; pborrow = false; pref = true;
            pmut = false; pstr = false }
        in
        let u64p = Prim Sa_types.U64 in
        let u32p = Prim Sa_types.U32 in
        let i32p = Prim Sa_types.I32 in
        let externs =
          List.filter
            (fun d ->
               match d with
               | Func f -> not (List.mem f.fname existing)
               | _ -> true)
            [ mk_extern "sa_fd_read"
                [ mk_param "fd" (Prim Sa_types.I32);
                  mk_param "buf" Raw_ptr;
                  mk_param "cap" (Prim Sa_types.U64) ]
                i64_ty;
              mk_extern "sa_fd_write"
                [ mk_param "fd" (Prim Sa_types.I32);
                  mk_param "buf" Raw_ptr;
                  mk_param "len" (Prim Sa_types.U64) ]
                i64_ty;
              mk_extern "sa_last_errno" [] (Prim Sa_types.I32);
              (* slabob r8c-b: env::args argv surface and the
                 fstat syscall wrapper, both existing SA
                 externs. *)
              mk_extern "sys_exit"
                [ mk_param "code" (Prim Sa_types.I32) ]
                (Prim Sa_types.Void);
              mk_extern "sys_argc" [] i64_ty;
              mk_extern "sys_argv"
                [ mk_param "i" i64_ty ] Raw_ptr;
              mk_extern "sa_fstat"
                [ mk_param "fd" (Prim Sa_types.I32);
                  mk_param "buf" Raw_ptr ]
                (Prim Sa_types.I32);
              (* shardE: std::env buffer surface.  A zero
                 handle is "not present"; a present empty
                 value is a live zero-length buffer. *)
              mk_extern "sa_env_get"
                [ mk_param "key" Raw_ptr;
                  mk_param "key_len" (Prim Sa_types.U64) ]
                (Prim Sa_types.U64);
              mk_extern "sa_env_current_exe" []
                (Prim Sa_types.U64);
              mk_extern "sa_env_current_dir" []
                (Prim Sa_types.U64);
              mk_extern "sa_env_home_dir" [] (Prim Sa_types.U64);
              mk_extern "sa_env_temp_dir" [] (Prim Sa_types.U64);
              mk_extern "sa_env_buffer_data"
                [ mk_param "buffer" (Prim Sa_types.U64) ]
                Raw_ptr;
              mk_extern "sa_env_buffer_len"
                [ mk_param "buffer" (Prim Sa_types.U64) ]
                (Prim Sa_types.U64);
              mk_extern "sa_env_buffer_free"
                [ mk_param "buffer" (Prim Sa_types.U64) ]
                (Prim Sa_types.I32);
              mk_extern "sa_std_fs_open_options"
                [ mk_param "path" Raw_ptr;
                  mk_param "path_len" (Prim Sa_types.U64);
                  mk_param "flags" (Prim Sa_types.U32);
                  mk_param "create_mode" (Prim Sa_types.U32);
                  mk_param "custom_flags" (Prim Sa_types.U32);
                  { pname = "out_handle";
                    pty = Prim Sa_types.U64; pborrow = false;
                    pref = true; pmut = false; pstr = false } ]
                (Prim Sa_types.I32);
              (* shardO: std::fs handle surface.  Shapes
                 mirror sla_import's modelled
                 [sa_std/fs.sai] signatures; status externs
                 return 0 on success and leave the raw
                 errno in [sa_last_errno] on failure, buffer
                 handles read through
                 [sa_fs_read_buffer_data/len/free], and the
                 metadata handle is an lstat whose getters
                 report permission bits only (all measured
                 against sart). *)
              mk_extern "sa_std_fs_metadata"
                [ mk_param "path" Raw_ptr;
                  mk_param "path_len" u64p;
                  out_param "out_handle" u64p ] i32p;
              mk_extern "sa_std_fs_metadata_free"
                [ mk_param "metadata" u64p ] i32p;
              mk_extern "sa_fs_metadata_is_file"
                [ mk_param "metadata" u64p ]
                (Prim Sa_types.U8);
              mk_extern "sa_fs_metadata_is_directory"
                [ mk_param "metadata" u64p ]
                (Prim Sa_types.U8);
              mk_extern "sa_fs_metadata_is_symlink"
                [ mk_param "metadata" u64p ]
                (Prim Sa_types.U8);
              mk_extern "sa_fs_metadata_is_block_device"
                [ mk_param "metadata" u64p ]
                (Prim Sa_types.U8);
              mk_extern "sa_fs_metadata_is_char_device"
                [ mk_param "metadata" u64p ]
                (Prim Sa_types.U8);
              mk_extern "sa_fs_metadata_is_fifo"
                [ mk_param "metadata" u64p ]
                (Prim Sa_types.U8);
              mk_extern "sa_fs_metadata_is_socket"
                [ mk_param "metadata" u64p ]
                (Prim Sa_types.U8);
              mk_extern "sa_fs_metadata_len"
                [ mk_param "metadata" u64p ] u64p;
              mk_extern "sa_fs_metadata_mode"
                [ mk_param "metadata" u64p ] u32p;
              mk_extern "sa_fs_metadata_uid"
                [ mk_param "metadata" u64p ] u32p;
              mk_extern "sa_fs_metadata_gid"
                [ mk_param "metadata" u64p ] u32p;
              mk_extern "sa_fs_metadata_ino"
                [ mk_param "metadata" u64p ] u64p;
              mk_extern "sa_fs_metadata_dev"
                [ mk_param "metadata" u64p ] u64p;
              mk_extern "sa_fs_metadata_nlink"
                [ mk_param "metadata" u64p ] u64p;
              mk_extern "sa_fs_metadata_rdev"
                [ mk_param "metadata" u64p ] u64p;
              mk_extern "sa_fs_metadata_blksize"
                [ mk_param "metadata" u64p ] u64p;
              mk_extern "sa_fs_metadata_blocks"
                [ mk_param "metadata" u64p ] u64p;
              mk_extern "sa_fs_metadata_created_ms"
                [ mk_param "metadata" u64p ] i64_ty;
              mk_extern "sa_fs_metadata_st_atime"
                [ mk_param "metadata" u64p ] i64_ty;
              mk_extern "sa_fs_metadata_st_atime_nsec"
                [ mk_param "metadata" u64p ] i64_ty;
              mk_extern "sa_fs_metadata_st_mtime"
                [ mk_param "metadata" u64p ] i64_ty;
              mk_extern "sa_fs_metadata_st_mtime_nsec"
                [ mk_param "metadata" u64p ] i64_ty;
              mk_extern "sa_fs_metadata_st_ctime"
                [ mk_param "metadata" u64p ] i64_ty;
              mk_extern "sa_fs_metadata_st_ctime_nsec"
                [ mk_param "metadata" u64p ] i64_ty;
              mk_extern "sa_std_fs_canonicalize"
                [ mk_param "path" Raw_ptr;
                  mk_param "path_len" u64p;
                  out_param "out_handle" u64p ] i32p;
              mk_extern "sa_std_fs_read_link"
                [ mk_param "path" Raw_ptr;
                  mk_param "path_len" u64p;
                  out_param "out_handle" u64p ] i32p;
              mk_extern "sa_fs_read_buffer_data"
                [ mk_param "buffer" u64p ] Raw_ptr;
              mk_extern "sa_fs_read_buffer_len"
                [ mk_param "buffer" u64p ] u64p;
              mk_extern "sa_fs_read_buffer_free"
                [ mk_param "buffer" u64p ] i32p;
              mk_extern "sa_fs_create_dir"
                [ mk_param "path" Raw_ptr;
                  mk_param "path_len" u64p ] i32p;
              mk_extern "sa_fs_remove_file"
                [ mk_param "path" Raw_ptr;
                  mk_param "path_len" u64p ] i32p;
              mk_extern "sa_fs_remove_dir"
                [ mk_param "path" Raw_ptr;
                  mk_param "path_len" u64p ] i32p;
              mk_extern "sa_fs_rename"
                [ mk_param "from_path" Raw_ptr;
                  mk_param "from_len" u64p;
                  mk_param "to_path" Raw_ptr;
                  mk_param "to_len" u64p ] i32p;
              mk_extern "sa_fs_copy_file"
                [ mk_param "from_path" Raw_ptr;
                  mk_param "from_len" u64p;
                  mk_param "to_path" Raw_ptr;
                  mk_param "to_len" u64p ] i32p;
              mk_extern "sa_fs_hard_link"
                [ mk_param "from_path" Raw_ptr;
                  mk_param "from_len" u64p;
                  mk_param "to_path" Raw_ptr;
                  mk_param "to_len" u64p ] i32p;
              mk_extern "sa_fs_symlink"
                [ mk_param "target_path" Raw_ptr;
                  mk_param "target_len" u64p;
                  mk_param "link_path" Raw_ptr;
                  mk_param "link_len" u64p ] i32p;
              mk_extern "sa_fs_set_permissions"
                [ mk_param "path" Raw_ptr;
                  mk_param "path_len" u64p;
                  mk_param "mode" u32p ] i32p;
              mk_extern "sa_std_fs_read_dir_entries"
                [ mk_param "path" Raw_ptr;
                  mk_param "path_len" u64p;
                  mk_param "max_entries" u64p;
                  out_param "out_handle" u64p ] i32p;
              mk_extern "sa_fs_dir_entries_len"
                [ mk_param "entries" u64p ] u64p;
              mk_extern "sa_std_fs_dir_entries_get"
                [ mk_param "entries" u64p;
                  mk_param "index" u64p;
                  out_param "out_entry" u64p ] i32p;
              mk_extern "sa_fs_dir_entry_file_name_ptr"
                [ mk_param "entry" u64p ] Raw_ptr;
              mk_extern "sa_fs_dir_entry_file_name_len"
                [ mk_param "entry" u64p ] u64p;
              mk_extern "sa_fs_dir_entry_kind"
                [ mk_param "entry" u64p ] u32p;
              mk_extern "sa_fs_dir_entry_ino"
                [ mk_param "entry" u64p ] u64p;
              mk_extern "sa_fs_dir_entry_free"
                [ mk_param "entry" u64p ] i32p;
              mk_extern "sa_fs_dir_entries_free"
                [ mk_param "entries" u64p ] i32p;
              mk_extern "sa_std_fs_file_seek"
                [ mk_param "file" u64p;
                  mk_param "whence" u32p;
                  mk_param "offset" i64_ty;
                  out_param "out_pos" u64p ] i32p;
              mk_extern "sa_fs_file_sync"
                [ mk_param "file" u64p ] i32p;
              mk_extern "sa_fs_file_sync_data"
                [ mk_param "file" u64p ] i32p;
              mk_extern "sa_fs_file_truncate"
                [ mk_param "file" u64p;
                  mk_param "new_size" u64p ] i32p;
              mk_extern "sa_std_fd_dup"
                [ mk_param "handle" u64p;
                  out_param "out_handle" u64p ] i32p;
              mk_extern "sa_fd_close"
                [ mk_param "fd" i32p ] i32p;
              (* sa_time_unix_ns is already injected
                 unconditionally by time_externs above;
                 redeclaring it here made every io-surface
                 program fail monomorphization with a
                 duplicate-function error (epoch121
                 integration fix). *)
              (* shardJ: std::net handle surface.  Shapes
                 mirror sla_import's modelled
                 [sa_std/net/socket/net.sai] signatures;
                 every call returns a status (0 = ok) and
                 leaves the raw errno in [sa_last_errno] on
                 failure (measured against sart). *)
              mk_extern "sa_std_net_tcp_connect"
                [ mk_param "host" Raw_ptr; mk_param "host_len" u64p;
                  mk_param "port" u32p;
                  out_param "out_handle" u64p ] i32p;
              mk_extern "sa_std_net_tcp_connect_timeout"
                [ mk_param "host" Raw_ptr; mk_param "host_len" u64p;
                  mk_param "port" u32p;
                  mk_param "timeout_ns" u64p;
                  out_param "out_handle" u64p ] i32p;
              mk_extern "sa_std_net_tcp_listen"
                [ mk_param "host" Raw_ptr; mk_param "host_len" u64p;
                  mk_param "port" u32p;
                  out_param "out_handle" u64p;
                  out_param "out_bound_port" u32p ] i32p;
              mk_extern "sa_std_net_tcp_accept"
                [ mk_param "listener" u64p;
                  out_param "out_handle" u64p ] i32p;
              mk_extern "sa_std_net_tcp_stream_read"
                [ mk_param "stream" u64p; mk_param "buf" Raw_ptr;
                  mk_param "cap" u64p;
                  out_param "out_read" u64p ] i32p;
              mk_extern "sa_std_net_tcp_stream_peek"
                [ mk_param "stream" u64p; mk_param "buf" Raw_ptr;
                  mk_param "cap" u64p;
                  out_param "out_read" u64p ] i32p;
              mk_extern "sa_std_net_tcp_stream_write"
                [ mk_param "stream" u64p; mk_param "buf" Raw_ptr;
                  mk_param "len" u64p;
                  out_param "out_written" u64p ] i32p;
              mk_extern "sa_std_net_tcp_stream_set_nonblocking"
                [ mk_param "stream" u64p;
                  mk_param "enabled" i32p ] i32p;
              mk_extern "sa_std_net_tcp_listener_set_nonblocking"
                [ mk_param "listener" u64p;
                  mk_param "enabled" i32p ] i32p;
              mk_extern "sa_std_net_udp_set_nonblocking"
                [ mk_param "socket" u64p;
                  mk_param "enabled" i32p ] i32p;
              mk_extern "sa_std_net_tcp_stream_set_nodelay"
                [ mk_param "stream" u64p;
                  mk_param "enabled" i32p ] i32p;
              mk_extern "sa_std_net_tcp_stream_nodelay"
                [ mk_param "stream" u64p;
                  out_param "out_enabled" i32p ] i32p;
              mk_extern "sa_std_net_tcp_stream_set_ttl"
                [ mk_param "stream" u64p;
                  mk_param "ttl" u32p ] i32p;
              mk_extern "sa_std_net_tcp_stream_ttl"
                [ mk_param "stream" u64p;
                  out_param "out_ttl" u32p ] i32p;
              mk_extern "sa_std_net_tcp_listener_set_ttl"
                [ mk_param "listener" u64p;
                  mk_param "ttl" u32p ] i32p;
              mk_extern "sa_std_net_tcp_listener_ttl"
                [ mk_param "listener" u64p;
                  out_param "out_ttl" u32p ] i32p;
              mk_extern "sa_std_net_tcp_stream_take_error"
                [ mk_param "stream" u64p;
                  out_param "out_error" i32p ] i32p;
              mk_extern "sa_std_net_tcp_stream_peer_addr"
                [ mk_param "stream" u64p;
                  out_param "out_handle" u64p ] i32p;
              mk_extern "sa_std_net_tcp_stream_local_addr"
                [ mk_param "stream" u64p;
                  out_param "out_handle" u64p ] i32p;
              mk_extern "sa_std_net_tcp_listener_local_addr"
                [ mk_param "listener" u64p;
                  out_param "out_handle" u64p ] i32p;
              mk_extern "sa_std_net_tcp_stream_from_raw_fd"
                [ mk_param "fd" i32p;
                  out_param "out_handle" u64p ] i32p;
              mk_extern "sa_std_net_tcp_listener_from_raw_fd"
                [ mk_param "fd" i32p;
                  out_param "out_handle" u64p ] i32p;
              mk_extern "sa_std_net_udp_from_raw_fd"
                [ mk_param "fd" i32p;
                  out_param "out_handle" u64p ] i32p;
              mk_extern "sa_std_net_tcp_stream_try_clone"
                [ mk_param "stream" u64p;
                  out_param "out_handle" u64p ] i32p;
              mk_extern "sa_std_net_tcp_listener_try_clone"
                [ mk_param "listener" u64p;
                  out_param "out_handle" u64p ] i32p;
              mk_extern "sa_std_net_udp_try_clone"
                [ mk_param "socket" u64p;
                  out_param "out_handle" u64p ] i32p;
              mk_extern "sa_std_fd_as_raw"
                [ mk_param "handle" u64p;
                  out_param "out_fd" i32p ] i32p;
              mk_extern "sa_net_tcp_stream_shutdown"
                [ mk_param "stream" u64p;
                  mk_param "how" u32p ] i32p;
              mk_extern "sa_net_tcp_stream_close"
                [ mk_param "stream" u64p ] i32p;
              mk_extern "sa_net_tcp_listener_close"
                [ mk_param "listener" u64p ] i32p;
              mk_extern "sa_net_udp_close"
                [ mk_param "socket" u64p ] i32p;
              mk_extern "sa_std_net_socket_setsockopt"
                [ mk_param "handle" u64p;
                  mk_param "level" i32p;
                  mk_param "optname" u32p;
                  mk_param "value" Raw_ptr;
                  mk_param "value_len" u64p ] i32p;
              mk_extern "sa_net_addr_port"
                [ mk_param "addr" u64p ] u32p;
              mk_extern "sa_net_addr_family"
                [ mk_param "addr" u64p ] u32p;
              mk_extern "sa_net_addr_host"
                [ mk_param "addr" u64p ] Raw_ptr;
              mk_extern "sa_net_addr_host_len"
                [ mk_param "addr" u64p ] u64p;
              mk_extern "sa_net_addr_free"
                [ mk_param "addr" u64p ] i32p;
              mk_extern "sa_std_net_udp_bind"
                [ mk_param "host" Raw_ptr; mk_param "host_len" u64p;
                  mk_param "port" u32p;
                  out_param "out_handle" u64p ] i32p;
              mk_extern "sa_std_net_udp_local_addr"
                [ mk_param "socket" u64p;
                  out_param "out_handle" u64p ] i32p;
              mk_extern "sa_std_net_udp_peer_addr"
                [ mk_param "socket" u64p;
                  out_param "out_handle" u64p ] i32p;
              mk_extern "sa_std_net_udp_connect"
                [ mk_param "socket" u64p;
                  mk_param "host" Raw_ptr; mk_param "host_len" u64p;
                  mk_param "port" u32p ] i32p;
              mk_extern "sa_std_net_udp_send"
                [ mk_param "socket" u64p; mk_param "buf" Raw_ptr;
                  mk_param "len" u64p;
                  out_param "out_written" u64p ] i32p;
              mk_extern "sa_std_net_udp_recv"
                [ mk_param "socket" u64p; mk_param "buf" Raw_ptr;
                  mk_param "cap" u64p;
                  out_param "out_read" u64p ] i32p;
              mk_extern "sa_std_net_udp_peek"
                [ mk_param "socket" u64p; mk_param "buf" Raw_ptr;
                  mk_param "cap" u64p;
                  out_param "out_read" u64p ] i32p;
              mk_extern "sa_std_net_udp_send_to"
                [ mk_param "socket" u64p; mk_param "buf" Raw_ptr;
                  mk_param "len" u64p;
                  mk_param "host" Raw_ptr; mk_param "host_len" u64p;
                  mk_param "port" u32p;
                  out_param "out_written" u64p ] i32p;
              mk_extern "sa_std_net_udp_recv_from"
                [ mk_param "socket" u64p; mk_param "buf" Raw_ptr;
                  mk_param "cap" u64p;
                  out_param "out_read" u64p;
                  out_param "out_addr" u64p ] i32p;
              mk_extern "sa_std_net_udp_peek_from"
                [ mk_param "socket" u64p; mk_param "buf" Raw_ptr;
                  mk_param "cap" u64p;
                  out_param "out_read" u64p;
                  out_param "out_addr" u64p ] i32p;
              mk_extern "sa_std_net_udp_set_broadcast"
                [ mk_param "socket" u64p;
                  mk_param "enabled" i32p ] i32p;
              mk_extern "sa_std_net_udp_broadcast"
                [ mk_param "socket" u64p;
                  out_param "out_enabled" i32p ] i32p;
              mk_extern "sa_std_net_udp_set_ttl"
                [ mk_param "socket" u64p;
                  mk_param "ttl" u32p ] i32p;
              mk_extern "sa_std_net_udp_ttl"
                [ mk_param "socket" u64p;
                  out_param "out_ttl" u32p ] i32p;
              ]
        in
        (* shardJ: the io runtime decls go through the same
           decl transform as the program's, so tuple types
           in the net surface ([accept] returning
           [(TcpStream, SocketAddr)], [recv_from] returning
           [(usize, SocketAddr)]) rewrite to the generated
           pair structs; pair structs first registered by
           the runtime are emitted here (the program's own
           were already emitted with [go_chan_decls]). *)
        let pair_before = !pair_structs in
        let runtime_decls =
          List.filter_map transform_decl
            (Sla_parser.parse_source io_runtime_src).decls
        in
        let new_pair_decls =
          List.filter_map
            (fun (name, fields) ->
               if List.mem_assoc name pair_before then None
               else
                 Some
                   (Struct
                      { sname = name; stparams = [];
                        sopaque = false; sunion = false;
                        sfields = fields; sspan = dummy }))
            !pair_structs
        in
        externs @ new_pair_decls @ runtime_decls
    in
    { decls =
        runtime_structs @ time_externs @ bt_externs
        @ go_chan_externs @ go_chan_decls @ io_decls
        @ runtime_helpers (List.rev !async_kinds)
        @ List.map (fun f -> Func f) (List.rev !seg_decls)
        @ bt_dyn_decls @ bt_upcast_decls @ bt_mutex_decls @ ctx.bt_decls
        @ (if io_decls = [] then decls
           else
             (* shardJ: the io runtime declares
                [__Rt2saIpAddr] itself (its source is parsed
                standalone); drop the program's identical
                declaration (the translator's
                [parse::<IpAddr>()] helper enum) so the
                merged program has exactly one. *)
             List.filter
               (function
                 | Enum e -> e.ename <> "__Rt2saIpAddr"
                 | _ -> true)
               decls) }
  end
