#!/usr/bin/env python3
"""Collision audit for the whole-link (AZ, 2026-12-24).

Object-mode function symbols are weak, so when two crates
define the same function name the linker silently keeps the
first copy for every caller.  Closure copies of one imported
function are the intended case; copy-pasted helpers with the
same name in several crates are the hazard.  This audit
counts fn names defined in more than one crate source file
and, among them, how many have differing body text (an upper
bound on true collisions: parameter-name or formatting-only
differences count as differing).  Warning only -- exit 0
unless the corpus cannot be read.

Usage: wholink_audit.py <ococ-sla-dir>
"""
import collections
import glob
import hashlib
import re
import sys


def main():
    if len(sys.argv) != 2:
        print("usage: wholink_audit.py <ococ-sla-dir>", file=sys.stderr)
        return 2
    corpus = sys.argv[1]
    bodies = collections.defaultdict(dict)
    for path in glob.glob(corpus + "/crates/*/src/*.sla"):
        crate = path.split("/")[-3]
        with open(path, errors="ignore") as fh:
            txt = fh.read()
        for m in re.finditer(
                r"^\s*(?:pub\s+)?fn\s+([A-Za-z_][A-Za-z0-9_]*)\s*\(",
                txt, re.M):
            i = txt.find("{", m.end())
            if i < 0:
                continue
            depth = 0
            j = i
            while j < len(txt):
                if txt[j] == "{":
                    depth += 1
                elif txt[j] == "}":
                    depth -= 1
                    if depth == 0:
                        break
                j += 1
            body = re.sub(r"\s+", " ", txt[m.start():j + 1]).strip()
            bodies[m.group(1)][crate] = \
                hashlib.sha256(body.encode()).hexdigest()[:12]
    if not bodies:
        print("wholink-audit: no crate sources found under " + corpus,
              file=sys.stderr)
        return 2
    multi = {k: v for k, v in bodies.items() if len(v) > 1}
    differing = {k: v for k, v in multi.items()
                 if len(set(v.values())) > 1}
    print(
        "wholink-audit: fn_names=%d multi_defined=%d "
        "identical_body=%d differing_body_upper_bound=%d"
        % (len(bodies), len(multi), len(multi) - len(differing),
           len(differing)),
        file=sys.stderr)
    if differing:
        print("wholink-audit: WARNING weak whole-link keeps the "
              "first copy of each name; differing-body names may "
              "resolve to another crate's implementation",
              file=sys.stderr)
    return 0


if __name__ == "__main__":
    sys.exit(main())
