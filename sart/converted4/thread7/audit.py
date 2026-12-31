#!/usr/bin/env python3
"""Machine audit: trap.ml/compile.ml/sab.ml surface vs rattle parts."""
import os, re, sys
HERE = os.path.dirname(os.path.abspath(__file__))
LIB = os.path.expanduser("~/workspace/bear-ocaml/sart-wt/lib")
trap_ml = open(os.path.join(LIB, "trap.ml")).read()
trap_rt = "".join(open(os.path.join(HERE, "parts", f)).read()
                  for f in ["03_trap_head.rtfrag", "04_trap_table.rtfrag",
                            "05_trap_tail.rtfrag"])
variants = re.findall(r"^\s*\| (\w+)$", trap_ml.split("let all")[0], re.M)
names = dict(re.findall(r'\| (\w+) -> "(\w+)"', trap_ml))
codes = dict((k, int(v)) for k, v in
             re.findall(r"\| (\w+) -> (\d{4})", trap_ml))
missing = []
for v in variants:
    if f"Trap::{v}" not in trap_rt: missing.append(("variant", v))
    if f'Trap::{v} => "{names[v]}"' not in trap_rt: missing.append(("name", v))
    if f"Trap::{v} => {codes[v]}," not in trap_rt: missing.append(("code", v))
for fn in ["all", "name", "code", "of_name", "explain", "make",
           "raise_report", "json_escape", "trap_json", "trap_human"]:
    if f"pub fn {fn}" not in trap_rt: missing.append(("trap_fn", fn))
for field in ["trap", "file", "line", "source_line", "upstream_file",
              "upstream_line", "upstream_col", "register", "registers",
              "func", "is_ffi_wrapper", "expected_mask", "actual_mask",
              "message", "hint"]:
    if f"pub {field}:" not in trap_rt: missing.append(("report_field", field))
compile_ml = open(os.path.join(LIB, "compile.ml")).read()
compile_rt = open(os.path.join(HERE, "parts", "15_compile.rtfrag")).read()
lets = re.findall(r"^let (\w+)", compile_ml, re.M)
for fn in lets:
    if f"pub fn {fn}" not in compile_rt: missing.append(("compile_fn", fn))
sab_ml = open(os.path.join(LIB, "sab.ml")).read()
for fn in re.findall(r"^let (\w+)", sab_ml, re.M):
    if f"pub fn {fn}" not in compile_rt: missing.append(("sab_fn", fn))
print(f"trap variants={len(variants)} names={len(names)} codes={len(codes)}")
print(f"compile top-lets={lets}")
print(f"missing={missing}")
sys.exit(1 if missing else 0)
