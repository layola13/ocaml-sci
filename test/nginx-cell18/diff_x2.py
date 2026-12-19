#!/usr/bin/env python3
# Segment X counterexample differential (body text stored).
import json, sys, re
from email.utils import parsedate_to_datetime

gt = {r["name"]: r for r in json.load(open(sys.argv[1]))}
ours = {r["name"]: r for r in json.load(open(sys.argv[2]))}
NORM = {"date", "etag", "last-modified"}
DATE_RE = re.compile(r"(Mon|Tue|Wed|Thu|Fri|Sat|Sun), \d\d (Jan|Feb|Mar|Apr|May|Jun|Jul|Aug|Sep|Oct|Nov|Dec) \d{4} \d\d:\d\d:\d\d GMT")

def boundary_of(head):
    for k, v in head["headers"]:
        if k.lower() == "content-type" and "boundary=" in v:
            return v.split("boundary=", 1)[1].strip()
    return None

def norm_headers(head):
    bnd = boundary_of(head)
    out = []
    for k, v in head["headers"]:
        lk = k.lower()
        if lk in NORM:
            v = "<norm>"
        elif lk == "location" and "://" in v:
            v = v.split("://", 1)[1]
            v = v[v.find("/"):] if "/" in v else "/"
        elif bnd and bnd in v:
            v = v.replace(bnd, "<bnd>")
        out.append((k, v))
    return out

def norm_body(r):
    b = r["body"]
    b = DATE_RE.sub("<date>", b)
    b = re.sub(r'ETag: "[^"]*"', 'ETag: <etag>', b)
    b = re.sub(r'Location: http://[^/\r]+', 'Location: http://<auth>', b)
    if r["heads"]:
        bnd = boundary_of(r["heads"][0])
        if bnd:
            b = b.replace(bnd, "<bnd>")
    return b

def check_date(r, tag, diffs):
    for hi, head in enumerate(r["heads"]):
        code = head["status"].split(" ")[1:2]
        if code == ["100"]:
            continue
        dates = [v for k, v in head["headers"] if k.lower() == "date"]
        if len(dates) != 1:
            diffs.append("%s head%d date count=%d" % (tag, hi, len(dates)))
            continue
        try:
            ts = parsedate_to_datetime(dates[0]).timestamp()
        except Exception:
            diffs.append("%s head%d date unparsable %r" % (tag, hi, dates[0]))
            continue
        if abs(ts - r["t0"]) > 180:
            diffs.append("%s head%d date stale %r" % (tag, hi, dates[0]))

names = list(gt.keys())
ndiff = 0
for n in names:
    g = gt[n]; o = ours.get(n)
    if o is None:
        print(n, "MISSING in ours"); ndiff += 1; continue
    diffs = []
    if len(g["heads"]) != len(o["heads"]):
        diffs.append("head count gt=%d ours=%d gt=%s ours=%s" % (
            len(g["heads"]), len(o["heads"]),
            [h["status"] for h in g["heads"]], [h["status"] for h in o["heads"]]))
    for hi in range(min(len(g["heads"]), len(o["heads"]))):
        gh, oh = g["heads"][hi], o["heads"][hi]
        if gh["status"] != oh["status"]:
            diffs.append("head%d status gt=%r ours=%r" % (hi, gh["status"], oh["status"]))
        gnh, onh = norm_headers(gh), norm_headers(oh)
        if gnh != onh:
            diffs.append("head%d headers gt=%s ours=%s" % (hi, gnh, onh))
    gb, ob = norm_body(g), norm_body(o)
    if gb != ob:
        diffs.append("body gt_len=%d ours_len=%d gt=%r ours=%r" % (
            g["body_len"], o["body_len"], gb[:160], ob[:160]))
    check_date(o, "ours", diffs)
    if diffs:
        ndiff += 1
        print("DIFF", n)
        for d in diffs: print("   ", d)
    else:
        print("SAME", n)
print("total", len(names), "diffs", ndiff)
