#!/usr/bin/env python3
"""sart round10 thread1: `sa run` interp differential on the corpus
541 subset, same selection/caliber as round9 thread8 run_diff.py
(check-passing subset with a main entry and no net/fs/proc extern
names; oracle vs monolith, rc+stdout+stderr, timeout 3s, 3 workers,
default caliber no SA_* env). Selection reads logs/diff.jsonl from
corpus.py, so run corpus.py first. Oracle/corpus from r8 thread6.
"""
import collections
import concurrent.futures as cf
import json
import os
import pathlib
import re
import subprocess

B = pathlib.Path(__file__).parent
ROOT = B.parent
ORACLE = ROOT / "sart-round8-20261231/thread6/bin/sa-ocaml-oracle"
SART = B / "bin/sa-cold"
RAW = ROOT / "sart-round8-20261231/thread6/corpus/raw"
ENV = {k: v for k, v in os.environ.items() if not k.startswith("SA_")}
ENV["TMPDIR"] = str(B / "tmp")
(B / "tmp").mkdir(exist_ok=True)
recs = [json.loads(l) for l in open(B / "logs/diff.jsonl")]
BAD = re.compile(rb"sa_(http|net|fs|tls|dtls|ssh|pg|mysql|quic|dns|"
                 rb"ws_|unix|proc|pty|thread|chan|tui|db|sqlite|"
                 rb"cookie|keyring|dl|dyn)")
items = []
for r in recs:
    if r["check"]["oracle_rc"] != 0:
        continue
    src = RAW / f"{r['seq']:06d}_{r['md5']}.sa"
    data = src.read_bytes()
    if not re.search(rb"@(main|ffi_wrapper main|export fn main)", data):
        continue
    if BAD.search(data):
        continue
    items.append((r["seq"], r["md5"], src))
print("run subset", len(items), flush=True)


def one(it):
    seq, md5, src = it
    out = {"seq": seq, "md5": md5}
    for tag, exe in [("oracle", ORACLE), ("sart", SART)]:
        try:
            p = subprocess.run([str(exe), "run", str(src)], env=ENV,
                               stdin=subprocess.DEVNULL, timeout=3,
                               stdout=subprocess.PIPE,
                               stderr=subprocess.PIPE)
            out[tag] = {
                "rc": p.returncode,
                "stdout": p.stdout[:500].decode("utf-8", "replace"),
                "stderr": p.stderr.replace(
                    str(src).encode(), b"<SRC>")[:300].decode(
                        "utf-8", "replace")}
        except subprocess.TimeoutExpired:
            out[tag] = {"rc": "timeout", "stdout": "", "stderr": ""}
    out["pass"] = (out["oracle"]["rc"] == out["sart"]["rc"]
                   and out["oracle"]["stdout"] == out["sart"]["stdout"]
                   and out["oracle"]["stderr"] == out["sart"]["stderr"])
    return out


with cf.ThreadPoolExecutor(max_workers=3) as ex:
    res = list(ex.map(one, items))
(B / "logs").mkdir(exist_ok=True)
with open(B / "logs/run-diff.jsonl", "w") as f:
    for r in res:
        f.write(json.dumps(r, ensure_ascii=False) + "\n")
summary = {"run_subset": len(res),
           "run_pass": sum(r["pass"] for r in res),
           "caliber": "default (no SA_* env either side), timeout 3s"}
(B / "logs/run-summary.json").write_text(
    json.dumps(summary, indent=2) + "\n")
print("run pass", summary["run_pass"], "/", len(res))
print("rc pairs", collections.Counter(
    (r["oracle"]["rc"], r["sart"]["rc"]) for r in res).most_common(10))
for r in res:
    if not r["pass"]:
        print("DIFF", r["seq"], r["oracle"]["rc"], r["sart"]["rc"],
              repr(r["oracle"]["stdout"][:60]),
              repr(r["sart"]["stdout"][:60]),
              repr(r["oracle"]["stderr"][:120]),
              repr(r["sart"]["stderr"][:120]))
