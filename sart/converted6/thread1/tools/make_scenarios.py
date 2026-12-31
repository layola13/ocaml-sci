#!/usr/bin/env python3
"""Generate gate scenarios for the mega-gate gap 97616..105327.

Names extracted only from non-template code in the interval:
the four exists_undef raw lists (outer x2, dtls, inner) plus
declared "sa_std_tls_shaped_*" names. Variants pin every gate
layer: empty / called-only (gate_http_mega off), mega-only
(outer off), one-name (outer+inner, dtls stub; inner list is an
outer superset so outer-on implies inner-on), dtls-only
(helper emitted), inner name (shaped declared off),
shaped-declared, gate_http_server_v2 defined (any-gate fires
despite defined), defined suppression, all-extern static/dynamic
(everything incl. helper + shaped + not-dynamic arms),
all-defined (v2 any-gate still opens outer+inner, dtls stub),
runtime (defined() false), mixed subset with duplicate defined.
"""
import pathlib, re

B = pathlib.Path(__file__).resolve().parent.parent
SRC = pathlib.Path.home() / "workspace/bear-ocaml/sart-wt/lib/emit_asm.ml"
lines = SRC.read_text(encoding="utf-8").split("\n")
START, END = 97616, 105327
text = "\n".join(lines[START - 1:END])

lists = re.findall(r"exists_undef \{\|(.*?)\|\}", text, re.S)
assert len(lists) == 4, len(lists)
outer = lists[0].split() + lists[1].split()
dtls = lists[2].split()
inner = lists[3].split()
declared_names = re.findall(r'\bdeclared "([^"]*)"', text)
print(f"outer={len(outer)} dtls={dtls} inner={len(inner)} "
      f"declared={declared_names}")
# Inner list is a superset of outer (plus wrap fragments
# sa_http_server/_v2/sa_http_server_websocket), and both gates
# share the !gate_http_server_v2 disjunct: outer-on implies
# inner-on, so no outer-only scenario exists.
assert set(outer) <= set(inner), set(outer) - set(inner)
assert "sa_std_dtls_server_accept" in outer
assert "sa_std_tls_client_close" in inner
assert "sa_http_server_websocket_upgrade_v2" in outer

names, seen = [], set()
for n in outer + dtls + inner + declared_names:
    if n not in seen:
        seen.add(n); names.append(n)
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
write("10_one_name_static", ["link static", "mode whole", "env xmm15 0"],
      sigs("extern", ["sa_netx_init"]))
write("11_dtls_only_static", ["link static", "mode whole", "env xmm15 0"],
      sigs("extern", ["sa_std_dtls_server_accept"]))
write("12_inner_only_static", ["link static", "mode whole", "env xmm15 0"],
      sigs("extern", ["sa_std_tls_client_close"]))
write("13_shaped_declared_defined",
      ["link static", "mode whole", "env xmm15 0"],
      sigs("normal", ["sa_std_tls_shaped_connect"])
      + sigs("extern", ["sa_std_tls_client_close"]))
write("14_gate_http_server_v2_defined",
      ["link static", "mode whole", "env xmm15 0"],
      sigs("normal", ["sa_http_server_websocket_upgrade_v2"]))
write("15_outer_defined_mega", ["link static", "mode whole", "env xmm15 0"],
      sigs("normal", ["sa_std_tls_client_close"])
      + sigs("extern", ["sa_http_zzz_unknown"]))
write("16_one_name_dynamic", ["link dynamic", "mode whole", "env xmm15 0"],
      sigs("extern", ["sa_netx_init"]))
