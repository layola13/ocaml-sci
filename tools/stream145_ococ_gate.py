#!/usr/bin/env python3
"""stream145 (relay 105207): sa_std runtime provider chunk, ococ194 --version.

Streaming stays shadow/env-gated; this tool only verifies.
Subcommands (all resumable, readings as JSON lines under --work):
  emit      SA_EMIT_C_STREAM131=1 build-c over the units dir
  default   default-path contrast (whole .sa cap, units dir)
  compile   cc -std=c99 -O0 -c every link_order file, batched
  symbols   nm defined/undefined reconciliation over all .o
  link      cc all .o -lm -lpthread -ldl
  run       --version / --help smoke, verbatim capture
  synthetic provider / no-provider foreign multi-chunk probe
"""
import argparse, concurrent.futures, json, os, resource
import shutil, subprocess, sys, time

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
SA = os.path.join(ROOT, "_build/default/bin/main.exe")
UNITS = os.path.expanduser(
    "~/workspace/komodo-c-chain-20261228/out/ococ194-lset.units")
WHOLE = os.path.expanduser(
    "~/workspace/komodo-c-chain-20261228/out/ococ194-lset.sa")
EXTERNS = os.path.expanduser(
    "~/workspace/komodo-c-chain-20261228/out/"
    "ococ-extern-names-lset.txt")


def clean_env(extra=None):
    e = dict(os.environ)
    for k in list(e):
        if k.startswith("SA_EMIT_C"):
            e.pop(k)
    if extra:
        e.update(extra)
    return e


def timed(argv, env=None, timeout=570, cwd=None):
    t0 = time.time()
    try:
        p = subprocess.run(argv, capture_output=True, env=env,
                           stdin=subprocess.DEVNULL,
                           timeout=timeout, cwd=cwd)
        rc, out, err = p.returncode, p.stdout, p.stderr
    except subprocess.TimeoutExpired as ex:
        rc, out, err = None, ex.stdout or b"", ex.stderr or b""
    wall = time.time() - t0
    rss = resource.getrusage(resource.RUSAGE_CHILDREN).ru_maxrss
    return dict(rc=rc, wall_s=round(wall, 2),
                child_ru_maxrss_kb=rss,
                stdout=out.decode("utf-8", "replace"),
                stderr=err.decode("utf-8", "replace"))


def dump(work, name, obj):
    os.makedirs(work, exist_ok=True)
    with open(os.path.join(work, name), "w", encoding="utf-8") as f:
        json.dump(obj, f, ensure_ascii=False, indent=1)
        f.write("\n")
    print(json.dumps(obj, ensure_ascii=False)[:2000], flush=True)


def out_dir(work):
    return os.path.join(work, "out")


def link_order(work):
    p = os.path.join(out_dir(work), "stream131_link_order.txt")
    return [ln.strip() for ln in open(p, encoding="utf-8")
            if ln.strip()]


def cmd_emit(a):
    od = out_dir(a.work)
    if os.path.isdir(od) and not a.force:
        # report from existing products; wall/rss unknown here
        r = dict(rc=0, wall_s=None, child_ru_maxrss_kb=None,
                 stdout_len=None, stderr_tail=None,
                 report_only=True)
    else:
        shutil.rmtree(od, ignore_errors=True)
        r = timed([SA, "build-c", a.units, "-o", od],
                  env=clean_env({"SA_EMIT_C_STREAM131": "1"}))
        r["stdout_len"] = len(r.pop("stdout"))
        r["stderr_tail"] = r.pop("stderr")[-500:]
    if r["rc"] == 0:
        files = sorted(os.listdir(od))
        r["files"] = len(files)
        r["c_files"] = sum(1 for f in files if f.endswith(".c"))
        r["total_bytes"] = sum(
            os.path.getsize(os.path.join(od, f)) for f in files)
        man = json.load(open(os.path.join(
            od, "stream131_manifest.json"), encoding="utf-8"))
        r["manifest"] = {k: man.get(k) for k in man
                         if k not in ("chunk_list", "link_order",
                                      "hooks")}
        r["manifest_chunks"] = man.get("chunks")
        r["manifest_hooks"] = len(man.get("hooks", []))
        lo = link_order(a.work)
        r["link_order"] = len(lo)
        r["link_order_missing"] = [
            f for f in lo
            if not os.path.isfile(os.path.join(od, f))]
    dump(a.work, "emit.json", r)
    return 0 if r["rc"] == 0 else 1


def cmd_default(a):
    res = {}
    r = timed([SA, "build-c", a.whole, "-o",
               os.path.join(a.work, "default-whole.c")],
              env=clean_env(), timeout=120)
    r["stdout_len"] = len(r.pop("stdout"))
    res["whole_sa"] = r
    r = timed([SA, "build-c", a.units, "-o",
               os.path.join(a.work, "default-units.c")],
              env=clean_env(), timeout=120)
    r["stdout_len"] = len(r.pop("stdout"))
    res["units_dir"] = r
    dump(a.work, "default.json", res)
    return 0


def obj_path(work, cfile):
    return os.path.join(work, "obj",
                        cfile[:-2].replace("/", "_") + ".o")


def cmd_compile(a):
    od = out_dir(a.work)
    os.makedirs(os.path.join(a.work, "obj"), exist_ok=True)
    rec_path = os.path.join(a.work, "compile.jsonl")
    done = {}
    if os.path.exists(rec_path):
        for ln in open(rec_path, encoding="utf-8"):
            if ln.strip():
                d = json.loads(ln)
                done[d["file"]] = d
    lo = link_order(a.work)
    pending = []
    for f in lo:
        d = done.get(f)
        if d and d["rc"] == 0 and os.path.isfile(obj_path(a.work, f)):
            continue
        if d and d["rc"] != 0 and not a.retry_failed:
            continue
        pending.append(f)
    print(f"compile: link_order={len(lo)} pending={len(pending)} "
          f"jobs={a.jobs} budget_s={a.budget}", flush=True)
    t0 = time.time()
    batch = pending[:a.limit] if a.limit else pending

    def one(f):
        op = obj_path(a.work, f)
        t = time.time()
        try:
            p = subprocess.run(
                ["cc", "-std=c99", "-O0", "-c",
                 os.path.join(od, f), "-o", op],
                capture_output=True, stdin=subprocess.DEVNULL,
                timeout=540)
            rc, err = p.returncode, p.stderr
        except subprocess.TimeoutExpired as ex:
            rc, err = None, ex.stderr or b""
        return dict(file=f, rc=rc,
                    wall_s=round(time.time() - t, 2),
                    c_bytes=os.path.getsize(os.path.join(od, f)),
                    o_bytes=(os.path.getsize(op)
                             if rc == 0 and os.path.exists(op)
                             else None),
                    stderr_tail=err.decode(
                        "utf-8", "replace")[-800:])

    n_ok = n_fail = 0
    with open(rec_path, "a", encoding="utf-8") as rec:
        with concurrent.futures.ThreadPoolExecutor(
                max_workers=a.jobs) as ex:
            futs = {ex.submit(one, f): f for f in batch}
            for fut in concurrent.futures.as_completed(futs):
                if fut.cancelled():
                    continue
                d = fut.result()
                rec.write(json.dumps(d, ensure_ascii=False) + "\n")
                rec.flush()
                if d["rc"] == 0:
                    n_ok += 1
                else:
                    n_fail += 1
                    print("FAIL", d["file"], d["rc"],
                          d["stderr_tail"][-300:], flush=True)
                if (n_ok + n_fail) % 50 == 0:
                    print(f"  {n_ok + n_fail}/{len(batch)} ok={n_ok} "
                          f"fail={n_fail} elapsed="
                          f"{round(time.time() - t0, 1)}s",
                          flush=True)
                if time.time() - t0 > a.budget:
                    print("budget reached; rerun to continue "
                          "(in-flight finish first)", flush=True)
                    for fu in futs:
                        fu.cancel()
    # final tally from records + disk
    done = {}
    for ln in open(rec_path, encoding="utf-8"):
        if ln.strip():
            d = json.loads(ln)
            done[d["file"]] = d
    ok = [f for f in lo if done.get(f, {}).get("rc") == 0
          and os.path.isfile(obj_path(a.work, f))]
    fail = [f for f in lo if f in done and done[f]["rc"] != 0]
    todo = [f for f in lo if f not in done]
    s = dict(link_order=len(lo), ok=len(ok), fail=fail,
             todo=len(todo),
             o_total_bytes=sum(os.path.getsize(obj_path(a.work, f))
                               for f in ok),
             batch_ok=n_ok, batch_fail=n_fail,
             batch_wall_s=round(time.time() - t0, 1))
    dump(a.work, "compile-summary.json", s)
    return 0 if not fail and not todo else 1


def cmd_symbols(a):
    lo = link_order(a.work)
    objs = [obj_path(a.work, f) for f in lo]
    missing = [o for o in objs if not os.path.isfile(o)]
    if missing:
        print(f"symbols: {len(missing)} .o missing", flush=True)
        return 1
    defined, undef, weak_def = {}, {}, {}
    for i in range(0, len(objs), 100):
        p = subprocess.run(["nm", "-A"] + objs[i:i + 100],
                           capture_output=True, text=True,
                           stdin=subprocess.DEVNULL, timeout=540)
        for ln in p.stdout.splitlines():
            # path: [addr] type name   |   path: U name
            # (nm -A: no space after colon on defined)
            if ".o:" not in ln:
                continue
            path, rest = ln.split(".o:", 1)
            path += ".o"
            parts = rest.split()
            if len(parts) == 2 and parts[0] == "U":
                undef.setdefault(parts[1], []).append(
                    os.path.basename(path))
            elif len(parts) == 3:
                typ, name = parts[1], parts[2]
                if typ in "TtDdBbRrCcSsGg":
                    defined.setdefault(name, []).append(
                        os.path.basename(path))
                elif typ in "WwVv":
                    weak_def.setdefault(name, []).append(
                        os.path.basename(path))
    unsat = sorted(set(undef) - set(defined) - set(weak_def))
    dup_strong = {k: v for k, v in defined.items() if len(v) > 1}
    externs = []
    if os.path.exists(a.externs):
        externs = [ln.strip() for ln in
                   open(a.externs, encoding="utf-8") if ln.strip()]
    def classify(name):
        if name in defined:
            return "strong_def"
        if name in weak_def:
            return "weak_def"
        if name in undef:
            return "undefined_only"
        return "absent"
    ext_cls = {}
    for e in externs:
        ext_cls.setdefault(classify(e), []).append(e)
        # sa_-prefixed twin shape
        ext_cls.setdefault("twin_" + classify("sa_" + e),
                           []).append(e)
    r = dict(objs=len(objs), defined=len(defined),
             weak_defined=len(weak_def), undefined=len(undef),
             unsatisfied=unsat,
             unsatisfied_refs={k: sorted(set(undef[k]))[:5]
                               for k in unsat},
             dup_strong_count=len(dup_strong),
             dup_strong_sample=dict(list(
                 sorted(dup_strong.items()))[:20]),
             externs_total=len(externs),
             extern_class={k: len(v) for k, v in
                           sorted(ext_cls.items())},
             extern_undefined_only=ext_cls.get(
                 "undefined_only", []),
             extern_absent=ext_cls.get("absent", []),
             main_defined=classify("main"))
    dump(a.work, "symbols.json", r)
    return 0


def cmd_link(a):
    lo = link_order(a.work)
    objs = [obj_path(a.work, f) for f in lo]
    if a.drop:
        objs = [o for o in objs
                if os.path.basename(o) != a.drop]
    out = os.path.join(a.work, a.out)
    r = timed(["cc"] + objs + ["-o", out,
                               "-lm", "-lpthread", "-ldl"])
    r["stdout_len"] = len(r.pop("stdout"))
    r["stderr_tail"] = r.pop("stderr")[-4000:]
    r["objs"] = len(objs)
    r["dropped"] = a.drop
    if r["rc"] == 0 and os.path.exists(out):
        r["bin_bytes"] = os.path.getsize(out)
    dump(a.work, "link.json" if not a.drop else "link-drop.json", r)
    return 0 if r["rc"] == 0 else 1


def cmd_run(a):
    binp = os.path.join(a.work, "ococ194.bin")
    res = {}
    for tag, args in [("version", ["--version"]),
                      ("help", ["--help"])]:
        r = timed([binp] + args, timeout=30, cwd=a.work)
        res[tag] = r
        with open(os.path.join(a.work, f"run-{tag}.txt"), "w",
                  encoding="utf-8") as f:
            f.write(f"rc={r['rc']} wall={r['wall_s']}\n"
                    f"--- stdout ---\n{r['stdout']}"
                    f"--- stderr ---\n{r['stderr']}")
    dump(a.work, "run.json", res)
    return 0


RT_DEF = ("@export rt_add(a: i64, b: i64) -> i64:\nL_ENTRY:\n"
          "    s = add a, b\n    !a\n    !b\n    return s\n")
MAIN_CHK = ("@export rt_add(a: i64, b: i64) -> i64\n"
            "@main() -> i32:\nL_ENTRY:\n"
            "    r = call @rt_add(1, 2)\n    ok = eq r, 3\n"
            "    !r\n    br ok -> L_Y, L_N\n"
            "L_Y:\n    !ok\n    return 0\n"
            "L_N:\n    !ok\n    return 1\n")
OTHER = ("@export other_go(x: i64) -> i64:\nL_ENTRY:\n"
         "    return x\n")
# stream144 defect shape: vtable const slot referencing a
# foreign (colon-less @export) function defined in another
# chunk; slot must name sa_<name>, not the bare name.
VT_MAIN = ("@export rt_add(a: i64, b: i64) -> i64\n"
           "@const VT_RT = vtable { call = @rt_add }\n"
           "@main() -> i32:\nL_ENTRY:\n"
           "    vt = &VT_RT\n    fn = load vt+0 as ptr\n"
           "    r = call @rt_add(1, 2)\n    ok = eq r, 3\n"
           "    !r\n    !fn\n    !vt\n"
           "    br ok -> L_Y, L_N\n"
           "L_Y:\n    !ok\n    return 0\n"
           "L_N:\n    !ok\n    return 1\n")


def cmd_synthetic(a):
    base = os.path.join(a.work, "synthetic")
    shutil.rmtree(base, ignore_errors=True)
    shapes = {
        "provider": [("runtime.sa", RT_DEF),
                     ("main.sa", MAIN_CHK)],
        "no_provider": [("main.sa", MAIN_CHK),
                        ("other.sa", OTHER)],
        "vtable_provider": [("runtime.sa", RT_DEF),
                            ("main.sa", VT_MAIN)],
        "vtable_no_provider": [("main.sa", VT_MAIN),
                               ("other.sa", OTHER)],
        # plain (non-@export) provider definition,
        # foreign-declared by the referencing chunk
        "plain_provider": [
            ("runtime.sa",
             "@rt_add(a: i64, b: i64) -> i64:\nL_ENTRY:\n"
             "    s = add a, b\n    !a\n    !b\n"
             "    return s\n"
             "@main() -> i32:\nL_ENTRY:\n    return 0\n"),
            ("main.sa",
             "@export rt_add(a: i64, b: i64) -> i64\n"
             "@export go(x: i64) -> i64:\nL_ENTRY:\n"
             "    r = call @rt_add(x, 1)\n    !x\n"
             "    return r\n")],
        # identical @const duplicated across chunks
        "const_dup": [
            ("runtime.sa",
             "@const MSG = utf8:\"hi\\n\"\n"
             "@export rt_go(x: i64) -> i64:\nL_ENTRY:\n"
             "    p = &MSG\n    !p\n    return x\n"),
            ("main.sa",
             "@const MSG = utf8:\"hi\\n\"\n"
             "@export rt_go(x: i64) -> i64\n"
             "@main() -> i32:\nL_ENTRY:\n"
             "    p = &MSG\n    r = call @rt_go(7)\n"
             "    ok = eq r, 7\n    !p\n    !r\n"
             "    br ok -> L_Y, L_N\n"
             "L_Y:\n    !ok\n    return 0\n"
             "L_N:\n    !ok\n    return 1\n")],
    }
    # stream145 provider chunk: runtime-prelude
    # provider names (fd_read/stat/pipe/signal)
    # declared in runtime chunk, called from main;
    # STREAM131 carrier carries true definitions,
    # STREAM130 keeps the loud weak stub.
    prov_decl = (
        "@extern sa_fd_read(fd: i32, &buf: ptr, "
        "cap: i64) -> i64\n"
        "@extern sa_stat(&path: ptr, path_len: u64, "
        "&out: ptr) -> i32\n"
        "@extern sa_pipe(&out: ptr, flags: i32) "
        "-> i32\n"
        "@extern sa_signal_watch(signum: i64) "
        "-> i64\n")
    shapes["provider_chunk"] = [
        ("runtime.sa", prov_decl + RT_DEF),
        ("main.sa", prov_decl +
         "@export rt_go(x: i64) -> i64\n"
         "@const P = utf8:\"/tmp\"\n"
         "@main() -> i32:\nL_ENTRY:\n"
         "    buf = stack_alloc 16\n"
         "    n = call @sa_fd_read(0, &buf, 16)\n"
         "    bad = slt n, 0\n"
         "    br bad -> L_F, L_S\n"
         "L_S:\n"
         "    out = stack_alloc 144\n"
         "    p = &P\n"
         "    r = call @sa_stat(&p, 4, &out)\n"
         "    bad2 = ne r, 0\n"
         "    br bad2 -> L_F, L_P\n"
         "L_P:\n"
         "    fds = stack_alloc 8\n"
         "    r2 = call @sa_pipe(&fds, 524288)\n"
         "    bad3 = ne r2, 0\n"
         "    br bad3 -> L_F, L_W\n"
         "L_W:\n"
         "    r3 = call @sa_signal_watch(2)\n"
         "    bad4 = slt r3, 0\n"
         "    br bad4 -> L_F, L_OK\n"
         "L_OK:\n"
         "    !buf\n    !out\n    !fds\n"
         "    return 0\n"
         "L_F:\n    return 11\n")]
    # unknown extern stays a loud weak stub even
    # in multi-chunk STREAM131 (segment143 ruling)
    shapes["provider_unknown_loud"] = [
        ("runtime.sa",
         "@extern sa_unknown_thing(x: i64) -> i64\n"
         + RT_DEF),
        ("main.sa",
         "@extern sa_unknown_thing(x: i64) -> i64\n"
         "@main() -> i32:\nL_ENTRY:\n"
         "    r = call @sa_unknown_thing(1)\n"
         "    !r\n    return 0\n")]
    res = {}
    for tag, chunks in shapes.items():
        cdir = os.path.join(base, tag, "chunks")
        os.makedirs(cdir)
        for name, text in chunks:
            open(os.path.join(cdir, name), "w",
                 encoding="utf-8").write(text)
        for mode in ("STREAM130", "STREAM131"):
            od = os.path.join(base, tag, mode.lower())
            r = timed([SA, "build-c", cdir, "-o", od],
                      env=clean_env({"SA_EMIT_C_" + mode: "1"}),
                      timeout=120)
            cfiles = sorted(f for f in os.listdir(od)
                            if f.endswith(".c")) \
                if os.path.isdir(od) else []
            entry = dict(emit_rc=r["rc"],
                         stdout_len=len(r["stdout"]),
                         stderr=r["stderr"][-200:],
                         c_files=cfiles)
            if r["rc"] == 0:
                lr = timed(["cc", "-std=c99", "-O0"] +
                           [os.path.join(od, f) for f in cfiles] +
                           ["-o", os.path.join(od, "prog.bin"),
                            "-lm"], timeout=120)
                entry["link_rc"] = lr["rc"]
                entry["link_stderr_tail"] = lr["stderr"][-300:]
                if lr["rc"] == 0:
                    rr = timed([os.path.join(od, "prog.bin")],
                               timeout=30)
                    entry["run_rc"] = rr["rc"]
                    entry["run_stdout"] = rr["stdout"]
            res[f"{tag}/{mode}"] = entry
    dump(a.work, "synthetic.json", res)
    ok = (res["provider/STREAM131"]["link_rc"] == 0
          and res["provider/STREAM131"].get("run_rc") == 0
          and res["no_provider/STREAM131"]["link_rc"] != 0
          and res["vtable_provider/STREAM131"]["link_rc"] == 0
          and res["vtable_provider/STREAM131"].get("run_rc") == 0
          and res["vtable_no_provider/STREAM131"]["link_rc"] != 0
          and res["plain_provider/STREAM131"]["link_rc"] == 0
          and res["plain_provider/STREAM131"].get("run_rc") == 0
          and res["const_dup/STREAM131"]["link_rc"] == 0
          and res["const_dup/STREAM131"].get("run_rc") == 0
          and res["provider_chunk/STREAM131"]["link_rc"] == 0
          and res["provider_chunk/STREAM131"].get("run_rc") == 0
          and res["provider_chunk/STREAM130"].get("run_rc") != 0
          and res["provider_unknown_loud/STREAM131"].get(
              "run_rc") != 0)
    return 0 if ok else 1


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("cmd", choices=[
        "emit", "default", "compile", "symbols", "link",
        "run", "synthetic"])
    ap.add_argument("--work", default=os.path.join(
        ROOT, ".tmp/stream145"))
    ap.add_argument("--units", default=UNITS)
    ap.add_argument("--whole", default=WHOLE)
    ap.add_argument("--externs", default=EXTERNS)
    ap.add_argument("--jobs", type=int, default=2)
    ap.add_argument("--budget", type=float, default=480)
    ap.add_argument("--limit", type=int, default=0)
    ap.add_argument("--retry-failed", action="store_true")
    ap.add_argument("--force", action="store_true")
    ap.add_argument("--drop", default="")
    ap.add_argument("--out", default="ococ194.bin")
    a = ap.parse_args()
    os.makedirs(a.work, exist_ok=True)
    return {"emit": cmd_emit, "default": cmd_default,
            "compile": cmd_compile, "symbols": cmd_symbols,
            "link": cmd_link, "run": cmd_run,
            "synthetic": cmd_synthetic}[a.cmd](a)


if __name__ == "__main__":
    sys.exit(main())
