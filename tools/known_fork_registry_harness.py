#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""段一探针 harness（UQ2 tools/ 独立脚本驱动五子命令，YQ1 扩 gate 机检）。

构造一律临时副本变异（UQ3），真实单源/视图只读（F5 副本目录演练 UQ4）。
证据逐例一行 JSON Lines 11 字段 E1-E11 + gate 门号（SQ7/UQ1/YQ2）。
非段一 21 例显式跳过记未跑归属（UQ7），不记判定。
"""
import argparse, copy, hashlib, json, subprocess, sys, tempfile
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
TOOL = ROOT / "tools" / "known_fork_registry.py"
REG = ROOT / "known-fork-registry.json"
VIEW = ROOT / "known-fork-registry.md"
PROBES = ROOT / "known-fork-registry-negative-probes.json"
EVIDENCE = ROOT / "known-fork-registry-segment1-evidence-20261223.jsonl"
GATE_EVIDENCE = ROOT / "known-fork-registry-segment1-gate-20261223.jsonl"

LINES = []
def ev(case_id, layer, key, shape, lookup, diff, column, silent, actual, expected, gate):
    line = {"case_id": case_id, "construction_layer": layer, "input_key": key,
            "input_shape": shape, "lookup_result": lookup, "non_whitelist_diff": diff,
            "column": column, "silent_delta": silent, "actual": actual,
            "expected": expected, "evidence_anchor": f"{EVIDENCE.name}:pending", "gate": gate}
    LINES.append(line)
    return line

def run_tool(*argv):
    r = subprocess.run([sys.executable, str(TOOL), *argv], capture_output=True, text=True, encoding="utf-8")
    return r.returncode, r.stdout, r.stderr

def load_reg():
    return json.loads(REG.read_text(encoding="utf-8"))

def validate_copy(reg, probes=None):
    with tempfile.TemporaryDirectory() as d:
        p = Path(d) / "reg.json"
        p.write_text(json.dumps(reg, ensure_ascii=False, indent=2), encoding="utf-8")
        argv = ["validate", "--registry", str(p)]
        if probes is not None:
            pp = Path(d) / "probes.json"
            pp.write_text(json.dumps(probes, ensure_ascii=False, indent=2), encoding="utf-8")
            argv += ["--probes", str(pp)]
        rc, out, _ = run_tool(*argv)
        return rc, json.loads(out)

def reject_case(case_id, reg, shape, gate, key="-", probes=None):
    rc, out = validate_copy(reg, probes)
    actual = "V-REJECT" if rc != 0 and out["violations"] else "V-FAIL"
    ev(case_id, "表记录", key, shape + " | 违例=" + json.dumps(out["violations"], ensure_ascii=False),
       "不适用-校验层", "-", "不适用-校验层", 0, actual, "V-REJECT", gate)
    return actual == "V-REJECT"

def base_record():
    return {"id": "KF-CAP-90", "layer": "A", "class": "cap-loud", "key_type": "hash",
            "key": "0123456789", "name": "construct", "cause": "规格端响亮拒",
            "shapes": {"interp": {"rc": 0, "wait": None, "stdout": "rc=8", "stderr": ""},
                       "emit_c": {"rc": 1, "wait": None, "stdout": "", "stderr": "error[Runtime]: construct: length past buffer bound"}},
            "normalize": {"equiv_class": "cap-loud", "allow_fields": ["rc", "stderr_text", "short_transfer"],
                          "short_transfer_scope": "per-entry"},
            "status": "登记等价", "batch": None,
            "ruling": {"dispatch_relay": 83372, "ruling_relay": 83402, "files": ["DESIGN-ruili-c-cap-loud5-closure-20261223.md"]},
            "pin_lock": None, "applicability": "仅检索",
            "review": {"shape_change_alarm": "形变即新缺陷", "retest": "定向复测", "retire": "批落地退役",
                       "stale": None, "consecutive_red": None},
            "first_seen": "构造", "last_seen": "构造", "gaps": []}

def empty_reg():
    return {"schema_version": 1, "registry_name": "known-fork-registry",
            "entries": [], "candidates": [], "tombstones": [], "change_log": []}

def step1():
    ok = True
    # 正例: 空四区骨架 validate 过
    rc, out = validate_copy(empty_reg())
    actual = "通过" if rc == 0 and out["counts"]["entries"] == 0 else "V-FAIL"
    ev("P-S1-正例", "信封", "-", "空四区骨架 counts=" + json.dumps(out.get("counts"), ensure_ascii=False),
       "不适用-校验层", "-", "不适用-校验层", 0, actual, "通过", "GM-S1")
    ok &= actual == "通过"
    forms = []
    r = empty_reg(); del r["schema_version"]; forms.append(("schema_version缺失", r))
    r = empty_reg(); r["schema_version"] = 99; forms.append(("schema_version高于支持版", r))
    r = empty_reg(); r["registry_name"] = "sa_reg"; forms.append(("registry_name不符", r))
    r = empty_reg(); r["bogus_top"] = 1; forms.append(("未知顶层字段", r))
    r = empty_reg(); a = base_record(); b = base_record(); b["id"] = "KF-CAP-89"; b["key"] = "012345678a"
    r["entries"] = [a, b]; forms.append(("区内id乱序", r))
    r = empty_reg(); a = base_record(); a["bogus_field"] = 1; r["entries"] = [a]; forms.append(("未知记录字段", r))
    for name, reg in forms:
        ok &= reject_case("P-S1", reg, "信封六形:" + name, "GM-S1")
    # JSON 重复键（原文构造）
    with tempfile.TemporaryDirectory() as d:
        p = Path(d) / "reg.json"
        p.write_text('{"schema_version":1,"schema_version":1,"registry_name":"known-fork-registry",'
                     '"entries":[],"candidates":[],"tombstones":[],"change_log":[]}', encoding="utf-8")
        rc, out_s, _ = run_tool("validate", "--registry", str(p))
        out = json.loads(out_s)
        actual = "V-REJECT" if rc != 0 and out["violations"] else "V-FAIL"
        ev("P-S1", "信封", "-", "信封六形:JSON重复键 | 违例=" + json.dumps(out["violations"], ensure_ascii=False),
           "不适用-校验层", "-", "不适用-校验层", 0, actual, "V-REJECT", "GM-S1")
        ok &= actual == "V-REJECT"
    return ok

STEPS = {1: step1}

def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--step", type=int, default=None)
    ap.add_argument("--all", action="store_true")
    ap.add_argument("--evidence", default=str(EVIDENCE))
    args = ap.parse_args()
    steps = sorted(STEPS) if args.all else [args.step]
    ok = True
    for s in steps:
        r = STEPS[s]()
        print(f"S{s}: {'PASS' if r else 'FAIL'}")
        ok &= bool(r)
    # 未验 21 例显式跳过（无判定词）
    probes = json.loads(PROBES.read_text(encoding="utf-8"))["cases"]
    skipped = [c for c in probes if c["segment"] != 1]
    for c in skipped:
        ev(c["case_id"], c["construction_layer"], "-", "未跑-归属段" + ("二" if c["segment"] == 2 else "三"),
           "未跑", "-", "未跑", 0, "未跑", "未跑", "GM-S6")
    for i, line in enumerate(LINES, 1):
        line["evidence_anchor"] = f"{Path(args.evidence).name}:{i}"
    Path(args.evidence).write_text(
        "".join(json.dumps(x, ensure_ascii=False) + "\n" for x in LINES), encoding="utf-8")
    print(f"evidence lines={len(LINES)} skipped={len(skipped)} -> {args.evidence}")
    return 0 if ok else 1

if __name__ == "__main__":
    sys.exit(main())
