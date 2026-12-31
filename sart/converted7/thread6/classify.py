#!/usr/bin/env python3
"""Classify build-asm .s diffs: is sart .s a pure line-subsequence of
oracle .s (missing builtin segments only) or does it contain lines
oracle does not have (real emit divergence)?"""
import concurrent.futures as cf
import json
import os
import pathlib
import subprocess

B = pathlib.Path(__file__).parent
ENV = {k: v for k, v in os.environ.items() if not k.startswith("SA_")}
ENV.update(TMPDIR=str(B / "tmp"), SA_NO_INLINE="1",
           SA_NO_CONSTPROP="1", SA_DCE="no")
recs = [json.loads(l) for l in open(B / "logs/diff.jsonl")]
diffs = [r for r in recs if r["build"]["s_eq"] is False]
raw = B / "corpus/raw"


def subseq(needle_lines, hay_lines):
    it = iter(hay_lines)
    for n in needle_lines:
        for h in it:
            if h == n:
                break
        else:
            return False
    return True


def one(r):
    src = raw / f"{r['seq']:06d}_{r['md5']}.sa"
    o_s, s_s = B / "tmp" / f"c{r['md5']}.o.s", B / "tmp" / f"c{r['md5']}.s.s"
    subprocess.run([str(B / "bin/sa-ocaml-oracle"), "build-asm", str(src),
                    "-o", str(o_s)], env=ENV, capture_output=True, timeout=30)
    subprocess.run([str(B / "bin/sa-sart-r6t5"), "build-asm", str(src),
                    "-o", str(s_s)], env=ENV, capture_output=True, timeout=30)
    o = o_s.read_bytes().split(b"\n")
    s = s_s.read_bytes().split(b"\n")
    out = {"seq": r["seq"], "md5": r["md5"], "delta": r["build"]["delta"],
           "sart_subseq_of_oracle": subseq(s, o),
           "oracle_subseq_of_sart": subseq(o, s)}
    o_s.unlink(missing_ok=True)
    s_s.unlink(missing_ok=True)
    return out


with cf.ThreadPoolExecutor(max_workers=3) as ex:
    res = list(ex.map(one, diffs))
with open(B / "logs/classify.jsonl", "w") as f:
    for r in res:
        f.write(json.dumps(r) + "\n")
import collections
print(collections.Counter((r["sart_subseq_of_oracle"],
                           r["oracle_subseq_of_sart"]) for r in res))
for r in res:
    if not r["sart_subseq_of_oracle"]:
        print("NOT-SUBSEQ", r)
