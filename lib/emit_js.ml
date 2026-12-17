(* JS backend for ocaml-sci (sunny-js segment, user order 2026-12-17:
   sa six-end paused, ocaml-sci concentrated, Sunny = js).

   Input is the existing flat IR ([Syntax.module_], "zero AST"): the
   same module the ASM backend and the interpreter consume.  No
   parallel pipeline: [bin/main.ml] [build-js] already loads, verifies
   (Referee) and hands the module here; this file only lowers it.

   Lowering model (deliberately small, loud on the rest):
   - One JS function per SA function with a body.  Labels become
     blocks of a [while]/[switch] state machine, so [jmp]/[br] keep
     their exact IR meaning without restructuring control flow.
   - Registers are JS locals.  Scalar values are JS numbers: i64/u64
     are exact up to 2^53 (disclosed limit of this first segment;
     wider exactness needs a BigInt value model).
   - Pointers are offsets into a 16 MiB linear memory ([Uint8Array]
     + [DataView], little-endian).  [@const] blobs and text literals
     are interned into it at startup; [alloc]/[stack_alloc] bump it
     (no free, mirroring the arena the ASM backend uses).  [load]/
     [store] go through the DataView at the instruction's type.
   - Ownership instructions ([borrow]/move/release/transfer) are
     no-ops: the Referee has already verified capabilities before
     emission, exactly as the interpreter treats them.
   - Externals: print/exit, [sys_argc]/[sys_argv], the [sa_math_*]
     family, the [sa_fmt_*] buffer trio and [_into] forms,
     [sa_mem_copy]/[sa_mem_free]/[sa_mem_realloc], C
     [malloc]/[free]/[realloc]/[memcpy]/[memmove]/[memset]/[memcmp]/
     [strlen], and [sa_num_*_checked] are provided with interpreter
     semantics; any other extern, and any IR form
     outside the supported set, fails loudly -- unsupported forms at
     emit time ([Emit_error] naming the instruction), unknown
     externs at run time -- never a silent fallback. *)

open Sa_types
open Syntax

exception Emit_error of string

let sanitize s =
  let b = Buffer.create (String.length s + 2) in
  String.iter
    (fun c ->
      if (c >= 'A' && c <= 'Z') || (c >= 'a' && c <= 'z')
         || (c >= '0' && c <= '9') || c = '_' || c = '$'
      then Buffer.add_char b c
      else Buffer.add_char b '_')
    s;
  Buffer.contents b

let reg_name r = "r_" ^ sanitize r
let fn_name f = "f_" ^ sanitize f

let js_string s =
  let b = Buffer.create (String.length s + 2) in
  Buffer.add_char b '"';
  String.iter
    (fun c ->
      match c with
      | '"' -> Buffer.add_string b "\\\""
      | '\\' -> Buffer.add_string b "\\\\"
      | '\n' -> Buffer.add_string b "\\n"
      | '\r' -> Buffer.add_string b "\\r"
      | '\t' -> Buffer.add_string b "\\t"
      | c when Char.code c < 0x20 || Char.code c >= 0x7f ->
          Buffer.add_string b (Printf.sprintf "\\u%04x" (Char.code c))
      | c -> Buffer.add_char b c)
    s;
  Buffer.add_char b '"';
  Buffer.contents b

let runtime = {js|
const __mem = new Uint8Array(16 * 1024 * 1024);
const __dv = new DataView(__mem.buffer);
let __heap = 1024;
let __alloc = function (n) {
  n = Math.max(8, (Math.trunc(n) + 7) & ~7);
  const p = __heap;
  __heap += n;
  if (__heap > __mem.length) throw new Error("sa-js: out of memory");
  return p;
};
function __intern(bytes) {
  const p = __alloc(Math.max(1, bytes.length));
  __mem.set(bytes, p);
  return p;
}
const __decoder = new TextDecoder();
function __print(ptr, len) {
  const s = __decoder.decode(__mem.subarray(ptr, ptr + len));
  if (typeof process !== "undefined" && process.stdout) process.stdout.write(s);
  else console.log(s);
}
function __exit(code) {
  if (typeof process !== "undefined" && process.exit) process.exit(code | 0);
  throw new Error("sa-js: exit " + code);
}
function __panic(code, msg) {
  throw new Error("sa-js: panic " + code + (msg ? ": " + msg : ""));
}
let __fns = [];
function __call_indirect(fn, args) {
  const f = __fns[fn - 1];
  if (!f) throw new Error("sa-js: call_indirect target is not a function pointer");
  return f(...args);
}
function __sdiv(a, b) { if (b === 0) __panic(100, "division by zero"); return Math.trunc(a / b); }
function __srem(a, b) { if (b === 0) __panic(100, "division by zero"); return a % b; }
function __u(a) { return a < 0 ? a + 18446744073709551616 : a; }
function __udiv(a, b) { if (b === 0) __panic(100, "division by zero"); return Math.trunc(__u(a) / __u(b)); }
function __urem(a, b) { if (b === 0) __panic(100, "division by zero"); return __u(a) % __u(b); }
function __band(a, b) { return Number(BigInt(Math.trunc(a)) & BigInt(Math.trunc(b))); }
function __bor(a, b) { return Number(BigInt(Math.trunc(a)) | BigInt(Math.trunc(b))); }
function __bxor(a, b) { return Number(BigInt(Math.trunc(a)) ^ BigInt(Math.trunc(b))); }
function __bnot(a) { return Number(~BigInt(Math.trunc(a))); }
function __trunc(v, bits) {
  if (bits >= 64) return v;
  const m = 2 ** bits;
  let x = Math.trunc(v) % m;
  if (x < 0) x += m;
  return x;
}
function __sext(v, bits) {
  if (bits >= 64) return v;
  const x = __trunc(v, bits);
  return x >= 2 ** (bits - 1) ? x - 2 ** bits : x;
}
function __load(ptr, ty) {
  switch (ty) {
    case "i1": case "i8": return __dv.getInt8(ptr);
    case "u8": return __dv.getUint8(ptr);
    case "i16": return __dv.getInt16(ptr, true);
    case "u16": return __dv.getUint16(ptr, true);
    case "i32": return __dv.getInt32(ptr, true);
    case "u32": return __dv.getUint32(ptr, true);
    case "i64": return Number(__dv.getBigInt64(ptr, true));
    case "u64": case "ptr": return Number(__dv.getBigUint64(ptr, true));
    case "f32": return __dv.getFloat32(ptr, true);
    case "f64": return __dv.getFloat64(ptr, true);
    default: throw new Error("sa-js: load of unsupported type " + ty);
  }
}
function __store(ptr, ty, v) {
  switch (ty) {
    case "i1": case "i8": case "u8": __dv.setUint8(ptr, v); return;
    case "i16": case "u16": __dv.setUint16(ptr, v, true); return;
    case "i32": case "u32": __dv.setUint32(ptr, v, true); return;
    case "i64": __dv.setBigInt64(ptr, BigInt(Math.trunc(v)), true); return;
    case "u64": case "ptr": __dv.setBigUint64(ptr, BigInt(Math.trunc(__u(v))), true); return;
    case "f32": __dv.setFloat32(ptr, v, true); return;
    case "f64": __dv.setFloat64(ptr, v, true); return;
    default: throw new Error("sa-js: store of unsupported type " + ty);
  }
}
const __alloc_sizes = new Map();
const __alloc0 = __alloc;
__alloc = function (n) { const p = __alloc0(n); __alloc_sizes.set(p, Math.max(8, (Math.trunc(n) + 7) & ~7)); return p; };
function __malloc(n) {
  if (n < 0) __panic(107, "malloc size negative");
  const p = __alloc(Math.max(1, n));
  __mem.fill(0, p, p + Math.max(0, Math.trunc(n)));
  return p;
}
function __realloc(ptr, n) {
  if (n < 0) __panic(1704, "realloc size negative");
  const p = __malloc(Math.max(1, n));
  if (ptr) {
    const old = __alloc_sizes.get(ptr) || 0;
    __mem.copyWithin(p, ptr, ptr + Math.min(old, Math.trunc(n)));
  }
  return p;
}
function __memcmp(a, b, n) {
  for (let i = 0; i < n; i++) { const d = __mem[a + i] - __mem[b + i]; if (d) return d; }
  return 0;
}
function __strlen(ptr) { let n = 0; while (__mem[ptr + n]) n++; return n; }
function __checked(op, a, b) {
  const x = BigInt(Math.trunc(a)), y = BigInt(Math.trunc(b));
  const r = op === 0 ? x + y : op === 1 ? x - y : x * y;
  if (r > 9223372036854775807n || r < -9223372036854775808n)
    __panic(9001, "arithmetic overflow");
  return Number(r);
}
function __frexp(x, expPtr) {
  if (x === 0 || !Number.isFinite(x)) { __store(expPtr, "i32", 0); return x; }
  let e = Math.floor(Math.log2(Math.abs(x))) + 1;
  let m = x / 2 ** e;
  while (Math.abs(m) >= 1) { m /= 2; e++; }
  while (Math.abs(m) < 0.5) { m *= 2; e--; }
  __store(expPtr, "i32", e);
  return m;
}
const __encoder = new TextEncoder();
const __fmt_buffers = new Map();
let __fmt_next = 1;
function __fmt_new(bytes) { const h = __fmt_next++; __fmt_buffers.set(h, bytes); return h; }
function __fmt_text(s) { return __fmt_new(__encoder.encode(s)); }
function __fmt_data(h) { const b = __fmt_buffers.get(h); return b ? __intern(b) : 0; }
function __fmt_len(h) { const b = __fmt_buffers.get(h); return b ? b.length : 0; }
function __fmt_free(h) { __fmt_buffers.delete(h); return 0; }
function __fmt_i64(v, base) {
  const x = BigInt(Math.trunc(v));
  if (base === 16) return BigInt.asUintN(64, x).toString(16);
  if (base === 8) return BigInt.asUintN(64, x).toString(8);
  return x.toString();
}
function __fmt_u64(v, base) {
  const x = BigInt.asUintN(64, BigInt(Math.trunc(v)));
  return base === 16 ? x.toString(16) : x.toString();
}
function __fmt_f64(v, prec) {
  if (Number.isNaN(v)) return "nan";
  if (v === Infinity) return "inf";
  if (v === -Infinity) return "-inf";
  return v.toFixed(Math.max(0, Math.min(100, Math.trunc(prec))));
}
function __fmt_f64_shortest(v) {
  if (Number.isNaN(v)) return "nan";
  if (v === Infinity) return "inf";
  if (v === -Infinity) return "-inf";
  const neg = Object.is(v, -0) || v < 0;
  const av = Math.abs(v);
  let etxt = av.toExponential(16);
  for (let ndig = 1; ndig <= 17; ndig++) {
    const t = av.toExponential(ndig - 1);
    if (Number(t) === av) { etxt = t; break; }
  }
  const [mant, expS] = etxt.split("e");
  const exp10 = parseInt(expS, 10);
  let digits = mant.replace(".", "");
  while (digits.length > 1 && digits.endsWith("0")) digits = digits.slice(0, -1);
  const n = digits.length;
  let body;
  if (exp10 < -4 || exp10 >= 16) {
    const frac = n > 1 ? "." + digits.slice(1) : "";
    const esign = exp10 < 0 ? "-" : "+";
    const eabs = Math.abs(exp10);
    body = digits[0] + frac + "e" + esign + (eabs < 10 ? "0" + eabs : "" + eabs);
  } else if (exp10 >= n - 1) {
    body = digits + "0".repeat(exp10 - (n - 1));
  } else if (exp10 >= 0) {
    body = digits.slice(0, exp10 + 1) + "." + digits.slice(exp10 + 1);
  } else {
    body = "0." + "0".repeat(-exp10 - 1) + digits;
  }
  if (!body.includes(".") && !body.includes("e")) body += ".0";
  return (neg ? "-" : "") + body;
}
function __fmt_into(bytes, out, cap, lenPtr) {
  __store(lenPtr, "u64", bytes.length);
  const n = Math.min(Math.trunc(cap), bytes.length);
  if (n > 0) __mem.set(bytes.subarray(0, n), out);
  return 0;
}
function __argv() {
  return (typeof process !== "undefined" && process.argv) ? process.argv.slice(1) : [];
}
function __sys_argv(idx) {
  const a = __argv();
  if (idx < 0 || idx >= a.length) return 0;
  return __intern(__encoder.encode(a[Math.trunc(idx)]));
}
|js}

type ctx = {
  m : module_;
  const_addr : (string, string) Hashtbl.t; (* const name -> JS expr *)
  text_addr : (string, string) Hashtbl.t;
  mutable text_count : int;
  out : Buffer.t;
}

let emit ctx s = Buffer.add_string ctx.out s

let value_js ctx = function
  | Reg "null" -> "0"
  | Reg r ->
      (match Hashtbl.find_opt ctx.const_addr r with
       | Some e -> e
       | None -> reg_name r)
  | Const_ref name ->
      (match Hashtbl.find_opt ctx.const_addr name with
       | Some e -> e
       | None -> raise (Emit_error ("build-js: unknown @const '" ^ name ^ "'")))
  | Imm n | Imm_u n -> Int64.to_string n
  | Float_lit f ->
      if Float.is_nan f then "NaN"
      else if Float.is_infinite f then (if f > 0.0 then "Infinity" else "-Infinity")
      else Printf.sprintf "%.17g" f
  | Text_lit s ->
      (match Hashtbl.find_opt ctx.text_addr s with
       | Some e -> e
       | None ->
           let name = Printf.sprintf "__text%d" ctx.text_count in
           ctx.text_count <- ctx.text_count + 1;
           Hashtbl.replace ctx.text_addr s name;
           name)

let need_b op = function
  | Some v -> v
  | None ->
      raise (Emit_error ("build-js: op " ^ op_kind_name op ^ " missing operand"))

let op_js ctx dst op a b c target_ty =
  let a = value_js ctx a in
  let b () = value_js ctx (need_b op b) in
  let bits =
    match target_ty with Some t -> prim_type_bits t | None -> 64
  in
  let trunc e =
    if bits >= 64 then e else Printf.sprintf "__trunc(%s, %d)" e bits
  in
  let expr =
    match op with
    | Op_add -> trunc (Printf.sprintf "(%s + %s)" a (b ()))
    | Op_sub -> trunc (Printf.sprintf "(%s - %s)" a (b ()))
    | Op_mul -> trunc (Printf.sprintf "(%s * %s)" a (b ()))
    | Op_sdiv | Op_div -> trunc (Printf.sprintf "__sdiv(%s, %s)" a (b ()))
    | Op_udiv -> trunc (Printf.sprintf "__udiv(%s, %s)" a (b ()))
    | Op_srem | Op_rem -> trunc (Printf.sprintf "__srem(%s, %s)" a (b ()))
    | Op_urem -> trunc (Printf.sprintf "__urem(%s, %s)" a (b ()))
    | Op_neg -> trunc (Printf.sprintf "(-%s)" a)
    | Op_and -> trunc (Printf.sprintf "__band(%s, %s)" a (b ()))
    | Op_or -> trunc (Printf.sprintf "__bor(%s, %s)" a (b ()))
    | Op_xor -> trunc (Printf.sprintf "__bxor(%s, %s)" a (b ()))
    | Op_not -> trunc (Printf.sprintf "__bnot(%s)" a)
    | Op_shl ->
        trunc (Printf.sprintf "(%s * 2 ** (%s & 63))" a (b ()))
    | Op_lshr ->
        Printf.sprintf "Math.floor(__u(%s) / 2 ** (%s & 63))" a (b ())
    | Op_ashr | Op_shr ->
        trunc (Printf.sprintf "Math.floor(%s / 2 ** (%s & 63))" a (b ()))
    | Op_eq -> Printf.sprintf "(%s === %s ? 1 : 0)" a (b ())
    | Op_ne -> Printf.sprintf "(%s !== %s ? 1 : 0)" a (b ())
    | Op_slt | Op_lt -> Printf.sprintf "(%s < %s ? 1 : 0)" a (b ())
    | Op_sle -> Printf.sprintf "(%s <= %s ? 1 : 0)" a (b ())
    | Op_sgt | Op_gt -> Printf.sprintf "(%s > %s ? 1 : 0)" a (b ())
    | Op_sge -> Printf.sprintf "(%s >= %s ? 1 : 0)" a (b ())
    | Op_ult -> Printf.sprintf "(__u(%s) < __u(%s) ? 1 : 0)" a (b ())
    | Op_ule -> Printf.sprintf "(__u(%s) <= __u(%s) ? 1 : 0)" a (b ())
    | Op_ugt -> Printf.sprintf "(__u(%s) > __u(%s) ? 1 : 0)" a (b ())
    | Op_uge -> Printf.sprintf "(__u(%s) >= __u(%s) ? 1 : 0)" a (b ())
    | Op_fadd -> Printf.sprintf "(%s + %s)" a (b ())
    | Op_fsub -> Printf.sprintf "(%s - %s)" a (b ())
    | Op_fmul -> Printf.sprintf "(%s * %s)" a (b ())
    | Op_fdiv -> Printf.sprintf "(%s / %s)" a (b ())
    | Op_fneg -> Printf.sprintf "(-%s)" a
    | Op_fcmp_eq -> Printf.sprintf "(%s === %s ? 1 : 0)" a (b ())
    | Op_fcmp_ne -> Printf.sprintf "(%s !== %s ? 1 : 0)" a (b ())
    | Op_fcmp_lt -> Printf.sprintf "(%s < %s ? 1 : 0)" a (b ())
    | Op_fcmp_le -> Printf.sprintf "(%s <= %s ? 1 : 0)" a (b ())
    | Op_fcmp_gt -> Printf.sprintf "(%s > %s ? 1 : 0)" a (b ())
    | Op_fcmp_ge -> Printf.sprintf "(%s >= %s ? 1 : 0)" a (b ())
    | Op_trunc ->
        let signed =
          match target_ty with
          | Some (I1 | I8 | I16 | I32 | I64) -> true
          | _ -> false
        in
        if signed then Printf.sprintf "__sext(%s, %d)" a bits
        else Printf.sprintf "__trunc(%s, %d)" a bits
    | Op_zext -> a
    | Op_sext -> Printf.sprintf "__sext(%s, %d)" a bits
    | Op_fptosi -> trunc (Printf.sprintf "Math.trunc(%s)" a)
    | Op_sitofp | Op_uitofp | Op_fpext -> a
    | Op_fptrunc ->
        if target_ty = Some F32 then Printf.sprintf "Math.fround(%s)" a else a
    | Op_bitcast -> a
    | Op_ctsel ->
        let cond = a and x = b () in
        let y = value_js ctx (need_b op c) in
        Printf.sprintf "(%s ? %s : %s)" cond x y
    | Op_add_v128 | Op_sub_v128 | Op_mul_v128 | Op_shuffle_v128
    | Op_extract_lane | Op_insert_lane | Op_ctsel_mask ->
        raise
          (Emit_error
             ("build-js: unsupported op " ^ op_kind_name op
              ^ " (SIMD not in the js first segment)"))
  in
  Printf.sprintf "%s = %s;" (reg_name dst) expr

let unsupported body =
  raise
    (Emit_error
       ("build-js: unsupported instruction "
        ^ inst_kind_name (kind_tag body)
        ^ " (not in the js first segment)"))

let call_js ctx dst func args =
  let argv = List.map (fun a -> value_js ctx a.aval) args in
  let arg i =
    match List.nth_opt argv i with
    | Some v -> v
    | None ->
        raise (Emit_error ("build-js: call to " ^ func ^ " missing argument"))
  in
  let assign e =
    match dst with
    | Some d -> Printf.sprintf "%s = %s;" (reg_name d) e
    | None -> e ^ ";"
  in
  match find_sig ctx.m func with
  | Some s when has_body s ->
      assign (Printf.sprintf "%s(%s)" (fn_name func) (String.concat ", " argv))
  | _ ->
      (match func with
       | "sa_print_bytes" | "sys_print" ->
           Printf.sprintf "__print(%s, %s);" (arg 0) (arg 1)
       | "sa_std_println" ->
           Printf.sprintf "__print(%s, %s); __print(%s, 1); %s"
             (arg 0) (arg 1)
             (value_js ctx (Text_lit "\n"))
             (assign "0")
       | "sys_exit" | "sa_sys_exit" ->
           Printf.sprintf "__exit(%s);" (arg 0)
       | "sys_argc" -> assign "__argv().length"
       | "sys_argv" -> assign (Printf.sprintf "__sys_argv(%s)" (arg 0))
       | "sa_math_floor" -> assign (Printf.sprintf "Math.floor(%s)" (arg 0))
       | "sa_math_ceil" -> assign (Printf.sprintf "Math.ceil(%s)" (arg 0))
       | "sa_math_sqrt" -> assign (Printf.sprintf "Math.sqrt(%s)" (arg 0))
       | "sa_math_sin" -> assign (Printf.sprintf "Math.sin(%s)" (arg 0))
       | "sa_math_cos" -> assign (Printf.sprintf "Math.cos(%s)" (arg 0))
       | "sa_math_tan" -> assign (Printf.sprintf "Math.tan(%s)" (arg 0))
       | "sa_math_asin" -> assign (Printf.sprintf "Math.asin(%s)" (arg 0))
       | "sa_math_acos" -> assign (Printf.sprintf "Math.acos(%s)" (arg 0))
       | "sa_math_atan" -> assign (Printf.sprintf "Math.atan(%s)" (arg 0))
       | "sa_math_atan2" ->
           assign (Printf.sprintf "Math.atan2(%s, %s)" (arg 0) (arg 1))
       | "sa_math_hypot" ->
           assign
             (Printf.sprintf "Math.sqrt(%s * %s + %s * %s)" (arg 0) (arg 0)
                (arg 1) (arg 1))
       | "sa_math_sinh" -> assign (Printf.sprintf "Math.sinh(%s)" (arg 0))
       | "sa_math_cosh" -> assign (Printf.sprintf "Math.cosh(%s)" (arg 0))
       | "sa_math_tanh" -> assign (Printf.sprintf "Math.tanh(%s)" (arg 0))
       | "sa_math_exp" -> assign (Printf.sprintf "Math.exp(%s)" (arg 0))
       | "sa_math_log" -> assign (Printf.sprintf "Math.log(%s)" (arg 0))
       | "sa_math_log10" -> assign (Printf.sprintf "Math.log10(%s)" (arg 0))
       | "sa_math_log2" ->
           assign (Printf.sprintf "(Math.log(%s) / Math.log(2))" (arg 0))
       | "sa_math_expm1" -> assign (Printf.sprintf "Math.expm1(%s)" (arg 0))
       | "sa_math_log1p" -> assign (Printf.sprintf "Math.log1p(%s)" (arg 0))
       | "sa_math_pow" ->
           assign (Printf.sprintf "Math.pow(%s, %s)" (arg 0) (arg 1))
       | "sa_math_frexp" ->
           assign (Printf.sprintf "__frexp(%s, %s)" (arg 0) (arg 1))
       | "sa_math_random" -> assign "Math.random()"
       | "sa_num_add_checked" ->
           assign (Printf.sprintf "__checked(0, %s, %s)" (arg 0) (arg 1))
       | "sa_num_sub_checked" ->
           assign (Printf.sprintf "__checked(1, %s, %s)" (arg 0) (arg 1))
       | "sa_num_mul_checked" ->
           assign (Printf.sprintf "__checked(2, %s, %s)" (arg 0) (arg 1))
       | "malloc" -> assign (Printf.sprintf "__malloc(%s)" (arg 0))
       | "free" | "sa_mem_free" -> assign "0"
       | "realloc" | "sa_mem_realloc" ->
           assign (Printf.sprintf "__realloc(%s, %s)" (arg 0) (arg 1))
       | "memcpy" | "memmove" ->
           assign
             (Printf.sprintf
                "(__mem.copyWithin(%s, %s, %s + %s), %s)" (arg 0) (arg 1)
                (arg 1) (arg 2) (arg 0))
       | "sa_mem_copy" | "sa_mem_copy_nonoverlapping" ->
           Printf.sprintf "__mem.copyWithin(%s, %s, %s + %s); %s" (arg 0)
             (arg 1) (arg 1) (arg 2) (assign "0")
       | "memset" ->
           assign
             (Printf.sprintf "(__mem.fill(%s, %s, %s + %s), %s)" (arg 1)
                (arg 0) (arg 0) (arg 2) (arg 0))
       | "memcmp" ->
           assign
             (Printf.sprintf "__memcmp(%s, %s, %s)" (arg 0) (arg 1) (arg 2))
       | "strlen" -> assign (Printf.sprintf "__strlen(%s)" (arg 0))
       | "sa_fmt_i64" ->
           let base = if List.length argv > 1 then arg 1 else "10" in
           assign
             (Printf.sprintf "__fmt_text(__fmt_i64(%s, %s))" (arg 0) base)
       | "sa_fmt_u64" ->
           let base = if List.length argv > 1 then arg 1 else "10" in
           assign
             (Printf.sprintf "__fmt_text(__fmt_u64(%s, %s))" (arg 0) base)
       | "sa_fmt_f64" ->
           let prec = if List.length argv > 1 then arg 1 else "6" in
           assign
             (Printf.sprintf "__fmt_text(__fmt_f64(%s, %s))" (arg 0) prec)
       | "sa_fmt_f64_shortest" ->
           assign
             (Printf.sprintf "__fmt_text(__fmt_f64_shortest(%s))" (arg 0))
       | "sa_fmt_bool" ->
           assign
             (Printf.sprintf "__fmt_text(%s ? \"true\" : \"false\")"
                (arg 0))
       | "sa_fmt_bytes" ->
           assign
             (Printf.sprintf "__fmt_new(__mem.slice(%s, %s + %s))" (arg 0)
                (arg 0) (arg 1))
       | "sa_fmt_buffer_data" ->
           assign (Printf.sprintf "__fmt_data(%s)" (arg 0))
       | "sa_fmt_buffer_len" ->
           assign (Printf.sprintf "__fmt_len(%s)" (arg 0))
       | "sa_fmt_buffer_free" ->
           assign (Printf.sprintf "__fmt_free(%s)" (arg 0))
       | "sa_fmt_i64_into" ->
           assign
             (Printf.sprintf
                "__fmt_into(__encoder.encode(__fmt_i64(%s, %s)), %s, %s, %s)"
                (arg 0) (arg 1) (arg 2) (arg 3) (arg 4))
       | "sa_fmt_u64_into" ->
           assign
             (Printf.sprintf
                "__fmt_into(__encoder.encode(__fmt_u64(%s, %s)), %s, %s, %s)"
                (arg 0) (arg 1) (arg 2) (arg 3) (arg 4))
       | "sa_fmt_f64_into" ->
           assign
             (Printf.sprintf
                "__fmt_into(__encoder.encode(__fmt_f64(%s, %s)), %s, %s, %s)"
                (arg 0) (arg 1) (arg 2) (arg 3) (arg 4))
       | "sa_fmt_f64_shortest_into" ->
           assign
             (Printf.sprintf
                "__fmt_into(__encoder.encode(__fmt_f64_shortest(%s)), %s, %s, %s)"
                (arg 0) (arg 1) (arg 2) (arg 3))
       | "sa_fmt_bool_into" ->
           assign
             (Printf.sprintf
                "__fmt_into(__encoder.encode(%s ? \"true\" : \"false\"), %s, %s, %s)"
                (arg 0) (arg 1) (arg 2) (arg 3))
       | "sa_fmt_bytes_into" ->
           assign
             (Printf.sprintf
                "__fmt_into(__mem.slice(%s, %s + %s), %s, %s, %s)" (arg 0)
                (arg 0) (arg 1) (arg 2) (arg 3) (arg 4))
       | other ->
           Printf.sprintf
             "throw new Error(%s);"
             (js_string
                ("sa-js: unsupported extern '" ^ other
                 ^ "' (js provides print/exit/argv, sa_math_*, sa_fmt_*, \
                    sa_mem_*, malloc/memcpy family, sa_num_*_checked)")))

(* One instruction -> JS statement(s).  [jump] maps a label to the
   block index assignment; terminators return [true]. *)
let inst_js ctx jump body =
  match body with
  | Label _ -> ("", false)
  | Alloc { dst; size; stack = _ } ->
      (Printf.sprintf "%s = __alloc(%s);" (reg_name dst) (value_js ctx size),
       false)
  | Load { dst; base; offset; ty; is_take = _ } ->
      (Printf.sprintf "%s = __load(%s + %Ld, %s);"
         (reg_name dst) (reg_name base) offset
         (js_string (prim_type_name ty)),
       false)
  | Store { base; offset; value; ty } ->
      let ty = match ty with Some t -> t | None -> I64 in
      (Printf.sprintf "__store(%s + %Ld, %s, %s);"
         (reg_name base) offset (js_string (prim_type_name ty))
         (value_js ctx value),
       false)
  | Borrow { dst; src; mut = _ } ->
      (Printf.sprintf "%s = %s;" (reg_name dst) (reg_name src), false)
  | Move_inst _ | Release _ | Transfer _ -> ("", false)
  | Assign { dst; src } ->
      (Printf.sprintf "%s = %s;" (reg_name dst) (value_js ctx src), false)
  | Op { dst; op; a; b; c; target_ty } ->
      (op_js ctx dst op a b c target_ty, false)
  | Ptr_add { dst; base; off } ->
      (Printf.sprintf "%s = %s + %s;"
         (reg_name dst) (reg_name base) (value_js ctx off),
       false)
  | Jmp label -> (jump label, true)
  | Br { cond; then_label; else_label } ->
      (Printf.sprintf "if (%s) { %s } else { %s }"
         (reg_name cond) (jump then_label) (jump else_label),
       true)
  | Br_null { reg; null_label; notnull_label } ->
      (Printf.sprintf "if (!%s) { %s } else { %s }"
         (reg_name reg) (jump null_label) (jump notnull_label),
       true)
  | Call { dst; func; args } -> (call_js ctx dst func args, false)
  | Call_indirect { dst; fn; args; carried_sig = _ } ->
      (* Function values are 1-based indices into [__fns] (0 = null),
         the same values vtable consts store in their slots. *)
      let argv =
        String.concat ", " (List.map (fun a -> value_js ctx a.aval) args)
      in
      let call =
        Printf.sprintf "__call_indirect(%s, [%s])" (value_js ctx fn) argv
      in
      (match dst with
       | Some d -> (Printf.sprintf "%s = %s;" (reg_name d) call, false)
       | None -> (call ^ ";", false))
  | Try_op _ | Try_bare _ -> unsupported body
  | Early_return -> ("return 1;", true)
  | Panic code ->
      (Printf.sprintf "__panic(%s);" (value_js ctx code), true)
  | Panic_msg { code; msg; len } ->
      (match (msg, len) with
       | Some mv, Some lv ->
           (Printf.sprintf
              "__panic(%s, __decoder.decode(__mem.subarray(%s, %s + %s)));"
              (value_js ctx code) (value_js ctx mv) (value_js ctx mv)
              (value_js ctx lv),
            true)
       | _ -> (Printf.sprintf "__panic(%s);" (value_js ctx code), true))
  | Return None -> ("return 0;", true)
  | Return (Some v) ->
      (Printf.sprintf "return %s;" (value_js ctx v), true)
  | Raw_cast { dst; src } | Assume_safe { dst; src }
  | Assume_borrow { dst; src; mut = _ } ->
      (Printf.sprintf "%s = %s;" (reg_name dst) (reg_name src), false)
  | Memcpy { dst; src; n } | Memmove { dst; src; n } ->
      (Printf.sprintf "__mem.copyWithin(%s, %s, %s + %s);"
         (value_js ctx dst) (value_js ctx src) (value_js ctx src)
         (value_js ctx n),
       false)
  | Memset { dst; val_byte; n } ->
      (Printf.sprintf "__mem.fill(%s, %s, %s + %s);"
         (value_js ctx val_byte) (value_js ctx dst) (value_js ctx dst)
         (value_js ctx n),
       false)
  | Atomic_load _ | Atomic_store _ | Cmpxchg _ | Atomic_rmw _ | Fence _
  | Va_op _ | Rdtsc _ | Native _ ->
      unsupported body

let collect_regs sig_ insts =
  let seen = Hashtbl.create 64 in
  let acc = ref [] in
  let add r =
    if r <> "null" && not (Hashtbl.mem seen r) then begin
      Hashtbl.replace seen r ();
      acc := r :: !acc
    end
  in
  List.iter (fun p -> add p.pname) sig_.params;
  Array.iter
    (fun inst ->
      match inst.body with
      | Alloc { dst; _ } | Load { dst; _ } | Borrow { dst; _ }
      | Assign { dst; _ } | Op { dst; _ } | Ptr_add { dst; _ }
      | Raw_cast { dst; _ } | Assume_safe { dst; _ }
      | Assume_borrow { dst; _ } ->
          add dst
      | Call { dst = Some dst; _ } -> add dst
      | Call_indirect { dst = Some dst; _ } -> add dst
      | _ -> ())
    insts;
  List.rev !acc

let emit_function ctx sig_ =
  let lo, hi = func_range ctx.m sig_ in
  let insts = Array.sub ctx.m.insts lo (hi - lo) in
  (* Split into label blocks; block 0 is the entry fallthrough. *)
  let blocks = ref [ [] ] in
  let label_block = Hashtbl.create 16 in
  Array.iter
    (fun inst ->
      match inst.body with
      | Label name ->
          blocks := [] :: !blocks;
          Hashtbl.replace label_block name (List.length !blocks - 1)
      | _ ->
          (match !blocks with
           | cur :: rest -> blocks := (inst :: cur) :: rest
           | [] -> ()))
    insts;
  let blocks =
    Array.of_list (List.rev_map List.rev !blocks)
  in
  (* Label indices were counted from the end while building; rebuild
     them against the final order by rescanning. *)
  Hashtbl.clear label_block;
  let bi = ref 0 in
  Array.iter
    (fun inst ->
      match inst.body with
      | Label name ->
          incr bi;
          Hashtbl.replace label_block name !bi
      | _ -> ())
    insts;
  let jump label =
    match Hashtbl.find_opt label_block label with
    | Some i -> Printf.sprintf "__pc = %d; break;" i
    | None ->
        raise
          (Emit_error
             ("build-js: jump to unknown label '" ^ label ^ "' in @"
              ^ sig_.fname))
  in
  let params =
    List.map (fun p -> reg_name p.pname) sig_.params
  in
  let regs =
    collect_regs sig_ insts
    |> List.filter (fun r ->
           not (List.exists (fun p -> p.pname = r) sig_.params))
  in
  emit ctx
    (Printf.sprintf "function %s(%s) {\n" (fn_name sig_.fname)
       (String.concat ", " params));
  if regs <> [] then
    emit ctx
      ("  let "
       ^ String.concat ", " (List.map (fun r -> reg_name r ^ " = 0") regs)
       ^ ";\n");
  emit ctx "  let __pc = 0;\n  for (;;) {\n    switch (__pc) {\n";
  Array.iteri
    (fun i block ->
      emit ctx (Printf.sprintf "      case %d: {\n" i);
      let terminated = ref false in
      List.iter
        (fun inst ->
          if not !terminated then begin
            let stmt, term = inst_js ctx jump inst.body in
            if stmt <> "" then emit ctx ("        " ^ stmt ^ "\n");
            if term then terminated := true
          end)
        block;
      if not !terminated then
        emit ctx (Printf.sprintf "        __pc = %d; break;\n" (i + 1));
      emit ctx "      }\n")
    blocks;
  emit ctx
    "      default: throw new Error(\"sa-js: bad pc \" + __pc);\n    }\n  }\n}\n"

let bytes_js s =
  let parts =
    List.init (String.length s) (fun i -> string_of_int (Char.code s.[i]))
  in
  "[" ^ String.concat "," parts ^ "]"

let emit_js m ~format =
  let ctx =
    {
      m;
      const_addr = Hashtbl.create 32;
      text_addr = Hashtbl.create 32;
      text_count = 0;
      out = Buffer.create 8192;
    }
  in
  (* Pre-scan text literals so their interned addresses exist before
     any function body references them. *)
  Array.iter
    (fun inst ->
      let scan_value = function
        | Text_lit s -> ignore (value_js ctx (Text_lit s))
        | _ -> ()
      in
      match inst.body with
      | Assign { src; _ } -> scan_value src
      | Op { a; b; c; _ } ->
          scan_value a;
          Option.iter scan_value b;
          Option.iter scan_value c
      | Call { args; _ } -> List.iter (fun a -> scan_value a.aval) args
      | Return (Some v) -> scan_value v
      | Store { value; _ } -> scan_value value
      | _ -> ())
    m.insts;
  ignore (value_js ctx (Text_lit "\n"));
  emit ctx
    "// Generated by ocaml-sci `sa build-js` (js backend, sunny-js).\n\
     // Values are JS numbers (i64/u64 exact to 2^53); pointers are\n\
     // offsets into a 16 MiB linear memory.\n\"use strict\";\n";
  emit ctx runtime;
  List.iter
    (fun c ->
      let name = "__const_" ^ sanitize c.cname in
      Hashtbl.replace ctx.const_addr c.cname name;
      if c.ckind = VTable then
        (* Slots hold function indices; filled after [__fns] exists. *)
        emit ctx (Printf.sprintf "let %s = 0;\n" name)
      else
        match c.crepeat_count with
        | Some n ->
            let rb = match c.crepeat_byte with Some b -> b | None -> 0 in
            emit ctx
              (Printf.sprintf
                 "const %s = (() => { const p = __alloc(%d); \
                  __mem.fill(%d, p, p + %d); __mem.set(new Uint8Array(%s), p); \
                  return p; })();\n"
                 name (String.length c.cbytes + n) rb
                 (String.length c.cbytes + n) (bytes_js c.cbytes))
        | None ->
            emit ctx
              (Printf.sprintf "const %s = __intern(new Uint8Array(%s));\n"
                 name (bytes_js c.cbytes)))
    m.consts;
  Hashtbl.iter
    (fun s name ->
      emit ctx
        (Printf.sprintf
           "const %s = __intern(new TextEncoder().encode(%s));\n" name
           (js_string s)))
    ctx.text_addr;
  let bodies = List.filter has_body m.sigs in
  List.iter (emit_function ctx) bodies;
  emit ctx
    ("__fns = ["
     ^ String.concat ", " (List.map (fun s -> fn_name s.fname) bodies)
     ^ "];\n");
  List.iter
    (fun c ->
      if c.ckind = VTable then begin
        let name = "__const_" ^ sanitize c.cname in
        emit ctx
          (Printf.sprintf "%s = __alloc(%d);\n" name
             (8 * max 1 (List.length c.vtable_slots)));
        List.iteri
          (fun idx (_slot, fname) ->
            let fn_idx =
              let rec find i = function
                | [] ->
                    raise
                      (Emit_error
                         ("build-js: vtable slot names unknown function @"
                          ^ fname))
                | s :: _ when s.fname = fname -> i + 1
                | _ :: rest -> find (i + 1) rest
              in
              find 0 bodies
            in
            emit ctx
              (Printf.sprintf "__store(%s + %d, \"ptr\", %d);\n" name
                 (8 * idx) fn_idx))
          c.vtable_slots
      end)
    m.consts;
  let has_main =
    List.exists (fun s -> s.fname = "main" && has_body s) m.sigs
  in
  (match format with
   | `Esm ->
       List.iter
         (fun s ->
           if s.fkind = Exported || s.fname = "main" then
             emit ctx
               (Printf.sprintf "export { %s as %s };\n" (fn_name s.fname)
                  (sanitize s.fname)))
         bodies
   | `Cjs ->
       emit ctx "module.exports = {";
       emit ctx
         (String.concat ", "
            (List.filter_map
               (fun s ->
                 if s.fkind = Exported || s.fname = "main" then
                   Some
                     (Printf.sprintf "%s: %s" (sanitize s.fname)
                        (fn_name s.fname))
                 else None)
               bodies));
       emit ctx "};\n");
  if has_main then
    (match format with
     | `Esm ->
         emit ctx
           "if (typeof process !== \"undefined\" && process.argv && \
            process.argv[1] && \
            import.meta.url.endsWith(process.argv[1].split(\"/\").pop())) {\n\
            \  __exit(f_main());\n}\n"
     | `Cjs ->
         emit ctx
           "if (typeof require !== \"undefined\" && typeof module !== \
            \"undefined\" && require.main === module) {\n\
            \  __exit(f_main());\n}\n");
  Buffer.contents ctx.out
