#!/usr/bin/env python3
"""rt2sa3 probe: .rt -> sa3 -> SA (tools/sa3 expander) -> sa check/run.
SA_BIN env = sa binary with check/run. SA3_DIR env or ../sa3.
Exit code of main is the oracle value."""
import os, subprocess, sys, tempfile
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from rt2sa3 import transpile, Rt2Sa3Error
SA3 = os.environ.get("SA3_DIR") or os.path.join(
    os.path.dirname(os.path.abspath(__file__)), "..", "sa3")
sys.path.insert(0, SA3)
from sa3_expand import expand, Sa2Error
SA = os.environ["SA_BIN"]
fails = []

def run_case(name, src, expect):
    try:
        sa3 = transpile(src)
        out = expand(sa3)
    except (Rt2Sa3Error, Sa2Error) as e:
        fails.append(name); print("FAIL", name, e); return
    with tempfile.NamedTemporaryFile("w", suffix=".sa", delete=False) as f:
        f.write(out); path = f.name
    c = subprocess.run([SA, "check", path], capture_output=True, text=True)
    r = subprocess.run([SA, "run", path], capture_output=True, text=True)
    ok = c.returncode == 0 and r.returncode == expect
    print(("PASS" if ok else "FAIL"), name, "check", c.returncode,
          "run", r.returncode, "expect", expect)
    if not ok:
        fails.append(name); print(sa3); print(out); print(c.stdout, c.stderr)

def reject_case(name, src, err):
    try:
        transpile(src); fails.append(name); print("FAIL", name, "no error")
    except Rt2Sa3Error as e:
        ok = e.name == err
        print(("PASS" if ok else "FAIL"), name, e)
        if not ok: fails.append(name)

run_case("arith", "fn main() -> i32 { let x = 2 + 3 * 4 - 6 / 3; return x; }", 12)
run_case("let-mut-loop", """fn main() -> i32 {
    let mut i = 0; let mut sum = 0;
    while i < 5 { sum += i; i += 1; }
    return sum; }""", 10)
run_case("fn-call", """fn add2(a: i64, b: i64) -> i64 { return a + b; }
fn main() -> i32 { let x = add2(40, 2); return x; }""", 42)
run_case("recursion", """fn fib(n: i64) -> i64 {
    if n < 2 { return n; }
    return fib(n - 1) + fib(n - 2); }
fn main() -> i32 { return fib(10); }""", 55)
run_case("if-else-chain", """fn grade(n: i64) -> i64 {
    if n >= 90 { return 1; } else if n >= 60 { return 2; }
    else { return 3; } }
fn main() -> i32 { return grade(75); }""", 2)
run_case("shadow", """fn main() -> i32 {
    let x = 40; let x = x + 2; return x; }""", 42)
run_case("const-tail", """fn main() -> i32 {
    const K: i64 = 40; let x = K + 2; x }""", 42)
run_case("break-continue", """fn main() -> i32 {
    let mut i = 0; let mut s = 0;
    while i < 10 { i += 1; if i == 3 { continue; }
        if i == 6 { break; } s += i; }
    return s; }""", 12)

reject_case("borrow", "fn f(x: &i64) -> i64 { return 1; }", "BorrowUnsupported")
reject_case("struct", "struct P { x: i64 }", "StructUnsupported")
reject_case("match", "fn main() -> i32 { match 1 { _ => 1 } }", "MatchUnsupported")
reject_case("macro", "fn main() -> i32 { foo!(); return 0; }",
            "MacroUnsupported")
reject_case("short-circuit",
            "fn main() -> i32 { let x = 1; if x > 0 && x < 2 { return 1; } return 0; }",
            "ShortCircuitUnsupported")
reject_case("generic", "fn id<T>(x: T) -> T { return x; }",
            "GenericUnsupported")

# immutable reassign must be caught by sa3 layer, not silently pass
try:
    expand(transpile("fn main() -> i32 { let x = 1; x = 2; return x; }"))
    fails.append("immut"); print("FAIL immut no error")
except Sa2Error as e:
    ok = e.name == "ImmutableAssign"
    print(("PASS" if ok else "FAIL"), "immut-reassign", e)
    if not ok: fails.append("immut")

print("FAILS:", fails if fails else "none")
sys.exit(1 if fails else 0)
