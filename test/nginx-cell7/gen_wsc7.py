#!/usr/bin/env python3
# Generator for cell7 client websocket v2 differential probes.
# Emits wsc7<name>.sa client programs. Each step prints one line:
#   S<idx>=<status> [op=<op> len=<len> sum=<bytesum>] [ev=<events>] [wr=<written>]
import os

OUT = os.path.dirname(os.path.abspath(__file__))
PORT = 18095

HEADER = """@extern sa_http_client_new_v2(use_tls: u8, &ca: ptr, ca_len: u64, &out: ptr) -> u32
@extern sa_http_client_req_new_v2(client: ptr, method: u8, &url: ptr, url_len: u64, &out_req: ptr) -> u32
@extern sa_http_client_req_add_header_v2(req: ptr, &key: ptr, key_len: u64, &value: ptr, value_len: u64) -> u32
@extern sa_http_client_websocket_connect_v2(client: ptr, &url: ptr, url_len: u64, timeout_ms: u32, &out_ws: ptr) -> u32
@extern sa_http_client_websocket_connect_unix_v2(client: ptr, &socket_path: ptr, socket_path_len: u64, &url: ptr, url_len: u64, timeout_ms: u32, &out_ws: ptr) -> u32
@extern sa_http_client_req_websocket_connect_v2(req: ptr, timeout_ms: u32, &out_ws: ptr) -> u32
@extern sa_http_client_req_websocket_connect_unix_v2(req: ptr, &socket_path: ptr, socket_path_len: u64, timeout_ms: u32, &out_ws: ptr) -> u32
@extern sa_http_websocket_poll_v2(ws: ptr, interests: u32, timeout_ms: u32, &out_events: ptr) -> u32
@extern sa_http_websocket_read_v2(ws: ptr, max_len: u64, &out_op: ptr, &out_ptr: ptr, &out_len: ptr) -> u32
@extern sa_http_websocket_write_v2(ws: ptr, opcode: u8, &data: ptr, data_len: u64, &out_written: ptr) -> u32
@extern sa_http_websocket_close_v2(ws: ptr, code: u16, &reason: ptr, reason_len: u64) -> u32
@extern sa_http_websocket_free_v2(ws: ptr) -> u32
@extern sa_print_bytes(&msg: ptr, len: u64) -> void

@pnum(n: i64) -> i64:
L_E:
    q = div n, 10
    z = eq q, 0
    br z -> L_D, L_R
L_R:
    !z
    r = call @pnum(q)
    !q
    !r
    jmp L_D2
L_D:
    !z
    !q
L_D2:
    q2 = div n, 10
    t = mul q2, 10
    !q2
    d = sub n, t
    !t
    !n
    ch = add d, 48
    !d
    buf = stack_alloc 8
    store buf+0, ch as u8
    !ch
    call @sa_print_bytes(&buf, 1)
    return 0

@main() -> i32:
L_ENTRY:
    cslot = alloc 8
    wslot = alloc 8
    qslot = alloc 8
    eslot = alloc 8
    oslot = alloc 8
    pslot = alloc 8
    lslot = alloc 8
    xslot = alloc 8
    nc = call @sa_http_client_new_v2(0, &MSG, 0, &cslot)
    !nc
    client = load cslot+0 as ptr
    ws = 0 as ptr
"""

FOOTER = """    !ws
    !client
    !cslot
    !wslot
    !qslot
    !eslot
    !oslot
    !pslot
    !lslot
    !xslot
    call @sa_print_bytes(&DONE, 5)
    return 0
"""

class Gen:
    def __init__(self, name, consts):
        self.name = name
        self.lines = []
        self.idx = 0
        self.uid = 0
        self.consts = consts  # dict name->bytes (utf8-safe text) or ('raw', bytes)
    def u(self):
        self.uid += 1
        return self.uid
    def emit(self, s):
        self.lines.append(s)
    def step_prefix(self):
        self.idx += 1
        p = f"SP{self.idx}"
        self.consts[p] = f"S{self.idx}=".encode()
        self.emit(f"    call @sa_print_bytes(&{p}, {2 + len(str(self.idx))})")
        return self.idx
    def print_st(self, var):
        self.emit(f"    px = call @pnum({var})")
        self.emit("    !px")
    def newline(self):
        self.emit("    call @sa_print_bytes(&NL, 1)")
    def connect(self, urlname, urllen):
        self.step_prefix()
        self.emit(f"    st = call @sa_http_client_websocket_connect_v2(client, &{urlname}, {urllen}, 5000, &wslot)")
        self.emit("    st = and st, 255")
        self.emit("    ws = load wslot+0 as ptr")
        self.print_st("st")
        self.emit("    !st")
        self.newline()
    def connect_tls(self, urlname, urllen, capathname, capathlen):
        self.step_prefix()
        self.emit(f"    nc2 = call @sa_http_client_new_v2(1, &{capathname}, {capathlen}, &xslot)")
        self.emit("    !nc2")
        self.emit("    tclient = load xslot+0 as ptr")
        self.emit(f"    st = call @sa_http_client_websocket_connect_v2(tclient, &{urlname}, {urllen}, 5000, &wslot)")
        self.emit("    st = and st, 255")
        self.emit("    ws = load wslot+0 as ptr")
        self.emit("    !tclient")
        self.print_st("st")
        self.emit("    !st")
        self.newline()
    def connect_unix(self, sockname, socklen, urlname, urllen):
        self.step_prefix()
        self.emit(f"    st = call @sa_http_client_websocket_connect_unix_v2(client, &{sockname}, {socklen}, &{urlname}, {urllen}, 5000, &wslot)")
        self.emit("    st = and st, 255")
        self.emit("    ws = load wslot+0 as ptr")
        self.print_st("st")
        self.emit("    !st")
        self.newline()
    def req_connect(self, urlname, urllen, headers):
        # headers: list of (kname,klen,vname,vlen) const names
        self.step_prefix()
        self.emit(f"    rq = call @sa_http_client_req_new_v2(client, 1, &{urlname}, {urllen}, &qslot)")
        self.emit("    rq = and rq, 255")
        self.print_st("rq")
        self.emit("    !rq")
        self.newline()
        self.emit("    req = load qslot+0 as ptr")
        for (kn, kl, vn, vl) in headers:
            self.step_prefix()
            self.emit(f"    st = call @sa_http_client_req_add_header_v2(req, &{kn}, {kl}, &{vn}, {vl})")
            self.emit("    st = and st, 255")
            self.print_st("st")
            self.emit("    !st")
            self.newline()
        self.step_prefix()
        self.emit("    st = call @sa_http_client_req_websocket_connect_v2(req, 5000, &wslot)")
        self.emit("    st = and st, 255")
        self.emit("    ws = load wslot+0 as ptr")
        self.print_st("st")
        self.emit("    !st")
        self.newline()
    def poll(self, interests, timeout):
        self.step_prefix()
        self.emit(f"    st = call @sa_http_websocket_poll_v2(ws, {interests}, {timeout}, &eslot)")
        self.emit("    st = and st, 255")
        self.print_st("st")
        self.emit("    !st")
        self.emit("    call @sa_print_bytes(&EVP, 4)")
        self.emit("    ev = load eslot+0 as u32")
        self.emit("    ev = and ev, 255")
        self.print_st("ev")
        self.emit("    !ev")
        self.newline()
    def read(self, max_len):
        i = self.step_prefix()
        u = self.u()
        self.emit(f"    st = call @sa_http_websocket_read_v2(ws, {max_len}, &oslot, &pslot, &lslot)")
        self.emit("    st = and st, 255")
        self.print_st("st")
        self.emit("    !st")
        self.emit("    call @sa_print_bytes(&OPP, 4)")
        self.emit("    op = load oslot+0 as u32")
        self.emit("    op = and op, 255")
        self.print_st("op")
        self.emit("    !op")
        self.emit("    call @sa_print_bytes(&LNP, 5)")
        self.emit("    ln = load lslot+0 as u64")
        self.print_st("ln")
        self.emit("    call @sa_print_bytes(&SMP, 5)")
        self.emit("    dp = load pslot+0 as ptr")
        self.emit("    sm = 0")
        self.emit("    ii = 0")
        self.emit(f"L_SUM{u}:")
        self.emit("    c1 = eq ii, ln")
        self.emit(f"    br c1 -> L_SUMD{u}, L_SUMG{u}")
        self.emit(f"L_SUMG{u}:")
        self.emit("    !c1")
        self.emit("    pp = ptr_add dp, ii")
        self.emit("    bv = load pp+0 as u8")
        self.emit("    !pp")
        self.emit("    sm = add sm, bv")
        self.emit("    !bv")
        self.emit("    ii = add ii, 1")
        self.emit(f"    jmp L_SUM{u}")
        self.emit(f"L_SUMD{u}:")
        self.emit("    !c1")
        self.emit("    !ii")
        self.emit("    !dp")
        self.emit("    !ln")
        self.print_st("sm")
        self.emit("    !sm")
        self.newline()
    def write(self, op, dataname, datalen):
        self.step_prefix()
        self.emit(f"    st = call @sa_http_websocket_write_v2(ws, {op}, &{dataname}, {datalen}, &xslot)")
        self.emit("    st = and st, 255")
        self.print_st("st")
        self.emit("    !st")
        self.emit("    call @sa_print_bytes(&WRP, 4)")
        self.emit("    wr = load xslot+0 as u64")
        self.print_st("wr")
        self.emit("    !wr")
        self.newline()
    def write_raw(self, op, data):
        # data: bytes; build buffer via stores (len <= 1024)
        u = self.u()
        self.emit(f"    wb{u} = alloc {max(len(data),8)}")
        for j, b in enumerate(data):
            self.emit(f"    pp{u} = ptr_add wb{u}, {j}")
            self.emit(f"    store pp{u}+0, {b} as u8")
            self.emit(f"    !pp{u}")
        self.step_prefix()
        self.emit(f"    st = call @sa_http_websocket_write_v2(ws, {op}, &wb{u}, {len(data)}, &xslot)")
        self.emit("    st = and st, 255")
        self.print_st("st")
        self.emit("    !st")
        self.emit("    call @sa_print_bytes(&WRP, 4)")
        self.emit("    wr = load xslot+0 as u64")
        self.print_st("wr")
        self.emit("    !wr")
        self.emit(f"    !wb{u}")
        self.newline()
    def write_fill(self, op, byte, n):
        u = self.u()
        self.emit(f"    wb{u} = alloc {n}")
        self.emit(f"    ii{u} = 0")
        self.emit(f"L_F{u}:")
        self.emit(f"    c1 = eq ii{u}, {n}")
        self.emit(f"    br c1 -> L_FD{u}, L_FG{u}")
        self.emit(f"L_FG{u}:")
        self.emit("    !c1")
        self.emit(f"    pp{u} = ptr_add wb{u}, ii{u}")
        self.emit(f"    store pp{u}+0, {byte} as u8")
        self.emit(f"    !pp{u}")
        self.emit(f"    ii{u} = add ii{u}, 1")
        self.emit(f"    jmp L_F{u}")
        self.emit(f"L_FD{u}:")
        self.emit("    !c1")
        self.emit(f"    !ii{u}")
        self.step_prefix()
        self.emit(f"    st = call @sa_http_websocket_write_v2(ws, {op}, &wb{u}, {n}, &xslot)")
        self.emit("    st = and st, 255")
        self.print_st("st")
        self.emit("    !st")
        self.emit("    call @sa_print_bytes(&WRP, 4)")
        self.emit("    wr = load xslot+0 as u64")
        self.print_st("wr")
        self.emit("    !wr")
        self.emit(f"    !wb{u}")
        self.newline()
    def close(self, code, rname, rlen):
        self.step_prefix()
        self.emit(f"    st = call @sa_http_websocket_close_v2(ws, {code}, &{rname}, {rlen})")
        self.emit("    st = and st, 255")
        self.print_st("st")
        self.emit("    !st")
        self.newline()
    def close_raw(self, code, data):
        u = self.u()
        self.emit(f"    rb{u} = alloc {max(len(data),8)}")
        for j, b in enumerate(data):
            self.emit(f"    pp{u} = ptr_add rb{u}, {j}")
            self.emit(f"    store pp{u}+0, {b} as u8")
            self.emit(f"    !pp{u}")
        self.step_prefix()
        self.emit(f"    st = call @sa_http_websocket_close_v2(ws, {code}, &rb{u}, {len(data)})")
        self.emit("    st = and st, 255")
        self.print_st("st")
        self.emit("    !st")
        self.emit(f"    !rb{u}")
        self.newline()
    def free(self):
        self.step_prefix()
        self.emit("    st = call @sa_http_websocket_free_v2(ws)")
        self.emit("    st = and st, 255")
        self.print_st("st")
        self.emit("    !st")
        self.newline()
    def render(self):
        out = []
        for k, v in self.consts.items():
            s = v.decode('utf-8')
            s = s.replace('\\', '\\\\').replace('"', '\\"')
            s = s.replace('\n', '\\n').replace('\r', '\\r').replace('\t', '\\t')
            out.append(f'@const {k} = utf8:"{s}"')
        out.append(HEADER)
        out.extend(self.lines)
        out.append(FOOTER)
        return "\n".join(out) + "\n"

def base_consts():
    return {
        "MSG": b"hello",
        "NL": b"\n",
        "DONE": b"DONE\n",
        "EVP": b" ev=",
        "OPP": b" op=",
        "LNP": b" len=",
        "SMP": b" sum=",
        "WRP": b" wr=",
        "URL": f"ws://127.0.0.1:{PORT}/chat".encode(),
        "HI": b"hi",
        "BYE": b"bye",
        "SRV": b"srv",
        "BIN300": b"x" * 300,
        "PING1": b"p1",
    }

def url_len(name, consts):
    return len(consts[name])

scenarios = {}

def sc(name):
    def deco(fn):
        scenarios[name] = fn
        return fn
    return deco

@sc("a")
def _a(g):
    g.connect("URL", url_len("URL", g.consts))
    g.poll(1, 0)
    g.read(4096)          # would_block expected (server delays)
    g.poll(1, 5000)
    g.read(4096)          # text hello
    g.write(1, "HI", 2)
    g.write(2, "BIN300", 300)
    g.write(9, "PING1", 2)
    g.poll(1, 5000)
    g.read(4096)          # pong consumed, then text after-pong
    g.close(1000, "BYE", 3)
    g.write(1, "HI", 2)   # after close_sent
    g.poll(1, 5000)
    g.read(4096)          # server sends text late then close
    g.read(4096)          # close -> 2
    g.close(1000, "BYE", 3)
    g.poll(1, 0)
    g.free()

@sc("b")
def _b(g):
    g.connect("URL", url_len("URL", g.consts))
    g.read(4096)          # pipelined text+close+text in one segment: text
    g.read(4096)          # close -> 2, echo recorded
    g.read(4096)          # pipelined text after close (GT quirk?)
    g.write(1, "HI", 2)
    g.close(1000, "BYE", 3)
    g.poll(1, 0)
    g.free()

def invalid_sc(name, max_len=4096, reads=1):
    def fn(g):
        g.connect("URL", url_len("URL", g.consts))
        g.poll(1, 5000)
        for _ in range(reads):
            g.read(max_len)
        g.poll(1, 0)
        g.free()
    scenarios[name] = fn

invalid_sc("c_masked")
invalid_sc("c_rsv")
invalid_sc("c_nonmin126")
invalid_sc("c_nonmin127")
invalid_sc("c_op3")
invalid_sc("c_fragping")
invalid_sc("c_contfirst")
invalid_sc("c_badutf8", reads=2)
invalid_sc("c_oversize", max_len=10)
invalid_sc("c_close1")
invalid_sc("c_close1006")
invalid_sc("c_close1015")
invalid_sc("c_close2000")
invalid_sc("c_closereason")
invalid_sc("c_fragtext")
invalid_sc("c_datafrag")
invalid_sc("c_cumover", max_len=10)
invalid_sc("c_ping126")
invalid_sc("c_maxlen0", max_len=0)
invalid_sc("c_partial_eof")
invalid_sc("c_eof")
@sc("c_big70000")
def _cbig(g):
    g.connect("URL", url_len("URL", g.consts))
    g.poll(1, 5000)
    g.read(100000)
    g.poll(1, 5000)
    g.read(100000)
    g.poll(1, 0)
    g.free()
invalid_sc("c_pingpong")
invalid_sc("c_limit_eq")
invalid_sc("c_limit_plus")
invalid_sc("c_close1014")
invalid_sc("c_close4999")
invalid_sc("c_close5000")
invalid_sc("c_close0")
invalid_sc("c_badutf8_overlong", reads=2)
invalid_sc("c_len127high")
invalid_sc("c_rsv3")
invalid_sc("c_emptytext")
invalid_sc("c_fragping_mid")

@sc("w")
def _w(g):
    g.consts["URL"] = f"wss://localhost:{PORT}/chat".encode()
    g.consts["CAPATH"] = b"wsc7cert.pem"
    g.connect_tls("URL", url_len("URL", g.consts), "CAPATH", 12)
    g.poll(1, 5000)
    g.read(4096)
    g.write(1, "HI", 2)
    g.poll(1, 5000)
    g.read(4096)
    g.free()

@sc("d")
def _d(g):
    g.connect("URL", url_len("URL", g.consts))
    g.write(3, "HI", 2)
    g.write(8, "HI", 2)
    g.write_fill(9, 112, 126)
    g.write_raw(1, b"\xff\xfe")
    g.write_raw(1, "héllo".encode())
    g.write(2, "HI", 2)
    g.close(1015, "BYE", 3)
    g.close(2000, "BYE", 3)
    g.close(999, "BYE", 3)
    g.close(1004, "BYE", 3)
    g.close_fill_reason()
    g.close_raw(1000, b"\xff")
    g.close(3000, "BYE", 3)
    g.close(3000, "BYE", 3)
    g.write(1, "HI", 2)
    g.free()

def _close_fill_reason(self):
    u = self.u()
    self.emit(f"    rb{u} = alloc 124")
    self.emit(f"    ii{u} = 0")
    self.emit(f"L_F{u}:")
    self.emit(f"    c1 = eq ii{u}, 124")
    self.emit(f"    br c1 -> L_FD{u}, L_FG{u}")
    self.emit(f"L_FG{u}:")
    self.emit("    !c1")
    self.emit(f"    pp{u} = ptr_add rb{u}, ii{u}")
    self.emit(f"    store pp{u}+0, 114 as u8")
    self.emit(f"    !pp{u}")
    self.emit(f"    ii{u} = add ii{u}, 1")
    self.emit(f"    jmp L_F{u}")
    self.emit(f"L_FD{u}:")
    self.emit("    !c1")
    self.emit(f"    !ii{u}")
    self.step_prefix()
    self.emit(f"    st = call @sa_http_websocket_close_v2(ws, 1000, &rb{u}, 124)")
    self.emit("    st = and st, 255")
    self.print_st("st")
    self.emit("    !st")
    self.emit(f"    !rb{u}")
    self.newline()
Gen.close_fill_reason = _close_fill_reason

@sc("d_bigwrite")
def _db(g):
    g.connect("URL", url_len("URL", g.consts))
    g.step_prefix()
    g.emit("    st = call @sa_http_websocket_write_v2(ws, 2, &HI, 16777217, &xslot)")
    g.emit("    st = and st, 255")
    g.print_st("st")
    g.emit("    !st")
    g.newline()
    g.free()

@sc("e")
def _e(g):
    g.connect("URL", url_len("URL", g.consts))
    g.poll(0, 0)
    g.poll(4, 0)
    g.poll(7, 0)
    g.poll(3, 0)
    g.poll(1, 0)
    g.poll(1, 300)
    g.poll(2, 0)
    g.poll(1, 5000)   # server sends text after delay
    g.poll(3, 0)      # buffered + writable
    g.read(4096)
    g.poll(1, 5000)   # server closes TCP -> HUP
    g.poll(3, 0)
    g.read(4096)
    g.free()

def connect_sc(name, urlbytes, server=True):
    def fn(g):
        g.consts["U2"] = urlbytes
        g.connect("U2", len(urlbytes))
        g.free()
    scenarios[name] = fn

connect_sc("f_200", f"ws://127.0.0.1:{PORT}/chat".encode())
connect_sc("f_badaccept", f"ws://127.0.0.1:{PORT}/chat".encode())
connect_sc("f_subaccept", f"ws://127.0.0.1:{PORT}/chat".encode())
connect_sc("f_xwebsocket", f"ws://127.0.0.1:{PORT}/chat".encode())
connect_sc("f_xupgrade", f"ws://127.0.0.1:{PORT}/chat".encode())
connect_sc("f_1010", f"ws://127.0.0.1:{PORT}/chat".encode())
connect_sc("f_http10", f"ws://127.0.0.1:{PORT}/chat".encode())
connect_sc("f_closedport", b"ws://127.0.0.1:9/x")
connect_sc("f_eof", f"ws://127.0.0.1:{PORT}/chat".encode())
connect_sc("f_bighead", f"ws://127.0.0.1:{PORT}/chat".encode())
connect_sc("f_garbage", f"ws://127.0.0.1:{PORT}/chat".encode())
connect_sc("f_httpurl", f"http://127.0.0.1:{PORT}/chat".encode())
connect_sc("f_fragment", f"ws://127.0.0.1:{PORT}/chat#frag".encode())
connect_sc("f_badport", b"ws://127.0.0.1:99999/x")
connect_sc("f_portabc", b"ws://127.0.0.1:abc/x")
connect_sc("f_userinfo", f"ws://user@127.0.0.1:{PORT}/chat".encode())
connect_sc("f_query", f"ws://127.0.0.1:{PORT}?x=1".encode())
connect_sc("f_pipeline", f"ws://127.0.0.1:{PORT}/chat".encode())
connect_sc("f_ipv6", f"ws://[::1]:{PORT}/chat".encode())
connect_sc("f_localhost", f"ws://localhost:{PORT}/chat".encode())

@sc("f_pipeline_read")
def _fp(g):
    g.connect("URL", url_len("URL", g.consts))
    g.poll(1, 5000)
    g.read(4096)  # frame pipelined in same segment as 101 head
    g.free()

@sc("g")
def _g(g):
    g.consts["HK1"] = b"X-Custom"
    g.consts["HV1"] = b"bear"
    g.consts["HK2"] = b"Sec-WebSocket-Key"
    g.consts["HV2"] = b"AAAAAAAAAAAAAAAAAAAAAA=="
    g.consts["HK3"] = b"Host"
    g.consts["HV3"] = b"evil.example"
    g.req_connect("URL", url_len("URL", g.consts), [
        ("HK1", 8, "HV1", 4), ("HK2", 17, "HV2", 24), ("HK3", 4, "HV3", 12)])
    g.write(1, "HI", 2)
    g.poll(1, 5000)
    g.read(4096)
    g.free()

@sc("h")
def _h(g):
    g.consts["SOCK"] = b"/tmp/wsc7.sock"
    g.connect_unix("SOCK", 14, "URL", url_len("URL", g.consts))
    g.write(1, "HI", 2)
    g.poll(1, 5000)
    g.read(4096)
    g.free()

@sc("h_badpath")
def _hb(g):
    g.consts["SOCK"] = b"/tmp/wsc7-no-such.sock"
    g.connect_unix("SOCK", 22, "URL", url_len("URL", g.consts))
    g.free()

@sc("h_wss")
def _hw(g):
    g.consts["SOCK"] = b"/tmp/wsc7.sock"
    g.consts["U2"] = f"wss://127.0.0.1:{PORT}/chat".encode()
    g.connect_unix("SOCK", 14, "U2", len(g.consts["U2"]))
    g.free()

@sc("h_empty")
def _he(g):
    g.consts["SOCK"] = b"/tmp/wsc7.sock"
    g.connect_unix("SOCK", 0, "URL", url_len("URL", g.consts))
    g.free()

def main():
    for name, fn in scenarios.items():
        g = Gen(name, base_consts())
        fn(g)
        path = os.path.join(OUT, f"wsc7{name}.sa")
        with open(path, "w") as f:
            f.write(g.render())
        print("wrote", path)

if __name__ == "__main__":
    main()
