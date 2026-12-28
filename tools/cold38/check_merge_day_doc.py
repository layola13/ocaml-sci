#!/usr/bin/env python3
"""Static self-check for docs/cold38-merge-day-checklist-20261228.md.

No build, no compiler run. Fails if required checklist items vanish or
retired calibers reappear as execution instructions.
"""
import pathlib
import re
import sys

ROOT = pathlib.Path(__file__).resolve().parents[2]
DOC = ROOT / "docs" / "cold38-merge-day-checklist-20261228.md"
VERSION = ROOT / "lib" / "compiler_version.ml"

REQUIRED = [
    "cold38-merge-day",
    "MemAvailable >= 4GB",
    "heads/xiaomao-sla",
    "heads/bear-ocaml-asm",
    "merge-base",
    "cache_epoch",
    "SA_INDEX_FUSION",
    "SA_MEM2REG",
    "SA_[A-Z0-9_]*",
    "bin/main.ml",
    "lib/emit_asm.ml",
    "epoch52",
    "rebaseline",
    "38a→38b→38c(+38d)→38e",
    "check_rollback_md5_table.py",
    "&mut 返回冻结",
    "bob 零改动",
    "--run-file",
    "AO-AV 不碰",
]
# Retired calibers must only appear marked void, never as instructions.
RETIRED = ["52→53", "0592f56", "1cde4536"]


def main() -> int:
    text = DOC.read_text(encoding="utf-8")
    missing = [s for s in REQUIRED if s not in text]
    if missing:
        print("FAIL missing:", missing)
        return 1
    for token in RETIRED:
        for line in text.splitlines():
            if token in line and not any(
                w in line for w in ("作废", "越过", "旧", "不作判据")
            ):
                print(f"FAIL retired caliber as instruction: {line.strip()}")
                return 1
    m = re.search(r"let cache_epoch = (\d+)", VERSION.read_text(encoding="utf-8"))
    if not m:
        print("FAIL cache_epoch not parseable")
        return 1
    print(f"PASS merge-day doc complete; current cache_epoch={m.group(1)}")
    return 0


if __name__ == "__main__":
    sys.exit(main())
