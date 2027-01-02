#!/usr/bin/env python3
"""SA3 -> SA expander: SA2 sugar (sala ch.24) + default-immutable let.

SA3 layer (2027-01-02, user order): `let x = ...` is immutable by
default, `let mut x = ...` may be reassigned. Reassignment of an
immutable binding (plain, compound, field/index/vec-set mutation
through it) is a loud ImmutableAssign error at expansion time.
Shadowing with a fresh `let` is allowed (Rust rule). Bare native-SA
assignments and parameters are not governed by this layer; @sa:
blocks are the verbatim escape hatch. Lowering is unchanged SA2:
zero new semantics in the emitted SA.
"""
import re, sys

class Sa2Error(Exception):
    def __init__(self, name, line, msg=""):
        super().__init__(f"{name} line {line}: {msg}")
        self.name, self.line = name, line

OPS = {  # token -> (sa instr, precedence)  bit ops bind tighter than comparison
    "*":("mul",70), "/":("sdiv",70), "%":("srem",70), "u/":("udiv",70), "u%":("urem",70),
    "+":("add",60), "-":("sub",60),
    "<<":("shl",50), ">>":("shr",50),
    "&":("and",45), "^":("xor",44), "|":("or",43),
    "<":("slt",40), "<=":("sle",40), ">":("sgt",40), ">=":("sge",40),
    "u<":("ult",40), "u<=":("ule",40), "u>":("ugt",40), "u>=":("uge",40),
    "==":("eq",30), "!=":("ne",30),
}
TERMINATORS = ("return", "jmp", "br", "br_null", "panic")
IDENT = r"[A-Za-z_][A-Za-z0-9_]*"

def strip_comment(s):
    # // comment outside string literals
    i, in_str = 0, False
    while i < len(s) - 1:
        if s[i] == '"' and (i == 0 or s[i-1] != "\\"): in_str = not in_str
        if not in_str and s[i:i+2] == "//": return s[:i]
        i += 1
    return s

# ---------- expression parser (Pratt) ----------
class Expr:
    def __init__(self, text, line, ex):
        self.toks = self.lex(text, line); self.i = 0; self.line = line; self.ex = ex
    def lex(self, text, line):
        toks, i = [], 0
        while i < len(text):
            c = text[i]
            if c.isspace(): i += 1; continue
            m = re.match(r"u(<=|>=|<|>|/|%)", text[i:])
            if m: toks.append(m.group(0)); i += len(m.group(0)); continue
            m = re.match(r"(<<|>>|<=|>=|==|!=)", text[i:])
            if m: toks.append(m.group(0)); i += 2; continue
            if c in "+-*/%&^|<>?:()": toks.append(c); i += 1; continue
            m = re.match(r"call\s+@%s\s*\(" % IDENT, text[i:])
            if m:  # call primary: args verbatim
                j, depth = i + m.end(), 1
                while j < len(text) and depth:
                    if text[j] == "(": depth += 1
                    elif text[j] == ")": depth -= 1
                    j += 1
                if depth: raise Sa2Error("BadExpression", line, text)
                toks.append(("CALL", text[i:j])); i = j; continue
            m = re.match(r"\d+\.\d+|\d+", text[i:])
            if m:
                if "." in m.group(0): raise Sa2Error("FloatOutOfScope", line, m.group(0))
                toks.append(("INT", m.group(0))); i += len(m.group(0)); continue
            m = re.match(IDENT, text[i:])
            if m: toks.append(("ID", m.group(0))); i += len(m.group(0)); continue
            raise Sa2Error("BadExpression", line, f"bad char {c!r} in {text!r}")
        return toks
    def peek(self): return self.toks[self.i] if self.i < len(self.toks) else None
    def next(self):
        t = self.peek(); self.i += 1; return t
    def parse(self, min_prec=0):
        t = self.next()
        if t is None: raise Sa2Error("BadExpression", self.line, "empty")
        if t == "-":
            v = self.parse(80)
            lhs = self.ex.emit_temp(f"sub 0, {v}")
        elif t == "(":
            lhs = self.parse(0)
            if self.next() != ")": raise Sa2Error("BadExpression", self.line, "missing )")
        elif isinstance(t, tuple):
            if t[0] == "CALL": lhs = self.ex.emit_temp(t[1])
            else: lhs = self.ex.const_sub(t[1]) if t[0] == "ID" else t[1]
        else: raise Sa2Error("BadExpression", self.line, str(t))
        while True:
            op = self.peek()
            if op == "?" and min_prec == 0:
                self.next()
                lhs = self.ex.emit_ternary(lhs, self)
                continue
            if op not in OPS or OPS[op][1] < min_prec: break
            self.next()
            rhs = self.parse(OPS[op][1] + 1)
            lhs = self.ex.emit_temp(f"{OPS[op][0]} {lhs}, {rhs}")
        return lhs
    def parse_ternary_arm(self):
        # parse until ':' at depth handled by caller via token split instead
        return self.parse(1)

# ---------- expander ----------
class Scope:
    def __init__(self, kind):
        self.kind = kind            # 'fn','if','loop'
        self.releasable = []        # names in decl order
        self.released = set()       # handwritten ! / moved
        self.structs = {}           # name -> type name (literal-bound)
        self.strings = set()        # provable string receivers
        self.vecs = {}              # name -> elem type
        self.bufs = {}              # name -> (type, len)
        self.bindings = {}          # SA3: name -> 'mut' | 'immut' | 'buf'

class Expander:
    def __init__(self, src):
        self.lines = src.split("\n")
        for n, l in enumerate(self.lines, 1):
            if "L_SA2_" in l or "__sa2_" in l:
                raise Sa2Error("ReservedPrefix", n, l.strip())
        self.out = []
        self.ctr = 0; self.etmp = 0; self.str_ctr = 0; self.vec_ptr = 0
        # C-style Result: plain struct {tag, val}; tag 0=Ok, 1=Err. No payload
        # variants, no ? operator -- caller checks tag explicitly, as in C.
        self.struct_decls = {"Result": [("tag", "i64"), ("val", "i64")]}
        self.vec_decls = {}         # decl name -> elem type
        self.enum_decls = {}        # enum name -> {variant: int value}
        self.consts = {"RESULT_OK": "0", "RESULT_ERR": "1"}
        self.contexts = []          # ('loop'|'match', ...) for break target
        self.fns = {}               # name -> return type
        self.scopes = []
        self.loops = []             # (cond_label, end_label, scope depth)
        self.vars = set()           # any var/param binding (call ambiguity)
        self.top_bindings = {}      # SA3 bindings outside any function
        self.prescan()

    # ----- helpers -----
    def emit(self, s): self.out.append(s)
    def emit_temp(self, rhs):
        name = f"__sa2_e_{self.etmp}"; self.etmp += 1
        self.emit(f"    {name} = {rhs}")
        return name
    def const_sub(self, name): return self.consts.get(name, name)
    def new_id(self):
        self.ctr += 1; return self.ctr
    def lookup(self, attr, name):
        for sc in reversed(self.scopes):
            d = getattr(sc, attr)
            if name in d: return d[name] if isinstance(d, dict) else True
        return None

    # ----- SA3 default-immutable let -----
    def lookup_binding(self, name):
        for sc in reversed(self.scopes):
            if name in sc.bindings: return sc.bindings[name]
        return self.top_bindings.get(name)
    def declare_binding(self, name, kind, line):
        if name in self.consts:
            raise Sa2Error("ImmutableAssign", line, f"{name} is a const/enum constant")
        if self.scopes: self.scopes[-1].bindings[name] = kind
        else: self.top_bindings[name] = kind
    def check_assignable(self, name, line):
        """Plain/compound reassignment target must be let mut (or ungoverned bare SA)."""
        if name in self.consts:
            raise Sa2Error("ImmutableAssign", line, f"{name} is a const/enum constant")
        kind = self.lookup_binding(name)
        if kind == "immut":
            raise Sa2Error("ImmutableAssign", line,
                           f"{name} is immutable by default; declare `let mut {name}` to reassign")
        if kind == "buf":
            raise Sa2Error("ImmutableAssign", line, f"{name} is a buf binding; write {name}[i] instead")
    def check_mutable_receiver(self, name, line, allow_buf=False):
        """Field/index/vec-set mutation through a binding needs let mut."""
        kind = self.lookup_binding(name)
        if kind == "immut":
            raise Sa2Error("ImmutableAssign", line,
                           f"cannot mutate through immutable {name}; declare `let mut {name}`")
        if kind == "buf" and not allow_buf:
            raise Sa2Error("ImmutableAssign", line, f"cannot mutate {name} this way; write {name}[i]")

    def prescan(self):
        for raw in self.lines:
            s = strip_comment(raw).strip()
            m = re.match(r"@?(?:export\s+)?(%s)\s*\(([^)]*)\)\s*->\s*([\w<>]+)\s*:" % IDENT, s)
            if m and not s.startswith("@extern") and not s.startswith("@const") and not s.startswith("@import"):
                self.fns[m.group(1)] = m.group(3)
                for p in m.group(2).split(","):
                    pm = re.match(r"\s*&?(%s)\s*:" % IDENT, p)
                    if pm: self.vars.add(pm.group(1))
            m = re.match(r"(?:let\s+(?:mut\s+)?)?(%s)\s*=" % IDENT, s)
            if m: self.vars.add(m.group(1))

    # ----- auto-! -----
    def pending_releases(self, upto_depth=0, exclude=None):
        names = []
        for sc in reversed(self.scopes[upto_depth:]):
            for name in reversed(sc.releasable):
                if name not in sc.released and name != exclude and name not in names:
                    names.append(name)
        return names
    def emit_releases(self, upto_depth=0, exclude=None):
        for name in self.pending_releases(upto_depth, exclude):
            self.emit(f"    !{name}")
            for sc in self.scopes: sc.released.add(name)
    def mark_moved(self, name):
        for sc in self.scopes: sc.released.add(name)
    def declare_releasable(self, name):
        if self.scopes and name not in self.scopes[-1].releasable:
            self.scopes[-1].releasable.append(name)
            self.scopes[-1].released.discard(name)

    def subst_enum(self, text, line):
        # qualified Color.Green -> integer constant; unknown variant is loud
        def rep(m):
            enum, var = m.group(1), m.group(2)
            if enum not in self.enum_decls: return m.group(0)
            if var not in self.enum_decls[enum]:
                raise Sa2Error("EnumVariantUnknown", line, m.group(0))
            return str(self.enum_decls[enum][var])
        return re.sub(r"\b(%s)\.(%s)\b" % (IDENT, IDENT), rep, text)

    def eval_expr(self, text, line, target=None):
        """Emit expr; if target, final value lands in target when simple, else temp then copy via add 0."""
        text = self.subst_enum(text.strip(), line)
        if "&&" in text or "||" in text:
            raise Sa2Error("BadExpression", line, "short-circuit not in SA2")
        # ternary at top level: split cond ? a : b respecting parens
        parts = self.split_ternary(text)
        if parts:
            cond, a, b = parts
            cv = self.eval_expr(cond, line)
            return self.emit_ternary_val(cv, a, b, line, target)
        e = Expr(text, line, self)
        v = e.parse(0)
        if e.i != len(e.toks): raise Sa2Error("BadExpression", line, text)
        if target and v != target:
            # if last emitted temp is v, retarget it
            if self.out and self.out[-1].strip().startswith(f"{v} = "):
                self.out[-1] = self.out[-1].replace(f"{v} = ", f"{target} = ", 1)
            else:
                self.emit(f"    {target} = add {v}, 0")
            return target
        return v

    def split_ternary(self, text):
        depth = 0; qpos = None
        for i, c in enumerate(text):
            if c == "(": depth += 1
            elif c == ")": depth -= 1
            elif c == "?" and depth == 0: qpos = i; break
        if qpos is None: return None
        depth = 0; nest = 0
        for i in range(qpos + 1, len(text)):
            c = text[i]
            if c == "(": depth += 1
            elif c == ")": depth -= 1
            elif depth == 0 and c == "?": nest += 1
            elif depth == 0 and c == ":":
                if nest == 0:
                    return text[:qpos], text[qpos+1:i], text[i+1:]
                nest -= 1
        raise Sa2Error("BadExpression", 0, "ternary missing :")

    def emit_ternary(self, cond_val, expr_obj):
        raise Sa2Error("BadExpression", expr_obj.line, "ternary handled at top level")

    def emit_ternary_val(self, cond_val, a, b, line, target):
        n = self.new_id()
        slot = f"__sa2_slot_{n}"
        self.emit(f"    {slot} = stack_alloc 8")
        self.emit(f"    br {cond_val} -> L_SA2_then_{n}, L_SA2_else_{n}")
        self.emit(f"L_SA2_then_{n}:")
        av = self.eval_expr(a, line)
        self.emit(f"    store {slot}+0, {av} as i64")
        self.emit(f"    jmp L_SA2_end_{n}")
        self.emit(f"L_SA2_else_{n}:")
        bv = self.eval_expr(b, line)
        self.emit(f"    store {slot}+0, {bv} as i64")
        self.emit(f"L_SA2_end_{n}:")
        dest = target or f"__sa2_e_{self.etmp}"
        if not target: self.etmp += 1
        self.emit(f"    {dest} = load {slot}+0 as i64")
        return dest

    def eval_cond(self, text, line):
        text = text.strip()
        if re.fullmatch(IDENT, text): return self.const_sub(text)
        if re.match(r"^(slt|sle|sgt|sge|eq|ne|ult|ule|ugt|uge|and|or)\s", text):
            raise Sa2Error("BadCondition", line, text)
        return self.eval_expr(text, line)

    # ----- main -----
    def run(self):
        self.process_block(0, len(self.lines), top=True)
        return "\n".join(self.out) + "\n"

    def process_block(self, start, end, top=False):
        i = start
        while i < end:
            raw = self.lines[i]; line = i + 1
            s = strip_comment(raw).strip()
            if not s:
                self.emit(raw); i += 1; continue
            # @sa: block
            if s == "@sa:":
                indent = len(raw) - len(raw.lstrip())
                j = i + 1; body = []
                while j < end:
                    l = self.lines[j]
                    if l.strip() and (len(l) - len(l.lstrip())) > indent:
                        body.append(l[indent:] if len(l) > indent else l); j += 1
                    else: break
                if not body: raise Sa2Error("EmptySaBlock", line)
                self.out.extend(body); i = j; continue
            if "@sa:" in s: raise Sa2Error("SaBlockNotStatement", line, s)
            # structured blocks
            m = re.match(r"(if|while|for)\s+(.+)\{\s*$", s)
            if m:
                i = self.do_block(m.group(1), m.group(2).strip(), i, end)
                continue
            m = re.match(r"match\s+(.+)\{\s*$", s)
            if m:
                i = self.do_match(m.group(1).strip(), i, end)
                continue
            if s in ("break", "continue"):
                # C rule: break exits innermost switch/match or loop; continue is loop-only
                if s == "break" and self.contexts and self.contexts[-1][0] == "match":
                    _, end_l, depth = self.contexts[-1]
                    self.emit_releases(upto_depth=depth)
                    self.emit(f"    jmp {end_l}")
                    i += 1; continue
                if not self.loops: raise Sa2Error("BreakOutsideLoop" if s=="break" else "ContinueOutsideLoop", line)
                cond_l, end_l, depth = self.loops[-1]
                self.emit_releases(upto_depth=depth)
                # releases are per-path: undo marking so fallthrough path still releases
                self.emit(f"    jmp {end_l if s=='break' else cond_l}")
                i += 1; continue
            if s.startswith("}") :
                raise Sa2Error("UnbalancedBrace", line, s)
            i = self.do_line(raw, s, i, end, top)
        return i

    def find_block_end(self, start, end):
        """start = line after '{' line; return (else_idx or None, close_idx)"""
        depth = 1; j = start; else_idx = None
        while j < end:
            s = strip_comment(self.lines[j]).strip()
            if re.match(r"(if|while|for|match)\s+.+\{\s*$", s) or \
               re.match(r"(case\s+.+|default|.+\s*=>)\s*\{\s*$", s): depth += 1
            elif s == "} else {" and depth == 1: else_idx = j
            elif s == "}":
                depth -= 1
                if depth == 0: return else_idx, j
            j += 1
        raise Sa2Error("UnbalancedBrace", start)

    def body_terminates(self, start, end):
        for j in range(end - 1, start - 1, -1):
            s = strip_comment(self.lines[j]).strip()
            if not s or s.startswith("//"): continue
            return s.split()[0].rstrip(":") in TERMINATORS or s in ("break", "continue")
        return False

    def do_block(self, kw, cond, i, end):
        line = i + 1
        else_idx, close_idx = self.find_block_end(i + 1, end)
        n = self.new_id()
        if kw == "if":
            cv = self.eval_cond(cond, line)
            if else_idx is not None:
                self.emit(f"    br {cv} -> L_SA2_then_{n}, L_SA2_else_{n}")
                self.emit(f"L_SA2_then_{n}:")
                self.scopes.append(Scope("if"))
                self.process_block(i + 1, else_idx)
                then_term = self.body_terminates(i + 1, else_idx)
                if not then_term: self.emit_releases(upto_depth=len(self.scopes)-1)
                sc_then = self.scopes.pop()
                if not then_term: self.emit(f"    jmp L_SA2_end_{n}")
                self.emit(f"L_SA2_else_{n}:")
                self.scopes.append(Scope("if"))
                self.process_block(else_idx + 1, close_idx)
                else_term = self.body_terminates(else_idx + 1, close_idx)
                if not else_term: self.emit_releases(upto_depth=len(self.scopes)-1)
                self.scopes.pop()
                if not (then_term and else_term):
                    self.emit(f"L_SA2_end_{n}:")
            else:
                self.emit(f"    br {cv} -> L_SA2_then_{n}, L_SA2_end_{n}")
                self.emit(f"L_SA2_then_{n}:")
                self.scopes.append(Scope("if"))
                self.process_block(i + 1, close_idx)
                if not self.body_terminates(i + 1, close_idx):
                    self.emit_releases(upto_depth=len(self.scopes)-1)
                self.scopes.pop()
                self.emit(f"L_SA2_end_{n}:")
        else:  # while/for
            cond_l, body_l, end_l = f"L_SA2_loop_{n}_cond", f"L_SA2_loop_{n}_body", f"L_SA2_loop_{n}_end"
            self.emit(f"{cond_l}:")
            cv = self.eval_cond(cond, line)
            self.emit(f"    br {cv} -> {body_l}, {end_l}")
            self.emit(f"{body_l}:")
            depth = len(self.scopes)
            self.scopes.append(Scope("loop"))
            self.loops.append((cond_l, end_l, depth + 1))
            self.contexts.append(("loop", cond_l, depth + 1))
            # snapshot released marks to restore after loop (per-path)
            saved = [set(sc.released) for sc in self.scopes]
            self.process_block(i + 1, close_idx)
            if not self.body_terminates(i + 1, close_idx):
                self.emit_releases(upto_depth=depth + 1)
                self.emit(f"    jmp {cond_l}")
            self.loops.pop(); self.contexts.pop(); self.scopes.pop()
            for sc, sv in zip(self.scopes, saved): sc.released = sv
            self.emit(f"{end_l}:")
        return close_idx + 1

    def do_match(self, scrut, i, end):
        """C switch in match clothing: integer scrutinee, constant cases,
        no payloads/bindings, no fallthrough (each arm jmps to end)."""
        line = i + 1
        _, close_idx = self.find_block_end(i + 1, end)
        # split arms at depth 1: `case CONST {`, `default {`, `CONST => {`, `_ => {`
        arms = []  # (label or None for default, body_start, body_end, arm_line)
        depth, j, cur = 1, i + 1, None
        while j < close_idx:
            s = strip_comment(self.lines[j]).strip()
            if depth == 1:
                m = re.match(r"case\s+(.+?)\s*\{\s*$", s) or re.match(r"(.+?)\s*=>\s*\{\s*$", s)
                is_def = s in ("default {", "_ => {")
                if m or is_def:
                    if cur: arms.append((cur[0], cur[1], j, cur[2]))
                    label = None if is_def else m.group(1).strip()
                    cur = (label, j + 1, j + 1); depth = 2; j += 1; continue
                if s:
                    raise Sa2Error("MatchArmExpected", j + 1, s)
            if re.match(r"(if|while|for|match)\s+.+\{\s*$", s) or \
               re.match(r"(case\s+.+|default|.+\s*=>)\s*\{\s*$", s):
                depth += 1
            elif s == "}":
                depth -= 1
                if depth == 1 and cur:  # arm closed; body ends before this line
                    arms.append((cur[0], cur[1], j, cur[2])); cur = None
            j += 1
        if cur: raise Sa2Error("UnbalancedBrace", cur[2])
        if not arms: raise Sa2Error("MatchEmpty", line)
        seen, defaults = set(), 0
        for label, _, _, aline in arms:
            if label is None:
                defaults += 1
                if defaults > 1: raise Sa2Error("MatchDuplicateDefault", aline)
                continue
            v = self.case_value(label, aline)
            if v in seen: raise Sa2Error("MatchDuplicateCase", aline, label)
            seen.add(v)
        n = self.new_id()
        dm = re.fullmatch(r"(%s)\.(%s)" % (IDENT, IDENT), scrut)
        if dm and self.lookup("structs", dm.group(1)):
            off = self.field_off(self.lookup("structs", dm.group(1)), dm.group(2), line)
            sv = self.emit_temp(f"load {dm.group(1)}+{off} as i64")
        else:
            sv = self.eval_expr(scrut, line)
        end_l = f"L_SA2_match_{n}_end"
        default_arm = next((k for k, a in enumerate(arms) if a[0] is None), None)
        # dispatch chain: eq compare per case, miss falls to next test / default / end
        for k, (label, _, _, aline) in enumerate(arms):
            if label is None: continue
            cmpv = self.emit_temp(f"eq {sv}, {self.case_value(label, aline)}")
            nxt = f"L_SA2_match_{n}_test_{k+1}"
            self.emit(f"    br {cmpv} -> L_SA2_match_{n}_arm_{k}, {nxt}")
            self.emit(f"{nxt}:")
        self.emit(f"    jmp {f'L_SA2_match_{n}_arm_{default_arm}' if default_arm is not None else end_l}")
        for k, (label, bs, be, aline) in enumerate(arms):
            self.emit(f"L_SA2_match_{n}_arm_{k}:")
            depth0 = len(self.scopes)
            self.scopes.append(Scope("if"))
            self.contexts.append(("match", end_l, depth0 + 1))
            self.process_block(bs, be)
            self.contexts.pop()
            if not self.body_terminates(bs, be):
                self.emit_releases(upto_depth=depth0 + 1)
                self.emit(f"    jmp {end_l}")
            self.scopes.pop()
        self.emit(f"{end_l}:")
        return close_idx + 1

    def case_value(self, label, line):
        label = self.subst_enum(label.strip(), line)
        if re.fullmatch(r"-?\d+", label): return label
        if re.fullmatch(IDENT, label) and label in self.consts: return self.consts[label]
        if re.search(r"\(|\)", label):
            raise Sa2Error("MatchPayloadUnsupported", line, label)
        raise Sa2Error("MatchCaseNotConstant", line, label)

    def do_line(self, raw, s, i, end, top):
        line = i + 1
        # enum decl: C-style integer constants, no payloads. Variants enter
        # the const table unqualified (C rule) and as Enum.Variant.
        m = re.match(r"enum\s+(%s)\s*\{(.*)$" % IDENT, s)
        if m:
            name, rest, j = m.group(1), m.group(2), i
            while "}" not in rest and j + 1 < end:
                j += 1; rest += " " + strip_comment(self.lines[j]).strip()
            rest = rest[:rest.index("}")]
            if name in self.enum_decls: raise Sa2Error("EnumRedefinition", line, name)
            variants, nxt = {}, 0
            for part in rest.split(","):
                part = part.strip()
                if not part: continue
                if "(" in part: raise Sa2Error("EnumPayloadUnsupported", line, part)
                vm = re.fullmatch(r"(%s)(?:\s*=\s*(-?\d+))?" % IDENT, part)
                if not vm: raise Sa2Error("EnumVariantMalformed", line, part)
                var = vm.group(1)
                if var in variants: raise Sa2Error("EnumDuplicateVariant", line, var)
                if var in self.consts and var not in ("RESULT_OK", "RESULT_ERR"):
                    raise Sa2Error("EnumVariantCollidesConst", line, var)
                if vm.group(2) is not None: nxt = int(vm.group(2))
                variants[var] = nxt; self.consts[var] = str(nxt); nxt += 1
            if not variants: raise Sa2Error("EnumEmpty", line, name)
            self.enum_decls[name] = variants
            return j + 1
        # struct decl (maybe multiline)
        m = re.match(r"struct\s+(%s)\s*\{(.*)$" % IDENT, s)
        if m:
            name, rest = m.group(1), m.group(2)
            j = i
            while "}" not in rest and j + 1 < end:
                j += 1; rest += " " + strip_comment(self.lines[j]).strip()
            rest = rest[:rest.index("}")]
            if name in self.struct_decls: raise Sa2Error("StructRedefinition", line, name)
            fields = []
            for part in rest.split(","):
                part = part.strip()
                if not part: continue
                fm = re.fullmatch(r"(%s)\s*:\s*(%s)" % (IDENT, IDENT), part)
                if not fm: raise Sa2Error("StructFieldTypeUnsupported", line, part)
                fname, ftype = fm.groups()
                if any(f == fname for f, _ in fields): raise Sa2Error("StructDuplicateField", line, fname)
                if ftype != "i64" and ftype not in self.struct_decls:
                    raise Sa2Error("StructFieldTypeUndeclared", line, ftype)
                fields.append((fname, ftype))
            self.struct_decls[name] = fields
            return j + 1
        # vec decl
        m = re.fullmatch(r"vec\s+(%s)\s+(%s)" % (IDENT, IDENT), s)
        if m:
            name, elem = m.groups()
            if name in self.vec_decls: raise Sa2Error("VecRedefinition", line, name)
            if elem != "i64" and elem not in self.struct_decls:
                raise Sa2Error("VecElemTypeUndeclared", line, elem)
            self.vec_decls[name] = elem
            return i + 1
        # buf decl
        m = re.fullmatch(r"buf\s+(%s)\s+(%s)\s+(\d+)(\s+raw)?" % (IDENT, IDENT), s)
        if m or s.startswith("buf "):
            if not m:
                parts = s.split()
                if len(parts) < 3: raise Sa2Error("BufMissingType", line, s)
                raise Sa2Error("BufMissingLen", line, s)
            name, typ, length, rawf = m.group(1), m.group(2), int(m.group(3)), m.group(4)
            widths = {"i64":8, "ptr":8, "u64":8, "i32":4, "u8":1}
            if typ not in widths: raise Sa2Error("BufElemTypeUnsupported", line, typ)
            if self.lookup("bufs", name): raise Sa2Error("BufRedefinition", line, name)
            w = widths[typ]
            self.emit(f"    {name} = stack_alloc {w*length}")
            if not rawf:
                for k in range(length):
                    self.emit(f"    store {name}+{k*w}, 0 as {typ}")
            if self.scopes: self.scopes[-1].bufs[name] = (typ, length)
            # buf contents are writable (data[i]=), the binding itself is not
            if self.scopes: self.scopes[-1].bindings[name] = "buf"
            else: self.top_bindings[name] = "buf"
            return i + 1
        # function header
        m = re.match(r"(@export\s+|@)?(%s)\s*\(([^)]*)\)\s*->\s*([\w<>]+)\s*:$" % IDENT, s)
        if m and not s.startswith(("@extern", "@const", "@import")):
            prefix, name, params, ret = m.groups()
            # string-annotated params -> ptr, provable in fn
            new_params, str_params, struct_params = [], [], {}
            for p in params.split(",") if params.strip() else []:
                pm = re.match(r"\s*(&?%s)\s*:\s*string\s*$" % IDENT, p)
                em = re.match(r"\s*(%s)\s*:\s*(%s)\s*$" % (IDENT, IDENT), p)
                if pm:
                    new_params.append(f"{pm.group(1)}: ptr"); str_params.append(pm.group(1).lstrip("&"))
                elif em and em.group(2) in self.enum_decls:
                    new_params.append(f"{em.group(1)}: i64")  # C: enum is int
                elif em and em.group(2) == "Result":
                    new_params.append(f"{em.group(1)}: ptr")
                    struct_params[em.group(1)] = "Result"
                else: new_params.append(p.strip())
            emit_ret = "i64" if ret in self.enum_decls else ("ptr" if ret == "Result" else ret)
            self.emit(f"{prefix or '@'}{name}({', '.join(new_params)}) -> {emit_ret}:")
            self.scopes = [Scope("fn")]
            self.scopes[0].strings.update(str_params)
            self.scopes[0].structs.update(struct_params)
            self.loops = []; self.contexts = []
            # entry label: peek next nonblank/comment line
            j = i + 1
            while j < end and (not strip_comment(self.lines[j]).strip()):
                j += 1
            nxt = strip_comment(self.lines[j]).strip() if j < end else ""
            if not re.match(r"L_%s:$" % IDENT, nxt):
                self.emit("L_ENTRY:")
            return i + 1
        # const binding
        m = re.fullmatch(r"const\s+(%s)\s*=\s*(-?\d+)" % IDENT, s)
        if m:
            self.consts[m.group(1)] = m.group(2); return i + 1
        # return / ret with auto-!
        m = re.match(r"(return|ret)(\s+(.+))?$", s)
        if m and self.scopes:
            arg = (m.group(3) or "").strip()
            if arg and re.search(r"[+\-*/%<>=&^|?:]", arg) and not re.fullmatch(r"-?\d+", arg):
                raise Sa2Error("BadExpression", line, "expression not expanded in return")
            exclude = arg if re.fullmatch(IDENT, arg) else None
            self.emit_releases(upto_depth=0, exclude=exclude)
            self.emit(f"    {s}")
            return i + 1
        # handwritten release / move tracking (passthrough)
        m = re.fullmatch(r"!(%s)" % IDENT, s)
        if m: self.mark_moved(m.group(1)); self.emit(raw); return i + 1
        m = re.match(r"transfer\s+[^,]+,\s*(%s)" % IDENT, s)
        if m: self.mark_moved(m.group(1))
        for mv in re.findall(r"\^(%s)" % IDENT, s): self.mark_moved(mv)
        # compound assign
        m = re.match(r"(%s)\s*(\+=|-=|\*=)\s*(.+)$" % IDENT, s)
        if m:
            name, op, rhs = m.groups()
            self.check_assignable(name, line)
            self.eval_expr(f"{name} {op[0]} ({rhs})", line, target=name)
            return i + 1
        # buf index write
        m = re.match(r"(%s)\[(.+)\]\s*=\s*(.+)$" % IDENT, s)
        if m and self.lookup("bufs", m.group(1)):
            self.check_mutable_receiver(m.group(1), line, allow_buf=True)
            self.buf_addr(m.group(1), m.group(2), line)
            typ = self.lookup("bufs", m.group(1))[0]
            self.emit(f"    store __sa2_addr+0, {m.group(3).strip()} as {typ}")
            return i + 1
        # dot field write
        m = re.match(r"(%s)\.(%s)\s*=\s*(.+)$" % (IDENT, IDENT), s)
        if m:
            recv, field, rhs = m.groups()
            self.check_mutable_receiver(recv, line)
            typ = self.lookup("structs", recv)
            if not typ: raise Sa2Error("StructFieldReceiverNotDeclared", line, recv)
            off = self.field_off(typ, field, line)
            self.emit(f"    store {recv}+{off}, {rhs.strip()} as i64")
            return i + 1
        # vec set statement
        m = re.fullmatch(r"(%s)\.set\((%s),\s*(\d+),\s*(.+)\)" % (IDENT, IDENT), s)
        if m:
            recv, base, idx, val = m.groups()
            self.check_mutable_receiver(recv, line)
            elem = self.vec_elem(recv, line)
            w, t = (4, "i32") if elem == "i64" else (8, "ptr")
            p = f"p{self.vec_ptr}"; self.vec_ptr += 1
            self.emit(f"    {p} = ptr_add {base}, {int(idx)*w}")
            self.emit(f"    store {p}+0, {val.strip()} as {t}")
            self.emit(f"    !{p}")
            return i + 1
        # bare call syntax
        m = re.fullmatch(r"(%s)\((.*)\)" % IDENT, s)
        if m and m.group(1) in self.fns and not s.startswith(("panic", "panic_msg")):
            name, args = m.groups()
            if name in self.vars and name not in self.fns: pass
            if self.fns[name] not in ("void", "unit"):
                raise Sa2Error("CallResultDiscarded", line, name)
            self.emit(f"    call @{name}({args})")
            return i + 1
        if m and m.group(1) not in self.fns and m.group(1) not in ("panic", "panic_msg") \
           and not re.match(r"^(if|while|for)\b", s) and "=" not in s and self.scopes:
            raise Sa2Error("CallTargetUndeclared", line, m.group(1))
        # SA3: mut without let is loud, not a bare assignment to `mut`
        if re.match(r"mut\s+%s\s*=" % IDENT, s):
            raise Sa2Error("MutWithoutLet", line, s)
        # assignment forms: let = immutable decl, let mut = mutable decl,
        # bare = reassignment (checked) or ungoverned native SA
        m = re.match(r"(let\s+(mut\s+)?)?(%s)\s*=\s*(.+)$" % IDENT, s)
        if m:
            is_let, is_mut = bool(m.group(1)), bool(m.group(2))
            name, rhs = m.group(3), m.group(4).strip()
            if not is_let:
                self.check_assignable(name, line)
            nxt = self.do_assign(name, rhs, raw, line, i)
            if is_let:
                # register after RHS so `let x = x + 1` reads the shadowed x;
                # a fresh let shadows any outer/same-scope binding (Rust rule)
                self.declare_binding(name, "mut" if is_mut else "immut", line)
            return nxt
        # passthrough (native SA, macros, labels, extern/const/import...)
        if self.scopes and re.match(r"L_%s:$" % IDENT, s) and raw[:1] not in (" ", "\t") and len(self.scopes) > 1:
            raise Sa2Error("LabelInBlock", line, s)
        self.emit(raw)
        return i + 1

    def field_off(self, typ, field, line):
        for k, (f, ft) in enumerate(self.struct_decls[typ]):
            if f == field:
                if ft != "i64": raise Sa2Error("StructFieldTypeNotReleased", line, field)
                return 8 * k
        raise Sa2Error("StructFieldUnknown", line, field)

    def vec_elem(self, recv, line):
        elem = self.lookup("vecs", recv)
        if elem is None: raise Sa2Error("VecUndeclaredReceiver", line, recv)
        return elem

    def buf_addr(self, name, idx, line):
        typ, _ = self.lookup("bufs", name)
        w = {"i64":8, "ptr":8, "u64":8, "i32":4, "u8":1}[typ]
        idx = idx.strip()
        if re.fullmatch(r"\d+", idx):
            off = int(idx) * w
            self.emit(f"    __sa2_addr = ptr_add {name}, {off}")
        elif re.fullmatch(IDENT, idx):
            if w == 1:
                self.emit(f"    __sa2_addr = ptr_add {name}, {idx}")
            else:
                self.emit(f"    __sa2_off = mul {idx}, {w}")
                self.emit(f"    __sa2_addr = ptr_add {name}, __sa2_off")
        else:
            raise Sa2Error("BufIndexMalformed", line, idx)

    def do_assign(self, name, rhs, raw, line, i):
        if re.search(r"\d+\.\d+", rhs): raise Sa2Error("FloatOutOfScope", line, rhs)
        # C discipline: no ? propagation sugar; check r.tag explicitly
        if re.search(r"(?<![<>=!])\?\s*$", rhs):
            raise Sa2Error("ResultQuestionOutOfScope", line, rhs)
        # Result constructors: Ok(v)/Err(v) -> stack struct {tag, val}
        m = re.fullmatch(r"(Ok|Err)\((.*)\)", rhs)
        if m:
            tag = 0 if m.group(1) == "Ok" else 1
            v = self.eval_expr(m.group(2), line) if m.group(2).strip() else "0"
            self.emit(f"    {name} = stack_alloc 16")
            self.emit(f"    store {name}+0, {tag} as i64")
            self.emit(f"    store {name}+8, {v} as i64")
            if self.scopes: self.scopes[-1].structs[name] = "Result"
            return i + 1
        # qualified enum constant as whole RHS
        q = self.subst_enum(rhs, line)
        if q != rhs and re.fullmatch(r"-?\d+", q):
            self.emit(f"    {name} = add {q}, 0")
            return i + 1
        # string literal
        m = re.fullmatch(r'"((?:[^"\\]|\\.)*)"', rhs)
        if m:
            lit = m.group(1)
            for esc in re.findall(r"\\(.)", lit):
                if esc not in '\\"nrt0x': raise Sa2Error("StringEscapeUnsupported", line, esc)
            decoded = bytes(lit, "utf-8").decode("unicode_escape").encode("latin1")
            try: decoded.decode("utf-8")
            except UnicodeDecodeError: raise Sa2Error("StringLiteralInvalidUtf8", line)
            k = self.str_ctr; self.str_ctr += 1
            self.emit(f'@const __sa2_str_{k} = utf8:"{lit}"')
            self.emit(f"    {name} = stack_alloc Slice_SIZE")
            self.emit(f"    __sa2_str_{k}_p = &__sa2_str_{k}")
            self.emit(f"    store {name}+Slice_ptr, __sa2_str_{k}_p as ptr")
            self.emit(f"    store {name}+Slice_len, {len(decoded)} as u64")
            if self.scopes: self.scopes[-1].strings.add(name)
            return i + 1
        # string .len/.ptr
        m = re.fullmatch(r"(%s)\.(len|ptr)" % IDENT, rhs)
        if m and (self.lookup("strings", m.group(1)) or True):
            recv, field = m.groups()
            if self.lookup("strings", recv):
                if field == "len": self.emit(f"    {name} = load {recv}+Slice_len as u64")
                else: self.emit(f"    {name} = load {recv}+Slice_ptr as ptr")
                return i + 1
            if not self.lookup("structs", recv):
                raise Sa2Error("StringNotLiteralBound", line, recv)
        # struct literal
        m = re.match(r"(%s)\s*\{(.*)\}$" % IDENT, rhs)
        if m and (m.group(1) in self.struct_decls or re.match(r"[A-Z]", m.group(1))):
            typ = m.group(1)
            if typ not in self.struct_decls: raise Sa2Error("StructUndeclaredType", line, typ)
            self.emit_struct_literal(name, typ, m.group(2), line)
            if self.scopes: self.scopes[-1].structs[name] = typ
            return i + 1
        # Result tag check sugar: r.is_ok / r.is_err -> eq/ne on tag word
        m = re.fullmatch(r"(%s)\.(is_ok|is_err)" % IDENT, rhs)
        if m:
            if self.lookup("structs", m.group(1)) != "Result":
                raise Sa2Error("ResultReceiverNotDeclared", line, m.group(1))
            t = self.emit_temp(f"load {m.group(1)}+0 as i64")
            op = "eq" if m.group(2) == "is_ok" else "ne"
            self.emit(f"    {name} = {op} {t}, 0")
            return i + 1
        # dot field read
        m = re.fullmatch(r"(%s)\.(%s)" % (IDENT, IDENT), rhs)
        if m:
            recv, field = m.groups()
            typ = self.lookup("structs", recv)
            if not typ: raise Sa2Error("StructFieldReceiverNotDeclared", line, recv)
            off = self.field_off(typ, field, line)
            self.emit(f"    {name} = load {recv}+{off} as i64")
            return i + 1
        if re.search(r"%s\.%s\.%s" % (IDENT, IDENT, IDENT), rhs):
            raise Sa2Error("StructFieldChainUnsupported", line, rhs)
        # vec methods
        m = re.fullmatch(r"(%s)\.new\(\)" % IDENT, rhs)
        if m:
            decl = m.group(1)
            if decl not in self.vec_decls: raise Sa2Error("VecUndeclaredReceiver", line, decl)
            self.emit(f"    {name} = call @sa_vec_new()")
            if self.scopes: self.scopes[-1].vecs[name] = self.vec_decls[decl]
            self.declare_releasable(name)
            return i + 1
        m = re.fullmatch(r"(%s)\.(push|len|ptr|get)\((.*)\)" % IDENT, rhs)
        if m:
            recv, meth, args = m.groups()
            elem = self.vec_elem(recv, line)
            w, t = (4, "i32") if elem == "i64" else (8, "ptr")
            if meth == "push":
                self.emit(f"    {name} = call @sa_vec_push(^{recv}, {args.strip()}, {w})")
                self.mark_moved(recv)
                if self.scopes: self.scopes[-1].vecs[name] = elem
                self.declare_releasable(name)
            elif meth == "len": self.emit(f"    {name} = load {recv}+Vec_len as u64")
            elif meth == "ptr": self.emit(f"    {name} = load {recv}+Vec_ptr as ptr")
            else:
                am = re.fullmatch(r"(%s),\s*(\d+)" % IDENT, args.strip())
                if not am: raise Sa2Error("VecMethodBadContext", line, rhs)
                p = f"p{self.vec_ptr}"; self.vec_ptr += 1
                self.emit(f"    {p} = ptr_add {am.group(1)}, {int(am.group(2))*w}")
                self.emit(f"    {name} = load {p}+0 as {t}")
                self.emit(f"    !{p}")
            return i + 1
        if re.search(r"\.(push|len|ptr|get|set)\(", rhs):
            raise Sa2Error("VecMethodBadContext", line, rhs)
        # buf index read
        m = re.fullmatch(r"(%s)\[(.+)\]" % IDENT, rhs)
        if m:
            if not self.lookup("bufs", m.group(1)):
                raise Sa2Error("BufUndeclaredReceiver", line, m.group(1))
            self.buf_addr(m.group(1), m.group(2), line)
            typ = self.lookup("bufs", m.group(1))[0]
            self.emit(f"    {name} = load __sa2_addr+0 as {typ}")
            return i + 1
        if "[" in rhs: raise Sa2Error("BufIndexBadContext", line, rhs)
        # call syntax whole RHS
        m = re.fullmatch(r"(%s)\((.*)\)" % IDENT, rhs)
        if m and m.group(1) in self.fns:
            if m.group(1) in self.vars and m.group(1) == name:
                raise Sa2Error("CallNameAmbiguous", line, m.group(1))
            self.emit(f"    {name} = call @{m.group(1)}({m.group(2)})")
            if self.fns.get(m.group(1)) == "Result" and self.scopes:
                self.scopes[-1].structs[name] = "Result"
            else:
                self.declare_releasable(name)
            return i + 1
        # native SA assignment: known instr form `name = instr args` / alloc / call @ / load / stack_alloc / &x / literal / ident copy
        first = rhs.split()[0] if rhs.split() else ""
        if first in ("alloc", "call") :
            self.emit(raw if raw.strip().startswith(name) else f"    {name} = {rhs}")
            self.declare_releasable(name)
            # string copy provability handled below for ident
            return i + 1
        if re.match(r"^(stack_alloc|load|store|ptr_add|&|slt|sle|sgt|sge|eq|ne|ult|ule|ugt|uge|add|sub|mul|sdiv|srem|udiv|urem|shl|shr|and|or|xor)\b", rhs) \
           or re.fullmatch(r"-?\d+", rhs) or re.fullmatch(IDENT, rhs):
            # ident copy of provable string
            if re.fullmatch(IDENT, rhs) and self.lookup("strings", rhs) and self.scopes:
                self.scopes[-1].strings.add(name)
            if re.fullmatch(IDENT, rhs) and self.lookup("structs", rhs) and self.scopes:
                self.scopes[-1].structs[name] = self.lookup("structs", rhs)
            self.emit(f"    {name} = {self.const_sub(rhs) if re.fullmatch(IDENT, rhs) else rhs}")
            return i + 1
        # expression layer
        if re.search(r"[+\-*/%<>=&^|?:()]", rhs):
            if '"' in rhs: raise Sa2Error("StringLiteralBadContext", line, rhs)
            self.eval_expr(rhs, line, target=name)
            return i + 1
        self.emit(raw)
        return i + 1

    def emit_struct_literal(self, name, typ, inner, line):
        fields = self.struct_decls[typ]
        given = {}
        # split top-level commas
        parts, depth, cur = [], 0, ""
        for c in inner:
            if c in "{(": depth += 1
            elif c in "})": depth -= 1
            if c == "," and depth == 0: parts.append(cur); cur = ""
            else: cur += c
        if cur.strip(): parts.append(cur)
        for part in parts:
            fm = re.match(r"\s*(%s)\s*:\s*(.+)$" % IDENT, part)
            if not fm: raise Sa2Error("StructLiteralBadContext", line, part)
            fname, fval = fm.group(1), fm.group(2).strip()
            if fname not in [f for f, _ in fields]: raise Sa2Error("StructUnknownField", line, fname)
            if fname in given: raise Sa2Error("StructLiteralDuplicateField", line, fname)
            given[fname] = fval
        self.emit(f"    {name} = stack_alloc {8*len(fields)}")
        for k, (fname, ftype) in enumerate(fields):
            off = 8 * k
            if fname not in given:
                self.emit(f"    store {name}+{off}, 0 as {'i64' if ftype=='i64' else 'ptr'}")
                continue
            fval = given[fname]
            nm = re.match(r"(%s)\s*\{(.*)\}$" % IDENT, fval)
            if ftype != "i64":
                if not nm or nm.group(1) != ftype:
                    raise Sa2Error("StructFieldTypeMismatch", line, fname)
                tmp = f"__sa2_e_{self.etmp}"; self.etmp += 1
                self.emit_struct_literal(tmp, ftype, nm.group(2), line)
                self.emit(f"    store {name}+{off}, {tmp} as ptr")
            else:
                if nm: raise Sa2Error("StructFieldTypeMismatch", line, fname)
                v = self.eval_expr(fval, line) if re.search(r"[+\-*/%<>=&^|?:()]", fval) \
                    and not re.fullmatch(r"-?\d+", fval) else self.const_sub(fval)
                self.emit(f"    store {name}+{off}, {v} as i64")

def expand(src):
    return Expander(src).run()

if __name__ == "__main__":
    src = open(sys.argv[1], encoding="utf-8").read()
    try:
        out = expand(src)
    except Sa2Error as e:
        print(f"sa3: {e}", file=sys.stderr); sys.exit(1)
    if len(sys.argv) > 2:
        open(sys.argv[2], "w", encoding="utf-8").write(out)
    else:
        sys.stdout.write(out)
