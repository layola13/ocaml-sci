#!/usr/bin/env python3
"""sart round4 thread8: emit_builtins tail shape census.

Line-accounted classification (every line exactly one bucket) for:
  emit_builtins whole 9641..145492, batch1 done 9641..15467,
  remaining 15468..145492, tail 135359..145492 (Dyn_loader dispatch
  to end), dispatch 135359..135410, stub+tui 145454..145492,
  external modules dyn_loader/tui/dlcodec/quic_h3 (whole files),
  plus gate inventory, external call sites, local helper defs.
Source read-only: sart-wt/lib. Outputs census.json + CENSUS.md.
"""
import collections, json, pathlib, re, sys
sys.path.insert(0, str(pathlib.Path(__file__).parent))
from ocaml_scan import scan

B = pathlib.Path(__file__).resolve().parent.parent
LIB = pathlib.Path.home() / "workspace/bear-ocaml/sart-wt/lib"

def raw_kind(raw):
    before = raw["before"]
    if ("exists_undef" in before or "exists_declared" in before
            or "exists_names" in before):
        return "raw:gate_names"
    if re.search(r"\blet\s+\w+_raw\s*=\s*$", before) or "builtin_externs_raw" in before:
        return "raw:data_table"
    if "tuple_raw" in before:
        return "raw:tuple_table"
    if (re.search(r"(^|\s)(e|l|ins)\s*$", before)
            or before.rstrip().endswith(("[", ";")) or not before.strip()):
        return "raw:template"  # list element / e argument
    return "raw:other"

def code_kind(code):
    c = code.strip()
    if re.match(r"e\s+\"", c): return "code:e_string"
    if re.match(r"e\s+\(Printf\.sprintf", c): return "code:e_sprintf"
    if re.match(r"e\s+\(", c): return "code:e_expr"
    if re.match(r"e\b", c): return "code:e_other"
    if re.match(r"(ins|List\.iter|Array\.iter)\b", c): return "code:iter_list"
    if re.match(r"if\b", c): return "code:if_gate"
    if re.match(r"end\b", c): return "code:end_else"
    if re.match(r"let\b", c): return "code:let_def"
    if re.search(r"\b(Dyn_loader_asm|Dlcodec_asm|Tui_asm|Quic_h3_asm|Hpack|Unicode_data)\.", c):
        return "code:external_ref"
    if "Printf.sprintf" in c: return "code:sprintf"
    if re.fullmatch(r"[\[\];\s]*", c): return "code:list_punct"
    if re.match(r"(sym|fn|node_stack_call|sec)\s", c): return "code:helper_call"
    if re.match(r"\"", c): return "code:string_elem"
    return "code:other"

def classify(lines, raws, lo, hi):
    buckets = collections.Counter()
    other_samples = []
    for ln in range(lo, hi + 1):
        line = lines[ln - 1]
        if line["raws"]:
            buckets[raw_kind(raws[line["raws"][0]])] += 1
        elif not line["code"].strip():
            buckets["comment" if line["comment"] else "blank"] += 1
        else:
            k = code_kind(line["code"])
            buckets[k] += 1
            if k == "code:other" and len(other_samples) < 40:
                other_samples.append([ln, line["code"].strip()[:140]])
    total = hi - lo + 1
    assert sum(buckets.values()) == total, (lo, hi, buckets, total)
    raw_in = [r for r in raws if lo <= r["start"] <= hi]
    return {
        "range": [lo, hi], "lines": total,
        "buckets": dict(sorted(buckets.items(), key=lambda kv: -kv[1])),
        "raw_literals": len(raw_in),
        "raw_content_bytes": sum(len(r["content"].encode()) for r in raw_in),
        "other_samples": other_samples,
    }

def main():
    emit_text = (LIB / "emit_asm.ml").read_text(encoding="utf-8")
    lines, raws = scan(emit_text)
    out = {"source": "sart-wt/lib/emit_asm.ml (read-only)",
           "emit_builtins": [9641, 145492]}
    out["whole"] = classify(lines, raws, 9641, 145492)
    out["batch1_done_round3"] = classify(lines, raws, 9641, 15467)
    out["remaining"] = classify(lines, raws, 15468, 145492)
    out["tail_135359_end"] = classify(lines, raws, 135359, 145492)
    out["dispatch_dyn_dlcodec"] = classify(lines, raws, 135359, 135410)
    out["tui_plus_stub"] = classify(lines, raws, 145454, 145492)
    out["pre_tail_remaining"] = classify(lines, raws, 15468, 135358)

    # external call sites + qualified refs inside emit_builtins (code only)
    sites, quals = [], collections.Counter()
    for ln in range(9641, 145493):
        code = lines[ln - 1]["code"]
        for m in re.finditer(r"\b([A-Z][A-Za-z0-9_]*)\.([a-z_][A-Za-z0-9_]*)", code):
            quals[m.group(0)] += 1
            if m.group(1) in ("Dyn_loader_asm", "Dlcodec_asm", "Tui_asm",
                              "Quic_h3_asm", "Hpack", "Unicode_data",
                              "Sa_regalloc"):
                sites.append([ln, m.group(0)])
    out["external_sites"] = sites
    out["qualified_refs_top"] = quals.most_common(20)
    # local dtls call (defined 6968..9639, outside emit_builtins)
    out["dtls"] = {"def": [6968, 9639],
                   "call_sites": [ln for ln in range(9641, 145493)
                                  if "emit_dtls_server_asm" in lines[ln - 1]["code"]],
                   "shape": classify(lines, raws, 6968, 9639)}
    out["builtin_externs_raw"] = {
        "range": [6289, 6795],
        "names": len([w for r in raws if r["start"] == 6290
                      for w in r["content"].split()])}

    # top-level gates in remaining: indent-2 `if` starts
    gates = []
    for ln in range(15468, 145493):
        code = lines[ln - 1]["code"]
        if re.match(r"  if\b", code):
            cond = code.strip()
            # append following code lines until then/begin on same stmt head
            j = ln
            while "then" not in cond and j < ln + 30:
                j += 1
                cond += " " + lines[j - 1]["code"].strip()
            kind = ("exists_undef" if "exists_undef" in cond else
                    "exists_declared" if "exists_declared" in cond else
                    "declared/defined/called" if re.search(r"\b(declared|defined|called)\b", cond) else
                    "dynamic/mode" if re.search(r"\b(dynamic|mode)\b", cond) else "other")
            cond = re.sub(r"\x00\d+\x00", "{|names|}", cond)
            gates.append({"line": ln, "kind": kind, "cond": cond[:180]})
    out["top_gates_remaining"] = {
        "count": len(gates),
        "by_kind": dict(collections.Counter(g["kind"] for g in gates)),
        "gates": gates}
    # all ifs by indent in remaining
    ifs = collections.Counter()
    for ln in range(15468, 145493):
        code = lines[ln - 1]["code"]
        m = re.match(r"( *)if\b", code)
        if m:
            ifs[len(m.group(1))] += 1
    out["ifs_by_indent_remaining"] = dict(sorted(ifs.items()))
    # local helper defs in remaining (let name args =)
    helpers = []
    for ln in range(15468, 145493):
        code = lines[ln - 1]["code"]
        m = re.match(r"\s*let (?:rec )?([a-z_][\w']*) ((?:[a-z_][\w']* )+)= ?", code)
        if m:
            helpers.append([ln, m.group(1)])
    out["local_helpers_remaining"] = helpers

    out["external_modules"] = {}
    for f in ["dyn_loader_asm.ml", "tui_asm.ml", "dlcodec_asm.ml",
              "quic_h3_asm.ml", "hpack.ml"]:
        text = (LIB / f).read_text(encoding="utf-8")
        ls, rs = scan(text)
        n = len(text.splitlines())
        entry = classify(ls, rs, 1, n)
        entry["defs"] = [[i + 1, ls[i]["code"].strip()[:100]]
                         for i in range(n) if re.match(r"let\b", ls[i]["code"])]
        out["external_modules"][f] = entry

    (B / "census.json").write_text(json.dumps(out, indent=1, ensure_ascii=False) + "\n")

    def table(title, c):
        rows = [f"### {title} ({c['range'][0]}..{c['range'][1]}, {c['lines']} lines, "
                f"{c['raw_literals']} raw literals, {c['raw_content_bytes']} raw bytes)", "",
                "| bucket | lines | % |", "|---|---:|---:|"]
        for k, v in c["buckets"].items():
            rows.append(f"| {k} | {v} | {100*v/c['lines']:.1f} |")
        return rows + [""]
    md = ["# emit_builtins 尾部形状普查 (sart round4 thread8, 2026-12-31)", "",
          "源 sart-wt/lib/emit_asm.ml 只读。emit_builtins 9641..145492 共 135,852 行；",
          "第三轮 batch1 已转 9641..15467 (5,827)；剩余 15468..145492 共 130,025 行。",
          "尾部定义 = 135359..145492 (Dyn_loader 分发起到函数尾, 10,134 行)。",
          "每行恰入一桶 (raw span / comment / blank / code 子形), 行账闭合 (assert)。", ""]
    for title, key in [("剩余 remaining", "remaining"),
                       ("尾部 tail", "tail_135359_end"),
                       ("尾前剩余 pre-tail", "pre_tail_remaining"),
                       ("Dyn/Dlcodec 分发", "dispatch_dyn_dlcodec"),
                       ("Tui+stub 尾", "tui_plus_stub")]:
        md += table(title, out[key])
    md += ["## 外部 emit 调用点 (emit_builtins 内, code only)", ""]
    for ln, q in sites:
        md.append(f"- {ln}: `{q}`")
    md += [f"- dtls 本地函数 emit_dtls_server_asm 定义 6968..9639, 调用点 {out['dtls']['call_sites']}",
           f"- builtin_externs_raw 6289..6795, {out['builtin_externs_raw']['names']} names (stub 循环依赖)",
           "", "## 外部模块形状", ""]
    for f, e in out["external_modules"].items():
        md += table(f, e)
    md += ["## 剩余顶层门 (indent=2 if)", "",
           f"共 {out['top_gates_remaining']['count']} 个, by_kind={out['top_gates_remaining']['by_kind']}",
           f"全部 if 按缩进: {out['ifs_by_indent_remaining']}",
           f"本地 helper 定义 (剩余): {helpers}", "",
           "## code:other 样本 (剩余, 前 40)", ""]
    for ln, s in out["remaining"]["other_samples"]:
        md.append(f"- {ln}: `{s}`")
    (B / "CENSUS.md").write_text("\n".join(md) + "\n", encoding="utf-8")
    print(json.dumps({k: out[k]["buckets"] for k in
                      ["remaining", "tail_135359_end", "dispatch_dyn_dlcodec",
                       "tui_plus_stub"]}, indent=1))
    print("external sites", sites)
    print("gates", out["top_gates_remaining"]["count"], out["top_gates_remaining"]["by_kind"])
    print("helpers", helpers)
    for f, e in out["external_modules"].items():
        print(f, e["lines"], e["buckets"])

if __name__ == "__main__":
    main()
