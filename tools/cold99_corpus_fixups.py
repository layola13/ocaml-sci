#!/usr/bin/env python3
"""Corpus prerequisites for the 274-unit cold build (CI only).

The public ococ snapshot (layola13/ococ 617d13b7, sla/) plus
patches/sla-ownership-274.patch is not enough on its own: the
framed-clean extracted tree that reached 274/274 additionally
carried prerequisites (raw-pointer intrinsics wrapped in
`unsafe { ... }`, per the unified unsafe boundary) and
json-readonly / borrow-split corpus edits. Those edits were
never saved as a patch file, so this script re-applies the
mechanical part generically: every call to a raw-memory
intrinsic that requires unsafe (see require_unsafe sites in
lib/sla/sla_lower.ml) is wrapped in `unsafe { ... }` unless
already inside one. Non-mechanical corpus edits (json
readonly recursion, drive_ui/tui_wiring borrow splits) are
NOT reproduced here; if the current compiler still rejects
those units they show up as failures/reject buckets in the
cold99 summary instead of being silently papered over.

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


def main():
    root = pathlib.Path(sys.argv[1])
    total = 0
    files = 0
    for path in sorted(root.rglob("*.sla")):
        text = path.read_text(encoding="utf-8", errors="surrogateescape")
        new, wraps = wrap_calls(text)
        if wraps:
            path.write_text(new, encoding="utf-8",
                            errors="surrogateescape")
            print(f"fixup {path.relative_to(root)} wraps={wraps}")
            total += wraps
            files += 1
    print(f"fixup total wraps={total} files={files}")


if __name__ == "__main__":
    main()
