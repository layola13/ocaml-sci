#!/usr/bin/env python3
"""Generate gate scenarios for batch5 (79497..97615).

Names are extracted only from non-template code in the interval:
declared/defined/called "X", exists_* raw word lists, List.exists
lists, and List.iter tables (string/tuple/tuple_raw). Variants
cover empty, all-extern (declared && !defined gates fire),
dynamic (not-dynamic branches), all-defined
(declared-only + any-gates fire, undef gates suppressed), runtime
(defined() false), a mixed subset with duplicate defined sigs, and
called-only (exists_names mlkem gate via called set)."""
import pathlib, re

B = pathlib.Path(__file__).resolve().parent.parent
SRC = pathlib.Path.home() / "workspace/bear-ocaml/sart-wt/lib/emit_asm.ml"
lines = SRC.read_text(encoding="utf-8").split("\n")
START, END = 79497, 97615

names, seen = [], set()
def add(n):
    if n not in seen and re.fullmatch(r'(sa|sys)_[a-z0-9_]+', n):
        seen.add(n); names.append(n)

i = START
while i <= END:
    l = lines[i - 1]
    t = l.strip()
    if t.startswith("e {|") or (t.startswith("if ") and "then begin e {|" in t):
        for n in re.findall(r'\b(?:declared|defined|called)\s+"([^"]*)"', l):
            add(n)
        # skip template span
        j = i
        if "|}" not in l.split("{|", 1)[1]:
            j += 1
            while "|}" not in lines[j - 1]:
                j += 1
        i = j + 1
        continue
    for n in re.findall(r'\b(?:declared|defined|called)\s+"([^"]*)"', l):
        add(n)
    if "exists_" in l and "{|" in l:
        # raw word list, possibly multi-line
        j = i
        buf = l.split("{|", 1)[1]
        while "|}" not in buf:
            j += 1
            buf += "\n" + lines[j - 1]
        for w in buf.split("|}")[0].split():
            add(w)
        i = j + 1
        continue
    if "(tuple_raw_" in l:
        j = i
        buf = l.split("{|", 1)[1]
        while "|}" not in buf:
            j += 1
            buf += "\n" + lines[j - 1]
        for row in buf.split("|}")[0].split("\n"):
            f = row.split()
            if f:
                add(f[0])
        i = j + 1
        continue
    # List.iter / List.exists table string literals (code lines only;
    # e ".." asm lines excluded by the e-prefix check)
    if not t.startswith('e ') and not t.startswith('e('):
        for n in re.findall(r'"(sa_[a-z0-9_]+)"', l):
            # only table/list contexts: line starts with [ or (" or "
            if t.startswith(("[", '("', '"')) or "; \"" in l or '["' in l:
                add(n)
    i += 1

print(f"names={len(names)}")
(B / "scenarios").mkdir(exist_ok=True)

def write(name, header, sig_lines, call_names=()):
    out = header + sig_lines + [f"call {c}" for c in call_names]
    (B / "scenarios" / f"{name}.txt").write_text("\n".join(out) + "\n")
    print(name, len(sig_lines), "sigs", len(call_names), "calls")

def sigs(kind, ns):
    return [f"sig {n} {kind} 2 i64 0" for n in ns]

write("01_empty", ["link static", "mode whole", "env xmm15 0"], [])
write("02_all_extern_static", ["link static", "mode whole", "env xmm15 0"],
      sigs("extern", names))
write("03_all_extern_dynamic", ["link dynamic", "mode whole", "env xmm15 0"],
      sigs("extern", names))
write("04_all_defined_static", ["link static", "mode whole", "env xmm15 0"],
      sigs("normal", names))
write("05_all_normal_runtime", ["link static", "mode runtime", "env xmm15 0"],
      sigs("normal", names))
subset = [n for k, n in enumerate(names) if k % 3 == 0]
dup_defined = [n for k, n in enumerate(names) if k % 15 == 0]
write("06_subset_mixed", ["link static", "mode whole", "env xmm15 0"],
      sigs("extern", subset) + sigs("normal", dup_defined))
write("07_called_only", ["link static", "mode whole", "env xmm15 0"],
      [], call_names=names)
# gate-only triggers: prefix names not otherwise declared in interval
write("08_gate_prefixes_only", ["link static", "mode whole", "env xmm15 0"],
      sigs("extern", ["sa_http_server_websocket_upgrade_v2",
                      "sa_http_server_zzz_v2"]))
# mlkem gate isolation: exists_names names extern + called variant
write("09_mlkem_only", ["link static", "mode whole", "env xmm15 0"],
      sigs("extern", ["sa_mlkem768_keygen", "sa_mlkem768_encaps",
                      "sa_mlkem768_decaps"]))
write("10_all_defined_dynamic", ["link dynamic", "mode whole", "env xmm15 0"],
      sigs("normal", names))
