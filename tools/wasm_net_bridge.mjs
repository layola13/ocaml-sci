// Socket worker bridge for tools/wasm_net_host.mjs (split out in
// wasm unit 32 so the core can start the bridge before main runs:
// worker isolate boot is 70-120ms and overlaps program execution
// up to the first rpc). Real sockets live in a worker thread; the
// wasm main thread blocks in Atomics.wait while the worker does
// async net I/O and answers over a SharedArrayBuffer (half-duplex
// JSON, payloads base64, chunked at 1 MiB). The main thread wakes
// the worker with postMessage after writing the request (unit 90:
// the old 1 ms flag poll put a ~1.2 ms floor under every rpc);
// a 50 ms interval remains as a lost-wake fallback.
// Atomics.waitAsync does not wake on notify under Node 24 workers
// (verified), and a blocking wait would stall its socket events.
//
// Blocking ops are capped (default 120 s, WASM_NET_TIMEOUT_MS)
// where interp would block forever; on cap the bridge is torn
// down and the op fails loud instead of hanging the host.
import { Worker } from "node:worker_threads";

export const CHUNK = 1024 * 1024;
// Unit 90c: binary side channel in the SAB. JSON lives at 64..BIN_OFF;
// a top-level base64 `data` field over the threshold travels raw at
// BIN_OFF instead (JSON stringify/parse of a 683 KiB string cost
// ~2.2 ms per 512 KiB op). Host API unchanged (still base64).
export const BIN_OFF = 4 * 1024 * 1024;
const BIN_MIN_B64 = 8192;
export const BLOCK_CAP_MS = Number(process.env.WASM_NET_TIMEOUT_MS ?? 120000);

const WORKER_SRC = `
const { workerData, parentPort } = require("node:worker_threads");
const net = require("node:net");
const dgram = require("node:dgram");
const tls = require("node:tls");
const dns = require("node:dns");
const i32 = new Int32Array(workerData.sab);
const u8 = new Uint8Array(workerData.sab);
let nextId = 1;
const conns = new Map();   // id -> {sock, buf, eof, err, waiters:[]}
const servers = new Map(); // id -> {srv, queue:[], waiters:[], err}
const udps = new Map();    // id -> {sock, queue:[], waiters:[], peer}
const procs = new Map();   // id -> child process entry (unit 41)
const addrOf = (a) => a && a.address !== undefined
  ? { address: a.address, port: a.port, family: a.family } : null;
function wake(c) { const w = c.waiters.splice(0); for (const f of w) f(); }
function addConn(sock, paths = {}) {
  const id = nextId++;
  const c = { sock, buf: Buffer.alloc(0), eof: false, err: null, waiters: [],
              localPath: paths.localPath ?? null,
              peerPath: paths.peerPath ?? null };
  conns.set(id, c);
  sock.on("data", (d) => { c.buf = Buffer.concat([c.buf, d]); wake(c); });
  sock.on("end", () => { c.eof = true; c.graceful = true; wake(c); });
  sock.on("error", (e) => { c.err = e; c.eof = true; wake(c); });
  sock.on("close", () => { c.eof = true; wake(c); });
  // Paused until first read/poll so a later tls_upgrade/
  // tls_accept sees the raw stream from byte 0 (ClientHello
  // must not land in c.buf; node TLSSocket cannot take it back)
  sock.pause();
  return id;
}
function waitFor(c, pred, timeoutMs) {
  return new Promise((resolve) => {
    if (pred()) return resolve(true);
    let timer = null;
    const check = () => {
      if (pred()) { if (timer) clearTimeout(timer); resolve(true); }
      else c.waiters.push(check);
    };
    if (timeoutMs >= 0)
      timer = setTimeout(() => resolve(pred()), timeoutMs);
    c.waiters.push(check);
  });
}
const errResp = (e) => ({ error: e.code || "EIO", message: String(e.message || e) });
// Unix datagram: node has no unix dgram and no FFI, so a python3
// helper subprocess owns those sockets (JSON lines, base64 paths).
const UDGRAM_PY = \`
import socket, sys, json, base64, select, os
socks = {}
def b64e(b):
    return base64.b64encode(b).decode() if b is not None else None
def b64d(s):
    return base64.b64decode(s) if s is not None else None
def addr_bytes(a):
    if a is None: return None
    if isinstance(a, bytes): return a
    return os.fsencode(a)
for line in sys.stdin:
    req = json.loads(line)
    op = req["op"]
    try:
        if op == "unbound":
            s = socket.socket(socket.AF_UNIX, socket.SOCK_DGRAM)
            socks[req["id"]] = s
            out = {}
        elif op == "bind":
            s = socket.socket(socket.AF_UNIX, socket.SOCK_DGRAM)
            s.bind(b64d(req["path"]))
            socks[req["id"]] = s
            out = {}
        elif op == "pair":
            a, b = socket.socketpair(socket.AF_UNIX, socket.SOCK_DGRAM)
            socks[req["left"]] = a
            socks[req["right"]] = b
            out = {}
        elif op == "connect":
            socks[req["id"]].connect(b64d(req["path"]))
            out = {}
        elif op == "send":
            data = b64d(req["data"])
            if req.get("path") is not None:
                n = socks[req["id"]].sendto(data, b64d(req["path"]))
            else:
                n = socks[req["id"]].send(data)
            out = {"n": n}
        elif op == "recv":
            s = socks[req["id"]]
            timeout = req["timeoutMs"] / 1000.0
            r, _, _ = select.select([s], [], [], timeout)
            if not r:
                out = {"timeout": True}
            else:
                flags = socket.MSG_PEEK if req.get("peek") else 0
                data, peer = s.recvfrom(req["max"], flags)
                out = {"data": b64e(data), "peer": b64e(addr_bytes(peer))}
        elif op == "recv_multi":
            s = socks[req["id"]]
            timeout = req["timeoutMs"] / 1000.0
            r, _, _ = select.select([s], [], [], timeout)
            if not r:
                out = {"timeout": True, "msgs": []}
            else:
                msgs = []
                while len(msgs) < req["maxMsgs"]:
                    if msgs:
                        r, _, _ = select.select([s], [], [], 0)
                        if not r: break
                    data, peer = s.recvfrom(req["slot"])
                    msgs.append({"data": b64e(data),
                                 "peer": b64e(addr_bytes(peer))})
                out = {"msgs": msgs}
        elif op == "poll":
            ids = [it["id"] for it in req["items"]]
            timeout = req["timeoutMs"] / 1000.0
            r, w, _ = select.select([socks[i] for i in ids],
                                    [socks[i] for i in ids], [], timeout)
            events = []
            for it in req["items"]:
                ev = 0
                if socks[it["id"]] in r: ev |= 1
                if socks[it["id"]] in w: ev |= 2
                events.append(ev & it["interests"])
            out = {"events": events}
        elif op == "shutdown":
            how = {0: socket.SHUT_RD, 1: socket.SHUT_WR}.get(
                req["how"], socket.SHUT_RDWR)
            socks[req["id"]].shutdown(how)
            out = {}
        elif op == "local":
            out = {"path": b64e(addr_bytes(socks[req["id"]].getsockname()))}
        elif op == "peer":
            out = {"path": b64e(addr_bytes(socks[req["id"]].getpeername()))}
        elif op == "close":
            s = socks.pop(req["id"], None)
            if s is not None: s.close()
            out = {}
        else:
            out = {"error": "EINVAL", "message": "unknown udgram op"}
    except OSError as e:
        out = {"error": e.errno and __import__("errno").errorcode.get(
            e.errno, "EIO") or "EIO", "message": str(e)}
    sys.stdout.write(json.dumps(out) + "\\\\n")
    sys.stdout.flush()
\`;
let udgramProc = null;
let udgramBuf = "";
let udgramWaiters = [];
let udgramChain = Promise.resolve();
function udgramCall(req) {
  const run = () => new Promise((resolve, reject) => {
    if (!udgramProc) {
      const { spawn } = require("node:child_process");
      udgramProc = spawn("python3", ["-u", "-c", UDGRAM_PY],
                         { stdio: ["pipe", "pipe", "inherit"] });
      udgramProc.stdout.on("data", (d) => {
        udgramBuf += d.toString("utf8");
        let idx;
        while ((idx = udgramBuf.indexOf("\\n")) >= 0) {
          const line = udgramBuf.slice(0, idx);
          udgramBuf = udgramBuf.slice(idx + 1);
          const w = udgramWaiters.shift();
          if (w) w(JSON.parse(line));
        }
      });
      udgramProc.on("error", (e) => {
        const w = udgramWaiters.shift();
        if (w) w({ error: "EIO", message: "python3 helper: " + e.message });
        udgramProc = null;
      });
      udgramProc.on("exit", () => { udgramProc = null; });
    }
    udgramWaiters.push(resolve);
    udgramProc.stdin.write(JSON.stringify(req) + "\\n");
  });
  udgramChain = udgramChain.then(run, run);
  return udgramChain;
}

// unit 67: keyring backend. Node has no FFI, so a persistent
// python3 ctypes helper dlopens libsecret-1 (SA_KEYRING_LIB
// override, same as interp keyring_stubs.c / sci
// sa_crypto_keyring.zig) and owns the secret_password_*_sync
// calls (schema org.sa.std.Keyring, attr key). Persistent so
// an in-memory fake libsecret fixture keeps state across
// calls within one program, like the interp process does.
const KEYRING_PY = \`
import sys, json, base64, ctypes, os
class Attr(ctypes.Structure):
    _fields_ = [("name", ctypes.c_char_p), ("type_", ctypes.c_int)]
class Schema(ctypes.Structure):
    _fields_ = [("name", ctypes.c_char_p), ("flags", ctypes.c_int),
                ("attributes", Attr * 32), ("reserved", ctypes.c_int),
                ("r", ctypes.c_void_p * 7)]
schema = Schema(b"org.sa.std.Keyring", 2, (Attr * 32)(Attr(b"key", 0)), 0)
loaded_path = None
ready = False
store_fn = lookup_fn = clear_fn = error_free_fn = g_free_fn = None
def ensure(path):
    global loaded_path, ready, store_fn, lookup_fn, clear_fn
    global error_free_fn, g_free_fn
    if loaded_path == path:
        return ready
    loaded_path = path
    ready = False
    store_fn = lookup_fn = clear_fn = error_free_fn = g_free_fn = None
    try:
        h = ctypes.CDLL(path)
    except OSError:
        return False
    try:
        store_fn = h.secret_password_store_sync
        lookup_fn = h.secret_password_lookup_sync
        clear_fn = h.secret_password_clear_sync
    except AttributeError:
        return False
    try:
        error_free_fn = h.g_error_free
        g_free_fn = h.g_free
    except AttributeError:
        try:
            glib = ctypes.CDLL("libglib-2.0.so.0")
            error_free_fn = glib.g_error_free
            g_free_fn = glib.g_free
        except (OSError, AttributeError):
            return False
    store_fn.restype = ctypes.c_int
    lookup_fn.restype = ctypes.c_void_p
    clear_fn.restype = ctypes.c_int
    error_free_fn.restype = None
    g_free_fn.restype = None
    ready = True
    return True
def b64d(s):
    return base64.b64decode(s) if s is not None else b""
for line in sys.stdin:
    req = json.loads(line)
    op = req["op"]
    try:
        if not ensure(req["lib"]):
            out = {"available": 0, "status": 8}
        elif op == "available":
            out = {"available": 1, "status": 0}
        elif op == "set":
            err = ctypes.c_void_p()
            key = b64d(req["key"])
            ok = store_fn(ctypes.byref(schema), b64d(req["collection"]),
                          key, b64d(req["secret"]), None,
                          ctypes.byref(err), b"key", key, None)
            if err:
                error_free_fn(err)
                out = {"status": 6}
            else:
                out = {"status": 0 if ok else 6}
        elif op == "get":
            err = ctypes.c_void_p()
            key = b64d(req["key"])
            found = lookup_fn(ctypes.byref(schema), None,
                              ctypes.byref(err), b"key", key, None)
            if err:
                error_free_fn(err)
                out = {"status": 6}
            elif not found:
                out = {"status": 3}
            else:
                secret = ctypes.string_at(found)
                g_free_fn(found)
                out = {"status": 0,
                       "secret": base64.b64encode(secret).decode()}
        elif op == "remove":
            err = ctypes.c_void_p()
            key = b64d(req["key"])
            ok = clear_fn(ctypes.byref(schema), None,
                          ctypes.byref(err), b"key", key, None)
            if err:
                error_free_fn(err)
                out = {"status": 6}
            else:
                out = {"status": 0 if ok else 3}
        else:
            out = {"status": 6}
    except Exception as e:
        out = {"status": 6, "message": str(e)}
    sys.stdout.write(json.dumps(out) + chr(10))
    sys.stdout.flush()
\`;
let keyringProc = null;
let keyringBuf = "";
let keyringWaiters = [];
let keyringChain = Promise.resolve();
function keyringCall(req) {
  const run = () => new Promise((resolve) => {
    if (!keyringProc) {
      const { spawn } = require("node:child_process");
      keyringProc = spawn("python3", ["-u", "-c", KEYRING_PY],
                          { stdio: ["pipe", "pipe", "inherit"] });
      keyringProc.stdout.on("data", (d) => {
        keyringBuf += d.toString("utf8");
        let idx;
        while ((idx = keyringBuf.indexOf("\\n")) >= 0) {
          const line = keyringBuf.slice(0, idx);
          keyringBuf = keyringBuf.slice(idx + 1);
          const w = keyringWaiters.shift();
          if (w) w(JSON.parse(line));
        }
      });
      keyringProc.on("error", (e) => {
        const w = keyringWaiters.shift();
        if (w) w({ available: 0, status: 8,
                   message: "python3 helper: " + e.message });
        keyringProc = null;
      });
      keyringProc.on("exit", () => { keyringProc = null; });
    }
    keyringWaiters.push(resolve);
    keyringProc.stdin.write(JSON.stringify(req) + "\\n");
  });
  keyringChain = keyringChain.then(run, run);
  return keyringChain;
}
// unit 85: pty backend. Node has no pty API, so a persistent
// python3 helper owns real ptys (os.openpty + fork/setsid/
// TIOCSCTTY/execvpe, mirroring interp pty_spawn; exec failure
// surfaces as child exit 127). No python3 -> spawn status 6.
const PTY_PY = \`
import sys, json, base64, os, fcntl, termios, struct, select, signal, errno
ptys = {}
next_id = 1
def b64d(s):
    return base64.b64decode(s) if s is not None else b""
for line in sys.stdin:
    req = json.loads(line)
    op = req["op"]
    try:
        if op == "spawn":
            file = b64d(req["file"])
            argv = [b64d(a) for a in req["argv"]]
            master, slave = os.openpty()
            try:
                fcntl.ioctl(master, termios.TIOCSWINSZ,
                            struct.pack("HHHH", req["rows"],
                                        req["cols"], 0, 0))
                pid = os.fork()
                if pid == 0:
                    try:
                        os.close(master)
                        os.setsid()
                        os.dup2(slave, 0)
                        os.dup2(slave, 1)
                        os.dup2(slave, 2)
                        if slave > 2:
                            os.close(slave)
                        try:
                            fcntl.ioctl(0, termios.TIOCSCTTY, 0)
                        except OSError:
                            pass
                        os.execvpe(file, argv, os.environ)
                    except BaseException:
                        pass
                    os._exit(127)
            except BaseException:
                os.close(master)
                os.close(slave)
                raise
            os.close(slave)
            wid = next_id
            next_id += 1
            ptys[wid] = {"master": master, "pid": pid}
            out = {"status": 0, "id": wid, "pid": pid}
        elif op == "read":
            p = ptys.get(req["id"])
            if p is None:
                out = {"status": 2}
            else:
                try:
                    data = os.read(p["master"], min(req["cap"], 65536))
                    out = {"status": 0,
                           "data": base64.b64encode(data).decode()}
                except OSError as e:
                    if e.errno in (errno.EIO, errno.EINTR):
                        out = {"status": 0, "data": ""}
                    else:
                        out = {"status": 6}
        elif op == "write":
            p = ptys.get(req["id"])
            if p is None:
                out = {"status": 2}
            else:
                data = b64d(req["data"])
                written = 0
                status = 0
                while written < len(data):
                    try:
                        n = os.write(p["master"], data[written:])
                    except OSError as e:
                        if e.errno == errno.EINTR:
                            continue
                        status = 6
                        break
                    if n <= 0:
                        status = 6
                        break
                    written += n
                out = {"status": status, "n": written}
        elif op == "poll":
            p = ptys.get(req["id"])
            if p is None:
                out = {"status": 2}
            else:
                po = select.poll()
                po.register(p["master"], select.POLLIN)
                try:
                    ev = po.poll(req["timeout_ms"])
                except OSError as e:
                    if e.errno == errno.EINTR:
                        out = {"status": 0, "events": 0}
                    else:
                        out = {"status": 6}
                else:
                    events = 0
                    for _, e in ev:
                        if e & select.POLLIN:
                            events |= 1
                        if e & (select.POLLHUP | select.POLLERR):
                            events |= 2
                    out = {"status": 0, "events": events}
        elif op == "resize":
            p = ptys.get(req["id"])
            if p is None:
                out = {"status": 2}
            else:
                fcntl.ioctl(p["master"], termios.TIOCSWINSZ,
                            struct.pack("HHHH", req["rows"],
                                        req["cols"], 0, 0))
                out = {"status": 0}
        elif op == "kill":
            p = ptys.get(req["id"])
            if p is None:
                out = {"status": 2}
            else:
                try:
                    os.kill(p["pid"], req["sig"])
                    out = {"status": 0}
                except OSError:
                    out = {"status": 6}
        elif op == "try_wait":
            p = ptys.get(req["id"])
            if p is None:
                out = {"status": 2}
            else:
                try:
                    wpid, st = os.waitpid(p["pid"], os.WNOHANG)
                except OSError:
                    out = {"status": 6}
                else:
                    if wpid == 0:
                        out = {"status": 0, "done": 0, "code": 0}
                    elif os.WIFEXITED(st):
                        out = {"status": 0, "done": 1,
                               "code": os.WEXITSTATUS(st)}
                    elif os.WIFSIGNALED(st):
                        out = {"status": 0, "done": 1,
                               "code": 128 + os.WTERMSIG(st)}
                    else:
                        out = {"status": 0, "done": 1, "code": st}
        elif op == "winsize":
            p = ptys.get(req["id"])
            if p is None:
                out = {"status": 2}
            else:
                raw = fcntl.ioctl(p["master"], termios.TIOCGWINSZ,
                                  struct.pack("HHHH", 0, 0, 0, 0))
                rows, cols, _, _ = struct.unpack("HHHH", raw)
                out = {"status": 0, "cols": cols, "rows": rows}
        elif op == "close":
            p = ptys.pop(req["id"], None)
            if p is None:
                out = {"status": 2}
            else:
                try:
                    os.close(p["master"])
                except OSError:
                    pass
                out = {"status": 0}
        else:
            out = {"status": 6}
    except Exception as e:
        out = {"status": 6, "message": str(e)}
    sys.stdout.write(json.dumps(out) + chr(10))
    sys.stdout.flush()
\`;
let ptyProc = null;
let ptyBuf = "";
let ptyWaiters = [];
let ptyChain = Promise.resolve();
function ptyCall(req) {
  const run = () => new Promise((resolve) => {
    if (!ptyProc) {
      const { spawn } = require("node:child_process");
      ptyProc = spawn("python3", ["-u", "-c", PTY_PY],
                      { stdio: ["pipe", "pipe", "inherit"] });
      ptyProc.stdout.on("data", (d) => {
        ptyBuf += d.toString("utf8");
        let idx;
        while ((idx = ptyBuf.indexOf("\\n")) >= 0) {
          const line = ptyBuf.slice(0, idx);
          ptyBuf = ptyBuf.slice(idx + 1);
          const w = ptyWaiters.shift();
          if (w) w(JSON.parse(line));
        }
      });
      ptyProc.on("error", (e) => {
        const w = ptyWaiters.shift();
        if (w) w({ status: 6, message: "python3 helper: " + e.message });
        ptyProc = null;
      });
      ptyProc.on("exit", () => { ptyProc = null; });
    }
    ptyWaiters.push(resolve);
    ptyProc.stdin.write(JSON.stringify(req) + "\\n");
  });
  ptyChain = ptyChain.then(run, run);
  return ptyChain;
}
let sshEngine = null;
let dtlsEngine = null;
async function handle(req) {
  if (req.op.startsWith("dtls_")) {
    // unit 50: DTLS 1.2 server engine (tools/wasm_dtls_bridge.cjs),
    // required lazily so non-dtls programs never parse it
    if (!dtlsEngine) dtlsEngine = require(workerData.dtlsPath);
    return dtlsEngine.handle(req,
      { udps, waitFor, allocId: () => nextId++ });
  }
  if (req.op.startsWith("ssh_")) {
    // unit 43: real SSH engine (tools/wasm_ssh_bridge.cjs),
    // required lazily so non-ssh programs never parse it
    if (!sshEngine) sshEngine = require(workerData.sshPath);
    return sshEngine.handle(req);
  }
  switch (req.op) {
    case "connect": {
      const sock = req.path
        ? net.connect(req.path)
        : req.tls
          ? tls.connect({ host: req.host, port: req.port,
                          servername: req.servername || req.host,
                          // unit 45: ws client wss verifies like
                          // interp (system roots + global CA files);
                          // plain http wss keeps legacy no-verify
                          rejectUnauthorized: !!req.verifyTls,
                          ...(req.verifyTls
                            ? { ca: [...tls.rootCertificates,
                                     ...(req.caPems || [])] }
                            : {}) })
          : net.connect(req.port, req.host);
      await new Promise((resolve, reject) => {
        const t = setTimeout(() => { sock.destroy(); reject(Object.assign(new Error("connect timeout"), { code: "ETIMEDOUT" })); }, req.timeoutMs);
        sock.once(req.tls ? "secureConnect" : "connect", () => { clearTimeout(t); resolve(); });
        sock.once("error", (e) => { clearTimeout(t); reject(e); });
      });
      const id = addConn(sock, req.path
        ? { peerPath: req.path } : {});
      return { id, local: addrOf(sock.localAddress !== undefined
                 ? { address: sock.localAddress, port: sock.localPort, family: sock.localFamily } : null),
               peer: addrOf(sock.remoteAddress !== undefined
                 ? { address: sock.remoteAddress, port: sock.remotePort, family: sock.remoteFamily } : null) };
    }
    case "listen": {
      const srv = net.createServer();
      const id = nextId++;
      const s = { srv, queue: [], waiters: [], err: null,
                  path: req.path ?? null };
      servers.set(id, s);
      srv.on("connection", (sock) => { sock.pause(); s.queue.push(sock); wake(s); });
      srv.on("error", (e) => { s.err = e; wake(s); });
      await new Promise((resolve, reject) => {
        srv.once("error", reject);
        if (req.path !== undefined) srv.listen(req.path, resolve);
        else srv.listen(req.port, req.host, resolve);
      });
      return { id, local: addrOf(srv.address()),
               path: typeof srv.address() === "string"
                 ? srv.address() : (req.path ?? null) };
    }
    case "unix_pair": {
      const path = "\\0sa-wasm-pair-" + process.pid + "-" + (nextId++);
      const srv = net.createServer();
      const accepted = new Promise((resolve) =>
        srv.once("connection", resolve));
      await new Promise((resolve, reject) => {
        srv.once("error", reject);
        srv.listen(path, resolve);
      });
      const cli = net.connect(path);
      await new Promise((resolve, reject) => {
        cli.once("connect", resolve);
        cli.once("error", reject);
      });
      const srvSock = await accepted;
      srv.close();
      return { left: addConn(cli), right: addConn(srvSock) };
    }
    case "accept": {
      const s = servers.get(req.id);
      if (!s) throw Object.assign(new Error("bad server"), { code: "EBADF" });
      const ok = await waitFor(s, () => s.queue.length > 0 || s.err, req.timeoutMs);
      if (s.err && !s.queue.length) throw s.err;
      if (!ok || !s.queue.length) return { timeout: true };
      const sock = s.queue.shift();
      const id = addConn(sock, s.path ? { localPath: s.path } : {});
      return { id,
               local: addrOf({ address: sock.localAddress, port: sock.localPort, family: sock.localFamily }),
               peer: addrOf({ address: sock.remoteAddress, port: sock.remotePort, family: sock.remoteFamily }),
               peerPath: null };
    }
    case "read": case "peek": {
      const c = conns.get(req.id);
      if (!c) throw Object.assign(new Error("bad conn"), { code: "EBADF" });
      c.sock.resume();
      const ok = await waitFor(c, () => c.buf.length > 0 || c.eof, req.timeoutMs);
      if (!ok && c.buf.length === 0 && !c.eof) return { timeout: true, data: "", eof: false };
      const n = Math.min(req.max, c.buf.length);
      const data = c.buf.subarray(0, n);
      if (req.op === "read") c.buf = c.buf.subarray(n);
      return { data: data.toString("base64"), eof: c.eof && c.buf.length === 0,
               graceful: !!c.graceful,
               err: c.err ? c.err.code : null };
    }
    case "write": {
      const c = conns.get(req.id);
      if (!c) throw Object.assign(new Error("bad conn"), { code: "EBADF" });
      const data = Buffer.isBuffer(req.data) ? req.data : Buffer.from(req.data, "base64");
      await new Promise((resolve, reject) =>
        c.sock.write(data, (e) => e ? reject(e) : resolve()));
      return { n: data.length };
    }
    case "close": {
      const c = conns.get(req.id);
      if (c) { conns.delete(req.id); c.sock.destroy(); }
      const s = servers.get(req.id);
      if (s) { servers.delete(req.id); s.srv.close(); }
      const u = udps.get(req.id);
      if (u) { udps.delete(req.id); try { u.sock.close(); } catch {} }
      return {};
    }
    case "shutdown": {
      const c = conns.get(req.id);
      if (!c) throw Object.assign(new Error("bad conn"), { code: "EBADF" });
      if (req.how === 1) c.sock.end();
      else if (req.how === 0) c.sock.pause();
      else c.sock.destroy();
      return {};
    }
    case "addr": {
      const c = conns.get(req.id);
      if (c) return { addr: req.which === "peer"
        ? addrOf({ address: c.sock.remoteAddress, port: c.sock.remotePort, family: c.sock.remoteFamily })
        : addrOf({ address: c.sock.localAddress, port: c.sock.localPort, family: c.sock.localFamily }),
        path: req.which === "peer" ? c.peerPath : c.localPath };
      const s = servers.get(req.id);
      if (s) return { addr: addrOf(s.srv.address()),
                      path: s.path ?? (typeof s.srv.address() === "string"
                        ? s.srv.address() : null) };
      const u = udps.get(req.id);
      if (u) return { addr: addrOf(u.sock.address()) };
      throw Object.assign(new Error("bad id"), { code: "EBADF" });
    }
    case "setopt": {
      const c = conns.get(req.id);
      if (c && req.nodelay !== undefined) c.sock.setNoDelay(!!req.nodelay);
      if (c && req.keepalive !== undefined)
        c.sock.setKeepAlive(!!req.keepalive, req.keepaliveDelayMs ?? 0);
      return {};
    }
    case "poll": {
      const c = conns.get(req.id);
      if (!c) throw Object.assign(new Error("bad conn"), { code: "EBADF" });
      c.sock.resume();
      const readable = () => c.buf.length > 0 || c.eof;
      if ((req.interests & 1) && !readable())
        await waitFor(c, readable, req.timeoutMs);
      let events = 0;
      if (readable()) events |= 1;
      if (!c.eof) events |= 2;
      return { events };
    }
    case "udp_bind": {
      const type = req.host && req.host.includes(":") ? "udp6" : "udp4";
      const sock = dgram.createSocket(type);
      const id = nextId++;
      const u = { sock, queue: [], waiters: [], peer: null };
      udps.set(id, u);
      sock.on("message", (msg, rinfo) => {
        u.queue.push({ data: msg, address: rinfo.address, port: rinfo.port, family: rinfo.family });
        wake(u);
      });
      sock.on("error", () => wake(u));
      await new Promise((resolve, reject) => {
        sock.once("error", reject);
        sock.bind(req.port, req.host || undefined, resolve);
      });
      return { id, local: addrOf(sock.address()) };
    }
    case "udp_connect": {
      const u = udps.get(req.id);
      if (!u) throw Object.assign(new Error("bad udp"), { code: "EBADF" });
      u.peer = { host: req.host, port: req.port };
      await new Promise((resolve, reject) =>
        u.sock.connect(req.port, req.host, (e) => e ? reject(e) : resolve()));
      return {};
    }
    case "udp_send": {
      const u = udps.get(req.id);
      if (!u) throw Object.assign(new Error("bad udp"), { code: "EBADF" });
      const data = Buffer.isBuffer(req.data) ? req.data : Buffer.from(req.data, "base64");
      await new Promise((resolve, reject) => {
        const cb = (e) => e ? reject(e) : resolve();
        if (req.host !== undefined) u.sock.send(data, req.port, req.host, cb);
        else u.sock.send(data, cb);
      });
      return { n: data.length };
    }
    case "udp_recv": {
      const u = udps.get(req.id);
      if (!u) throw Object.assign(new Error("bad udp"), { code: "EBADF" });
      const ok = await waitFor(u, () => u.queue.length > 0, req.timeoutMs);
      if (!ok || !u.queue.length) return { timeout: true, data: "" };
      const d = req.peek ? u.queue[0] : u.queue.shift();
      return { data: d.data.subarray(0, req.max).toString("base64"),
               fullLen: d.data.length,
               address: d.address, port: d.port, family: d.family };
    }
    case "udp_recv_multi": {
      const u = udps.get(req.id);
      if (!u) throw Object.assign(new Error("bad udp"), { code: "EBADF" });
      const ok = await waitFor(u, () => u.queue.length > 0, req.timeoutMs);
      if (!ok || !u.queue.length) return { timeout: true, msgs: [] };
      const msgs = [];
      while (msgs.length < req.maxMsgs && u.queue.length > 0) {
        const d = u.queue.shift();
        msgs.push({ data: d.data.subarray(0, req.slot).toString("base64"),
                    address: d.address, port: d.port, family: d.family });
      }
      return { msgs };
    }
    case "udp_addr": {
      const u = udps.get(req.id);
      if (!u) throw Object.assign(new Error("bad udp"), { code: "EBADF" });
      if (req.which === "peer") {
        if (!u.peer) throw Object.assign(new Error("not connected"),
                                         { code: "ENOTCONN" });
        return { addr: { address: u.peer.host, port: u.peer.port,
                         family: u.peer.host.includes(":") ? "IPv6" : "IPv4" } };
      }
      return { addr: addrOf(u.sock.address()) };
    }
    case "poll_multi": {
      const readyOf = (it) => {
        let ev = 0;
        if (it.kind === "conn") {
          const c = conns.get(it.id);
          if (!c) return -1;
          if (c.buf.length > 0 || c.eof) ev |= 1;
          if (!c.eof) ev |= 2;
        } else if (it.kind === "server") {
          const s = servers.get(it.id);
          if (!s) return -1;
          if (s.queue.length > 0 || s.err) ev |= 1;
        } else if (it.kind === "udp") {
          const u = udps.get(it.id);
          if (!u) return -1;
          if (u.queue.length > 0) ev |= 1;
          ev |= 2;
        }
        return ev & it.interests;
      };
      for (const it of req.items)
        if (it.kind === "conn") conns.get(it.id)?.sock.resume();
      const deadline = req.timeoutMs < 0 ? Infinity : Date.now() + req.timeoutMs;
      while (true) {
        const events = req.items.map(readyOf);
        if (events.some((e) => e < 0))
          throw Object.assign(new Error("bad poll id"), { code: "EBADF" });
        if (events.some((e) => e !== 0) || Date.now() >= deadline)
          return { events };
        await new Promise((r) => setTimeout(r, 1));
      }
    }
    case "resolve": {
      const addrs = await new Promise((resolve, reject) =>
        dns.lookup(req.host, { all: true, verbatim: true },
                   (e, a) => e ? reject(e) : resolve(a)));
      return { addrs: addrs.map((a) => ({ address: a.address, family: a.family })) };
    }
    case "reverse": {
      const names = await new Promise((resolve, reject) =>
        dns.reverse(req.address, (e, n) => e ? reject(e) : resolve(n)));
      return { name: names[0] ?? null };
    }
    case "udgram_unbound": case "udgram_bind": case "udgram_connect":
    case "udgram_send": case "udgram_recv": case "udgram_shutdown":
    case "udgram_local": case "udgram_peer": case "udgram_close":
    case "udgram_poll": case "udgram_recv_multi": {
      const sub = { ...req, op: req.op.slice("udgram_".length) };
      if (sub.id === undefined && req.op !== "udgram_poll")
        sub.id = nextId++;
      const r = await udgramCall(sub);
      if (r.error)
        throw Object.assign(new Error(r.message || r.error),
                            { code: r.error });
      return { ...r, id: sub.id };
    }
    case "udgram_pair": {
      const left = nextId++, right = nextId++;
      const r = await udgramCall({ op: "pair", left, right });
      if (r.error)
        throw Object.assign(new Error(r.message || r.error),
                            { code: r.error });
      return { left, right };
    }
    case "tls_connect": case "tls_upgrade": case "tls_accept": {
      // unit 42: real TLS via node tls (OpenSSL). Verification
      // modes mirror interp: default chain+hostname, insecure =
      // no verify, verifySelfSigned = self-signed leaf + hostname
      // + validity (manual, rejectUnauthorized off), shaped ca
      // replaces roots when useSystemRoots is false.
      const ca = [...(req.useSystemRoots ? tls.rootCertificates : []),
                  ...(req.caPems || [])];
      const opts = { rejectUnauthorized: !req.insecure && !req.verifySelfSigned };
      if (ca.length) opts.ca = ca;
      if (req.alpn && req.alpn.length) opts.ALPNProtocols = req.alpn;
      if (req.cert) opts.cert = req.cert;
      if (req.key) opts.key = req.key;
      if (req.minVersion) opts.minVersion = req.minVersion;
      if (req.maxVersion) opts.maxVersion = req.maxVersion;
      if (req.ciphers) opts.ciphers = req.ciphers;
      if (req.ciphersuites) opts.ciphersuites = req.ciphersuites;
      if (req.sigalgs) opts.sigalgs = req.sigalgs;
      if (req.groups) opts.ecdhCurve = req.groups;
      let sock;
      if (req.op === "tls_accept") {
        const c = conns.get(req.id);
        if (!c) throw Object.assign(new Error("bad conn"), { code: "EBADF" });
        conns.delete(req.id);
        const ctxOpts = { cert: req.cert, key: req.key };
        if (req.alpn && req.alpn.length) ctxOpts.ALPNProtocols = req.alpn;
        if (req.minVersion) ctxOpts.minVersion = req.minVersion;
        if (req.maxVersion) ctxOpts.maxVersion = req.maxVersion;
        if (req.requestCert) {
          ctxOpts.requestCert = true;
          ctxOpts.rejectUnauthorized = false;
          if (ca.length) ctxOpts.ca = ca;
        }
        // node TLSSocket server wrap over an accepted socket does
        // not handshake (verified); proxy through an ephemeral
        // internal tls server instead, piping raw bytes both ways
        // (buffered ClientHello first).
        sock = await new Promise((resolve, reject) => {
          const inner = tls.createServer(ctxOpts, (ts) => {
            inner.close();
            ts.__secure = true;
            resolve(ts);
          });
          inner.once("error", reject);
          inner.listen(0, "127.0.0.1", () => {
            const up = net.connect(inner.address().port, "127.0.0.1",
              () => {
                if (c.buf.length) up.write(c.buf);
                c.sock.removeAllListeners("data");
                c.sock.pipe(up);
                up.pipe(c.sock);
                c.sock.resume();
              });
            up.on("error", () => {});
          });
        });
      } else {
        if (req.servername) opts.servername = req.servername;
        if (req.verifyHost && req.verifyHost !== req.servername)
          opts.checkServerIdentity = (host, cert) =>
            tls.checkServerIdentity(req.verifyHost, cert);
        if (req.op === "tls_upgrade") {
          const c = conns.get(req.id);
          if (!c) throw Object.assign(new Error("bad conn"), { code: "EBADF" });
          if (c.buf.length > 0) { c.sock.pause(); c.sock.unshift(c.buf); }
          conns.delete(req.id);
          opts.socket = c.sock;
          sock = tls.connect(opts);
          c.sock.resume();
        } else {
          opts.host = req.host;
          opts.port = req.port;
          sock = tls.connect(opts);
        }
      }
      if (!sock.__secure) await new Promise((resolve, reject) => {
        const t = setTimeout(() => { sock.destroy();
          reject(Object.assign(new Error("tls handshake timeout"),
                               { code: "ETIMEDOUT" })); }, req.timeoutMs);
        sock.once("secureConnect", () => { clearTimeout(t); resolve(); });
        sock.once("error", (e) => { clearTimeout(t); reject(e); });
      });
      if (req.op === "tls_accept" && req.requestCert &&
          (!sock.authorized || !sock.getPeerCertificate()?.raw)) {
        sock.destroy();
        throw Object.assign(new Error("client cert verify failed"),
                            { code: "TLS_VERIFY" });
      }
      if (req.verifySelfSigned) {
        const cert = sock.getPeerCertificate();
        const now = Date.now();
        const selfSigned = cert && cert.subject && cert.issuer &&
          JSON.stringify(cert.subject) === JSON.stringify(cert.issuer);
        const valid = cert && now >= Date.parse(cert.valid_from) &&
          now <= Date.parse(cert.valid_to);
        const hostErr = cert
          ? tls.checkServerIdentity(req.verifyHost || req.servername, cert)
          : new Error("no peer cert");
        if (!selfSigned || !valid || hostErr) {
          sock.destroy();
          throw Object.assign(new Error("self-signed verify failed"),
                              { code: "TLS_VERIFY" });
        }
      }
      const certs = [];
      let pc = sock.getPeerCertificate(true);
      const seen = new Set();
      while (pc && pc.raw && !seen.has(pc.fingerprint256)) {
        seen.add(pc.fingerprint256);
        certs.push(pc.raw.toString("base64"));
        pc = pc.issuerCertificate;
      }
      const cipher = sock.getCipher() || {};
      const id = addConn(sock);
      return { id, protocol: sock.getProtocol() || "",
               cipher: cipher.name || "", alpn: sock.alpnProtocol || "",
               certs, authorized: !!sock.authorized,
               authError: sock.authorizationError
                 ? (sock.authorizationError.code || String(sock.authorizationError))
                 : null };
    }
    case "tls_close": {
      const c = conns.get(req.id);
      if (c) {
        conns.delete(req.id);
        try { c.sock.end(); } catch {}
        setTimeout(() => { try { c.sock.destroy(); } catch {} }, 250).unref?.();
      }
      return {};
    }
    case "proc_spawn": {
      // unit 41: real child processes for sa_std_process family.
      // groups/chroot have no node spawn API: loud EPERM, never faked.
      if (req.groups || req.chroot)
        throw Object.assign(new Error("groups/chroot unsupported"),
                            { code: "EPERM" });
      const { spawn } = require("node:child_process");
      const detached = !!req.setsid || req.pgid === 0;
      const opts = { detached, env: req.env || process.env,
        stdio: req.mode === 0 ? "inherit"
          : req.mode === 1 ? ["inherit", "pipe", "pipe"]
          : ["pipe", "pipe", "pipe"] };
      if (req.cwd) opts.cwd = req.cwd;
      if (req.arg0) opts.argv0 = req.arg0;
      if (req.uid !== undefined && req.uid !== null) opts.uid = req.uid;
      if (req.gid !== undefined && req.gid !== null) opts.gid = req.gid;
      const child = spawn(req.argv[0], req.argv.slice(1), opts);
      const id = nextId++;
      const p = { child, pid: child.pid ?? -1,
        // interp records pgid only from the pgid option (0 -> pid);
        // setsid alone leaves pp_pgid=-1 and group ops return 2
        pgid: req.pgid === 0 ? (child.pid ?? -1)
          : (req.pgid !== undefined && req.pgid !== null ? req.pgid : -1),
        out: Buffer.alloc(0), err: Buffer.alloc(0),
        outEof: req.mode === 0, errEof: req.mode === 0,
        status: null, waiters: [] };
      if (child.stdout) {
        child.stdout.on("data", (d) => {
          p.out = Buffer.concat([p.out, d]); wake(p); });
        child.stdout.on("end", () => { p.outEof = true; wake(p); });
      }
      if (child.stderr) {
        child.stderr.on("data", (d) => {
          p.err = Buffer.concat([p.err, d]); wake(p); });
        child.stderr.on("end", () => { p.errEof = true; wake(p); });
      }
      if (child.stdin) child.stdin.on("error", () => {});
      child.on("exit", (code, signal) => {
        p.status = signal
          ? (require("node:os").constants.signals[signal] || 0)
          : ((code || 0) << 8);
        wake(p);
      });
      // interp blocks on an exec-error pipe: spawn returns only
      // once exec succeeded or failed with the errno.
      await new Promise((resolve, reject) => {
        child.once("spawn", resolve);
        child.once("error", reject);
      }).catch((e) => { throw e; });
      p.pid = child.pid;
      if (req.pgid === 0) p.pgid = child.pid;
      child.on("error", () => {});
      procs.set(id, p);
      return { id, pid: p.pid, pgid: p.pgid };
    }
    case "proc_wait": {
      const p = procs.get(req.id);
      if (!p) throw Object.assign(new Error("bad proc"), { code: "EBADF" });
      const ok = await waitFor(p, () => p.status !== null, req.timeoutMs);
      if (!ok || p.status === null) return { timeout: true };
      return { raw: p.status };
    }
    case "proc_try": {
      const p = procs.get(req.id);
      if (!p) throw Object.assign(new Error("bad proc"), { code: "EBADF" });
      return { ready: p.status !== null, raw: p.status ?? 0 };
    }
    case "proc_signal": {
      const p = procs.get(req.id);
      if (!p) throw Object.assign(new Error("bad proc"), { code: "EBADF" });
      process.kill(req.group ? -p.pgid : p.pid, req.sig);
      return {};
    }
    case "proc_read": {
      const p = procs.get(req.id);
      if (!p) throw Object.assign(new Error("bad proc"), { code: "EBADF" });
      const key = req.which === 0 ? "out" : "err";
      const eofKey = req.which === 0 ? "outEof" : "errEof";
      if (req.max > 0)
        await waitFor(p, () => p[key].length > 0 || p[eofKey],
                      req.timeoutMs);
      const n = Math.min(req.max, p[key].length);
      const data = p[key].subarray(0, n);
      p[key] = p[key].subarray(n);
      return { data: data.toString("base64"), eof: p[eofKey] };
    }
    case "proc_write": {
      const p = procs.get(req.id);
      if (!p || !p.child.stdin)
        throw Object.assign(new Error("bad proc stdin"), { code: "EBADF" });
      const data = Buffer.isBuffer(req.data) ? req.data : Buffer.from(req.data, "base64");
      await new Promise((resolve, reject) =>
        p.child.stdin.write(data, (e) => e ? reject(e) : resolve()));
      return { n: data.length };
    }
    case "proc_stdin_close": {
      const p = procs.get(req.id);
      if (p && p.child.stdin) p.child.stdin.end();
      return {};
    }
    case "proc_close": {
      const p = procs.get(req.id);
      if (p) {
        procs.delete(req.id);
        for (const s of [p.child.stdin, p.child.stdout, p.child.stderr])
          if (s) s.destroy();
        p.child.unref();
      }
      return {};
    }
    case "keyring": {
      return await keyringCall(req.sub);
    }
    case "pty": {
      return await ptyCall(req.sub);
    }
    default:
      throw Object.assign(new Error("unknown op " + req.op), { code: "EINVAL" });
  }
}
let busy = false;
async function pump() {
  if (busy || Atomics.load(i32, 0) !== 1) return;
  busy = true;
  const len = Atomics.load(i32, 1);
  const req = JSON.parse(Buffer.from(u8.slice(64, 64 + len)).toString("utf8"));
  if (req.binLen !== undefined) {
    req.data = Buffer.from(u8.subarray(workerData.binOff,
                                        workerData.binOff + req.binLen));
    delete req.binLen;
  }
  let resp;
  try { resp = await handle(req); }
  catch (e) { resp = errResp(e); }
  if (typeof resp.data === "string" && resp.data.length > 8192) {
    const raw = Buffer.from(resp.data, "base64");
    if (raw.length <= u8.length - workerData.binOff) {
      u8.set(raw, workerData.binOff);
      resp = { ...resp, data: undefined, binLen: raw.length };
    }
  }
  const buf = Buffer.from(JSON.stringify(resp), "utf8");
  u8.set(buf, 64);
  Atomics.store(i32, 1, buf.length);
  Atomics.store(i32, 0, 2);
  Atomics.notify(i32, 0);
  busy = false;
}
parentPort.on("message", pump);
setInterval(pump, 50);
`;

let bridge = null;
export function startBridge() {
  const sab = new SharedArrayBuffer(16 * 1024 * 1024);
  const sshPath = new URL("./wasm_ssh_bridge.cjs", import.meta.url).pathname;
  const dtlsPath = new URL("./wasm_dtls_bridge.cjs", import.meta.url).pathname;
  const worker = new Worker(WORKER_SRC,
    { eval: true, workerData: { sab, sshPath, dtlsPath, binOff: BIN_OFF } });
  worker.unref();
  bridge = { sab, worker, i32: new Int32Array(sab), u8: new Uint8Array(sab), dead: false };
  return bridge;
}
// Synchronous RPC to the socket worker. timeoutMs bounds the worker
// op; the main-thread wait adds grace, then fails loud.
export function rpc(req, timeoutMs = BLOCK_CAP_MS) {
  if (process.env.WASM_NET_DEBUG)
    console.error("[net rpc]", req.op, req.id ?? "", req.host ?? "", req.port ?? "");
  const b = bridge ?? startBridge();
  if (b.dead) return { error: "EIO", message: "net bridge dead (earlier op timed out)" };
  let wire = { ...req, timeoutMs };
  if (typeof req.data === "string" && req.data.length > BIN_MIN_B64) {
    const raw = Buffer.from(req.data, "base64");
    if (raw.length <= b.u8.length - BIN_OFF) {
      b.u8.set(raw, BIN_OFF);
      wire = { ...wire, data: undefined, binLen: raw.length };
    }
  }
  const payload = Buffer.from(JSON.stringify(wire), "utf8");
  if (payload.length > (wire.binLen !== undefined ? BIN_OFF - 64
                                                  : b.u8.length - 64))
    return { error: "EMSGSIZE", message: "net rpc payload too large" };
  b.u8.set(payload, 64);
  Atomics.store(b.i32, 1, payload.length);
  Atomics.store(b.i32, 0, 1);
  Atomics.notify(b.i32, 0);
  b.worker.postMessage(1);
  const deadline = Date.now() + timeoutMs + 10000;
  while (Atomics.load(b.i32, 0) !== 2) {
    Atomics.wait(b.i32, 0, 1, 250);
    if (Date.now() > deadline) {
      b.dead = true;
      b.worker.terminate();
      throw new Error(`wasm_run net op ${req.op} timed out after ${timeoutMs}ms`);
    }
  }
  const len = Atomics.load(b.i32, 1);
  const resp = JSON.parse(Buffer.from(b.u8.slice(64, 64 + len)).toString("utf8"));
  if (resp.binLen !== undefined) {
    resp.data = Buffer.from(b.u8.subarray(BIN_OFF, BIN_OFF + resp.binLen))
      .toString("base64");
    delete resp.binLen;
  }
  Atomics.store(b.i32, 0, 0);
  Atomics.notify(b.i32, 0);
  if (process.env.WASM_NET_DEBUG)
    console.error("[net resp]", req.op, JSON.stringify(resp).slice(0, 120));
  return resp;
}
