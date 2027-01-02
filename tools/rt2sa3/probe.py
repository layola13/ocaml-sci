#!/usr/bin/env python3
"""rt2sa3 probe (batch2, 8 families): .rt -> sa3 -> SA -> sa check/run.

SA_BIN env = sa binary with check/run (exit code of main is the
oracle). Without SA_BIN only transpile+expand is verified and the
mode is printed; run values are then NOT verified. SA3_DIR env or
../sa3 locates the sa3 expander.
"""
import os, subprocess, sys, tempfile
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from rt2sa3 import transpile, Rt2Sa3Error
SA3 = os.environ.get("SA3_DIR") or os.path.join(
    os.path.dirname(os.path.abspath(__file__)), "..", "sa3")
sys.path.insert(0, SA3)
from sa3_expand import expand, Sa2Error
SA = os.environ.get("SA_BIN")
fails = []
count = 0

def run_case(name, src, expect):
    global count; count += 1
    try:
        sa3 = transpile(src); out = expand(sa3)
    except (Rt2Sa3Error, Sa2Error) as e:
        fails.append(name); print("FAIL", name, e); return
    if not SA:
        print("PASS(expand-only)", name); return
    with tempfile.NamedTemporaryFile("w", suffix=".sa", delete=False) as f:
        f.write(out); path = f.name
    c = subprocess.run([SA, "check", path], capture_output=True, text=True)
    r = subprocess.run([SA, "run", path], capture_output=True, text=True)
    ok = c.returncode == 0 and r.returncode == expect
    print(("PASS" if ok else "FAIL"), name, "check", c.returncode,
          "run", r.returncode, "expect", expect)
    if not ok:
        fails.append(name); print(sa3); print(out)
        print(c.stdout, c.stderr)

def reject_case(name, src, err):
    global count; count += 1
    try:
        transpile(src); fails.append(name); print("FAIL", name, "no error")
    except Rt2Sa3Error as e:
        ok = e.name == err
        print(("PASS" if ok else "FAIL"), name, e)
        if not ok: fails.append(name)

def immut_case(name, src):
    global count; count += 1
    try:
        expand(transpile(src)); fails.append(name)
        print("FAIL", name, "no error")
    except Sa2Error as e:
        ok = e.name == "ImmutableAssign"
        print(("PASS" if ok else "FAIL"), name, e)
        if not ok: fails.append(name)

# batch1 scalar core regression
run_case("arith", "fn main() -> i32 { let x = 2 + 3 * 4 - 6 / 3; return x; }", 12)
run_case("let-mut-loop", "fn main() -> i32 { let mut i = 0; let mut s = 0; while i < 5 { s += i; i += 1; } return s; }", 10)
run_case("recursion", "fn fib(n: i64) -> i64 { if n < 2 { return n; } return fib(n - 1) + fib(n - 2); } fn main() -> i32 { return fib(10); }", 55)
run_case("shadow", "fn main() -> i32 { let x = 40; let x = x + 2; return x; }", 42)
run_case("bitwise-prec", "fn main() -> i32 { let a = 6; if a & 3 == 2 { return 42; } return 0; }", 42)
immut_case("immut-reassign", "fn main() -> i32 { let x = 1; x = 2; return x; }")
# fam1 short-circuit
run_case("sc-and", "fn main() -> i32 { let x = 1; if x > 0 && x < 2 { return 42; } return 0; }", 42)
run_case("sc-div-guard", "fn main() -> i32 { let x = 0; if x != 0 && 10 / x > 1 { return 1; } return 42; }", 42)
run_case("sc-while-cond", "fn main() -> i32 { let mut i = 0; while i < 3 && i >= 0 { i += 1; } return i + 39; }", 42)
run_case("sc-nested", "fn main() -> i32 { if (1 < 2 && 2 < 3) || 1 > 2 { return 42; } return 0; }", 42)
reject_case("const-sc", "fn main() -> i32 { const K: bool = true && false; return 0; }", "ConstShortCircuitUnsupported")
# fam2 struct
run_case("struct-lit-read", "struct P { x: i64, y: i64 } fn main() -> i32 { let p = P { x: 40, y: 2 }; return p.x + p.y; }", 42)
run_case("struct-shorthand", "struct P { x: i64, y: i64 } fn main() -> i32 { let x = 40; let y = 2; let p = P { y, x }; return p.x + p.y; }", 42)
run_case("struct-field-write", "struct P { x: i64, y: i64 } fn main() -> i32 { let mut p = P { x: 1, y: 2 }; p.x = 40; p.y += 0; return p.x + p.y; }", 42)
run_case("struct-reassign-lit", "struct P { x: i64, y: i64 } fn main() -> i32 { let mut p = P { x: 1, y: 1 }; p = P { x: 40, y: 2 }; return p.x + p.y; }", 42)
run_case("struct-shadow", "struct P { x: i64, y: i64 } fn main() -> i32 { let p = P { x: 1, y: 2 }; let mut p = P { x: 40, y: 2 }; p.x += 0; return p.x + p.y; }", 42)
run_case("struct-field-cond", "struct P { x: i64 } fn main() -> i32 { let mut p = P { x: 0 }; while p.x < 5 { p.x += 1; } return p.x + 37; }", 42)
immut_case("struct-immut-write", "struct P { x: i64 } fn main() -> i32 { let p = P { x: 1 }; p.x = 2; return p.x; }")
reject_case("struct-unknown-field", "struct P { x: i64 } fn main() -> i32 { let p = P { x: 1, z: 2 }; return p.x; }", "StructUnknownField")
reject_case("struct-missing-field", "struct P { x: i64, y: i64 } fn main() -> i32 { let p = P { x: 1 }; return p.x; }", "StructMissingField")
run_case("struct-param", "struct P { x: i64 } fn f(p: P) -> i64 { return p.x + 2; } fn main() -> i32 { return f(P { x: 40 }); }", 42)
# fam3 enum
run_case("enum-qualified", "enum Color { Red, Green = 40, Blue } fn main() -> i32 { let c = Color::Green; return c + 2; }", 42)
run_case("enum-bare-compare", "enum Color { Red, Green = 5, Blue } fn main() -> i32 { if Green == 5 { return 42; } return 0; }", 42)
run_case("enum-param", "enum Color { Red, Green = 40 } fn f(c: Color) -> i64 { return c + 2; } fn main() -> i32 { return f(Color::Green); }", 42)
run_case("enum-shadow-variant", "enum Color { Red, Green = 5 } fn main() -> i32 { let Green = 42; return Green; }", 42)
run_case("enum-payload", "enum E { A(i64), B } fn main() -> i32 { let e = E::A(42); let y = match e { E::A(v) => v, E::B => 0 }; return y; }", 42)
reject_case("enum-unknown-variant", "enum E { A, B } fn main() -> i32 { return E::Z; }", "EnumVariantUnknown")
# fam4 match
run_case("match-stmt", "fn main() -> i32 { let x = 2; let mut r = 0; match x { 1 => { r = 10; } 2 => { r = 42; } _ => { r = 30; } } return r; }", 42)
run_case("match-expr", "fn main() -> i32 { let x = 3; let y = match x { 1 => 10, 2 => 20, _ => 42 }; return y; }", 42)
run_case("match-binding", "fn main() -> i32 { let y = match 40 { v => v + 2 }; return y; }", 42)
run_case("match-or-negative", "fn main() -> i32 { let y = match -1 { -1 | 1 => 42, _ => 0 }; return y; }", 42)
run_case("match-bool-exhaustive", "fn main() -> i32 { let y = match true { true => 42, false => 0 }; return y; }", 42)
run_case("match-const-pattern", "fn main() -> i32 { const RED: i64 = 5; let y = match 5 { RED => 42, _ => 0 }; return y; }", 42)
run_case("match-enum-exhaustive", "enum C { R, G = 40, B } fn main() -> i32 { let c = C::G; let y = match c { C::R => 1, C::G => 42, C::B => 3 }; return y; }", 42)
run_case("match-break-loop", "fn main() -> i32 { let mut s = 0; for i in 0..10 { match i { 3 => break, _ => s += i, } } return s + 39; }", 42)
reject_case("match-guard", "fn main() -> i32 { let y = match 1 { x if x > 0 => 1, _ => 0 }; return y; }", "MatchGuardUnsupported")
reject_case("match-payload", "fn main() -> i32 { let y = match 1 { Some(v) => v, _ => 0 }; return y; }", "MatchPayloadUnsupported")
reject_case("match-nonexhaustive", "fn main() -> i32 { let y = match 1 { 1 => 42 }; return y; }", "MatchNonExhaustiveUnsupported")
# fam5 borrow/deref rejects
reject_case("borrow-param", "fn f(x: &i64) -> i64 { return 1; }", "BorrowUnsupported")
reject_case("borrow-let", "fn main() -> i32 { let x = 1; let r = &x; return x; }", "BorrowUnsupported")
reject_case("borrow-mut-self", "fn f(&mut self) -> i64 { return 1; } fn main() -> i32 { return 0; }", "BorrowUnsupported")
reject_case("deref", "fn main() -> i32 { let p = 1; return *p; }", "DerefUnsupported")
reject_case("ref-pattern", "fn main() -> i32 { let ref r = 1; return 0; }", "RefUnsupported")
reject_case("bare-self", "fn main() -> i32 { return self; }", "SelfUnsupported")
# fam6 generic rejects
# batch3: generic scalar fn now monomorphised (see below)
reject_case("generic-call-silent", "fn id(x: i64) -> i64 { return x; } fn main() -> i32 { return id<i64>(42); }", "GenericUnsupported")
reject_case("turbofish", "fn id(x: i64) -> i64 { return x; } fn main() -> i32 { return id::<i64>(42); }", "TurbofishUnsupported")
reject_case("generic-struct", "struct S<T> { x: i64 } fn main() -> i32 { return 0; }", "StructGenericUnsupported")
reject_case("generic-type-annot", "fn main() -> i32 { let v: Vec<i64> = 1; return 0; }", "GenericUnsupported")
reject_case("const-generic", "fn f<const N: usize>() -> i64 { return 1; }", "ConstGenericUnsupported")
run_case("compare-shift-ok", "fn main() -> i32 { let a = 1; let b = 3; if a < b && (a << 5) > 2 { return 42; } return 0; }", 42)
# fam7 loop/for
run_case("loop-break", "fn main() -> i32 { let mut i = 0; loop { i += 1; if i == 42 { break; } } return i; }", 42)
run_case("loop-break-value", "fn main() -> i32 { let y = loop { break 42; }; return y; }", 42)
run_case("for-sum", "fn main() -> i32 { let mut s = 0; for i in 0..10 { s += i; } return s - 3; }", 42)
run_case("for-inclusive-continue", "fn main() -> i32 { let mut s = 0; for i in 0..=6 { if i == 3 { continue; } s += i; } return s + 24; }", 42)
run_case("for-nested-same-name", "fn main() -> i32 { let mut s = 0; for i in 0..3 { for i in 0..3 { s += 1; } s += i; } return s + 30; }", 42)
run_case("for-shadow-outer", "fn main() -> i32 { let i = 40; let mut s = 0; for i in 0..2 { s += i; } return i + s + 1; }", 42)
reject_case("for-iterator", "fn main() -> i32 { for x in xs { } return 0; }", "ForIteratorUnsupported")
reject_case("for-var-immut", "fn main() -> i32 { for i in 0..3 { i = 1; } return 0; }", "ForVarImmutableAssign")
reject_case("for-var-out-of-scope", "fn main() -> i32 { for i in 0..3 { } return i; }", "ForVarOutOfScope")
# fam8 cast/compound/if-expr
run_case("cast-identity-bool", "fn main() -> i32 { let a = 42 as i64; let b = 5 as bool; return a + b - 1; }", 42)
run_case("cast-u8-trunc", "fn main() -> i32 { let a = 300 as u8; return a - 2; }", 42)
run_case("cast-i8-sign", "fn main() -> i32 { let a = 200 as i8; return a + 98; }", 42)
run_case("cast-precedence", "fn main() -> i32 { let a = 300 as u8 + 1; let b = 2 * 131 as u8 - 262; return a + b - 3; }", 42)
run_case("compound-expand", "fn main() -> i32 { let mut x = 84; x /= 2; x <<= 1; x &= 255; return x - 42; }", 42)
run_case("if-expr", "fn main() -> i32 { let y = if 1 < 2 { 42 } else { 0 }; return y; }", 42)
run_case("if-expr-else-if", "fn main() -> i32 { let y = if 1 > 2 { 1 } else if 2 > 1 { 42 } else { 0 }; return y; }", 42)
immut_case("compound-immut", "fn main() -> i32 { let x = 84; x /= 2; return x; }")
reject_case("cast-float", "fn main() -> i32 { let y = 1 as f64; return 0; }", "CastFloatUnsupported")
# cross-family
run_case("cross-struct-match-sc", "struct P { x: i64, y: i64 } fn main() -> i32 { let p = P { x: 2, y: 40 }; if p.x > 0 && p.x < 10 { let y = match p.x { 2 => p.y, _ => 0 }; return y + 2; } return 0; }", 42)
run_case("cross-loop-match-break-value", "fn main() -> i32 { let y = loop { match 1 { 1 => break 42, _ => break 0, } }; return y; }", 42)
run_case("cross-enum-struct-field", "enum C { R, G = 40 } struct P { c: C, y: i64 } fn main() -> i32 { let p = P { c: C::G, y: 2 }; return p.c + p.y; }", 42)
run_case("cross-while-match-cond", "fn main() -> i32 { let mut i = 0; while match i { 3 => false, _ => true } { i += 1; } return i + 39; }", 42)

# batch3 fam1 surface: pub/type/use/allow/top const
run_case("b3-surface", "pub type Word = i64; pub const K: Word = 5; pub struct P { pub x: Word, pub y: i64 } use crate::P; #[allow(dead_code)] pub fn main() -> i32 { let p = P { x: 30, y: 7 }; return p.x + p.y + K; }", 42)
reject_case("b3-use-unknown", "use std::collections::HashMap; fn main() -> i32 { return 0; }", "UseUnsupported")
reject_case("b3-derive", "#[derive(Debug)] struct P { x: i64 } fn main() -> i32 { return 0; }", "AttributeUnsupported")
reject_case("b3-alias-generic", "type V = Vec<i64>; fn main() -> i32 { return 0; }", "TypeAliasUnsupported")
# batch3 fam2 char/byte/numeric literals
run_case("b3-char-byte", r"fn main() -> i32 { let a = 'A'; let b = b'\n'; let c = '\x41'; return a - c + b + 32; }", 42)
run_case("b3-numeric-lit", "fn main() -> i32 { let a = 0x10; let b = 0b1010; let c = 1_000u64; let d = 5i32; return a + b + d + 11 + (c - 1000); }", 42)
reject_case("b3-lifetime", "fn f(x: &'a i64) -> i64 { return 1; } fn main() -> i32 { return 0; }", "CharOrLifetimeUnsupported")
# batch3 fam3 tuple
run_case("b3-tuple", "fn main() -> i32 { let mut t = (30, 5); t.0 += 2; let (a, mut b) = t; b += 5; return a + b; }", 42)
run_case("b3-tuple-copy-annot", "fn main() -> i32 { let t: (i64, i64) = (20, 22); let u = t; return u.0 + u.1; }", 42)
reject_case("b3-tuple-immut", "fn main() -> i32 { let t = (1, 2); t.0 = 3; return t.0; }", "ImmutableAssign")
reject_case("b3-tuple-oob", "fn main() -> i32 { let t = (1, 2); return t.2; }", "TupleIndexOutOfBounds")
reject_case("b3-tuple-param", "fn f(t: (i64, i64)) -> i64 { return t.0; } fn main() -> i32 { return 0; }", "TupleParamUnsupported")
# batch3 fam4 array + for-in
run_case("b3-array", "fn main() -> i32 { let mut a = [10, 20, 5]; let mut i = 2; a[i] += 7; a[0] += 0; return a[0] + a[1] + a[i] + a.len() - 3; }", 42)
run_case("b3-array-for", "fn main() -> i32 { let a = [1, 2, 3, 4]; let mut s = 0; for x in a { if x == 3 { continue; } s += x; } for y in [10, 20] { s += y; } return s + 5; }", 42)
run_case("b3-array-destructure", "fn main() -> i32 { let a: [i64; 3] = [10, 12, 20]; let [x, y, z] = a; return x + y + z; }", 42)
reject_case("b3-array-immut", "fn main() -> i32 { let a = [1, 2]; a[0] = 3; return a[0]; }", "ImmutableAssign")
reject_case("b3-array-oob-const", "fn main() -> i32 { let a = [1, 2]; return a[5]; }", "ArrayIndexOutOfBounds")
reject_case("b3-array-repeat", "fn main() -> i32 { let a = [0; 4]; return a[0]; }", "ArrayRepeatUnsupported")
run_case("b3-array-oob-var-trap", "fn main() -> i32 { let a = [1, 2]; let mut i = 5; return a[i]; }", 228)
# batch3 fam5 impl methods
run_case("b3-impl", "struct P { x: i64, y: i64 } impl P { fn sum(&self) -> i64 { return self.x + self.y; } fn bump(mut self, d: i64) -> i64 { self.x += d; return self.x; } fn make(v: i64) -> i64 { return v * 2; } } fn main() -> i32 { let p = P { x: 10, y: 5 }; return p.sum() + p.bump(2) + P::make(7) + 1; }", 42)
reject_case("b3-impl-refmut", "struct P { x: i64 } impl P { fn f(&mut self) -> i64 { self.x += 1; return self.x; } } fn main() -> i32 { return 0; }", "BorrowUnsupported")
reject_case("b3-impl-ref-write", "struct P { x: i64 } impl P { fn f(&self) -> i64 { self.x = 1; return self.x; } } fn main() -> i32 { return 0; }", "SelfMutateUnsupported")
reject_case("b3-method-unknown", "struct P { x: i64 } fn main() -> i32 { let p = P { x: 1 }; return p.nope(); }", "MethodUnsupported")
# batch3 fam6 generic monomorphisation
run_case("b3-generic", "fn id<T>(x: T) -> T { return x; } fn add<T>(a: T, b: T) -> T { return a + b; } fn main() -> i32 { return id(10) + id::<i64>(12) + add(9, 11); }", 42)
run_case("b3-generic-unused-body-checked", "fn id<T>(x: T) -> T { return x + 1; } fn main() -> i32 { return 42; }", 42)
reject_case("b3-generic-bound", "fn f<T: Clone>(x: T) -> T { return x; } fn main() -> i32 { return 0; }", "GenericBoundUnsupported")
reject_case("b3-generic-turbofish-arity", "fn id<T>(x: T) -> T { return x; } fn main() -> i32 { return id::<i64, i64>(1); }", "GenericArity")
# batch3 cross
run_case("b3-cross", "pub struct P { x: i64 } impl P { fn get(&self) -> i64 { return self.x; } } fn pick<T>(a: T, b: T) -> T { return a; } fn main() -> i32 { let p = P { x: 20 }; let t = (p.get(), 22); let a = [t.0, t.1]; let mut s = 0; for v in a { s += v; } return pick(s, 0); }", 42)


# batch4 fam1 enum payload
run_case("b4-enum-payload-multi", "enum E { A(i64, i64), B, C(i64) } fn main() -> i32 { let e = E::A(30, 10); let y = match e { E::A(a, b) => a + b, E::B => 0, E::C(v) => v }; return y + 2; }", 42)
run_case("b4-enum-payload-struct-var", "enum E { A { x: i64, y: i64 }, B } fn main() -> i32 { let e = E::A { y: 2, x: 40 }; let r = match e { E::A { x, y } => x + y, E::B => 0 }; return r; }", 42)
run_case("b4-enum-payload-bare", "enum E { A(i64), B } fn main() -> i32 { let mut e = B; e = A(42); let y = match e { A(v) => v, B => 0 }; return y; }", 42)
run_case("b4-enum-payload-param", "enum E { A(i64), B } fn f(e: E) -> i64 { let y = match e { E::A(v) => v + 2, E::B => 0 }; return y; } fn main() -> i32 { return f(E::A(40)); }", 42)
run_case("b4-enum-payload-copy-bind", "enum E { A(i64), B } fn main() -> i32 { let e = E::A(40); let g = e; let y = match g { whole => match whole { E::A(v) => v + 2, E::B => 0 } }; return y; }", 42)
run_case("b4-enum-payload-ctor-scrut", "enum E { A(i64), B } fn main() -> i32 { let y = match E::A(42) { E::A(v) => v, E::B => 0 }; return y; }", 42)
reject_case("b4-enum-payload-arity", "enum E { A(i64, i64), B } fn main() -> i32 { let e = E::A(1); return 0; }", "EnumPayloadArity")
reject_case("b4-enum-payload-return", "enum E { A(i64), B } fn f() -> E { return E::A(1); } fn main() -> i32 { return 0; }", "PayloadReturnUnsupported")
reject_case("b4-enum-payload-nonexhaustive", "enum E { A(i64), B } fn main() -> i32 { let e = E::B; let y = match e { E::A(v) => v }; return y; }", "MatchNonExhaustiveUnsupported")
reject_case("b4-enum-payload-immut-assign", "enum E { A(i64), B } fn main() -> i32 { let e = E::B; e = E::A(1); return 0; }", "ImmutableAssign")
# batch4 fam2 struct param / copy
run_case("b4-struct-param-mut-local", "struct P { x: i64, y: i64 } fn f(mut p: P) -> i64 { p.x += 2; return p.x + p.y; } fn main() -> i32 { let p = P { x: 38, y: 2 }; let r = f(p); return r + p.x - 38; }", 42)
run_case("b4-struct-copy", "struct P { x: i64, y: i64 } fn main() -> i32 { let mut p = P { x: 40, y: 2 }; let mut q = p; q.x = 0; return p.x + p.y + q.y - 2; }", 42)
run_case("b4-struct-param-two", "struct P { x: i64 } fn f(a: P, b: P, k: i64) -> i64 { return a.x + b.x + k; } fn main() -> i32 { return f(P { x: 20 }, P { x: 20 }, 2); }", 42)
run_case("b4-struct-arg-expr", "struct P { x: i64 } fn f(p: P) -> i64 { return p.x; } fn main() -> i32 { let p = P { x: 42 }; return f((p)); }", 42)
reject_case("b4-struct-param-type-mismatch", "struct P { x: i64 } struct Q { x: i64 } fn f(p: P) -> i64 { return p.x; } fn main() -> i32 { let q = Q { x: 1 }; return f(q); }", "StructTypeMismatch")
reject_case("b4-struct-return-still", "struct P { x: i64 } fn f() -> P { return P { x: 1 }; } fn main() -> i32 { return 0; }", "StructReturnUnsupported")
# batch4 fam3 Option/Result
run_case("b4-option-match", "fn main() -> i32 { let o: Option<i64> = Some(40); let y = match o { Some(v) => v + 2, None => 0 }; return y; }", 42)
run_case("b4-option-none", "fn main() -> i32 { let o: Option<i64> = None; return o.unwrap_or(42) + o.is_none() - 1; }", 42)
run_case("b4-result-methods", "fn main() -> i32 { let r: Result<i64, i64> = Ok(40); return r.unwrap() + r.is_ok() + r.is_err() + 1; }", 42)
run_case("b4-result-err-match", "fn main() -> i32 { let r: Result<i64, i64> = Err(40); let y = match r { Ok(v) => v, Err(e) => e + 2 }; return y; }", 42)
run_case("b4-option-param", "fn f(o: Option<i64>) -> i64 { return o.unwrap_or(0) + 2; } fn main() -> i32 { return f(Some(40)) + f(None) - 2; }", 42)
run_case("b4-option-unwrap-trap", "fn main() -> i32 { let o: Option<i64> = None; return o.unwrap(); }", 228)
reject_case("b4-option-return", "fn f() -> Option<i64> { return Some(1); } fn main() -> i32 { return 0; }", "PayloadReturnUnsupported")
reject_case("b4-try-still", "fn main() -> i32 { let o: Option<i64> = Some(1); let v = o?; return v; }", "TryUnsupported")
reject_case("b4-option-type-mismatch", "fn main() -> i32 { let o: Option<i64> = Ok(1); return 0; }", "PayloadTypeMismatch")
# batch4 fam4 closure
run_case("b4-closure-basic", "fn main() -> i32 { let f = |x| x + 2; return f(40); }", 42)
run_case("b4-closure-capture", "fn main() -> i32 { let a = 40; let f = |x: i64| -> i64 { return x + a; }; return f(2); }", 42)
run_case("b4-closure-capture-copy", "fn main() -> i32 { let mut a = 40; let f = |x| x + a; a = 0; return f(2); }", 42)
run_case("b4-closure-noargs-block", "fn main() -> i32 { let a = 20; let f = || { let b = a + 20; return b + 2; }; return f(); }", 42)
run_case("b4-closure-param-fn", "fn apply(f: fn(i64) -> i64, x: i64) -> i64 { return f(x); } fn main() -> i32 { let a = 40; let g = |v| v + a; return apply(g, 2); }", 42)
run_case("b4-closure-param-literal", "fn apply(f: impl Fn(i64) -> i64, x: i64) -> i64 { return f(x) + 1; } fn main() -> i32 { return apply(|v| v + 1, 40); }", 42)
run_case("b4-closure-nested", "fn main() -> i32 { let a = 10; let f = |x| { let g = |y| y + a + x; return g(2); }; return f(30); }", 42)
run_case("b4-closure-struct-param", "struct P { x: i64 } fn main() -> i32 { let f = |p: P| p.x + 2; return f(P { x: 40 }); }", 42)
run_case("b4-closure-two-calls", "fn twice(f: fn(i64) -> i64, x: i64) -> i64 { return f(f(x)); } fn main() -> i32 { return twice(|v| v + 1, 40); }", 42)
reject_case("b4-closure-capture-mutate", "fn main() -> i32 { let mut a = 1; let f = |x| { a = x; return a; }; return f(42); }", "ClosureCaptureMutateUnsupported")
reject_case("b4-closure-capture-struct", "struct P { x: i64 } fn main() -> i32 { let p = P { x: 40 }; let f = |v| v + p.x; return f(2); }", "ClosureCaptureUnsupported")
reject_case("b4-closure-return", "fn f() -> i64 { return |x| x; } fn main() -> i32 { return 0; }", "ClosureReturnUnsupported")
reject_case("b4-closure-value", "fn main() -> i32 { let f = |x| x + 1; let g = f; return g(41); }", "ClosureValueUnsupported")
# batch4 cross
run_case("b4-cross", "struct P { x: i64 } enum E { A(i64), B } fn apply(f: fn(i64) -> i64, x: i64) -> i64 { return f(x); } fn get(p: P, o: Option<i64>) -> i64 { return p.x + o.unwrap_or(0); } fn main() -> i32 { let e = E::A(10); let base = match e { E::A(v) => v, E::B => 0 }; return apply(|v| v + base, get(P { x: 20 }, Some(10))) + 2; }", 42)


run_case("b4-closure-loop-capture", "fn main() -> i32 { let mut s = 0; for i in 0..3 { let f = |x| x + i; s += f(10); } return s + 9; }", 42)
run_case("b4-closure-fn-recursive", "fn apply_n(f: fn(i64) -> i64, x: i64, n: i64) -> i64 { if n == 0 { return x; } return apply_n(f, f(x), n - 1); } fn main() -> i32 { return apply_n(|v| v + 1, 40, 2); }", 42)
run_case("b4-option-param-mut", "fn f(mut o: Option<i64>) -> i64 { o = Some(42); return o.unwrap(); } fn main() -> i32 { return f(None); }", 42)
run_case("b4-struct-param-onward", "struct P { x: i64 } impl P { fn get(&self) -> i64 { return self.x; } } fn g(p: P) -> i64 { return p.get() + 2; } fn f(p: P) -> i64 { return g(p); } fn main() -> i32 { return f(P { x: 40 }); }", 42)
run_case("b4-generic-struct-param", "struct P { x: i64 } fn id<T>(v: T) -> T { return v; } fn f(p: P) -> i64 { return id(p.x) + 2; } fn main() -> i32 { return f(P { x: 40 }); }", 42)
run_case("b4-option-qualified", "fn main() -> i32 { let o: Option<i64> = Option::Some(40); let y = match o { Option::Some(v) => v + 2, Option::None => 0 }; return y; }", 42)
run_case("b4-payload-alias", "enum E { A(i64), B } type Maybe = E; fn f(e: Maybe) -> i64 { let y = match e { E::A(v) => v + 2, E::B => 0 }; return y; } fn main() -> i32 { let e: Maybe = E::A(40); return f(e); }", 42)
reject_case("b4-closure-two-params-fn", "fn f(g: fn(i64) -> i64, h: fn(i64) -> i64) -> i64 { return g(1) + h(1); } fn main() -> i32 { return f(|v| v, |v| v); }", "ClosureParamUnsupported")
reject_case("b4-struct-payload-field", "enum E { A(i64), B } struct P { e: E } fn main() -> i32 { return 0; }", "StructNestedFieldUnsupported")
reject_case("b4-match-payload-or-bind", "fn main() -> i32 { let o: Option<i64> = Some(1); let y = match o { Some(v) | None => 1 }; return y; }", "MatchOrBindingUnsupported")

print(f"cases {count}  SA_BIN={'set' if SA else 'unset (expand-only)'}")
print("FAILS:", fails if fails else "none")
sys.exit(1 if fails else 0)
