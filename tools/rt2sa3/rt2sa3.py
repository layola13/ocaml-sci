#!/usr/bin/env python3
"""rt -> sa3 transpiler v1 (xiaomao, 2027-01-02).

Target surface is BEAR's sa3 expander (tools/sa3, sa3=4de2a0a):
SA2 sugar + default-immutable let / let mut, expands to plain SA,
zero new semantics, SA itself untouched.

v1 supported Rattle subset (integer scalar core):
  fn name(p: i64, ...) -> i64 { ... }   (also i32/u32/u64/usize/bool)
  let [mut] x [: ty] = expr;   const K: ty = expr;
  x = expr;  x +=/-=/*= expr;  return [expr];  tail expression
  if expr { } else if expr { } else { }   while expr { }
  loop { } (statement; also let/assign/return/tail expression with
  break value), for [mut] i in a..b / a..=b (bounds evaluated once,
  continue increments first), break [expr]; continue;
  calls to defined fns; int/bool literals
  unary - ! ; binary + - * / % << >> & ^ | < <= > >= == !=
  short-circuit && || (batch2 fam1): true short-circuit lowering --
  rhs pre-statements (calls etc.) are emitted inside a conditional
  `if` block, never hoisted unconditionally; result normalised 0/1.
  if/while conditions may contain calls/&&/||: if hoists its pre
  once before the branch, while re-evaluates via `while 1` +
  cond-check break at the top of every iteration (continue jumps
  back to that check, so the condition is re-evaluated).

fam8 (rt-sa3 batch2): cast `e as T`, compound assign expansion,
if-expression. Casts: i64/usize/u64/isize identity, bool normalised
to 0/1, u8/u16/u32 truncation mask, i8/i16/i32 sign extension via
((e & mask) ^ sign) - sign (no shift, so SA shr semantics are not
guessed); f32/f64, pointer and reference casts are loud rejects.
Compound /= %= &= |= ^= <<= >>= expand to `x = x op (rhs)` here
(the sa3 expander only takes += -= *=), so the expander's
immutable check still fires on the plain assignment. If-expression
lowers statement-wise (let mut tmp + if/else assigning tmp, arm
calls hoisted inside their branch) instead of sa3 ternary, which
only works as a whole assignment RHS and cannot hold arm
statements or conditionally-executed arm calls.

batch2 fam3 (enum, no payload):
  enum Color { Red, Green = 5, Blue }   (explicit/auto-inc, top level,
    hoisted before fns in sa3 output; use-before-decl in source is ok)
  Color::Green qualified and bare Green (known variant only);
  enum name as param/return/let/const type annotation (sa3 -> i64);
  comparisons etc. via the ordinary binary operators.
  Payload variants, unknown enum/variant, nested enum, duplicate
  variant names across enums (sa3 bare-variant const table limit)
  are loud named rejects. A let/const/param named like a variant
  shadows it (Rust rule) and is alpha-renamed in sa3 output, since
  sa3 puts bare variants in its global const table.

batch2 fam2 struct (2027-01-02): top-level struct decl with scalar
(i64-class) fields, struct literal (shorthand, any field order;
missing/unknown/duplicate field loud), field read hoisted into any
expression, field write / compound field write lowered (sa3 only
takes whole-RHS read and simple-operand write; compound field write
would pass through sa3 verbatim as invalid SA). let mut vs immutable
field mutation is caught by the sa3 layer (ImmutableAssign), not
here. Nested struct fields (sa3 field read not released:
StructFieldTypeNotReleased), struct param/return (sa3 does not
register the receiver), struct copy (sa3 copy aliases the stack
struct, not Rust move/Copy), tuple/unit/empty struct, struct
update syntax, methods: loud named rejects, see REJECTS.md.

Batch2 fam4 (match, no payload):
  match expr { pat => expr, pat => { stmts [tail] } ... }
  as statement, as expression (let x = match ..; / return / arg /
  tail), nested. Patterns: int / negative int / true / false /
  const name / Enum::Variant (emitted Enum.Variant for the sa3
  expander; resolves once an enum decl exists) / _ / binding
  [mut] x (lowercase; uppercase bare name = const/variant case) /
  or-pattern a | b (arm body duplicated per alternative).
  Catch-all (_ or binding) must be the last arm; a match must be
  exhaustive (catch-all, or true+false) -- no silent miss value.
  sa3 match has no fallthrough and its `break` exits the match,
  not an enclosing loop, so a rt break through a match to a loop
  is lowered with a flag set in the arm + break-out-of-match +
  a flag check after the match that breaks (or propagates
  through outer matches). Break with no enclosing loop rejects.
  Guard / range / payload / destructure / tuple / slice / ref /
  @ patterns are loud named rejects (MatchGuardUnsupported etc).

batch3 (2027-01-02): surface (pub/pub(crate), type alias to
scalar/enum/struct, use of a name defined in this file,
#[allow/inline/cold/must_use], top-level const); char/byte
literals as codepoints, hex/binary/octal and suffixed integer
literals; tuple flatten (let/destructure/copy/t.0 read+write,
param/return loud); fixed array flatten (literal/copy/index
read+write const+variable with div-by-zero OOB trap, .len(),
destructure, for x in arr/[..]); impl methods (associated fn,
&self read-copy, mut self/value self local field copies;
&mut self and &self field write loud); generic scalar fn
monomorphisation (one i64-word instance, turbofish validated
then erased, bounds/const generics loud).

batch4 (2027-01-02): enum payload variants (tuple/struct fields,
flattened tag+payload slots), Option/Result builtins (Some/None/
Ok/Err, match, is_some/is_none/is_ok/is_err/unwrap/unwrap_or),
struct parameters (field-wise flattened params, reconstructed
by-value in the callee) and struct copy, closures (let-bound,
scalar captures copied at definition into a generated fn,
closure-parameter fns specialised per closure). `?` stays loud.

batch5 fam-ret (2027-01-02): aggregate fn return flattening for
struct / payload enum / Option / Result / tuple / array (free
fn, impl method, generic instance, closure-param specialisation
and annotated closure). Mechanism: a hidden trailing out-ptr
parameter; the caller stack_allocs a fresh (n-1)*8 buffer per
call (recursion/nesting safe), the callee stores slots[1:] to
out+0, out+8, ... and returns slot0 in the ordinary SA return
word (1-slot aggregates need no buffer/out param). Aggregate-
return calls are eaten in let / assign / return / tail / arg
(and destructure / match-scrutinee / discard) contexts; in
scalar contexts they materialise a temp aggregate so postfix
field/index/method reads work, and any other scalar use is a
loud named reject. Closure return (a closure as the returned
value) stays loud.

batch5 fam-try (2027-01-02, merged onto the fam-ret mechanism
above): `?` propagation for Option/Result. There is ONE
return ABI -- the fam-ret flattened shape (slot0 = tag in the
return word, payload slot through the hidden trailing out
ptr) -- for struct / payload enum / Option / Result / tuple /
array alike. `o?` / `r?` / `f()?` / `Some(v)?` / `(o)?` inside
a fn (or annotated closure) returning the same Option/Result
yields the payload slot; the wrong tag early-returns None
(payload slot zeroed) / Err(e) (error slot propagated):
store out+0, return the bad tag. `?` in a scalar-return fn
stays TryUnsupported; Option-vs-Result, scalar, or custom
payload-enum operands are TryTypeMismatch; scalar/bare return
in an Option/Result fn (PayloadTypeMismatch /
PayloadReturnUnsupported), return of the other builtin, and
main returning Option/Result are loud.

batch5 fam-string (2027-01-02, merged onto fam-ret): String/
&str/byte-string as a flat fixed-cap value: 33 i64 slots (len
+ 32 byte slots, cap 32 bytes), i.e. one more aggregate kind
("string", kind) in the fam-ret flattening. Literals (incl.
raw/byte, UTF-8 bytes), String::from/new, to_string/to_owned/
clone, let/copy/assign, parameter (33 slots in), return via
the SAME fam-ret ABI as every aggregate (len slot0 in the
return word, byte slots[1:] through the hidden trailing
out-ptr into the caller's stack_alloc buffer; no string-only
out shape), len/is_empty,
==/!=, push (UTF-8 encode), push_str, clear, +=, String + &str,
for b in s.bytes(). Over-cap literal is a loud reject; runtime
push/push_str over cap traps (div-by-zero) before mutating --
never silent truncation. Flat copy semantics: &str is a copy,
no lifetime/borrow write-back; &mut String stays loud.

batch5 fam-vec (2027-01-02): Vec<i64> only, flattened to a fixed
cap of 16 element slots plus a len slot (17 i64 words, base_0=len,
base_1..base_16=elems; no heap). Vec::new / Vec::with_capacity(n)
(n<0 or n>16 traps) / vec![..] / vec![e; n]; let/copy/assign/
param by value (17 scalar slots, callee writes do not write
back); return via the SAME fam-ret agg ABI as every aggregate
(kind ("vec", "i64"), 17 slots: len slot0 in the return word,
elem slots[1:] through the hidden trailing out-ptr into the
caller's stack_alloc buffer; no vec-only out shape; plain free
fn only). push past cap, index at/past len (or negative), and
with_capacity past cap trap div-by-zero, never silently drop or
default. push/pop (Option<i64>)/len/is_empty/clear/contains/
capacity, index read/write/compound-write, for x in v (snapshot
copy). Other element types, Vec fields/payloads/captures, method
chains on a temporary Vec ctor/macro, impl/generic/closure/
main Vec return: loud.

batch5 fam-trait (2027-01-02): trait declarations (required
method signatures, default method bodies), `impl Trait for
Struct`, static dispatch `p.m()` reusing the impl-methods
registry (inherent method wins over a trait method of the same
name; two traits with the same method name make `p.m()`
ambiguous-loud, `Trait::m(p, ...)` resolves it). A default
method not overridden is generated per implementing struct, so
`self.required()` inside a default dispatches to that struct's
implementation; every default body is also checked once against
a synthetic dummy struct (dead check instance) so an overridden
or never-implemented default cannot hide errors, and field
access in a default is loud. Missing required method, extra
method, signature mismatch (self kind / param types / return,
`Self` = implementing struct), duplicate trait/impl/method:
loud named rejects. dyn Trait, generic/supertrait/where/impl
bounds, associated types/consts, generic traits/methods:
loud named rejects (no vtables, no bound monomorphisation).

Everything else is a LOUD named reject (Rt2Sa3Error, with line),
never silently dropped or approximated. See REJECTS.md registry:
borrow/ownership, Drop, exceptions, cap, defcache, monomorphisation
are NOT eaten by sa3; this transpiler either lowers them in later
batches or rejects them loudly here.
"""
import re, sys

class Rt2Sa3Error(Exception):
    def __init__(self, name, line, msg=""):
        super().__init__(f"{name} line {line}: {msg}")
        self.name, self.line = name, line

TYPES = {"i32": "i32", "i64": "i64", "u32": "i64", "u64": "i64",
         "usize": "i64", "isize": "i64", "bool": "i64",
         "u8": "i64", "u16": "i64", "i8": "i64", "i16": "i64",
         "char": "i64"}
# fam8 cast targets. Values are all carried in i64 words (TYPES).
CAST_IDENTITY = {"i64", "usize", "u64", "isize", "char"}
CAST_MASK = {"u8": 255, "u16": 65535, "u32": 4294967295}
CAST_SIGN = {"i8": (255, 128), "i16": (65535, 32768),
             "i32": (4294967295, 2147483648)}
CAST_FLOAT = {"f16", "f32", "f64", "f128"}
# compound ops the sa3 expander does not take: expand to x = x op (rhs)
COMPOUND_EXPAND = {"/=": "/", "%=": "%", "&=": "&", "|=": "|",
                   "^=": "^", "<<=": "<<", ">>=": ">>"}
COMPOUND_ALL = ("+=", "-=", "*=") + tuple(COMPOUND_EXPAND)
REJECT_KW = {
    "impl": "ImplUnsupported", "trait": "TraitUnsupported",
    "unsafe": "UnsafeUnsupported",
    "pub": "PubUnsupported", "use": "UseUnsupported",
    "mod": "ModUnsupported", "async": "AsyncUnsupported",
    "move": "MoveUnsupported", "ref": "RefUnsupported",
    "dyn": "DynUnsupported", "where": "WhereUnsupported",
    "type": "TypeAliasUnsupported", "static": "StaticUnsupported",
}
BINOPS = ["<<", ">>", "<=", ">=", "==", "!=", "+", "-", "*", "/",
          "%", "&", "^", "|", "<", ">"]
# names that may not be enum/variant/binding names in this subset
KEYWORDS = set(REJECT_KW) | set(TYPES) | {
    "fn", "let", "mut", "const", "if", "else", "while", "return",
    "break", "continue", "true", "false", "enum", "struct",
    "self", "Self"}
I64_MIN, I64_MAX = -(2 ** 63), 2 ** 63 - 1
# batch5 fam-string: flat fixed-cap string, len + byte slots
STR_CAP = 32
STR_SLOTS = STR_CAP + 1
# batch5 fam-vec: Vec<i64> fixed-cap flatten, len + elems
VEC_CAP = 16
VEC_SLOTS = VEC_CAP + 1

def lex(src):
    toks, i, line = [], 0, 1
    while i < len(src):
        c = src[i]
        if c == "\n":
            line += 1; i += 1; continue
        if c.isspace():
            i += 1; continue
        if src.startswith("//", i):
            while i < len(src) and src[i] != "\n": i += 1
            continue
        if src.startswith("/*", i):
            j = src.find("*/", i)
            if j < 0: raise Rt2Sa3Error("UnterminatedComment", line)
            line += src.count("\n", i, j); i = j + 2; continue
        if c == '"' or (c == "b" and (src[i+1:i+2] == '"' or
                (src[i+1:i+2] == "r" and src[i+2:i+3] in ('"', "#")))) or \
                (c == "r" and src[i+1:i+2] in ('"', "#")):
            # batch5: "..." / b"..." / r"..." / r#"..."# / br#"..."#
            # -> STR/BSTR token carrying exact bytes (UTF-8 for str).
            # Cap is checked where the value materialises.
            is_byte = c == "b"
            is_raw = c == "r" or src[i+1:i+2] == "r"
            j = i + (2 if is_byte and is_raw else 1 if c in "rb" else 0)
            if is_raw:
                hashes = 0
                while src[j:j+1] == "#":
                    hashes += 1; j += 1
                if src[j:j+1] != '"':
                    raise Rt2Sa3Error("BadStringLiteral", line, "raw")
                end = src.find('"' + "#" * hashes, j + 1)
                if end < 0:
                    raise Rt2Sa3Error("UnterminatedString", line)
                text = src[j+1:end]
                if is_byte and any(ord(ch) > 127 for ch in text):
                    raise Rt2Sa3Error("ByteStringNonAscii", line)
                toks.append(("BSTR" if is_byte else "STR",
                             text.encode("utf-8"), line))
                line += text.count("\n")
                i = end + 1 + hashes; continue
            j += 1  # opening quote
            out = bytearray()
            while True:
                if j >= len(src) or src[j] == "\n":
                    raise Rt2Sa3Error("UnterminatedString", line)
                ch = src[j]
                if ch == '"':
                    j += 1; break
                if ch == "\\":
                    esc = src[j+1:j+2]
                    simple = {"n": 10, "t": 9, "r": 13, "0": 0,
                              "\\": 92, '"': 34, "'": 39}
                    if esc in simple:
                        out.append(simple[esc]); j += 2; continue
                    if esc == "\n":  # continuation: skip ws
                        line += 1; j += 2
                        while j < len(src) and src[j] in " \t\r\n":
                            if src[j] == "\n": line += 1
                            j += 1
                        continue
                    if esc == "x":
                        m = re.match(r"[0-9A-Fa-f]{2}", src[j+2:])
                        if not m:
                            raise Rt2Sa3Error("BadStringLiteral",
                                              line, "\\x")
                        val = int(m.group(0), 16)
                        if not is_byte and val > 127:
                            raise Rt2Sa3Error(
                                "BadStringLiteral", line,
                                "\\x in str is ASCII only")
                        out.append(val); j += 4; continue
                    if esc == "u" and src[j+2:j+3] == "{" and                             not is_byte:
                        m = re.match(r"([0-9A-Fa-f_]+)\}", src[j+3:])
                        if not m:
                            raise Rt2Sa3Error("BadStringLiteral",
                                              line, "\\u")
                        cp = int(m.group(1).replace("_", ""), 16)
                        if cp > 0x10FFFF or 0xD800 <= cp <= 0xDFFF:
                            raise Rt2Sa3Error("BadStringLiteral",
                                              line, "\\u range")
                        out += chr(cp).encode("utf-8")
                        j += 3 + m.end(); continue
                    raise Rt2Sa3Error("BadStringLiteral", line, esc)
                if is_byte and ord(ch) > 127:
                    raise Rt2Sa3Error("ByteStringNonAscii", line)
                out += ch.encode("utf-8"); j += 1
            toks.append(("BSTR" if is_byte else "STR",
                         bytes(out), line))
            i = j; continue
        if c == "'" or (c == "b" and src[i+1:i+2] == "'"):
            # char 'a' / byte b'a' literal -> codepoint INT (batch3).
            # A lifetime ('a in a type) does not match the closing
            # quote shape and stays a loud reject.
            is_byte = c == "b"
            j = i + (2 if is_byte else 1)
            if j >= len(src):
                raise Rt2Sa3Error("CharOrLifetimeUnsupported", line)
            if src[j] == "\\":
                esc = src[j+1:j+2]
                simple = {"n": 10, "t": 9, "r": 13, "0": 0,
                          "\\": 92, "'": 39, '"': 34}
                if esc in simple:
                    val, j = simple[esc], j + 2
                elif esc == "x":
                    m = re.match(r"[0-9A-Fa-f]{1,2}", src[j+2:])
                    if not m:
                        raise Rt2Sa3Error("BadCharLiteral", line)
                    val, j = int(m.group(0), 16), j + 2 + m.end()
                elif esc == "u" and src[j+2:j+3] == "{":
                    m = re.match(r"([0-9A-Fa-f_]+)\}", src[j+3:])
                    if not m or is_byte:
                        raise Rt2Sa3Error("BadCharLiteral", line)
                    val = int(m.group(1).replace("_", ""), 16)
                    j = j + 3 + m.end()
                else:
                    raise Rt2Sa3Error("BadCharLiteral", line, esc)
            elif src[j] == "'":
                raise Rt2Sa3Error("CharOrLifetimeUnsupported", line)
            else:
                val, j = ord(src[j]), j + 1
            if src[j:j+1] != "'":
                raise Rt2Sa3Error("CharOrLifetimeUnsupported", line)
            if is_byte and val > 127:
                raise Rt2Sa3Error("ByteLiteralNonAscii", line, str(val))
            toks.append(("INT", str(val), line))
            i = j + 1; continue
        m = re.match(r"\d+\.\d+", src[i:])
        if m: raise Rt2Sa3Error("FloatUnsupported", line, m.group(0))
        m = re.match(r"0[xX]([0-9A-Fa-f_]+)|0[bB]([01_]+)|0[oO]([0-7_]+)",
                     src[i:])
        if m:
            digits = next(g for g in m.groups() if g is not None)
            base = 16 if m.group(1) else 2 if m.group(2) else 8
            val = int(digits.replace("_", ""), base)
            i += m.end()
            suf = re.match(r"(i8|i16|i32|i64|isize|u8|u16|u32|u64|usize)",
                           src[i:])
            if suf: i += suf.end()
            toks.append(("INT", str(val), line)); continue
        m = re.match(r"\d[\d_]*", src[i:])
        if m:
            i += m.end()
            suf = re.match(r"(i8|i16|i32|i64|isize|u8|u16|u32|u64|usize)",
                           src[i:])
            if suf: i += suf.end()
            toks.append(("INT", m.group(0).replace("_", ""), line))
            continue
        m = re.match(r"[A-Za-z_][A-Za-z0-9_]*", src[i:])
        if m:
            toks.append(("ID", m.group(0), line)); i += m.end(); continue
        three = src[i:i+3]
        if three in ("<<=", ">>=", "..="):
            toks.append((three, three, line)); i += 3; continue
        two = src[i:i+2]
        if two in ("->", "=>", "+=", "-=", "*=", "/=", "%=", "&=",
                   "|=", "^=", "&&", "||", "<<", ">>", "<=", ">=",
                   "==", "!=", "::", ".."):
            toks.append((two, two, line)); i += 2; continue
        if c in "(){}[];,.:=<>+-*/%&^|!?@#":
            toks.append((c, c, line)); i += 1; continue
        raise Rt2Sa3Error("BadChar", line, repr(c))
    toks.append(("EOF", "", line))
    return toks

class Parser:
    def __init__(self, toks):
        self.toks, self.i = toks, 0
        self.fns = {}          # name -> arity
        self.out = []
        self.tmp = 0
        self.sc_count = 0      # &&/|| seen (for const reject naming)
        self.enums = {}        # enum name -> {variant: int value}
        self.enum_order = []   # enum names in source decl order
        self.variant_of = {}   # variant name -> (enum name, int value)
        self.scopes = []       # [{binding name: emitted name}]
        self.all_ids = {t[1] for t in toks if t[0] == "ID"}
        self.rename_cache = {}
        self.structs = {}      # struct name -> [(field, sa3 type)]
        self.declared = set()  # struct names whose decl item was parsed
        self.decl_out = []     # sa3 struct decls, hoisted above fns
        self.env_stack = [{}]  # var -> struct name or None (scalar)
        self.temp_ty = {}      # hoisted literal temp -> struct name
        self.temp_given = {}   # literal temp -> {field: expr text}
        self.no_struct_lit = False  # inside if/while cond (block brace)
        self.consts = set()    # const names seen (pattern case vs binding)
        self.const_vals = {}   # const name -> int value when literal
        self.ctx = []          # ('loop',) | ('match', flag-or-None)
        self.arm_tail = None   # {result, has_value} in a match arm block
        self.match_count = 0
        self.block_kinds = []  # 'fn' | 'block'
        self.loops = []        # alias view: ctx loop-kind entries
        self.expired_for = set()
        self.binding_kinds = []  # [{name: plain|for_immut|for_mut}]
        # batch3 state
        self.aliases = {}      # type alias -> target type name
        self.tuples = {}       # agg base -> arity
        self.arrays = {}       # agg base -> length
        self.agg_mut = {}      # agg base -> bool
        self.methods = {}      # (struct, name) -> dict(mangled, arity, self_kind)
        self.generic_fns = {}  # name -> dict(params, index, arity)
        self.type_params = set()
        self.self_info = None  # (struct, self_kind, {field: param})
        self.mono_done = set()
        # batch4 state
        self.enum_payloads = {}  # enum -> {variant: (arity, fields|None)}
        self.payload_enums = set()  # enums with any payload variant
        self.builtins = {}     # "Option"/"Result" -> {variant:(tag,arity)}
        self.payloads = {}     # agg base -> (enum name, nslots)
        self.fn_sigs = {}      # fn name -> [param kind tuples]
        self.closure_defs = {} # emitted marker -> closure info dict
        self.closure_out = []  # generated closure fn lines
        self.closure_count = 0
        self.closure_stack = []  # active closure parse contexts
        self.closure_fns = {}  # fn with closure param -> dict(index,sig)
        self.closure_spec_done = {}  # (fn, closure mangled) -> mangled
        self.match_scrut = None  # (kind, enum, base) while parsing arms
        self.struct_bases = {}  # emitted struct base -> struct name
        self._pat_binds = []
        # batch5 merged fam-ret + fam-try state. ONE return
        # mechanism (fam-ret aggregate flattening); fam-try's
        # `?` reads the same context through cur_ret/cur_out,
        # kept in sync with the innermost ret_ctx_stack entry:
        # cur_ret is "Option"/"Result" iff that entry's kind is
        # ("payload", builtin), cur_out is its out-ptr name.
        self.fn_ret = {}       # free fn name -> agg kind or None
        self.ret_ctx_stack = []  # [{kind, out, name}] innermost last
        self.current_impl = None  # struct name for `Self` in ty()
        self.cur_ret = None    # "Option"/"Result" inside such a fn
        self.cur_out = None    # hidden out-ptr param name there
        self.paren_operand = 0  # inside (payload)? / (payload).m()
        self.agg_expr_depth = 0  # >0 inside agg_value_elems expr:
        # a materialised payload base may escape atom() there
        # (let/return/arg aggregate contexts), scalar contexts
        # keep atom()'s PayloadValueUnsupported reject
        self.strings = {}      # slot base -> "String"|"str"|"bytes"
        self.stop_at_bytes = False  # for-iterable .bytes() cut
        self.vecs = {}         # agg base -> cap (VEC_CAP)
        self.vec_builtin = True  # off if file defines Vec itself
        # batch5 fam-trait state
        self.traits = {}       # trait -> {methods, order, line}
        self.trait_impls = {}  # (trait, struct) -> {methods, line}
        self.cur_impl_struct = None  # struct of fn_item being parsed

    def peek(self, k=0):
        return self.toks[min(self.i + k, len(self.toks) - 1)]
    def next(self):
        t = self.toks[self.i]; self.i += 1; return t
    def expect(self, kind):
        t = self.next()
        if t[0] != kind:
            raise Rt2Sa3Error("Expected", t[2], f"{kind} got {t[1]!r}")
        return t
    def accept(self, kind, val=None):
        t = self.peek()
        if t[0] == kind and (val is None or t[1] == val):
            self.i += 1; return t
        return None
    def at_kw(self, kw):
        t = self.peek(); return t[0] == "ID" and t[1] == kw

    def expect_gt(self):
        """Consume one `>` of a generic close, splitting a lexed
        `>=` / `>>` / `>>=` token (`Vec<i64>=vec![..]` and nested
        `Option<Vec<i64>>` have no spaces to lean on)."""
        t = self.peek()
        if t[0] == ">":
            self.next(); return
        split = {">=": "=", ">>": ">", ">>=": ">="}.get(t[0])
        if split is None:
            raise Rt2Sa3Error("Expected", t[2],
                              f"> got {t[1]!r}")
        self.toks[self.i] = (split, split, t[2])

    def fresh(self):
        while True:
            self.tmp += 1
            name = f"__rt_t{self.tmp}"
            if name not in self.all_ids and name not in self.variant_of:
                return name

    # ---------- enum registry / binding scopes (fam3)
    def renamed(self, name):
        """Emitted name for a binding that shadows a bare variant.
        sa3 keeps bare variants in a global const table, so a plain
        `let Green = ...` would be ImmutableAssign there; rename."""
        if name not in self.rename_cache:
            cand, k = f"__rt_var_{name}", 1
            while cand in self.all_ids or cand in self.variant_of \
                    or cand in self.enums:
                k += 1; cand = f"__rt_var_{name}_{k}"
            self.rename_cache[name] = cand
        return self.rename_cache[name]

    def declare(self, name, line):
        if name in KEYWORDS:
            raise Rt2Sa3Error("BindingNameReserved", line, name)
        emitted = self.renamed(name) if name in self.variant_of else name
        if self.scopes:
            self.scopes[-1][name] = emitted
        if self.closure_stack:
            self.closure_stack[-1]["locals"].add(emitted)
        if self.binding_kinds:
            self.binding_kinds[-1][name] = "plain"
        return emitted

    def declare_struct(self, name, line, sname):
        # registry filled below once emitted name exists
        # Every struct binding gets a fresh emitted name: rebinding
        # a live stack struct under the same SA register is
        # RegisterRedefinition (shadow let), so alpha-rename.
        if name in KEYWORDS:
            raise Rt2Sa3Error("BindingNameReserved", line, name)
        emitted = self.fresh().replace("__rt_t", "__rt_s")
        if self.scopes:
            self.scopes[-1][name] = emitted
        if self.closure_stack:
            self.closure_stack[-1]["locals"].add(emitted)
        self.env_stack[-1][name] = sname
        self.env_stack[-1][emitted] = sname
        self.struct_bases[emitted] = sname
        return emitted

    # ---------- batch3 aggregates: tuple / fixed array flatten
    # to scalar component lets base_0..base_{n-1}; the binding name
    # maps (scopes) to a fresh base, components are real sa3 lets.
    def declare_agg(self, name, line, kind, n, mut):
        if name in KEYWORDS:
            raise Rt2Sa3Error("BindingNameReserved", line, name)
        base = self.fresh().replace("__rt_t", "__rt_u")
        if self.scopes:
            self.scopes[-1][name] = base
        if self.closure_stack:
            self.closure_stack[-1]["locals"].add(base)
        if self.binding_kinds:
            self.binding_kinds[-1][name] = "plain"
        self.env_stack[-1][name] = None
        (self.tuples if kind == "tuple" else self.arrays)[base] = n
        self.agg_mut[base] = mut
        return base

    def lookup_agg(self, name):
        emitted = self.lookup_local(name)
        if emitted is None:
            return None, None, None
        if emitted in self.tuples:
            return emitted, "tuple", self.tuples[emitted]
        if emitted in self.arrays:
            return emitted, "array", self.arrays[emitted]
        return None, None, None

    def agg_elems(self, pre, kind, line):
        """Parse a tuple/array literal at the cursor (let/assign/
        destructure position only); return element expr texts."""
        open_k, close_k = ("(", ")") if kind == "tuple" else ("[", "]")
        self.expect(open_k)
        elems = []
        if self.peek()[0] != close_k:
            while True:
                if kind == "array" and self.peek()[0] == "[":
                    raise Rt2Sa3Error("ArrayNestedUnsupported", line)
                e = self.expr(pre)
                self.check_scalar(e, line, "aggregate element")
                if self.ty_of(e) is not None:
                    raise Rt2Sa3Error("AggElemStructUnsupported", line, e)
                if self.agg_kind_of_text(e) is not None:
                    raise Rt2Sa3Error("AggElemAggUnsupported", line, e)
                elems.append(e)
                if kind == "array" and self.peek()[0] == ";":
                    raise Rt2Sa3Error("ArrayRepeatUnsupported", line,
                                      "[v; n] repeat form")
                if not self.accept(","): break
                if self.peek()[0] == close_k: break
        self.expect(close_k)
        if kind == "tuple" and len(elems) < 2:
            raise Rt2Sa3Error("TupleArityUnsupported", line,
                              "tuple needs >= 2 elements")
        if kind == "array" and not elems:
            raise Rt2Sa3Error("ArrayEmptyUnsupported", line)
        return elems

    def agg_bind_lines(self, pad, kw, base, pre, elems):
        lines = [pad + l for l in pre]
        for i, e in enumerate(elems):
            lines.append(f"{pad}{kw} {base}_{i} = ({e}) + 0")
        return lines

    def agg_store_lines(self, pad, base, pre, elems, line):
        if not self.agg_mut.get(base, False):
            raise Rt2Sa3Error("ImmutableAssign", line,
                              "aggregate binding is immutable")
        lines = [pad + l for l in pre]
        for i, e in enumerate(elems):
            lines.append(f"{pad}{base}_{i} = ({e}) + 0")
        return lines

    def array_select(self, pre, base, n, idx_text, line):
        """Variable-index read: if-chain select + div-by-zero trap
        on out-of-bounds (rt panics; never a silent default)."""
        idx = idx_text
        if not re.fullmatch(r"[A-Za-z_][A-Za-z0-9_]*|\d+", idx):
            idx = self.fresh()
            pre.append(f"let {idx} = {idx_text}")
        res, ok = self.fresh(), self.fresh_flag()
        pre.append(f"let mut {res} = 0")
        pre.append(f"let mut {ok} = 0")
        for i in range(n):
            pre.append(f"if {idx} == {i} {{")
            pre.append(f" {res} = {base}_{i} + 0")
            pre.append(f" {ok} = 1")
            pre.append("}")
        trap = self.fresh()
        pre.append(f"if {ok} == 0 {{")
        pre.append(f" let {trap} = 1 / 0")
        pre.append("}")
        return f"({res} + 0)"

    def struct_field_stores(self, pad, pre, emitted, sname, given):
        # p = P { .. } on an existing binding: field-wise stores.
        # Immutable receiver is caught by sa3 ImmutableAssign on
        # the first field store, same as a field write.
        lines = [pad + l for l in pre]
        for f, _ in self.structs[sname]:
            v = given[f]
            if not re.fullmatch(r"[A-Za-z_][A-Za-z0-9_]*|\d+", v):
                tmp = self.fresh()
                lines.append(f"{pad}let {tmp} = {v}")
                v = tmp
            lines.append(f"{pad}{emitted}.{f} = {v}")
        return lines

    # ---------- batch4: payload enums / Option / Result flatten
    # A payload value is tag slot + payload slots base_0..base_{n-1}
    # (n = 1 + max variant arity), same agg machinery as tuple/array.
    def is_payload_enum(self, name):
        return name in self.payload_enums or name in self.builtins

    def variant_info(self, ename, var):
        """(tag, arity, fields|None) or None."""
        if ename in self.builtins:
            v = self.builtins[ename].get(var)
            return (v[0], v[1], None) if v else None
        if ename in self.enums and var in self.enums[ename]:
            ar, fl = self.enum_payloads[ename][var]
            return self.enums[ename][var], ar, fl
        return None

    def payload_slots(self, ename):
        if ename in self.builtins:
            return 1 + max(a for _, a in self.builtins[ename].values())
        return 1 + max(a for a, _ in self.enum_payloads[ename].values())

    def payload_variants(self, ename):
        if ename in self.builtins:
            return set(self.builtins[ename])
        return set(self.enums.get(ename, ()))

    def declare_payload(self, name, line, ename, mut):
        if name in KEYWORDS:
            raise Rt2Sa3Error("BindingNameReserved", line, name)
        base = self.fresh().replace("__rt_t", "__rt_u")
        if self.scopes:
            self.scopes[-1][name] = base
        if self.closure_stack:
            self.closure_stack[-1]["locals"].add(base)
        if self.binding_kinds:
            self.binding_kinds[-1][name] = "plain"
        self.env_stack[-1][name] = None
        self.payloads[base] = (ename, self.payload_slots(ename))
        self.agg_mut[base] = mut
        return base

    def lookup_payload_var(self, name):
        emitted = self.lookup_local(name)
        if emitted is not None and emitted in self.payloads:
            ename, n = self.payloads[emitted]
            return emitted, ename, n
        return None, None, None

    # ---------- batch5 fam-string: flat fixed-cap string
    # Value = 33 i64 slots base_0..base_32 (len + 32 byte slots),
    # aggregate kind ("string", "String"|"str"|"bytes").
    # A string value in expression position is the marker text
    # `base` (not a real sa3 var); scalar contexts must reject it
    # (check_scalar / reject_agg_scalar), string contexts copy
    # the slots. Parameters flatten to 33 slots; returns use
    # the fam-ret agg ABI (slot0=len in the return word,
    # slots[1:] via hidden out-ptr), like struct/payload.
    def declare_string(self, name, line, kind, mut):
        if name in KEYWORDS:
            raise Rt2Sa3Error("BindingNameReserved", line, name)
        base = self.fresh().replace("__rt_t", "__rt_u")
        if self.scopes:
            self.scopes[-1][name] = base
        if self.closure_stack:
            self.closure_stack[-1]["locals"].add(base)
        if self.binding_kinds:
            self.binding_kinds[-1][name] = "plain"
        self.env_stack[-1][name] = None
        self.strings[base] = kind
        self.agg_mut[base] = mut
        return base

    def lookup_string(self, name):
        emitted = self.lookup_local(name)
        if emitted is not None and emitted in self.strings:
            return emitted, self.strings[emitted]
        return None, None

    def is_string_text(self, text):
        core = text.strip().strip("()")
        return core if core in self.strings else None

    def check_scalar(self, text, line, what="value"):
        if self.is_string_text(text) is not None:
            raise Rt2Sa3Error("StringTypeMismatch", line,
                              f"{what}: string where a scalar "
                              "is required")

    def string_slots(self, base):
        return [f"{base}_{i}" for i in range(STR_SLOTS)]

    def materialize_string(self, pre, slot_texts, kind):
        base = self.fresh().replace("__rt_t", "__rt_u")
        self.strings[base] = kind
        self.agg_mut[base] = True
        for i, v in enumerate(slot_texts):
            pre.append(f"let mut {base}_{i} = ({v}) + 0")
        return base

    def literal_string(self, pre, tok):
        data = tok[1]
        if len(data) > STR_CAP:
            raise Rt2Sa3Error(
                "StringCapExceeded", tok[2],
                f"literal is {len(data)} bytes, cap is {STR_CAP}; "
                "no silent truncation")
        slots = [str(len(data))] + [str(b) for b in data]
        slots += ["0"] * (STR_SLOTS - len(slots))
        return self.materialize_string(
            pre, slots, "bytes" if tok[0] == "BSTR" else "str")

    def copy_string(self, pre, src_base, kind):
        return self.materialize_string(
            pre, self.string_slots(src_base), kind)

    def check_string_kind(self, want, got, line, what):
        if want is None or want == got:
            return
        if want == "str" and got == "String":
            return  # &String -> &str coercion, flat copy here
        raise Rt2Sa3Error("StringTypeMismatch", line,
                          f"{what}: {got} where {want} is required")

    def parse_string_expr(self, pre, want, line, what):
        """Parse a string-valued expression at the cursor (literal,
        var copy, &var, String::from/new, to_string/to_owned/clone,
        string-returning call, String + &str concat); return its
        slot base. Anything scalar is a loud mismatch."""
        e = self.expr(pre)
        base = self.is_string_text(e)
        if base is None:
            raise Rt2Sa3Error("StringTypeMismatch", line,
                              f"{what}: expected a string value")
        self.check_string_kind(want, self.strings[base], line, what)
        return base

    def _str_ahead_at(self, j):
        """Is there a string primary at token index j?"""
        toks = self.toks
        if j >= len(toks):
            return False
        t = toks[j]
        if t[0] in ("STR", "BSTR"):
            return True
        if t[0] in ("&", "("):
            return self._str_ahead_at(j + 1)
        if t[0] != "ID":
            return False
        if t[1] == "String" and toks[j+1][0] == "::":
            return True
        if self.lookup_string(t[1])[0] is not None:
            return True
        if toks[j+1][0] == "(" and \
                (self.fn_ret.get(t[1]) or (None,))[0] == "string":
            return True
        info = self.resolve_closure(t[1])
        if info is not None and toks[j+1][0] == "(" and \
                (info.get("ret") or (None,))[0] == "string":
            return True
        return False

    def string_let_ahead(self, terms=(";", "+")):
        """let-init shape is a string value (vs s.len() / s == t
        scalar shapes): string primary, optional to_string/
        to_owned/clone postfix, then a terminator in `terms`
        (`;`/`+` concat for let; tail/arm forms pass more)."""
        toks, j = self.toks, self.i
        if toks[j][0] == "&":
            j += 1
        t = toks[j]
        if t[0] in ("STR", "BSTR"):
            j += 1
        elif t[0] == "ID" and t[1] == "String" and \
                toks[j+1][0] == "::":
            j += 2
            if toks[j][0] != "ID":
                return False
            j += 1
            if toks[j][0] != "(":
                return False
            j = self._skip_parens(j)
        elif t[0] == "ID" and self.lookup_string(t[1])[0] and \
                toks[j+1][0] != "(":
            j += 1
        elif t[0] == "ID" and toks[j+1][0] == "(" and (
                (self.fn_ret.get(t[1]) or (None,))[0] == "string"
                or ((self.resolve_closure(t[1]) or {}).get("ret")
                    or (None,))[0] == "string"):
            j = self._skip_parens(j + 1)
        elif t[0] == "ID" and toks[j+1][0] == "." and \
                toks[j+2][0] == "ID" and toks[j+3][0] == "(":
            # struct method returning String: p.make()
            found, vty = self.lookup_var(t[1])
            info = self.methods.get((vty, toks[j+2][1])) \
                if found and vty else None
            if not info or (info.get("ret") or (None,))[0] != \
                    "string":
                return False
            j = self._skip_parens(j + 3)
        elif t[0] == "(":
            # parenthesised string value: (s) / ("x") / (f());
            # (s.len()) / (s == t) are scalar shapes.
            if not self._str_ahead_at(j + 1):
                return False
            close = self._skip_parens(j)
            depth = 0
            for k in range(j + 1, close - 1):
                if toks[k][0] == "(":
                    depth += 1
                elif toks[k][0] == ")":
                    depth -= 1
                elif depth == 0 and toks[k][0] in ("==", "!="):
                    return False
                elif depth == 0 and toks[k][0] == "." and \
                        toks[k+1][0] == "ID" and \
                        toks[k+1][1] in ("len", "is_empty",
                                          "bytes", "as_bytes",
                                          "push", "push_str",
                                          "clear"):
                    return False
            j = close
        else:
            return False
        while toks[j][0] == "." and toks[j+1][0] == "ID" and \
                toks[j+1][1] in ("to_string", "to_owned",
                                 "clone") and \
                toks[j+2][0] == "(" and toks[j+3][0] == ")":
            j += 4
        return toks[j][0] in terms

    def _skip_parens(self, j):
        depth = 0
        while j < len(self.toks):
            if self.toks[j][0] == "(":
                depth += 1
            elif self.toks[j][0] == ")":
                depth -= 1
                if depth == 0:
                    return j + 1
            j += 1
        return j

    def trap_lines(self, cond_text):
        trap = self.fresh()
        return [f"if {cond_text} {{",
                f" let {trap} = 1 / 0", "}"]

    def select_byte(self, pre, base, idx_var):
        """Byte at variable index (caller bounds-checks): if-chain
        select over the 32 byte slots, default 0."""
        res = self.fresh()
        pre.append(f"let mut {res} = 0")
        for i in range(STR_CAP):
            pre.append(f"if {idx_var} == {i} {{")
            pre.append(f" {res} = {base}_{i + 1} + 0")
            pre.append("}")
        return res

    def store_byte_at(self, pre, base, pos_var, val_text):
        for i in range(STR_CAP):
            pre.append(f"if {pos_var} == {i} {{")
            pre.append(f" {base}_{i + 1} = ({val_text}) + 0")
            pre.append("}")

    def append_string(self, pre, dst, src, line):
        """dst.push_str(src): cap trap before any mutation, then a
        runtime copy loop (select+store if-chains inside)."""
        total = self.fresh()
        pre.append(f"let {total} = {dst}_0 + {src}_0")
        pre += self.trap_lines(f"{total} > {STR_CAP}")
        idx = self.fresh()
        pre.append(f"let mut {idx} = 0")
        pre.append(f"while {idx} < {src}_0 {{")
        inner = []
        bv = self.select_byte(inner, src, idx)
        pos = self.fresh()
        inner.append(f"let {pos} = {dst}_0 + {idx}")
        self.store_byte_at(inner, dst, pos, bv)
        inner.append(f"{idx} += 1")
        pre += [" " + l for l in inner]
        pre.append("}")
        pre.append(f"{dst}_0 = {total} + 0")

    def push_char(self, pre, base, cp_text, line):
        """base.push(char): UTF-8 encode (const or runtime cp),
        cap trap before mutation, never truncation."""
        if re.fullmatch(r"\d+", cp_text.strip()):
            cp = int(cp_text.strip())
            if cp > 0x10FFFF or 0xD800 <= cp <= 0xDFFF:
                raise Rt2Sa3Error("BadCharLiteral", line,
                                  f"push U+{cp:X}")
            data = chr(cp).encode("utf-8")
            total = self.fresh()
            pre.append(f"let {total} = {base}_0 + {len(data)}")
            pre += self.trap_lines(f"{total} > {STR_CAP}")
            for k, b in enumerate(data):
                pos = self.fresh()
                pre.append(f"let {pos} = {base}_0 + {k}")
                self.store_byte_at(pre, base, pos, str(b))
            pre.append(f"{base}_0 = {total} + 0")
            return
        cp = cp_text.strip()
        if not re.fullmatch(r"[A-Za-z_][A-Za-z0-9_]*", cp):
            tmp = self.fresh()
            pre.append(f"let {tmp} = {cp}")
            cp = tmp
        pre += self.trap_lines(f"{cp} < 0")
        pre += self.trap_lines(
            f"({cp} >= 55296) & ({cp} < 57344)")
        n = self.fresh()
        bs = [self.fresh() for _ in range(4)]
        pre.append(f"let mut {n} = 0")
        for b in bs:
            pre.append(f"let mut {b} = 0")
        ranges = [
            (f"{cp} < 128", 1, [f"{cp}"]),
            (f"({cp} >= 128) & ({cp} < 2048)", 2,
             [f"192 + ({cp} >> 6)", f"128 + ({cp} & 63)"]),
            (f"({cp} >= 2048) & ({cp} < 65536)", 3,
             [f"224 + ({cp} >> 12)",
              f"128 + (({cp} >> 6) & 63)", f"128 + ({cp} & 63)"]),
            (f"({cp} >= 65536) & ({cp} < 1114112)", 4,
             [f"240 + ({cp} >> 18)",
              f"128 + (({cp} >> 12) & 63)",
              f"128 + (({cp} >> 6) & 63)", f"128 + ({cp} & 63)"]),
        ]
        for cond, cnt, vals in ranges:
            pre.append(f"if {cond} {{")
            pre.append(f" {n} = {cnt}")
            for b, v in zip(bs, vals):
                pre.append(f" {b} = {v}")
            pre.append("}")
        pre += self.trap_lines(f"{n} == 0")
        total = self.fresh()
        pre.append(f"let {total} = {base}_0 + {n}")
        pre += self.trap_lines(f"{total} > {STR_CAP}")
        for k, b in enumerate(bs):
            pre.append(f"if {k} < {n} {{")
            inner = []
            pos = self.fresh()
            inner.append(f"let {pos} = {base}_0 + {k}")
            self.store_byte_at(inner, base, pos, b)
            pre += [" " + l for l in inner]
            pre.append("}")
        pre.append(f"{base}_0 = {total} + 0")

    def string_eq(self, pre, a, b):
        """Equality temp: same len and every in-range byte equal.
        Stale bytes past len are ignored."""
        terms = [f"({a}_0 == {b}_0)"]
        for i in range(1, STR_SLOTS):
            terms.append(
                f"((({i - 1} < {a}_0) == 0) | ({a}_{i} == {b}_{i}))")
        res = self.fresh()
        pre.append(f"let {res} = " + " & ".join(terms))
        return res

    def payload_of_text(self, text):
        core = text.strip().strip("()")
        if core in self.payloads:
            return core, self.payloads[core][0]
        return None, None

    def ctor_ahead(self):
        """At a payload constructor / unit variant of a payload
        enum or Option/Result? Returns (ename, variant) or None.
        Only consulted in payload contexts (let/assign/arg/match
        scrutinee/return), where a unit variant means the payload
        value, not its tag."""
        t = self.peek()
        if t[0] != "ID":
            return None
        if self.peek(1)[0] == "::" and self.peek(2)[0] == "ID":
            ename, var = t[1], self.peek(2)[1]
            if self.is_payload_enum(ename) and \
                    self.variant_info(ename, var) is not None and \
                    self.lookup_local(ename) is None:
                return ename, var
            return None
        var = t[1]
        if self.lookup_local(var) is not None:
            return None
        for ename in ("Option", "Result"):
            if ename in self.builtins and var in self.builtins[ename]:
                return ename, var
        if var in self.variant_of:
            ename = self.variant_of[var][0]
            if ename in self.payload_enums:
                return ename, var
        return None

    def parse_payload_ctor(self, pre):
        """Parse constructor at cursor; return (ename, slot texts)
        with tag first, zero-padded to the enum slot count."""
        ename, var = self.ctor_ahead()
        line = self.peek()[2]
        tag, arity, fields = self.variant_info(ename, var)
        self.next()
        if self.peek()[0] == "::":
            self.next(); self.next()
        elems = []
        if fields is not None:
            if self.peek()[0] != "{":
                raise Rt2Sa3Error("EnumVariantFormUnsupported", line,
                                  f"{ename}::{var} needs {{..}}")
            self.next()
            given = {}
            while self.peek()[0] != "}":
                f = self.expect("ID")
                if f[1] not in fields:
                    raise Rt2Sa3Error("StructUnknownField", f[2],
                                      f"{ename}::{var}.{f[1]}")
                if f[1] in given:
                    raise Rt2Sa3Error("StructLiteralDuplicateField",
                                      f[2], f[1])
                if self.accept(":"):
                    v = self.expr(pre)
                else:
                    self.check_for_scope(f[1], f[2])
                    v = self.lookup_local(f[1]) or f[1]
                if self.ty_of(v) is not None or \
                        self.agg_kind_of_text(v) is not None:
                    raise Rt2Sa3Error("EnumPayloadTypeUnsupported",
                                      f[2], f[1])
                given[f[1]] = v
                if not self.accept(","): break
            self.expect("}")
            missing = [f for f in fields if f not in given]
            if missing:
                raise Rt2Sa3Error("StructMissingField", line,
                                  f"{ename}::{var} missing "
                                  f"{', '.join(missing)}")
            elems = [given[f] for f in fields]
        elif arity:
            if self.peek()[0] != "(":
                raise Rt2Sa3Error("EnumVariantFormUnsupported", line,
                                  f"{ename}::{var} needs (...)")
            self.next()
            if self.peek()[0] != ")":
                while True:
                    e = self.expr(pre)
                    if self.ty_of(e) is not None or \
                            self.agg_kind_of_text(e) is not None:
                        raise Rt2Sa3Error(
                            "EnumPayloadTypeUnsupported", line, e)
                    elems.append(e)
                    if not self.accept(","): break
                    if self.peek()[0] == ")": break
            self.expect(")")
            if len(elems) != arity:
                raise Rt2Sa3Error("EnumPayloadArity", line,
                                  f"{ename}::{var} wants {arity} "
                                  f"payload values, got {len(elems)}")
        else:
            if self.peek()[0] in ("(", "{"):
                raise Rt2Sa3Error("EnumVariantFormUnsupported", line,
                                  f"{ename}::{var} is a unit variant")
        slots = [str(tag)] + elems
        slots += ["0"] * (self.payload_slots(ename) - len(slots))
        return ename, slots

    def payload_value_elems(self, pre, want_ename, line, what):
        """Parse a payload value (ctor / unit / payload var copy /
        aggregate-returning call, batch5) at the cursor in a
        payload context; return slot texts. want_ename None =
        infer. A trailing `?` here is a type error: `?` yields
        the scalar payload, not the Option/Result itself."""
        ename, slots = self._payload_value_inner(pre, want_ename,
                                                 line, what)
        if self.peek()[0] == "?":
            raise Rt2Sa3Error(
                "TryTypeMismatch", self.peek()[2],
                f"{what}: `?` yields the {ename} payload value, "
                f"not {ename} itself")
        return ename, slots

    def _payload_value_inner(self, pre, want_ename, line, what):
        ahead = self.agg_call_ahead()
        if ahead is not None and \
                self.toks[ahead[1]][0] in (",", ")", ";", "}", "{"):
            _kind, slots = self.agg_value_elems(
                pre, ("payload", want_ename) if want_ename else None,
                line, what)
            return _kind[1], slots
        if self.peek()[0] == "(":
            # parenthesised payload value: (f()) / (Some(1)) / (o)
            self.next()
            ename, slots = self._payload_value_inner(
                pre, want_ename, line, what)
            self.expect(")")
            return ename, slots
        if self.pop_ahead():
            # v.pop() is an Option<i64> payload value (batch5)
            if "Option" not in self.builtins:
                raise Rt2Sa3Error("VecMethodUnsupported",
                                  self.peek()[2],
                                  "pop: Option builtin shadowed")
            if want_ename is not None and want_ename != "Option":
                raise Rt2Sa3Error("PayloadTypeMismatch", line,
                                  f"{what}: Option vs {want_ename}")
            return "Option", self.vec_pop_slots(pre)
        if self.ctor_ahead() is not None:
            ename, slots = self.parse_payload_ctor(pre)
            if want_ename is not None and ename != want_ename:
                raise Rt2Sa3Error("PayloadTypeMismatch", line,
                                  f"{what}: {ename} vs {want_ename}")
            return ename, slots
        if self.payload_call_ahead() is not None:
            ename, slots = self.parse_payload_call(pre)
            if want_ename is not None and ename != want_ename:
                raise Rt2Sa3Error("PayloadTypeMismatch", line,
                                  f"{what}: {ename} vs {want_ename}")
            return ename, slots
        t = self.peek()
        if t[0] == "ID":
            base, ename, n = self.lookup_payload_var(t[1])
            if base is not None:
                self.next()
                if want_ename is not None and ename != want_ename:
                    raise Rt2Sa3Error("PayloadTypeMismatch", line,
                                      f"{what}: {ename} vs "
                                      f"{want_ename}")
                if self.closure_stack and \
                        self.scope_index(t[1]) < \
                        self.closure_stack[-1]["scope_depth"]:
                    raise Rt2Sa3Error(
                        "ClosureCaptureUnsupported", t[2],
                        f"{t[1]}: payload capture not modelled")
                return ename, [f"{base}_{i}" for i in range(n)]
        raise Rt2Sa3Error("PayloadValueUnsupported", t[2],
                          f"{what}: expected "
                          f"{want_ename or 'payload'} constructor, "
                          "variable or Option/Result-returning call")

    # ---------- batch5 fam-try: `?` propagation, merged onto
    # the fam-ret return ABI below (slot0/tag in the return
    # word, slots[1:] through the hidden trailing out ptr;
    # caller stack_allocs the buffer per call). No second
    # out-ptr-first shape: payload_call_lines / payload_ret_lines
    # are thin adapters over emit_call / agg_return_lines.
    def ret_payload_at(self, close_idx):
        """Return-type scan: tokens after the param list close
        paren; "Option"/"Result" or None. Registries derive the
        same fact from the fam-ret kind; kept as the direct
        token-level classifier."""
        toks = self.toks
        if close_idx + 2 < len(toks) and \
                toks[close_idx + 1][0] == "->" and \
                toks[close_idx + 2][0] == "ID" and \
                toks[close_idx + 2][1] in self.builtins:
            return toks[close_idx + 2][1]
        return None

    def payload_call_lines(self, pre, mangled, ename, hoisted):
        """Caller side via the fam-ret ABI: emit_call stack_allocs
        the slots[1:] buffer, appends it as hidden trailing arg,
        slot0 is the call's return word. Returns slot texts."""
        return self.emit_call(pre, mangled, hoisted,
                              ("payload", ename))

    def bind_payload_slots(self, pre, ename, slots):
        """Bind slot texts to a fresh flattened payload base so
        `?` / method postfix can read base_0/base_1."""
        base = self.fresh().replace("__rt_t", "__rt_u")
        self.payloads[base] = (ename, self.payload_slots(ename))
        for i, v in enumerate(slots):
            pre.append(f"let {base}_{i} = ({v}) + 0")
        return base

    def payload_ret_lines(self, pad, pre, slots):
        """Callee side via the fam-ret ABI: agg_return_lines
        stores slots[1:] through the out ptr, returns slot0."""
        return self.agg_return_lines(pad, pre, slots,
                                     self.current_ret_ctx())

    def try_lower(self, pre, ename, slots, line):
        """`operand?` where operand is Option/Result slots.
        Wrong tag early-returns None / Err(e) from the enclosing
        fn through its out pointer; right tag yields the payload
        slot as a scalar expr text."""
        if self.cur_ret is None:
            raise Rt2Sa3Error(
                "TryUnsupported", line,
                "`?` only inside a fn returning Option/Result")
        if ename not in self.builtins or ename != self.cur_ret:
            raise Rt2Sa3Error(
                "TryTypeMismatch", line,
                f"`?` on {ename} inside a fn returning "
                f"{self.cur_ret}")
        good_var = "Some" if ename == "Option" else "Ok"
        bad_var = "None" if ename == "Option" else "Err"
        good = self.variant_info(ename, good_var)[0]
        bad = self.variant_info(ename, bad_var)[0]
        tag, val = slots[0], slots[1]
        if not re.fullmatch(r"[A-Za-z_][A-Za-z0-9_]*|-?\d+", tag):
            tmp = self.fresh()
            pre.append(f"let {tmp} = ({tag}) + 0")
            tag = tmp
        if not re.fullmatch(r"[A-Za-z_][A-Za-z0-9_]*|-?\d+", val):
            tmp = self.fresh()
            pre.append(f"let {tmp} = ({val}) + 0")
            val = tmp
        pre.append(f"if {tag} != {good} {{")
        # fam-ret ABI: tag travels in the return word, only the
        # payload slot goes through the out ptr (at +0). Err(e)
        # propagates the error slot; None zeroes it so a stale
        # payload never leaks into the caller's buffer.
        pre.append(f" store {self.cur_out}+0, "
                   f"{val if ename == 'Result' else 0} as i64")
        pre.append(f" return {bad}")
        pre.append("}")
        return f"({val} + 0)"

    def payload_call_ahead(self):
        """At an Option/Result-returning call? Returns its
        "Option"/"Result" or None. Forms: free fn f(..), generic
        g(..)/g::<..>(..), assoc P::m(..), method p.m(..).
        Derived from the fam-ret kind registries (fn_ret /
        info["ret"]); custom payload-enum returns are aggregate
        values but not `?`-able builtins, so they return None
        here and travel the agg_call_ahead path instead."""
        def builtin(kind):
            return kind[1] if kind is not None and \
                kind[0] == "payload" and \
                kind[1] in self.builtins else None
        t = self.peek()
        if t[0] != "ID":
            return None
        name = t[1]
        if self.peek(1)[0] == "(" and \
                self.lookup_local(name) is None:
            kind = self.fn_ret.get(name)
            if kind is None and name in self.generic_fns:
                kind = self.generic_fns[name].get("ret")
            return builtin(kind)
        if self.peek(1)[0] == "::" and self.peek(2)[0] == "<":
            info = self.generic_fns.get(name)
            if info and self.lookup_local(name) is None:
                return builtin(info.get("ret"))
            return None
        if self.peek(1)[0] == "::" and self.peek(2)[0] == "ID" \
                and self.peek(3)[0] == "(" and \
                self.lookup_local(name) is None:
            if name in self.structs:
                info = self.methods.get((name, self.peek(2)[1]))
                return builtin(info.get("ret")) if info else None
            if name == "Self" and self.self_info is not None:
                info = self.methods.get(
                    (self.self_info[0], self.peek(2)[1]))
                return builtin(info.get("ret")) if info else None
            if name in self.traits:
                # Trait::m(recv, ...): receiver var/self picks impl
                recv = self.peek(4)
                if recv[0] != "ID":
                    return None
                if recv[1] == "self" and self.self_info is not None:
                    ty = self.self_info[0]
                else:
                    _found, ty = self.lookup_var(recv[1])
                impl = self.trait_impls.get((name, ty)) \
                    if ty is not None else None
                info = impl["methods"].get(self.peek(2)[1]) \
                    if impl else None
                return builtin(info.get("ret")) if info else None
            return None
        if self.peek(1)[0] == "." and self.peek(2)[0] == "ID" \
                and self.peek(3)[0] == "(":
            if name == "self" and self.self_info is not None:
                vty = self.self_info[0]
            else:
                _found, vty = self.lookup_var(name)
            if vty is not None:
                info = self.methods.get((vty, self.peek(2)[1]))
                return builtin(info.get("ret")) if info else None
        return None

    def parse_payload_call(self, pre):
        """Parse an Option/Result-returning call at the cursor
        (payload_call_ahead() is not None); return (ename, slot
        texts) via the caller out-ptr shape."""
        t = self.peek()
        if self.peek(1)[0] == ".":
            # p.m(..): reuse method_call, which binds slots to a
            # payload base when the method returns Option/Result
            recv = self.next()
            self.next()  # .
            f = self.next()
            emitted = "__rt_self" if recv[1] == "self" and \
                self.self_info is not None else \
                self.lookup_local(recv[1]) or recv[1]
            base = self.method_call(pre, emitted, f)
            ename, n = self.payloads[base]
            return ename, [f"{base}_{i}" for i in range(n)]
        self.next()  # callee name; helpers expect it consumed
        if self.peek()[0] == "::" and self.peek(1)[0] == "ID":
            if t[1] in self.traits:
                return self.trait_call(pre, t, want_payload=True)
            return self.assoc_call(pre, t, want_payload=True)
        if t[1] in self.generic_fns and t[1] not in self.fns:
            turbo = self.peek()[0] == "::"
            return self.generic_call(pre, t, turbofish=turbo,
                                     want_payload=True)
        return self.free_call(pre, t, want_payload=True)

    def payload_value_start(self):
        """At a payload value (ctor / payload var / payload call)
        whose whole-value terminator is one of `terms`? Returns
        the terminator token kind or None. Token scan only; used
        to intercept let/return/tail/discard positions without
        stealing `o?`, `o.m()`, `f() + 1` etc."""
        if self.ctor_ahead() is not None:
            i = self.i
            if self.toks[i + 1][0] == "::":
                i += 2
            i += 1
            if self.toks[i][0] in ("(", "{"):
                i = self._match_bracket(i) + 1
            return self.toks[i][0]
        if self.pop_ahead():
            # v . pop ( ) <terminator>
            return self.toks[self.i + 5][0]
        if self.payload_call_ahead() is not None:
            i = self.i
            # walk to the argument '(' (turbofish <..> may sit
            # between the name and the paren)
            while self.toks[i][0] != "(":
                if self.toks[i][0] == "<":
                    i = self._match_angle(i) + 1
                else:
                    i += 1
            return self.toks[self._match_bracket(i) + 1][0]
        t = self.peek()
        if t[0] == "ID" and self.lookup_payload_var(t[1])[0]:
            return self.peek(1)[0]
        if t[0] == "(":
            # (payload value) terminator: recurse inside by hand
            save = self.i
            self.i += 1
            inner = self.payload_value_start()
            self.i = save
            if inner == ")":
                return self.toks[self._match_bracket(save) + 1][0]
        return None

    def _match_bracket(self, i):
        depth = 0
        while i < len(self.toks):
            k = self.toks[i][0]
            if k in ("(", "[", "{"):
                depth += 1
            elif k in (")", "]", "}"):
                depth -= 1
                if depth == 0:
                    return i
            elif k == "EOF":
                break
            i += 1
        return i

    def _match_angle(self, i):
        depth = 0
        while i < len(self.toks):
            k = self.toks[i][0]
            if k == "<":
                depth += 1
            elif k == "<<":
                depth += 2
            elif k == ">":
                depth -= 1
                if depth == 0:
                    return i
            elif k == ">>":
                depth -= 2
                if depth <= 0:
                    return i
            elif k == "EOF":
                break
            i += 1
        return i

    # ---------- batch5 fam-ret: aggregate return flattening
    # Kind = ("struct", name) | ("payload", enum) |
    # ("tuple", n) | ("array", n) | ("string", kind) (fam-string,
    # 33 slots) | ("vec", "i64") (fam-vec, 17 slots). A value is
    # n scalar slots; slot0 travels in
    # the SA return word, slots[1:] through a hidden out-ptr
    # buffer the caller stack_allocs per call. ONE return ABI
    # for every kind, string and Vec included.
    AGG_KINDS = ("struct", "payload", "tuple", "array", "string",
                 "vec")

    def agg_slot_count(self, kind):
        if kind[0] == "struct":
            return len(self.structs[kind[1]])
        if kind[0] == "payload":
            return self.payload_slots(kind[1])
        if kind[0] == "string":
            return STR_SLOTS
        if kind[0] == "vec":
            return VEC_SLOTS
        return kind[1]

    @staticmethod
    def agg_kind_name(kind):
        if kind is None:
            return "scalar"
        if kind[0] == "vec":
            return "Vec<i64>"
        if kind[0] in ("struct", "payload", "string"):
            return kind[1]
        return f"{kind[0]} {kind[1]}"

    @staticmethod
    def agg_return_reject_name(kind):
        # fam-string vocabulary for a string value returned
        # from a scalar fn/closure; fam-ret vocabulary else
        if kind[0] == "string":
            return "StringTypeMismatch"
        if kind[0] == "vec":
            return "VecReturnUnsupported"
        return kind[0].capitalize() + "ReturnUnsupported"

    def check_agg_kind(self, want, got, line, what):
        if want is None or want == got:
            return
        if want[0] == "string":
            if got[0] == "string":
                # &String -> &str coercion, flat copy here
                self.check_string_kind(want[1], got[1], line, what)
                return
            raise Rt2Sa3Error(
                "StringTypeMismatch", line,
                f"{what}: {self.agg_kind_name(got)} vs "
                f"{self.agg_kind_name(want)}")
        if want[0] == "vec":
            raise Rt2Sa3Error(
                "VecReturnUnsupported"
                if what in ("return", "tail")
                else "VecTypeMismatch", line,
                f"{what}: {self.agg_kind_name(got)} vs Vec<i64>")
        name = {"struct": "StructTypeMismatch",
                "payload": "PayloadTypeMismatch"}.get(
                    want[0], "AggTypeMismatch")
        raise Rt2Sa3Error(name, line,
                          f"{what}: {self.agg_kind_name(got)} vs "
                          f"{self.agg_kind_name(want)}")

    def reject_agg_cond(self, cond, line):
        """Aggregate/string/struct value as a condition: keep
        each family's reject vocabulary."""
        kind = self.agg_kind_of_text(cond)
        if kind is None:
            return
        name = {"string": "StringCondUnsupported",
                "struct": "StructCondUnsupported",
                "vec": "VecValueUnsupported"}.get(
                    kind[0], "AggCondUnsupported")
        raise Rt2Sa3Error(name, line, cond)

    def current_ret_ctx(self):
        return self.ret_ctx_stack[-1] if self.ret_ctx_stack else None

    def reject_agg_scalar(self, text, line, what):
        """Loud reject when an aggregate temp/var text lands in
        a scalar operand position."""
        kind = self.agg_kind_of_text(text)
        if kind is None:
            return
        name = {"struct": "StructValueInExprUnsupported",
                "payload": "PayloadValueUnsupported",
                "string": "StringTypeMismatch",
                "vec": "VecValueUnsupported"}.get(
                    kind[0], "AggValueUnsupported")
        raise Rt2Sa3Error(name, line,
                          f"{what}: {self.agg_kind_name(kind)} "
                          "value in scalar context")

    def out_param_name(self):
        name, k = "__rt_out", 1
        while name in self.all_ids:
            k += 1
            name = f"__rt_out_{k}"
        return name

    def agg_kind_of_text(self, text):
        core = text.strip().strip("()")
        if not re.fullmatch(r"[A-Za-z_][A-Za-z0-9_]*", core):
            return None
        if core in self.temp_ty:
            return "struct", self.temp_ty[core]
        if core in self.payloads:
            return "payload", self.payloads[core][0]
        if core in self.tuples:
            return "tuple", self.tuples[core]
        if core in self.arrays:
            return "array", self.arrays[core]
        if core in self.strings:
            return "string", self.strings[core]
        if core in self.vecs:
            return "vec", "i64"
        ty = self.lookup_var(core)[1]
        if ty is not None:
            return "struct", ty
        return None

    def agg_slots_of_text(self, pre, text, kind):
        core = text.strip().strip("()")
        if kind[0] == "struct":
            if core in self.temp_given:
                # drop the dead materialised literal when it is
                # the last pre line; slots are already temps
                if pre and pre[-1].startswith(
                        f"let {core} = {kind[1]} {{"):
                    pre.pop()
                return [self.temp_given[core][f]
                        for f, _ in self.structs[kind[1]]]
            slots = []
            for f, _ in self.structs[kind[1]]:
                tmp = self.fresh()
                pre.append(f"let {tmp} = {core}.{f}")
                slots.append(tmp)
            return slots
        return [f"{core}_{i}"
                for i in range(self.agg_slot_count(kind))]

    def materialize_agg(self, pre, kind, slots):
        """Bind aggregate slots to a fresh temp aggregate and
        return its base/temp name (postfix field/index/method
        reads then work through the ordinary atom paths)."""
        if kind[0] == "struct":
            vals = []
            for (f, _), v in zip(self.structs[kind[1]], slots):
                if not re.fullmatch(
                        r"[A-Za-z_][A-Za-z0-9_]*|-?\d+", v) or \
                        v in self.variant_of:
                    tmp = self.fresh()
                    pre.append(f"let {tmp} = {v}")
                    v = tmp
                vals.append(v)
            tmp = self.fresh()
            inner = ", ".join(
                f"{f}: {v}" for (f, _), v in
                zip(self.structs[kind[1]], vals))
            pre.append(f"let {tmp} = {kind[1]} {{ {inner} }}")
            self.temp_ty[tmp] = kind[1]
            self.temp_given[tmp] = {
                f: v for (f, _), v in zip(self.structs[kind[1]],
                                          vals)}
            return tmp
        base = self.fresh().replace("__rt_t", "__rt_u")
        if kind[0] == "payload":
            self.payloads[base] = (kind[1],
                                   self.payload_slots(kind[1]))
        elif kind[0] == "tuple":
            self.tuples[base] = kind[1]
        elif kind[0] == "string":
            self.strings[base] = kind[1]
            # string temps are mut String/str copies: push etc.
            # on a call result temp must be able to store slots
            self.agg_mut[base] = True
            for i, v in enumerate(slots):
                pre.append(f"let mut {base}_{i} = ({v}) + 0")
            return base
        elif kind[0] == "vec":
            self.vecs[base] = VEC_CAP
            # vec temps are mut copies: push/pop/index-write on
            # a call result temp must be able to store slots
            self.agg_mut[base] = True
            for i, v in enumerate(slots):
                pre.append(f"let mut {base}_{i} = ({v}) + 0")
            return base
        else:
            self.arrays[base] = kind[1]
        self.agg_mut[base] = False
        for i, v in enumerate(slots):
            pre.append(f"let {base}_{i} = ({v}) + 0")
        return base

    def emit_call(self, pre, mangled, args, ret_kind):
        """Emit a call; scalar -> result temp text, aggregate ->
        slot texts (slot0 = return word, slots[1:] loaded from
        a fresh caller buffer passed as hidden trailing arg)."""
        if ret_kind is None:
            tmp = self.fresh()
            pre.append(f"let {tmp} = call @{mangled}"
                       f"({', '.join(args)})")
            return tmp
        n = self.agg_slot_count(ret_kind)
        call_args = list(args)
        buf = None
        if n > 1:
            buf = self.fresh()
            pre.append(f"let {buf} = stack_alloc {(n - 1) * 8}")
            call_args.append(buf)
        tmp = self.fresh()
        pre.append(f"let {tmp} = call @{mangled}"
                   f"({', '.join(call_args)})")
        slots = [tmp]
        for i in range(1, n):
            lt = self.fresh()
            pre.append(f"let {lt} = load {buf}+{(i - 1) * 8} "
                       f"as i64")
            slots.append(lt)
        return slots

    def call_result_text(self, pre, mangled, args, ret_kind):
        r = self.emit_call(pre, mangled, args, ret_kind)
        if ret_kind is None:
            return r
        return self.materialize_agg(pre, ret_kind, r)

    def _call_close_idx(self, open_idx):
        depth, j = 0, open_idx
        while j < len(self.toks):
            k = self.toks[j][0]
            if k == "(":
                depth += 1
            elif k == ")":
                depth -= 1
                if depth == 0:
                    return j
            elif k == "EOF":
                return None
            j += 1
        return None

    def agg_call_ahead(self, start=None):
        """At an aggregate-return call (free / generic / assoc /
        method-on-var-or-self / closure var, optionally chained
        through aggregate-return methods, optionally
        parenthesised)? Return (kind, end_index) where end_index
        is the token just past the call, else None."""
        i = self.i if start is None else start
        toks = self.toks

        def tok(j):
            return toks[min(j, len(toks) - 1)]

        t = tok(i)
        kind = end = None
        if t[0] == "(":
            inner = self.agg_call_ahead(i + 1)
            if inner is None or tok(inner[1])[0] != ")":
                return None
            kind, end = inner[0], inner[1] + 1
        elif t[0] == "ID":
            name = t[1]
            if tok(i + 1)[0] == "(":
                info = self.resolve_closure(name)
                if info is not None:
                    kind = info.get("ret")
                elif self.lookup_local(name) is not None:
                    return None
                elif name in self.generic_fns:
                    kind = self.generic_fns[name].get("ret")
                elif name in self.fn_ret:
                    kind = self.fn_ret[name]
                if kind is None:
                    return None
                close = self._call_close_idx(i + 1)
                if close is None:
                    return None
                end = close + 1
            elif tok(i + 1)[0] == "::" and tok(i + 2)[0] == "ID" \
                    and tok(i + 3)[0] == "(":
                if name in self.traits:
                    # Trait::m(recv, ...): receiver var/self
                    # picks the impl whose ret kind counts
                    recv = tok(i + 4)
                    if recv[0] != "ID":
                        return None
                    if recv[1] == "self" and \
                            self.self_info is not None:
                        ty = self.self_info[0]
                    else:
                        ty = self.lookup_var(recv[1])[1]
                    impl = self.trait_impls.get((name, ty)) \
                        if ty is not None else None
                    info = impl["methods"].get(tok(i + 2)[1]) \
                        if impl else None
                elif name == "Self" and self.self_info is not None:
                    info = self.methods.get(
                        (self.self_info[0], tok(i + 2)[1]))
                else:
                    info = self.methods.get((name, tok(i + 2)[1]))
                if info is None or info.get("ret") is None:
                    return None
                kind = info["ret"]
                close = self._call_close_idx(i + 3)
                if close is None:
                    return None
                end = close + 1
            elif tok(i + 1)[0] == "::" and tok(i + 2)[0] == "<" \
                    and name in self.generic_fns and \
                    self.lookup_local(name) is None:
                kind = self.generic_fns[name].get("ret")
                if kind is None:
                    return None
                depth, j = 0, i + 2
                while j < len(toks):
                    k = toks[j][0]
                    if k == "<":
                        depth += 1
                    elif k == "<<":
                        depth += 2
                    elif k == ">":
                        depth -= 1
                    elif k == ">>":
                        depth -= 2
                    elif k == "EOF":
                        return None
                    j += 1
                    if depth == 0:
                        break
                if tok(j)[0] != "(":
                    return None
                close = self._call_close_idx(j)
                if close is None:
                    return None
                end = close + 1
            elif tok(i + 1)[0] == "." and tok(i + 2)[0] == "ID" \
                    and tok(i + 3)[0] == "(":
                if name == "self" and self.self_info is not None:
                    sname = self.self_info[0]
                else:
                    sname = self.lookup_var(name)[1]
                if sname is None:
                    return None
                info = self.methods.get((sname, tok(i + 2)[1]))
                if info is None or info.get("ret") is None \
                        or info["self_kind"] is None:
                    return None
                kind = info["ret"]
                close = self._call_close_idx(i + 3)
                if close is None:
                    return None
                end = close + 1
            else:
                return None
        else:
            return None
        # chain: aggregate result . agg-return method(...)
        while tok(end)[0] == "." and tok(end + 1)[0] == "ID" \
                and tok(end + 2)[0] == "(" and kind[0] == "struct":
            info = self.methods.get((kind[1], tok(end + 1)[1]))
            if info is None or info.get("ret") is None \
                    or info["self_kind"] is None:
                break
            close = self._call_close_idx(end + 2)
            if close is None:
                break
            kind, end = info["ret"], close + 1
        return kind, end

    def agg_form_ahead(self, want=None):
        """At an aggregate value form (call/literal/ctor/var/
        self/string form, optionally parenthesised)? String
        forms only claim the position when a string (or an
        inferred kind) is wanted, so a string literal in a
        struct tail still rejects with string vocabulary."""
        if want is not None and want[0] == "string":
            # precise string shape only: `s.push_str(x);` /
            # `s.len()` statements in a string fn are NOT a
            # string tail value and must fall through to the
            # ordinary statement/discard paths
            if self.string_let_ahead(
                    terms=(";", "}", ",", ")", "+")):
                return True
            ahead = self.agg_call_ahead()
            if ahead is None or ahead[0][0] != "string":
                return False
            end = ahead[1]
            if self.toks[end][0] in (";", "}", ",", ")", "+"):
                return True
            return self.toks[end][0] == "." and \
                self.toks[end + 1][0] == "ID" and \
                self.toks[end + 1][1] in ("to_string",
                                          "to_owned", "clone")
        if want is not None and want[0] == "vec" and \
                self.vec_value_ahead():
            return True
        if self.agg_call_ahead() is not None:
            return True
        if want is None and self.string_let_ahead(
                terms=(";", "}", ",", ")", "+")):
            return True
        if self.peek()[0] == "(":
            save = self.i
            self.i += 1
            try:
                return self.agg_form_ahead(want)
            finally:
                self.i = save
        if self.at_struct_literal() or self.ctor_ahead() is not None:
            return True
        if self.peek()[0] in ("(", "[") and self.agg_literal_ahead():
            return True
        t = self.peek()
        if t[0] == "ID" and self.peek(1)[0] in (";", "}"):
            if t[1] == "self" and self.self_info is not None:
                return True
            if self.lookup_payload_var(t[1])[0] is not None:
                return True
            if self.lookup_var(t[1])[1] is not None:
                return True
            if self.lookup_agg(t[1])[1] is not None:
                return True
        return False

    def agg_value_elems(self, pre, want, line, what):
        """Parse one aggregate value at the cursor in an
        aggregate context; return (kind, slot texts). want None
        = infer (call / literal / ctor / var forms only)."""
        if want is not None and want[0] == "payload" and \
                self.payload_value_start() == "?":
            # let o: Option<..> = f()? / return f()? -- `?`
            # yields the scalar payload, not the aggregate
            raise Rt2Sa3Error(
                "TryTypeMismatch", self.peek()[2],
                f"{what}: `?` yields the {want[1]} payload "
                f"value, not {want[1]} itself")
        t = self.peek()
        if t[0] == "(" and not self.agg_literal_ahead():
            self.next()
            kind, slots = self.agg_value_elems(pre, want, line, what)
            self.expect(")")
            return kind, slots
        if self.agg_call_ahead() is not None:
            self.agg_expr_depth += 1
            try:
                e = self.expr(pre)
            finally:
                self.agg_expr_depth -= 1
            kind = self.agg_kind_of_text(e)
            if kind is None:
                raise Rt2Sa3Error("AggValueUnsupported", line, what)
            self.check_agg_kind(want, kind, line, what)
            return kind, self.agg_slots_of_text(pre, e, kind)
        if self.vec_value_ahead():
            slots = self.vec_value_slots(pre, line, what)
            kind = ("vec", "i64")
            self.check_agg_kind(want, kind, line, what)
            return kind, slots
        if self.pop_ahead():
            # v.pop() in an aggregate context is Option<i64>
            if "Option" not in self.builtins:
                raise Rt2Sa3Error("VecMethodUnsupported",
                                  self.peek()[2],
                                  "pop: Option builtin shadowed")
            slots = self.vec_pop_slots(pre)
            kind = ("payload", "Option")
            self.check_agg_kind(want, kind, line, what)
            return kind, slots
        if self.at_struct_literal():
            sname, _lit, given = self.parse_struct_literal(pre)
            kind = ("struct", sname)
            self.check_agg_kind(want, kind, line, what)
            return kind, [given[f] for f, _ in self.structs[sname]]
        if self.ctor_ahead() is not None:
            ename, slots = self.parse_payload_ctor(pre)
            kind = ("payload", ename)
            self.check_agg_kind(want, kind, line, what)
            return kind, slots
        if t[0] in ("(", "[") and self.agg_literal_ahead():
            akind = "tuple" if t[0] == "(" else "array"
            elems = self.agg_elems(pre, akind, line)
            kind = (akind, len(elems))
            self.check_agg_kind(want, kind, line, what)
            return kind, elems
        if t[0] == "ID" and t[1] == "self" and \
                self.self_info is not None and \
                self.peek(1)[0] in (",", ")", ";", "}", "{"):
            self.next()
            sname, _sk, fields = self.self_info
            kind = ("struct", sname)
            self.check_agg_kind(want, kind, line, what)
            return kind, [fields[f] for f, _ in self.structs[sname]]
        if t[0] == "ID":
            base, ename, n = self.lookup_payload_var(t[1])
            if base is not None and \
                    self.peek(1)[0] in (",", ")", ";", "}", "{"):
                if self.closure_stack and \
                        self.scope_index(t[1]) < \
                        self.closure_stack[-1]["scope_depth"]:
                    raise Rt2Sa3Error(
                        "ClosureCaptureUnsupported", t[2],
                        f"{t[1]}: payload capture not modelled")
                self.next()
                kind = ("payload", ename)
                self.check_agg_kind(want, kind, line, what)
                return kind, [f"{base}_{i}" for i in range(n)]
        if want is not None and self.at_kw("if"):
            return self.agg_if_value(pre, want, line, what)
        if want is not None and self.at_kw("match"):
            lines, slots, arms = self.parse_match(0, agg_kind=want)
            self.check_match_value(arms)
            pre += lines
            return want, slots
        if want is not None and self.at_kw("loop"):
            lines, slots, _ctx = self.loop_lines(
                0, demand_value=True, agg_kind=want)
            pre += lines
            return want, slots
        # fallback expression: aggregate temp/var (materialised
        # call chain the ahead-scan missed, struct var copy...)
        # or a scalar, which is a loud mismatch here.
        self.agg_expr_depth += 1
        try:
            e = self.expr(pre)
        finally:
            self.agg_expr_depth -= 1
        kind = self.agg_kind_of_text(e)
        if kind is not None:
            self.check_agg_kind(want, kind, line, what)
            return kind, self.agg_slots_of_text(pre, e, kind)
        if want is None:
            raise Rt2Sa3Error("AggValueUnsupported", line,
                              f"{what}: not an aggregate value")
        if want[0] == "vec":
            raise Rt2Sa3Error(
                "VecReturnUnsupported"
                if what in ("return", "tail")
                else "VecTypeMismatch", line,
                f"{what}: expected Vec<i64> value")
        name = {"struct": "StructTypeMismatch",
                "payload": "PayloadTypeMismatch",
                "string": "StringTypeMismatch"}.get(
                    want[0], "AggTypeMismatch")
        raise Rt2Sa3Error(name, line,
                          f"{what}: expected "
                          f"{self.agg_kind_name(want)} value")

    def agg_return_lines(self, pad, pre, slots, ctx):
        """Store slots[1:] through the hidden out ptr, return
        slot0. All slot expressions are evaluated (hoisted)
        before any store, so a return value reading the target
        of an earlier slot cannot be clobbered."""
        lines = [pad + l for l in pre]
        vals = []
        for v in slots:
            if not re.fullmatch(r"[A-Za-z_][A-Za-z0-9_]*|-?\d+", v) \
                    or v in self.variant_of:
                tmp = self.fresh()
                lines.append(f"{pad}let {tmp} = {v}")
                v = tmp
            vals.append(v)
        if ctx["out"] is not None:
            for i, v in enumerate(vals[1:]):
                lines.append(f"{pad}store {ctx['out']}+{i * 8}, "
                             f"{v} as i64")
        lines += self.ret_lines(pad, [], vals[0], agg=True)
        return lines

    def agg_bind_value(self, pad, kw, name, line, mut, kind, pre,
                       slots):
        """let-bind aggregate slots under source name."""
        if kind[0] == "struct":
            emitted = self.declare_struct(name, line, kind[1])
            inner = ", ".join(
                f"{f}: {v}" for (f, _), v in
                zip(self.structs[kind[1]], slots))
            return [pad + l for l in pre] + \
                [f"{pad}{kw} {emitted} = {kind[1]} {{ {inner} }}"]
        if kind[0] == "payload":
            base = self.declare_payload(name, line, kind[1], mut)
        elif kind[0] == "string":
            base = self.declare_string(name, line, kind[1], mut)
        elif kind[0] == "vec":
            base = self.declare_vec(name, line, mut)
        else:
            base = self.declare_agg(name, line, kind[0], kind[1],
                                    mut)
        return self.agg_bind_lines(pad, kw, base, pre, slots)

    def agg_store_value(self, pad, name, local, line, kind, pre,
                        slots):
        """Assign aggregate slots to an existing binding."""
        if kind[0] == "struct":
            given = {f: v for (f, _), v in
                     zip(self.structs[kind[1]], slots)}
            return self.struct_field_stores(
                pad, pre, local or name, kind[1], given)
        if kind[0] == "payload":
            base = self.lookup_payload_var(name)[0]
        elif kind[0] == "string":
            base = self.lookup_string(name)[0]
        elif kind[0] == "vec":
            base = self.lookup_vec_var(name)
        else:
            base = self.lookup_agg(name)[0]
        return self.agg_store_lines(pad, base, pre, slots, line)

    @staticmethod
    def agg_assign_slots_lines(pad, targets, slots):
        return [f"{pad}{tgt} = ({v}) + 0"
                for tgt, v in zip(targets, slots)]

    def scope_index(self, name):
        for i in range(len(self.scopes) - 1, -1, -1):
            if name in self.scopes[i]:
                return i
        return -1

    # ---------- batch5 fam-vec: Vec<i64> flat fixed cap
    # Slot layout base_0 = len, base_1..base_16 = elems. Every
    # access is bounded by len (never by cap alone), so stale
    # elems past len (after pop/clear) are unreachable. Overflow
    # traps div-by-zero like array OOB: loud, never a silent drop.
    def declare_vec(self, name, line, mut):
        if name in KEYWORDS:
            raise Rt2Sa3Error("BindingNameReserved", line, name)
        base = self.fresh().replace("__rt_t", "__rt_u")
        if self.scopes:
            self.scopes[-1][name] = base
        if self.closure_stack:
            self.closure_stack[-1]["locals"].add(base)
        if self.binding_kinds:
            self.binding_kinds[-1][name] = "plain"
        self.env_stack[-1][name] = None
        self.vecs[base] = VEC_CAP
        self.agg_mut[base] = mut
        return base

    def lookup_vec_var(self, name):
        emitted = self.lookup_local(name)
        if emitted is not None and emitted in self.vecs:
            return emitted
        return None

    def vec_of_text(self, text):
        core = text.strip().strip("()")
        return core if core in self.vecs else None

    def check_vec_mut(self, base, line, what):
        if not self.agg_mut.get(base, False):
            raise Rt2Sa3Error("ImmutableAssign", line,
                              f"{what} needs a let mut Vec binding")

    def trap_if(self, pre, cond):
        trap = self.fresh()
        pre.append(f"if {cond} {{")
        pre.append(f" let {trap} = 1 / 0")
        pre.append("}")

    def vec_ctor_ahead(self):
        """At Vec::new/with_capacity (incl. Vec::<i64>::.. and
        std::vec::Vec::..)? Returns the assoc name or None."""
        if not self.vec_builtin:
            return None
        toks, i = self.toks, self.i
        if toks[i][0] != "ID" or self.lookup_local(toks[i][1]):
            return None
        segs = [toks[i][1]]
        j = i
        while toks[j + 1][0] == "::" and toks[j + 2][0] == "ID":
            segs.append(toks[j + 2][1]); j += 2
        if len(segs) >= 2 and segs[-2] == "Vec" and \
                segs[-1] in ("new", "with_capacity", "from",
                             "with_capacity_in"):
            if segs[:-2] and segs[:-2] not in (
                    ["std", "vec"], ["alloc", "vec"], ["vec"]):
                return None
            return segs[-1]
        # Vec::<i64>::new()
        if segs == ["Vec"] and toks[j + 1][0] == "::" and \
                toks[j + 2][0] == "<":
            k = j + 3
            if toks[k][0] == "ID" and toks[k + 1][0] == ">" and \
                    toks[k + 2][0] == "::" and \
                    toks[k + 3][0] == "ID" and \
                    toks[k + 3][1] in ("new", "with_capacity"):
                return toks[k + 3][1]
        return None

    def vec_value_ahead(self):
        """Cursor at a Vec value (ctor / vec! / vec var / call to
        a Vec-returning fn)? Only consulted in Vec contexts."""
        t = self.peek()
        if t[0] == "ID" and t[1] == "vec" and \
                self.peek(1)[0] == "!" and self.vec_builtin and \
                self.lookup_local("vec") is None:
            return True
        if self.vec_ctor_ahead() is not None:
            return True
        if t[0] == "ID" and self.lookup_vec_var(t[1]) and \
                self.peek(1)[0] in (";", ",", ")", "}", "]"):
            return True
        if t[0] == "ID" and self.fn_ret.get(t[1]) == ("vec", "i64") and \
                self.peek(1)[0] == "(" and \
                self.lookup_local(t[1]) is None:
            return True
        if t[0] == "(":
            save = self.i
            self.i += 1
            ok = self.vec_value_ahead()
            self.i = save
            return ok
        return False

    def vec_value_terminator(self):
        """Token kind just past a whole Vec value at the cursor
        (ctor / vec! / var / Vec-return call, optionally
        parenthesised), or None. Lets whole-value contexts tell
        `return make();` (Vec value) from `return make().len();`
        (scalar postfix on a materialised Vec temp)."""
        if not self.vec_value_ahead():
            return None
        toks, i = self.toks, self.i
        t = toks[i]
        if t[0] == "(":
            return toks[self._match_bracket(i) + 1][0]
        if t[0] == "ID" and t[1] == "vec" and toks[i + 1][0] == "!":
            return toks[self._match_bracket(i + 2) + 1][0]
        if self.vec_ctor_ahead() is not None:
            j = i
            while toks[j][0] != "(":
                j += 1
            return toks[self._match_bracket(j) + 1][0]
        if t[0] == "ID" and self.lookup_vec_var(t[1]):
            return toks[i + 1][0]
        if t[0] == "ID" and toks[i + 1][0] == "(":
            return toks[self._match_bracket(i + 1) + 1][0]
        return None

    def vec_value_slots(self, pre, line, what):
        """Parse a Vec value at the cursor; return 17 slot texts
        (len first). Side-effecting parts hoist into pre."""
        t = self.peek()
        if t[0] == "(":
            self.next()
            slots = self.vec_value_slots(pre, line, what)
            if self.peek()[0] != ")":
                raise Rt2Sa3Error(
                    "VecValueUnsupported", self.peek()[2],
                    "Vec inside a tuple/other aggregate value")
            self.next()
            return slots
        if t[0] == "ID" and t[1] == "vec" and \
                self.peek(1)[0] == "!" and self.vec_builtin:
            return self.vec_macro_slots(pre, line)
        ctor = self.vec_ctor_ahead()
        if ctor is not None:
            return self.vec_ctor_slots(pre, ctor)
        if t[0] == "ID":
            base = self.lookup_vec_var(t[1])
            if base is not None:
                if self.closure_stack and \
                        self.scope_index(t[1]) < \
                        self.closure_stack[-1]["scope_depth"]:
                    raise Rt2Sa3Error(
                        "ClosureCaptureUnsupported", t[2],
                        f"{t[1]}: Vec capture not modelled")
                self.next()
                return [f"{base}_{i}" for i in range(VEC_SLOTS)]
            if self.fn_ret.get(t[1]) == ("vec", "i64") and \
                    self.peek(1)[0] == "(" and \
                    self.lookup_local(t[1]) is None:
                # unified fam-ret ABI: agg_value_elems eats the
                # call (slot0=len return word, elems via out-ptr)
                _kind, slots = self.agg_value_elems(
                    pre, ("vec", "i64"), line, what)
                return slots
        raise Rt2Sa3Error("VecValueUnsupported", t[2],
                          f"{what}: expected Vec::new / "
                          "Vec::with_capacity / vec![..] / Vec "
                          "variable / Vec-returning call")

    def vec_macro_slots(self, pre, line):
        self.next()  # vec
        self.expect("!")
        if self.peek()[0] != "[":
            raise Rt2Sa3Error("VecMacroUnsupported", line,
                              "only vec![..] form")
        self.next()
        elems = []
        if self.peek()[0] != "]":
            e = self.expr(pre)
            self.check_scalar_text(e, line)
            if self.accept(";"):
                # vec![e; n]: e once, n bounded by cap, trap past
                n_pre = []
                n = self.expr(n_pre)
                self.check_scalar_text(n, line)
                pre += n_pre
                self.expect("]")
                ev, nv = self.fresh(), self.fresh()
                pre.append(f"let {ev} = ({e}) + 0")
                pre.append(f"let {nv} = ({n}) + 0")
                self.trap_if(pre, f"({nv} < 0) | ({nv} > {VEC_CAP})")
                slots = [nv]
                for i in range(VEC_CAP):
                    s = self.fresh()
                    pre.append(f"let mut {s} = 0")
                    pre.append(f"if {i} < {nv} {{")
                    pre.append(f" {s} = {ev} + 0")
                    pre.append("}")
                    slots.append(s)
                return slots
            elems.append(e)
            while self.accept(","):
                if self.peek()[0] == "]":
                    break
                e = self.expr(pre)
                self.check_scalar_text(e, line)
                elems.append(e)
        self.expect("]")
        if len(elems) > VEC_CAP:
            raise Rt2Sa3Error("VecCapacityUnsupported", line,
                              f"vec![..] with {len(elems)} elems "
                              f"past fixed cap {VEC_CAP}")
        return [str(len(elems))] + elems + \
            ["0"] * (VEC_CAP - len(elems))

    def vec_ctor_slots(self, pre, ctor):
        line = self.peek()[2]
        # consume path segments / turbofish up to the assoc name
        while True:
            seg = self.next()
            if seg[1] == ctor and self.peek()[0] == "(":
                break
            if self.peek()[0] == "::" and self.peek(1)[0] == "<":
                self.next(); self.next()  # :: <
                et = self.expect("ID")
                if et[1] != "i64":
                    raise Rt2Sa3Error("VecElemTypeUnsupported",
                                      et[2], f"Vec<{et[1]}>")
                self.expect(">")
                self.expect("::")
                continue
            self.expect("::")
        if ctor == "new":
            self.expect("("); self.expect(")")
            return ["0"] * VEC_SLOTS
        if ctor == "with_capacity":
            self.expect("(")
            e = self.expr(pre)
            self.check_scalar_text(e, line)
            self.expect(")")
            nv = self.fresh()
            pre.append(f"let {nv} = ({e}) + 0")
            self.trap_if(pre, f"({nv} < 0) | ({nv} > {VEC_CAP})")
            return ["0"] * VEC_SLOTS
        raise Rt2Sa3Error("VecMethodUnsupported", line,
                          f"Vec::{ctor}")

    def vec_select(self, pre, base, idx_text, line):
        """Variable-index read bounded by len; OOB traps."""
        idx = idx_text
        if not re.fullmatch(r"[A-Za-z_][A-Za-z0-9_]*|\d+", idx):
            idx = self.fresh()
            pre.append(f"let {idx} = {idx_text}")
        res, ok = self.fresh(), self.fresh_flag()
        pre.append(f"let mut {res} = 0")
        pre.append(f"let mut {ok} = 0")
        for i in range(VEC_CAP):
            pre.append(f"if {idx} == {i} {{")
            pre.append(f" if {i} < {base}_0 {{")
            pre.append(f"  {res} = {base}_{i + 1} + 0")
            pre.append(f"  {ok} = 1")
            pre.append(" }")
            pre.append("}")
        self.trap_if(pre, f"{ok} == 0")
        return f"({res} + 0)"

    def pop_ahead(self):
        t = self.peek()
        return t[0] == "ID" and self.lookup_vec_var(t[1]) and \
            self.peek(1)[0] == "." and \
            self.peek(2)[0] == "ID" and self.peek(2)[1] == "pop" and \
            self.peek(3)[0] == "("

    def vec_pop_slots(self, pre):
        """v.pop() -> Option slots [tag, val]; len decrements
        only when non-empty. Caller checked pop_ahead."""
        name = self.next()
        base = self.lookup_vec_var(name[1])
        self.check_vec_mut(base, name[2], "pop")
        self.next(); self.next()  # . pop
        self.expect("("); self.expect(")")
        tag, val = self.fresh(), self.fresh()
        pre.append(f"let mut {tag} = 0")
        pre.append(f"let mut {val} = 0")
        pre.append(f"if {base}_0 > 0 {{")
        pre.append(f" {tag} = 1")
        for i in range(VEC_CAP):
            pre.append(f" if {base}_0 == {i + 1} {{")
            pre.append(f"  {val} = {base}_{i + 1} + 0")
            pre.append(" }")
        pre.append(f" {base}_0 = {base}_0 - 1")
        pre.append("}")
        return [tag, val]

    def check_scalar_text(self, e, line):
        if self.ty_of(e) is not None:
            raise Rt2Sa3Error("StructValueInExprUnsupported",
                              line, e)
        if self.payload_of_text(e)[0]:
            raise Rt2Sa3Error("PayloadValueUnsupported", line, e)
        if self.vec_of_text(e):
            raise Rt2Sa3Error("VecValueUnsupported", line, e)

    # ---------- batch4: closures
    def capture_value(self, emitted, label, line, scope_idx=None):
        """Name usable for an outer scalar inside the innermost
        closure being parsed; registers by-copy capture params,
        chaining through every enclosing closure whose scope cut
        is inside the binding's scope (nested closure capturing
        a grandparent variable makes the parent capture it too).
        scope_idx None = binding is outside all closures."""
        if not self.closure_stack:
            return emitted
        cur = emitted
        for ctx in self.closure_stack:
            if scope_idx is not None and \
                    ctx["scope_depth"] <= scope_idx:
                continue
            if cur in ctx["capture_map"]:
                cur = ctx["capture_map"][cur]
                continue
            param = f"__rt_cap_{label}"
            k = 1
            while param in self.all_ids or \
                    param in ctx["capture_map"].values():
                k += 1; param = f"__rt_cap_{label}_{k}"
            ctx["capture_map"][cur] = param
            ctx["captures"].append((label, cur, param))
            cur = param
        return cur

    def resolve_closure(self, name):
        emitted = self.lookup_local(name)
        if emitted is not None and emitted in self.closure_defs:
            return self.closure_defs[emitted]
        return None

    def closure_capture_args(self, info, line):
        """Capture argument texts for calling closure info from
        the current parse context."""
        args = []
        for label, emitted, _param in info["captures"]:
            if len(self.closure_stack) > info["depth"]:
                args.append(self.capture_value(emitted, label, line))
            else:
                args.append(emitted)
        return args

    def hoist_args(self, pre, texts):
        out = []
        for a in texts:
            if re.fullmatch(r"[A-Za-z_][A-Za-z0-9_]*|-?\d+", a) \
                    and a not in self.variant_of:
                out.append(a)
            else:
                at = self.fresh()
                pre.append(f"let {at} = {a}")
                out.append(at)
        return out

    def struct_arg_elems(self, pre, sname, line, what):
        """Field value texts for a struct argument / copy source."""
        ahead = self.agg_call_ahead()
        if ahead is not None and \
                self.toks[ahead[1]][0] in (",", ")", ";", "}", "{"):
            _kind, slots = self.agg_value_elems(
                pre, ("struct", sname), line, what)
            return slots
        if self.at_struct_literal():
            name, _lit, given = self.parse_struct_literal(pre)
            if name != sname:
                raise Rt2Sa3Error("StructTypeMismatch", line,
                                  f"{what}: {name} vs {sname}")
            return [given[f] for f, _ in self.structs[sname]]
        t = self.peek()
        if t[0] == "ID" and self.peek(1)[0] in (",", ")", ";", "}"):
            found, vty = self.lookup_var(t[1])
            if found and vty is not None:
                if vty != sname:
                    raise Rt2Sa3Error("StructTypeMismatch", t[2],
                                      f"{what}: {vty} vs {sname}")
                if self.closure_stack and \
                        self.scope_index(t[1]) < \
                        self.closure_stack[-1]["scope_depth"]:
                    raise Rt2Sa3Error(
                        "ClosureCaptureUnsupported", t[2],
                        f"{t[1]}: struct capture not modelled")
                self.next()
                emitted = self.lookup_local(t[1]) or t[1]
                elems = []
                for f, _ in self.structs[sname]:
                    tmp = self.fresh()
                    pre.append(f"let {tmp} = {emitted}.{f}")
                    elems.append(tmp)
                return elems
        e = self.expr(pre)
        ety = self.ty_of(e)
        if ety is None:
            raise Rt2Sa3Error("StructArgUnsupported", line,
                              f"{what}: expected {sname}")
        if ety != sname:
            raise Rt2Sa3Error("StructTypeMismatch", line,
                              f"{what}: {ety} vs {sname}")
        core = e.strip().strip("()")
        if core in self.temp_given:
            return [self.temp_given[core][f]
                    for f, _ in self.structs[sname]]
        elems = []
        for f, _ in self.structs[sname]:
            tmp = self.fresh()
            pre.append(f"let {tmp} = {core}.{f}")
            elems.append(tmp)
        return elems

    def call_args(self, pre, sig, line, fname):
        """Parse `(args)` against a param-kind sig, expanding
        struct/payload args to scalar slots. Returns
        (hoisted scalar arg texts, [(sig index, closure info)]).
        Closure args are not in the hoisted list: a closure-param
        callee is specialised, captures pass as extra args."""
        self.expect("(")
        hoisted, closures = [], []
        for idx, kind in enumerate(sig):
            if idx:
                if not self.accept(","):
                    raise Rt2Sa3Error("CallArity", line,
                                      f"{fname} wants {len(sig)}")
                if self.peek()[0] == ")":
                    raise Rt2Sa3Error("CallArity", line,
                                      f"{fname} wants {len(sig)}")
            if kind[0] == "closure":
                info = self.closure_arg(line, fname, pre)
                if len(info["sig"]) != kind[1]:
                    raise Rt2Sa3Error(
                        "ClosureArity", line,
                        f"{fname} closure param wants {kind[1]} "
                        f"params, got {len(info['sig'])}")
                if len(kind) > 2 and info.get("ret") != kind[2]:
                    raise Rt2Sa3Error(
                        "ClosureTypeMismatch", line,
                        f"{fname} closure param return "
                        f"{self.agg_kind_name(info.get('ret'))} vs "
                        f"{self.agg_kind_name(kind[2])}")
                closures.append((idx, info))
            elif kind[0] == "struct":
                elems = self.struct_arg_elems(pre, kind[1], line,
                                              fname)
                hoisted += self.hoist_args(pre, elems)
            elif kind[0] == "payload":
                _en, slots = self.payload_value_elems(
                    pre, kind[1], line, fname)
                hoisted += self.hoist_args(pre, slots)
            elif kind[0] == "string":
                base = self.parse_string_expr(pre, kind[1], line,
                                              fname)
                hoisted += self.hoist_args(
                    pre, self.string_slots(base))
            elif kind[0] == "vec":
                slots = self.vec_value_slots(pre, line, fname)
                hoisted += self.hoist_args(pre, slots)
            elif kind[0] in ("tuple", "array"):
                raise Rt2Sa3Error(
                    kind[0].capitalize() + "ParamUnsupported", line,
                    fname)
            else:
                e = self.expr(pre)
                self.check_scalar(e, line, fname)
                if self.ty_of(e) is not None:
                    raise Rt2Sa3Error("StructArgUnsupported", line,
                                      fname)
                if self.payload_of_text(e)[0]:
                    raise Rt2Sa3Error("PayloadArgUnsupported", line,
                                      fname)
                ak = self.agg_kind_of_text(e)
                if ak is not None:
                    raise Rt2Sa3Error(
                        ak[0].capitalize() + "ArgUnsupported", line,
                        fname)
                hoisted += self.hoist_args(pre, [e])
        if sig:
            self.accept(",")
        if self.peek()[0] != ")":
            raise Rt2Sa3Error("CallArity", line,
                              f"{fname} wants {len(sig)}")
        self.expect(")")
        return hoisted, closures

    def closure_arg(self, line, fname, pre=None):
        """Closure value in argument position: literal or a
        let-bound closure name. Anything else loud."""
        if self.peek()[0] in ("|", "||") or \
                (self.at_kw("move") and self.peek(1)[0] in ("|", "||")):
            return self.parse_closure_literal(pre)
        t = self.peek()
        if t[0] == "ID":
            info = self.resolve_closure(t[1])
            if info is not None:
                self.next()
                return info
        raise Rt2Sa3Error("ClosureArgUnsupported", line,
                          f"{fname}: expected closure literal or "
                          "let-bound closure")

    def parse_closure_literal(self, snap_pre=None):
        """`[move] |params| [-> ty] body` -> closure info; the
        generated fn (captures as leading params) is appended to
        closure_out. Scalar captures are copied at definition:
        later mutation of the captured variable is not seen, and
        assigning a capture inside is loud (no FnMut write-back)."""
        line = self.peek()[2]
        self.accept("ID", "move")
        self.closure_count += 1
        mangled = f"__rt_cl_{self.closure_count}"
        while mangled in self.all_ids:
            self.closure_count += 1
            mangled = f"__rt_cl_{self.closure_count}"
        params_src = []
        if self.accept("||"):
            pass
        else:
            self.expect("|")
            if self.peek()[0] != "|":
                while True:
                    pmut = bool(self.accept("ID", "mut"))
                    pt = self.peek()
                    if pt[0] in ("(", "[", "&", "&&"):
                        raise Rt2Sa3Error(
                            "ClosureParamUnsupported", pt[2],
                            "only plain [mut] name params")
                    p = self.expect("ID")
                    if p[1] in ("self", "Self", "ref"):
                        raise Rt2Sa3Error("ClosureParamUnsupported",
                                          p[2], p[1])
                    kind = ("scalar", "i64")
                    if self.accept(":"):
                        kind = self.ty()
                    params_src.append((p, pmut, kind))
                    if not self.accept(","): break
                    if self.peek()[0] == "|": break
            self.expect("|")
        ret, ret_kind = "i64", None
        if self.accept("->"):
            if self.peek()[0] == "(" and self.peek(1)[0] == ")":
                self.next(); self.next()
            else:
                tyv = self.ty()
                kind, ret = tyv[0], tyv[1]
                if kind == "vec":
                    raise Rt2Sa3Error("VecReturnUnsupported",
                                      line,
                                      "closure Vec return")
                if kind in self.AGG_KINDS:
                    ret_kind, ret = (kind, ret), "i64"
                elif kind == "closure":
                    raise Rt2Sa3Error("ClosureReturnUnsupported",
                                      line)
        out_name = self.out_param_name() \
            if ret_kind is not None and \
            self.agg_slot_count(ret_kind) > 1 else None
        # parse body in a fresh fn-like scope; outer scopes stay
        # below for capture detection (scope_depth marks the cut)
        ctx = {"locals": set(), "captures": [], "capture_map": {},
               "scope_depth": len(self.scopes),
               "depth": len(self.closure_stack)}
        self.scopes.append({})
        self.binding_kinds.append({})
        saved_env, saved_ctx = self.env_stack, self.ctx
        saved_arm, saved_self = self.arm_tail, self.self_info
        saved_scrut = self.match_scrut
        saved_impl = self.current_impl
        # `?` inside a closure answers to the closure's own
        # return kind, never the enclosing fn's: sync cur_ret/
        # cur_out from the closure ret_kind (None unless the
        # closure is annotated -> Option/Result)
        saved_ret, saved_out = self.cur_ret, self.cur_out
        self.cur_ret = ret_kind[1] if ret_kind is not None and \
            ret_kind[0] == "payload" and \
            ret_kind[1] in self.builtins else None
        self.cur_out = out_name
        self.env_stack = [{}]
        self.ctx, self.arm_tail, self.self_info = [], None, None
        self.match_scrut = None
        self.current_impl = None
        self.closure_stack.append(ctx)
        self.ret_ctx_stack.append(
            {"kind": ret_kind, "out": out_name, "name": mangled})
        params, prologue, sig = [], [], []
        try:
            for p, pmut, kind in params_src:
                sig.append(kind if kind[0] in
                           ("struct", "payload", "closure",
                            "string")
                           else ("scalar",))
                if kind[0] == "struct":
                    emitted = self.declare_struct(p[1], p[2], kind[1])
                    self.env_stack[-1][p[1]] = kind[1]
                    self.env_stack[-1][emitted] = kind[1]
                    vals = []
                    for f, _ in self.structs[kind[1]]:
                        pname = f"__rt_cp_{p[1]}_{f}"
                        params.append(f"{pname}: i64")
                        vals.append(f"{f}: {pname}")
                    kw = "let mut" if pmut else "let"
                    prologue.append(
                        f" {kw} {emitted} = {kind[1]} "
                        f"{{ {', '.join(vals)} }}")
                elif kind[0] == "payload":
                    base = self.declare_payload(p[1], p[2], kind[1],
                                                pmut)
                    n = self.payload_slots(kind[1])
                    kw = "let mut" if pmut else "let"
                    for i in range(n):
                        pname = f"__rt_cp_{p[1]}_{i}"
                        params.append(f"{pname}: i64")
                        prologue.append(
                            f" {kw} {base}_{i} = {pname} + 0")
                elif kind[0] == "string":
                    base = self.declare_string(p[1], p[2], kind[1],
                                               pmut)
                    kw = "let mut" if pmut else "let"
                    for i in range(STR_SLOTS):
                        pname = f"__rt_cp_{p[1]}_{i}"
                        params.append(f"{pname}: i64")
                        prologue.append(
                            f" {kw} {base}_{i} = {pname} + 0")
                elif kind[0] == "closure":
                    raise Rt2Sa3Error("ClosureParamUnsupported",
                                      p[2], "closure param of closure")
                elif kind[0] in ("tuple", "array", "vec"):
                    raise Rt2Sa3Error(
                        kind[0].capitalize() + "ParamUnsupported",
                        p[2], p[1])
                else:
                    self.env_stack[-1][p[1]] = None
                    emitted = self.declare(p[1], p[2])
                    params.append(f"{emitted}: {kind[1]}")
            if self.peek()[0] == "{":
                body = self.block(1, "fn", tail_ok=True)
            elif ret_kind is not None:
                pre = []
                _kind, slots = self.agg_value_elems(
                    pre, ret_kind, line, "closure body")
                body = self.agg_return_lines(
                    " ", pre, slots, self.current_ret_ctx())
            else:
                if self.vec_value_terminator() in \
                        (";", ",", ")", "}"):
                    raise Rt2Sa3Error("ClosureReturnUnsupported",
                                      line, "Vec body value")
                pre = []
                e = self.expr(pre)
                ak = self.agg_kind_of_text(e)
                if ak is not None:
                    raise Rt2Sa3Error(
                        self.agg_return_reject_name(ak),
                        line, e)
                body = self.ret_lines(" ", pre, e)
        finally:
            self.ret_ctx_stack.pop()
            self.closure_stack.pop()
            self.scopes.pop()
            self.binding_kinds.pop()
            self.env_stack, self.ctx = saved_env, saved_ctx
            self.arm_tail, self.self_info = saved_arm, saved_self
            self.match_scrut = saved_scrut
            self.current_impl = saved_impl
            self.cur_ret, self.cur_out = saved_ret, saved_out
        # snapshot captures at definition (by-copy semantics):
        # later mutation of the captured variable is not seen
        if snap_pre is not None:
            snapped = []
            for label, emitted, param in ctx["captures"]:
                snap = self.fresh()
                snap_pre.append(f"let {snap} = {emitted} + 0")
                snapped.append((label, snap, param))
            ctx["captures"] = snapped
        cap_params = [f"{param}: i64"
                      for _l, _e, param in ctx["captures"]]
        if out_name is not None:
            params = params + [f"{out_name}: ptr"]
        self.closure_out.append(
            f"@{mangled}({', '.join(cap_params + params)}) "
            f"-> {ret}:")
        self.closure_out += prologue + body
        self.closure_out.append("")
        return {"mangled": mangled, "sig": sig, "ret": ret_kind,
                "captures": ctx["captures"], "depth": ctx["depth"]}


    def lookup_local(self, name):
        for sc in reversed(self.scopes):
            if name in sc:
                return sc[name]
        return None

    def parse_enum_at(self, i):
        """Parse `enum Name { A, B = 5, C }` at token index i.
        Returns (name, [(variant, value)], next_index). Syntax and
        payload/discriminant rejects only; cross-decl collision
        checks live in prescan_enums (needs every decl first)."""
        toks = self.toks
        line = toks[i][2]
        i += 1  # enum
        if toks[i][0] != "ID":
            raise Rt2Sa3Error("EnumMalformed", toks[i][2],
                              f"expected enum name got {toks[i][1]!r}")
        name, name_line = toks[i][1], toks[i][2]; i += 1
        if name in KEYWORDS or name.startswith(("__sa2_", "L_SA2_")):
            raise Rt2Sa3Error("EnumNameReserved", name_line, name)
        if toks[i][0] == "<":
            raise Rt2Sa3Error("GenericUnsupported", toks[i][2], name)
        if toks[i][0] == ":":
            raise Rt2Sa3Error("EnumReprUnsupported", toks[i][2], name)
        if toks[i][0] == "ID" and toks[i][1] == "where":
            raise Rt2Sa3Error("WhereUnsupported", toks[i][2], name)
        if toks[i][0] != "{":
            raise Rt2Sa3Error("EnumMalformed", toks[i][2],
                              f"expected {{ got {toks[i][1]!r}")
        i += 1
        variants, seen, nxt = [], set(), 0
        while True:
            t = toks[i]
            if t[0] == "}":
                i += 1; break
            if t[0] == "EOF":
                raise Rt2Sa3Error("EnumMalformed", t[2], "unterminated enum")
            if t[0] != "ID":
                raise Rt2Sa3Error("EnumMalformed", t[2],
                                  f"expected variant got {t[1]!r}")
            var, var_line = t[1], t[2]; i += 1
            if var in KEYWORDS or var.startswith(("__sa2_", "L_SA2_")):
                raise Rt2Sa3Error("EnumVariantReserved", var_line, var)
            if var in seen:
                raise Rt2Sa3Error("EnumDuplicateVariant", var_line, var)
            seen.add(var)
            arity, fields = 0, None
            if toks[i][0] == "(":
                i += 1
                while toks[i][0] != ")":
                    tt = toks[i]
                    if tt[0] in ("&", "&&"):
                        raise Rt2Sa3Error("BorrowUnsupported", tt[2], tt[0])
                    if tt[0] != "ID" or (tt[1] not in TYPES and
                                         tt[1] not in self.enums and
                                         tt[1] not in self.builtins):
                        # payload slot is one i64 word; struct/tuple/
                        # container payload would need nested flatten
                        raise Rt2Sa3Error(
                            "EnumPayloadTypeUnsupported", tt[2],
                            f"{name}::{var} payload {tt[1]!r}")
                    arity += 1; i += 1
                    if toks[i][0] == "<":
                        raise Rt2Sa3Error(
                            "EnumPayloadTypeUnsupported", toks[i][2],
                            f"{name}::{var} generic payload")
                    if toks[i][0] == ",":
                        i += 1; continue
                    if toks[i][0] == ")":
                        break
                    raise Rt2Sa3Error("EnumMalformed", toks[i][2],
                                      f"{name}::{var} payload")
                i += 1  # )
                if arity == 0:
                    raise Rt2Sa3Error("EnumPayloadUnsupported", var_line,
                                      f"{name}::{var}() empty payload")
            elif toks[i][0] == "{":
                i += 1
                fields = []
                while toks[i][0] != "}":
                    ft = toks[i]
                    if ft[0] != "ID":
                        raise Rt2Sa3Error("EnumMalformed", ft[2],
                                          f"{name}::{var} field")
                    fname = ft[1]; i += 1
                    if fname in fields:
                        raise Rt2Sa3Error("EnumDuplicateField", ft[2],
                                          fname)
                    if toks[i][0] != ":":
                        raise Rt2Sa3Error("EnumMalformed", toks[i][2],
                                          f"{name}::{var}.{fname}")
                    i += 1
                    tt = toks[i]
                    if tt[0] != "ID" or (tt[1] not in TYPES and
                                         tt[1] not in self.enums):
                        raise Rt2Sa3Error(
                            "EnumPayloadTypeUnsupported", tt[2],
                            f"{name}::{var}.{fname} {tt[1]!r}")
                    fields.append(fname); i += 1
                    if toks[i][0] == ",":
                        i += 1; continue
                    if toks[i][0] == "}":
                        break
                    raise Rt2Sa3Error("EnumMalformed", toks[i][2],
                                      f"{name}::{var} fields")
                i += 1  # }
                arity = len(fields)
                if arity == 0:
                    raise Rt2Sa3Error("EnumPayloadUnsupported", var_line,
                                      f"{name}::{var} empty fields")
            if toks[i][0] == "=" and arity:
                raise Rt2Sa3Error("EnumDiscriminantUnsupported",
                                  toks[i][2],
                                  f"{name}::{var} payload discriminant")
            if toks[i][0] == "=":
                i += 1
                sign = -1 if toks[i][0] == "-" else 1
                if sign < 0:
                    i += 1
                if toks[i][0] != "INT":
                    raise Rt2Sa3Error("EnumDiscriminantUnsupported",
                                      toks[i][2], f"{name}::{var}")
                nxt = sign * int(toks[i][1]); i += 1
                if toks[i][0] in ("+", "-", "*", "/", "%", "<<", ">>",
                                  "&", "^", "|", "(", "."):
                    raise Rt2Sa3Error("EnumDiscriminantUnsupported",
                                      toks[i][2], f"{name}::{var}")
            if not I64_MIN <= nxt <= I64_MAX:
                raise Rt2Sa3Error("EnumDiscriminantOutOfRange",
                                  var_line, f"{name}::{var} = {nxt}")
            variants.append((var, nxt, arity, fields))
            nxt += 1
            if toks[i][0] == ",":
                i += 1; continue
            if toks[i][0] == "}":
                continue
            raise Rt2Sa3Error("EnumMalformed", toks[i][2],
                              f"expected , or }} got {toks[i][1]!r}")
        if not variants:
            raise Rt2Sa3Error("EnumEmpty", line, name)
        return name, variants, i

    def prescan_enums(self):
        """Collect top-level enum decls before parsing items, so a
        fn may use an enum declared later in the source. Nested
        enum (brace depth > 0) is a loud reject: hoisting it would
        leak its scope."""
        decls, i, depth = [], 0, 0
        toks = self.toks
        while toks[i][0] != "EOF":
            t = toks[i]
            if t[0] == "ID" and t[1] == "enum":
                if depth > 0:
                    raise Rt2Sa3Error("EnumNestedUnsupported", t[2])
                name, variants, i = self.parse_enum_at(i)
                decls.append((name, variants, t[2]))
                continue
            if t[0] == "{":
                depth += 1
            elif t[0] == "}":
                depth -= 1
            i += 1
        enum_names = {name for name, _, _ in decls}
        for name, variants, line in decls:
            if name in self.enums:
                raise Rt2Sa3Error("EnumRedefinition", line, name)
            self.enums[name] = {v: val for v, val, _, _ in variants}
            self.enum_payloads[name] = {
                v: (ar, fl) for v, _, ar, fl in variants}
            if any(ar for _, _, ar, _ in variants):
                self.payload_enums.add(name)
            self.enum_order.append(name)
            for var, val, _ar, _fl in variants:
                if var in enum_names:
                    raise Rt2Sa3Error("EnumVariantCollidesEnum", line, var)
                if var in ("RESULT_OK", "RESULT_ERR"):
                    # sa3 pre-seeds these consts; a variant would
                    # silently overwrite the Result tag values.
                    raise Rt2Sa3Error("EnumVariantCollidesConst", line, var)
                if var in self.variant_of:
                    # sa3 bare variants share one global const table,
                    # so even qualified-only duplicates cannot lower.
                    raise Rt2Sa3Error(
                        "EnumVariantCollidesVariant", line,
                        f"{var} in {self.variant_of[var][0]} and {name}")
                self.variant_of[var] = (name, val)

    # ---------- generic-shape detection (fam6: reject loudly, never
    # misread <...> as comparison/shift; monomorphisation is later)
    @staticmethod
    def type_like(name):
        """Primitive type, CamelCase type, or single-letter type param.
        SCREAMING constants (MAX) and lowercase vars are NOT type-like,
        so `a < MAX > (c)` / `a < b > (c)` stay comparisons."""
        if name in TYPES:
            return True
        return name[:1].isupper() and not (len(name) > 1 and name.isupper())

    def generic_call_ahead(self, start):
        """True if toks[start:] is `<args>` (or `<<..>>` nested
        spelling) forming a generic instantiation in expression
        position, which must not be parsed as comparison/shift:
        `id<i64>(1)`, `id<i64> - 1` and `id<i64> y` would otherwise
        silently compile as `(id < i64) > rhs`. Args are type-like
        names, paths, nested <...>, container/fn/dyn type forms, or
        const literals; a lowercase variable arg means it really is
        a comparison, so bail out. Const-only args (`id<3>`) count
        only when followed by `(`, `::` or `{`, so the chained
        comparison `x < 3 > y` keeps its old reading."""
        toks, i, depth = self.toks, start, 0
        if toks[i][0] == "<<":
            depth, i = 2, i + 1
        elif toks[i][0] == "<":
            depth, i = 1, i + 1
        else:
            return False
        expect_arg, saw_type = True, False
        while i < len(toks):
            kind, val = toks[i][0], toks[i][1]
            if kind == "EOF":
                return False
            if expect_arg:
                if kind == "INT" or (kind == "ID" and val in ("true", "false")):
                    i += 1; expect_arg = False; continue
                if kind == "-" and toks[i + 1][0] == "INT":
                    i += 2; expect_arg = False; continue
                if kind in ("&", "*") or (kind == "ID" and val in
                        ("const", "mut", "dyn", "impl", "fn", "unsafe")):
                    # &T / *const T / dyn Trait / fn(..) arg prefix;
                    # the following atom decides (a < &b> bails on b)
                    i += 1; continue
                if kind in ("[", "(", "{"):
                    j = self.type_span_end(i)
                    if j is None:
                        return False
                    if kind != "{":
                        saw_type = True
                    i, expect_arg = j, False; continue
                if kind != "ID":
                    return False
                # path arg std::vec::Vec<..>: lowercase segments ok
                # only when followed by :: ; final segment type-like
                while toks[i + 1][0] == "::" and toks[i + 2][0] == "ID":
                    i += 2
                if not self.type_like(toks[i][1]):
                    return False
                saw_type = True
                i += 1; expect_arg = False; continue
            if kind == "<":
                depth += 1; i += 1; expect_arg = True; continue
            if kind == "<<":
                depth += 2; i += 1; expect_arg = True; continue
            if kind in (",", "+", ":", "=", "->"):
                # arg separator, bound `T: Clone + Send`, assoc
                # `Item = i64`, fn-pointer return `fn(..) -> T`
                i += 1; expect_arg = True; continue
            if kind == ">":
                depth -= 1; i += 1
            elif kind == ">>":
                depth -= 2; i += 1
            else:
                return False
            if depth == 0:
                return saw_type or toks[i][0] in ("(", "::", "{")
            if depth < 0:
                return False
            expect_arg = False
        return False

    def type_span_end(self, start):
        """Index just past a balanced [..]/(..)/{..} type-arg span,
        or None if it reads as an expression instead: `[i64; 3]`,
        `(i64, i64)`, `{3}` are type/const args, `(b)`/`(MAX)` are
        parenthesised comparison operands and must bail out."""
        toks = self.toks
        open_kind = toks[start][0]
        close = {"[": "]", "(": ")", "{": "}"}[open_kind]
        if open_kind == "[":
            nxt = toks[start + 1]
            if not (nxt[0] in ("[", "(", "&") or
                    (nxt[0] == "ID" and self.type_like(nxt[1]))):
                return None
        i, depth = start + 1, 1
        while i < len(toks):
            kind, val = toks[i][0], toks[i][1]
            if kind == "EOF":
                return None
            if kind == open_kind:
                depth += 1
            elif kind == close:
                depth -= 1
                if depth == 0:
                    return i + 1
            elif open_kind == "(" and kind == "ID" and \
                    not self.type_like(val) and \
                    toks[i + 1][0] != "::" and val not in (
                        "fn", "dyn", "impl", "mut", "const",
                        "true", "false"):
                return None
            i += 1
        return None

    def header_has_generic(self):
        """struct/enum/impl/trait header (up to `{` or `;`) carries
        <...> or a where clause. Body contents are past the `{`, so
        `struct S { x: Vec<i64> }` stays plain StructUnsupported."""
        i = self.i + 1
        while i < len(self.toks):
            kind, val = self.toks[i][0], self.toks[i][1]
            if kind in ("{", ";", "EOF"):
                return False
            if kind == "<" or (kind == "ID" and val == "where"):
                return True
            i += 1
        return False

    def const_generic_ahead(self):
        """fn name<const N: usize> / <T, const N: usize>: a `const`
        inside the <...> right after the fn name."""
        i, depth = self.i, 0
        while i < len(self.toks):
            kind, val = self.toks[i][0], self.toks[i][1]
            if kind == "<":
                depth += 1
            elif kind == ">":
                depth -= 1
                if depth == 0:
                    return False
            elif kind == ">>":
                depth -= 2
                if depth <= 0:
                    return False
            elif kind == "ID" and val == "const" and depth >= 1:
                return True
            elif kind in ("{", ";", "EOF"):
                return False
            i += 1
        return False

    # ---------- struct type tracking (validation only; mutability
    # is the sa3 layer's job, deliberately not checked here)
    def lookup_var(self, name):
        for env in reversed(self.env_stack):
            if name in env: return True, env[name]
        return False, None

    def ty_of(self, text):
        """Struct type name of an emitted expr text, or None (scalar).
        Struct values only ever appear as a tracked var or a hoisted
        literal temp, so name lookup is exact."""
        m = re.fullmatch(r"\(+([A-Za-z_][A-Za-z0-9_]*)\)+", text.strip())
        name = m.group(1) if m else text.strip()
        if not re.fullmatch(r"[A-Za-z_][A-Za-z0-9_]*", name):
            return None
        if name in self.temp_ty: return self.temp_ty[name]
        return self.lookup_var(name)[1]

    def check_field(self, recv, field, line):
        """Validate recv.field; return recv's struct type name."""
        found, ty = self.lookup_var(recv)
        if not found:
            raise Rt2Sa3Error("StructFieldReceiverUnknown", line, recv)
        if ty is None:
            raise Rt2Sa3Error("StructFieldOnScalar", line, recv)
        if field not in [f for f, _ in self.structs[ty]]:
            raise Rt2Sa3Error("StructUnknownField", line, f"{ty}.{field}")
        return ty

    def parse_struct_literal(self, pre):
        """Parse `Name { f: expr, g, ... }` at the cursor; return
        (name, sa3 literal text in declaration field order). Field
        value pre-statements are appended to pre. sa3 zero-fills
        missing fields silently, so completeness is checked here."""
        name_tok = self.expect("ID")
        name = name_tok[1]
        self.expect("{")
        saved, self.no_struct_lit = self.no_struct_lit, False
        given = {}
        while self.peek()[0] != "}":
            if self.peek()[0] in (".", ".."):
                raise Rt2Sa3Error("StructUpdateUnsupported",
                                  self.peek()[2], name)
            f = self.expect("ID")
            if f[1] in given:
                raise Rt2Sa3Error("StructLiteralDuplicateField", f[2], f[1])
            if f[1] not in [x for x, _ in self.structs[name]]:
                raise Rt2Sa3Error("StructUnknownField", f[2],
                                  f"{name}.{f[1]}")
            if self.accept(":"):
                v = self.expr(pre)
            else:
                self.check_for_scope(f[1], f[2])
                v = self.lookup_local(f[1]) or f[1]  # shorthand {x}
            # sa3 struct literal stores field values verbatim: an
            # enum variant there would reach SA unresolved.
            q = re.fullmatch(r"([A-Za-z_][A-Za-z0-9_]*)\."
                             r"([A-Za-z_][A-Za-z0-9_]*)", v.strip())
            if q and q.group(1) in self.enums:
                v = str(self.enums[q.group(1)][q.group(2)])
            elif v.strip() in self.variant_of and \
                    self.lookup_local(v.strip()) is None:
                v = str(self.variant_of[v.strip()][1])
            if self.ty_of(v) is not None or \
                    self.agg_kind_of_text(v) is not None:
                raise Rt2Sa3Error("StructFieldTypeMismatch", f[2],
                                  f"{name}.{f[1]} is i64-class")
            given[f[1]] = v
            if not self.accept(","): break
        self.expect("}")
        self.no_struct_lit = saved
        missing = [f for f, _ in self.structs[name] if f not in given]
        if missing:
            raise Rt2Sa3Error("StructMissingField", name_tok[2],
                              f"{name} missing {', '.join(missing)}")
        inner = ", ".join(f"{f}: {given[f]}" for f, _ in self.structs[name])
        return name, f"{name} {{ {inner} }}", given

    def at_struct_literal(self):
        t = self.peek()
        return t[0] == "ID" and t[1] in self.structs and \
            self.peek(1)[0] == "{"
    def fresh_flag(self):
        while True:
            self.tmp += 1
            name = f"__rt_b{self.tmp}"
            if name not in self.all_ids:
                return name


    def lookup_kind(self, name):
        for sc in reversed(self.binding_kinds):
            if name in sc:
                return sc[name]
        return "plain"

    def check_for_scope(self, name, line):
        if name in self.expired_for and \
                all(name not in sc for sc in self.scopes):
            raise Rt2Sa3Error("ForVarOutOfScope", line,
                              f"{name} is only in scope inside its for body")

    def bind_lines(self, pad, kw, name, pre, e):
        """`kw name = e` with call-hoist pre-lines; a bare call temp is
        renamed in place (copying it trips SA UseAfterMove, REJECTS.md)."""
        if pre and re.fullmatch(r"__rt_t\d+", e) and \
           pre[-1].startswith(f"let {e} = "):
            pre = pre[:-1] + [f"{kw} {name} = " + pre[-1][len(e) + 7:]]
            return [pad + l for l in pre]
        return [pad + l for l in pre] + [f"{pad}{kw} {name} = {e}"]

    def assign_lines(self, pad, target, pre, e):
        """Bare `target = e`, same call-temp rename as bind_lines."""
        if pre and re.fullmatch(r"__rt_t\d+", e) and \
           pre[-1].startswith(f"let {e} = "):
            pre = pre[:-1] + [f"{target} = " + pre[-1][len(e) + 7:]]
            return [pad + l for l in pre]
        return [pad + l for l in pre] + [f"{pad}{target} = {e}"]

    # ---------- expressions: returns sa3 expr text, hoisting calls
    # into pre-statements appended to `pre` (list of sa3 lines).
    def expr(self, pre, min_prec=0, stop_range=False):
        lhs = self.unary(pre)
        # rt precedence: || loosest, then &&, then comparison, then
        # bitwise (& tighter than ^ tighter than |, all tighter than
        # comparison: `a & b == 0` is `(a & b) == 0`), shift, add, mul.
        prec = {"||": 0, "&&": 1, "==": 2, "!=": 2, "<": 3, "<=": 3,
                ">": 3, ">=": 3, "|": 4, "^": 5, "&": 6, "<<": 7,
                ">>": 7, "+": 8, "-": 8, "*": 9, "/": 9, "%": 9}
        while True:
            t = self.peek()
            if t[0] in ("&&", "||") and prec[t[0]] >= min_prec:
                op = self.next()[0]
                self.sc_count += 1
                # rhs pre-statements go in a SEPARATE list: they must
                # only execute when lhs does not decide the result.
                # lhs itself is already evaluated (its calls are in
                # `pre`, its pure text is read once into res).
                rhs_pre = []
                rhs = self.expr(rhs_pre, prec[op] + 1)
                if self.is_string_text(lhs) or \
                        self.is_string_text(rhs):
                    raise Rt2Sa3Error("StringCondUnsupported",
                                      t[2], op)
                self.reject_agg_scalar(lhs, t[2], op)
                self.reject_agg_scalar(rhs, t[2], op)
                res = self.fresh()
                pre.append(f"let mut {res} = (({lhs}) != 0)")
                guard = f"{res} != 0" if op == "&&" else f"{res} == 0"
                pre.append(f"if {guard} {{")
                pre += [" " + l for l in rhs_pre]
                pre.append(f" {res} = (({rhs}) != 0)")
                pre.append("}")
                lhs = res
                continue
            if t[0] == "?":
                raise Rt2Sa3Error("TryUnsupported", t[2])
            if t[0] in ("..", "..="):
                if stop_range:
                    return lhs
                raise Rt2Sa3Error("RangeUnsupported", t[2],
                                  "range only as for iterable")
            if t[0] == ".":
                if self.stop_at_bytes and self.peek(1)[0] == "ID" \
                        and self.peek(1)[1] in ("bytes",
                                                "as_bytes"):
                    return lhs
                # x.foo::<T>() / x.foo<T>() are generic instantiations,
                # name them so, not plain method access
                if self.peek(1)[0] == "ID" and self.peek(2)[0] == "::" \
                        and self.peek(3)[0] == "<":
                    raise Rt2Sa3Error("TurbofishUnsupported", t[2],
                                      self.peek(1)[1] + "::<...>")
                if self.peek(1)[0] == "ID" and \
                        self.peek(2)[0] in ("<", "<<") and \
                        self.generic_call_ahead(self.i + 2):
                    raise Rt2Sa3Error("GenericUnsupported", t[2],
                                      self.peek(1)[1] + "<...>")
                raise Rt2Sa3Error("MethodOrFieldUnsupported", t[2])
            if t[0] == "[":
                raise Rt2Sa3Error("IndexUnsupported", t[2])
            if t[0] == "ID" and t[1] == "as":
                # `as` binds tighter than * / % (Rust precedence);
                # lhs here is already a unary operand.
                if self.is_string_text(lhs):
                    raise Rt2Sa3Error("StringCastUnsupported",
                                      t[2], "string as ...")
                self.next()
                lhs = self.cast(lhs)
                continue
            if t[0] not in prec or prec[t[0]] < min_prec:
                return lhs
            op = self.next()[0]
            if self.is_string_text(lhs) and op in ("==", "!=", "+") \
                    and self.peek()[0] == "&" and \
                    self._str_ahead_at(self.i + 1):
                self.next()  # &str operand: flat copy, & is erased
            rhs = self.expr(pre, prec[op] + 1, stop_range=stop_range)
            lb, rb = self.is_string_text(lhs), \
                self.is_string_text(rhs)
            if lb or rb:
                if op in ("==", "!="):
                    if not (lb and rb):
                        raise Rt2Sa3Error(
                            "StringTypeMismatch", t[2],
                            f"{op} between string and scalar")
                    if (self.strings[lb] == "bytes") != \
                            (self.strings[rb] == "bytes"):
                        raise Rt2Sa3Error(
                            "StringTypeMismatch", t[2],
                            f"{op} between byte string and str")
                    eq = self.string_eq(pre, lb, rb)
                    lhs = eq if op == "==" else f"({eq} == 0)"
                    continue
                if op == "+":
                    if not lb or self.strings[lb] != "String":
                        raise Rt2Sa3Error(
                            "StringConcatUnsupported", t[2],
                            "only String + &str concatenates")
                    if not rb:
                        raise Rt2Sa3Error(
                            "StringTypeMismatch", t[2],
                            "String + scalar")
                    self.check_string_kind(
                        "str", self.strings[rb], t[2], "concat")
                    tmp_base = self.copy_string(pre, lb, "String")
                    self.append_string(pre, tmp_base, rb, t[2])
                    lhs = tmp_base
                    continue
                raise Rt2Sa3Error("StringOpUnsupported", t[2], op)
            if self.ty_of(lhs) is not None or self.ty_of(rhs) is not None:
                raise Rt2Sa3Error("StructValueInExprUnsupported", t[2], op)
            if self.payload_of_text(lhs)[0] or \
                    self.payload_of_text(rhs)[0]:
                raise Rt2Sa3Error("PayloadValueUnsupported", t[2], op)
            self.reject_agg_scalar(lhs, t[2], op)
            self.reject_agg_scalar(rhs, t[2], op)
            lhs = f"{lhs} {op} {rhs}" if min_prec == 0 else \
                  f"({lhs} {op} {rhs})"

    def cast(self, lhs):
        """`lhs as T` already consumed `as`; parse T, return sa3 text.
        Every form is fully parenthesised so it is atomic as an
        operand. Identity keeps parens: `let y = (x)` expands to
        `y = add x, 0`, avoiding the SA copy/move trap on call
        temporaries (see REJECTS.md)."""
        self.reject_agg_scalar(lhs, self.peek()[2], "as")
        t = self.next()
        if t[0] == "&":
            raise Rt2Sa3Error("CastReferenceUnsupported", t[2], "&T")
        if t[0] == "*":
            raise Rt2Sa3Error("CastPointerUnsupported", t[2], "*T")
        if t[0] != "ID":
            raise Rt2Sa3Error("CastUnsupported", t[2], repr(t[1]))
        name = t[1]
        if name in self.type_params:
            return f"({lhs})"
        while name in self.aliases:
            name = self.aliases[name]
        if name in CAST_FLOAT:
            raise Rt2Sa3Error("CastFloatUnsupported", t[2], name)
        if self.peek()[0] in ("::", "<"):
            raise Rt2Sa3Error("CastUnsupported", t[2], name)
        if name in CAST_IDENTITY:
            return f"({lhs})"
        if name == "bool":
            return f"(({lhs}) != 0)"
        if name in CAST_MASK:
            return f"(({lhs}) & {CAST_MASK[name]})"
        if name in CAST_SIGN:
            mask, sign = CAST_SIGN[name]
            # sign extension without shifts: SA shr arithmetic-vs-
            # logical is not established here, do not guess it.
            return f"(((({lhs}) & {mask}) ^ {sign}) - {sign})"
        raise Rt2Sa3Error("CastUnsupported", t[2], name)

    def unary(self, pre):
        t = self.peek()
        if t[0] in ("-", "!"):
            self.next()
            v = self.unary(pre)
            if self.is_string_text(v):
                raise Rt2Sa3Error("StringOpUnsupported", t[2], t[0])
            self.reject_agg_scalar(v, t[2], t[0])
            return f"(0 - {v})" if t[0] == "-" else f"({v} == 0)"
        if t[0] == "&" and self._str_ahead_at(self.i + 1):
            # &s / &"x" / &String::from(..): flat copy, & erased.
            # &mut and non-string borrows stay loud below.
            self.next()
            return self.atom(pre)
        if t[0] in ("&", "&&"):
            raise Rt2Sa3Error("BorrowUnsupported", t[2], t[0])
        if t[0] == "*":
            raise Rt2Sa3Error("DerefUnsupported", t[2])
        if t[0] in ("|", "||"):
            raise Rt2Sa3Error("ClosureUnsupported", t[2],
                              "closure only as let binding or "
                              "closure-param argument")
        return self.atom(pre)

    def atom(self, pre):
        """Primary plus postfix: struct field read (hoisted temp,
        sa3 takes field read only as whole RHS), tuple index,
        array index (const direct, variable if-chain select),
        array .len(), impl method call, and batch5 `?` on an
        Option/Result operand (payload var, constructor, or
        Option/Result-returning call, optionally parenthesised).
        A payload base text never escapes atom() into a scalar
        context: without a following `?` or `.method` it rejects
        here, except inside `(operand)?` (outer atom consumes
        the postfix) or an aggregate context (agg_expr_depth,
        fam-ret let/return/arg value positions)."""
        if self.ctor_ahead() is not None:
            ename, slots = self.parse_payload_ctor(pre)
            text = self.bind_payload_slots(pre, ename, slots)
        elif self.payload_call_ahead() is not None:
            ename, slots = self.parse_payload_call(pre)
            text = self.bind_payload_slots(pre, ename, slots)
        elif self.peek()[0] == "(" and \
                self.toks[self._match_bracket(self.i) + 1][0] \
                in ("?", "."):
            self.next()
            self.paren_operand += 1
            try:
                text = self.expr(pre)
            finally:
                self.paren_operand -= 1
            self.expect(")")
            text = f"({text})"
        else:
            text = self.primary(pre)
        seen_field = False
        while True:
            if self.peek()[0] == "?":
                qt = self.next()
                core = text.strip().strip("()")
                if core in self.payloads:
                    ename, n = self.payloads[core]
                    text = self.try_lower(
                        pre, ename,
                        [f"{core}_{i}" for i in range(n)], qt[2])
                    seen_field = True
                    continue
                if self.cur_ret is not None:
                    raise Rt2Sa3Error(
                        "TryTypeMismatch", qt[2],
                        f"`?` on a scalar value inside a fn "
                        f"returning {self.cur_ret}")
                raise Rt2Sa3Error(
                    "TryUnsupported", qt[2],
                    "`?` only on Option/Result inside a fn "
                    "returning Option/Result")
            if self.peek()[0] == "[":
                br = self.next()
                core = text.strip().strip("()")
                base, kind, n = self.lookup_agg(core) \
                    if re.fullmatch(r"[A-Za-z_][A-Za-z0-9_]*", core) \
                    else (None, None, None)
                # lookup_agg keys on source name; core may be base
                if base is None and core in self.arrays:
                    base, kind, n = core, "array", self.arrays[core]
                if core in self.vecs:
                    base, kind = core, "vec"
                if kind not in ("array", "vec"):
                    raise Rt2Sa3Error(
                        "IndexUnsupported", br[2],
                        "string index unsupported; use bytes()"
                        if core in self.strings else
                        "index only on a fixed array or Vec var")
                idx_pre = []
                idx = self.expr(idx_pre)
                self.reject_agg_scalar(idx, br[2], "index")
                self.expect("]")
                pre += idx_pre
                if kind == "vec":
                    if re.fullmatch(r"\d+", idx.strip()):
                        i = int(idx.strip())
                        if i >= VEC_CAP:
                            raise Rt2Sa3Error(
                                "VecIndexOutOfBounds", br[2],
                                f"{i} >= cap {VEC_CAP}")
                        self.trap_if(pre, f"{i} >= {base}_0")
                        text = f"({base}_{i + 1} + 0)"
                    else:
                        text = self.vec_select(pre, base, idx,
                                               br[2])
                elif re.fullmatch(r"\d+", idx.strip()):
                    i = int(idx.strip())
                    if i >= n:
                        raise Rt2Sa3Error("ArrayIndexOutOfBounds",
                                          br[2], f"{i} >= {n}")
                    text = f"({base}_{i} + 0)"
                else:
                    text = self.array_select(pre, base, n, idx, br[2])
                seen_field = True
                continue
            if self.peek()[0] != ".":
                break
            dot = self.next()
            if self.peek()[0] == "INT":
                it = self.next()
                core = text.strip().strip("()")
                base, kind, n = (core, "tuple", self.tuples[core]) \
                    if core in self.tuples else (None, None, None)
                if kind != "tuple":
                    # source-name form: scopes map name -> base, but
                    # primary already returned the emitted base
                    raise Rt2Sa3Error("TupleIndexUnsupported", dot[2],
                                      core)
                i = int(it[1])
                if i >= n:
                    raise Rt2Sa3Error("TupleIndexOutOfBounds", dot[2],
                                      f"{i} >= {n}")
                text = f"({base}_{i} + 0)"
                seen_field = True
                continue
            f = self.expect("ID")
            core = text.strip().strip("()")
            if self.stop_at_bytes and core in self.strings and \
                    f[1] in ("bytes", "as_bytes"):
                self.i -= 2  # leave .bytes() for for_stmt
                break
            if self.peek()[0] == "::" and self.peek(1)[0] == "<":
                raise Rt2Sa3Error("TurbofishUnsupported", f[2],
                                  f[1] + "::<...>")
            if self.peek()[0] in ("<", "<<") and \
                    self.generic_call_ahead(self.i):
                raise Rt2Sa3Error("GenericUnsupported", f[2],
                                  f[1] + "<...>")
            core = text.strip().strip("()")
            if self.peek()[0] == "(":
                # method call: array .len() or impl method
                if f[1] == "len" and core in self.arrays:
                    self.next(); self.expect(")")
                    text = str(self.arrays[core])
                    seen_field = True
                    continue
                text = self.method_call(pre, core, f)
                seen_field = True
                continue
            if core in self.strings:
                raise Rt2Sa3Error("StringFieldUnsupported", f[2],
                                  f[1])
            if seen_field:
                raise Rt2Sa3Error("StructFieldChainUnsupported", f[2], f[1])
            if core == "__rt_self" and self.self_info is not None:
                sname, _kind, fields = self.self_info
                if f[1] not in fields:
                    raise Rt2Sa3Error("StructUnknownField", f[2],
                                      f"{sname}.{f[1]}")
                text = f"({fields[f[1]]} + 0)"
                seen_field = True
                continue
            m = re.fullmatch(r"\(+([A-Za-z_][A-Za-z0-9_]*)\)+", text.strip())
            recv = m.group(1) if m else text
            ty = self.ty_of(recv)
            if ty is None:
                found, _ = self.lookup_var(recv)
                raise Rt2Sa3Error(
                    "StructFieldOnScalar" if found
                    else "StructFieldReceiverUnknown", f[2], recv)
            if f[1] not in [x for x, _ in self.structs[ty]]:
                raise Rt2Sa3Error("StructUnknownField", f[2],
                                  f"{ty}.{f[1]}")
            tmp = self.fresh()
            pre.append(f"let {tmp} = {recv}.{f[1]}")
            text, seen_field = tmp, True
        if text.strip().strip("()") == "__rt_self":
            raise Rt2Sa3Error("SelfValueUnsupported", self.peek()[2],
                              "bare self value; use self.field")
        core = text.strip().strip("()")
        if core in self.payloads and self.paren_operand == 0 \
                and self.agg_expr_depth == 0:
            raise Rt2Sa3Error(
                "PayloadValueUnsupported", self.peek()[2],
                f"{self.payloads[core][0]} value only as "
                "let/assign/arg/match scrutinee/return value, "
                "method receiver, or `?` operand")
        return text

    def string_method(self, pre, base, f):
        """s.len()/is_empty()/to_string()/to_owned()/clone()/
        push(c)/push_str(t)/clear() on a flattened string base.
        push/push_str/clear need a mut String binding (temps from
        String::from/to_string/concat are mut String)."""
        kind = self.strings[base]
        meth = f[1]
        if meth in ("len", "is_empty"):
            self.expect("("); self.expect(")")
            return f"({base}_0 + 0)" if meth == "len" \
                else f"({base}_0 == 0)"
        if meth in ("to_string", "to_owned", "clone"):
            self.expect("("); self.expect(")")
            if kind == "bytes" and meth != "clone":
                raise Rt2Sa3Error("MethodUnsupported", f[2],
                                  f"bytes.{meth}")
            return self.copy_string(
                pre, base, kind if meth == "clone" else "String")
        if meth in ("bytes", "as_bytes"):
            raise Rt2Sa3Error(
                "StringBytesUnsupported", f[2],
                f"{meth}() only as a for iterable")
        if meth in ("push", "push_str", "clear"):
            if kind != "String":
                raise Rt2Sa3Error(
                    "StringMutateUnsupported", f[2],
                    f"{meth} on {kind}; only String mutates")
            if not self.agg_mut.get(base, False):
                raise Rt2Sa3Error("ImmutableAssign", f[2],
                                  f"{meth} on immutable String")
            self.expect("(")
            if meth == "clear":
                self.expect(")")
                pre.append(f"{base}_0 = 0")
            elif meth == "push":
                e = self.expr(pre)
                self.check_scalar(e, f[2], "push")
                self.expect(")")
                self.push_char(pre, base, e, f[2])
            else:
                src = self.parse_string_expr(pre, "str", f[2],
                                             "push_str")
                self.expect(")")
                self.append_string(pre, base, src, f[2])
            return "(0 + 0)"
        raise Rt2Sa3Error("MethodUnsupported", f[2],
                          f"{kind}.{meth}")

    def method_call(self, pre, recv_core, f):
        """recv.method(args): impl method on a struct var (self
        fields by value), or Option/Result/payload tag methods."""
        if recv_core in self.payloads:
            return self.payload_method(pre, recv_core, f)
        if recv_core in self.strings:
            return self.string_method(pre, recv_core, f)
        if recv_core in self.vecs:
            return self.vec_method(pre, recv_core, f)
        is_self = recv_core == "__rt_self" and \
            self.self_info is not None
        ty = self.self_info[0] if is_self else self.ty_of(recv_core)
        if ty is None or (ty, f[1]) not in self.methods:
            raise Rt2Sa3Error("MethodUnsupported", f[2], f[1])
        info = self.methods[(ty, f[1])]
        if info.get("ambiguous"):
            raise Rt2Sa3Error(
                "TraitMethodAmbiguous", f[2],
                f"{ty}.{f[1]} from traits "
                + ", ".join(info["ambiguous"])
                + "; call Trait::" + f[1] + "(recv, ...)")
        if info.get("ret") == ("vec", "i64"):
            raise Rt2Sa3Error("VecReturnUnsupported", f[2],
                              f"{ty}::{f[1]} impl Vec return")
        if info["self_kind"] is None:
            raise Rt2Sa3Error("MethodUnsupported", f[2],
                              f[1] + " is an associated fn; call "
                              f"{ty}::{f[1]}(...)")
        hoisted = []
        for field, _ in self.structs[ty]:
            tmp = self.fresh()
            if is_self:
                pre.append(
                    f"let {tmp} = {self.self_info[2][field]} + 0")
            else:
                pre.append(f"let {tmp} = {recv_core}.{field}")
            hoisted.append(tmp)
        sig = info.get("sig") or [("scalar",)] * info["arity"]
        args, closures = self.call_args(pre, sig, f[2],
                                        f"{ty}::{f[1]}")
        if closures:
            raise Rt2Sa3Error("ClosureParamUnsupported", f[2],
                              "closure param of impl method")
        hoisted += args
        # fam-ret: aggregate return materialises a temp base
        # (payload base for Option/Result), so `?` / method
        # postfix in atom() read its slots; atom() rejects the
        # base if neither follows.
        return self.call_result_text(pre, info["mangled"], hoisted,
                                     info.get("ret"))

    def vec_method(self, pre, base, f):
        """Scalar-valued Vec methods in expression position.
        push/clear are unit: statement position only (stmt
        intercepts), here they reject loudly instead of faking a
        value. pop yields an Option payload temp, so a following
        .unwrap()/.is_some() chains through payload_method and
        any scalar use rejects as a payload value."""
        meth = f[1]
        if meth in ("len", "is_empty", "capacity"):
            self.expect("("); self.expect(")")
            if meth == "len":
                return f"({base}_0 + 0)"
            if meth == "is_empty":
                return f"({base}_0 == 0)"
            return str(VEC_CAP)
        if meth == "contains":
            self.expect("(")
            self.accept("&")  # contains(&x) and contains(x)
            e = self.expr(pre)
            self.check_scalar_text(e, f[2])
            self.expect(")")
            xv, res = self.fresh(), self.fresh()
            pre.append(f"let {xv} = ({e}) + 0")
            pre.append(f"let mut {res} = 0")
            for i in range(VEC_CAP):
                pre.append(f"if {i} < {base}_0 {{")
                pre.append(f" if {base}_{i + 1} == {xv} {{")
                pre.append(f"  {res} = 1")
                pre.append(" }")
                pre.append("}")
            return f"({res} + 0)"
        if meth == "pop":
            # rewind to the receiver name is impossible here (atom
            # already consumed it); rebuild slots from base
            self.check_vec_mut(base, f[2], "pop")
            self.expect("("); self.expect(")")
            if "Option" not in self.builtins:
                raise Rt2Sa3Error("VecMethodUnsupported", f[2],
                                  "pop: Option builtin shadowed")
            tag, val = self.fresh(), self.fresh()
            pre.append(f"let mut {tag} = 0")
            pre.append(f"let mut {val} = 0")
            pre.append(f"if {base}_0 > 0 {{")
            pre.append(f" {tag} = 1")
            for i in range(VEC_CAP):
                pre.append(f" if {base}_0 == {i + 1} {{")
                pre.append(f"  {val} = {base}_{i + 1} + 0")
                pre.append(" }")
            pre.append(f" {base}_0 = {base}_0 - 1")
            pre.append("}")
            pbase = self.fresh().replace("__rt_t", "__rt_u")
            self.payloads[pbase] = ("Option", 2)
            self.agg_mut[pbase] = True
            pre.append(f"let mut {pbase}_0 = {tag} + 0")
            pre.append(f"let mut {pbase}_1 = {val} + 0")
            return pbase
        if meth in ("push", "clear"):
            raise Rt2Sa3Error("VecMethodUnsupported", f[2],
                              f"{meth} is a statement, not a value")
        raise Rt2Sa3Error("MethodUnsupported", f[2], f"Vec.{meth}")

    def payload_method(self, pre, base, f):
        """o.is_some()/is_none()/is_ok()/is_err()/unwrap()/
        unwrap_or(d) on a flattened payload binding. unwrap on
        the wrong tag traps (div-by-zero), never a silent 0."""
        ename, _n = self.payloads[base]
        meth = f[1]
        tag_of = {}
        for var in self.payload_variants(ename):
            tag_of[var] = self.variant_info(ename, var)[0]
        if meth in ("is_some", "is_none", "is_ok", "is_err"):
            want = {"is_some": "Some", "is_none": "None",
                    "is_ok": "Ok", "is_err": "Err"}[meth]
            if want not in tag_of:
                raise Rt2Sa3Error("MethodUnsupported", f[2],
                                  f"{ename}.{meth}")
            self.expect("("); self.expect(")")
            return f"({base}_0 == {tag_of[want]})"
        if meth in ("unwrap", "unwrap_or"):
            want = "Some" if ename == "Option" else \
                "Ok" if ename == "Result" else None
            if want is None:
                raise Rt2Sa3Error("MethodUnsupported", f[2],
                                  f"{ename}.{meth}")
            self.expect("(")
            if meth == "unwrap":
                self.expect(")")
                trap = self.fresh()
                pre.append(f"if {base}_0 != {tag_of[want]} {{")
                pre.append(f" let {trap} = 1 / 0")
                pre.append("}")
                return f"({base}_1 + 0)"
            d = self.expr(pre)
            self.reject_agg_scalar(d, f[2], "unwrap_or")
            self.expect(")")
            res = self.fresh()
            pre.append(f"let mut {res} = {base}_1 + 0")
            pre.append(f"if {base}_0 != {tag_of[want]} {{")
            pre.append(f" {res} = ({d}) + 0")
            pre.append("}")
            return f"({res} + 0)"
        raise Rt2Sa3Error("MethodUnsupported", f[2],
                          f"{ename}.{meth}")

    def generic_call(self, pre, name_tok, turbofish,
                     want_payload=False):
        """Call a generic scalar fn: one monomorphised instance
        (all scalar types share the i64 word, so instantiations
        are representation-identical; the instance body is parsed
        and emitted once at program end). Turbofish type args are
        validated as scalar/alias/type-param, then erased."""
        name = name_tok[1]
        info = self.generic_fns[name]
        if info.get("ret") == ("vec", "i64"):
            raise Rt2Sa3Error("VecReturnUnsupported", name_tok[2],
                              f"{name} generic Vec return")
        if turbofish:
            self.expect("::")
            self.expect("<")
            n = 0
            while True:
                k = self.ty()[0]
                if k not in ("scalar", "enum"):
                    raise Rt2Sa3Error("GenericArgUnsupported",
                                      name_tok[2], k)
                n += 1
                if not self.accept(","): break
            self.expect(">")
            if n != len(info["params"]):
                raise Rt2Sa3Error("GenericArity", name_tok[2],
                                  f"{name} wants "
                                  f"{len(info['params'])} type args")
        sig = info.get("sig") or [("scalar",)] * info["arity"]
        hoisted, closures = self.call_args(pre, sig, name_tok[2],
                                           name)
        if closures:
            raise Rt2Sa3Error("ClosureParamUnsupported",
                              name_tok[2],
                              "closure param of generic fn")
        if want_payload:
            ename = info["ret"][1]
            return ename, self.payload_call_lines(
                pre, info["mangled"], ename, hoisted)
        return self.call_result_text(pre, info["mangled"], hoisted,
                                     info.get("ret"))

    def assoc_call(self, pre, name_tok, want_payload=False):
        """Struct::assoc(args) / Struct::method(recv, args) /
        Self::assoc(args) inside an impl or trait default."""
        sname = name_tok[1]
        if sname == "Self":
            if self.self_info is None:
                raise Rt2Sa3Error("SelfUnsupported", name_tok[2],
                                  "Self:: outside impl")
            sname = self.self_info[0]
        self.expect("::")
        m = self.expect("ID")
        if (sname, m[1]) not in self.methods:
            raise Rt2Sa3Error("MethodUnsupported", m[2],
                              f"{sname}::{m[1]}")
        info = self.methods[(sname, m[1])]
        if info.get("ambiguous"):
            raise Rt2Sa3Error(
                "TraitMethodAmbiguous", m[2],
                f"{sname}::{m[1]} from traits "
                + ", ".join(info["ambiguous"])
                + "; call Trait::" + m[1] + "(recv, ...)")
        if info.get("ret") == ("vec", "i64"):
            raise Rt2Sa3Error("VecReturnUnsupported", m[2],
                              f"{sname}::{m[1]} impl Vec return")
        hoisted = []
        if info["self_kind"] is not None:
            self.expect("(")
            recv_e = self.expr(pre)
            self.check_scalar(recv_e, m[2], "method receiver")
            recv = recv_e.strip().strip("()")
            is_self = recv == "__rt_self" and \
                self.self_info is not None and \
                self.self_info[0] == sname
            if not is_self and self.ty_of(recv) != sname:
                raise Rt2Sa3Error("MethodReceiverUnsupported", m[2],
                                  recv)
            for field, _ in self.structs[sname]:
                tmp = self.fresh()
                if is_self:
                    pre.append(
                        f"let {tmp} = "
                        f"{self.self_info[2][field]} + 0")
                else:
                    pre.append(f"let {tmp} = {recv}.{field}")
                hoisted.append(tmp)
            sig = info.get("sig") or [("scalar",)] * info["arity"]
            if sig:
                if not self.accept(","):
                    raise Rt2Sa3Error("CallArity", m[2], m[1])
                # rewind one token: call_args expects '('; fake it
                # by parsing remaining args through a shim sig
                args, closures = self._call_args_rest(
                    pre, sig, m[2], f"{sname}::{m[1]}")
            else:
                self.accept(",")
                self.expect(")")
                args, closures = [], []
        else:
            sig = info.get("sig") or [("scalar",)] * info["arity"]
            args, closures = self.call_args(pre, sig, m[2],
                                            f"{sname}::{m[1]}")
        if closures:
            raise Rt2Sa3Error("ClosureParamUnsupported", m[2],
                              "closure param of impl method")
        hoisted += args
        if want_payload:
            ename = info["ret"][1]
            return ename, self.payload_call_lines(
                pre, info["mangled"], ename, hoisted)
        # scalar context: call_result_text materialises the
        # aggregate base; atom()/reject_agg_scalar reject it
        # loudly (PayloadValueUnsupported for Option/Result)
        return self.call_result_text(pre, info["mangled"], hoisted,
                                     info.get("ret"))

    def free_call(self, pre, t, want_payload=False):
        """Call a defined free fn; cursor is just after the name,
        at '('. Scalar/aggregate form returns the call temp /
        materialised aggregate base text; payload form (fn
        returns Option/Result) returns (ename, slots) via the
        fam-ret ABI. Closure-param fns specialise."""
        name = t[1]
        if name not in self.fns:
            # still parse args so the reject is at the call
            self.next()
            if self.peek()[0] != ")":
                while True:
                    self.expr(pre)
                    if not self.accept(","): break
            self.expect(")")
            raise Rt2Sa3Error("CallUndeclared", t[2], name)
        sig = self.fn_sigs.get(name) or \
            [("scalar",)] * self.fns[name]
        hoisted, closures = self.call_args(pre, sig, t[2], name)
        mangled = name
        if name in self.closure_fns:
            if len(closures) != 1:
                raise Rt2Sa3Error(
                    "ClosureParamUnsupported", t[2],
                    f"{name}: exactly one closure param")
            _idx, cinfo = closures[0]
            mangled, _cap_params = \
                self.specialise_closure_fn(name, cinfo)
            caps = self.hoist_args(
                pre, self.closure_capture_args(cinfo, t[2]))
            hoisted = hoisted + caps
        elif closures:
            raise Rt2Sa3Error("ClosureParamUnsupported", t[2], name)
        if want_payload:
            ename = self.fn_ret[name][1]
            return ename, self.payload_call_lines(
                pre, mangled, ename, hoisted)
        # fam-ret: scalar context materialises the aggregate
        # base; atom()/reject_agg_scalar reject it loudly
        return self.call_result_text(pre, mangled, hoisted,
                                     self.fn_ret.get(name))

    def trait_call(self, pre, name_tok, want_payload=False):
        """Trait::method(recv, args): qualified static dispatch,
        resolves same-name methods from several traits. The
        receiver is by value (borrow form stays loud). An
        associated fn has no receiver to pick an impl from, so
        Trait::assoc(...) is loud, not guessed. Aggregate
        returns travel the unified fam-ret ABI (info["ret"]),
        exactly like inherent method calls."""
        trait = name_tok[1]
        self.expect("::")
        m = self.expect("ID")
        if m[1] not in self.traits[trait]["methods"]:
            raise Rt2Sa3Error("TraitUnknownMethod", m[2],
                              f"{trait}::{m[1]}")
        tmethod = self.traits[trait]["methods"][m[1]]
        if tmethod["sig"]["self_kind"] is None:
            raise Rt2Sa3Error(
                "TraitAssocCallUnsupported", m[2],
                f"{trait}::{m[1]}: call Struct::{m[1]}(...)")
        self.expect("(")
        recv_e = self.expr(pre)
        recv = recv_e.strip().strip("()")
        is_self = recv == "__rt_self" and self.self_info is not None
        ty = self.self_info[0] if is_self else self.ty_of(recv)
        if ty is None:
            raise Rt2Sa3Error("TraitReceiverUnsupported", m[2],
                              recv)
        impl = self.trait_impls.get((trait, ty))
        if impl is None:
            raise Rt2Sa3Error("TraitNotImplemented", m[2],
                              f"{ty} does not implement {trait}")
        info = impl["methods"][m[1]]
        hoisted = []
        for field, _ in self.structs[ty]:
            tmp = self.fresh()
            if is_self:
                pre.append(
                    f"let {tmp} = {self.self_info[2][field]} + 0")
            else:
                pre.append(f"let {tmp} = {recv}.{field}")
            hoisted.append(tmp)
        sig = info.get("sig") or [("scalar",)] * info["arity"]
        if sig:
            if not self.accept(","):
                raise Rt2Sa3Error("CallArity", m[2], m[1])
            args, closures = self._call_args_rest(
                pre, sig, m[2], f"{trait}::{m[1]}")
        else:
            self.accept(",")
            self.expect(")")
            args, closures = [], []
        if closures:
            raise Rt2Sa3Error("ClosureParamUnsupported", m[2],
                              "closure param of trait method")
        hoisted += args
        if info.get("ret") == ("vec", "i64"):
            raise Rt2Sa3Error("VecReturnUnsupported", m[2],
                              f"{trait}::{m[1]} impl Vec return")
        if want_payload:
            ename = info["ret"][1]
            return ename, self.payload_call_lines(
                pre, info["mangled"], ename, hoisted)
        return self.call_result_text(pre, info["mangled"], hoisted,
                                     info.get("ret"))

    def _call_args_rest(self, pre, sig, line, fname):
        """call_args without the opening '(' (already consumed,
        first separator consumed too)."""
        hoisted, closures = [], []
        for idx, kind in enumerate(sig):
            if idx:
                if not self.accept(","):
                    raise Rt2Sa3Error("CallArity", line, fname)
            if kind[0] == "closure":
                closures.append((idx,
                                 self.closure_arg(line, fname, pre)))
            elif kind[0] == "struct":
                hoisted += self.hoist_args(
                    pre, self.struct_arg_elems(pre, kind[1], line,
                                               fname))
            elif kind[0] == "payload":
                _en, slots = self.payload_value_elems(
                    pre, kind[1], line, fname)
                hoisted += self.hoist_args(pre, slots)
            elif kind[0] == "string":
                base = self.parse_string_expr(pre, kind[1], line,
                                              fname)
                hoisted += self.hoist_args(
                    pre, self.string_slots(base))
            elif kind[0] == "vec":
                slots = self.vec_value_slots(pre, line, fname)
                hoisted += self.hoist_args(pre, slots)
            elif kind[0] in ("tuple", "array"):
                raise Rt2Sa3Error(
                    kind[0].capitalize() + "ParamUnsupported", line,
                    fname)
            else:
                e = self.expr(pre)
                self.check_scalar(e, line, fname)
                if self.ty_of(e) is not None:
                    raise Rt2Sa3Error("StructArgUnsupported", line,
                                      fname)
                ak = self.agg_kind_of_text(e)
                if ak is not None:
                    raise Rt2Sa3Error(
                        ak[0].capitalize() + "ArgUnsupported", line,
                        fname)
                hoisted += self.hoist_args(pre, [e])
        self.accept(",")
        self.expect(")")
        return hoisted, closures

    def primary(self, pre):
        t = self.next()
        if t[0] == "INT":
            return t[1]
        if t[0] in ("STR", "BSTR"):
            return self.literal_string(pre, t)
        if t[0] == "(":
            if self.peek()[0] == ")":
                raise Rt2Sa3Error("UnitUnsupported", t[2])
            saved, self.no_struct_lit = self.no_struct_lit, False
            e = self.expr(pre)
            self.no_struct_lit = saved
            if self.peek()[0] == ",":
                raise Rt2Sa3Error("TupleUnsupported", t[2])
            self.expect(")")
            return f"({e})"
        if t[0] == "[":
            raise Rt2Sa3Error("ArrayUnsupported", t[2])
        if t[0] == "<" and self.peek()[0] == "ID" and \
                self.type_like(self.peek()[1]):
            # <T as Trait>::foo() qualified-self generic path; an
            # expression never starts with a comparison operator
            raise Rt2Sa3Error("GenericUnsupported", t[2], "<... as ...>::")
        if t[0] == "ID":
            name = t[1]
            if name == "if":
                # if-expression in operand position (statement `if`
                # is intercepted in stmt()). Lowering appends
                # statements to `pre`; value is the tmp, +0-wrapped
                # so a following `let x = (tmp + 0)` is an add, not
                # an SA copy/move of the tmp.
                tmp = self.fresh()
                pre.append(f"let mut {tmp} = 0")
                if self.if_expr_into(pre, tmp):
                    # expander emits no end label when both
                    # branches terminate; following code would
                    # fall through in SA. Reject loudly instead.
                    raise Rt2Sa3Error(
                        "IfExprBothArmsDivergeUnsupported", t[2])
                return f"({tmp} + 0)"
            if name in ("true", "false"):
                return "1" if name == "true" else "0"
            if name == "self" and self.self_info is not None:
                return "__rt_self"
            if name == "Self" and self.peek()[0] == "::" and \
                    self.peek(1)[0] == "ID" and \
                    self.peek(2)[0] == "(":
                return self.assoc_call(pre, t)
            if name == "Self" and self.peek()[0] == "::":
                raise Rt2Sa3Error("TraitAssocTypeUnsupported", t[2],
                                  "Self::" + self.peek(1)[1])
            if name in ("self", "Self"):
                # unbindable in rt (let/param self rejected too); a bare
                # self must not pass through as a plain variable.
                raise Rt2Sa3Error("SelfUnsupported", t[2], name)
            if name == "struct":
                raise Rt2Sa3Error("StructUnsupported", t[2], name)
            if name == "match":
                self.i -= 1  # parse_match expects the keyword
                lines, result, arms = self.parse_match(0)
                self.check_match_value(arms)
                pre += lines
                # +0 copy: a bare `let y = __rt_tN` copy of a temp can
                # trip SA move checks; arithmetic read does not.
                return f"({result} + 0)"
            if name in REJECT_KW:
                raise Rt2Sa3Error(REJECT_KW[name], t[2], name)
            if name == "enum":
                raise Rt2Sa3Error("EnumMisplaced", t[2], name)
            if name == "loop":
                # statement / let / assign / return / tail positions are
                # handled in stmt(); nested operands are not lowered
                raise Rt2Sa3Error("LoopExprUnsupported", t[2],
                                  "loop expr only as let/assign/return/tail")
            if name == "for":
                raise Rt2Sa3Error("ForExprUnsupported", t[2])
            if name == "String" and self.peek()[0] == "::" and \
                    self.lookup_local(name) is None:
                self.next()
                m = self.expect("ID")
                if m[1] not in ("from", "new"):
                    raise Rt2Sa3Error("MethodUnsupported", m[2],
                                      f"String::{m[1]}")
                self.expect("(")
                if m[1] == "new":
                    self.expect(")")
                    slots = ["0"] * STR_SLOTS
                    return self.materialize_string(
                        pre, slots, "String")
                src = self.parse_string_expr(pre, "str", m[2],
                                             "String::from")
                self.expect(")")
                return self.copy_string(pre, src, "String")
            if name == "String" and self.lookup_local(name) is None:
                raise Rt2Sa3Error("StringTypeAsValueUnsupported",
                                  t[2], name)
            if self.peek()[0] == "!":
                if name == "vec" and self.vec_builtin:
                    raise Rt2Sa3Error(
                        "VecValueUnsupported", t[2],
                        "vec![..] only as let/assign/arg/return/"
                        "for value")
                raise Rt2Sa3Error("MacroUnsupported", t[2], name + "!")
            if self.peek()[0] == "::":
                # Vec ctor in scalar position: a Vec value, not a
                # scalar (method chain on a temporary Vec included)
                save = self.i
                self.i -= 1
                ctor = self.vec_ctor_ahead()
                self.i = save
                if ctor is not None:
                    raise Rt2Sa3Error(
                        "VecValueUnsupported", t[2],
                        f"Vec::{ctor} only as let/assign/arg/"
                        "return/for value")
                if self.peek(1)[0] == "<":
                    if name in self.generic_fns:
                        return self.generic_call(pre, t, turbofish=True)
                    raise Rt2Sa3Error("TurbofishUnsupported", t[2],
                                      name + "::<...>")
                if name in self.structs and self.peek(1)[0] == "ID" \
                        and self.peek(2)[0] == "(":
                    return self.assoc_call(pre, t)
                if name in self.traits and self.peek(1)[0] == "ID" \
                        and self.peek(2)[0] == "(":
                    return self.trait_call(pre, t)
                if name not in self.enums:
                    if self.peek(1)[0] == "ID" and \
                            self.peek(2)[0] == "(":
                        raise Rt2Sa3Error("PathUnsupported", t[2],
                                          name + "::")
                    raise Rt2Sa3Error("EnumUnknown", t[2], name + "::")
                # qualified variant Color::Green -> sa3 Color.Green
                self.next()
                vt = self.next()
                if vt[0] != "ID":
                    raise Rt2Sa3Error("EnumPathMalformed", vt[2],
                                      f"{name}::{vt[1]!r}")
                if vt[1] not in self.enums[name]:
                    raise Rt2Sa3Error("EnumVariantUnknown", vt[2],
                                      f"{name}::{vt[1]}")
                if self.peek()[0] == "::":
                    raise Rt2Sa3Error("PathUnsupported", self.peek()[2],
                                      f"{name}::{vt[1]}::")
                if name in self.payload_enums:
                    raise Rt2Sa3Error(
                        "PayloadValueUnsupported", vt[2],
                        f"{name}::{vt[1]} only as let/assign/arg/"
                        "match scrutinee value")
                if self.peek()[0] == "(":
                    raise Rt2Sa3Error("EnumVariantCallUnsupported",
                                      self.peek()[2], f"{name}::{vt[1]}")
                return f"{name}.{vt[1]}"
            if self.peek()[0] in ("<", "<<") and \
                    self.generic_call_ahead(self.i):
                raise Rt2Sa3Error("GenericUnsupported", t[2],
                                  name + "<...>")
            if name in self.structs and self.peek()[0] == "{":
                if self.no_struct_lit:
                    raise Rt2Sa3Error("StructLiteralInCondUnsupported",
                                      t[2], name)
                self.i -= 1  # parse_struct_literal expects the name
                _, lit, given = self.parse_struct_literal(pre)
                tmp = self.fresh()
                pre.append(f"let {tmp} = {lit}")
                self.temp_ty[tmp] = name
                self.temp_given[tmp] = given
                return tmp
            if self.peek()[0] == "(" and name in self.generic_fns \
                    and self.lookup_local(name) is None:
                return self.generic_call(pre, t, turbofish=False)
            if self.peek()[0] == "(":
                cinfo = self.resolve_closure(name)
                if cinfo is not None:
                    hoisted, closures = self.call_args(
                        pre, cinfo["sig"], t[2], name)
                    if closures:
                        raise Rt2Sa3Error(
                            "ClosureParamUnsupported", t[2], name)
                    caps = self.hoist_args(
                        pre, self.closure_capture_args(cinfo, t[2]))
                    return self.call_result_text(
                        pre, cinfo["mangled"], caps + hoisted,
                        cinfo.get("ret"))
                if self.lookup_local(name) is not None:
                    raise Rt2Sa3Error("CallShadowedByBinding", t[2], name)
                if name not in self.fns and name in self.enums:
                    raise Rt2Sa3Error("EnumTypeAsValue", t[2], name)
                if name not in self.fns and name in self.variant_of \
                        and self.lookup_local(name) is None:
                    ename = self.variant_of[name][0]
                    if self.is_payload_enum(ename):
                        raise Rt2Sa3Error(
                            "PayloadValueUnsupported", t[2],
                            f"{name}(...) only as let/assign/arg/"
                            "match scrutinee value")
                    raise Rt2Sa3Error("EnumVariantCallUnsupported",
                                      t[2], name)
                return self.free_call(pre, t)
            if name in self.structs and not self.lookup_var(name)[0]:
                raise Rt2Sa3Error("StructTypeAsValueUnsupported", t[2], name)
            self.check_for_scope(name, t[2])
            local = self.lookup_local(name)
            if local is not None:
                if local in self.closure_defs:
                    raise Rt2Sa3Error(
                        "ClosureValueUnsupported", t[2],
                        f"{name}: closure only callable or passed "
                        "to a closure-param fn")
                if local in self.strings:
                    if self.closure_stack and \
                            self.scope_index(name) < \
                            self.closure_stack[-1]["scope_depth"]:
                        raise Rt2Sa3Error(
                            "ClosureCaptureUnsupported", t[2],
                            f"{name}: string capture not modelled")
                    return local  # marker; atom/expr validate use
                if local in self.payloads:
                    if self.peek()[0] in (".", "?") or \
                            self.paren_operand > 0:
                        return local  # method / `?` postfix in atom
                    raise Rt2Sa3Error(
                        "PayloadValueUnsupported", t[2],
                        f"{name}: payload only as let/assign/arg/"
                        "match scrutinee/method receiver")
                if local in self.vecs:
                    if self.closure_stack and \
                            self.scope_index(name) < \
                            self.closure_stack[-1]["scope_depth"]:
                        raise Rt2Sa3Error(
                            "ClosureCaptureUnsupported", t[2],
                            f"{name}: Vec capture not modelled")
                    if self.peek()[0] in (".", "[", "?"):
                        return local  # method/index in atom
                    raise Rt2Sa3Error(
                        "VecValueUnsupported", t[2],
                        f"{name}: Vec only as let/assign/arg/"
                        "return/for value or method/index "
                        "receiver")
                if self.closure_stack and \
                        self.scope_index(name) < \
                        self.closure_stack[-1]["scope_depth"]:
                    if local in self.struct_bases or \
                            local in self.tuples or \
                            local in self.arrays or \
                            local in self.vecs:
                        raise Rt2Sa3Error(
                            "ClosureCaptureUnsupported", t[2],
                            f"{name}: aggregate capture not "
                            "modelled")
                    return self.capture_value(
                        local, name, t[2],
                        scope_idx=self.scope_index(name))
                return local
            if name in self.variant_of and \
                    self.is_payload_enum(
                        self.variant_of[name][0]):
                raise Rt2Sa3Error(
                    "PayloadValueUnsupported", t[2],
                    f"{name} only as let/assign/arg/match "
                    "scrutinee value")
            if name in self.enums:
                raise Rt2Sa3Error("EnumTypeAsValue", t[2], name)
            # bare variant: known only; unknown names pass through
            return name
        raise Rt2Sa3Error("BadExpression", t[2], repr(t[1]))

    # ---------- statements / blocks
    def block(self, indent, kind="block", seed=None, tail_ok=False):
        """Parse { ... }; seed pre-binds for-variable; tail_ok marks
        fn body (final loop/match is tail value)."""
        self.expect("{")
        lines = []
        seed = seed or {}
        self.scopes.append({k: v[0] for k, v in seed.items()})
        self.binding_kinds.append({k: v[1] for k, v in seed.items()})
        self.env_stack.append({k: None for k in seed})
        saved, self.arm_tail = self.arm_tail, None
        self.block_kinds.append(kind)
        try:
            while self.peek()[0] != "}":
                if self.peek()[0] == "EOF":
                    raise Rt2Sa3Error("UnterminatedBlock", self.peek()[2])
                lines += self.stmt(indent, tail_ok=tail_ok)
        finally:
            self.arm_tail = saved
            self.block_kinds.pop()
        self.expect("}")
        self.env_stack.pop()
        self.binding_kinds.pop()
        self.scopes.pop()
        return lines

    def agg_literal_ahead(self):
        """At '(' or '[': is this a tuple/array literal (top-level
        comma / closing) rather than a parenthesised expr / index?"""
        open_k = self.peek()[0]
        close_k = ")" if open_k == "(" else "]"
        depth, j = 0, self.i
        while j < len(self.toks):
            k = self.toks[j][0]
            if k in ("(", "["):
                depth += 1
            elif k in (")", "]"):
                depth -= 1
                if depth == 0:
                    return open_k == "["
            elif k == "," and depth == 1:
                return True
            elif k in (";", "EOF") and depth == 0:
                return False
            j += 1
        return False

    def let_destructure(self, indent, outer_mut):
        """let (a, mut b) = (e1, e2) / = t ; let [a, b] = [..] / = arr.
        Elements are scalar copies; _ discards (still evaluated)."""
        pad = " " * indent
        open_tok = self.next()
        kind = "tuple" if open_tok[0] == "(" else "array"
        close_k = ")" if kind == "tuple" else "]"
        pats = []
        while self.peek()[0] != close_k:
            pmut = outer_mut or bool(self.accept("ID", "mut"))
            if self.peek()[0] in ("(", "["):
                raise Rt2Sa3Error("DestructureNestedUnsupported",
                                  self.peek()[2])
            pt = self.expect("ID")
            if pt[1] in ("self", "Self", "ref"):
                raise Rt2Sa3Error("SelfUnsupported", pt[2], pt[1])
            pats.append((pt, pmut))
            if not self.accept(","): break
            if self.peek()[0] == close_k: break
        self.expect(close_k)
        if self.accept(":"):
            annot = self.ty()
            if annot != (kind, len(pats)):
                raise Rt2Sa3Error("AggTypeMismatch", open_tok[2],
                                  str(annot))
        self.expect("=")
        pre = []
        if self.peek()[0] in ("(", "[") and self.agg_literal_ahead():
            elems = self.agg_elems(pre, kind, open_tok[2])
        elif self.peek()[0] == "ID" and self.peek(1)[0] == ";" and \
                self.lookup_agg(self.peek()[1])[1] is not None:
            src = self.next()
            sbase, skind, n = self.lookup_agg(src[1])
            if skind != kind:
                raise Rt2Sa3Error("AggTypeMismatch", src[2], src[1])
            elems = [f"{sbase}_{i}" for i in range(n)]
        elif self.agg_call_ahead() is not None or \
                self.at_kw("if") or self.at_kw("match") or \
                self.at_kw("loop"):
            _kind, elems = self.agg_value_elems(
                pre, (kind, len(pats)), open_tok[2], "destructure")
        else:
            raise Rt2Sa3Error("DestructureUnsupported", self.peek()[2],
                              "rhs must be a tuple/array literal, "
                              "aggregate variable or aggregate-"
                              "return call")
        self.expect(";")
        if len(elems) != len(pats):
            raise Rt2Sa3Error("DestructureArity", open_tok[2],
                              f"{len(pats)} patterns vs "
                              f"{len(elems)} elements")
        lines = [pad + l for l in pre]
        for (pt, pmut), e in zip(pats, elems):
            if pt[1] == "_":
                lines.append(f"{pad}let {self.fresh()} = ({e}) + 0")
                continue
            self.env_stack[-1][pt[1]] = None
            emitted = self.declare(pt[1], pt[2])
            kw = "let mut" if pmut else "let"
            lines.append(f"{pad}{kw} {emitted} = ({e}) + 0")
        return lines

    def stmt(self, indent, tail_ok=False):
        pad = " " * indent
        if self.peek()[0] == "#":
            self.skip_attrs_pub()
        t = self.peek()
        if t[0] == "ID" and t[1] in REJECT_KW:
            raise Rt2Sa3Error(REJECT_KW[t[1]], t[2], t[1])
        if self.at_kw("enum"):
            raise Rt2Sa3Error("EnumNestedUnsupported", t[2])
        if self.at_kw("struct"):
            raise Rt2Sa3Error("StructDeclNestedUnsupported", t[2])
        if self.at_kw("let"):
            self.next()
            mut = bool(self.accept("ID", "mut"))
            # binding-pattern borrow/ref: `let &r`, `let &mut r`,
            # `let ref r`, `let ref mut r`, `let mut ref r`
            bt = self.peek()
            if bt[0] in ("&", "&&"):
                raise Rt2Sa3Error("BorrowUnsupported", bt[2], bt[0])
            if bt[0] == "ID" and bt[1] == "ref":
                raise Rt2Sa3Error("RefUnsupported", bt[2], "ref")
            if bt[0] in ("(", "["):
                return self.let_destructure(indent, mut)
            name = self.expect("ID")
            if name[1] == "mut":
                raise Rt2Sa3Error("BadLet", name[2])
            if name[1] in ("self", "Self"):
                raise Rt2Sa3Error("SelfUnsupported", name[2], name[1])
            annot = self.ty() if self.accept(":") else None
            self.expect("=")
            kw = "let mut" if mut else "let"
            # batch4: closure literal binding
            if self.peek()[0] in ("|", "||") or \
                    (self.at_kw("move") and
                     self.peek(1)[0] in ("|", "||")):
                if annot is not None and annot[0] != "closure":
                    raise Rt2Sa3Error("ClosureTypeMismatch", name[2],
                                      name[1])
                snap_lines = []
                info = self.parse_closure_literal(snap_lines)
                self.expect(";")
                if annot is not None and \
                        len(info["sig"]) != annot[1]:
                    raise Rt2Sa3Error("ClosureArity", name[2],
                                      name[1])
                if annot is not None and len(annot) > 2 and \
                        info.get("ret") != annot[2]:
                    raise Rt2Sa3Error("ClosureTypeMismatch",
                                      name[2], name[1])
                marker = self.fresh().replace("__rt_t", "__rt_clv")
                if self.scopes:
                    self.scopes[-1][name[1]] = marker
                if self.binding_kinds:
                    self.binding_kinds[-1][name[1]] = "plain"
                self.env_stack[-1][name[1]] = None
                self.closure_defs[marker] = info
                return [pad + l for l in snap_lines]
            if annot is not None and annot[0] == "closure":
                raise Rt2Sa3Error("ClosureTypeMismatch", name[2],
                                  name[1] + ": expected closure "
                                  "literal")
            # batch5: string binding (literal / copy / from /
            # to_string / string-returning call / concat)
            if annot is not None and annot[0] != "string" and \
                    self.string_let_ahead():
                raise Rt2Sa3Error("StringTypeMismatch", name[2],
                                  f"{name[1]}: string initializer "
                                  f"for {annot[0]} annotation")
            # batch5: aggregate binding -- annotated aggregate
            # (literal/ctor/var/call/if/match/loop value) or an
            # unannotated aggregate-return call (kind inferred).
            # Payload kinds included: Option/Result/custom enum
            # bindings travel this same fam-ret path; the
            # payload branch below catches ctor/var forms the
            # ahead-scan does not claim.
            if annot is not None and annot[0] != "vec" and \
                    self.vec_value_terminator() == ";":
                raise Rt2Sa3Error("VecTypeMismatch", name[2],
                                  f"{name[1]}: {annot[0]} "
                                  "annot vs Vec value")
            ahead = self.agg_call_ahead()
            if (annot is not None and annot[0] in self.AGG_KINDS) or \
                    self.vec_value_terminator() == ";" or \
                    (ahead is not None and
                     self.toks[ahead[1]][0] == ";"):
                if annot is not None and \
                        annot[0] not in self.AGG_KINDS:
                    raise Rt2Sa3Error(
                        {"payload": "PayloadTypeMismatch",
                         "struct": "StructTypeMismatch",
                         "string": "StringTypeMismatch",
                         "vec": "VecTypeMismatch"}.get(
                            ahead[0][0] if ahead else "",
                            "AggTypeMismatch"),
                        name[2],
                        f"{name[1]}: aggregate value vs scalar "
                        "annotation")
                pre = []
                kind, slots = self.agg_value_elems(
                    pre, annot if annot is not None else None,
                    name[2], name[1])
                self.expect(";")
                return self.agg_bind_value(
                    pad, kw, name[1], name[2], mut, kind, pre,
                    slots)
            # batch4/5: payload binding (ctor / unit / var copy /
            # Option/Result-returning call)
            if annot is None and \
                    self.string_let_ahead():
                pre = []
                want = annot[1] if annot and \
                    annot[0] == "string" else None
                src = self.parse_string_expr(pre, want, name[2],
                                             name[1])
                self.expect(";")
                kind = want or self.strings[src]
                base = self.declare_string(name[1], name[2], kind,
                                           mut)
                return self.agg_bind_lines(
                    pad, kw, base, pre, self.string_slots(src))
            # batch4: payload binding (ctor / unit / var copy)
            if (annot is not None and annot[0] == "payload") or \
                    self.payload_value_start() == ";":
                if annot is not None and annot[0] != "payload":
                    raise Rt2Sa3Error(
                        "PayloadTypeMismatch", name[2],
                        f"{name[1]}: payload value bound to a "
                        f"{annot[0]} annotation")
                pre = []
                want = annot[1] if annot and \
                    annot[0] == "payload" else None
                ename, slots = self.payload_value_elems(
                    pre, want, name[2], name[1])
                self.expect(";")
                base = self.declare_payload(name[1], name[2],
                                            ename, mut)
                return self.agg_bind_lines(pad, kw, base, pre,
                                           slots)
            # batch4: struct copy let q = p;
            if self.peek()[0] == "ID" and self.peek(1)[0] == ";" and \
                    self.lookup_var(self.peek()[1])[1] is not None:
                src = self.peek()
                sname = self.lookup_var(src[1])[1]
                if annot is not None and \
                        annot != ("struct", sname):
                    raise Rt2Sa3Error("StructTypeMismatch", name[2],
                                      name[1])
                pre = []
                elems = self.struct_arg_elems(pre, sname, name[2],
                                              name[1])
                self.expect(";")
                emitted = self.declare_struct(name[1], name[2],
                                              sname)
                inner = ", ".join(
                    f"{f}: {v}" for (f, _), v in
                    zip(self.structs[sname], elems))
                return [pad + l for l in pre] + \
                    [f"{pad}{kw} {emitted} = {sname} "
                     f"{{ {inner} }}"]
            if self.peek()[0] in ("(", "[") and \
                    self.agg_literal_ahead():
                kind = "tuple" if self.peek()[0] == "(" else "array"
                pre = []
                elems = self.agg_elems(pre, kind, name[2])
                self.expect(";")
                if annot is not None and annot != (kind, len(elems)):
                    raise Rt2Sa3Error("AggTypeMismatch", name[2],
                                      f"{name[1]}: {annot} vs "
                                      f"{kind} {len(elems)}")
                base = self.declare_agg(name[1], name[2], kind,
                                        len(elems), mut)
                return self.agg_bind_lines(pad, kw, base, pre, elems)
            if self.peek()[0] == "ID" and \
                    self.peek(1)[0] == ";" and \
                    self.lookup_agg(self.peek()[1])[1] is not None:
                src = self.next()
                self.expect(";")
                sbase, kind, n = self.lookup_agg(src[1])
                if annot is not None and annot != (kind, n):
                    raise Rt2Sa3Error("AggTypeMismatch", name[2], name[1])
                base = self.declare_agg(name[1], name[2], kind, n, mut)
                return [f"{pad}{kw} {base}_{i} = {sbase}_{i} + 0"
                        for i in range(n)]
            if annot is not None and annot[0] in ("tuple", "array"):
                raise Rt2Sa3Error("AggTypeMismatch", name[2],
                                  f"{name[1]} annotated {annot[0]} "
                                  "but initializer is not one")
            if self.at_kw("loop"):
                if annot is not None and annot[0] == "struct":
                    raise Rt2Sa3Error("StructTypeMismatch", name[2],
                                      name[1])
                lines, result, _ = self.loop_lines(indent, demand_value=True)
                self.expect(";")
                self.env_stack[-1][name[1]] = None
                emitted = self.declare(name[1], name[2])
                return lines + [f"{pad}{kw} {emitted} = ({result} + 0)"]
            pre = []
            if self.at_struct_literal():
                sname, lit, given = self.parse_struct_literal(pre)
                self.expect(";")
                if annot is not None and annot != ("struct", sname):
                    raise Rt2Sa3Error("StructTypeMismatch", name[2],
                                      f"{name[1]}: {annot[1]} vs {sname}")
                emitted = self.declare_struct(name[1], name[2], sname)
                return [pad + l for l in pre] + \
                    [f"{pad}{kw} {emitted} = {lit}"]
            e = self.expr(pre)   # initializer sees the outer binding
            self.expect(";")
            self.check_scalar(e, name[2], name[1])
            if self.payload_of_text(e)[0]:
                raise Rt2Sa3Error("PayloadValueUnsupported",
                                  name[2], e)
            if self.vec_of_text(e):
                raise Rt2Sa3Error("VecValueUnsupported", name[2], e)
            ety = self.ty_of(e)
            if annot is not None and \
               (annot[0] == "struct") != (ety is not None) or \
               annot is not None and annot[0] == "struct" and \
               annot[1] != ety:
                raise Rt2Sa3Error("StructTypeMismatch", name[2], name[1])
            if ety is not None:
                m = re.fullmatch(r"\(*(__rt_t\d+)\)*", e.strip())
                core = m.group(1) if m else None
                if core and self.temp_ty.get(core) == ety and pre and \
                   pre[-1].startswith(f"let {core} = {ety} {{"):
                    emitted = self.declare_struct(name[1], name[2], ety)
                    pre[-1] = f"{kw} {emitted} = " + \
                        pre[-1][len(core) + 7:]
                    return [pad + l for l in pre]
                raise Rt2Sa3Error("StructCopyUnsupported", name[2], e)
            if self.agg_kind_of_text(e) is not None:
                raise Rt2Sa3Error("AggTypeMismatch", name[2],
                                  f"{name[1]}: aggregate value "
                                  "bound as scalar")
            self.env_stack[-1][name[1]] = None
            emitted = self.declare(name[1], name[2])
            if pre and re.fullmatch(r"__rt_t\d+", e) and \
               pre[-1].startswith(f"let {e} = "):
                pre[-1] = f"{kw} {emitted} = " + pre[-1][len(e) + 7:]
                return [pad + l for l in pre]
            return [pad + l for l in pre] + [f"{pad}{kw} {emitted} = {e}"]
        if self.at_kw("const"):
            self.next()
            name = self.expect("ID")
            if name[1] in ("self", "Self"):
                raise Rt2Sa3Error("SelfUnsupported", name[2], name[1])
            if name[1] == "ref":
                raise Rt2Sa3Error("RefUnsupported", name[2], "ref")
            if self.accept(":"):
                akind = self.ty()[0]
                if akind == "struct":
                    raise Rt2Sa3Error("StructConstUnsupported",
                                      name[2])
                if akind == "string":
                    raise Rt2Sa3Error("StringConstUnsupported",
                                      name[2])
                if akind == "vec":
                    raise Rt2Sa3Error("VecConstUnsupported", name[2])
                if akind == "payload":
                    raise Rt2Sa3Error("PayloadConstUnsupported",
                                      name[2])
            self.expect("=")
            if self.vec_value_terminator() == ";":
                raise Rt2Sa3Error("VecConstUnsupported", name[2])
            pre = []
            sc_before = self.sc_count
            nm = self.match_count
            e = self.expr(pre)
            self.expect(";")
            if self.is_string_text(e):
                raise Rt2Sa3Error("StringConstUnsupported", name[2])
            if self.ty_of(e) is not None:
                raise Rt2Sa3Error("StructConstUnsupported", name[2])
            if pre:
                if self.match_count > nm:
                    raise Rt2Sa3Error("MatchInConstUnsupported", name[2])
                raise Rt2Sa3Error(
                    "ConstShortCircuitUnsupported"
                    if self.sc_count > sc_before else
                    "ConstCallUnsupported", name[2])
            self.consts.add(name[1])
            if re.fullmatch(r"-?\d+", e.strip()):
                self.const_vals[name[1]] = int(e.strip())
            self.env_stack[-1][name[1]] = None
            emitted = self.declare(name[1], name[2])
            q = re.fullmatch(r"([A-Za-z_][A-Za-z0-9_]*)\."
                             r"([A-Za-z_][A-Za-z0-9_]*)", e)
            if q and q.group(1) in self.enums:
                return [f"{pad}const {emitted} = "
                        f"{self.enums[q.group(1)][q.group(2)]}"]
            if e in self.variant_of:
                return [f"{pad}const {emitted} = {self.variant_of[e][1]}"]
            if any(re.search(rf"\b{re.escape(v)}\b", e)
                   for v in self.variant_of) or \
               any(f"{en}." in e for en in self.enums):
                return [f"{pad}let {emitted} = {e}"]
            return [f"{pad}const {emitted} = {e}"]
        if self.at_kw("return"):
            self.next()
            rctx = self.current_ret_ctx()
            if self.accept(";"):
                if rctx is not None and rctx["kind"] is not None:
                    # fam-try vocabulary for Option/Result,
                    # fam-ret vocabulary for other aggregates
                    raise Rt2Sa3Error(
                        "PayloadReturnUnsupported"
                        if self.cur_ret is not None
                        else "StringTypeMismatch"
                        if rctx["kind"][0] == "string"
                        else "VecReturnUnsupported"
                        if rctx["kind"][0] == "vec"
                        else "ReturnTypeMismatch", t[2],
                        f"bare return in "
                        f"{self.agg_kind_name(rctx['kind'])}-"
                        "returning fn")
                return [f"{pad}return 0"]
            if self.vec_value_terminator() == ";" and \
                    (rctx is None or rctx["kind"] != ("vec", "i64")):
                raise Rt2Sa3Error("VecReturnUnsupported", t[2],
                                  "Vec return outside a "
                                  "Vec-returning fn")
            if self.peek()[0] in ("|", "||") or \
                    (self.at_kw("move") and
                     self.peek(1)[0] in ("|", "||")):
                raise Rt2Sa3Error("ClosureReturnUnsupported", t[2])
            if rctx is not None and rctx["kind"] is not None:
                # aggregate return (struct/payload/tuple/array/
                # string, incl. Option/Result ctor/var/call/
                # if/match/loop values) via fam-ret flattening
                pre = []
                _kind, slots = self.agg_value_elems(
                    pre, rctx["kind"], t[2], "return")
                self.expect(";")
                return self.agg_return_lines(pad, pre, slots, rctx)
            if self.at_kw("loop"):
                lines, result, _ = self.loop_lines(indent, demand_value=True)
                self.expect(";")
                return lines + [f"{pad}return {result}"]
            if self.payload_value_start() == ";":
                # return Some(v) / None / Ok(v) / Err(e) / o / f();
                # from a scalar fn (fam-try reject vocabulary)
                raise Rt2Sa3Error(
                    "PayloadReturnUnsupported", t[2],
                    "payload value returned from a scalar fn")
            pre = []
            e = self.expr(pre)
            self.expect(";")
            ak = self.agg_kind_of_text(e)
            if ak is not None:
                raise Rt2Sa3Error(
                    self.agg_return_reject_name(ak),
                    t[2], e)
            return self.ret_lines(pad, pre, e)
        if self.at_kw("if"):
            return self.if_stmt(indent)
        if self.at_kw("while"):
            self.next()
            pre = []
            self.no_struct_lit = True
            cond = self.expr(pre)
            self.no_struct_lit = False
            self.reject_agg_cond(cond, t[2])
            self.ctx.append({"kind": "while"})
            try:
                body = self.block(indent + 1)
            finally:
                self.ctx.pop()
            if not pre:
                return [f"{pad}while ({cond}) != 0 {{"] + body + [f"{pad}}}"]
            # Condition has calls/&&/||: it must be re-evaluated
            # every iteration, so it cannot hoist above the loop.
            # `while 1` + cond-check break at the top; `continue`
            # in the body jumps to the loop head, re-running the
            # check; `break` still exits the same loop.
            lines = [f"{pad}while 1 == 1 {{"]
            lines += [pad + " " + l for l in pre]
            lines.append(f"{pad} if ({cond}) == 0 {{")
            lines.append(f"{pad}  break")
            lines.append(f"{pad} }}")
            lines += body
            lines.append(f"{pad}}}")
            return lines
        if self.at_kw("loop"):
            rctx = self.current_ret_ctx()
            if self.arm_tail is not None:
                agg_kind = self.arm_tail.get("kind")
            elif rctx is not None:
                agg_kind = rctx["kind"]
            else:
                agg_kind = None
            lines, result, ctx = self.loop_lines(
                indent, agg_kind=agg_kind)
            if self.accept(";"):
                return lines
            if tail_ok and self.peek()[0] == "}":
                if ctx["bare_break"] and not ctx["value_break"]:
                    raise Rt2Sa3Error("LoopExprNoValue", t[2],
                                      "tail loop breaks without a value")
                if agg_kind is not None:
                    # incl. Option/Result loop tail (break agg
                    # value); fam-try rejected this, fam-ret
                    # flattening eats it
                    return lines + self.agg_return_lines(
                        pad, [], result, rctx)
                return lines + [f"{pad}return {result}"]
            if self.arm_tail is not None and self.peek()[0] == "}":
                if ctx["bare_break"] and not ctx["value_break"]:
                    raise Rt2Sa3Error("LoopExprNoValue", t[2],
                                      "arm tail loop breaks without a value")
                self.arm_tail["has_value"] = True
                if agg_kind is not None:
                    return lines + self.agg_assign_slots_lines(
                        pad, self.arm_tail["result"], result)
                return lines + [f"{pad}{self.arm_tail['result']} = "
                                f"({result} + 0)"]
            return lines
        if self.at_kw("for"):
            lines = self.for_stmt(indent)
            self.accept(";")
            return lines
        if self.at_kw("match"):
            rctx = self.current_ret_ctx()
            if self.arm_tail is not None:
                agg_kind = self.arm_tail.get("kind")
            elif rctx is not None:
                agg_kind = rctx["kind"]
            else:
                agg_kind = None
            lines, result, arms = self.parse_match(
                indent, agg_kind=agg_kind)
            if self.accept(";"):
                return lines
            if self.peek()[0] == "}" and (self.arm_tail is not None
                    or (self.block_kinds
                        and self.block_kinds[-1] == "fn")):
                if self.arm_tail is not None:
                    self.arm_tail["has_value"] = True
                    self.arm_tail["pending"].append(arms)
                    if agg_kind is not None:
                        return lines + \
                            self.agg_assign_slots_lines(
                                pad, self.arm_tail["result"],
                                result)
                    return lines + [f"{pad}{self.arm_tail['result']} = "
                                    f"({result} + 0)"]
                self.check_match_value(arms)
                if agg_kind is not None:
                    # incl. Option/Result match tail: agg arms
                    # assign result slots (init 0), arms that
                    # return the payload make this filler
                    # unreachable but SA-closed
                    return lines + self.agg_return_lines(
                        pad, [], result, rctx)
                return lines + [f"{pad}return {result}"]
            return lines
        if self.at_kw("break"):
            return self.break_stmt(indent)
        if self.at_kw("continue"):
            line = self.next()[2]; self.expect(";")
            return self.continue_lines(indent, line)
        # batch5: Vec index write v[idx] op= e (bounded by len)
        if t[0] == "ID" and self.peek(1)[0] == "[" and \
                self.lookup_vec_var(t[1]):
            depth, j = 0, self.i + 1
            while j < len(self.toks):
                if self.toks[j][0] == "[": depth += 1
                elif self.toks[j][0] == "]":
                    depth -= 1
                    if depth == 0: break
                j += 1
            if self.toks[j + 1][0] in ("=",) + COMPOUND_ALL:
                base = self.lookup_vec_var(t[1])
                self.check_vec_mut(base, t[2], "index write")
                if self.closure_stack and \
                        self.scope_index(t[1]) < \
                        self.closure_stack[-1]["scope_depth"]:
                    raise Rt2Sa3Error(
                        "ClosureCaptureUnsupported", t[2],
                        f"{t[1]}: Vec capture not modelled")
                self.next(); self.next()  # name [
                idx_pre = []
                idx = self.expr(idx_pre)
                self.check_scalar_text(idx, t[2])
                self.expect("]")
                op = self.next()[0]
                pre = []
                e = self.expr(pre)
                self.check_scalar_text(e, t[2])
                self.expect(";")
                lines = [pad + l for l in idx_pre]
                if re.fullmatch(r"\d+", idx.strip()):
                    i = int(idx.strip())
                    if i >= VEC_CAP:
                        raise Rt2Sa3Error("VecIndexOutOfBounds",
                                          t[2],
                                          f"{i} >= cap {VEC_CAP}")
                    lines += [pad + l for l in pre]
                    trap_pre = []
                    self.trap_if(trap_pre, f"{i} >= {base}_0")
                    lines = [pad + l for l in idx_pre] + \
                        [pad + l for l in trap_pre] + \
                        [pad + l for l in pre]
                    target = f"{base}_{i + 1}"
                    if op in COMPOUND_EXPAND:
                        lines.append(
                            f"{pad}{target} = {target} "
                            f"{COMPOUND_EXPAND[op]} ({e})")
                    elif op == "=":
                        lines.append(f"{pad}{target} = ({e}) + 0")
                    else:
                        lines.append(f"{pad}{target} {op} {e}")
                    return lines
                idxv = idx
                if not re.fullmatch(r"[A-Za-z_][A-Za-z0-9_]*", idxv):
                    idxv = self.fresh()
                    lines.append(f"{pad}let {idxv} = {idx}")
                lines += [pad + l for l in pre]
                val = e
                if op != "=":
                    sel_pre = []
                    cur = self.vec_select(sel_pre, base, idxv, t[2])
                    lines += [pad + l for l in sel_pre]
                    bop = COMPOUND_EXPAND.get(op, op[:-1])
                    val = f"({cur}) {bop} ({e})"
                valv = self.fresh()
                lines.append(f"{pad}let {valv} = {val}")
                ok = self.fresh_flag()
                lines.append(f"{pad}let mut {ok} = 0")
                for i in range(VEC_CAP):
                    lines.append(f"{pad}if {idxv} == {i} {{")
                    lines.append(f"{pad} if {i} < {base}_0 {{")
                    lines.append(f"{pad}  {base}_{i + 1} = "
                                 f"{valv} + 0")
                    lines.append(f"{pad}  {ok} = 1")
                    lines.append(f"{pad} }}")
                    lines.append(f"{pad}}}")
                trap = self.fresh()
                lines.append(f"{pad}if {ok} == 0 {{")
                lines.append(f"{pad} let {trap} = 1 / 0")
                lines.append(f"{pad}}}")
                return lines
        # batch5: Vec mutating method statements push/clear/pop
        if t[0] == "ID" and self.peek(1)[0] == "." and \
                self.peek(2)[0] == "ID" and \
                self.peek(2)[1] in ("push", "clear", "pop") and \
                self.peek(3)[0] == "(" and \
                self.lookup_vec_var(t[1]):
            base = self.lookup_vec_var(t[1])
            meth = self.peek(2)[1]
            self.check_vec_mut(base, t[2], meth)
            if self.closure_stack and \
                    self.scope_index(t[1]) < \
                    self.closure_stack[-1]["scope_depth"]:
                raise Rt2Sa3Error(
                    "ClosureCaptureUnsupported", t[2],
                    f"{t[1]}: Vec capture not modelled")
            self.next(); self.next()
            self.next()  # name . meth
            self.expect("(")
            pre = []
            if meth == "push":
                e = self.expr(pre)
                self.check_scalar_text(e, t[2])
                self.expect(")")
                self.expect(";")
                val = self.fresh()
                pre.append(f"let {val} = ({e}) + 0")
                self.trap_if(pre, f"{base}_0 >= {VEC_CAP}")
                for i in range(VEC_CAP):
                    pre.append(f"if {base}_0 == {i} {{")
                    pre.append(f" {base}_{i + 1} = {val} + 0")
                    pre.append("}")
                pre.append(f"{base}_0 = {base}_0 + 1")
                return [pad + l for l in pre]
            self.expect(")")
            self.expect(";")
            if meth == "clear":
                return [f"{pad}{base}_0 = 0"]
            # pop statement: discard the Option, keep the effect
            self.i -= 6  # rewind name . pop ( ) ; for vec_pop_slots
            slots = self.vec_pop_slots(pre)
            self.expect(";")
            return [pad + l for l in pre]
        # batch3 component writes: t.0 op= e / a[idx] op= e /
        # self.field op= e (impl value-self local copies)
        if t[0] == "ID" and t[1] == "self" and self.self_info \
                and self.peek(1)[0] == "." and self.peek(2)[0] == "ID" \
                and self.peek(3)[0] in ("=",) + COMPOUND_ALL:
            sname, skind, fields = self.self_info
            if skind == "ref":
                raise Rt2Sa3Error("SelfMutateUnsupported", t[2],
                                  "&self method writes self field")
            self.next(); self.next()
            field = self.next()
            op = self.next()[0]
            if field[1] not in fields:
                raise Rt2Sa3Error("StructUnknownField", field[2],
                                  f"{sname}.{field[1]}")
            pre = []
            e = self.expr(pre)
            self.check_scalar(e, field[2], "struct field")
            self.expect(";")
            target = fields[field[1]]
            if op in COMPOUND_EXPAND:
                return [pad + l for l in pre] + \
                    [f"{pad}{target} = {target} "
                     f"{COMPOUND_EXPAND[op]} ({e})"]
            return [pad + l for l in pre] + [f"{pad}{target} {op} {e}"]
        if t[0] == "ID" and self.peek(1)[0] == "." and \
                self.peek(2)[0] == "INT" and \
                self.peek(3)[0] in ("=",) + COMPOUND_ALL:
            base, kind, n = self.lookup_agg(t[1])
            if kind != "tuple":
                raise Rt2Sa3Error("TupleIndexUnsupported", t[2], t[1])
            self.next(); self.next()
            it = self.next()
            op = self.next()[0]
            i = int(it[1])
            if i >= n:
                raise Rt2Sa3Error("TupleIndexOutOfBounds", it[2],
                                  f"{i} >= {n}")
            if not self.agg_mut.get(base, False):
                raise Rt2Sa3Error("ImmutableAssign", t[2], t[1])
            pre = []
            e = self.expr(pre)
            self.check_scalar(e, t[2], "tuple element")
            self.expect(";")
            target = f"{base}_{i}"
            if op in COMPOUND_EXPAND:
                return [pad + l for l in pre] + \
                    [f"{pad}{target} = {target} "
                     f"{COMPOUND_EXPAND[op]} ({e})"]
            return [pad + l for l in pre] + \
                [f"{pad}{target} {op} ({e}) + 0" if op == "="
                 else f"{pad}{target} {op} {e}"]
        if t[0] == "ID" and self.peek(1)[0] == "[" and \
                self.lookup_agg(t[1])[1] == "array":
            # a[idx] op= e ; scan for the matching ] then op
            depth, j = 0, self.i + 1
            while j < len(self.toks):
                if self.toks[j][0] == "[": depth += 1
                elif self.toks[j][0] == "]":
                    depth -= 1
                    if depth == 0: break
                j += 1
            if self.toks[j + 1][0] in ("=",) + COMPOUND_ALL:
                base, kind, n = self.lookup_agg(t[1])
                if not self.agg_mut.get(base, False):
                    raise Rt2Sa3Error("ImmutableAssign", t[2], t[1])
                self.next(); self.next()  # name [
                idx_pre = []
                idx = self.expr(idx_pre)
                self.expect("]")
                op = self.next()[0]
                pre = []
                e = self.expr(pre)
                self.check_scalar(e, t[2], "array element")
                self.check_scalar(idx, t[2], "index")
                self.expect(";")
                lines = [pad + l for l in idx_pre]
                if re.fullmatch(r"\d+", idx.strip()):
                    i = int(idx.strip())
                    if i >= n:
                        raise Rt2Sa3Error("ArrayIndexOutOfBounds",
                                          t[2], f"{i} >= {n}")
                    lines += [pad + l for l in pre]
                    target = f"{base}_{i}"
                    if op in COMPOUND_EXPAND:
                        lines.append(f"{pad}{target} = {target} "
                                     f"{COMPOUND_EXPAND[op]} ({e})")
                    elif op == "=":
                        lines.append(f"{pad}{target} = ({e}) + 0")
                    else:
                        lines.append(f"{pad}{target} {op} {e}")
                    return lines
                idxv = idx
                if not re.fullmatch(r"[A-Za-z_][A-Za-z0-9_]*", idxv):
                    idxv = self.fresh()
                    lines.append(f"{pad}let {idxv} = {idx}")
                lines += [pad + l for l in pre]
                val = e
                if op != "=":
                    cur = self.array_select(pre, base, n, idxv, t[2])
                    # array_select appended to pre after lines built;
                    # rebuild: its lines belong before the store
                    lines = [pad + l for l in idx_pre]
                    if idxv != idx:
                        lines.append(f"{pad}let {idxv} = {idx}")
                    lines += [pad + l for l in pre]
                    bop = COMPOUND_EXPAND.get(op, op[:-1])
                    val = f"({cur}) {bop} ({e})"
                valv = self.fresh()
                lines.append(f"{pad}let {valv} = {val}")
                ok = self.fresh_flag()
                lines.append(f"{pad}let mut {ok} = 0")
                for i in range(n):
                    lines.append(f"{pad}if {idxv} == {i} {{")
                    lines.append(f"{pad} {base}_{i} = {valv} + 0")
                    lines.append(f"{pad} {ok} = 1")
                    lines.append(f"{pad}}}")
                trap = self.fresh()
                lines.append(f"{pad}if {ok} == 0 {{")
                lines.append(f"{pad} let {trap} = 1 / 0")
                lines.append(f"{pad}}}")
                return lines
        # field write / compound field write. sa3 takes only
        # `p.x = <simple operand>`; a compound field write or an
        # expression RHS would pass through verbatim as invalid SA,
        # so both are lowered here. Mutability is NOT checked here:
        # sa3 raises ImmutableAssign for an immutable receiver.
        if t[0] == "ID" and self.peek(1)[0] == "." and \
           self.peek(2)[0] == "ID" and \
           self.peek(3)[0] in ("=",) + COMPOUND_ALL:
            recv = self.next()
            self.next()  # .
            field = self.next()
            op = self.next()[0]
            self.check_field(recv[1], field[1], field[2])
            emitted = self.lookup_local(recv[1]) or recv[1]
            pre = []
            e = self.expr(pre)
            self.check_scalar(e, field[2], "struct field")
            self.expect(";")
            if self.ty_of(e) is not None:
                raise Rt2Sa3Error("StructFieldTypeMismatch", field[2],
                                  f"{recv[1]}.{field[1]} is i64-class")
            lines = [pad + l for l in pre]
            if op == "=":
                if not re.fullmatch(r"[A-Za-z_][A-Za-z0-9_]*|\d+", e):
                    tmp = self.fresh()
                    lines.append(f"{pad}let {tmp} = {e}")
                    e = tmp
                lines.append(f"{pad}{emitted}.{field[1]} = {e}")
            else:
                tmp = self.fresh()
                lines.append(f"{pad}let mut {tmp} = {emitted}.{field[1]}")
                if op in COMPOUND_EXPAND:
                    lines.append(f"{pad}{tmp} = {tmp} "
                                 f"{COMPOUND_EXPAND[op]} ({e})")
                else:
                    lines.append(f"{pad}{tmp} {op} {e}")
                lines.append(f"{pad}{emitted}.{field[1]} = {tmp}")
            return lines
        # assignment / compound / expression statement / tail expr
        if t[0] == "ID" and self.peek(1)[0] == "::" and \
                self.peek(2)[0] == "ID" and \
                self.peek(3)[0] in ("=",) + COMPOUND_ALL:
            raise Rt2Sa3Error("EnumVariantAssign", t[2],
                              f"{t[1]}::{self.peek(2)[1]}")
        if t[0] == "ID" and self.peek(1)[0] in ("=",) + COMPOUND_ALL:
            name_tok = self.next()
            name = name_tok[1]
            op = self.next()[0]
            self.check_for_scope(name, t[2])
            local = self.lookup_local(name)
            if self.lookup_kind(name) == "for_immut":
                raise Rt2Sa3Error("ForVarImmutableAssign", t[2],
                                  f"{name} is an immutable for variable; "
                                  f"use `for mut {name}` to reassign the copy")
            if local is None and name in self.variant_of:
                raise Rt2Sa3Error("EnumVariantAssign", t[2], name)
            if local is None and name in self.enums:
                raise Rt2Sa3Error("EnumTypeAssign", t[2], name)
            found, vty = self.lookup_var(name)
            if self.closure_stack and \
                    self.scope_index(name) >= 0 and \
                    self.scope_index(name) < \
                    self.closure_stack[-1]["scope_depth"]:
                raise Rt2Sa3Error(
                    "ClosureCaptureMutateUnsupported", t[2],
                    f"{name}: captured by copy, no write-back")
            sbase, skind = self.lookup_string(name)
            if sbase is not None:
                if op == "=":
                    pre = []
                    src = self.parse_string_expr(
                        pre, skind, name_tok[2], name)
                    self.expect(";")
                    return self.agg_store_lines(
                        pad, sbase, pre, self.string_slots(src),
                        name_tok[2])
                if op == "+=":
                    if skind != "String":
                        raise Rt2Sa3Error(
                            "StringMutateUnsupported", t[2],
                            f"+= on {skind}")
                    if not self.agg_mut.get(sbase, False):
                        raise Rt2Sa3Error("ImmutableAssign", t[2],
                                          name)
                    pre = []
                    src = self.parse_string_expr(
                        pre, "str", name_tok[2], name)
                    self.expect(";")
                    self.append_string(pre, sbase, src,
                                       name_tok[2])
                    return [pad + l for l in pre]
                raise Rt2Sa3Error("StringOpUnsupported", t[2], op)
            if op == "=" and (self.peek()[0] in ("|", "||") or
                              (self.at_kw("move") and
                               self.peek(1)[0] in ("|", "||"))):
                raise Rt2Sa3Error("ClosureAssignUnsupported", t[2],
                                  name)
            # batch5: aggregate assignment (literal/ctor/var/
            # aggregate-return call/if/match/loop value)
            _pb, _pe, _pn = self.lookup_payload_var(name)
            _ab, _ak, _an = self.lookup_agg(name)
            target_kind = ("payload", _pe) if _pb is not None else \
                ("struct", vty) if vty is not None else \
                ("vec", "i64") if self.lookup_vec_var(name) else \
                (_ak, _an) if _ak is not None else None
            ahead = self.agg_call_ahead()
            if op == "=" and (target_kind is not None or
                              (ahead is not None and
                               self.toks[ahead[1]][0] == ";")):
                if target_kind is None:
                    raise Rt2Sa3Error(
                        "VecTypeMismatch"
                        if ahead is not None and
                        ahead[0][0] == "vec" else "AggTypeMismatch",
                        t[2],
                        f"{name} is not an aggregate binding")
                pre = []
                _kind, slots = self.agg_value_elems(
                    pre, target_kind, name_tok[2], name)
                self.expect(";")
                return self.agg_store_value(
                    pad, name, local, name_tok[2], target_kind,
                    pre, slots)
            if op == "=" and \
                    self.lookup_payload_var(name)[0] is not None:
                base, ename, _n = self.lookup_payload_var(name)
                pre = []
                _en, slots = self.payload_value_elems(
                    pre, ename, name_tok[2], name)
                self.expect(";")
                return self.agg_store_lines(pad, base, pre, slots,
                                            name_tok[2])
            if self.lookup_vec_var(name):
                raise Rt2Sa3Error("VecValueUnsupported", t[2],
                                  f"{name} {op}: compound assign "
                                  "on a Vec")
            if op == "=" and \
                    self.vec_value_terminator() == ";":
                raise Rt2Sa3Error("VecTypeMismatch", t[2],
                                  f"{name} is not a Vec binding")
            if op == "=" and self.ctor_ahead() is not None:
                raise Rt2Sa3Error("PayloadTypeMismatch", t[2],
                                  f"{name} is not a payload "
                                  "binding")
            if op == "=" and vty is not None and \
                    self.peek()[0] == "ID" and \
                    self.peek(1)[0] == ";" and \
                    self.lookup_var(self.peek()[1])[1] is not None:
                # q = p; field-wise stores (by-value copy)
                pre = []
                elems = self.struct_arg_elems(pre, vty, t[2], name)
                self.expect(";")
                given = {f: v for (f, _), v in
                         zip(self.structs[vty], elems)}
                return self.struct_field_stores(
                    pad, pre, local or name, vty, given)
            if op == "=" and self.at_kw("loop"):
                if vty is not None:
                    raise Rt2Sa3Error("StructTypeMismatch", t[2], name)
                lines, result, _ = self.loop_lines(indent, demand_value=True)
                self.expect(";")
                return lines + [f"{pad}{local or name} = ({result} + 0)"]
            pre = []
            if op == "=" and self.lookup_agg(name)[1] is not None:
                base, kind, n = self.lookup_agg(name)
                if self.peek()[0] in ("(", "[") and \
                        self.agg_literal_ahead():
                    elems = self.agg_elems(pre, kind, name_tok[2])
                    self.expect(";")
                    if len(elems) != n:
                        raise Rt2Sa3Error("AggTypeMismatch",
                                          name_tok[2], name)
                    return self.agg_store_lines(pad, base, pre,
                                                elems, name_tok[2])
                if self.peek()[0] == "ID" and \
                        self.peek(1)[0] == ";" and \
                        self.lookup_agg(self.peek()[1])[1] == kind:
                    src = self.next()
                    self.expect(";")
                    sbase, _, sn = self.lookup_agg(src[1])
                    if sn != n:
                        raise Rt2Sa3Error("AggTypeMismatch",
                                          name_tok[2], name)
                    return self.agg_store_lines(
                        pad, base, pre,
                        [f"{sbase}_{i}" for i in range(n)],
                        name_tok[2])
                raise Rt2Sa3Error("AggTypeMismatch", name_tok[2],
                                  f"{name} is {kind} {n}")
            if op == "=" and self.at_struct_literal():
                sname, lit, given = self.parse_struct_literal(pre)
                self.expect(";")
                if found and vty != sname:
                    raise Rt2Sa3Error("StructTypeMismatch", name_tok[2],
                                      name)
                if found:
                    return self.struct_field_stores(
                        pad, pre, local or name, sname, given)
                self.env_stack[-1][name] = sname
                if self.scopes:
                    self.scopes[-1][name] = name
                return [pad + l for l in pre] + [f"{pad}{name} = {lit}"]
            e = self.expr(pre)
            self.check_scalar(e, name_tok[2], name)
            self.expect(";")
            ety = self.ty_of(e)
            if op != "=" and (ety is not None or vty is not None):
                raise Rt2Sa3Error("StructValueInExprUnsupported",
                                  name_tok[2], op)
            if op == "=" and ety is not None:
                # parenthesised literal temp assigned to an existing
                # struct binding: field-wise stores (rebinding the
                # stack struct is SA RegisterRedefinition); to a fresh
                # name: rename the temp def, no copy.
                m = re.fullmatch(r"\(*(__rt_t\d+)\)*", e.strip())
                core = m.group(1) if m else None
                if core and self.temp_ty.get(core) == ety and pre and \
                   pre[-1].startswith(f"let {core} = {ety} {{"):
                    if found and vty != ety:
                        raise Rt2Sa3Error("StructTypeMismatch",
                                          name_tok[2], name)
                    if found:
                        return self.struct_field_stores(
                            pad, pre, local or name, ety,
                            self.temp_given.get(core, {}))
                    pre[-1] = f"{name} = " + pre[-1][len(core) + 7:]
                    self.env_stack[-1][name] = ety
                    self.env_stack[-1][name] = ety
                    if self.scopes:
                        self.scopes[-1][name] = name
                    return [pad + l for l in pre]
                raise Rt2Sa3Error("StructCopyUnsupported", name_tok[2], e)
            if op == "=" and found and vty is not None:
                raise Rt2Sa3Error("StructTypeMismatch", name_tok[2], name)
            if self.agg_kind_of_text(e) is not None:
                raise Rt2Sa3Error("AggTypeMismatch", name_tok[2],
                                  f"{name}: aggregate value "
                                  "assigned as scalar")
            if op == "=" and not found:
                self.env_stack[-1][name] = None
            if op in COMPOUND_EXPAND:
                return [pad + l for l in pre] + \
                    [f"{pad}{local or name} = {local or name} "
                     f"{COMPOUND_EXPAND[op]} ({e})"]
            return [pad + l for l in pre] + \
                   [f"{pad}{local or name} {op} {e}"]
        # batch5: aggregate tail value / discarded aggregate
        # call or Vec value statement
        rctx = self.current_ret_ctx()
        arm_kind = self.arm_tail.get("kind") \
            if self.arm_tail is not None else None
        want_kind = arm_kind if self.arm_tail is not None else \
            rctx["kind"] if rctx is not None else None
        ahead = self.agg_call_ahead()
        vec_form = self.vec_value_terminator() in (";", "}")
        if (ahead is not None and
                self.toks[ahead[1]][0] in (";", "}")) or \
                (want_kind is not None and
                 self.agg_form_ahead(want_kind)) or vec_form:
            discard = (ahead is not None and
                       self.toks[ahead[1]][0] == ";") or \
                (vec_form and want_kind != ("vec", "i64"))
            pre = []
            kind, slots = self.agg_value_elems(
                pre, None if discard else want_kind, t[2], "tail")
            if self.accept(";"):
                return [pad + l for l in pre]
            if self.peek()[0] != "}":
                raise Rt2Sa3Error("ExpectedSemicolon",
                                  self.peek()[2])
            if arm_kind is not None:
                self.arm_tail["has_value"] = True
                return [pad + l for l in pre] + \
                    self.agg_assign_slots_lines(
                        pad, self.arm_tail["result"], slots)
            if self.arm_tail is not None and kind[0] == "vec":
                raise Rt2Sa3Error("VecValueUnsupported", t[2],
                                  "Vec match-arm value")
            if kind != want_kind:
                raise Rt2Sa3Error(
                    self.agg_return_reject_name(kind),
                    t[2], self.agg_kind_name(kind))
            if want_kind is None:
                raise Rt2Sa3Error(
                    self.agg_return_reject_name(kind),
                    t[2], self.agg_kind_name(kind))
            return self.agg_return_lines(pad, pre, slots, rctx)
        # batch5 fam-try remainder: payload ctor/var/call as a
        # discarded statement (`Some(1);` / `o;`) or as fn tail
        # in a scalar fn (loud PayloadReturnUnsupported); the
        # aggregate tail/discard forms above already claimed
        # aggregate-return calls and agg-kind tails.
        term = self.payload_value_start()
        if term == ";" or (term == "}" and self.arm_tail is None):
            pre = []
            _en, slots = self.payload_value_elems(
                pre, self.cur_ret if term == "}" else None,
                t[2], "tail" if term == "}" else "discard")
            if term == ";":
                self.expect(";")
                return [pad + l for l in pre]
            if self.cur_ret is None:
                raise Rt2Sa3Error(
                    "PayloadReturnUnsupported", t[2],
                    "payload tail value in a scalar fn")
            return self.payload_ret_lines(pad, pre, slots)
        pre = []
        e = self.expr(pre)
        if self.accept(";"):
            if self.agg_kind_of_text(e) is not None:
                return [pad + l for l in pre]
            return [pad + l for l in pre] + \
                   ([f"{pad}let {self.fresh()} = {e}"] if e.startswith("__rt_t") is False else [])
        # tail expression: only valid as block-final, caller checks }
        if self.peek()[0] != "}":
            raise Rt2Sa3Error("ExpectedSemicolon", self.peek()[2])
        ak = self.agg_kind_of_text(e)
        if ak is not None:
            if ak[0] == "string" and self.arm_tail is not None \
                    and arm_kind is None:
                raise Rt2Sa3Error(
                    "StringMatchUnsupported", t[2],
                    "match arm string value not modelled")
            raise Rt2Sa3Error(
                self.agg_return_reject_name(ak), t[2], e)
        if arm_kind is not None:
            raise Rt2Sa3Error("AggTypeMismatch", t[2],
                              "scalar tail in aggregate match arm")
        if self.arm_tail is not None:
            self.arm_tail["has_value"] = True
            return [pad + l for l in pre] + \
                   [f"{pad}{self.arm_tail['result']} = ({e}) + 0"]
        if want_kind is not None:
            raise Rt2Sa3Error(
                "VecReturnUnsupported"
                if want_kind[0] == "vec" else "ReturnTypeMismatch",
                t[2],
                f"scalar tail in "
                f"{self.agg_kind_name(want_kind)}-returning fn")
        return self.ret_lines(pad, pre, e)

    def loop_lines(self, indent, demand_value=False, agg_kind=None):
        """loop { ... } -> let mut result = 0; while 1 { ... }.
        break expr assigns result first (break_stmt). Mixed bare and
        value breaks are a Rust type error: loud, never defaulted.
        demand_value (let/assign/return) also rejects bare-only;
        no break at all is diverging and allowed (result unreachable).
        agg_kind: result is a list of slot temps, break aggregate
        values assign every slot."""
        pad = " " * indent
        t = self.next()  # loop
        if agg_kind is not None:
            result = [self.fresh()
                      for _ in range(self.agg_slot_count(agg_kind))]
        else:
            result = self.fresh()
        ctx = {"kind": "loop", "result": result,
               "agg_kind": agg_kind,
               "bare_break": False, "value_break": False}
        self.ctx.append(ctx)
        body = self.block(indent + 1)
        self.ctx.pop()
        if ctx["bare_break"] and ctx["value_break"]:
            raise Rt2Sa3Error("BreakValueMismatch", t[2],
                              "loop breaks both with and without a value")
        if demand_value and ctx["bare_break"] and not ctx["value_break"]:
            raise Rt2Sa3Error("LoopExprNoValue", t[2],
                              "loop used as a value breaks without one")
        if agg_kind is not None:
            lines = [f"{pad}let mut {r} = 0" for r in result]
        else:
            lines = [f"{pad}let mut {result} = 0"]
        lines += [f"{pad}while 1 == 1 {{"] + body + [f"{pad}}}"]
        return lines, result, ctx

    def break_stmt(self, indent):
        pad = " " * indent
        t = self.next()  # break
        loop = self._innermost_loop()
        if loop is None:
            # still consume nothing: loud reject at break token
            raise Rt2Sa3Error("BreakOutsideLoop", t[2])
        if self.accept(";"):
            return self.break_lines(indent, t[2])
        if loop["kind"] != "loop":
            raise Rt2Sa3Error("BreakValueUnsupported", t[2],
                              "break with a value only exits loop, "
                              f"not {loop['kind']}")
        pre = []
        if loop.get("agg_kind") is not None:
            _kind, slots = self.agg_value_elems(
                pre, loop["agg_kind"], t[2], "break")
            self.expect(";")
            loop["value_break"] = True
            value_lines = [pad + l for l in pre] + \
                self.agg_assign_slots_lines(
                    pad, loop["result"], slots)
            return self.break_lines(indent, t[2],
                                    value_lines=value_lines)
        e = self.expr(pre)
        self.check_scalar(e, t[2], "break value")
        self.expect(";")
        self.reject_agg_scalar(e, t[2], "break")
        loop["value_break"] = True
        value_lines = self.assign_lines(pad, loop["result"], pre, e)
        return self.break_lines(indent, t[2], value_lines=value_lines)

    def for_stmt(self, indent):
        """for [mut] i in a..b / a..=b { body } lowered to a while over
        a fresh counter: bounds bind once before the loop, the user
        variable is a fresh per-iteration copy (immutable unless
        `for mut`, whose writes hit only the copy), and continue
        emits the increment first (see stmt). Inclusive ranges use
        a done flag instead of counter+1 past the end, so
        a..=MAX does not overflow. a >= b (a > b inclusive) is
        empty, matching Rust ranges; there is no descending form.
        Arrays, iterators and method chains are loud rejects."""
        pad = " " * indent
        t = self.next()  # for
        mut = bool(self.accept("ID", "mut"))
        pt = self.peek()
        if pt[0] in ("(", "&", "[") or self.at_kw("ref"):
            raise Rt2Sa3Error("ForPatternUnsupported", pt[2],
                              "only `for [mut] name` / `for _` patterns")
        name_tok = self.expect("ID")
        name = name_tok[1]
        if name in REJECT_KW or name in (
                "in", "loop", "for", "while", "if", "else", "let", "match",
                "mut", "fn", "return", "break", "continue", "const",
                "true", "false") or (mut and name == "_"):
            raise Rt2Sa3Error("ForPatternUnsupported", name_tok[2], name)
        if name in self.fns:
            raise Rt2Sa3Error("ForVarShadowsFnUnsupported", name_tok[2],
                              name)
        if not self.accept("ID", "in"):
            raise Rt2Sa3Error("ForHeaderUnsupported", self.peek()[2],
                              "expected `in`")
        # batch5: for b in s.bytes() / "lit".bytes(), and
        # for x in v / vec![..] / Vec::new() / make() (snapshot
        # copy, so body mutation of the source Vec cannot change
        # the iteration; Rust consumes it, the source stays
        # usable here, a stated prototype residual).
        bytes_base = None
        bytes_head = []
        if self.peek()[0] == "ID" and \
                self.lookup_string(self.peek()[1])[0] and \
                self.peek(1)[0] == "." and \
                self.peek(2)[0] == "ID" and \
                self.peek(2)[1] in ("bytes", "as_bytes") and \
                self.peek(3)[0] == "(" and \
                self.peek(4)[0] == ")":
            bytes_base = self.lookup_string(self.next()[1])[0]
            self.next(); self.next(); self.next(); self.next()
        elif self.peek()[0] in ("STR", "BSTR") and \
                self.peek(1)[0] == "." and \
                self.peek(2)[0] == "ID" and \
                self.peek(2)[1] in ("bytes", "as_bytes") and \
                self.peek(3)[0] == "(" and \
                self.peek(4)[0] == ")":
            pre = []
            bytes_base = self.literal_string(pre, self.next())
            self.next(); self.next(); self.next(); self.next()
            bytes_head = [pad + l for l in pre]
        if bytes_base is None and self._str_ahead_at(self.i):
            # scan for a top-level .bytes()/.as_bytes() before {
            depth, j, found = 0, self.i, False
            while j < len(self.toks):
                tk = self.toks[j]
                if tk[0] == "(":
                    depth += 1
                elif tk[0] == ")":
                    depth -= 1
                elif depth == 0 and tk[0] in ("{", ";", "EOF"):
                    break
                elif depth == 0 and tk[0] == "." and \
                        self.toks[j+1][0] == "ID" and \
                        self.toks[j+1][1] in ("bytes",
                                               "as_bytes") and \
                        self.toks[j+2][0] == "(" and \
                        self.toks[j+3][0] == ")":
                    found = True
                    break
                j += 1
            if found:
                pre = []
                self.stop_at_bytes = True
                try:
                    bytes_base = self.parse_string_expr(
                        pre, None, t[2], "for iterable")
                finally:
                    self.stop_at_bytes = False
                self.expect(".")
                self.expect("ID")  # bytes / as_bytes
                self.expect("("); self.expect(")")
                bytes_head = [pad + l for l in pre]
        vec_base = None
        vec_end = None
        if bytes_base is None and (self.vec_value_ahead() or
                (self.peek()[0] == "ID" and
                 self.lookup_vec_var(self.peek()[1]) and
                 self.peek(1)[0] == "{")):
            pre = []
            slots = self.vec_value_slots(pre, t[2], "for")
            if self.peek()[0] == ".":
                raise Rt2Sa3Error("ForIteratorUnsupported",
                                  self.peek()[2],
                                  "method chain on a Vec")
            vec_base = self.fresh().replace("__rt_t", "__rt_u")
            self.vecs[vec_base] = VEC_CAP
            self.agg_mut[vec_base] = False
            bytes_head = [pad + l for l in pre] + \
                [f"{pad}let {vec_base}_{i} = ({s}) + 0"
                 for i, s in enumerate(slots)]
            vec_end = self.fresh()
            bytes_head.append(f"{pad}let {vec_end} = {vec_base}_0 + 0")
        if bytes_base is not None or vec_base is not None:
            counter = self.fresh()
            val = self.fresh() if name != "_" else None
            head = bytes_head + [f"{pad}let mut {counter} = 0"]

            def inc_it(ind, counter=counter):
                return [" " * ind + f"{counter} += 1"]

            seed = {}
            if name != "_":
                seed[name] = (val, "for_mut" if mut
                              else "for_immut")
            self.ctx.append({"kind": "for", "inc": inc_it})
            body = self.block(indent + 1, seed=seed)
            self.ctx.pop()
            if name != "_":
                self.expired_for.add(name)
            iter_len = vec_end if vec_base is not None else \
                f"{bytes_base}_0"
            lines = head + \
                [f"{pad}while {counter} < {iter_len} {{"]
            if name != "_":
                kw = "let mut" if mut else "let"
                sel_pre = []
                if vec_base is not None:
                    sel = self.vec_select(sel_pre, vec_base,
                                          counter, t[2])
                else:
                    sel = self.select_byte(sel_pre, bytes_base,
                                           counter)
                lines += [pad + " " + l for l in sel_pre]
                lines.append(f"{pad} {kw} {val} = ({sel} + 0)")
            lines += body
            last = body[-1] if body else ""
            if not (last.startswith(" " * (indent + 1)) and
                    not last[indent + 1:indent + 2].isspace() and
                    last.strip().split(" ")[0] in
                    ("break", "continue", "return")):
                lines += inc_it(indent + 1)
            lines.append(f"{pad}}}")
            return lines
        # batch3: for x in arr / for x in [..] -- index loop over
        # flattened components, per-iteration copy like ranges.
        # batch5: for x in array-returning call too.
        ahead = self.agg_call_ahead()
        if (self.peek()[0] == "ID" and
                self.lookup_agg(self.peek()[1])[1] == "array" and
                self.peek(1)[0] == "{") or \
                (self.peek()[0] == "[" and self.agg_literal_ahead()) or \
                (ahead is not None and ahead[0][0] == "array" and
                 self.toks[ahead[1]][0] == "{"):
            pre = []
            if ahead is not None and ahead[0][0] == "array" and \
                    self.toks[ahead[1]][0] == "{":
                _kind, elems = self.agg_value_elems(
                    pre, ahead[0], t[2], "for")
                base = self.fresh().replace("__rt_t", "__rt_u")
                self.arrays[base] = len(elems)
                self.agg_mut[base] = False
                head = [pad + l for l in pre] + \
                    [f"{pad}let {base}_{i} = ({e}) + 0"
                     for i, e in enumerate(elems)]
                n = len(elems)
            elif self.peek()[0] == "[":
                elems = self.agg_elems(pre, "array", t[2])
                base = self.fresh().replace("__rt_t", "__rt_u")
                self.arrays[base] = len(elems)
                self.agg_mut[base] = False
                head = [pad + l for l in pre] + \
                    [f"{pad}let {base}_{i} = ({e}) + 0"
                     for i, e in enumerate(elems)]
                n = len(elems)
            else:
                src = self.next()
                base, _, n = self.lookup_agg(src[1])
                head = []
            counter = self.fresh()
            val = self.fresh() if name != "_" else None
            head.append(f"{pad}let mut {counter} = 0")

            def inc(ind, counter=counter):
                return [" " * ind + f"{counter} += 1"]

            seed = {}
            if name != "_":
                seed[name] = (val, "for_mut" if mut else "for_immut")
            self.ctx.append({"kind": "for", "inc": inc})
            body = self.block(indent + 1, seed=seed)
            self.ctx.pop()
            if name != "_":
                self.expired_for.add(name)
            lines = head + [f"{pad}while {counter} < {n} {{"]
            if name != "_":
                kw = "let mut" if mut else "let"
                sel_pre = []
                sel = self.array_select(sel_pre, base, n, counter,
                                        t[2])
                lines += [pad + " " + l for l in sel_pre]
                lines.append(f"{pad} {kw} {val} = {sel}")
            lines += body
            last = body[-1] if body else ""
            if not (last.startswith(" " * (indent + 1)) and
                    not last[indent + 1:indent + 2].isspace() and
                    last.strip().split(" ")[0] in
                    ("break", "continue", "return")):
                lines += inc(indent + 1)
            lines.append(f"{pad}}}")
            return lines
        # classify the iterable before parsing: a top-level `..`
        # before the body brace is a range; `(a..b)` alone is too;
        # anything else (array/var/call/method chain) is an iterator
        if self.peek()[0] == "[":
            raise Rt2Sa3Error("ForArrayUnsupported", self.peek()[2],
                              "for over an array literal")
        depth, top_range, j = 0, False, self.i
        while j < len(self.toks):
            tok = self.toks[j]
            if tok[0] in ("(", "["):
                depth += 1
            elif tok[0] in (")", "]"):
                depth -= 1
            elif depth == 0 and tok[0] in ("{", ";", "EOF"):
                break
            elif depth == 0 and tok[0] in ("..", "..="):
                top_range = True
                break
            j += 1
        paren_range = False
        if self.peek()[0] == "(":
            depth, inner_range, k = 0, False, self.i
            while k < len(self.toks):
                tok = self.toks[k]
                if tok[0] == "(":
                    depth += 1
                elif tok[0] == ")":
                    depth -= 1
                    if depth == 0:
                        break
                elif depth == 1 and tok[0] in ("..", "..="):
                    inner_range = True
                k += 1
            paren_range = inner_range and k + 1 < len(self.toks) and \
                self.toks[k + 1][0] == "{"
        if not top_range and not paren_range:
            raise Rt2Sa3Error("ForIteratorUnsupported", self.peek()[2],
                              "only a..b / a..=b ranges; arrays, "
                              "iterators and method chains unsupported")
        if paren_range:
            self.next()  # (
        if self.peek()[0] in ("..", "..="):
            raise Rt2Sa3Error("ForRangeMissingBoundUnsupported",
                              self.peek()[2], "range needs a start bound")
        pre_s = []
        start_e = self.expr(pre_s, stop_range=True)
        self.reject_agg_scalar(start_e, t[2], "for")
        if self.peek()[0] not in ("..", "..="):
            raise Rt2Sa3Error("ForIteratorUnsupported", self.peek()[2])
        inclusive = self.next()[0] == "..="
        if self.peek()[0] in ("{", ")"):
            raise Rt2Sa3Error("ForRangeMissingBoundUnsupported",
                              self.peek()[2], "range needs an end bound")
        pre_e = []
        end_e = self.expr(pre_e)
        self.reject_agg_scalar(end_e, t[2], "for")
        if paren_range:
            self.expect(")")
        if self.peek()[0] == ".":
            raise Rt2Sa3Error("ForIteratorUnsupported", self.peek()[2],
                              "method chain on a range (rev/step_by/...)")
        counter, endv = self.fresh(), self.fresh()
        done = self.fresh() if inclusive else None
        val = self.fresh() if name != "_" else None
        lines = self.bind_lines(pad, "let mut", counter, pre_s, start_e)
        lines += self.bind_lines(pad, "let", endv, pre_e, end_e)
        if inclusive:
            lines.append(f"{pad}let mut {done} = 0")
            cond = f"({done} == 0) & ({counter} <= {endv})"
        else:
            cond = f"{counter} < {endv}"

        def inc(ind, counter=counter, endv=endv, done=done,
                inclusive=inclusive):
            p = " " * ind
            if not inclusive:
                return [f"{p}{counter} += 1"]
            return [f"{p}if {counter} == {endv} {{",
                    f"{p} {done} = 1",
                    f"{p}}} else {{",
                    f"{p} {counter} += 1",
                    f"{p}}}"]

        seed = {}
        if name != "_":
            seed[name] = (val, "for_mut" if mut else "for_immut")
        self.ctx.append({"kind": "for", "inc": inc})
        body = self.block(indent + 1, seed=seed)
        self.ctx.pop()
        if name != "_":
            self.expired_for.add(name)
        lines.append(f"{pad}while {cond} {{")
        if name != "_":
            kw = "let mut" if mut else "let"
            lines.append(f"{pad} {kw} {val} = {counter}")
        lines += body
        # fallthrough increment, unless the body ends in an
        # unconditional break/continue/return at body level
        # (continue already emitted its increment; the rest exit)
        last = body[-1] if body else ""
        if not (last.startswith(" " * (indent + 1)) and
                not last[indent + 1:indent + 2].isspace() and
                last.strip().split(" ")[0] in
                ("break", "continue", "return")):
            lines += inc(indent + 1)
        lines.append(f"{pad}}}")
        return lines

    def ret_lines(self, pad, pre, e, agg=False):
        if self.cur_ret is not None and not agg:
            # scalar return/tail value in an Option/Result fn
            # would leave the caller's out buffer unwritten
            raise Rt2Sa3Error(
                "PayloadTypeMismatch", self.peek()[2],
                f"scalar value returned from a fn returning "
                f"{self.cur_ret}")
        lines = [pad + l for l in pre]
        if e in self.variant_of:
            # sa3 return passes its operand verbatim; bare variant
            # would reach SA unresolved, so return the literal.
            lines.append(f"{pad}return {self.variant_of[e][1]}")
        elif re.fullmatch(r"[A-Za-z_][A-Za-z0-9_]*|\d+", e):
            lines.append(f"{pad}return {e}")
        else:
            tmp = self.fresh()
            lines.append(f"{pad}let {tmp} = {e}")
            lines.append(f"{pad}return {tmp}")
        return lines

    def if_expr_into(self, lines, tmp):
        """Parse `cond { arm } else ...` (`if` consumed), append sa3
        lines assigning the arm value to tmp. Arm calls hoist into
        their own branch, so an untaken arm never runs. Returns
        True when every path diverges (return/break/continue) and
        tmp is never assigned."""
        cond_pre = []
        cond = self.expr(cond_pre)
        self.reject_agg_cond(cond, self.peek()[2])
        lines += cond_pre
        then_lines, then_val = self.arm_block()
        if then_val is not None and self.is_string_text(then_val):
            raise Rt2Sa3Error(
                "StringIfExprUnsupported", self.peek()[2],
                "if-expression string arm not modelled")
        if not self.at_kw("else"):
            raise Rt2Sa3Error("IfExprMissingElse", self.peek()[2])
        self.next()
        lines.append(f"if ({cond}) != 0 {{")
        lines += then_lines
        if then_val is not None:
            lines.append(f"{tmp} = ({then_val}) + 0")
        lines.append("} else {")
        if self.at_kw("if"):
            self.next()
            else_div = self.if_expr_into(lines, tmp)
        else:
            else_lines, else_val = self.arm_block()
            if else_val is not None and \
                    self.is_string_text(else_val):
                raise Rt2Sa3Error(
                    "StringIfExprUnsupported", self.peek()[2],
                    "if-expression string arm not modelled")
            lines += else_lines
            if else_val is not None:
                lines.append(f"{tmp} = ({else_val}) + 0")
            else_div = else_val is None
        lines.append("}")
        return then_val is None and else_div

    def agg_if_value(self, pre, want, line, what):
        """if/else aggregate value: slot result temps assigned
        in each arm (arm calls stay inside their branch)."""
        result = [self.fresh()
                  for _ in range(self.agg_slot_count(want))]
        lines = [f"let mut {r} = 0" for r in result]
        if self.agg_if_into(lines, result, want):
            raise Rt2Sa3Error("IfExprBothArmsDivergeUnsupported",
                              line, what)
        pre += lines
        return want, result

    def agg_if_into(self, lines, result, want):
        """Parse `if cond {..} else ..` (`if` at cursor),
        append lines assigning result slots; True if every
        path diverges."""
        self.expect("ID")  # if
        cond_pre = []
        self.no_struct_lit = True
        cond = self.expr(cond_pre)
        self.no_struct_lit = False
        self.reject_agg_cond(cond, self.peek()[2])
        then_lines, then_slots = self.arm_block(want)
        if not self.at_kw("else"):
            raise Rt2Sa3Error("IfExprMissingElse", self.peek()[2])
        self.next()
        lines += cond_pre
        lines.append(f"if ({cond}) != 0 {{")
        lines += then_lines
        if then_slots is not None:
            lines += self.agg_assign_slots_lines(
                "", result, then_slots)
        lines.append("} else {")
        if self.at_kw("if"):
            else_div = self.agg_if_into(lines, result, want)
        else:
            else_lines, else_slots = self.arm_block(want)
            lines += else_lines
            if else_slots is not None:
                lines += self.agg_assign_slots_lines(
                    "", result, else_slots)
            else_div = else_slots is None
        lines.append("}")
        return then_slots is None and else_div

    def arm_block(self, kind=None):
        """Parse `{ stmts; tail }` of an if-expression arm.
        Returns (sa3 lines, tail value or None if the arm
        diverges via return/break/continue). Tail value is an
        expr text (scalar kind None) or slot texts (agg kind)."""
        self.expect("{")
        lines = []
        while True:
            t = self.peek()
            if t[0] == "}":
                raise Rt2Sa3Error("IfExprArmNoValue", t[2])
            if t[0] == "EOF":
                raise Rt2Sa3Error("UnterminatedBlock", t[2])
            if self.at_kw("if"):
                # tail if-expression, or statement if: try the
                # expression form, fall back to statement form
                # when it has no else / no arm value.
                save = self.i
                pre = []
                try:
                    if kind is not None:
                        _k, val = self.agg_value_elems(
                            pre, kind, t[2], "if arm")
                    else:
                        val = self.expr(pre)
                        self.reject_agg_scalar(val, t[2], "if arm")
                except Rt2Sa3Error as err:
                    if err.name not in ("IfExprMissingElse",
                                        "IfExprArmNoValue"):
                        raise
                    self.i = save
                    lines += self.stmt(1)
                    continue
                if self.accept(";"):
                    lines += pre
                    if kind is None and not val.startswith("__rt_t"):
                        lines.append(f"let {self.fresh()} = {val}")
                    continue
                if self.peek()[0] != "}":
                    raise Rt2Sa3Error("ExpectedSemicolon",
                                      self.peek()[2])
                self.next()
                return lines + pre, val
            if self.at_kw("match") or self.at_kw("loop"):
                if self.at_kw("match"):
                    mlines, val, arms = self.parse_match(
                        1, agg_kind=kind)
                    self.check_match_value(arms)
                else:
                    mlines, val, _ctx = self.loop_lines(
                        1, demand_value=True, agg_kind=kind)
                if self.accept(";"):
                    lines += mlines
                    continue
                if self.peek()[0] != "}":
                    raise Rt2Sa3Error("ExpectedSemicolon",
                                      self.peek()[2])
                self.next()
                if kind is None:
                    return lines + mlines, f"({val} + 0)"
                return lines + mlines, val
            if t[0] == "ID" and (t[1] in ("let", "const", "while",
                                           "for", "return", "break",
                                           "continue")
                                 or t[1] in REJECT_KW) or \
               (t[0] == "ID" and self.peek(1)[0] in
                    ("=",) + COMPOUND_ALL):
                lines += self.stmt(1)
                if t[1] in ("return", "break", "continue") and \
                   self.peek()[0] == "}":
                    self.next()
                    return lines, None
                continue
            if kind is not None and self.agg_form_ahead(kind):
                pre = []
                _k, slots = self.agg_value_elems(
                    pre, kind, t[2], "if arm")
                if self.accept(";"):
                    lines += pre
                    continue
                if self.peek()[0] != "}":
                    raise Rt2Sa3Error("ExpectedSemicolon",
                                      self.peek()[2])
                self.next()
                return lines + pre, slots
            pre = []
            e = self.expr(pre)
            if self.accept(";"):
                lines += pre
                if self.agg_kind_of_text(e) is None and \
                        not e.startswith("__rt_t"):
                    lines.append(f"let {self.fresh()} = {e}")
                continue
            if self.peek()[0] != "}":
                raise Rt2Sa3Error("ExpectedSemicolon", self.peek()[2])
            self.next()
            if kind is not None:
                raise Rt2Sa3Error("AggTypeMismatch", t[2],
                                  "scalar tail in aggregate "
                                  "if arm")
            if not self.is_string_text(e):
                self.reject_agg_scalar(e, t[2], "if arm")
            # string tail returns as marker text; if_expr_into
            # rejects it as StringIfExprUnsupported
            return lines + pre, e
    # ---------- match (batch2 fam4) ----------
    def check_match_value(self, arms):
        for a in arms:
            for pending in a.get("pending", []):
                self.check_match_value(pending)
            if not a["has_value"] and not a["terminates"]:
                raise Rt2Sa3Error(
                    "MatchArmNoValueUnsupported", a["line"],
                    "arm block has no tail value and does not "
                    "return/break/continue; add a tail expression")

    def _innermost_loop(self):
        for c in reversed(self.ctx):
            if c["kind"] in ("while", "loop", "for"):
                return c
        return None

    def break_lines(self, indent, line, value_lines=None, loop_ctx=None):
        """Bare break (value_lines None) or value break already
        assigned to loop result. Through a match: set its flag and
        break the match; post-match check breaks the loop."""
        pad = " " * indent
        lines = list(value_lines or [])
        for idx in range(len(self.ctx) - 1, -1, -1):
            c = self.ctx[idx]
            if c["kind"] in ("while", "loop", "for"):
                if value_lines is None and c["kind"] == "loop":
                    c["bare_break"] = True
                return lines + [f"{pad}break"]
            if c["kind"] == "match":
                if any(x["kind"] in ("while", "loop", "for")
                       for x in self.ctx[:idx]):
                    return lines + [f"{pad}{c['flag']} = 1",
                                    f"{pad}break"]
                raise Rt2Sa3Error(
                    "BreakOutsideLoop", line,
                    "break in match with no enclosing loop")
        raise Rt2Sa3Error("BreakOutsideLoop", line)

    def continue_lines(self, indent, line):
        pad = " " * indent
        loop = self._innermost_loop()
        if loop is None:
            raise Rt2Sa3Error("ContinueOutsideLoop", line)
        if loop["kind"] == "for":
            return loop["inc"](indent) + [f"{pad}continue"]
        return [f"{pad}continue"]

    def _pat_range_check(self):
        t = self.peek()
        if t[0] in ("..", "..="):
            raise Rt2Sa3Error("MatchRangeUnsupported", t[2], t[0])

    def pattern_atom(self):
        self._pat_binds = []
        pat = self._pattern_atom()
        return pat + (list(self._pat_binds),)

    def _payload_pat_binds(self, ename, var, line):
        """Parse `(pats)` / `{fields}` after a payload variant
        pattern; fill self._pat_binds [(name, mut, slot_index)]."""
        tag, arity, fields = self.variant_info(ename, var)
        scrut = self.match_scrut
        if scrut is None or scrut[0] != "payload":
            raise Rt2Sa3Error("MatchPayloadUnsupported", line,
                              f"{var}(...) on non-payload "
                              "scrutinee")
        if scrut[1] != ename:
            raise Rt2Sa3Error("MatchPayloadTypeMismatch", line,
                              f"{ename}::{var} vs {scrut[1]}")
        binds = []
        if fields is not None:
            if self.peek()[0] != "{":
                raise Rt2Sa3Error("MatchPayloadUnsupported", line,
                                  f"{ename}::{var} needs {{..}}")
            self.next()
            seen = set()
            while self.peek()[0] != "}":
                if self.peek()[0] == "..":
                    self.next()
                    if not self.accept(","): break
                    continue
                f = self.expect("ID")
                if f[1] not in fields:
                    raise Rt2Sa3Error("StructUnknownField", f[2],
                                      f"{ename}::{var}.{f[1]}")
                if f[1] in seen:
                    raise Rt2Sa3Error("MatchDuplicateField", f[2],
                                      f[1])
                seen.add(f[1])
                bname, bmut = f[1], False
                if self.accept(":"):
                    bmut = bool(self.accept("ID", "mut"))
                    bt = self.expect("ID")
                    bname = bt[1]
                    if bname != "_":
                        self._check_bind_name(bt)
                if bname != "_":
                    binds.append((bname, bmut,
                                  1 + fields.index(f[1])))
                if not self.accept(","): break
            self.expect("}")
        elif arity:
            if self.peek()[0] != "(":
                raise Rt2Sa3Error("MatchPayloadUnsupported", line,
                                  f"{ename}::{var} needs (...)")
            self.next()
            idx = 0
            if self.peek()[0] != ")":
                while True:
                    bmut = bool(self.accept("ID", "mut"))
                    bt = self.peek()
                    if bt[0] != "ID":
                        raise Rt2Sa3Error(
                            "MatchPayloadLiteralUnsupported",
                            bt[2], f"{ename}::{var} payload "
                            "pattern must bind a name or _")
                    self.next()
                    if bt[1] in ("ref", "self", "Self"):
                        raise Rt2Sa3Error(
                            "MatchRefPatternUnsupported", bt[2],
                            bt[1])
                    if self.peek()[0] in ("(", "{", "@"):
                        raise Rt2Sa3Error(
                            "MatchPayloadNestedUnsupported",
                            bt[2], bt[1])
                    if bt[1] != "_":
                        self._check_bind_name(bt)
                        binds.append((bt[1], bmut, 1 + idx))
                    idx += 1
                    if not self.accept(","): break
                    if self.peek()[0] == ")": break
            self.expect(")")
            if idx != arity:
                raise Rt2Sa3Error("EnumPayloadArity", line,
                                  f"{ename}::{var} wants {arity} "
                                  f"payload patterns, got {idx}")
        else:
            if self.peek()[0] in ("(", "{"):
                raise Rt2Sa3Error("MatchPayloadUnsupported", line,
                                  f"{ename}::{var} is unit")
        self._pat_binds = binds
        return tag

    def _pattern_atom(self):
        """Return (kind, label, key, bind_name, bind_mut, is_bool).
        kind: 'case' | 'default' | 'binding'."""
        t = self.peek()
        if t[0] == "INT":
            self.next(); self._pat_range_check()
            return ("case", t[1], ("int", int(t[1])), None, False, False)
        if t[0] == "-":
            self.next()
            n = self.peek()
            if n[0] != "INT":
                raise Rt2Sa3Error("MatchNegativePatternUnsupported", t[2],
                                  "only -<int literal> patterns")
            self.next(); self._pat_range_check()
            return ("case", "-" + n[1], ("int", -int(n[1])),
                    None, False, False)
        if t[0] == "..=":
            raise Rt2Sa3Error("MatchRangeUnsupported", t[2], "..=")
        if t[0] == "..":
            nxt = self.peek(1)
            if nxt[0] in ("INT", "-") or nxt[0] == "ID":
                raise Rt2Sa3Error("MatchRangeUnsupported", t[2], "..")
            raise Rt2Sa3Error("MatchDestructureUnsupported", t[2], "..")
        if t[0] == "(":
            raise Rt2Sa3Error("MatchTuplePatternUnsupported", t[2])
        if t[0] == "[":
            raise Rt2Sa3Error("MatchSlicePatternUnsupported", t[2])
        if t[0] == "&":
            raise Rt2Sa3Error("MatchRefPatternUnsupported", t[2], "&")
        if t[0] == "@":
            raise Rt2Sa3Error("MatchAtPatternUnsupported", t[2], "@")
        if t[0] != "ID":
            raise Rt2Sa3Error("MatchPatternUnsupported", t[2], repr(t[1]))
        name = t[1]
        if name == "_":
            self.next(); self._pat_range_check()
            return ("default", "_", None, None, False, False)
        if name in ("true", "false"):
            self.next(); self._pat_range_check()
            v = 1 if name == "true" else 0
            return ("case", str(v), ("int", v), None, False, True)
        if name == "ref":
            raise Rt2Sa3Error("MatchRefPatternUnsupported", t[2], "ref")
        if name == "mut":
            self.next()
            b = self.peek()
            if b[0] != "ID" or b[1] == "_":
                raise Rt2Sa3Error("MatchPatternUnsupported", t[2],
                                  "mut must bind a name")
            self.next()
            self._check_bind_name(b)
            if self.peek()[0] == "@":
                raise Rt2Sa3Error("MatchAtPatternUnsupported", t[2], "@")
            self._pat_range_check()
            return ("binding", None, None, b[1], True, False)
        if name in REJECT_KW or name in (
                "let", "fn", "if", "else", "while", "return", "break",
                "continue", "const", "match"):
            raise Rt2Sa3Error("MatchPatternUnsupported", t[2], name)
        self.next()
        if self.peek()[0] == "::":
            self.next()
            v = self.peek()
            if v[0] != "ID" or v[1] == "_":
                raise Rt2Sa3Error("MatchPatternUnsupported", t[2],
                                  name + "::")
            self.next()
            if self.peek()[0] == "::":
                raise Rt2Sa3Error("MatchPathUnsupported", t[2],
                                  "only Enum::Variant patterns")
            if name in self.builtins:
                if self.variant_info(name, v[1]) is None:
                    raise Rt2Sa3Error("EnumVariantUnknown", v[2],
                                      f"{name}::{v[1]}")
                tag = self._payload_pat_binds(name, v[1], t[2])
                if self.peek()[0] == "@":
                    raise Rt2Sa3Error("MatchAtPatternUnsupported",
                                      t[2], "@")
                self._pat_range_check()
                return ("case", str(tag), ("int", tag), None,
                        False, False)
            if name not in self.enums:
                raise Rt2Sa3Error("EnumUnknown", t[2], name + "::")
            if v[1] not in self.enums[name]:
                raise Rt2Sa3Error("EnumVariantUnknown", v[2],
                                  f"{name}::{v[1]}")
            if name in self.payload_enums:
                tag = self._payload_pat_binds(name, v[1], t[2])
                if self.peek()[0] == "@":
                    raise Rt2Sa3Error("MatchAtPatternUnsupported",
                                      t[2], "@")
                self._pat_range_check()
                label = f"{name}.{v[1]}"
                return ("case", label, ("int", tag), None,
                        False, False)
            if self.peek()[0] == "(":
                raise Rt2Sa3Error("MatchPayloadUnsupported", t[2],
                                  f"{name}::{v[1]}(...)")
            if self.peek()[0] == "{":
                raise Rt2Sa3Error("MatchDestructureUnsupported", t[2],
                                  f"{name}::{v[1]} {{..}}")
            if self.peek()[0] == "@":
                raise Rt2Sa3Error("MatchAtPatternUnsupported", t[2], "@")
            self._pat_range_check()
            label = f"{name}.{v[1]}"  # sa3 enum-qualified case form
            return ("case", label,
                    ("int", self.enums[name][v[1]]), None, False, False)
        if name in self.variant_of and \
                self.lookup_local(name) is None and \
                self.is_payload_enum(self.variant_of[name][0]):
            ename = self.variant_of[name][0]
            tag = self._payload_pat_binds(ename, name, t[2])
            if self.peek()[0] == "@":
                raise Rt2Sa3Error("MatchAtPatternUnsupported",
                                  t[2], "@")
            self._pat_range_check()
            label = name if ename in self.enums else str(tag)
            return ("case", label, ("int", tag), None, False,
                    False)
        if self.peek()[0] == "(":
            raise Rt2Sa3Error("MatchPayloadUnsupported", t[2], name + "(...)")
        if self.peek()[0] == "{":
            raise Rt2Sa3Error("MatchDestructureUnsupported", t[2],
                              name + " {..}")
        if self.peek()[0] == "@":
            raise Rt2Sa3Error("MatchAtPatternUnsupported", t[2], "@")
        self._pat_range_check()
        if name in self.variant_of and \
                self.lookup_local(name) is None:
            return ("case", name,
                    ("int", self.variant_of[name][1]), None, False, False)
        if name in self.consts:
            if name in self.const_vals:
                return ("case", str(self.const_vals[name]),
                        ("int", self.const_vals[name]), None, False, False)
            emitted = self.lookup_local(name) or name
            return ("case", emitted, ("label", emitted),
                    None, False, False)
        if name[0].isupper():
            raise Rt2Sa3Error("MatchPatternUnknown", t[2], name)
        self._check_bind_name(t)
        return ("binding", None, None, name, False, False)

    def _check_bind_name(self, tok):
        if tok[1].startswith("__rt_"):
            raise Rt2Sa3Error("MatchBindingReservedUnsupported", tok[2],
                              tok[1])

    def parse_patterns(self, arm_line):
        self.accept("|")  # Rust allows a leading |
        pats = [self.pattern_atom()]
        while self.accept("|"):
            pats.append(self.pattern_atom())
        if len(pats) > 1:
            if any(p[6] for p in pats):
                raise Rt2Sa3Error("MatchOrBindingUnsupported", arm_line,
                                  "payload binding inside "
                                  "or-pattern")
            if any(p[0] == "binding" for p in pats):
                raise Rt2Sa3Error("MatchOrBindingUnsupported", arm_line,
                                  "binding inside or-pattern")
            if any(p[0] == "default" for p in pats):
                raise Rt2Sa3Error("MatchOrWildcardUnsupported", arm_line,
                                  "_ inside or-pattern")
        return pats

    def arm_body(self, indent, result, bind, scrut, agg_kind=None):
        pad = " " * (indent + 2)
        lines = []
        self.scopes.append({})
        self.binding_kinds.append({})
        self.env_stack.append({})
        try:
            return self._arm_body_inner(indent, result, bind, scrut,
                                        pad, lines, agg_kind)
        finally:
            self.env_stack.pop()
            self.binding_kinds.pop()
            self.scopes.pop()

    def _arm_body_inner(self, indent, result, bind, scrut, pad,
                        lines, agg_kind=None):
        for entry in (bind or []):
            if entry[0] == "__payload_copy":
                _k, bname, bmut, ename, sbase = entry
                kw = "let mut" if bmut else "let"
                base = self.declare_payload(bname, 0, ename, bmut)
                for i in range(self.payload_slots(ename)):
                    lines.append(
                        f"{pad}{kw} {base}_{i} = {sbase}_{i} + 0")
            else:
                bname, bmut, expr_text = entry
                kw = "let mut" if bmut else "let"
                emitted = self.declare(bname, 0)
                self.env_stack[-1][bname] = None
                lines.append(
                    f"{pad}{kw} {emitted} = ({expr_text}) + 0")
        lo = self.tmp
        has_value = terminates = False
        pending = []
        if self.peek()[0] == "{":
            self.expect("{")
            info = {"result": result, "has_value": False,
                    "kind": agg_kind, "pending": []}
            saved, self.arm_tail = self.arm_tail, info
            body = []
            try:
                while self.peek()[0] != "}":
                    if self.peek()[0] == "EOF":
                        raise Rt2Sa3Error("UnterminatedBlock",
                                          self.peek()[2])
                    body += self.stmt(indent + 2)
            finally:
                self.arm_tail = saved
            self.expect("}")
            self.accept(",")
            lines += body
            has_value = info["has_value"]
            pending = info["pending"]
            last = next((l.strip() for l in reversed(body) if l.strip()),
                        "")
            terminates = last in ("break", "continue") or \
                last.startswith("return ")
        elif self.at_kw("return"):
            rt = self.next()
            rctx = self.current_ret_ctx()
            if self.peek()[0] in (",", "}"):
                if rctx is not None and rctx["kind"] is not None:
                    raise Rt2Sa3Error(
                        "PayloadReturnUnsupported"
                        if self.cur_ret is not None
                        else "StringTypeMismatch"
                        if rctx["kind"][0] == "string"
                        else "VecReturnUnsupported"
                        if rctx["kind"][0] == "vec"
                        else "ReturnTypeMismatch", rt[2],
                        "bare return in aggregate-"
                        "returning fn")
                lines.append(f"{pad}return 0")
            elif self.vec_value_terminator() in (",", "}") and \
                    (rctx is None or
                     rctx["kind"] != ("vec", "i64")):
                raise Rt2Sa3Error("VecReturnUnsupported", rt[2],
                                  "Vec return outside a "
                                  "Vec-returning fn")
            elif rctx is not None and rctx["kind"] is not None:
                pre = []
                _k, slots = self.agg_value_elems(
                    pre, rctx["kind"], rt[2], "return")
                lines += self.agg_return_lines(pad, pre, slots,
                                               rctx)
            elif self.payload_value_start() in (",", "}"):
                raise Rt2Sa3Error(
                    "PayloadReturnUnsupported", rt[2],
                    "payload value returned from a scalar fn")
            else:
                pre = []
                e = self.expr(pre)
                ak = self.agg_kind_of_text(e)
                if ak is not None:
                    raise Rt2Sa3Error(
                        self.agg_return_reject_name(ak),
                        rt[2], e)
                lines += [pad + l for l in pre]
                lines += self.ret_lines(pad, [], e)
            self.accept(",")
            has_value = terminates = True
        elif self.at_kw("break") or self.at_kw("continue"):
            kw = self.next()
            if kw[1] == "continue":
                if self.peek()[0] not in (",", ";", "}"):
                    raise Rt2Sa3Error("BreakValueUnsupported", kw[2],
                                      "continue with a value / label")
                lines += self.continue_lines(indent + 2, kw[2])
            elif self.peek()[0] in (",", ";", "}"):
                lines += self.break_lines(indent + 2, kw[2])
            else:
                loop = self._innermost_loop()
                if loop is None or loop["kind"] != "loop":
                    raise Rt2Sa3Error("BreakValueUnsupported", kw[2],
                                      "break value only exits loop")
                pre = []
                loop["value_break"] = True
                if loop.get("agg_kind") is not None:
                    _k, slots = self.agg_value_elems(
                        pre, loop["agg_kind"], kw[2], "break")
                    vl = [pad + l for l in pre] + \
                        self.agg_assign_slots_lines(
                            pad, loop["result"], slots)
                else:
                    e = self.expr(pre)
                    self.reject_agg_scalar(e, kw[2], "break")
                    vl = self.assign_lines(pad, loop["result"],
                                           pre, e)
                lines += self.break_lines(indent + 2, kw[2],
                                          value_lines=vl)
            if not self.accept(","):
                self.accept(";")
            has_value = terminates = True
        elif self.peek()[0] == "ID" and \
                self.peek(1)[0] in ("=",) + COMPOUND_ALL:
            name_tok = self.next()
            name = name_tok[1]
            op = self.next()[0]
            local = self.lookup_local(name)
            if local is None and name in self.variant_of:
                raise Rt2Sa3Error("EnumVariantAssign", self.peek()[2], name)
            sbase, skind = self.lookup_string(name)
            if sbase is not None and op in ("=", "+="):
                pre = []
                if op == "=":
                    src = self.parse_string_expr(
                        pre, skind, self.peek()[2], name)
                    lines += self.agg_store_lines(
                        pad, sbase, pre,
                        self.string_slots(src), self.peek()[2])
                else:
                    if skind != "String" or \
                            not self.agg_mut.get(sbase, False):
                        raise Rt2Sa3Error(
                            "StringMutateUnsupported",
                            self.peek()[2], name)
                    src = self.parse_string_expr(
                        pre, "str", self.peek()[2], name)
                    self.append_string(pre, sbase, src,
                                       self.peek()[2])
                    lines += [pad + l for l in pre]
                if not self.accept(",") and self.peek()[0] != "}":
                    raise Rt2Sa3Error(
                        "MatchArmCommaExpected", self.peek()[2],
                        "arm expression needs a comma")
                return lines, has_value, terminates, lo, \
                    self.tmp, pending
            if sbase is not None:
                raise Rt2Sa3Error("StringOpUnsupported",
                                  self.peek()[2], op)
            _pb, _pe, _pn = self.lookup_payload_var(name)
            _ab, _ak, _an = self.lookup_agg(name)
            _vty = self.lookup_var(name)[1]
            target_kind = ("payload", _pe) if _pb is not None else \
                ("struct", _vty) if _vty is not None else \
                ("vec", "i64") if self.lookup_vec_var(name) else \
                (_ak, _an) if _ak is not None else None
            if self.lookup_vec_var(name) and op != "=":
                raise Rt2Sa3Error("VecValueUnsupported",
                                  name_tok[2],
                                  f"{name} {op}: compound assign "
                                  "on a Vec")
            if op == "=" and not self.lookup_vec_var(name) and \
                    self.vec_value_terminator() in (",", "}"):
                raise Rt2Sa3Error("VecTypeMismatch", name_tok[2],
                                  f"{name} is not a Vec binding")
            pre = []
            if op == "=" and target_kind is not None:
                _k, slots = self.agg_value_elems(
                    pre, target_kind, name_tok[2], name)
                lines += self.agg_store_value(
                    pad, name, local, name_tok[2], target_kind,
                    pre, slots)
            else:
                e = self.expr(pre)
                self.reject_agg_scalar(e, self.peek()[2], op)
                lines += [pad + l for l in pre]
                if op in COMPOUND_EXPAND:
                    lines.append(f"{pad}{local or name} = {local or name} "
                                 f"{COMPOUND_EXPAND[op]} ({e})")
                else:
                    lines.append(f"{pad}{local or name} {op} {e}")
            # assignment is unit: has_value stays False, so an
            # expression match using it rejects loudly.
            if not self.accept(",") and self.peek()[0] != "}":
                raise Rt2Sa3Error("MatchArmCommaExpected",
                                  self.peek()[2],
                                  "arm expression needs a comma")
        else:
            started_block = self.at_kw("match") or \
                self.at_kw("if") or self.at_kw("loop")
            pre = []
            if agg_kind is not None and \
                    (self.agg_form_ahead(agg_kind)
                     or started_block):
                _k, slots = self.agg_value_elems(
                    pre, agg_kind, self.peek()[2], "match arm")
                lines += [pad + l for l in pre]
                lines += self.agg_assign_slots_lines(
                    pad, result, slots)
                has_value = True
            elif agg_kind is not None:
                # scalar arm in an aggregate match: only valid
                # as a discarded statement match; has_value
                # stays False so a value match rejects loudly.
                e = self.expr(pre)
                lines += [pad + l for l in pre]
                if self.agg_kind_of_text(e) is None and \
                        not e.startswith("__rt_t"):
                    lines.append(f"{pad}let {self.fresh()} = {e}")
            else:
                e = self.expr(pre)
                if self.is_string_text(e):
                    raise Rt2Sa3Error(
                        "StringMatchUnsupported", self.peek()[2],
                        "match arm string value not modelled")
                self.reject_agg_scalar(e, self.peek()[2],
                                       "match arm")
                lines += [pad + l for l in pre]
                lines.append(f"{pad}{result} = ({e}) + 0")
                has_value = True
            if not self.accept(",") and self.peek()[0] != "}" \
                    and not started_block:
                raise Rt2Sa3Error("MatchArmCommaExpected",
                                  self.peek()[2],
                                  "arm expression needs a comma")
        return lines, has_value, terminates, lo, self.tmp, pending

    def parse_match(self, indent, agg_kind=None):
        """Parse `match scrut { arms }`; return (lines, result, arms).
        Lines are indented relative to `indent`. The result temp
        (or slot temps for agg_kind) is always allocated;
        statement callers may discard it."""
        pad = " " * indent
        kw = self.expect("ID")  # match
        assert kw[1] == "match"
        self.match_count += 1
        pre = []
        saved_scrut = self.match_scrut
        scrut_base = scrut_ename = None
        if not self.pop_ahead() and \
                (self.vec_value_terminator() == "{" or
                (self.peek()[0] == "ID" and
                 self.lookup_vec_var(self.peek()[1]) and
                 self.peek(1)[0] == "{")):
            raise Rt2Sa3Error("VecValueUnsupported", kw[2],
                              "match on a Vec value")
        ahead = self.agg_call_ahead()
        if self.ctor_ahead() is not None or \
                (ahead is not None and ahead[0][0] == "payload" and
                 self.toks[ahead[1]][0] == "{") or \
                self.payload_value_start() == "{" or \
                (self.peek()[0] == "ID" and
                 self.lookup_payload_var(self.peek()[1])[0] and
                 self.peek(1)[0] == "{"):
            scrut_ename, slots = self.payload_value_elems(
                pre, None, kw[2], "match scrutinee")
            scrut_base = self.fresh().replace("__rt_t", "__rt_u")
            self.payloads[scrut_base] = (
                scrut_ename, self.payload_slots(scrut_ename))
            scrut_lines = pre + [
                f"let mut {scrut_base}_{i} = ({v}) + 0"
                for i, v in enumerate(slots)]
            scrut = f"{scrut_base}_0"
            self.match_scrut = ("payload", scrut_ename,
                                scrut_base)
        else:
            e = self.expr(pre)
            ak = self.agg_kind_of_text(e)
            if ak is not None:
                raise Rt2Sa3Error(
                    "MatchStructScrutineeUnsupported"
                    if ak[0] == "struct" else
                    "StringMatchUnsupported"
                    if ak[0] == "string" else
                    "MatchAggScrutineeUnsupported", kw[2], e)
            if re.fullmatch(r"[A-Za-z_][A-Za-z0-9_]*|\d+", e):
                scrut, scrut_lines = e, pre
            else:
                scrut = self.fresh()
                scrut_lines = pre + [f"let {scrut} = {e}"]
            self.match_scrut = ("scalar", None, scrut)
        self.expect("{")
        if agg_kind is not None:
            result = [self.fresh() for _ in
                      range(self.agg_slot_count(agg_kind))]
        else:
            result = self.fresh()
        flag = self.fresh_flag() \
            if any(c["kind"] in ("while", "loop", "for")
                   for c in self.ctx) else None
        self.ctx.append({"kind": "match", "flag": flag})
        arms = []
        try:
            while self.peek()[0] != "}":
                if self.peek()[0] == "EOF":
                    raise Rt2Sa3Error("UnterminatedBlock", self.peek()[2])
                arm_line = self.peek()[2]
                pats = self.parse_patterns(arm_line)
                if self.at_kw("if"):
                    raise Rt2Sa3Error("MatchGuardUnsupported",
                                      self.peek()[2], "match guard")
                self.expect("=>")
                bind = []
                if len(pats) == 1 and pats[0][6]:
                    bind = [(bn, bm, f"{scrut_base}_{slot}")
                            for bn, bm, slot in pats[0][6]]
                elif len(pats) == 1 and pats[0][0] == "binding":
                    if scrut_ename is not None:
                        bind = [("__payload_copy", pats[0][3],
                                 pats[0][4], scrut_ename,
                                 scrut_base)]
                    else:
                        bind = [(pats[0][3], pats[0][4], scrut)]
                body, has_value, terminates, lo, hi, pending = \
                    self.arm_body(indent, result, bind, scrut,
                                  agg_kind)
                arms.append({"pats": pats, "lines": body,
                             "pending": pending,
                             "has_value": has_value,
                             "terminates": terminates,
                             "line": arm_line, "lo": lo, "hi": hi})
        finally:
            self.ctx.pop()
            self.match_scrut = saved_scrut
        self.expect("}")
        if not arms:
            raise Rt2Sa3Error("MatchEmptyUnsupported", kw[2])
        seen, bool_vals, catch_all = {}, set(), False
        for a in arms:
            if catch_all:
                raise Rt2Sa3Error(
                    "MatchUnreachableArmUnsupported", a["line"],
                    "arm after catch-all (_ / binding); sa3 dispatch "
                    "would still reach it, so it is rejected")
            if len(a["pats"]) == 1 and \
                    a["pats"][0][0] in ("default", "binding"):
                catch_all = True
            for p in a["pats"]:
                if p[0] != "case":
                    continue
                if p[2] in seen:
                    raise Rt2Sa3Error("MatchDuplicateCase", a["line"],
                                      p[1])
                seen[p[2]] = a["line"]
                if p[5]:
                    bool_vals.add(int(p[1]))
        enum_cover = {}
        for a in arms:
            for p in a["pats"]:
                if p[0] == "case" and p[1] and "." in p[1]:
                    en, vn = p[1].split(".", 1)
                    enum_cover.setdefault(en, set()).add(vn)
                elif p[0] == "case" and p[1] in self.variant_of:
                    en = self.variant_of[p[1]][0]
                    enum_cover.setdefault(en, set()).add(p[1])
        enum_exhaustive = any(
            vs == self.payload_variants(en)
            for en, vs in enum_cover.items()
            if en in self.enums or en in self.builtins)
        if scrut_ename is not None:
            covered_tags = {p[2][1] for a in arms for p in a["pats"]
                            if p[0] == "case" and p[2][0] == "int"}
            all_tags = {self.variant_info(scrut_ename, v)[0]
                        for v in self.payload_variants(scrut_ename)}
            if covered_tags >= all_tags:
                enum_exhaustive = True
        if not catch_all and bool_vals != {0, 1} and \
                not enum_exhaustive:
            raise Rt2Sa3Error(
                "MatchNonExhaustiveUnsupported", kw[2],
                "add a _ / binding arm (or cover true and false); "
                "a silent miss value is not emitted")
        lines = [pad + l for l in scrut_lines]
        if agg_kind is not None:
            lines += [f"{pad}let mut {r} = 0" for r in result]
        else:
            lines.append(f"{pad}let mut {result} = 0")
        if flag:
            lines.append(f"{pad}let mut {flag} = 0")
        lines.append(f"{pad}match {scrut} {{")
        for a in arms:
            for k, p in enumerate(a["pats"]):
                label = "_" if p[0] in ("default", "binding") else p[1]
                lines.append(f"{pad} {label} => {{")
                body = a["lines"] if k == 0 else \
                    self._dup_arm_body(a)
                lines += body
                lines.append(f"{pad} }}")
        lines.append(f"{pad}}}")
        if flag:
            prop = [f"{pad} break"]
            for c in reversed(self.ctx):
                if c["kind"] in ("while", "loop", "for"):
                    break
                if c["kind"] == "match":
                    prop = ([f"{pad} {c['flag']} = 1"]
                            if c["flag"] else []) + [f"{pad} break"]
                    break
            lines.append(f"{pad}if {flag} {{")
            lines += prop
            lines.append(f"{pad}}}")
        return lines, result, arms

    def _dup_arm_body(self, arm):
        """Copy an or-pattern arm body, renaming temps allocated
        while parsing it so each sa3 arm owns its temps. The match
        result / scrutinee / break flag predate the body and keep
        their names."""
        mapping = {}
        def sub(m):
            name, num = m.group(0), int(m.group(2))
            if not (arm["lo"] < num <= arm["hi"]):
                return name
            if name not in mapping:
                if m.group(1) == "t":
                    mapping[name] = self.fresh()
                elif m.group(1) == "b":
                    mapping[name] = self.fresh_flag()
                else:
                    mapping[name] = self.fresh().replace(
                        "__rt_t", "__rt_" + m.group(1))
            return mapping[name]
        return [re.sub(r"__rt_([tbus])(\d+)", sub, l)
                for l in arm["lines"]]

    def if_stmt(self, indent):
        pad = " " * indent
        self.expect("ID")  # if
        pre = []
        self.no_struct_lit = True
        cond = self.expr(pre)
        self.no_struct_lit = False
        self.reject_agg_cond(cond, self.peek()[2])
        body = self.block(indent + 1)
        # Condition is evaluated exactly once here, so its
        # pre-statements (calls, short-circuit blocks) hoist
        # directly before the branch. For else-if this whole
        # form sits inside the else block / after a returning
        # then-branch, so it still only runs when reached.
        lines = [pad + l for l in pre] + [f"{pad}if ({cond}) != 0 {{"] + body
        if self.at_kw("else"):
            self.next()
            then_returns = body and body[-1].strip().startswith("return")
            if then_returns:
                # expander emits no end label when both branches
                # return; sequential form is equivalent here.
                if self.at_kw("if"):
                    return lines + [f"{pad}}}"] + self.if_stmt(indent)
                return lines + [f"{pad}}}"] + self.block(indent + 1)
            if self.at_kw("if"):
                inner = self.if_stmt(indent + 1)
                lines.append(f"{pad}}} else {{")
                lines += inner
                lines.append(f"{pad}}}")
            else:
                ebody = self.block(indent + 1)
                lines.append(f"{pad}}} else {{")
                lines += ebody
                lines.append(f"{pad}}}")
        else:
            lines.append(f"{pad}}}")
        return lines

    def ty(self):
        """Return ('scalar', sa3 type), ('struct', name),
        ('enum', name), ('tuple', arity) or ('array', length)."""
        t = self.peek()
        if t[0] == "(":
            self.next()
            n = 0
            if self.peek()[0] != ")":
                while True:
                    k = self.ty()[0]
                    if k not in ("scalar", "enum"):
                        raise Rt2Sa3Error("TupleElemTypeUnsupported",
                                          t[2], k)
                    n += 1
                    if not self.accept(","): break
                    if self.peek()[0] == ")": break
            self.expect(")")
            if n < 2:
                raise Rt2Sa3Error("TupleArityUnsupported", t[2])
            return "tuple", n
        if t[0] == "[":
            self.next()
            k = self.ty()[0]
            if k not in ("scalar", "enum"):
                raise Rt2Sa3Error("ArrayElemTypeUnsupported", t[2], k)
            self.expect(";")
            ln = self.expect("INT")
            self.expect("]")
            return "array", int(ln[1])
        t = self.next()
        if t[0] == "ID" and t[1] == "Self" and \
                self.current_impl is not None:
            return "struct", self.current_impl
        if t[0] == "ID" and t[1] in self.type_params:
            return "scalar", "i64"
        if t[0] == "ID" and t[1] == "Self":
            if self.peek()[0] == "::":
                raise Rt2Sa3Error("TraitAssocTypeUnsupported", t[2],
                                  "Self::Item")
            if self.cur_impl_struct is not None:
                return "struct", self.cur_impl_struct
            raise Rt2Sa3Error("SelfUnsupported", t[2],
                              "Self outside impl")
        if t[0] == "ID" and t[1] in self.traits:
            if self.peek()[0] == "<":
                raise Rt2Sa3Error("TraitGenericUnsupported", t[2],
                                  t[1] + "<...>")
            raise Rt2Sa3Error("TraitTypeUnsupported", t[2],
                              t[1] + " as a type (dyn/impl bound "
                              "not modelled)")
        if t[0] == "ID" and t[1] in self.aliases and \
                self.peek()[0] not in ("<", "::"):
            # resolve alias chain to its target kind
            target, seen = t[1], set()
            while target in self.aliases and target not in seen:
                seen.add(target)
                target = self.aliases[target]
            if target in TYPES:
                return "scalar", TYPES[target]
            if target == "String":
                return "string", "String"
            if target in self.payload_enums:
                return "payload", target
            if target in self.enums:
                return "enum", target
            if target in self.structs:
                return "struct", target
            raise Rt2Sa3Error("TypeAliasUnsupported", t[2], t[1])
        if t[0] == "&":
            # batch5: &str / &String only (flat copy, no write-back);
            # &mut String and every other borrow stay loud.
            nt = self.peek()
            if nt[0] == "ID" and nt[1] in ("str", "String"):
                self.next()
                if self.peek()[0] in ("<", "::"):
                    raise Rt2Sa3Error("GenericUnsupported", t[2],
                                      "&" + nt[1])
                return "string", "str"
            raise Rt2Sa3Error("BorrowUnsupported", t[2], "&")
        if t[0] == "&&":
            raise Rt2Sa3Error("BorrowUnsupported", t[2], "&&")
        if t[0] == "ID" and t[1] == "String":
            if self.peek()[0] in ("<", "::"):
                raise Rt2Sa3Error("GenericUnsupported", t[2],
                                  "String")
            return "string", "String"
        if t[0] == "ID" and t[1] == "str":
            raise Rt2Sa3Error("StringTypeUnsupported", t[2],
                              "bare str is unsized; use &str")
        if t[0] == "ID" and self.vec_builtin and (
                t[1] == "Vec" or
                (t[1] in ("std", "alloc") and
                 self.peek()[0] == "::")):
            # Vec<i64> / std::vec::Vec<i64> (batch5, i64 only)
            segs = [t[1]]
            while self.peek()[0] == "::" and \
                    self.peek(1)[0] == "ID":
                self.next()
                segs.append(self.next()[1])
            if segs[-1] == "Vec" and segs[:-1] in (
                    [], ["std", "vec"], ["alloc", "vec"], ["vec"]):
                if self.peek()[0] != "<":
                    raise Rt2Sa3Error("GenericUnsupported", t[2],
                                      "Vec needs <i64>")
                self.next()
                et = self.peek()
                k, _ = self.ty()
                if k != "scalar" or et[1] != "i64":
                    raise Rt2Sa3Error(
                        "VecElemTypeUnsupported", et[2],
                        f"Vec<{et[1]}>: only Vec<i64> in this "
                        "prototype")
                self.expect_gt()
                return "vec", "i64"
            # not a Vec path: fall through is impossible (tokens
            # consumed), name it as the path reject it is
            raise Rt2Sa3Error("PathUnsupported", t[2],
                              "::".join(segs))
        if t[0] == "ID" and t[1] in self.builtins:
            # Option<T> / Result<T, E>, scalar slots only
            want = 1 if t[1] == "Option" else 2
            if self.peek()[0] != "<":
                raise Rt2Sa3Error("GenericUnsupported", t[2],
                                  t[1] + " needs <...>")
            self.next()
            n = 0
            while True:
                k = self.ty()[0]
                if k not in ("scalar", "enum"):
                    raise Rt2Sa3Error("EnumPayloadTypeUnsupported",
                                      t[2], f"{t[1]}<{k}>")
                n += 1
                if not self.accept(","): break
            self.expect_gt()
            if n != want:
                raise Rt2Sa3Error("GenericArity", t[2],
                                  f"{t[1]} wants {want} type args")
            return "payload", t[1]
        if t[0] == "ID" and t[1] in self.enums:
            if self.peek()[0] == "<":
                raise Rt2Sa3Error("GenericUnsupported", t[2], t[1])
            if self.peek()[0] == "::":
                raise Rt2Sa3Error("PathUnsupported", t[2], t[1] + "::")
            if t[1] in self.payload_enums:
                return "payload", t[1]
            return "enum", t[1]
        if t[0] == "ID" and t[1] in TYPES:
            if self.peek()[0] == "<":
                raise Rt2Sa3Error("GenericUnsupported", t[2], t[1])
            return "scalar", TYPES[t[1]]
        if t[0] == "ID" and t[1] in self.structs:
            if self.peek()[0] == "<":
                raise Rt2Sa3Error("GenericUnsupported", t[2], t[1])
            if self.peek()[0] == "::":
                raise Rt2Sa3Error("PathUnsupported", t[2], t[1] + "::")
            return "struct", t[1]
        if t[0] == "ID" and t[1] == "fn" and self.peek()[0] == "(":
            # fn(i64, ...) -> T closure parameter type; T may be
            # an aggregate kind (batch5)
            self.next()
            n = 0
            if self.peek()[0] != ")":
                while True:
                    k = self.ty()[0]
                    if k not in ("scalar", "enum", "struct",
                                 "payload"):
                        raise Rt2Sa3Error("ClosureParamUnsupported",
                                          t[2], k)
                    n += 1
                    if not self.accept(","): break
                    if self.peek()[0] == ")": break
            self.expect(")")
            ret_kind = None
            if self.accept("->"):
                if self.peek()[0] == "(" and \
                        self.peek(1)[0] == ")":
                    self.next(); self.next()
                else:
                    k, v = self.ty()
                    if k in self.AGG_KINDS:
                        ret_kind = (k, v)
                    elif k == "closure":
                        raise Rt2Sa3Error(
                            "ClosureReturnUnsupported", t[2], k)
            return "closure", n, ret_kind
        if t[0] == "ID" and t[1] == "impl" and \
                self.peek()[0] == "ID" and \
                self.peek()[1] in ("Fn", "FnMut", "FnOnce"):
            self.next()  # Fn
            if self.peek()[0] == "(":
                self.next()
                n = 0
                if self.peek()[0] != ")":
                    while True:
                        k = self.ty()[0]
                        if k not in ("scalar", "enum", "struct",
                                     "payload"):
                            raise Rt2Sa3Error(
                                "ClosureParamUnsupported", t[2], k)
                        n += 1
                        if not self.accept(","): break
                        if self.peek()[0] == ")": break
                self.expect(")")
                ret_kind = None
                if self.accept("->"):
                    if self.peek()[0] == "(" and \
                            self.peek(1)[0] == ")":
                        self.next(); self.next()
                    else:
                        k, v = self.ty()
                        if k in self.AGG_KINDS:
                            ret_kind = (k, v)
                        elif k == "closure":
                            raise Rt2Sa3Error(
                                "ClosureReturnUnsupported", t[2], k)
                return "closure", n, ret_kind
            if self.peek()[0] == "<":
                raise Rt2Sa3Error("ClosureParamUnsupported", t[2],
                                  "impl Fn<...> parenthesised form "
                                  "only")
            raise Rt2Sa3Error("ImplTraitUnsupported", t[2],
                              "impl Trait")
        if t[0] == "ID":
            if t[1] == "impl":
                raise Rt2Sa3Error("ImplTraitUnsupported", t[2], "impl Trait")
            if t[1] in REJECT_KW:
                raise Rt2Sa3Error(REJECT_KW[t[1]], t[2], t[1])
            if self.peek()[0] == "<":
                # Vec<i64> / Option<i64> / Foo<3> / i64<..>: generic
                # type application, whatever the head name is
                raise Rt2Sa3Error("GenericUnsupported", t[2],
                                  t[1] + "<...>")
            if self.peek()[0] == "::":
                # qualified path type; generic if <...> appears in it
                i = self.i
                while self.toks[i][0] not in (",", ")", ";", "=", "->",
                                               "{", "}", "EOF"):
                    if self.toks[i][0] == "<":
                        raise Rt2Sa3Error("GenericUnsupported", t[2],
                                          t[1] + "::...<...>")
                    i += 1
                raise Rt2Sa3Error("PathUnsupported", t[2], t[1] + "::")
            if t[1] in TYPES:
                return TYPES[t[1]]
            if self.peek()[0] == "(" and \
                    self.generic_in_span("(", ")", self.i + 1):
                raise Rt2Sa3Error("GenericUnsupported", t[2], t[1] + "(...<...>)")
            raise Rt2Sa3Error("TypeUnsupported", t[2], t[1])
        if t[0] in ("[", "("):
            # [Vec<i64>; 3] / (Vec<i64>, i64): generic inside a
            # container type is still generic, name it so
            if self.generic_in_span(t[0], "]" if t[0] == "[" else ")"):
                raise Rt2Sa3Error("GenericUnsupported", t[2],
                                  t[0] + "...<...>")
            raise Rt2Sa3Error("TypeUnsupported", t[2], repr(t[1]))
        if t[0] == "*":
            i = self.i
            while self.toks[i][0] not in (",", ")", ";", "=", "->",
                                           "{", "}", "EOF"):
                if self.toks[i][0] == "<":
                    raise Rt2Sa3Error("GenericUnsupported", t[2], "*...<...>")
                i += 1
            raise Rt2Sa3Error("TypeUnsupported", t[2], repr(t[1]))
        if t[0] == "<":
            # <T as Trait>::Item qualified-self type
            raise Rt2Sa3Error("GenericUnsupported", t[2], "<... as ...>::")
        raise Rt2Sa3Error("TypeUnsupported", t[2], repr(t[1]))

    def generic_in_span(self, open_kind, close_kind, start=None):
        """From just after an opener, is there a `<` before its match?"""
        i, depth = (self.i if start is None else start), 1
        while i < len(self.toks):
            kind = self.toks[i][0]
            if kind == "EOF":
                return False
            if kind == open_kind:
                depth += 1
            elif kind == close_kind:
                depth -= 1
                if depth == 0:
                    return False
            elif kind == "<" and depth >= 1:
                return True
            i += 1
        return False

    def prescan_structs(self):
        # pass 1: collect top-level struct decls so a struct may be
        # used before its declaration; decls are hoisted above all
        # fns in the output because sa3 registers them in line order.
        # Malformed decls are not registered here; item() rejects
        # them loudly when it reaches the declaration.
        toks, depth, i = self.toks, 0, 0
        while i < len(toks):
            t = toks[i]
            if t[0] == "{":
                depth += 1
            elif t[0] == "}":
                depth -= 1
            elif depth == 0 and t[0] == "ID" and t[1] == "struct" and \
                    toks[i+1][0] == "ID" and toks[i+2][0] == "{":
                name, fields, j, ok = toks[i+1][1], [], i + 3, True
                while toks[j][0] != "}":
                    if toks[j][0] == "ID" and toks[j][1] == "pub":
                        j += 1
                        if toks[j][0] == "(":
                            while toks[j][0] != ")": j += 1
                            j += 1
                    if toks[j][0] == "ID" and toks[j+1][0] == ":" and \
                            toks[j+2][0] == "ID":
                        fields.append((toks[j][1], toks[j+2][1]))
                        j += 3
                        if toks[j][0] == ",": j += 1
                    else:
                        ok = False; break
                if ok:
                    self.structs[name] = fields
                i = j
            i += 1

    def prescan_aliases(self):
        """type Name = Target; at top level (scalar/enum/struct
        target or alias chain). Generic/container alias is not
        registered; item() rejects it loudly."""
        toks, depth, i = self.toks, 0, 0
        while i < len(toks):
            t = toks[i]
            if t[0] == "{": depth += 1
            elif t[0] == "}": depth -= 1
            elif depth == 0 and t[0] == "ID" and t[1] == "type" and \
                    toks[i+1][0] == "ID" and toks[i+2][0] == "=" and \
                    toks[i+3][0] == "ID" and toks[i+4][0] == ";":
                self.aliases[toks[i+1][1]] = toks[i+3][1]
                i += 4
            i += 1

    def _arity_at(self, open_idx):
        toks, depth, arity, j = self.toks, 0, 0, open_idx
        while j < len(toks):
            if toks[j][0] == "(": depth += 1
            elif toks[j][0] == ")":
                depth -= 1
                if depth == 0: break
            elif toks[j][0] == "," and depth == 1: arity += 1
            j += 1
        inner = toks[open_idx+1:j]
        # trailing comma does not add a param
        if inner and inner[-1][0] == ",":
            arity -= 1
        return (arity + 1 if inner else 0), j

    def ret_kind_at(self, idx, impl_struct=None):
        """Classify a fn return type at token idx (just past the
        param close paren, or at the `->` itself) for the fn_ret
        registry: aggregate kind or None (scalar/enum/unit/
        closure). Classification only; fn_item's ty() is the
        loud checker, so a malformed aggregate shape still
        rejects there even if a call site read this first."""
        toks = self.toks

        def tok(j):
            return toks[min(j, len(toks) - 1)]

        if tok(idx)[0] != "->":
            return None
        j = idx + 1
        t = tok(j)
        if t[0] == "(":
            if tok(j + 1)[0] == ")":
                return None
            depth, commas, k = 0, 0, j
            while k < len(toks):
                kk = toks[k][0]
                if kk in ("(", "[", "<"):
                    depth += 1
                elif kk in (")", "]", ">"):
                    depth -= 1
                    if depth == 0:
                        break
                elif kk == ">>":
                    depth -= 2
                elif kk == "," and depth == 1:
                    commas += 1
                elif kk == "EOF":
                    break
                k += 1
            return "tuple", commas + 1
        if t[0] == "&":
            nt = tok(j + 1)
            if nt[0] == "ID" and nt[1] in ("str", "String"):
                return "string", "str"
            return None
        if t[0] == "[":
            # [T; n]
            k = j + 1
            while tok(k)[0] not in (";", "]", "EOF"):
                k += 1
            if tok(k)[0] == ";" and tok(k + 1)[0] == "INT":
                return "array", int(tok(k + 1)[1])
            return None
        if t[0] == "ID":
            # Vec<i64> / std::vec::Vec<i64>: one more agg kind
            segs, k = [], j
            while tok(k)[0] == "ID":
                segs.append(tok(k)[1]); k += 1
                if tok(k)[0] == "::" and tok(k + 1)[0] == "ID":
                    k += 1; continue
                break
            if self.vec_builtin and segs and segs[-1] == "Vec" and \
                    segs[:-1] in ([], ["std", "vec"],
                                  ["alloc", "vec"], ["vec"]) and \
                    tok(k)[0] == "<":
                return "vec", "i64"
            name = t[1]
            if name == "Self" and impl_struct is not None:
                return "struct", impl_struct
            seen = set()
            while name in self.aliases and name not in seen:
                seen.add(name)
                name = self.aliases[name]
            if name in self.structs:
                return "struct", name
            if name in self.payload_enums or name in self.builtins:
                return "payload", name
            if name == "String":
                return "string", "String"
            if name == "str":
                # bare str: ty() in fn_item rejects loudly
                return "string", "str"
        return None

    # ---------- batch5 fam-trait: signatures / registry
    def _span_end(self, open_idx):
        """Index just past the bracket matching toks[open_idx]."""
        toks = self.toks
        close = {"(": ")", "{": "}", "[": "]"}[toks[open_idx][0]]
        depth, i = 0, open_idx
        while i < len(toks):
            if toks[i][0] == toks[open_idx][0]:
                depth += 1
            elif toks[i][0] == close:
                depth -= 1
                if depth == 0:
                    return i + 1
            elif toks[i][0] == "EOF":
                break
            i += 1
        raise Rt2Sa3Error("UnterminatedBlock", toks[open_idx][2],
                          toks[open_idx][0])

    def _split_top(self, a, b):
        """Split toks[a:b] on top-level commas -> [(a, b), ...]."""
        toks, parts, depth, start = self.toks, [], 0, a
        for i in range(a, b):
            k = toks[i][0]
            if k in ("(", "[", "{", "<"):
                depth += 1
            elif k in (")", "]", "}", ">"):
                depth -= 1
            elif k == ">>":
                depth -= 2
            elif k == "<<":
                depth += 2
            elif k == "," and depth == 0:
                parts.append((start, i)); start = i + 1
        if start < b:
            parts.append((start, b))
        return parts

    def fn_sig_at(self, fn_idx):
        """Token-level signature of the fn at toks[fn_idx]:
        self kind, [(param name|None, type token values, line)],
        return type token values, terminator ';' (required) or
        '{' (body), and the index just past the item. Generic
        methods and where clauses are loud here so trait/impl
        signatures can be compared before any body is parsed."""
        toks = self.toks
        name_tok = toks[fn_idx + 1]
        if name_tok[0] != "ID":
            raise Rt2Sa3Error("Expected", name_tok[2], "fn name")
        j = fn_idx + 2
        if toks[j][0] == "<":
            depth, bound = 0, False
            while j < len(toks):
                k = toks[j][0]
                if k == "<":
                    depth += 1
                elif k == ">":
                    depth -= 1
                    if depth == 0:
                        j += 1; break
                elif k == ">>":
                    depth -= 2
                    if depth <= 0:
                        j += 1; break
                elif k == ":" and depth == 1:
                    bound = True
                elif k in ("{", ";", "EOF"):
                    break
                j += 1
            raise Rt2Sa3Error(
                "GenericBoundUnsupported" if bound
                else "GenericUnsupported",
                name_tok[2], name_tok[1] + "<...>")
        if toks[j][0] != "(":
            raise Rt2Sa3Error("Expected", toks[j][2],
                              f"( got {toks[j][1]!r}")
        close = self._span_end(j) - 1
        self_kind, params = None, []
        for idx, (a, b) in enumerate(self._split_top(j + 1, close)):
            seg = toks[a:b]
            if not seg:
                continue
            vals = [x[1] for x in seg]
            if "self" in vals:
                if vals == ["self"] or vals == ["mut", "self"]:
                    self_kind = "value"
                elif vals == ["&", "self"]:
                    self_kind = "ref"
                elif vals == ["&", "mut", "self"]:
                    raise Rt2Sa3Error(
                        "BorrowUnsupported", seg[0][2],
                        "&mut self: write-back not modelled")
                else:
                    raise Rt2Sa3Error("SelfUnsupported", seg[0][2],
                                      "typed self")
                if idx != 0:
                    raise Rt2Sa3Error("SelfUnsupported", seg[0][2],
                                      "self must be first")
                continue
            if seg[0][0] == "ID" and seg[0][1] == "ref":
                raise Rt2Sa3Error("RefUnsupported", seg[0][2], "ref")
            k = 1 if seg[0][0] == "ID" and seg[0][1] == "mut" \
                and len(seg) > 1 else 0
            if seg[k][0] == "ID" and k + 1 < len(seg) and \
                    seg[k + 1][0] == ":":
                params.append((seg[k][1],
                               tuple(x[1] for x in seg[k + 2:]),
                               seg[k][2]))
            elif k:
                raise Rt2Sa3Error("Expected", seg[0][2],
                                  "param name after mut")
            elif seg[0][0] in ("(", "["):
                raise Rt2Sa3Error("ParamPatternUnsupported",
                                  seg[0][2], name_tok[1])
            else:
                # unnamed param: only a trait required signature
                params.append((None, tuple(vals), seg[0][2]))
        j = close + 1
        ret = ()
        if toks[j][0] == "->":
            a, depth = j + 1, 0
            j = a
            while j < len(toks):
                k = toks[j][0]
                if k in ("(", "[", "<"):
                    depth += 1
                elif k in (")", "]", ">"):
                    depth -= 1
                elif k == ">>":
                    depth -= 2
                elif depth == 0 and k in ("{", ";", "EOF"):
                    break
                elif depth == 0 and k == "ID" and toks[j][1] == "where":
                    raise Rt2Sa3Error("WhereUnsupported", toks[j][2],
                                      name_tok[1] + " where ...")
                j += 1
            ret = tuple(x[1] for x in toks[a:j])
        if toks[j][0] == "ID" and toks[j][1] == "where":
            raise Rt2Sa3Error("WhereUnsupported", toks[j][2],
                              name_tok[1] + " where ...")
        if toks[j][0] not in ("{", ";"):
            raise Rt2Sa3Error("Expected", toks[j][2],
                              f"{{ or ; got {toks[j][1]!r}")
        return {"name": name_tok[1], "line": name_tok[2],
                "self_kind": self_kind, "params": params,
                "ret": ret, "term": toks[j][0], "index": fn_idx,
                "open_idx": close - (close - (fn_idx + 2)),
                "end_idx": self._span_end(j) if toks[j][0] == "{"
                else j + 1}

    def _resolve_alias(self, name):
        seen = set()
        while name in self.aliases and name not in seen:
            seen.add(name); name = self.aliases[name]
        return name

    def validate_trait_type(self, vals, line, is_return=False,
                            slot=False):
        """A trait method param/return type must be lowerable by
        the existing fn_item machinery; dyn/bound/assoc forms get
        their own loud names instead of a generic mismatch."""
        vals = list(vals)
        if not vals or vals == ["(", ")"]:
            if slot or not is_return:
                raise Rt2Sa3Error("TypeUnsupported", line, "()")
            return
        if "dyn" in vals:
            raise Rt2Sa3Error("DynUnsupported", line, "dyn Trait")
        if vals[0] in ("&", "&&"):
            # &str / &String flat copy, param or return (fam-string
            # + fam-ret); every other borrow stays loud
            if not slot and vals[0] == "&" and len(vals) == 2 \
                    and vals[1] in ("str", "String"):
                return
            raise Rt2Sa3Error("BorrowUnsupported", line, vals[0])
        if vals[0] == "*":
            raise Rt2Sa3Error("DerefUnsupported", line, "*T")
        if vals[0] == "<":
            raise Rt2Sa3Error("GenericUnsupported", line,
                              "<... as ...>::")
        if "::" in vals:
            if "Self" in vals:
                raise Rt2Sa3Error("TraitAssocTypeUnsupported", line,
                                  "Self::Item")
            # std::vec::Vec<i64> path form (fam-vec), param or
            # return; other paths stay loud
            if not slot and self.vec_builtin and \
                    vals[-4:] == ["Vec", "<", "i64", ">"] and \
                    vals[:-4] in (["std", "::", "vec", "::"],
                                   ["alloc", "::", "vec", "::"],
                                   ["vec", "::"]):
                return
            raise Rt2Sa3Error("PathUnsupported", line,
                              "::".join(vals))
        if vals[0] == "impl":
            if len(vals) > 1 and vals[1] in ("Fn", "FnMut", "FnOnce"):
                raise Rt2Sa3Error("ClosureParamUnsupported", line,
                                  "closure param of trait method")
            raise Rt2Sa3Error("ImplTraitUnsupported", line,
                              "impl Trait")
        if vals[0] == "fn":
            raise Rt2Sa3Error(
                "ClosureReturnUnsupported" if is_return
                else "ClosureParamUnsupported", line,
                "closure type in trait method")
        if vals[0] == "(":
            if not is_return or slot:
                raise Rt2Sa3Error("TupleParamUnsupported", line,
                                  "tuple")
            # aggregate return via fam-ret; scalar/enum elems
            # only, as ty() enforces for inherent methods
            inner, depth, parts, start = vals[1:-1], 0, [], 0
            for i, v in enumerate(inner):
                if v in ("<", "(", "["):
                    depth += 1
                elif v in (">", ")", "]", ">>"):
                    depth -= 2 if v == ">>" else 1
                elif v == "," and depth == 0:
                    parts.append(inner[start:i]); start = i + 1
            parts.append(inner[start:])
            if len(parts) < 2:
                raise Rt2Sa3Error("TupleArityUnsupported", line)
            for part in parts:
                if len(part) != 1 or \
                        self._resolve_alias(part[0]) not in TYPES \
                        and (self._resolve_alias(part[0]) \
                             not in self.enums or
                             self._resolve_alias(part[0]) \
                             in self.payload_enums):
                    raise Rt2Sa3Error(
                        "TupleElemTypeUnsupported", line,
                        " ".join(part))
            return
        if vals[0] == "[":
            if not is_return or slot:
                raise Rt2Sa3Error("ArrayParamUnsupported", line,
                                  "array")
            if len(vals) != 5 or vals[2] != ";" or \
                    not vals[3].isdigit() or vals[4] != "]":
                raise Rt2Sa3Error("TypeUnsupported", line,
                                  " ".join(vals))
            if self._resolve_alias(vals[1]) not in TYPES and \
                    (self._resolve_alias(vals[1]) not in self.enums
                     or self._resolve_alias(vals[1])
                     in self.payload_enums):
                raise Rt2Sa3Error("ArrayElemTypeUnsupported", line,
                                  vals[1])
            return
        head = self._resolve_alias(vals[0])
        if len(vals) > 1 and vals[1] == "<":
            if self.vec_builtin and vals[0] == "Vec":
                # Vec<i64> param by value; Vec return registers
                # ("vec", "i64") and stays loud at impl/call
                # sites exactly like an inherent impl method
                if slot:
                    raise Rt2Sa3Error(
                        "EnumPayloadTypeUnsupported", line,
                        vals[0] + "<...>")
                if vals != ["Vec", "<", "i64", ">"]:
                    raise Rt2Sa3Error(
                        "VecElemTypeUnsupported", line,
                        "Vec<" + " ".join(vals[2:-1]) +
                        ">: only Vec<i64> in this prototype")
                return
            if head not in self.builtins:
                raise Rt2Sa3Error("GenericUnsupported", line,
                                  vals[0] + "<...>")
            if slot:
                raise Rt2Sa3Error("EnumPayloadTypeUnsupported",
                                  line, vals[0] + "<...>")
            # Option/Result return via fam-ret aggregate ABI
            # inner slots: scalar/enum only, one level
            inner = vals[2:-1] if vals[-1] == ">" else vals[2:]
            depth, parts, start = 0, [], 0
            for i, v in enumerate(inner):
                if v in ("<", "(", "["):
                    depth += 1
                elif v in (">", ")", "]", ">>"):
                    depth -= 2 if v == ">>" else 1
                elif v == "," and depth == 0:
                    parts.append(inner[start:i]); start = i + 1
            parts.append(inner[start:])
            for part in parts:
                self.validate_trait_type(part, line, slot=True)
            return
        if len(vals) != 1:
            raise Rt2Sa3Error("TypeUnsupported", line,
                              " ".join(vals))
        if head == "Self" or head in self.structs:
            if slot:
                raise Rt2Sa3Error("EnumPayloadTypeUnsupported",
                                  line, vals[0])
            # struct/Self return via fam-ret aggregate ABI
            return
        if head in self.payload_enums or head in self.builtins:
            if head in self.builtins:
                raise Rt2Sa3Error("GenericUnsupported", line,
                                  vals[0] + " needs <...>")
            if slot:
                raise Rt2Sa3Error("EnumPayloadTypeUnsupported",
                                  line, vals[0])
            # payload-enum return via fam-ret aggregate ABI
            return
        if head == "String":
            if slot:
                raise Rt2Sa3Error("EnumPayloadTypeUnsupported",
                                  line, vals[0])
            return
        if head == "str":
            raise Rt2Sa3Error("StringTypeUnsupported", line,
                              "bare str is unsized; use &str")
        if head in TYPES or head in self.enums:
            if slot and head in self.payload_enums:
                raise Rt2Sa3Error("EnumPayloadTypeUnsupported",
                                  line, vals[0])
            return
        if head in self.traits:
            raise Rt2Sa3Error("TraitTypeUnsupported", line,
                              head + " as a type (dyn/impl bound "
                              "not modelled)")
        if vals[0] in REJECT_KW:
            raise Rt2Sa3Error(REJECT_KW[vals[0]], line, vals[0])
        raise Rt2Sa3Error("TypeUnsupported", line, vals[0])

    def _norm_type(self, vals, struct_name):
        if tuple(vals) == ("(", ")"):
            return ()
        out = []
        for v in vals:
            v = self._resolve_alias(v)
            if struct_name and v == struct_name:
                v = "Self"
            out.append(v)
        return tuple(out)

    def _sig_key(self, sig, struct_name):
        return (sig["self_kind"],
                tuple(self._norm_type(t, struct_name)
                      for _n, t, _l in sig["params"]),
                self._norm_type(sig["ret"], struct_name))

    def _ret_kind_of_vals(self, vals, struct_name):
        """Aggregate return kind of a trait method return type
        (token values), mirroring ret_kind_at for inherent
        methods: the unified fam-ret ABI kind or None. `Self`
        resolves against the implementing struct (the dummy
        struct while checking a default body)."""
        vals = list(vals)
        if not vals or vals == ["(", ")"]:
            return None
        if vals[0] == "(":
            depth, commas = 0, 0
            for v in vals:
                if v in ("(", "[", "<"):
                    depth += 1
                elif v in (")", "]", ">"):
                    depth -= 1
                elif v == ">>":
                    depth -= 2
                elif v == "," and depth == 1:
                    commas += 1
            return "tuple", commas + 1
        if vals[0] == "&":
            if len(vals) == 2 and vals[1] in ("str", "String"):
                return "string", "str"
            return None
        if vals[0] == "[":
            if len(vals) == 5 and vals[2] == ";" and \
                    vals[3].isdigit():
                return "array", int(vals[3])
            return None
        if self.vec_builtin and vals[-4:] == \
                ["Vec", "<", "i64", ">"] and \
                vals[:-4] in ([], ["std", "::", "vec", "::"],
                               ["alloc", "::", "vec", "::"],
                               ["vec", "::"]):
            return "vec", "i64"
        name = vals[0]
        if name == "Self" and struct_name is not None:
            return "struct", struct_name
        name = self._resolve_alias(name)
        if name in self.structs:
            return "struct", name
        if name in self.payload_enums or name in self.builtins:
            return "payload", name
        if name == "String":
            return "string", "String"
        if name == "str":
            return "string", "str"
        return None

    def _classify_type(self, vals, struct_name):
        """call_args kind tuple for a trait method param type."""
        vals = list(vals)
        if not vals:
            return ("scalar",)
        if vals[0] == "&" and len(vals) == 2 and \
                vals[1] in ("str", "String"):
            return ("string", "str")
        head = self._resolve_alias(vals[0])
        if head == "Self":
            return ("struct", struct_name)
        if head == "String":
            return ("string", "String")
        if head == "str":
            return ("string", "str")
        if head in self.structs:
            return ("struct", head)
        if self.vec_builtin and vals[-4:] == \
                ["Vec", "<", "i64", ">"]:
            return ("vec", "i64")
        if head in self.payload_enums or head in self.builtins:
            return ("payload", head)
        if head == "fn" or (head == "impl" and len(vals) > 1 and
                            vals[1] in ("Fn", "FnMut", "FnOnce")):
            inner = vals[vals.index("(") + 1:] \
                if "(" in vals else []
            depth, arity = 0, 0
            for v in inner:
                if v in ("(", "[", "<"):
                    depth += 1
                elif v in (")", "]", ">"):
                    if depth == 0:
                        break
                    depth -= 1
                elif v == "," and depth == 0:
                    arity += 1
            has = any(v not in (")", ",") for v in inner)
            return ("closure", arity + 1 if has else 0)
        if vals[0] == "(":
            rk = self._ret_kind_of_vals(vals, struct_name)
            return ("tuple", rk[1] if rk else 0)
        if vals[0] == "[":
            rk = self._ret_kind_of_vals(vals, struct_name)
            return ("array", rk[1] if rk else 0)
        return ("scalar",)

    def _trait_mangled(self, trait, struct_name, method):
        base = f"__rt_trait_{trait}_{struct_name}_{method}"
        cand, k = base, 1
        while cand in self.all_ids:
            k += 1; cand = f"{base}_{k}"
        return cand

    def register_method(self, struct_name, method, info, origin):
        """Insert into the shared methods registry. Inherent wins
        over trait (Rust resolution); two traits offering the
        same name mark the entry ambiguous for p.m() while
        Trait::m(p) still resolves via trait_impls."""
        info = dict(info); info["origin"] = origin
        key = (struct_name, method)
        existing = self.methods.get(key)
        if existing is None:
            self.methods[key] = info
            return info
        if existing.get("ambiguous"):
            if origin == "inherent":
                self.methods[key] = info
            elif origin not in existing["ambiguous"]:
                existing["ambiguous"].append(origin)
            return self.methods[key]
        if existing["origin"] == "inherent" and origin != "inherent":
            return existing
        if origin == "inherent" and existing["origin"] != "inherent":
            self.methods[key] = info
            return info
        if origin == existing["origin"]:
            raise Rt2Sa3Error("MethodRedefinition", info["line"],
                              f"{struct_name}::{method}")
        amb = dict(existing)
        amb["ambiguous"] = [existing["origin"], origin]
        self.methods[key] = amb
        return amb

    def prescan_traits(self):
        """Collect trait declarations before items/impls so a
        trait may be used before its declaration. `trait` is a
        keyword: any occurrence is a declaration attempt."""
        toks, i, depth = self.toks, 0, 0
        while toks[i][0] != "EOF":
            t = toks[i]
            if t[0] == "ID" and t[1] == "trait":
                if depth > 0:
                    raise Rt2Sa3Error("TraitNestedUnsupported", t[2])
                name_tok = toks[i + 1]
                if name_tok[0] != "ID":
                    raise Rt2Sa3Error("Expected", name_tok[2],
                                      "trait name")
                name = name_tok[1]
                if name in self.traits or name in self.structs or \
                        name in self.enums or name in self.aliases \
                        or name in TYPES or name in self.builtins:
                    raise Rt2Sa3Error("TraitRedefinition",
                                      name_tok[2], name)
                j = i + 2
                if toks[j][0] == "<":
                    raise Rt2Sa3Error("TraitGenericUnsupported",
                                      toks[j][2], name + "<...>")
                if toks[j][0] == ":":
                    raise Rt2Sa3Error(
                        "TraitBoundUnsupported", toks[j][2],
                        name + ": supertrait bound")
                if toks[j][0] == "ID" and toks[j][1] == "where":
                    raise Rt2Sa3Error("WhereUnsupported", toks[j][2],
                                      name + " where ...")
                if toks[j][0] != "{":
                    raise Rt2Sa3Error("Expected", toks[j][2],
                                      f"{{ got {toks[j][1]!r}")
                body_end = self._span_end(j)
                methods, order = {}, []
                k = j + 1
                while k < body_end - 1:
                    # pub / pub(crate) / #[attr] prefixes
                    while True:
                        if toks[k][0] == "ID" and toks[k][1] == "pub":
                            k += 1
                            if toks[k][0] == "(":
                                k = self._span_end(k)
                            continue
                        if toks[k][0] == "#":
                            k = self._span_end(k + 1)
                            continue
                        break
                    if k >= body_end - 1:
                        break
                    it = toks[k]
                    if it[0] == "ID" and it[1] == "type":
                        raise Rt2Sa3Error(
                            "TraitAssocTypeUnsupported", it[2],
                            name + "::type")
                    if it[0] == "ID" and it[1] == "const":
                        raise Rt2Sa3Error(
                            "TraitConstFnUnsupported"
                            if toks[k + 1][1] == "fn"
                            else "TraitAssocConstUnsupported",
                            it[2], name + "::const")
                    if it[0] == "ID" and it[1] in REJECT_KW:
                        raise Rt2Sa3Error(REJECT_KW[it[1]], it[2],
                                          it[1])
                    if not (it[0] == "ID" and it[1] == "fn"):
                        raise Rt2Sa3Error("TraitItemUnsupported",
                                          it[2], repr(it[1]))
                    sig = self.fn_sig_at(k)
                    for pname, pty, pline in sig["params"]:
                        self.validate_trait_type(pty, pline)
                        if sig["term"] == "{" and pname is None:
                            raise Rt2Sa3Error(
                                "TraitParamUnsupported", pline,
                                sig["name"] + ": default method "
                                "params must be named")
                    self.validate_trait_type(sig["ret"], sig["line"],
                                             is_return=True)
                    if sig["name"] in methods:
                        raise Rt2Sa3Error("TraitDuplicateMethod",
                                          sig["line"],
                                          f"{name}::{sig['name']}")
                    methods[sig["name"]] = {
                        "sig": sig, "required": sig["term"] == ";",
                        "index": k, "line": sig["line"]}
                    order.append(sig["name"])
                    k = sig["end_idx"]
                self.traits[name] = {"methods": methods,
                                     "order": order, "line": t[2]}
                i = body_end
                continue
            if t[0] == "{":
                depth += 1
            elif t[0] == "}":
                depth -= 1
            i += 1

    def validate_trait_impls(self):
        """After prescan: unknown trait/struct, extra/mismatched/
        missing methods are loud; unoverridden defaults register
        into the shared methods registry for generation."""
        for (trait, struct_name), impl in self.trait_impls.items():
            if trait not in self.traits:
                raise Rt2Sa3Error("TraitUnknown", impl["line"], trait)
            if struct_name not in self.structs:
                raise Rt2Sa3Error(
                    "TraitImplUnsupported", impl["line"],
                    f"impl {trait} for {struct_name}: not a "
                    "known struct")
            tinfo = self.traits[trait]
            for mname, info in list(impl["methods"].items()):
                if mname not in tinfo["methods"]:
                    raise Rt2Sa3Error("TraitUnknownMethod",
                                      info["line"],
                                      f"{trait}::{mname}")
                want = self._sig_key(
                    tinfo["methods"][mname]["sig"], struct_name)
                got = self._sig_key(info["fsig"], struct_name)
                if any(p[0] is None for p in info["fsig"]["params"]):
                    raise Rt2Sa3Error("TraitParamUnsupported",
                                      info["line"],
                                      mname + ": impl params "
                                      "must be named")
                if want != got:
                    raise Rt2Sa3Error(
                        "TraitMethodSignatureMismatch", info["line"],
                        f"{trait}::{mname} for {struct_name}: "
                        f"trait {want} vs impl {got}")
            for mname in tinfo["order"]:
                tmethod = tinfo["methods"][mname]
                if mname in impl["methods"]:
                    continue
                if tmethod["required"]:
                    raise Rt2Sa3Error(
                        "TraitMissingMethod", impl["line"],
                        f"impl {trait} for {struct_name}: "
                        f"missing {mname}")
                sig = tmethod["sig"]
                info = {
                    "mangled": self._trait_mangled(
                        trait, struct_name, mname),
                    "arity": len(sig["params"]),
                    "self_kind": sig["self_kind"],
                    "ret": (rk := self._ret_kind_of_vals(
                        sig["ret"], struct_name)),
                    "ret_payload": rk[1]
                    if rk is not None and rk[0] == "payload"
                    and rk[1] in self.builtins else None,
                    "sig": [self._classify_type(t, struct_name)
                            for _n, t, _l in sig["params"]],
                    "line": tmethod["line"], "default": True,
                    "index": tmethod["index"]}
                impl["methods"][mname] = info
                self.register_method(struct_name, mname, info, trait)

    def check_trait_defaults(self):
        """Generate each default body once against a synthetic
        dummy struct (required methods stubbed) so overridden /
        never-implemented defaults are still checked, and field
        access in a default is loud. Dead code in the output."""
        for trait, tinfo in self.traits.items():
            defaults = [m for m in tinfo["order"]
                        if not tinfo["methods"][m]["required"]]
            if not defaults:
                continue
            dummy = f"__rt_traitcheck_{trait}"
            k = 1
            while dummy in self.all_ids or dummy in self.structs:
                k += 1; dummy = f"__rt_traitcheck_{trait}_{k}"
            self.structs[dummy] = [("__rt_dummy_f", "i64")]
            self.decl_out.append(
                f"struct {dummy} {{ __rt_dummy_f: i64 }}")
            for mname in tinfo["order"]:
                tmethod = tinfo["methods"][mname]
                sig = tmethod["sig"]
                kinds = [self._classify_type(t, dummy)
                         for _n, t, _l in sig["params"]]
                mangled = self._trait_mangled(trait, dummy, mname)
                rk = self._ret_kind_of_vals(sig["ret"], dummy)
                self.methods[(dummy, mname)] = {
                    "mangled": mangled, "arity": len(kinds),
                    "self_kind": sig["self_kind"], "sig": kinds,
                    "ret": rk,
                    "ret_payload": rk[1]
                    if rk is not None and rk[0] == "payload"
                    and rk[1] in self.builtins else None,
                    "line": tmethod["line"], "origin": trait}
                if tmethod["required"]:
                    # stub must match the unified call ABI the
                    # default body emits: flattened self/param
                    # slots (string/vec included) plus the
                    # hidden out ptr for aggregate returns
                    slots = len(self.structs[dummy]) \
                        if sig["self_kind"] else 0
                    for kind in kinds:
                        if kind[0] in self.AGG_KINDS or \
                                kind[0] == "vec":
                            slots += self.agg_slot_count(kind)
                        else:
                            slots += 1
                    ps = [f"__rt_tp{i}: i64" for i in range(slots)]
                    body = []
                    if rk is not None and \
                            self.agg_slot_count(rk) > 1:
                        ps.append("__rt_out: ptr")
                        body += [
                            f" store __rt_out+{i * 8}, 0 as i64"
                            for i in range(
                                self.agg_slot_count(rk) - 1)]
                    self.out.append(
                        f"@{mangled}({', '.join(ps)}) -> i64:")
                    self.out += body
                    self.out.append(" return 0")
                    self.out.append("")
            for mname in defaults:
                saved = self.i
                self.i = tinfo["methods"][mname]["index"]
                self.fn_item(
                    name_override=self.methods[(dummy, mname)]
                    ["mangled"],
                    impl_struct=dummy)
                self.i = saved

    def prescan_generics_impls(self):
        """Register generic scalar fns and impl methods so calls
        before their definitions resolve. Bodies are parsed at
        item()/program-end, where rejects fire loudly."""
        toks, depth, i = self.toks, 0, 0
        while i < len(toks):
            t = toks[i]
            if t[0] == "{": depth += 1; i += 1; continue
            if t[0] == "}": depth -= 1; i += 1; continue
            if depth == 0 and t[0] == "ID" and t[1] == "fn" and \
                    toks[i+1][0] == "ID" and toks[i+2][0] == "<":
                name = toks[i+1][1]
                params, j = [], i + 3
                while toks[j][0] != ">":
                    if toks[j][0] == "ID" and toks[j][1] == "const":
                        raise Rt2Sa3Error("ConstGenericUnsupported",
                                          toks[j][2], name)
                    if toks[j][0] != "ID":
                        raise Rt2Sa3Error("GenericUnsupported",
                                          toks[j][2], name)
                    params.append(toks[j][1]); j += 1
                    if toks[j][0] == ":":
                        raise Rt2Sa3Error("GenericBoundUnsupported",
                                          toks[j][2],
                                          f"{name}<{params[-1]}: ...>")
                    if toks[j][0] == ",": j += 1
                if toks[j+1][0] != "(":
                    raise Rt2Sa3Error("GenericUnsupported",
                                      toks[j][2], name)
                arity, close = self._arity_at(j + 1)
                mangled = f"__rt_mono_{name}"
                k = 1
                while mangled in self.all_ids:
                    k += 1; mangled = f"__rt_mono_{name}_{k}"
                self.generic_fns[name] = {
                    "params": params, "index": i, "arity": arity,
                    "mangled": mangled,
                    "ret": (rk := self.ret_kind_at(close + 1)),
                    "ret_payload": rk[1] if rk is not None and
                    rk[0] == "payload" and
                    rk[1] in self.builtins else None,
                    "sig": self.param_kinds_at(j + 1)}
                i = j
            elif depth == 0 and t[0] == "ID" and t[1] == "impl" and \
                    toks[i+1][0] == "ID" and toks[i+2][0] == "{":
                sname, j, d = toks[i+1][1], i + 3, 1
                while j < len(toks) and d > 0:
                    if toks[j][0] == "{": d += 1
                    elif toks[j][0] == "}": d -= 1
                    elif d == 1 and toks[j][0] == "ID" and \
                            toks[j][1] == "fn" and \
                            toks[j+1][0] == "ID" and \
                            toks[j+2][0] == "(":
                        mname = toks[j+1][1]
                        arity, close = self._arity_at(j + 2)
                        # self kind from first param tokens
                        inner = toks[j+3:close]
                        self_kind = None
                        if inner:
                            first = [x[1] for x in inner
                                     if x[0] == "ID"][:3]
                            if "self" in first:
                                if inner[0][0] == "&":
                                    self_kind = "refmut" if \
                                        "mut" in first else "ref"
                                else:
                                    self_kind = "value"
                                arity -= 1
                        mangled = f"__rt_impl_{sname}_{mname}"
                        k = 1
                        while mangled in self.all_ids:
                            k += 1
                            mangled = f"__rt_impl_{sname}_{mname}_{k}"
                        self.register_method(sname, mname, {
                            "mangled": mangled, "arity": arity,
                            "self_kind": self_kind,
                            "ret": (rk := self.ret_kind_at(
                                close + 1, sname)),
                            "ret_payload": rk[1]
                            if rk is not None and
                            rk[0] == "payload" and
                            rk[1] in self.builtins else None,
                            "line": toks[j][2],
                            "sig": self.param_kinds_at(j + 2, sname)},
                            "inherent")
                        j = close
                    j += 1
                i = j - 1
            elif depth == 0 and t[0] == "ID" and t[1] == "impl" and \
                    toks[i+1][0] == "ID" and \
                    toks[i+2][0] == "ID" and toks[i+2][1] == "for" \
                    and toks[i+3][0] == "ID" and toks[i+4][0] == "{":
                trait = toks[i+1][1]
                sname = self._resolve_alias(toks[i+3][1])
                if (trait, sname) in self.trait_impls:
                    raise Rt2Sa3Error("TraitImplDuplicate", t[2],
                                      f"impl {trait} for {sname}")
                impl = {"methods": {}, "line": t[2]}
                self.trait_impls[(trait, sname)] = impl
                j, d = i + 5, 1
                while j < len(toks) and d > 0:
                    if toks[j][0] == "{": d += 1
                    elif toks[j][0] == "}": d -= 1
                    elif d == 1 and toks[j][0] == "ID" and \
                            toks[j][1] in ("type", "const") and \
                            toks[j-1][0] in ("{", "}", ";"):
                        raise Rt2Sa3Error(
                            "TraitAssocTypeUnsupported"
                            if toks[j][1] == "type"
                            else "TraitConstFnUnsupported"
                            if toks[j+1][1] == "fn"
                            else "TraitAssocConstUnsupported",
                            toks[j][2], f"{trait}::{toks[j][1]}")
                    elif d == 1 and toks[j][0] == "ID" and \
                            toks[j][1] == "fn" and \
                            toks[j+1][0] == "ID" and \
                            toks[j+2][0] in ("(", "<"):
                        sig = self.fn_sig_at(j)
                        if sig["term"] != "{":
                            raise Rt2Sa3Error(
                                "TraitMethodBodyMissing", sig["line"],
                                f"{trait}::{sig['name']}")
                        if sig["name"] in impl["methods"]:
                            raise Rt2Sa3Error(
                                "TraitDuplicateMethod", sig["line"],
                                f"{trait}::{sig['name']} for "
                                f"{sname}")
                        info = {
                            "mangled": self._trait_mangled(
                                trait, sname, sig["name"]),
                            "arity": len(sig["params"]),
                            "self_kind": sig["self_kind"],
                            "ret": (rk := self._ret_kind_of_vals(
                                sig["ret"], sname)),
                            "ret_payload": rk[1]
                            if rk is not None
                            and rk[0] == "payload"
                            and rk[1] in self.builtins else None,
                            "sig": [self._classify_type(ty, sname)
                                    for _n, ty, _l
                                    in sig["params"]],
                            "line": sig["line"], "default": False,
                            "index": j}
                        # full sig for validation under "fsig";
                        # "sig" keeps call-site kinds
                        impl["methods"][sig["name"]] = dict(
                            info, fsig=sig)
                        if trait in self.traits and \
                                sname in self.structs:
                            self.register_method(
                                sname, sig["name"], info, trait)
                        j = sig["end_idx"] - 1
                    j += 1
                i = j - 1
            elif depth == 0 and t[0] == "ID" and t[1] == "impl" and \
                    (i == 0 or toks[i-1][0] in ("}", ";", "]", ")")
                     or (toks[i-1][0] == "ID"
                         and toks[i-1][1] == "pub")):
                # malformed impl header (generic/bound/where/dyn/
                # negative/qualified): name it here so the error
                # does not depend on item order. Valid inherent
                # and trait headers matched the branches above;
                # `impl Fn` in a param/return is not item-start.
                header, j = [], i + 1
                while j < len(toks) and toks[j][0] not in \
                        ("{", ";", "EOF") and j - i < 24:
                    header.append(toks[j]); j += 1
                vals = [x[1] for x in header]
                if toks[j][0] == "{" and (
                        "for" in vals or "where" in vals
                        or "<" in vals or "dyn" in vals
                        or "!" in vals or "&" in vals):
                    if "dyn" in vals:
                        raise Rt2Sa3Error("DynUnsupported", t[2],
                                          "impl dyn Trait")
                    if header and header[0][0] == "<":
                        raise Rt2Sa3Error("ImplGenericUnsupported",
                                          t[2], "impl<...>")
                    if "where" in vals:
                        raise Rt2Sa3Error("WhereUnsupported", t[2],
                                          "impl ... where ...")
                    if len(header) > 1 and header[1][0] == "<":
                        raise Rt2Sa3Error("TraitGenericUnsupported",
                                          t[2], vals[0] + "<...>")
                    raise Rt2Sa3Error("TraitImplUnsupported", t[2],
                                      "impl " + " ".join(vals))
            i += 1

    def param_kinds_at(self, open_idx, self_struct=None):
        """Classify fn params at token '(' index for call-site
        expansion: [(kind, ...)] skipping a self receiver.
        Classification only; fn_item's ty() is the loud checker."""
        toks = self.toks
        # split top-level commas inside the parens
        parts, depth, start, j = [], 0, open_idx + 1, open_idx
        while j < len(toks):
            k = toks[j][0]
            if k in ("(", "[", "<"):
                depth += 1
            elif k in (")", "]", ">"):
                depth -= 1
                if depth == 0:
                    if start < j:
                        parts.append((start, j))
                    break
            elif k == ">>":
                depth -= 2
            elif k == "<<" :
                depth += 2
            elif k == "," and depth == 1:
                parts.append((start, j)); start = j + 1
            j += 1
        kinds = []
        for a, b in parts:
            seg = toks[a:b]
            ids = [x[1] for x in seg if x[0] == "ID"]
            if "self" in ids and not any(x[0] == ":" for x in seg):
                continue  # receiver, expanded by method lowering
            colon = next((i for i, x in enumerate(seg)
                          if x[0] == ":"), None)
            if colon is None:
                kinds.append(("scalar",)); continue
            tyseg = seg[colon + 1:]
            head = next((x[1] for x in tyseg if x[0] == "ID"), None)
            # alias resolve
            seen = set()
            while head in self.aliases and head not in seen:
                seen.add(head); head = self.aliases[head]
            if head == "String" and tyseg[0][0] != "&":
                kinds.append(("string", "String"))
            elif head in ("str", "String"):
                kinds.append(("string", "str"))
            elif head == "Self" and self_struct is not None:
                kinds.append(("struct", self_struct))
            elif head in self.structs:
                kinds.append(("struct", head))
            elif self.vec_builtin and \
                    head in ("Vec", "std", "alloc") and \
                    "Vec" in [x[1] for x in tyseg
                              if x[0] == "ID"]:
                kinds.append(("vec", "i64"))
            elif head in self.payload_enums or head in self.builtins:
                kinds.append(("payload", head))
            elif head == "fn" or (head == "impl" and len(ids) > 1
                                  and any(x in ("Fn", "FnMut",
                                                "FnOnce")
                                          for x in ids)):
                # arity = commas at depth1 inside fn(...)
                ar, d, seen_paren = 0, 0, False
                for x in tyseg:
                    if x[0] == "(":
                        d += 1; seen_paren = True
                    elif x[0] == ")":
                        d -= 1
                        if d == 0: break
                    elif x[0] == "," and d == 1:
                        ar += 1
                inner = [x for x in tyseg if x[0] not in ("(", ")")]
                # closure return kind: `->` at depth 0 in tyseg
                cret, d = None, 0
                for pi, x in enumerate(tyseg):
                    if x[0] in ("(", "[", "<"):
                        d += 1
                    elif x[0] in (")", "]", ">"):
                        d -= 1
                    elif x[0] == ">>":
                        d -= 2
                    elif x[0] == "->" and d == 0:
                        cret = self.ret_kind_at(
                            a + colon + 1 + pi)
                        break
                kinds.append(("closure",
                              ar + 1 if seen_paren and
                              any(x[0] == "ID" for x in tyseg[1:])
                              and not (len(tyseg) >= 2 and
                                       tyseg[1][0] == "(" and
                                       tyseg[2][0] == ")") else 0,
                              cret))
            elif tyseg and tyseg[0][0] == "(":
                kinds.append(("tuple", 0))
            elif tyseg and tyseg[0][0] == "[":
                kinds.append(("array", 0))
            else:
                kinds.append(("scalar",))
        return kinds

    def register_builtins(self):
        # Option/Result prelude, unless the file shadows a variant
        # name or the type name with its own enum (then that
        # builtin stays off and its surface rejects as before).
        for ename, variants in (
                ("Option", {"None": (0, 0), "Some": (1, 1)}),
                ("Result", {"Ok": (0, 1), "Err": (1, 1)})):
            if ename in self.enums or ename in self.structs:
                continue
            if any(v in self.variant_of for v in variants):
                continue
            self.builtins[ename] = variants
            for v, (tag, _ar) in variants.items():
                self.variant_of[v] = (ename, tag)

    def program(self):
        self.prescan_enums()
        self.prescan_structs()
        self.prescan_aliases()
        self.register_builtins()
        if "Vec" in self.structs or "Vec" in self.enums or \
                "Vec" in self.aliases:
            self.vec_builtin = False
        self.prescan_traits()
        self.prescan_generics_impls()
        self.validate_trait_impls()
        # pass 1: collect free fn signatures (arity), top level
        # only; impl methods / generic fns registered above.
        toks, depth = self.toks, 0
        for i in range(len(toks) - 2):
            if toks[i][0] == "{": depth += 1
            elif toks[i][0] == "}": depth -= 1
            elif depth == 0 and toks[i][0] == "ID" and \
                    toks[i][1] == "fn" and toks[i+1][0] == "ID" and \
                    toks[i+2][0] == "(":
                arity, close = self._arity_at(i + 2)
                self.fns[toks[i+1][1]] = arity
                self.fn_ret[toks[i+1][1]] = \
                    self.ret_kind_at(close + 1)
                sig = self.param_kinds_at(i + 2)
                self.fn_sigs[toks[i+1][1]] = sig
                if any(k[0] == "closure" for k in sig):
                    self.closure_fns[toks[i+1][1]] = {
                        "index": i, "sig": sig, "arity": arity}
        # hoist enum decls first: sa3 registers variants/types
        # sequentially, so every fn header/body must come after.
        # Values are emitted explicitly (auto-inc already computed).
        for ename in self.enum_order:
            vs = ", ".join(f"{v} = {val}"
                           for v, val in self.enums[ename].items())
            self.out.append(f"enum {ename} {{ {vs} }}")
        if self.enum_order:
            self.out.append("")
        while self.peek()[0] != "EOF":
            self.item()
        # closure specialisations requested during item parsing
        # append their bodies to closure_out via fn_item; drain
        # until stable (a specialisation may request another)
        while self.closure_out:
            out, self.closure_out = self.closure_out, []
            self.out += out
        # closure-param fns never called: specialise once with a
        # dummy closure so body rejects are loud, not skipped
        for name, info in list(self.closure_fns.items()):
            if not any(k[0] == name
                       for k in self.closure_spec_done):
                ck = next(k for k in info["sig"]
                          if k[0] == "closure")
                dummy = {"mangled": f"__rt_cl_dummy_{name}",
                         "sig": [("scalar",)] * ck[1],
                         "ret": ck[2] if len(ck) > 2 else None,
                         "captures": [], "depth": 0}
                ar = len(dummy["sig"])
                ps = [f"__rt_d{i}: i64" for i in range(ar)]
                body = []
                if dummy["ret"] is not None and \
                        self.agg_slot_count(dummy["ret"]) > 1:
                    ps.append("__rt_out: ptr")
                    body += [
                        f" store __rt_out+{i * 8}, 0 as i64"
                        for i in range(
                            self.agg_slot_count(dummy["ret"]) - 1)]
                self.out.append(
                    f"@{dummy['mangled']}({', '.join(ps)}) "
                    f"-> i64:")
                self.out += body
                self.out.append(" return 0")
                self.out.append("")
                self.specialise_closure_fn(name, dummy)
        while self.closure_out:
            out, self.closure_out = self.closure_out, []
            self.out += out
        # trait default bodies: checked once against a dummy
        # struct even when overridden / never implemented
        self.check_trait_defaults()
        while self.closure_out:
            out, self.closure_out = self.closure_out, []
            self.out += out
        # monomorphised generic instances, always emitted (even
        # if uncalled) so body rejects are loud, not skipped.
        for name, info in self.generic_fns.items():
            if name in self.mono_done:
                continue
            self.mono_done.add(name)
            saved = self.i
            self.i = info["index"]
            self.fn_item(name_override=info["mangled"],
                         type_params=set(info["params"]),
                         generic_params=info["params"])
            self.i = saved
        return "\n".join(self.decl_out + self.out) + "\n"

    def skip_attrs_pub(self):
        """#[allow(..)]/#[inline]/#[cold]/#[must_use] and pub /
        pub(crate) prefixes: visibility/lint surface, no semantics
        in this single-file subset. cfg/derive stay loud."""
        while True:
            if self.peek()[0] == "#":
                line = self.next()[2]
                self.expect("[")
                name = self.expect("ID")
                if name[1] not in ("allow", "inline", "cold",
                                   "must_use", "deprecated"):
                    raise Rt2Sa3Error("AttributeUnsupported", line,
                                      "#[" + name[1] + "]")
                if self.peek()[0] == "(":
                    depth = 0
                    while True:
                        k = self.next()[0]
                        if k == "(": depth += 1
                        elif k == ")":
                            depth -= 1
                            if depth == 0: break
                        elif k == "EOF":
                            raise Rt2Sa3Error("AttributeUnsupported",
                                              line, "unterminated")
                self.expect("]")
                continue
            if self.at_kw("pub"):
                self.next()
                if self.peek()[0] == "(":
                    depth = 0
                    while True:
                        k = self.next()[0]
                        if k == "(": depth += 1
                        elif k == ")":
                            depth -= 1
                            if depth == 0: break
                continue
            return

    def struct_decl(self):
        self.next()  # struct
        name = self.expect("ID")
        if name[1] in REJECT_KW or name[1] in (
                "fn", "let", "mut", "const", "if", "else", "while",
                "return", "break", "continue", "true", "false"):
            raise Rt2Sa3Error("BadStructName", name[2], name[1])
        if name[1] in self.declared or name[1] == "Result":
            raise Rt2Sa3Error("StructRedefinition", name[2], name[1])
        if self.peek()[0] == "<":
            raise Rt2Sa3Error("GenericUnsupported", self.peek()[2], name[1])
        if self.peek()[0] == "(":
            raise Rt2Sa3Error("StructTupleUnsupported", self.peek()[2],
                              name[1])
        if self.peek()[0] == ";":
            raise Rt2Sa3Error("StructUnitUnsupported", self.peek()[2],
                              name[1])
        self.expect("{")
        fields = []
        while self.peek()[0] != "}":
            self.skip_attrs_pub()
            f = self.expect("ID")
            if f[1] in [x for x, _ in fields]:
                raise Rt2Sa3Error("StructDuplicateField", f[2], f[1])
            self.expect(":")
            ft = self.next()
            if ft[0] == "&":
                if self.peek()[0] == "ID" and \
                        self.peek()[1] in ("str", "String"):
                    raise Rt2Sa3Error(
                        "StringFieldUnsupported", ft[2],
                        f"{name[1]}.{f[1]}: &str field")
                raise Rt2Sa3Error("BorrowUnsupported", ft[2])
            if ft[0] == "ID" and ft[1] in ("String", "str"):
                raise Rt2Sa3Error(
                    "StringFieldUnsupported", ft[2],
                    f"{name[1]}.{f[1]}: {ft[1]} field")
            if ft[0] != "ID":
                raise Rt2Sa3Error("StructFieldTypeUnsupported", ft[2],
                                  repr(ft[1]))
            if self.peek()[0] == "<":
                if ft[1] == "Vec" and self.vec_builtin:
                    raise Rt2Sa3Error(
                        "VecFieldUnsupported", ft[2],
                        f"{name[1]}.{f[1]}: Vec field not "
                        "flattened in this prototype")
                raise Rt2Sa3Error("GenericUnsupported", ft[2], ft[1])
            target = ft[1]
            while target in self.aliases:
                target = self.aliases[target]
            if target in self.payload_enums or \
                    target in self.builtins:
                raise Rt2Sa3Error(
                    "StructNestedFieldUnsupported", ft[2],
                    f"{name[1]}.{f[1]}: {ft[1]} payload field")
            if target in TYPES or target in self.enums:
                fields.append((f[1], "i64"))
            elif target in self.structs:
                # sa3 stores a nested struct as a ptr but field read
                # is not released (StructFieldTypeNotReleased), so a
                # nested field would be write-only: reject, not fake.
                raise Rt2Sa3Error("StructNestedFieldUnsupported", ft[2],
                                  f"{name[1]}.{f[1]}: {ft[1]}")
            else:
                raise Rt2Sa3Error("StructFieldTypeUnsupported", ft[2],
                                  ft[1])
            if not self.accept(","): break
        self.expect("}")
        if not fields:
            raise Rt2Sa3Error("StructEmptyUnsupported", name[2], name[1])
        self.structs[name[1]] = fields
        self.declared.add(name[1])
        inner = ", ".join(f"{f}: {ft}" for f, ft in fields)
        self.decl_out.append(f"struct {name[1]} {{ {inner} }}")

    def fn_item(self, name_override=None, type_params=None,
                generic_params=None, impl_struct=None,
                closure_subst=None, extra_params=None):
        """Parse one fn (free / generic instance / impl method)."""
        saved_cur = self.cur_impl_struct
        self.cur_impl_struct = impl_struct
        self.skip_attrs_pub()
        self.expect("ID")  # fn (caller checked; mono reparse too)
        name_tok = self.expect("ID")
        name = name_override or name_tok[1]
        if generic_params is not None:
            self.expect("<")
            for gp in generic_params:
                self.expect("ID")
                if not self.accept(","): break
            self.expect(">")
        elif self.peek()[0] == "<":
            if self.const_generic_ahead():
                raise Rt2Sa3Error("ConstGenericUnsupported",
                                  self.peek()[2], name + "<const ...>")
            raise Rt2Sa3Error("GenericUnsupported", self.peek()[2], name)
        saved_tp = self.type_params
        if type_params is not None:
            self.type_params = type_params
        saved_impl = self.current_impl
        self.current_impl = impl_struct
        self.expect("(")
        params, param_names = [], []
        param_env = {}
        self.scopes.append({})
        self.binding_kinds.append({})
        self_kind, self_fields, prologue = None, {}, []
        if self.peek()[0] != ")":
            while True:
                bt = self.peek()
                # self forms (impl only)
                if impl_struct is not None and (
                        bt[0] == "&" or
                        (bt[0] == "ID" and bt[1] in ("self", "mut"))):
                    save = self.i
                    is_ref = bool(self.accept("&"))
                    is_mut = bool(self.accept("ID", "mut"))
                    if self.at_kw("self"):
                        self.next()
                        if is_ref and is_mut:
                            raise Rt2Sa3Error(
                                "BorrowUnsupported", bt[2],
                                "&mut self: write-back not modelled")
                        self_kind = "ref" if is_ref else "value"
                        for field, _ in self.structs[impl_struct]:
                            pname = f"__rt_selfp_{field}"
                            params.append(f"{pname}: i64")
                            local = f"__rt_self_{field}"
                            self_fields[field] = local
                            prologue.append(
                                f" let mut {local} = {pname} + 0")
                        if not self.accept(","): break
                        if self.peek()[0] == ")": break
                        continue
                    self.i = save
                if bt[0] in ("&", "&&"):
                    raise Rt2Sa3Error("BorrowUnsupported", bt[2], bt[0])
                if bt[0] == "ID" and bt[1] == "ref":
                    raise Rt2Sa3Error("RefUnsupported", bt[2], "ref")
                pmut = False
                if self.at_kw("mut"):
                    pmut = True
                    self.next()
                    bt = self.peek()
                    if bt[0] in ("&", "&&"):
                        raise Rt2Sa3Error("BorrowUnsupported", bt[2], bt[0])
                    if bt[0] == "ID" and bt[1] == "ref":
                        raise Rt2Sa3Error("RefUnsupported", bt[2], "ref")
                p = self.expect("ID")
                if p[1] == "self":
                    raise Rt2Sa3Error("SelfUnsupported", p[2])
                self.expect(":")
                tyv = self.ty()
                kind, pty = tyv[0], tyv[1]
                param_names.append(p[1])
                if kind == "struct":
                    # by-value: field slots in, struct rebuilt in
                    # the callee; caller mutations are not seen and
                    # callee field writes do not write back (Rust
                    # value semantics for this scalar-field subset)
                    emitted = self.declare_struct(p[1], p[2], pty)
                    param_env[p[1]] = pty
                    param_env[emitted] = pty
                    vals = []
                    for f, _ in self.structs[pty]:
                        pname = f"__rt_sp_{p[1]}_{f}"
                        params.append(f"{pname}: i64")
                        vals.append(f"{f}: {pname}")
                    kw = "let mut" if pmut else "let"
                    prologue.append(
                        f" {kw} {emitted} = {pty} "
                        f"{{ {', '.join(vals)} }}")
                elif kind == "payload":
                    base = self.declare_payload(p[1], p[2], pty, pmut)
                    param_env[p[1]] = None
                    kw = "let mut" if pmut else "let"
                    for i in range(self.payload_slots(pty)):
                        pname = f"__rt_pp_{p[1]}_{i}"
                        params.append(f"{pname}: i64")
                        prologue.append(
                            f" {kw} {base}_{i} = {pname} + 0")
                elif kind == "string":
                    base = self.declare_string(p[1], p[2], pty,
                                               pmut)
                    param_env[p[1]] = None
                    kw = "let mut" if pmut else "let"
                    for i in range(STR_SLOTS):
                        pname = f"__rt_strp_{p[1]}_{i}"
                        params.append(f"{pname}: i64")
                        prologue.append(
                            f" {kw} {base}_{i} = {pname} + 0")
                elif kind == "vec":
                    # by value: len+elem slots in, rebuilt in the
                    # callee; callee push/write never writes back
                    base = self.declare_vec(p[1], p[2], pmut)
                    param_env[p[1]] = None
                    kw = "let mut" if pmut else "let"
                    for i in range(VEC_SLOTS):
                        pname = f"__rt_vp_{p[1]}_{i}"
                        params.append(f"{pname}: i64")
                        prologue.append(
                            f" {kw} {base}_{i} = {pname} + 0")
                elif kind == "closure":
                    param_env[p[1]] = None
                    if closure_subst is None or \
                            p[1] not in closure_subst:
                        raise Rt2Sa3Error(
                            "ClosureParamUnsupported", p[2],
                            f"{p[1]}: closure param only via "
                            "specialised call")
                    if closure_subst[p[1]].get("ret") != tyv[2]:
                        raise Rt2Sa3Error(
                            "ClosureTypeMismatch", p[2],
                            f"{p[1]}: closure return "
                            f"{self.agg_kind_name(closure_subst[p[1]].get('ret'))} vs "
                            f"{self.agg_kind_name(tyv[2])}")
                    marker = self.fresh().replace("__rt_t",
                                                  "__rt_clv")
                    self.scopes[-1][p[1]] = marker
                    self.closure_defs[marker] = closure_subst[p[1]]
                elif kind in ("tuple", "array"):
                    raise Rt2Sa3Error(
                        kind.capitalize() + "ParamUnsupported", p[2],
                        f"{p[1]}: {kind} {pty}")
                else:
                    param_env[p[1]] = None
                    params.append(
                        f"{self.declare(p[1], p[2])}: {pty}")
                if not self.accept(","): break
                if self.peek()[0] == ")": break
        self.expect(")")
        if self.at_kw("where"):
            raise Rt2Sa3Error("WhereUnsupported", self.peek()[2], name)
        ret, ret_kind = "i64", None
        if self.accept("->"):
            if self.peek()[0] == "(" and self.peek(1)[0] == ")":
                self.next(); self.next()
                ret = "i64"
            else:
                tyv = self.ty()
                kind, ret = tyv[0], tyv[1]
                if kind in self.AGG_KINDS:
                    # struct/payload (incl. custom enum and
                    # Option/Result)/tuple/array/string:
                    # fam-ret flattening, slot0 (len for
                    # string) in the return word
                    ret_kind, ret = (kind, ret), "i64"
                elif kind == "closure":
                    raise Rt2Sa3Error("ClosureReturnUnsupported",
                                      self.peek()[2])
                if kind == "vec" and (
                        impl_struct is not None or
                        generic_params is not None or
                        closure_subst is not None or
                        name_tok[1] == "main"):
                    # Vec return is a plain-free-fn surface in
                    # this prototype (impl/generic/closure/main
                    # stay loud); the ABI itself is fam-ret's
                    raise Rt2Sa3Error(
                        "VecReturnUnsupported",
                        self.peek()[2],
                        "Vec return only from a plain free fn")
        if self.at_kw("where"):
            raise Rt2Sa3Error("WhereUnsupported", self.peek()[2], name)
        if name == "main":
            if ret_kind is not None:
                raise Rt2Sa3Error(
                    "PayloadReturnUnsupported"
                    if ret_kind[0] == "payload" and
                    ret_kind[1] in self.builtins
                    else "StringMainReturnUnsupported"
                    if ret_kind[0] == "string"
                    else "MainReturnUnsupported", name_tok[2],
                    f"main cannot return "
                    f"{self.agg_kind_name(ret_kind)}")
            ret = "i32"
        if extra_params:
            params += [f"{ep}: i64" for ep in extra_params]
        out_name = None
        if ret_kind is not None and \
                self.agg_slot_count(ret_kind) > 1:
            out_name = self.out_param_name()
            params.append(f"{out_name}: ptr")
        self.env_stack = [param_env]
        self.temp_ty = {}
        self.temp_given = {}
        self.ctx = []
        self.loops = []
        self.expired_for = set()
        saved_self = self.self_info
        self.self_info = (impl_struct, self_kind, self_fields) \
            if impl_struct is not None else None
        self.ret_ctx_stack.append(
            {"kind": ret_kind, "out": out_name, "name": name})
        saved_ret, saved_out = self.cur_ret, self.cur_out
        self.cur_ret = ret_kind[1] if ret_kind is not None and \
            ret_kind[0] == "payload" and \
            ret_kind[1] in self.builtins else None
        self.cur_out = out_name
        try:
            body = self.block(1, "fn", tail_ok=True)
        finally:
            self.ret_ctx_stack.pop()
            self.self_info = saved_self
            self.type_params = saved_tp
            self.current_impl = saved_impl
            self.cur_ret, self.cur_out = saved_ret, saved_out
        self.scopes.pop()
        self.binding_kinds.pop()
        if ret_kind == ("vec", "i64"):
            # falloff trap: reaching the end of a Vec fn without
            # returning a Vec panics; the label keeps
            # it legal SA after a terminating return/if-else
            trap = self.fresh()
            body = body + [f"L_RT_VEC_FALLOFF_{trap[6:]}:",
                           f" let {trap} = 1 / 0",
                           " return 0"]
        self.out.append(f"@{name}({', '.join(params)}) -> {ret}:")
        self.out += prologue + body
        self.out.append("")
        self.cur_impl_struct = saved_cur

    def specialise_closure_fn(self, name, closure_info,
                              extra_capture_params=None):
        """Emit (once per closure) a copy of closure-param fn
        `name` with the closure substituted; captures of the
        closure become trailing params of the specialisation.
        Returns (mangled, capture param names in order)."""
        key = (name, closure_info["mangled"])
        if key in self.closure_spec_done:
            return self.closure_spec_done[key]
        info = self.closure_fns[name]
        mangled = f"__rt_cspec_{name}_{closure_info['mangled']}"
        k = 1
        while mangled in self.all_ids:
            k += 1
            mangled = f"__rt_cspec_{name}_{closure_info['mangled']}_{k}"
        cap_params = []
        subst_info = dict(closure_info)
        new_caps = []
        for label, _emitted, _param in closure_info["captures"]:
            cp = f"__rt_scap_{label}"
            j = 1
            while cp in self.all_ids or cp in cap_params:
                j += 1; cp = f"__rt_scap_{label}_{j}"
            cap_params.append(cp)
            new_caps.append((label, cp, cp))
        subst_info["captures"] = new_caps
        subst_info["depth"] = 0
        # closure param name(s) from the sig position: recover
        # names by scanning the header tokens
        subst = {}
        toks, i = self.toks, info["index"]
        # fn name ( params ) -- split params like param_kinds_at
        open_idx = i + 2
        parts, depth, start, j = [], 0, open_idx + 1, open_idx
        while j < len(toks):
            kk = toks[j][0]
            if kk in ("(", "[", "<"):
                depth += 1
            elif kk in (")", "]", ">"):
                depth -= 1
                if depth == 0:
                    if start < j: parts.append((start, j))
                    break
            elif kk == ">>":
                depth -= 2
            elif kk == "<<":
                depth += 2
            elif kk == "," and depth == 1:
                parts.append((start, j)); start = j + 1
            j += 1
        for (a, b), kind in zip(parts, info["sig"]):
            if kind[0] == "closure":
                pname = next(x[1] for x in toks[a:b]
                             if x[0] == "ID" and x[1] != "mut")
                subst[pname] = subst_info
        if len(subst) > 1:
            raise Rt2Sa3Error("ClosureParamUnsupported", toks[i][2],
                              f"{name}: multiple closure params")
        # isolate caller parse state; fn_item resets several
        saved = (self.i, self.scopes, self.binding_kinds,
                 self.env_stack, self.ctx, self.loops,
                 self.expired_for, self.arm_tail, self.self_info,
                 self.temp_ty, self.temp_given, self.match_scrut,
                 self.closure_stack)
        self.i = info["index"]
        self.scopes, self.binding_kinds = [], []
        self.ctx, self.loops = [], []
        self.arm_tail, self.self_info = None, None
        self.match_scrut = None
        self.closure_stack = []
        # register before parsing: recursive call with same
        # closure resolves to this specialisation
        self.closure_spec_done[key] = (mangled, cap_params)
        try:
            self.fn_item(name_override=mangled,
                         closure_subst=subst,
                         extra_params=cap_params)
        finally:
            (self.i, self.scopes, self.binding_kinds,
             self.env_stack, self.ctx, self.loops,
             self.expired_for, self.arm_tail, self.self_info,
             self.temp_ty, self.temp_given, self.match_scrut,
             self.closure_stack) = saved
        return mangled, cap_params

    def item(self):
        self.skip_attrs_pub()
        t = self.peek()
        if t[0] == "ID" and t[1] in REJECT_KW and \
                t[1] not in ("impl", "type", "use", "pub", "trait"):
            if t[1] in ("struct", "enum") and \
                    self.header_has_generic():
                raise Rt2Sa3Error(t[1].capitalize() + "GenericUnsupported",
                                  t[2], t[1] + " <...>")
            raise Rt2Sa3Error(REJECT_KW[t[1]], t[2], t[1])
        if t[0] == "ID" and t[1] in ("struct", "enum") and \
                self.header_has_generic():
            raise Rt2Sa3Error(t[1].capitalize() + "GenericUnsupported",
                              t[2], t[1] + " <...>")
        if self.at_kw("enum"):
            _, _, self.i = self.parse_enum_at(self.i)
            return
        if self.at_kw("struct"):
            self.struct_decl()
            return
        if self.at_kw("trait"):
            # prescan_traits already validated the declaration and
            # registered required/default methods; default bodies
            # are generated per impl (and dummy-checked at end)
            self.next()
            name = self.expect("ID")
            if self.peek()[0] == "<":
                raise Rt2Sa3Error("TraitGenericUnsupported",
                                  self.peek()[2], name[1] + "<...>")
            if self.peek()[0] == ":":
                raise Rt2Sa3Error("TraitBoundUnsupported",
                                  self.peek()[2],
                                  name[1] + ": supertrait bound")
            if self.at_kw("where"):
                raise Rt2Sa3Error("WhereUnsupported",
                                  self.peek()[2], name[1])
            self.expect("{")
            self.i = self._span_end(self.i - 1)
            return
        if self.at_kw("type"):
            self.next()
            name = self.expect("ID")
            if self.peek()[0] == "<":
                raise Rt2Sa3Error("TypeAliasGenericUnsupported",
                                  self.peek()[2], name[1])
            self.expect("=")
            if self.peek()[0] != "ID" or self.peek(1)[0] != ";":
                raise Rt2Sa3Error("TypeAliasUnsupported",
                                  self.peek()[2], name[1])
            target = self.next()
            self.expect(";")
            resolved = target[1]
            while resolved in self.aliases:
                resolved = self.aliases[resolved]
            if resolved not in TYPES and resolved not in self.enums \
                    and resolved not in self.structs and \
                    resolved != "String":
                raise Rt2Sa3Error("TypeAliasUnsupported", target[2],
                                  target[1])
            self.aliases[name[1]] = target[1]
            return
        if self.at_kw("use"):
            self.next()
            segs = [self.expect("ID")[1]]
            while self.accept("::"):
                if self.peek()[0] == "*":
                    raise Rt2Sa3Error("UseUnsupported", self.peek()[2],
                                      "glob use")
                if self.peek()[0] == "{":
                    raise Rt2Sa3Error("UseUnsupported", self.peek()[2],
                                      "grouped use")
                segs.append(self.expect("ID")[1])
            alias = None
            if self.accept("ID", "as"):
                alias = self.expect("ID")[1]
            self.expect(";")
            last = segs[-1]
            if last == "Vec" and self.vec_builtin and not alias:
                return
            if last in self.structs or last in self.enums or \
                    last in self.aliases or last in TYPES or \
                    last == "String":
                if alias:
                    self.aliases[alias] = last
                return
            if last in self.fns or last in self.generic_fns:
                if alias:
                    raise Rt2Sa3Error("UseUnsupported", t[2],
                                      "fn rename use")
                return
            if last in self.traits:
                if alias:
                    raise Rt2Sa3Error("UseUnsupported", t[2],
                                      "trait rename use")
                return
            raise Rt2Sa3Error("UseUnsupported", t[2],
                              "::".join(segs) +
                              " (not defined in this file)")
        if self.at_kw("impl"):
            self.next()
            if self.peek()[0] == "<":
                raise Rt2Sa3Error("ImplGenericUnsupported",
                                  self.peek()[2], "impl<...>")
            if self.peek()[0] == "!":
                raise Rt2Sa3Error("TraitImplUnsupported",
                                  self.peek()[2], "negative impl")
            first = self.expect("ID")
            if self.at_kw("for"):
                # impl Trait for Struct (validated in prescan;
                # defaults generated below for unoverridden ones)
                trait = first[1]
                self.next()  # for
                sname_tok = self.expect("ID")
                sname = self._resolve_alias(sname_tok[1])
                if trait not in self.traits:
                    raise Rt2Sa3Error("TraitUnknown", first[2], trait)
                if sname not in self.structs:
                    raise Rt2Sa3Error(
                        "TraitImplUnsupported", sname_tok[2],
                        f"impl {trait} for {sname_tok[1]}: not a "
                        "known struct")
                impl = self.trait_impls.get((trait, sname), {})
                provided = set()
                self.expect("{")
                while self.peek()[0] != "}":
                    self.skip_attrs_pub()
                    if self.at_kw("type"):
                        raise Rt2Sa3Error(
                            "TraitAssocTypeUnsupported",
                            self.peek()[2], trait + "::type")
                    if self.at_kw("const"):
                        raise Rt2Sa3Error(
                            "TraitAssocConstUnsupported",
                            self.peek()[2], trait + "::const")
                    if not self.at_kw("fn"):
                        raise Rt2Sa3Error("ImplUnsupported",
                                          self.peek()[2],
                                          repr(self.peek()[1]))
                    mname = self.peek(1)[1]
                    info = impl.get("methods", {}).get(mname)
                    self.fn_item(
                        name_override=info["mangled"] if info
                        else None,
                        impl_struct=sname)
                    provided.add(mname)
                self.expect("}")
                # generate defaults this impl did not override
                tinfo = self.traits[trait]
                for mname in tinfo["order"]:
                    tmethod = tinfo["methods"][mname]
                    if tmethod["required"] or mname in provided:
                        continue
                    info = impl["methods"][mname]
                    saved = self.i
                    self.i = tmethod["index"]
                    self.fn_item(name_override=info["mangled"],
                                 impl_struct=sname)
                    self.i = saved
                return
            sname = first
            if sname[1] not in self.structs:
                raise Rt2Sa3Error("ImplUnsupported", sname[2],
                                  sname[1] + " is not a known struct")
            self.expect("{")
            while self.peek()[0] != "}":
                self.skip_attrs_pub()
                if not self.at_kw("fn"):
                    raise Rt2Sa3Error("ImplUnsupported",
                                      self.peek()[2],
                                      repr(self.peek()[1]))
                # mangled name from prescan registry; a trait
                # method of the same name must not shadow the
                # inherent body being emitted here
                mname = self.peek(1)[1]
                info = self.methods.get((sname[1], mname))
                if info is not None and \
                        info.get("origin") != "inherent":
                    info = None
                self.fn_item(
                    name_override=info["mangled"] if info else None,
                    impl_struct=sname[1])
            self.expect("}")
            return
        if self.at_kw("const"):
            # top-level const: same lowering as stmt const, hoisted
            # into decl_out (before fns; after struct decls).
            save_out = self.out
            lines = self.stmt(0)
            self.decl_out += lines
            return
        if self.at_kw("fn"):
            if self.peek(1)[0] == "ID" and \
                    self.peek(1)[1] in self.closure_fns and \
                    self.peek(2)[0] == "(":
                # closure-param fn: specialised per closure at
                # call sites; an uncalled one is still checked by
                # specialising with a dummy closure at program end
                depth = 0
                while True:
                    k = self.next()[0]
                    if k == "{":
                        depth += 1
                    elif k == "}":
                        depth -= 1
                        if depth == 0: break
                    elif k == "EOF":
                        raise Rt2Sa3Error("UnterminatedBlock",
                                          self.peek()[2])
                return
            if self.peek(1)[0] == "ID" and self.peek(2)[0] == "<":
                # generic fn: skip here, mono instance at end
                depth = 0
                while True:
                    k = self.next()[0]
                    if k == "{": depth += 1
                    elif k == "}":
                        depth -= 1
                        if depth == 0: break
                    elif k == "EOF":
                        raise Rt2Sa3Error("UnterminatedBlock",
                                          self.peek()[2])
                return
            self.fn_item()
            return
        raise Rt2Sa3Error("ItemUnsupported", t[2], repr(t[1]))

def transpile(src):
    return Parser(lex(src)).program()

if __name__ == "__main__":
    src = open(sys.argv[1]).read() if len(sys.argv) > 1 else sys.stdin.read()
    try:
        sys.stdout.write(transpile(src))
    except Rt2Sa3Error as e:
        print(f"rt2sa3: {e}", file=sys.stderr)
        sys.exit(2)
