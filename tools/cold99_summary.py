#!/usr/bin/env python3
"""Summarize a SA_TIMING=1 coldbuild log for the cold99 CI job.

Usage: cold99_summary.py <log> <summary.md>
Parses the [build-sla] total line and per-unit [timing] lines
(frontend/parse_verify/emit_asm/write), writes total + four
segment sums + slowest 20 units + reject buckets as Markdown.
Exit 0 iff files=274 and failures=0 and fallback=0.
"""
import re
import sys

log_path, out_path = sys.argv[1], sys.argv[2]
text = open(log_path, encoding="utf-8", errors="replace").read()

total_m = re.search(
    r"\[build-sla\] files=(\d+) jobs=(\d+) direct=(\d+) "
    r"fallback=(\d+) failures=(\d+) sa_bytes=(\d+) "
    r"asm_bytes=(\d+) out_bytes=(\d+) total=([\d.]+)s", text)
rejects = re.findall(r"\[build-sla\] reject (\d+) (\S+)", text)
units = []
for m in re.finditer(
        r"\[timing\] build-sla (\S+) frontend=([\d.]+)s "
        r"parse_verify=([\d.]+)s emit_asm=([\d.]+)s "
        r"write=([\d.]+)s total=([\d.]+)s", text):
    units.append((m.group(1),) + tuple(float(m.group(i))
                                        for i in range(2, 7)))

lines = ["# sla cold99 (GitHub Actions, jobs4)", ""]
ok = False
if total_m:
    files, jobs, direct, fallback, failures = (
        int(total_m.group(i)) for i in range(1, 6))
    lines.append(
        f"- total=**{total_m.group(9)}s** files={files} jobs={jobs} "
        f"direct={direct} fallback={fallback} failures={failures}")
    lines.append(
        f"- sa_bytes={total_m.group(6)} asm_bytes={total_m.group(7)} "
        f"out_bytes={total_m.group(8)}")
    ok = files == 274 and failures == 0 and fallback == 0
else:
    lines.append("- **no [build-sla] total line (build did not finish)**")
if rejects:
    lines.append("- rejects: " + ", ".join(
        f"{bucket}={count}" for count, bucket in rejects))
if units:
    seg = [sum(u[i] for u in units) for i in range(1, 5)]
    lines.append(
        f"- timing units={len(units)} segment sums (per-unit, "
        f"jobs-parallel): frontend={seg[0]:.3f}s "
        f"parse_verify={seg[1]:.3f}s emit_asm={seg[2]:.3f}s "
        f"write={seg[3]:.3f}s sum={sum(seg):.3f}s")
    lines += ["", "## slowest 20 units", "",
              "| unit | frontend | parse_verify | emit_asm | write | total |",
              "|---|---:|---:|---:|---:|---:|"]
    for u in sorted(units, key=lambda u: -u[5])[:20]:
        lines.append(
            f"| {u[0]} | {u[1]:.3f} | {u[2]:.3f} | {u[3]:.3f} "
            f"| {u[4]:.3f} | {u[5]:.3f} |")
else:
    lines.append("- no [timing] unit lines")
lines.append("")
lines.append(f"verdict: {'274/274 direct' if ok else 'NOT 274/274'}")
summary = "\n".join(lines) + "\n"
open(out_path, "w", encoding="utf-8").write(summary)
print(summary)
sys.exit(0 if ok else 1)
