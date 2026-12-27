#!/usr/bin/env python3
"""Full-corpus sa-wasm differential harness.

Every @main program in the sci corpus is run three ways
with the same `sa` binary: interpreter (`sa run`, the
semantic baseline), `sa build-wasm`, then the emitted
wasm under Node through its generated glue default host
(cap_fs/cap_net/cap_host granted).  Wasm stdout/main-rc
are compared verbatim against the interpreter.

Verdicts:
  match          stdout + rc identical (fallible main
                 multi-value normalized status!=0?status:value)
  both-trap      wasm trapped and interp rc was nonzero
  DIFF           stdout/rc disagree (listed in detail)
  build-fail     build-wasm rejected (frontend expected-
                 rejection demos land here; listed)
  link-fail      wasm instantiation/link error
  wasm-trap-only wasm trapped but interp exited 0
  not-run        runner produced no row (chunk timeout)

Special cases, disclosed not hidden:
  - 302_http_server demos get a seeded httpServerRequests
    queue and must print "ok" rc 0 (interp has no socket).
  - interp-timeout programs count match iff wasm rc == 0.

History: cluster 11 first ran this shape (1708/1708
print-only comparable); cluster 15/19 widened to the
full corpus via the glue default host (1936 programs,
1930 build-ok, 1928 match / 2 known DIFF = the two
181_file_descriptor_raii copies, interp fd_read stub
returns 3 vs real /dev/null 0).  This tool is that
harness, generalized out of the evidence directory so
any head can be re-run for review.

Examples:
  dune build bin/main.exe
  python3 tools/wasm_differential.py \
      --corpus ~/workspace/sci-corpus \
      --out ~/workspace/sa-wasm-evidence/diff-latest \
      --tag latest
  # reuse a previous interp baseline:
  python3 tools/wasm_differential.py --scan scan.json ...
"""
import argparse
import collections
import glob
import json
import os
import subprocess
import sys
from concurrent.futures import ThreadPoolExecutor

RUNNER = r"""
import fs from 'fs';
const list=JSON.parse(fs.readFileSync(process.argv[2],'utf8'));
for(const item of list){
  let out=''; let api=null;
  try{
    const glue=await import(item.wasm+'.glue.mjs');
    const host={sa_print_bytes:(p,l)=>{const b=new Uint8Array(api.instance.exports.memory.buffer,Number(p),Number(l));out+=new TextDecoder().decode(b.slice());}};
    const opts=item.seeded?{httpServerRequests:[{path:'/stream',headers:{'Content-Type':'text/plain'},body:''}]}:{};
    api=await glue.instantiateSaWasm(fs.readFileSync(item.wasm),host,['cap_fs','cap_net','cap_host'],opts);
    try{let rc=api.instance.exports.main();
      if(Array.isArray(rc)) rc=Number(rc[0])!==0?Number(rc[0]):Number(rc[1]);
      console.log(JSON.stringify({i:item.i,stdout:out,rc:Number(rc)}));}
    catch(e){console.log(JSON.stringify({i:item.i,stdout:out,trap:String(e&&e.message||e),
      exn_flag:api.instance.exports.sa_exn_flag?Number(api.instance.exports.sa_exn_flag.value):null}));}
  }catch(e){console.log(JSON.stringify({i:item.i,stdout:out,link_error:String(e&&e.message||e)}));}
}
"""


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--corpus", default=os.path.expanduser(
        "~/workspace/sci-corpus"))
    ap.add_argument("--exe", default=os.path.expanduser(
        "~/workspace/ocaml-sci-sa-wasm/_build/default/bin/main.exe"))
    ap.add_argument("--out", required=True,
                    help="evidence output directory")
    ap.add_argument("--tag", default="latest")
    ap.add_argument("--scan", default=None,
                    help="reuse interp baseline scan.json")
    ap.add_argument("--jobs", type=int, default=4)
    ap.add_argument("--interp-timeout", type=int, default=5)
    ap.add_argument("--build-timeout", type=int, default=60)
    args = ap.parse_args()

    os.makedirs(args.out, exist_ok=True)
    wdir = os.path.join(args.out, "wasm_" + args.tag)
    os.makedirs(wdir, exist_ok=True)
    env = dict(os.environ, SA_STD_PATH=args.corpus,
               TMPDIR=os.path.join(args.out, "tmp"))
    os.makedirs(env["TMPDIR"], exist_ok=True)

    if args.scan:
        scan = json.load(open(args.scan))
        print("scan reused:", len(scan), "programs", flush=True)
    else:
        files = []
        for f in glob.glob(os.path.join(args.corpus, "**", "*.sa"),
                           recursive=True):
            try:
                s = open(f, errors="ignore").read()
            except OSError:
                continue
            if "@main" in s:
                files.append(f)
        files.sort()
        print("main files", len(files), flush=True)

        def interp(f):
            r = {"file": f}
            try:
                ip = subprocess.run([args.exe, "run", f],
                                    capture_output=True, text=True,
                                    timeout=args.interp_timeout,
                                    env=env)
                r["interp_rc"] = ip.returncode
                r["interp_out"] = ip.stdout
                r["interp_err"] = ip.stderr.strip()[-160:]
            except subprocess.TimeoutExpired:
                r["interp_rc"] = "timeout"
            return r

        with ThreadPoolExecutor(max(args.jobs, 6)) as ex:
            scan = list(ex.map(interp, files))
        json.dump(scan, open(os.path.join(
            args.out, "corpus_scan.json"), "w"), indent=1)
        print("interp baseline done", flush=True)

    def build(i_r):
        i, r = i_r
        wp = os.path.join(wdir, f"{i}.wasm")
        try:
            bp = subprocess.run([args.exe, "build-wasm", r["file"],
                                 "-o", wp], capture_output=True,
                                text=True,
                                timeout=args.build_timeout, env=env)
            glue = wp + ".glue.mjs"
            chunk = os.path.join(wdir, "sa-authfs.mjs")
            return (i, bp.returncode, bp.stderr.strip()[-300:],
                    os.path.getsize(wp) if bp.returncode == 0 else 0,
                    os.path.getsize(glue)
                    if bp.returncode == 0 and os.path.exists(glue)
                    else 0,
                    os.path.getsize(chunk)
                    if bp.returncode == 0 and os.path.exists(chunk)
                    else 0)
        except subprocess.TimeoutExpired:
            return i, "timeout", "", 0, 0, 0

    with ThreadPoolExecutor(args.jobs) as ex:
        builds = {i: (rc, err, sz, gsz, csz)
                  for i, rc, err, sz, gsz, csz
                  in ex.map(build, enumerate(scan))}
    print("builds done", flush=True)

    runner_path = os.path.join(args.out, "run_full.mjs")
    open(runner_path, "w").write(RUNNER)
    items = [{"i": i, "wasm": os.path.join(wdir, f"{i}.wasm"),
              "seeded": "302_http_server" in scan[i]["file"]}
             for i in range(len(scan)) if builds[i][0] == 0]
    wasm = {}
    chunk_n = 200
    for s in range(0, len(items), chunk_n):
        chunk = items[s:s + chunk_n]
        batch = os.path.join(args.out, "batch.json")
        json.dump(chunk, open(batch, "w"))
        try:
            np = subprocess.run(["node", runner_path, batch],
                                capture_output=True, text=True,
                                timeout=300)
            out_lines = np.stdout.splitlines()
        except subprocess.TimeoutExpired as e:
            out_lines = (e.stdout or b"").decode(
                errors="replace").splitlines()
            print("chunk timeout at", s, flush=True)
        for line in out_lines:
            try:
                d = json.loads(line)
                wasm[d["i"]] = d
            except Exception:
                pass
        print("ran", min(s + chunk_n, len(items)), "/",
              len(items), flush=True)

    rows = []
    for i, r in enumerate(scan):
        rc, err, sz, gsz, csz = builds[i]
        w = wasm.get(i)
        if rc != 0:
            verdict = "build-fail"
        elif w is None:
            verdict = "not-run"
        elif "302_http_server" in r["file"]:
            verdict = ("match" if w.get("stdout") == "ok\n"
                       and w.get("rc") == 0 else "DIFF")
        elif "trap" in w:
            verdict = ("both-trap" if r.get("interp_rc")
                       not in (0, "timeout", None)
                       else "wasm-trap-only")
        elif "link_error" in w:
            verdict = "link-fail"
        elif r.get("interp_rc") == "timeout":
            verdict = "match" if w.get("rc") == 0 else "DIFF"
        elif (r.get("interp_out") == w.get("stdout")
              and r.get("interp_rc") == w.get("rc")):
            verdict = "match"
        else:
            verdict = "DIFF"
        rows.append({"i": i, "file": r["file"], "build_rc": rc,
                     "build_err": err, "wasm_bytes": sz,
                     "glue_bytes": gsz, "chunk_bytes": csz,
                     "interp_rc": r.get("interp_rc"),
                     "interp_out": r.get("interp_out"),
                     "wasm": w, "verdict": verdict})

    out_json = os.path.join(args.out, f"full_{args.tag}.json")
    json.dump(rows, open(out_json, "w"), indent=1)
    counts = collections.Counter(x["verdict"] for x in rows)
    summary = {
        "tag": args.tag, "total": len(rows),
        "counts": dict(counts),
        "wasm_bytes_total": sum(x["wasm_bytes"] for x in rows),
        "glue_bytes_total": sum(x["glue_bytes"] for x in rows),
        "diff_files": [x["file"] for x in rows
                       if x["verdict"] == "DIFF"],
        "build_fail_files": [x["file"] for x in rows
                             if x["verdict"] == "build-fail"],
    }
    json.dump(summary, open(os.path.join(
        args.out, f"summary_{args.tag}.json"), "w"), indent=1)
    print(counts, "total", len(rows))
    print("wasm_bytes_total", summary["wasm_bytes_total"],
          "glue_bytes_total", summary["glue_bytes_total"])
    for x in rows:
        if x["verdict"] not in ("match", "both-trap", "build-fail"):
            print(x["verdict"], x["file"], x["wasm"],
                  "interp", x["interp_rc"],
                  repr(x["interp_out"])[:80])
    for x in rows:
        if x["verdict"] == "build-fail":
            print("build-fail", x["file"], x["build_err"][-120:])
    print("detail", out_json)
    bad = sum(counts[k] for k in
              ("link-fail", "wasm-trap-only", "not-run"))
    return 1 if bad else 0


if __name__ == "__main__":
    sys.exit(main())
