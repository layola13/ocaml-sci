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

(* rename registers of the families in [sub] (family -> family) *)
let rename_regs (o : string) (sub : int array) (sub_mask : int) =
  match reg_of o with
  | Some (f, k) ->
      if k < 4 && sub.(f) >= 0 then Some fam_names.(sub.(f)).(k) else None
  | None ->
  if regs_of o land sub_mask = 0 then None else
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
   cached (reads, writes, kind) stays valid for the ins lifetime *)
type ins = { op : string; ops : string array; raw : string option;
             mutable rw_cache : (int * int * kind) option }
type line = Lab of string * string | Ins of ins | Raw of string

let trim = String.trim

let split_ops s =
  (* split on top-level commas, trimming each operand by index *)
  let n = String.length s in
  let acc = ref [] and depth = ref 0 and start = ref 0 in
  let push stop =
    let i = ref !start and j = ref stop in
    while !i < !j && (s.[!i] = ' ' || s.[!i] = '	') do incr i done;
    while !j > !i && (s.[!j - 1] = ' ' || s.[!j - 1] = '	') do decr j done;
    if !j > !i then acc := String.sub s !i (!j - !i) :: !acc
  in
  for i = 0 to n - 1 do
    match s.[i] with
    | '[' -> incr depth
    | ']' -> decr depth
    | ',' when !depth = 0 -> push i; start := i + 1
    | _ -> ()
  done;
  push n;
  Array.of_list (List.rev !acc)

let parse_line (l : string) : line =
  let n0 = String.length l in
  let i0 = ref 0 and i1 = ref n0 in
  while !i0 < !i1 && (l.[!i0] = ' ' || l.[!i0] = '	' || l.[!i0] = '
') do incr i0 done;
  while !i1 > !i0 && (l.[!i1 - 1] = ' ' || l.[!i1 - 1] = '	' || l.[!i1 - 1] = '
') do decr i1 done;
  let n = !i1 - !i0 in
  if n = 0 || l.[!i0] = '#' then Raw l
  else if l.[!i1 - 1] = ':'
          && (match String.index_from_opt l !i0 ' ' with
              | Some i -> i >= !i1 | None -> true) then
    Lab (String.sub l !i0 (n - 1), l)
  else if l.[!i0] = '.' then Raw l
  else if (match String.index_from_opt l !i0 '"' with
           | Some i -> i < !i1 | None -> false) then Raw l
  else begin
    let stop = match String.index_from_opt l !i0 '#' with
      | Some i when i < !i1 -> i | _ -> !i1 in
    let stop = ref stop in
    while !stop > !i0 && l.[!stop - 1] = ' ' do decr stop done;
    match String.index_from_opt l !i0 ' ' with
    | Some i when i < !stop ->
        let op = String.sub l !i0 (i - !i0) in
        let rest = String.sub l (i + 1) (!stop - i - 1) in
        Ins { op; ops = split_ops rest; raw = Some l; rw_cache = None }
    | _ ->
        Ins { op = String.sub l !i0 (!stop - !i0); ops = [||]; raw = Some l;
              rw_cache = None }
  end

let render = function
  | Lab (_, l) -> l
  | Raw l -> l
  | Ins { raw = Some l; _ } -> l
  | Ins { op; ops; raw = None; _ } ->
      if Array.length ops = 0 then "    " ^ op
      else "    " ^ op ^ " " ^ String.concat ", " (Array.to_list ops)

let mk op ops = Ins { op; ops; raw = None; rw_cache = None }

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
  | Ins { op; ops; _ } ->
      let nops = Array.length ops in
      if op = "xorps" && nops = 2 && ops.(0) = "xmm15" && ops.(1) = "xmm15" then (0, 0, K_ok)
      else if op = "movups" && nops = 2 && ops.(1) = "xmm15" && String.contains ops.(0) '[' then
        (regs_of ops.(0), 0, K_ok)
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
        let d = ops.(0) in
        let r = ref 0 in
        for k = 1 to nops - 1 do r := !r lor regs_of ops.(k) done;
        let dmem = String.contains d '[' in
        if dmem then r := !r lor regs_of d;
        let dreg () = reg_of d in
        if List.mem op movs && nops = 2 then begin
          if dmem then (!r, 0, K_ok)
          else match dreg () with
            | Some (f, k) when k < 4 ->
                let r = if k >= 2 then !r lor bit f else !r in
                (r, bit f, K_ok)
            | _ -> (all_regs, 0, K_unk)
        end
        else if (op = "cmp" || op = "test") && nops = 2 then (!r lor regs_of d, 0, K_ok)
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
let reg_live (a : line array) labels =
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

(* ---------- passes ---------- *)

let zero_pass (a : line array) =
  let out = ref [] and i = ref 0 and n = Array.length a in
  let labels = label_index a in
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
    | Ins { op = "mov"; ops = [| d; "0" |]; _ } ->
        if d = "qword ptr [rax]" then Some 0
        else if starts "qword ptr [rax+" d && d.[String.length d - 1] = ']' then
          int_of_string_opt (String.sub d 15 (String.length d - 16))
        else None
    | _ -> None
  in
  while !i < n do
    (match a.(!i) with
     | Ins { op = "lea"; ops = [| "rax"; s |]; _ } when slot_exact s <> None ->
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
      | Ins { op = "lea"; ops; _ } when Array.length ops = 2 ->
          (match slot_in ops.(1) with Some s -> Hashtbl.replace leas s () | None -> ())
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
let fwd_pass cand (a : line array) =
  let fmap : (int, int) Hashtbl.t = Hashtbl.create 16 in  (* slot -> family *)
  let by_reg : int list array = Array.make nfam [] in
  let kill_reg f =
    List.iter
      (fun s -> if Hashtbl.find_opt fmap s = Some f then Hashtbl.remove fmap s)
      by_reg.(f);
    by_reg.(f) <- []
  in
  let reset_fwd () = Hashtbl.reset fmap; Array.fill by_reg 0 nfam [] in
  let labels = label_index a in
  let out = Array.copy a in
  let drop = Array.make (Array.length a) false in
  Array.iteri
    (fun i l ->
       match l with
       | Lab _ -> reset_fwd ()
       | Raw _ -> ()
       | Ins { op; ops; _ } ->
           let handled =
             if op = "mov" && Array.length ops = 2 && is_full64 ops.(0) then
               match slot_exact ops.(1) with
               | Some s when cand s && Hashtbl.mem fmap s ->
                   let src = Hashtbl.find fmap s in
                   let (df, _) = Option.get (reg_of ops.(0)) in
                   if src = df then drop.(i) <- true
                   else out.(i) <- mk "mov" [| ops.(0); fam_names.(src).(0) |];
                   kill_reg df; true
               | _ -> false
             else false
           in
           if not handled then begin
             let (_, w, kind) = reg_rw labels l in
             match kind with
             | K_ok ->
                 (if Array.length ops > 0 then
                    match slot_in ops.(0) with
                    | Some s when op <> "cmp" && op <> "test" -> Hashtbl.remove fmap s
                    | _ -> ());
                 for f = 0 to nfam - 1 do if w land bit f <> 0 then kill_reg f done;
                 if op = "mov" && Array.length ops = 2 && is_full64 ops.(1) then
                   (match slot_exact ops.(0) with
                    | Some s when cand s ->
                        let f = fst (Option.get (reg_of ops.(1))) in
                        Hashtbl.replace fmap s f; by_reg.(f) <- s :: by_reg.(f)
                    | _ -> ())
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
           | Ins { op; ops; _ } ->
               let r = ref [] and w = ref [] in
               let ra =
                 (op.[0] = 'j' && not (Array.length ops = 1 && Hashtbl.mem labels ops.(0)))
               in
               Array.iteri
                 (fun k o ->
                    match slot_in o with
                    | Some s when cand s ->
                        let id = slot_id s in
                        if k = 0 && op = "mov" && Array.length ops = 2
                           && (is_full64 ops.(1) || starts "qword ptr" o) then w := id :: !w
                        else r := id :: !r
                    | _ -> ())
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
           | Ins { op = "mov"; ops = [| d; s |]; _ } when is_full64 s ->
               (match slot_exact d with
                | Some sl when cand sl ->
                    let id = slot_id sl in
                    let dead = ref true in
                    succ_iter labels kinds i n
                      (fun s ->
                         if bit_mem live (s * nw) ns || bit_mem live (s * nw) id
                         then dead := false);
                    !dead
                | _ -> false)
           | _ -> false
         in
         if not dead then res := l :: !res)
      a;
    Array.of_list (List.rev !res)

let reg_pass (a : line array) =
  let labels = label_index a in
  let out = Array.copy a in
  let copies = Array.make nfam (-1) in
  let reset () = Array.fill copies 0 nfam (-1) in
  Array.iteri
    (fun i l ->
       match l with
       | Lab _ -> reset ()
       | Raw _ -> ()
       | Ins { op; ops; _ } ->
           let (_, w, kind) = reg_rw labels l in
           let sub_mask = ref 0 in
           Array.iteri (fun f t -> if t >= 0 then sub_mask := !sub_mask lor bit f) copies;
           let l' =
             if kind = K_ok && !sub_mask <> 0 then begin
               let nops = Array.copy ops and ch = ref false in
               Array.iteri
                 (fun k o ->
                    let skip =
                      (k = 0 && not (String.contains o '[') && op <> "cmp" && op <> "test")
                      || (List.mem op shifts && k = 1)
                    in
                    if not skip then
                      match rename_regs o copies !sub_mask with
                      | Some o' -> nops.(k) <- o'; ch := true
                      | None -> ())
                 ops;
               if !ch then begin
                 let ni = Ins { op; ops = nops; raw = None; rw_cache = None } in
                 out.(i) <- ni; ni
               end else l
             end else l
           in
           if kind <> K_ok then reset ()
           else begin
             for f = 0 to nfam - 1 do
               if w land bit f <> 0 then begin
                 copies.(f) <- -1;
                 Array.iteri (fun g c -> if c = f then copies.(g) <- -1) copies
               end
             done;
             match l' with
             | Ins { op = "mov"; ops = [| d; s |]; _ } when is_full64 d && is_full64 s && d <> s ->
                 copies.(fst (Option.get (reg_of d))) <- fst (Option.get (reg_of s))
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
         | Ins { op = (("mov" | "movzx" | "movsx" | "movsxd" | "lea") as op); ops = [| d; s |]; _ }
           when not (String.contains d '[') ->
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
  let labels = label_index a in
  let (_, _, live_out) = reg_live a labels in
  let n = Array.length a in
  let out = Array.copy a and drop = Array.make n false in
  for i = 0 to n - 2 do
    match out.(i), a.(i + 1) with
    | Ins { op; ops = [| ra; src |]; _ }, Ins { op = "mov"; ops = [| rb; ra' |]; _ }
      when (match op with "mov" | "movzx" | "movsx" | "movsxd" | "lea" -> true | _ -> false)
           && not drop.(i) && ra = ra' && is_full64 ra && is_full64 rb && ra <> rb ->
        let (fa, _) = Option.get (reg_of ra) in
        if live_out (i + 1) land bit fa = 0 then begin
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

let size_prefix o =
  if starts "qword ptr " o then Some 0
  else if starts "dword ptr " o then Some 1
  else if starts "word ptr " o then Some 2
  else if starts "byte ptr " o then Some 3
  else if starts "[" o then None
  else Some (-1)

let promote_pass cand (a : line array) =
  if Sys.getenv_opt "SA_REGALLOC_PROMOTE" = Some "0" then a else
  let labels = label_index a in
  let n = Array.length a in
  let mentioned = ref 0 in
  let unknown_jump = ref false in
  Array.iter
    (function
      | Ins { op; ops; _ } ->
          Array.iter (fun o -> mentioned := !mentioned lor regs_of o) ops;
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
         | Ins { op; ops; _ } ->
             Array.iteri
               (fun k o ->
                  match slot_in o with
                  | Some s when cand s ->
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
                        && slot_exact (match size_prefix o with
                            | Some 0 | None -> o
                            | _ -> "qword ptr " ^ String.sub o (String.index o '[') (String.length o - String.index o '[')) <> None
                      in
                      let sz =
                        match size_prefix o with
                        | Some (-1) -> None
                        | Some z -> Some z
                        | None ->
                            let other = ref None in
                            Array.iteri (fun k' o' -> if k' <> k then match reg_of o' with
                                | Some (_, z) when z < 4 -> other := Some z | _ -> ()) ops;
                            !other
                      in
                      let writes = k = 0 && op <> "cmp" && op <> "test" in
                      let cls =
                        if k = 0 && op = "mov" && Array.length ops = 2
                           && (is_full64 ops.(1) || starts "qword ptr" o) then 0
                        else if writes then 2 else 1
                      in
                      accesses.(i) <- (s, cls) :: accesses.(i);
                      if not modelled || sz = None || (writes && sz = Some 1) then bad s
                  | _ -> ())
               ops
         | _ -> ())
      a;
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
      let order =
        List.sort (fun x y -> compare (Hashtbl.find uses y) (Hashtbl.find uses x)) slots
        |> List.filter (fun s -> not excluded.(Hashtbl.find ids s))
      in
      (* interference: slots occupying a common line conflict;
         built once from live-in/live-out/write sets per line *)
      let conflict = Array.make (ns * ns) false in
      let seen = Array.make ns (-1) in
      for i = 0 to n - 1 do
        let occ = ref [] in
        let add id =
          if id < ns && not excluded.(id) && seen.(id) <> i then begin
            seen.(id) <- i; occ := id :: !occ
          end
        in
        for k = 0 to nw - 1 do
          iter_set_bits (live_in.(i * nw + k) lor outs.(i * nw + k))
            (fun b -> add (k * 62 + b))
        done;
        List.iter add wr.(i);
        List.iter
          (fun x -> List.iter (fun y -> if x <> y then conflict.(x * ns + y) <- true) !occ)
          !occ
      done;
      let assign : (int, int) Hashtbl.t = Hashtbl.create 16 in  (* slot -> fam *)
      let on_reg : (int, int list) Hashtbl.t = Hashtbl.create 8 in  (* fam -> slot ids *)
      List.iter
        (fun s ->
           let id = Hashtbl.find ids s in
           let fits f =
             let others = try Hashtbl.find on_reg f with Not_found -> [] in
             List.for_all (fun t -> not conflict.(id * ns + t)) others
           in
           match List.find_opt fits free with
           | Some f ->
               Hashtbl.replace assign s f;
               Hashtbl.replace on_reg f (id :: (try Hashtbl.find on_reg f with Not_found -> []))
           | None -> ())
        order;
      if Hashtbl.length assign = 0 then a
      else
        Array.map
          (fun l ->
             match l with
             | Ins { op; ops; _ } ->
                 let ch = ref false in
                 let nops =
                   Array.mapi
                     (fun k o ->
                        match slot_in o with
                        | Some s when Hashtbl.mem assign s ->
                            let f = Hashtbl.find assign s in
                            let z =
                              match size_prefix o with
                              | Some z when z >= 0 -> z
                              | _ ->
                                  let other = ref 0 in
                                  Array.iteri (fun k' o' -> if k' <> k then match reg_of o' with
                                      | Some (_, z) when z < 4 -> other := z | _ -> ()) ops;
                                  !other
                            in
                            ch := true; fam_names.(f).(z)
                        | _ -> o)
                     ops
                 in
                 if !ch then Ins { op; ops = nops; raw = None; rw_cache = None } else l
             | _ -> l)
          a
    end
  end

let optimize (text : string) : string =
  Hashtbl.reset regs_memo; Hashtbl.reset slot_memo; Hashtbl.reset slot_exact_memo;
  Hashtbl.reset full64_memo;
  let lines = String.split_on_char '\n' text in
  let trailing_nl = String.length text > 0 && text.[String.length text - 1] = '\n' in
  let a = Array.of_list (List.map parse_line lines) in
  let a = if trailing_nl && Array.length a > 0
          then Array.sub a 0 (Array.length a - 1) else a in
  (* bail out on any frame-pointer use other than [rbp-N] operands and
     the standard prologue/epilogue: such code could reach slots
     through a computed address *)
  let rbp_ok = function
    | Ins { op = ("push" | "pop"); ops = [| "rbp" |]; _ } -> true
    | Ins { op = "mov"; ops = [| "rbp"; "rsp" |]; _ } -> true
    | Ins { ops; _ } ->
        Array.for_all
          (fun o ->
             match find_sub o "bp" with
             | None -> true
             | Some _ ->
                 (* fast path: a single [rbp-N] and no other bp *)
                 (match find_sub o "[rbp-" with
                  | Some i ->
                      let j = ref (i + 5) and n = String.length o in
                      while !j < n && o.[!j] >= '0' && o.[!j] <= '9' do incr j done;
                      !j < n && o.[!j] = ']' && !j > i + 5
                      && find_sub (String.sub o 0 i) "bp" = None
                      && find_sub (String.sub o (!j + 1) (n - !j - 1)) "bp" = None
                  | None -> false)
                 || (regs_of o land bit f_rbp = 0
                     || (slot_in o <> None
                         && (let i = Option.get (find_sub o "[rbp-") in
                             regs_of (String.sub o 0 i) land bit f_rbp = 0
                             && (let j = String.index_from o i ']' in
                                 regs_of (String.sub o (j + 1) (String.length o - j - 1)) land bit f_rbp = 0)))))
          ops
    | _ -> true
  in
  if not (Array.for_all rbp_ok a) then text else
  let a = zero_pass a in
  let cand = make_cand a in
  let a = dse_pass cand (fwd_pass cand a) in
  let a = ref a in
  for _ = 1 to 2 do
    a := reg_pass !a;
    a := dse_pass cand (fwd_pass cand !a);
    a := retarget_pass !a
  done;
  a := promote_pass cand !a;
  for _ = 1 to 2 do
    a := reg_pass !a;
    a := retarget_pass !a
  done;
  let b = Buffer.create (String.length text) in
  Array.iter
    (fun l ->
       (match l with
        | Lab (_, l) | Raw l | Ins { raw = Some l; _ } -> Buffer.add_string b l
        | Ins { op; ops; raw = None; _ } ->
            Buffer.add_string b "    "; Buffer.add_string b op;
            Array.iteri
              (fun k o ->
                 Buffer.add_string b (if k = 0 then " " else ", ");
                 Buffer.add_string b o)
              ops);
       Buffer.add_char b '\n')
    !a;
  if not trailing_nl && Buffer.length b > 0 then Buffer.truncate b (Buffer.length b - 1);
  Buffer.contents b
