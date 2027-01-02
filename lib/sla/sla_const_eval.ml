(* Slabob R6: minimal const evaluation (const-eval wall).

   A small tree-walking interpreter over the SLA AST, enough
   for bob's [t!]/[w!]/[m!]/[k!] macro bodies: [const] locals
   whose value is a [const fn] call ([text::squeeze] /
   [text::first<const N>] / [text::pack] / [text::message] /
   [read::key]), a const tuple field used as an array length
   ([[u8; S.1]]), and [u128] literals/arithmetic in const
   position.  This is deliberately not a full const evaluator:
   anything outside the subset raises [Not_const] and the
   caller keeps the ordinary runtime form (or errors loudly
   where the construct only makes sense at compile time, e.g.
   a call to a known [const fn] in a [const] declaration).
   A failed [assert!] / division by zero / out-of-bounds index
   inside const evaluation is a hard [Const_error], mirroring
   Rattle rejecting the constant.

   Values: integers are [int64] bit patterns (width wrapping
   happens at materialisation / cast sites, as in the existing
   unit-8 const fold); [u128]/[i128] are a (lo, hi) pair of
   [int64] bit patterns, the same shape the runtime struct
   representation uses ([struct u128 { lo: u64, hi: u64 }]).
   Arrays are mutable so const-fn bodies can fill them in
   place ([squeeze]'s [a[n] = b[n]]); tuples are lists
   (the parser desugars tuple expressions to [Array_lit], so
   a heterogeneous array literal evaluates to [VArr] and
   [.0]/[.1] field access reads it like a tuple). *)

open Sla_ast

type value =
  | VInt of int64
  | VU128 of int64 * int64 (* lo, hi bit patterns *)
  | VFloat of float
  | VBool of bool
  | VStr of string
  (* [s.as_bytes()] of a string const: string-backed so a
     [place(MESSAGES.as_bytes(), ...)] evaluation (bob [m!],
     270 sites over an 11,752-byte const) does not allocate a
     [VArr] of [VInt] per call.  Indexes/length read the
     string directly; materialisation emits the byte array. *)
  | VBytes of string
  | VArr of value array
  | VTuple of value list
  | VStruct of string * (string * value) list
  | VUnit

exception Not_const of string
exception Const_error of Sla_error.span * string

let not_const fmt = Printf.ksprintf (fun s -> raise (Not_const s)) fmt

let hard span fmt =
  Printf.ksprintf (fun s -> raise (Const_error (span, s))) fmt

(* A const-fn / const declaration plus the module path it was
   declared in, so unqualified references inside its body
   ([PAIRS] in [text::squeeze], [KEYS] in [read::key]) resolve
   against its home module first. *)
type env = {
  fns : (string, func_decl * string list) Hashtbl.t;
  consts : (string, const_decl * string list) Hashtbl.t;
  const_cache : (string, value) Hashtbl.t;
  (* struct names known to the parser (seed + own type
     surface), so a tuple-struct constructor call in const
     position is recognised even when the translator's
     module flattening mangled it ([__rt2sa_4text_4Word]
     does not start uppercase): bob [const NAMES] /
     [const KEYS = m!(...)] (rt2sa packed const-eval). *)
  structs : (string, unit) Hashtbl.t;
  mutable steps : int;
  (* the expected array length at a [const] declaration site,
     bound as the const-generic argument of a [first<const N>]
     call evaluated there ([const B: [u8; S.1] = first(&S.0)]) *)
  mutable generic_len : int option;
  (* shardS: declared integer types of const-fn parameters and
     annotated [let] bindings currently in scope, innermost
     first.  Values alone do not carry a width, and the
     checked/wrapping/saturating family is width-sensitive
     ([x.wrapping_add(1)] at [i32::MAX] wraps, at [i64] it
     does not), so the receiver width is read from here when
     the receiver expression itself does not spell it. *)
  mutable local_tys :
    (string * [ `Prim of Sa_types.prim_type | `U128 of bool ]) list;
}

let create_env () =
  { fns = Hashtbl.create 16;
    consts = Hashtbl.create 16;
    const_cache = Hashtbl.create 16;
    structs = Hashtbl.create 16;
    steps = 0;
    generic_len = None;
    local_tys = [] }

let register_structs env names =
  List.iter (fun n -> Hashtbl.replace env.structs n ()) names

(* Run one top-level const evaluation with its own step
   budget.  The budget bounds a single evaluation (a runaway
   const fn), not the whole file: bob has 1,152 [w!]/[t!]/
   [p!]/[m!] sites plus 67 [k!], each legitimately scanning
   packed consts, and a cumulative counter rejects the file
   partway (rt2sa packed const-eval, 622-site probe hit the
   64M cap).  Nested evaluations share the outer budget. *)
let with_fresh_steps env f =
  let saved = env.steps in
  env.steps <- 0;
  match f () with
  | r ->
      env.steps <- saved;
      r
  | exception exn ->
      env.steps <- saved;
      raise exn

(* Merge [src] into [dst]: qualified keys replace, bare names
   keep the existing (own-file) registration. *)
let merge_env dst src =
  Hashtbl.iter
    (fun k v ->
       if String.contains k ':' then Hashtbl.replace dst.fns k v
       else if not (Hashtbl.mem dst.fns k) then Hashtbl.add dst.fns k v)
    src.fns;
  Hashtbl.iter
    (fun k v ->
       if String.contains k ':' then Hashtbl.replace dst.consts k v
       else if not (Hashtbl.mem dst.consts k) then
         Hashtbl.add dst.consts k v)
    src.consts;
  Hashtbl.iter (fun k () -> Hashtbl.replace dst.structs k ()) src.structs

(* Registration keys for an item [name] declared in module
   [path]: the bare name, the module-qualified path, and the
   [crate::]-qualified path a macro body in another module
   spells.  Bare-name collisions across modules keep the
   first registration (callers register the file's own items
   before seeded ones where that matters); qualified keys
   always replace. *)
let keys_of path name =
  match path with
  | [] -> [ name ]
  | _ ->
      let q = String.concat "::" (path @ [ name ]) in
      [ name; q; "crate::" ^ q ]

let register_fn env ~path (f : func_decl) =
  List.iter
    (fun k ->
       if k = f.fname then begin
         if not (Hashtbl.mem env.fns k) then
           Hashtbl.add env.fns k (f, path)
       end else Hashtbl.replace env.fns k (f, path))
    (keys_of path f.fname)

let register_const env ~path (c : const_decl) =
  List.iter
    (fun k ->
       if k = c.cname then begin
         if not (Hashtbl.mem env.consts k) then
           Hashtbl.add env.consts k (c, path)
       end else Hashtbl.replace env.consts k (c, path))
    (keys_of path c.cname)

let is_const_fn env key = Hashtbl.mem env.fns key

(* ---- integer lexemes, including [u128]/[i128] ---- *)

let strip_underscores s =
  let b = Buffer.create (String.length s) in
  String.iter (fun c -> if c <> '_' then Buffer.add_char b c) s;
  Buffer.contents b

let suffixes =
  [ "u128"; "i128"; "isize"; "usize"; "i16"; "i32"; "i64"; "u16";
    "u32"; "u64"; "i8"; "u8"; "char"; "byte" ]

let split_suffix lexeme =
  let clean = strip_underscores lexeme in
  let n = String.length clean in
  let rec go = function
    | [] -> (clean, None)
    | suf :: rest ->
        let m = String.length suf in
        if n > m && String.sub clean (n - m) m = suf then
          (String.sub clean 0 (n - m), Some suf)
        else go rest
  in
  go suffixes

let is_u128_lexeme lexeme =
  match split_suffix lexeme with
  | _, Some ("u128" | "i128") -> true
  | _ -> false

(* Parse the digit part of an integer lexeme into a 128-bit
   (lo, hi) pair.  Overflow past 128 bits is [Not_const] so
   the ordinary literal path reports it. *)
let u128_of_lexeme lexeme : int64 * int64 =
  let (digits, _suf) = split_suffix lexeme in
  let (radix, body) =
    if String.length digits > 2 && digits.[0] = '0' then
      match digits.[1] with
      | 'x' | 'X' -> (16, String.sub digits 2 (String.length digits - 2))
      | 'o' | 'O' -> (8, String.sub digits 2 (String.length digits - 2))
      | 'b' | 'B' -> (2, String.sub digits 2 (String.length digits - 2))
      | _ -> (10, digits)
    else (10, digits)
  in
  let digit_val c =
    if c >= '0' && c <= '9' then Char.code c - Char.code '0'
    else if c >= 'a' && c <= 'f' then Char.code c - Char.code 'a' + 10
    else if c >= 'A' && c <= 'F' then Char.code c - Char.code 'A' + 10
    else -1
  in
  let lo = ref 0L and hi = ref 0L in
  String.iter
    (fun c ->
       let d = digit_val c in
       if d < 0 || d >= radix then
         not_const "invalid integer literal '%s'" lexeme;
       (* (hi,lo) = (hi,lo) * radix + d, with overflow check *)
       let r = Int64.of_int radix in
       let lo_lo = Int64.logand !lo 0xffffffffL in
       let lo_hi = Int64.shift_right_logical !lo 32 in
       let p0 = Int64.mul lo_lo r in
       let p1 = Int64.add (Int64.mul lo_hi r)
                  (Int64.shift_right_logical p0 32) in
       let carry = Int64.shift_right_logical p1 32 in
       let new_lo =
         Int64.logor (Int64.shift_left (Int64.logand p1 0xffffffffL) 32)
           (Int64.logand p0 0xffffffffL)
       in
       let new_hi = Int64.add (Int64.mul !hi r) carry in
       if Int64.unsigned_compare new_hi !hi < 0 && !hi <> 0L then
         not_const "integer literal '%s' overflows u128" lexeme;
       lo := new_lo;
       hi := new_hi;
       let lo' = Int64.add !lo (Int64.of_int d) in
       if Int64.unsigned_compare lo' !lo < 0 then
         hi := Int64.add !hi 1L;
       lo := lo')
    body;
  (!lo, !hi)

let int_of_lexeme lexeme : int64 =
  let (lo, _hi) = u128_of_lexeme lexeme in
  lo

(* ---- value helpers ---- *)

let as_int span = function
  | VInt v -> v
  | VBool b -> if b then 1L else 0L
  | VU128 (lo, _) -> lo
  | _ -> hard span "const evaluation: expected an integer value"

let as_bool span = function
  | VBool b -> b
  | VInt v -> v <> 0L
  | _ -> hard span "const evaluation: expected a bool value"

let as_u128 = function
  | VU128 (lo, hi) -> (lo, hi)
  | VInt v -> (v, if v < 0L then -1L else 0L)
  | VBool b -> ((if b then 1L else 0L), 0L)
  | _ -> not_const "const evaluation: expected a u128 value"

let is_u128_value = function VU128 _ -> true | _ -> false

let u128_add (alo, ahi) (blo, bhi) =
  let lo = Int64.add alo blo in
  let carry = if Int64.unsigned_compare lo alo < 0 then 1L else 0L in
  (lo, Int64.add (Int64.add ahi bhi) carry)

let u128_neg (lo, hi) =
  let lo' = Int64.neg lo in
  (lo', Int64.neg (Int64.add hi (if lo = 0L then 0L else 1L)))

let u128_sub a b = u128_add a (u128_neg b)

let u128_mul (alo, ahi) (blo, bhi) =
  (* low 128 bits of the product, via 32-bit limbs *)
  let limb x i =
    Int64.logand (Int64.shift_right_logical x (32 * i)) 0xffffffffL
  in
  let a = [| limb alo 0; limb alo 1; limb ahi 0; limb ahi 1 |] in
  let b = [| limb blo 0; limb blo 1; limb bhi 0; limb bhi 1 |] in
  let out = Array.make 4 0L in
  for i = 0 to 3 do
    let carry = ref 0L in
    for j = 0 to 3 - i do
      let idx = i + j in
      let cur =
        Int64.add out.(idx)
          (Int64.add (Int64.mul a.(i) b.(j)) !carry)
      in
      out.(idx) <- Int64.logand cur 0xffffffffL;
      carry := Int64.shift_right_logical cur 32
    done
  done;
  ( Int64.logor (Int64.shift_left out.(1) 32) out.(0),
    Int64.logor (Int64.shift_left out.(3) 32) out.(2) )

let u128_shl (lo, hi) n =
  if n < 0 || n >= 128 then (0L, 0L)
  else if n = 0 then (lo, hi)
  else if n < 64 then
    ( Int64.shift_left lo n,
      Int64.logor (Int64.shift_left hi n)
        (Int64.shift_right_logical lo (64 - n)) )
  else (0L, Int64.shift_left lo (n - 64))

let u128_shr (lo, hi) n =
  if n < 0 || n >= 128 then (0L, 0L)
  else if n = 0 then (lo, hi)
  else if n < 64 then
    ( Int64.logor (Int64.shift_right_logical lo n)
        (Int64.shift_left hi (64 - n)),
      Int64.shift_right_logical hi n )
  else (Int64.shift_right_logical hi (n - 64), 0L)

let u128_compare (alo, ahi) (blo, bhi) =
  let c = Int64.unsigned_compare ahi bhi in
  if c <> 0 then c else Int64.unsigned_compare alo blo

let u128_divmod a b =
  (* unsigned long division; caller handles a zero divisor *)
  let q = ref (0L, 0L) and r = ref (0L, 0L) in
  for i = 127 downto 0 do
    let bit =
      if i >= 64 then
        Int64.logand (Int64.shift_right_logical (snd a) (i - 64)) 1L
      else Int64.logand (Int64.shift_right_logical (fst a) i) 1L
    in
    let (rlo, rhi) = u128_shl !r 1 in
    r := (Int64.logor rlo bit, rhi);
    if u128_compare !r b >= 0 then begin
      r := u128_sub !r b;
      q := u128_add !q (u128_shl (1L, 0L) i)
    end
  done;
  (!q, !r)

let leading_zeros64 v =
  let rec go i =
    if i >= 64 then 64
    else if Int64.logand v (Int64.shift_left 1L (63 - i)) <> 0L then i
    else go (i + 1)
  in
  go 0

let trailing_zeros64 v =
  let rec go i =
    if i >= 64 then 64
    else if Int64.logand v (Int64.shift_left 1L i) <> 0L then i
    else go (i + 1)
  in
  go 0

let count_ones64 v =
  let rec go i acc =
    if i >= 64 then acc
    else
      go (i + 1)
        (acc + if Int64.logand v (Int64.shift_left 1L i) <> 0L then 1 else 0)
  in
  go 0 0

(* ---- checked/wrapping/saturating/overflowing integer family
   (shardS): one pure core shared by const evaluation here and
   the lowering const fold.  [x] is the receiver value, [y] the
   argument value when the method takes one; both are wrapped
   to the receiver width (the argument to its own signedness
   for the [_signed]/[_unsigned] forms, masked to [u32] for
   shift/pow counts).  The result is the wrapped value, [ok]
   is [false] exactly on overflow (or a zero divisor / an
   over-width shift count for the checked forms), and [bound]
   is the saturating clamp target.  Division/remainder by
   zero is a hard const error except for [checked_*], which
   answers [ok = false].  [None] means the name is not in the
   family for this receiver signedness (e.g. [saturating_neg]
   on an unsigned receiver, [saturating_shl] at all), so the
   caller reports it loudly instead of silently modelling a
   method the language does not have. ---- *)

type int_family = { if_r : int64; if_ok : bool; if_bound : int64 }

let int_family_parts mname : (string * string) option =
  let prefixes =
    [ "checked_"; "wrapping_"; "saturating_"; "overflowing_" ]
  in
  let rec go = function
    | [] -> None
    | p :: rest ->
        let n = String.length p in
        if String.length mname > n && String.sub mname 0 n = p then
          Some
            ( String.sub p 0 (n - 1),
              String.sub mname n (String.length mname - n) )
        else go rest
  in
  go prefixes

let prim_is_signed = function
  | Sa_types.I8 | Sa_types.I16 | Sa_types.I32 | Sa_types.I64 -> true
  | _ -> false

let wrap_to_prim t v =
  let width = Sa_types.prim_type_bits t in
  if width >= 64 then v
  else begin
    let masked =
      Int64.logand v (Int64.sub (Int64.shift_left 1L width) 1L)
    in
    if
      prim_is_signed t
      && Int64.logand masked (Int64.shift_left 1L (width - 1)) <> 0L
    then Int64.logor masked (Int64.shift_left (-1L) width)
    else masked
  end

let local_ty_of_ty = function
  | Prim t -> Some (`Prim t)
  | Struct_ty "u128" -> Some (`U128 false)
  | Struct_ty "i128" -> Some (`U128 true)
  | Ref_ty inner | Mut_ref_ty inner -> (
      match inner with
      | Prim t -> Some (`Prim t)
      | Struct_ty "u128" -> Some (`U128 false)
      | Struct_ty "i128" -> Some (`U128 true)
      | _ -> None)
  | _ -> None

let eval_int_family span (t : Sa_types.prim_type) mname x y :
    int_family option =
  match int_family_parts mname with
  | None -> None
  | Some (prefix, op) ->
      let width = Sa_types.prim_type_bits t in
      let signed = prim_is_signed t in
      let min_v =
        if signed then
          if width >= 64 then Int64.min_int
          else Int64.neg (Int64.shift_left 1L (width - 1))
        else 0L
      in
      let max_v =
        if signed then
          if width >= 64 then Int64.max_int
          else Int64.sub (Int64.shift_left 1L (width - 1)) 1L
        else if width >= 64 then -1L
        else Int64.sub (Int64.shift_left 1L width) 1L
      in
      let x = wrap_to_prim t x in
      let counterpart_signed =
        match t with
        | Sa_types.U8 -> Sa_types.I8
        | Sa_types.U16 -> Sa_types.I16
        | Sa_types.U32 -> Sa_types.I32
        | _ -> Sa_types.I64
      in
      let counterpart_unsigned =
        match t with
        | Sa_types.I8 -> Sa_types.U8
        | Sa_types.I16 -> Sa_types.U16
        | Sa_types.I32 -> Sa_types.U32
        | _ -> Sa_types.U64
      in
      let yv =
        match y with
        | None -> 0L
        | Some v -> (
            match op with
            | "add_signed" | "sub_signed" ->
                wrap_to_prim counterpart_signed v
            | "add_unsigned" | "sub_unsigned" ->
                wrap_to_prim counterpart_unsigned v
            | "shl" | "shr" | "pow" -> Int64.logand v 0xffffffffL
            | _ -> wrap_to_prim t v)
      in
      let in_range r =
        if signed then r >= min_v && r <= max_v
        else
          Int64.unsigned_compare r max_v <= 0
          && Int64.unsigned_compare r min_v >= 0
      in
      let mul_core a b =
        let r = Int64.mul a b in
        let ok =
          if width < 64 then in_range r
          else if signed then
            a = 0L || b = 0L
            || not
                 ((a = -1L && b = Int64.min_int)
                 || (b = -1L && a = Int64.min_int)
                 || Int64.div r a <> b)
          else
            a = 0L || Int64.unsigned_div r a = b
        in
        (wrap_to_prim t r, ok)
      in
      let some r ok bound =
        Some { if_r = wrap_to_prim t r; if_ok = ok; if_bound = bound }
      in
      (match op with
       | "add" | "sub" ->
           let r = if op = "add" then Int64.add x yv else Int64.sub x yv in
           let ok =
             if width < 64 then in_range r
             else if signed then
               if op = "add" then
                 not
                   ((x > 0L && yv > 0L && r < 0L)
                   || (x < 0L && yv < 0L && r >= 0L))
               else
                 not
                   ((x >= 0L && yv < 0L && r < 0L)
                   || (x < 0L && yv > 0L && r >= 0L))
             else if op = "add" then Int64.unsigned_compare r x >= 0
             else Int64.unsigned_compare x yv >= 0
           in
           let bound =
             if signed then if x >= 0L then max_v else min_v
             else if op = "add" then max_v
             else min_v
           in
           some r ok bound
       | "add_signed" | "sub_signed" when not signed ->
           let r =
             if op = "add_signed" then Int64.add x yv
             else Int64.sub x yv
           in
           let ok =
             if width < 64 then in_range r
             else if op = "add_signed" then
               if yv >= 0L then Int64.unsigned_compare r x >= 0
               else Int64.unsigned_compare x (Int64.neg yv) >= 0
             else if yv >= 0L then Int64.unsigned_compare x yv >= 0
             else Int64.unsigned_compare r x >= 0
           in
           let bound =
             if (op = "add_signed") = (yv >= 0L) then max_v else min_v
           in
           some r ok bound
       | "add_unsigned" | "sub_unsigned" when signed ->
           let r =
             if op = "add_unsigned" then Int64.add x yv
             else Int64.sub x yv
           in
           let ok =
             if width < 64 then in_range r
             else if op = "add_unsigned" then r >= x
             else r <= x
           in
           let bound = if op = "add_unsigned" then max_v else min_v in
           some r ok bound
       | "mul" ->
           let (r, ok) = mul_core x yv in
           let bound =
             if signed && (x < 0L) <> (yv < 0L) then min_v else max_v
           in
           some r ok bound
       | "div" | "rem" ->
           if yv = 0L then begin
             if prefix = "checked" then some 0L false max_v
             else hard span "const division by zero"
           end else if signed && x = min_v && yv = -1L then
             some
               (if op = "div" then min_v else 0L)
               false
               (if op = "div" then max_v else 0L)
           else begin
             let r =
               match (op, signed) with
               | "div", true -> Int64.div x yv
               | "div", false -> Int64.unsigned_div x yv
               | _, true -> Int64.rem x yv
               | _, false -> Int64.unsigned_rem x yv
             in
             some r true (if op = "div" then max_v else 0L)
           end
       | "shl" | "shr" when prefix <> "saturating" ->
           let ok = Int64.unsigned_compare yv (Int64.of_int width) < 0 in
           let n =
             Int64.to_int (Int64.logand yv (Int64.of_int (width - 1)))
           in
           let r =
             if op = "shl" then Int64.shift_left x n
             else if signed then Int64.shift_right x n
             else Int64.shift_right_logical x n
           in
           some r ok r
       | "neg" when prefix <> "saturating" || signed ->
           let ok = if signed then x <> min_v else x = 0L in
           some (Int64.neg x) ok max_v
       | "abs" when signed ->
           let ok = x <> min_v in
           some (if x < 0L then Int64.neg x else x) ok max_v
       | "pow" ->
           let rec go result base exp ok =
             if exp = 0L then (result, ok)
             else begin
               let (result, ok) =
                 if Int64.logand exp 1L = 1L then begin
                   let (r, ok1) = mul_core result base in
                   (r, ok && ok1)
                 end else (result, ok)
               in
               let exp = Int64.shift_right_logical exp 1 in
               if exp = 0L then (result, ok)
               else begin
                 let (base, ok2) = mul_core base base in
                 go result base exp (ok && ok2)
               end
             end
           in
           let (r, ok) = go (wrap_to_prim t 1L) x yv true in
           let bound =
             if signed && x < 0L && Int64.logand yv 1L = 1L then min_v
             else max_v
           in
           some r ok bound
       | _ -> None)

(* The [u128]/[i128] counterpart: receiver and argument are
   [(lo, hi)] bit patterns; [signed] selects [i128].  Same
   contract as [eval_int_family]. *)
let eval_u128_family span signed mname (x : int64 * int64)
    (y : (int64 * int64) option) :
    ((int64 * int64) * bool * (int64 * int64)) option =
  match int_family_parts mname with
  | None -> None
  | Some (prefix, op) ->
      let min_v = if signed then (0L, Int64.min_int) else (0L, 0L) in
      let max_v =
        if signed then (-1L, Int64.max_int) else (-1L, -1L)
      in
      let yv = match y with Some v -> v | None -> (0L, 0L) in
      let sign p = Int64.shift_right_logical (snd p) 63 = 1L in
      let is_zero p = p = (0L, 0L) in
      let ucmp = u128_compare in
      let mul_core a b =
        if not signed then begin
          let r = u128_mul a b in
          let ok =
            is_zero a
            || (let (q, _) = u128_divmod r a in q = b)
          in
          (r, ok)
        end else begin
          let ma = if sign a then u128_neg a else a in
          let mb = if sign b then u128_neg b else b in
          let p = u128_mul ma mb in
          let limit =
            if sign a <> sign b then (0L, Int64.min_int)
            else (-1L, Int64.max_int)
          in
          let ok =
            (is_zero ma
            || (let (q, _) = u128_divmod p ma in q = mb))
            && ucmp p limit <= 0
          in
          let r = u128_mul a b in
          (r, ok)
        end
      in
      let some r ok bound = Some (r, ok, bound) in
      (match op with
       | "add" | "sub" ->
           let r = if op = "add" then u128_add x yv else u128_sub x yv in
           let ok =
             if signed then
               if op = "add" then
                 sign x = sign yv && sign r = sign x
                 || sign x <> sign yv
               else
                 sign x <> sign yv && sign r = sign x
                 || sign x = sign yv
             else if op = "add" then ucmp r x >= 0
             else ucmp x yv >= 0
           in
           let bound =
             if signed then if sign x then min_v else max_v
             else if op = "add" then max_v
             else min_v
           in
           some r ok bound
       | "add_signed" | "sub_signed" when not signed ->
           let r =
             if op = "add_signed" then u128_add x yv
             else u128_sub x yv
           in
           let ok =
             if op = "add_signed" then
               if not (sign yv) then ucmp r x >= 0
               else ucmp x (u128_neg yv) >= 0
             else if not (sign yv) then ucmp x yv >= 0
             else ucmp r x >= 0
           in
           let bound =
             if (op = "add_signed") = not (sign yv) then max_v
             else min_v
           in
           some r ok bound
       | "add_unsigned" | "sub_unsigned" when signed ->
           let r =
             if op = "add_unsigned" then u128_add x yv
             else u128_sub x yv
           in
           (* signed compare via sign flip on the hi word *)
           let scmp a b =
             ucmp (fst a, Int64.logxor (snd a) Int64.min_int)
               (fst b, Int64.logxor (snd b) Int64.min_int)
           in
           let ok =
             if op = "add_unsigned" then scmp r x >= 0
             else scmp r x <= 0
           in
           let bound = if op = "add_unsigned" then max_v else min_v in
           some r ok bound
       | "mul" ->
           let (r, ok) = mul_core x yv in
           let bound =
             if signed && sign x <> sign yv then min_v else max_v
           in
           some r ok bound
       | "div" | "rem" ->
           if is_zero yv then begin
             if prefix = "checked" then some (0L, 0L) false max_v
             else hard span "const division by zero"
           end else if signed && x = min_v && yv = (-1L, -1L) then
             some
               (if op = "div" then min_v else (0L, 0L))
               false
               (if op = "div" then max_v else (0L, 0L))
           else begin
             let (q, r) =
               if not signed then u128_divmod x yv
               else begin
                 let ma = if sign x then u128_neg x else x in
                 let mb = if sign yv then u128_neg yv else yv in
                 let (q, r) = u128_divmod ma mb in
                 ( (if sign x <> sign yv then u128_neg q else q),
                   if sign x then u128_neg r else r )
               end
             in
             some
               (if op = "div" then q else r)
               true
               (if op = "div" then max_v else (0L, 0L))
           end
       | "shl" | "shr" when prefix <> "saturating" ->
           let count = Int64.logand (fst yv) 0xffffffffL in
           let ok = Int64.unsigned_compare count 128L < 0 in
           let n = Int64.to_int (Int64.logand count 127L) in
           let r =
             if op = "shl" then u128_shl x n
             else begin
               let r = u128_shr x n in
               if signed && sign x && n > 0 then begin
                 let fill = u128_shl (-1L, -1L) (128 - n) in
                 ( Int64.logor (fst r) (fst fill),
                   Int64.logor (snd r) (snd fill) )
               end else r
             end
           in
           some r ok r
       | "neg" when prefix <> "saturating" || signed ->
           let ok = if signed then x <> min_v else is_zero x in
           some (u128_neg x) ok max_v
       | "abs" when signed ->
           let ok = x <> min_v in
           some (if sign x then u128_neg x else x) ok max_v
       | "pow" ->
           let exp0 = Int64.logand (fst yv) 0xffffffffL in
           let rec go result base exp ok =
             if exp = 0L then (result, ok)
             else begin
               let (result, ok) =
                 if Int64.logand exp 1L = 1L then begin
                   let (r, ok1) = mul_core result base in
                   (r, ok && ok1)
                 end else (result, ok)
               in
               let exp = Int64.shift_right_logical exp 1 in
               if exp = 0L then (result, ok)
               else begin
                 let (base, ok2) = mul_core base base in
                 go result base exp (ok && ok2)
               end
             end
           in
           let (r, ok) = go (1L, 0L) x exp0 true in
           let bound =
             if signed && sign x && Int64.logand exp0 1L = 1L then
               min_v
             else max_v
           in
           some r ok bound
       | _ -> None)

(* ---- the interpreter ---- *)

type locals = (string * value ref) list

exception Return_value of value
exception Break_loop
exception Continue_loop

let step env span =
  env.steps <- env.steps + 1;
  if env.steps > 64_000_000 then
    hard span "const evaluation step limit exceeded (64M steps)"

let lookup_local locals name = List.assoc_opt name locals

let value_shape = function
  | VInt _ -> "integer"
  | VU128 _ -> "u128"
  | VFloat _ -> "float"
  | VBool _ -> "bool"
  | VStr _ -> "string"
  | VBytes _ -> "bytes"
  | VArr _ -> "array"
  | VTuple _ -> "tuple"
  | VStruct (name, _) -> "struct " ^ name
  | VUnit -> "unit"

let rec eval_expr env ~home locals (e : expr) : value =
  step env e.espan;
  match e.edesc with
  | Int_lit (lexeme, _) ->
      if is_u128_lexeme lexeme then
        let (lo, hi) = u128_of_lexeme lexeme in
        VU128 (lo, hi)
      else VInt (int_of_lexeme lexeme)
  | Float_lit (f, _) -> VFloat f
  | String_lit s -> VStr s
  | Bool_lit b -> VBool b
  | Ident name -> (
      match lookup_local locals name with
      | Some r -> !r
      | None -> eval_const_name env ~home e.espan name)
  | Array_lit elems ->
      VArr (Array.of_list (List.map (eval_expr env ~home locals) elems))
  | Array_repeat (v, n) ->
      let n =
        if n >= 0 then n
        else
          (* [[0u8; N]] inside a const-generic const fn: the
             length is the call's const-generic binding, bound
             as a local by [call_const_fn]. *)
          match lookup_local locals "__sla_const_generic_len" with
          | Some r -> Int64.to_int (as_int e.espan !r)
          | None ->
              not_const
                "const-generic array repeat outside const \
                 evaluation with a known length"
      in
      if n > 65536 then
        hard e.espan "const array repeat of %d elements is too large" n;
      let v = eval_expr env ~home locals v in
      VArr (Array.init n (fun _ -> v))
  | Index (target, idx) -> (
      let t = eval_expr env ~home locals target in
      let i = Int64.to_int (as_int idx.espan (eval_expr env ~home locals idx)) in
      match t with
      | VArr a ->
          if i < 0 || i >= Array.length a then
            hard e.espan "const index %d out of bounds (length %d)" i
              (Array.length a);
          a.(i)
      | VStr s | VBytes s ->
          if i < 0 || i >= String.length s then
            hard e.espan "const string index %d out of bounds" i;
          VInt (Int64.of_int (Char.code s.[i]))
      | VTuple vs -> (
          match List.nth_opt vs i with
          | Some v -> v
          | None -> hard e.espan "const tuple index %d out of bounds" i)
      | VStruct (_, fields) -> (
          (* tuple-struct field access ([KEYS.0] in bob
             read::key) parses as an index, not a field *)
          match List.assoc_opt (string_of_int i) fields with
          | Some v -> v
          | None ->
              not_const "const tuple-struct field %d not present" i)
      | _ -> not_const "const index of a %s value" (value_shape t))
  | Field (base, fname) -> (
      let b = eval_expr env ~home locals base in
      match b with
      | VStruct (_, fields) -> (
          match List.assoc_opt fname fields with
          | Some v -> v
          | None -> not_const "const field '%s' not present" fname)
      | VArr a -> (
          match int_of_string_opt fname with
          | Some i when i >= 0 && i < Array.length a -> a.(i)
          | _ -> not_const "const field '%s' on an array/tuple value" fname)
      | VTuple vs -> (
          match int_of_string_opt fname with
          | Some i -> (
              match List.nth_opt vs i with
              | Some v -> v
              | None -> hard e.espan "const tuple field %d out of bounds" i)
          | None -> not_const "const field '%s' on a tuple value" fname)
      | _ -> not_const "const field access on a %s value" (value_shape b))
  | Struct_lit (name, fields, update) -> (
      match update with
      | Some _ -> not_const "const struct update (..base) is not modelled"
      | None ->
          if name = "u128" || name = "i128" then
            let lo =
              match List.assoc_opt "lo" fields with
              | Some fe -> as_int fe.espan (eval_expr env ~home locals fe)
              | None -> 0L
            in
            let hi =
              match List.assoc_opt "hi" fields with
              | Some fe -> as_int fe.espan (eval_expr env ~home locals fe)
              | None -> 0L
            in
            VU128 (lo, hi)
          else
            VStruct
              ( name,
                List.map
                  (fun (n, fe) -> (n, eval_expr env ~home locals fe))
                  fields ))
  | Enum_lit (ename, vname, fields) ->
      VStruct
        ( ename ^ "::" ^ vname,
          List.map (fun (n, fe) -> (n, eval_expr env ~home locals fe)) fields )
  | Some_ctor inner ->
      VStruct ("Option::Some", [ ("0", eval_expr env ~home locals inner) ])
  | None_ctor -> VStruct ("Option::None", [])
  | Ok_ctor inner ->
      VStruct ("Result::Ok", [ ("0", eval_expr env ~home locals inner) ])
  | Err_ctor inner ->
      VStruct ("Result::Err", [ ("0", eval_expr env ~home locals inner) ])
  | Unary (Neg, inner) -> (
      match eval_expr env ~home locals inner with
      | VInt v -> VInt (Int64.neg v)
      | VU128 (lo, hi) ->
          let (lo, hi) = u128_neg (lo, hi) in
          VU128 (lo, hi)
      | VFloat f -> VFloat (-.f)
      | _ -> not_const "const negation of a non-numeric value")
  | Unary (Not, inner) -> VBool (not (as_bool e.espan (eval_expr env ~home locals inner)))
  | Unary (Bit_not, inner) -> (
      match eval_expr env ~home locals inner with
      | VInt v -> VInt (Int64.lognot v)
      | VU128 (lo, hi) -> VU128 (Int64.lognot lo, Int64.lognot hi)
      | _ -> not_const "const bitwise-not of a non-integer value")
  | Binary (And, a, b) ->
      if as_bool a.espan (eval_expr env ~home locals a) then
        VBool (as_bool b.espan (eval_expr env ~home locals b))
      else VBool false
  | Binary (Or, a, b) ->
      if as_bool a.espan (eval_expr env ~home locals a) then VBool true
      else VBool (as_bool b.espan (eval_expr env ~home locals b))
  | Binary (op, a, b) -> eval_binary env ~home locals e op a b
  | Cast (inner, ty) -> eval_cast env ~home locals e inner ty
  | Ref inner | Ref_mut inner | Borrow inner | Deref inner ->
      eval_expr env ~home locals inner
  | If_expr (cond, then_b, else_b) ->
      if as_bool cond.espan (eval_expr env ~home locals cond) then
        eval_block env ~home locals then_b
      else (
        match else_b with
        | Some b -> eval_block env ~home locals b
        | None -> VUnit)
  | Call (name, args) -> (
      match name with
      | "panic" ->
          let msg =
            match args with
            | [ a ] -> (
                match eval_expr env ~home locals a with
                | VStr s -> s
                | _ -> "panic in const evaluation")
            | _ -> "panic in const evaluation"
          in
          hard e.espan "const evaluation panicked: %s" msg
      | _ -> (
          match Hashtbl.find_opt env.fns name with
          | Some (f, fhome) ->
              let argv = List.map (eval_expr env ~home locals) args in
              call_const_fn env e.espan f fhome argv ~const_generic_len:None
          | None
            when Hashtbl.mem env.structs name
                 || (String.length name > 0
                     && name.[0] >= 'A' && name.[0] <= 'Z') ->
              (* tuple-struct constructor ([Real(x)] in
                 [const fn rl], or a module-mangled
                 [__rt2sa_4text_4Word(x)] registered in
                 [env.structs]): the parser leaves it a [Call]
                 for the lowering to rewrite, so const
                 evaluation builds the positional struct value
                 directly *)
              VStruct
                ( name,
                  List.mapi
                    (fun i a ->
                       (string_of_int i, eval_expr env ~home locals a))
                    args )
          | None -> not_const "call to '%s' is not a known const fn" name))
  | Assoc_call (qual, member, args) -> (
      let key = qual ^ "::" ^ member in
      match Hashtbl.find_opt env.fns key with
      | Some (f, fhome) ->
          let argv = List.map (eval_expr env ~home locals) args in
          call_const_fn env e.espan f fhome argv ~const_generic_len:None
      | None -> (
          (* shardS: UFCS family form ([i32::wrapping_add(a, b)],
             [u128::checked_add(a, b)]): the qualifier spells the
             receiver width the receiver expression may not. *)
          let qual_ty =
            match qual with
            | "u128" -> Some (`U128 false)
            | "i128" -> Some (`U128 true)
            | "i8" -> Some (`Prim Sa_types.I8)
            | "i16" -> Some (`Prim Sa_types.I16)
            | "i32" -> Some (`Prim Sa_types.I32)
            | "i64" | "isize" -> Some (`Prim Sa_types.I64)
            | "u8" -> Some (`Prim Sa_types.U8)
            | "u16" -> Some (`Prim Sa_types.U16)
            | "u32" -> Some (`Prim Sa_types.U32)
            | "u64" | "usize" -> Some (`Prim Sa_types.U64)
            | _ -> None
          in
          match (qual_ty, int_family_parts member, args) with
          | Some qt, Some _, recv :: rest ->
              eval_method ~recv_ty_override:qt env ~home locals e recv
                member rest
          | _ when qual = "char" -> (
              (* shardX: const char associated surface. *)
              let argv () =
                List.map (eval_expr env ~home locals) args
              in
              match (member, argv ()) with
              | "MAX", [] -> VInt 1114111L
              | "MIN", [] -> VInt 0L
              | "REPLACEMENT_CHARACTER", [] -> VInt 65533L
              | "from_u32", [ VInt cp ] ->
                  if
                    cp >= 0L && cp <= 1114111L
                    && not (cp >= 55296L && cp <= 57343L)
                  then VStruct ("Option::Some", [ ("0", VInt cp) ])
                  else VStruct ("Option::None", [])
              | "from_digit", [ VInt digit; VInt radix ] ->
                  if radix > 36L then
                    hard e.espan "const from_digit radix out of range";
                  if digit < 0L || digit >= radix then
                    VStruct ("Option::None", [])
                  else
                    VStruct
                      ( "Option::Some",
                        [ ( "0",
                            VInt
                              (if digit < 10L then
                                 Int64.add 48L digit
                               else Int64.add 87L digit) ) ] )
              | _ ->
                  not_const "call to '%s' is not a known const fn" key)
          | _ -> (
              (* associated const ([crate::packed::MESSAGES]) *)
              match Hashtbl.find_opt env.consts key with
              | Some _ when args = [] ->
                  eval_const_name env ~home e.espan key
              | _ ->
                  not_const "call to '%s' is not a known const fn" key)))
  | Method_call (recv, mname, args) ->
      eval_method env ~home locals e recv mname args
  | Match_expr _ -> not_const "match in const evaluation is not modelled"
  | _ -> not_const "expression form is not modelled in const evaluation"

and eval_binary env ~home locals (e : expr) op a b : value =
  let va = eval_expr env ~home locals a in
  let vb = eval_expr env ~home locals b in
  match (va, vb) with
  | VFloat x, VFloat y -> (
      match op with
      | Add -> VFloat (x +. y)
      | Sub -> VFloat (x -. y)
      | Mul -> VFloat (x *. y)
      | Div -> VFloat (x /. y)
      | Eq -> VBool (x = y)
      | Ne -> VBool (x <> y)
      | Lt -> VBool (x < y)
      | Le -> VBool (x <= y)
      | Gt -> VBool (x > y)
      | Ge -> VBool (x >= y)
      | _ -> not_const "float operator in const evaluation")
  | VStr x, VStr y -> (
      match op with
      | Add -> VStr (x ^ y)
      | Eq -> VBool (x = y)
      | Ne -> VBool (x <> y)
      | _ -> not_const "string operator in const evaluation")
  | (VBytes x | VStr x), (VBytes y | VStr y) -> (
      match op with
      | Eq -> VBool (x = y)
      | Ne -> VBool (x <> y)
      | _ -> not_const "byte-string operator in const evaluation")
  | _ when is_u128_value va || is_u128_value vb -> (
      let x = as_u128 va and y = as_u128 vb in
      match op with
      | Add ->
          let (lo, hi) = u128_add x y in
          VU128 (lo, hi)
      | Sub ->
          let (lo, hi) = u128_sub x y in
          VU128 (lo, hi)
      | Mul ->
          let (lo, hi) = u128_mul x y in
          VU128 (lo, hi)
      | Bit_and -> VU128 (Int64.logand (fst x) (fst y), Int64.logand (snd x) (snd y))
      | Bit_or -> VU128 (Int64.logor (fst x) (fst y), Int64.logor (snd x) (snd y))
      | Bit_xor -> VU128 (Int64.logxor (fst x) (fst y), Int64.logxor (snd x) (snd y))
      | Shl ->
          let (lo, hi) = u128_shl x (Int64.to_int (as_int b.espan vb)) in
          VU128 (lo, hi)
      | Shr ->
          let (lo, hi) = u128_shr x (Int64.to_int (as_int b.espan vb)) in
          VU128 (lo, hi)
      | Eq -> VBool (u128_compare x y = 0)
      | Ne -> VBool (u128_compare x y <> 0)
      | Lt -> VBool (u128_compare x y < 0)
      | Le -> VBool (u128_compare x y <= 0)
      | Gt -> VBool (u128_compare x y > 0)
      | Ge -> VBool (u128_compare x y >= 0)
      | Div | Rem ->
          if y = (0L, 0L) then hard e.espan "const division by zero";
          let (q, r) = u128_divmod x y in
          let (lo, hi) = if op = Div then q else r in
          VU128 (lo, hi)
      | And | Or -> not_const "logical operator on u128 in const evaluation")
  | _ ->
      let x = as_int a.espan va and y = as_int b.espan vb in
      (match op with
       | Add -> VInt (Int64.add x y)
       | Sub -> VInt (Int64.sub x y)
       | Mul -> VInt (Int64.mul x y)
       | Div ->
           if y = 0L then hard e.espan "const division by zero";
           VInt (Int64.div x y)
       | Rem ->
           if y = 0L then hard e.espan "const division by zero";
           VInt (Int64.rem x y)
       | Bit_and -> VInt (Int64.logand x y)
       | Bit_or -> VInt (Int64.logor x y)
       | Bit_xor -> VInt (Int64.logxor x y)
       | Shl -> VInt (Int64.shift_left x (Int64.to_int (Int64.logand y 63L)))
       | Shr ->
           VInt (Int64.shift_right_logical x (Int64.to_int (Int64.logand y 63L)))
       | Eq -> VBool (x = y)
       | Ne -> VBool (x <> y)
       | Lt -> VBool (Int64.compare x y < 0)
       | Le -> VBool (Int64.compare x y <= 0)
       | Gt -> VBool (Int64.compare x y > 0)
       | Ge -> VBool (Int64.compare x y >= 0)
       | And | Or -> not_const "logical operator on integers in const evaluation")

and eval_cast env ~home locals (e : expr) inner ty : value =
  let v = eval_expr env ~home locals inner in
  match ty with
  | Struct_ty ("u128" | "i128") ->
      let (lo, hi) = as_u128 v in
      VU128 (lo, hi)
  | Prim t -> (
      let width = Sa_types.prim_type_bits t in
      match v with
      | VFloat f -> VInt (Int64.of_float f)
      | VU128 (lo, _) ->
          if width >= 64 then VInt lo
          else
            VInt
              (Int64.logand lo
                 (Int64.sub (Int64.shift_left 1L width) 1L))
      | _ ->
          let x = as_int inner.espan v in
          if width >= 64 then VInt x
          else begin
            let masked =
              Int64.logand x (Int64.sub (Int64.shift_left 1L width) 1L)
            in
            let signed =
              match t with
              | Sa_types.I8 | Sa_types.I16 | Sa_types.I32 | Sa_types.I64
              | Sa_types.I1 ->
                  true
              | _ -> false
            in
            if signed
               && Int64.logand masked (Int64.shift_left 1L (width - 1)) <> 0L
            then VInt (Int64.logor masked (Int64.shift_left (-1L) width))
            else VInt masked
          end)
  | _ ->
      ignore e;
      not_const "cast target is not modelled in const evaluation"

and eval_method ?recv_ty_override env ~home locals (e : expr) recv mname
    args : value =
  let rv = eval_expr env ~home locals recv in
  let argv () = List.map (eval_expr env ~home locals) args in
  match (mname, rv) with
  | "as_bytes", VStr s -> VBytes s
  | "as_bytes", (VArr _ | VBytes _) -> rv
  | "as_str", VStr _ -> rv
  | "as_str", VBytes s -> VStr s
  | "len", (VStr s | VBytes s) -> VInt (Int64.of_int (String.length s))
  | "len", VArr a -> VInt (Int64.of_int (Array.length a))
  | "is_empty", (VStr s | VBytes s) -> VBool (s = "")
  | "is_empty", VArr a -> VBool (Array.length a = 0)
  | "clone", _ | "copy", _ -> rv
  | "is_some", VStruct ("Option::Some", _) -> VBool true
  | "is_some", VStruct ("Option::None", _) -> VBool false
  | "is_none", VStruct ("Option::Some", _) -> VBool false
  | "is_none", VStruct ("Option::None", _) -> VBool true
  | "unwrap", VStruct ("Option::Some", [ (_, v) ]) -> v
  | "unwrap", VStruct ("Option::None", _) ->
      hard e.espan "const evaluation unwrapped a None value"
  | "unwrap_or", VStruct ("Option::Some", [ (_, v) ]) -> v
  | "unwrap_or", VStruct ("Option::None", _) -> (
      match argv () with
      | [ d ] -> d
      | _ -> not_const "const unwrap_or arity")
  | ( "is_ascii" | "is_ascii_alphabetic" | "is_ascii_alphanumeric"
    | "is_ascii_control" | "is_ascii_digit" | "is_ascii_graphic"
    | "is_ascii_hexdigit" | "is_ascii_lowercase"
    | "is_ascii_punctuation" | "is_ascii_uppercase"
    | "is_ascii_whitespace" | "is_control" | "to_ascii_lowercase"
    | "to_ascii_uppercase" | "len_utf8" | "len_utf16" ),
    VInt cp ->
      (* shardX: const char/u8 ASCII surface. *)
      if args <> [] then not_const "const %s arity" mname;
      let in_range lo hi = cp >= lo && cp <= hi in
      (match mname with
       | "is_ascii" -> VBool (in_range 0L 127L)
       | "is_ascii_alphabetic" ->
           VBool (in_range 97L 122L || in_range 65L 90L)
       | "is_ascii_alphanumeric" ->
           VBool
             (in_range 48L 57L || in_range 97L 122L
              || in_range 65L 90L)
       | "is_ascii_control" ->
           VBool (in_range 0L 31L || cp = 127L)
       | "is_control" -> VBool (in_range 0L 31L || in_range 127L 159L)
       | "is_ascii_digit" -> VBool (in_range 48L 57L)
       | "is_ascii_graphic" -> VBool (in_range 33L 126L)
       | "is_ascii_hexdigit" ->
           VBool
             (in_range 48L 57L || in_range 97L 102L
              || in_range 65L 70L)
       | "is_ascii_lowercase" -> VBool (in_range 97L 122L)
       | "is_ascii_punctuation" ->
           VBool
             (in_range 33L 47L || in_range 58L 64L
              || in_range 91L 96L || in_range 123L 126L)
       | "is_ascii_uppercase" -> VBool (in_range 65L 90L)
       | "is_ascii_whitespace" ->
           VBool (List.mem cp [ 32L; 9L; 10L; 12L; 13L ])
       | "to_ascii_lowercase" ->
           VInt (if in_range 65L 90L then Int64.add cp 32L else cp)
       | "to_ascii_uppercase" ->
           VInt (if in_range 97L 122L then Int64.sub cp 32L else cp)
       | "len_utf8" ->
           VInt
             (if cp < 128L then 1L
              else if cp < 2048L then 2L
              else if cp < 65536L then 3L
              else 4L)
       | _ -> VInt (if cp < 65536L then 1L else 2L))
  | ("to_digit" | "is_digit"), VInt cp -> (
      match argv () with
      | [ VInt radix ] ->
          if radix < 2L || radix > 36L then
            hard e.espan "const to_digit radix out of range";
          let d =
            if cp >= 48L && cp <= 57L then Int64.sub cp 48L
            else if cp >= 97L && cp <= 122L then Int64.sub cp 87L
            else if cp >= 65L && cp <= 90L then Int64.sub cp 55L
            else 36L
          in
          if mname = "is_digit" then VBool (d < radix)
          else if d < radix then
            VStruct ("Option::Some", [ ("0", VInt d) ])
          else VStruct ("Option::None", [])
      | _ -> not_const "const %s arity" mname)
  | "eq_ignore_ascii_case", VInt cp -> (
      match argv () with
      | [ VInt other ] ->
          let fold x =
            if x >= 65L && x <= 90L then Int64.add x 32L else x
          in
          VBool (fold cp = fold other)
      | _ -> not_const "const eq_ignore_ascii_case arity")
  | _ when int_family_parts mname <> None -> (
      (* shardS: checked/wrapping/saturating/overflowing
         family at the receiver's declared width. *)
      let (prefix, op) = Option.get (int_family_parts mname) in
      let needs_arg = not (List.mem op [ "neg"; "abs" ]) in
      let arg =
        match (needs_arg, argv ()) with
        | true, [ a ] -> Some a
        | false, [] -> None
        | _ -> not_const "const %s arity" mname
      in
      let prim_of_name = function
        | "i8" -> Some Sa_types.I8 | "i16" -> Some Sa_types.I16
        | "i32" -> Some Sa_types.I32
        | "i64" | "isize" | "int" -> Some Sa_types.I64
        | "u8" -> Some Sa_types.U8 | "u16" -> Some Sa_types.U16
        | "u32" | "char" -> Some Sa_types.U32
        | "u64" | "usize" -> Some Sa_types.U64
        | _ -> None
      in
      let ty_of_decl = local_ty_of_ty in
      let rec recv_ty (re : expr) =
        match re.edesc with
        | Int_lit (lexeme, suf) -> (
            match split_suffix lexeme with
            | _, Some "u128" -> `U128 false
            | _, Some "i128" -> `U128 true
            | _ -> (
                match suf with
                | Some t -> `Prim t
                | None -> `Prim Sa_types.I64))
        | Cast (_, ty) -> (
            match ty_of_decl ty with
            | Some t -> t
            | None -> `Prim Sa_types.I64)
        | Struct_lit ("u128", _, _) -> `U128 false
        | Struct_lit ("i128", _, _) -> `U128 true
        | Ident name -> (
            match List.assoc_opt name env.local_tys with
            | Some t -> t
            | None -> (
                let cands =
                  match home with
                  | [] -> [ name ]
                  | _ ->
                      [ String.concat "::" (home @ [ name ]); name ]
                in
                let rec find = function
                  | [] -> None
                  | k :: rest -> (
                      match Hashtbl.find_opt env.consts k with
                      | Some (c, _) -> ty_of_decl c.cty
                      | None -> find rest)
                in
                match find cands with
                | Some t -> t
                | None ->
                    if is_u128_value rv then `U128 false
                    else `Prim Sa_types.I64))
        | Unary (_, inner) -> recv_ty inner
        | Ref inner | Ref_mut inner | Borrow inner | Deref inner ->
            recv_ty inner
        | Method_call (r, m, _) when int_family_parts m <> None ->
            recv_ty r
        | Assoc_call (tname, ("MAX" | "MIN"), []) -> (
            match tname with
            | "u128" -> `U128 false
            | "i128" -> `U128 true
            | _ -> (
                match prim_of_name tname with
                | Some t -> `Prim t
                | None -> `Prim Sa_types.I64))
        | _ ->
            if is_u128_value rv then `U128 false
            else `Prim Sa_types.I64
      in
      let rty =
        match recv_ty_override with
        | Some t -> t
        | None -> recv_ty recv
      in
      match rty with
      | `U128 signed -> (
          let y =
            match arg with
            | None -> None
            | Some a ->
                if List.mem op [ "shl"; "shr"; "pow" ] then
                  Some (as_int e.espan a, 0L)
                else Some (as_u128 a)
          in
          match eval_u128_family e.espan signed mname (as_u128 rv) y with
          | None ->
              not_const "method '%s' is not modelled in const evaluation"
                mname
          | Some (r, ok, bound) -> (
              match prefix with
              | "checked" ->
                  if ok then
                    VStruct
                      ("Option::Some", [ ("0", VU128 (fst r, snd r)) ])
                  else VStruct ("Option::None", [])
              | "wrapping" -> VU128 (fst r, snd r)
              | "saturating" ->
                  let v = if ok then r else bound in
                  VU128 (fst v, snd v)
              | _ -> VTuple [ VU128 (fst r, snd r); VBool (not ok) ]))
      | `Prim t -> (
          let y =
            match arg with
            | None -> None
            | Some a -> Some (as_int e.espan a)
          in
          match
            eval_int_family e.espan t mname (as_int e.espan rv) y
          with
          | None ->
              not_const "method '%s' is not modelled in const evaluation"
                mname
          | Some fr -> (
              match prefix with
              | "checked" ->
                  if fr.if_ok then
                    VStruct ("Option::Some", [ ("0", VInt fr.if_r) ])
                  else VStruct ("Option::None", [])
              | "wrapping" -> VInt fr.if_r
              | "saturating" ->
                  VInt (if fr.if_ok then fr.if_r else fr.if_bound)
              | _ -> VTuple [ VInt fr.if_r; VBool (not fr.if_ok) ])))
  | "leading_zeros", VU128 (lo, hi) ->
      VInt
        (Int64.of_int
           (if hi <> 0L then leading_zeros64 hi
            else 64 + leading_zeros64 lo))
  | "leading_zeros", _ ->
      VInt (Int64.of_int (leading_zeros64 (as_int e.espan rv)))
  | "trailing_zeros", VU128 (lo, hi) ->
      VInt
        (Int64.of_int
           (if lo <> 0L then trailing_zeros64 lo
            else 64 + trailing_zeros64 hi))
  | "trailing_zeros", _ ->
      VInt (Int64.of_int (trailing_zeros64 (as_int e.espan rv)))
  | "count_ones", VU128 (lo, hi) ->
      VInt (Int64.of_int (count_ones64 lo + count_ones64 hi))
  | "count_ones", _ ->
      VInt (Int64.of_int (count_ones64 (as_int e.espan rv)))
  | "to_le_bytes", VU128 (lo, hi) ->
      VArr
        (Array.init 16 (fun i ->
             let w = if i < 8 then lo else hi in
             VInt
               (Int64.logand
                  (Int64.shift_right_logical w ((i land 7) * 8))
                  0xffL)))
  | "to_le_bytes", _ ->
      let x = as_int e.espan rv in
      VArr
        (Array.init 8 (fun i ->
             VInt
               (Int64.logand (Int64.shift_right_logical x (i * 8)) 0xffL)))
  | _ -> not_const "method '%s' is not modelled in const evaluation" mname

and eval_const_name env ~home span name : value =
  let candidates =
    match home with
    | [] -> [ name ]
    | _ ->
        [ String.concat "::" (home @ [ name ]);
          "crate::" ^ String.concat "::" (home @ [ name ]);
          name ]
  in
  let rec find = function
    | [] -> None
    | k :: rest -> (
        match Hashtbl.find_opt env.consts k with
        | Some _ as hit -> Some (k, hit)
        | None -> find rest)
  in
  match find candidates with
  | Some (key, Some (c, chome)) -> (
      match Hashtbl.find_opt env.const_cache key with
      | Some v -> v
      | None ->
          (* placeholder against const cycles *)
          Hashtbl.add env.const_cache key VUnit;
          let v =
            try eval_expr env ~home:chome [] c.cvalue
            with exn ->
              Hashtbl.remove env.const_cache key;
              raise exn
          in
          Hashtbl.replace env.const_cache key v;
          v)
  | _ ->
      ignore span;
      not_const "'%s' is not a known const" name

and call_const_fn env span (f : func_decl) fhome argv ~const_generic_len :
    value =
  if List.length argv <> List.length f.params then
    not_const "const fn '%s' called with %d argument(s), takes %d" f.fname
      (List.length argv) (List.length f.params);
  let locals =
    List.map2 (fun (p : param) v -> (p.pname, ref v)) f.params argv
  in
  let const_generic_len =
    match const_generic_len with
    | Some _ as some -> some
    | None -> env.generic_len
  in
  let locals =
    match const_generic_len with
    | Some n ->
        ("__sla_const_generic_len", ref (VInt (Int64.of_int n)))
        :: List.map
             (fun tp -> (tp, ref (VInt (Int64.of_int n))))
             f.ftparams
        @ locals
    | None -> locals
  in
  ignore span;
  (* shardS: parameter widths for width-sensitive const
     methods in the body; restored on exit (nested const-fn
     calls shadow by name, innermost first). *)
  let saved_tys = env.local_tys in
  env.local_tys <-
    List.filter_map
      (fun (p : param) ->
         match local_ty_of_ty p.pty with
         | Some t -> Some (p.pname, t)
         | None -> None)
      f.params
    @ saved_tys;
  let result =
    try eval_block env ~home:fhome locals f.body
    with
    | Return_value v -> v
    | exn ->
        env.local_tys <- saved_tys;
        raise exn
  in
  env.local_tys <- saved_tys;
  result

and eval_block env ~home locals (b : block) : value =
  let locals = ref locals in
  let saved_tys = env.local_tys in
  let result =
    try begin
      List.iter
        (fun (s : stmt) -> locals := eval_stmt env ~home !locals s)
        b.stmts;
      match b.tail with
      | Some t -> eval_expr env ~home !locals t
      | None -> VUnit
    end
    with exn ->
      env.local_tys <- saved_tys;
      raise exn
  in
  env.local_tys <- saved_tys;
  result

and eval_stmt env ~home locals (s : stmt) : locals =
  step env s.sspan;
  match s.sdesc with
  | Let (name, annot, value) | Let_const (name, annot, value) ->
      let v = eval_expr env ~home locals value in
      (match annot with
       | Some ty -> (
           match local_ty_of_ty ty with
           | Some t -> env.local_tys <- (name, t) :: env.local_tys
           | None -> ())
       | None -> ());
      (name, ref v) :: locals
  | Place_assign (place, op, value) ->
      let v = eval_expr env ~home locals value in
      let v =
        match op with
        | None -> v
        | Some binop ->
            let cur = eval_expr env ~home locals place in
            (* binary semantics on evaluated values *)
            (match (cur, v) with
             | _ when is_u128_value cur || is_u128_value v ->
                 let x = as_u128 cur and y = as_u128 v in
                 let (lo, hi) =
                   match binop with
                   | Add -> u128_add x y
                   | Sub -> u128_sub x y
                   | Mul -> u128_mul x y
                   | Bit_and ->
                       (Int64.logand (fst x) (fst y), Int64.logand (snd x) (snd y))
                   | Bit_or ->
                       (Int64.logor (fst x) (fst y), Int64.logor (snd x) (snd y))
                   | Bit_xor ->
                       (Int64.logxor (fst x) (fst y), Int64.logxor (snd x) (snd y))
                   | Shl -> u128_shl x (Int64.to_int (as_int s.sspan v))
                   | Shr -> u128_shr x (Int64.to_int (as_int s.sspan v))
                   | _ -> not_const "compound assignment operator in const evaluation"
                 in
                 VU128 (lo, hi)
             | VFloat x, VFloat y ->
                 VFloat
                   (match binop with
                    | Add -> x +. y
                    | Sub -> x -. y
                    | Mul -> x *. y
                    | Div -> x /. y
                    | _ -> not_const "float compound assignment in const evaluation")
             | _ ->
                 let x = as_int s.sspan cur and y = as_int s.sspan v in
                 VInt
                   (match binop with
                    | Add -> Int64.add x y
                    | Sub -> Int64.sub x y
                    | Mul -> Int64.mul x y
                    | Div ->
                        if y = 0L then hard s.sspan "const division by zero";
                        Int64.div x y
                    | Rem ->
                        if y = 0L then hard s.sspan "const division by zero";
                        Int64.rem x y
                    | Bit_and -> Int64.logand x y
                    | Bit_or -> Int64.logor x y
                    | Bit_xor -> Int64.logxor x y
                    | Shl -> Int64.shift_left x (Int64.to_int (Int64.logand y 63L))
                    | Shr ->
                        Int64.shift_right_logical x
                          (Int64.to_int (Int64.logand y 63L))
                    | _ -> not_const "compound assignment operator in const evaluation"))
      in
      assign_place env ~home locals s.sspan place v;
      locals
  | Return value ->
      let v =
        match value with
        | Some e -> eval_expr env ~home locals e
        | None -> VUnit
      in
      raise (Return_value v)
  | Expr_stmt e ->
      ignore (eval_expr env ~home locals e);
      locals
  | Block_stmt b | Arena_block b ->
      ignore (eval_block env ~home locals b);
      locals
  | While (cond, body) ->
      let rec loop () =
        step env s.sspan;
        if as_bool cond.espan (eval_expr env ~home locals cond) then begin
          (try ignore (eval_block env ~home locals body)
           with Continue_loop -> ());
          loop ()
        end
      in
      (try loop () with Break_loop -> ());
      locals
  | For (name, lo_e, hi_e, body) ->
      let lo = as_int lo_e.espan (eval_expr env ~home locals lo_e) in
      let hi = as_int hi_e.espan (eval_expr env ~home locals hi_e) in
      let i = ref lo in
      (try
         while Int64.compare !i hi < 0 do
           step env s.sspan;
           let locals' = (name, ref (VInt !i)) :: locals in
           (try ignore (eval_block env ~home locals' body)
            with Continue_loop -> ());
           i := Int64.add !i 1L
         done
       with Break_loop -> ());
      locals
  | Break -> raise Break_loop
  | Continue -> raise Continue_loop
  | _ -> not_const "statement form is not modelled in const evaluation"

and assign_place env ~home locals span (place : expr) (v : value) : unit =
  match place.edesc with
  | Ident name -> (
      match lookup_local locals name with
      | Some r -> r := v
      | None -> not_const "const assignment to unknown local '%s'" name)
  | Index (target, idx) -> (
      let t = eval_expr env ~home locals target in
      let i = Int64.to_int (as_int idx.espan (eval_expr env ~home locals idx)) in
      match t with
      | VArr a ->
          if i < 0 || i >= Array.length a then
            hard span "const index %d out of bounds (length %d)" i
              (Array.length a);
          a.(i) <- v
      | VStruct (sname, fields) -> (
          (* tuple-struct field assignment through a local *)
          match target.edesc with
          | Ident name -> (
              match lookup_local locals name with
              | Some r ->
                  if List.mem_assoc (string_of_int i) fields then
                    r :=
                      VStruct
                        ( sname,
                          List.map
                            (fun (fname, fv) ->
                               if fname = string_of_int i then (fname, v)
                               else (fname, fv))
                            fields )
                  else
                    not_const "const tuple-struct field %d not present" i
              | None ->
                  not_const "const assignment to unknown local '%s'" name)
          | _ ->
              not_const
                "const tuple-struct field assignment needs a local place")
      | _ ->
          not_const "const index assignment to a %s value" (value_shape t))
  | Field (base, fname) -> (
      (* struct field assignment needs the place, not a copy:
         only the tuple/array element form is modelled *)
      match (base.edesc, int_of_string_opt fname) with
      | Ident name, Some i -> (
          match lookup_local locals name with
          | Some r -> (
              match !r with
              | VArr a ->
                  if i < 0 || i >= Array.length a then
                    hard span "const tuple field %d out of bounds" i;
                  a.(i) <- v
              | VTuple vs ->
                  r :=
                    VTuple
                      (List.mapi (fun j x -> if j = i then v else x) vs)
              | _ -> not_const "const field assignment on a non-tuple value")
          | None -> not_const "const assignment to unknown local '%s'" name)
      | _ -> not_const "const struct field assignment is not modelled")
  | Deref inner -> assign_place env ~home locals span inner v
  | _ -> not_const "const assignment target is not modelled"

(* ---- materialisation: value -> literal expression ---- *)

let unsigned_decimal v =
  if v = 0L then "0"
  else begin
    let buf = Buffer.create 20 in
    let rec go x =
      if x <> 0L then begin
        let d = Int64.unsigned_rem x 10L in
        go (Int64.unsigned_div x 10L);
        Buffer.add_char buf (Char.chr (Char.code '0' + Int64.to_int d))
      end
    in
    go v;
    Buffer.contents buf
  end

let prim_suffix = function
  | Sa_types.I8 -> "i8" | Sa_types.I16 -> "i16" | Sa_types.I32 -> "i32"
  | Sa_types.I64 -> "i64" | Sa_types.U8 -> "u8" | Sa_types.U16 -> "u16"
  | Sa_types.U32 -> "u32" | Sa_types.U64 -> "u64" | _ -> "i64"

let is_signed_prim = function
  | Sa_types.I8 | Sa_types.I16 | Sa_types.I32 | Sa_types.I64
  | Sa_types.I1 -> true
  | _ -> false

let rec expr_of_value ?ty span (v : value) : expr =
  let mk edesc = { edesc; espan = span } in
  match v with
  | VInt x -> (
      match ty with
      | Some (Prim t) when is_signed_prim t ->
          if x >= 0L then
            mk (Int_lit (Int64.to_string x, Some t))
          else if x = Int64.min_int then
            mk
              (Unary
                 ( Neg,
                   mk (Int_lit ("9223372036854775808", Some Sa_types.I64)) ))
          else
            mk
              (Unary
                 (Neg, mk (Int_lit (Int64.to_string (Int64.neg x), Some t))))
      | Some (Prim t) ->
          mk (Int_lit (unsigned_decimal x ^ prim_suffix t, Some t))
      | _ ->
          if x >= 0L then mk (Int_lit (Int64.to_string x, None))
          else
            mk (Int_lit (unsigned_decimal x ^ "u64", Some Sa_types.U64)))
  | VU128 (lo, hi) ->
      mk
        (Struct_lit
           ( "u128",
             [ ("lo", expr_of_value ~ty:(Prim Sa_types.U64) span (VInt lo));
               ("hi", expr_of_value ~ty:(Prim Sa_types.U64) span (VInt hi)) ],
             None ))
  | VFloat f -> mk (Float_lit (f, None))
  | VBool b -> mk (Bool_lit b)
  | VStr s -> mk (String_lit s)
  | VBytes s ->
      let elem_ty =
        match ty with
        | Some (Array_ty (elem, _)) -> Some elem
        | Some (Slice_ty elem) -> Some elem
        | _ -> None
      in
      mk
        (Array_lit
           (List.init (String.length s) (fun i ->
                expr_of_value ?ty:elem_ty span
                  (VInt (Int64.of_int (Char.code s.[i]))))))
  | VArr a ->
      let elem_ty =
        match ty with
        | Some (Array_ty (elem, _)) -> Some elem
        | Some (Slice_ty elem) -> Some elem
        | _ -> None
      in
      mk
        (Array_lit
           (List.map
              (fun ev -> expr_of_value ?ty:elem_ty span ev)
              (Array.to_list a)))
  | VTuple vs ->
      let tys =
        match ty with
        | Some (Generic_ty ("__SlaTuple", tys))
          when List.length tys = List.length vs ->
            List.map (fun t -> Some t) tys
        | _ -> List.map (fun _ -> None) vs
      in
      mk
        (Array_lit
           (List.map2 (fun t ev -> expr_of_value ?ty:t span ev) tys vs))
  | VStruct (name, fields) ->
      mk
        (Struct_lit
           (name, List.map (fun (n, fv) -> (n, expr_of_value span fv)) fields, None))
  | VUnit -> mk (Bool_lit true)

(* Whether an expression mentions a call to a known const fn
   (so a const declaration over it must evaluate or fail
   loudly, never fall back to a runtime call of a function
   whose body may not lower). *)
let rec mentions_const_fn env (e : expr) : bool =
  match e.edesc with
  | Call (name, args) ->
      Hashtbl.mem env.fns name || List.exists (mentions_const_fn env) args
  | Assoc_call (qual, member, args) ->
      Hashtbl.mem env.fns (qual ^ "::" ^ member)
      || List.exists (mentions_const_fn env) args
  | Binary (_, a, b) -> mentions_const_fn env a || mentions_const_fn env b
  | Unary (_, a) | Cast (a, _) | Ref a | Ref_mut a | Borrow a | Deref a
  | Try a | Some_ctor a | Ok_ctor a | Err_ctor a | Await a ->
      mentions_const_fn env a
  | Index (a, b) -> mentions_const_fn env a || mentions_const_fn env b
  | Field (a, _) -> mentions_const_fn env a
  | Method_call (r, _, args) ->
      mentions_const_fn env r || List.exists (mentions_const_fn env) args
  | Array_lit elems -> List.exists (mentions_const_fn env) elems
  | Array_repeat (a, _) -> mentions_const_fn env a
  | Struct_lit (_, fields, update) ->
      List.exists (fun (_, fe) -> mentions_const_fn env fe) fields
      || (match update with
          | Some u -> mentions_const_fn env u
          | None -> false)
  | Enum_lit (_, _, fields) ->
      List.exists (fun (_, fe) -> mentions_const_fn env fe) fields
  | If_expr (c, t, el) ->
      mentions_const_fn env c || mentions_const_fn_block env t
      || (match el with
          | Some b -> mentions_const_fn_block env b
          | None -> false)
  | _ -> false

and mentions_const_fn_block env (b : block) : bool =
  List.exists
    (fun (s : stmt) ->
       match s.sdesc with
       | Let (_, _, v) | Let_const (_, _, v) -> mentions_const_fn env v
       | Place_assign (p, _, v) ->
           mentions_const_fn env p || mentions_const_fn env v
       | Return (Some v) | Expr_stmt v | Defer v -> mentions_const_fn env v
       | While (c, body) -> mentions_const_fn env c || mentions_const_fn_block env body
       | Block_stmt body | Arena_block body -> mentions_const_fn_block env body
       | _ -> false)
    b.stmts
  || (match b.tail with
      | Some t -> mentions_const_fn env t
      | None -> false)
