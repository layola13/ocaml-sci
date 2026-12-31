#!/usr/bin/env python3
"""sart round7 thread6: test_sci corpus differential.

Corpus = every SA source test_sci.ml actually handed to
Compile.load_source/load_path during a full test_sci.exe run
(oracle copy with SA_CORPUS_DUMP hook), deduplicated by md5.

Two dimensions (no single integrated sart sa exists yet at round6):
  check     : OCaml oracle vs sart r6t8 (full CLI glue + interp)
              compare rc + stdout + stderr byte-exact (path-normalized)
  build-asm : OCaml oracle vs sart r6t5 (builtins batch1-6, whole .s
              delta 0 on round6 samples) compare rc + stderr + .s bytes
Env caliber (same as round5/6 diffs): SA_NO_INLINE=1
SA_NO_CONSTPROP=1 SA_DCE=no on BOTH sides, so this measures
parse/verify/emit equivalence, not the known default-pipeline gaps
(inline/constprop/dce not yet linked into the r6t5 binary).
A stride sample is also run under default env for build-asm.
"""
import concurrent.futures as cf
import hashlib
import json
import os
import pathlib
import subprocess
import sys
import time

B = pathlib.Path(__file__).parent
ORACLE = B / "bin/sa-ocaml-oracle"
SART_CHECK = B / "bin/sa-sart-r6t8"
SART_BUILD = B / "bin/sa-sart-r6t5"
RAW = B / "corpus/raw"
TMP = B / "tmp"
DIFFDIR = B / "diff"
TMP.mkdir(exist_ok=True)
DIFFDIR.mkdir(exist_ok=True)

BASE_ENV = {k: v for k, v in os.environ.items() if not k.startswith("SA_")}
BASE_ENV["TMPDIR"] = str(TMP)
CALIBER = dict(BASE_ENV, SA_NO_INLINE="1", SA_NO_CONSTPROP="1", SA_DCE="no")


def run(cmd, env, timeout):
    t0 = time.time()
    try:
        p = subprocess.run(cmd, env=env, timeout=timeout,
                           stdout=subprocess.PIPE, stderr=subprocess.PIPE)
        return p.returncode, p.stdout, p.stderr, time.time() - t0
    except subprocess.TimeoutExpired as e:
        return "timeout", e.stdout or b"", e.stderr or b"", time.time() - t0


def norm(data, src, out=None):
    s = data.replace(str(src).encode(), b"<SRC>")
    s = s.replace(str(B).encode(), b"<T6>")
    if out:
        s = s.replace(str(out).encode(), b"<OUT>")
    return s


def first_diff(a, b):
    if a == b:
        return None
    al, bl = a.split(b"\n"), b.split(b"\n")
    for i in range(max(len(al), len(bl))):
        x = al[i] if i < len(al) else b"<EOF>"
        y = bl[i] if i < len(bl) else b"<EOF>"
        if x != y:
            return {"line": i + 1,
                    "oracle": x[:200].decode("utf-8", "replace"),
                    "sart": y[:200].decode("utf-8", "replace"),
                    "oracle_lines": len(al), "sart_lines": len(bl)}
    return {"line": -1}


def one(item):
    seq, md5, src = item
    rec = {"seq": seq, "md5": md5, "bytes": src.stat().st_size}
    # --- check: oracle vs r6t8 ---
    orc, oout, oerr, _ = run([str(ORACLE), "check", str(src)], CALIBER, 15)
    src_rc, sout, serr, _ = run([str(SART_CHECK), "check", str(src)], CALIBER, 15)
    rec["check"] = {
        "oracle_rc": orc, "sart_rc": src_rc,
        "stdout_eq": norm(oout, src) == norm(sout, src),
        "stderr_eq": norm(oerr, src) == norm(serr, src),
        "oracle_stderr": norm(oerr, src)[:300].decode("utf-8", "replace"),
        "sart_stderr": norm(serr, src)[:300].decode("utf-8", "replace"),
    }
    rec["check"]["pass"] = (orc == src_rc and rec["check"]["stdout_eq"]
                            and rec["check"]["stderr_eq"])
    # --- build-asm: oracle vs r6t5 ---
    o_s = TMP / f"{md5}.oracle.s"
    s_s = TMP / f"{md5}.sart.s"
    for f in (o_s, s_s):
        f.unlink(missing_ok=True)
    orc, oout, oerr, odt = run([str(ORACLE), "build-asm", str(src), "-o", str(o_s)],
                               CALIBER, 30)
    src_rc, sout, serr, sdt = run([str(SART_BUILD), "build-asm", str(src), "-o", str(s_s)],
                                  CALIBER, 30)
    o_bytes = o_s.read_bytes() if o_s.exists() else None
    s_bytes = s_s.read_bytes() if s_s.exists() else None
    s_eq = (o_bytes == s_bytes) if (o_bytes is not None or s_bytes is not None) else None
    rec["build"] = {
        "oracle_rc": orc, "sart_rc": src_rc,
        "stderr_eq": norm(oerr, src, o_s) == norm(serr, src, s_s),
        "oracle_s_bytes": None if o_bytes is None else len(o_bytes),
        "sart_s_bytes": None if s_bytes is None else len(s_bytes),
        "s_eq": s_eq,
        "oracle_s_sha": None if o_bytes is None else hashlib.sha256(o_bytes).hexdigest()[:16],
        "sart_s_sha": None if s_bytes is None else hashlib.sha256(s_bytes).hexdigest()[:16],
        "oracle_stderr": norm(oerr, src, o_s)[:300].decode("utf-8", "replace"),
        "sart_stderr": norm(serr, src, s_s)[:300].decode("utf-8", "replace"),
        "oracle_dt": round(odt, 3), "sart_dt": round(sdt, 3),
    }
    if o_bytes is not None and s_bytes is not None and o_bytes != s_bytes:
        rec["build"]["first_diff"] = first_diff(o_bytes, s_bytes)
        rec["build"]["delta"] = len(s_bytes) - len(o_bytes)
    rec["build"]["pass"] = (orc == src_rc and rec["build"]["stderr_eq"]
                            and s_eq is not False)
    # keep first diff pairs for inspection (bounded)
    if not rec["build"]["pass"] and o_bytes is not None and s_bytes is not None:
        keep = DIFFDIR / f"{md5}.oracle.s"
        if len(list(DIFFDIR.glob("*.oracle.s"))) < 20 and not keep.exists():
            keep.write_bytes(o_bytes)
            (DIFFDIR / f"{md5}.sart.s").write_bytes(s_bytes)
            (DIFFDIR / f"{md5}.sa").write_bytes(src.read_bytes())
    o_s.unlink(missing_ok=True)
    s_s.unlink(missing_ok=True)
    return rec


def default_sample(item):
    seq, md5, src = item
    o_s = TMP / f"{md5}.def.oracle.s"
    s_s = TMP / f"{md5}.def.sart.s"
    for f in (o_s, s_s):
        f.unlink(missing_ok=True)
    orc, _, oerr, _ = run([str(ORACLE), "build-asm", str(src), "-o", str(o_s)],
                          BASE_ENV, 30)
    src_rc, _, serr, _ = run([str(SART_BUILD), "build-asm", str(src), "-o", str(s_s)],
                             BASE_ENV, 30)
    o_bytes = o_s.read_bytes() if o_s.exists() else None
    s_bytes = s_s.read_bytes() if s_s.exists() else None
    rec = {"seq": seq, "md5": md5, "oracle_rc": orc, "sart_rc": src_rc,
           "oracle_s_bytes": None if o_bytes is None else len(o_bytes),
           "sart_s_bytes": None if s_bytes is None else len(s_bytes),
           "s_eq": (o_bytes == s_bytes) if (o_bytes is not None or s_bytes is not None) else None}
    o_s.unlink(missing_ok=True)
    s_s.unlink(missing_ok=True)
    return rec


def main():
    idx = []
    seen = {}
    for line in (RAW / "index.tsv").read_text().splitlines():
        seq, fname, nbytes, md5 = line.split("\t")
        idx.append((int(seq), fname, int(nbytes), md5))
        if md5 not in seen:
            seen[md5] = int(seq)
    items = [(seq, md5, RAW / f"{seq:06d}_{md5}.sa")
             for md5, seq in sorted(seen.items(), key=lambda kv: kv[1])]
    items = [it for it in items if it[2].exists()]
    print(f"harvested={len(idx)} unique={len(items)}", flush=True)
    t0 = time.time()
    recs = []
    with cf.ThreadPoolExecutor(max_workers=3) as ex:
        for i, rec in enumerate(ex.map(one, items), 1):
            recs.append(rec)
            if i % 100 == 0:
                print(f"{i}/{len(items)} elapsed={time.time()-t0:.0f}s", flush=True)
    recs.sort(key=lambda r: r["seq"])
    with open(B / "logs/diff.jsonl", "w") as f:
        for r in recs:
            f.write(json.dumps(r, ensure_ascii=False) + "\n")
    # default-env stride sample (~120)
    stride = max(1, len(items) // 120)
    sample = items[::stride][:120]
    with cf.ThreadPoolExecutor(max_workers=3) as ex:
        drecs = list(ex.map(default_sample, sample))
    with open(B / "logs/diff-default-sample.jsonl", "w") as f:
        for r in drecs:
            f.write(json.dumps(r, ensure_ascii=False) + "\n")

    def cnt(pred, rs=recs):
        return sum(1 for r in rs if pred(r))
    summary = {
        "harvested": len(idx), "unique": len(recs),
        "check_pass": cnt(lambda r: r["check"]["pass"]),
        "check_rc_eq": cnt(lambda r: r["check"]["oracle_rc"] == r["check"]["sart_rc"]),
        "check_stdout_eq": cnt(lambda r: r["check"]["stdout_eq"]),
        "check_stderr_eq": cnt(lambda r: r["check"]["stderr_eq"]),
        "check_oracle_rc0": cnt(lambda r: r["check"]["oracle_rc"] == 0),
        "build_pass": cnt(lambda r: r["build"]["pass"]),
        "build_rc_eq": cnt(lambda r: r["build"]["oracle_rc"] == r["build"]["sart_rc"]),
        "build_stderr_eq": cnt(lambda r: r["build"]["stderr_eq"]),
        "build_oracle_rc0": cnt(lambda r: r["build"]["oracle_rc"] == 0),
        "build_s_eq_among_both_s": cnt(lambda r: r["build"]["s_eq"] is True),
        "build_both_s": cnt(lambda r: r["build"]["s_eq"] is not None),
        "default_sample_n": len(drecs),
        "default_sample_s_eq": sum(1 for r in drecs if r["s_eq"] is True),
        "default_sample_both_s": sum(1 for r in drecs if r["s_eq"] is not None),
        "default_sample_rc_eq": sum(1 for r in drecs if r["oracle_rc"] == r["sart_rc"]),
        "elapsed_s": round(time.time() - t0, 1),
    }
    (B / "logs/summary.json").write_text(json.dumps(summary, indent=2) + "\n")
    print(json.dumps(summary, indent=2))


if __name__ == "__main__":
    main()
