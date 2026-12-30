#!/usr/bin/env python3
"""Rattle project manifest regressions for `sla build`.

Covers: rattle.toml sectioned form ([package]/[[bin]]),
[dependencies] path deps joining as a unit, native
config.toml unchanged, manifest-less src/main.rt project,
and BUILD.bazel rattle_binary (bob's actual shape).
Each project must build and run with exit 42.
"""
import pathlib
import subprocess
import tempfile

ROOT = pathlib.Path(__file__).resolve().parents[1]
BIN = ROOT / "_build/default/bin/main.exe"


def write(root, rel, text):
    p = root / rel
    p.parent.mkdir(parents=True, exist_ok=True)
    p.write_text(text)


def check(name, proj, out):
    r = subprocess.run(
        [str(BIN), "build", str(proj), "-o", str(out), "--quiet"],
        capture_output=True, text=True, timeout=120)
    assert r.returncode == 0, f"{name}: build rc={r.returncode} {r.stderr}"
    r = subprocess.run([str(out)], capture_output=True, timeout=30)
    assert r.returncode == 42, f"{name}: run rc={r.returncode}"
    print(f"ok {name}")


def main():
    with tempfile.TemporaryDirectory() as td:
        base = pathlib.Path(td)
        # rattle.toml [[bin]] + mod resolution
        write(base, "probe/rattle.toml",
              '[package]\nname = "probe"\nversion = "0.1.0"\n\n'
              '[[bin]]\nname = "probe"\npath = "src/main.rt"\n')
        write(base, "probe/src/main.rt",
              "mod util;\nfn main() -> i32 { util::answer() }\n")
        write(base, "probe/src/util.rt",
              "pub fn answer() -> i32 { 42 }\n")
        check("rattle-toml-bin", base / "probe", base / "probe-out")
        check("rattle-toml-manifest-arg",
              base / "probe/rattle.toml", base / "probe-out2")
        # [dependencies] path dep joins as a unit
        write(base, "deplib/rattle.toml",
              '[package]\nname = "deplib"\n[lib]\npath = "src/lib.rt"\n')
        write(base, "deplib/src/lib.rt",
              "pub fn answer() -> i32 { 42 }\n")
        write(base, "app/rattle.toml",
              '[package]\nname = "app"\n[[bin]]\nname = "app"\n'
              'path = "src/main.rt"\n[dependencies]\n'
              'deplib = { path = "../deplib" }\n')
        write(base, "app/src/main.rt", "fn main() -> i32 { 42 }\n")
        check("rattle-toml-path-dep", base / "app", base / "app-out")
        # native config.toml unchanged
        write(base, "native/config.toml",
              'name = "native"\nentry = "src/main.sla"\n')
        write(base, "native/src/main.sla", "fn main() -> i32 { 42 }\n")
        check("native-config-toml", base / "native", base / "native-out")
        # manifest-less src/main.rt project
        write(base, "plain/src/main.rt", "fn main() -> i32 { 42 }\n")
        check("plain-main-rt", base / "plain", base / "plain-out")
        # BUILD.bazel rattle_binary (bob shape)
        write(base, "bazelproj/BUILD.bazel",
              'load("@rattle//bazel:rules.bzl", "rattle_binary")\n'
              'stripped_binary(name = "bazelproj", '
              'binary = ":bazelproj_with_symbols")\n'
              'rattle_binary(\n    name = "bazelproj_with_symbols",\n'
              '    srcs = glob(["src/**/*.rt"]),\n'
              '    deps = ["@rattle//library/std"],\n)\n')
        write(base, "bazelproj/src/main.rt",
              "fn main() -> i32 { 42 }\n")
        check("build-bazel-rattle-binary",
              base / "bazelproj", base / "bazel-out")
    print("rattle toml regressions: 6/6")


if __name__ == "__main__":
    main()
