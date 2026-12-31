#!/usr/bin/env python3
"""Minimal OCaml scanner: splits code / (* comments *) / {|raw|} /
"string" / 'c' char literals, line by line.

scan(text) -> (lines, raws)
  lines[i] (1-based via i+1): {"code": str, "comment": bool, "raws": [ids]}
    code has each raw literal replaced by \\x00<id>\\x00, comments removed,
    string/char literals kept verbatim.
  raws[id]: {"content": str, "start": line, "end": line, "before": code
    text preceding the {| on its start line}
Only {|...|} raw form occurs in the scanned files (verified by grep).
"""
import re

def scan(text):
    lines = [{"code": "", "comment": False, "raws": []}]
    raws = []
    i, n = 0, len(text)
    def cur():
        return lines[-1]
    def newline():
        lines.append({"code": "", "comment": False, "raws": []})
    while i < n:
        if text.startswith("(*", i):
            depth = 0
            while i < n:
                if text.startswith("(*", i):
                    depth += 1; i += 2
                elif text.startswith("*)", i):
                    depth -= 1; i += 2
                    if depth == 0:
                        break
                elif text[i] == "\n":
                    cur()["comment"] = True
                    newline(); i += 1
                else:
                    cur()["comment"] = True
                    i += 1
            continue
        if text.startswith("{|", i):
            start = len(lines)
            before = cur()["code"]
            j = text.index("|}", i + 2)
            content = text[i + 2:j]
            rid = len(raws)
            raws.append({"content": content, "start": start,
                         "end": start + content.count("\n"), "before": before})
            cur()["code"] += f"\x00{rid}\x00"
            cur()["raws"].append(rid)
            # advance line bookkeeping over the raw span
            for ch in text[i:j + 2]:
                if ch == "\n":
                    newline()
                    cur()["raws"].append(rid)
            i = j + 2
            continue
        c = text[i]
        if c == '"':
            j = i + 1
            while j < n:
                if text[j] == "\\":
                    j += 2; continue
                if text[j] == '"':
                    j += 1; break
                j += 1
            lit = text[i:j]
            parts = lit.split("\n")
            cur()["code"] += parts[0]
            for p in parts[1:]:
                newline(); cur()["code"] += p
            i = j
            continue
        if c == "'" and not (cur()["code"] and (cur()["code"][-1].isalnum() or cur()["code"][-1] in "_'")):
            m = re.match(r"'(\\.|[^'\\])'", text[i:], re.S)
            if m:
                cur()["code"] += m.group(0)
                i += len(m.group(0))
                continue
        if c == "\n":
            newline(); i += 1; continue
        cur()["code"] += c
        i += 1
    return lines, raws
