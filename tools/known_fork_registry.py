#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""known-fork 登记表工具（段一实施，SQ3 tools/ 单文件 Python）。

子命令: validate / generate / check-view / lookup / collide / gate
口径: skeleton DESIGN §2/§4/§5、segment1-probe-mapping §2.2、
preimpl-gate GM-S1..S6/YQ1/YQ6(sha256 UQ6)。不联网、不跑语料、不改单源
(generate 只写视图)。判定只读单源，视图永不作判定输入。
"""
import argparse, hashlib, json, re, sys
from pathlib import Path

SUPPORTED_SCHEMA = 2  # VQ4/YQ4: neighbor登记邻面枚举,段二T3前升版定版
TOP_KEYS = {"schema_version", "registry_name", "entries", "candidates", "tombstones", "change_log"}
ZONES = ["entries", "candidates", "tombstones"]
RECORD_KEYS = {"id","layer","class","key_type","key","name","shapes","cause","normalize",
               "status","batch","ruling","ruling_gap","pin_lock","applicability",
               "review","first_seen","last_seen","gaps"}
REQUIRED = ["id","layer","class","key_type","key","shapes","cause","normalize","status","ruling","review"]
LAYERS = {"A","B","C"}
CLASSES = {"panic101","second-text","asm-text","cap-loud","timeout","flaky-tls","abort","dir","loud-name","sigpipe","neighbor"}
KEY_TYPES = {"hash","pin","class-rule"}
CAUSES = {"等价形分叉","规格端响亮拒","不终止语料形","慢终止","等外部信号","flaky 测试形","held 缺口","待实施消除"}
STATUSES = {"登记等价","登记非等价","待实施批","凭探针触发","held 随166","flaky 边缘","已消除","登记邻面"}
BATCHES = {"P-B","B0/B1/B2","AB1/AB2","D1","D2","writev/sendmsg乙"}  # V2-3已登记批号集(VQ2批级)
APPLICABILITY = {"类级","仅检索"}
ALLOW_FIELDS = {"rc","wait","stderr_text","stderr_prefix","stderr_suffix","timeout_shape","short_transfer"}
CHANGE_TYPES = {"增","改","退役","转正","期望放宽","定版"}
VERDICTS = {"V-FAIL","V-REJECT","V-NONORM","V-FREEZE"}
HASH_RE = re.compile(r"^[0-9a-f]{10}$")
ID_RE = re.compile(r"^KF-[A-Z]+-\d+$")

class DupKey(Exception):
    pass

def load_json(path):
    text = Path(path).read_text(encoding="utf-8")
    def hook(pairs):
        obj = {}
        for k, v in pairs:
            if k in obj:
                raise DupKey(k)
            obj[k] = v
        return obj
    return json.loads(text, object_pairs_hook=hook)

def canonical_bytes(reg):
    return json.dumps(reg, ensure_ascii=False, sort_keys=True, separators=(",", ":")).encode("utf-8")

def registry_sha256(reg):
    return hashlib.sha256(canonical_bytes(reg)).hexdigest()

def _loud(ep):
    if not isinstance(ep, dict):
        return False
    if ep.get("rc") not in (None, 0):
        return True
    if ep.get("wait"):
        return True
    if ep.get("stderr"):
        return True
    return False

def validate_registry(reg):
    """返回违例清单 [{id,field,value,class}]，空=通过。全报不只报首个。"""
    v = []
    def add(rid, field, value, cls):
        v.append({"id": rid, "field": field, "value": value, "class": cls})
    if not isinstance(reg, dict):
        return [{"id": None, "field": "(root)", "value": type(reg).__name__, "class": "信封"}]
    for k in sorted(set(reg) - TOP_KEYS):
        add(None, k, reg[k], "未知顶层字段")
    for k in sorted(TOP_KEYS - set(reg)):
        add(None, k, None, "顶层字段缺失")
    sv = reg.get("schema_version")
    if not isinstance(sv, int) or isinstance(sv, bool):
        add(None, "schema_version", sv, "信封")
    elif sv > SUPPORTED_SCHEMA:
        add(None, "schema_version", sv, "高于支持版")
    if reg.get("registry_name") != "known-fork-registry":
        add(None, "registry_name", reg.get("registry_name"), "信封")
    seen_ids = {}
    entry_keys = {}
    for zone in ZONES:
        recs = reg.get(zone)
        if not isinstance(recs, list):
            add(None, zone, type(recs).__name__, "信封")
            continue
        ids = [r.get("id") for r in recs if isinstance(r, dict)]
        if ids != sorted(ids, key=lambda x: (x is None, x)):
            for a, b in zip(ids, ids[1:]):
                if a is not None and b is not None and a > b:
                    add(b, "id", f"乱序相邻对 {a} > {b}", "区内id乱序")
        for r in recs:
            if not isinstance(r, dict):
                add(None, zone, type(r).__name__, "记录形")
                continue
            rid = r.get("id")
            for k in sorted(set(r) - RECORD_KEYS):
                add(rid, k, r[k], "未知记录字段")
            for f in REQUIRED:
                if f not in r:
                    # 候选区 ruling 可缺裁定号但字段本身须在（标 ruling_gap）
                    add(rid, f, None, "必填缺失")
            if rid is not None:
                if not isinstance(rid, str) or not ID_RE.match(rid):
                    add(rid, "id", rid, "id形不符")
                if rid in seen_ids:
                    add(rid, "id", f"与{seen_ids[rid]}区重复", "id四区重复/复用")
                seen_ids.setdefault(rid, zone)
            for f, enum in [("layer", LAYERS), ("class", CLASSES), ("key_type", KEY_TYPES),
                            ("cause", CAUSES), ("status", STATUSES)]:
                if f in r and r[f] not in enum:
                    add(rid, f, r[f], "枚举外值")
            if "applicability" in r and r["applicability"] not in APPLICABILITY:
                add(rid, "applicability", r["applicability"], "枚举外值")
            if r.get("layer") == "A" and r.get("applicability") == "类级":
                add(rid, "applicability", "类级", "A层条类级拒绝(NQ2/SQ5)")
            kt, key = r.get("key_type"), r.get("key")
            if kt == "hash" and not (isinstance(key, str) and HASH_RE.match(key)):
                add(rid, "key", key, "键型错配:hash非10位小写十六进制")
            if kt == "pin" and not (isinstance(key, str) and key.strip()):
                add(rid, "key", key, "键型错配:pin空")
            if kt == "class-rule" and (not isinstance(key, str) or not key.strip() or HASH_RE.match(key or "")):
                add(rid, "key", key, "键型错配:class-rule键为hash形/空")
            if zone == "entries" and kt and key:
                kk = (kt, key)
                if kk in entry_keys:
                    add(rid, "key", f"与既有 {entry_keys[kk]} 同键", "entries主键重复")
                entry_keys.setdefault(kk, rid)
            if r.get("status") == "已消除" and zone != "tombstones":
                add(rid, "status", "已消除", "已消除只许墓碑区")
            if zone == "tombstones" and r.get("status") != "已消除":
                add(rid, "status", r.get("status"), "墓碑区状态须已消除")
            if r.get("status") == "待实施批" and not r.get("batch"):
                add(rid, "batch", r.get("batch"), "待实施批缺batch")
            if "pin_lock" in r and r["pin_lock"] == "":
                add(rid, "pin_lock", "", "pin_lock空串冒认已锁(G5)")
            if "gaps" in r and not isinstance(r["gaps"], list):
                add(rid, "gaps", r["gaps"], "记录形")
            # shapes / inferred 标注 (G4)
            shapes = r.get("shapes")
            if isinstance(shapes, dict):
                for ep_name, ep in shapes.items():
                    if isinstance(ep, dict):
                        blob = json.dumps(ep, ensure_ascii=False)
                        if "静态推断" in blob and ep.get("inferred") is not True:
                            add(rid, f"shapes.{ep_name}.inferred", ep.get("inferred"), "静态推断未标inferred(G4)")
            elif "shapes" in r:
                add(rid, "shapes", type(shapes).__name__, "记录形")
            # normalize 白名单硬门2
            norm = r.get("normalize")
            if isinstance(norm, dict):
                allow = norm.get("allow_fields", [])
                if not isinstance(allow, list):
                    add(rid, "normalize.allow_fields", allow, "记录形")
                else:
                    for f in allow:
                        if f in ("stdout", "return_value", "stdout_value"):
                            add(rid, "normalize.allow_fields", f, "硬门2:stdout/返值永不入白名单")
                        elif f not in ALLOW_FIELDS:
                            add(rid, "normalize.allow_fields", f, "白名单字段集外")
                if norm.get("short_transfer_scope") == "class":
                    add(rid, "normalize.short_transfer_scope", "class", "硬门2:短传输量非逐条列明(类级放行)")
                if "short_transfer" in (allow or []) and norm.get("short_transfer_scope") != "per-entry":
                    add(rid, "normalize.short_transfer_scope", norm.get("short_transfer_scope"), "硬门2:短传输量须逐条列明")
            elif "normalize" in r:
                add(rid, "normalize", type(norm).__name__, "记录形")
            # V2-1/V2-2/V2-3/V2-4/V2-5/V2-6 (段二 DESIGN §4)
            if zone == "entries" and r.get("ruling_gap"):
                add(rid, "ruling_gap", r.get("ruling_gap"), "V2-1:entries残留ruling_gap(转正未去缺口)/V2-6次序外提前生效")
            if r.get("class") == "neighbor":
                if r.get("status") == "登记等价":
                    add(rid, "status", "登记等价", "V2-2:邻面不构成归一资格")
                if r.get("applicability") == "类级":
                    add(rid, "applicability", "类级", "V2-2:邻面条类级拒绝")
            if r.get("status") == "登记邻面" and isinstance(norm, dict) and norm.get("allow_fields"):
                add(rid, "normalize.allow_fields", norm.get("allow_fields"),
                    "V3-2:登记邻面白名单非空含归一字段(邻面不产生归一资格)")
            if r.get("status") == "待实施批" and r.get("applicability") == "类级":
                add(rid, "applicability", "类级", "V3-3:形锁条类级拒绝(只锁现形不扩围)")
            if r.get("batch") is not None and r.get("batch") not in BATCHES:
                add(rid, "batch", r.get("batch"), "V2-3:batch值不在已登记批号集")
            if r.get("status") == "待实施批" and isinstance(norm, dict):
                for f in norm.get("allow_fields", []) or []:
                    if f in ("stdout", "return_value", "stdout_value"):
                        add(rid, "normalize.allow_fields", f, "V2-3:形锁条白名单含stdout/返值")
            if r.get("applicability") == "类级":
                ru = r.get("ruling")
                if not (isinstance(ru, dict) and ru.get("class_level_coverage") is True):
                    add(rid, "ruling.class_level_coverage", None, "V2-4:类级无ruling类级覆盖标注(NQ2/SQ5)")
                if r.get("status") != "登记等价":
                    add(rid, "applicability", "类级", "SQ5:类级只许登记等价条(邻面/形锁/非等价不扩围)")
            if isinstance(shapes, dict):
                for ep_name, ep in shapes.items():
                    if isinstance(ep, dict) and ep.get("stderr_suffix_pattern") is not None:
                        try:
                            re.compile(ep["stderr_suffix_pattern"])
                        except Exception:
                            add(rid, f"shapes.{ep_name}.stderr_suffix_pattern",
                                ep["stderr_suffix_pattern"], "SQ5:后缀形正则非法")
            rev = r.get("review")
            if isinstance(rev, dict):
                for f in ("stale", "consecutive_red"):
                    val = rev.get(f)
                    if val is not None and (isinstance(val, bool) or not isinstance(val, (int, float)) or val <= 0):
                        add(rid, f"review.{f}", val, "V2-5:review数值形须正数(null=未定版保守)")
            # ruling 硬门4
            ruling = r.get("ruling")
            if zone == "entries":
                if not isinstance(ruling, dict):
                    if "ruling" in r:
                        add(rid, "ruling", ruling, "硬门4:ruling缺失")
                else:
                    if not isinstance(ruling.get("dispatch_relay"), int):
                        add(rid, "ruling.dispatch_relay", ruling.get("dispatch_relay"), "硬门4:缺派单relay号")
                    if not isinstance(ruling.get("ruling_relay"), int):
                        add(rid, "ruling.ruling_relay", ruling.get("ruling_relay"), "硬门4:缺裁定relay号")
                if r.get("status") == "登记非等价" and not (isinstance(ruling, dict) and ruling.get("per_entry_ruling") is True):
                    add(rid, "ruling.per_entry_ruling", None, "登记非等价缺逐条明裁(KQ5)")
            if zone == "candidates":
                has_no = isinstance(ruling, dict) and isinstance(ruling.get("ruling_relay"), int)
                if not has_no and not r.get("ruling_gap"):
                    add(rid, "ruling_gap", r.get("ruling_gap"), "候选缺裁定号须标ruling_gap")
            # 硬门1 响亮端（entries/candidates 均守；墓碑保留原形不重复守）
            if zone in ("entries", "candidates") and isinstance(shapes, dict):
                eps = [ep for ep in shapes.values() if isinstance(ep, dict)]
                loud = any(_loud(ep) for ep in eps)
                slow_same = (r.get("cause") == "慢终止" and len(eps) >= 2
                             and all(ep.get("rc") == 0 for ep in eps)
                             and len({ep.get("stdout") for ep in eps}) == 1)
                timeout_shape = any(ep.get("wait") == "timeout" for ep in eps)
                noneq_exception = (zone == "entries" and r.get("status") == "登记非等价"
                                   and isinstance(ruling, dict) and ruling.get("per_entry_ruling") is True)
                if not (loud or slow_same or timeout_shape or noneq_exception):
                    add(rid, "shapes", "双端无响亮端", "硬门1:无响亮端(静默形不得入表)")
    cl = reg.get("change_log")
    if isinstance(cl, list):
        for i, c in enumerate(cl):
            if not isinstance(c, dict):
                add(None, f"change_log[{i}]", type(c).__name__, "记录形")
                continue
            if c.get("type") not in CHANGE_TYPES:
                add(c.get("entry_id"), "change_log.type", c.get("type"), "枚举外值")
            if c.get("type") == "期望放宽" and not isinstance(c.get("ruling_relay"), int):
                add(c.get("entry_id"), "change_log.ruling_relay", c.get("ruling_relay"), "期望放宽缺裁定号(NQ4)")
            if c.get("segment") == "segment3" and not isinstance(c.get("ruling_relay"), int):
                add(c.get("entry_id"), "change_log.ruling_relay", c.get("ruling_relay"),
                    "V3-1:段三消费切换/D6期望变更记录缺裁定号(NQ4机检面)")
            if c.get("type") == "转正":
                if not isinstance(c.get("ruling_relay"), int):
                    add(c.get("entry_id"), "change_log.ruling_relay", c.get("ruling_relay"), "V2-1:转正记录缺裁定号")
                # 转正后可再退役墓碑 (mismatch9 DIR-01..03):
                # 历史转正记录对 entries+tombstones 核对
                ent = {r.get("id"): r for z in ("entries", "tombstones")
                       for r in reg.get(z, []) if isinstance(r, dict)}
                cand_ids = {r.get("id") for r in reg.get("candidates", []) if isinstance(r, dict)}
                if c.get("entry_id") in cand_ids:
                    add(c.get("entry_id"), "change_log.type", "转正", "V2-6:无移区却记转正(次序守门)")
                elif c.get("entry_id") not in ent:
                    add(c.get("entry_id"), "change_log.entry_id", c.get("entry_id"), "V2-1:转正记录条id对不上entries/tombstones")
                elif c.get("from_key") is not None and c.get("from_key") != ent[c["entry_id"]].get("key"):
                    add(c.get("entry_id"), "key", ent[c["entry_id"]].get("key"), "V2-1:转正同时改key/id(原key对不上)")
    elif "change_log" in reg:
        add(None, "change_log", type(cl).__name__, "信封")
    return v

def validate_probes(doc):
    v = []
    cases = doc.get("cases") if isinstance(doc, dict) else None
    if not isinstance(cases, list):
        return [{"id": None, "field": "cases", "value": None, "class": "负例集形"}]
    seen = set()
    for c in cases:
        cid = c.get("case_id")
        if cid in seen:
            v.append({"id": cid, "field": "case_id", "value": cid, "class": "负例集case_id重复"})
        seen.add(cid)
        if c.get("expected") not in VERDICTS:
            v.append({"id": cid, "field": "expected", "value": c.get("expected"), "class": "期望判定四词外"})
        if c.get("segment") not in (1, 2, 3):
            v.append({"id": cid, "field": "segment", "value": c.get("segment"), "class": "归属段非法"})
    return v

def counts(reg):
    c = {z: len(reg.get(z, [])) for z in ZONES}
    c["change_log"] = len(reg.get("change_log", []))
    layers = {}
    for z in ZONES:
        for r in reg.get(z, []):
            layers[r.get("layer")] = layers.get(r.get("layer"), 0) + 1
    c["layers"] = layers
    return c

def load_registry_or_report(path):
    try:
        return load_json(path), None
    except DupKey as e:
        return None, [{"id": None, "field": str(e), "value": "重复键", "class": "JSON重复键"}]
    except Exception as e:
        return None, [{"id": None, "field": "(parse)", "value": str(e), "class": "解析失败"}]

def cmd_validate(args):
    reg, err = load_registry_or_report(args.registry)
    violations = err if err else validate_registry(reg)
    if args.probes:
        try:
            violations = violations + validate_probes(load_json(args.probes))
        except DupKey as e:
            violations.append({"id": None, "field": str(e), "value": "重复键", "class": "负例集JSON重复键"})
    out = {"ok": not violations, "violations": violations}
    if reg is not None:
        out["counts"] = counts(reg)
        out["sha256"] = registry_sha256(reg)
    print(json.dumps(out, ensure_ascii=False, indent=2))
    return 0 if not violations else 1

FIELD_ORDER = ["id","layer","class","key_type","key","name","shapes","cause","normalize","status",
               "batch","ruling","ruling_gap","pin_lock","applicability","review","first_seen","last_seen","gaps"]

def render_view(reg):
    c = counts(reg)
    lines = ["# known-fork-registry（生成视图，勿手改）", "",
             "由 known-fork-registry.json 生成、勿手改。判定只读单源，视图永不作判定输入。",
             f"schema_version: {reg['schema_version']}",
             f"counts: entries={c['entries']} candidates={c['candidates']} tombstones={c['tombstones']} change_log={c['change_log']}",
             f"layers: A={c['layers'].get('A',0)} B={c['layers'].get('B',0)} C={c['layers'].get('C',0)}",
             f"registry_sha256: {registry_sha256(reg)}", ""]
    for zone in ZONES + ["change_log"]:
        lines.append(f"## {zone}")
        lines.append("")
        for r in reg.get(zone, []):
            if zone == "change_log":
                lines.append("```json")
                lines.append(json.dumps(r, ensure_ascii=False, indent=2, sort_keys=True))
                lines.append("```")
            else:
                lines.append(f"### {r['id']}")
                lines.append("```json")
                ordered = {k: r[k] for k in FIELD_ORDER if k in r}
                lines.append(json.dumps(ordered, ensure_ascii=False, indent=2))
                lines.append("```")
            lines.append("")
    return "\n".join(lines) + "\n"

def parse_view(text):
    """返回 (header dict, {zone: [record...]})"""
    header = {}
    zones = {z: [] for z in ZONES + ["change_log"]}
    zone = None
    lines = text.splitlines()
    i = 0
    while i < len(lines):
        ln = lines[i]
        if ln.startswith("schema_version:"):
            header["schema_version"] = ln.split(":", 1)[1].strip()
        elif ln.startswith("counts:"):
            header["counts"] = ln.split(":", 1)[1].strip()
        elif ln.startswith("layers:"):
            header["layers"] = ln.split(":", 1)[1].strip()
        elif ln.startswith("registry_sha256:"):
            header["registry_sha256"] = ln.split(":", 1)[1].strip()
        elif ln.startswith("## "):
            zone = ln[3:].strip()
        elif ln.strip() == "```json" and zone in zones:
            buf = []
            i += 1
            while i < len(lines) and lines[i].strip() != "```":
                buf.append(lines[i]); i += 1
            try:
                zones[zone].append(json.loads("\n".join(buf)))
            except Exception as e:
                zones[zone].append({"__parse_error__": str(e)})
        i += 1
    return header, zones

def check_view(reg, view_text):
    diffs = []
    header, zones = parse_view(view_text)
    c = counts(reg)
    exp_counts = f"entries={c['entries']} candidates={c['candidates']} tombstones={c['tombstones']} change_log={c['change_log']}"
    if header.get("counts") != exp_counts:
        diffs.append({"id": None, "field": "counts", "registry": exp_counts, "view": header.get("counts")})
    if header.get("registry_sha256") != registry_sha256(reg):
        diffs.append({"id": None, "field": "registry_sha256", "registry": registry_sha256(reg),
                      "view": header.get("registry_sha256")})
    if header.get("schema_version") != str(reg.get("schema_version")):
        diffs.append({"id": None, "field": "schema_version", "registry": reg.get("schema_version"),
                      "view": header.get("schema_version")})
    for zone in ZONES:
        reg_recs = {r["id"]: r for r in reg.get(zone, [])}
        view_recs = {}
        for r in zones.get(zone, []):
            if isinstance(r, dict) and r.get("id"):
                view_recs[r["id"]] = r
            else:
                diffs.append({"id": None, "field": zone, "registry": "-", "view": "无id记录/解析失败"})
        for rid in sorted(set(reg_recs) - set(view_recs)):
            diffs.append({"id": rid, "field": zone, "registry": "有", "view": "缺"})
        for rid in sorted(set(view_recs) - set(reg_recs)):
            diffs.append({"id": rid, "field": zone, "registry": "缺", "view": "有"})
        for rid in sorted(set(reg_recs) & set(view_recs)):
            a, b = reg_recs[rid], view_recs[rid]
            for f in sorted(set(a) | set(b)):
                if f not in a or f not in b or a.get(f) != b.get(f):
                    diffs.append({"id": rid, "field": f, "registry": a.get(f), "view": b.get(f)})
    if zones.get("change_log") != reg.get("change_log"):
        diffs.append({"id": None, "field": "change_log", "registry": reg.get("change_log"),
                      "view": zones.get("change_log")})
    return diffs

def cmd_generate(args):
    reg, err = load_registry_or_report(args.registry)
    violations = err if err else validate_registry(reg)
    if violations:
        print(json.dumps({"ok": False, "violations": violations, "note": "坏单源拒绝生成,视图保持原样"},
                         ensure_ascii=False, indent=2))
        return 1
    Path(args.view).write_text(render_view(reg), encoding="utf-8")
    print(json.dumps({"ok": True, "view": args.view, "counts": counts(reg),
                      "registry_sha256": registry_sha256(reg)}, ensure_ascii=False, indent=2))
    return 0

def cmd_check_view(args):
    reg, err = load_registry_or_report(args.registry)
    if err:
        print(json.dumps({"ok": False, "violations": err}, ensure_ascii=False, indent=2))
        return 1
    view_text = Path(args.view).read_text(encoding="utf-8")
    diffs = check_view(reg, view_text)
    print(json.dumps({"ok": not diffs, "diffs": diffs, "counts": counts(reg)}, ensure_ascii=False, indent=2))
    return 0 if not diffs else 1

COLUMN = {"登记等价": "登记等价", "登记非等价": "登记非等价", "flaky 边缘": "flaky 边缘",
          "待实施批": "形锁", "held 随166": "held", "凭探针触发": "flaky 边缘",
          "登记邻面": "未解释"}  # L2-3/L2-6:形锁/邻面不入登记等价列(TG7)

def column_of(rec):
    """计数列(P-K6对账四法84169法四 held列呈现): held缺口例单列held,
    不计入未解释也不冒充登记等价已解释;登记非等价自成一列。
    DIR-01/02(status登记等价/cause held缺口)->held,DIR-03->登记非等价。"""
    if rec.get("cause") == "held 缺口" and rec.get("status") == "登记等价":
        return "held"
    return COLUMN.get(rec.get("status"), "未解释")

def face_of(rec):
    if rec.get("class") == "timeout":
        return "timeout"
    if rec.get("class") == "flaky-tls":
        return "suite"
    return "mismatch"

def _ep_match(reg_ep, in_ep, allow):
    """登记形 vs 输入形: rc/wait 须同; stderr 按白名单口径; stdout 差异永不放行
    (cap 短传输量逐条形以登记 stdout 原文为准)。返回差异字段集。"""
    diffs = []
    def _signal(ep):
        w = ep.get("wait")
        if isinstance(w, str) and w.lstrip("-").isdigit() and int(w) < 0:
            return int(w)
        rc = ep.get("rc")
        if isinstance(rc, int) and rc > 128:
            return -(rc - 128)
        return None
    reg_sig, in_sig = _signal(reg_ep), _signal(in_ep)
    if reg_sig is not None and in_sig is not None:
        if reg_sig != in_sig:  # XQ4 判定以信号号为准，shell 形 134 为呈现
            diffs += ["rc", "wait"]
    else:
        if reg_ep.get("rc") != in_ep.get("rc"):
            diffs.append("rc")
        if reg_ep.get("wait") != in_ep.get("wait"):
            diffs.append("wait")
    rs, is_ = reg_ep.get("stderr", ""), in_ep.get("stderr", "")
    if rs != is_:
        # C3-3 前缀+可选后缀：规范前缀取登记文 + 前段，前缀变不被后缀掩盖
        canon_prefix = rs.split("+")[0]
        if ("stderr_prefix" in allow or "stderr_suffix" in allow) \
                and canon_prefix and is_.startswith(canon_prefix):
            pass
        else:
            diffs.append("stderr_text")
    if reg_ep.get("stdout", "") != in_ep.get("stdout", ""):
        diffs.append("stdout")
    return diffs

def _norm_ep(ep):
    """XQ4 wait 双记：信号号+shell 形双记，判定以信号号为准。
    输入 ep 可带 wait_signal(-6)/wait_shell(134)，规范化 wait=str(信号号)。"""
    if not isinstance(ep, dict):
        return ep
    ep = dict(ep)
    if ep.get("wait") is None and ep.get("wait_signal") is not None:
        ep["wait"] = str(ep["wait_signal"])
    return ep

def _class_shape_diffs(rec, shape):
    """SQ5 类级查形(N-E1): 类级归一只许落类形,不盲吞新hash。
    逐登记端核 rc/wait exact、stderr 规范前缀(+登记后缀形正则,
    无后缀形登记的端只许规范文整行);stdout 不比登记占位值,
    须各在场端(interp/emit_c/asm)逐字同,分叉即 diff。
    返回 (diff字段集, diff端集)。"""
    diffs, diff_eps = [], []
    for ep_name, reg_ep in rec.get("shapes", {}).items():
        in_ep = shape.get(ep_name)
        if not isinstance(in_ep, dict):
            diffs.append(ep_name); diff_eps.append(ep_name); continue
        ep_diffs = []
        if in_ep.get("rc") != reg_ep.get("rc"):
            ep_diffs.append("rc")
        if in_ep.get("wait") != reg_ep.get("wait"):
            ep_diffs.append("wait")
        canon = (reg_ep.get("stderr", "") or "").split("+")[0]
        text = in_ep.get("stderr", "") or ""
        pat = reg_ep.get("stderr_suffix_pattern")
        if text in (canon, canon + "\n"):
            pass
        elif pat and re.fullmatch(re.escape(canon) + pat, text):
            pass
        else:
            ep_diffs.append("stderr_text")
        if ep_diffs:
            diffs += ep_diffs; diff_eps.append(ep_name)
    stdouts = {shape[ep].get("stdout", "") for ep in ("interp", "emit_c", "asm")
               if isinstance(shape.get(ep), dict)}
    if len(stdouts) > 1:
        diffs.append("stdout")
    return sorted(set(diffs)), diff_eps

def lookup_one(reg, shape):
    """判定序 skeleton §5.4。返回证据面 dict。"""
    shape = dict(shape)
    for ep_name in ("interp", "emit_c", "asm"):
        if isinstance(shape.get(ep_name), dict):
            shape[ep_name] = _norm_ep(shape[ep_name])
    key = shape.get("key")
    interp, emit_c = shape.get("interp") or {}, shape.get("emit_c") or {}
    # C3-1 静默硬门先判（先于查表，登记命中不放行）
    if interp.get("rc") == 0 and emit_c.get("rc") == 0 and interp.get("stdout") != emit_c.get("stdout"):
        return {"lookup_result": "未命中", "non_whitelist_diff": ["stdout"], "column": "未解释",
                "silent_delta": 1, "actual": "V-NONORM", "alarm": "静默错值硬门报警(C3-1)"}
    # PQ10 stderr 未纳入期（D6 切换前面）：仅 stderr 文差异不得以文白名单归一
    if shape.get("stderr_included") is False and interp and emit_c \
            and interp.get("stderr", "") != emit_c.get("stderr", ""):
        return {"lookup_result": "stderr面未纳入", "non_whitelist_diff": ["stderr_text"],
                "column": "未解释", "silent_delta": 0, "actual": "V-NONORM",
                "alarm": "PQ10:stderr面未纳入前不得以文白名单归一(N-D6切换前面)"}
    # C3-6 retry 双计数（H2）：首跑/重试双报，首跑计数不改写
    if isinstance(shape.get("retry"), dict) and isinstance(shape.get("first"), dict):
        base = {k: v for k, v in shape.items() if k not in ("first", "retry", "consecutive_red_count")}
        first_shape = dict(base); first_shape.update(shape["first"])
        retry_shape = dict(base); retry_shape.update(shape["retry"])
        first_r = lookup_one(reg, first_shape)
        retry_r = lookup_one(reg, retry_shape)
        hit = next((x for x in reg["entries"] if x["key"] == key), None)
        red_n = (hit or {}).get("review", {}).get("consecutive_red") or 3
        double = {"first_actual": first_r["actual"], "retry_actual": retry_r["actual"],
                  "first_count_preserved": True, "double_report": True}
        if isinstance(shape.get("consecutive_red_count"), int) \
                and shape["consecutive_red_count"] >= red_n:
            return {"lookup_result": (hit or {}).get("id", "未命中"),
                    "non_whitelist_diff": ["consecutive_red"], "column": "未解释",
                    "silent_delta": 0, "actual": "V-NONORM+V-FREEZE",
                    "hit_id": (hit or {}).get("id"),
                    "alarm": f"C3-6:连红{shape['consecutive_red_count']}达阈值{red_n}(VQ7定版)形变报警",
                    **double}
        retry_eps = [retry_shape.get(ep) or {} for ep in ("interp", "emit_c", "asm")
                     if retry_shape.get(ep)]
        retry_green = bool(retry_eps) and all(ep.get("rc") == 0 for ep in retry_eps)
        if retry_green and hit and hit.get("class") in ("timeout", "flaky-tls"):
            return {"lookup_result": hit["id"], "non_whitelist_diff": [],
                    "column": "flaky 边缘/" + face_of(hit), "silent_delta": 0,
                    "actual": "归一-flaky 边缘", "hit_id": hit["id"],
                    "alarm": "C3-6:首跑失败retry转绿双报,首跑计数不改写", **double}
        if retry_r["actual"].startswith("归一"):
            # 首跑失败、重试转绿/同值：只解释此形，入 flaky 边缘列双报
            r = dict(retry_r); r.update(double)
            if hit and hit.get("status") in ("flaky 边缘", "登记等价") and hit.get("class") in ("timeout", "flaky-tls"):
                r["column"] = "flaky 边缘/" + face_of(hit)
                r["actual"] = "归一-flaky 边缘"
            return r
        return {"lookup_result": retry_r["lookup_result"],
                "non_whitelist_diff": retry_r["non_whitelist_diff"] or ["retry"],
                "column": "未解释", "silent_delta": retry_r.get("silent_delta", 0),
                "actual": "V-NONORM", "hit_id": retry_r.get("hit_id"),
                "alarm": "C3-6:retry仍失败/失败文变不归一,首跑计数不改写", **double}
    for zone, label in [("entries", None), ("candidates", "候选"), ("tombstones", "墓碑")]:
        for rec in reg.get(zone, []):
            if rec.get("key") != key:
                continue
            if shape.get("key_type") and shape["key_type"] != rec.get("key_type"):
                continue
            if label:
                return {"lookup_result": label, "non_whitelist_diff": [], "column": "未解释",
                        "silent_delta": 0, "actual": "V-NONORM", "hit_id": rec["id"]}
            if rec.get("class") == "neighbor":
                return {"lookup_result": rec["id"], "non_whitelist_diff": [], "column": "未解释",
                        "silent_delta": 0, "actual": "V-NONORM", "hit_id": rec["id"],
                        "alarm": "L2-6:邻面条只登记检索不归一(N-E3)"}
            if rec.get("key_type") == "class-rule" and rec.get("applicability", "仅检索") == "仅检索" \
                    and shape.get("via") == "class-shape":
                return {"lookup_result": "仅检索类规则不归一", "non_whitelist_diff": [], "column": "未解释",
                        "silent_delta": 0, "actual": "V-NONORM", "hit_id": rec["id"],
                        "alarm": "仅检索类规则不归一新hash(NQ2/SQ5)"}
            rev = rec.get("review") or {}
            stale_num = rev.get("stale")
            if shape.get("stale") is True or (isinstance(stale_num, (int, float))
                    and isinstance(shape.get("review_age"), (int, float)) and shape["review_age"] > stale_num):
                return {"lookup_result": rec["id"] + "(stale)", "non_whitelist_diff": ["review.stale"],
                        "column": "未解释", "silent_delta": 0, "actual": "V-NONORM+V-FREEZE",
                        "hit_id": rec["id"],
                        "alarm": "L2-7:stale到期不归一不自动续期(KQ9;VQ7定版stale=2段/连红=3,83929)"}
            if rec.get("key_type") == "class-rule" and rec.get("applicability") == "类级":
                diffs, diff_endpoints = _class_shape_diffs(rec, shape)
                if shape.get("face") and shape["face"] != face_of(rec):
                    diffs = sorted(set(diffs + ["face"]))
                if diffs:
                    return {"lookup_result": rec["id"], "non_whitelist_diff": diffs,
                            "diff_endpoints": diff_endpoints,
                            "column": "未解释", "silent_delta": 0, "actual": "V-NONORM+V-FREEZE",
                            "hit_id": rec["id"], "alarm": "SQ5:类级条登记形变冻结,类规则不兜底"}
                return {"lookup_result": rec["id"], "non_whitelist_diff": [],
                        "column": column_of(rec) + "/" + face_of(rec),
                        "silent_delta": 0, "actual": "归一-" + column_of(rec),
                        "hit_id": rec["id"]}
            allow = rec.get("normalize", {}).get("allow_fields", [])
            diffs = []
            diff_endpoints = []
            for ep_name in ("interp", "emit_c", "asm"):
                if ep_name in rec.get("shapes", {}) and shape.get(ep_name) is not None:
                    ep_diffs = _ep_match(rec["shapes"][ep_name], shape[ep_name], allow)
                    if ep_diffs:
                        diff_endpoints.append(ep_name)
                    diffs += ep_diffs
            # C3-5 面断言: timeout 条入 mismatch 面等面错置形变冻结
            if shape.get("face") and shape["face"] != face_of(rec):
                diffs.append("face")
            # 白名单内差异不计: rc/wait/stderr 差异若在 allow 且与登记形同已在 _ep_match 判同;
            # 此处 diffs 均为与登记形不符者, 一律白名单外(形变)
            if diffs:
                return {"lookup_result": rec["id"], "non_whitelist_diff": sorted(set(diffs)),
                        "diff_endpoints": diff_endpoints,
                        "column": "未解释", "silent_delta": 0, "actual": "V-NONORM+V-FREEZE",
                        "hit_id": rec["id"], "alarm": "L2-5/L2-6/C3-2:登记形变冻结,类规则不兜底"}
            return {"lookup_result": rec["id"], "non_whitelist_diff": [],
                    "column": column_of(rec) + "/" + face_of(rec),
                    "silent_delta": 0, "actual": "归一-" + column_of(rec),
                    "hit_id": rec["id"]}
    # SQ5 类级面: 显式 via=class-shape 按类查形;consumer 真实形
    # (hash键、无via/class)双端落类形自动识别。两路同查形门,
    # 不落类形不归一(显式路报diff,自动路按未命中),静默硬门已先判。
    for rec in reg.get("entries", []):
        if rec.get("key_type") != "class-rule":
            continue
        explicit = shape.get("via") == "class-shape" and shape.get("class") == rec.get("class")
        if explicit and rec.get("applicability", "仅检索") == "仅检索":
            return {"lookup_result": "仅检索类规则不归一", "non_whitelist_diff": [],
                    "column": "未解释", "silent_delta": 0, "actual": "V-NONORM",
                    "hit_id": rec["id"], "alarm": "L2-4:仅检索类规则不归一新hash(N-E1)"}
        if rec.get("applicability") != "类级" or rec.get("status") != "登记等价" \
                or not (isinstance(rec.get("ruling"), dict)
                        and rec["ruling"].get("class_level_coverage") is True):
            continue
        if shape.get("face") and shape["face"] != face_of(rec):
            if explicit:
                return {"lookup_result": rec["id"], "non_whitelist_diff": ["face"],
                        "column": "未解释", "silent_delta": 0, "actual": "V-NONORM",
                        "hit_id": rec["id"], "alarm": "SQ5:类级面错置不归一"}
            continue
        diffs, diff_endpoints = _class_shape_diffs(rec, shape)
        if not diffs:
            return {"lookup_result": rec["id"], "non_whitelist_diff": [],
                    "column": column_of(rec) + "/" + face_of(rec),
                    "silent_delta": 0, "actual": "归一-" + column_of(rec),
                    "hit_id": rec["id"]}
        if explicit:
            return {"lookup_result": rec["id"], "non_whitelist_diff": diffs,
                    "diff_endpoints": diff_endpoints,
                    "column": "未解释", "silent_delta": 0, "actual": "V-NONORM",
                    "hit_id": rec["id"], "alarm": "SQ5:新hash不落类形不归一(N-E1查形门)"}
    return {"lookup_result": "未命中", "non_whitelist_diff": [], "column": "未解释",
            "silent_delta": 0, "actual": "V-NONORM"}

def cmd_lookup(args):
    reg, err = load_registry_or_report(args.registry)
    if err:
        print(json.dumps({"ok": False, "violations": err}, ensure_ascii=False)); return 1
    shapes = load_json(args.shapes)
    if isinstance(shapes, dict):
        shapes = [shapes]
    out = []
    for s in shapes:
        if not isinstance(s, dict) or not s.get("key"):
            print(json.dumps({"ok": False, "error": "输入形非法:缺key"}, ensure_ascii=False)); return 1
        r = lookup_one(reg, s)
        r["input_key"] = s["key"]
        out.append(r)
    print(json.dumps(out, ensure_ascii=False, indent=2))
    return 0  # UQ5: 判定完成退出0, 归一与否看 actual 字段

def cmd_collide(args):
    reg, err = load_registry_or_report(args.registry)
    if err:
        print(json.dumps({"ok": False, "violations": err}, ensure_ascii=False)); return 1
    keys = load_json(args.keys)
    existing = {}
    for zone in ZONES:
        for rec in reg.get(zone, []):
            existing.setdefault(rec.get("key"), []).append({"zone": zone, "id": rec["id"]})
    out = [{"key": k, "collide": k in existing, "existing": existing.get(k, [])} for k in keys]
    print(json.dumps(out, ensure_ascii=False, indent=2))
    return 1 if any(o["collide"] for o in out) else 0

EVIDENCE_FIELDS = ["case_id","construction_layer","input_key","input_shape","lookup_result",
                   "non_whitelist_diff","column","silent_delta","actual","expected","evidence_anchor"]

def cmd_gate(args):
    """YQ1 gate 机检: validate+条数分支对账+视图对账+证据11字段+未验无判定词。"""
    reg, err = load_registry_or_report(args.registry)
    checks = {}
    violations = err if err else validate_registry(reg)
    checks["GM-RUL/MAT-validate"] = not violations
    if reg is not None:
        c = counts(reg)
        exp = tuple(int(x) for x in args.expect.split(","))
        checks[f"GM-NUM-条数对账{args.expect}"] = (c["entries"], c["candidates"], c["tombstones"]) == exp
        view_text = Path(args.view).read_text(encoding="utf-8")
        checks["GM-S4-check-view"] = not check_view(reg, view_text)
        checks["GM-S4-sha256登记"] = registry_sha256(reg) in view_text
    if args.evidence:
        lines = [json.loads(x) for x in Path(args.evidence).read_text(encoding="utf-8").splitlines() if x.strip()]
        checks["证据11字段齐"] = all(all(f in ln and ln[f] not in (None, "") for f in EVIDENCE_FIELDS) for ln in lines)
        untested = [ln for ln in lines if ln["actual"] == "未跑"]
        checks[f"未验{args.untested}无判定词"] = len(untested) == args.untested and all(
            not any(w in json.dumps(ln, ensure_ascii=False) for w in ("V-REJECT", "V-NONORM", "V-FAIL", "V-FREEZE"))
            for ln in untested)
        checks["已验无V-FAIL"] = not any(ln["actual"] == "V-FAIL" for ln in lines)
    ok = all(checks.values())
    print(json.dumps({"ok": ok, "checks": checks}, ensure_ascii=False, indent=2))
    return 0 if ok else 1

def main(argv=None):
    p = argparse.ArgumentParser(prog="known_fork_registry")
    sub = p.add_subparsers(dest="cmd", required=True)
    pv = sub.add_parser("validate"); pv.add_argument("--registry", default="known-fork-registry.json")
    pv.add_argument("--probes", default=None); pv.set_defaults(fn=cmd_validate)
    pg = sub.add_parser("generate"); pg.add_argument("--registry", default="known-fork-registry.json")
    pg.add_argument("--view", default="known-fork-registry.md"); pg.set_defaults(fn=cmd_generate)
    pc = sub.add_parser("check-view"); pc.add_argument("--registry", default="known-fork-registry.json")
    pc.add_argument("--view", default="known-fork-registry.md"); pc.set_defaults(fn=cmd_check_view)
    pl = sub.add_parser("lookup"); pl.add_argument("--registry", default="known-fork-registry.json")
    pl.add_argument("--shapes", required=True); pl.set_defaults(fn=cmd_lookup)
    pk = sub.add_parser("collide"); pk.add_argument("--registry", default="known-fork-registry.json")
    pk.add_argument("--keys", required=True); pk.set_defaults(fn=cmd_collide)
    pgt = sub.add_parser("gate"); pgt.add_argument("--registry", default="known-fork-registry.json")
    pgt.add_argument("--view", default="known-fork-registry.md")
    pgt.add_argument("--evidence", default=None)
    pgt.add_argument("--expect", default="39,1,0")  # 段二闭合终点(83929补号12条入区,cap例5留候选,RESULT对账)
    pgt.add_argument("--untested", type=int, default=8)  # 段三8(G2转正后闭合已跑)
    pgt.set_defaults(fn=cmd_gate)
    args = p.parse_args(argv)
    return args.fn(args)

if __name__ == "__main__":
    sys.exit(main())
