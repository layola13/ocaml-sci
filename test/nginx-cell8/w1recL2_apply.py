#!/usr/bin/env python3
# L2 candidate: excise the four zero-fill loops from
# @sla__outcome_init in slanginx-main.sa (scalar len/status
# resets kept). Every Outcome reader is len-bounded
# (copy_capped_* sets len=cap; seal_access and log paths pass
# ptr+len), so bytes past len are never read.
import sys
src = sys.argv[1] if len(sys.argv) > 1 else "/home/hatch/workspace/ocaml-nginx/cell1/slanginx-main.sa"
dst = sys.argv[2] if len(sys.argv) > 2 else "/home/hatch/workspace/ocaml-nginx/ocaml-sci/test/nginx-cell8/w1recL2-main.sa"
lines = open(src).read().splitlines()
start = [i for i, l in enumerate(lines) if l.startswith("@sla__outcome_init")][0]
end = [i for i in range(start + 1, len(lines)) if lines[i].startswith("@sla__")][0]
cut = [i for i in range(start, end) if lines[i].strip() == "tmp_9511 = 0"]
assert len(cut) == 1, cut
new = lines[:cut[0]] + ["    return", ""] + lines[end:]
open(dst, "w").write("\n".join(new) + "\n")
print(f"L2 apply: removed {end - cut[0]} lines -> {dst}")
