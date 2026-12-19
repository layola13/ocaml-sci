#!/usr/bin/env python3
import json, sys
C15 = "/home/hatch/workspace/ocaml-nginx/ocaml-sci/test/nginx-cell15"
C25 = "/home/hatch/workspace/ocaml-nginx/ocaml-sci/test/nginx-cell25"
total_d = 0
for n in ["t", "t2", "t3", "t4", "t5"]:
    g = {r["case"]: r for r in json.load(open(f"{C15}/{n}_gt_nginx.json"))}
    o = {r["case"]: r for r in json.load(open(f"{C25}/ae_{n}_ours2.json"))}
    d = 0
    for k in g:
        if k not in o:
            print(n, "MISSING", k); d += 1; continue
        diffs = [f for f in ("code", "status_line", "location", "content_length", "connection", "allow", "body_len", "closed", "timeout") if g[k].get(f) != o[k].get(f)]
        if diffs:
            d += 1; print(n, "DIFF", k, diffs, "gt=", {f: g[k].get(f) for f in diffs}, "ours=", {f: o[k].get(f) for f in diffs})
    print(n, "total", len(g), "diffs", d)
    total_d += d
print("ALL total diffs", total_d)
