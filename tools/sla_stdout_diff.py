#!/usr/bin/env python3
"""Stdout byte differential for the SLA frontend (BO line).

Each demos/**/main.sla program goes through the native route only
(--run-file / interpreter execution is never used):

  sa build-sla <file> -o prog.s   (SLA -> SA -> asm, in process)
  as -o prog.o prog.s ; ld -o prog prog.o ; ./prog

stdout bytes + exit code are compared byte-for-byte against the
expected output recorded in the corpus itself (the referee Zig
toolchain is not runnable here: it needs Zig 0.17 plus the sci
host, so the corpus' own expectations are the oracle):

  readme       README.md "# 期望输出：X" line, or an
               "Expected output:" fenced text block.
  test_assert  the @test body's asserted literals, mapped onto
               main's top-level println/print arguments by
               syntactic identity (with test-local assignment and
               equality propagation: `got = f(); if got != 12
               panic` pins f() == 12).  Prints inside branches /
               loops / helper functions, and arguments that no
               assertion pins, yield no_oracle rather than a
               guessed expectation.

Classification per case: match / DIFF / no_oracle (ran, stdout
recorded, no expectation extracted) / frontend_reject / asm_fail /
link_fail / run_signal / run_timeout / compile_timeout / no_main.

Usage:
  python3 tools/sla_stdout_diff.py --sa-bin _build/default/bin/main.exe \
      --root ../zig-ref/sa_plugin_sla/demos \
      --out sweep.jsonl --summary sweep-summary.json --work-dir /disk/scratch
"""
import argparse
import ast
import base64
import collections
import json
import os
import re
import shutil
import subprocess
import tempfile
import time
from concurrent.futures import ThreadPoolExecutor


# ---------------- native sweep ----------------

def run_cmd(argv, timeout, cwd):
    try:
        p = subprocess.run(argv, capture_output=True, timeout=timeout,
                           cwd=cwd, stdin=subprocess.DEVNULL)
        return p.returncode, p.stdout, p.stderr
    except subprocess.TimeoutExpired as e:
        return None, e.stdout or b"", e.stderr or b""


def run_case(sa_bin, root, path, args, work_root):
    rec = {"case": os.path.relpath(path, root)}
    work = tempfile.mkdtemp(prefix="bo-case-", dir=work_root)
    try:
        asm = os.path.join(work, "prog.s")
        rc, out, err = run_cmd([sa_bin, "build-sla", path, "-o", asm],
                               args.compile_timeout, work)
        if rc is None:
            rec["status"] = "compile_timeout"
            return rec
        if rc != 0:
            rec["status"] = "frontend_reject"
            rec["detail"] = (err or out).decode("utf-8", "replace").strip()[-400:]
            return rec
        rc, out, err = run_cmd(["as", "-o", os.path.join(work, "prog.o"), asm],
                               args.compile_timeout, work)
        if rc != 0:
            rec["status"] = "asm_fail"
            rec["detail"] = err.decode("utf-8", "replace")[-400:]
            return rec
        exe = os.path.join(work, "prog")
        rc, out, err = run_cmd(["ld", "-o", exe, os.path.join(work, "prog.o")],
                               args.compile_timeout, work)
        if rc != 0:
            rec["status"] = "link_fail"
            rec["detail"] = err.decode("utf-8", "replace")[-400:]
            return rec
        with open(path, encoding="utf-8", errors="replace") as fh:
            if not re.search(r"\bfn\s+main\s*\(", fh.read()):
                rec["status"] = "no_main"
                return rec
        rc, out, err = run_cmd([exe], args.run_timeout, work)
        rec["stdout_b64"] = base64.b64encode(out).decode()
        rec["stderr_tail"] = err.decode("utf-8", "replace")[-200:]
        if rc is None:
            rec["status"] = "run_timeout"
        elif rc < 0:
            rec["status"] = "run_signal"
            rec["exit"] = rc
        else:
            rec["status"] = "ran"
            rec["exit"] = rc
        return rec
    finally:
        shutil.rmtree(work, ignore_errors=True)


# ---------------- expectation oracle ----------------

def norm(s):
    s = re.sub(r"\s+", "", s).rstrip(";")
    while len(s) >= 2 and s[0] == "(" and s[-1] == ")":
        depth = 0
        ok = True
        for i, ch in enumerate(s):
            if ch == "(":
                depth += 1
            elif ch == ")":
                depth -= 1
                if depth == 0 and i < len(s) - 1:
                    ok = False
                    break
        if not ok:
            break
        s = s[1:-1]
    return s


def split_top(s):
    parts, depth, cur, instr, esc = [], 0, "", False, False
    for ch in s:
        if instr:
            cur += ch
            if esc:
                esc = False
            elif ch == "\\":
                esc = True
            elif ch == '"':
                instr = False
            continue
        if ch == '"':
            instr = True
            cur += ch
            continue
        if ch in "([{":
            depth += 1
        if ch in ")]}":
            depth -= 1
        if ch == "," and depth == 0:
            parts.append(cur)
            cur = ""
            continue
        cur += ch
    if cur.strip():
        parts.append(cur)
    return [p.strip() for p in parts]


def brace_body(t, start):
    i = t.find("{", start)
    depth, instr, esc = 0, False, False
    for j in range(i, len(t)):
        ch = t[j]
        if instr:
            if esc:
                esc = False
            elif ch == "\\":
                esc = True
            elif ch == '"':
                instr = False
            continue
        if ch == '"':
            instr = True
        elif ch == "{":
            depth += 1
        elif ch == "}":
            depth -= 1
            if depth == 0:
                return t[i + 1:j]
    return ""


def lit_str(s):
    s = s.strip()
    if len(s) >= 2 and s[0] == '"' and s[-1] == '"':
        try:
            return ast.literal_eval(s)
        except Exception:
            return None
    return None


def lit_val(s):
    """Printed form of an int/bool/float/string literal, else None."""
    s = s.strip().rstrip(";")
    v = lit_str(s)
    if v is not None:
        return v
    if s in ("true", "false"):
        return s
    t = s.replace("_", "")
    if re.fullmatch(r"-?\d+", t):
        return str(int(t))
    if re.fullmatch(r"-?0x[0-9a-fA-F]+", t):
        return str(int(t, 16))
    if re.fullmatch(r"-?\d+\.\d+", t):
        return "%g" % float(t)
    return None


def const_fold(s):
    """Pure literal arithmetic/bool/comparison (no division: SLA
    truncates toward zero, Python floors; no identifiers)."""
    t = s.strip()
    if re.search(r"[A-Za-z_]", re.sub(r"\b(true|false)\b", "", t)):
        return None
    if not re.fullmatch(r"[0-9_.\s\+\-\*/%\(\)<>=!&|^~]+", t):
        return None
    if "/" in t:
        return None
    t = t.replace("_", "").replace("&&", " and ").replace("||", " or ")
    t = re.sub(r"!(?!=)", " not ", t)
    try:
        v = eval(t, {"__builtins__": {}}, {"true": True, "false": False})
    except Exception:
        return None
    if isinstance(v, bool):
        return "true" if v else "false"
    if isinstance(v, int):
        return str(v)
    if isinstance(v, float):
        return "%g" % v
    return None


def expected_stdout(path):
    """(expected_text, oracle_name) or (None, None)."""
    readme = os.path.join(os.path.dirname(path), "README.md")
    if os.path.exists(readme):
        text = open(readme, encoding="utf-8", errors="replace").read()
        m = re.search(r"期望输出[：:]\s*(.+)", text)
        if m:
            return m.group(1).strip().strip("`") + "\n", "readme"
        m = re.search(r"Expected output:\s*\n+```(?:text)?\n(.*?)```",
                      text, re.S)
        if m:
            return m.group(1), "readme"
    src = open(path, encoding="utf-8", errors="replace").read()
    test_part = src[src.find("@test"):] if "@test" in src else ""
    amap, amb = {}, set()

    def add(k, v):
        if k in amap and amap[k] != v:
            amb.add(k)
        amap[k] = v

    for m in re.finditer(r"if\s+([^{};]+?)\s*!=\s*([^{};]+?)\s*\{\s*panic",
                         test_part):
        lhs, rhs = m.group(1).strip(), m.group(2).strip()
        if lhs.count("(") != lhs.count(")"):
            continue
        lv = lit_val(rhs)
        if lv is not None:
            add(norm(lhs), lv)
        else:
            lv2 = lit_val(lhs)
            if lv2 is not None:
                add(norm(rhs), lv2)
    for m in re.finditer(
            r"if\s+!\s*str_eq\(\s*([^{};]+?)\s*,\s*(\"(?:[^\"\\]|\\.)*\")\s*\)",
            test_part):
        add(norm(m.group(1)), lit_str(m.group(2)))
    for k in amb:
        amap.pop(k, None)
    # test-local assignment + equality propagation
    tassign = {}
    for m in re.finditer(
            r"(?:let\s+(?:mut\s+)?)?(\w+)(?:\s*:\s*[^=;{}]+)?\s*=(?!=)\s*([^;]+);",
            test_part):
        tassign.setdefault(m.group(1), []).append(m.group(2).strip())
    for var, exprs in tassign.items():
        if len(exprs) == 1 and var in amap:
            add(norm(exprs[0]), amap[var])
    for k in list(amb):
        amap.pop(k, None)
    eq = [(norm(m.group(1)), norm(m.group(2)))
          for m in re.finditer(
              r"if\s+([^{};]+?)\s*!=\s*([^{};]+?)\s*\{\s*panic", test_part)]
    changed = True
    while changed:
        changed = False
        for a, b in eq:
            for x, y in ((a, b), (b, a)):
                if x in amap and y not in amap and lit_val(y) is None:
                    amap[y] = amap[x]
                    changed = True

    mm = re.search(r"\bfn\s+main\s*\(", src)
    if not mm:
        return None, None
    body = brace_body(src, mm.start())
    rest = src[:mm.start()] + src[mm.start() + len(body):]
    test_start = rest.find("@test")
    helper_part = rest[:test_start] if test_start >= 0 else rest
    if re.search(r"\bprintln\s*\(", helper_part):
        return None, None  # helper prints are not modelled
    assigns, mutcount = {}, collections.Counter()
    for m in re.finditer(
            r"(?:let\s+(?:mut\s+)?)?(\w+)(?:\s*:\s*[^=;{}]+)?"
            r"\s*(\+|-|\*|/|%|\||&)?=(?!=)\s*([^;]+);", body):
        mutcount[m.group(1)] += 1
        if m.group(2) is None:
            assigns[m.group(1)] = m.group(3).strip()

    def resolve(a):
        a = a.strip()
        v = lit_val(a) or amap.get(norm(a)) or const_fold(a)
        if v is None:
            mlen = re.fullmatch(r"len\(\s*(\"(?:[^\"\\]|\\.)*\")\s*\)", a)
            if mlen:
                v = str(len(lit_str(mlen.group(1)).encode()))
        if v is None and a in assigns and mutcount[a] == 1:
            v = (amap.get(norm(assigns[a])) or lit_val(assigns[a])
                 or const_fold(assigns[a]))
        return v

    calls = []
    for name, nl in (("println", True), ("print", False)):
        for m in re.finditer(r"\b" + name + r"\s*\(", body):
            calls.append((m.start(), nl))
    calls.sort()
    prints = []
    for pos, nl in calls:
        depth, instr, esc = 0, False, False
        for ch in body[:pos]:
            if instr:
                if esc:
                    esc = False
                elif ch == "\\":
                    esc = True
                elif ch == '"':
                    instr = False
                continue
            if ch == '"':
                instr = True
            elif ch == "{":
                depth += 1
            elif ch == "}":
                depth -= 1
        if depth != 0:
            return None, None  # conditional/loop print: not modelled
        i = body.find("(", pos) + 1
        d, instr, esc, j = 1, False, False, i
        while j < len(body) and d:
            ch = body[j]
            if instr:
                if esc:
                    esc = False
                elif ch == "\\":
                    esc = True
                elif ch == '"':
                    instr = False
            else:
                if ch == '"':
                    instr = True
                elif ch == "(":
                    d += 1
                elif ch == ")":
                    d -= 1
            j += 1
        args = split_top(body[i:j - 1])
        if not args:
            return None, None
        fmt = lit_str(args[0])
        if fmt is None:
            if len(args) != 1:
                return None, None
            v = resolve(args[0])
            if v is None:
                return None, None
            prints.append(v + ("\n" if nl else ""))
            continue
        vals = []
        for a in args[1:]:
            v = resolve(a)
            if v is None:
                return None, None
            vals.append(v)
        if re.search(r"\{(?!\})", fmt):
            return None, None
        s = fmt
        for v in vals:
            s = s.replace("{}", v, 1)
        if "{}" in s:
            return None, None
        prints.append(s + ("\n" if nl else ""))
    if not prints:
        return None, None
    return "".join(prints), "test_assert"


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--sa-bin", required=True)
    ap.add_argument("--root", required=True)
    ap.add_argument("--out", required=True)
    ap.add_argument("--summary", required=True)
    ap.add_argument("--jobs", type=int, default=2)
    ap.add_argument("--compile-timeout", type=float, default=30)
    ap.add_argument("--run-timeout", type=float, default=5)
    ap.add_argument("--work-dir", default="")
    args = ap.parse_args()
    sa_bin = os.path.abspath(args.sa_bin)
    root = os.path.abspath(args.root)
    cases = []
    for dp, dn, fn in os.walk(root):
        dn.sort()
        if "main.sla" in fn:
            cases.append(os.path.join(dp, "main.sla"))
    cases.sort()
    work_root = tempfile.mkdtemp(
        prefix="bo-sweep-",
        dir=os.path.abspath(args.work_dir) if args.work_dir else None)
    started = time.time()
    try:
        with ThreadPoolExecutor(max_workers=args.jobs) as ex:
            recs = list(ex.map(
                lambda p: run_case(sa_bin, root, p, args, work_root), cases))
    finally:
        shutil.rmtree(work_root, ignore_errors=True)
    for rec, path in zip(recs, cases):
        if rec["status"] != "ran":
            rec["verdict"] = rec["status"]
            continue
        exp, oracle = expected_stdout(path)
        got = base64.b64decode(rec["stdout_b64"])
        rec["oracle"] = oracle
        if exp is None:
            rec["verdict"] = "no_oracle"
        else:
            rec["expected"] = exp
            rec["verdict"] = "match" if got == exp.encode() else "DIFF"
    with open(args.out, "w", encoding="utf-8") as fh:
        for rec in recs:
            fh.write(json.dumps(rec, ensure_ascii=False) + "\n")
    counts = collections.Counter(r["verdict"] for r in recs)
    oracles = collections.Counter(r.get("oracle") for r in recs
                                  if r["status"] == "ran")
    summary = {
        "root": root, "total": len(recs),
        "verdicts": dict(counts), "oracles": {str(k): v for k, v in oracles.items()},
        "diffs": [{"case": r["case"], "expected": r.get("expected"),
                   "got": base64.b64decode(r["stdout_b64"]).decode(
                       "utf-8", "replace"),
                   "exit": r.get("exit")}
                  for r in recs if r["verdict"] == "DIFF"],
        "elapsed_s": round(time.time() - started, 1),
    }
    with open(args.summary, "w", encoding="utf-8") as fh:
        json.dump(summary, fh, ensure_ascii=False, indent=1)
    print(json.dumps({k: summary[k] for k in ("total", "verdicts", "oracles")},
                     ensure_ascii=False))
    for d in summary["diffs"]:
        print("DIFF", d)


if __name__ == "__main__":
    main()
