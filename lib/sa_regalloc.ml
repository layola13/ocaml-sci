(* hark sla-size: SA_REGALLOC=1 -- keep SA temporaries in registers
   instead of frame slots, as a post-emission pass over one function's
   Intel-syntax text.

   The emitter gives every SA register a frame slot ([rbp-N]) and
   routes nearly every instruction through it: compute in rax, store to
   the slot, reload into rcx for the consumer.  This pass works on the
   finished text of one function:

   1. zero-init: [lea rax,[rbp-N]] followed by a run of
      [mov qword ptr [rax+8k], 0] (stack_alloc zeroing) becomes
      [xorps xmm15,xmm15] + [movups [rax+16k], xmm15] (xmm15 is never
      used by the emitter or the runtime templates).
   2. slot forwarding: inside straight-line code a reload
      [mov rY, [rbp-N]] of a slot last stored from rX (rX unchanged
      since) becomes [mov rY, rX] or disappears.
   3. dead slot stores: [mov [rbp-N], rX] whose slot is dead
      (backward liveness over the function CFG) is deleted.
   4. register copy propagation + dead register definitions
      ([mov/lea/movzx/movsx] whose destination is dead).
   5. def retargeting: [op rA, src ; mov rB, rA] with rA dead
      becomes [op rB, src].

   Only "candidate" slots take part: slots never named by a [lea] and
   outside every stack_alloc area (exact extents come from the emitter,
   see [areas]).  No GC root scanner reads frames (manual freelist
   allocator, see Emit_asm.flush_pins), so calls neither read nor write
   candidate slots; their address is never taken.  Every instruction
   the pass does not model kills all forwarding facts and reads every
   register; unknown jump targets read every slot and register.
   Default off; SA_REGALLOC=1 turns it on. *)

let enabled () =
  match Sys.getenv_opt "SA_REGALLOC" with
  | Some "1" -> true
  | _ -> false

(* stack_alloc areas of the function being emitted: (off, size) means
   bytes [rbp-off, rbp-off+size).  Set by Emit_asm.emit_function. *)
let timing = Sys.getenv_opt "SA_REGALLOC_TIMING" = Some "1"
let t_acc : (string, float) Hashtbl.t = Hashtbl.create 16
let t_calls : (string, int) Hashtbl.t = Hashtbl.create 16
let timed name f =
  if not timing then f () else begin
    let t0 = Unix.gettimeofday () in
    let r = f () in
    let dt = Unix.gettimeofday () -. t0 in
    Hashtbl.replace t_acc name (dt +. (try Hashtbl.find t_acc name with Not_found -> 0.));
    Hashtbl.replace t_calls name (1 + (try Hashtbl.find t_calls name with Not_found -> 0));
    r
  end
let loop1_iters = ref 0 and loop1_changed = ref 0 and loop2_iters = ref 0 and loop2_changed = ref 0
(* phase accounting (83993 step 0, timing mode only): per-phase changed
   counts, rbp bail count, R2-skip eligibility (promote unchanged and
   loop1 converged).  Production path untouched. *)
let phase_changed : (string, int) Hashtbl.t = Hashtbl.create 16
let bail_count = ref 0 and opt_calls = ref 0 and r2_eligible = ref 0
let p_t0 = ref 0.
let p_mark name =
  if timing then begin
    let now = Unix.gettimeofday () in
    let dt = now -. !p_t0 in
    Hashtbl.replace t_acc name (dt +. (try Hashtbl.find t_acc name with Not_found -> 0.));
    Hashtbl.replace t_calls name (1 + (try Hashtbl.find t_calls name with Not_found -> 0));
    p_t0 := now
  end
let p_ns2 = ref 0 and p_nsmax = ref 0
let p_ns = ref 0 and p_order = ref 0 and p_assigned = ref 0
let promote_changed = ref 0 and promote_calls = ref 0 and retarget_cand = ref 0 and retarget_done = ref 0 and reg_dead = ref 0
let () = if timing then at_exit (fun () ->
  Printf.eprintf "PSTATS ns=%d ns2=%d nsmax=%d order=%d assigned=%d\n" !p_ns !p_ns2 !p_nsmax !p_order !p_assigned;
  Printf.eprintf "LOOPS loop1 iters=%d changed=%d loop2 iters=%d changed=%d promote_changed=%d/%d retarget_cand=%d done=%d reg_dead=%d\n" !loop1_iters !loop1_changed !loop2_iters !loop2_changed !promote_changed !promote_calls !retarget_cand !retarget_done !reg_dead;
  Printf.eprintf "PHASE opt_calls=%d bail=%d r2_eligible=%d\n" !opt_calls !bail_count !r2_eligible;
  Hashtbl.iter (fun k v -> Printf.eprintf "CHANGED %s %d\n" k v) phase_changed;
  Hashtbl.iter (fun k v -> Printf.eprintf "TIMING %s %.3fs calls=%d\n" k v (Hashtbl.find t_calls k)) t_acc)

let areas : (int * int) list ref = ref []

(* ---------- registers ---------- *)

let fam_names = [|
  [| "rax"; "eax"; "ax"; "al" |]; [| "rbx"; "ebx"; "bx"; "bl" |];
  [| "rcx"; "ecx"; "cx"; "cl" |]; [| "rdx"; "edx"; "dx"; "dl" |];
  [| "rsi"; "esi"; "si"; "sil" |]; [| "rdi"; "edi"; "di"; "dil" |];
  [| "r8"; "r8d"; "r8w"; "r8b" |]; [| "r9"; "r9d"; "r9w"; "r9b" |];
  [| "r10"; "r10d"; "r10w"; "r10b" |]; [| "r11"; "r11d"; "r11w"; "r11b" |];
  [| "r12"; "r12d"; "r12w"; "r12b" |]; [| "r13"; "r13d"; "r13w"; "r13b" |];
  [| "r14"; "r14d"; "r14w"; "r14b" |]; [| "r15"; "r15d"; "r15w"; "r15b" |];
|]
let f_rbp = 14
let f_rsp = 15
let nfam = 16
let all_regs = (1 lsl nfam) - 1

(* name -> (family, size index 0=64 1=32 2=16 3=8); rbp/rsp families
   are never renamed; ah..dh map to their family with index 4. *)
let reg_tbl : (string, int * int) Hashtbl.t =
  let t = Hashtbl.create 96 in
  Array.iteri (fun f ns -> Array.iteri (fun k n -> Hashtbl.replace t n (f, k)) ns)
    fam_names;
  List.iter (fun n -> Hashtbl.replace t n (f_rbp, 4)) [ "rbp"; "ebp"; "bp"; "bpl" ];
  List.iter (fun n -> Hashtbl.replace t n (f_rsp, 4)) [ "rsp"; "esp"; "sp"; "spl" ];
  List.iter (fun (n, f) -> Hashtbl.replace t n (f, 4))
    [ ("ah", 0); ("bh", 1); ("ch", 2); ("dh", 3) ];
  t

let reg_of s = Hashtbl.find_opt reg_tbl s
let full64_memo : (string, bool) Hashtbl.t = Hashtbl.create 64
let is_full64 s =
  match Hashtbl.find_opt full64_memo s with
  | Some b -> b
  | None ->
      let b = match reg_of s with Some (f, 0) -> f < 14 | _ -> false in
      Hashtbl.replace full64_memo s b; b
let bit f = 1 lsl f

let is_ident_start c = c >= 'a' && c <= 'z'
let is_ident c = (c >= 'a' && c <= 'z') || (c >= '0' && c <= '9')

(* per-function operand memos, reset at [optimize] entry; operands
   repeat heavily across the passes *)
let regs_memo : (string, int) Hashtbl.t = Hashtbl.create 256
let slot_memo : (string, int option) Hashtbl.t = Hashtbl.create 256
let slot_exact_memo : (string, int option) Hashtbl.t = Hashtbl.create 256

(* registers named anywhere in an operand *)
let regs_of_uncached (o : string) =
  let m = ref 0 and i = ref 0 and n = String.length o in
  while !i < n do
    if is_ident_start o.[!i] && (!i = 0 || not (is_ident o.[!i - 1])) then begin
      let j = ref !i in
      while !j < n && is_ident o.[!j] do incr j done;
      (match reg_of (String.sub o !i (!j - !i)) with
       | Some (f, _) -> m := !m lor bit f
       | None -> ());
      i := !j
    end else incr i
  done;
  !m

let regs_of o =
  match Hashtbl.find_opt regs_memo o with
  | Some m -> m
  | None -> let m = regs_of_uncached o in Hashtbl.replace regs_memo o m; m

(* precomputed operand facts, computed once per ins and shared by
   every pass instead of re-hashing operand strings each time.
   o_slot/o_slot_exact/o_slot_tail: slot offset or -1 (tail = the
   operand ends with exactly [rbp-N] from its first '[').
   o_fam/o_sz: exact register family/size or -1 (sz 4 = rbp/rsp/ah..).
   o_size: size prefix class, 0..3 qword..byte, -1 none, -2 bare '['.
   o_zero_off: k for qword ptr [rax+8k] zeroing stores, else -1. *)
type opinfo = { o_regs : int; o_slot : int; o_slot_exact : int;
                o_slot_tail : int; o_fam : int; o_sz : int;
                o_mem : bool; o_size : int; o_qword : bool;
                o_zero_off : int; o_rbp_ok : bool }
(* rename registers of the families in [sub] (family -> family) *)
let rename_regs (o : string) (x : opinfo) (sub : int array) (sub_mask : int) =
  if x.o_fam >= 0 then
    if x.o_sz < 4 && sub.(x.o_fam) >= 0 then Some fam_names.(sub.(x.o_fam)).(x.o_sz)
    else None
  else if x.o_regs land sub_mask = 0 then None else
  let b = Buffer.create (String.length o) in
  let i = ref 0 and n = String.length o and changed = ref false in
  while !i < n do
    if is_ident_start o.[!i] && (!i = 0 || not (is_ident o.[!i - 1])) then begin
      let j = ref !i in
      while !j < n && is_ident o.[!j] do incr j done;
      let w = String.sub o !i (!j - !i) in
      (match reg_of w with
       | Some (f, k) when k < 4 && sub.(f) >= 0 ->
           Buffer.add_string b fam_names.(sub.(f)).(k); changed := true
       | _ -> Buffer.add_string b w);
      i := !j
    end else begin Buffer.add_char b o.[!i]; incr i end
  done;
  if !changed then Some (Buffer.contents b) else None

(* ---------- lines ---------- *)

type kind = K_ok | K_call | K_end | K_jmp of string | K_jcc of string | K_unk | K_lab | K_raw

(* rw cache: the label set of one function never changes during
   [optimize] (labels are never added or dropped), and every [ins]
   is created fresh by parsing or rewriting within one call, so the
   cached (reads, writes, kind) stays valid for the ins lifetime.
   [raw_span] packs (offset, length) of the original line inside
   [raw_text] (the whole function text, shared, never copied per
   line); -1 means the ins was rewritten and renders from op/ops. *)
type ins = { op : string; ops : string array;
             mutable raw_text : string; mutable raw_span : int;
             mutable rw_cache : (int * int * kind) option;
             mutable info : opinfo array option }
type line = Lab of string * string | Ins of ins | Raw of string

(* Intern pool for op and operand strings, keyed by byte bounds in
   the source text so a hit allocates nothing.  Operands repeat
   heavily (big.sa: ~1.41M occurrences, ~2.6k distinct), so sharing
   one string per distinct operand removes most parse allocation
   and the young-heap copying of those strings in later passes.
   Strings are immutable and nothing compares them physically, so
   sharing is unobservable.  Reset alongside the opinfo memo in
   [optimize] once it grows past a cap. *)
let intern_buckets : string list array ref = ref (Array.make 16384 [])
let intern_count = ref 0

let intern_hash_bounds (s : string) lo hi =
  let h = ref (5381 + (hi - lo)) in
  for i = lo to hi - 1 do
    h := (!h * 33) lxor Char.code s.[i]
  done;
  !h

let intern_grow () =
  let old = !intern_buckets in
  let nb = Array.make (2 * Array.length old) [] in
  let mask = Array.length nb - 1 in
  Array.iter
    (List.iter
       (fun s ->
          let b = intern_hash_bounds s 0 (String.length s) land mask in
          nb.(b) <- s :: nb.(b)))
    old;
  intern_buckets := nb

let intern_bounds (s : string) lo hi =
  let len = hi - lo in
  let buckets = !intern_buckets in
  let b = intern_hash_bounds s lo hi land (Array.length buckets - 1) in
  let rec find = function
    | [] -> None
    | x :: rest ->
        if String.length x = len
           && (let rec eq k = k >= len || (x.[k] = s.[lo + k] && eq (k + 1)) in
               eq 0)
        then Some x
        else find rest
  in
  match find buckets.(b) with
  | Some x -> x
  | None ->
      let x = String.sub s lo len in
      buckets.(b) <- x :: buckets.(b);
      incr intern_count;
      if !intern_count > 2 * Array.length buckets then intern_grow ();
      x

(* segment bounds scratch for [split_ops_bounds]; reused across
   lines (parsing is single-threaded and non-reentrant), so the
   common 1-2 operand split allocates only the result array *)
let seg_scratch : int array ref = ref (Array.make 16 0)

let split_ops_bounds (s : string) lo hi =
  (* split on top-level commas, trimming each operand by index;
     empty segments are skipped, exactly as the old list version *)
  let nseg = ref 0 and depth = ref 0 and start = ref lo in
  let push stop =
    let i = ref !start and j = ref stop in
    while !i < !j && (s.[!i] = ' ' || s.[!i] = '\t') do incr i done;
    while !j > !i && (s.[!j - 1] = ' ' || s.[!j - 1] = '\t') do decr j done;
    if !j > !i then begin
      if 2 * (!nseg + 1) > Array.length !seg_scratch then begin
        let nb = Array.make (2 * Array.length !seg_scratch) 0 in
        Array.blit !seg_scratch 0 nb 0 (2 * !nseg);
        seg_scratch := nb
      end;
      !seg_scratch.(2 * !nseg) <- !i;
      !seg_scratch.(2 * !nseg + 1) <- !j;
      incr nseg
    end
  in
  for i = lo to hi - 1 do
    match s.[i] with
    | '[' -> incr depth
    | ']' -> decr depth
    | ',' when !depth = 0 -> push i; start := i + 1
    | _ -> ()
  done;
  push hi;
  Array.init !nseg
    (fun k -> intern_bounds s !seg_scratch.(2 * k) !seg_scratch.(2 * k + 1))

(* Parse one line given by bounds [ls, le) in [text].  Classification
   is identical to the old per-line-string version: blank/comment,
   label (ends ':' with no space), directive ('.'), any '"' makes it
   raw, otherwise an instruction up to the first '#'. *)
let parse_bounds (text : string) ls le : line =
  let i0 = ref ls and i1 = ref le in
  while !i0 < !i1 && (text.[!i0] = ' ' || text.[!i0] = '\t' || text.[!i0] = '\n')
  do incr i0 done;
  while !i1 > !i0
        && (text.[!i1 - 1] = ' ' || text.[!i1 - 1] = '\t' || text.[!i1 - 1] = '\n')
  do decr i1 done;
  let n = !i1 - !i0 in
  if n = 0 || text.[!i0] = '#' then Raw (String.sub text ls (le - ls))
  else begin
    (* one bounded scan for the three markers the classification
       needs; unbounded index searches would run past the line *)
    let first_space = ref (-1) and first_hash = ref (-1) in
    let has_quote = ref false in
    for i = !i0 to !i1 - 1 do
      match text.[i] with
      | ' ' -> if !first_space < 0 then first_space := i
      | '#' -> if !first_hash < 0 then first_hash := i
      | '"' -> has_quote := true
      | _ -> ()
    done;
    if text.[!i1 - 1] = ':' && !first_space < 0 then
      Lab (String.sub text !i0 (n - 1), String.sub text ls (le - ls))
    else if text.[!i0] = '.' then Raw (String.sub text ls (le - ls))
    else if !has_quote then Raw (String.sub text ls (le - ls))
    else begin
      let stop = ref (if !first_hash >= 0 then !first_hash else !i1) in
      while !stop > !i0 && text.[!stop - 1] = ' ' do decr stop done;
      let raw_span = (ls lsl 32) lor (le - ls) in
      if !first_space >= 0 && !first_space < !stop then
        Ins { op = intern_bounds text !i0 !first_space;
              ops = split_ops_bounds text (!first_space + 1) !stop;
              raw_text = text; raw_span; rw_cache = None; info = None }
      else
        Ins { op = intern_bounds text !i0 !stop; ops = [||];
              raw_text = text; raw_span; rw_cache = None; info = None }
    end
  end

(* Split [text] into lines and parse each in place, building the
   result array directly: no split list, no per-line strings for
   instructions, no intermediate operand lists.  Line semantics
   match the old split_on_char + drop-trailing-empty version,
   including empty text yielding one empty raw line. *)
let parse_text (text : string) : line array =
  let n = String.length text in
  if n = 0 then [| parse_bounds text 0 0 |]
  else begin
    (* exact line count first (C memchr per line) so the result
       array is allocated once at final size: an over-allocated
       growable array plus a trimming copy measurably inflates the
       major heap and the GC slices charged to later passes *)
    let cnt = ref 0 and pos = ref 0 in
    while !pos < n do
      incr cnt;
      match String.index_from_opt text !pos '\n' with
      | Some i -> pos := i + 1
      | None -> pos := n
    done;
    let arr = Array.make !cnt (Raw "") in
    let idx = ref 0 in
    pos := 0;
    while !pos < n do
      let le =
        match String.index_from_opt text !pos '\n' with
        | Some i -> i
        | None -> n
      in
      arr.(!idx) <- parse_bounds text !pos le;
      incr idx;
      pos := le + 1
    done;
    arr
  end

let render = function
  | Lab (_, l) -> l
  | Raw l -> l
  | Ins ins when ins.raw_span >= 0 ->
      String.sub ins.raw_text (ins.raw_span lsr 32)
        (ins.raw_span land 0xffffffff)
  | Ins { op; ops; _ } ->
      if Array.length ops = 0 then "    " ^ op
      else "    " ^ op ^ " " ^ String.concat ", " (Array.to_list ops)

let mk op ops =
  Ins { op; ops; raw_text = ""; raw_span = -1; rw_cache = None; info = None }

(* ---------- slots ---------- *)

let find_sub (s : string) (p : string) =
  let n = String.length s and m = String.length p in
  let rec eq i k = k >= m || (s.[i + k] = p.[k] && eq i (k + 1)) in
  let rec go i = if i + m > n then None else if eq i 0 then Some i else go (i + 1) in
  go 0

(* [rbp-N] inside an operand -> N *)
let slot_in_uncached (o : string) =
  match find_sub o "[rbp-" with
  | None -> None
  | Some i ->
      let j = ref (i + 5) and n = String.length o in
      while !j < n && o.[!j] >= '0' && o.[!j] <= '9' do incr j done;
      if !j < n && o.[!j] = ']' && !j > i + 5 then
        Some (int_of_string (String.sub o (i + 5) (!j - i - 5)))
      else None

let slot_in o =
  match Hashtbl.find_opt slot_memo o with
  | Some v -> v
  | None -> let v = slot_in_uncached o in Hashtbl.replace slot_memo o v; v

(* operand is exactly a qword slot reference *)
let slot_exact_uncached (o : string) =
  let pre = "qword ptr " in
  let o' =
    if String.length o > String.length pre
       && String.sub o 0 (String.length pre) = pre
    then String.sub o (String.length pre) (String.length o - String.length pre)
    else o
  in
  if String.length o' > 6 && String.sub o' 0 5 = "[rbp-"
     && o'.[String.length o' - 1] = ']'
  then slot_in o' else None

let slot_exact o =
  match Hashtbl.find_opt slot_exact_memo o with
  | Some v -> v
  | None -> let v = slot_exact_uncached o in Hashtbl.replace slot_exact_memo o v; v

let starts p s =
  let m = String.length p in
  String.length s >= m &&
  (let rec go k = k >= m || (s.[k] = p.[k] && go (k + 1)) in go 0)

(* per-operand frame-pointer predicate, verbatim from the old
   [rbp_ok] scan in [optimize]: any "bp" substring is suspect
   unless it is a single [rbp-N] slot reference, or no rbp-family
   register is mentioned outside that slot reference.  Computed
   once per distinct operand (opinfo memo) instead of once per
   occurrence; the substring quirks are load-bearing -- a symbol
   like [bp_handler] bails: '_' splits idents in [regs_of], so
   the bp token hits the rbp family. *)
let rbp_operand_ok (o : string) (regs : int) (slot : int) : bool =
  match find_sub o "bp" with
  | None -> true
  | Some _ ->
      (match find_sub o "[rbp-" with
       | Some i ->
           let j = ref (i + 5) and n = String.length o in
           while !j < n && o.[!j] >= '0' && o.[!j] <= '9' do incr j done;
           !j < n && o.[!j] = ']' && !j > i + 5
           && find_sub (String.sub o 0 i) "bp" = None
           && find_sub (String.sub o (!j + 1) (n - !j - 1)) "bp" = None
       | None -> false)
      || (regs land bit f_rbp = 0
          || (slot >= 0
              && (let i = Option.get (find_sub o "[rbp-") in
                  regs_of (String.sub o 0 i) land bit f_rbp = 0
                  && (let j = String.index_from o i ']' in
                      regs_of (String.sub o (j + 1) (String.length o - j - 1))
                      land bit f_rbp = 0))))

let compute_opinfo (o : string) : opinfo =
  let n = String.length o in
  let regs = regs_of o in
  let slot = (match slot_in o with Some v -> v | None -> -1) in
  let slot_tail =
    match String.index_opt o '[' with
    | Some i when n >= i + 7 && o.[n - 1] = ']'
                  && o.[i + 1] = 'r' && o.[i + 2] = 'b' && o.[i + 3] = 'p'
                  && o.[i + 4] = '-' ->
        let j = ref (i + 5) in
        while !j < n - 1 && o.[!j] >= '0' && o.[!j] <= '9' do incr j done;
        if !j = n - 1 && !j > i + 5 then
          int_of_string (String.sub o (i + 5) (!j - i - 5))
        else -1
    | _ -> -1
  in
  let (fam, sz) = match reg_of o with Some (f, k) -> (f, k) | None -> (-1, -1) in
  { o_regs = regs;
    o_slot = slot;
    o_slot_exact = (match slot_exact o with Some v -> v | None -> -1);
    o_slot_tail = slot_tail;
    o_fam = fam; o_sz = sz;
    o_mem = String.contains o '[';
    o_size =
      (if starts "qword ptr " o then 0
       else if starts "dword ptr " o then 1
       else if starts "word ptr " o then 2
       else if starts "byte ptr " o then 3
       else if starts "[" o then -2 else -1);
    o_qword = starts "qword ptr" o;
    o_zero_off =
      (if o = "qword ptr [rax]" then 0
       else if starts "qword ptr [rax+" o && n > 0 && o.[n - 1] = ']' then
         (match int_of_string_opt (String.sub o 15 (n - 16)) with
          | Some k -> k | None -> -1)
       else -1);
    o_rbp_ok = rbp_operand_ok o regs slot }

let opinfo_memo : (string, opinfo) Hashtbl.t = Hashtbl.create 1024
let opinfo_of o =
  match Hashtbl.find_opt opinfo_memo o with
  | Some v -> v
  | None -> let v = compute_opinfo o in Hashtbl.replace opinfo_memo o v; v

let info_of (ins : ins) : opinfo array =
  match ins.info with
  | Some a -> a
  | None ->
      let a = Array.map opinfo_of ins.ops in
      ins.info <- Some a; a

let full64_info (x : opinfo) = x.o_sz = 0 && x.o_fam >= 0 && x.o_fam < 14

(* opinfo of a plain register operand fam_names.(f).(z), prebuilt so
   promote rewrite can patch a line's info in place instead of
   dropping it and making later passes recompute it; field-for-field
   what [compute_opinfo] returns for that name *)
let reg_opinfo =
  Array.init nfam (fun f ->
    Array.init 4 (fun z ->
      { o_regs = bit f; o_slot = -1; o_slot_exact = -1; o_slot_tail = -1;
        o_fam = f; o_sz = z; o_mem = false; o_size = -1; o_qword = false;
        o_zero_off = -1; o_rbp_ok = (f <> f_rbp) }))

(* ---------- register effects ---------- *)

let arg_regs = bit 0 lor bit 2 lor bit 3 lor bit 4 lor bit 5 lor bit 6 lor bit 7 lor bit f_rsp
let caller_saved = bit 0 lor bit 2 lor bit 3 lor bit 4 lor bit 5 lor bit 6 lor bit 7 lor bit 8 lor bit 9

let movs = [ "mov"; "movzx"; "movsx"; "movsxd"; "lea" ]
let alu2 = [ "add"; "sub"; "and"; "or"; "xor"; "adc"; "sbb"; "shl"; "shr"; "sar"; "rol"; "ror" ]
let shifts = [ "shl"; "shr"; "sar"; "rol"; "ror" ]
let un1 = [ "neg"; "not"; "inc"; "dec" ]

(* (reads, writes, kind) *)
let reg_rw_uncached labels (l : line) =
  match l with
  | Lab _ -> (0, 0, K_lab)
  | Raw _ -> (0, 0, K_raw)
  | Ins ({ op; ops; _ } as ins) ->
      let info = info_of ins in
      let nops = Array.length ops in
      if op = "xorps" && nops = 2 && ops.(0) = "xmm15" && ops.(1) = "xmm15" then (0, 0, K_ok)
      else if op = "movups" && nops = 2 && ops.(1) = "xmm15" && info.(0).o_mem then
        (info.(0).o_regs, 0, K_ok)
      else if op = "call" then (arg_regs, caller_saved, K_call)
      else if op = "syscall" then
        (bit 0 lor bit 5 lor bit 4 lor bit 3 lor bit 8 lor bit 6 lor bit 7,
         bit 0 lor bit 2 lor bit 9, K_call)
      else if op = "ret" || op = "ud2" then (all_regs, 0, K_end)
      else if op.[0] = 'j' then begin
        if nops = 1 && Hashtbl.mem labels ops.(0) then
          (0, 0, if op = "jmp" then K_jmp ops.(0) else K_jcc ops.(0))
        else (all_regs, 0, K_end)
      end
      else if nops = 0 then (all_regs, 0, K_unk)
      else begin
        let r = ref 0 in
        for k = 1 to nops - 1 do r := !r lor info.(k).o_regs done;
        let dmem = info.(0).o_mem in
        if dmem then r := !r lor info.(0).o_regs;
        let dreg () =
          if info.(0).o_fam >= 0 then Some (info.(0).o_fam, info.(0).o_sz) else None in
        if List.mem op movs && nops = 2 then begin
          if dmem then (!r, 0, K_ok)
          else match dreg () with
            | Some (f, k) when k < 4 ->
                let r = if k >= 2 then !r lor bit f else !r in
                (r, bit f, K_ok)
            | _ -> (all_regs, 0, K_unk)
        end
        else if (op = "cmp" || op = "test") && nops = 2 then (!r lor info.(0).o_regs, 0, K_ok)
        else if (List.mem op alu2 && nops = 2) || (List.mem op un1 && nops = 1)
                || (op = "imul" && nops = 2) || (starts "cmov" op && nops = 2) then begin
          if dmem then (!r, 0, K_ok)
          else match dreg () with
            | Some (f, k) when k < 4 -> (!r lor bit f, bit f, K_ok)
            | _ -> (all_regs, 0, K_unk)
        end
        else if op = "imul" && nops = 3 && not dmem then
          (match dreg () with
           | Some (f, k) when k < 2 -> (!r, bit f, K_ok)
           | _ -> (all_regs, 0, K_unk))
        else if starts "set" op && nops = 1 then begin
          if dmem then (!r, 0, K_ok)
          else match dreg () with
            | Some (f, k) when k < 4 -> (bit f, bit f, K_ok)
            | _ -> (all_regs, 0, K_unk)
        end
        else (all_regs, 0, K_unk)
      end

let reg_rw labels (l : line) =
  match l with
  | Ins ins ->
      (match ins.rw_cache with
       | Some v -> v
       | None ->
           let v = reg_rw_uncached labels l in
           ins.rw_cache <- Some v; v)
  | Lab _ -> (0, 0, K_lab)
  | Raw _ -> (0, 0, K_raw)

let label_index (a : line array) =
  let t = Hashtbl.create 64 in
  Array.iteri (fun i l -> match l with Lab (n, _) -> Hashtbl.replace t n i | _ -> ()) a;
  t

let succs labels kinds i n =
  match kinds.(i) with
  | K_jmp l -> [ Hashtbl.find labels l ]
  | K_end -> []
  | K_jcc l -> [ Hashtbl.find labels l; i + 1 ]
  | _ -> if i + 1 < n then [ i + 1 ] else []

let succ_iter labels kinds i n f =
  match kinds.(i) with
  | K_jmp l -> f (Hashtbl.find labels l)
  | K_end -> ()
  | K_jcc l -> f (Hashtbl.find labels l); if i + 1 < n then f (i + 1)
  | _ -> if i + 1 < n then f (i + 1)

let preds_of labels kinds n =
  let preds = Array.make n [] in
  for i = 0 to n - 1 do
    match kinds.(i) with
    | K_jmp l -> let s = Hashtbl.find labels l in preds.(s) <- i :: preds.(s)
    | K_end -> ()
    | K_jcc l ->
        let s = Hashtbl.find labels l in preds.(s) <- i :: preds.(s);
        if i + 1 < n then preds.(i + 1) <- i :: preds.(i + 1)
    | _ -> if i + 1 < n then preds.(i + 1) <- i :: preds.(i + 1)
  done;
  preds

(* slot bitsets as 62-bit words in a flat int array *)
let words_of nbits = (nbits + 61) / 62
let bit_set a base i = a.(base + i / 62) <- a.(base + i / 62) lor (1 lsl (i mod 62))
let bit_clr a base i = a.(base + i / 62) <- a.(base + i / 62) land lnot (1 lsl (i mod 62))
let bit_mem a base i = a.(base + i / 62) land (1 lsl (i mod 62)) <> 0
let lowbit_idx : (int, int) Hashtbl.t =
  let t = Hashtbl.create 64 in
  for k = 0 to 61 do Hashtbl.replace t (1 lsl k) k done; t
let iter_set_bits w f =
  let w = ref w in
  while !w <> 0 do
    let lb = !w land (- !w) in
    f (Hashtbl.find lowbit_idx lb);
    w := !w lxor lb
  done

(* backward register liveness; live.(i) = live-in of line i.
   Worklist seeded in reverse order (RPO of the fallthrough chain):
   a line is revisited only when a successor's live-in grew. *)
let reg_live_untimed (a : line array) labels =
  let n = Array.length a in
  let rw = Array.make n (0, 0, K_raw) in
  let kinds = Array.make n K_raw in
  Array.iteri
    (fun i l -> let v = reg_rw labels l in rw.(i) <- v;
                kinds.(i) <- (let (_, _, k) = v in k))
    a;
  let live = Array.make n 0 in
  let live_out i =
    match kinds.(i) with
    | K_jmp l -> live.(Hashtbl.find labels l)
    | K_end -> 0
    | K_jcc l ->
        if i + 1 >= n then all_regs
        else live.(Hashtbl.find labels l) lor live.(i + 1)
    | _ -> if i + 1 >= n then all_regs else live.(i + 1)
  in
  let preds = preds_of labels kinds n in
  let inq = Array.make n true in
  let stack = ref (List.init n (fun i -> n - 1 - i)) in
  while !stack <> [] do
    let i = List.hd !stack in
    stack := List.tl !stack; inq.(i) <- false;
    let (r, w, _) = rw.(i) in
    let li = (live_out i land lnot w) lor r in
    if li <> live.(i) then begin
      live.(i) <- li;
      List.iter
        (fun pr -> if not inq.(pr) then begin inq.(pr) <- true; stack := pr :: !stack end)
        preds.(i)
    end
  done;
  (rw, kinds, live_out)

let reg_live a labels = timed "reg_live" (fun () -> reg_live_untimed a labels)

(* ---------- passes ---------- *)

let zero_pass labels (a : line array) =
  let out = ref [] and i = ref 0 and n = Array.length a in
  (* xmm15 is known zero from an earlier xorps in the same block when
     only modelled instructions ran since (no call/unknown/label) *)
  let xz = ref false in
  let track l =
    match l with
    | Lab _ -> xz := false
    | Raw _ -> ()
    | Ins _ ->
        (match reg_rw labels l with
         | (_, _, (K_ok | K_jmp _ | K_jcc _)) -> ()
         | _ -> xz := false)
  in
  let zero_off = function
    | Ins ({ op = "mov"; ops = [| _; "0" |]; _ } as ins) ->
        let k = (info_of ins).(0).o_zero_off in
        if k >= 0 then Some k else None
    | _ -> None
  in
  while !i < n do
    (match a.(!i) with
     | Ins ({ op = "lea"; ops = [| "rax"; _ |]; _ } as ins)
       when (info_of ins).(1).o_slot_exact >= 0 ->
         let ks = ref [] and j = ref (!i + 1) in
         let continue_ = ref true in
         while !continue_ && !j < n do
           match zero_off a.(!j) with
           | Some k -> ks := k :: !ks; incr j
           | None -> continue_ := false
         done;
         let ks = List.rev !ks in
         let cnt = List.length ks in
         if cnt >= 2 && ks = List.init cnt (fun k -> 8 * k) then begin
           out := a.(!i) :: !out;
           if not !xz || Sys.getenv_opt "SA_REGALLOC_XZ" = Some "0" then
             out := mk "xorps" [| "xmm15"; "xmm15" |] :: !out;
           xz := true;
           let k = ref 0 in
           while !k + 16 <= 8 * cnt do
             out := mk "movups"
                 [| (if !k = 0 then "[rax]" else Printf.sprintf "[rax+%d]" !k); "xmm15" |]
               :: !out;
             k := !k + 16
           done;
           if !k < 8 * cnt then
             out := mk "mov" [| Printf.sprintf "qword ptr [rax+%d]" !k; "0" |] :: !out;
           i := !j
         end else begin track a.(!i); out := a.(!i) :: !out; incr i end
     | l -> track l; out := l :: !out; incr i)
  done;
  Array.of_list (List.rev !out)

(* candidate slot test *)
let make_cand (a : line array) =
  let leas = Hashtbl.create 16 in
  Array.iter
    (function
      | Ins ({ op = "lea"; ops; _ } as ins) when Array.length ops = 2 ->
          let sl = (info_of ins).(1).o_slot in
          if sl >= 0 then Hashtbl.replace leas sl ()
      | _ -> ())
    a;
  let areas = !areas in
  let memo = Hashtbl.create 64 in
  fun s ->
    match Hashtbl.find_opt memo s with
    | Some b -> b
    | None ->
        let b =
          (not (Hashtbl.mem leas s))
          && List.for_all (fun (off, sz) -> not (s <= off && s > off - sz)) areas
          (* a qword at [rbp-s] spans [rbp-s, rbp-s+8): it must not
             reach into an area either *)
          && List.for_all (fun (off, sz) -> not (s - 8 < off && s > off - sz)) areas
        in
        Hashtbl.replace memo s b; b

(* slot forwarding (forward, straight-line) *)
let fwd_pass cand labels (a : line array) =
  let fmap : (int, int) Hashtbl.t = Hashtbl.create 16 in  (* slot -> family *)
  let by_reg : int list array = Array.make nfam [] in
  let kill_reg f =
    List.iter
      (fun s -> if Hashtbl.find_opt fmap s = Some f then Hashtbl.remove fmap s)
      by_reg.(f);
    by_reg.(f) <- []
  in
  let reset_fwd () = Hashtbl.reset fmap; Array.fill by_reg 0 nfam [] in
  let out = Array.copy a in
  let drop = Array.make (Array.length a) false in
  Array.iteri
    (fun i l ->
       match l with
       | Lab _ -> reset_fwd ()
       | Raw _ -> ()
       | Ins ({ op; ops; _ } as ins) ->
           let info = info_of ins in
           let handled =
             if op = "mov" && Array.length ops = 2 && full64_info info.(0) then
               let s = info.(1).o_slot_exact in
               if s >= 0 && cand s && Hashtbl.mem fmap s then begin
                   let src = Hashtbl.find fmap s in
                   let df = info.(0).o_fam in
                   if src = df then drop.(i) <- true
                   else out.(i) <- mk "mov" [| ops.(0); fam_names.(src).(0) |];
                   kill_reg df; true
               end else false
             else false
           in
           if not handled then begin
             let (_, w, kind) = reg_rw labels l in
             match kind with
             | K_ok ->
                 (if Array.length ops > 0 then
                    let s = info.(0).o_slot in
                    if s >= 0 && op <> "cmp" && op <> "test" then Hashtbl.remove fmap s);
                 for f = 0 to nfam - 1 do if w land bit f <> 0 then kill_reg f done;
                 if op = "mov" && Array.length ops = 2 && full64_info info.(1) then
                   (let s = info.(0).o_slot_exact in
                    if s >= 0 && cand s then begin
                        let f = info.(1).o_fam in
                        Hashtbl.replace fmap s f; by_reg.(f) <- s :: by_reg.(f)
                    end)
             | _ -> reset_fwd ()
           end)
    a;
  let r = ref [] in
  Array.iteri (fun i l -> if not drop.(i) then r := l :: !r) out;
  Array.of_list (List.rev !r)

(* dead slot store elimination; slot sets as sorted int lists would be
   slow on big functions, so candidate slots get dense indices and
   sets are Bytes bitsets (bit nslots = "all") *)
let dse_pass cand (a : line array) =
  let labels = label_index a in
  let idx = Hashtbl.create 64 in
  let nsl = ref 0 in
  let slot_id s =
    match Hashtbl.find_opt idx s with
    | Some i -> i
    | None -> let i = !nsl in Hashtbl.replace idx s i; incr nsl; i
  in
  let n = Array.length a in
  let kinds = Array.map (fun l -> let (_, _, k) = reg_rw labels l in k) a in
    (* per line: (reads list, writes list, reads_all); slot ids are
       assigned in encounter order during this single scan *)
    let rw =
      Array.map
        (fun l ->
           match l with
           | Ins ({ op; ops; _ } as ins) ->
               let info = info_of ins in
               let r = ref [] and w = ref [] in
               let ra =
                 (op.[0] = 'j' && not (Array.length ops = 1 && Hashtbl.mem labels ops.(0)))
               in
               Array.iteri
                 (fun k _o ->
                    let s = info.(k).o_slot in
                    if s >= 0 && cand s then begin
                        let id = slot_id s in
                        if k = 0 && op = "mov" && Array.length ops = 2
                           && (full64_info info.(1) || info.(k).o_qword) then w := id :: !w
                        else r := id :: !r
                    end)
                 ops;
               (!r, List.filter (fun x -> not (List.mem x !r)) !w, ra)
           | _ -> ([], [], false))
        a
    in
    let ns = !nsl in
    if ns = 0 then a else
    let nw = words_of (ns + 1) in
    let live = Array.make (n * nw) 0 in
    let scratch = Array.make nw 0 in
    let preds = preds_of labels kinds n in
    let inq = Array.make n true in
    let stack = ref (List.init n (fun i -> n - 1 - i)) in
    while !stack <> [] do
      let i = List.hd !stack in
      stack := List.tl !stack; inq.(i) <- false;
      let (r, w, ra) = rw.(i) in
      Array.fill scratch 0 nw 0;
      if ra then Array.fill scratch 0 nw (-1)
      else begin
        succ_iter labels kinds i n
          (fun s ->
             let base = s * nw in
             for k = 0 to nw - 1 do
               scratch.(k) <- scratch.(k) lor live.(base + k)
             done);
        List.iter (bit_clr scratch 0) w; List.iter (bit_set scratch 0) r
      end;
      let base = i * nw in
      let diff = ref false in
      for k = 0 to nw - 1 do if scratch.(k) <> live.(base + k) then diff := true done;
      if !diff then begin
        Array.blit scratch 0 live base nw;
        List.iter
          (fun pr -> if not inq.(pr) then begin inq.(pr) <- true; stack := pr :: !stack end)
          preds.(i)
      end
    done;
    let res = ref [] in
    Array.iteri
      (fun i l ->
         let dead =
           match l with
           | Ins ({ op = "mov"; ops = [| _; _ |]; _ } as ins)
             when full64_info (info_of ins).(1) ->
               (let sl = (info_of ins).(0).o_slot_exact in
                if sl >= 0 && cand sl then begin
                    let id = slot_id sl in
                    let dead = ref true in
                    succ_iter labels kinds i n
                      (fun s ->
                         if bit_mem live (s * nw) ns || bit_mem live (s * nw) id
                         then dead := false);
                    !dead
                end else false)
           | _ -> false
         in
         if not dead then res := l :: !res)
      a;
    Array.of_list (List.rev !res)

let reg_pass labels (a : line array) =
  let out = Array.copy a in
  let copies = Array.make nfam (-1) in
  let sub_mask = ref 0 in
  let reset () = Array.fill copies 0 nfam (-1); sub_mask := 0 in
  Array.iteri
    (fun i l ->
       match l with
       | Lab _ -> reset ()
       | Raw _ -> ()
       | Ins ({ op; ops; _ } as ins) ->
           let info = info_of ins in
           let (_, w, kind) = reg_rw labels l in
           let l' =
             if kind = K_ok && !sub_mask <> 0 then begin
               let nops = Array.copy ops and ch = ref false in
               Array.iteri
                 (fun k o ->
                    let skip =
                      (k = 0 && not info.(k).o_mem && op <> "cmp" && op <> "test")
                      || (List.mem op shifts && k = 1)
                    in
                    if not skip then
                      match rename_regs o info.(k) copies !sub_mask with
                      | Some o' -> nops.(k) <- o'; ch := true
                      | None -> ())
                 ops;
               if !ch then begin
                 let ni = Ins { op; ops = nops; raw_text = ""; raw_span = -1; rw_cache = None; info = None } in
                 out.(i) <- ni; ni
               end else l
             end else l
           in
           if kind <> K_ok then reset ()
           else begin
             for f = 0 to nfam - 1 do
               if w land bit f <> 0 then begin
                 copies.(f) <- -1; sub_mask := !sub_mask land lnot (bit f);
                 Array.iteri
                   (fun g c -> if c = f then begin
                      copies.(g) <- -1; sub_mask := !sub_mask land lnot (bit g)
                    end)
                   copies
               end
             done;
             match l' with
             | Ins ({ op = "mov"; ops = [| d; s |]; _ } as ins')
               when d <> s ->
                 let info' = info_of ins' in
                 if full64_info info'.(0) && full64_info info'.(1) then begin
                   copies.(info'.(0).o_fam) <- info'.(1).o_fam;
                   sub_mask := !sub_mask lor bit info'.(0).o_fam
                 end
             | _ -> ()
           end)
    a;
  (* dead register definitions *)
  let labels = label_index out in
  let (rw, _, live_out) = reg_live out labels in
  let res = ref [] in
  Array.iteri
    (fun i l ->
       let dead =
         match l with
         | Ins ({ op = (("mov" | "movzx" | "movsx" | "movsxd" | "lea") as op); ops = [| d; s |]; _ } as ins)
           when not (info_of ins).(0).o_mem ->
             let (_, w, k) = rw.(i) in
             (k = K_ok && w <> 0 && w land (bit f_rbp lor bit f_rsp) = 0
              && live_out i land w = 0)
             || (op = "mov" && d = s)
         | _ -> false
       in
       if not dead then res := l :: !res)
    out;
  Array.of_list (List.rev !res)

let retarget_pass (a : line array) =
  let n = Array.length a in
  (* candidate pre-scan: the pattern below is the only rewrite this
     pass can make, so with no candidate the liveness computation
     (the bulk of the cost) is skipped and [a] is returned as-is *)
  let cand_at i =
    match a.(i), a.(i + 1) with
    | Ins ({ op; ops = [| ra; _ |]; _ } as ins1),
      Ins ({ op = "mov"; ops = [| rb; ra' |]; _ } as ins2)
      when (match op with "mov" | "movzx" | "movsx" | "movsxd" | "lea" -> true | _ -> false)
           && ra = ra' && ra <> rb
           && full64_info (info_of ins1).(0) && full64_info (info_of ins2).(0) ->
        Some (info_of ins1).(0).o_fam
    | _ -> None
  in
  let any = ref false in
  for i = 0 to n - 2 do if cand_at i <> None then any := true done;
  if not !any then a else
  let labels = label_index a in
  let (_, _, live_out) = reg_live a labels in
  let out = Array.copy a and drop = Array.make n false in
  for i = 0 to n - 2 do
    match out.(i), a.(i + 1) with
    | Ins ({ op; ops = [| ra; src |]; _ } as ins1),
      Ins ({ op = "mov"; ops = [| rb; ra' |]; _ } as ins2)
      when (match op with "mov" | "movzx" | "movsx" | "movsxd" | "lea" -> true | _ -> false)
           && not drop.(i) && ra = ra' && ra <> rb
           && full64_info (info_of ins1).(0) && full64_info (info_of ins2).(0) ->
        let fa = (info_of ins1).(0).o_fam in
        incr retarget_cand;
        if live_out (i + 1) land bit fa = 0 then begin incr retarget_done;
          out.(i) <- mk op [| rb; src |]; drop.(i + 1) <- true
        end
    | _ -> ()
  done;
  let r = ref [] in
  Array.iteri (fun i l -> if not drop.(i) then r := l :: !r) out;
  Array.of_list (List.rev !r)

(* 6. slot promotion: a candidate slot that is never live across a
   call, a syscall or an unmodelled instruction, and whose every
   access is a modelled instruction, moves into a caller-saved
   register the function never names (rdx, rsi, rdi, r8-r11).
   Slots whose live ranges never meet share a register.  Functions
   with a jump to an unknown target are left alone.  A 32-bit store
   to the slot keeps it in memory (a register write would zero the
   upper half). *)
let promote_ops = [ "mov"; "movzx"; "movsx"; "movsxd"; "cmp"; "test"; "add"; "sub"; "and";
                    "or"; "xor"; "adc"; "sbb"; "imul"; "neg"; "not"; "inc"; "dec";
                    "shl"; "shr"; "sar"; "rol"; "ror" ]
let pool = [ 3; 4; 5; 6; 7; 8; 9 ]  (* rdx rsi rdi r8 r9 r10 r11 *)

let promote_pass cand (a : line array) =
  if timing then p_t0 := Unix.gettimeofday ();
  if Sys.getenv_opt "SA_REGALLOC_PROMOTE" = Some "0" then a else
  let labels = label_index a in
  let n = Array.length a in
  let mentioned = ref 0 in
  let unknown_jump = ref false in
  Array.iter
    (function
      | Ins ({ op; ops; _ } as ins) ->
          Array.iter (fun x -> mentioned := !mentioned lor x.o_regs) (info_of ins);
          if op.[0] = 'j' && not (Array.length ops = 1 && Hashtbl.mem labels ops.(0)) then
            unknown_jump := true
      | _ -> ())
    a;
  let free = List.filter (fun f -> !mentioned land bit f = 0) pool in
  if free = [] || !unknown_jump then a
  else begin
    let kinds = Array.map (fun l -> let (_, _, k) = reg_rw labels l in k) a in
    (* per-slot access check + rewrite plan: slot -> ok *)
    let ok : (int, bool) Hashtbl.t = Hashtbl.create 32 in
    let uses : (int, int) Hashtbl.t = Hashtbl.create 32 in
    (* per line candidate accesses: (slot, 0=full write 1=read 2=read+write),
       reused for rd/wr so the operand scan runs once *)
    let accesses : (int * int) list array = Array.make n [] in
    let bad s = Hashtbl.replace ok s false in
    Array.iteri
      (fun i l ->
         match l with
         | Ins ({ op; ops; _ } as ins) ->
             let info = info_of ins in
             Array.iteri
               (fun k _o ->
                  let s = info.(k).o_slot in
                  if s >= 0 && cand s then begin
                      if not (Hashtbl.mem ok s) then Hashtbl.replace ok s true;
                      Hashtbl.replace uses s (1 + (try Hashtbl.find uses s with Not_found -> 0));
                      let modelled =
                        kinds.(i) = K_ok
                        && ((match op with
                             | "mov" | "movzx" | "movsx" | "movsxd" | "cmp" | "test"
                             | "add" | "sub" | "and" | "or" | "xor" | "adc" | "sbb"
                             | "imul" | "neg" | "not" | "inc" | "dec"
                             | "shl" | "shr" | "sar" | "rol" | "ror" -> true
                             | _ -> false)
                            || starts "cmov" op || starts "set" op)
                        && (if info.(k).o_size = 0 || info.(k).o_size = -2
                            then info.(k).o_slot_exact >= 0
                            else info.(k).o_slot_tail >= 0)
                      in
                      let sz =
                        if info.(k).o_size = -1 then None
                        else if info.(k).o_size >= 0 then Some info.(k).o_size
                        else begin
                            let other = ref None in
                            Array.iteri (fun k' x -> if k' <> k && x.o_fam >= 0 && x.o_sz < 4
                                then other := Some x.o_sz) info;
                            !other
                        end
                      in
                      let writes = k = 0 && op <> "cmp" && op <> "test" in
                      let cls =
                        if k = 0 && op = "mov" && Array.length ops = 2
                           && (full64_info info.(1) || info.(k).o_qword) then 0
                        else if writes then 2 else 1
                      in
                      accesses.(i) <- (s, cls) :: accesses.(i);
                      if not modelled || sz = None || (writes && sz = Some 1) then bad s
                  end)
               ops
         | _ -> ())
      a;
    p_mark "p-scan";
    let slots = Hashtbl.fold (fun s b acc -> if b then s :: acc else acc) ok [] in
    if slots = [] then a
    else begin
      (* slot liveness restricted to the chosen slots *)
      let ids = Hashtbl.create 32 in
      List.iteri (fun i s -> Hashtbl.replace ids s i) slots;
      let ns = List.length slots in
      let rd = Array.make n [] and wr = Array.make n [] in
      Array.iteri
        (fun i acc ->
           List.iter
             (fun (s, cls) ->
                match Hashtbl.find_opt ids s with
                | None -> ()
                | Some id ->
                    if cls = 0 then wr.(i) <- id :: wr.(i)
                    else begin
                      rd.(i) <- id :: rd.(i);
                      if cls = 2 then wr.(i) <- id :: wr.(i)
                    end)
             acc)
        accesses;
      let nw = words_of ns in
      let live_in = Array.make (n * nw) 0 in
      let scratch = Array.make nw 0 in
      let preds = preds_of labels kinds n in
      let inq = Array.make n true in
      let stack = ref (List.init n (fun i -> n - 1 - i)) in
      while !stack <> [] do
        let i = List.hd !stack in
        stack := List.tl !stack; inq.(i) <- false;
        Array.fill scratch 0 nw 0;
        succ_iter labels kinds i n
          (fun s ->
             let base = s * nw in
             for k = 0 to nw - 1 do
               scratch.(k) <- scratch.(k) lor live_in.(base + k)
             done);
        List.iter (fun id -> if not (List.mem id rd.(i)) then bit_clr scratch 0 id) wr.(i);
        List.iter (bit_set scratch 0) rd.(i);
        let base = i * nw in
        let diff = ref false in
        for k = 0 to nw - 1 do if scratch.(k) <> live_in.(base + k) then diff := true done;
        if !diff then begin
          Array.blit scratch 0 live_in base nw;
          List.iter
            (fun pr -> if not inq.(pr) then begin inq.(pr) <- true; stack := pr :: !stack end)
            preds.(i)
        end
      done;
      let outs = Array.make (n * nw) 0 in
      for i = 0 to n - 1 do
        succ_iter labels kinds i n
          (fun s ->
             let base = s * nw and obase = i * nw in
             for k = 0 to nw - 1 do
               outs.(obase + k) <- outs.(obase + k) lor live_in.(base + k)
             done)
      done;
      let excluded = Array.make ns false in
      for i = 0 to n - 1 do
        match kinds.(i) with
        | K_call | K_unk ->
            for k = 0 to nw - 1 do
              iter_set_bits outs.(i * nw + k)
                (fun b -> let id = k * 62 + b in if id < ns then excluded.(id) <- true)
            done
        | _ -> ()
      done;
      p_mark "p-live";
      let order =
        List.sort (fun x y -> compare (Hashtbl.find uses y) (Hashtbl.find uses x)) slots
        |> List.filter (fun s -> not excluded.(Hashtbl.find ids s))
      in
      (* interference: slots occupying a common line conflict;
         built once from live-in/live-out/write sets per line, as
         bitmask rows conflict.(id * nw + k) so assignment below is
         a word-wise OR instead of an O(ns) row scan per slot *)
      let conflict = Array.make (ns * nw) 0 in
      let seen = Array.make ns (-1) in
      let occ_mask = Array.make nw 0 in
      for i = 0 to n - 1 do
        let occ = ref [] in
        let add id =
          if id < ns && not excluded.(id) && seen.(id) <> i then begin
            seen.(id) <- i; occ := id :: !occ; bit_set occ_mask 0 id
          end
        in
        for k = 0 to nw - 1 do
          iter_set_bits (live_in.(i * nw + k) lor outs.(i * nw + k))
            (fun b -> add (k * 62 + b))
        done;
        List.iter add wr.(i);
        List.iter
          (fun x ->
             let base = x * nw in
             for k = 0 to nw - 1 do
               conflict.(base + k) <- conflict.(base + k) lor occ_mask.(k)
             done;
             bit_clr conflict base x)
          !occ;
        Array.fill occ_mask 0 nw 0
      done;
      p_mark "p-conflict"; p_mark "p-empty";
      let assign : (int, int) Hashtbl.t = Hashtbl.create 16 in  (* slot -> fam *)
      (* blocked.(f * nw + k): bitmask of ids conflicting with a slot
         already on register f (or assigned to f themselves);
         maintained incrementally on assignment by OR-ing the
         conflict row, so the greedy fits test is O(1) and updating
         is O(nw) instead of O(ns) (same greedy order, same result) *)
      let blocked = Array.make (nfam * nw) 0 in
      List.iter
        (fun s ->
           let id = Hashtbl.find ids s in
           let w = id / 62 and b = 1 lsl (id mod 62) in
           match List.find_opt (fun f -> blocked.(f * nw + w) land b = 0) free with
           | Some f ->
               Hashtbl.replace assign s f;
               let base = f * nw and row = id * nw in
               for k = 0 to nw - 1 do
                 blocked.(base + k) <- blocked.(base + k) lor conflict.(row + k)
               done;
               blocked.(base + w) <- blocked.(base + w) lor b
           | None -> ())
        order;
      p_ns := !p_ns + ns; p_ns2 := !p_ns2 + ns*ns; if ns > !p_nsmax then p_nsmax := ns; p_order := !p_order + List.length order; p_assigned := !p_assigned + Hashtbl.length assign;
      p_mark "p-assign";
      if Hashtbl.length assign = 0 then a
      else begin
        (* rewrite in place only lines that access a candidate slot
           (exactly the lines [accesses] recorded): the old form
           copied the whole line array, copied each rewritten line's
           ops array, allocated a fresh ins record, and dropped its
           info so later passes recomputed it -- that allocation/GC
           was the 0.791s p-rewrite.  Each ins/ops array here is
           unique to its line (parse/mk create them fresh, passes
           only filter/copy the outer array) and the pre-rewrite
           array is discarded, so mutating ops/info/raw/rw_cache in
           place yields the identical final lines; info entries for
           rewritten operands are patched with the prebuilt plain-
           register opinfo, other entries stay valid.  One hash
           lookup per slot operand (was exists+mem+find). *)
        let any_changed = ref false in
        for i = 0 to n - 1 do
          if accesses.(i) <> [] then
            match a.(i) with
            | Ins ins ->
                let info = info_of ins in
                let ops = ins.ops in
                let changed = ref false in
                for k = 0 to Array.length ops - 1 do
                  let s = info.(k).o_slot in
                  if s >= 0 then
                    match Hashtbl.find_opt assign s with
                    | None -> ()
                    | Some f ->
                        let z =
                          if info.(k).o_size >= 0 then info.(k).o_size
                          else begin
                            let other = ref 0 in
                            for k' = 0 to Array.length info - 1 do
                              let x = info.(k') in
                              if k' <> k && x.o_fam >= 0 && x.o_sz < 4
                              then other := x.o_sz
                            done;
                            !other
                          end
                        in
                        ops.(k) <- fam_names.(f).(z);
                        info.(k) <- reg_opinfo.(f).(z);
                        changed := true
                done;
                if !changed then begin
                  ins.raw_text <- ""; ins.raw_span <- -1; ins.rw_cache <- None;
                  any_changed := true
                end
            | _ -> ()
        done;
        (* in-place rewrite returns [a] itself, so the caller's
           physical-equality change check cannot see it; count here *)
        if !any_changed then incr promote_changed;
        p_mark "p-rewrite";
        a
      end
    end
  end

let optimize (text : string) : string =
  if timing then incr opt_calls;
  if Hashtbl.length opinfo_memo > 262144 then begin
    Hashtbl.reset regs_memo; Hashtbl.reset slot_memo;
    Hashtbl.reset slot_exact_memo; Hashtbl.reset full64_memo;
    Hashtbl.reset opinfo_memo
  end;
  if !intern_count > 262144 then begin
    intern_buckets := Array.make 16384 []; intern_count := 0
  end;
  let t_parse0 = if timing then Unix.gettimeofday () else 0. in
  let trailing_nl = String.length text > 0 && text.[String.length text - 1] = '\n' in
  let a = parse_text text in
  let t_rbp0 = if timing then Unix.gettimeofday () else 0. in
  (if timing then begin
     let dt = t_rbp0 -. t_parse0 in
     Hashtbl.replace t_acc "parse-only" (dt +. (try Hashtbl.find t_acc "parse-only" with Not_found -> 0.));
     Hashtbl.replace t_calls "parse-only" (1 + (try Hashtbl.find t_calls "parse-only" with Not_found -> 0))
   end);
  (* bail out on any frame-pointer use other than [rbp-N] operands and
     the standard prologue/epilogue: such code could reach slots
     through a computed address *)
  let rbp_ok = function
    | Ins { op = ("push" | "pop"); ops = [| "rbp" |]; _ } -> true
    | Ins { op = "mov"; ops = [| "rbp"; "rsp" |]; _ } -> true
    | Ins ins -> Array.for_all (fun x -> x.o_rbp_ok) (info_of ins)
    | _ -> true
  in
  (if timing then begin
     let t0 = Unix.gettimeofday () in
     Array.iter (function Ins ins -> ignore (info_of ins) | _ -> ()) a;
     let dt = Unix.gettimeofday () -. t0 in
     Hashtbl.replace t_acc "rbp-info" (dt +. (try Hashtbl.find t_acc "rbp-info" with Not_found -> 0.));
     Hashtbl.replace t_calls "rbp-info" (1 + (try Hashtbl.find t_calls "rbp-info" with Not_found -> 0))
   end);
  let rbp_all_ok = Array.for_all rbp_ok a in
  if timing && not rbp_all_ok then incr bail_count;
  (if timing then begin
     let dt = Unix.gettimeofday () -. t_rbp0 in
     Hashtbl.replace t_acc "rbp+info" (dt +. (try Hashtbl.find t_acc "rbp+info" with Not_found -> 0.));
     Hashtbl.replace t_calls "rbp+info" (1 + (try Hashtbl.find t_calls "rbp+info" with Not_found -> 0))
   end);
  if not rbp_all_ok then text else
  (* label set is invariant across passes (labels are never added or
     dropped); share it for reg_rw membership instead of rebuilding
     a label index in every pass.  Passes needing positions build
     their own index. *)
  let labels = Hashtbl.create 64 in
  Array.iter (function Lab (n, _) -> Hashtbl.replace labels n () | _ -> ()) a;
  let same_lines (x : line array) (y : line array) =
    Array.length x = Array.length y
    && (let rec go i = i >= Array.length x || (x.(i) == y.(i) && go (i + 1)) in go 0)
  in
  let run name f x =
    let r = timed name (fun () -> f x) in
    if timing && not (same_lines x r) then
      Hashtbl.replace phase_changed name
        (1 + (try Hashtbl.find phase_changed name with Not_found -> 0));
    r
  in
  let a = run "zero" (zero_pass labels) a in
  let cand = timed "cand" (fun () -> make_cand a) in
  let a = run "fwd-pre" (fwd_pass cand labels) a in
  let a = run "dse-pre" (dse_pass cand) a in
  let a = ref a in
  (* a pass that rewrites or drops a line returns a physically
     different element (or a shorter array); an iteration that
     changes nothing would repeat identically, so stop there *)
  let iter = ref 0 and changed = ref true in
  while !iter < 2 && !changed do
    incr iter; incr loop1_iters;
    let before = !a in
    a := run "reg-l1" (reg_pass labels) !a;
    a := run "fwd-l1" (fwd_pass cand labels) !a;
    a := run "dse-l1" (dse_pass cand) !a;
    a := run "retarget-l1" retarget_pass !a;
    changed := not (same_lines before !a);
    if !changed then incr loop1_changed
  done;
  let loop1_converged = not !changed in
  (let pc0 = !promote_changed in
   a := timed "promote" (fun () -> promote_pass cand !a);
   incr promote_calls;
   if timing && !promote_changed = pc0 && loop1_converged then incr r2_eligible);
  (* promote's per-function structures (accesses, liveness/conflict
     arrays, hashes) die here, but the rewritten lines stay young;
     without this, the next passes' allocations trigger repeated
     minor GCs copying those young lines (measured: reg 1.010s ->
     0.292s with a 16x minor heap, same output).  One explicit minor
     collection promotes the lines once and drops promote's garbage
     before loop2 allocates. *)
  Gc.minor ();
  iter := 0; changed := true;
  while !iter < 2 && !changed do
    incr iter; incr loop2_iters;
    let before = !a in
    a := run "reg-l2" (reg_pass labels) !a;
    a := run "retarget-l2" retarget_pass !a;
    changed := not (same_lines before !a);
    if !changed then incr loop2_changed
  done;
  let t_render0 = if timing then Unix.gettimeofday () else 0. in
  let b = Buffer.create (String.length text) in
  Array.iter
    (fun l ->
       (match l with
        | Lab (_, l) | Raw l -> Buffer.add_string b l
        | Ins ins when ins.raw_span >= 0 ->
            Buffer.add_substring b ins.raw_text (ins.raw_span lsr 32)
              (ins.raw_span land 0xffffffff)
        | Ins { op; ops; _ } ->
            Buffer.add_string b "    "; Buffer.add_string b op;
            Array.iteri
              (fun k o ->
                 Buffer.add_string b (if k = 0 then " " else ", ");
                 Buffer.add_string b o)
              ops);
       Buffer.add_char b '\n')
    !a;
  if not trailing_nl && Buffer.length b > 0 then Buffer.truncate b (Buffer.length b - 1);
  (if timing then begin
     let dt = Unix.gettimeofday () -. t_render0 in
     Hashtbl.replace t_acc "render" (dt +. (try Hashtbl.find t_acc "render" with Not_found -> 0.));
     Hashtbl.replace t_calls "render" (1 + (try Hashtbl.find t_calls "render" with Not_found -> 0))
   end);
  Buffer.contents b
