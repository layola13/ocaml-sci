#!/usr/bin/env python3
# D1 boundary probe: resp head stack/heap threshold (ct+extra<=200).
# Builds w1recD1-boundary.sa with C-baseline and D1 compilers, drives
# 14 requests (X-Pad value 130..260 step 10, content-type text/plain),
# byte-compares full responses C vs D1 per pad size.
import os, socket, subprocess, sys, time

CELL8 = os.path.dirname(os.path.abspath(__file__))
SCI = os.path.dirname(os.path.dirname(CELL8))
RUN = os.path.join(os.path.dirname(SCI), "cell8-run")
ENV = dict(os.environ)
ENV["PATH"] = os.path.expanduser("~/.opam/5.3.0/bin") + ":" + ENV["PATH"]
ENV["SA_STD_PATH"] = os.path.join(os.path.dirname(SCI), "sci-ref")
ENV["TMPDIR"] = os.path.join(os.path.dirname(SCI), "tmp-build")

def build(compiler, out):
    s = out + ".s"
    r = subprocess.run([compiler, "build-asm", os.path.join(CELL8, "w1recD1-boundary.sa"),
                        "-o", s], env=ENV, capture_output=True, text=True)
    assert r.returncode == 0, f"build-asm {out}: {r.stdout} {r.stderr}"
    subprocess.run(["as", "-o", out + ".o", s], check=True)
    subprocess.run(["ld", "-o", out, out + ".o"], check=True)

def drive(binpath):
    p = subprocess.Popen([binpath], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
    resps = []
    try:
        for i in range(14):
            deadline = time.time() + 10
            while True:
                try:
                    s = socket.create_connection(("127.0.0.1", 18096), timeout=3)
                    break
                except OSError:
                    if time.time() > deadline:
                        raise
                    time.sleep(0.05)
            s.sendall(b"GET / HTTP/1.1\r\nHost: 127.0.0.1\r\nConnection: close\r\n\r\n")
            buf = b""
            s.settimeout(3)
            try:
                while True:
                    d = s.recv(65536)
                    if not d:
                        break
                    buf += d
                    if buf.endswith(b"hi") and b"\r\n\r\n" in buf:
                        break
            except socket.timeout:
                pass
            s.close()
            resps.append(buf)
        rc = p.wait(timeout=10)
    finally:
        if p.poll() is None:
            p.kill()
    return resps, rc

build(os.path.join(RUN, "main-C"), os.path.join(RUN, "boundary-C"))
build(os.path.join(RUN, "main-D1"), os.path.join(RUN, "boundary-D1"))
c, crc = drive(os.path.join(RUN, "boundary-C"))
d, drc = drive(os.path.join(RUN, "boundary-D1"))
fails = 0
for i in range(14):
    pad = 130 + i * 10
    same = c[i] == d[i]
    if not same:
        fails += 1
    print(f"pad={pad} bytes_same={same} headlen={len(d[i].split(bytes([13,10,13,10]))[0])+4} total={len(d[i])} {'OK' if same else 'FAIL'}")
    if not same:
        print("  C:", c[i][:300])
        print("  D:", d[i][:300])
print(f"exit C={crc} D1={drc}")
print("BOUNDARY", "PASS" if fails == 0 and crc == 0 and drc == 0 else f"FAIL {fails}")
sys.exit(1 if fails else 0)
