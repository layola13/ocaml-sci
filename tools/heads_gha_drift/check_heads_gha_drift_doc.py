#!/usr/bin/env python3
"""Static self-check for docs/heads-gha-drift-20261228.md.

Verifies the doc still carries the live-checked facts of 2026-12-28
17:26 CST and that its epoch floor matches lib/compiler_version.ml
in the same tree. No build, no network.
"""
import pathlib
import re
import sys

root = pathlib.Path(__file__).resolve().parents[2]
doc = (root / "docs" / "heads-gha-drift-20261228.md").read_text()
version_ml = (root / "lib" / "compiler_version.ml").read_text()

failures = []
for needle in [
    "9392473fc1f8b85cf8b06e9c621635663ab03d49",
    "893034dff32e91fe2f40ee9419008f3f732fdd6d",
    "52265822802",
    "52233124284",
    "bin/main.ml",
    "lib/emit_asm.ml",
    "merge_base 2a828541",
]:
    if needle not in doc:
        failures.append(f"doc missing {needle}")

m = re.search(r"let cache_epoch = (\d+)", version_ml)
if not m:
    failures.append("cache_epoch not found in lib/compiler_version.ml")
else:
    epoch = int(m.group(1))
    if epoch < 58:
        failures.append(f"cache_epoch {epoch} below doc floor 58")
    if f"cache_epoch at xiaomao-sla head = {epoch}" not in doc and epoch == 58:
        failures.append("doc epoch line does not match tree epoch 58")

if failures:
    print("FAIL " + "; ".join(failures))
    sys.exit(1)
print("PASS heads-gha-drift doc self-check (epoch floor 58)")
