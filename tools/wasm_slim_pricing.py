#!/usr/bin/env python3
"""Binary slimming pricing + trial shapes (unit 102, DM 67211).

Prices the full `sa` binary composition (sections, frametables,
per-module objects) and builds two trial slim shapes from the
existing _build objects -- check-only (Flattener+Referee) and
wasm (check + Emit_wasm) -- measuring size, startup and the big
compile cases, with byte-identical wasm output spot checks.

Key fact: ocamlopt links only referenced units from sci.cmxa, so
a slim shape is just another executable stanza over the same
library; no code split needed.

Usage: wasm_slim_pricing.py [reps] [corpus_root]
"""
import glob
import os
import statistics
import subprocess
import sys
import tempfile
import time

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
SA = os.path.join(ROOT, "_build/default/bin/main.exe")
REPS = int(sys.argv[1]) if len(sys.argv) > 1 else 15
CORPUS = sys.argv[2] if len(sys.argv) > 2 else os.path.expanduser(
    "~/workspace/sci-corpus")
ENV = dict(os.environ, SA_STD_PATH=os.path.join(CORPUS, "sa_std"))

MAIN_CHECK = """
let () =
  Gc.set { (Gc.get ()) with Gc.minor_heap_size = 1_048_576 };
  match Array.to_list Sys.argv with
  | _ :: "check" :: path :: _ ->
      let m = Flattener.parse_file path in
      ignore (Referee.verify m);
      Printf.printf "%s: OK\\n" path
  | _ -> print_endline "usage: slim check <file.sa>"
"""

MAIN_WASM = """
let () =
  Gc.set { (Gc.get ()) with Gc.minor_heap_size = 1_048_576 };
  match Array.to_list Sys.argv with
  | _ :: "check" :: path :: _ ->
      let m = Flattener.parse_file path in
      ignore (Referee.verify m);
      Printf.printf "%s: OK\\n" path
  | _ :: "build-wasm" :: path :: "-o" :: out :: _ ->
      let m = Flattener.parse_file path in
      ignore (Referee.verify m);
      let oc = open_out_bin out in
      output_string oc (Emit_wasm.emit_wasm m);
      close_out oc
  | _ -> print_endline "usage: slim check|build-wasm <file.sa> [-o out]"
"""


def build_slim(tmp, name, src):
    ml = os.path.join(tmp, name + ".ml")
    with open(ml, "w") as f:
        f.write(src)
    out = os.path.join(tmp, name)
    objs = os.path.join(ROOT, "_build/default/lib/.sci.objs")
    subprocess.run(
        ["ocamlopt", "-I", os.path.join(objs, "byte"),
         "-I", os.path.join(objs, "native"),
         "-I", os.path.join(ROOT, "_build/default/lib"),
         "-o", out, "unix.cmxa",
         os.path.join(ROOT, "_build/default/lib/sci.cmxa"), ml],
        check=True, capture_output=True)
    return out


def main():
    print(f"full sa: {os.path.getsize(SA)} bytes")
    out = subprocess.run(["size", "-A", SA], capture_output=True,
                         text=True).stdout
    secs = []
    for line in out.splitlines()[2:]:
        parts = line.split()
        if len(parts) >= 2 and parts[1].isdigit():
            secs.append((int(parts[1]), parts[0]))
    for size, name in sorted(secs, reverse=True)[:6]:
        print(f"  {name:<16} {size}")
    nm = subprocess.run(["nm", "-S", SA], capture_output=True,
                        text=True).stdout
    frame = {}
    for line in nm.splitlines():
        p = line.split()
        if len(p) >= 4 and p[3].endswith("__frametable"):
            frame[p[3]] = int(p[1], 16)
    print(f"  frametable total {sum(frame.values())}")
    for name, size in sorted(frame.items(), key=lambda kv: -kv[1])[:5]:
        print(f"    {name:<40} {size}")
    objs = glob.glob(os.path.join(
        ROOT, "_build/default/lib/.sci.objs/native/*.o"))
    for path in sorted(objs, key=os.path.getsize, reverse=True)[:6]:
        print(f"  {os.path.basename(path):<24} {os.path.getsize(path)}")

    with tempfile.TemporaryDirectory() as tmp:
        slim_check = build_slim(tmp, "sa_check", MAIN_CHECK)
        slim_wasm = build_slim(tmp, "sa_wasm", MAIN_WASM)
        bins = [("full", SA), ("slim_check", slim_check),
                ("slim_wasm", slim_wasm)]
        for name, path in bins:
            print(f"{name}: {os.path.getsize(path)} bytes")
        cases = [
            ("help", ["--help"]),
            ("hello_check", ["check", os.path.join(
                ROOT, "examples/num_checked.sa")]),
            ("si_check", ["check", os.path.join(
                ROOT, "examples/string_index.sa")]),
            ("963", ["check", os.path.join(
                CORPUS, "demos/js/963_stringbuf_mem_free/main.sa")]),
            ("si_build", ["build-wasm", os.path.join(
                ROOT, "examples/string_index.sa"),
                "-o", os.path.join(tmp, "si.wasm")]),
        ]
        res = {(b, c): [] for b, _ in bins for c, _ in cases}
        for _ in range(REPS):
            for bname, bpath in bins:
                for cname, args in cases:
                    if bname == "slim_check" and cname == "si_build":
                        continue
                    t0 = time.perf_counter()
                    subprocess.run([bpath] + args,
                                   stdout=subprocess.DEVNULL,
                                   stderr=subprocess.DEVNULL, env=ENV)
                    res[(bname, cname)].append(
                        (time.perf_counter() - t0) * 1e3)
        for bname, _ in bins:
            print(bname, {
                c: (round(statistics.median(res[(bname, c)]), 1)
                    if res[(bname, c)] else None) for c, _ in cases})
        diff = n = 0
        for p in sorted(glob.glob(os.path.join(ROOT, "examples/*.sa")))[::6]:
            a = os.path.join(tmp, "a.wasm")
            b = os.path.join(tmp, "b.wasm")
            subprocess.run([SA, "build-wasm", p, "-o", a], env=ENV,
                           capture_output=True)
            subprocess.run([slim_wasm, "build-wasm", p, "-o", b],
                           env=ENV, capture_output=True)
            n += 1
            if open(a, "rb").read() != open(b, "rb").read():
                diff += 1
                print("DIFF", p)
        print(f"slim wasm byte diffs: {diff} / {n}")


if __name__ == "__main__":
    main()
