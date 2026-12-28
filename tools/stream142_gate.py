#!/usr/bin/env python3
"""stream142 gate, segment143 (relay 104940)口径: foreign stub
等价 + manifest 静默后的切默认门禁对拍.

Compares, byte for byte, the default build-c path (single file,
multi-TU default, segment128) against the streaming shadow path
(SA_EMIT_C_STREAM131=1 over a one-chunk directory, segment141
single-chunk fallback shape) on the full 478 corpus, plus hello,
synthetic shapes, and serial timing.  Evidence only: this tool
never changes the default; streaming stays env-gated.

Usage (from repo root, after `dune build`):
  python3 tools/stream142_gate.py compare   # 478 byte compare
  python3 tools/stream142_gate.py hello     # hello md5 + cc run
  python3 tools/stream142_gate.py synthetic # shard/foreign/reject
  python3 tools/stream142_gate.py timing    # 3 serial rounds
Raw readings land in .tmp/stream143/gate/*.jsonl; a summary JSON is
printed and also written next to them.
"""
import concurrent.futures
import hashlib
import json
import os
import shutil
import statistics
import subprocess
import sys
import time

ROOT = os.getcwd()
SA = os.path.join(ROOT, "_build/default/bin/main.exe")
WORK = os.path.join(ROOT, ".tmp/stream143/gate")
MANIFEST = "stream130_manifest.json"


def clean_env(extra=None):
    env = dict(os.environ)
    for k in list(env):
        if k.startswith("SA_EMIT_C"):
            env.pop(k)
    if extra:
        env.update(extra)
    return env


def corpus_cases():
    corpus = json.load(open(os.path.join(ROOT, ".tmp/corpus478/corpus.json"),
                            encoding="utf-8"))
    cases = [dict(name=c["name"], hash=c["hash"], text=c["text"])
             for c in corpus]
    for fn in ["hello.sa", "fib.sa", "vtable.sa"]:
        text = open(os.path.join(ROOT, "examples", fn),
                    encoding="utf-8").read()
        cases.append(dict(name="examples/" + fn,
                          hash=hashlib.md5(text.encode()).hexdigest()[:10],
                          text=text))
    return cases


def run(argv, env, timeout=60, cwd=None):
    t0 = time.perf_counter()
    try:
        p = subprocess.run(argv, capture_output=True, env=env,
                           timeout=timeout, cwd=cwd,
                           stdin=subprocess.DEVNULL)
        return (p.returncode, p.stdout.decode("utf-8", "replace"),
                p.stderr.decode("utf-8", "replace"),
                time.perf_counter() - t0)
    except subprocess.TimeoutExpired:
        return None, "", "TIMEOUT", time.perf_counter() - t0


def snapshot(d):
    """{filename: (bytes, md5)} for top-level files of d."""
    out = {}
    if os.path.isdir(d):
        for f in sorted(os.listdir(d)):
            p = os.path.join(d, f)
            if os.path.isfile(p):
                data = open(p, "rb").read()
                out[f] = (len(data), hashlib.md5(data).hexdigest())
    return out


def first_diff_line(a_path, b_path):
    a = open(a_path, encoding="utf-8", errors="replace").read().split("\n")
    b = open(b_path, encoding="utf-8", errors="replace").read().split("\n")
    for i in range(max(len(a), len(b))):
        la = a[i] if i < len(a) else "<EOF>"
        lb = b[i] if i < len(b) else "<EOF>"
        if la != lb:
            return dict(line=i + 1, default=la[:160], stream=lb[:160])
    return None


def one_compare(case):
    h = case["hash"]
    base = os.path.join(WORK, "compare", h)
    shutil.rmtree(base, ignore_errors=True)
    os.makedirs(os.path.join(base, "chunks"))
    os.makedirs(os.path.join(base, "def"))
    with open(os.path.join(base, "prog.sa"), "w", encoding="utf-8") as f:
        f.write(case["text"])
    with open(os.path.join(base, "chunks", "prog.sa"), "w",
              encoding="utf-8") as f:
        f.write(case["text"])
    drc, dout, derr, dt = run(
        [SA, "build-c", os.path.join(base, "prog.sa"),
         "-o", os.path.join(base, "def", "prog.c")], clean_env())
    src, sout, serr, st = run(
        [SA, "build-c", os.path.join(base, "chunks"),
         "-o", os.path.join(base, "stream")],
        clean_env({"SA_EMIT_C_STREAM131": "1"}))
    r = dict(name=case["name"], hash=h, default_rc=drc, stream_rc=src,
             default_s=round(dt, 4), stream_s=round(st, 4))
    if drc != 0 or src != 0:
        if drc != 0 and src != 0:
            r["cat"] = "both_reject"
            r["stderr_same"] = derr == serr
            if derr != serr:
                r["default_err"] = derr[-300:]
                r["stream_err"] = serr[-300:]
        else:
            r["cat"] = "rc_mismatch"
            r["default_err"] = derr[-300:]
            r["stream_err"] = serr[-300:]
        return r
    dsnap = snapshot(os.path.join(base, "def"))
    ssnap = snapshot(os.path.join(base, "stream"))
    r["default_files"] = dsnap
    r["stream_files"] = ssnap
    # segment143: manifest file kept, stdout/stderr quiet
    r["stream_stdout_empty"] = sout == ""
    r["stream_stderr_empty"] = serr == ""
    r["default_stdout_empty"] = dout == ""
    r["manifest_file_present"] = MANIFEST in ssnap
    extra = sorted(set(ssnap) - set(dsnap))
    missing = sorted(set(dsnap) - set(ssnap))
    diff = sorted(f for f in set(dsnap) & set(ssnap)
                  if dsnap[f] != ssnap[f])
    r["extra_in_stream"] = extra
    r["missing_in_stream"] = missing
    r["diff_files"] = diff
    if extra == [MANIFEST] and not missing and not diff:
        r["cat"] = "identical_c"
    elif extra == [MANIFEST] and not missing and diff:
        r["cat"] = "c_diff"
        r["diff_detail"] = {}
        for f in diff:
            dtext = open(os.path.join(base, "def", f),
                         encoding="utf-8", errors="replace").read()
            stext = open(os.path.join(base, "stream", f),
                         encoding="utf-8", errors="replace").read()
            r["diff_detail"][f] = dict(
                default_bytes=dsnap[f][0], stream_bytes=ssnap[f][0],
                default_md5=dsnap[f][1], stream_md5=ssnap[f][1],
                default_stub_names=sorted(
                    {ln.split("unimplemented extern ")[1].split(" ")[0]
                     for ln in dtext.split("\n")
                     if "unimplemented extern " in ln}),
                stream_stub_names=sorted(
                    {ln.split("unimplemented extern ")[1].split(" ")[0]
                     for ln in stext.split("\n")
                     if "unimplemented extern " in ln}),
                first_diff=first_diff_line(
                    os.path.join(base, "def", f),
                    os.path.join(base, "stream", f)))
        # link face of the diff: cc -c and full link, both sides
        for side, d in [("default", "def"), ("stream", "stream")]:
            cfiles = [os.path.join(base, d, f) for f in sorted(dsnap)
                      if f.endswith(".c")]
            crc, _, cerr, _ = run(["cc", "-std=c99", "-O1", "-c"] + cfiles,
                                  clean_env(), cwd=os.path.join(base, d))
            lrc, _, lerr, _ = run(
                ["cc", "-std=c99", "-O1"] + cfiles +
                ["-o", os.path.join(base, d, "prog.bin"), "-lm"],
                clean_env())
            r[side + "_cc_c_rc"] = crc
            r[side + "_link_rc"] = lrc
            if lrc != 0:
                r[side + "_link_err"] = lerr[-300:]
    else:
        r["cat"] = "file_set_mismatch"
    return r


def cmd_compare():
    cases = corpus_cases()
    t0 = time.time()
    with concurrent.futures.ThreadPoolExecutor(max_workers=4) as ex:
        results = list(ex.map(one_compare, cases))
    os.makedirs(WORK, exist_ok=True)
    with open(os.path.join(WORK, "compare.jsonl"), "w",
              encoding="utf-8") as f:
        for r in results:
            f.write(json.dumps(r, ensure_ascii=False, sort_keys=True) + "\n")
    from collections import Counter
    cats = Counter(r["cat"] for r in results)
    summary = dict(cases=len(results), cats=dict(cats),
                   elapsed_s=round(time.time() - t0, 1),
                   both_reject_stderr_diff=[
                       r["hash"] for r in results
                       if r["cat"] == "both_reject"
                       and not r.get("stderr_same")],
                   stream_stdout_nonempty=[
                       r["hash"] for r in results
                       if r["cat"] == "identical_c"
                       and not r.get("stream_stdout_empty")],
                   stream_stderr_nonempty=[
                       r["hash"] for r in results
                       if r["cat"] == "identical_c"
                       and not r.get("stream_stderr_empty")],
                   default_stdout_nonempty=[
                       r["hash"] for r in results
                       if r["cat"] == "identical_c"
                       and not r.get("default_stdout_empty")],
                   manifest_missing=[
                       r["hash"] for r in results
                       if r["cat"] == "identical_c"
                       and not r.get("manifest_file_present")],
                   c_diff=[dict(name=r["name"], hash=r["hash"],
                                diff_files=r["diff_files"],
                                detail=r["diff_detail"],
                                default_link_rc=r.get("default_link_rc"),
                                stream_link_rc=r.get("stream_link_rc"),
                                stream_cc_c_rc=r.get("stream_cc_c_rc"))
                           for r in results if r["cat"] == "c_diff"],
                   rc_mismatch=[r["hash"] for r in results
                                if r["cat"] == "rc_mismatch"],
                   file_set_mismatch=[r["hash"] for r in results
                                      if r["cat"] == "file_set_mismatch"])
    with open(os.path.join(WORK, "compare-summary.json"), "w",
              encoding="utf-8") as f:
        json.dump(summary, f, ensure_ascii=False, indent=1)
    print(json.dumps(summary, ensure_ascii=False, indent=1))


def build_both(tag, text, stem="prog"):
    base = os.path.join(WORK, tag)
    shutil.rmtree(base, ignore_errors=True)
    os.makedirs(os.path.join(base, "chunks"))
    os.makedirs(os.path.join(base, "def"))
    for p in [os.path.join(base, stem + ".sa"),
              os.path.join(base, "chunks", stem + ".sa")]:
        with open(p, "w", encoding="utf-8") as f:
            f.write(text)
    drc, dout, derr, dt = run(
        [SA, "build-c", os.path.join(base, stem + ".sa"),
         "-o", os.path.join(base, "def", stem + ".c")], clean_env())
    src, sout, serr, st = run(
        [SA, "build-c", os.path.join(base, "chunks"),
         "-o", os.path.join(base, "stream")],
        clean_env({"SA_EMIT_C_STREAM131": "1"}))
    return base, (drc, dout, derr, dt), (src, sout, serr, st)


def cmd_hello():
    text = open(os.path.join(ROOT, "examples/hello.sa"),
                encoding="utf-8").read()
    base, d, s = build_both("hello", text)
    out = dict(default_rc=d[0], stream_rc=s[0],
               default_files=snapshot(os.path.join(base, "def")),
               stream_files=snapshot(os.path.join(base, "stream")),
               stream_stdout=s[1], stream_stderr=s[2],
               default_stdout=d[1], default_stderr=d[2])
    for side in ["def", "stream"]:
        crc, _, cerr, _ = run(
            ["cc", "-std=c99", "-O1",
             os.path.join(base, side, "prog.c"),
             "-o", os.path.join(base, side, "hello.bin"), "-lm"],
            clean_env())
        xrc, xout, xerr, _ = run(
            [os.path.join(base, side, "hello.bin")], clean_env())
        out[side + "_cc_rc"] = crc
        out[side + "_run_rc"] = xrc
        out[side + "_run_stdout"] = xout
    os.makedirs(WORK, exist_ok=True)
    with open(os.path.join(WORK, "hello.json"), "w", encoding="utf-8") as f:
        json.dump(out, f, ensure_ascii=False, indent=1)
    print(json.dumps(out, ensure_ascii=False, indent=1))


def cmd_synthetic():
    shapes = {}
    shapes["plain"] = "@main() -> i32:\nL_ENTRY:\n    return 0\n"
    shapes["foreign"] = (
        "@export rt_add(a: i64, b: i64) -> i64\n"
        "@main() -> i32:\nL_ENTRY:\n"
        "    r = call @rt_add(1, 2)\n    !r\n    return 0\n")
    big = "".join(
        "@export worker%d(x: i64) -> i64:\nL_ENTRY:\n"
        "    r = add x, %d\n    return r\n" % (i, i)
        for i in range(300))
    shapes["big300_export"] = big + "@main() -> i32:\nL_ENTRY:\n    return 0\n"
    shapes["foreign_void"] = (
        "@export rt_go() -> void\n@main() -> i32:\nL_ENTRY:\n"
        "    call @rt_go()\n    return 0\n")
    shapes["foreign_multi"] = (
        "@export rt_add(a: i64, b: i64) -> i64\n"
        "@export rt_sub(a: i64, b: i64) -> i64\n"
        "@main() -> i32:\nL_ENTRY:\n    a = call @rt_add(1, 2)\n"
        "    b = call @rt_sub(a, 1)\n    !a\n    !b\n    return 0\n")
    shapes["defined_export"] = (
        "@export rt_mul(a: i64, b: i64) -> i64:\nL_ENTRY:\n"
        "    r = mul a, b\n    !a\n    !b\n    return r\n"
        "@main() -> i32:\nL_ENTRY:\n    b = call @rt_mul(2, 3)\n"
        "    !b\n    return 0\n")
    shapes["reject"] = "@main() -> i32:\nL_ENTRY:\n    bogus bogus\n"
    results = {}
    for name, text in shapes.items():
        base, d, s = build_both("synthetic-" + name, text)
        dsnap = snapshot(os.path.join(base, "def"))
        ssnap = snapshot(os.path.join(base, "stream"))
        results[name] = dict(
            default_rc=d[0], stream_rc=s[0],
            default_stdout=d[1], default_stderr=d[2].strip()[-200:],
            stream_stdout=s[1], stream_stderr=s[2].strip()[-200:],
            default_files=dsnap, stream_files=ssnap,
            extra_in_stream=sorted(set(ssnap) - set(dsnap)),
            missing_in_stream=sorted(set(dsnap) - set(ssnap)),
            diff_files=sorted(f for f in set(dsnap) & set(ssnap)
                              if dsnap[f] != ssnap[f]))
        if name.startswith("foreign") or name == "defined_export":
            for side in ["def", "stream"]:
                lrc, _, lerr, _ = run(
                    ["cc", "-std=c99", "-O1",
                     os.path.join(base, side, "prog.c"),
                     "-o", os.path.join(base, side, "prog.bin"), "-lm"],
                    clean_env())
                results[name][side + "_link_rc"] = lrc
                if lrc != 0:
                    results[name][side + "_link_err"] = lerr[-300:]
                else:
                    xrc, xout, xerr, _ = run(
                        [os.path.join(base, side, "prog.bin")],
                        clean_env())
                    results[name][side + "_run_rc"] = xrc
                    results[name][side + "_run_err"] = xerr.strip()[-200:]
    # multi-chunk has no default counterpart: default on a dir
    base = os.path.join(WORK, "synthetic-multichunk")
    shutil.rmtree(base, ignore_errors=True)
    os.makedirs(os.path.join(base, "chunks"))
    for stem, text in [("runtime", shapes["plain"]),
                       ("main", shapes["plain"])]:
        with open(os.path.join(base, "chunks", stem + ".sa"), "w",
                  encoding="utf-8") as f:
            f.write(text)
    drc, _, derr, _ = run(
        [SA, "build-c", os.path.join(base, "chunks"),
         "-o", os.path.join(base, "def.c")], clean_env())
    src, sout, serr, _ = run(
        [SA, "build-c", os.path.join(base, "chunks"),
         "-o", os.path.join(base, "stream")],
        clean_env({"SA_EMIT_C_STREAM131": "1"}))
    results["multichunk"] = dict(
        default_rc=drc, default_err=derr.strip()[-300:],
        stream_rc=src,
        stream_files=snapshot(os.path.join(base, "stream")))
    # segment143 verbose opt-in / illegal / default untouched
    base = os.path.join(WORK, "synthetic-foreign")
    vrc, vout, verr, _ = run(
        [SA, "build-c", os.path.join(base, "chunks"),
         "-o", os.path.join(base, "verbose")],
        clean_env({"SA_EMIT_C_STREAM131": "1",
                   "SA_EMIT_C_STREAM_VERBOSE": "1"}))
    manifest_text = open(os.path.join(base, "verbose", MANIFEST),
                         encoding="utf-8").read()
    irc, iout, ierr, _ = run(
        [SA, "build-c", os.path.join(base, "chunks"),
         "-o", os.path.join(base, "verbose_bad")],
        clean_env({"SA_EMIT_C_STREAM131": "1",
                   "SA_EMIT_C_STREAM_VERBOSE": "yes"}))
    drc2, dout2, derr2, _ = run(
        [SA, "build-c", os.path.join(base, "prog.sa"),
         "-o", os.path.join(base, "def_verbose.c")],
        clean_env({"SA_EMIT_C_STREAM_VERBOSE": "yes"}))
    drc3, dout3, derr3, _ = run(
        [SA, "build-c", os.path.join(base, "prog.sa"),
         "-o", os.path.join(base, "def_verbose1.c")],
        clean_env({"SA_EMIT_C_STREAM_VERBOSE": "1"}))
    results["verbose"] = dict(
        optin_rc=vrc, optin_stdout_is_manifest=(vout == manifest_text),
        optin_stderr=verr.strip()[-200:],
        illegal_rc=irc, illegal_stdout=iout,
        illegal_stderr=ierr.strip()[-200:],
        illegal_no_products=not os.path.exists(
            os.path.join(base, "verbose_bad")),
        default_illegal_verbose_rc=drc2,
        default_illegal_verbose_stdout=dout2,
        default_verbose1_rc=drc3,
        default_verbose1_stdout=dout3,
        default_c_same=(
            open(os.path.join(base, "def_verbose.c"), "rb").read()
            == open(os.path.join(base, "def", "prog.c"), "rb").read()
            == open(os.path.join(base, "def_verbose1.c"), "rb").read()))
    os.makedirs(WORK, exist_ok=True)
    with open(os.path.join(WORK, "synthetic.json"), "w",
              encoding="utf-8") as f:
        json.dump(results, f, ensure_ascii=False, indent=1)
    print(json.dumps(results, ensure_ascii=False, indent=1))


def cmd_timing():
    """Serial timing, 3 rounds, alternating order per round.

    Same machine, same 478 corpus, one process at a time; the
    per-case wall times of both paths land in timing.jsonl.
    Reject cases are timed too (both paths reject)."""
    cases = corpus_cases()
    rows = []
    for rnd in range(3):
        for case in cases:
            h = case["hash"]
            base = os.path.join(WORK, "timing", h)
            if rnd == 0:
                shutil.rmtree(base, ignore_errors=True)
                os.makedirs(os.path.join(base, "chunks"))
                os.makedirs(os.path.join(base, "def"))
                for p in [os.path.join(base, "prog.sa"),
                          os.path.join(base, "chunks", "prog.sa")]:
                    with open(p, "w", encoding="utf-8") as f:
                        f.write(case["text"])
            order = ["default", "stream"] if rnd % 2 == 0 \
                else ["stream", "default"]
            rec = dict(round=rnd, name=case["name"], hash=h)
            for side in order:
                if side == "default":
                    rc, _, _, dt = run(
                        [SA, "build-c", os.path.join(base, "prog.sa"),
                         "-o", os.path.join(base, "def", "prog.c")],
                        clean_env())
                else:
                    rc, _, _, dt = run(
                        [SA, "build-c", os.path.join(base, "chunks"),
                         "-o", os.path.join(base, "stream")],
                        clean_env({"SA_EMIT_C_STREAM131": "1"}))
                rec[side + "_rc"] = rc
                rec[side + "_s"] = round(dt, 4)
            rows.append(rec)
        print("round", rnd, "done", flush=True)
    os.makedirs(WORK, exist_ok=True)
    with open(os.path.join(WORK, "timing.jsonl"), "w",
              encoding="utf-8") as f:
        for r in rows:
            f.write(json.dumps(r, ensure_ascii=False, sort_keys=True) + "\n")
    summary = {}
    for rnd in range(3):
        rr = [r for r in rows if r["round"] == rnd]
        summary["round%d" % rnd] = dict(
            default_total_s=round(sum(r["default_s"] for r in rr), 2),
            stream_total_s=round(sum(r["stream_s"] for r in rr), 2),
            default_median_s=round(
                statistics.median(r["default_s"] for r in rr), 4),
            stream_median_s=round(
                statistics.median(r["stream_s"] for r in rr), 4))
    ok = [r for r in rows if r["default_rc"] == 0]
    summary["ok_cases_per_round"] = len(ok) // 3
    summary["ok_default_total_s"] = round(
        sum(r["default_s"] for r in ok) / 3, 2)
    summary["ok_stream_total_s"] = round(
        sum(r["stream_s"] for r in ok) / 3, 2)
    with open(os.path.join(WORK, "timing-summary.json"), "w",
              encoding="utf-8") as f:
        json.dump(summary, f, ensure_ascii=False, indent=1)
    print(json.dumps(summary, ensure_ascii=False, indent=1))


if __name__ == "__main__":
    cmd = sys.argv[1] if len(sys.argv) > 1 else "compare"
    {"compare": cmd_compare, "hello": cmd_hello,
     "synthetic": cmd_synthetic, "timing": cmd_timing}[cmd]()
