#!/usr/bin/env python3
"""Static error/conversion census for interp.rt (OCaml verbatim -> rattle).
Compiler census is in logs/: original fails pre-parse on `mod n;`
(line 5440, inside OCaml comment); with that one token neutralised
in interp_census.rt, rattle reports 121 parse errors (100 shown,
to line 14834). Parse recovery skips large spans, so the static
counts below are the real remaining-conversion measure."""
import re, json, pathlib, collections
src = pathlib.Path.home() / "workspace/bear-ocaml/sart-wt/sart/thread6/interp.rt"
t = src.read_text(errors="replace"); lines = t.splitlines()
def cnt(pat, flags=0): return len(re.findall(pat, t, flags))
def lcnt(pat): return sum(1 for l in lines if re.search(pat, l))
cats = {
 "lines": len(lines), "bytes": len(t.encode()),
 "top_let": lcnt(r"^let "), "top_let_rec": lcnt(r"^let rec "),
 "top_type": lcnt(r"^type "), "top_and": lcnt(r"^and "),
 "top_exception": lcnt(r"^exception "), "top_external": lcnt(r"^external "),
 "top_open": lcnt(r"^open "),
 "ocaml_comment_openers": cnt(r"\(\*"),
 "match_kw": cnt(r"\bmatch\b"), "function_kw": cnt(r"\bfunction\b"),
 "fun_kw": cnt(r"\bfun\b"), "try_kw": cnt(r"\btry\b"),
 "raise_kw": cnt(r"\braise\b"), "begin_kw": cnt(r"\bbegin\b"),
 "while_kw": cnt(r"\bwhile\b"), "for_kw": cnt(r"\bfor\b"),
 "mutable_fields": cnt(r"\bmutable\s+\w+\s*:"),
 "ref_word": cnt(r"\bref\b"), "ref_assign": cnt(r":="),
 "field_array_assign": cnt(r"<-"), "incr": cnt(r"\bincr\b"), "decr": cnt(r"\bdecr\b"),
 "labelled_arg_tilde": cnt(r"~\w+"), "optional_arg_q": cnt(r"\?\w+"),
 "poly_variant_backtick": cnt(r"`[A-Z]\w*"),
 "int64_literal_L": cnt(r"\b\d[\d_]*L\b"), "float_ops": cnt(r"\+\.|\-\.|\*\.|/\."),
 "string_concat_caret": cnt(r"\^"),
 "array_index_dot_paren": cnt(r"\.\("), "string_index_dot_bracket": cnt(r"\.\["),
}
mods = collections.Counter(re.findall(r"\b([A-Z][A-Za-z0-9_]*)\.", t))
cats["module_refs_top30"] = mods.most_common(30)
cats["module_refs_total"] = sum(mods.values())
cats["distinct_modules"] = len(mods)
# top-level decl spans (largest remaining chunks)
decls = [(i+1, l[:80]) for i, l in enumerate(lines)
         if re.match(r"^(let |let rec |type |exception |external )", l)]
spans = []
for (ln, name), (nxt, _) in zip(decls, decls[1:] + [(len(lines)+1, "")]):
    spans.append((nxt-ln, ln, name))
cats["top_decls"] = len(decls)
cats["largest_spans"] = sorted(spans, reverse=True)[:20]
out = pathlib.Path(__file__).parent
(out / "census.json").write_text(json.dumps(cats, indent=1))
print(json.dumps(cats, indent=1))
