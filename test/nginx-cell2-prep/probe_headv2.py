import socket, subprocess, sys, time

BIN = sys.argv[1]
PORT = 18093

p = subprocess.Popen([BIN], stdout=subprocess.PIPE, stderr=subprocess.DEVNULL)
time.sleep(0.4)
out1 = b""
out2 = b""
try:
    s = socket.create_connection(("127.0.0.1", PORT), timeout=5)
    s.sendall(b"HEAD /a HTTP/1.1\r\nHost: x\r\n\r\n")
    s.settimeout(2)
    try:
        while b"\r\n\r\n" not in out1:
            d = s.recv(4096)
            if not d:
                break
            out1 += d
    except socket.timeout:
        out1 += b"<TIMEOUT>"
    # divergence 1: GT keeps the socket for keep-alive recycle,
    # ours (pre-fix) closes after head_v2.
    try:
        s.sendall(b"HEAD /b HTTP/1.1\r\nHost: x\r\nConnection: close\r\n\r\n")
        s.settimeout(2)
        try:
            while True:
                d = s.recv(4096)
                if not d:
                    break
                out2 += d
        except socket.timeout:
            out2 += b"<TIMEOUT>"
    except Exception as e:
        out2 = ("ERR %r" % e).encode()
    s.close()
except Exception as e:
    out1 = ("ERR %r" % e).encode()
try:
    stdout, _ = p.communicate(timeout=5)
except subprocess.TimeoutExpired:
    p.kill()
    stdout, _ = p.communicate()

def head(b):
    return b.split(b"\r\n\r\n")[0].decode("latin1").replace("\r\n", " | ")

print("resp1 =>", head(out1))
print("resp2-same-conn =>", head(out2) if out2 else "<empty>")
print("stdout(digits ahcl,head1,head2 / head3) =>", stdout.decode("latin1").strip().replace("\n", " / "))
print("exitcode(head1*16+head2) =>", p.returncode)
