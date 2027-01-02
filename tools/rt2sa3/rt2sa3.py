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
  break; continue;  calls to defined fns; int/bool literals
  unary - ! ; binary + - * / % << >> & ^ | < <= > >= == !=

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
         "usize": "i64", "isize": "i64", "bool": "i64"}
REJECT_KW = {
    "struct": "StructUnsupported", "enum": "EnumUnsupported",
    "impl": "ImplUnsupported", "trait": "TraitUnsupported",
    "match": "MatchUnsupported", "for": "ForUnsupported",
    "loop": "LoopUnsupported", "unsafe": "UnsafeUnsupported",
    "pub": "PubUnsupported", "use": "UseUnsupported",
    "mod": "ModUnsupported", "async": "AsyncUnsupported",
    "move": "MoveUnsupported", "ref": "RefUnsupported",
    "dyn": "DynUnsupported", "where": "WhereUnsupported",
    "type": "TypeAliasUnsupported", "static": "StaticUnsupported",
}
BINOPS = ["<<", ">>", "<=", ">=", "==", "!=", "+", "-", "*", "/",
          "%", "&", "^", "|", "<", ">"]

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
        if c == "'": raise Rt2Sa3Error("CharOrLifetimeUnsupported", line)
        if c == "#": raise Rt2Sa3Error("AttributeUnsupported", line)
        m = re.match(r"\d+\.\d+", src[i:])
        if m: raise Rt2Sa3Error("FloatUnsupported", line, m.group(0))
        m = re.match(r"\d[\d_]*", src[i:])
        if m:
            toks.append(("INT", m.group(0).replace("_", ""), line))
            i += m.end(); continue
        m = re.match(r"[A-Za-z_][A-Za-z0-9_]*", src[i:])
        if m:
            toks.append(("ID", m.group(0), line)); i += m.end(); continue
        two = src[i:i+2]
        if two in ("->", "=>", "+=", "-=", "*=", "/=", "%=", "&&",
                   "||", "<<", ">>", "<=", ">=", "==", "!=", "::"):
            toks.append((two, two, line)); i += 2; continue
        if c in "(){}[];,.:=<>+-*/%&^|!?":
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
        self.tmp += 1; return f"__rt_t{self.tmp}"

    # ---------- expressions: returns sa3 expr text, hoisting calls
    # into pre-statements appended to `pre` (list of sa3 lines).
    def expr(self, pre, min_prec=0):
        lhs = self.unary(pre)
        prec = {"|": 1, "^": 2, "&": 3, "==": 4, "!=": 4, "<": 5,
                "<=": 5, ">": 5, ">=": 5, "<<": 6, ">>": 6, "+": 7,
                "-": 7, "*": 8, "/": 8, "%": 8}
        while True:
            t = self.peek()
            if t[0] in ("&&", "||"):
                raise Rt2Sa3Error("ShortCircuitUnsupported", t[2], t[0])
            if t[0] == "?":
                raise Rt2Sa3Error("TryUnsupported", t[2])
            if t[0] == ".":
                raise Rt2Sa3Error("MethodOrFieldUnsupported", t[2])
            if t[0] == "[":
                raise Rt2Sa3Error("IndexUnsupported", t[2])
            if t[0] == "as":
                raise Rt2Sa3Error("CastUnsupported", t[2])
            if t[0] not in prec or prec[t[0]] < min_prec:
                return lhs
            op = self.next()[0]
            rhs = self.expr(pre, prec[op] + 1)
            lhs = f"{lhs} {op} {rhs}" if min_prec == 0 else \
                  f"({lhs} {op} {rhs})"

    def unary(self, pre):
        t = self.peek()
        if t[0] == "-":
            self.next(); return f"(0 - {self.unary(pre)})"
        if t[0] == "!":
            self.next(); return f"({self.unary(pre)} == 0)"
        if t[0] == "&":
            raise Rt2Sa3Error("BorrowUnsupported", t[2])
        if t[0] == "*":
            raise Rt2Sa3Error("DerefUnsupported", t[2])
        if t[0] == "|":
            raise Rt2Sa3Error("ClosureUnsupported", t[2])
        return self.primary(pre)

    def primary(self, pre):
        t = self.next()
        if t[0] == "INT":
            return t[1]
        if t[0] == "(":
            if self.peek()[0] == ")":
                raise Rt2Sa3Error("UnitUnsupported", t[2])
            e = self.expr(pre)
            if self.peek()[0] == ",":
                raise Rt2Sa3Error("TupleUnsupported", t[2])
            self.expect(")")
            return f"({e})"
        if t[0] == "[":
            raise Rt2Sa3Error("ArrayUnsupported", t[2])
        if t[0] == "ID":
            name = t[1]
            if name in ("true", "false"):
                return "1" if name == "true" else "0"
            if name in REJECT_KW:
                raise Rt2Sa3Error(REJECT_KW[name], t[2], name)
            if self.peek()[0] == "!":
                raise Rt2Sa3Error("MacroUnsupported", t[2], name + "!")
            if self.peek()[0] == "::":
                raise Rt2Sa3Error("PathUnsupported", t[2], name + "::")
            if self.peek()[0] == "(":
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
                hoisted = []
                for a in args:
                    if re.fullmatch(r"[A-Za-z_][A-Za-z0-9_]*|\d+", a):
                        hoisted.append(a)
                    else:
                        at = self.fresh()
                        pre.append(f"let {at} = {a}")
                        hoisted.append(at)
                tmp = self.fresh()
                pre.append(f"let {tmp} = call @{name}({', '.join(hoisted)})")
                return tmp
            return name
        raise Rt2Sa3Error("BadExpression", t[2], repr(t[1]))

    # ---------- statements / blocks
    def block(self, indent):
        """Parse { ... }; return list of sa3 lines (indented)."""
        self.expect("{")
        lines = []
        while self.peek()[0] != "}":
            if self.peek()[0] == "EOF":
                raise Rt2Sa3Error("UnterminatedBlock", self.peek()[2])
            lines += self.stmt(indent)
        self.expect("}")
        return lines

    def stmt(self, indent):
        pad = " " * indent
        t = self.peek()
        if t[0] == "ID" and t[1] in REJECT_KW:
            raise Rt2Sa3Error(REJECT_KW[t[1]], t[2], t[1])
        if self.at_kw("let"):
            self.next()
            mut = bool(self.accept("ID", "mut"))
            name = self.expect("ID")
            if name[1] == "mut":
                raise Rt2Sa3Error("BadLet", name[2])
            if self.accept(":"):
                self.ty()
            self.expect("=")
            pre = []
            e = self.expr(pre)
            self.expect(";")
            kw = "let mut" if mut else "let"
            if pre and re.fullmatch(r"__rt_t\d+", e) and \
               pre[-1].startswith(f"let {e} = "):
                pre[-1] = f"{kw} {name[1]} = " + pre[-1][len(e) + 7:]
                return [pad + l for l in pre]
            return [pad + l for l in pre] + [f"{pad}{kw} {name[1]} = {e}"]
        if self.at_kw("const"):
            self.next()
            name = self.expect("ID")
            if self.accept(":"):
                self.ty()
            self.expect("=")
            pre = []
            e = self.expr(pre)
            self.expect(";")
            if pre:
                raise Rt2Sa3Error("ConstCallUnsupported", name[2])
            return [f"{pad}const {name[1]} = {e}"]
        if self.at_kw("return"):
            self.next()
            if self.accept(";"):
                return [f"{pad}return 0"]
            pre = []
            e = self.expr(pre)
            self.expect(";")
            return self.ret_lines(pad, pre, e)
        if self.at_kw("if"):
            return self.if_stmt(indent)
        if self.at_kw("while"):
            self.next()
            pre = []
            cond = self.expr(pre)
            if pre:
                raise Rt2Sa3Error("WhileCondCallUnsupported", t[2])
            body = self.block(indent + 1)
            return [f"{pad}while {cond} {{"] + body + [f"{pad}}}"]
        if self.at_kw("break"):
            self.next(); self.expect(";"); return [f"{pad}break"]
        if self.at_kw("continue"):
            self.next(); self.expect(";"); return [f"{pad}continue"]
        # assignment / compound / expression statement / tail expr
        if t[0] == "ID" and self.peek(1)[0] in ("=", "+=", "-=", "*="):
            name = self.next()[1]
            op = self.next()[0]
            pre = []
            e = self.expr(pre)
            self.expect(";")
            return [pad + l for l in pre] + [f"{pad}{name} {op} {e}"]
        pre = []
        e = self.expr(pre)
        if self.accept(";"):
            return [pad + l for l in pre] + \
                   ([f"{pad}let {self.fresh()} = {e}"] if e.startswith("__rt_t") is False else [])
        # tail expression: only valid as block-final, caller checks }
        if self.peek()[0] != "}":
            raise Rt2Sa3Error("ExpectedSemicolon", self.peek()[2])
        return self.ret_lines(pad, pre, e)

    def ret_lines(self, pad, pre, e):
        lines = [pad + l for l in pre]
        if re.fullmatch(r"[A-Za-z_][A-Za-z0-9_]*|\d+", e):
            lines.append(f"{pad}return {e}")
        else:
            tmp = self.fresh()
            lines.append(f"{pad}let {tmp} = {e}")
            lines.append(f"{pad}return {tmp}")
        return lines

    def if_stmt(self, indent):
        pad = " " * indent
        self.expect("ID")  # if
        pre = []
        cond = self.expr(pre)
        if pre:
            raise Rt2Sa3Error("IfCondCallUnsupported", self.peek()[2])
        body = self.block(indent + 1)
        lines = [f"{pad}if {cond} {{"] + body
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
        t = self.next()
        if t[0] == "&":
            raise Rt2Sa3Error("BorrowUnsupported", t[2])
        if t[0] == "ID" and t[1] in TYPES:
            if self.peek()[0] == "<":
                raise Rt2Sa3Error("GenericUnsupported", t[2])
            return TYPES[t[1]]
        if t[0] == "ID":
            raise Rt2Sa3Error("TypeUnsupported", t[2], t[1])
        raise Rt2Sa3Error("TypeUnsupported", t[2], repr(t[1]))

    def program(self):
        # pass 1: collect fn signatures (arity) by scanning
        toks = self.toks
        for i in range(len(toks) - 2):
            if toks[i][0] == "ID" and toks[i][1] == "fn" and \
               toks[i+1][0] == "ID" and toks[i+2][0] == "(":
                depth, arity, j = 0, 0, i + 2
                while j < len(toks):
                    if toks[j][0] == "(": depth += 1
                    elif toks[j][0] == ")":
                        depth -= 1
                        if depth == 0: break
                    elif toks[j][0] == "," and depth == 1: arity += 1
                    j += 1
                inner = toks[i+3:j]
                self.fns[toks[i+1][1]] = arity + 1 if inner else 0
        while self.peek()[0] != "EOF":
            self.item()
        return "\n".join(self.out) + "\n"

    def item(self):
        t = self.peek()
        if t[0] == "ID" and t[1] in REJECT_KW:
            raise Rt2Sa3Error(REJECT_KW[t[1]], t[2], t[1])
        if not self.at_kw("fn"):
            raise Rt2Sa3Error("ItemUnsupported", t[2], repr(t[1]))
        self.next()
        name = self.expect("ID")[1]
        if self.peek()[0] == "<":
            raise Rt2Sa3Error("GenericUnsupported", self.peek()[2], name)
        self.expect("(")
        params = []
        if self.peek()[0] != ")":
            while True:
                if self.at_kw("mut"):
                    self.next()
                p = self.expect("ID")
                if p[1] == "self":
                    raise Rt2Sa3Error("SelfUnsupported", p[2])
                self.expect(":")
                params.append(f"{p[1]}: {self.ty()}")
                if not self.accept(","): break
                if self.peek()[0] == ")": break
        self.expect(")")
        ret = "i64"
        if self.accept("->"):
            ret = self.ty()
        if name == "main":
            ret = "i32"
        body = self.block(1)
        self.out.append(f"@{name}({', '.join(params)}) -> {ret}:")
        self.out += body
        self.out.append("")

def transpile(src):
    return Parser(lex(src)).program()

if __name__ == "__main__":
    src = open(sys.argv[1]).read() if len(sys.argv) > 1 else sys.stdin.read()
    try:
        sys.stdout.write(transpile(src))
    except Rt2Sa3Error as e:
        print(f"rt2sa3: {e}", file=sys.stderr)
        sys.exit(2)
