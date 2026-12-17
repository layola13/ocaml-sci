#!/usr/bin/env python3
"""WASM vs JS backend differential over the sci corpus.

For each demos/{rosetta,js}/<name>/main.sa:
  oracle = `sa run` (interp, this branch)
  wasm   = `sa build-wasm` + `node tools/wasm_run.mjs`
  js     = `$SA_JS build-js` + `node out.mjs`   (sunny-js branch binary,
           read-only reference; this branch's build-js is a deferred stub)
Primary comparison is wasm vs js (stdout + rc); the interp oracle is
the tiebreak that attributes a mismatch: wasm_wrong | js_wrong |
both_wrong_same | both_wrong_diff. A mismatch is re-run once per side:
if a side disagrees with itself the case is nondeterministic
(random/time), not a backend defect. Both-reject with byte-identical
front-end stderr counts as agree, mirroring wasm_census.py.
Network-peer demos (301/302) get the same local peers as the census.
Usage: wasm_js_diff.py [corpus_root] [out.jsonl] [jobs]
Env: SA_STD_PATH defaults to <corpus>/sa_std; SA_JS is the js-branch
main.exe (required).
"""
import concurrent.futures as cf
import contextlib
import http.server
import json
import os
import subprocess
import sys
import tempfile
import threading
import urllib.request

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
SA = os.path.join(ROOT, "_build/default/bin/main.exe")
SA_JS = os.environ.get("SA_JS", "")
HOST = os.path.join(ROOT, "tools/wasm_run.mjs")
CORPUS = sys.argv[1] if len(sys.argv) > 1 else os.path.expanduser("~/workspace/sci-corpus")
OUT = sys.argv[2] if len(sys.argv) > 2 else "/tmp/wasm_js_diff.jsonl"
JOBS = int(sys.argv[3]) if len(sys.argv) > 3 else 4
ENV = dict(os.environ, SA_STD_PATH=os.path.join(CORPUS, "sa_std"),
           # unit 25: V8 compile cache for the node host scripts
           NODE_COMPILE_CACHE=os.path.join(
               tempfile.gettempdir(), "wasm_node_ccache"))
T = 6


def run(cmd, cwd, timeout=None):
    try:
        p = subprocess.run(cmd, cwd=cwd, env=ENV, timeout=timeout or T,
                           stdout=subprocess.PIPE, stderr=subprocess.PIPE)
        return p.returncode, p.stdout, p.stderr
    except subprocess.TimeoutExpired as e:
        return "timeout", e.stdout or b"", e.stderr or b""


PEER_LOCK = threading.Lock()


class _Echo(http.server.BaseHTTPRequestHandler):
    def do_POST(self):
        n = int(self.headers.get("Content-Length", 0))
        body = self.rfile.read(n)
        self.send_response(200)
        self.send_header("Content-Type", "text/plain")
        self.send_header("Content-Length", str(len(body)))
        self.end_headers()
        self.wfile.write(body)

    def log_message(self, *args):
        pass


@contextlib.contextmanager
def peer(name):
    if name not in ("301_http_client_saasm", "302_http_server_saasm"):
        yield
        return
    with PEER_LOCK:
        if name == "301_http_client_saasm":
            srv = http.server.ThreadingHTTPServer(("127.0.0.1", 18090), _Echo)
            th = threading.Thread(target=srv.serve_forever, daemon=True)
            th.start()
            try:
                yield
            finally:
                srv.shutdown()
                srv.server_close()
        else:
            stop = threading.Event()

            def client():
                deadline = time_deadline()
                while not stop.is_set() and deadline():
                    try:
                        req = urllib.request.Request(
                            "http://127.0.0.1:18091/stream", data=b"hello",
                            headers={"Content-Type": "text/plain"},
                            method="POST")
                        with urllib.request.urlopen(req, timeout=2) as resp:
                            resp.read()
                        return
                    except Exception:
                        stop.wait(0.1)

            th = threading.Thread(target=client, daemon=True)
            th.start()
            try:
                yield
            finally:
                stop.set()
                th.join(timeout=3)


def time_deadline():
    import time
    end = time.time() + T + 5
    return lambda: time.time() < end


def same(a, b):
    """(rc,out) equality; both-nonzero same stdout also counts (rc
    encoding differs across backends, census rule)."""
    arc, aout = a
    brc, bout = b
    if aout != bout:
        return False
    if arc == brc:
        return True
    return (isinstance(arc, int) and isinstance(brc, int)
            and arc != 0 and brc != 0)


def one(item):
    suite, name = item
    src = os.path.join(CORPUS, "demos", suite, name, "main.sa")
    rec = {"suite": suite, "name": name}
    if not os.path.isfile(src):
        rec["class"] = "no_main"
        return rec
    with tempfile.TemporaryDirectory() as td:
        with peer(name):
            orc, oout, oerr = run([SA, "run", src], td)
            if orc == "timeout":
                rec["oracle_retry"] = True
                orc, oout, oerr = run([SA, "run", src], td, timeout=T * 3)
        rec["oracle_rc"] = orc
        wasm = os.path.join(td, "c.wasm")
        wbrc, _o, wberr = run([SA, "build-wasm", src, "-o", wasm], td)
        mjs = os.path.join(td, "c.mjs")
        jbrc, _o, jberr = run([SA_JS, "build-js", src, "-o", mjs], td)
        rec["wasm_build_rc"] = wbrc
        rec["js_build_rc"] = jbrc
        if wbrc == "timeout" or jbrc == "timeout":
            rec["class"] = "build_timeout"
            rec["stage"] = "wasm" if wbrc == "timeout" else "js"
            return rec
        if wbrc != 0 or jbrc != 0:
            we = wberr.decode("utf-8", "replace").strip()
            je = jberr.decode("utf-8", "replace").strip()
            oe = oerr.decode("utf-8", "replace").strip()
            if wbrc != 0 and jbrc != 0:
                rec["class"] = ("agree_both_reject" if we and we == je
                                else "both_build_fail_diff")
            elif jbrc != 0:
                rec["class"] = ("js_build_fail_oracle_rejects"
                                if orc not in (0, "timeout") and je == oe
                                else "js_build_fail")
            else:
                rec["class"] = "wasm_build_fail"
            rec["wasm_err"] = we[:300]
            rec["js_err"] = je[:300]
            return rec
        with peer(name):
            wrc, wout, werr = run(["node", HOST, wasm], td)
        with peer(name):
            jrc, jout, jerr = run(["node", mjs], td)
        rec["wasm_rc"] = wrc
        rec["js_rc"] = jrc
        if wrc == "timeout" or jrc == "timeout":
            rec["class"] = "timeout"
            rec["stage"] = "wasm" if wrc == "timeout" else "js"
            return rec
        if same((wrc, wout), (jrc, jout)):
            rec["class"] = "agree"
            if orc != "timeout" and not same((wrc, wout), (orc, oout)):
                rec["class"] = "both_wrong_same"
                rec["oracle_out"] = oout.decode("utf-8", "replace")[:200]
                rec["wasm_out"] = wout.decode("utf-8", "replace")[:200]
            return rec
        # mismatch: rerun each side once; self-disagreement = nondet
        with peer(name):
            wrc2, wout2, _e = run(["node", HOST, wasm], td)
        with peer(name):
            jrc2, jout2, _e = run(["node", mjs], td)
        if (wrc2, wout2) != (wrc, wout) or (jrc2, jout2) != (jrc, jout):
            rec["class"] = "nondeterministic"
            return rec
        rec["wasm_out"] = wout.decode("utf-8", "replace")[:200]
        rec["js_out"] = jout.decode("utf-8", "replace")[:200]
        rec["wasm_err"] = werr.decode("utf-8", "replace").strip()[:200]
        rec["js_err"] = jerr.decode("utf-8", "replace").strip()[:200]
        if "unsupported extern" in rec["js_err"]:
            rec["class"] = "js_unsupported_extern"
        elif "not provided by wasm_run host" in rec["wasm_err"]:
            rec["class"] = "wasm_host_missing"
        elif orc == "timeout":
            rec["class"] = "mismatch_oracle_timeout"
        elif same((jrc, jout), (orc, oout)):
            rec["class"] = "wasm_wrong"
        elif same((wrc, wout), (orc, oout)):
            rec["class"] = "js_wrong"
        else:
            rec["class"] = "both_wrong_diff"
            rec["oracle_out"] = oout.decode("utf-8", "replace")[:200]
        return rec


def main():
    if not SA_JS or not os.path.isfile(SA_JS):
        sys.exit("SA_JS must point at the sunny-js branch main.exe")
    items = []
    for suite in ("rosetta", "js"):
        base = os.path.join(CORPUS, "demos", suite)
        for name in sorted(os.listdir(base)):
            if os.path.isdir(os.path.join(base, name)):
                items.append((suite, name))
    counts = {}
    with open(OUT, "w", encoding="utf-8") as fh, \
            cf.ThreadPoolExecutor(max_workers=JOBS) as ex:
        for i, rec in enumerate(ex.map(one, items), 1):
            fh.write(json.dumps(rec, ensure_ascii=False) + "\n")
            fh.flush()
            counts[rec["class"]] = counts.get(rec["class"], 0) + 1
            if i % 200 == 0:
                print(i, counts, flush=True)
    print("total", len(items), counts)
    print("jsonl", OUT)


if __name__ == "__main__":
    main()
