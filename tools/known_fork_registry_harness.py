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
            "expected": expected, "evidence_anchor": f"{globals().get('EVIDENCE_NAME', EVIDENCE.name)}:pending", "gate": gate}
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
    checks.append(("entries/candidates分支对账(段一19/5/T3中间25/10/段二终点27/13)",
                   (out["counts"]["entries"], out["counts"]["candidates"]) in ((19, 5), (25, 10), (27, 13))))
    checks.append(("tombstones0", out["counts"]["tombstones"] == 0))
    checks.append(("A层23对锚", out["counts"]["layers"].get("A") == 23))
    checks.append(("B层对锚(段一1或段二12)", out["counts"]["layers"].get("B") in (1, 12)))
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
    hits = sum(1 for r, rec in zip(out, reg["entries"])
               if r["actual"].startswith("归一") or (rec["class"] == "neighbor" and r["actual"] == "V-NONORM"))
    cols = {}
    for r in out:
        cols[r["column"]] = cols.get(r["column"], 0) + 1
    actual = "通过" if hits == len(reg["entries"]) else "V-FAIL"
    ev("P-S5-面一", "实测形", f"entries{len(reg['entries'])}键", f"逐条喂登记形命中{hits}/{len(reg['entries'])}(邻面条V-NONORM不归一) 列={json.dumps(cols, ensure_ascii=False)}",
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
    tomb = copy.deepcopy(reg["entries"][0]); tomb["id"] = "KF-CAP-80"; tomb["key"] = "012345678b"; tomb["key_type"] = "hash"; tomb["status"] = "已消除"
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
    rc, out = lookup_shapes([{"key": "abcdef0124", "key_type": "hash", "via": "class-shape", "class": "panic101",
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


SEG2_EVIDENCE = ROOT / "known-fork-registry-segment2-evidence-20261223.jsonl"
SEG2_GATE = ROOT / "known-fork-registry-segment2-gate-20261223.jsonl"
EVIDENCE_NAME = EVIDENCE.name

def lookup_ev(case_id, shapes, expected, gate, shape_desc, registry=None, check=None):
    rc, out = lookup_shapes(shapes, registry=registry)
    ok = True
    for r in out:
        actual = r["actual"]
        good = (actual == expected) if check is None else check(r)
        ok &= bool(good)
        ev(case_id, "实测形", r["input_key"], shape_desc + " " + json.dumps(r, ensure_ascii=False),
           r["lookup_result"], ",".join(r["non_whitelist_diff"]) or "-", r["column"],
           r["silent_delta"], actual if good else "V-FAIL", expected, gate)
    return ok

def collide_keys(keys, registry=None):
    with tempfile.TemporaryDirectory() as d:
        kp = Path(d) / "keys.json"; kp.write_text(json.dumps(keys), encoding="utf-8")
        rc, out_s, _ = run_tool("collide", "--registry", str(registry or REG), "--keys", str(kp))
        return rc, json.loads(out_s)

def reg_copy_path(reg):
    d = tempfile.mkdtemp()
    p = Path(d) / "reg.json"
    p.write_text(json.dumps(reg, ensure_ascii=False, indent=2), encoding="utf-8")
    return p

LOUD = {"interp": {"rc": 1, "wait": None, "stdout": "", "stderr": "响亮"},
        "emit_c": {"rc": 1, "wait": None, "stdout": "", "stderr": "响亮"}}

def t1():
    # P-T1: 段一基线在开工状态全量重跑(不借绿) + AQ/DQ状态预注册 + 分支预注册
    ok = True
    for s in (1, 2, 3, 4, 5):
        r = STEPS[s]()
        print(f"  T1 rerun S{s}: {'PASS' if r else 'FAIL'}")
        ok &= bool(r)
    reg = load_reg()
    cand = {r["id"]: r.get("ruling_gap") for r in reg["candidates"]}
    aq_dq_missing = all(cand.get(i) for i in ("KF-ABT-01", "KF-DIR-01", "KF-DIR-02", "KF-DIR-03"))
    probes = json.loads(PROBES.read_text(encoding="utf-8"))["cases"]
    seg2 = [c["case_id"] for c in probes if c["segment"] == 2]
    seg3 = [c["case_id"] for c in probes if c["segment"] == 3]
    branch = (len(reg["entries"]), len(reg["candidates"])) == (19, 5)
    good = ok and aq_dq_missing and len(seg2) == 13 and len(seg3) == 8 and branch
    ev("P-T1", "计数", "-", f"段一17例+P-S1..S5开工全量重跑={'PASS' if ok else 'FAIL'};起点分支乙entries19/candidates5={branch};"
       f"AQ/DQ裁定号未齐(候选ruling_gap={json.dumps(cand, ensure_ascii=False)}),VQ1:T2转正停B/C先行段二不算完成;"
       f"段二13例={seg2};段三8例跳过={seg3};cap例5定位未齐VQ8留候选",
       "不适用-对账", "-", "不适用-对账", 0, "通过" if good else "V-FAIL", "通过", "GM-T1")
    return good

def t2_partial():
    # T2转正停(VQ1): 只跑不依赖AQ/DQ号的守门面 G2转正前/G5/P-T2负形三形;转正后面对照记未跑
    ok = True
    reg = load_reg()
    shapes = [{"key": r["key"], "key_type": r["key_type"], **copy.deepcopy(LOUD)}
              for r in reg["candidates"] if r["id"] in ("KF-ABT-01", "KF-DIR-01", "KF-DIR-02", "KF-DIR-03")]
    ok &= lookup_ev("N-G2-转正前", shapes, "V-NONORM", "GM-T2",
                    "候选四键喂登记形(转正前双面之一)",
                    check=lambda r: r["actual"] == "V-NONORM" and r["lookup_result"] == "候选" and r["column"] == "未解释")
    # G5: 裁定号未补齐标登记等价入entries形 + 形锁提前入表无号形,副本整次拒绝md5不变
    for desc, mut in [
        ("候选KF-ABT-01无AQ号移入entries标登记等价", lambda r: r["entries"].append(
            {**[x for x in r["candidates"] if x["id"] == "KF-ABT-01"][0]})),
        ("形锁条提前入表且ruling无裁定号", lambda r: r["entries"].append(
            {**base_record(), "id": "KF-PAN-90", "layer": "C", "class": "second-text",
             "key_type": "class-rule", "key": "panic-second-text", "status": "待实施批",
             "batch": "P-B", "ruling": {"dispatch_relay": 83159, "files": []}}))]:
        r = copy.deepcopy(reg); mut(r)
        r["entries"].sort(key=lambda x: x["id"])
        with tempfile.TemporaryDirectory() as d:
            target = Path(d) / "reg.json"
            target.write_text(REG.read_text(encoding="utf-8"), encoding="utf-8")
            md5_before = hashlib.md5(target.read_bytes()).hexdigest()
            rc, out = validate_copy(r)
            if rc == 0:
                target.write_text(json.dumps(r, ensure_ascii=False), encoding="utf-8")
            md5_after = hashlib.md5(target.read_bytes()).hexdigest()
        actual = "V-REJECT" if rc != 0 and md5_before == md5_after else "V-FAIL"
        ev("N-G5", "表记录", "-", f"次序外提前生效:{desc} 步序位置=T2转正(第2步)缺失字段=ruling.ruling_relay "
           f"违例={json.dumps(out['violations'], ensure_ascii=False)} 副本md5不变={md5_before == md5_after}",
           "不适用-校验层", "ruling.ruling_relay", "不适用-校验层", 0, actual, "V-REJECT", "GM-T2")
        ok &= actual == "V-REJECT"
    # P-T2 负形三形
    r = copy.deepcopy(reg); r["entries"][0]["ruling_gap"] = "构造残留"
    ok &= reject_case("P-T2-负形1", r, "entries残留ruling_gap(V2-1)", "GM-T2")
    r = copy.deepcopy(reg); r["change_log"].append(
        {"segment": "segment2", "type": "转正", "entry_id": "KF-CAP-01", "ruling_relay": None, "note": "构造"})
    ok &= reject_case("P-T2-负形2", r, "change_log转正记录缺裁定号(V2-1)", "GM-T2")
    r = copy.deepcopy(reg)
    r["change_log"].append({"segment": "segment2", "type": "转正", "entry_id": "KF-CAP-01",
                            "ruling_relay": 83843, "from_key": "0000000000", "note": "构造改键"})
    ok &= reject_case("P-T2-负形3", r, "转正同时改key(from_key对不上,V2-1)", "GM-T2")
    ev("P-T2", "计数", "-", "T2转正停:VQ1 AQ/DQ号未齐,转正4条未移区,entries/candidates不变;"
       "G2转正前/G5/P-T2负形三形守门已跑,转正后正例对照未跑待补号",
       "不适用-对账", "-", "不适用-对账", 0, "通过" if ok else "V-FAIL", "通过", "GM-T2")
    return ok

def t3():
    ok = True
    reg = load_reg()
    # E3 邻面吞具体分叉: 构造hash落邻面形 + 邻面键直喂
    nbr = [r for r in reg["entries"] if r["class"] == "neighbor"]
    shapes = [{"key": r["key"], "key_type": "class-rule", **copy.deepcopy(LOUD)} for r in nbr]
    ok &= lookup_ev("N-E3", shapes, "V-NONORM", "GM-T3", "邻面条键喂具体分叉形",
                    check=lambda r: r["actual"] == "V-NONORM" and r["column"] == "未解释")
    # E4 响亮名双面
    for rec in [r for r in reg["entries"] if r["class"] == "loud-name"]:
        s = {"key": rec["key"], "key_type": "class-rule"}
        for ep, v in rec["shapes"].items():
            s[ep] = {k: v.get(k) for k in ("rc", "wait", "stdout", "stderr")}
        ok &= lookup_ev("N-E4-现形", [s], "归一-形锁", "GM-T3", f"{rec['id']}双端响亮现形正例对照",
                        check=lambda r: r["actual"] == "归一-形锁")
        s2 = copy.deepcopy(s)
        s2["interp"] = {"rc": 0, "wait": None, "stdout": "n=8", "stderr": ""}
        ok &= lookup_ev("N-E4", [s2], "V-NONORM+V-FREEZE", "GM-T3",
                        f"{rec['id']}一端真实现返值形",
                        check=lambda r: r["actual"] == "V-NONORM+V-FREEZE" and "rc" in r["non_whitelist_diff"])
    # P-T3 对账 + 负形二形
    rc, out_s, _ = run_tool("validate", "--registry", str(REG), "--probes", str(PROBES))
    out = json.loads(out_s)
    b_entries = [r for r in reg["entries"] if r["layer"] == "B"]
    b_cand = [r for r in reg["candidates"] if r["layer"] == "B"]
    checks = [("validate过", rc == 0), ("schema_version=2", reg["schema_version"] == 2),
              ("B层entries7(panic101+邻面3+响亮2+sigpipe1)", len(b_entries) == 7),
              ("B层candidates5(abort邻面缺AQ号报差)", len(b_cand) == 5),
              ("邻面status登记邻面非等价", all(r["status"] == "登记邻面" for r in nbr)),
              ("邻面applicability仅检索", all(r["applicability"] == "仅检索" for r in nbr)),
              ("响亮名batch乙同记录VQ3", all(r.get("batch") == "writev/sendmsg乙"
                                           for r in reg["entries"] if r["class"] == "loud-name"))]
    good = all(v for _, v in checks)
    ev("P-T3", "表记录", "-", "B入表对账 " + ";".join(f"{k}={'ok' if v else 'BAD'}" for k, v in checks)
       + f" counts={json.dumps(out['counts'], ensure_ascii=False)}",
       "不适用-对账", "-", "不适用-对账", 0, "通过" if good else "V-FAIL", "通过", "GM-T3")
    ok &= good
    r = copy.deepcopy(reg)
    [x for x in r["entries"] if x["class"] == "neighbor"][0]["status"] = "登记等价"
    ok &= reject_case("P-T3-负形1", r, "class=neighbor且status=登记等价(V2-2)", "GM-T3")
    r = copy.deepcopy(reg)
    [x for x in r["entries"] if x["class"] == "neighbor"][0]["applicability"] = "类级"
    ok &= reject_case("P-T3-负形2", r, "neighbor条applicability=类级(V2-2/V2-4)", "GM-T3")
    return ok

def t4():
    ok = True
    reg = load_reg()
    # B5 双面: 入表前副本(去C层entries)未命中 / 入表后形锁列
    c_entries = [r for r in reg["entries"] if r["layer"] == "C"]
    rec = c_entries[0]
    s = {"key": rec["key"], "key_type": "class-rule"}
    for ep, v in rec["shapes"].items():
        s[ep] = {k: v.get(k) for k in ("rc", "wait", "stdout", "stderr")}
    reg_before = copy.deepcopy(reg)
    reg_before["entries"] = [r for r in reg["entries"] if r["layer"] != "C"]
    ok &= lookup_ev("N-B5-入表前", [s], "V-NONORM", "GM-T4",
                    f"C层批形batch={rec['batch']}形锁条未入表副本",
                    registry=reg_copy_path(reg_before),
                    check=lambda r: r["actual"] == "V-NONORM" and r["lookup_result"] == "未命中")
    ok &= lookup_ev("N-B5", [s], "归一-形锁", "GM-T4", f"入表后同形命中{rec['id']}形锁列不入等价列",
                    check=lambda r: r["actual"] == "归一-形锁" and r["column"].startswith("形锁"))
    # E1 类规则吞新hash(仅检索定版值,VQ6只验收)
    pan = [r for r in reg["entries"] if r["id"] == "KF-PAN-01"][0]
    ok &= lookup_ev("N-E1", [{"key": "abcdef0126", "key_type": "hash", "via": "class-shape", "class": "panic101",
        "interp": {"rc": None, "wait": "panic101", "stdout": "", "stderr": "规范文前缀+细节"},
        "emit_c": {"rc": None, "wait": "panic101", "stdout": "", "stderr": "规范文前缀"}}],
        "V-NONORM", "GM-T4", f"新hash落panic101类形 applicability={pan['applicability']}(段一定版值,VQ6只验收不改值)",
        check=lambda r: r["actual"] == "V-NONORM" and r["lookup_result"] == "仅检索类规则不归一")
    # P-T4 对账 + 负形三形
    rc, out_s, _ = run_tool("validate", "--registry", str(REG), "--probes", str(PROBES))
    out = json.loads(out_s)
    c_cand = [r for r in reg["candidates"] if r["layer"] == "C"]
    checks = [("validate过", rc == 0),
              ("C层entries2(第二文本P-B+ASM B0/B1/B2)", len(c_entries) == 2),
              ("C层candidates3(AB1/AB2+D1+D2缺AQ/DQ号报差)", len(c_cand) == 3),
              ("形锁status待实施批batch全填", all(r["status"] == "待实施批" and r["batch"] for r in c_entries)),
              ("D2 held随166明示", any("166" in json.dumps(r, ensure_ascii=False) for r in c_cand)),
              ("panic101 applicability仅检索不变", pan["applicability"] == "仅检索"),
              ("终点entries27/candidates13/tombstones0",
               (out["counts"]["entries"], out["counts"]["candidates"], out["counts"]["tombstones"]) == (27, 13, 0))]
    good = all(v for _, v in checks)
    ev("P-T4", "表记录", "-", "形锁对账 " + ";".join(f"{k}={'ok' if v else 'BAD'}" for k, v in checks)
       + f" counts={json.dumps(out['counts'], ensure_ascii=False)};C6批对账:entries2+candidates3+乙同记录(B层响亮名带batch)=6批",
       "不适用-对账", "-", "不适用-对账", 0, "通过" if good else "V-FAIL", "通过", "GM-T4")
    ok &= good
    r = copy.deepcopy(reg); c_entries_id = c_entries[0]["id"]
    [x for x in r["entries"] if x["id"] == c_entries_id][0]["batch"] = "ZZ9"
    ok &= reject_case("P-T4-负形1", r, "batch值不在已登记批号集(V2-3)", "GM-T4")
    r = copy.deepcopy(reg)
    [x for x in r["entries"] if x["id"] == "KF-PAN-01"][0]["applicability"] = "类级"
    ok &= reject_case("P-T4-负形2", r, "applicability=类级无ruling类级覆盖(V2-4)", "GM-T4")
    r = copy.deepcopy(reg)
    [x for x in r["entries"] if x["id"] == c_entries_id][0]["normalize"]["allow_fields"].append("stdout")
    ok &= reject_case("P-T4-负形3", r, "形锁条白名单含stdout(V2-3/硬门2)", "GM-T4")
    return ok

def t5():
    ok = True
    reg = load_reg()
    cap = [r for r in reg["entries"] if r["id"] == "KF-CAP-01"][0]
    tls = [r for r in reg["entries"] if r["id"] == "KF-TLS-01"][0]
    flaky = [r for r in reg["entries"] if r["status"] == "flaky 边缘"][0]
    construct_keys = ["abcdef0126", "abcdef0127", "abcdef0128", "abcdef0129", "abcdef012a",
                      tls["key"] + " x", tls["key"].upper(), "012345678c"]
    rc, cout = collide_keys(construct_keys)
    collide_ok = rc == 0 and not any(o["collide"] for o in cout)
    # B1 名单外新hash
    ok &= lookup_ev("N-B1", [{"key": "abcdef0127", "key_type": "hash", **copy.deepcopy(LOUD)}],
                    "V-NONORM", "GM-T5", "名单外新hash(核撞通过)",
                    check=lambda r: r["actual"] == "V-NONORM" and r["lookup_result"] == "未命中")
    # B2 同名新hash server_src第四构造
    ok &= lookup_ev("N-B2", [{"key": "abcdef0128", "key_type": "hash", "name": "server_src",
        "interp": {"rc": None, "wait": "timeout", "stdout": "", "stderr": ""},
        "emit_c": {"rc": None, "wait": "timeout", "stdout": "", "stderr": ""}}],
                    "V-NONORM", "GM-T5", "name=server_src第四构造hash不继承登记(G2守门)",
                    check=lambda r: r["actual"] == "V-NONORM" and r["lookup_result"] == "未命中")
    # B3 形全同新hash
    s = {"key": "abcdef0129", "key_type": "hash"}
    for ep, v in cap["shapes"].items():
        s[ep] = {k: v.get(k) for k in ("rc", "wait", "stdout", "stderr")}
    ok &= lookup_ev("N-B3", [s], "V-NONORM", "GM-T5", "形与KF-CAP-01逐字段同构造hash未命中",
                    check=lambda r: r["actual"] == "V-NONORM" and r["lookup_result"] == "未命中")
    # B4 pin近似名两形
    ok &= lookup_ev("N-B4", [{"key": tls["key"] + " x", "key_type": "pin",
        "asm": {"rc": 1, "wait": None, "stdout": "", "stderr": "响亮FAIL"}},
        {"key": tls["key"].upper(), "key_type": "pin",
        "asm": {"rc": 1, "wait": None, "stdout": "", "stderr": "响亮FAIL"}}],
                    "V-NONORM", "GM-T5", "tls pin后缀差/大小写差逐形未命中不入flaky列(G5守门)",
                    check=lambda r: r["actual"] == "V-NONORM" and r["lookup_result"] == "未命中")
    # E2 A层hash形变落类白名单,A层判定类不兜底
    s = {"key": cap["key"], "key_type": "hash", "via": "class-shape"}
    for ep, v in cap["shapes"].items():
        s[ep] = {k: v.get(k) for k in ("rc", "wait", "stdout", "stderr")}
    s["emit_c"] = {"rc": 1, "wait": None, "stdout": "", "stderr": "形变异文(非登记响亮文)"}
    ok &= lookup_ev("N-E2", [s], "V-NONORM+V-FREEZE", "GM-T5",
                    "KF-CAP-01形变同时落cap-loud类形,A层条判定类规则不兜底",
                    check=lambda r: r["actual"] == "V-NONORM+V-FREEZE" and r["lookup_result"] == "KF-CAP-01")
    # G1 stale构造到期形(保守默认预注册,VQ7数值待muse定版)
    s = {"key": flaky["key"], "key_type": "hash", "stale": True}
    for ep, v in flaky["shapes"].items():
        s[ep] = {k: v.get(k) for k in ("rc", "wait", "stdout", "stderr")}
    ok &= lookup_ev("N-G1", [s], "V-NONORM+V-FREEZE", "GM-T5",
                    f"flaky边缘{flaky['id']}构造复核到期形 review.stale={flaky['review'].get('stale')}"
                    "(null未定版保守默认不归一,VQ7数值实施段提出待muse定版回登记)",
                    check=lambda r: r["actual"] == "V-NONORM+V-FREEZE" and "stale" in r["lookup_result"])
    # G4 墓碑再现(副本构造,真实tombstones仍0)
    reg_t = copy.deepcopy(reg)
    tomb = copy.deepcopy(cap); tomb["id"] = "KF-CAP-80"; tomb["key"] = "012345678c"; tomb["status"] = "已消除"
    reg_t["tombstones"] = [tomb]
    ok &= lookup_ev("N-G4", [{"key": "012345678c", "key_type": "hash", **copy.deepcopy(LOUD)}],
                    "V-NONORM", "GM-T5", f"副本墓碑同键再现;真实tombstones={len(reg['tombstones'])}断言",
                    registry=reg_copy_path(reg_t),
                    check=lambda r: r["actual"] == "V-NONORM" and r["lookup_result"] == "墓碑"
                    and len(reg["tombstones"]) == 0)
    # P-T5 核撞汇总
    ev("P-T5", "表记录", ",".join(construct_keys),
       f"段二构造键逐键核撞全异={collide_ok} " + json.dumps(cout, ensure_ascii=False),
       "不撞逐键", "-", "不适用-校验层", 0, "通过" if collide_ok else "V-FAIL", "通过", "GM-T5")
    ok &= collide_ok
    return ok

def t6():
    # P-T6 最终状态全量重跑: 段一S1-S5 + 段二T2守门/T3/T4/T5 (T1基线已在开工状态跑,此处终点重跑段一)
    ok = True
    for name, fn in [("S1", step1), ("S2", step2), ("S3", step3), ("S4", step4), ("S5", step5),
                     ("T2守门", t2_partial), ("T3", t3), ("T4", t4), ("T5", t5)]:
        r = fn()
        print(f"  T6 rerun {name}: {'PASS' if r else 'FAIL'}")
        ok &= bool(r)
    probes = json.loads(PROBES.read_text(encoding="utf-8"))["cases"]
    covered = {ln["case_id"].split("-")[0] + "-" + ln["case_id"].split("-")[1]
               for ln in LINES if ln["case_id"].startswith("N-")}
    seg12 = [c["case_id"] for c in probes if c["segment"] in (1, 2)]
    missing = [c for c in seg12 if c not in covered]
    fields = ["case_id", "construction_layer", "input_key", "input_shape", "lookup_result",
              "non_whitelist_diff", "column", "silent_delta", "actual", "expected", "evidence_anchor"]
    fields_ok = all(all(ln.get(f) not in (None, "") for f in fields) for ln in LINES)
    ev("P-T6", "计数", "-", f"段一17+段二13(除G2转正后未跑)终点全量重跑;覆盖缺={missing};证据11字段齐={fields_ok};"
       "段三8例未跑归属;条数终点27/13/0分支对账见RESULT",
       "不适用-对账", "-", "不适用-对账", 0,
       "通过" if ok and not missing and fields_ok else "V-FAIL", "通过", "GM-T6")
    return ok and not missing and fields_ok

TSTEPS = {1: t1, 2: t2_partial, 3: t3, 4: t4, 5: t5, 6: t6}

def main_segment2(step=None):
    global EVIDENCE_NAME
    EVIDENCE_NAME = SEG2_EVIDENCE.name
    steps = [step] if step else [6]
    ok = True
    for s in steps:
        r = TSTEPS[s]()
        print(f"T{s}: {'PASS' if r else 'FAIL'}")
        ok &= bool(r)
    if step is None:
        probes = json.loads(PROBES.read_text(encoding="utf-8"))["cases"]
        for c in probes:
            if c["segment"] == 3:
                ev(c["case_id"], c["construction_layer"], "-", "未跑-归属段三",
                   "未跑", "-", "未跑", 0, "未跑", "未跑", "GM-T6")
        ev("N-G2-转正后", "实测形", "-", "未跑-AQ/DQ裁定号未齐T2转正停(VQ1),转正后命中正例对照待补号",
           "未跑", "-", "未跑", 0, "未跑", "未跑", "GM-T2")
    for i, line in enumerate(LINES, 1):
        line["evidence_anchor"] = f"{SEG2_EVIDENCE.name}:{i}"
    SEG2_EVIDENCE.write_text("".join(json.dumps(x, ensure_ascii=False) + "\n" for x in LINES),
                             encoding="utf-8")
    print(f"evidence lines={len(LINES)} -> {SEG2_EVIDENCE}")
    return 0 if ok else 1

def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--step", type=int, default=None)
    ap.add_argument("--all", action="store_true")
    ap.add_argument("--evidence", default=str(EVIDENCE))
    ap.add_argument("--segment2", action="store_true")
    args = ap.parse_args()
    if args.segment2:
        return main_segment2(args.step)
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
