import socket, subprocess, sys, time, os, signal

BIN = sys.argv[1]
PORT = 18092

def req(raw):
    s = socket.create_connection(("127.0.0.1", PORT), timeout=5)
    s.sendall(raw)
    out = b""
    try:
        while True:
            d = s.recv(4096)
            if not d:
                break
            out += d
    except socket.timeout:
        out += b"<TIMEOUT>"
    s.close()
    return out

cases = [
    ("http11", b"GET /stream HTTP/1.1\r\nHost: x\r\n\r\n"),
    ("http10", b"GET /stream HTTP/1.0\r\nHost: x\r\n\r\n"),
    ("http11-close", b"GET /stream HTTP/1.1\r\nHost: x\r\nConnection: close\r\n\r\n"),
    ("http10-ka", b"GET /stream HTTP/1.0\r\nHost: x\r\nConnection: keep-alive\r\n\r\n"),
    ("http11-xclose", b"GET /stream HTTP/1.1\r\nHost: x\r\nConnection: xclose\r\n\r\n"),
    ("http11-Close-cap", b"GET /stream HTTP/1.1\r\nHost: x\r\nconnection: Close\r\n\r\n"),
]

for name, raw in cases:
    p = subprocess.Popen([BIN], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
    time.sleep(0.4)
    try:
        out = req(raw)
    except Exception as e:
        out = ("ERR %r" % e).encode()
    p.kill()
    p.wait()
    head = out.split(b"\r\n\r\n")[0].decode("latin1").replace("\r\n", " | ")
    print(name, "=>", head)
