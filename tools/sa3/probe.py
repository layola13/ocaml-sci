#!/usr/bin/env python3
import subprocess, os, sys, tempfile
sys.path.insert(0, os.path.dirname(__file__))
from sa3_expand import expand, Sa2Error
SA = os.environ.get("SA_BIN") or os.path.expanduser("~/workspace/bear-ocaml/sart-next15-push-20270102/merged-canonical/bin/sa-cold")
fails = []
def run_case(name, src, expect_rc):
    try: out = expand(src)
    except Sa2Error as e:
        fails.append(f"{name}: expand error {e}"); print("FAIL", name, e); return
    with tempfile.NamedTemporaryFile("w", suffix=".sa", delete=False) as f:
        f.write(out); path = f.name
    c = subprocess.run([SA, "check", path], capture_output=True, text=True)
    r = subprocess.run([SA, "run", path], capture_output=True, text=True)
    ok = c.returncode == 0 and r.returncode == expect_rc
    print(("PASS" if ok else "FAIL"), name, "check", c.returncode, "run", r.returncode, "expect", expect_rc)
    if not ok:
        fails.append(name); print(out); print(c.stdout, c.stderr, r.stdout, r.stderr)
def err_case(name, src, err):
    try:
        expand(src); fails.append(name); print("FAIL", name, "no error")
    except Sa2Error as e:
        ok = e.name == err
        print(("PASS" if ok else "FAIL"), name, e)
        if not ok: fails.append(name)

run_case("if-else", "@main() -> i32:\nL_ENTRY:\n x = add 2, 3\n cond = slt x, 6\n if cond {\n return 11\n } else {\n return 22\n }\n", 11)
run_case("expr-cond-while", """@main() -> i32:
 i_slot = stack_alloc 8
 sum_slot = stack_alloc 8
 store i_slot+0, 0 as i64
 store sum_slot+0, 0 as i64
 i = load i_slot+0 as i64
 while i < 3 {
  sum = load sum_slot+0 as i64
  square = i * i
  sum_next = sum + square
  store sum_slot+0, sum_next as i64
  i_next = i + 1
  store i_slot+0, i_next as i64
  i = load i_slot+0 as i64
 }
 sum = load sum_slot+0 as i64
 return sum
""", 5)
run_case("auto-release", "@main() -> i32:\n p = alloc 8\n store p+0, 7 as i64\n v = load p+0 as i64\n return v\n", 7)
run_case("expr-prec", "@main() -> i32:\n x = 2 + 3 * 4 - 6 / 3\n return x\n", 12)
run_case("compound", "@main() -> i32:\n x = 2\n x += 3 * 4\n x -= 2\n x *= 2\n return x\n", 24)
run_case("bitops", "@main() -> i32:\n a = 12\n b = 10\n c = 3\n d = 1\n x = a & b ^ c | d\n return x\n", 11)
run_case("unsigned", "@main() -> i32:\n a = 17\n b = 5\n x = a u/ b\n y = a u% b\n t0 = add x, y\n return t0\n", 5)
run_case("ternary", "@main() -> i32:\n a = add 0, 3\n b = add 0, 7\n x = a < b ? a : b\n return x\n", 3)
run_case("struct-dot", """struct P { x: i64, y: i64 }
@main() -> i32:
 let p = P { x: 3, y: 4 }
 a = p.x
 b = p.y
 s = a + b
 return s
""", 7)
run_case("buf", """@main() -> i32:
 buf data i64 5
 data[2] = 9
 v = data[2]
 w = data[0]
 s = v + w
 return s
""", 9)
run_case("call-syntax-entry", """fib(n: i64) -> i64:
 if n < 2 {
  return n
 } else {
  n1 = n - 1
  a = fib(n1)
  n2 = n - 2
  b = fib(n2)
  s = a + b
  return s
 }
main() -> i32:
 r = fib(10)
 return r
""", 55)
run_case("sa-block", """@main() -> i32:
 @sa:
  x = add 20, 22
 return x
""", 42)
run_case("break-continue", """@main() -> i32:
 i_slot = stack_alloc 8
 store i_slot+0, 0 as i64
 i = load i_slot+0 as i64
 while i < 10 {
  i_next = i + 1
  store i_slot+0, i_next as i64
  i = load i_slot+0 as i64
  if i == 3 {
   break
  }
 }
 return i
""", 3)
run_case("let-const", "@main() -> i32:\n const K = 40\n let x = K + 2\n return x\n", 42)
# string: needs slice layout symbols; check expansion shape only if check fails w/o import
try:
    out = expand('@main() -> i32:\n let s = "abcd"\n n = s.len\n return n\n')
    print("string expansion:\n", out)
except Sa2Error as e:
    fails.append("string"); print("FAIL string", e)
# vec expansion shape
try:
    out = expand("vec V i64\n@main() -> i32:\n v = V.new()\n v = v.push(7)\n n = v.len()\n return n\n")
    print("vec expansion:\n", out)
    assert "sa_vec_push(^v, 7, 4)" in out
except Exception as e:
    fails.append("vec"); print("FAIL vec", e)

err_case("reserved", "@main() -> i32:\n __sa2_x = 1\n return 0\n", "ReservedPrefix")
err_case("float", "@main() -> i32:\n x = 1.5\n return x\n", "FloatOutOfScope")
err_case("break-outside", "@main() -> i32:\n break\n return 0\n", "BreakOutsideLoop")
err_case("call-undeclared", "@main() -> i32:\n nope(1)\n return 0\n", "CallTargetUndeclared")
err_case("vec-undeclared", "@main() -> i32:\n n = v.len()\n return n\n", "VecUndeclaredReceiver")
err_case("empty-sa-block", "@main() -> i32:\n @sa:\n return 0\n", "EmptySaBlock")
err_case("struct-unknown-field", "struct P { x: i64 }\n@main() -> i32:\n let p = P { z: 1 }\n return 0\n", "StructUnknownField")

# --- C-style enum / match / Result ---
run_case("enum-values", """enum Color { Red, Green = 5, Blue }
@main() -> i32:
 a = Red
 b = Color.Blue
 s = a + b
 return s
""", 6)
run_case("match-enum", """enum Color { Red, Green = 5, Blue }
@main() -> i32:
 c = Green
 r = 0
 match c {
  case Red {
   r = 1
  }
  case Green {
   r = 2
  }
  default {
   r = 3
  }
 }
 return r
""", 2)
run_case("match-default-arrow", """@main() -> i32:
 x = 9
 r = 0
 match x {
  1 => {
   r = 1
  }
  _ => {
   r = 7
  }
 }
 return r
""", 7)
run_case("match-no-default-miss", """@main() -> i32:
 x = 9
 r = 4
 match x {
  case 1 {
   r = 1
  }
 }
 return r
""", 4)
run_case("match-break-in-loop", """@main() -> i32:
 i_slot = stack_alloc 8
 store i_slot+0, 0 as i64
 i = load i_slot+0 as i64
 r = 0
 while i < 3 {
  match i {
   case 1 {
    r = 10
    break
   }
   default {
    r = 1
   }
  }
  i_next = i + 1
  store i_slot+0, i_next as i64
  i = load i_slot+0 as i64
 }
 s = r + i
 return s
""", 4)  # break exits match only (C switch rule); loop runs to i=3, r back to 1
run_case("result-ok-explicit", """@main() -> i32:
 let r = Ok(40)
 ok = r.is_ok
 if ok {
  v = r.val
  s = v + 2
  return s
 } else {
  return 1
 }
""", 42)
run_case("result-err-tag-match", """@main() -> i32:
 let r = Err(7)
 r2 = 0
 match r.tag {
  case RESULT_OK {
   r2 = 1
  }
  case RESULT_ERR {
   e = r.val
   r2 = e
  }
 }
 return r2
""", 7)
run_case("result-fn-param", """unwrap(r: Result) -> i64:
 bad = r.is_err
 if bad {
  return 0
 } else {
  v = r.val
  return v
 }
@main() -> i32:
 let r = Ok(33)
 v = unwrap(r)
 return v
""", 33)
err_case("enum-payload", "enum E { A(i64), B }\n@main() -> i32:\n return 0\n", "EnumPayloadUnsupported")
err_case("enum-unknown-variant", "enum E { A, B }\n@main() -> i32:\n x = E.Z\n return x\n", "EnumVariantUnknown")
err_case("match-duplicate-case", "@main() -> i32:\n x = 1\n match x {\n  case 1 {\n   x = 2\n  }\n  case 1 {\n   x = 3\n  }\n }\n return x\n", "MatchDuplicateCase")
err_case("match-payload", "@main() -> i32:\n x = 1\n match x {\n  case Some(v) {\n   x = v\n  }\n }\n return x\n", "MatchPayloadUnsupported")
err_case("result-question", "@main() -> i32:\n let r = Ok(1)\n v = r?\n return v\n", "ResultQuestionOutOfScope")

# --- SA3 default-immutable let / let mut ---
run_case("sa3-let-mut-reassign", "@main() -> i32:\n let mut x = 1\n x = 2\n x += 3\n return x\n", 5)
run_case("sa3-let-shadow", "@main() -> i32:\n let x = 40\n let x = x + 2\n return x\n", 42)
run_case("sa3-inner-shadow-restore", """@main() -> i32:
 let mut x = 1
 if x < 2 {
  let x = 10
 }
 x = 5
 return x
""", 5)
run_case("sa3-let-mut-loop", """@main() -> i32:
 let mut i = 0
 while i < 3 {
  i += 1
 }
 return i
""", 3)
run_case("sa3-let-mut-match-arm", """@main() -> i32:
 let mut r = 0
 x = 2
 match x {
  case 2 {
   r = 7
  }
  default {
   r = 1
  }
 }
 return r
""", 7)
run_case("sa3-let-mut-field-write", """struct P { x: i64, y: i64 }
@main() -> i32:
 let mut p = P { x: 3, y: 4 }
 p.x = 10
 a = p.x
 return a
""", 10)
err_case("sa3-let-reassign", "@main() -> i32:\n let x = 1\n x = 2\n return x\n", "ImmutableAssign")
err_case("sa3-let-compound", "@main() -> i32:\n let x = 1\n x += 2\n return x\n", "ImmutableAssign")
err_case("sa3-let-field-write", "struct P { x: i64 }\n@main() -> i32:\n let p = P { x: 1 }\n p.x = 2\n return 0\n", "ImmutableAssign")
err_case("sa3-result-field-write", "@main() -> i32:\n let r = Ok(1)\n r.val = 2\n return 0\n", "ImmutableAssign")
err_case("sa3-const-reassign", "@main() -> i32:\n const K = 40\n K = 2\n return K\n", "ImmutableAssign")
err_case("sa3-enum-reassign", "enum E { A, B }\n@main() -> i32:\n B = 9\n return B\n", "ImmutableAssign")
err_case("sa3-buf-binding-reassign", "@main() -> i32:\n buf data i64 3\n data = 1\n return 0\n", "ImmutableAssign")
err_case("sa3-mut-without-let", "@main() -> i32:\n mut x = 1\n return x\n", "MutWithoutLet")
err_case("sa3-shadow-to-immut", "@main() -> i32:\n let mut x = 1\n let x = 2\n x = 3\n return x\n", "ImmutableAssign")
err_case("sa3-outer-immut-in-if", "@main() -> i32:\n let x = 1\n if x < 2 {\n  x = 2\n }\n return x\n", "ImmutableAssign")

print("FAILS:", fails if fails else "none")
sys.exit(1 if fails else 0)
