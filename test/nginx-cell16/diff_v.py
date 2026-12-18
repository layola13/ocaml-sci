#!/usr/bin/env python3
# Segment V differential: compare ours vs GT readings (v_gt, v2, v3, v4, v5 jsons).
# Usage: diff_v.py <ours_v.json> [ours_v2.json ...]  -- compares cases present in GT files.
import json, sys, glob, os
cell = os.path.dirname(os.path.abspath(__file__))
gt = {}
for f in ["v_gt.json"]:
    d = json.load(open(os.path.join(cell, f)))
    for r in d["results"]: gt[r["case"]] = r
for f in ["v2_gt.json","v3_gt.json","v4_gt.json","v5_gt.json"]:
    p = os.path.join(cell, f)
    if os.path.exists(p):
        for r in json.load(open(p)): gt[r["case"]] = r
ours = {}
for f in sys.argv[1:]:
    d = json.load(open(f))
    res = d["results"] if isinstance(d, dict) else d
    for r in res: ours[r["case"]] = r

def norm_parts(r):
    if isinstance(r.get("parts"), int): return ("count", r["parts"])
    if not r.get("parts"): return None
    out=[]
    for p in r["parts"]:
        if p.get("end"): out.append(("end",))
        else:
            h=p.get("hdrs",{})
            out.append((h.get("content-type"), h.get("content-range"), p.get("body_len"), p.get("body_head"), p.get("body_tail")))
    return out

diffs=0; compared=0; missing=[]
for case, g in sorted(gt.items()):
    if case not in ours:
        missing.append(case); continue
    o = ours[case]; compared+=1
    problems=[]
    if o.get("code") != g.get("code"): problems.append(f"code ours={o.get('code')} gt={g.get('code')}")
    # content-length: compare when GT has one (304 has none)
    if g.get("content_length") is not None and o.get("content_length") != g.get("content_length"):
        problems.append(f"cl ours={o.get('content_length')} gt={g.get('content_length')}")
    if g.get("cl") is not None and o.get("cl") is not None and str(o.get("cl")) != str(g.get("cl")):
        problems.append(f"cl ours={o.get('cl')} gt={g.get('cl')}")
    gcr = g.get("content_range") or g.get("cr")
    ocr = o.get("content_range") or o.get("cr")
    if gcr != ocr: problems.append(f"cr ours={ocr} gt={gcr}")
    gct = (g.get("content_type") or g.get("ct") or "")
    oct_ = (o.get("content_type") or o.get("ct") or "")
    def ct_norm(c):
        import re; return re.sub(r"boundary=\S+", "boundary=B", c)
    if ct_norm(gct) != ct_norm(oct_):
        # error bodies differ by registered gap (nginx html vs ours text/plain): only flag ct on 2xx/3xx
        if (g.get("code") or 0) < 400:
            problems.append(f"ct ours={oct_} gt={gct}")
    gp, op = norm_parts(g), norm_parts(o)
    if gp is not None or op is not None:
        if gp != op: problems.append(f"parts differ ours={op} gt={gp}")
    if g.get("body_len") is not None and o.get("body_len") is not None and (g.get("code") or 0) < 400:
        if o["body_len"] != g["body_len"]: problems.append(f"blen ours={o['body_len']} gt={g['body_len']}")
    if problems:
        diffs+=1
        print("DIFF", case, "; ".join(problems))
print(f"compared={compared} diffs={diffs} missing_in_ours={len(missing)}")
if missing: print("missing:", ",".join(missing))
