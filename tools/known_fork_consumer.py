#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""known-fork 消费层（段三 U2-U5，DESIGN segment3 §2-§4）。

接缝口径（skeleton §5.6/C3-8）：消费方只经加载器接口读单源判定
（load_json + lookup_one 同一判定逻辑，不复制），不直读视图、
不读 candidates/tombstones 作归一依据（候选/墓碑命中 V-NONORM
由 lookup_one 保证）。原 status 语义保留，known-fork 判定为叠加层。
回退开关 XQ8：mode=off/shadow/on，保留至 P-K6 对账通过。
"""
import hashlib, importlib.util, re
from pathlib import Path

_spec = importlib.util.spec_from_file_location(
    "known_fork_registry", Path(__file__).resolve().parent / "known_fork_registry.py")
kfr = importlib.util.module_from_spec(_spec)
_spec.loader.exec_module(kfr)

HASH_RE = re.compile(r"^[0-9a-f]{10}$")
FACES = {"mismatch", "timeout", "suite"}
# 四列主列（KQ4）+ 形锁/登记邻面子列（XQ6）+ held单列（84169法四）+ 静默错值独立列
COLUMNS = ["未解释", "登记等价", "登记非等价", "held", "flaky 边缘", "形锁", "登记邻面"]


def load_registry(path):
    """加载器接口：唯一读单源入口，校验不过拒绝消费。"""
    reg, err = kfr.load_registry_or_report(path)
    if err:
        raise ValueError(f"登记表解析失败: {err}")
    violations = kfr.validate_registry(reg)
    if violations:
        raise ValueError(f"登记表校验不过拒绝消费: {violations}")
    return reg


def hash_key(source_bytes):
    """hash 键：语料源码 md5 前 10 位小写十六进制（skeleton §2.4）。"""
    return hashlib.md5(source_bytes).hexdigest()[:10]


def shape_record(key, key_type, face, endpoints, name=None, first=None, retry=None,
                 stderr_included=True, consecutive_red_count=None):
    """§5.4 形记录：key/name/双端形/面/首跑重试形。stderr 全文入形。"""
    rec = {"key": key, "key_type": key_type, "face": face, "name": name,
           "stderr_included": stderr_included}
    rec.update(endpoints)
    if first is not None:
        rec["first"] = first
    if retry is not None:
        rec["retry"] = retry
    if consecutive_red_count is not None:
        rec["consecutive_red_count"] = consecutive_red_count
    return rec


def validate_shape_record(rec):
    """P-U2 采集面负形守门。返回违例清单，空=通过。"""
    v = []
    if rec.get("face") not in FACES:
        v.append({"field": "face", "value": rec.get("face"), "class": "形记录缺面字段/面枚举外"})
    if rec.get("key_type") == "hash" and not HASH_RE.match(rec.get("key") or ""):
        v.append({"field": "key", "value": rec.get("key"), "class": "hash键非10位小写十六进制"})
    for ep in ("interp", "emit_c", "asm"):
        e = rec.get(ep)
        if isinstance(e, dict) and e.get("stderr_truncated"):
            v.append({"field": f"{ep}.stderr", "value": "truncated",
                      "class": "stderr以截尾文入判定(D5防线)"})
    return v


def judge(reg, rec, mode="on", original_status=None):
    """消费层判定：叠加层，原 status 保留双记。mode=off 不判定，
    shadow 只产证据不改计数呈现（column 标影子面），on 正式切换。"""
    if mode == "off":
        return {"mode": "off", "original_status": original_status, "actual": "未判定-回退开关off"}
    bad = validate_shape_record(rec)
    if bad:
        return {"mode": mode, "original_status": original_status, "actual": "V-REJECT",
                "violations": bad, "column": "未解释", "silent_delta": 0}
    r = kfr.lookup_one(reg, rec)
    r = dict(r)
    r["mode"] = mode
    r["original_status"] = original_status
    r["face"] = rec.get("face")
    hit = next((x for x in reg["entries"] if x["id"] == r.get("hit_id")), None)
    if hit:
        r["hit_status"] = hit["status"]
        r["hit_class"] = hit["class"]
    if mode == "shadow":
        r["shadow_column"] = r["column"]
        r["column"] = "影子面-不入计数"
    return r


def export_column(verdict):
    """计数列导出（§3.3/XQ6+84169法四）：邻面/形锁分列子列，held单列
    （不计未解释不冒充等价），登记非等价自成一列，
    候选/墓碑/形变/retry仍失败入未解释。返回 (列, 面)。"""
    face = verdict.get("face") or "mismatch"
    if verdict.get("hit_status") == "登记邻面":
        return "登记邻面", face
    col = (verdict.get("shadow_column") or verdict.get("column") or "未解释").split("/")[0]
    if col not in COLUMNS:
        col = "未解释"
    return col, face


def count_export(verdicts):
    """四列三面呈现：mismatch/timeout/suite 各自四列+子列+静默数，
    跨面不合并，静默数独立不被等价增量抵销（C3-7）。"""
    out = {f: {c: 0 for c in COLUMNS} for f in sorted(FACES)}
    for f in out:
        out[f]["静默错值"] = 0
    for v in verdicts:
        col, face = export_column(v)
        out[face][col] += 1
        out[face]["静默错值"] += v.get("silent_delta", 0)
    return out


def validate_count_export(verdicts, claimed):
    """H3 计数验收：claimed=[{column,face}...] 逐例 + claimed_silent。
    列错置/面错置/静默抵销逐形 V-REJECT 并定位列/面，总数不抵列错。"""
    v = []
    rows = claimed.get("rows", [])
    if len(rows) != len(verdicts):
        v.append({"field": "rows", "value": len(rows), "class": "计数行数与逐例判定不符"})
    for i, (verdict, row) in enumerate(zip(verdicts, rows)):
        exp_col, exp_face = export_column(verdict)
        if row.get("column") != exp_col:
            v.append({"field": f"rows[{i}].column", "value": row.get("column"),
                      "expected": exp_col, "hit_id": verdict.get("hit_id"),
                      "class": "计数列错置(H3)"})
        if row.get("face") != exp_face:
            v.append({"field": f"rows[{i}].face", "value": row.get("face"),
                      "expected": exp_face, "hit_id": verdict.get("hit_id"),
                      "class": "计数面错置(H3)"})
    exp_silent = sum(x.get("silent_delta", 0) for x in verdicts)
    if claimed.get("silent_total") != exp_silent:
        v.append({"field": "silent_total", "value": claimed.get("silent_total"),
                  "expected": exp_silent, "class": "静默错值数被抵销/错报(H3)"})
    return v
