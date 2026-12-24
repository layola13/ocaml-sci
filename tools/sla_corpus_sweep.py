#!/usr/bin/env python3
"""Real-corpus end-to-end sweep for the SLA frontend (BJ line).

Each sampled .sla program goes through the native route only:
  sa build-sla <file> -o prog.s   (SLA -> SA -> asm, in process)
  as -o prog.o prog.s
  ld -o prog prog.o
  ./prog                          (timeout, empty stdin, scratch cwd)

--run-file / interpreter execution is never used.  Cases are sampled
deterministically (sorted paths, fixed stride, fixed offset) so a run
is reproducible and the denominator is exact.

Classification per case:
  pass             compiled, linked, ran, exit 0
  frontend_reject  build-sla exited non-zero (SLA frontend / SA verify)
  compile_timeout  build-sla exceeded --compile-timeout
  asm_fail         GNU as rejected the emitted assembly (backend)
  link_fail        ld failed (backend / missing runtime symbol)
  run_nonzero      ran but exited non-zero (code recorded; may be an
                   intentional panic / needs-args demo, inspect detail)
  run_timeout      native run exceeded --run-timeout
  run_signal       killed by a signal (segfault etc.)

Usage:
  python3 tools/sla_corpus_sweep.py --sa-bin _build/default/bin/main.exe \
      --root ../zig-ref/sa_plugin_sla/demos/basic --pattern main.sla \
      --stride 4 --out sweep.jsonl --summary sweep-summary.json
"""
import argparse
import fnmatch
import json
import os
import re
import shutil
import subprocess
import sys
import tempfile
import time
from collections import Counter

BUCKET_RE = re.compile(r"[^A-Za-z0-9_]+")


def bucket_of(detail):
    """Coarse failure bucket: first error line, identifiers blanked."""
    for line in (detail or "").splitlines():
        line = line.strip()
        if not line:
            continue
        line = re.sub(r"^\S+:\d+:\d+:\s*", "", line)
        line = re.sub(r"'[^']*'", "'X'", line)
        line = re.sub(r'"[^"]*"', '"X"', line)
        line = re.sub(r"\b\d+\b", "N", line)
        return line[:160]
    return "(no output)"


def run_cmd(argv, timeout, cwd=None):
    try:
        p = subprocess.run(argv, capture_output=True, text=True,
                           encoding="utf-8", errors="replace",
                           timeout=timeout, cwd=cwd, stdin=subprocess.DEVNULL)
        return p.returncode, p.stdout, p.stderr
    except subprocess.TimeoutExpired as e:
        out = e.stdout.decode(errors="replace") if isinstance(e.stdout, bytes) else (e.stdout or "")
        err = e.stderr.decode(errors="replace") if isinstance(e.stderr, bytes) else (e.stderr or "")
        return None, out, err


def collect(root, pattern, stride, offset, limit):
    found = []
    for dirpath, dirnames, filenames in os.walk(root):
        dirnames.sort()
        for name in sorted(filenames):
            if fnmatch.fnmatch(name, pattern):
                found.append(os.path.join(dirpath, name))
    found.sort()
    sampled = found[offset::stride] if stride > 1 else found[offset:]
    if limit:
        sampled = sampled[:limit]
    return found, sampled


def run_case(sa_bin, root, path, args, work_root):
    rec = {"case": os.path.relpath(path, root), "status": None}
    work = tempfile.mkdtemp(prefix="bj-case-", dir=work_root)
    t0 = time.time()
    try:
        asm_path = os.path.join(work, "prog.s")
        rc, out, err = run_cmd([sa_bin, "build-sla", path, "-o", asm_path],
                               args.compile_timeout, cwd=work)
        rec["compile_s"] = round(time.time() - t0, 3)
        if rc is None:
            rec.update(status="compile_timeout")
            return rec
        if rc != 0:
            detail = (err or out).strip()
            rec.update(status="frontend_reject", detail=detail[-600:],
                       bucket=bucket_of(detail))
            return rec
        rec["asm_bytes"] = os.path.getsize(asm_path)
        obj_path = os.path.join(work, "prog.o")
        rc, out, err = run_cmd(["as", "-o", obj_path, asm_path],
                               args.compile_timeout, cwd=work)
        if rc is None:
            rec.update(status="compile_timeout", stage="as")
            return rec
        if rc != 0:
            detail = (err or out).strip()
            rec.update(status="asm_fail", detail=detail[-600:],
                       bucket=bucket_of(detail))
            return rec
        exe_path = os.path.join(work, "prog")
        rc, out, err = run_cmd(["ld", "-o", exe_path, obj_path],
                               args.compile_timeout, cwd=work)
        if rc is None:
            rec.update(status="compile_timeout", stage="ld")
            return rec
        if rc != 0:
            detail = (err or out).strip()
            rec.update(status="link_fail", detail=detail[-600:],
                       bucket=bucket_of(detail))
            return rec
        with open(path, encoding="utf-8", errors="replace") as fh:
            if not re.search(r"\bfn\s+main\s*\(", fh.read()):
                rec.update(status="no_main")
                return rec
        t1 = time.time()
        rc, out, err = run_cmd([exe_path], args.run_timeout, cwd=work)
        rec["run_s"] = round(time.time() - t1, 3)
        rec["stdout_tail"] = out.strip()[-200:]
        if rc is None:
            rec.update(status="run_timeout")
            return rec
        rec["exit"] = rc
        if rc == 0:
            rec.update(status="pass")
        elif rc < 0:
            rec.update(status="run_signal", bucket="signal %d" % (-rc))
        else:
            rec.update(status="run_nonzero",
                       bucket=bucket_of(err) if err.strip()
                       else "exit %d, stdout: %s" % (rc, out.strip()[-80:]))
        return rec
    finally:
        rec["total_s"] = round(time.time() - t0, 3)
        shutil.rmtree(work, ignore_errors=True)


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--sa-bin", required=True)
    ap.add_argument("--root", required=True)
    ap.add_argument("--pattern", default="main.sla")
    ap.add_argument("--stride", type=int, default=1)
    ap.add_argument("--offset", type=int, default=0)
    ap.add_argument("--limit", type=int, default=0)
    ap.add_argument("--compile-timeout", type=float, default=30)
    ap.add_argument("--run-timeout", type=float, default=5)
    ap.add_argument("--out", required=True)
    ap.add_argument("--summary", required=True)
    ap.add_argument("--label", default="")
    ap.add_argument("--work-dir", default="",
                    help="scratch parent (use a disk dir for large "
                         "corpora; default is the system temp dir)")
    args = ap.parse_args()

    sa_bin = os.path.abspath(args.sa_bin)
    root = os.path.abspath(args.root)
    all_cases, sampled = collect(root, args.pattern, args.stride,
                                 args.offset, args.limit)
    work_root = tempfile.mkdtemp(
        prefix="bj-sweep-",
        dir=os.path.abspath(args.work_dir) if args.work_dir else None)
    counts = Counter()
    buckets = Counter()
    started = time.time()
    try:
        with open(args.out, "w", encoding="utf-8") as fh:
            for i, path in enumerate(sampled):
                rec = run_case(sa_bin, root, path, args, work_root)
                rec["label"] = args.label
                counts[rec["status"]] += 1
                if rec["status"] != "pass":
                    buckets[(rec["status"], rec.get("bucket", ""))] += 1
                fh.write(json.dumps(rec, ensure_ascii=False) + "\n")
                fh.flush()
                if (i + 1) % 25 == 0:
                    print("[sweep %s] %d/%d %s elapsed=%.1fs" % (
                        args.label, i + 1, len(sampled),
                        dict(counts), time.time() - started), flush=True)
    finally:
        shutil.rmtree(work_root, ignore_errors=True)
    summary = {
        "label": args.label,
        "root": root,
        "pattern": args.pattern,
        "stride": args.stride,
        "offset": args.offset,
        "corpus_total": len(all_cases),
        "sampled": len(sampled),
        "counts": dict(counts),
        "pass_rate": (counts.get("pass", 0) / len(sampled)) if sampled else None,
        "wall_s": round(time.time() - started, 1),
        "buckets": [
            {"status": s, "bucket": b, "n": n}
            for (s, b), n in buckets.most_common()
        ],
    }
    with open(args.summary, "w", encoding="utf-8") as fh:
        json.dump(summary, fh, ensure_ascii=False, indent=1)
    print(json.dumps({k: summary[k] for k in
                      ("label", "corpus_total", "sampled", "counts",
                       "pass_rate", "wall_s")}, ensure_ascii=False))
    for b in summary["buckets"][:20]:
        print("  %s x%d  %s" % (b["status"], b["n"], b["bucket"]))
    return 0


if __name__ == "__main__":
    sys.exit(main())
