#!/usr/bin/env python3
"""Census of emit_builtins (lib/emit_asm.ml 9641..145492) in sart-wt (read-only).
Classifies every line: raw-string {|..|} interior, normal-string interior,
comment interior, blank, or OCaml code. Also pattern counts on code lines,
raw-run stats, gate inventory, asm label inventory, chunk table for batching.
"""
import re, json, collections, pathlib
SRC = pathlib.Path.home()/"workspace/bear-ocaml/sart-wt/lib/emit_asm.ml"
LO, HI = 9641, 145492  # emit_builtins .. line before emit_asm_to
lines = SRC.read_text(encoding="utf-8", errors="replace").split("\n")
seg = lines[LO-1:HI]  # 0-based slice, seg[i] is line LO+i
assert seg[0].startswith("let emit_builtins"), seg[0]

# --- lexer state machine over chars, tagging each line by dominant state ---
# states: code, raw(tag), str, comment(depth)
kind = []          # per line: 'raw'|'str'|'comment'|'blank'|'code'
raw_runs = []      # (start_line, end_line, opener_code_prefix)
state = ("code", None)
comment_depth = 0
cur_raw_start = None
for i, ln in enumerate(seg):
    lno = LO + i
    start_state = state[0]
    j, n = 0, len(ln)
    saw_code = saw_raw = saw_str = saw_comment = False
    while j < n:
        st, tag = state
        if st == "raw":
            saw_raw = True
            close = "|" + tag + "}"
            k = ln.find(close, j)
            if k < 0: j = n
            else:
                j = k + len(close); state = ("code", None)
                if cur_raw_start is not None:
                    raw_runs.append((cur_raw_start, lno)); cur_raw_start = None
        elif st == "str":
            saw_str = True
            c = ln[j]
            if c == "\\": j += 2
            elif c == '"': state = ("code", None); j += 1
            else: j += 1
        elif st == "comment":
            saw_comment = True
            if ln.startswith("(*", j): comment_depth += 1; j += 2
            elif ln.startswith("*)", j):
                comment_depth -= 1; j += 2
                if comment_depth == 0: state = ("code", None)
            else: j += 1
        else:  # code
            if ln.startswith("(*", j):
                state = ("comment", None); comment_depth = 1; saw_comment = True; j += 2
            elif ln[j] == '"':
                state = ("str", None); saw_str = True; j += 1
            elif ln[j] == "{":
                m = re.match(r"\{([a-z_][a-z0-9_]*)?\|", ln[j:])
                if m:
                    state = ("raw", m.group(1) or ""); saw_raw = True
                    cur_raw_start = lno; j += m.end()
                else: saw_code = True; j += 1
            elif ln[j] == "'" and re.match(r"'(\\.|[^'\\])'", ln[j:]):
                saw_code = True; j += len(re.match(r"'(\\.|[^'\\])'", ln[j:]).group(0))
            else:
                if not ln[j].isspace(): saw_code = True
                j += 1
    if not ln.strip() and start_state == "code":
        kind.append("blank")
    elif start_state == "raw" or (saw_raw and not saw_code):
        kind.append("raw")
    elif start_state == "comment" and not saw_code:
        kind.append("comment")
    elif start_state == "str" and not saw_code:
        kind.append("str")
    else:
        kind.append("code")
if cur_raw_start is not None:
    raw_runs.append((cur_raw_start, HI))

cnt = collections.Counter(kind)
total = len(seg)
code_idx = [i for i, k in enumerate(kind) if k == "code"]
code_text = "\n".join(seg[i] for i in code_idx)

def count(pat, text=code_text):
    return len(re.findall(pat, text))

patterns = {
    "e_raw_open (e {|)": count(r"\be\s*\{\|"),
    "e_str (e \")": count(r'\be\s*"'),
    "e_sprintf": count(r"\be\s*\(\s*Printf\.sprintf"),
    "e_other_expr": count(r"\be\s*\(") - count(r"\be\s*\(\s*Printf\.sprintf"),
    "Printf.sprintf total": count(r"Printf\.sprintf"),
    "exists_undef": count(r"\bexists_undef\b"),
    "exists_declared": count(r"\bexists_declared\b"),
    "declared \"..\"": count(r'\bdeclared\s*"'),
    "called \"..\"": count(r'\bcalled\s*"'),
    "defined \"..\"": count(r'\bdefined\s*"'),
    "if ": count(r"(?m)^\s*if\b") + count(r"\bif\b") - count(r"(?m)^\s*if\b"),
    "let bindings": count(r"\blet\s+(?:rec\s+)?[a-z_(]"),
    "let rec": count(r"\blet\s+rec\b"),
    "ref ": count(r"\bref\b"),
    ":=": count(r":="),
    "incr/decr": count(r"\b(?:incr|decr)\b"),
    "Hashtbl.": count(r"Hashtbl\."),
    "List.": count(r"List\."),
    "Array.": count(r"Array\."),
    "String.": count(r"String\."),
    "Util.": count(r"Util\."),
    "Sys.getenv": count(r"Sys\.getenv"),
    "match": count(r"\bmatch\b"),
    "begin/end": count(r"\bbegin\b"),
    "raise": count(r"\braise\b"),
    "for/while": count(r"\b(?:for|while)\b"),
    "fun ": count(r"\bfun\s"),
    "out_add": count(r"out_add"),
    "concat ^": count(r"\^"),
    "gate_ refs": count(r"gate_[a-z0-9_]+"),
    "mode/link/dynamic refs": count(r"\b(?:mode|link|dynamic)\b"),
}
# raw run size distribution
run_lens = sorted(b - a + 1 for a, b in raw_runs)
def pct(p): return run_lens[min(len(run_lens)-1, int(p*len(run_lens)))] if run_lens else 0
# asm labels inside raw lines: ^name: or ^.Lname:
labels = []
for i, k in enumerate(kind):
    if k == "raw":
        m = re.match(r"^([A-Za-z_.$][\w.$]*):", seg[i])
        if m: labels.append((LO+i, m.group(1)))
sa_labels = [x for x in labels if x[1].startswith("sa_")]
# section headers in raw
sections = [(LO+i, seg[i].strip()[:90]) for i, k in enumerate(kind)
            if k == "raw" and "# ----" in seg[i]]
# gate condition lines (code lines with if + gate predicate)
gate_lines = [LO+i for i in code_idx
              if re.search(r"\bif\b", seg[i]) and re.search(
                  r"exists_undef|exists_declared|declared |called |defined |gate_|thr_mode|dynamic|mode\s*=|mode\s*<>", seg[i])]
# sprintf format verbs census
verbs = collections.Counter(re.findall(r"%[-+ #0-9.*]*(?:l{0,2})?[diouxXeEfFgGcs%]", code_text))
# chunks of 5000 lines: composition
chunks = []
for base in range(0, total, 5000):
    c = collections.Counter(kind[base:base+5000])
    chunks.append({"from": LO+base, "to": min(HI, LO+base+4999),
                   **{k: c.get(k, 0) for k in ("raw","code","comment","str","blank")}})
# longest code-only stretches (hard parts): runs of code/comment lines w/o raw
hard = []
run = 0; run_start = 0
for i, k in enumerate(kind + ["raw"]):
    if k in ("code", "comment", "str", "blank"):
        if run == 0: run_start = i
        run += 1
    else:
        if run >= 40: hard.append((LO+run_start, LO+i-1, run))
        run = 0
hard.sort(key=lambda x: -x[2])

out = {
    "range": [LO, HI], "total_lines": total, "bytes": sum(len(x)+1 for x in seg),
    "line_kinds": dict(cnt),
    "line_kinds_pct": {k: round(100*v/total, 2) for k, v in cnt.items()},
    "raw_runs": {"count": len(raw_runs), "total_span_lines": sum(run_lens),
                 "median": pct(0.5), "p90": pct(0.9), "max": run_lens[-1] if run_lens else 0,
                 "runs_ge_100": sum(1 for x in run_lens if x >= 100),
                 "runs_le_3": sum(1 for x in run_lens if x <= 3)},
    "patterns_on_code_lines": patterns,
    "sprintf_verbs": dict(verbs.most_common()),
    "asm_labels_total": len(labels), "sa_labels": len(sa_labels),
    "section_headers": len(sections),
    "gate_if_lines": len(gate_lines),
    "chunks_5000": chunks,
    "hard_code_stretches_ge40_top25": hard[:25],
    "hard_code_stretches_ge40_count": len(hard),
    "hard_code_stretches_ge40_lines": sum(x[2] for x in hard),
    "sections_sample": sections[:40],
}
print(json.dumps(out, ensure_ascii=False, indent=1))
pathlib.Path(__file__).with_name("census.json").write_text(
    json.dumps(out, ensure_ascii=False, indent=1), encoding="utf-8")
# save kind map for generator use
pathlib.Path(__file__).with_name("line_kinds.txt").write_text(
    "\n".join(f"{LO+i} {k}" for i, k in enumerate(kind)), encoding="utf-8")
