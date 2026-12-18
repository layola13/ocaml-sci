#!/usr/bin/env python3
# Segment X differential: compare x_gt.json vs x_ours.json.
# Compares status line, header NAME sequence case-sensitively,
# header values with normalization for Date/ETag/Last-Modified/
# Location-authority/multipart-boundary. Also validates Date
# format and freshness (|date - probe t0| <= 180s).
import json, sys, re
from email.utils import parsedate_to_datetime

gt = {r["name"]: r for r in json.load(open(sys.argv[1]))}
ours = {r["name"]: r for r in json.load(open(sys.argv[2]))}
NORM = {"date", "etag", "last-modified"}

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

def check_date(r, tag, diffs):
    for hi, head in enumerate(r["heads"]):
        dates = [v for k, v in head["headers"] if k.lower() == "date"]
        if len(dates) != 1:
            diffs.append("%s head%d date count=%d" % (tag, hi, len(dates)))
            continue
        try:
            dt = parsedate_to_datetime(dates[0])
            ts = dt.timestamp()
        except Exception as e:
            diffs.append("%s head%d date unparsable %r" % (tag, hi, dates[0]))
            continue
        if abs(ts - r["t0"]) > 180:
            diffs.append("%s head%d date stale %r t0=%d" % (tag, hi, dates[0], r["t0"]))
        if not re.match(r"^(Mon|Tue|Wed|Thu|Fri|Sat|Sun), \d\d (Jan|Feb|Mar|Apr|May|Jun|Jul|Aug|Sep|Oct|Nov|Dec) \d{4} \d\d:\d\d:\d\d GMT$", dates[0]):
            diffs.append("%s head%d date not IMF-fixdate %r" % (tag, hi, dates[0]))

names = list(gt.keys())
ndiff = 0
for n in names:
    g = gt[n]; o = ours.get(n)
    if o is None:
        print(n, "MISSING in ours"); ndiff += 1; continue
    diffs = []
    if len(g["heads"]) != len(o["heads"]):
        diffs.append("head count gt=%d ours=%d" % (len(g["heads"]), len(o["heads"])))
    for hi in range(min(len(g["heads"]), len(o["heads"]))):
        gh, oh = g["heads"][hi], o["heads"][hi]
        if gh["status"] != oh["status"]:
            diffs.append("head%d status gt=%r ours=%r" % (hi, gh["status"], oh["status"]))
        gnh, onh = norm_headers(gh), norm_headers(oh)
        if gnh != onh:
            diffs.append("head%d headers gt=%s ours=%s" % (hi, gnh, onh))
    if g["body_len"] != o["body_len"] or g["body_md5"] != o["body_md5"]:
        # multipart boundary bytes differ; body_len equal is the check there
        if not (boundary_of(g["heads"][0]) if g["heads"] else None):
            diffs.append("body gt_len=%d ours_len=%d" % (g["body_len"], o["body_len"]))
        elif g["body_len"] != o["body_len"]:
            diffs.append("multipart body_len gt=%d ours=%d" % (g["body_len"], o["body_len"]))
    check_date(o, "ours", diffs)
    if diffs:
        ndiff += 1
        print("DIFF", n)
        for d in diffs: print("   ", d)
    else:
        print("SAME", n)
print("total", len(names), "diffs", ndiff)
