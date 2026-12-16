#!/usr/bin/env python3
"""Generate ASM-only Unicode 15.1 normalization tables.

Inputs: UnicodeData.txt and DerivedNormalizationProps.txt from icu4c/source/
data/unidata at unicode-org/icu commit 2d029329c82c7792b985024b2bdab5fc7278fbc8.
Usage: python3 tools/gen_unicode_normalization.py UnicodeData.txt \
       DerivedNormalizationProps.txt > lib/unicode_normalization_data.ml
The Unicode License V3 notice for these derived tables is in
LICENSE.unicode-data. This tool is not part of the compiler's build.
"""

from functools import cache
from pathlib import Path
import sys


def generate(ucd, properties):
    assert properties.startswith("# DerivedNormalizationProps-15.1.0.txt\n")
    classes, decompositions = {}, {}
    for line in ucd.splitlines():
        cp, _, _, order, _, raw, *_ = line.split(";")
        key = int(cp, 16)
        if int(order):
            classes[key] = int(order)
        if raw:
            fields = raw.split()
            tagged = fields[0].startswith("<")
            decompositions[key] = (tagged, tuple(int(x, 16) for x in fields[tagged:]))

    excluded = set()
    for line in properties.splitlines():
        fields = line.split("#", 1)[0].split(";")
        if len(fields) < 2 or fields[1].strip() != "Full_Composition_Exclusion":
            continue
        endpoints = [int(x, 16) for x in fields[0].strip().split("..")]
        excluded.update(range(endpoints[0], endpoints[-1] + 1))

    @cache
    def decompose(cp, compatibility):
        # Hangul is algorithmic in the Unicode Standard, not listed in the UCD.
        if 0xAC00 <= cp < 0xAC00 + 11172:
            l, remainder = divmod(cp - 0xAC00, 588)
            v, t = divmod(remainder, 28)
            return (0x1100 + l, 0x1161 + v) + ((0x11A7 + t,) if t else ())
        tagged, value = decompositions.get(cp, (False, ()))
        if not value or (tagged and not compatibility):
            return (cp,)
        return tuple(x for child in value for x in decompose(child, compatibility))

    print("(* Generated Unicode 15.1.0 data. See tools/gen_unicode_normalization.py")
    print("   and LICENSE.unicode-data. Do not edit. *)")
    print("let tables = {|")
    print("    .section .rodata")
    print("    .p2align 4")
    print(".Lsa_unorm_entries:")
    pool, offsets = [], {}

    def sequence(cp, compatibility):
        values = decompose(cp, compatibility)
        if values == (cp,):
            return 0, 0
        if values not in offsets:
            offsets[values] = len(pool)
            pool.extend(cp | (classes.get(cp, 0) << 24) for cp in values)
        assert len(values) <= 255
        return offsets[values], len(values)

    for cp in sorted(classes.keys() | decompositions.keys()):
        can, cl = sequence(cp, False)
        compat, kl = sequence(cp, True)
        attr = classes.get(cp, 0) | (cl << 8) | (kl << 16)
        print(f"    .long 0x{cp:x}, 0x{attr:x}, {can}, {compat}")

    print(".Lsa_unorm_entries_end:")
    print(".Lsa_unorm_pool:")
    for i in range(0, len(pool), 12):
        print("    .long " + ", ".join(f"0x{x:x}" for x in pool[i:i + 12]))
    print("    .p2align 4")
    print(".Lsa_unorm_pairs:")
    pairs = sorted(((values[0] << 32) | values[1], cp)
                   for cp, (tag, values) in decompositions.items()
                   if not tag and len(values) == 2 and cp not in excluded)
    assert len({key for key, _ in pairs}) == len(pairs) == 941
    for key, cp in pairs:
        print(f"    .quad 0x{key:x}")
        print(f"    .long 0x{cp:x}, 0")
    print(".Lsa_unorm_pairs_end:")
    print("    .text")
    print("|}")


if __name__ == "__main__":
    generate(*(Path(path).read_text(encoding="utf-8") for path in sys.argv[1:]))
