#!/usr/bin/env python3
"""Secondary dimension: `sa run` interp differential (oracle vs r6t8)
on the check-passing corpus subset with a main entry and no
net/fs/proc extern names (avoid real side effects / hangs)."""
import concurrent.futures as cf
import json
import os
import pathlib
import re
import subprocess

B = pathlib.Path(__file__).parent
ENV = {k: v for k, v in os.environ.items() if not k.startswith("SA_")}
ENV["TMPDIR"] = str(B / "tmp")
recs = [json.loads(l) for l in open(B / "logs/diff.jsonl")]
raw = B / "corpus/raw"
BAD = re.compile(rb"sa_(http|net|fs|tls|dtls|ssh|pg|mysql|quic|dns|ws_|unix|proc|pty|thread|chan|tui|db|sqlite|cookie|keyring|dl|dyn)")
items = []
for r in recs:
    if r["check"]["oracle_rc"] != 0:
        continue
    src = raw / f"{r['seq']:06d}_{r['md5']}.sa"
    data = src.read_bytes()
    if not re.search(rb"@(main|ffi_wrapper main|export fn main)", data):
        continue
    if BAD.search(data):
        continue
    items.append((r["seq"], r["md5"], src))
print("run subset", len(items))


def one(it):
    seq, md5, src = it
    out = {"seq": seq, "md5": md5}
    for tag, exe in [("oracle", "bin/sa-ocaml-oracle"),
                     ("sart", "bin/sa-sart-r6t8")]:
        try:
            p = subprocess.run([str(B / exe), "run", str(src)], env=ENV,
                               stdin=subprocess.DEVNULL, timeout=3,
                               stdout=subprocess.PIPE, stderr=subprocess.PIPE)
            out[tag] = {"rc": p.returncode,
                        "stdout": p.stdout[:500].decode("utf-8", "replace"),
                        "stderr": p.stderr.replace(str(src).encode(), b"<SRC>")[:300].decode("utf-8", "replace")}
        except subprocess.TimeoutExpired:
            out[tag] = {"rc": "timeout", "stdout": "", "stderr": ""}
    out["pass"] = (out["oracle"]["rc"] == out["sart"]["rc"]
                   and out["oracle"]["stdout"] == out["sart"]["stdout"]
                   and out["oracle"]["stderr"] == out["sart"]["stderr"])
    return out


with cf.ThreadPoolExecutor(max_workers=3) as ex:
    res = list(ex.map(one, items))
with open(B / "logs/run-diff.jsonl", "w") as f:
    for r in res:
        f.write(json.dumps(r, ensure_ascii=False) + "\n")
print("run pass", sum(r["pass"] for r in res), "/", len(res))
import collections
print("rc pairs", collections.Counter((r["oracle"]["rc"], r["sart"]["rc"]) for r in res).most_common(10))
for r in res:
    if not r["pass"]:
        print("DIFF", r["seq"], r["oracle"]["rc"], r["sart"]["rc"],
              repr(r["oracle"]["stdout"][:60]), repr(r["sart"]["stdout"][:60]),
              repr(r["oracle"]["stderr"][:120]), repr(r["sart"]["stderr"][:120]))
