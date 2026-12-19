#!/usr/bin/env python3
"""Load-stage compile-speed pricing (unit 97).

Runs `sa check` with SA_PROFILE over examples/*.sa + corpus demos
every-8th main.sa (423 inputs, same sample as units 93-96) and sums
the [profile] stage deltas: collect_file / materialize /
check_forbidden / collect_macros / collect_defs / emit (classify
inside) / precheck / verify-body, plus startup_cpu. Also medians
the big cases. Usage: wasm_load_pricing.py [corpus_root]
"""
import glob
import os
import re
import statistics
import subprocess
import sys

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
SA = os.path.join(ROOT, "_build/default/bin/main.exe")
CORPUS = sys.argv[1] if len(sys.argv) > 1 else os.path.expanduser(
    "~/workspace/sci-corpus")
ENV = dict(os.environ, SA_STD_PATH=os.path.join(CORPUS, "sa_std"),
           SA_PROFILE="1")

STAGE = re.compile(r"\[profile\] (\S+) ([0-9.]+)s")
EMIT = re.compile(r"classify=([0-9.]+)s/(\d+) collect_read=([0-9.]+)s "
                  r"resolve=([0-9.]+)s read_io=([0-9.]+)s "
                  r"read_split=([0-9.]+)s import_scan=([0-9.]+)s "
                  r"files=(\d+) bytes=(\d+)")
START = re.compile(r"startup_cpu\s+([0-9.]+)ms")
VERIFY = re.compile(r"verify-body total ([0-9.]+)s .*process=([0-9.]+)s")


def profile(path):
    p = subprocess.run([SA, "check", path], env=ENV,
                       stdout=subprocess.DEVNULL, stderr=subprocess.PIPE,
                       text=True)
    d = {}
    for line in p.stderr.splitlines():
        m = START.search(line)
        if m:
            d["startup"] = float(m.group(1))
        m = STAGE.search(line)
        if m:
            d[m.group(1)] = d.get(m.group(1), 0.0) + float(m.group(2)) * 1e3
        m = EMIT.search(line)
        if m:
            d["classify"] = float(m.group(1)) * 1e3
            d["classify_n"] = int(m.group(2))
            d["collect_read"] = float(m.group(3)) * 1e3
            d["resolve"] = float(m.group(4)) * 1e3
            d["read_io"] = float(m.group(5)) * 1e3
            d["read_split"] = float(m.group(6)) * 1e3
            d["import_scan"] = float(m.group(7)) * 1e3
            d["files"] = int(m.group(8))
            d["bytes"] = int(m.group(9))
        m = VERIFY.search(line)
        if m:
            d["verify-body"] = float(m.group(1)) * 1e3
            d["verify_process"] = float(m.group(2)) * 1e3
    d["rc"] = p.returncode
    return d


def main():
    examples = sorted(glob.glob(os.path.join(ROOT, "examples", "*.sa")))
    demos = sorted(glob.glob(os.path.join(
        CORPUS, "demos", "*", "*", "main.sa")))
    sample = demos[::8]
    paths = examples + sample
    print(f"examples={len(examples)} sample={len(sample)} total={len(paths)}")
    def med_profile(p):
        ds = [profile(p) for _ in range(3)]
        keys = set().union(*[d.keys() for d in ds])
        return {k: (statistics.median([d.get(k, 0.0) for d in ds])
                    if k != "rc" else ds[0]["rc"]) for k in keys}
    rows = [(p, med_profile(p)) for p in paths]
    ok = [(p, d) for p, d in rows if d["rc"] == 0]
    print(f"check_ok={len(ok)} check_fail={len(rows) - len(ok)}")
    keys = ["startup", "collect_file", "materialize", "check_forbidden",
            "collect_macros", "collect_defs", "emit", "classify",
            "collect_read", "resolve", "read_io", "read_split",
            "import_scan", "files", "bytes", "precheck", "verify-body",
            "verify_process"]
    for k in keys:
        vals = [d.get(k, 0.0) for _, d in ok]
        print(f"  {k:16s} sum {sum(vals):8.0f}ms med {statistics.median(vals):6.2f}")
    load = ["collect_file", "materialize", "check_forbidden",
            "collect_macros", "collect_defs", "emit"]
    print(f"  {'LOAD total':16s} sum "
          f"{sum(sum(d.get(k, 0.0) for k in load) for _, d in ok):8.0f}ms")
    print("slowest load:")
    for p, d in sorted(ok, key=lambda r: -sum(r[1].get(k, 0.0)
                                              for k in load))[:8]:
        print(f"  {sum(d.get(k, 0.0) for k in load):7.1f}ms "
              f"classify {d.get('classify', 0):6.1f} "
              f"forbidden {d.get('check_forbidden', 0):5.1f} "
              f"collect {d.get('collect_file', 0):5.1f} "
              f"macros {d.get('collect_macros', 0):5.1f} "
              f"emit {d.get('emit', 0):6.1f} "
              f"{os.path.relpath(p, ROOT)}")
    for name in ["string_index", "str_utf8", "regex"]:
        p = os.path.join(ROOT, "examples", name + ".sa")
        ds = [profile(p) for _ in range(5)]
        med = {k: statistics.median([d.get(k, 0.0) for d in ds])
               for k in keys}
        print(f"big {name}: " + " ".join(
            f"{k}={med[k]:.1f}" for k in
            ["collect_file", "check_forbidden", "collect_macros",
             "collect_defs", "emit", "classify", "verify-body"]))


if __name__ == "__main__":
    main()
