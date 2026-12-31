#!/usr/bin/env python3
"""Generate gate scenarios for batch6 (105328..125548).

Names extracted only from non-template code in the interval:
declared/defined "X" and exists_undef raw word lists (dtls/
tls_server, tls_shaped, http2, netx gates + ssh_auth_keyfile).
Variants: empty + called-only (gate_http_mega off, segment must
be empty), mega-only static/dynamic (unconditional templates +
if-not-dynamic arms, sub-gates off), all-extern static/dynamic
(every sub-gate fires, hpack tables emitted), all-defined
(undef gates suppressed), runtime (defined() false), mixed
subset with duplicate defined sigs, one-name-per-subgate.
"""
import pathlib, re

B = pathlib.Path(__file__).resolve().parent.parent
SRC = pathlib.Path.home() / "workspace/bear-ocaml/sart-wt/lib/emit_asm.ml"
lines = SRC.read_text(encoding="utf-8").split("\n")
START, END = 105328, 125548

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
write("02_mega_only_static", ["link static", "mode whole", "env xmm15 0"],
      sigs("extern", ["sa_http_zzz_unknown"]))
write("03_mega_only_dynamic", ["link dynamic", "mode whole", "env xmm15 0"],
      sigs("extern", ["sa_http_zzz_unknown"]))
write("04_all_extern_static", ["link static", "mode whole", "env xmm15 0"],
      sigs("extern", names))
write("05_all_extern_dynamic", ["link dynamic", "mode whole", "env xmm15 0"],
      sigs("extern", names))
write("06_all_defined_static", ["link static", "mode whole", "env xmm15 0"],
      sigs("normal", names))
write("07_all_normal_runtime", ["link static", "mode runtime", "env xmm15 0"],
      sigs("normal", names))
subset = [n for k, n in enumerate(names) if k % 3 == 0]
dup_defined = [n for k, n in enumerate(names) if k % 15 == 0]
write("08_subset_mixed", ["link static", "mode whole", "env xmm15 0"],
      sigs("extern", subset) + sigs("normal", dup_defined))
write("09_called_only", ["link static", "mode whole", "env xmm15 0"],
      [], call_names=names)
write("10_one_per_subgate", ["link static", "mode whole", "env xmm15 0"],
      sigs("extern", ["sa_std_dtls_server_accept",
                      "sa_std_tls_shaped_connect",
                      "sa_std_ssh_auth_keyfile",
                      "sa_std_http2_client_request",
                      "sa_netx_init"]))
write("11_enclosing_only", ["link static", "mode whole", "env xmm15 0"],
      sigs("extern", ["sa_std_ssh_supported"]))
write("12_enclosing_defined_mega", ["link static", "mode whole", "env xmm15 0"],
      sigs("normal", ["sa_std_tls_client_close"])
      + sigs("extern", ["sa_http_zzz_unknown"]))
write("13_gate_http_server_v2_defined",
      ["link static", "mode whole", "env xmm15 0"],
      sigs("normal", ["sa_http_server_websocket_upgrade_v2"]))
