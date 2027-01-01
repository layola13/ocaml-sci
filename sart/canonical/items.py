#!/usr/bin/env python3
"""Parse top-level items of app glue pieces (brace/string aware)."""
import pathlib, re

B = pathlib.Path(__file__).parent
GLUE = B / "layout2/src/app/glue"
ITEM_RE = re.compile(
    r"^(pub )?(fn|const|static|struct|enum|type|trait) "
    r"([A-Za-z_][A-Za-z0-9_]*)")
EXTERN_RE = re.compile(r'^(unsafe )?extern "C" \{')
IMPL_RE = re.compile(r"^impl ([A-Za-z_][A-Za-z0-9_]*) \{")  # opt integrate: EmitSink impl


def scan(text):
    """Yield (kind, name, start, end) char spans of top-level items.
    Skips strings (incl raw), char literals, line/block comments."""
    items = []
    i, n = 0, len(text)
    depth = 0
    cur = None  # [kind, name, start, saw_brace]
    line_start = True
    while i < n:
        c = text[i]
        # comments / strings / chars first
        if text.startswith("//", i):
            j = text.find("\n", i)
            i = n if j < 0 else j
            continue
        if text.startswith("/*", i):
            j = text.find("*/", i + 2)
            i = n if j < 0 else j + 2
            continue
        m = re.match(r'r(#+)"', text[i:i + 8]) if c == "r" else None
        if m:
            end = '"' + m.group(1)
            j = text.find(end, i + m.end())
            i = n if j < 0 else j + len(end)
            line_start = False
            continue
        if c == '"':
            i += 1
            while i < n:
                if text[i] == "\\":
                    i += 2
                    continue
                if text[i] == '"':
                    i += 1
                    break
                i += 1
            line_start = False
            continue
        if c == "'" and i + 2 < n and text[i + 2] == "'" \
                and text[i + 1] != "\\":
            i += 3
            line_start = False
            continue
        if c == "'" and text.startswith("'\\", i):
            j = text.find("'", i + 2)
            if 0 < j - i <= 6:
                i = j + 1
                line_start = False
                continue
        if depth == 0 and line_start and cur is None:
            m = ITEM_RE.match(text[i:])
            if m:
                cur = [m.group(2), m.group(3), i, False]
            elif EXTERN_RE.match(text[i:]):
                cur = ["extern", "__extern_block", i, False]
            else:
                m2 = IMPL_RE.match(text[i:])
                if m2:
                    cur = ["impl", m2.group(1), i, False]
        if c == "{":
            depth += 1
            if cur:
                cur[3] = True
        elif c == "}":
            depth -= 1
            if cur and cur[3] and depth == 0:
                items.append((cur[0], cur[1], cur[2], i + 1))
                cur = None
        elif c == ";" and depth == 0 and cur and not cur[3]:
            items.append((cur[0], cur[1], cur[2], i + 1))
            cur = None
        line_start = c == "\n"
        i += 1
    return items


def load():
    """Return list of dicts: kind,name,file,text(with lead comments)."""
    out = []
    for f in sorted(GLUE.glob("p*.rt")):
        text = f.read_text()
        spans = scan(text)
        for idx, (kind, name, s, e) in enumerate(spans):
            # attach preceding contiguous comment/attr lines
            start = s
            while True:
                prev_nl = text.rfind("\n", 0, start - 1)
                if prev_nl < 0:
                    break
                line = text[prev_nl + 1:start - 1] if start > 0 else ""
                ls = line.strip()
                if ls.startswith("//") or ls.startswith("#["):
                    start = prev_nl + 1
                else:
                    break
            out.append({"kind": kind, "name": name, "file": f.name,
                        "text": text[start:e] + "\n"})
    return out


def strip_strings(text):
    text = re.sub(r'r(#+)".*?"\1', '""', text, flags=re.S)
    text = re.sub(r'"(?:\\.|[^"\\])*"', '""', text, flags=re.S)
    text = re.sub(r"//[^\n]*", "", text)
    return text


if __name__ == "__main__":
    items = load()
    from collections import Counter
    print(len(items), Counter(i["kind"] for i in items))
    names = [i["name"] for i in items]
    dup = [n for n, c in Counter(names).items() if c > 1]
    print("dup names:", dup)
    print("total bytes", sum(len(i["text"]) for i in items))
    for i in items:
        if i["kind"] != "fn":
            print(i["kind"], i["name"], i["file"], len(i["text"]))
