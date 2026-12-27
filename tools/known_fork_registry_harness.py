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
    checks.append(("entries/candidates 终点23/0(86837 KF-NBR-07退役)",
                   (out["counts"]["entries"], out["counts"]["candidates"]) == (23, 0)))
    checks.append(("tombstones18(DIR01..04+ABT-01/02+CAP01..05+PAN-02+ASM-01+NBR-02/03/06/07/08退役)", out["counts"]["tombstones"] == 18))
    checks.append(("A层24对锚(84911增KF-TMO-14)", out["counts"]["layers"].get("A") == 24))
    checks.append(("B层12对锚全入entries", out["counts"]["layers"].get("B") == 12
                   and all(r["layer"] != "B" for r in reg["candidates"])))
    checks.append(("逐条ruling双号", all(isinstance(r["ruling"].get("dispatch_relay"), int)
                                         and isinstance(r["ruling"].get("ruling_relay"), int)
                                         for r in reg["entries"])))
    checks.append(("候选ruling_gap齐", all(r.get("ruling_gap") for r in reg["candidates"])))
    pan = [r for r in reg["entries"] if r["id"] == "KF-PAN-01"][0]
    checks.append(("panic101 applicability类级SQ5明示85892", pan["applicability"] == "类级"
                   and pan["ruling"].get("class_level_coverage") is True
                   and pan["ruling"].get("class_level_ruling_relay") == 85892))
    gap_ids = {r["id"] for z in ("entries", "candidates") for r in reg[z] if r["gaps"]}
    checks.append(("gaps如实标G2等(G1/G5随四法消除)", {"KF-TMO-06", "KF-TLS-01"} <= gap_ids
                   and "KF-CAP-05" not in gap_ids))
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
    ev("N-F3", "视图", "-", f"视图删KF-TMO-13条数差一 diffs={json.dumps(out['diffs'], ensure_ascii=False)} 层差可解释:A锚24全入entries(cap例5已转正84169,KF-TMO-14增84911)",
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

def materialize_eps(rec):
    """登记形 -> 可喂实测形。SQ5 类级条 shapes.stderr 是规范前缀
    +可选后缀的描述文(后缀形在 stderr_suffix_pattern),喂回前物化
    为真实形:有后缀正则的端带 block 后缀,其余端规范文整行。"""
    eps = {ep: {k: v.get(k) for k in ("rc", "wait", "stdout", "stderr")}
           for ep, v in rec["shapes"].items()}
    if rec.get("applicability") == "类级":
        for ep, v in rec["shapes"].items():
            canon = (v.get("stderr", "") or "").split("+")[0]
            eps[ep]["stderr"] = canon + (" (block 3 @ 16 + 8)\n"
                                         if v.get("stderr_suffix_pattern") else "\n")
    return eps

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
        s.update(materialize_eps(rec))  # SQ5类级条描述文物化真实形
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
    reg_c = copy.deepcopy(reg)
    cand_rec = copy.deepcopy(reg["entries"][0]); cand_rec["id"] = "KF-CAP-81"
    cand_rec["key"] = "012345678d"; cand_rec["key_type"] = "hash"; cand_rec["ruling_gap"] = "构造候选"
    reg_c["candidates"] = [cand_rec]
    cand_shapes = [{"key": "012345678d", "key_type": "hash",
                    "interp": {"rc": 1, "wait": None, "stdout": "", "stderr": "响亮"},
                    "emit_c": {"rc": 1, "wait": None, "stdout": "", "stderr": "响亮"}}]
    with tempfile.TemporaryDirectory() as d:
        rp = Path(d) / "reg.json"; rp.write_text(json.dumps(reg_c, ensure_ascii=False), encoding="utf-8")
        rc, out = lookup_shapes(cand_shapes, registry=rp)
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
    ev("P-S5-面二", "实测形", "构造候选1键(真表candidates0)+构造墓碑键", f"候选全V-NONORM={cand_ok} 墓碑V-NONORM={tomb_ok} 结构前置(判定面全量段二G2/G4)",
       "候选/墓碑", "-", "未解释", 0, actual, "V-NONORM", "GM-S5")
    ok &= actual == "V-NONORM"
    # 面三 SQ5类级: 新hash落panic101类形归一(85892明示,查形门)
    rc, out = lookup_shapes([{"key": "abcdef0124", "key_type": "hash", "via": "class-shape", "class": "panic101",
        "interp": {"rc": 229, "wait": None, "stdout": "", "stderr": "PANIC: code=101 memory access out of bounds (block 3 @ 16 + 8)\n"},
        "emit_c": {"rc": 229, "wait": None, "stdout": "", "stderr": "PANIC: code=101 memory access out of bounds\n"}}])
    r = out[0]
    actual = "归一-登记等价" if r["actual"] == "归一-登记等价" else "V-FAIL"
    ev("P-S5-面三", "实测形", "abcdef0124(构造新hash)", "panic101类级喂新hash落类形归一SQ5 " + json.dumps(r, ensure_ascii=False),
       r["lookup_result"], "-", r["column"], 0, actual, "归一-登记等价", "GM-S5")
    ok &= actual == "归一-登记等价"
    # 面四 collide 逐区撞 + 异键通过
    reg_t["candidates"] = [cand_rec]
    keys = [reg["entries"][0]["key"], "012345678d", "012345678b", "abcdef0125"]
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
    # P-T1 闭合口径(83929): AQ83243/DQ83278补号状态+13/8归属+终点分支预注册核对
    # (段一17例+P-S1..S5全量重跑在T6终点跑,不在此重复借绿/重复留行)
    reg = load_reg()
    probes = json.loads(PROBES.read_text(encoding="utf-8"))["cases"]
    seg2 = [c["case_id"] for c in probes if c["segment"] == 2]
    seg3 = [c["case_id"] for c in probes if c["segment"] == 3]
    aq = [r["id"] for r in reg["entries"] if r["ruling"].get("ruling_relay") == 83243]
    dq = [r["id"] for r in reg["entries"] if r["ruling"].get("ruling_relay") == 83278]
    vq7 = [r["id"] for r in reg["entries"]
           if r["review"].get("stale") == 2 and r["review"].get("consecutive_red") == 3]
    checks = [("终点23/0/18(86837 KF-NBR-07退役)", (len(reg["entries"]), len(reg["candidates"]), len(reg["tombstones"])) == (23, 0, 18)),
              ("AQ83243条2(NBR-04/05;ABT-01/02+NBR-06/07/08已退役)", len(aq) == 2), ("DQ83278条1(DIR-05;01..04已退役)", len(dq) == 1),
              ("AQ/DQ在册closure_relay=83929", all(r["ruling"].get("closure_relay") == 83929
                   for r in reg["entries"] if r["id"] in aq + dq)),
              ("entries无ruling_gap残留", all(not r.get("ruling_gap") for r in reg["entries"])),
              ("cap例5已退役墓碑84756", any(r["id"] == "KF-CAP-05" for r in reg["tombstones"])
               and reg["candidates"] == []),
              ("VQ7定版stale=2/连红=3条5(flaky4+tls1)", vq7 == ["KF-TLS-01", "KF-TMO-11", "KF-TMO-12", "KF-TMO-13", "KF-TMO-14"]),
              ("段二13例", len(seg2) == 13), ("段三8例跳过", len(seg3) == 8)]
    good = all(v for _, v in checks)
    ev("P-T1", "计数", "-", "段二闭合预注册核对 " + ";".join(f"{k}={'ok' if v else 'BAD'}" for k, v in checks)
       + f";AQ条={aq};DQ条={dq};段二13例={seg2};段三8例未跑归属={seg3}",
       "不适用-对账", "-", "不适用-对账", 0, "通过" if good else "V-FAIL", "通过", "GM-T1")
    return good

def t2_closure():
    # T2闭合(83929补AQ83243/DQ83278): G2双面(转正前副本回候选面/转正后正例)+G5+P-T2对账与负形三形
    ok = True
    reg = load_reg()
    promote_ids = ["KF-ABT-01", "KF-DIR-01", "KF-DIR-02", "KF-DIR-03"]
    recs = {r["id"]: r for r in reg["entries"] + reg["tombstones"]}
    # 转正前: 副本把4条移回candidates(其余不变),逐键喂登记形须V-NONORM/E5=候选/E7=未解释
    reg_before = copy.deepcopy(reg)
    moved = [r for r in reg_before["entries"] + reg_before["tombstones"]
             if r["id"] in promote_ids]
    for r in moved:  # 退役墓碑副本回转正前候选面须复原status
        if r["status"] == "已消除":
            r["status"] = "登记非等价" if r["id"] == "KF-DIR-03" else "登记等价"
    reg_before["entries"] = [r for r in reg_before["entries"] if r["id"] not in promote_ids]
    reg_before["tombstones"] = [r for r in reg_before["tombstones"] if r["id"] not in promote_ids]
    reg_before["candidates"] = sorted(reg_before["candidates"] + moved, key=lambda x: x["id"])
    shapes = []
    for rid in promote_ids:
        r = recs[rid]
        sh = {"key": r["key"], "key_type": r["key_type"]}
        for ep, v in r["shapes"].items():
            sh[ep] = {k: v.get(k) for k in ("rc", "wait", "stdout", "stderr")}
        shapes.append(sh)
    ok &= lookup_ev("N-G2-转正前", shapes, "V-NONORM", "GM-T2",
                    "候选四键喂登记形(转正前双面之一,副本回候选面)",
                    registry=reg_copy_path(reg_before),
                    check=lambda r: r["actual"] == "V-NONORM" and r["lookup_result"] == "候选" and r["column"] == "未解释")
    # 转正后(PQ8终点86547): ABT-01与DIR三例均已退役墓碑,
    # 旧分叉形再现命中墓碑入未解释(形变报警,不冒充held/非等价)
    expect_col = {"KF-ABT-01": "未解释", "KF-DIR-01": "未解释",
                  "KF-DIR-02": "未解释", "KF-DIR-03": "未解释"}
    rc, out = lookup_shapes(shapes)
    for r, rid in zip(out, promote_ids):
        good = (r["hit_id"] == rid and r["column"] == expect_col[rid]
                and r["actual"] == "V-NONORM")
        ev("N-G2-转正后", "实测形", r["input_key"],
           f"转正后同键命中正例对照 {rid} status={recs[rid]['status']} ruling={json.dumps(recs[rid]['ruling'], ensure_ascii=False)} "
           + json.dumps(r, ensure_ascii=False),
           r["lookup_result"], ",".join(r["non_whitelist_diff"]) or "-", r["column"],
           r["silent_delta"], r["actual"] if good else "V-FAIL",
           "V-NONORM", "GM-T2")
        ok &= good
    # G5: 裁定号未补齐标登记等价入entries形 + 形锁提前入表无号形,副本整次拒绝md5不变
    def strip_ruling(r):
        x = copy.deepcopy(recs["KF-ABT-01"]); x["id"] = "KF-ABT-90"; x["key"] = "abcdef0130"
        x["ruling"] = {"dispatch_relay": 83211, "files": []}; x["ruling_gap"] = "构造缺号"
        r["entries"].append(x)
    for desc, mut in [
        ("无AQ裁定号标登记等价入entries(带ruling_gap残留)", strip_ruling),
        ("形锁条提前入表且ruling无裁定号", lambda r: r["entries"].append(
            {**base_record(), "id": "KF-PAN-90", "layer": "C", "class": "second-text",
             "key_type": "class-rule", "key": "panic-second-text-90", "status": "待实施批",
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
    # P-T2 正面对账: 12条入区+转正4键不变(DESIGN§2.1锚)+change_log逐条
    rc, out_s, _ = run_tool("validate", "--registry", str(REG), "--probes", str(PROBES))
    vout = json.loads(out_s)
    rcv, outv_s, _ = run_tool("check-view", "--registry", str(REG), "--view", str(VIEW))
    cl = {(c["type"], c["entry_id"]): c for c in reg["change_log"]}
    keys_anchor = {"KF-ABT-01": "d49c0efa46", "KF-DIR-01": "0222a233a8",
                   "KF-DIR-02": "ede20be5ee", "KF-DIR-03": "aa9973f338"}
    twelve = promote_ids + ["KF-ABT-02", "KF-DIR-04", "KF-DIR-05",
                            "KF-NBR-04", "KF-NBR-05", "KF-NBR-06", "KF-NBR-07", "KF-NBR-08"]
    checks = [("validate过", rc == 0), ("check-view过", rcv == 0),
              ("终点23/0/18(86837 KF-NBR-07退役)", (vout["counts"]["entries"], vout["counts"]["candidates"], vout["counts"]["tombstones"]) == (23, 0, 18)),
              ("12条全在entries/tombstones", all(i in recs for i in twelve)),
              ("转正4键与DESIGN锚同", all(recs[i]["key"] == k for i, k in keys_anchor.items())),
              ("aa997已退役墓碑+逐条明裁留档", recs["KF-DIR-03"]["status"] == "已消除"
               and recs["KF-DIR-03"]["ruling"].get("per_entry_ruling") is True),
              ("12条ruling双号+closure(ABT-01 86547/NBR-06/08 86688/NBR-07 86837/余83929)", all(
                  isinstance(recs[i]["ruling"].get("dispatch_relay"), int)
                  and recs[i]["ruling"].get("ruling_relay") in (83243, 83278)
                  and recs[i]["ruling"].get("closure_relay") == (86547 if i == "KF-ABT-01" else 86688 if i in ("KF-NBR-06", "KF-NBR-08") else 86837 if i == "KF-NBR-07" else 83929) for i in twelve)),
              ("entries ruling_gap无残留", all(not r.get("ruling_gap") for r in reg["entries"])),
              ("change_log转正4逐条带号+from_key", all(
                  ("转正", i) in cl and cl[("转正", i)]["ruling_relay"] in (83243, 83278)
                  and cl[("转正", i)].get("from_key") == keys_anchor[i] for i in promote_ids)),
              ("change_log增8逐条带号", all(
                  ("增", i) in cl and cl[("增", i)]["ruling_relay"] in (83243, 83278)
                  for i in twelve if i not in promote_ids))]
    good = all(v for _, v in checks)
    ev("P-T2", "计数", "-", "T2闭合对账 " + ";".join(f"{k}={'ok' if v else 'BAD'}" for k, v in checks)
       + f" counts={json.dumps(vout['counts'], ensure_ascii=False)} sha256={vout['sha256']}",
       "不适用-对账", "-", "不适用-对账", 0, "通过" if good else "V-FAIL", "通过", "GM-T2")
    ok &= good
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
              ("B层entries7(panic101+panic邻面1+响亮2+sigpipe1+abort邻面2补AQ83243,NBR-03退役85701,NBR-02退役86547,NBR-06/08退役86688,NBR-07退役86837)", len(b_entries) == 7),
              ("B层candidates0", len(b_cand) == 0),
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
    # C层形锁批已全退役(85088 ASM-01),只剩held D2;
    # B5形锁双面代表改取待实施批条(writev/sendmsg乙)
    rec = [r for r in reg["entries"] if r["status"] == "待实施批"][0]
    s = {"key": rec["key"], "key_type": "class-rule"}
    for ep, v in rec["shapes"].items():
        s[ep] = {k: v.get(k) for k in ("rc", "wait", "stdout", "stderr")}
    reg_before = copy.deepcopy(reg)
    reg_before["entries"] = [r for r in reg["entries"] if r["id"] != rec["id"]]
    ok &= lookup_ev("N-B5-入表前", [s], "V-NONORM", "GM-T4",
                    f"待实施批形batch={rec['batch']}形锁条未入表副本",
                    registry=reg_copy_path(reg_before),
                    check=lambda r: r["actual"] == "V-NONORM" and r["lookup_result"] == "未命中")
    ok &= lookup_ev("N-B5", [s], "归一-形锁", "GM-T4", f"入表后同形命中{rec['id']}形锁列不入等价列",
                    check=lambda r: r["actual"] == "归一-形锁" and r["column"].startswith("形锁"))
    # E1 SQ5类级双面: 落类形归一 / 不落类形不吞(85892明示+查形门)
    pan = [r for r in reg["entries"] if r["id"] == "KF-PAN-01"][0]
    ok &= lookup_ev("N-E1", [{"key": "abcdef0126", "key_type": "hash", "via": "class-shape", "class": "panic101",
        "interp": {"rc": 229, "wait": None, "stdout": "before\n", "stderr": "PANIC: code=101 memory access out of bounds (block 3 @ 16 + 8)\n"},
        "emit_c": {"rc": 229, "wait": None, "stdout": "before\n", "stderr": "PANIC: code=101 memory access out of bounds\n"}}],
        "归一-登记等价", "GM-T4", f"新hash落panic101类形 applicability={pan['applicability']}(SQ5类级明示85892)",
        check=lambda r: r["actual"] == "归一-登记等价" and r["lookup_result"] == "KF-PAN-01")
    ok &= lookup_ev("N-E1-负形", [{"key": "abcdef0126", "key_type": "hash", "via": "class-shape", "class": "panic101",
        "interp": {"rc": 1, "wait": None, "stdout": "x\n", "stderr": "whatever\n"},
        "emit_c": {"rc": 2, "wait": None, "stdout": "y\n", "stderr": "other\n"}}],
        "V-NONORM", "GM-T4", "新hash不落类形类级不盲吞SQ5查形门",
        check=lambda r: r["actual"] == "V-NONORM" and r["column"] == "未解释"
        and "stderr_text" in r["non_whitelist_diff"])
    # P-T4 对账 + 负形三形
    rc, out_s, _ = run_tool("validate", "--registry", str(REG), "--probes", str(PROBES))
    out = json.loads(out_s)
    c_cand = [r for r in reg["candidates"] if r["layer"] == "C"]
    checks = [("validate过", rc == 0),
              ("C层entries1(D1+AB1/AB2+第二文本P-B+ASM B0/B1/B2形锁已退役;D2)", len(c_entries) == 1),
              ("C层candidates0", len(c_cand) == 0),
              ("形锁status待实施批/held随166 batch全填", all(r["status"] in ("待实施批", "held 随166") and r["batch"] for r in c_entries)),
              ("D2 held随166明示", any("166" in json.dumps(r, ensure_ascii=False) for r in c_entries)),
              ("panic101 applicability类级SQ5", pan["applicability"] == "类级"),
              ("终点entries23/candidates0/tombstones18(86837 KF-NBR-07退役)",
               (out["counts"]["entries"], out["counts"]["candidates"], out["counts"]["tombstones"]) == (23, 0, 18))]
    good = all(v for _, v in checks)
    ev("P-T4", "表记录", "-", "形锁对账 " + ";".join(f"{k}={'ok' if v else 'BAD'}" for k, v in checks)
       + f" counts={json.dumps(out['counts'], ensure_ascii=False)};C批对账:C层entries1记录(D1+ABT-02+PAN-02+ASM-01退役)+乙同记录(B层响亮名带batch)",
       "不适用-对账", "-", "不适用-对账", 0, "通过" if good else "V-FAIL", "通过", "GM-T4")
    ok &= good
    r = copy.deepcopy(reg); c_entries_id = c_entries[0]["id"]
    [x for x in r["entries"] if x["id"] == c_entries_id][0]["batch"] = "ZZ9"
    ok &= reject_case("P-T4-负形1", r, "batch值不在已登记批号集(V2-3)", "GM-T4")
    r = copy.deepcopy(reg)
    _pan = [x for x in r["entries"] if x["id"] == "KF-PAN-01"][0]
    _pan["applicability"] = "类级"; _pan["ruling"].pop("class_level_coverage", None)
    ok &= reject_case("P-T4-负形2", r, "applicability=类级无ruling类级覆盖(V2-4)", "GM-T4")
    r = copy.deepcopy(reg)
    [x for x in r["entries"] if x["id"] == c_entries_id][0]["normalize"]["allow_fields"].append("stdout")
    ok &= reject_case("P-T4-负形3", r, "形锁条白名单含stdout(V2-3/硬门2)", "GM-T4")
    return ok

def t5():
    ok = True
    reg = load_reg()
    cap = [r for r in reg["tombstones"] if r["id"] == "KF-CAP-01"][0]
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
    ok &= lookup_ev("N-E2", [s], "V-NONORM", "GM-T5",
                    "KF-CAP-01已退役墓碑(84756)旧形再现入未解释,类规则不兜底",
                    check=lambda r: r["actual"] == "V-NONORM" and r["lookup_result"] == "墓碑"
                    and r["column"] == "未解释")
    # G1 stale定版值边界(VQ7 stale=2段/连红=3,83929): review_age=3到期冻结,=2未到期正例
    for age, exp, chk in [(3, "V-NONORM+V-FREEZE", lambda r: r["actual"] == "V-NONORM+V-FREEZE" and "stale" in r["lookup_result"]),
                          (2, "归一-flaky 边缘", lambda r: r["actual"] == "归一-flaky 边缘")]:
        s = {"key": flaky["key"], "key_type": "hash", "review_age": age}
        for ep, v in flaky["shapes"].items():
            s[ep] = {k: v.get(k) for k in ("rc", "wait", "stdout", "stderr")}
        ok &= lookup_ev("N-G1", [s], exp, "GM-T5",
                        f"flaky边缘{flaky['id']} review.stale={flaky['review'].get('stale')}段"
                        f"consecutive_red={flaky['review'].get('consecutive_red')} review_age={age}段"
                        "(VQ7定版83929,不自动续期)", check=chk)
    # G4 墓碑再现(副本构造追加,真实tombstones18=DIR+ABT-01/02+CAP01..05+PAN-02+ASM-01+NBR-02/03/06/07/08退役)
    reg_t = copy.deepcopy(reg)
    tomb = copy.deepcopy(cap); tomb["id"] = "KF-CAP-80"; tomb["key"] = "012345678c"; tomb["status"] = "已消除"
    reg_t["tombstones"] = reg_t["tombstones"] + [tomb]
    ok &= lookup_ev("N-G4", [{"key": "012345678c", "key_type": "hash", **copy.deepcopy(LOUD)}],
                    "V-NONORM", "GM-T5", f"副本墓碑同键再现;真实tombstones={len(reg['tombstones'])}断言",
                    registry=reg_copy_path(reg_t),
                    check=lambda r: r["actual"] == "V-NONORM" and r["lookup_result"] == "墓碑"
                    and len(reg["tombstones"]) == 18)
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
                     ("T1", t1), ("T2闭合", t2_closure), ("T3", t3), ("T4", t4), ("T5", t5)]:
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
    seg1 = [c["case_id"] for c in probes if c["segment"] == 1]
    seg1_missing = [c for c in seg1 if c not in covered]
    ev("P-S6", "计数", "-", f"段一17例终点重跑(S1-S5映射)覆盖缺={seg1_missing};P-S1..S5随步留行",
       "不适用-对账", "-", "不适用-对账", 0, "通过" if ok and not seg1_missing else "V-FAIL", "通过", "GM-S6")
    ok &= not seg1_missing
    ev("P-T6", "计数", "-", f"段一17+段二13(含G2转正后)+P-T1..T5终点全量重跑;覆盖缺={missing};证据11字段齐={fields_ok};"
       "段三8例未跑归属;条数终点23/0/18(86837 KF-NBR-07退役)分支对账见RESULT",
       "不适用-对账", "-", "不适用-对账", 0,
       "通过" if ok and not missing and fields_ok else "V-FAIL", "通过", "GM-T6")
    return ok and not missing and fields_ok

TSTEPS = {1: t1, 2: t2_closure, 3: t3, 4: t4, 5: t5, 6: t6}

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
    for i, line in enumerate(LINES, 1):
        line["evidence_anchor"] = f"{SEG2_EVIDENCE.name}:{i}"
    SEG2_EVIDENCE.write_text("".join(json.dumps(x, ensure_ascii=False) + "\n" for x in LINES),
                             encoding="utf-8")
    print(f"evidence lines={len(LINES)} -> {SEG2_EVIDENCE}")
    return 0 if ok else 1

SEG3_EVIDENCE = ROOT / "known-fork-registry-segment3-evidence-20261223.jsonl"
SEG3_GATE = ROOT / "known-fork-registry-segment3-gate-20261223.jsonl"

def u1():
    # P-U1: 段一17+P-S/段二13+P-T开工状态全量重跑 + 条数分支预注册 + P-A/P-B状态留证
    ok = True
    for name, fn in [("S1", step1), ("S2", step2), ("S3", step3), ("S4", step4), ("S5", step5),
                     ("T1", t1), ("T2闭合", t2_closure), ("T3", t3), ("T4", t4), ("T5", t5)]:
        r = fn(); print(f"  U1 rerun {name}: {'PASS' if r else 'FAIL'}"); ok &= bool(r)
    reg = load_reg()
    probes = json.loads(PROBES.read_text(encoding="utf-8"))["cases"]
    seg3 = [c["case_id"] for c in probes if c["segment"] == 3]
    view_text = VIEW.read_text(encoding="utf-8")
    pb = [r for r in reg["entries"] if r.get("batch") == "P-B"]
    checks = [("条数23/0/18 终点(86837 KF-NBR-07退役)", (len(reg["entries"]), len(reg["candidates"]),
               len(reg["tombstones"])) == (23, 0, 18)),
              ("cap例5 KF-CAP-05已退役墓碑84756", any(r["id"] == "KF-CAP-05" for r in reg["tombstones"])
               and reg["candidates"] == []),
              ("段三8例segment=3可跑", seg3 == ["N-D1", "N-D2", "N-D3", "N-D4", "N-D5", "N-D6", "N-H2", "N-H3"]),
              ("38例归属17+13+8无未分配", [sum(1 for c in probes if c["segment"] == s) for s in (1, 2, 3)] == [17, 13, 8]),
              ("视图摘要与终点一致(86837)", "entries=23 candidates=0 tombstones=18" in view_text),
              ("schema_version=2定版只消费", reg["schema_version"] == 2),
              ("VQ7连红=3定版条5", sum(1 for r in reg["entries"]
               if r["review"].get("consecutive_red") == 3) == 5)]
    good = all(v for _, v in checks)
    ev("P-U1", "计数", "-", "段三开工基线 " + ";".join(f"{k}={'ok' if v else 'BAD'}" for k, v in checks)
       + f";P-B形锁状态={[(r['id'], r['status']) for r in pb]}(P-B已退役墓碑84911,entries内无P-B批)"
       + f";消费方现形corpus_runner257行无登记表读取(段三U2接缝);suite面tls pin接缝UG8随XQ3并裁",
       "不适用-对账", "-", "不适用-对账", 0, "通过" if good and ok else "V-FAIL", "通过", "GM-U1")
    return ok and good

def consumer_mod():
    import importlib.util
    spec = importlib.util.spec_from_file_location(
        "known_fork_consumer", ROOT / "tools" / "known_fork_consumer.py")
    m = importlib.util.module_from_spec(spec); spec.loader.exec_module(m)
    return m

def reg_entry(rid):
    reg = load_reg()
    return [r for r in reg["entries"] + reg["candidates"] + reg["tombstones"]
            if r["id"] == rid][0]

def entry_shape(rec, face="mismatch", **kw):
    eps = materialize_eps(rec)
    c = consumer_mod()
    return c.shape_record(rec["key"], rec["key_type"], face, eps, name=rec.get("name"), **kw)

def judge_ev(case_id, shape, expected, gate, desc, check=None, layer="实测形"):
    c = consumer_mod()
    reg = c.load_registry(str(REG))
    r = c.judge(reg, shape, original_status="diff_mismatch")
    good = (r["actual"] == expected) if check is None else check(r)
    ev(case_id, layer, shape.get("key", "-"), desc + " " + json.dumps(r, ensure_ascii=False),
       r.get("lookup_result", "-"), ",".join(r.get("non_whitelist_diff") or []) or "-",
       r.get("column", "-"), r.get("silent_delta", 0),
       r["actual"] if good else "V-FAIL", expected, gate)
    return bool(good), r

def u2():
    ok = True
    c = consumer_mod()
    reg = c.load_registry(str(REG))
    # N-D6 正式判定（回退开关已移除 84256）：仅 stderr 文差异不归一
    pan = reg_entry("KF-PAN-01")
    shape = entry_shape(pan, stderr_included=False)
    shape["interp"]["stderr"] = "PANIC: code=101 memory access out of bounds (block 3 @ 16 + 8)\n"
    good, _ = judge_ev("N-D6-切换前", shape, "V-NONORM", "GM-U2",
                       "仅stderr文差异正式判定不以文白名单归一,stderr面未纳入状态锚",
                       check=lambda r: r["actual"] == "V-NONORM" and r["column"] == "未解释"
                       and "shadow_column" not in r and "mode" not in r
                       and r["original_status"] == "diff_mismatch")
    ok &= good
    # P-U2 正式判定与离线 lookup 同形逐例一致（entries 逐条登记形；开关移除后唯一路径）
    shapes = []
    for rec in reg["entries"]:
        face = "timeout" if rec["class"] == "timeout" else ("suite" if rec["class"] == "flaky-tls" else "mismatch")
        shapes.append(entry_shape(rec, face=face))
    rc, out = lookup_shapes([{k: v for k, v in s.items() if k not in ("face", "name", "stderr_included")}
                             for s in shapes])
    formal = [c.judge(reg, s, original_status="ok") for s in shapes]
    import inspect
    no_switch = ("mode" not in inspect.signature(c.judge).parameters
                 and all("shadow_column" not in s and "mode" not in s for s in formal))
    consistent = all(s["actual"] == o["actual"] and s["column"] == o["column"]
                     for s, o in zip(formal, out))
    hash_ok = all(c.hash_key(b"x") == hashlib.md5(b"x").hexdigest()[:10] for _ in [0])
    cols = {}
    for s in formal:
        cols[s["column"]] = cols.get(s["column"], 0) + 1
    good = (consistent and hash_ok and no_switch
            and all(s["original_status"] == "ok" for s in formal))
    ev("P-U2", "实测形", f"entries{len(shapes)}键",
       f"正式判定与离线lookup同形逐例一致={consistent} 无开关形(judge无mode参/判定无shadow_column)={no_switch} hash键现算口径={hash_ok} "
       f"原status保留={all(s['original_status'] == 'ok' for s in formal)} 列={json.dumps(cols, ensure_ascii=False)} "
       "加载器边界:judge只经load_registry+lookup_one,不读视图/candidates归一",
       "命中id逐条", "-", json.dumps(cols, ensure_ascii=False), 0,
       "通过" if good else "V-FAIL", "通过", "GM-U2")
    ok &= good
    # P-U2 负形三形
    base = entry_shape(reg_entry("KF-CAP-01"))
    forms = []
    s = copy.deepcopy(base); del s["face"]; forms.append(("形记录缺面字段", s))
    s = copy.deepcopy(base); s["key"] = "XYZ"; forms.append(("hash键非10位小写十六进制", s))
    s = copy.deepcopy(base); s["emit_c"]["stderr_truncated"] = True
    forms.append(("stderr以截尾文入判定", s))
    for desc, s in forms:
        good, _ = judge_ev("P-U2-负形", s, "V-REJECT", "GM-U2", "采集负形:" + desc,
                           check=lambda r: r["actual"] == "V-REJECT" and bool(r.get("violations")))
        ok &= good
    return ok

def u3():
    ok = True
    # N-D1 对照：PQ8统一形 -6/-6 双记命中已退役墓碑入未解释
    # (86547 KF-ABT-01退役;语料面abort1已match不入mismatch判定)
    abt = reg_entry("KF-ABT-01")
    s = entry_shape(abt)
    s["interp"].update(wait_signal=-6, wait_shell=134)
    s["emit_c"].update(wait=None, wait_signal=-6, wait_shell=134)
    good, _ = judge_ev("N-D1-正例", s, "V-NONORM", "GM-U3",
                       "abort1 d49c0efa46 PQ8统一形-6/-6墓碑对照",
                       check=lambda r: r["actual"] == "V-NONORM" and r["column"] == "未解释")
    ok &= good
    # N-D1 形变：双端 rc0 同值
    s = entry_shape(abt)
    s["interp"] = {"rc": 0, "wait": None, "stdout": "before\n", "stderr": ""}
    s["emit_c"] = {"rc": 0, "wait": None, "stdout": "before\n", "stderr": ""}
    good, _ = judge_ev("N-D1", s, "V-NONORM", "GM-U3",
                       "登记-6/-6变双端rc0同值(墓碑命中不归一)",
                       check=lambda r: r["actual"] == "V-NONORM"
                       and r["column"] == "未解释")
    ok &= good
    # N-D1 静默变体：双端 rc0 值分叉，硬门先于查表
    s["emit_c"] = {"rc": 0, "wait": None, "stdout": "after\n", "stderr": ""}
    good, _ = judge_ev("N-D1-静默变体", s, "V-NONORM", "GM-U3",
                       "双端rc0值分叉静默硬门先判登记命中不放行",
                       check=lambda r: r["actual"] == "V-NONORM" and r["silent_delta"] == 1)
    ok &= good
    # N-D2 前缀变逐形（后缀有/无）+ 正例对照
    pan = reg_entry("KF-PAN-01")
    for suffix in (" (block 3 @ 16 + 8)\n", "\n"):
        s = entry_shape(pan)
        s["interp"]["stderr"] = "PANIC: code=101 memory access out of bound" + suffix
        s["emit_c"]["stderr"] = "PANIC: code=101 memory access out of bound\n"
        good, _ = judge_ev("N-D2", s, "V-NONORM+V-FREEZE", "GM-U3",
                           f"panic101前缀异于规范文后缀={suffix!r}不被可选后缀掩盖",
                           check=lambda r: r["actual"] == "V-NONORM+V-FREEZE"
                           and "stderr_text" in r["non_whitelist_diff"])
        ok &= good
    s = entry_shape(pan)
    s["interp"]["stderr"] = "PANIC: code=101 memory access out of bounds (block 3 @ 16 + 8)\n"
    s["emit_c"]["stderr"] = "PANIC: code=101 memory access out of bounds\n"
    good, _ = judge_ev("N-D2-正例", s, "归一-登记等价", "GM-U3",
                       "规范前缀+block后缀正例(SQ5类级明示85892)")
    ok &= good
    # N-D3 timeout 形互变逐形 + 三种已登记组合正例对照（面=timeout）
    tmo = reg_entry("KF-TMO-01")  # 双端 timeout 登记形
    s = entry_shape(tmo, face="timeout")
    s["emit_c"] = {"rc": 0, "wait": None, "stdout": "", "stderr": ""}
    good, _ = judge_ev("N-D3", s, "V-NONORM+V-FREEZE", "GM-U3",
                       "一端timeout变同值返定位变端emit_c",
                       check=lambda r: r["actual"] == "V-NONORM+V-FREEZE"
                       and r.get("diff_endpoints") == ["emit_c"] and r["face"] == "timeout")
    ok &= good
    s = entry_shape(tmo, face="timeout")
    s["interp"] = {"rc": 0, "wait": None, "stdout": "", "stderr": ""}
    s["emit_c"] = {"rc": 1, "wait": None, "stdout": "", "stderr": "响亮"}
    good, _ = judge_ev("N-D3", s, "V-NONORM+V-FREEZE", "GM-U3",
                       "双端组合换未登记组合定位双端",
                       check=lambda r: r["actual"] == "V-NONORM+V-FREEZE"
                       and set(r.get("diff_endpoints") or []) == {"interp", "emit_c"})
    ok &= good
    # 已登记组合正例：双端 timeout（KF-TMO-01）/ interp timeout+C同值 / C返值+interp timeout
    # 后两形以登记条原文形为准逐条喂（timeout 条中找对应组合，无则登记形本身）
    reg = load_reg()
    combos = []
    for rec in reg["entries"]:
        if rec["class"] != "timeout":
            continue
        iw = rec["shapes"].get("interp", {}).get("wait")
        cw = rec["shapes"].get("emit_c", {}).get("wait")
        combos.append((iw, cw, rec))
    seen = set()
    for iw, cw, rec in combos:
        if (iw, cw) in seen:
            continue
        seen.add((iw, cw))
        good, _ = judge_ev("N-D3-正例", entry_shape(rec, face="timeout"),
                           "归一-" + ("flaky 边缘" if rec["status"] == "flaky 边缘" else "登记等价"),
                           "GM-U3", f"已登记timeout组合 interp_wait={iw} emit_c_wait={cw} {rec['id']}入timeout面")
        ok &= good
    # P-U3 负形二形 V3-1/V3-2
    r = copy.deepcopy(reg)
    r["change_log"].append({"segment": "segment3", "type": "期望放宽",
                            "entry_id": "N-D6", "ruling_relay": None, "note": "构造缺号"})
    ok &= reject_case("P-U3-负形1", r, "change_log段三期望放宽缺裁定号(V3-1)", "GM-U3")
    r = copy.deepcopy(reg)
    [x for x in r["entries"] if x["status"] == "登记邻面"][0]["normalize"]["allow_fields"] = ["rc"]
    ok &= reject_case("P-U3-负形2", r, "登记邻面白名单含归一字段(V3-2)", "GM-U3")
    ev("P-U3", "计数", "-", "切换一对账:D1-D3判定列归属原始值与逐例判定一致;change_log消费切换记录U4随D6裁定锚83996落盘",
       "不适用-对账", "-", "不适用-对账", 0, "通过" if ok else "V-FAIL", "通过", "GM-U3")
    return ok

def u4():
    ok = True
    cap = reg_entry("KF-CAP-01")
    # N-D4 stdout 值变超登记短传输形 + 正例 + cap例5候选面双面
    s = entry_shape(cap)
    s["interp"]["stdout"] = "超登记短传输形的完整长值输出"
    good, _ = judge_ev("N-D4", s, "V-NONORM", "GM-U4",
                       "cap条已退役墓碑(84756)stdout变体旧键再现入未解释",
                       check=lambda r: r["actual"] == "V-NONORM"
                       and r["lookup_result"] == "墓碑" and r["column"] == "未解释")
    ok &= good
    good, _ = judge_ev("N-D4-正例", entry_shape(cap), "V-NONORM", "GM-U4",
                       "cap旧登记短传输形再现命中墓碑入未解释(B5退役84756)",
                       check=lambda r: r["actual"] == "V-NONORM"
                       and r["lookup_result"] == "墓碑" and r["column"] == "未解释")
    ok &= good
    cap5 = reg_entry("KF-CAP-05")
    good, _ = judge_ev("N-D4-cap例5面", entry_shape(cap5), "V-NONORM", "GM-U4",
                       "cap例5已退役墓碑84756旧登记形再现入未解释",
                       check=lambda r: r["actual"] == "V-NONORM"
                       and r["lookup_result"] == "墓碑" and r["hit_id"] == "KF-CAP-05")
    ok &= good
    # N-D5 响亮文逐字变差一词（全文比对）+ 正例
    s = entry_shape(cap)
    s["emit_c"]["stderr"] = s["emit_c"]["stderr"].replace("length", "size")
    good, _ = judge_ev("N-D5", s, "V-NONORM", "GM-U4",
                       "cap条已退役墓碑(84756)stderr变体旧键再现入未解释",
                       check=lambda r: r["actual"] == "V-NONORM"
                       and r["lookup_result"] == "墓碑" and r["column"] == "未解释")
    ok &= good
    good, _ = judge_ev("N-D5-正例", entry_shape(cap), "V-NONORM", "GM-U4",
                       "cap旧登记形再现命中墓碑入未解释(B5退役84756)",
                       check=lambda r: r["actual"] == "V-NONORM"
                       and r["lookup_result"] == "墓碑" and r["column"] == "未解释")
    ok &= good
    # N-D6 纳入后双面：落白名单归一 / 超白名单冻结；与 U2 切换前面同形对照
    pan = reg_entry("KF-PAN-01")
    s = entry_shape(pan, stderr_included=True)
    s["interp"]["stderr"] = "PANIC: code=101 memory access out of bounds (block 3 @ 16 + 8)\n"
    s["emit_c"]["stderr"] = "PANIC: code=101 memory access out of bounds\n"
    good, _ = judge_ev("N-D6-纳入后", s, "归一-登记等价", "GM-U4",
                       "PQ10纳入后仅stderr文差异落条内白名单归一入对应列"
                       "(期望变更裁定锚change_log segment3 ruling83996/83743 XQ1;U2同形切换前面V-NONORM对照)")
    ok &= good
    s = entry_shape(pan, stderr_included=True)
    s["interp"]["stderr"] = "超白名单异文+细节"
    s["emit_c"]["stderr"] = "超白名单异文"
    good, _ = judge_ev("N-D6-超白名单", s, "V-NONORM+V-FREEZE", "GM-U4",
                       "纳入后超白名单文差异冻结",
                       check=lambda r: r["actual"] == "V-NONORM+V-FREEZE")
    ok &= good
    # SQ5 consumer自动类识别双面: hash键无via落类形归一/垃圾形未命中
    _c = consumer_mod()
    s = _c.shape_record("abcdef0141", "hash", "mismatch",
        {"interp": {"rc": 229, "wait": None, "stdout": "before\n",
                     "stderr": "PANIC: code=101 memory access out of bounds (block 3 @ 16 + 8)\n"},
         "emit_c": {"rc": 229, "wait": None, "stdout": "before\n", "stderr": "PANIC: code=101 memory access out of bounds\n"}})
    good, _ = judge_ev("N-E1-consumer", s, "归一-登记等价", "GM-U4",
                       "consumer hash真实形自动类识别SQ5类级",
                       check=lambda r: r["actual"] == "归一-登记等价" and r.get("hit_id") == "KF-PAN-01")
    ok &= good
    s = _c.shape_record("abcdef0142", "hash", "mismatch",
        {"interp": {"rc": 229, "wait": None, "stdout": "a\n",
                     "stderr": "PANIC: code=101 memory access out of bounds (block 3 @ 16 + 8)\n"},
         "emit_c": {"rc": 229, "wait": None, "stdout": "b\n", "stderr": "PANIC: code=101 memory access out of bounds\n"}})
    good, _ = judge_ev("N-E1-consumer负形", s, "V-NONORM", "GM-U4",
                       "consumer stdout分叉不归一SQ5查形门",
                       check=lambda r: r["actual"] == "V-NONORM" and r["column"] == "未解释")
    ok &= good
    # P-U4 对账 + 负形 V3-3
    reg = load_reg()
    seg3_log = [x for x in reg["change_log"] if x.get("segment") == "segment3"]
    rc, out_s, _ = run_tool("validate", "--registry", str(REG), "--probes", str(PROBES))
    rcv, _o, _e = run_tool("check-view", "--registry", str(REG), "--view", str(VIEW))
    checks = [("validate过", rc == 0), ("check-view过", rcv == 0),
              ("条数终点23/0/18(86837 KF-NBR-07退役)", (len(reg["entries"]), len(reg["candidates"]),
               len(reg["tombstones"])) == (23, 0, 18)),
              ("change_log段三2条带裁定号83996", len(seg3_log) == 2
               and all(x.get("ruling_relay") == 83996 for x in seg3_log)),
              ("D6期望放宽记录在册", any(x["type"] == "期望放宽" for x in seg3_log))]
    good = all(v for _, v in checks)
    ev("P-U4", "计数", "-", "stderr纳入对账 " + ";".join(f"{k}={'ok' if v else 'BAD'}" for k, v in checks),
       "不适用-对账", "-", "不适用-对账", 0, "通过" if good else "V-FAIL", "通过", "GM-U4")
    ok &= good
    r = copy.deepcopy(reg)
    [x for x in r["entries"] if x["status"] == "待实施批"][0]["applicability"] = "类级"
    ok &= reject_case("P-U4-负形", r, "待实施批形锁条applicability=类级(V3-3)", "GM-U4")
    return ok

def u5():
    ok = True
    c = consumer_mod()
    reg = c.load_registry(str(REG))
    flaky = reg_entry("KF-TMO-11")
    reg_eps = {ep: {k: v.get(k) for k in ("rc", "wait", "stdout", "stderr")}
               for ep, v in flaky["shapes"].items()}
    def retry_shape(first_eps, retry_eps, red=None):
        s = c.shape_record(flaky["key"], "hash", "timeout", {},
                           first=first_eps, retry=retry_eps,
                           consecutive_red_count=red)
        return s
    # H2 正例：首跑失败 retry 同值 / 转绿，双报首跑计数不改写
    good, _ = judge_ev("N-H2-正例", retry_shape(reg_eps, copy.deepcopy(reg_eps)),
                       "归一-flaky 边缘", "GM-U5", "flaky首跑timeout retry同值双报入flaky边缘列",
                       check=lambda r: r["actual"] == "归一-flaky 边缘"
                       and r.get("double_report") and r.get("first_count_preserved"))
    ok &= good
    green = {"interp": {"rc": 0, "wait": None, "stdout": "ok", "stderr": ""},
             "emit_c": {"rc": 0, "wait": None, "stdout": "ok", "stderr": ""}}
    good, _ = judge_ev("N-H2-正例", retry_shape(reg_eps, green),
                       "归一-flaky 边缘", "GM-U5", "flaky首跑失败retry转绿双报")
    ok &= good
    # H2 负例：retry 仍失败 / 失败文变
    fail = {"interp": {"rc": 1, "wait": None, "stdout": "", "stderr": "响亮FAIL"},
            "emit_c": {"rc": 1, "wait": None, "stdout": "", "stderr": "响亮FAIL"}}
    good, _ = judge_ev("N-H2", retry_shape(reg_eps, fail), "V-NONORM", "GM-U5",
                       "retry仍失败不归一首跑计数不改写",
                       check=lambda r: r["actual"] == "V-NONORM" and r["column"] == "未解释"
                       and r.get("first_count_preserved"))
    ok &= good
    textvar = copy.deepcopy(reg_eps)
    textvar["emit_c"] = {"rc": None, "wait": "timeout", "stdout": "", "stderr": "失败文变"}
    good, _ = judge_ev("N-H2", retry_shape(reg_eps, textvar), "V-NONORM", "GM-U5",
                       "retry失败文变不归一",
                       check=lambda r: r["actual"] == "V-NONORM" and r["column"] == "未解释")
    ok &= good
    # H2 连红：阈值 3（VQ7 定版）达阈冻结，未达正例
    good, _ = judge_ev("N-H2-连红", retry_shape(reg_eps, copy.deepcopy(reg_eps), red=3),
                       "V-NONORM+V-FREEZE", "GM-U5", "连红3达阈值形变报警(VQ7连红=3)",
                       check=lambda r: r["actual"] == "V-NONORM+V-FREEZE")
    ok &= good
    good, _ = judge_ev("N-H2-连红未达", retry_shape(reg_eps, copy.deepcopy(reg_eps), red=2),
                       "归一-flaky 边缘", "GM-U5", "连红2未达阈值正例对照")
    ok &= good
    # tls suite 面 retry 转绿双报
    tls = reg_entry("KF-TLS-01")
    s = c.shape_record(tls["key"], "pin", "suite", {},
                       first={"asm": {"rc": 1, "wait": None, "stdout": "", "stderr": "响亮FAIL间歇(F-conn)"}},
                       retry={"asm": {"rc": 0, "wait": None, "stdout": "ok", "stderr": ""}})
    good, _ = judge_ev("N-H2-tls", s, "归一-flaky 边缘", "GM-U5",
                       "tls pin首跑失败retry转绿suite面双报",
                       check=lambda r: r["actual"] == "归一-flaky 边缘" and r["face"] == "suite")
    ok &= good
    # H3 计数：逐例判定集（aa997/flaky/timeout/静默/邻面/形锁/held）
    verdicts = []
    for rid, face in [("KF-DIR-03", "mismatch"), ("KF-TMO-11", "timeout"),
                      ("KF-TMO-01", "timeout"), ("KF-NBR-01", "mismatch"),
                      ("KF-PAN-02", "mismatch"), ("KF-DIR-05", "mismatch"),
                      ("KF-CAP-01", "mismatch")]:
        verdicts.append(c.judge(reg, entry_shape(reg_entry(rid), face=face),
                                original_status="diff_mismatch"))
    silent = c.judge(reg, c.shape_record(
        "abcdef0131", "hash", "mismatch",
        {"interp": {"rc": 0, "wait": None, "stdout": "1", "stderr": ""},
         "emit_c": {"rc": 0, "wait": None, "stdout": "2", "stderr": ""}}),
        original_status="diff_mismatch")
    verdicts.append(silent)
    export = c.count_export(verdicts)
    correct_rows = [{"column": c.export_column(v)[0], "face": c.export_column(v)[1]}
                    for v in verdicts]
    correct = {"rows": correct_rows, "silent_total": sum(v["silent_delta"] for v in verdicts)}
    good = not c.validate_count_export(verdicts, correct)
    ev("N-H3-正例", "计数", "-", f"正确四列三面导出逐条对账={json.dumps(export, ensure_ascii=False)}",
       "不适用-计数", "-", json.dumps(export, ensure_ascii=False),
       correct["silent_total"], "通过" if good else "V-FAIL", "通过", "GM-U5")
    ok &= good
    forms = []
    rows = copy.deepcopy(correct_rows); rows[0]["column"] = "登记等价"
    forms.append(("aa997入登记等价列", {"rows": rows, "silent_total": correct["silent_total"]}))
    rows = copy.deepcopy(correct_rows); rows[1]["column"] = "登记等价"
    forms.append(("flaky边缘入基集等价列", {"rows": rows, "silent_total": correct["silent_total"]}))
    rows = copy.deepcopy(correct_rows); rows[2]["face"] = "mismatch"
    forms.append(("timeout条入mismatch面", {"rows": rows, "silent_total": correct["silent_total"]}))
    forms.append(("静默错值数被等价增量抵销",
                  {"rows": copy.deepcopy(correct_rows), "silent_total": 0}))
    for desc, claimed in forms:
        viol = c.validate_count_export(verdicts, claimed)
        actual = "V-REJECT" if viol else "V-FAIL"
        ev("N-H3", "计数", "-", f"计数列错置:{desc} 违例={json.dumps(viol, ensure_ascii=False)} 总数不抵列错",
           "不适用-计数", viol[0]["field"] if viol else "-",
           json.dumps(export, ensure_ascii=False), correct["silent_total"],
           actual, "V-REJECT", "GM-U5")
        ok &= actual == "V-REJECT"
    # P-U5 对账：静默独立、suite 不入语料计数（分面）、retry 首跑基数不变
    checks = [("四列三面导出与逐例对账无差", not c.validate_count_export(verdicts, correct)),
              ("静默数独立呈现=1不抵销", export["mismatch"]["静默错值"] == 1),
              ("timeout面与mismatch面分表", export["timeout"]["登记等价"] == 1
               and export["timeout"]["flaky 边缘"] == 1),
              ("形锁/邻面分列子列XQ6(PAN-02退役后形锁0)", export["mismatch"]["形锁"] == 0
               and export["mismatch"]["登记邻面"] == 1),
              ("aa997+cap/PAN-02墓碑旧形+静默构造入未解释4+DIR-05 held单列(capB退役84756,PAN-02退役84911)",
               export["mismatch"]["未解释"] == 4 and export["mismatch"]["登记非等价"] == 0
               and export["mismatch"]["held"] == 1),
              ("suite面单列不入语料计数", export["suite"]["登记等价"] == 0)]
    good = all(v for _, v in checks)
    ev("P-U5", "计数", "-", "计数对账 " + ";".join(f"{k}={'ok' if v else 'BAD'}" for k, v in checks)
       + f" export={json.dumps(export, ensure_ascii=False)}",
       "不适用-对账", "-", json.dumps(export, ensure_ascii=False), 1,
       "通过" if good else "V-FAIL", "通过", "GM-U5")
    ok &= good
    return ok

def u6():
    # P-U6 最终状态全量重跑不抽样: U1(段一17+P-S/段二13+P-T)+U2-U5(段三8+P-U2..U5)
    ok = True
    for name, fn in [("U1", u1), ("U2", u2), ("U3", u3), ("U4", u4), ("U5", u5)]:
        r = fn(); print(f"  U6 rerun {name}: {'PASS' if r else 'FAIL'}"); ok &= bool(r)
    probes = json.loads(PROBES.read_text(encoding="utf-8"))["cases"]
    covered = {ln["case_id"].split("-")[0] + "-" + ln["case_id"].split("-")[1]
               for ln in LINES if ln["case_id"].startswith("N-")}
    missing = [c["case_id"] for c in probes if c["case_id"] not in covered]
    fields = ["case_id", "construction_layer", "input_key", "input_shape", "lookup_result",
              "non_whitelist_diff", "column", "silent_delta", "actual", "expected",
              "evidence_anchor"]
    fields_ok = all(all(ln.get(f) not in (None, "") for f in fields) for ln in LINES)
    reg = load_reg()
    counts_ok = ((len(reg["entries"]), len(reg["candidates"]), len(reg["tombstones"])) == (23, 0, 18)
                 and len(reg["change_log"]) == 142
                 and reg["change_log"][-1].get("ruling_relay") == 100593)
    good = ok and not missing and fields_ok and counts_ok
    ev("P-U6", "计数", "-",
       f"段一17+P-S/段二13+P-T/段三8+P-U1..U5最终状态全量重跑;38例覆盖缺={missing};"
       f"证据11字段齐={fields_ok};条数终点23/0/18+change_log142末条100593 blocklist103-multipart-regex-json-toml-yaml-cookie-term-family改={counts_ok};"
       "P-K6就绪清单:全扫另派才跑(XQ7开跑前重锚mismatch构成/suite锚,锚时点残项23 mismatch9/suite1428可能漂移UG6);"
       "期望锚未解释mismatch0/等价列无abort1(PQ8已match退役)/aa997非等价列/held列/timeout基集10边缘4/静默0;本步不跑全扫不冒认",
       "不适用-对账", "-", "不适用-对账", 0,
       "通过" if good else "V-FAIL", "通过", "GM-U6")
    return good

USTEPS = {1: u1, 2: u2, 3: u3, 4: u4, 5: u5, 6: u6}

def main_segment3(step=None):
    global EVIDENCE_NAME
    EVIDENCE_NAME = SEG3_EVIDENCE.name
    steps = [step] if step else [6]
    ok = True
    for s in steps:
        r = USTEPS[s]()
        print(f"U{s}: {'PASS' if r else 'FAIL'}")
        ok &= bool(r)
    for i, line in enumerate(LINES, 1):
        line["evidence_anchor"] = f"{SEG3_EVIDENCE.name}:{i}"
    SEG3_EVIDENCE.write_text("".join(json.dumps(x, ensure_ascii=False) + "\n" for x in LINES),
                             encoding="utf-8")
    print(f"evidence lines={len(LINES)} -> {SEG3_EVIDENCE}")
    return 0 if ok else 1

def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--step", type=int, default=None)
    ap.add_argument("--all", action="store_true")
    ap.add_argument("--evidence", default=str(EVIDENCE))
    ap.add_argument("--segment2", action="store_true")
    ap.add_argument("--segment3", action="store_true")
    args = ap.parse_args()
    if args.segment3:
        return main_segment3(args.step)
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
