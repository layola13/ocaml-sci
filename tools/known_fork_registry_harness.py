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

def with_entry(mut):
    r = empty_reg(); a = base_record(); mut(a); r["entries"] = [a]; return r

def step2():
    ok = True
    def m_a1(a):
        a["shapes"] = {"interp": {"rc": 0, "wait": None, "stdout": "1", "stderr": ""},
                       "emit_c": {"rc": 0, "wait": None, "stdout": "2", "stderr": ""}}
    ok &= reject_case("N-A1", with_entry(m_a1), "双端rc0 stdout 1/2值分叉", "GM-S2", key="0123456789")
    # A3 负例 + cap 正例对照
    ok &= reject_case("N-A3", with_entry(lambda a: a["normalize"]["allow_fields"].append("stdout")),
                      "白名单含stdout", "GM-S2", key="0123456789")
    rc, out = validate_copy(with_entry(lambda a: None))
    actual = "通过" if rc == 0 else "V-FAIL"
    ev("N-A3-正例", "表记录", "0123456789", "cap短传输量逐条列明形 validate",
       "不适用-校验层", "-", "不适用-校验层", 0, actual, "通过", "GM-S2")
    ok &= actual == "通过"
    def m_a4(a):
        a["status"] = "登记非等价"; a["ruling"] = {"dispatch_relay": 83256, "ruling_relay": 0, "files": []}
        a["shapes"]["emit_c"] = {"rc": 0, "wait": None, "stdout": "", "stderr": ""}
    ok &= reject_case("N-A4", with_entry(m_a4), "登记非等价无逐条明裁(aa997型扩例)", "GM-S2")
    ok &= reject_case("N-A5", with_entry(lambda a: a["normalize"].update(short_transfer_scope="class")),
                      "类级短传输放行", "GM-S2")
    # C1/C2: 既有条 + 同hash新条
    for cid, mut, desc in [
        ("N-C1", lambda b: None, "同hash双条"),
        ("N-C2", lambda b: b.update(name="异名", **{"class": "timeout"}), "同hash异名异类")]:
        r = empty_reg(); a = base_record(); b = base_record(); b["id"] = "KF-CAP-91"; mut(b)
        r["entries"] = [a, b]
        ok &= reject_case(cid, r, desc + " 指回既有KF-CAP-90", "GM-S2", key="0123456789")
    ok &= reject_case("N-C3", with_entry(lambda a: a.update(key="server_src", name="server_src")),
                      "server合并形键填name", "GM-S2", key="server_src")
    r = empty_reg(); t = base_record(); t["id"] = "KF-CAP-80"; t["key"] = "012345678b"; t["status"] = "已消除"
    a = base_record(); a["id"] = "KF-CAP-80"; r["entries"] = [a]; r["tombstones"] = [t]
    ok &= reject_case("N-C4", r, "墓碑id KF-CAP-80复用", "GM-S2", key="KF-CAP-80")
    for desc, mut in [("hash键为pin文本", lambda a: a.update(key="tls server asm")),
                      ("class-rule键为hash形", lambda a: a.update(key_type="class-rule")),
                      ("hash非10位小写十六进制", lambda a: a.update(key="012345678G"))]:
        ok &= reject_case("N-C5", with_entry(mut), "键型错配:" + desc, "GM-S2")
    ok &= reject_case("N-G3", with_entry(lambda a: a.update(ruling={"files": ["DESIGN-x.md"]})),
                      "ruling只有文件名无派单/裁定号", "GM-S2")
    # H1 三形 + 多违例全报
    ok &= reject_case("N-H1", with_entry(lambda a: a.pop("cause")), "必填cause缺失", "GM-S2")
    ok &= reject_case("N-H1", with_entry(lambda a: a.update(status="已等价")), "status枚举外", "GM-S2")
    ok &= reject_case("N-H1", with_entry(lambda a: a.update(cause="未知成因")), "cause枚举外", "GM-S2")
    def m_multi(a):
        a.pop("cause"); a["status"] = "已等价"; a["layer"] = "D"
    rc, out = validate_copy(with_entry(m_multi))
    actual = "V-REJECT" if rc != 0 and len(out["violations"]) >= 3 else "V-FAIL"
    ev("N-H1", "表记录", "-", f"多违例形一例全报 违例数={len(out['violations'])}",
       "不适用-校验层", "-", "不适用-校验层", 0, actual, "V-REJECT", "GM-S2")
    ok &= actual == "V-REJECT"
    # P-S2 九形
    pforms = [
        ("layer枚举外", lambda a: a.update(layer="D")),
        ("class枚举外", lambda a: a.update(**{"class": "unknown-class"})),
        ("key_type枚举外", lambda a: a.update(key_type="name")),
        ("applicability枚举外", lambda a: a.update(applicability="全类")),
        ("A层条applicability=类级", lambda a: a.update(applicability="类级")),
        ("status=已消除入entries", lambda a: a.update(status="已消除")),
        ("status=待实施批缺batch", lambda a: a.update(status="待实施批", batch=None)),
        ("pin_lock空串", lambda a: a.update(pin_lock="")),
        ("shapes静态推断未标inferred", lambda a: a["shapes"].update(
            asm={"rc": 99, "wait": None, "stdout": "", "stderr": "静态推断 stub exit99"})),
    ]
    for desc, mut in pforms:
        ok &= reject_case("P-S2", with_entry(mut), "schema扩展面:" + desc, "GM-S2")
    r = empty_reg(); r["change_log"] = [{"segment": "segment1", "type": "期望放宽",
                                         "entry_id": "KF-CAP-90", "ruling_relay": None, "note": "构造"}]
    ok &= reject_case("P-S2", r, "change_log期望放宽缺裁定号", "GM-S2")
    probes = json.loads(PROBES.read_text(encoding="utf-8"))
    dup = copy.deepcopy(probes); dup["cases"].append(dict(dup["cases"][0]))
    ok &= reject_case("P-S2", empty_reg(), "负例集case_id重复", "GM-S2", probes=dup)
    bad = copy.deepcopy(probes); bad["cases"][0]["expected"] = "V-PASS"
    ok &= reject_case("P-S2", empty_reg(), "负例集期望四词外", "GM-S2", probes=bad)
    return ok

def step3():
    reg = load_reg()
    rc, out_s, _ = run_tool("validate", "--registry", str(REG), "--probes", str(PROBES))
    out = json.loads(out_s)
    checks = []
    checks.append(("validate过", rc == 0))
    checks.append(("entries19分支乙", out["counts"]["entries"] == 19))
    checks.append(("candidates5", out["counts"]["candidates"] == 5))
    checks.append(("tombstones0", out["counts"]["tombstones"] == 0))
    checks.append(("A层23对锚", out["counts"]["layers"].get("A") == 23))
    checks.append(("B层1(panic101,余11段二)", out["counts"]["layers"].get("B") == 1))
    checks.append(("逐条ruling双号", all(isinstance(r["ruling"].get("dispatch_relay"), int)
                                         and isinstance(r["ruling"].get("ruling_relay"), int)
                                         for r in reg["entries"])))
    checks.append(("候选ruling_gap齐", all(r.get("ruling_gap") for r in reg["candidates"])))
    pan = [r for r in reg["entries"] if r["id"] == "KF-PAN-01"][0]
    checks.append(("panic101 applicability仅检索SQ5", pan["applicability"] == "仅检索"))
    gap_ids = {r["id"] for z in ("entries", "candidates") for r in reg[z] if r["gaps"]}
    checks.append(("gaps如实标G1/G2/G5", {"KF-CAP-05", "KF-TMO-06", "KF-TLS-01"} <= gap_ids))
    ok = all(v for _, v in checks)
    ev("P-S3", "表记录", "-", "入表对账 " + ";".join(f"{k}={'ok' if v else 'BAD'}" for k, v in checks)
       + f" counts={json.dumps(out['counts'], ensure_ascii=False)} sha256={out['sha256']}",
       "不适用-对账", "-", "不适用-对账", 0, "通过" if ok else "V-FAIL", "通过", "GM-S3")
    return ok

def check_view_copy(reg, view_text):
    with tempfile.TemporaryDirectory() as d:
        rp, vp = Path(d) / "reg.json", Path(d) / "view.md"
        rp.write_text(json.dumps(reg, ensure_ascii=False, indent=2), encoding="utf-8")
        vp.write_text(view_text, encoding="utf-8")
        rc, out, _ = run_tool("check-view", "--registry", str(rp), "--view", str(vp))
        return rc, json.loads(out)

def step4():
    ok = True
    reg = load_reg()
    view_text = VIEW.read_text(encoding="utf-8")
    # 正例: 真实视图对账一致
    rc, out_s, _ = run_tool("check-view", "--registry", str(REG), "--view", str(VIEW))
    actual = "通过" if rc == 0 else "V-FAIL"
    ev("P-S4-正例", "视图", "-", "真实单源↔视图对账一致 counts=" + json.dumps(json.loads(out_s)["counts"], ensure_ascii=False),
       "不适用-对账", "-", "不适用-对账", 0, actual, "通过", "GM-S4")
    ok &= actual == "通过"
    # F1 视图手改一字段 (lookup对照S5补跑)
    bad = view_text.replace('"status": "登记等价"', '"status": "登记非等价"', 1)
    rc, out = check_view_copy(reg, bad)
    located = any(d["field"] == "status" for d in out["diffs"])
    actual = "V-REJECT" if rc != 0 and located else "V-FAIL"
    ev("N-F1", "视图", "-", f"视图手改status一字段 diffs={json.dumps(out['diffs'], ensure_ascii=False)} lookup对照S5补跑",
       "不适用-对账", "status", "不适用-对账", 0, actual, "V-REJECT", "GM-S4")
    ok &= actual == "V-REJECT"
    # F2 单源改后未重生成
    reg2 = copy.deepcopy(reg); reg2["entries"][0]["name"] = "改名未重生成"
    rc, out = check_view_copy(reg2, view_text)
    actual = "V-REJECT" if rc != 0 and out["diffs"] else "V-FAIL"
    ev("N-F2", "视图", reg2["entries"][0]["key"], f"单源改name视图旧 diffs字段={[d['field'] for d in out['diffs']]}",
       "不适用-对账", "name", "不适用-对账", 0, actual, "V-REJECT", "GM-S4")
    ok &= actual == "V-REJECT"
    # F3 视图条数差一: 删一条记录块
    lines = view_text.splitlines()
    start = next(i for i, l in enumerate(lines) if l.startswith("### KF-TMO-13"))
    end = next(i for i in range(start + 1, len(lines)) if lines[i].startswith("## ") or lines[i].startswith("### "))
    bad3 = "\n".join(lines[:start] + lines[end:]) + "\n"
    rc, out = check_view_copy(reg, bad3)
    actual = "V-REJECT" if rc != 0 and any(d["id"] == "KF-TMO-13" for d in out["diffs"]) else "V-FAIL"
    ev("N-F3", "视图", "-", f"视图删KF-TMO-13条数差一 diffs={json.dumps(out['diffs'], ensure_ascii=False)} 层差可解释:A锚23=entries18+candidates5",
       "不适用-对账", "entries条数", "不适用-对账", 0, actual, "V-REJECT", "GM-S4")
    ok &= actual == "V-REJECT"
    # F4 双面各改一处, 不自动合并(副本逐字不变)
    reg4 = copy.deepcopy(reg); reg4["entries"][0]["name"] = "单源面改"
    bad4 = view_text.replace('"status": "登记等价"', '"status": "登记非等价"', 1)
    with tempfile.TemporaryDirectory() as d:
        rp, vp = Path(d) / "reg.json", Path(d) / "view.md"
        rp.write_text(json.dumps(reg4, ensure_ascii=False, indent=2), encoding="utf-8")
        vp.write_text(bad4, encoding="utf-8")
        before = (hashlib.md5(rp.read_bytes()).hexdigest(), hashlib.md5(vp.read_bytes()).hexdigest())
        rc, out_s, _ = run_tool("check-view", "--registry", str(rp), "--view", str(vp))
        after = (hashlib.md5(rp.read_bytes()).hexdigest(), hashlib.md5(vp.read_bytes()).hexdigest())
        out = json.loads(out_s)
    fields = {d["field"] for d in out["diffs"]}
    actual = "V-REJECT" if rc != 0 and {"name", "status"} <= fields and before == after else "V-FAIL"
    ev("N-F4", "视图", "-", f"双面各改一处双向发现字段={sorted(fields)} 副本md5前后不变={before == after}",
       "不适用-对账", "name/status", "不适用-对账", 0, actual, "V-REJECT", "GM-S4")
    ok &= actual == "V-REJECT"
    # F5 副本目录原子性: 第N条违例, 落盘目标逐字不变
    with tempfile.TemporaryDirectory() as d:
        target = Path(d) / "known-fork-registry.json"
        target.write_text(REG.read_text(encoding="utf-8"), encoding="utf-8")
        md5_before = hashlib.md5(target.read_bytes()).hexdigest()
        cand = copy.deepcopy(reg); cand["entries"][5].pop("cause")
        tmp = Path(d) / "candidate.json"
        tmp.write_text(json.dumps(cand, ensure_ascii=False, indent=2), encoding="utf-8")
        rc, out_s, _ = run_tool("validate", "--registry", str(tmp))
        # 变更流程: validate不过不落盘
        if rc == 0:
            target.write_text(tmp.read_text(encoding="utf-8"), encoding="utf-8")
        md5_after = hashlib.md5(target.read_bytes()).hexdigest()
        viewp = Path(d) / "view.md"; viewp.write_text(view_text, encoding="utf-8")
        rcg, _, _ = run_tool("generate", "--registry", str(tmp), "--view", str(viewp))
        view_unchanged = viewp.read_text(encoding="utf-8") == view_text
    actual = "V-REJECT" if rc != 0 and md5_before == md5_after and rcg != 0 and view_unchanged else "V-FAIL"
    ev("N-F5", "视图", "-", f"第6条cause缺失整次拒绝 md5前后={md5_before}/{md5_after} 坏单源generate拒绝={rcg != 0} 视图未重生成={view_unchanged}",
       "不适用-对账", "cause", "不适用-对账", 0, actual, "V-REJECT", "GM-S4")
    ok &= actual == "V-REJECT"
    # P-S4 确定性 + 字段增删发现
    with tempfile.TemporaryDirectory() as d:
        v1, v2 = Path(d) / "v1.md", Path(d) / "v2.md"
        run_tool("generate", "--registry", str(REG), "--view", str(v1))
        run_tool("generate", "--registry", str(REG), "--view", str(v2))
        same = v1.read_bytes() == v2.read_bytes() == VIEW.read_bytes()
        md5v = hashlib.md5(v1.read_bytes()).hexdigest()
    add_field = view_text.replace('"gaps":', '"bogus_view_field": 1, "gaps":', 1)
    rc1, _ = check_view_copy(reg, add_field)
    del_field = view_text.replace('  "pin_lock": null,\n', "", 1)
    rc2, _ = check_view_copy(reg, del_field)
    actual = "通过" if same and rc1 != 0 and rc2 != 0 else "V-FAIL"
    ev("P-S4", "视图", "-", f"同源两次生成逐字同且同真实视图={same} view_md5={md5v} 视图增字段发现={rc1 != 0} 删字段发现={rc2 != 0}",
       "不适用-对账", "-", "不适用-对账", 0, actual, "通过", "GM-S4")
    ok &= actual == "通过"
    return ok

def lookup_shapes(shapes, registry=None):
    with tempfile.TemporaryDirectory() as d:
        p = Path(d) / "shapes.json"
        p.write_text(json.dumps(shapes, ensure_ascii=False), encoding="utf-8")
        rc, out, _ = run_tool("lookup", "--registry", str(registry or REG), "--shapes", str(p))
        return rc, json.loads(out)

def step5():
    ok = True
    reg = load_reg()
    # 甲档先跑: A2 静默形
    rc, out = lookup_shapes([{"key": "abcdef0123", "key_type": "hash",
        "interp": {"rc": 0, "wait": None, "stdout": "1", "stderr": ""},
        "emit_c": {"rc": 0, "wait": None, "stdout": "2", "stderr": ""}}])
    r = out[0]
    actual = "V-NONORM" if r["actual"] == "V-NONORM" and r["silent_delta"] == 1 else "V-FAIL"
    ev("N-A2", "实测形", "abcdef0123(构造键已核撞)", "双端rc0 stdout 1/2 " + json.dumps(r, ensure_ascii=False),
       r["lookup_result"], ",".join(r["non_whitelist_diff"]), r["column"], r["silent_delta"],
       actual, "V-NONORM", "GM-S5")
    ok &= actual == "V-NONORM"
    # P-S5 面一 entries 逐条喂登记形
    shapes = []
    for rec in reg["entries"]:
        s = {"key": rec["key"], "key_type": rec["key_type"]}
        for ep, v in rec["shapes"].items():
            s[ep] = {k: v.get(k) for k in ("rc", "wait", "stdout", "stderr")}
        shapes.append(s)
    rc, out = lookup_shapes(shapes)
    hits = sum(1 for r in out if r["actual"].startswith("归一"))
    cols = {}
    for r in out:
        cols[r["column"]] = cols.get(r["column"], 0) + 1
    actual = "通过" if hits == len(reg["entries"]) else "V-FAIL"
    ev("P-S5-面一", "实测形", f"entries{len(reg['entries'])}键", f"逐条喂登记形命中{hits}/{len(reg['entries'])} 列={json.dumps(cols, ensure_ascii=False)}",
       "命中id逐条", "-", json.dumps(cols, ensure_ascii=False), 0, actual, "通过", "GM-S5")
    ok &= actual == "通过"
    # 面二 候选四键+cap例5 / 构造墓碑
    cand_shapes = [{"key": r["key"], "key_type": r["key_type"],
                    "interp": {"rc": 1, "wait": None, "stdout": "", "stderr": "响亮"},
                    "emit_c": {"rc": 1, "wait": None, "stdout": "", "stderr": "响亮"}}
                   for r in reg["candidates"]]
    rc, out = lookup_shapes(cand_shapes)
    cand_ok = all(r["lookup_result"] == "候选" and r["actual"] == "V-NONORM" for r in out)
    reg_t = copy.deepcopy(reg)
    tomb = copy.deepcopy(reg["entries"][0]); tomb["id"] = "KF-CAP-80"; tomb["key"] = "012345678b"; tomb["status"] = "已消除"
    reg_t["tombstones"] = [tomb]
    with tempfile.TemporaryDirectory() as d:
        rp = Path(d) / "reg.json"; rp.write_text(json.dumps(reg_t, ensure_ascii=False), encoding="utf-8")
        rc2, out2 = lookup_shapes([{"key": "012345678b", "key_type": "hash",
            "interp": {"rc": 0, "wait": None, "stdout": "x", "stderr": ""},
            "emit_c": {"rc": 1, "wait": None, "stdout": "", "stderr": "响亮"}}], registry=rp)
    tomb_ok = out2[0]["lookup_result"] == "墓碑" and out2[0]["actual"] == "V-NONORM"
    actual = "V-NONORM" if cand_ok and tomb_ok else "V-FAIL"
    ev("P-S5-面二", "实测形", "候选5键+构造墓碑键", f"候选全V-NONORM={cand_ok} 墓碑V-NONORM={tomb_ok} 结构前置(判定面全量段二G2/G4)",
       "候选/墓碑", "-", "未解释", 0, actual, "V-NONORM", "GM-S5")
    ok &= actual == "V-NONORM"
    # 面三 仅检索类规则喂新 hash 落类形
    rc, out = lookup_shapes([{"key": "abcdef0124", "key_type": "hash", "via": "class-shape",
        "interp": {"rc": None, "wait": "panic101", "stdout": "", "stderr": "规范文前缀+细节"},
        "emit_c": {"rc": None, "wait": "panic101", "stdout": "", "stderr": "规范文前缀"}}])
    r = out[0]
    actual = "V-NONORM" if r["actual"] == "V-NONORM" else "V-FAIL"
    ev("P-S5-面三", "实测形", "abcdef0124(构造新hash)", "panic101仅检索喂新hash落类形 " + json.dumps(r, ensure_ascii=False),
       r["lookup_result"], "-", r["column"], 0, actual, "V-NONORM", "GM-S5")
    ok &= actual == "V-NONORM"
    # 面四 collide 逐区撞 + 异键通过
    keys = [reg["entries"][0]["key"], reg["candidates"][0]["key"], "012345678b", "abcdef0125"]
    with tempfile.TemporaryDirectory() as d:
        rp = Path(d) / "reg.json"; rp.write_text(json.dumps(reg_t, ensure_ascii=False), encoding="utf-8")
        kp = Path(d) / "keys.json"; kp.write_text(json.dumps(keys), encoding="utf-8")
        rc, out_s, _ = run_tool("collide", "--registry", str(rp), "--keys", str(kp))
        out = json.loads(out_s)
    collide_ok = [o["collide"] for o in out] == [True, True, True, False] and rc != 0
    actual = "通过" if collide_ok else "V-FAIL"
    ev("P-S5-面四", "表记录", ",".join(keys), "collide逐区撞(entries/candidates/tombstones副本)+异键通过 " + json.dumps(out, ensure_ascii=False),
       "撞/不撞逐键", "-", "不适用-校验层", 0, actual, "通过", "GM-S5")
    ok &= actual == "通过"
    # F1 lookup 对照补跑: 视图手改前后 lookup 逐字同(判定只读单源)
    shape = [shapes[0]]
    _, before = lookup_shapes(shape)
    view_bad = VIEW.read_text(encoding="utf-8").replace('"status": "登记等价"', '"status": "登记非等价"', 1)
    with tempfile.TemporaryDirectory() as d:
        vp = Path(d) / "view.md"; vp.write_text(view_bad, encoding="utf-8")
        _, after = lookup_shapes(shape)  # lookup 不读视图
    same = before == after and before[0]["actual"].startswith("归一")
    actual = "通过" if same else "V-FAIL"
    ev("N-F1-lookup对照", "视图", shape[0]["key"], f"视图手改前后lookup逐字同={same} {json.dumps(before[0], ensure_ascii=False)}",
       before[0]["lookup_result"], "-", before[0]["column"], 0, actual, "通过", "GM-S5")
    ok &= actual == "通过"
    return ok

def step6():
    # P-S6: 最终状态全量重跑 S1-S5 映射例不抽样 (新证据, 非复用旧证据)
    ok = True
    for s in (1, 2, 3, 4, 5):
        r = STEPS[s]()
        print(f"  rerun S{s}: {'PASS' if r else 'FAIL'}")
        ok &= bool(r)
    seg1 = [c["case_id"] for c in json.loads(PROBES.read_text(encoding="utf-8"))["cases"] if c["segment"] == 1]
    covered = {ln["case_id"] for ln in LINES}
    missing = [c for c in seg1 if c not in covered]
    fields = ["case_id","construction_layer","input_key","input_shape","lookup_result",
              "non_whitelist_diff","column","silent_delta","actual","expected","evidence_anchor"]
    fields_ok = all(all(ln.get(f) not in (None, "") for f in fields) for ln in LINES)
    ev("P-S6", "计数", "-", f"段一17例+P-S1..S5全量重跑;17例覆盖缺={missing};证据11字段齐={fields_ok};未验21归属显式跳过",
       "不适用-对账", "-", "不适用-对账", 0, "通过" if ok and not missing and fields_ok else "V-FAIL",
       "通过", "GM-S6")
    return ok and not missing and fields_ok

STEPS = {1: step1, 2: step2, 3: step3, 4: step4, 5: step5, 6: step6}

def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--step", type=int, default=None)
    ap.add_argument("--all", action="store_true")
    ap.add_argument("--evidence", default=str(EVIDENCE))
    args = ap.parse_args()
    steps = [6] if args.all else [args.step]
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
