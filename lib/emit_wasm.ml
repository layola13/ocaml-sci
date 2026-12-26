(* SA -> WebAssembly backend (Sunny, 2026-12-26; user order
   overrides the ASM-only scope note in AGENTS.md).
   Cluster 1: defined functions over integer scalars
   (i32/i64 params, locals, binary/unary integer ops,
   direct calls between defined functions, return), exported
   by name, run under Node WebAssembly.  Anything outside the
   cluster fails loudly with Emit_error; no silent fallback.
   Next clusters: linear memory, then extern capability
   imports (host/runtime/WASI surface is xiaohuoche's). *)

open Syntax

exception Emit_error of string

let err msg = raise (Emit_error ("build-wasm: " ^ msg))

let uleb buf n =
  let rec go n =
    let b = n land 0x7f in
    let n = n lsr 7 in
    if n = 0 then Buffer.add_char buf (Char.chr b)
    else begin Buffer.add_char buf (Char.chr (b lor 0x80)); go n end
  in go n

let sleb64 buf v =
  let rec go v =
    let b = Int64.to_int (Int64.logand v 0x7fL) in
    let rest = Int64.shift_right v 7 in
    let sign = b land 0x40 <> 0 in
    if (rest = 0L && not sign) || (rest = -1L && sign) then
      Buffer.add_char buf (Char.chr b)
    else begin Buffer.add_char buf (Char.chr (b lor 0x80)); go rest end
  in go v

let section buf id payload =
  Buffer.add_char buf (Char.chr id);
  uleb buf (Buffer.length payload);
  Buffer.add_buffer buf payload

let vec buf items emit =
  uleb buf (List.length items);
  List.iter (emit buf) items

let name buf s = uleb buf (String.length s); Buffer.add_string buf s

type wty = I32 | I64

let wty_byte = function I32 -> '\x7f' | I64 -> '\x7e'

let wty_of_prim = function
  | Sa_types.I32 | Sa_types.U32 | Sa_types.I1 | Sa_types.I8 | Sa_types.U8
  | Sa_types.I16 | Sa_types.U16 -> Some I32
  | Sa_types.I64 | Sa_types.U64 | Sa_types.Ptr | Sa_types.Blob_handle -> Some I64
  | _ -> None

let wty_of_prim_exn ctx ty =
  match wty_of_prim ty with
  | Some w -> w
  | None -> err (ctx ^ ": type " ^ Sa_types.prim_type_name ty
                 ^ " outside wasm cluster 1 (integer scalars)")

let is_compare = function
  | Op_eq | Op_ne | Op_slt | Op_sle | Op_sgt | Op_sge | Op_ult | Op_ule
  | Op_ugt | Op_uge | Op_gt | Op_lt -> true
  | _ -> false

let binop_byte w = function
  | Op_add -> if w = I32 then 0x6a else 0x7c
  | Op_sub -> if w = I32 then 0x6b else 0x7d
  | Op_mul -> if w = I32 then 0x6c else 0x7e
  | Op_sdiv | Op_div -> if w = I32 then 0x6d else 0x7f
  | Op_udiv -> if w = I32 then 0x6e else 0x80
  | Op_srem | Op_rem -> if w = I32 then 0x6f else 0x81
  | Op_urem -> if w = I32 then 0x70 else 0x82
  | Op_and -> if w = I32 then 0x71 else 0x83
  | Op_or -> if w = I32 then 0x72 else 0x84
  | Op_xor -> if w = I32 then 0x73 else 0x85
  | Op_shl -> if w = I32 then 0x74 else 0x86
  | Op_ashr | Op_shr -> if w = I32 then 0x75 else 0x87
  | Op_lshr -> if w = I32 then 0x76 else 0x88
  | Op_eq -> if w = I32 then 0x46 else 0x51
  | Op_ne -> if w = I32 then 0x47 else 0x52
  | Op_slt | Op_lt -> if w = I32 then 0x48 else 0x53
  | Op_ult -> if w = I32 then 0x49 else 0x54
  | Op_sgt | Op_gt -> if w = I32 then 0x4a else 0x55
  | Op_ugt -> if w = I32 then 0x4b else 0x56
  | Op_sle -> if w = I32 then 0x4c else 0x57
  | Op_ule -> if w = I32 then 0x4d else 0x58
  | Op_sge -> if w = I32 then 0x4e else 0x59
  | Op_uge -> if w = I32 then 0x4f else 0x5a
  | op -> err ("op " ^ op_kind_name op ^ " outside wasm cluster 1")

let emit_func (m : module_) (sigs : (string, func_sig) Hashtbl.t)
    (index_of : (string, int) Hashtbl.t) (sg : func_sig) : Buffer.t =
  let body = Buffer.create 256 in
  let locals : (string, int * wty) Hashtbl.t = Hashtbl.create 32 in
  let next_local = ref 0 in
  let declare nm w =
    match Hashtbl.find_opt locals nm with
    | Some (i, w') ->
        if w' <> w then err ("register " ^ nm ^ " used at two widths in " ^ sg.fname);
        i
    | None ->
        let i = !next_local in incr next_local;
        Hashtbl.replace locals nm (i, w); i
  in
  List.iter (fun p -> ignore (declare p.pname (wty_of_prim_exn sg.fname p.pty))) sg.params;
  let n_params = !next_local in
  let type_of_reg nm =
    match Hashtbl.find_opt locals nm with
    | Some (_, w) -> w
    | None -> err ("undefined register " ^ nm ^ " in " ^ sg.fname)
  in
  let emit_value w = function
    | Reg nm ->
        let i = declare nm w in
        Buffer.add_char body '\x20'; uleb body i
    | Imm v | Imm_u v ->
        if w = I32 then begin
          Buffer.add_char body '\x41';
          sleb64 body (Int64.of_int32 (Int64.to_int32 v))
        end else begin
          Buffer.add_char body '\x42'; sleb64 body v
        end
    | _ -> err ("value form outside wasm cluster 1 in " ^ sg.fname)
  in
  let value_width = function
    | Reg nm -> type_of_reg nm
    | Imm _ | Imm_u _ -> I64
    | _ -> err ("value form outside wasm cluster 1 in " ^ sg.fname)
  in
  let n = Array.length m.insts in
  let stop = ref n in
  for i = sg.entry + 1 to n - 1 do
    if !stop = n then
      (match kind_tag m.insts.(i).body with
       | Func_decl | Ffi_wrapper_decl | Test_decl | Gpu_decl -> stop := i
       | _ -> ())
  done;
  let saw_return = ref false in
  for i = sg.entry to !stop - 1 do
    match m.insts.(i).body with
    | Label _ -> ()
    | Assign { dst; src } ->
        let w = value_width src in
        let di = declare dst w in
        emit_value w src;
        Buffer.add_char body '\x21'; uleb body di
    | Op { dst; op; a; b; c; target_ty } ->
        if c <> None then err "ternary op outside wasm cluster 1";
        (match b with
         | None ->
             let aw = value_width a in
             (match op with
              | Op_neg ->
                  let di = declare dst aw in
                  emit_value aw (Imm 0L); emit_value aw a;
                  Buffer.add_char body (Char.chr (binop_byte aw Op_sub));
                  Buffer.add_char body '\x21'; uleb body di
              | Op_not ->
                  let di = declare dst aw in
                  emit_value aw a; emit_value aw (Imm (-1L));
                  Buffer.add_char body (Char.chr (binop_byte aw Op_xor));
                  Buffer.add_char body '\x21'; uleb body di
              | Op_trunc | Op_zext | Op_sext ->
                  let tw = match target_ty with
                    | Some ty -> wty_of_prim_exn sg.fname ty
                    | None -> err "conversion without target type" in
                  let di = declare dst tw in
                  emit_value aw a;
                  (match aw, tw, op with
                   | I64, I32, _ -> Buffer.add_char body '\xa7'
                   | I32, I64, Op_sext -> Buffer.add_char body '\xac'
                   | I32, I64, _ -> Buffer.add_char body '\xad'
                   | _ -> ());
                  Buffer.add_char body '\x21'; uleb body di
              | _ -> err ("unary op " ^ op_kind_name op ^ " outside wasm cluster 1"))
         | Some bv ->
             let aw = value_width a in
             let bw = value_width bv in
             let w = if aw = I64 || bw = I64 then I64 else I32 in
             let rw = if is_compare op then I32 else w in
             let di = declare dst rw in
             let emit_widened v =
               emit_value (value_width v) v;
               if value_width v = I32 && w = I64 then Buffer.add_char body '\xad'
             in
             emit_widened a; emit_widened bv;
             Buffer.add_char body (Char.chr (binop_byte w op));
             Buffer.add_char body '\x21'; uleb body di)
    | Call { dst; func; args } ->
        (match Hashtbl.find_opt sigs func, Hashtbl.find_opt index_of func with
         | Some callee, Some idx ->
             if List.length args <> List.length callee.params then
               err ("call arity mismatch to " ^ func);
             List.iter2 (fun arg p ->
                 emit_value (wty_of_prim_exn func p.pty) arg.aval)
               args callee.params;
             Buffer.add_char body '\x10'; uleb body idx;
             (match dst, callee.return_ty with
              | Some d, ty when ty <> Sa_types.Void ->
                  let di = declare d (wty_of_prim_exn func ty) in
                  Buffer.add_char body '\x21'; uleb body di
              | Some _, _ -> err ("call dst for void callee " ^ func)
              | None, ty when ty <> Sa_types.Void -> Buffer.add_char body '\x1a'
              | None, _ -> ())
         | _ -> err ("call to undefined/extern " ^ func
                     ^ " outside wasm cluster 1 (extern capability)"))
    | Return v ->
        saw_return := true;
        (match v, sg.return_ty with
         | Some value, ty when ty <> Sa_types.Void ->
             emit_value (wty_of_prim_exn sg.fname ty) value
         | None, Sa_types.Void -> ()
         | _ -> err ("return shape mismatch in " ^ sg.fname));
        Buffer.add_char body '\x0f'
    | Release _ | Move_inst _ -> ()
    | other ->
        err ("instruction " ^ inst_kind_name (kind_tag other)
             ^ " outside wasm cluster 1 in " ^ sg.fname)
  done;
  if not !saw_return then err ("no return in " ^ sg.fname);
  Buffer.add_char body '\x0b';
  let extra =
    Hashtbl.fold (fun _ (i, w) acc -> if i >= n_params then (i, w) :: acc else acc)
      locals [] |> List.sort compare |> List.map snd
  in
  let groups =
    List.fold_left (fun acc w ->
        match acc with
        | (c, w') :: rest when w' = w -> (c + 1, w) :: rest
        | _ -> (1, w) :: acc) [] extra |> List.rev
  in
  let out = Buffer.create (Buffer.length body + 16) in
  vec out groups (fun buf (c, w) -> uleb buf c; Buffer.add_char buf (wty_byte w));
  Buffer.add_buffer out body;
  out

let emit_wasm (m : module_) : string =
  let defined = List.filter (fun s -> has_body s && s.fkind <> Test_func) m.sigs in
  if defined = [] then err "no defined functions";
  let sigs = Hashtbl.create 16 in
  List.iter (fun s -> Hashtbl.replace sigs s.fname s) defined;
  let index_of = Hashtbl.create 16 in
  List.iteri (fun i s -> Hashtbl.replace index_of s.fname i) defined;
  let types = ref [] in
  let type_index sg =
    let key =
      (List.map (fun p -> wty_of_prim_exn sg.fname p.pty) sg.params,
       if sg.return_ty = Sa_types.Void then []
       else [ wty_of_prim_exn sg.fname sg.return_ty ])
    in
    let rec find i = function
      | [] -> types := !types @ [ key ]; List.length !types - 1
      | k :: _ when k = key -> i
      | _ :: rest -> find (i + 1) rest
    in find 0 !types
  in
  let func_type_idxs = List.map type_index defined in
  let bodies = List.map (emit_func m sigs index_of) defined in
  let out = Buffer.create 1024 in
  Buffer.add_string out "\x00asm\x01\x00\x00\x00";
  let sec = Buffer.create 64 in
  vec sec !types (fun buf (params, results) ->
      Buffer.add_char buf '\x60';
      vec buf params (fun b w -> Buffer.add_char b (wty_byte w));
      vec buf results (fun b w -> Buffer.add_char b (wty_byte w)));
  section out 1 sec;
  let sec = Buffer.create 64 in
  vec sec func_type_idxs (fun buf i -> uleb buf i);
  section out 3 sec;
  let sec = Buffer.create 64 in
  vec sec defined (fun buf sg ->
      name buf sg.fname; Buffer.add_char buf '\x00';
      uleb buf (Hashtbl.find index_of sg.fname));
  section out 7 sec;
  let sec = Buffer.create 256 in
  vec sec bodies (fun buf b -> uleb buf (Buffer.length b); Buffer.add_buffer buf b);
  section out 10 sec;
  Buffer.contents out
