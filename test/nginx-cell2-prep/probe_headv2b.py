import socket, subprocess, sys, time

BIN = sys.argv[1]
PORT = 18094

p = subprocess.Popen([BIN], stdout=subprocess.PIPE, stderr=subprocess.DEVNULL)
time.sleep(0.4)

def read_until(s, marker, timeout=3):
    s.settimeout(timeout)
    buf = b""
    try:
        while marker not in buf:
            d = s.recv(4096)
            if not d:
                break
            buf += d
    except socket.timeout:
        buf += b"<TIMEOUT>"
    return buf

def read_exact(s, n, timeout=3):
    s.settimeout(timeout)
    buf = b""
    try:
        while len(buf) < n:
            d = s.recv(4096)
            if not d:
                break
            buf += d
    except socket.timeout:
        buf += b"<TIMEOUT>"
    return buf

def read_all(s, timeout=3):
    s.settimeout(timeout)
    buf = b""
    try:
        while True:
            d = s.recv(4096)
            if not d:
                break
            buf += d
    except socket.timeout:
        buf += b"<TIMEOUT>"
    return buf

out1 = out2 = out3 = b""
try:
    s = socket.create_connection(("127.0.0.1", PORT), timeout=5)
    s.sendall(b"GET /a HTTP/1.1\r\nHost: x\r\n\r\n")
    h1 = read_until(s, b"\r\n\r\n")
    out1 = h1 + read_exact(s, 2)
    s.sendall(b"GET /b HTTP/1.1\r\nHost: x\r\n\r\n")
    out2 = read_until(s, b"0\r\n\r\n")
    s.sendall(b"GET /c HTTP/1.1\r\nHost: x\r\nConnection: close\r\n\r\n")
    out3 = read_all(s)
    s.close()
except Exception as e:
    out1 = ("ERR %r" % e).encode()
try:
    stdout, _ = p.communicate(timeout=5)
except subprocess.TimeoutExpired:
    p.kill()
    stdout, _ = p.communicate()

def show(b):
    return b.decode("latin1").replace("\r\n", " | ")

print("resp1 =>", show(out1))
print("resp2 =>", show(out2))
print("resp3 =>", show(out3))
print("stdout(xs lens s1..sc) =>", stdout.decode("latin1").strip())
print("exitcode =>", p.returncode)
