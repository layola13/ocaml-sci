#!/usr/bin/env python3
"""Generate gate scenarios for batch7 (125549..145492).

Names extracted from non-template code in the interval
(declared/defined "X", exists_undef raw lists incl. dispatch)
plus the src 97616 enclosing-gate lists, plus tui/stub extras.
Variants: empty static/dynamic, enclosing-only (ssh_supported,
pins ecdsa_pfx disjunct), gate_http_server_v2-defined (enclosing
via deref, pfx off), all-extern static/dynamic, all-defined,
runtime, mixed subset, called-only (declared gates all off),
dynamic dispatch only, dlcodec+bcrypt defined arms, pg/mysql/fs
only, tui+stub.
"""
import pathlib, re

B = pathlib.Path(__file__).resolve().parent.parent
SRC = pathlib.Path.home() / "workspace/bear-ocaml/sart-wt/lib/emit_asm.ml"
lines = SRC.read_text(encoding="utf-8").split("\n")
START, END = 125549, 145492

names, seen = [], set()
def add(n):
    if n not in seen and re.fullmatch(r'(sa|sys)_[a-z0-9_]+', n):
        seen.add(n); names.append(n)

# enclosing gate lists (97616..97735)
enc = "\n".join(lines[97616 - 1:97735])
for raw in re.findall(r"exists_undef \{\|(.*?)\|\}", enc, re.S):
    for w in raw.split():
        add(w)

i = START
while i <= END:
    l = lines[i - 1]
    t = l.strip()
    if "{|" in l:
        for n in re.findall(r'\b(?:declared|defined|called)\s+"([^"]*)"', l):
            add(n)
        if "exists_undef" in l.split("{|", 1)[0]:
            j = i
            buf = l.split("{|", 1)[1]
            while "|}" not in buf:
                j += 1
                buf += "\n" + lines[j - 1]
            for w in buf.split("|}")[0].split():
                add(w)
            i = j + 1
            continue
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
    i += 1

# dlcodec names (Dlcodec_asm.names constant, dispatch arm)
for n in ["sa_dlcodec_open", "sa_dlcodec_feed", "sa_dlcodec_finish",
          "sa_dlcodec_error", "sa_dlcodec_close"]:
    add(n)

print(f"names={len(names)}")
(B / "scenarios").mkdir(exist_ok=True)
for old in (B / "scenarios").glob("*.txt"):
    old.unlink()

def write(name, header, sig_lines, call_names=()):
    out = header + sig_lines + [f"call {c}" for c in call_names]
    (B / "scenarios" / f"{name}.txt").write_text("\n".join(out) + "\n")
    print(name, len(sig_lines), "sigs", len(call_names), "calls")

def sigs(kind, ns):
    return [f"sig {n} {kind} 2 i64 0" for n in ns]

TUI = ["sa_std_tui_supported", "sa_std_tui_create", "sa_std_tui_destroy",
       "sa_std_tui_enter", "sa_std_tui_leave", "sa_std_tui_resize",
       "sa_std_tui_size", "sa_std_tui_clear", "sa_std_tui_invalidate",
       "sa_std_tui_set_cell", "sa_std_tui_write_text", "sa_std_tui_render",
       "sa_std_tui_flush", "sa_std_tui_feed", "sa_std_tui_poll_event",
       "sa_std_tui_set_cursor"]
STUB = ["sig unknown_extern_xyz extern 2 i64 0",
        "sig cross_unit_thing export_decl 2 i64 0",
        "sig foo-bar.baz extern 2 i64 0",
        "sig weird-name export_decl 2 i64 0"]

write("01_empty_static", ["link static", "mode whole", "env xmm15 0"], [])
write("02_empty_dynamic", ["link dynamic", "mode whole", "env xmm15 0"], [])
write("03_enclosing_only", ["link static", "mode whole", "env xmm15 0"],
      sigs("extern", ["sa_std_ssh_supported"]))
write("04_gate_http_server_v2_defined",
      ["link static", "mode whole", "env xmm15 0"],
      sigs("normal", ["sa_http_server_websocket_upgrade_v2"]))
write("05_all_extern_static", ["link static", "mode whole", "env xmm15 0"],
      sigs("extern", names) + sigs("extern", TUI) + STUB)
write("06_all_extern_dynamic", ["link dynamic", "mode whole", "env xmm15 0"],
      sigs("extern", names) + sigs("extern", TUI) + STUB)
write("07_all_defined_static", ["link static", "mode whole", "env xmm15 0"],
      sigs("normal", names) + sigs("normal", TUI))
write("08_all_normal_runtime", ["link static", "mode runtime", "env xmm15 0"],
      sigs("normal", names) + sigs("normal", TUI) + STUB)
subset = [n for k, n in enumerate(names) if k % 3 == 0]
dup_defined = [n for k, n in enumerate(names) if k % 15 == 0]
write("09_subset_mixed", ["link static", "mode whole", "env xmm15 0"],
      sigs("extern", subset) + sigs("normal", dup_defined))
write("10_called_only", ["link static", "mode whole", "env xmm15 0"],
      [], call_names=names)
write("11_dynamic_dispatch_only", ["link dynamic", "mode whole", "env xmm15 0"],
      sigs("extern", ["sa_keyring_get", "sa_dlcodec_open",
                      "sa_std_quic_supported", "sa_ts_available"]))
write("12_dlcodec_bcrypt_defined", ["link static", "mode whole", "env xmm15 0"],
      sigs("extern", ["sa_dlcodec_feed", "sa_bcrypt_verify",
                      "sa_keyring_available"])
      + sigs("normal", ["sa_bcrypt_hash", "sa_keyring_set",
                        "sa_keyring_get", "sa_keyring_remove"]))
pgmy = [n for n in names if n.startswith(("sa_pg_", "sa_mysql_"))]
write("13_pg_mysql_fs_only", ["link static", "mode whole", "env xmm15 0"],
      sigs("extern", pgmy + ["sa_fs_dir_entries_bulk"]))
write("14_tui_stub_static", ["link static", "mode whole", "env xmm15 0"],
      sigs("extern", TUI) + STUB
      + ["sig sa_std_tui_supported normal 2 i64 0"])
write("15_object_dynamic", ["link dynamic", "mode object", "env xmm15 0"],
      sigs("extern", subset) + sigs("extern", TUI[:4]) + STUB)
