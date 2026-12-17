#!/usr/bin/env python3
"""WASM corpus census: emit wasm + node run vs interp oracle.

For each demos/{rosetta,js}/<name>/main.sa under the sci corpus:
  oracle  = `sa run main.sa`            (stdout + rc)
  subject = `sa build-wasm` + `node tools/wasm_run.mjs`
Classes: pass | mismatch (silent wrong output/rc: miscompile suspect)
  | build_fail (loud emit/flatten error the oracle does not share)
  | host_missing (node host lacks an extern) | wasm_trap | timeout
  | oracle_fail (interp itself fails/times out, no verdict) | no_main.
A build failure whose stderr is byte-identical to the oracle's
nonzero-rc rejection is pass (both reject alike: expected-reject
demos), not build_fail.
Demos that need a network peer get one per stage (see peer()):
301_http_client_saasm POSTs to an echo server on 127.0.0.1:18090,
302_http_server_saasm listens on 18091 and needs one POST client.
Without peers both sides block and the case is oracle_fail with no
verdict; with peers oracle and wasm are compared like any other case.
Usage: wasm_census.py [corpus_root] [out.jsonl] [jobs]
Env: SA_STD_PATH defaults to <corpus>/sa_std.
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
import time
import urllib.request

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
SA = os.path.join(ROOT, "_build/default/bin/main.exe")
HOST = os.path.join(ROOT, "tools/wasm_run.mjs")
CORPUS = sys.argv[1] if len(sys.argv) > 1 else os.path.expanduser("~/workspace/sci-corpus")
OUT = sys.argv[2] if len(sys.argv) > 2 else "/tmp/wasm_census.jsonl"
JOBS = int(sys.argv[3]) if len(sys.argv) > 3 else 4
ENV = dict(os.environ, SA_STD_PATH=os.path.join(CORPUS, "sa_std"),
           # unit 25: V8 compile cache for the node host scripts
           NODE_COMPILE_CACHE=os.path.join(
               tempfile.gettempdir(), "wasm_node_ccache"))
T = 6  # per-stage timeout, seconds


def run(cmd, cwd, timeout=None):
    try:
        p = subprocess.run(cmd, cwd=cwd, env=ENV, timeout=timeout or T,
                           stdout=subprocess.PIPE, stderr=subprocess.PIPE)
        return p.returncode, p.stdout, p.stderr
    except subprocess.TimeoutExpired as e:
        return "timeout", e.stdout or b"", e.stderr or b""


# Peer demos share fixed loopback ports across both suites; serialize
# them so rosetta/js copies never contend for 18090/18091.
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
    """Local network peer for one stage of a peer demo, else no-op."""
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
                # One POST /stream once the demo server is listening;
                # retry while it starts. A single success is enough:
                # the demo accepts exactly one request.
                deadline = time.time() + T + 5
                while not stop.is_set() and time.time() < deadline:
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
                # One retry at 3x: a slow-but-finite oracle (js/963
                # stringbuf, ~2s CPU alone) exceeds T under parallel
                # load; a truly hung oracle still times out and stays
                # oracle_fail. The retry is recorded, not silent.
                rec["oracle_retry"] = True
                orc, oout, oerr = run([SA, "run", src], td, timeout=T * 3)
        rec["oracle_rc"] = orc
        wasm = os.path.join(td, "c.wasm")
        brc, _bout, berr = run([SA, "build-wasm", src, "-o", wasm], td)
        if brc == "timeout":
            rec["class"] = "timeout"
            rec["stage"] = "build"
            return rec
        if brc != 0:
            berr_s = berr.decode("utf-8", "replace").strip()
            oerr_s = oerr.decode("utf-8", "replace").strip()
            if orc != "timeout" and orc != 0 and berr_s and berr_s == oerr_s:
                rec["class"] = "pass"  # both reject alike, identical error
                rec["note"] = "both reject, identical front-end error"
            else:
                rec["class"] = "build_fail"
                rec["err"] = berr_s[:300]
            return rec
        with peer(name):
            wrc, wout, werr = run(["node", HOST, wasm], td)
        rec["wasm_rc"] = wrc
        if orc == "timeout":
            rec["class"] = "oracle_fail"
            rec["err"] = "oracle timeout"
            return rec
        if wrc == "timeout":
            rec["class"] = "timeout"
            rec["stage"] = "node"
            return rec
        werr_s = werr.decode("utf-8", "replace")
        if wout == oout and wrc == orc:
            rec["class"] = "pass"
        elif "not provided by wasm_run host" in werr_s \
                or "not implemented" in werr_s \
                or "is not a function" in werr_s:
            rec["class"] = "host_missing"
            rec["err"] = werr_s.strip()[:300]
        elif "RuntimeError" in werr_s or "CompileError" in werr_s \
                or "LinkError" in werr_s:
            rec["class"] = "wasm_trap"
            rec["err"] = werr_s.strip()[:300]
        elif orc != 0 and wrc != 0 and wout == oout:
            rec["class"] = "pass"  # both fail alike (rc encoding differs)
            rec["note"] = "both nonzero rc, same stdout"
        else:
            rec["class"] = "mismatch"
            rec["oracle_out"] = oout.decode("utf-8", "replace")[:200]
            rec["wasm_out"] = wout.decode("utf-8", "replace")[:200]
            rec["err"] = werr_s.strip()[:200]
        return rec


def main():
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
