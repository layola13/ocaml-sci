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
        if c == '"': raise Rt2Sa3Error("StringLiteralUnsupported", line)
        if c == "b" and src[i+1:i+2] == '"':
            raise Rt2Sa3Error("StringLiteralUnsupported", line, "byte string")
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
        if self.binding_kinds:
            self.binding_kinds[-1][name] = "plain"
        return emitted

    def declare_struct(self, name, line, sname):
        # Every struct binding gets a fresh emitted name: rebinding
        # a live stack struct under the same SA register is
        # RegisterRedefinition (shadow let), so alpha-rename.
        if name in KEYWORDS:
            raise Rt2Sa3Error("BindingNameReserved", line, name)
        emitted = self.fresh().replace("__rt_t", "__rt_s")
        if self.scopes:
            self.scopes[-1][name] = emitted
        self.env_stack[-1][name] = sname
        self.env_stack[-1][emitted] = sname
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
                if self.ty_of(e) is not None:
                    raise Rt2Sa3Error("AggElemStructUnsupported", line, e)
                base, ak, _ = self.lookup_agg(e.strip().strip("()"))
                if ak is not None:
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
            if toks[i][0] in ("(", "{"):
                raise Rt2Sa3Error("EnumPayloadUnsupported", toks[i][2],
                                  f"{name}::{var}")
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
            variants.append((var, nxt))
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
            self.enums[name] = dict(variants)
            self.enum_order.append(name)
            for var, val in variants:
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
            if self.ty_of(v) is not None:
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
                self.next()
                lhs = self.cast(lhs)
                continue
            if t[0] not in prec or prec[t[0]] < min_prec:
                return lhs
            op = self.next()[0]
            rhs = self.expr(pre, prec[op] + 1, stop_range=stop_range)
            if self.ty_of(lhs) is not None or self.ty_of(rhs) is not None:
                raise Rt2Sa3Error("StructValueInExprUnsupported", t[2], op)
            lhs = f"{lhs} {op} {rhs}" if min_prec == 0 else \
                  f"({lhs} {op} {rhs})"

    def cast(self, lhs):
        """`lhs as T` already consumed `as`; parse T, return sa3 text.
        Every form is fully parenthesised so it is atomic as an
        operand. Identity keeps parens: `let y = (x)` expands to
        `y = add x, 0`, avoiding the SA copy/move trap on call
        temporaries (see REJECTS.md)."""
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
            if self.ty_of(v) is not None:
                raise Rt2Sa3Error("StructValueInExprUnsupported", t[2], t[0])
            return f"(0 - {v})" if t[0] == "-" else f"({v} == 0)"
        if t[0] in ("&", "&&"):
            raise Rt2Sa3Error("BorrowUnsupported", t[2], t[0])
        if t[0] == "*":
            raise Rt2Sa3Error("DerefUnsupported", t[2])
        if t[0] == "|":
            raise Rt2Sa3Error("ClosureUnsupported", t[2])
        return self.atom(pre)

    def atom(self, pre):
        """Primary plus postfix: struct field read (hoisted temp,
        sa3 takes field read only as whole RHS), tuple index,
        array index (const direct, variable if-chain select),
        array .len(), impl method call."""
        text = self.primary(pre)
        seen_field = False
        while True:
            if self.peek()[0] == "[":
                br = self.next()
                core = text.strip().strip("()")
                base, kind, n = self.lookup_agg(core) \
                    if re.fullmatch(r"[A-Za-z_][A-Za-z0-9_]*", core) \
                    else (None, None, None)
                # lookup_agg keys on source name; core may be base
                if base is None and core in self.arrays:
                    base, kind, n = core, "array", self.arrays[core]
                if kind != "array":
                    raise Rt2Sa3Error("IndexUnsupported", br[2],
                                      "index only on a fixed array var")
                idx_pre = []
                idx = self.expr(idx_pre)
                self.expect("]")
                pre += idx_pre
                if re.fullmatch(r"\d+", idx.strip()):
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
        return text

    def method_call(self, pre, recv_core, f):
        """recv.method(args) for an impl method on a struct var.
        Self fields pass by value (read copy; &mut self rejected
        at the impl, so no write-back is owed)."""
        ty = self.ty_of(recv_core)
        if ty is None or (ty, f[1]) not in self.methods:
            raise Rt2Sa3Error("MethodUnsupported", f[2], f[1])
        info = self.methods[(ty, f[1])]
        if info["self_kind"] is None:
            raise Rt2Sa3Error("MethodUnsupported", f[2],
                              f[1] + " is an associated fn; call "
                              f"{ty}::{f[1]}(...)")
        self.expect("(")
        args = []
        if self.peek()[0] != ")":
            while True:
                args.append(self.expr(pre))
                if not self.accept(","): break
        self.expect(")")
        if len(args) != info["arity"]:
            raise Rt2Sa3Error("CallArity", f[2],
                              f"{ty}::{f[1]} wants {info['arity']}")
        hoisted = []
        for field, _ in self.structs[ty]:
            tmp = self.fresh()
            pre.append(f"let {tmp} = {recv_core}.{field}")
            hoisted.append(tmp)
        for a in args:
            if self.ty_of(a) is not None:
                raise Rt2Sa3Error("StructArgUnsupported", f[2], f[1])
            if re.fullmatch(r"[A-Za-z_][A-Za-z0-9_]*|\d+", a) \
                    and a not in self.variant_of:
                hoisted.append(a)
            else:
                at = self.fresh()
                pre.append(f"let {at} = {a}")
                hoisted.append(at)
        tmp = self.fresh()
        pre.append(f"let {tmp} = call @{info['mangled']}"
                   f"({', '.join(hoisted)})")
        return tmp

    def generic_call(self, pre, name_tok, turbofish):
        """Call a generic scalar fn: one monomorphised instance
        (all scalar types share the i64 word, so instantiations
        are representation-identical; the instance body is parsed
        and emitted once at program end). Turbofish type args are
        validated as scalar/alias/type-param, then erased."""
        name = name_tok[1]
        info = self.generic_fns[name]
        if turbofish:
            self.expect("::")
            self.expect("<")
            n = 0
            while True:
                k, _ = self.ty()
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
        self.expect("(")
        args = []
        if self.peek()[0] != ")":
            while True:
                args.append(self.expr(pre))
                if not self.accept(","): break
        self.expect(")")
        if len(args) != info["arity"]:
            raise Rt2Sa3Error("CallArity", name_tok[2],
                              f"{name} wants {info['arity']}")
        hoisted = []
        for a in args:
            if self.ty_of(a) is not None:
                raise Rt2Sa3Error("StructArgUnsupported",
                                  name_tok[2], name)
            if re.fullmatch(r"[A-Za-z_][A-Za-z0-9_]*|\d+", a) \
                    and a not in self.variant_of:
                hoisted.append(a)
            else:
                at = self.fresh()
                pre.append(f"let {at} = {a}")
                hoisted.append(at)
        tmp = self.fresh()
        pre.append(f"let {tmp} = call @{info['mangled']}"
                   f"({', '.join(hoisted)})")
        return tmp

    def assoc_call(self, pre, name_tok):
        """Struct::assoc(args) / Struct::method(recv, args)."""
        sname = name_tok[1]
        self.expect("::")
        m = self.expect("ID")
        if (sname, m[1]) not in self.methods:
            raise Rt2Sa3Error("MethodUnsupported", m[2],
                              f"{sname}::{m[1]}")
        info = self.methods[(sname, m[1])]
        self.expect("(")
        args = []
        if self.peek()[0] != ")":
            while True:
                args.append(self.expr(pre))
                if not self.accept(","): break
        self.expect(")")
        hoisted = []
        if info["self_kind"] is not None:
            if not args:
                raise Rt2Sa3Error("CallArity", m[2], m[1])
            recv, args = args[0].strip().strip("()"), args[1:]
            if self.ty_of(recv) != sname:
                raise Rt2Sa3Error("MethodReceiverUnsupported", m[2],
                                  recv)
            for field, _ in self.structs[sname]:
                tmp = self.fresh()
                pre.append(f"let {tmp} = {recv}.{field}")
                hoisted.append(tmp)
        if len(args) != info["arity"]:
            raise Rt2Sa3Error("CallArity", m[2],
                              f"{sname}::{m[1]} wants {info['arity']}")
        for a in args:
            if self.ty_of(a) is not None:
                raise Rt2Sa3Error("StructArgUnsupported", m[2], m[1])
            if re.fullmatch(r"[A-Za-z_][A-Za-z0-9_]*|\d+", a) \
                    and a not in self.variant_of:
                hoisted.append(a)
            else:
                at = self.fresh()
                pre.append(f"let {at} = {a}")
                hoisted.append(at)
        tmp = self.fresh()
        pre.append(f"let {tmp} = call @{info['mangled']}"
                   f"({', '.join(hoisted)})")
        return tmp

    def primary(self, pre):
        t = self.next()
        if t[0] == "INT":
            return t[1]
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
            if self.peek()[0] == "!":
                raise Rt2Sa3Error("MacroUnsupported", t[2], name + "!")
            if self.peek()[0] == "::":
                if self.peek(1)[0] == "<":
                    if name in self.generic_fns:
                        return self.generic_call(pre, t, turbofish=True)
                    raise Rt2Sa3Error("TurbofishUnsupported", t[2],
                                      name + "::<...>")
                if name in self.structs and self.peek(1)[0] == "ID" \
                        and self.peek(2)[0] == "(":
                    return self.assoc_call(pre, t)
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
                if self.lookup_local(name) is not None:
                    raise Rt2Sa3Error("CallShadowedByBinding", t[2], name)
                if name not in self.fns and name in self.enums:
                    raise Rt2Sa3Error("EnumTypeAsValue", t[2], name)
                if name not in self.fns and name in self.variant_of \
                        and self.lookup_local(name) is None:
                    raise Rt2Sa3Error("EnumVariantCallUnsupported",
                                      t[2], name)
                self.next()
                args = []
                if self.peek()[0] != ")":
                    while True:
                        args.append(self.expr(pre))
                        if not self.accept(","): break
                self.expect(")")
                if name not in self.fns:
                    raise Rt2Sa3Error("CallUndeclared", t[2], name)
                if len(args) != self.fns[name]:
                    raise Rt2Sa3Error("CallArity", t[2],
                                      f"{name} wants {self.fns[name]}")
                if any(self.ty_of(a) is not None for a in args):
                    raise Rt2Sa3Error("StructArgUnsupported", t[2], name)
                hoisted = []
                for a in args:
                    # bare variant must hoist: sa3 passes call args
                    # verbatim, its const table does not substitute
                    # inside `call @f(Green)`.
                    if re.fullmatch(r"[A-Za-z_][A-Za-z0-9_]*|\d+", a) \
                            and a not in self.variant_of:
                        hoisted.append(a)
                    else:
                        at = self.fresh()
                        pre.append(f"let {at} = {a}")
                        hoisted.append(at)
                tmp = self.fresh()
                pre.append(f"let {tmp} = call @{name}({', '.join(hoisted)})")
                return tmp
            if name in self.structs and not self.lookup_var(name)[0]:
                raise Rt2Sa3Error("StructTypeAsValueUnsupported", t[2], name)
            self.check_for_scope(name, t[2])
            local = self.lookup_local(name)
            if local is not None:
                return local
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
        else:
            raise Rt2Sa3Error("DestructureUnsupported", self.peek()[2],
                              "rhs must be a tuple/array literal or "
                              "aggregate variable")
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
            if self.accept(":") and self.ty()[0] == "struct":
                raise Rt2Sa3Error("StructConstUnsupported", name[2])
            self.expect("=")
            pre = []
            sc_before = self.sc_count
            nm = self.match_count
            e = self.expr(pre)
            self.expect(";")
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
            if self.accept(";"):
                return [f"{pad}return 0"]
            if self.at_kw("loop"):
                lines, result, _ = self.loop_lines(indent, demand_value=True)
                self.expect(";")
                return lines + [f"{pad}return {result}"]
            pre = []
            e = self.expr(pre)
            self.expect(";")
            if self.ty_of(e) is not None:
                raise Rt2Sa3Error("StructReturnUnsupported", t[2], e)
            return self.ret_lines(pad, pre, e)
        if self.at_kw("if"):
            return self.if_stmt(indent)
        if self.at_kw("while"):
            self.next()
            pre = []
            self.no_struct_lit = True
            cond = self.expr(pre)
            self.no_struct_lit = False
            if self.ty_of(cond) is not None:
                raise Rt2Sa3Error("StructCondUnsupported", t[2], cond)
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
            lines, result, ctx = self.loop_lines(indent)
            if self.accept(";"):
                return lines
            if tail_ok and self.peek()[0] == "}":
                if ctx["bare_break"] and not ctx["value_break"]:
                    raise Rt2Sa3Error("LoopExprNoValue", t[2],
                                      "tail loop breaks without a value")
                return lines + [f"{pad}return {result}"]
            if self.arm_tail is not None and self.peek()[0] == "}":
                if ctx["bare_break"] and not ctx["value_break"]:
                    raise Rt2Sa3Error("LoopExprNoValue", t[2],
                                      "arm tail loop breaks without a value")
                self.arm_tail["has_value"] = True
                return lines + [f"{pad}{self.arm_tail['result']} = "
                                f"({result} + 0)"]
            return lines
        if self.at_kw("for"):
            lines = self.for_stmt(indent)
            self.accept(";")
            return lines
        if self.at_kw("match"):
            lines, result, arms = self.parse_match(indent)
            if self.accept(";"):
                return lines
            if self.peek()[0] == "}" and (self.arm_tail is not None
                    or (self.block_kinds
                        and self.block_kinds[-1] == "fn")):
                if self.arm_tail is not None:
                    self.arm_tail["has_value"] = True
                    self.arm_tail["pending"].append(arms)
                    return lines + [f"{pad}{self.arm_tail['result']} = "
                                    f"({result} + 0)"]
                self.check_match_value(arms)
                return lines + [f"{pad}return {result}"]
            return lines
        if self.at_kw("break"):
            return self.break_stmt(indent)
        if self.at_kw("continue"):
            line = self.next()[2]; self.expect(";")
            return self.continue_lines(indent, line)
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
            if op == "=" and not found:
                self.env_stack[-1][name] = None
            if op in COMPOUND_EXPAND:
                return [pad + l for l in pre] + \
                    [f"{pad}{local or name} = {local or name} "
                     f"{COMPOUND_EXPAND[op]} ({e})"]
            return [pad + l for l in pre] + \
                   [f"{pad}{local or name} {op} {e}"]
        pre = []
        e = self.expr(pre)
        if self.accept(";"):
            return [pad + l for l in pre] + \
                   ([f"{pad}let {self.fresh()} = {e}"] if e.startswith("__rt_t") is False else [])
        # tail expression: only valid as block-final, caller checks }
        if self.peek()[0] != "}":
            raise Rt2Sa3Error("ExpectedSemicolon", self.peek()[2])
        if self.ty_of(e) is not None:
            raise Rt2Sa3Error("StructReturnUnsupported", t[2], e)
        if self.arm_tail is not None:
            self.arm_tail["has_value"] = True
            return [pad + l for l in pre] + \
                   [f"{pad}{self.arm_tail['result']} = ({e}) + 0"]
        return self.ret_lines(pad, pre, e)

    def loop_lines(self, indent, demand_value=False):
        """loop { ... } -> let mut result = 0; while 1 { ... }.
        break expr assigns result first (break_stmt). Mixed bare and
        value breaks are a Rust type error: loud, never defaulted.
        demand_value (let/assign/return) also rejects bare-only;
        no break at all is diverging and allowed (result unreachable)."""
        pad = " " * indent
        t = self.next()  # loop
        result = self.fresh()
        ctx = {"kind": "loop", "result": result,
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
        lines = [f"{pad}let mut {result} = 0",
                 f"{pad}while 1 == 1 {{"] + body + [f"{pad}}}"]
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
        e = self.expr(pre)
        self.expect(";")
        if self.ty_of(e) is not None:
            raise Rt2Sa3Error("StructValueInExprUnsupported", t[2], "break")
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
        # batch3: for x in arr / for x in [..] -- index loop over
        # flattened components, per-iteration copy like ranges.
        if (self.peek()[0] == "ID" and
                self.lookup_agg(self.peek()[1])[1] == "array" and
                self.peek(1)[0] == "{") or \
                (self.peek()[0] == "[" and self.agg_literal_ahead()):
            pre = []
            if self.peek()[0] == "[":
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
        if self.ty_of(start_e) is not None:
            raise Rt2Sa3Error("StructValueInExprUnsupported", t[2], "for")
        if self.peek()[0] not in ("..", "..="):
            raise Rt2Sa3Error("ForIteratorUnsupported", self.peek()[2])
        inclusive = self.next()[0] == "..="
        if self.peek()[0] in ("{", ")"):
            raise Rt2Sa3Error("ForRangeMissingBoundUnsupported",
                              self.peek()[2], "range needs an end bound")
        pre_e = []
        end_e = self.expr(pre_e)
        if self.ty_of(end_e) is not None:
            raise Rt2Sa3Error("StructValueInExprUnsupported", t[2], "for")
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

    def ret_lines(self, pad, pre, e):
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
        lines += cond_pre
        then_lines, then_val = self.arm_block()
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
            lines += else_lines
            if else_val is not None:
                lines.append(f"{tmp} = ({else_val}) + 0")
            else_div = else_val is None
        lines.append("}")
        return then_val is None and else_div

    def arm_block(self):
        """Parse `{ stmts; tail }` of an if-expression arm.
        Returns (sa3 lines, tail expr text or None if the arm
        diverges via return/break/continue)."""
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
                    e = self.expr(pre)
                except Rt2Sa3Error as err:
                    if err.name not in ("IfExprMissingElse",
                                        "IfExprArmNoValue"):
                        raise
                    self.i = save
                    lines += self.stmt(1)
                    continue
                if self.accept(";"):
                    lines += pre
                    if not e.startswith("__rt_t"):
                        lines.append(f"let {self.fresh()} = {e}")
                    continue
                if self.peek()[0] != "}":
                    raise Rt2Sa3Error("ExpectedSemicolon",
                                      self.peek()[2])
                self.next()
                return lines + pre, e
            if t[0] == "ID" and (t[1] in ("let", "const", "while",
                                           "return", "break",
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
            pre = []
            e = self.expr(pre)
            if self.accept(";"):
                lines += pre
                if not e.startswith("__rt_t"):
                    lines.append(f"let {self.fresh()} = {e}")
                continue
            if self.peek()[0] != "}":
                raise Rt2Sa3Error("ExpectedSemicolon", self.peek()[2])
            self.next()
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
            if self.peek()[0] == "(":
                raise Rt2Sa3Error("MatchPayloadUnsupported", t[2],
                                  f"{name}::{v[1]}(...)")
            if self.peek()[0] == "{":
                raise Rt2Sa3Error("MatchDestructureUnsupported", t[2],
                                  f"{name}::{v[1]} {{..}}")
            if self.peek()[0] == "@":
                raise Rt2Sa3Error("MatchAtPatternUnsupported", t[2], "@")
            self._pat_range_check()
            if name not in self.enums:
                raise Rt2Sa3Error("EnumUnknown", t[2], name + "::")
            if v[1] not in self.enums[name]:
                raise Rt2Sa3Error("EnumVariantUnknown", v[2],
                                  f"{name}::{v[1]}")
            label = f"{name}.{v[1]}"  # sa3 enum-qualified case form
            return ("case", label,
                    ("int", self.enums[name][v[1]]), None, False, False)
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
            if any(p[0] == "binding" for p in pats):
                raise Rt2Sa3Error("MatchOrBindingUnsupported", arm_line,
                                  "binding inside or-pattern")
            if any(p[0] == "default" for p in pats):
                raise Rt2Sa3Error("MatchOrWildcardUnsupported", arm_line,
                                  "_ inside or-pattern")
        return pats

    def arm_body(self, indent, result, bind, scrut):
        pad = " " * (indent + 2)
        lines = []
        self.scopes.append({})
        self.binding_kinds.append({})
        self.env_stack.append({})
        try:
            return self._arm_body_inner(indent, result, bind, scrut,
                                        pad, lines)
        finally:
            self.env_stack.pop()
            self.binding_kinds.pop()
            self.scopes.pop()

    def _arm_body_inner(self, indent, result, bind, scrut, pad, lines):
        if bind is not None:
            kw = "let mut" if bind[4] else "let"
            emitted = self.declare(bind[3], 0)
            self.env_stack[-1][bind[3]] = None
            lines.append(f"{pad}{kw} {emitted} = ({scrut}) + 0")
        lo = self.tmp
        has_value = terminates = False
        pending = []
        if self.peek()[0] == "{":
            self.expect("{")
            info = {"result": result, "has_value": False,
                    "pending": []}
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
            self.next()
            if self.peek()[0] in (",", "}"):
                lines.append(f"{pad}return 0")
            else:
                pre = []
                e = self.expr(pre)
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
                e = self.expr(pre)
                loop["value_break"] = True
                vl = self.assign_lines(pad, loop["result"], pre, e)
                lines += self.break_lines(indent + 2, kw[2],
                                          value_lines=vl)
            if not self.accept(","):
                self.accept(";")
            has_value = terminates = True
        elif self.peek()[0] == "ID" and \
                self.peek(1)[0] in ("=",) + COMPOUND_ALL:
            name = self.next()[1]
            op = self.next()[0]
            local = self.lookup_local(name)
            if local is None and name in self.variant_of:
                raise Rt2Sa3Error("EnumVariantAssign", self.peek()[2], name)
            pre = []
            e = self.expr(pre)
            if self.ty_of(e) is not None:
                raise Rt2Sa3Error("StructValueInExprUnsupported",
                                  self.peek()[2], op)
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
            started_match = self.at_kw("match")
            pre = []
            e = self.expr(pre)
            lines += [pad + l for l in pre]
            lines.append(f"{pad}{result} = ({e}) + 0")
            has_value = True
            if not self.accept(",") and self.peek()[0] != "}" \
                    and not started_match:
                raise Rt2Sa3Error("MatchArmCommaExpected",
                                  self.peek()[2],
                                  "arm expression needs a comma")
        return lines, has_value, terminates, lo, self.tmp, pending

    def parse_match(self, indent):
        """Parse `match scrut { arms }`; return (lines, result, arms).
        Lines are indented relative to `indent`. The result temp is
        always allocated; statement callers may discard it."""
        pad = " " * indent
        kw = self.expect("ID")  # match
        assert kw[1] == "match"
        self.match_count += 1
        pre = []
        e = self.expr(pre)
        if self.ty_of(e) is not None:
            raise Rt2Sa3Error("MatchStructScrutineeUnsupported", kw[2], e)
        if re.fullmatch(r"[A-Za-z_][A-Za-z0-9_]*|\d+", e):
            scrut, scrut_lines = e, pre
        else:
            scrut = self.fresh()
            scrut_lines = pre + [f"let {scrut} = {e}"]
        self.expect("{")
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
                bind = pats[0] if len(pats) == 1 and \
                    pats[0][0] == "binding" else None
                body, has_value, terminates, lo, hi, pending = \
                    self.arm_body(indent, result, bind, scrut)
                arms.append({"pats": pats, "lines": body,
                             "pending": pending,
                             "has_value": has_value,
                             "terminates": terminates,
                             "line": arm_line, "lo": lo, "hi": hi})
        finally:
            self.ctx.pop()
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
            en in self.enums and vs == set(self.enums[en])
            for en, vs in enum_cover.items())
        if not catch_all and bool_vals != {0, 1} and \
                not enum_exhaustive:
            raise Rt2Sa3Error(
                "MatchNonExhaustiveUnsupported", kw[2],
                "add a _ / binding arm (or cover true and false); "
                "a silent miss value is not emitted")
        lines = [pad + l for l in scrut_lines]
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
                mapping[name] = self.fresh() if m.group(1) == "t" \
                    else self.fresh_flag()
            return mapping[name]
        return [re.sub(r"__rt_([tb])(\d+)", sub, l)
                for l in arm["lines"]]

    def if_stmt(self, indent):
        pad = " " * indent
        self.expect("ID")  # if
        pre = []
        self.no_struct_lit = True
        cond = self.expr(pre)
        self.no_struct_lit = False
        if self.ty_of(cond) is not None:
            raise Rt2Sa3Error("StructCondUnsupported", self.peek()[2], cond)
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
                    k, _ = self.ty()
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
            k, _ = self.ty()
            if k not in ("scalar", "enum"):
                raise Rt2Sa3Error("ArrayElemTypeUnsupported", t[2], k)
            self.expect(";")
            ln = self.expect("INT")
            self.expect("]")
            return "array", int(ln[1])
        t = self.next()
        if t[0] == "ID" and t[1] in self.type_params:
            return "scalar", "i64"
        if t[0] == "ID" and t[1] in self.aliases and \
                self.peek()[0] not in ("<", "::"):
            # resolve alias chain to its target kind
            target, seen = t[1], set()
            while target in self.aliases and target not in seen:
                seen.add(target)
                target = self.aliases[target]
            if target in TYPES:
                return "scalar", TYPES[target]
            if target in self.enums:
                return "enum", target
            if target in self.structs:
                return "struct", target
            raise Rt2Sa3Error("TypeAliasUnsupported", t[2], t[1])
        if t[0] in ("&", "&&"):
            raise Rt2Sa3Error("BorrowUnsupported", t[2], t[0])
        if t[0] == "ID" and t[1] in self.enums:
            if self.peek()[0] == "<":
                raise Rt2Sa3Error("GenericUnsupported", t[2], t[1])
            if self.peek()[0] == "::":
                raise Rt2Sa3Error("PathUnsupported", t[2], t[1] + "::")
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
                arity, _ = self._arity_at(j + 1)
                mangled = f"__rt_mono_{name}"
                k = 1
                while mangled in self.all_ids:
                    k += 1; mangled = f"__rt_mono_{name}_{k}"
                self.generic_fns[name] = {
                    "params": params, "index": i, "arity": arity,
                    "mangled": mangled}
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
                        self.methods[(sname, mname)] = {
                            "mangled": mangled, "arity": arity,
                            "self_kind": self_kind}
                        j = close
                    j += 1
                i = j - 1
            i += 1

    def program(self):
        self.prescan_enums()
        self.prescan_structs()
        self.prescan_aliases()
        self.prescan_generics_impls()
        # pass 1: collect free fn signatures (arity), top level
        # only; impl methods / generic fns registered above.
        toks, depth = self.toks, 0
        for i in range(len(toks) - 2):
            if toks[i][0] == "{": depth += 1
            elif toks[i][0] == "}": depth -= 1
            elif depth == 0 and toks[i][0] == "ID" and \
                    toks[i][1] == "fn" and toks[i+1][0] == "ID" and \
                    toks[i+2][0] == "(":
                arity, _ = self._arity_at(i + 2)
                self.fns[toks[i+1][1]] = arity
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
                raise Rt2Sa3Error("BorrowUnsupported", ft[2])
            if ft[0] != "ID":
                raise Rt2Sa3Error("StructFieldTypeUnsupported", ft[2],
                                  repr(ft[1]))
            if self.peek()[0] == "<":
                raise Rt2Sa3Error("GenericUnsupported", ft[2], ft[1])
            target = ft[1]
            while target in self.aliases:
                target = self.aliases[target]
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
                generic_params=None, impl_struct=None):
        """Parse one fn (free / generic instance / impl method)."""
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
        self.expect("(")
        params, param_names = [], []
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
                if self.at_kw("mut"):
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
                kind, pty = self.ty()
                if kind == "struct":
                    raise Rt2Sa3Error("StructParamUnsupported", p[2],
                                      f"{p[1]}: {pty}")
                if kind in ("tuple", "array"):
                    raise Rt2Sa3Error(
                        kind.capitalize() + "ParamUnsupported", p[2],
                        f"{p[1]}: {kind} {pty}")
                param_names.append(p[1])
                params.append(f"{self.declare(p[1], p[2])}: {pty}")
                if not self.accept(","): break
                if self.peek()[0] == ")": break
        self.expect(")")
        if self.at_kw("where"):
            raise Rt2Sa3Error("WhereUnsupported", self.peek()[2], name)
        ret = "i64"
        if self.accept("->"):
            if self.peek()[0] == "(" and self.peek(1)[0] == ")":
                self.next(); self.next()
                ret = "i64"
            else:
                kind, ret = self.ty()
                if kind == "struct":
                    raise Rt2Sa3Error("StructReturnUnsupported",
                                      self.peek()[2], ret)
                if kind in ("tuple", "array"):
                    raise Rt2Sa3Error(
                        kind.capitalize() + "ReturnUnsupported",
                        self.peek()[2], f"{kind} {ret}")
        if self.at_kw("where"):
            raise Rt2Sa3Error("WhereUnsupported", self.peek()[2], name)
        if name == "main":
            ret = "i32"
        self.env_stack = [{p: None for p in param_names}]
        self.temp_ty = {}
        self.temp_given = {}
        self.ctx = []
        self.loops = []
        self.expired_for = set()
        saved_self = self.self_info
        self.self_info = (impl_struct, self_kind, self_fields) \
            if impl_struct is not None else None
        try:
            body = self.block(1, "fn", tail_ok=True)
        finally:
            self.self_info = saved_self
            self.type_params = saved_tp
        self.scopes.pop()
        self.binding_kinds.pop()
        self.out.append(f"@{name}({', '.join(params)}) -> {ret}:")
        self.out += prologue + body
        self.out.append("")

    def item(self):
        self.skip_attrs_pub()
        t = self.peek()
        if t[0] == "ID" and t[1] in REJECT_KW and \
                t[1] not in ("impl", "type", "use", "pub"):
            if t[1] in ("struct", "enum", "trait") and \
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
                    and resolved not in self.structs:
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
            if last in self.structs or last in self.enums or \
                    last in self.aliases or last in TYPES:
                if alias:
                    self.aliases[alias] = last
                return
            if last in self.fns or last in self.generic_fns:
                if alias:
                    raise Rt2Sa3Error("UseUnsupported", t[2],
                                      "fn rename use")
                return
            raise Rt2Sa3Error("UseUnsupported", t[2],
                              "::".join(segs) +
                              " (not defined in this file)")
        if self.at_kw("impl"):
            self.next()
            if self.peek()[0] == "<":
                raise Rt2Sa3Error("ImplGenericUnsupported",
                                  self.peek()[2], "impl<...>")
            sname = self.expect("ID")
            if self.at_kw("for"):
                raise Rt2Sa3Error("ImplTraitUnsupported", sname[2],
                                  "impl Trait for ...")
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
                # mangled name from prescan registry
                mname = self.peek(1)[1]
                info = self.methods.get((sname[1], mname))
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
