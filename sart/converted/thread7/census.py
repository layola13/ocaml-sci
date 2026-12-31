#!/usr/bin/env python3
"""Mechanical error/construct census of thread7 verbatim OCaml .rt files.
Counts include comments/strings (grep-class census, not semantic proof)."""
import pathlib, re, collections, json

SRC = pathlib.Path.home() / "workspace/bear-ocaml/sart-wt/sart/thread7"
OUT = pathlib.Path(__file__).parent
PATTERNS = {
    "ref": r"\bref\b", ":=": r":=", "incr/decr": r"\b(?:incr|decr)\b",
    "Hashtbl.": r"\bHashtbl\.", "Buffer.": r"\bBuffer\.", "Bytes.": r"\bBytes\.",
    "Array.": r"\bArray\.", "List.": r"\bList\.", "String.": r"\bString\.",
    "Printf.": r"\bPrintf\.", "Sys.": r"\bSys\.", "Unix.": r"\bUnix\.",
    "Filename.": r"\bFilename\.", "Int64.": r"\bInt64\.", "Char.": r"\bChar\.",
    "raise": r"\braise\b", "try": r"\btry\b", "match": r"\bmatch\b",
    "function": r"\bfunction\b", "fun": r"\bfun\b", "module": r"\bmodule\b",
    "let rec": r"\blet rec\b", "and (mutual)": r"^and\b",
    "<- field assign": r"<-", "Obj.": r"\bObj\.", "ignore": r"\bignore\b",
    "begin/end": r"\bbegin\b", "while": r"\bwhile\b", "for": r"\bfor\b",
    "option Some/None": r"\b(?:Some|None)\b", "result Ok/Error": r"\b(?:Ok|Error)\b",
    "labelled ~arg": r"~[a-z_]", "optional ?arg": r"\?[a-z_]",
    "polymorphic variant `": r"`[A-Z]", "record {..}": r"\{[a-z_]+ *=",
    "string concat ^": r"\^", "Sa_types.": r"\bSa_types\.",
    "Syntax.": r"\bSyntax\.", "Cap_contract.": r"\bCap_contract\.",
    "Dce.": r"\bDce\.", "Gc.": r"\bGc\.",
}
res = {}
for name in ["emit_js", "emit_c", "emit_wasm"]:
    text = (SRC / f"{name}.rt").read_text(errors="replace")
    lines = text.splitlines()
    body = text.split("verbatim source body begins ---", 1)[-1]
    top = [(i + 1, l) for i, l in enumerate(lines)
           if re.match(r"^(let|type|exception|open|module)\b", l)]
    lets = [l for _, l in top if l.startswith("let ")]
    # largest top-level spans (next top-level item start)
    spans = []
    for (ln, l), (ln2, _) in zip(top, top[1:] + [(len(lines) + 1, "")]):
        m = re.match(r"^(?:let(?: rec)?|type|exception) +([A-Za-z0-9_']+)", l)
        spans.append((ln2 - ln, ln, m.group(1) if m else l[:40]))
    spans.sort(reverse=True)
    mods = collections.Counter(re.findall(r"\b([A-Z][A-Za-z0-9_]*)\.", body))
    res[name] = {
        "lines": len(lines), "bytes": len(text.encode()),
        "top_let": len(lets),
        "top_type": sum(1 for _, l in top if l.startswith("type ")),
        "top_exception": sum(1 for _, l in top if l.startswith("exception")),
        "top_open": [l for _, l in top if l.startswith("open ")],
        "counts": {k: len(re.findall(p, body, re.M)) for k, p in PATTERNS.items()},
        "modules_top15": mods.most_common(15),
        "largest_spans": spans[:12],
        "long_lines_gt300": sum(1 for l in lines if len(l) > 300),
        "long_line_bytes": sum(len(l) for l in lines if len(l) > 300),
    }
(OUT / "census.json").write_text(json.dumps(res, indent=1, ensure_ascii=False))
for n, r in res.items():
    print(n, r["lines"], "lines", r["bytes"], "B top_let", r["top_let"],
          "top_type", r["top_type"], "open", r["top_open"])
    print("  counts", {k: v for k, v in r["counts"].items() if v})
    print("  modules", r["modules_top15"])
    print("  largest", r["largest_spans"][:8])
    print("  long>300", r["long_lines_gt300"], r["long_line_bytes"], "B")
