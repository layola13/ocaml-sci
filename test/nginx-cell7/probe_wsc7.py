#!/usr/bin/env python3
# Scripted ws server + runner for cell7 client websocket v2 probes.
# Usage: probe_wsc7.py <client-binary> <scenario> [scenario...]
import base64, hashlib, os, socket, subprocess, sys, threading, time

PORT = 18095
GUID = "258EAFA5-E914-47DA-95CA-C5AB0DC85B11"

def accept_for(key):
    return base64.b64encode(hashlib.sha1((key + GUID).encode()).digest()).decode()

def sframe(op, payload=b"", fin=1, rsv=0, form=None, masked=False):
    b0 = (0x80 if fin else 0) | (rsv & 0x70) | (op & 0x0f)
    n = len(payload)
    if form is None:
        form = 0 if n < 126 else (1 if n <= 65535 else 2)
    mb = 0x80 if masked else 0
    if form == 0:
        hdr = bytes([b0, mb | n])
    elif form == 1:
        hdr = bytes([b0, mb | 126]) + n.to_bytes(2, "big")
    else:
        hdr = bytes([b0, mb | 127]) + n.to_bytes(8, "big")
    if masked:
        key = b"\x01\x02\x03\x04"
        payload = bytes(b ^ key[i % 4] for i, b in enumerate(payload))
        return hdr + key + payload
    return hdr + payload

def close_payload(code, reason=b""):
    return code.to_bytes(2, "big") + reason

class Rec:
    def __init__(self):
        self.head = None
        self.frames = []
        self.events = []
    def frame(self, fin, op, form, masked, payload):
        self.frames.append((fin, op, form, masked, len(payload), sum(payload),
                            payload[:24]))
    def ev(self, s):
        self.events.append(s)

def read_head(conn, rec):
    buf = b""
    conn.settimeout(6)
    while b"\r\n\r\n" not in buf:
        chunk = conn.recv(4096)
        if not chunk:
            rec.ev("head-eof")
            return None
        buf += chunk
        if len(buf) > 200000:
            break
    head, rest = buf.split(b"\r\n\r\n", 1)
    rec.head = head.decode("latin1")
    rec.leftover = rest
    return head

def get_key(head):
    for line in head.decode("latin1").split("\r\n")[1:]:
        if ":" in line:
            k, v = line.split(":", 1)
            if k.strip().lower() == "sec-websocket-key":
                return v.strip()
    return ""

def send101(conn, head, variant="valid"):
    key = get_key(head)
    acc = accept_for(key)
    if variant == "valid":
        resp = ("HTTP/1.1 101 Switching Protocols\r\nUpgrade: websocket\r\n"
                f"Connection: Upgrade\r\nSec-WebSocket-Accept: {acc}\r\n\r\n")
    elif variant == "http10":
        resp = ("HTTP/1.0 101 Switching Protocols\r\nUpgrade: websocket\r\n"
                f"Connection: Upgrade\r\nSec-WebSocket-Accept: {acc}\r\n\r\n")
    elif variant == "200":
        resp = "HTTP/1.1 200 OK\r\nContent-Length: 2\r\n\r\nok"
    elif variant == "badaccept":
        resp = ("HTTP/1.1 101 Switching Protocols\r\nUpgrade: websocket\r\n"
                "Connection: Upgrade\r\nSec-WebSocket-Accept: AAAAAAAAAAAAAAAAAAAAAAAAAAA=\r\n\r\n")
    elif variant == "subaccept":
        resp = ("HTTP/1.1 101 Switching Protocols\r\nUpgrade: websocket\r\n"
                f"Connection: Upgrade\r\nSec-WebSocket-Accept: xx{acc}\r\n\r\n")
    elif variant == "xwebsocket":
        resp = ("HTTP/1.1 101 Switching Protocols\r\nUpgrade: xwebsocket\r\n"
                f"Connection: Upgrade\r\nSec-WebSocket-Accept: {acc}\r\n\r\n")
    elif variant == "xupgrade":
        resp = ("HTTP/1.1 101 Switching Protocols\r\nUpgrade: websocket\r\n"
                f"Connection: xupgrade\r\nSec-WebSocket-Accept: {acc}\r\n\r\n")
    elif variant == "1010":
        resp = ("HTTP/1.1 1010 Weird\r\nUpgrade: websocket\r\n"
                f"Connection: Upgrade\r\nSec-WebSocket-Accept: {acc}\r\n\r\n")
    elif variant == "bighead":
        resp = ("HTTP/1.1 101 Switching Protocols\r\nUpgrade: websocket\r\n"
                f"Connection: Upgrade\r\nSec-WebSocket-Accept: {acc}\r\n"
                "X-Pad: " + "a" * 70000 + "\r\n\r\n")
    elif variant == "garbage":
        resp = "HELLO\r\n\r\n"
    conn.sendall(resp.encode())

class FrameReader:
    def __init__(self, conn, rec):
        self.conn = conn
        self.rec = rec
        self.buf = getattr(rec, "leftover", b"")
    def _fill(self, n, timeout=6):
        self.conn.settimeout(timeout)
        while len(self.buf) < n:
            chunk = self.conn.recv(65536)
            if not chunk:
                raise EOFError
            self.buf += chunk
    def read(self, timeout=6):
        self._fill(2, timeout)
        b0, b1 = self.buf[0], self.buf[1]
        fin = 1 if b0 & 0x80 else 0
        op = b0 & 0x0f
        masked = bool(b1 & 0x80)
        ln = b1 & 0x7f
        off = 2
        form = 0
        if ln == 126:
            self._fill(4, timeout)
            ln = int.from_bytes(self.buf[2:4], "big")
            off = 4
            form = 1
        elif ln == 127:
            self._fill(10, timeout)
            ln = int.from_bytes(self.buf[2:10], "big")
            off = 10
            form = 2
        key = None
        if masked:
            self._fill(off + 4, timeout)
            key = self.buf[off:off+4]
            off += 4
        self._fill(off + ln, timeout)
        payload = self.buf[off:off+ln]
        self.buf = self.buf[off+ln:]
        if key:
            payload = bytes(b ^ key[i % 4] for i, b in enumerate(payload))
        self.rec.frame(fin, op, form, masked, payload)
        return fin, op, payload
    def read_until_eof(self, timeout=4):
        try:
            while True:
                self.read(timeout=timeout)
        except EOFError:
            self.rec.ev("client-eof")
        except (socket.timeout, TimeoutError):
            self.rec.ev("client-idle-timeout")
        except OSError as e:
            self.rec.ev(f"client-err:{e.errno}")

def hs(conn, rec, variant="valid"):
    head = read_head(conn, rec)
    if head is None:
        return None
    send101(conn, head, variant)
    return FrameReader(conn, rec)

def sc_a(conn, rec):
    fr = hs(conn, rec)
    time.sleep(0.6)
    conn.sendall(sframe(1, b"hello"))
    while True:
        fin, op, pl = fr.read()
        if op == 9:
            break
    conn.sendall(sframe(10, b"p1") + sframe(1, b"after-pong"))
    while True:
        fin, op, pl = fr.read()
        if op == 8:
            break
    conn.sendall(sframe(1, b"late") + sframe(8, close_payload(1000, b"srv")))
    fr.read_until_eof()

def sc_b(conn, rec):
    fr = hs(conn, rec)
    conn.sendall(sframe(1, b"one") + sframe(8, close_payload(1000, b"srv")) + sframe(1, b"two"))
    fr.read_until_eof()

def make_c(frame_bytes_list, close_after=False):
    def fn(conn, rec):
        fr = hs(conn, rec)
        for fb in frame_bytes_list:
            conn.sendall(fb)
        if close_after:
            conn.close()
            rec.ev("server-closed")
            return
        fr.read_until_eof(timeout=5)
    return fn

def sc_d(conn, rec):
    fr = hs(conn, rec)
    fr.read_until_eof(timeout=6)

def sc_e(conn, rec):
    fr = hs(conn, rec)
    time.sleep(1.2)
    conn.sendall(sframe(1, b"e1"))
    time.sleep(0.4)
    conn.close()
    rec.ev("server-closed")

def sc_w(conn, rec):
    fr = hs(conn, rec)
    conn.sendall(sframe(1, b"wss1"))
    fr.read_until_eof(timeout=2)
    conn.sendall(sframe(8, close_payload(1000, b"bye")))
    fr.read_until_eof(timeout=4)

def make_f(variant, then=None):
    def fn(conn, rec):
        head = read_head(conn, rec)
        if head is None:
            return
        send101(conn, head, variant)
        if then == "pipeline":
            conn.sendall(sframe(1, b"pipe1"))
        fr = FrameReader(conn, rec)
        fr.read_until_eof(timeout=4)
    return fn

def sc_f_eof(conn, rec):
    rec.ev("accepted-then-close")
    conn.close()

def sc_g(conn, rec):
    fr = hs(conn, rec)
    fr.read()
    conn.sendall(sframe(1, b"g1"))
    fr.read_until_eof()

def sc_h(conn, rec):
    fr = hs(conn, rec)
    fr.read()
    conn.sendall(sframe(1, b"h1"))
    fr.read_until_eof()

def sc_contact(conn, rec):
    rec.ev("contacted")
    head = read_head(conn, rec)
    if head is not None:
        try:
            send101(conn, head, "valid")
        except OSError:
            pass
    time.sleep(0.5)

SCEN = {
    "a": sc_a, "b": sc_b, "d": sc_d, "d_bigwrite": sc_d, "e": sc_e,
    "c_masked": make_c([sframe(1, b"hello", masked=True)]),
    "c_rsv": make_c([sframe(1, b"hello", rsv=0x40)]),
    "c_nonmin126": make_c([sframe(1, b"hello", form=1)]),
    "c_nonmin127": make_c([sframe(1, b"y" * 100, form=2)]),
    "c_op3": make_c([sframe(3, b"hi")]),
    "c_fragping": make_c([sframe(9, b"pp", fin=0)]),
    "c_contfirst": make_c([sframe(0, b"x")]),
    "c_badutf8": make_c([sframe(1, b"\xff\xfe")]),
    "c_oversize": make_c([sframe(2, b"z" * 20)]),
    "c_close1": make_c([sframe(8, b"\x03")]),
    "c_close1006": make_c([sframe(8, close_payload(1006))]),
    "c_close1015": make_c([sframe(8, close_payload(1015))]),
    "c_close2000": make_c([sframe(8, close_payload(2000))]),
    "c_closereason": make_c([sframe(8, close_payload(1000, b"\xff"))]),
    "c_fragtext": make_c([sframe(1, b"he", fin=0), sframe(0, b"llo")]),
    "c_datafrag": make_c([sframe(1, b"he", fin=0), sframe(2, b"x")]),
    "c_cumover": make_c([sframe(1, b"12345678", fin=0), sframe(0, b"abcdefgh")]),
    "c_ping126": make_c([sframe(9, b"p" * 126)]),
    "c_maxlen0": make_c([sframe(1, b"hello")]),
    "c_partial_eof": make_c([b"\x81\x05he"], close_after=True),
    "c_eof": make_c([], close_after=True),
    "c_big70000": make_c([sframe(2, bytes(i % 251 for i in range(70000)))], close_after=True),
    "c_pingpong": make_c([sframe(9, b"pp") + sframe(10, b"zz") + sframe(1, b"end")]),
    "c_limit_eq": make_c([sframe(2, b"q" * 4096)]),
    "c_limit_plus": make_c([sframe(2, b"q" * 4097)]),
    "c_close1014": make_c([sframe(8, close_payload(1014, b"bye"))]),
    "c_close4999": make_c([sframe(8, close_payload(4999))]),
    "c_close5000": make_c([sframe(8, close_payload(5000))]),
    "c_close0": make_c([sframe(8, b"")]),
    "c_badutf8_overlong": make_c([sframe(1, b"\xc0\x80")]),
    "c_len127high": make_c([b"\x82\x7f\x80\x00\x00\x00\x00\x00\x00\x00"]),
    "c_rsv3": make_c([sframe(1, b"hello", rsv=0x10)]),
    "c_emptytext": make_c([sframe(1, b"")]),
    "c_fragping_mid": make_c([sframe(1, b"he", fin=0), sframe(9, b"p"), sframe(0, b"llo")]),
    "w": sc_w,
    "f_200": make_f("200"), "f_badaccept": make_f("badaccept"),
    "f_subaccept": make_f("subaccept"), "f_xwebsocket": make_f("xwebsocket"),
    "f_xupgrade": make_f("xupgrade"), "f_1010": make_f("1010"),
    "f_http10": make_f("http10"), "f_bighead": make_f("bighead"),
    "f_garbage": make_f("garbage"), "f_eof": sc_f_eof,
    "f_userinfo": make_f("valid"), "f_query": make_f("valid"),
    "f_ipv6": make_f("valid"), "f_localhost": make_f("valid"),
    "f_pipeline": make_f("valid", then="pipeline"),
    "f_pipeline_read": make_f("valid", then="pipeline"),
    "f_httpurl": sc_contact, "f_fragment": sc_contact,
    "f_closedport": sc_contact, "f_badport": sc_contact, "f_portabc": sc_contact,
    "g": sc_g, "h": sc_h, "h_wss": sc_contact, "h_empty": sc_contact,
    "h_badpath": sc_contact,
}

UNIX_SCEN = {"h", "h_wss", "h_empty", "h_badpath"}
V6_SCEN = {"f_ipv6"}

def serve(scenario, rec, ready):
    if scenario in UNIX_SCEN:
        path = "/tmp/wsc7.sock"
        try:
            os.unlink(path)
        except OSError:
            pass
        srv = socket.socket(socket.AF_UNIX, socket.SOCK_STREAM)
        srv.bind(path)
    elif scenario in V6_SCEN:
        srv = socket.socket(socket.AF_INET6, socket.SOCK_STREAM)
        srv.setsockopt(socket.SOL_SOCKET, socket.SO_REUSEADDR, 1)
        srv.bind(("::1", PORT, 0, 0))
    else:
        srv = socket.socket(socket.AF_INET, socket.SOCK_STREAM)
        srv.setsockopt(socket.SOL_SOCKET, socket.SO_REUSEADDR, 1)
        srv.bind(("127.0.0.1", PORT))
    srv.listen(1)
    srv.settimeout(15)
    ready.set()
    try:
        conn, _ = srv.accept()
        if scenario == "w":
            import ssl as _ssl
            _ctx = _ssl.SSLContext(_ssl.PROTOCOL_TLS_SERVER)
            _ctx.load_cert_chain("wsc7cert.pem", "wsc7key.pem")
            conn = _ctx.wrap_socket(conn, server_side=True)
    except (socket.timeout, TimeoutError, OSError):
        rec.ev("no-contact")
        srv.close()
        return
    try:
        SCEN[scenario](conn, rec)
    except (EOFError, OSError, socket.timeout, TimeoutError) as e:
        rec.ev(f"server-end:{type(e).__name__}")
    finally:
        try:
            conn.close()
        except OSError:
            pass
        srv.close()

def norm_head(head):
    if head is None:
        return None
    lines = []
    for line in head.split("\r\n"):
        if ":" in line and line.split(":", 1)[0].strip().lower() == "sec-websocket-key":
            line = line.split(":", 1)[0] + ": KEY"
        lines.append(line)
    return " | ".join(lines)

def run(binary, scenario):
    rec = Rec()
    ready = threading.Event()
    t = threading.Thread(target=serve, args=(scenario, rec, ready), daemon=True)
    t.start()
    ready.wait(5)
    try:
        p = subprocess.run([binary], capture_output=True, timeout=14)
        out = p.stdout.decode("latin1")
        rc = p.returncode
        err = p.stderr.decode("latin1")[:300]
    except subprocess.TimeoutExpired as e:
        out = (e.stdout or b"").decode("latin1")
        rc = "TIMEOUT"
        err = ""
    t.join(6)
    print(f"== {scenario} rc={rc}")
    for line in out.strip().split("\n"):
        if line.strip():
            print(f"  {line.strip()}")
    if err.strip():
        print(f"  stderr: {err.strip()[:200]}")
    print(f"  head: {norm_head(rec.head)}")
    for f in rec.frames:
        fin, op, form, masked, ln, sm, head = f
        print(f"  frame fin={fin} op={op} form={form} masked={int(masked)} len={ln} sum={sm} head={head!r}")
    for e in rec.events:
        print(f"  ev: {e}")
    sys.stdout.flush()

def main():
    binary = sys.argv[1]
    for scenario in sys.argv[2:]:
        run(binary, scenario)

if __name__ == "__main__":
    main()
