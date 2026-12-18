#!/usr/bin/env python3
# Segment W differential: compare w_gt.json vs w_ours.json.
# Normalizes Date/ETag/Last-Modified/Expires values (fixture mtimes differ).
import json, sys

gt = {r["name"]: r for r in json.load(open(sys.argv[1]))}
ours = {r["name"]: r for r in json.load(open(sys.argv[2]))}
NORM = {"date", "etag", "last-modified", "expires", "location"}

def norm_headers(h):
    out = []
    for k, v in h:
        if k in NORM:
            # keep location path suffix after authority for 301
            if k == "location" and "://" in v:
                v = v.split("://", 1)[1]
                v = v[v.find("/"):] if "/" in v else "/"
            else:
                v = "<norm>"
        out.append((k, v))
    return out

names = list(gt.keys())
ndiff = 0
for n in names:
    g = gt[n]; o = ours.get(n)
    if o is None:
        print(n, "MISSING in ours"); ndiff += 1; continue
    diffs = []
    if g["status"] != o["status"]:
        diffs.append("status gt=%r ours=%r" % (g["status"], o["status"]))
    gh, oh = norm_headers(g["headers"]), norm_headers(o["headers"])
    if gh != oh:
        diffs.append("headers gt=%s ours=%s" % (gh, oh))
    if g["body"] != o["body"]:
        diffs.append("body gt_len=%d ours_len=%d gt=%r ours=%r" % (
            g["body_len"], o["body_len"], g["body"][:200], o["body"][:200]))
    if diffs:
        ndiff += 1
        print("DIFF", n)
        for d in diffs: print("   ", d)
    else:
        print("SAME", n)
print("total", len(names), "diffs", ndiff)
