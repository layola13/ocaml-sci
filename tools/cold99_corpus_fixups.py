#!/usr/bin/env python3
"""Corpus prerequisites for the 274-unit cold build (CI only).

The public ococ snapshot (layola13/ococ 617d13b7, sla/) plus
patches/sla-ownership-274.patch is not enough on its own: the
framed-clean extracted tree that reached 274/274 additionally
carried prerequisites (raw-pointer intrinsics wrapped in
`unsafe { ... }`, per the unified unsafe boundary) and
json-readonly / borrow-split corpus edits. Those edits were
never saved as a patch file, so this script re-applies them
generically: raw-memory intrinsics that require unsafe (see
require_unsafe sites in lib/sla/sla_lower.ml) are wrapped in
`unsafe { ... }`; the recursive json writers are rewritten
to &T _ref cores with by-value wrappers (json-readonly);
drive_ui/tui_wiring overlapping-borrow call sites are split
via a clone/copy first. Anything still rejected shows up as
failures/reject buckets in the cold99 summary.

Usage: cold99_corpus_fixups.py <ococ-sla-dir>
Prints per-file wrap counts and a total.
"""
import pathlib
import re
import sys

INTRINSICS = (
    "PTR_BYTE_ADD", "PTR_READ_U8", "PTR_READ_U64", "PTR_BYTE_AT",
    "PTR_BYTE_PUT", "PTR_WRITE_U64", "PTR_COPY_BYTES",
)
CALL = re.compile(r"\b(" + "|".join(INTRINSICS) + r")\s*\(")


def wrap_calls(text):
    out = []
    i = 0
    wraps = 0
    n = len(text)
    while i < n:
        ch = text[i]
        # Skip string literals verbatim.
        if ch == '"':
            j = i + 1
            while j < n and text[j] != '"':
                if text[j] == "\\":
                    j += 1
                j += 1
            out.append(text[i:j + 1])
            i = j + 1
            continue
        m = CALL.match(text, i)
        if m:
            # Already wrapped? Look back over emitted text.
            tail = "".join(out)[-40:]
            if re.search(r"unsafe\s*\{\s*$", tail):
                out.append(m.group(0))
                i = m.end()
                continue
            # Find matching close paren, string-aware.
            depth = 1
            j = m.end()
            while j < n and depth > 0:
                c = text[j]
                if c == '"':
                    j += 1
                    while j < n and text[j] != '"':
                        if text[j] == "\\":
                            j += 1
                        j += 1
                elif c == "(":
                    depth += 1
                elif c == ")":
                    depth -= 1
                j += 1
            out.append("unsafe { " + text[i:j] + " }")
            wraps += 1
            i = j
            continue
        out.append(ch)
        i += 1
    return "".join(out), wraps


def split_args(text):
    """Split a call argument list on top-level commas."""
    args, depth, start = [], 0, 0
    for i, c in enumerate(text):
        if c in "([{":
            depth += 1
        elif c in ")]}":
            depth -= 1
        elif c == "," and depth == 0:
            args.append(text[start:i])
            start = i + 1
    args.append(text[start:])
    return args


def rewrite_calls(body, name, arg_index, new_name, param):
    """name(a, b, ...) -> new_name(a, &b, ...) for arg_index;
    an argument that is exactly the (now-reference) param is
    passed through unwrapped."""
    out, i, count = [], 0, 0
    pat = re.compile(r"\b" + name + r"\s*\(")
    while True:
        m = pat.search(body, i)
        if not m:
            out.append(body[i:])
            break
        depth, j = 1, m.end()
        while j < len(body) and depth > 0:
            if body[j] == '"':
                j += 1
                while j < len(body) and body[j] != '"':
                    if body[j] == "\\":
                        j += 1
                    j += 1
            elif body[j] == "(":
                depth += 1
            elif body[j] == ")":
                depth -= 1
            j += 1
        args = split_args(body[m.end():j - 1])
        if len(args) > arg_index:
            a = args[arg_index].strip()
            if a != param and not a.startswith("&"):
                args[arg_index] = " &" + a
            out.append(body[i:m.start()])
            out.append(new_name + "(" + ",".join(args) + ")")
            count += 1
        else:
            out.append(body[i:j])
        i = j
    return "".join(out), count


# (fn, param, type, call rewrites [(callee, arg_index, new_callee)])
JSON_READONLY = [
    ("jsong_canon", "j", "JsonG",
     [("jsong_canon", 0, "jsong_canon_ref"),
      ("jsong_canon_arr", 0, "jsong_canon_arr_ref"),
      ("jsong_canon_obj", 0, "jsong_canon_obj_ref")]),
    ("jsong_canon_arr", "items", "Vec<JsonG>",
     [("jsong_canon", 0, "jsong_canon_ref")]),
    ("jsong_canon_obj", "fields", "Vec<JsonGField>",
     [("jsong_canon", 0, "jsong_canon_ref")]),
    ("json_t_write", "v", "JsonT",
     [("json_t_write", 1, "json_t_write_ref"),
      ("json_t_write_array", 1, "json_t_write_array_ref"),
      ("json_t_write_object", 1, "json_t_write_object_ref")]),
    ("json_t_write_array", "items", "Vec<JsonT>",
     [("json_t_write", 1, "json_t_write_ref")]),
    ("json_t_write_object", "fields", "Vec<JsonTField>",
     [("json_t_write", 1, "json_t_write_ref")]),
    ("json_t_write_pretty", "v", "JsonT",
     [("json_t_write_pretty", 2, "json_t_write_pretty_ref"),
      ("json_t_write", 1, "json_t_write_ref"),
      ("json_t_write_pretty_array", 2, "json_t_write_pretty_array_ref"),
      ("json_t_write_pretty_object", 2,
       "json_t_write_pretty_object_ref")]),
    ("json_t_write_pretty_array", "items", "Vec<JsonT>",
     [("json_t_write_pretty", 2, "json_t_write_pretty_ref")]),
    ("json_t_write_pretty_object", "fields", "Vec<JsonTField>",
     [("json_t_write_pretty", 2, "json_t_write_pretty_ref")]),
]


def json_readonly(text):
    """Recursive by-value json writers consume fields.[*].value
    inside loops (LoopConditionalConsume, 174 units). Rewrite
    each to a &T _ref core plus a by-value wrapper keeping the
    original signature, as in the framed-clean tree."""
    total = 0
    for name, param, ty, rewrites in JSON_READONLY:
        if f"fn {name}_ref(" in text:
            continue
        m = re.search(r"fn " + name + r"\(([^)]*)\)([^{]*)\{", text)
        if not m or f"{param}: {ty}" not in m.group(1):
            continue
        # Brace-match the body, string/comment aware (json
        # writers contain "{" / "}" literals).
        depth, j = 1, m.end()
        while j < len(text) and depth > 0:
            c = text[j]
            if c == '"':
                j += 1
                while j < len(text) and text[j] != '"':
                    if text[j] == "\\":
                        j += 1
                    j += 1
            elif c == "/" and text[j:j + 2] == "//":
                while j < len(text) and text[j] != "\n":
                    j += 1
                continue
            elif c == "{":
                depth += 1
            elif c == "}":
                depth -= 1
            j += 1
        body = text[m.end():j - 1]
        body = re.sub(r"\bmatch " + param + r" \{",
                      f"match *{param} {{", body)
        n = 0
        for ename, eidx, enew in rewrites:
            body, n2 = rewrite_calls(body, ename, eidx, enew, param)
            n += n2
        params = m.group(1).replace(f"{param}: {ty}", f"{param}: &{ty}")
        call_args = []
        for p in split_args(m.group(1)):
            pname = p.split(":")[0].strip()
            call_args.append("&" + pname if pname == param else pname)
        wrapper = (f"fn {name}({m.group(1)}){m.group(2)}"
                   f"{{ return {name}_ref({', '.join(call_args)}); }}\n")
        core = f"fn {name}_ref({params}){m.group(2)}{{{body}}}"
        text = text[:m.start()] + wrapper + core + text[j:]
        total += 1
        print(f"fixup json-readonly {name} recursive_rewrites={n}")
    return text, total


def borrow_splits(text):
    """drive_ui/tui_wiring overlapping-borrow call sites."""
    total = 0
    text, n = re.subn(
        r"let mres: DuMainDeliverRes = du_main_deliver\(p, &kinds, "
        r"&items_stack, &fields_stack, &keys, &slot, sp, &slot\[0\]\);",
        "let slot_val: JsonE = jsone_clone(&slot[0]);\n"
        "            let mres: DuMainDeliverRes = du_main_deliver(p, "
        "&kinds, &items_stack, &fields_stack, &keys, &slot, sp, "
        "&slot_val);", text)
    total += n
    text, n = re.subn(
        r"tw_app_set_form_prompt\(\s*w, &ctx\[0\]\.state, false, "
        r"&\(?\*?ctx\[0\]\.state\.ui_b\)?\.form\);",
        "let form_view: TwFormView = "
        "tw_copy_form_view(&(*ctx[0].state.ui_b).form);\n"
        "    tw_app_set_form_prompt(\n"
        "        w, &ctx[0].state, false, &form_view);", text)
    total += n
    # tw_app_tick(w, ctx, &ctx[0].state): overlapping borrows.
    # framed-clean dropped the st parameter; body reads state
    # through ctx[0].state instead.
    m = re.search(r"fn tw_app_tick\(([^)]*)\)([^{]*)\{", text)
    if m and re.search(r"\bst\s*:", m.group(1)):
        depth, j = 1, m.end()
        while j < len(text) and depth > 0:
            c = text[j]
            if c == '"':
                j += 1
                while j < len(text) and text[j] != '"':
                    if text[j] == "\\":
                        j += 1
                    j += 1
            elif c == "{":
                depth += 1
            elif c == "}":
                depth -= 1
            j += 1
        body = text[m.end():j - 1]
        body = body.replace("&st", "&ctx[0].state")
        body = re.sub(r"\bst\.", "ctx[0].state.", body)
        body = re.sub(r"\bst\b", "&ctx[0].state", body)
        params = [p for p in split_args(m.group(1))
                  if not re.match(r"\s*st\s*:", p)]
        text = (text[:m.start()]
                + f"fn tw_app_tick({','.join(params)}){m.group(2)}"
                + "{" + body + "}" + text[j:])
        text, n = re.subn(r"tw_app_tick\(w, ctx, &ctx\[0\]\.state\)",
                          "tw_app_tick(w, ctx)", text)
        total += 1 + n
    if total:
        print(f"fixup borrow-splits={total}")
    return text, total


def main():
    root = pathlib.Path(sys.argv[1])
    total = 0
    files = 0
    for path in sorted(root.rglob("*.sla")):
        text = path.read_text(encoding="utf-8", errors="surrogateescape")
        new, wraps = wrap_calls(text)
        new, jn = json_readonly(new)
        new, bn = borrow_splits(new)
        if wraps or jn or bn:
            path.write_text(new, encoding="utf-8",
                            errors="surrogateescape")
            print(f"fixup {path.relative_to(root)} wraps={wraps} "
                  f"json={jn} borrow={bn}")
            total += wraps + jn + bn
            files += 1
    print(f"fixup total={total} files={files}")


if __name__ == "__main__":
    main()
