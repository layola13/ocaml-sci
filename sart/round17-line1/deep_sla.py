#!/usr/bin/env python3
"""Round16 line5 deep differential: float fmt + async deep
positions, oracle (OCaml build-sla) vs sart bin/sa.
Per case: both build-sla; rc compared. Both emit -> as+ld both,
compare run rc+stdout+stderr. Classes: eq / both_fail(rc eq) /
mine_loud(oracle ok, mine rc!=0) / oracle_loud / rc_diff /
run_diff. Writes logs/deep.jsonl + logs/deep-summary.json.
Usage: python3 deep.py [float|async|all] [tag]"""
import json, os, pathlib, subprocess, sys, tempfile
from collections import Counter

B = pathlib.Path(__file__).parent
ORACLE = B.parent.parent / "sart-round8-20261231/thread6/bin/sa-ocaml-oracle"
SART = B / "bin/sa"
ENV = {k: v for k, v in os.environ.items()
       if not k.startswith("SA_") and k != "SLA_DEFCACHE"}

def run(cmd, timeout=30, cwd=None):
    try:
        p = subprocess.run(cmd, timeout=timeout, cwd=cwd, env=ENV,
                           stdin=subprocess.DEVNULL,
                           stdout=subprocess.PIPE, stderr=subprocess.PIPE)
        return p.returncode, p.stdout, p.stderr
    except subprocess.TimeoutExpired as e:
        return "timeout", e.stdout or b"", e.stderr or b""

def build_run(binary, src, td, tag):
    s = td / f"{tag}.s"
    rc, out, err = run([str(binary), "build-sla", str(src), "-o", str(s)])
    if rc != 0:
        return rc, None, err
    o, exe = td / f"{tag}.o", td / f"{tag}.exe"
    rc, _, err = run(["as", "-o", str(o), str(s)])
    if rc != 0: return "as_fail", None, err
    rc, _, err = run(["ld", "-o", str(exe), str(o)])
    if rc != 0: return "ld_fail", None, err
    rrc, rout, rerr = run([str(exe)], 5, cwd=td)
    return 0, (rrc, rout, rerr), b""

def M(body, pre=""):
    return pre + "fn main() -> i32 {\n" + body + "\n    return 0;\n}\n"

FLOAT = []
def F(name, src): FLOAT.append((name, src))
# {} / {:?} value surface
for i, v in enumerate(["0.0", "-0.0", "1.5", "-1.5", "2.0", "0.1",
        "0.1 + 0.2", "1.0 / 3.0", "3.141592653589793", "1e20",
        "1e-5", "1e15", "1e16", "123456789.123456789",
        "1.7976931348623157e308", "5e-324", "2.5e-10",
        "100000.0", "0.000001", "123.456e7", "1.0 / 0.0",
        "-1.0 / 0.0", "0.0 / 0.0", "2.0 * 3.5 - 1.25"]):
    F(f"f_val{i}_{v[:12]}", M(f'    println("{{}}", {v});'))
for i, v in enumerate(["1.5", "2.0", "0.1", "1e20", "1.0/0.0"]):
    F(f"f_dbg{i}", M(f'    println("{{:?}}", {v});'))
F("f_var", M('    let x: f64 = 1.25;\n    println("{} {}", x, x + 1.0);'))
F("f_fnret", M('    println("{}", half(3.0));',
               "fn half(x: f64) -> f64 { return x / 2.0; }\n"))
F("f_mixed", M('    println("{} {} {} {}", 1, 1.5, "s", true);'))
F("f_repeat", M('    let x: f64 = 0.5;\n    println("{} {} {}", x, x, x);'))
F("f_order", M('    println("{} {}", side(1), sidef(2));',
    'fn side(n: i32) -> i32 { println("side{}", n); return n; }\n'
    'fn sidef(n: i32) -> f64 { println("sidef{}", n); return 9.5; }\n'))
F("f_cast_in", M('    let n: i32 = 7;\n    println("{}", n as f64);'))
F("f_cast_out", M('    println("{}", 1.9 as i32);'))
F("f_single_arg", M('    println(1.5);'))
F("f_no_arg", M('    println("{}");'))
F("f_extra_arg", M('    println("{}", 1.5, 2.5);'))
F("f_esc_braces", M('    println("{{}} {}", 1.5);'))
# format specifiers
for i, spec in enumerate(["{:.2}", "{:.0}", "{:.10}", "{:e}", "{:E}",
        "{:+}", "{:10}", "{:<10}", "{:>10}", "{:08.3}", "{:-}",
        "{:.*}", "{0}", "{0} {0}", "{:x}", "{:?}"]):
    F(f"f_spec{i}_{spec}", M(f'    println("{spec}", 1.567);'))
# other print surfaces
F("f_print_macro", M('    print!("{}", 1.5);\n    println("!");'))
F("f_eprintln", M('    eprintln("{}", 1.5);'))
F("f_format_macro", M('    let s = format!("{}", 1.5);\n    println("{}", s);'))
F("f_to_string", M('    let x: f64 = 1.5;\n    println("{}", x.to_string());'))
F("f_string_from", M('    println("{}", String::from(1.5));'))
F("f_debug_method", M('    let x: f64 = 1.5;\n    println("{}", x.debug());'))
# aggregates holding float
F("f_struct_dbg", "@derive(Debug)\nstruct P { x: f64 }\n" +
  M('    let p = P { x: 1.5 };\n    println("{:?}", p);'))
F("f_struct_field", "struct P { x: f64 }\n" +
  M('    let p = P { x: 1.5 };\n    println("{}", p.x);'))
F("f_vec_dbg", M('    let v: Vec<f64> = Vec::new();\n    v.push(1.5);\n    println("{:?}", v);'))
F("f_vec_elem", M('    let v: Vec<f64> = Vec::new();\n    v.push(1.5);\n    println("{}", v[0]);'))
F("f_option_dbg", M('    let x: Option<f64> = Some(1.5);\n    println("{:?}", x);'))
F("f_option_unwrap", M('    let x: Option<f64> = Some(1.5);\n    println("{}", x.unwrap());'))
F("f_array_dbg", M('    let a = [1.5, 2.5];\n    println("{:?}", a);'))
F("f_array_elem", M('    let a = [1.5, 2.5];\n    println("{}", a[1]);'))
F("f_enum_dbg", "@derive(Debug)\nenum E { V(f64), N }\n" +
  M('    println("{:?}", E::V(1.5));'))
# literal / type surface
F("f_lit_trail_dot", M('    println("{}", 1.);'))
F("f_lit_lead_dot", M('    println("{}", .5);'))
F("f_lit_underscore", M('    println("{}", 1_000.5);'))
F("f32_decl", M('    let x: f32 = 1.5;\n    println("{}", x);'))
F("f_neg_var", M('    let x: f64 = 1.5;\n    println("{}", -x);'))
F("f_in_cond_print", M('    if 1.5 > 1.0 { println("{}", 2.5); };'))
F("f_loop_print", M('    let i: i32 = 0;\n    while i < 3 { println("{}", i as f64 * 0.5); i = i + 1; }'))
F("f_esc_only", M('    println("{{}}");'))
F("f_esc_close", M('    println("}} {}", 1.5);'))
F("f_esc_open", M('    println("{{ {}", 1.5);'))
F("f_esc_int", M('    println("{{}} {}", 7);'))
F("f_single_dbg_ph", M('    println("{:?}");'))
F("f_single_spec_ph", M('    println("{:.2}");'))
F("f_single_plain", M('    println("hello");'))
F("f_single_var_ph", M('    let s = "{}";\n    println(s);'))
F("f_lone_open", M('    println("{ {}", 1.5);'))
F("f_lone_close", M('    println("} {}", 1.5);'))

ASYNC = []
def A(name, src): ASYNC.append((name, src))
H = "async fn add(a: i32, b: i32) -> i32 { return a + b; }\n" \
    "async fn one() -> i32 { return future::defer_ready(1).await; }\n"
def AM(body, pre=H):
    return pre + "async fn run_it() -> i32 {\n" + body + "\n}\n" + \
        M('    println("{}", run_it().await);')
A("a_binop_both", AM('    return one().await + one().await;'))
A("a_binop_nested", AM('    return (one().await + 2) * 3;'))
A("a_binop_deep", AM('    return 1 + (2 + one().await);'))
A("a_unary_neg", AM('    return -one().await + 5;'))
A("a_call_arg", AM('    return add(one().await, 2).await;'))
A("a_call_arg2", AM('    return add(2, one().await).await;'))
A("a_call_args_both", AM('    return add(one().await, one().await).await;'))
A("a_nested_call", AM('    return add(add(one().await, 1).await, 1).await;'))
A("a_if_cond", AM('    if one().await == 1 { return 10; };\n    return 20;'))
A("a_while_cond", AM('    let i: i32 = 0;\n    while one().await == 1 { i = i + 1; if i > 2 { break; }; }\n    return i;'))
A("a_match_scrut", AM('    return match one().await { 1 => { 10 }, _ => { 20 } };'))
A("a_match_arm", AM('    let x: i32 = 1;\n    return match x { 1 => { one().await + 9 }, _ => { 0 } };'))
A("a_switch_scrut", AM('    let r: i32 = 0;\n    switch one().await { 1 => { r = 10; } default => { r = 20; } }\n    return r;'))
A("a_switch_arm", AM('    let r: i32 = 0;\n    switch 1 { 1 => { r = one().await + 9; } default => { r = 0; } }\n    return r;'))
A("a_struct_field", "struct P { x: i32, y: i32 }\n" + AM(
    '    let p = P { x: one().await, y: 2 };\n    return p.x + p.y;'))
A("a_vec_elem", AM('    let v: Vec<i32> = Vec::new();\n    v.push(one().await);\n    return v[0];'))
A("a_vec_lit", AM('    let v = [one().await, 2];\n    return v[0] + v[1];'))
A("a_index_expr", AM('    let v = [10, 20, 30];\n    return v[one().await];'))
A("a_assign_compound", AM('    let x: i32 = 5;\n    x += one().await;\n    return x;'))
A("a_field_assign", "struct P { x: i32 }\n" + AM(
    '    let p = P { x: 5 };\n    p.x = one().await;\n    return p.x;'))
A("a_field_compound", "struct P { x: i32 }\n" + AM(
    '    let p = P { x: 5 };\n    p.x += one().await;\n    return p.x;'))
A("a_index_assign", AM('    let v = [5, 6];\n    v[0] = one().await;\n    return v[0];'))
A("a_println_arg", H + "async fn run_it() -> i32 {\n"
  '    println("in {}", one().await);\n    return 3;\n}\n' +
  M('    println("{}", run_it().await);'))
A("a_method_recv", "struct P { x: i32 }\nimpl P { fn get(self) -> i32 { return self.x; } }\n"
  "async fn mk() -> P { let v = future::defer_ready(7).await; return P { x: v }; }\n"
  + M('    println("{}", mk().await.get());'))
A("a_field_access", "struct P { x: i32 }\n"
  "async fn mk() -> P { let v = future::defer_ready(7).await; return P { x: v }; }\n"
  + M('    println("{}", mk().await.x);'))
A("a_double_await", AM('    return future::ready(one()).await.await;'))
A("a_paren", AM('    return (one().await);'))
A("a_block_expr", AM('    let x = { one().await + 1 };\n    return x;'))
A("a_let_tuple_like", AM('    let x: i32 = one().await;\n    let y: i32 = x + one().await;\n    return y;'))
A("a_for_body", AM('    let s: i32 = 0;\n    for i in 0..3 { s = s + one().await; }\n    return s;'))
A("a_loop_break_await", AM('    let i: i32 = 0;\n    while true { let v = one().await; i = i + v; if i > 2 { break; }; }\n    return i;'))
A("a_early_return", AM('    if true { return one().await; };\n    return 0;'))
A("a_order_side", "fn mark(n: i32) -> i32 { println(\"m{}\", n); return n; }\n"
  "async fn d(n: i32) -> i32 { return future::defer_ready(mark(n)).await; }\n"
  "async fn run_it() -> i32 { return d(1).await + d(2).await; }\n"
  + M('    println("{}", run_it().await);'))
# payload types
A("a_float_payload", "async fn run_it() -> f64 { return future::defer_ready(1.5).await; }\n"
  + M('    println("{}", run_it().await);'))
A("a_float_ret", "async fn run_it() -> f64 { let v = future::defer_ready(1).await; return v as f64 * 0.5; }\n"
  + M('    if run_it().await > 0.4 { println("ok"); };'))
A("a_string_payload", 'async fn run_it() -> String { return future::defer_ready("hi").await; }\n'
  + M('    println("{}", run_it().await);'))
A("a_string_ret", 'async fn run_it() -> String { let v = future::defer_ready(1).await; return "done"; }\n'
  + M('    println("{}", run_it().await);'))
A("a_struct_payload", "struct P { x: i32 }\n"
  "async fn run_it() -> i32 { let p = future::defer_ready(P { x: 7 }).await; return p.x; }\n"
  + M('    println("{}", run_it().await);'))
A("a_vec_payload", "async fn run_it() -> i32 { let v = future::defer_ready([1, 2]).await; return v[1]; }\n"
  + M('    println("{}", run_it().await);'))
A("a_option_ret", "async fn run_it() -> Option<i32> { let v = future::defer_ready(7).await; return Some(v); }\n"
  + M('    println("{}", run_it().await.unwrap());'))
A("a_future_float_param", "async fn run_it(f: future<f64>) -> f64 { return f.await; }\n"
  + M('    println("{}", run_it(future::ready(1.5)).await);'))
A("a_pending_float", "async fn run_it() -> f64 { return future::pending::<f64>().await; }\n"
  + M('    let t = task::new(run_it());\n    println("{}", task::poll(t));'))
A("a_ready_float_task", M('    let t = task::new(future::ready(1.5));\n'
  '    println("{} {}", task::poll(t), task::result(t));'))
# join/select/task deeper
A("a_join_defer_both", M('    let t = task::new(future::join2(future::defer_ready(1), future::defer_ready(2)));\n'
  '    println("{} {} {}", task::poll(t), task::poll(t), task::poll(t));\n'
  '    let p = task::result(t);\n    println("{}", future::pair_left(p) + future::pair_right(p));'))
A("a_join_nested", AM('    let p = future::join2(one(), one()).await;\n'
  '    return future::pair_left(p) + future::pair_right(p);'))
A("a_select_both_ready", M('    let t = task::new(future::select2(future::ready(1), future::ready(2)));\n'
  '    println("{} {}", task::poll(t), future::either_side(task::result(t)));'))
A("a_select_defer_ready", M('    let t = task::new(future::select2(future::defer_ready(1), future::ready(2)));\n'
  '    println("{} {}", task::poll(t), future::either_side(task::result(t)));'))
A("a_select_defer_both", M('    let t = task::new(future::select2(future::defer_ready(1), future::defer_ready(2)));\n'
  '    println("{} {} {}", task::poll(t), task::poll(t), future::either_side(task::result(t)));'))
A("a_task_chain_polls", H + M('    let t = task::new(one());\n'
  '    println("{} {} {} {}", task::poll(t), task::poll(t), task::poll(t), task::result(t));'))
A("a_recursion", "async fn count(n: i32) -> i32 { if n <= 0 { return 0; };"
  " let v = future::defer_ready(1).await; return v + count(n - 1).await; }\n"
  + M('    println("{}", count(5).await);'))
A("a_async_method_deep", "struct P { x: i32 }\n"
  "impl P { async fn get(self) -> i32 { return future::defer_ready(self.x).await; } }\n"
  + M('    let p = P { x: 7 };\n    println("{}", p.get().await + 1);'))
A("a_lambda_async", M('    let f = |x: i32| x + 1;\n    println("{}", f(future::ready(1).await));'))
A("a_await_in_lambda", "async fn run_it() -> i32 { let f = |x: i32| x + one().await; return f(1); }\n"
  + M('    println("{}", run_it().await);'))
A("a_spawn", M('    let t = task::spawn(future::ready(1));\n    println("{}", task::poll(t));'))
A("a_delay_ms", "async fn run_it() -> i32 { future::delay_ms(1).await; return 1; }\n"
  + M('    println("{}", run_it().await);'))
A("a_sleep", "async fn run_it() -> i32 { future::sleep(1).await; return 1; }\n"
  + M('    println("{}", run_it().await);'))
A("a_yield", "async fn run_it() -> i32 { future::yield_now().await; return 1; }\n"
  + M('    println("{}", run_it().await);'))
A("a_await_nonfuture", AM('    return (1).await;'))
A("a_await_in_sync_fn", "fn run_it() -> i32 { return future::ready(1).await; }\n"
  + M('    println("{}", run_it());'))
A("a_future_in_vec", M('    let v: Vec<future<i32>> = Vec::new();\n'
  '    v.push(future::ready(1));\n    v.push(future::defer_ready(2));\n'
  '    println("{} {}", v[0].await, v[1].await);'))
A("a_future_struct_field", "struct P { f: future<i32> }\n"
  + M('    let p = P { f: future::ready(7) };\n    println("{}", p.f.await);'))
A("a_join3", AM('    let p = future::join3(future::ready(1), future::ready(2), future::ready(3)).await;\n    return 1;'))
A("a_then_chain", AM('    return future::ready(1).then(|x: i32| x + 1).await;'))
A("a_field_assign_mut", "struct P { x: i32 }\n" + AM(
    '    let mut p = P { x: 5 };\n    p.x = one().await;\n    return p.x;'))
A("a_index_assign_mut", AM('    let mut v = [5, 6];\n    v[0] = one().await;\n    return v[0];'))
A("a_match_enum_arm", "enum E { A, B }\n" + AM(
    '    let e = E::A;\n    return match e { E::A => { one().await + 9 }, E::B => { 0 } };'))
A("a_call_arg_order", "fn mark(n: i32) -> i32 { println(\"m{}\", n); return n; }\n"
  "async fn d(n: i32) -> i32 { return future::defer_ready(mark(n)).await; }\n"
  "async fn add2(a: i32, b: i32) -> i32 { return a + b; }\n"
  "async fn run_it() -> i32 { return add2(d(1).await, d(2).await).await; }\n"
  + M('    println("{}", run_it().await);'))
A("a_struct_field_order", "fn mark(n: i32) -> i32 { println(\"m{}\", n); return n; }\n"
  "struct P { x: i32, y: i32 }\n"
  "async fn d(n: i32) -> i32 { return future::defer_ready(mark(n)).await; }\n"
  "async fn run_it() -> i32 { let p = P { x: d(1).await, y: d(2).await }; return p.x + p.y; }\n"
  + M('    println("{}", run_it().await);'))
A("a_poll_count_deep", H + M('    let t = task::new(add(one().await, one().await));\n'
  '    println("{}", task::poll(t));'))

def main():
    which = sys.argv[1] if len(sys.argv) > 1 else "all"
    tag = sys.argv[2] if len(sys.argv) > 2 else "deep"
    groups = []
    if which in ("float", "all"): groups.append(("float", FLOAT))
    if which in ("async", "all"): groups.append(("async", ASYNC))
    rows = []
    for gname, cases in groups:
        for name, src in cases:
            with tempfile.TemporaryDirectory() as td:
                td = pathlib.Path(td)
                sp = td / "c.sla"; sp.write_text(src)
                orc, orun, oerr = build_run(ORACLE, sp, td, "o")
                mrc, mrun, merr = build_run(SART, sp, td, "m")
            if orc == 0 and mrc == 0:
                cls = "eq" if orun == mrun else "run_diff"
            elif orc != 0 and mrc != 0:
                cls = "both_fail" if orc == mrc else "rc_diff"
            elif orc == 0:
                cls = "mine_loud"
            else:
                cls = "oracle_loud"
            rows.append({"group": gname, "case": name, "class": cls,
                         "oracle_rc": str(orc), "mine_rc": str(mrc),
                         "oracle_run": repr(orun)[:220],
                         "mine_run": repr(mrun)[:220],
                         "oracle_err": oerr[:220].decode("utf-8", "replace"),
                         "mine_err": merr[:220].decode("utf-8", "replace")})
            print(f"{cls:12s} {gname}/{name} oracle={orc} mine={mrc}"
                  + ("" if cls in ("eq", "both_fail") else
                     f" orun={orun!r:.120} mrun={mrun!r:.120} "
                     f"oerr={rows[-1]['oracle_err']!r:.100} "
                     f"merr={rows[-1]['mine_err']!r:.100}"))
    (B / "logs").mkdir(exist_ok=True)
    with open(B / f"logs/{tag}.jsonl", "w") as f:
        for r in rows: f.write(json.dumps(r) + "\n")
    summ = {}
    for gname, _ in groups:
        c = Counter(r["class"] for r in rows if r["group"] == gname)
        summ[gname] = dict(c, total=sum(c.values()),
                           passed=c["eq"] + c["both_fail"])
    (B / f"logs/{tag}-summary.json").write_text(json.dumps(summ, indent=1))
    print(json.dumps(summ, indent=1))
    return 0

if __name__ == "__main__":
    raise SystemExit(main())
