#!/usr/bin/env python3
"""sart round7 thread3 gate: interp extern fs/io/env/proc families
vs OCaml oracle (sart-wt read-only; oracle exe reused from
/tmp/sart-r4t6-ocaml). Self-written samples print status codes and
contents; byte-compare stdout+stderr+rc after normalizing only
host-varying values (cwd path, exe path, metadata-json ino/dev and
created/accessed/changed timestamps). Each binary runs in its own
fresh cwd with identical fixture; resulting work/ trees compared
for mutating samples."""
import os, pathlib, re, shutil, stat, subprocess, sys

B = pathlib.Path(__file__).parent
OC = "/tmp/sart-r4t6-ocaml/_build/default/bin/main.exe"
SA = str(B / "bin/sa")
S = B / "samples"
BASE_ENV = {
    "PATH": "/usr/bin:/bin",
    "HOME": "/home/fixture-home",
    "TMPDIR": "/tmp/sart-r7-tmp",
    "SART_T8": "envval",
    "XDG_DATA_HOME": "/xdg/data",
    "XDG_CONFIG_HOME": "/xdg/config",
    "XDG_STATE_HOME": "/xdg/state",
    "XDG_CACHE_HOME": "/xdg/cache",
    "XDG_DATA_DIRS": "/xdg/d1:/xdg/d2",
    "XDG_CONFIG_DIRS": "/xdg/c1",
}
fails = []
count = 0

def check(name, cond, detail=""):
    global count
    count += 1
    print(("PASS " if cond else "FAIL ") + name +
          (f" {detail}" if detail else ""))
    if not cond:
        fails.append(name)

def fixture(cwd):
    (cwd / "work").mkdir(parents=True)
    fx = cwd / "fixture"
    fx.mkdir()
    a = fx / "a.txt"
    a.write_bytes(b"alpha\n")
    os.utime(a, ns=(1700000000123456000, 1700000000123456000))
    (fx / "b.txt").write_bytes(b"beta\n")
    (fx / "sub").mkdir()
    os.symlink("a.txt", fx / "link.txt")

def tree(cwd):
    out = []
    for p in sorted((cwd / "work").rglob("*")):
        rel = str(p.relative_to(cwd))
        st = p.lstat()
        kind = stat.S_IFMT(st.st_mode)
        data = p.read_bytes() if stat.S_ISREG(st.st_mode) else b""
        out.append((rel, kind, stat.S_IMODE(st.st_mode), data))
    return out

def norm(data, cwd, exe):
    data = data.replace(str(cwd).encode(), b"<cwd>")
    data = data.replace(exe.encode(), b"<exe>")
    for field in (b"createdAtMs", b"accessedAtMs", b"changedAtMs",
                  b"dev", b"ino"):
        data = re.sub(rb'"' + field + rb'":-?\d+',
                      b'"' + field + rb'":0', data)
    return data

def run_one(exe, args, cwd, env, stdin):
    return subprocess.run([exe] + args, cwd=cwd, env=env,
                          input=stdin, capture_output=True,
                          timeout=60)

def diff_case(name, sample, stdin=b"", env_extra=None,
              compare_tree=False, args=()):
    results = []
    for tag, exe in (("a", SA), ("b", OC)):
        cwd = B / "diff" / f"run-{name}-{tag}"
        if cwd.exists():
            shutil.rmtree(cwd)
        cwd.mkdir(parents=True)
        fixture(cwd)
        env = dict(BASE_ENV)
        for k, v in (env_extra or {}).items():
            env[k] = v.replace("<cwd>", str(cwd))
        p = run_one(exe, ["run", str(S / sample)] + list(args),
                    cwd, env, stdin)
        results.append((norm(p.stdout, cwd, exe),
                        norm(p.stderr, cwd, exe),
                        p.returncode,
                        tree(cwd) if compare_tree else None))
    ok = results[0] == results[1]
    detail = f"rc={results[0][2]} out={results[0][0]!r}"
    if not ok:
        detail = (f"sa rc={results[0][2]} out={results[0][0]!r} "
                  f"err={results[0][1]!r} tree={results[0][3]!r} | "
                  f"oc rc={results[1][2]} out={results[1][0]!r} "
                  f"err={results[1][1]!r} tree={results[1][3]!r}")
    check(name, ok, detail)

def diff_plain(name, args, stdin=b""):
    a = subprocess.run([SA] + args, env=BASE_ENV, input=stdin,
                       capture_output=True, timeout=60)
    b = subprocess.run([OC] + args, env=BASE_ENV, input=stdin,
                       capture_output=True, timeout=60)
    ok = (a.returncode == b.returncode and a.stdout == b.stdout
          and a.stderr == b.stderr)
    check(name, ok,
          f"rc={a.returncode} out={a.stdout!r}" if ok else
          f"sa rc={a.returncode} out={a.stdout!r} err={a.stderr!r} | "
          f"oc rc={b.returncode} out={b.stdout!r} err={b.stderr!r}")

def main():
    assert pathlib.Path(OC).exists(), "oracle exe missing"
    for f in ["fs_basic", "fs_file", "fs_dir", "env_io", "proc",
              "proc_abort", "fallible_err", "unix", "errors"]:
        diff_plain(f"check {f}", ["check", str(S / f"{f}.sa")])
    diff_case("fs_basic", "fs_basic.sa", compare_tree=True)
    diff_case("fs_basic_root", "fs_basic.sa",
              env_extra={"SA_FS_ROOT": "<cwd>"},
              compare_tree=True)
    diff_case("fs_file", "fs_file.sa", compare_tree=True)
    diff_case("fs_dir", "fs_dir.sa")
    diff_case("env_io", "env_io.sa",
              stdin=b"hello world\nsecond line\nrest")
    diff_case("proc", "proc.sa")
    diff_case("proc_abort", "proc_abort.sa")
    diff_case("fallible_err", "fallible_err.sa")
    diff_case("unix", "unix.sa", compare_tree=True)
    diff_case("errors", "errors.sa")
    diff_case("errors_root", "errors.sa",
              env_extra={"SA_FS_ROOT": "<cwd>/work"})
    # round6 regression subset
    for f in ["hello", "fib", "args8", "unit", "vt", "mem", "ops",
              "fallible", "vtable2", "envbuf", "misc", "panic",
              "divzero", "unknown_extern", "exit", "nomain",
              "deep"]:
        diff_plain(f"run {f}", ["run", str(S / f"{f}.sa")])
    diff_plain("run argv", ["run", str(S / "argv.sa"), "x", "y"])
    diff_plain("test tests", ["test", str(S / "tests.sa")])
    diff_plain("test list", ["test", "--list",
                             str(S / "tests2.sa")])
    diff_plain("version", ["version"])
    # negative control: gate comparison must distinguish outputs
    a = subprocess.run([SA, "run", str(S / "hello.sa")],
                       env=BASE_ENV, capture_output=True)
    b = subprocess.run([OC, "run", str(S / "fib.sa")],
                       env=BASE_ENV, capture_output=True)
    check("negative control distinguishes",
          a.stdout != b.stdout,
          f"hello={a.stdout!r} fib={b.stdout!r}")
    print(f"{count - len(fails)}/{count} PASS"
          + (f" fails={fails}" if fails else ""))
    return 1 if fails else 0

if __name__ == "__main__":
    sys.exit(main())
