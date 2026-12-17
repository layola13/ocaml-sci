// net/http host surface for tools/wasm_run.mjs (wasm unit 7).
// Semantics mirror lib/interp.ml http/net dispatch (error codes,
// header/body shapes, retry wrapper, websocket framing). Real
// sockets live in a worker thread; the wasm main thread blocks in
// Atomics.wait while the worker does async net I/O and answers over
// a SharedArrayBuffer (half-duplex JSON, payloads base64, chunked
// at 1 MiB). The worker polls the request flag on a 1 ms interval:
// Atomics.waitAsync does not wake on notify under Node 24 workers
// (verified), and a blocking wait would stall its socket events.
//
// Blocking ops are capped (default 120 s, WASM_NET_TIMEOUT_MS) where
// interp would block forever; on cap the bridge is torn down and
// the op fails loud instead of hanging the host.
import { Worker } from "node:worker_threads";
import { createHash, randomBytes } from "node:crypto";
import { existsSync, readSync } from "node:fs";
import { hostname, networkInterfaces } from "node:os";

const CHUNK = 1024 * 1024;
const BLOCK_CAP_MS = Number(process.env.WASM_NET_TIMEOUT_MS ?? 120000);

const WORKER_SRC = `
const { workerData } = require("node:worker_threads");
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
  sock.on("end", () => { c.eof = true; wake(c); });
  sock.on("error", (e) => { c.err = e; c.eof = true; wake(c); });
  sock.on("close", () => { c.eof = true; wake(c); });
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
async function handle(req) {
  switch (req.op) {
    case "connect": {
      const sock = req.path
        ? net.connect(req.path)
        : req.tls
          ? tls.connect({ host: req.host, port: req.port,
                          servername: req.servername || req.host,
                          rejectUnauthorized: false })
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
      srv.on("connection", (sock) => { s.queue.push(sock); wake(s); });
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
      const ok = await waitFor(c, () => c.buf.length > 0 || c.eof, req.timeoutMs);
      if (!ok && c.buf.length === 0 && !c.eof) return { timeout: true, data: "", eof: false };
      const n = Math.min(req.max, c.buf.length);
      const data = c.buf.subarray(0, n);
      if (req.op === "read") c.buf = c.buf.subarray(n);
      return { data: data.toString("base64"), eof: c.eof && c.buf.length === 0,
               err: c.err ? c.err.code : null };
    }
    case "write": {
      const c = conns.get(req.id);
      if (!c) throw Object.assign(new Error("bad conn"), { code: "EBADF" });
      const data = Buffer.from(req.data, "base64");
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
      const data = Buffer.from(req.data, "base64");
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
    default:
      throw Object.assign(new Error("unknown op " + req.op), { code: "EINVAL" });
  }
}
let busy = false;
setInterval(async () => {
  if (busy || Atomics.load(i32, 0) !== 1) return;
  busy = true;
  const len = Atomics.load(i32, 1);
  const req = JSON.parse(Buffer.from(u8.slice(64, 64 + len)).toString("utf8"));
  let resp;
  try { resp = await handle(req); }
  catch (e) { resp = errResp(e); }
  const buf = Buffer.from(JSON.stringify(resp), "utf8");
  u8.set(buf, 64);
  Atomics.store(i32, 1, buf.length);
  Atomics.store(i32, 0, 2);
  Atomics.notify(i32, 0);
  busy = false;
}, 1);
`;

let bridge = null;
function startBridge() {
  const sab = new SharedArrayBuffer(16 * 1024 * 1024);
  const worker = new Worker(WORKER_SRC, { eval: true, workerData: { sab } });
  worker.unref();
  bridge = { sab, worker, i32: new Int32Array(sab), u8: new Uint8Array(sab), dead: false };
  return bridge;
}
// Synchronous RPC to the socket worker. timeoutMs bounds the worker
// op; the main-thread wait adds grace, then fails loud.
function rpc(req, timeoutMs = BLOCK_CAP_MS) {
  if (process.env.WASM_NET_DEBUG)
    console.error("[net rpc]", req.op, req.id ?? "", req.host ?? "", req.port ?? "");
  const b = bridge ?? startBridge();
  if (b.dead) return { error: "EIO", message: "net bridge dead (earlier op timed out)" };
  const payload = Buffer.from(JSON.stringify({ ...req, timeoutMs }), "utf8");
  if (payload.length > b.u8.length - 64)
    return { error: "EMSGSIZE", message: "net rpc payload too large" };
  b.u8.set(payload, 64);
  Atomics.store(b.i32, 1, payload.length);
  Atomics.store(b.i32, 0, 1);
  Atomics.notify(b.i32, 0);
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
  Atomics.store(b.i32, 0, 0);
  Atomics.notify(b.i32, 0);
  if (process.env.WASM_NET_DEBUG)
    console.error("[net resp]", req.op, JSON.stringify(resp).slice(0, 120));
  return resp;
}

// interp fs_err_code mapping (node errno string -> status)
const fsErrCode = (code) =>
  code === "ENOENT" ? 3 : code === "EACCES" || code === "EPERM" ? 4
  : code === "EINVAL" || code === "EFAULT" ? 1
  : code === "EBADF" ? 2 : code === "ENOMEM" ? 5 : 6;

export function makeNetEnv(H) {
  // H: { memBytes, memStr, hostAlloc, storeU64, storeU32, loadU64,
  //      allocHandle, callEntry, sleepMs }
  const { memBytes, memStr, hostAlloc, storeU64, storeU32, allocHandle,
          callEntry, sleepMs } = H;
  const intern = (buf) => hostAlloc(Buffer.isBuffer(buf) ? buf : Buffer.from(buf, "utf8"));
  const storePtrLen = (ptrOut, lenOut, buf) => {
    storeU64(ptrOut, intern(buf));
    storeU64(lenOut, BigInt(Buffer.isBuffer(buf) ? buf.length : Buffer.byteLength(buf)));
  };

  // ---- stream helpers over rpc ----
  const streamWriteAll = (id, buf) => {
    for (let off = 0; off < buf.length; off += CHUNK) {
      const r = rpc({ op: "write", id,
                      data: buf.subarray(off, off + CHUNK).toString("base64") });
      if (r.error) throw new Error(r.message);
    }
  };
  // Buffered reader: leftover bytes from header reads stay here.
  const readers = new Map(); // conn id -> {buf, eof}
  const readerOf = (id) => {
    let r = readers.get(id);
    if (!r) { r = { buf: Buffer.alloc(0), eof: false }; readers.set(id, r); }
    return r;
  };
  const readMore = (id, timeoutMs = BLOCK_CAP_MS) => {
    const r = readerOf(id);
    if (r.eof) return false;
    const resp = rpc({ op: "read", id, max: CHUNK }, timeoutMs);
    if (resp.error) throw new Error(resp.message);
    if (resp.timeout) return false;
    const data = Buffer.from(resp.data, "base64");
    if (data.length) r.buf = Buffer.concat([r.buf, data]);
    if (resp.eof) r.eof = true;
    return data.length > 0 || !r.eof;
  };
  const readExact = (id, n) => {
    const r = readerOf(id);
    while (r.buf.length < n) {
      if (!readMore(id)) throw new Error("eof");
    }
    const out = r.buf.subarray(0, n);
    r.buf = r.buf.subarray(n);
    return out;
  };
  const readUntilHeaders = (id) => {
    const r = readerOf(id);
    let idx;
    while ((idx = r.buf.indexOf("\r\n\r\n")) < 0) {
      if (!readMore(id)) throw new Error("eof in headers");
      if (r.buf.length > 1024 * 1024) throw new Error("headers too large");
    }
    const head = r.buf.subarray(0, idx).toString("latin1");
    r.buf = r.buf.subarray(idx + 4);
    return head;
  };
  const closeConn = (id) => { readers.delete(id); rpc({ op: "close", id }, 5000); };

  // ---- http common (interp http_* helpers) ----
  const headerList = (head) => head.split("\n").slice(1).flatMap((l0) => {
    const line = l0.endsWith("\r") ? l0.slice(0, -1) : l0;
    const ci = line.indexOf(":");
    return ci < 0 ? [] : [[line.slice(0, ci).trim(), line.slice(ci + 1).trim()]];
  });
  const lookupHeader = (headers, name) => {
    const ln = name.toLowerCase();
    return headers.find(([k]) => k.toLowerCase() === ln)?.[1];
  };
  const parseUrl = (url) => {
    const se = url.indexOf("://");
    if (se < 0 || url.slice(0, se) !== "http") return null;
    const rest = url.slice(se + 3);
    const slash = rest.indexOf("/");
    const authority = slash < 0 ? rest : rest.slice(0, slash);
    const path = slash < 0 ? "/" : rest.slice(slash);
    const ci = authority.indexOf(":");
    const host = ci < 0 ? authority : authority.slice(0, ci);
    let port = 80;
    if (ci >= 0) {
      const p = Number(authority.slice(ci + 1));
      port = Number.isInteger(p) && authority.slice(ci + 1) !== "" ? p : 80;
    }
    return host === "" ? null : { host, port, path };
  };
  const methodName = (m) =>
    ["", "GET", "POST", "PUT", "DELETE", "HEAD", "PATCH", "OPTIONS",
     "TRACE", "CONNECT"][m] ?? "GET";
  const reason = (s) => ({ 200: "OK", 201: "Created", 204: "No Content",
    301: "Moved Permanently", 302: "Found", 400: "Bad Request",
    403: "Forbidden", 404: "Not Found", 500: "Internal Server Error" })[s] ?? "";
  const chunkedDecode = (buf) => {
    // returns Buffer or null when incomplete
    const parts = [];
    let pos = 0;
    while (true) {
      const le = buf.indexOf("\r\n", pos);
      if (le < 0) return null;
      let t = buf.subarray(pos, le).toString("latin1").trim();
      const semi = t.indexOf(";");
      if (semi >= 0) t = t.slice(0, semi);
      const size = parseInt(t, 16);
      if (Number.isNaN(size)) throw new Error("bad chunk size");
      pos = le + 2;
      if (size === 0) return Buffer.concat(parts);
      if (pos + size + 2 > buf.length) return null;
      parts.push(buf.subarray(pos, pos + size));
      pos += size + 2;
    }
  };
  const readBody = (id, clen, chunked) => {
    const r = readerOf(id);
    if (chunked) {
      while (true) {
        const done = chunkedDecode(r.buf);
        if (done) { r.buf = Buffer.alloc(0); return done; }
        if (!readMore(id)) throw new Error("eof in chunked body");
      }
    }
    while (r.buf.length < clen) {
      if (!readMore(id)) throw new Error("eof in body");
    }
    const body = r.buf.subarray(0, clen);
    r.buf = r.buf.subarray(clen);
    return Buffer.from(body);
  };
  const proxyInfo = (purl) => {
    if (!purl) return null;
    const se = purl.indexOf("://");
    const rest = se >= 0 ? purl.slice(se + 3) : purl;
    const slash = rest.indexOf("/");
    const authority = slash < 0 ? rest : rest.slice(0, slash);
    const ai = authority.lastIndexOf("@");
    const userinfo = ai >= 0 ? authority.slice(0, ai) : null;
    const hostport = ai >= 0 ? authority.slice(ai + 1) : authority;
    const ci = hostport.indexOf(":");
    const host = ci < 0 ? hostport : hostport.slice(0, ci);
    let port = 80;
    if (ci >= 0) {
      const p = Number(hostport.slice(ci + 1));
      port = Number.isInteger(p) ? p : 80;
    }
    return host === "" ? null : { host, port, userinfo };
  };
  // interp http_do_request_once; throws on transport/parse failure
  const httpDoOnce = (req) => {
    const u = parseUrl(req.url);
    if (!u) throw new Error("bad url");
    const proxy = proxyInfo(req.proxy);
    const connectHost = proxy ? proxy.host : u.host;
    const connectPort = proxy ? proxy.port : u.port;
    const target = proxy ? req.url : u.path;
    const c = rpc({ op: "connect", host: connectHost, port: connectPort });
    if (c.error) throw new Error(c.message);
    const id = c.id;
    try {
      const headers = [...req.headers].reverse();
      if (proxy?.userinfo)
        headers.push(["Proxy-Authorization",
                      "Basic " + Buffer.from(proxy.userinfo).toString("base64")]);
      const hostHdr = u.port === 80 ? u.host : `${u.host}:${u.port}`;
      const head = `${methodName(req.method)} ${target} HTTP/1.1\r\nHost: ${hostHdr}\r\n`
        + headers.map(([k, v]) => `${k}: ${v}\r\n`).join("")
        + `Content-Length: ${req.body.length}\r\nConnection: close\r\n\r\n`;
      streamWriteAll(id, Buffer.concat([Buffer.from(head, "latin1"), req.body]));
      const respHead = readUntilHeaders(id);
      const statusLine = respHead.split("\n")[0] ?? "";
      const status = Number(statusLine.split(" ")[1]) || 0;
      const hdrs = headerList(respHead);
      const te = lookupHeader(hdrs, "transfer-encoding");
      const chunked = te !== undefined && te.toLowerCase().includes("c");
      const cl = lookupHeader(hdrs, "content-length");
      const clen = !chunked && cl !== undefined
        ? (Number.parseInt(cl.trim(), 10) || 0) : 0;
      let body;
      if (chunked || clen > 0) body = readBody(id, clen, chunked);
      else {
        const r = readerOf(id);
        while (!r.eof) readMore(id);
        body = r.buf;
        r.buf = Buffer.alloc(0);
      }
      return { status, body: Buffer.from(body), headers: hdrs };
    } finally {
      closeConn(id);
    }
  };
  // interp http_do_request: retry wrapper (non-v2 paths)
  const httpDo = (req) => {
    if (!parseUrl(req.url)) return httpDoOnce(req);
    for (let n = 0; ; n++) {
      let resp;
      try { resp = httpDoOnce(req); }
      catch (e) {
        if (n < 5) { sleepMs(1000 * (1 << Math.min(n, 4))); continue; }
        throw e;
      }
      const retryable = resp.status === 429
        || (resp.status >= 500 && resp.status < 600);
      if (retryable && n < 5) {
        const ra = lookupHeader(resp.headers, "retry-after");
        const raSecs = ra === undefined ? 0
          : Math.min(300, Math.max(0, Number.parseInt(ra.trim(), 10) || 0));
        sleepMs(1000 * Math.max(1 << Math.min(n, 4), raSecs));
        continue;
      }
      return resp;
    }
  };

  // ---- http client state ----
  const clients = new Map();   // h -> proxy url | null
  const reqs = new Map();      // h -> {method,url,headers,body,proxy,max}
  const resps = new Map();     // h -> {status,body,headers}
  const readersH = new Map();  // h -> {resp,pos}
  const asyncOps = new Map();  // h -> resp handle | null
  const sseH = new Map();      // h -> {status,body,pos,failed}
  const wsH = new Map();       // h -> {id, server:boolean, closed}
  const servers = new Map();   // h -> {id|null, maxBody, stopped}
  const sreqs = new Map();     // h -> {id,method,path,target,headers,body,peer}
  const sresps = new Map();    // h -> {id,status,chunked,sent,buf,ended,ct,headers}
  const newReq = (client, method, url) => {
    const h = allocHandle();
    reqs.set(h, { method, url, headers: [], body: Buffer.alloc(0),
                  proxy: clients.get(client) ?? null, max: 16 * 1024 * 1024 });
    return h;
  };
  const profileOk = (profile) => {
    try {
      const v = JSON.parse(profile);
      if (typeof v !== "object" || v === null || Array.isArray(v)) return false;
      const known = ["preset", "alpn", "ciphersuites", "ciphers", "groups",
        "sigalgs", "min_version", "max_version", "ca_file", "ca_pem", "sni",
        "verify_host", "cert_file", "key_file", "insecure_skip_verify",
        "session", "grease"];
      return Object.keys(v).every((k) => known.includes(k));
    } catch { return false; }
  };
  const proxyOk = (purl) => {
    const se = purl.indexOf("://");
    if (se >= 0) {
      const scheme = purl.slice(0, se);
      if (scheme !== "http" && scheme !== "https") return false;
    }
    return proxyInfo(purl) !== null;
  };
  const sendReq = (req, once) => {
    const resp = once ? httpDoOnce(req) : httpDo(req);
    const h = allocHandle();
    resps.set(h, resp);
    return h;
  };

  // ---- websocket framing (interp client/server read/write) ----
  const wsWriteFrame = (id, opcode, payload, masked) => {
    const plen = payload.length;
    let header;
    const maskBit = masked ? 0x80 : 0;
    if (plen < 126) header = Buffer.from([0x80 | opcode, maskBit | plen]);
    else if (plen <= 0xffff)
      header = Buffer.from([0x80 | opcode, maskBit | 126, plen >> 8, plen & 0xff]);
    else {
      header = Buffer.alloc(10);
      header[0] = 0x80 | opcode;
      header[1] = maskBit | 127;
      header.writeBigUInt64BE(BigInt(plen), 2);
    }
    if (!masked) { streamWriteAll(id, Buffer.concat([header, payload])); return; }
    const mask = randomBytes(4);
    const body = Buffer.from(payload);
    for (let i = 0; i < plen; i++) body[i] ^= mask[i % 4];
    streamWriteAll(id, Buffer.concat([header, mask, body]));
  };
  // serverSide: frames must be masked, pong unmasked, close marks closed
  const wsReadMessage = (ws, maxLen) => {
    let fragOpcode = 0;
    let frag = Buffer.alloc(0);
    while (true) {
      const hdr = readExact(ws.id, 2);
      const b0 = hdr[0], b1 = hdr[1];
      if (b0 & 0x70) throw new Error("rsv bits");
      if (ws.server ? !(b1 & 0x80) : (b1 & 0x80)) throw new Error("mask bit");
      const fin = !!(b0 & 0x80);
      const opcode = b0 & 0x0f;
      let plen = b1 & 0x7f;
      if (plen === 126) plen = readExact(ws.id, 2).readUInt16BE(0);
      else if (plen === 127) {
        const raw = readExact(ws.id, 8).readBigUInt64BE(0);
        if (raw > BigInt(maxLen)) throw new Error("too large");
        plen = Number(raw);
      }
      if (plen > maxLen) throw new Error("too large");
      if (opcode >= 8 && (!fin || plen > 125)) throw new Error("control frame");
      const mask = ws.server ? readExact(ws.id, 4) : null;
      let payload = plen === 0 ? Buffer.alloc(0) : Buffer.from(readExact(ws.id, plen));
      if (mask) for (let i = 0; i < plen; i++) payload[i] ^= mask[i % 4];
      if (opcode === 9) { wsWriteFrame(ws.id, 10, payload, !ws.server); continue; }
      if (opcode === 10) continue;
      if (opcode === 8) { if (ws.server) ws.closed = true; return [opcode, payload]; }
      if (opcode === 1 || opcode === 2) {
        if (fragOpcode !== 0) throw new Error("fragment interleave");
        if (fin) return [opcode, payload];
        fragOpcode = opcode; frag = payload;
      } else if (opcode === 0) {
        if (fragOpcode === 0) throw new Error("stray continuation");
        frag = Buffer.concat([frag, payload]);
        if (frag.length > maxLen) throw new Error("too large");
        if (fin) return [fragOpcode, frag];
      } else throw new Error("bad opcode");
    }
  };
  const wsConnect = (url, headers, unixPath) => {
    const se = url.indexOf("://");
    if (se < 0) throw new Error("bad ws url");
    const scheme = url.slice(0, se);
    if (!["ws", "http", "wss", "https"].includes(scheme)) throw new Error("bad scheme");
    const rest = url.slice(se + 3);
    const slash = rest.indexOf("/");
    const authority = slash < 0 ? rest : rest.slice(0, slash);
    const path = slash < 0 ? "/" : rest.slice(slash);
    const ci = authority.indexOf(":");
    const host = ci < 0 ? authority : authority.slice(0, ci);
    const tlsScheme = scheme === "wss" || scheme === "https";
    let port = tlsScheme ? 443 : 80;
    if (ci >= 0) {
      const p = Number(authority.slice(ci + 1));
      if (Number.isInteger(p)) port = p;
    }
    if (host === "") throw new Error("empty host");
    const c = unixPath
      ? rpc({ op: "connect", path: unixPath })
      : rpc({ op: "connect", host, port, tls: tlsScheme, servername: host });
    if (c.error) throw new Error(c.message);
    const id = c.id;
    try {
      const key = randomBytes(16).toString("base64");
      const hostHdr = port === 80 || port === 443 ? host : `${host}:${port}`;
      const req = `GET ${path} HTTP/1.1\r\nHost: ${hostHdr}\r\n`
        + "Connection: Upgrade\r\nUpgrade: websocket\r\n"
        + `sec-websocket-version: 13\r\nsec-websocket-key: ${key}\r\n`
        + headers.map(([k, v]) => `${k}: ${v}\r\n`).join("") + "\r\n";
      streamWriteAll(id, Buffer.from(req, "latin1"));
      const head = readUntilHeaders(id);
      if (head.length > 65536) throw new Error("ws head too large");
      const code = Number((head.split("\n")[0] ?? "").split(" ")[1]) || 0;
      const hdrs = headerList(head);
      const expected = createHash("sha1")
        .update(key + "258EAFA5-E914-47DA-95CA-C5AB0DC85B11").digest("base64");
      const upgradeOk = (lookupHeader(hdrs, "upgrade") ?? "").trim().toLowerCase() === "websocket";
      const connOk = (lookupHeader(hdrs, "connection") ?? "")
        .split(",").some((t) => t.trim().toLowerCase() === "upgrade");
      const acceptOk = (lookupHeader(hdrs, "sec-websocket-accept") ?? "").trim() === expected;
      if (code !== 101 || !upgradeOk || !connOk || !acceptOk)
        throw new Error("ws handshake rejected");
      const h = allocHandle();
      wsH.set(h, { id, server: false, closed: false });
      return h;
    } catch (e) {
      closeConn(id);
      throw e;
    }
  };
  const wsDeliver = (op, data, outOp, outPtr, outLen) => {
    const dv = H.dataView();
    dv.setUint8(Number(outOp), op);
    if (data.length === 0) { storeU64(outPtr, 0n); storeU64(outLen, 0n); }
    else storePtrLen(outPtr, outLen, data);
    return 0n;
  };

  const env = {
    // ---- http client ----
    sa_http_client_new(useTls, out) {
      if (out === 0n) return 2n;
      const h = allocHandle();
      clients.set(h, null);
      storeU64(out, BigInt(h));
      return 0n;
    },
    sa_http_client_new_v2(useTls, caPtr, caLen, out) {
      if (out === 0n) return 5n;
      storeU64(out, 0n);
      if (Number(caLen) > 0 && caPtr === 0n) return 5n;
      if (Number(caLen) > 0 && !existsSync(memStr(caPtr, caLen))) return 6n;
      const h = allocHandle();
      clients.set(h, null);
      storeU64(out, BigInt(h));
      return 0n;
    },
    sa_http_client_new_with_profile(pPtr, pLen, out) {
      if (pPtr === 0n || out === 0n) return 2n;
      const profile = memStr(pPtr, pLen);
      if (profile === "" || !profileOk(profile)) return 2n;
      const h = allocHandle();
      clients.set(h, null);
      storeU64(out, BigInt(h));
      return 0n;
    },
    sa_http_client_new_with_proxy(pPtr, pLen, out) {
      if (pPtr === 0n || out === 0n) return 2n;
      const purl = memStr(pPtr, pLen);
      if (purl === "" || !proxyOk(purl)) return 2n;
      const h = allocHandle();
      clients.set(h, purl);
      storeU64(out, BigInt(h));
      return 0n;
    },
    sa_http_client_new_with_profile_proxy(pPtr, pLen, xPtr, xLen, out) {
      if (pPtr === 0n || xPtr === 0n || out === 0n) return 2n;
      const profile = memStr(pPtr, pLen);
      const purl = memStr(xPtr, xLen);
      if (profile === "" || purl === "" || !profileOk(profile) || !proxyOk(purl))
        return 2n;
      const h = allocHandle();
      clients.set(h, purl);
      storeU64(out, BigInt(h));
      return 0n;
    },
    sa_http_client_req_new(client, method, urlPtr, urlLen, out) {
      const m = Number(method);
      if (!clients.has(Number(client)) || m < 1 || m > 9) return 2n;
      storeU64(out, BigInt(newReq(Number(client), m, memStr(urlPtr, urlLen))));
      return 0n;
    },
    sa_http_client_req_new_v2(client, method, urlPtr, urlLen, out) {
      if (out === 0n) return 5n;
      storeU64(out, 0n);
      const m = Number(method);
      if (!clients.has(Number(client)) || m < 1 || m > 9
          || Number(urlLen) <= 0 || urlPtr === 0n) return 5n;
      storeU64(out, BigInt(newReq(Number(client), m, memStr(urlPtr, urlLen))));
      return 0n;
    },
    sa_http_client_req_new_joined(client, method, tPtr, tLen, pPtr, pLen, preserve, out) {
      const m = Number(method);
      if (!clients.has(Number(client)) || m < 1 || m > 9
          || tPtr === 0n || pPtr === 0n || out === 0n) return 2n;
      const target = memStr(tPtr, tLen);
      const path = memStr(pPtr, pLen);
      const authStart = (() => {
        const i = target.indexOf("://");
        return i < 0 ? 0 : i + 3;
      })();
      let originLen = target.length;
      for (let i = authStart; i < target.length; i++)
        if ("/?#".includes(target[i])) { originLen = i; break; }
      const origin = target.slice(0, originLen);
      let url;
      if (preserve === 0n) {
        url = path.startsWith("/") ? origin + path : origin + "/" + path;
      } else {
        let base = "";
        if (originLen < target.length && target[originLen] === "/") {
          let e = originLen;
          while (e < target.length && target[e] !== "?" && target[e] !== "#") e++;
          while (e > originLen && target[e - 1] === "/") e--;
          if (e > originLen) base = target.slice(originLen, e);
        }
        let rel = path.replace(/^\/+/, "");
        if (base.endsWith("/v1") && rel.startsWith("v1/")) rel = rel.slice(3);
        url = rel === "" ? origin + base : origin + base + "/" + rel;
      }
      storeU64(out, BigInt(newReq(Number(client), m, url)));
      return 0n;
    },
    sa_http_client_req_add_header(req, kPtr, kLen, vPtr, vLen) {
      const r = reqs.get(Number(req));
      if (!r) return 2n;
      r.headers.unshift([memStr(kPtr, kLen), memStr(vPtr, vLen)]);
      return 0n;
    },
    sa_http_client_req_add_header_v2(req, kPtr, kLen, vPtr, vLen) {
      const r = reqs.get(Number(req));
      if (!r) return 5n;
      if ((Number(kLen) > 0 && kPtr === 0n) || (Number(vLen) > 0 && vPtr === 0n))
        return 5n;
      const key = Number(kLen) === 0 ? "" : memStr(kPtr, kLen);
      const value = Number(vLen) === 0 ? "" : memStr(vPtr, vLen);
      const nameOk = key !== "" && [...key].every((c) => {
        const code = c.codePointAt(0);
        return code > 32 && code < 127 && c !== ":";
      });
      const valueOk = ![...value].some((c) => c === "\r" || c === "\n");
      if (!nameOk || !valueOk) return 5n;
      r.headers.unshift([key, value]);
      return 0n;
    },
    sa_http_client_req_add_openai_auth(req, kPtr, kLen) {
      const r = reqs.get(Number(req));
      if (!r || kPtr === 0n) return 2n;
      const key = memStr(kPtr, kLen);
      if (key !== "") {
        r.headers.unshift(["authorization", "Bearer " + key]);
        r.headers.unshift(["x-api-key", key]);
      }
      return 0n;
    },
    sa_http_client_req_set_body(req, bPtr, bLen) {
      const r = reqs.get(Number(req));
      if (!r) return 2n;
      r.body = memBytes(bPtr, bLen);
      return 0n;
    },
    sa_http_client_req_set_body_v2(req, bPtr, bLen) {
      const r = reqs.get(Number(req));
      if (!r) return 5n;
      if (Number(bLen) > 0 && bPtr === 0n) return 5n;
      r.body = Number(bLen) === 0 ? Buffer.alloc(0) : memBytes(bPtr, bLen);
      return 0n;
    },
    sa_http_client_req_set_timeout_v2(req, _ms) {
      return reqs.has(Number(req)) ? 0n : 5n;
    },
    sa_http_client_req_set_max_response_bytes_v2(req, maxBytes) {
      const r = reqs.get(Number(req));
      if (!r || maxBytes <= 0n) return 5n;
      r.max = Number(maxBytes);
      return 0n;
    },
    sa_http_client_req_send(req, out) {
      const r = reqs.get(Number(req));
      if (!r) return 2n;
      try {
        storeU64(out, BigInt(sendReq(r, false)));
        return 0n;
      } catch { return 2n; }
    },
    sa_http_client_req_send_v2(req, out) {
      if (out === 0n) return 5n;
      storeU64(out, 0n);
      const r = reqs.get(Number(req));
      if (!r) return 5n;
      try {
        const resp = httpDoOnce(r);
        if (resp.body.length > r.max) return 4n;
        const h = allocHandle();
        resps.set(h, resp);
        storeU64(out, BigInt(h));
        return 0n;
      } catch { return 6n; }
    },
    sa_http_client_req_send_async(req, out) {
      const r = reqs.get(Number(req));
      if (!r || out === 0n) return 2n;
      let result = null;
      try { result = sendReq(r, false); } catch { result = null; }
      const op = allocHandle();
      asyncOps.set(op, result);
      storeU64(out, BigInt(op));
      return 0n;
    },
    sa_http_client_req_send_async_v2(req, out) {
      if (out === 0n) return 5n;
      storeU64(out, 0n);
      const r = reqs.get(Number(req));
      if (!r) return 5n;
      let result = null;
      try {
        const resp = httpDoOnce(r);
        if (resp.body.length <= r.max) {
          result = allocHandle();
          resps.set(result, resp);
        }
      } catch { result = null; }
      const op = allocHandle();
      asyncOps.set(op, result);
      storeU64(out, BigInt(op));
      return 0n;
    },
    sa_http_client_async_poll(op, out) {
      if (out === 0n || !asyncOps.has(Number(op))) return 2n;
      H.dataView().setUint8(Number(out), 1);
      return 0n;
    },
    sa_http_client_async_poll_v2(op, _timeoutMs, out) {
      if (out === 0n) return 5n;
      H.dataView().setUint8(Number(out), 0);
      if (!asyncOps.has(Number(op))) return 5n;
      H.dataView().setUint8(Number(out), 1);
      return 0n;
    },
    sa_http_client_async_take_response(op, out) {
      const v = asyncOps.get(Number(op));
      if (v === undefined || v === null || out === 0n) return 2n;
      asyncOps.set(Number(op), null);
      storeU64(out, BigInt(v));
      return 0n;
    },
    sa_http_client_async_take_response_v2(op, out) {
      if (out === 0n) return 5n;
      storeU64(out, 0n);
      if (!asyncOps.has(Number(op))) return 5n;
      const v = asyncOps.get(Number(op));
      if (v === null) return 6n;
      asyncOps.set(Number(op), null);
      storeU64(out, BigInt(v));
      return 0n;
    },
    sa_http_client_async_cancel_v2(op) {
      return asyncOps.has(Number(op)) ? 0n : 5n;
    },
    sa_http_client_async_free(op) {
      return asyncOps.delete(Number(op)) ? 0n : 2n;
    },
    sa_http_client_async_free_v2(op) {
      return asyncOps.delete(Number(op)) ? 0n : 5n;
    },
    sa_http_client_resp_status(resp) {
      return BigInt(resps.get(Number(resp))?.status ?? 0);
    },
    sa_http_client_resp_body_len(resp) {
      return BigInt(resps.get(Number(resp))?.body.length ?? 0);
    },
    sa_http_client_resp_body_ptr(resp) {
      const r = resps.get(Number(resp));
      return r ? intern(r.body) : 0n;
    },
    sa_http_client_resp_body_slice(resp, outPtr, outLen) {
      if (outPtr === 0n || outLen === 0n) return 2n;
      const r = resps.get(Number(resp));
      if (!r) return 2n;
      storePtrLen(outPtr, outLen, r.body);
      return 0n;
    },
    sa_http_client_resp_body_reader(resp, out) {
      const r = resps.get(Number(resp));
      if (!r) return 2n;
      const h = allocHandle();
      readersH.set(h, { resp: r, pos: 0 });
      storeU64(out, BigInt(h));
      return 0n;
    },
    sa_http_client_resp_read_chunk(reader, buf, cap, outLen) {
      const rd = readersH.get(Number(reader));
      if (!rd) return 2n;
      const n = Math.min(Number(cap), Math.max(0, rd.resp.body.length - rd.pos));
      if (n > 0) {
        H.writeMem(buf, rd.resp.body.subarray(rd.pos, rd.pos + n));
        rd.pos += n;
      }
      storeU64(outLen, BigInt(n));
      return 0n;
    },
    sa_http_client_resp_get_header(resp, kPtr, kLen, outPtr, outLen) {
      const r = resps.get(Number(resp));
      if (!r) return 2n;
      const v = lookupHeader(r.headers, memStr(kPtr, kLen));
      if (v === undefined) return 2n;
      storePtrLen(outPtr, outLen, v);
      return 0n;
    },
    sa_http_client_resp_header_count(resp) {
      return BigInt(resps.get(Number(resp))?.headers.length ?? 0);
    },
    sa_http_client_resp_header_at(resp, index, nPtr, nLen, vPtr, vLen) {
      if (nPtr === 0n || nLen === 0n || vPtr === 0n || vLen === 0n) return 2n;
      const r = resps.get(Number(resp));
      const i = Number(index);
      if (!r || i < 0 || i >= r.headers.length) return 2n;
      storePtrLen(nPtr, nLen, r.headers[i][0]);
      storePtrLen(vPtr, vLen, r.headers[i][1]);
      return 0n;
    },
    sa_http_fetch_bytes(urlPtr, urlLen, buf, cap, outLen) {
      if (outLen === 0n) return 1n;
      storeU64(outLen, 0n);
      const ulen = Number(urlLen);
      if (urlPtr === 0n || ulen <= 0 || ulen > 8192) return 1n;
      const url = memStr(urlPtr, urlLen);
      if (!url.startsWith("http://") && !url.startsWith("https://")) return 1n;
      try {
        const resp = httpDo({ method: 1, url, headers: [],
                              body: Buffer.alloc(0), proxy: null });
        storeU64(outLen, BigInt(resp.body.length));
        if (resp.body.length > Number(cap)) return 9n;
        if (resp.body.length > 0 && buf === 0n) return 1n;
        if (resp.body.length > 0) H.writeMem(buf, resp.body);
        return 0n;
      } catch { return 6n; }
    },
    sa_http_client_resp_free(resp) { return resps.delete(Number(resp)) ? 0n : 2n; },
    sa_http_client_body_reader_free(r) { return readersH.delete(Number(r)) ? 0n : 2n; },
    sa_http_client_req_free(r) { return reqs.delete(Number(r)) ? 0n : 2n; },
    sa_http_client_free(c) { return clients.delete(Number(c)) ? 0n : 2n; },

    // ---- sse ----
    sa_http_client_sse_post(urlPtr, urlLen, bPtr, bLen, kPtr, kLen, out) {
      if (out === 0n || urlPtr === 0n) return 1n;
      const headers = [["Accept", "text/event-stream"],
                       ["Content-Type", "application/json"]];
      if (kPtr !== 0n)
        headers.push(["Authorization", "Bearer " + memStr(kPtr, kLen)]);
      const req = { method: 2, url: memStr(urlPtr, urlLen),
                    headers: [...headers].reverse(),
                    body: Number(bLen) === 0 || bPtr === 0n
                      ? Buffer.alloc(0) : memBytes(bPtr, bLen),
                    proxy: null };
      let status = 0, body = Buffer.alloc(0), failed = false;
      try {
        const resp = httpDoOnce(req);
        status = resp.status; body = resp.body;
      } catch { failed = true; }
      const h = allocHandle();
      sseH.set(h, { status, body, pos: 0, failed });
      storeU64(out, BigInt(h));
      return 0n;
    },
    sa_http_client_sse_read(h, buf, cap, outLen) {
      const s = sseH.get(Number(h));
      if (!s) return 1n;
      if (buf === 0n || outLen === 0n) return 1n;
      storeU64(outLen, 0n);
      if (Number(cap) <= 0) return 0n;
      const n = Math.min(Number(cap), Math.max(0, s.body.length - s.pos));
      if (n > 0) {
        H.writeMem(buf, s.body.subarray(s.pos, s.pos + n));
        s.pos += n;
      }
      storeU64(outLen, BigInt(n));
      return 0n;
    },
    sa_http_client_sse_poll(h, out) {
      const s = sseH.get(Number(h));
      if (!s || out === 0n) return 1n;
      H.dataView().setUint8(Number(out), s.failed ? 2 : 1);
      return 0n;
    },
    sa_http_client_sse_status(h) {
      return BigInt(sseH.get(Number(h))?.status ?? 0);
    },
    sa_http_client_sse_free(h) { return sseH.delete(Number(h)) ? 0n : 1n; },
    sa_http_client_sse_turn_free() { return 0n; },
    sa_http_client_sse_turn_free_all() { return 0n; },

    // ---- websocket client ----
    sa_http_client_websocket_connect(client, urlPtr, urlLen, out) {
      if (!clients.has(Number(client)) || urlPtr === 0n || out === 0n) return 2n;
      storeU64(out, 0n);
      try {
        storeU64(out, BigInt(wsConnect(memStr(urlPtr, urlLen), [], null)));
        return 0n;
      } catch { return 2n; }
    },
    sa_http_client_websocket_connect_v2(client, urlPtr, urlLen, _timeoutMs, out) {
      if (out === 0n) return 5n;
      storeU64(out, 0n);
      if (!clients.has(Number(client)) || urlPtr === 0n) return 5n;
      try {
        storeU64(out, BigInt(wsConnect(memStr(urlPtr, urlLen), [], null)));
        return 0n;
      } catch { return 6n; }
    },
    sa_http_client_websocket_connect_unix_v2(client, pPtr, pLen, urlPtr, urlLen, _timeoutMs, out) {
      if (out === 0n) return 5n;
      storeU64(out, 0n);
      if (!clients.has(Number(client)) || pPtr === 0n || Number(pLen) <= 0
          || urlPtr === 0n || Number(urlLen) <= 0) return 5n;
      try {
        storeU64(out, BigInt(wsConnect(memStr(urlPtr, urlLen), [],
                                       memStr(pPtr, pLen))));
        return 0n;
      } catch { return 6n; }
    },
    sa_http_client_req_websocket_connect_v2(req, _timeoutMs, out) {
      if (out === 0n) return 5n;
      storeU64(out, 0n);
      const r = reqs.get(Number(req));
      if (!r) return 5n;
      try {
        storeU64(out, BigInt(wsConnect(r.url, [...r.headers].reverse(), null)));
        return 0n;
      } catch { return 6n; }
    },
    sa_http_client_req_websocket_connect_unix_v2(req, pPtr, pLen, _timeoutMs, out) {
      if (out === 0n) return 5n;
      storeU64(out, 0n);
      const r = reqs.get(Number(req));
      if (!r || pPtr === 0n || Number(pLen) <= 0) return 5n;
      try {
        storeU64(out, BigInt(wsConnect(r.url, [...r.headers].reverse(),
                                       memStr(pPtr, pLen))));
        return 0n;
      } catch { return 6n; }
    },
    sa_http_websocket_write(h, opcode, pPtr, pLen) {
      const ws = wsH.get(Number(h));
      if (!ws) return 2n;
      try {
        const payload = Number(pLen) === 0 ? Buffer.alloc(0) : memBytes(pPtr, pLen);
        wsWriteFrame(ws.id, Number(opcode) & 0x0f, payload, true);
        return 0n;
      } catch { return 2n; }
    },
    sa_http_websocket_write_v2(h, opcode, pPtr, pLen, outLen) {
      if (outLen === 0n) return 5n;
      storeU64(outLen, 0n);
      const ws = wsH.get(Number(h));
      if (!ws) return 5n;
      const plen = Number(pLen);
      if (plen > 16 * 1024 * 1024) return 4n;
      if (plen > 0 && pPtr === 0n) return 5n;
      try {
        wsWriteFrame(ws.id, Number(opcode) & 0x0f,
                     plen === 0 ? Buffer.alloc(0) : memBytes(pPtr, pLen), true);
        storeU64(outLen, BigInt(plen));
        return 0n;
      } catch { return 6n; }
    },
    sa_http_websocket_read(h, maxLen, outOp, outPtr, outLen) {
      const ws = wsH.get(Number(h));
      if (!ws) return 2n;
      if (outOp === 0n || outPtr === 0n || outLen === 0n) return 2n;
      try {
        const [op, data] = wsReadMessage(ws, Number(maxLen));
        return wsDeliver(op, data, outOp, outPtr, outLen);
      } catch { return 2n; }
    },
    sa_http_websocket_read_v2(h, maxLen, outOp, outPtr, outLen) {
      const ws = wsH.get(Number(h));
      if (!ws) return 5n;
      if (outOp === 0n || outPtr === 0n || outLen === 0n) return 5n;
      try {
        const [op, data] = wsReadMessage(ws, Number(maxLen));
        return wsDeliver(op, data, outOp, outPtr, outLen);
      } catch { return 6n; }
    },
    sa_http_websocket_poll_v2(h, interests, timeoutMs, outEvents) {
      if (outEvents === 0n) return 5n;
      storeU32(outEvents, 0);
      const ws = wsH.get(Number(h));
      if (!ws) return 5n;
      try {
        const r = readerOf(ws.id);
        let events = 0;
        if (Number(interests) & 1) {
          if (r.buf.length > 0 || r.eof) events |= 1;
          else {
            const resp = rpc({ op: "poll", id: ws.id, interests: 1 },
                             Math.max(0, Number(timeoutMs)));
            if (resp.error) return 6n;
            if (resp.events & 1) events |= 1;
          }
        }
        if (Number(interests) & 2) events |= 2;
        storeU32(outEvents, events);
        if (events === 0 && Number(timeoutMs) > 0) return 3n;
        return 0n;
      } catch { return 6n; }
    },
    sa_http_websocket_close_v2(h, code, rPtr, rLen) {
      const ws = wsH.get(Number(h));
      if (!ws) return 5n;
      if (Number(rLen) > 123) return 4n;
      if (Number(rLen) > 0 && rPtr === 0n) return 5n;
      try {
        const payload = Buffer.alloc(2 + Number(rLen));
        payload.writeUInt16BE(Number(code) & 0xffff, 0);
        if (Number(rLen) > 0) memBytes(rPtr, rLen).copy(payload, 2);
        wsWriteFrame(ws.id, 8, payload, true);
      } catch { return 6n; }
      closeConn(ws.id);
      wsH.delete(Number(h));
      return 0n;
    },
    sa_http_websocket_free(h) {
      const ws = wsH.get(Number(h));
      if (!ws) return 2n;
      wsH.delete(Number(h));
      closeConn(ws.id);
      return 0n;
    },
    sa_http_websocket_free_v2(h) {
      const ws = wsH.get(Number(h));
      if (!ws) return 5n;
      wsH.delete(Number(h));
      closeConn(ws.id);
      return 0n;
    },

    // ---- http server ----
    sa_http_server_new(out) {
      const h = allocHandle();
      servers.set(h, { id: null, maxBody: 2097152, stopped: false });
      storeU64(out, BigInt(h));
      return 0n;
    },
    sa_http_server_new_v2(out) {
      if (out === 0n) return 5n;
      return env.sa_http_server_new(out);
    },
    sa_http_server_start(srv, hostPtr, hostLen, port) {
      return serverStart(srv, hostPtr, hostLen, port, false);
    },
    sa_http_server_start_v2(srv, hostPtr, hostLen, port) {
      return serverStart(srv, hostPtr, hostLen, port, true);
    },
    sa_http_server_accept(srv, out) { return serverAccept(srv, -1, out, false); },
    sa_http_server_accept_v2(srv, timeoutMs, out) {
      return serverAccept(srv, Number(timeoutMs), out, true);
    },
    sa_http_server_try_ready_v2(srv, timeoutMs, out) {
      if (Number(timeoutMs) === 0) {
        if (out === 0n) return 5n;
        return 5n;
      }
      return serverAccept(srv, 0, out, true, true);
    },
    sa_http_server_req_get_method(req, outPtr, outLen) {
      const r = sreqs.get(Number(req));
      if (!r) return 2n;
      storePtrLen(outPtr, outLen, r.method);
      return 0n;
    },
    sa_http_server_req_get_path(req, outPtr, outLen) {
      const r = sreqs.get(Number(req));
      if (!r) return 2n;
      storePtrLen(outPtr, outLen, r.path);
      return 0n;
    },
    sa_http_server_req_get_target_v2(req, outPtr, outLen) {
      if (outPtr === 0n || outLen === 0n) return 5n;
      storeU64(outPtr, 0n); storeU64(outLen, 0n);
      const r = sreqs.get(Number(req));
      if (!r) return 5n;
      storePtrLen(outPtr, outLen, r.target);
      return 0n;
    },
    sa_http_server_req_get_query_v2(req, outPtr, outLen) {
      if (outPtr === 0n || outLen === 0n) return 5n;
      storeU64(outPtr, 0n); storeU64(outLen, 0n);
      const r = sreqs.get(Number(req));
      if (!r) return 5n;
      const qi = r.target.indexOf("?");
      storePtrLen(outPtr, outLen, qi < 0 ? "" : r.target.slice(qi + 1));
      return 0n;
    },
    sa_http_server_req_get_header(req, kPtr, kLen, outPtr, outLen) {
      const r = sreqs.get(Number(req));
      if (!r) return 2n;
      const v = lookupHeader(r.headers, memStr(kPtr, kLen));
      if (v === undefined) return 2n;
      storePtrLen(outPtr, outLen, v);
      return 0n;
    },
    sa_http_server_req_get_body(req, outPtr, outLen) {
      const r = sreqs.get(Number(req));
      if (!r) return 2n;
      storePtrLen(outPtr, outLen, r.body);
      return 0n;
    },
    sa_http_server_req_peer_addr_v2(req, buf, cap, outLen, outPort) {
      if (outLen === 0n || outPort === 0n) return 5n;
      storeU64(outLen, 0n);
      storeU32(outPort, 0);
      if (Number(cap) > 0 && buf === 0n) return 5n;
      const r = sreqs.get(Number(req));
      if (!r) return 5n;
      if (!r.peer) return 5n;
      const text = r.peer.address;
      storeU32(outPort, r.peer.port);
      storeU64(outLen, BigInt(text.length));
      if (Number(cap) < text.length) return 4n;
      H.writeMem(buf, Buffer.from(text, "utf8"));
      return 0n;
    },
    sa_http_server_req_free(req) { return sreqs.delete(Number(req)) ? 0n : 2n; },
    sa_http_server_req_free_v2(req) { return sreqs.delete(Number(req)) ? 0n : 5n; },
    sa_http_server_resp_stream_new(req, status, out) {
      return respNew(req, status, out, true, false);
    },
    sa_http_server_resp_stream_new_v2(req, status, out) {
      return respNew(req, status, out, true, true);
    },
    sa_http_server_resp_new(req, status, out) {
      return respNew(req, status, out, false, false);
    },
    sa_http_server_resp_new_v2(req, status, out) {
      return respNew(req, status, out, false, true);
    },
    sa_http_server_resp_add_header_v2(resp, nPtr, nLen, vPtr, vLen) {
      return respAddHeader(resp, nPtr, nLen, vPtr, vLen);
    },
    sa_http_server_resp_stream_add_header_v2(resp, nPtr, nLen, vPtr, vLen) {
      return respAddHeader(resp, nPtr, nLen, vPtr, vLen);
    },
    sa_http_server_resp_set_content_type(resp, ctPtr, ctLen) {
      const r = sresps.get(Number(resp));
      if (!r) return 2n;
      r.ct = memStr(ctPtr, ctLen);
      return 0n;
    },
    sa_http_server_resp_send_head_v2(resp, contentLength) {
      const r = sresps.get(Number(resp));
      if (!r) return 5n;
      if (r.ended || r.sent) return 2n;
      try {
        streamWriteAll(r.id, Buffer.from(
          `HTTP/1.1 ${r.status} ${reason(r.status)}\r\n${respHeadLines(r)}`
          + `Content-Length: ${contentLength}\r\nConnection: close\r\n\r\n`,
          "latin1"));
        r.sent = true;
        r.ended = true;
        closeConn(r.id);
        return 0n;
      } catch { return 6n; }
    },
    sa_http_server_resp_stream_write(resp, bPtr, bLen) {
      return respStreamWrite(resp, bPtr, bLen, false);
    },
    sa_http_server_resp_stream_write_v2(resp, bPtr, bLen) {
      return respStreamWrite(resp, bPtr, bLen, true);
    },
    sa_http_server_resp_stream_flush(resp) { return respFlush(resp, false); },
    sa_http_server_resp_stream_flush_v2(resp) { return respFlush(resp, true); },
    sa_http_server_resp_stream_end(resp) { return respEnd(resp, false); },
    sa_http_server_resp_stream_end_v2(resp) { return respEnd(resp, true); },
    sa_http_server_resp_send(resp, bPtr, bLen) { return respSend(resp, bPtr, bLen, false); },
    sa_http_server_resp_send_v2(resp, bPtr, bLen) { return respSend(resp, bPtr, bLen, true); },
    sa_http_server_resp_send_file_v2(resp, fileFd, offset, count, _timeoutMs, outSent) {
      if (outSent === 0n) return 5n;
      storeU64(outSent, 0n);
      if (fileFd < 0n || fileFd > 2147483647n) return 5n;
      const r = sresps.get(Number(resp));
      if (!r) return 5n;
      if (r.ended || r.sent) return 2n;
      try {
        streamWriteAll(r.id, Buffer.from(
          `HTTP/1.1 ${r.status} ${reason(r.status)}\r\n${respHeadLines(r)}`
          + `Content-Length: ${count}\r\nConnection: close\r\n\r\n`,
          "latin1"));
        r.sent = true;
        let sent = 0;
        let pos = Number(offset);
        const total = Number(count);
        while (sent < total) {
          const want = Math.min(CHUNK, total - sent);
          const buf = Buffer.alloc(want);
          const n = readSync(Number(fileFd), buf, 0, want, pos);
          if (n === 0) break;
          streamWriteAll(r.id, buf.subarray(0, n));
          sent += n;
          pos += n;
        }
        storeU64(outSent, BigInt(sent));
        r.ended = true;
        closeConn(r.id);
        return sent === total ? 0n : 6n;
      } catch { return 6n; }
    },
    sa_http_server_resp_stream_free(resp) {
      return sresps.delete(Number(resp)) ? 0n : 2n;
    },
    sa_http_server_resp_stream_free_v2(resp) {
      return sresps.delete(Number(resp)) ? 0n : 5n;
    },
    sa_http_server_resp_free(resp) { return sresps.delete(Number(resp)) ? 0n : 2n; },
    sa_http_server_resp_free_v2(resp) { return sresps.delete(Number(resp)) ? 0n : 5n; },
    sa_http_server_hist_v2() { return 0n; },
    sa_http_server_hist_reset_v2(srv) {
      return servers.has(Number(srv)) ? 0n : 5n;
    },
    sa_http_server_free(srv) { return serverFree(srv, false); },
    sa_http_server_free_v2(srv) { return serverFree(srv, true); },
    sa_http_server_set_max_body_bytes(srv, maxb) {
      const s = servers.get(Number(srv));
      if (!s) return 2n;
      if (maxb <= 0n || maxb > 1073741824n) return 2n;
      s.maxBody = Number(maxb);
      return 0n;
    },
    sa_http_server_stop_serving(srv) {
      const s = servers.get(Number(srv));
      if (!s) return 2n;
      s.stopped = true;
      if (s.id !== null) rpc({ op: "close", id: s.id }, 5000);
      return 0n;
    },
    sa_http_server_serve_threaded(srv, _numThreads, handler, ctx, maxRequests) {
      const s = servers.get(Number(srv));
      if (!s || s.id === null) return 2n;
      let served = 0n;
      while (!s.stopped && (maxRequests === 0n || served < maxRequests)) {
        const out = hostAlloc(Buffer.alloc(8));
        const rc = serverAccept(srv, -1, out, false);
        if (rc !== 0n) return s.stopped ? 0n : 2n;
        served++;
        const reqH = H.loadU64(out);
        if (callEntry(handler, reqH, ctx) === null) return 2n;
      }
      return 0n;
    },
    sa_http_server_websocket_upgrade(req, out) {
      return serverWsUpgrade(req, out, false);
    },
    sa_http_server_websocket_upgrade_v2(req, out) {
      return serverWsUpgrade(req, out, true);
    },
    sa_http_server_websocket_read(h, maxLen, outOp, outPtr, outLen) {
      return serverWsRead(h, maxLen, outOp, outPtr, outLen, false);
    },
    sa_http_server_websocket_read_v2(h, maxLen, outOp, outPtr, outLen) {
      return serverWsRead(h, maxLen, outOp, outPtr, outLen, true);
    },
    sa_http_server_websocket_write(h, opcode, pPtr, pLen) {
      return serverWsWrite(h, opcode, pPtr, pLen, false);
    },
    sa_http_server_websocket_write_v2(h, opcode, pPtr, pLen) {
      return serverWsWrite(h, opcode, pPtr, pLen, true);
    },
    sa_http_server_websocket_poll_v2(h, interests, timeoutMs, outEvents) {
      if (outEvents === 0n) return 5n;
      storeU32(outEvents, 0);
      const ws = wsH.get(Number(h));
      if (!ws || !ws.server) return 5n;
      if (ws.closed) return 2n;
      try {
        const r = readerOf(ws.id);
        let events = 0;
        if (Number(interests) & 1) {
          if (r.buf.length > 0 || r.eof) events |= 1;
          else {
            const resp = rpc({ op: "poll", id: ws.id, interests: 1 },
                             Math.max(0, Number(timeoutMs)));
            if (resp.error) return 6n;
            if (resp.events & 1) events |= 1;
          }
        }
        if (Number(interests) & 2) events |= 2;
        storeU32(outEvents, events);
        if (events === 0 && Number(timeoutMs) > 0) return 3n;
        return 0n;
      } catch { return 6n; }
    },
    sa_http_server_websocket_close_v2(h, code, rPtr, rLen) {
      const ws = wsH.get(Number(h));
      if (!ws || !ws.server) return 5n;
      if (Number(rLen) > 123) return 4n;
      try {
        const payload = Buffer.alloc(2 + Number(rLen));
        payload.writeUInt16BE(Number(code) & 0xffff, 0);
        if (Number(rLen) > 0) memBytes(rPtr, rLen).copy(payload, 2);
        wsWriteFrame(ws.id, 8, payload, false);
      } catch { return 6n; }
      ws.closed = true;
      closeConn(ws.id);
      wsH.delete(Number(h));
      return 0n;
    },
    sa_http_server_websocket_free(h) {
      const ws = wsH.get(Number(h));
      if (!ws || !ws.server) return 2n;
      wsH.delete(Number(h));
      closeConn(ws.id);
      return 0n;
    },
    sa_http_server_websocket_free_v2(h) {
      const ws = wsH.get(Number(h));
      if (!ws || !ws.server) return 5n;
      wsH.delete(Number(h));
      closeConn(ws.id);
      return 0n;
    },
  };

  function serverStart(srv, hostPtr, hostLen, port, v2) {
    const s = servers.get(Number(srv));
    if (v2 && (Number(hostLen) === 0 || hostPtr === 0n)) return 5n;
    if (!s) return v2 ? 5n : 2n;
    const host = memStr(hostPtr, hostLen);
    const r = rpc({ op: "listen", host, port: Number(port) }, 10000);
    if (r.error) return v2 ? 6n : 2n;
    s.id = r.id;
    s.local = r.local;
    return 0n;
  }
  function serverAccept(srv, timeoutMs, out, v2, tryReady = false) {
    const s = servers.get(Number(srv));
    if (v2 && out === 0n) return 5n;
    if (v2) storeU64(out, 0n);
    if (!s || s.id === null) return v2 ? 5n : 2n;
    const waitMs = timeoutMs < 0 ? BLOCK_CAP_MS : timeoutMs;
    const r = rpc({ op: "accept", id: s.id }, waitMs);
    if (r.error) return v2 ? 6n : 2n;
    if (r.timeout) return tryReady || timeoutMs === 0 ? 1n : 3n;
    const id = r.id;
    try {
      const head = readUntilHeaders(id);
      const reqLine = (head.split("\n")[0] ?? "").trim();
      const parts = reqLine.split(" ").filter((x) => x !== "");
      const method = parts[0] ?? "";
      const target = parts[1] ?? "/";
      const qi = target.indexOf("?");
      const path = qi < 0 ? target : target.slice(0, qi);
      const hdrs = headerList(head);
      const te = lookupHeader(hdrs, "transfer-encoding");
      const chunked = te !== undefined && te.toLowerCase().includes("c");
      const cl = lookupHeader(hdrs, "content-length");
      const clen = cl !== undefined ? (Number.parseInt(cl.trim(), 10) || 0) : 0;
      const body = chunked ? readBody(id, 0, true)
        : clen > 0 ? readBody(id, clen, false) : Buffer.alloc(0);
      const h = allocHandle();
      sreqs.set(h, { id, method, path, target, headers: hdrs,
                     body: Buffer.from(body), peer: r.peer });
      storeU64(out, BigInt(h));
      return 0n;
    } catch {
      closeConn(id);
      return v2 ? 6n : 2n;
    }
  }
  function respNew(req, status, out, chunked, v2) {
    const st = Number(status);
    if (v2 && (st < 100 || st > 599 || out === 0n)) return 5n;
    if (v2) storeU64(out, 0n);
    const r = sreqs.get(Number(req));
    if (!r) return v2 ? 5n : 2n;
    const h = allocHandle();
    sresps.set(h, { id: r.id, status: st, chunked, sent: false,
                    buf: Buffer.alloc(0), ended: false, ct: null, headers: [] });
    storeU64(out, BigInt(h));
    return 0n;
  }
  function respHeadLines(r) {
    return (r.ct !== null ? `Content-Type: ${r.ct}\r\n` : "")
      + r.headers.map(([k, v]) => `${k}: ${v}\r\n`).join("");
  }
  function respAddHeader(resp, nPtr, nLen, vPtr, vLen) {
    if (Number(nLen) === 0 || nPtr === 0n
        || (Number(vLen) > 0 && vPtr === 0n)) return 5n;
    const r = sresps.get(Number(resp));
    if (!r) return 5n;
    if (r.sent || r.ended) return 2n;
    const hn = memStr(nPtr, nLen);
    const hv = Number(vLen) > 0 ? memStr(vPtr, vLen) : "";
    const tokenOk = /^[A-Za-z0-9!#$%&'*+\-.^_`|~]+$/.test(hn);
    const valueOk = [...hv].every((c) => c === "\t" || (c >= " " && c !== "\x7f"));
    if (!tokenOk || !valueOk) return 5n;
    const lower = hn.toLowerCase();
    if (lower === "content-type") { r.ct = hv; return 0n; }
    if (["content-length", "connection", "transfer-encoding"].includes(lower))
      return 5n;
    r.headers.push([hn, hv]);
    return 0n;
  }
  function respStreamWrite(resp, bPtr, bLen, v2) {
    const blen = Number(bLen);
    if (v2 && blen > 16777216) return 4n;
    if (v2 && blen > 0 && bPtr === 0n) return 5n;
    const r = sresps.get(Number(resp));
    if (!r) return v2 ? 5n : 2n;
    if (r.ended) return 2n;
    if (blen > 0) r.buf = Buffer.concat([r.buf, memBytes(bPtr, bLen)]);
    return 0n;
  }
  function respFlush(resp, v2) {
    const r = sresps.get(Number(resp));
    if (!r) return v2 ? 5n : 2n;
    if (r.ended) return 2n;
    try {
      if (!r.sent) {
        const te = r.chunked ? "Transfer-Encoding: chunked\r\n" : "";
        streamWriteAll(r.id, Buffer.from(
          `HTTP/1.1 ${r.status} ${reason(r.status)}\r\n${respHeadLines(r)}${te}`
          + "Connection: close\r\n\r\n", "latin1"));
        r.sent = true;
      }
      if (r.chunked && r.buf.length > 0) {
        streamWriteAll(r.id, Buffer.concat([
          Buffer.from(r.buf.length.toString(16) + "\r\n", "latin1"),
          r.buf, Buffer.from("\r\n", "latin1")]));
        r.buf = Buffer.alloc(0);
      }
      return 0n;
    } catch { return 2n; }
  }
  function respEnd(resp, v2) {
    const r = sresps.get(Number(resp));
    if (!r) return v2 ? 5n : 2n;
    if (r.ended) return 2n;
    try {
      if (!r.sent) {
        const te = r.chunked ? "Transfer-Encoding: chunked\r\n"
          : `Content-Length: ${r.buf.length}\r\n`;
        streamWriteAll(r.id, Buffer.from(
          `HTTP/1.1 ${r.status} ${reason(r.status)}\r\n${respHeadLines(r)}${te}`
          + "Connection: close\r\n\r\n", "latin1"));
        r.sent = true;
      }
      if (r.chunked) {
        if (r.buf.length > 0)
          streamWriteAll(r.id, Buffer.concat([
            Buffer.from(r.buf.length.toString(16) + "\r\n", "latin1"),
            r.buf, Buffer.from("\r\n", "latin1")]));
        streamWriteAll(r.id, Buffer.from("0\r\n\r\n", "latin1"));
      } else if (r.buf.length > 0) streamWriteAll(r.id, r.buf);
      r.buf = Buffer.alloc(0);
      r.ended = true;
      closeConn(r.id);
      return 0n;
    } catch { return 2n; }
  }
  function respSend(resp, bPtr, bLen, v2) {
    const r = sresps.get(Number(resp));
    if (!r) return v2 ? 5n : 2n;
    if (r.ended) return 2n;
    try {
      const body = Number(bLen) > 0 ? memBytes(bPtr, bLen) : Buffer.alloc(0);
      streamWriteAll(r.id, Buffer.concat([
        Buffer.from(`HTTP/1.1 ${r.status} ${reason(r.status)}\r\n`
          + `${respHeadLines(r)}Content-Length: ${body.length}\r\n`
          + "Connection: close\r\n\r\n", "latin1"), body]));
      r.ended = true;
      closeConn(r.id);
      return 0n;
    } catch { return 2n; }
  }
  function serverFree(srv, v2) {
    const s = servers.get(Number(srv));
    if (!s) return v2 ? 5n : 2n;
    servers.delete(Number(srv));
    if (s.id !== null) rpc({ op: "close", id: s.id }, 5000);
    return 0n;
  }
  function serverWsUpgrade(req, out, v2) {
    const fail = v2 ? 5n : 2n;
    if (out === 0n) return fail;
    if (v2) storeU64(out, 0n);
    const r = sreqs.get(Number(req));
    if (!r) return fail;
    const get = (n) => lookupHeader(r.headers, n)?.trim();
    const upgradeOk = (get("upgrade") ?? "").toLowerCase() === "websocket";
    const connOk = (get("connection") ?? "").split(",")
      .some((t) => t.trim().toLowerCase() === "upgrade");
    const key = get("sec-websocket-key");
    const keyOk = key !== undefined && key.length === 24
      && Buffer.from(key, "base64").length === 16;
    const versionOk = get("sec-websocket-version") === "13";
    if (!(upgradeOk && connOk && keyOk && versionOk)) return fail;
    try {
      const accept = createHash("sha1")
        .update(key + "258EAFA5-E914-47DA-95CA-C5AB0DC85B11").digest("base64");
      streamWriteAll(r.id, Buffer.from(
        "HTTP/1.1 101 Switching Protocols\r\nupgrade: websocket\r\n"
        + `connection: Upgrade\r\nsec-websocket-accept: ${accept}\r\n\r\n`,
        "latin1"));
      sreqs.delete(Number(req));
      const h = allocHandle();
      wsH.set(h, { id: r.id, server: true, closed: false });
      storeU64(out, BigInt(h));
      return 0n;
    } catch { return v2 ? 6n : 2n; }
  }
  function serverWsRead(h, maxLen, outOp, outPtr, outLen, v2) {
    if (outOp === 0n || outPtr === 0n || outLen === 0n)
      return v2 ? 5n : 2n;
    if (v2) {
      H.dataView().setUint8(Number(outOp), 0);
      storeU64(outPtr, 0n);
      storeU64(outLen, 0n);
    }
    const ws = wsH.get(Number(h));
    if (!ws || !ws.server) return v2 ? 5n : 2n;
    if (ws.closed) return 2n;
    try {
      const [op, data] = wsReadMessage(
        ws, Math.min(Number(maxLen), 16 * 1024 * 1024));
      return wsDeliver(op, data, outOp, outPtr, outLen);
    } catch { return v2 ? 6n : 2n; }
  }
  function serverWsWrite(h, opcode, pPtr, pLen, v2) {
    const ws = wsH.get(Number(h));
    if (!ws || !ws.server) return v2 ? 5n : 2n;
    if (ws.closed) return 2n;
    try {
      const payload = Number(pLen) === 0 ? Buffer.alloc(0) : memBytes(pPtr, pLen);
      wsWriteFrame(ws.id, Number(opcode) & 0x0f, payload, false);
      return 0n;
    } catch { return v2 ? 6n : 2n; }
  }

  // ---- sse turn (LLM streaming; interp parser mirrored) ----
  const sseTurn = (ex, a) => {
    const [urlPtr, urlLen, bPtr, bLen, kPtr, kLen, apiMode,
           outText, outTextLen, outCalls, outCallsLen,
           outUsage, outUsageLen, outReason, outReasonLen] = a;
    if (outText === 0n || outTextLen === 0n || outCalls === 0n || outCallsLen === 0n)
      return 2n;
    for (const p of [outText, outTextLen, outCalls, outCallsLen]) storeU64(p, 0n);
    if (ex && outUsage !== 0n && outUsageLen !== 0n) {
      storeU64(outUsage, 0n); storeU64(outUsageLen, 0n);
    }
    if (ex && outReason !== 0n && outReasonLen !== 0n) {
      storeU64(outReason, 0n); storeU64(outReasonLen, 0n);
    }
    if (urlPtr === 0n) return 2n;
    const headers = [["Accept", "text/event-stream"],
                     ["Content-Type", "application/json"]];
    if (kPtr !== 0n)
      headers.push(["Authorization", "Bearer " + memStr(kPtr, kLen)]);
    const req = { method: 2, url: memStr(urlPtr, urlLen),
                  headers: [...headers].reverse(),
                  body: Number(bLen) === 0 || bPtr === 0n
                    ? Buffer.alloc(0) : memBytes(bPtr, bLen),
                  proxy: null };
    let resp;
    try { resp = httpDo(req); } catch { return 2n; }
    if (resp.status !== 200) return 2n;
    let text = "", reasoning = "", usage = "";
    const calls = [];
    let active = []; // [key, cid, name, argsRef]
    let streamDone = false;
    const finalize = (key) => {
      const e = active.find((x) => x[0] === key);
      if (!e) return;
      active = active.filter((x) => x !== e);
      if (e[2] !== "") calls.push([e[1], e[2], e[3].v]);
    };
    const captureUsage = (payload) => {
      const m = payload.match(/"usage"\s*:\s*\{/);
      if (!m) return;
      let i = m.index + m[0].length - 1;
      let depth = 0, inStr = false, esc = false;
      for (let k = i; k < payload.length; k++) {
        const c = payload[k];
        if (inStr) {
          if (esc) esc = false;
          else if (c === "\\") esc = true;
          else if (c === '"') inStr = false;
        } else if (c === '"') inStr = true;
        else if (c === "{") depth++;
        else if (c === "}") {
          depth--;
          if (depth === 0) { usage = payload.slice(i, k + 1); return; }
        }
      }
    };
    const handleEvent = (payload) => {
      captureUsage(payload);
      let root;
      try { root = JSON.parse(payload); } catch { return; }
      if (apiMode === 0n) {
        if (root.type === "response.output_text.delta"
            && typeof root.delta === "string") {
          H.stdoutWrite(root.delta); text += root.delta;
        } else if ((root.type === "response.reasoning_summary_text.delta"
                    || root.type === "response.reasoning_text.delta")
                   && typeof root.delta === "string") {
          reasoning += root.delta;
        } else if (root.type === "response.output_item.added"
                   && root.item?.type === "function_call") {
          const cid = root.item.call_id ?? "";
          finalize(cid);
          active.push([cid, cid, root.item.name ?? "", { v: "" }]);
        } else if (root.type === "response.function_call_arguments.delta") {
          let target = active.find((x) => x[0] === root.item_id)
            ?? active[active.length - 1];
          if (target && typeof root.delta === "string") target[3].v += root.delta;
        } else if (root.type === "response.completed") streamDone = true;
      } else {
        const delta = root.choices?.[0]?.delta;
        if (!delta) return;
        if (typeof delta.content === "string") {
          H.stdoutWrite(delta.content); text += delta.content;
        }
        if (typeof delta.reasoning === "string") reasoning += delta.reasoning;
        if (typeof delta.reasoning_content === "string")
          reasoning += delta.reasoning_content;
        for (const tc of delta.tool_calls ?? []) {
          const idx = String(tc.index ?? 0);
          if (tc.id !== undefined) {
            finalize(idx);
            active.push([idx, tc.id, tc.function?.name ?? "",
                         { v: tc.function?.arguments ?? "" }]);
          } else {
            const target = active.find((x) => x[0] === idx);
            if (target && typeof tc.function?.arguments === "string")
              target[3].v += tc.function.arguments;
          }
        }
      }
    };
    const bodyText = resp.body.toString("utf8");
    for (const ev of bodyText.split(/\r\n\r\n|\n\n/)) {
      if (streamDone) break;
      if (ev === "") continue;
      const parts = [];
      let isDone = false;
      for (const line of ev.split("\n")) {
        const t = line.trim();
        if (t.startsWith("data:")) {
          const d = t.slice(5).trim();
          if (d === "[DONE]") isDone = true;
          else parts.push(d);
        }
      }
      if (isDone) streamDone = true;
      else if (parts.length) handleEvent(parts.join("\n"));
    }
    for (const e of [...active]) if (e[2] !== "") calls.push([e[1], e[2], e[3].v]);
    H.stdoutWrite("\n");
    const esc = (s) => s.replace(/\\/g, "\\\\").replace(/"/g, '\\"')
      .replace(/\n/g, "\\n").replace(/\r/g, "\\r").replace(/\t/g, "\\t");
    const callsJson = "[" + calls.map(([cid, nm, args]) =>
      `{"call_id":"${esc(cid)}","name":"${esc(nm)}","args":"${esc(args)}"}`)
      .join(",") + "]";
    storePtrLen(outText, outTextLen, text);
    storePtrLen(outCalls, outCallsLen, callsJson);
    if (ex && outUsage !== 0n && outUsageLen !== 0n)
      storePtrLen(outUsage, outUsageLen, usage);
    if (ex && outReason !== 0n && outReasonLen !== 0n)
      storePtrLen(outReason, outReasonLen, reasoning);
    return calls.length ? 1n : 0n;
  };
  env.sa_http_client_sse_turn = (...a) => sseTurn(false, a);
  env.sa_http_client_sse_turn_ex = (...a) => sseTurn(true, a);

  // ---- net tcp/udp/addr ----
  const streams = new Map();   // h -> {id, opts:{}}
  const listeners = new Map(); // h -> {id, local}
  const udps = new Map();      // h -> {id, opts:{}}
  const addrs = new Map();     // h -> {address, port, family, scope}
  const unixAddrs = new Map(); // h -> {kind, bytes}
  const allocAddr = (a) => {
    const h = allocHandle();
    addrs.set(h, { address: a?.address ?? "", port: a?.port ?? 0,
                   family: a?.family ?? "IPv4", scope: 0 });
    return h;
  };
  const parseIpv4 = (text) => {
    // interp parse_ipv4_ascii: any digit width, saturate past 255
    const parts = text.split(".");
    if (parts.length !== 4) return null;
    const bytes = [];
    for (const p of parts) {
      if (!/^\d+$/.test(p)) return null;
      let v = 0;
      for (const ch of p) v = Math.min(256, v * 10 + (ch.charCodeAt(0) - 48));
      if (v > 255) return null;
      bytes.push(v);
    }
    return Buffer.from(bytes);
  };
  const parseIpv6 = (text) => {
    let scope = 0n;
    let t = text;
    const pct = t.indexOf("%");
    if (pct >= 0) {
      const s = t.slice(pct + 1);
      if (!/^\d+$/.test(s)) return null;
      scope = BigInt(s);
      t = t.slice(0, pct);
    }
    const halves = t.split("::");
    if (halves.length > 2) return null;
    const parseGroups = (s) => {
      if (s === "") return [];
      const out = [];
      for (const g of s.split(":")) {
        if (g.includes(".")) {
          const v4 = parseIpv4(g);
          if (!v4) return null;
          out.push(v4.readUInt16BE(0), v4.readUInt16BE(2));
        } else {
          if (!/^[0-9a-fA-F]{1,4}$/.test(g)) return null;
          out.push(parseInt(g, 16));
        }
      }
      return out;
    };
    const head = parseGroups(halves[0]);
    if (head === null) return null;
    let groups;
    if (halves.length === 2) {
      const tail = parseGroups(halves[1]);
      if (tail === null || head.length + tail.length > 7) return null;
      groups = [...head, ...Array(8 - head.length - tail.length).fill(0), ...tail];
    } else {
      if (head.length !== 8) return null;
      groups = head;
    }
    const buf = Buffer.alloc(16);
    groups.forEach((g, i) => buf.writeUInt16BE(g, i * 2));
    return { bytes: buf, scope };
  };
  const formatIpv6 = (buf) => {
    const groups = [];
    for (let i = 0; i < 8; i++) groups.push(buf.readUInt16BE(i * 2));
    let bestStart = -1, bestLen = 0, curStart = -1, curLen = 0;
    for (let i = 0; i < 8; i++) {
      if (groups[i] === 0) {
        if (curStart < 0) { curStart = i; curLen = 1; }
        else curLen++;
        if (curLen > bestLen) { bestLen = curLen; bestStart = curStart; }
      } else { curStart = -1; curLen = 0; }
    }
    if (bestLen < 2) return groups.map((g) => g.toString(16)).join(":");
    const head = groups.slice(0, bestStart).map((g) => g.toString(16)).join(":");
    const tail = groups.slice(bestStart + bestLen).map((g) => g.toString(16)).join(":");
    return head + "::" + tail;
  };
  const parsePort = (s) => {
    if (!/^\d+$/.test(s)) return null;
    const v = Number(s);
    return v <= 65535 ? v : null;
  };
  const fmtOut = (text, out, cap, outLen) => {
    if (outLen === 0n) return 0n;
    storeU64(outLen, 0n);
    const capN = cap < 0n ? Infinity : Number(cap);
    const buf = Buffer.from(text, "utf8");
    if (buf.length > capN) {
      if (capN > 0) H.writeMem(out, buf.subarray(0, capN));
      return 0n;
    }
    H.writeMem(out, buf);
    storeU64(outLen, BigInt(buf.length));
    return 1n;
  };
  Object.assign(env, {
    sa_net_tcp_connect(hostPtr, hostLen, port) {
      const host = memStr(hostPtr, hostLen);
      const r = rpc({ op: "connect", host, port: Number(port) });
      if (r.error) return [BigInt(fsErrCode(r.error)), 0n];
      const h = allocHandle();
      streams.set(h, { id: r.id, opts: {} });
      return [0n, BigInt(h)];
    },
    sa_net_tcp_listener_bind(hostPtr, hostLen, port) {
      let host = memStr(hostPtr, hostLen);
      if (host === "") host = "0.0.0.0";
      const r = rpc({ op: "listen", host, port: Number(port) }, 10000);
      if (r.error) return [BigInt(fsErrCode(r.error)), 0n];
      const h = allocHandle();
      listeners.set(h, { id: r.id, local: r.local });
      return [0n, BigInt(h)];
    },
    sa_net_tcp_listener_accept(lh) {
      const l = listeners.get(Number(lh));
      if (!l) return [2n, 0n];
      const r = rpc({ op: "accept", id: l.id }, BLOCK_CAP_MS);
      if (r.error) return [BigInt(fsErrCode(r.error)), 0n];
      if (r.timeout) return [6n, 0n];
      const h = allocHandle();
      streams.set(h, { id: r.id, opts: {} });
      return [0n, BigInt(h)];
    },
    sa_net_tcp_listener_local_addr(lh) {
      const l = listeners.get(Number(lh));
      if (!l) return [2n, 0n];
      const r = rpc({ op: "addr", id: l.id, which: "local" }, 5000);
      if (r.error) return [6n, 0n];
      return [0n, BigInt(allocAddr(r.addr))];
    },
    sa_net_tcp_listener_close(lh) {
      const l = listeners.get(Number(lh));
      if (!l) return [2n, 0n];
      listeners.delete(Number(lh));
      closeEntry(l);
      return [0n, 0n];
    },
    sa_net_tcp_stream_read(sh, buf, cap) {
      const s = streams.get(Number(sh));
      if (!s) return [2n, 0n];
      try {
        const rd = readerOf(s.id);
        if (rd.buf.length === 0 && !rd.eof) readMore(s.id);
        const n = Math.min(Number(cap), rd.buf.length);
        if (n > 0) {
          H.writeMem(buf, rd.buf.subarray(0, n));
          rd.buf = rd.buf.subarray(n);
        }
        return [0n, BigInt(n)];
      } catch { return [6n, 0n]; }
    },
    sa_net_tcp_stream_read_exact(sh, buf, len) {
      const s = streams.get(Number(sh));
      if (!s) return [2n, 0n];
      try {
        const data = readExact(s.id, Number(len));
        H.writeMem(buf, data);
        return [0n, 0n];
      } catch { return [6n, 0n]; }
    },
    sa_net_tcp_stream_write_all(sh, buf, len) {
      const s = streams.get(Number(sh));
      if (!s) return [2n, 0n];
      try {
        streamWriteAll(s.id, memBytes(buf, len));
        return [0n, 0n];
      } catch { return [6n, 0n]; }
    },
    sa_net_tcp_stream_write(sh, buf, len) {
      const s = streams.get(Number(sh));
      if (!s) return -2n;
      try {
        streamWriteAll(s.id, memBytes(buf, len));
        return BigInt(len);
      } catch { return -6n; }
    },
    sa_net_tcp_stream_peek(sh, buf, cap) {
      const s = streams.get(Number(sh));
      if (!s) return -2n;
      try {
        const rd = readerOf(s.id);
        if (rd.buf.length === 0 && !rd.eof) readMore(s.id);
        const n = Math.min(Number(cap), rd.buf.length);
        if (n > 0) H.writeMem(buf, rd.buf.subarray(0, n));
        return BigInt(n);
      } catch { return -6n; }
    },
    sa_net_tcp_stream_flush() { return 0n; },
    sa_net_tcp_stream_shutdown(sh, how) {
      const s = streams.get(Number(sh));
      if (!s) return 2n;
      const r = rpc({ op: "shutdown", id: s.id, how: Number(how) }, 5000);
      return r.error ? 6n : 0n;
    },
    sa_net_tcp_stream_close(sh) {
      const s = streams.get(Number(sh));
      if (!s) return [2n, 0n];
      streams.delete(Number(sh));
      closeEntry(s);
      return [0n, 0n];
    },
    sa_net_tcp_stream_peer_addr(sh) {
      const s = streams.get(Number(sh));
      if (!s) return 2n;
      const r = rpc({ op: "addr", id: s.id, which: "peer" }, 5000);
      if (r.error) return 6n;
      return BigInt(allocAddr(r.addr));
    },
    sa_net_tcp_stream_set_read_timeout(sh, v) {
      return streamOpt(sh, "rtime", v);
    },
    sa_net_tcp_stream_set_write_timeout(sh, v) {
      return streamOpt(sh, "wtime", v);
    },
    sa_net_tcp_stream_set_ttl(sh, v) { return streamOpt(sh, "ttl", v); },
    sa_net_tcp_stream_set_nodelay(sh, v) {
      const s = streams.get(Number(sh));
      if (!s) return 2n;
      s.opts.nodelay = v;
      rpc({ op: "setopt", id: s.id, nodelay: v !== 0n }, 5000);
      return 0n;
    },
    sa_net_tcp_stream_set_nonblocking(sh, _en) {
      // interp toggles fd flags; host reads stay blocking-model
      return streams.has(Number(sh)) ? 0n : 2n;
    },
    sa_net_udp_bind(hostPtr, hostLen, port) {
      let host = memStr(hostPtr, hostLen);
      if (host === "") host = "0.0.0.0";
      const r = rpc({ op: "udp_bind", host, port: Number(port) }, 10000);
      if (r.error) return BigInt(fsErrCode(r.error));
      const h = allocHandle();
      udps.set(h, { id: r.id, opts: {} });
      return BigInt(h);
    },
    sa_net_udp_connect(sh, hostPtr, hostLen, port) {
      const u = udps.get(Number(sh));
      if (!u) return 2n;
      const r = rpc({ op: "udp_connect", id: u.id,
                      host: memStr(hostPtr, hostLen), port: Number(port) }, 10000);
      return r.error ? 6n : 0n;
    },
    sa_net_udp_local_addr(sh) {
      const u = udps.get(Number(sh));
      if (!u) return 2n;
      const r = rpc({ op: "addr", id: u.id, which: "local" }, 5000);
      if (r.error) return 6n;
      return BigInt(allocAddr(r.addr));
    },
    sa_net_udp_send(sh, buf, len) {
      const u = udps.get(Number(sh));
      if (!u) return -2n;
      const r = rpc({ op: "udp_send", id: u.id,
                      data: memBytes(buf, len).toString("base64") }, 10000);
      return r.error ? -6n : BigInt(r.n);
    },
    sa_net_udp_send_to(sh, buf, len, hostPtr, hostLen, port) {
      const u = udps.get(Number(sh));
      if (!u) return -2n;
      const r = rpc({ op: "udp_send", id: u.id,
                      data: memBytes(buf, len).toString("base64"),
                      host: memStr(hostPtr, hostLen), port: Number(port) }, 10000);
      return r.error ? -6n : BigInt(r.n);
    },
    sa_net_udp_recv(sh, buf, cap) { return udpRecv(sh, buf, cap, false, null); },
    sa_net_udp_peek(sh, buf, cap) { return udpRecv(sh, buf, cap, true, null); },
    sa_net_udp_recv_from(sh, buf, cap, outAddr) {
      return udpRecv(sh, buf, cap, false, outAddr);
    },
    sa_net_udp_peek_from(sh, buf, cap, outAddr) {
      return udpRecv(sh, buf, cap, true, outAddr);
    },
    sa_net_udp_set_read_timeout(sh, v) { return udpOpt(sh, "rtime", v); },
    sa_net_udp_set_write_timeout(sh, v) { return udpOpt(sh, "wtime", v); },
    sa_net_udp_set_broadcast(sh, v) { return udpOpt(sh, "bcast", v); },
    sa_net_udp_set_ttl(sh, v) { return udpOpt(sh, "ttl", v); },
    sa_net_udp_set_nonblocking(sh, _en) {
      return udps.has(Number(sh)) ? 0n : 2n;
    },
    sa_net_udp_join_multicast_v4(sh) { return udps.has(Number(sh)) ? 0n : 2n; },
    sa_net_udp_leave_multicast_v4(sh) { return udps.has(Number(sh)) ? 0n : 2n; },
    sa_net_udp_join_multicast_v6(sh) { return udps.has(Number(sh)) ? 0n : 2n; },
    sa_net_udp_leave_multicast_v6(sh) { return udps.has(Number(sh)) ? 0n : 2n; },
    sa_net_udp_set_multicast_loop_v4(sh, _v) {
      return udps.has(Number(sh)) ? 0n : 2n;
    },
    sa_net_udp_set_multicast_ttl_v4(sh, _v) {
      return udps.has(Number(sh)) ? 0n : 2n;
    },
    sa_net_udp_close(sh) {
      const u = udps.get(Number(sh));
      if (!u) return 2n;
      udps.delete(Number(sh));
      closeEntry(u);
      return 0n;
    },
    sa_net_addr_host(h) {
      const a = addrs.get(Number(h));
      return a ? intern(a.address) : 0n;
    },
    sa_net_addr_host_len(h) {
      const a = addrs.get(Number(h));
      return BigInt(a ? a.address.length : 0);
    },
    sa_net_addr_port(h) { return BigInt(addrs.get(Number(h))?.port ?? 0); },
    sa_net_addr_family(h) {
      const a = addrs.get(Number(h));
      return BigInt(a ? (a.family === "IPv6" ? 10 : 2) : 0);
    },
    sa_net_addr_scope_id(h) {
      const a = addrs.get(Number(h));
      return a && a.family === "IPv6" ? BigInt(a.scope) : 0n;
    },
    sa_net_addr_free(h) {
      return addrs.delete(Number(h)) ? [0n, 0n] : [2n, 0n];
    },
    sa_net_unix_addr_kind(h) {
      return BigInt(unixAddrs.get(Number(h))?.kind ?? 0);
    },
    sa_net_unix_addr_is_unnamed(h) {
      const a = unixAddrs.get(Number(h));
      return BigInt(!a || a.kind === 0 ? 1 : 0);
    },
    sa_net_unix_addr_path_ptr(h) {
      const a = unixAddrs.get(Number(h));
      return a && a.kind === 1 ? intern(a.bytes) : 0n;
    },
    sa_net_unix_addr_path_len(h) {
      const a = unixAddrs.get(Number(h));
      return BigInt(a && a.kind === 1 ? a.bytes.length : 0);
    },
    sa_net_unix_addr_abstract_ptr(h) {
      const a = unixAddrs.get(Number(h));
      return a && a.kind === 2 ? intern(a.bytes) : 0n;
    },
    sa_net_unix_addr_abstract_len(h) {
      const a = unixAddrs.get(Number(h));
      return BigInt(a && a.kind === 2 ? a.bytes.length : 0);
    },
    sa_net_unix_addr_free(h) {
      return unixAddrs.delete(Number(h)) ? [0n, 0n] : [2n, 0n];
    },
    sa_net_ipv4_parse_ascii(ptr, len, out) {
      if (out === 0n) return 0n;
      H.writeMem(out, Buffer.alloc(4));
      const b = parseIpv4(memStr(ptr, len));
      if (!b) return 0n;
      H.writeMem(out, b);
      return 1n;
    },
    sa_net_ipv6_parse_ascii(ptr, len, out) {
      if (out === 0n) return 0n;
      H.writeMem(out, Buffer.alloc(16));
      const r = parseIpv6(memStr(ptr, len));
      if (!r) return 0n;
      H.writeMem(out, r.bytes);
      return 1n;
    },
    sa_net_socket_addr_v4_parse_ascii(ptr, len, out) {
      if (out === 0n) return 0n;
      H.writeMem(out, Buffer.alloc(8));
      const text = memStr(ptr, len);
      const ci = text.lastIndexOf(":");
      if (ci < 0) return 0n;
      const ip = parseIpv4(text.slice(0, ci));
      const port = parsePort(text.slice(ci + 1));
      if (!ip || port === null) return 0n;
      const buf = Buffer.alloc(8);
      ip.copy(buf, 0);
      buf[4] = port & 0xff;
      buf[5] = port >> 8;
      H.writeMem(out, buf);
      return 1n;
    },
    sa_net_socket_addr_v6_parse_ascii(ptr, len, out) {
      if (out === 0n) return 0n;
      H.writeMem(out, Buffer.alloc(32));
      const text = memStr(ptr, len);
      if (text.length < 4 || text[0] !== "[") return 0n;
      const close = text.lastIndexOf("]");
      if (close <= 0 || text[close + 1] !== ":") return 0n;
      const ipText = text.slice(1, close);
      if (ipText === "") return 0n;
      const r = parseIpv6(ipText);
      const port = parsePort(text.slice(close + 2));
      if (!r || port === null) return 0n;
      const buf = Buffer.alloc(32);
      r.bytes.copy(buf, 0);
      buf[16] = port & 0xff;
      buf[17] = port >> 8;
      buf.writeUInt32LE(Number(r.scope & 0xffffffffn), 24);
      H.writeMem(out, buf);
      return 1n;
    },
    sa_net_ipv4_format_ascii(addr, out, cap, outLen) {
      if (addr === 0n || out === 0n) {
        if (outLen !== 0n) storeU64(outLen, 0n);
        return 0n;
      }
      const b = memBytes(addr, 4);
      return fmtOut(`${b[0]}.${b[1]}.${b[2]}.${b[3]}`, out, cap, outLen);
    },
    sa_net_ipv6_format_ascii(addr, out, cap, outLen) {
      if (addr === 0n || out === 0n) {
        if (outLen !== 0n) storeU64(outLen, 0n);
        return 0n;
      }
      return fmtOut(formatIpv6(memBytes(addr, 16)), out, cap, outLen);
    },
    sa_net_socket_addr_v4_format_ascii(addr, out, cap, outLen) {
      if (addr === 0n || out === 0n) {
        if (outLen !== 0n) storeU64(outLen, 0n);
        return 0n;
      }
      const b = memBytes(addr, 6);
      const port = b[4] | (b[5] << 8);
      return fmtOut(`${b[0]}.${b[1]}.${b[2]}.${b[3]}:${port}`, out, cap, outLen);
    },
    sa_net_socket_addr_v6_format_ascii(addr, out, cap, outLen) {
      if (addr === 0n || out === 0n) {
        if (outLen !== 0n) storeU64(outLen, 0n);
        return 0n;
      }
      const b = memBytes(addr, 28);
      const port = b[16] | (b[17] << 8);
      const scope = b.readUInt32LE(24);
      const text = `[${formatIpv6(b.subarray(0, 16))}`
        + (scope !== 0 ? `%${scope}` : "") + `]:${port}`;
      return fmtOut(text, out, cap, outLen);
    },
  });
  // ---- sa_std_net_* (unit 9): interp status-coded surface ----
  // Handles share the sa_net maps above (interp kinds are shared:
  // unix stream handles are tcp-stream kind, unix datagram handles
  // are udp kind). Opt setters store per-handle values without
  // validating the handle, exactly like interp net_stream_opt_set.
  const optStore = new Map();     // handle -> Map(key -> BigInt)
  const sockoptBytes = new Map(); // "h:level:opt" -> Buffer
  const addrLists = new Map();    // h -> {addrs:[addrObj], idx}
  let stdLastError = 0n;
  const finishStd = (code) => { stdLastError = BigInt(code); return BigInt(code); };
  const optSet = (h, key, v) => {
    let m = optStore.get(Number(h));
    if (!m) { m = new Map(); optStore.set(Number(h), m); }
    m.set(key, BigInt(v));
  };
  const optGet = (h, key) => optStore.get(Number(h))?.get(key) ?? 0n;
  const storeOut = (ptr, v) => { if (ptr !== 0n) storeU64(ptr, BigInt(v)); };
  const storeOut32 = (ptr, v) => { if (ptr !== 0n) storeU32(ptr, v); };
  // interp net_addr_host_text: v6 = 8 uncompressed hex groups +%scope
  const addrHostText = (a) => {
    if (a.family !== "IPv6") return a.address;
    const r = parseIpv6(a.address);
    if (!r) return a.address;
    const groups = [];
    for (let i = 0; i < 8; i++) groups.push(r.bytes.readUInt16BE(i * 2).toString(16));
    return groups.join(":") + (a.scope ? `%${a.scope}` : "");
  };
  const allocAddrObj = (a) => {
    const h = allocHandle();
    addrs.set(h, a);
    return h;
  };
  // interp net_resolve: v4 literal, v6 scoped literal, getaddrinfo first
  const resolveHost = (host, port) => {
    const v4 = parseIpv4(host);
    if (v4) return { address: [...v4].join("."), port, family: "IPv4", scope: 0 };
    const v6 = parseIpv6(host);
    if (v6) return { address: formatIpv6(v6.bytes), port, family: "IPv6",
                     scope: Number(v6.scope) };
    const r = rpc({ op: "resolve", host }, 10000);
    if (r.error || !r.addrs?.length) return null;
    const a = r.addrs[0];
    return { address: a.address, port,
             family: a.family === 6 ? "IPv6" : "IPv4", scope: 0 };
  };
  const errFromStatus = (s) =>
    ({ 0: 0, 1: 10, 2: 11, 3: 12, 4: 8, 5: 13, 6: 14, 7: 15, 8: 9, 9: 14 })[s] ?? 1;
  const errFromPosix = (e) =>
    ({ 0: 0, 1: 8, 13: 8, 2: 12, 20: 12, 4: 24, 9: 11, 11: 6, 12: 13,
       14: 10, 22: 10, 17: 23, 32: 22, 98: 16, 99: 17, 100: 27, 101: 15,
       103: 19, 104: 18, 107: 20, 110: 4, 111: 3, 113: 21,
       "-2": 2, "-4": 2, "-5": 2, "-3": 4, "-6": 9, "-7": 9, "-8": 10,
       "-10": 13, "-11": 14 })[e] ?? 1;
  const errFromWsa = (e) =>
    ({ 0: 0, 10004: 24, 10013: 8, 10022: 10, 10024: 13, 10055: 13,
       10035: 6, 10036: 6, 10037: 6, 10038: 11, 10040: 26, 10041: 9,
       10042: 9, 10043: 9, 10044: 9, 10045: 9, 10046: 9, 10047: 9,
       10048: 16, 10049: 17, 10050: 27, 10052: 27, 10051: 15, 10053: 19,
       10054: 18, 10057: 20, 10058: 20, 10060: 4, 10061: 3, 10064: 21,
       10065: 21, 11001: 2, 11003: 2, 11004: 2, 11002: 4 })[e] ?? 1;
  const errCodeName = (c) =>
    ({ 0: "ok", 2: "dns", 3: "connection_refused", 4: "timed_out",
       5: "connection_closed", 6: "would_block", 7: "invalid_address",
       8: "permission_denied", 9: "unsupported", 10: "invalid_input",
       11: "invalid_handle", 12: "not_found", 13: "out_of_memory",
       14: "io", 15: "network_unreachable", 16: "addr_in_use",
       17: "addr_not_available", 18: "connection_reset",
       19: "connection_aborted", 20: "not_connected",
       21: "host_unreachable", 22: "broken_pipe", 23: "already_exists",
       24: "interrupted", 25: "unexpected_eof", 26: "invalid_data",
       27: "network_down", 28: "write_zero" })[c] ?? "unknown";
  const digestHex = (algo, ptr, len, out, cap, outLen, take) => {
    storeOut(outLen, 0);
    if (Number(cap) < take) return 9n;
    try {
      const hex = createHash(algo).update(memBytes(ptr, len)).digest("hex")
        .slice(0, take);
      H.writeMem(out, Buffer.from(hex, "utf8"));
      storeOut(outLen, take);
      return 0n;
    } catch { return 6n; }
  };
  Object.assign(env, {
    sa_std_last_error: () => stdLastError,
    sa_std_net_error_code_from_status: (s) => BigInt(errFromStatus(Number(s))),
    sa_std_net_error_code_from_posix_errno: (e) => BigInt(errFromPosix(Number(e))),
    sa_std_net_error_code_from_wsa_error: (e) => BigInt(errFromWsa(Number(e))),
    sa_std_net_error_code_from_native_error: (e) => BigInt(errFromPosix(Number(e))),
    sa_std_net_error_platform: () => 1n,
    sa_std_net_error_code_name(code, out, cap, outLen) {
      const name = errCodeName(Number(code));
      storeOut(outLen, name.length);
      if (Number(cap) === 0) return 0n;
      if (out === 0n) return 1n;
      const cl = Math.min(Number(cap), name.length);
      H.writeMem(out, Buffer.from(name.slice(0, cl), "utf8"));
      return cl !== name.length ? 9n : 0n;
    },
    sa_std_net_sha256_hex(ptr, len, out, cap, outLen) {
      return digestHex("sha256", ptr, len, out, cap, outLen, 64);
    },
    sa_std_net_ja3_hash(ptr, len, out, cap, outLen) {
      return digestHex("md5", ptr, len, out, cap, outLen, 32);
    },
    sa_std_net_ja4_hash12(ptr, len, out, cap, outLen) {
      return digestHex("sha256", ptr, len, out, cap, outLen, 12);
    },
    sa_std_net_hostname(out, cap, outLen) {
      storeOut(outLen, 0);
      let name = "";
      try { name = hostname(); } catch {}
      if (Buffer.byteLength(name) > Number(cap)) return 9n;
      H.writeMem(out, Buffer.from(name, "utf8"));
      storeOut(outLen, Buffer.byteLength(name));
      return 0n;
    },
    sa_std_net_interface_addresses_json(outHandle) {
      if (outHandle === 0n) return 1n;
      storeU64(outHandle, 0n);
      try {
        const items = [];
        for (const [name, list] of Object.entries(networkInterfaces())) {
          for (const a of list ?? []) {
            const v6 = a.family === "IPv6";
            const maskBytes = v6 ? parseIpv6(a.netmask)?.bytes
                                 : parseIpv4(a.netmask);
            let prefix = 0;
            if (maskBytes) for (const b of maskBytes)
              prefix += b.toString(2).split("1").length - 1;
            let broadcast = null;
            if (!v6 && !a.internal && prefix < 31) {
              const ip = parseIpv4(a.address), mk = parseIpv4(a.netmask);
              if (ip && mk)
                broadcast = [0, 1, 2, 3]
                  .map((i) => ip[i] | (~mk[i] & 0xff)).join(".");
            }
            items.push({ name, family: v6 ? 10 : 2, address: a.address,
                         netmask: a.netmask, prefix_len: prefix, broadcast,
                         scope_id: v6 ? (a.scopeid ?? 0) : 0 });
          }
        }
        const json = JSON.stringify(items);
        if (json === "") return 6n;
        storeU64(outHandle, H.allocFmt(json));
        return 0n;
      } catch { return 6n; }
    },
    sa_std_net_to_socket_addr_first(hostPtr, hostLen, port, outHandle) {
      storeOut(outHandle, 0);
      const p = Number(port);
      if (p < 0 || p > 65535) return 1n;
      const a = resolveHost(memStr(hostPtr, hostLen), p);
      if (!a) return 6n;
      storeOut(outHandle, allocAddrObj(a));
      return 0n;
    },
    sa_std_net_to_socket_addr_list(hostPtr, hostLen, port, outHandle) {
      storeOut(outHandle, 0);
      const p = Number(port);
      if (p < 0 || p > 65535) return 1n;
      const a = resolveHost(memStr(hostPtr, hostLen), p);
      if (!a) return 6n;
      const h = allocHandle();
      addrLists.set(h, { addrs: [a], idx: 0 });
      storeOut(outHandle, h);
      return 0n;
    },
    sa_std_net_addr_list_next(list, outOk, outAddr) {
      const l = addrLists.get(Number(list));
      if (!l) return 2n;
      if (l.idx >= l.addrs.length) {
        storeOut(outOk, 0); storeOut(outAddr, 0);
        return 0n;
      }
      const a = l.addrs[l.idx++];
      storeOut(outOk, 1);
      storeOut(outAddr, allocAddrObj(a));
      return 0n;
    },
    sa_std_net_addr_list_remaining(list, outRemaining) {
      const l = addrLists.get(Number(list));
      if (!l) return 2n;
      storeOut(outRemaining, l.addrs.length - l.idx);
      return 0n;
    },
    sa_std_net_addr_list_reset(list) {
      const l = addrLists.get(Number(list));
      if (!l) return 2n;
      l.idx = 0;
      return 0n;
    },
    sa_std_net_addr_list_free(list) {
      addrLists.delete(Number(list));
      return 0n;
    },
    sa_std_net_addr_format(addr, out, cap, outLen) {
      if (outLen === 0n) return finishStd(1);
      storeU64(outLen, 0n);
      if (out === 0n && cap !== 0n) return finishStd(1);
      const a = addrs.get(Number(addr));
      if (!a) return finishStd(2);
      const text = a.family === "IPv6"
        ? `[${addrHostText(a)}]:${a.port}`
        : `${a.address}:${a.port}`;
      if (Buffer.byteLength(text) > Number(cap)) return finishStd(9);
      H.writeMem(out, Buffer.from(text, "utf8"));
      storeU64(outLen, BigInt(Buffer.byteLength(text)));
      return finishStd(0);
    },
    sa_std_net_addr_reverse_lookup(addr, out, cap, outLen) {
      if (outLen === 0n) return finishStd(1);
      const a = addrs.get(Number(addr));
      if (!a) return finishStd(2);
      const r = rpc({ op: "reverse", address: a.address }, 10000);
      if (r.error || !r.name) return finishStd(6);
      storeU64(outLen, BigInt(Buffer.byteLength(r.name)));
      if (Buffer.byteLength(r.name) > Number(cap)) return finishStd(9);
      H.writeMem(out, Buffer.from(r.name, "utf8"));
      return finishStd(0);
    },
    sa_std_close(h) {
      const n = Number(h);
      const s = streams.get(n);
      if (s) { streams.delete(n); closeEntry(s); return 0n; }
      const l = listeners.get(n);
      if (l) { listeners.delete(n); closeEntry(l); return 0n; }
      const u = udps.get(n);
      if (u) { udps.delete(n); closeEntry(u); return 0n; }
      return n >= 1 && n <= 3 ? 0n : 2n;
    },
  });
  // refcounted close: try_clone aliases share one entry object
  function closeEntry(e) {
    e.refs = (e.refs ?? 1) - 1;
    if (e.refs > 0) return;
    if (e.rawFd !== undefined) return;
    if (e.kind === "unix-dgram") rpc({ op: "udgram_close", id: e.id }, 5000);
    else if (e.id !== undefined) closeConn(e.id);
  }
  // ---- 9b: tcp core ----
  const connectAddr = (a, timeoutMs) => {
    const host = a.scope ? `${a.address}%${a.scope}` : a.address;
    return rpc({ op: "connect", host, port: a.port }, timeoutMs);
  };
  const newStream = (id, extra = {}) => {
    const h = allocHandle();
    streams.set(h, { id, opts: {}, refs: 1, nonblocking: false, ...extra });
    return h;
  };
  const streamReadInto = (s, buf, cap, peek) => {
    if (cap <= 0) return 0;
    const rd = readerOf(s.id);
    if (rd.buf.length === 0 && !rd.eof) {
      const got = s.nonblocking ? readMore(s.id, 0) : readMore(s.id);
      if (!got && !rd.eof)
        throw new Error(s.nonblocking ? "EAGAIN" : "read timeout");
    }
    const n = Math.min(cap, rd.buf.length);
    if (n > 0) {
      H.writeMem(buf, rd.buf.subarray(0, n));
      if (!peek) rd.buf = rd.buf.subarray(n);
    }
    return n;
  };
  const iovsOf = (iovs, count) => {
    const out = [];
    for (let i = 0; i < count; i++) {
      const base = iovs + BigInt(i * 16);
      out.push([H.loadU64(base), Number(H.loadU64(base + 8n))]);
    }
    return out;
  };
  Object.assign(env, {
    sa_std_net_tcp_connect(hostPtr, hostLen, port, outHandle) {
      storeOut(outHandle, 0);
      const a = resolveHost(memStr(hostPtr, hostLen), Number(port));
      if (!a) return 6n;
      const r = connectAddr(a, BLOCK_CAP_MS);
      if (r.error) return BigInt(fsErrCode(r.error));
      storeOut(outHandle, newStream(r.id));
      return 0n;
    },
    sa_std_net_tcp_connect_timeout(hostPtr, hostLen, port, timeoutNs, outHandle) {
      storeOut(outHandle, 0);
      if (Number(port) > 65535) return 1n;
      if (timeoutNs === 0n) return 1n;
      const a = resolveHost(memStr(hostPtr, hostLen), Number(port));
      if (!a) return 6n;
      const ms = Math.min(BLOCK_CAP_MS, Math.max(1, Number(timeoutNs) / 1e6));
      const r = connectAddr(a, ms);
      if (r.error) return 3n;
      storeOut(outHandle, newStream(r.id));
      return 0n;
    },
    sa_std_net_tcp_connect_timeout_all(hostPtr, hostLen, port, timeoutNs, outHandle) {
      return env.sa_std_net_tcp_connect_timeout(
        hostPtr, hostLen, port, timeoutNs, outHandle);
    },
    sa_std_net_tcp_connect_timeout_addr(addr, timeoutNs, outHandle) {
      storeOut(outHandle, 0);
      if (timeoutNs === 0n) return 1n;
      const a = addrs.get(Number(addr));
      if (!a) return 2n;
      const ms = Math.min(BLOCK_CAP_MS, Math.max(1, Number(timeoutNs) / 1e6));
      const r = connectAddr(a, ms);
      if (r.error) return 3n;
      storeOut(outHandle, newStream(r.id));
      return 0n;
    },
    sa_std_net_tcp_listen(hostPtr, hostLen, port, outHandle, outBoundPort) {
      storeOut(outHandle, 0);
      storeOut32(outBoundPort, 0);
      const host = memStr(hostPtr, hostLen);
      let bindHost;
      if (host === "" || host === "0.0.0.0") bindHost = "0.0.0.0";
      else {
        const a = resolveHost(host, Number(port));
        if (!a) return 6n;
        bindHost = a.scope ? `${a.address}%${a.scope}` : a.address;
      }
      const r = rpc({ op: "listen", host: bindHost, port: Number(port) }, 10000);
      if (r.error) return BigInt(fsErrCode(r.error));
      const h = allocHandle();
      listeners.set(h, { id: r.id, local: r.local, opts: {}, refs: 1,
                         nonblocking: false });
      storeOut(outHandle, h);
      storeOut32(outBoundPort, r.local?.port ?? Number(port));
      return 0n;
    },
    sa_std_net_tcp_accept(listener, outHandle) {
      storeOut(outHandle, 0);
      const l = listeners.get(Number(listener));
      if (!l) return 2n;
      const r = rpc({ op: "accept", id: l.id },
                    l.nonblocking ? 0 : BLOCK_CAP_MS);
      if (r.error) return BigInt(fsErrCode(r.error));
      if (r.timeout) return 6n;
      storeOut(outHandle, newStream(r.id));
      return 0n;
    },
    sa_std_net_tcp_accept_addr(listener, outStream, outAddr) {
      storeOut(outStream, 0);
      storeOut(outAddr, 0);
      const l = listeners.get(Number(listener));
      if (!l) return 2n;
      const r = rpc({ op: "accept", id: l.id },
                    l.nonblocking ? 0 : BLOCK_CAP_MS);
      if (r.error) return BigInt(fsErrCode(r.error));
      if (r.timeout) return 6n;
      storeOut(outStream, newStream(r.id));
      storeOut(outAddr, allocAddr(r.peer));
      return 0n;
    },
    sa_std_net_tcp_listener_local_addr(listener, outHandle) {
      storeOut(outHandle, 0);
      const l = listeners.get(Number(listener));
      if (!l) return 2n;
      const r = rpc({ op: "addr", id: l.id, which: "local" }, 5000);
      if (r.error) return 6n;
      storeOut(outHandle, allocAddr(r.addr));
      return 0n;
    },
    sa_std_net_tcp_stream_read(stream, buf, cap, outRead) {
      const s = streams.get(Number(stream));
      if (!s || s.rawFd !== undefined) return 2n;
      try {
        const n = streamReadInto(s, buf, Number(cap), false);
        storeOut(outRead, n);
        return 0n;
      } catch { return 6n; }
    },
    sa_std_net_tcp_stream_peek(stream, buf, cap, outRead) {
      const s = streams.get(Number(stream));
      if (!s || s.rawFd !== undefined) return 2n;
      try {
        const n = streamReadInto(s, buf, Number(cap), true);
        storeOut(outRead, n);
        return 0n;
      } catch { return 6n; }
    },
    sa_std_net_tcp_stream_write(stream, buf, len, outWritten) {
      const s = streams.get(Number(stream));
      if (!s || s.rawFd !== undefined) return 2n;
      try {
        streamWriteAll(s.id, memBytes(buf, len));
        storeOut(outWritten, Number(len));
        return 0n;
      } catch { return 6n; }
    },
    sa_std_net_tcp_stream_read_vectored(stream, iovs, count, outRead) {
      if (Number(count) === 0) { storeOut(outRead, 0); return 1n; }
      const s = streams.get(Number(stream));
      if (!s || s.rawFd !== undefined) return 2n;
      try {
        let total = 0;
        for (const [buf, blen] of iovsOf(iovs, Number(count))) {
          const n = streamReadInto(s, buf, blen, false);
          total += n;
          if (n < blen) break;
        }
        storeOut(outRead, total);
        return 0n;
      } catch { return 6n; }
    },
    sa_std_net_tcp_stream_write_vectored(stream, iovs, count, outWritten) {
      if (Number(count) === 0) { storeOut(outWritten, 0); return 1n; }
      const s = streams.get(Number(stream));
      if (!s || s.rawFd !== undefined) return 2n;
      try {
        let total = 0;
        for (const [buf, blen] of iovsOf(iovs, Number(count))) {
          streamWriteAll(s.id, memBytes(buf, blen));
          total += blen;
        }
        storeOut(outWritten, total);
        return 0n;
      } catch { return 6n; }
    },
    sa_std_net_tcp_stream_local_addr(stream, outHandle) {
      storeOut(outHandle, 0);
      const s = streams.get(Number(stream));
      if (!s || s.rawFd !== undefined) return 2n;
      const r = rpc({ op: "addr", id: s.id, which: "local" }, 5000);
      if (r.error) return 6n;
      storeOut(outHandle, allocAddr(r.addr));
      return 0n;
    },
    sa_std_net_tcp_stream_peer_addr(stream, outHandle) {
      storeOut(outHandle, 0);
      const s = streams.get(Number(stream));
      if (!s || s.rawFd !== undefined) return 2n;
      const r = rpc({ op: "addr", id: s.id, which: "peer" }, 5000);
      if (r.error) return 6n;
      storeOut(outHandle, allocAddr(r.addr));
      return 0n;
    },
    sa_std_net_poll_wait(handles, interests, count, timeoutMs, ready, outCount) {
      if (outCount === 0n) return 1n;
      storeU64(outCount, 0n);
      const n = Number(count);
      if (n < 0 || n > 4096) return 1n;
      const tms = Number(timeoutMs);
      if (n === 0) {
        sleepMs(tms < 0 ? BLOCK_CAP_MS : Math.min(tms, BLOCK_CAP_MS));
        return 0n;
      }
      if (handles === 0n || interests === 0n || ready === 0n) return 1n;
      const items = [];
      for (let i = 0; i < n; i++) {
        const h = Number(H.loadU64(handles + BigInt(i * 8)));
        const iv = H.dataView().getUint32(Number(interests) + i * 4, true);
        const s = streams.get(h), l = listeners.get(h), u = udps.get(h);
        if (s && s.rawFd === undefined && s.kind !== "unix-dgram")
          items.push({ kind: "conn", id: s.id, interests: iv });
        else if (l && l.rawFd === undefined)
          items.push({ kind: "server", id: l.id, interests: iv });
        else if (u && u.rawFd === undefined && u.kind !== "unix-dgram")
          items.push({ kind: "udp", id: u.id, interests: iv });
        else if (u && u.kind === "unix-dgram")
          items.push({ kind: "udgram", id: u.id, interests: iv });
        else return 2n;
      }
      const wait = tms < 0 ? BLOCK_CAP_MS : Math.min(tms, BLOCK_CAP_MS);
      const tcpItems = items.filter((it) => it.kind !== "udgram");
      let events = items.map(() => 0);
      if (tcpItems.length) {
        const r = rpc({ op: "poll_multi", items: tcpItems }, wait);
        if (r.error) return 6n;
        let j = 0;
        events = items.map((it) => it.kind === "udgram" ? 0 : r.events[j++]);
      }
      if (items.some((it) => it.kind === "udgram")) {
        const r = rpc({ op: "udgram_poll",
                        items: items.filter((it) => it.kind === "udgram") },
                      tcpItems.length ? 0 : wait);
        if (r.error) return 6n;
        let j = 0;
        events = events.map((e, i) =>
          items[i].kind === "udgram" ? r.events[j++] : e);
      }
      let readyTotal = 0;
      events.forEach((mask, i) => {
        if (mask !== 0) readyTotal++;
        H.dataView().setUint32(Number(ready) + i * 4, mask, true);
      });
      storeU64(outCount, BigInt(readyTotal));
      return 0n;
    },
  });
  // ---- 9c: tcp opts / clone / raw_fd / send_file ----
  // Opt setters/getters mirror interp: stored per handle, no handle
  // validation, always status 0 (except nonblocking / take_error /
  // clone, which validate). try_clone aliases the entry with a
  // refcount (node cannot dup); from_raw_fd has no real socket in
  // the wasm host, so I/O on it fails 6 and close succeeds.
  const optPair = (setName, getName, key, onSet) => {
    env[setName] = (h, v) => {
      optSet(h, key, v);
      if (onSet) onSet(h, v);
      return 0n;
    };
    env[getName] = (h, out) => { storeOut(out, optGet(h, key)); return 0n; };
  };
  optPair("sa_std_net_tcp_stream_set_read_timeout",
          "sa_std_net_tcp_stream_read_timeout", "rtime");
  optPair("sa_std_net_tcp_stream_set_write_timeout",
          "sa_std_net_tcp_stream_write_timeout", "wtime");
  optPair("sa_std_net_tcp_stream_set_nodelay",
          "sa_std_net_tcp_stream_nodelay", "nodelay", (h, v) => {
            const s = streams.get(Number(h));
            if (s && s.id !== undefined)
              rpc({ op: "setopt", id: s.id, nodelay: v !== 0n }, 5000);
          });
  optPair("sa_std_net_tcp_stream_set_ttl",
          "sa_std_net_tcp_stream_ttl", "ttl");
  optPair("sa_std_net_tcp_stream_set_recv_buffer_size",
          "sa_std_net_tcp_stream_recv_buffer_size", "rcvbuf");
  optPair("sa_std_net_tcp_stream_set_send_buffer_size",
          "sa_std_net_tcp_stream_send_buffer_size", "sndbuf");
  optPair("sa_std_net_tcp_stream_set_quickack",
          "sa_std_net_tcp_stream_quickack", "quickack");
  optPair("sa_std_net_tcp_stream_set_deferaccept",
          "sa_std_net_tcp_stream_deferaccept", "deferaccept");
  optPair("sa_std_net_tcp_stream_set_keepalive",
          "sa_std_net_tcp_stream_keepalive", "keepalive", (h, v) => {
            const s = streams.get(Number(h));
            if (s && s.id !== undefined)
              rpc({ op: "setopt", id: s.id, keepalive: v !== 0n }, 5000);
          });
  optPair("sa_std_net_tcp_listener_set_ttl",
          "sa_std_net_tcp_listener_ttl", "ttl");
  optPair("sa_std_net_tcp_listener_set_only_v6",
          "sa_std_net_tcp_listener_only_v6", "onlyv6");
  Object.assign(env, {
    sa_std_net_tcp_stream_set_linger(h, enabled, timeoutNs) {
      optSet(h, "linger_on", enabled);
      optSet(h, "linger_ns", timeoutNs);
      return 0n;
    },
    sa_std_net_tcp_stream_linger(h, outEnabled, outTimeoutNs) {
      storeOut(outEnabled, optGet(h, "linger_on"));
      storeOut(outTimeoutNs, optGet(h, "linger_ns"));
      return 0n;
    },
    sa_std_net_tcp_stream_set_keepalive_params(h, idle, intvl, cnt) {
      optSet(h, "ka_idle", idle);
      optSet(h, "ka_intvl", intvl);
      optSet(h, "ka_cnt", cnt);
      const s = streams.get(Number(h));
      if (s && s.id !== undefined)
        rpc({ op: "setopt", id: s.id, keepalive: true,
              keepaliveDelayMs: Number(idle) * 1000 }, 5000);
      return 0n;
    },
    sa_std_net_tcp_listener_set_reuseaddr(h, v) {
      optSet(h, "reuseaddr", v); return 0n;
    },
    sa_std_net_tcp_listener_set_reuseport(h, v) {
      optSet(h, "reuseport", v); return 0n;
    },
    sa_std_net_tcp_stream_set_nonblocking(h, enabled) {
      const s = streams.get(Number(h));
      if (!s) return 2n;
      s.nonblocking = enabled !== 0n;
      return 0n;
    },
    sa_std_net_tcp_listener_set_nonblocking(h, enabled) {
      const l = listeners.get(Number(h));
      if (!l) return 2n;
      l.nonblocking = enabled !== 0n;
      return 0n;
    },
    sa_std_net_tcp_stream_take_error(h, outError) {
      storeOut(outError, 0);
      return 0n;
    },
    sa_std_net_tcp_listener_take_error(h, outError) {
      if (!listeners.has(Number(h))) return 2n;
      storeOut(outError, 0);
      return 0n;
    },
    sa_std_net_tcp_stream_try_clone(h, outHandle) {
      storeOut(outHandle, 0);
      const s = streams.get(Number(h));
      if (!s) return 2n;
      s.refs = (s.refs ?? 1) + 1;
      const nh = allocHandle();
      streams.set(nh, s);
      storeOut(outHandle, nh);
      return 0n;
    },
    sa_std_net_tcp_listener_try_clone(h, outHandle) {
      storeOut(outHandle, 0);
      const l = listeners.get(Number(h));
      if (!l) return 2n;
      l.refs = (l.refs ?? 1) + 1;
      const nh = allocHandle();
      listeners.set(nh, l);
      storeOut(outHandle, nh);
      return 0n;
    },
    sa_std_net_tcp_stream_from_raw_fd(fd, outHandle) {
      storeOut(outHandle, 0);
      if (Number(fd) < 0) return 2n;
      const h = allocHandle();
      streams.set(h, { rawFd: Number(fd), opts: {}, refs: 1,
                       nonblocking: false });
      storeOut(outHandle, h);
      return 0n;
    },
    sa_std_net_tcp_listener_from_raw_fd(fd, outHandle) {
      storeOut(outHandle, 0);
      if (Number(fd) < 0) return 2n;
      const h = allocHandle();
      listeners.set(h, { rawFd: Number(fd), opts: {}, refs: 1,
                         nonblocking: false });
      storeOut(outHandle, h);
      return 0n;
    },
    // interp needs an fs file handle; the wasm host has no fs file
    // handle surface, so this validates in interp order and
    // returns 2 (documented divergence, never a fake send).
    sa_std_net_tcp_stream_send_file(stream, file, offset, count,
                                    outSent, outNextOffset) {
      if (outSent === 0n) return 1n;
      storeU64(outSent, 0n);
      if (outNextOffset !== 0n) storeU64(outNextOffset, BigInt(offset));
      return 2n;
    },
  });
  // ---- 9d: udp + sockopt passthrough + raw_socket ----
  const udpEntry = (h) => {
    const u = udps.get(Number(h));
    return u && u.rawFd === undefined ? u : null;
  };
  const udpTimeout = (u) => u.nonblocking ? 0 : BLOCK_CAP_MS;
  const stdUdpSend = (u, data, dest) => {
    if (u.kind === "unix-dgram") {
      const r = rpc({ op: "udgram_send", id: u.id,
                      data: data.toString("base64"),
                      path: dest?.unixPathB64 ?? null }, BLOCK_CAP_MS);
      if (r.error) throw new Error(r.error);
      return r.n;
    }
    const req = { op: "udp_send", id: u.id,
                  data: data.toString("base64") };
    if (dest) { req.host = dest.address; req.port = dest.port; }
    const r = rpc(req, BLOCK_CAP_MS);
    if (r.error) throw new Error(r.error);
    return r.n;
  };
  const stdUdpRecv = (u, cap, peek) => {
    if (u.kind === "unix-dgram") {
      const r = rpc({ op: "udgram_recv", id: u.id, max: cap,
                      peek: !!peek }, udpTimeout(u));
      if (r.error || r.timeout) throw new Error(r.error || "EAGAIN");
      return { data: r.data, fullLen: Buffer.from(r.data, "base64").length,
               peerB64: r.peer };
    }
    const r = rpc({ op: "udp_recv", id: u.id, max: cap, peek: !!peek },
                  udpTimeout(u));
    if (r.error || r.timeout) throw new Error(r.error || "EAGAIN");
    return r;
  };
  const allocPeer = (r) => r.peerB64 !== undefined
    ? allocUnixAddrB64(r.peerB64) : allocAddr(r);
  optPair("sa_std_net_udp_set_read_timeout",
          "sa_std_net_udp_read_timeout", "rtime");
  optPair("sa_std_net_udp_set_write_timeout",
          "sa_std_net_udp_write_timeout", "wtime");
  optPair("sa_std_net_udp_set_broadcast",
          "sa_std_net_udp_broadcast", "bcast");
  optPair("sa_std_net_udp_set_ttl", "sa_std_net_udp_ttl", "ttl");
  optPair("sa_std_net_udp_set_recv_buffer_size",
          "sa_std_net_udp_recv_buffer_size", "rcvbuf");
  optPair("sa_std_net_udp_set_send_buffer_size",
          "sa_std_net_udp_send_buffer_size", "sndbuf");
  optPair("sa_std_net_udp_set_multicast_loop_v4",
          "sa_std_net_udp_multicast_loop_v4", "mloop4");
  optPair("sa_std_net_udp_set_multicast_ttl_v4",
          "sa_std_net_udp_multicast_ttl_v4", "mttl4");
  optPair("sa_std_net_udp_set_multicast_loop_v6",
          "sa_std_net_udp_multicast_loop_v6", "mloop6");
  optPair("sa_std_net_udp_set_multicast_hops_v6",
          "sa_std_net_udp_multicast_hops_v6", "mhops6");
  optPair("sa_std_net_udp_set_only_v6",
          "sa_std_net_udp_only_v6", "onlyv6");
  Object.assign(env, {
    sa_std_net_udp_bind(hostPtr, hostLen, port, outHandle) {
      storeOut(outHandle, 0);
      const host = memStr(hostPtr, hostLen);
      let bindHost;
      if (host === "" || host === "0.0.0.0") bindHost = "0.0.0.0";
      else {
        const a = resolveHost(host, Number(port));
        if (!a) return 6n;
        bindHost = a.address;
      }
      const r = rpc({ op: "udp_bind", host: bindHost, port: Number(port) },
                    10000);
      if (r.error) return BigInt(fsErrCode(r.error));
      const h = allocHandle();
      udps.set(h, { id: r.id, opts: {}, refs: 1, nonblocking: false });
      storeOut(outHandle, h);
      return 0n;
    },
    sa_std_net_udp_connect(h, hostPtr, hostLen, port) {
      const u = udpEntry(h);
      if (!u) return 2n;
      const a = resolveHost(memStr(hostPtr, hostLen), Number(port));
      if (!a) return 6n;
      const r = rpc({ op: "udp_connect", id: u.id,
                      host: a.address, port: a.port }, 10000);
      return r.error ? 6n : 0n;
    },
    sa_std_net_udp_connect_addr(h, addr) {
      const u = udpEntry(h);
      const a = addrs.get(Number(addr));
      if (!u || !a) return 2n;
      const r = rpc({ op: "udp_connect", id: u.id,
                      host: a.address, port: a.port }, 10000);
      return r.error ? 6n : 0n;
    },
    sa_std_net_udp_send(h, buf, len, outWritten) {
      const u = udpEntry(h);
      if (!u) return 2n;
      try {
        storeOut(outWritten, stdUdpSend(u, memBytes(buf, len), null));
        return 0n;
      } catch { return 6n; }
    },
    sa_std_net_udp_send_to(h, buf, len, hostPtr, hostLen, port, outWritten) {
      const u = udpEntry(h);
      if (!u) return 2n;
      const a = resolveHost(memStr(hostPtr, hostLen), Number(port));
      if (!a) return 6n;
      try {
        storeOut(outWritten, stdUdpSend(u, memBytes(buf, len), a));
        return 0n;
      } catch { return 6n; }
    },
    sa_std_net_udp_send_to_addr(h, buf, len, addr, outWritten) {
      const u = udpEntry(h);
      const a = addrs.get(Number(addr));
      if (!u || !a) return 2n;
      try {
        storeOut(outWritten, stdUdpSend(u, memBytes(buf, len), a));
        return 0n;
      } catch { return 6n; }
    },
    sa_std_net_udp_recv(h, buf, cap, outRead) {
      const u = udpEntry(h);
      if (!u) return 2n;
      try {
        const r = stdUdpRecv(u, Number(cap), false);
        const data = Buffer.from(r.data, "base64");
        if (data.length) H.writeMem(buf, data);
        storeOut(outRead, data.length);
        return 0n;
      } catch { return 6n; }
    },
    sa_std_net_udp_peek(h, buf, cap, outRead) {
      const u = udpEntry(h);
      if (!u) return 2n;
      try {
        const r = stdUdpRecv(u, Number(cap), true);
        const data = Buffer.from(r.data, "base64");
        if (data.length) H.writeMem(buf, data);
        storeOut(outRead, data.length);
        return 0n;
      } catch { return 6n; }
    },
    sa_std_net_udp_recv_from(h, buf, cap, outRead, outAddr) {
      const u = udpEntry(h);
      if (!u) return 2n;
      try {
        const r = stdUdpRecv(u, Number(cap), false);
        const data = Buffer.from(r.data, "base64");
        if (data.length) H.writeMem(buf, data);
        storeOut(outRead, data.length);
        storeOut(outAddr, allocPeer(r));
        return 0n;
      } catch { return 6n; }
    },
    sa_std_net_udp_peek_from(h, buf, cap, outRead, outAddr) {
      const u = udpEntry(h);
      if (!u) return 2n;
      try {
        const r = stdUdpRecv(u, Number(cap), true);
        const data = Buffer.from(r.data, "base64");
        if (data.length) H.writeMem(buf, data);
        storeOut(outRead, data.length);
        storeOut(outAddr, allocPeer(r));
        return 0n;
      } catch { return 6n; }
    },
    sa_std_net_udp_send_vectored(h, iovs, count, outWritten) {
      if (Number(count) === 0) { storeOut(outWritten, 0); return 1n; }
      const u = udpEntry(h);
      if (!u) return 2n;
      try {
        let total = 0;
        for (const [buf, blen] of iovsOf(iovs, Number(count)))
          total += stdUdpSend(u, memBytes(buf, blen), null);
        storeOut(outWritten, total);
        return 0n;
      } catch { return 6n; }
    },
    sa_std_net_udp_send_to_vectored(h, iovs, count, hostPtr, hostLen,
                                    port, outWritten) {
      if (Number(count) === 0) { storeOut(outWritten, 0); return 1n; }
      const u = udpEntry(h);
      if (!u) return 2n;
      const a = resolveHost(memStr(hostPtr, hostLen), Number(port));
      if (!a) return 6n;
      try {
        let total = 0;
        for (const [buf, blen] of iovsOf(iovs, Number(count)))
          total += stdUdpSend(u, memBytes(buf, blen), a);
        storeOut(outWritten, total);
        return 0n;
      } catch { return 6n; }
    },
    sa_std_net_udp_recv_from_vectored(h, iovs, count, outRead, outAddr) {
      if (Number(count) === 0) { storeOut(outRead, 0); return 1n; }
      const u = udpEntry(h);
      if (!u) return 2n;
      try {
        let total = 0, peer = null;
        for (const [buf, blen] of iovsOf(iovs, Number(count))) {
          const r = stdUdpRecv(u, blen, false);
          const data = Buffer.from(r.data, "base64");
          if (data.length) H.writeMem(buf, data);
          peer = r;
          total += data.length;
          if (data.length < blen) break;
        }
        storeOut(outRead, total);
        if (peer) storeOut(outAddr, allocPeer(peer));
        return 0n;
      } catch { return 6n; }
    },
    sa_std_net_udp_local_addr(h, outHandle) {
      storeOut(outHandle, 0);
      const u = udpEntry(h);
      if (!u) return 2n;
      const r = rpc({ op: "udp_addr", id: u.id, which: "local" }, 5000);
      if (r.error) return 6n;
      storeOut(outHandle, allocAddr(r.addr));
      return 0n;
    },
    sa_std_net_udp_peer_addr(h, outHandle) {
      storeOut(outHandle, 0);
      const u = udpEntry(h);
      if (!u) return 2n;
      const r = rpc({ op: "udp_addr", id: u.id, which: "peer" }, 5000);
      if (r.error) return 6n;
      storeOut(outHandle, allocAddr(r.addr));
      return 0n;
    },
    sa_std_net_udp_set_nonblocking(h, enabled) {
      const u = udps.get(Number(h));
      if (!u) return 2n;
      u.nonblocking = enabled !== 0n;
      return 0n;
    },
    sa_std_net_udp_take_error(h, outError) {
      if (!udps.has(Number(h))) return 2n;
      storeOut(outError, 0);
      return 0n;
    },
    sa_std_net_udp_try_clone(h, outHandle) {
      storeOut(outHandle, 0);
      const u = udps.get(Number(h));
      if (!u) return 2n;
      u.refs = (u.refs ?? 1) + 1;
      const nh = allocHandle();
      udps.set(nh, u);
      storeOut(outHandle, nh);
      return 0n;
    },
    sa_std_net_udp_from_raw_fd(fd, outHandle) {
      storeOut(outHandle, 0);
      if (Number(fd) < 0) return 2n;
      const h = allocHandle();
      udps.set(h, { rawFd: Number(fd), opts: {}, refs: 1,
                    nonblocking: false });
      storeOut(outHandle, h);
      return 0n;
    },
    // interp join/leave multicast: always 0, no validation
    sa_std_net_udp_join_multicast_v4: () => 0n,
    sa_std_net_udp_leave_multicast_v4: () => 0n,
    sa_std_net_udp_join_multicast_v6: () => 0n,
    sa_std_net_udp_leave_multicast_v6: () => 0n,
    sa_std_net_udp_set_multicast_if_v4(h, addrPtr) {
      try {
        const b = memBytes(addrPtr, 4);
        let packed = 0n;
        for (let i = 0; i < 4; i++) packed |= BigInt(b[i]) << BigInt(8 * i);
        optSet(h, "mif4", packed);
        return 0n;
      } catch { return 6n; }
    },
    sa_std_net_udp_multicast_if_v4(h, outPtr) {
      const packed = optGet(h, "mif4");
      const b = Buffer.alloc(4);
      for (let i = 0; i < 4; i++)
        b[i] = Number((packed >> BigInt(8 * i)) & 0xffn);
      H.writeMem(outPtr, b);
      return 0n;
    },
    sa_std_net_udp_set_multicast_if_v6(h, index) {
      optSet(h, "mif6", index);
      return 0n;
    },
    sa_std_net_udp_multicast_if_v6(h, outIndex) {
      storeOut32(outIndex, Number(optGet(h, "mif6")));
      return 0n;
    },
    sa_std_net_udp_recv_msg(h, buf, cap, outRead, outAddr, outDest,
                            outIfindex, outTimestamp, outFlags) {
      if (outRead === 0n) return 1n;
      storeU64(outRead, 0n);
      storeOut32(outIfindex, 0);
      storeOut(outTimestamp, 0);
      storeOut32(outFlags, 0);
      const u = udpEntry(h);
      if (!u) return 2n;
      try {
        const peek = stdUdpRecv(u, 70000, true);
        const flags = peek.fullLen > Number(cap) ? 8 : 0;
        let n = 0;
        if (Number(cap) > 0) {
          const r = stdUdpRecv(u, Number(cap), false);
          const data = Buffer.from(r.data, "base64");
          if (data.length) H.writeMem(buf, data);
          n = data.length;
        }
        storeU64(outRead, BigInt(n));
        if (outAddr !== 0n) storeU64(outAddr, BigInt(allocPeer(peek)));
        if (outDest !== 0n) {
          if (u.kind === "unix-dgram") {
            const r = rpc({ op: "udgram_local", id: u.id }, 5000);
            if (!r.error)
              storeU64(outDest, BigInt(allocUnixAddrB64(r.path)));
          } else {
            const r = rpc({ op: "udp_addr", id: u.id, which: "local" }, 5000);
            if (!r.error) storeU64(outDest, BigInt(allocAddr(r.addr)));
          }
        }
        storeOut32(outFlags, flags);
        return 0n;
      } catch { return 6n; }
    },
    sa_std_net_udp_recv_multi(h, buf, bufCap, slot, maxMsgs,
                              outCount, outLens, outAddrs) {
      if (outCount === 0n) return 1n;
      storeU64(outCount, 0n);
      if (outLens === 0n) return 1n;
      const mm = Number(maxMsgs), sl = Number(slot);
      if (mm <= 0 || mm > 64) return 1n;
      if (sl <= 0) return 1n;
      if (Number(bufCap) < sl * mm) return 1n;
      const u = udpEntry(h);
      if (!u) return 2n;
      const r = u.kind === "unix-dgram"
        ? rpc({ op: "udgram_recv_multi", id: u.id, slot: sl,
                maxMsgs: mm }, udpTimeout(u))
        : rpc({ op: "udp_recv_multi", id: u.id, slot: sl,
                maxMsgs: mm }, udpTimeout(u));
      if (r.error || r.timeout) return 6n;
      r.msgs.forEach((m, i) => {
        const data = Buffer.from(m.data, "base64");
        if (data.length) H.writeMem(buf + BigInt(i * sl), data);
        storeU64(outLens + BigInt(i * 8), BigInt(data.length));
        if (outAddrs !== 0n)
          storeU64(outAddrs + BigInt(i * 8),
                   BigInt(m.peer !== undefined
                     ? allocUnixAddrB64(m.peer) : allocAddr(m)));
      });
      storeU64(outCount, BigInt(r.msgs.length));
      return 0n;
    },
    sa_std_net_socket_setsockopt(h, level, opt, valuePtr, valueLen) {
      try {
        sockoptBytes.set(`${Number(h)}:${Number(level)}:${Number(opt)}`,
                         Buffer.from(memBytes(valuePtr, valueLen)));
        return 0n;
      } catch { return 6n; }
    },
    sa_std_net_socket_getsockopt(h, level, opt, out, outCap, outLen) {
      const data = sockoptBytes.get(
        `${Number(h)}:${Number(level)}:${Number(opt)}`) ?? Buffer.alloc(0);
      const n = Math.min(Number(outCap), data.length);
      if (n > 0) H.writeMem(out, data.subarray(0, n));
      storeOut(outLen, data.length);
      return 0n;
    },
    sa_std_net_socket_setsockopt_int(h, level, opt, value) {
      const b = Buffer.alloc(4);
      b.writeInt32LE(Number(value), 0);
      sockoptBytes.set(`${Number(h)}:${Number(level)}:${Number(opt)}`, b);
      return 0n;
    },
    sa_std_net_socket_getsockopt_int(h, level, opt, outValue) {
      const data = sockoptBytes.get(
        `${Number(h)}:${Number(level)}:${Number(opt)}`);
      const v = data && data.length >= 4 ? data.readInt32LE(0) : 0;
      if (outValue !== 0n)
        H.dataView().setInt32(Number(outValue), v, true);
      return 0n;
    },
    // node cannot create raw sockets; interp would need privilege
    // too. Validate in interp order, then loud permission status.
    sa_std_net_raw_socket(domain, sockType, protocol, outHandle) {
      storeOut(outHandle, 0);
      const dom = Number(domain), typ = Number(sockType),
            proto = Number(protocol);
      if (dom !== 2 && dom !== 10) return 1n;
      if (typ !== 3 && typ !== 2) return 1n;
      if (proto < 0 || proto > 255) return 1n;
      return 4n;
    },
  });
  // ---- 9e: unix stream + datagram ----
  // interp kind: 0 unnamed, 1 pathname (bytes as-is, abstract peers
  // come back kind1 with leading NUL), 2 abstract name (no NUL).
  const allocUnixAddr = (kind, bytes) => {
    const h = allocHandle();
    unixAddrs.set(h, { kind, bytes: Buffer.from(bytes) });
    return h;
  };
  const allocUnixAddrB64 = (b64) => {
    const bytes = b64 ? Buffer.from(b64, "base64") : Buffer.alloc(0);
    return allocUnixAddr(bytes.length === 0 ? 0 : 1, bytes);
  };
  const allocUnixAddrPath = (path) => {
    if (!path) return allocUnixAddr(0, Buffer.alloc(0));
    return allocUnixAddr(1, Buffer.from(path, "latin1"));
  };
  const unixPathOf = (addrHandle) => {
    const a = unixAddrs.get(Number(addrHandle));
    if (!a) return null;
    return (a.kind === 2 ? "\0" : "") + a.bytes.toString("latin1");
  };
  const unixPathB64Of = (addrHandle) => {
    const p = unixPathOf(addrHandle);
    return p === null ? null
      : Buffer.from(p, "latin1").toString("base64");
  };
  const newUdgram = (id) => {
    const h = allocHandle();
    udps.set(h, { id, kind: "unix-dgram", opts: {}, refs: 1,
                  nonblocking: false });
    return h;
  };
  const peerCred = (outPid, outUid, outGid) => {
    storeOut(outPid, process.pid);
    storeOut(outUid, process.getuid ? process.getuid() : 0);
    storeOut(outGid, process.getgid ? process.getgid() : 0);
    return 0n;
  };
  Object.assign(env, {
    sa_std_net_unix_listen(pathPtr, pathLen, outHandle) {
      storeOut(outHandle, 0);
      const path = memBytes(pathPtr, pathLen).toString("latin1");
      const r = rpc({ op: "listen", path }, 10000);
      if (r.error) return BigInt(fsErrCode(r.error));
      const h = allocHandle();
      listeners.set(h, { id: r.id, opts: {}, refs: 1, nonblocking: false });
      storeOut(outHandle, h);
      return 0n;
    },
    sa_std_net_unix_listen_addr(addr, outHandle) {
      storeOut(outHandle, 0);
      const path = unixPathOf(addr);
      if (path === null) return 2n;
      const r = rpc({ op: "listen", path }, 10000);
      if (r.error) return BigInt(fsErrCode(r.error));
      const h = allocHandle();
      listeners.set(h, { id: r.id, opts: {}, refs: 1, nonblocking: false });
      storeOut(outHandle, h);
      return 0n;
    },
    sa_std_net_unix_accept(listener, outHandle) {
      storeOut(outHandle, 0);
      const l = listeners.get(Number(listener));
      if (!l || l.rawFd !== undefined) return 2n;
      const r = rpc({ op: "accept", id: l.id },
                    l.nonblocking ? 0 : BLOCK_CAP_MS);
      if (r.error) return BigInt(fsErrCode(r.error));
      if (r.timeout) return 6n;
      storeOut(outHandle, newStream(r.id));
      return 0n;
    },
    sa_std_net_unix_accept_addr(listener, outStream, outAddr) {
      storeOut(outStream, 0);
      storeOut(outAddr, 0);
      const l = listeners.get(Number(listener));
      if (!l || l.rawFd !== undefined) return 2n;
      const r = rpc({ op: "accept", id: l.id },
                    l.nonblocking ? 0 : BLOCK_CAP_MS);
      if (r.error) return BigInt(fsErrCode(r.error));
      if (r.timeout) return 6n;
      storeOut(outStream, newStream(r.id));
      storeOut(outAddr, allocUnixAddrPath(r.peerPath));
      return 0n;
    },
    sa_std_net_unix_connect(pathPtr, pathLen, outHandle) {
      storeOut(outHandle, 0);
      const path = memBytes(pathPtr, pathLen).toString("latin1");
      const r = rpc({ op: "connect", path }, BLOCK_CAP_MS);
      if (r.error) return BigInt(fsErrCode(r.error));
      storeOut(outHandle, newStream(r.id));
      return 0n;
    },
    sa_std_net_unix_connect_addr(addr, outHandle) {
      storeOut(outHandle, 0);
      const path = unixPathOf(addr);
      if (path === null) return 2n;
      const r = rpc({ op: "connect", path }, BLOCK_CAP_MS);
      if (r.error) return BigInt(fsErrCode(r.error));
      storeOut(outHandle, newStream(r.id));
      return 0n;
    },
    sa_std_net_unix_pair(outLeft, outRight) {
      storeOut(outLeft, 0);
      storeOut(outRight, 0);
      const r = rpc({ op: "unix_pair" }, 10000);
      if (r.error) return 6n;
      storeOut(outLeft, newStream(r.left));
      storeOut(outRight, newStream(r.right));
      return 0n;
    },
    sa_std_net_unix_addr_from_abstract_name(namePtr, nameLen, outHandle) {
      storeOut(outHandle, 0);
      storeOut(outHandle, allocUnixAddr(2, memBytes(namePtr, nameLen)));
      return 0n;
    },
    sa_std_net_unix_addr_from_pathname(pathPtr, pathLen, outHandle) {
      storeOut(outHandle, 0);
      const bytes = memBytes(pathPtr, pathLen);
      storeOut(outHandle,
               allocUnixAddr(bytes.length === 0 ? 0 : 1, bytes));
      return 0n;
    },
    sa_std_net_unix_listener_local_addr(listener, outHandle) {
      storeOut(outHandle, 0);
      const l = listeners.get(Number(listener));
      if (!l || l.rawFd !== undefined) return 2n;
      const r = rpc({ op: "addr", id: l.id, which: "local" }, 5000);
      if (r.error) return 6n;
      storeOut(outHandle, allocUnixAddrPath(r.path));
      return 0n;
    },
    sa_std_net_unix_stream_local_addr(stream, outHandle) {
      storeOut(outHandle, 0);
      const s = streams.get(Number(stream));
      if (!s || s.rawFd !== undefined) return 2n;
      const r = rpc({ op: "addr", id: s.id, which: "local" }, 5000);
      if (r.error) return 6n;
      storeOut(outHandle, allocUnixAddrPath(r.path));
      return 0n;
    },
    sa_std_net_unix_stream_peer_addr(stream, outHandle) {
      storeOut(outHandle, 0);
      const s = streams.get(Number(stream));
      if (!s || s.rawFd !== undefined) return 2n;
      const r = rpc({ op: "addr", id: s.id, which: "peer" }, 5000);
      if (r.error) return 6n;
      storeOut(outHandle, allocUnixAddrPath(r.path));
      return 0n;
    },
    sa_std_net_unix_listener_try_clone(h, outHandle) {
      return env.sa_std_net_tcp_listener_try_clone(h, outHandle);
    },
    sa_std_net_unix_stream_try_clone(h, outHandle) {
      return env.sa_std_net_tcp_stream_try_clone(h, outHandle);
    },
    sa_std_net_unix_listener_from_raw_fd(fd, outHandle) {
      return env.sa_std_net_tcp_listener_from_raw_fd(fd, outHandle);
    },
    sa_std_net_unix_stream_from_raw_fd(fd, outHandle) {
      return env.sa_std_net_tcp_stream_from_raw_fd(fd, outHandle);
    },
    sa_std_net_unix_stream_set_passcred(h, v) {
      optSet(h, "passcred", v); return 0n;
    },
    sa_std_net_unix_stream_passcred(h, out) {
      storeOut(out, optGet(h, "passcred")); return 0n;
    },
    sa_std_net_unix_stream_set_mark(h, v) {
      optSet(h, "mark", v); return 0n;
    },
    sa_std_net_unix_stream_peer_cred(h, outPid, outUid, outGid) {
      return peerCred(outPid, outUid, outGid);
    },
    sa_std_net_unix_datagram_unbound(outHandle) {
      storeOut(outHandle, 0);
      const r = rpc({ op: "udgram_unbound" }, 10000);
      if (r.error) return 6n;
      storeOut(outHandle, newUdgram(r.id));
      return 0n;
    },
    sa_std_net_unix_datagram_bind(pathPtr, pathLen, outHandle) {
      storeOut(outHandle, 0);
      const pathB64 = Buffer.from(memBytes(pathPtr, pathLen))
        .toString("base64");
      const r = rpc({ op: "udgram_bind", path: pathB64 }, 10000);
      if (r.error) return BigInt(fsErrCode(r.error));
      storeOut(outHandle, newUdgram(r.id));
      return 0n;
    },
    sa_std_net_unix_datagram_bind_addr(addr, outHandle) {
      storeOut(outHandle, 0);
      const pathB64 = unixPathB64Of(addr);
      if (pathB64 === null) return 2n;
      const r = rpc({ op: "udgram_bind", path: pathB64 }, 10000);
      if (r.error) return BigInt(fsErrCode(r.error));
      storeOut(outHandle, newUdgram(r.id));
      return 0n;
    },
    sa_std_net_unix_datagram_pair(outLeft, outRight) {
      storeOut(outLeft, 0);
      storeOut(outRight, 0);
      const r = rpc({ op: "udgram_pair" }, 10000);
      if (r.error) return 6n;
      storeOut(outLeft, newUdgram(r.left));
      storeOut(outRight, newUdgram(r.right));
      return 0n;
    },
    sa_std_net_unix_datagram_connect(h, pathPtr, pathLen) {
      const u = udpEntry(h);
      if (!u || u.kind !== "unix-dgram") return 2n;
      const pathB64 = Buffer.from(memBytes(pathPtr, pathLen))
        .toString("base64");
      const r = rpc({ op: "udgram_connect", id: u.id, path: pathB64 },
                    10000);
      return r.error ? BigInt(fsErrCode(r.error)) : 0n;
    },
    sa_std_net_unix_datagram_connect_addr(h, addr) {
      const u = udpEntry(h);
      const pathB64 = unixPathB64Of(addr);
      if (!u || u.kind !== "unix-dgram" || pathB64 === null) return 2n;
      const r = rpc({ op: "udgram_connect", id: u.id, path: pathB64 },
                    10000);
      return r.error ? BigInt(fsErrCode(r.error)) : 0n;
    },
    sa_std_net_unix_datagram_try_clone(h, outHandle) {
      return env.sa_std_net_udp_try_clone(h, outHandle);
    },
    sa_std_net_unix_datagram_from_raw_fd(fd, outHandle) {
      return env.sa_std_net_udp_from_raw_fd(fd, outHandle);
    },
    sa_std_net_unix_datagram_local_addr(h, outHandle) {
      storeOut(outHandle, 0);
      const u = udpEntry(h);
      if (!u || u.kind !== "unix-dgram") return 2n;
      const r = rpc({ op: "udgram_local", id: u.id }, 5000);
      if (r.error) return 6n;
      storeOut(outHandle, allocUnixAddrB64(r.path));
      return 0n;
    },
    sa_std_net_unix_datagram_peer_addr(h, outHandle) {
      storeOut(outHandle, 0);
      const u = udpEntry(h);
      if (!u || u.kind !== "unix-dgram") return 2n;
      const r = rpc({ op: "udgram_peer", id: u.id }, 5000);
      if (r.error) return 6n;
      storeOut(outHandle, allocUnixAddrB64(r.path));
      return 0n;
    },
    sa_std_net_unix_datagram_set_passcred(h, v) {
      optSet(h, "passcred", v); return 0n;
    },
    sa_std_net_unix_datagram_passcred(h, out) {
      storeOut(out, optGet(h, "passcred")); return 0n;
    },
    sa_std_net_unix_datagram_set_mark(h, v) {
      optSet(h, "mark", v); return 0n;
    },
    sa_std_net_unix_datagram_shutdown(h, how) {
      const u = udpEntry(h);
      if (!u || u.kind !== "unix-dgram") return 2n;
      const r = rpc({ op: "udgram_shutdown", id: u.id,
                      how: Number(how) }, 5000);
      return r.error ? 6n : 0n;
    },
    sa_std_net_unix_datagram_send_to(h, buf, len, pathPtr, pathLen,
                                     outWritten) {
      const u = udpEntry(h);
      if (!u || u.kind !== "unix-dgram") return 2n;
      try {
        const dest = { unixPathB64: Buffer.from(
          memBytes(pathPtr, pathLen)).toString("base64") };
        storeOut(outWritten, stdUdpSend(u, memBytes(buf, len), dest));
        return 0n;
      } catch { return 6n; }
    },
    sa_std_net_unix_datagram_send_to_addr(h, buf, len, addr, outWritten) {
      const u = udpEntry(h);
      const pathB64 = unixPathB64Of(addr);
      if (!u || u.kind !== "unix-dgram" || pathB64 === null) return 2n;
      try {
        storeOut(outWritten, stdUdpSend(u, memBytes(buf, len),
                                        { unixPathB64: pathB64 }));
        return 0n;
      } catch { return 6n; }
    },
    sa_std_net_unix_datagram_recv_from(h, buf, cap, outRead, outAddr) {
      const u = udpEntry(h);
      if (!u || u.kind !== "unix-dgram") return 2n;
      try {
        const r = stdUdpRecv(u, Number(cap), false);
        const data = Buffer.from(r.data, "base64");
        if (data.length) H.writeMem(buf, data);
        storeOut(outRead, data.length);
        storeOut(outAddr, allocUnixAddrB64(r.peerB64));
        return 0n;
      } catch { return 6n; }
    },
    sa_std_net_unix_datagram_peek_from(h, buf, cap, outRead, outAddr) {
      const u = udpEntry(h);
      if (!u || u.kind !== "unix-dgram") return 2n;
      try {
        const r = stdUdpRecv(u, Number(cap), true);
        const data = Buffer.from(r.data, "base64");
        if (data.length) H.writeMem(buf, data);
        storeOut(outRead, data.length);
        storeOut(outAddr, allocUnixAddrB64(r.peerB64));
        return 0n;
      } catch { return 6n; }
    },
    sa_std_net_unix_datagram_peer_cred(h, outPid, outUid, outGid) {
      return peerCred(outPid, outUid, outGid);
    },
  });
  function streamOpt(sh, key, v) {
    const s = streams.get(Number(sh));
    if (!s) return 2n;
    s.opts[key] = v;
    return 0n;
  }
  function udpOpt(sh, key, v) {
    const u = udps.get(Number(sh));
    if (!u) return 2n;
    u.opts[key] = v;
    return 0n;
  }
  function udpRecv(sh, buf, cap, peek, outAddr) {
    const u = udps.get(Number(sh));
    if (!u) return -2n;
    const r = rpc({ op: "udp_recv", id: u.id, max: Number(cap), peek },
                  BLOCK_CAP_MS);
    if (r.error || r.timeout) return -6n;
    const data = Buffer.from(r.data, "base64");
    if (data.length > 0) H.writeMem(buf, data);
    if (outAddr !== null && outAddr !== undefined && outAddr !== 0n)
      storeU64(outAddr, BigInt(allocAddr(
        { address: r.address, port: r.port, family: r.family })));
    return BigInt(data.length);
  }
  // ---- http2 pure surface (unit 10b; interp sa_std_http2_*) ----
  // Probe buffers mirror interp probe_buffers: family-tagged byte
  // strings behind u64 handles; buffer_data interns a fresh copy.
  const probeBuffers = new Map(); // handle -> {fam, buf}
  const probeAlloc = (fam, buf) => {
    const h = allocHandle();
    probeBuffers.set(h, { fam, buf: Buffer.isBuffer(buf) ? buf
                           : Buffer.from(buf, "utf8") });
    return h;
  };
  const probeEntry = (fam, h) => {
    if (h < 0n) return null;
    const e = probeBuffers.get(Number(h));
    return e && e.fam === fam ? e : null;
  };
  const HTTP2_JSON = {
    sa_std_http2_status_json:
      "{\"module\":\"http2\",\"backend\":\"libnghttp2\",\"supported\":true,\"protocolMachine\":true,\"exports\":[\"client_request\",\"supported\",\"status\",\"version\",\"getDefaultSettings\",\"getPackedSettings\",\"getUnpackedSettings\",\"performServerHandshake\",\"constants\",\"sensitiveHeaders\"]}",
    sa_std_http2_constants_json:
      "{\"NGHTTP2_NV_FLAG_NONE\":0,\"NGHTTP2_NV_FLAG_NO_INDEX\":1,\"NGHTTP2_NV_FLAG_NO_EMIT_NAME\":2,\"NGHTTP2_NV_FLAG_NO_EMIT_VALUE\":4,\"NGHTTP2_NV_FLAG_NO_NEVER_INDEX\":8,\"FRAME_SETTINGS\":4,\"FRAME_HEADERS\":1,\"FRAME_DATA\":0,\"FRAME_PING\":6,\"FRAME_GOAWAY\":7,\"FRAME_WINDOW_UPDATE\":8,\"FRAME_PRIORITY\":2,\"FRAME_RST_STREAM\":3,\"FLAG_ACK\":1,\"FLAG_END_STREAM\":1,\"FLAG_END_HEADERS\":4,\"DEFAULT_HEADER_TABLE_SIZE\":4096,\"DEFAULT_MAX_CONCURRENT_STREAMS\":4294967295,\"DEFAULT_INITIAL_WINDOW_SIZE\":65535,\"DEFAULT_MAX_FRAME_SIZE\":16384,\"NGHTTP2_SETTINGS_ENABLE_PUSH\":2,\"NGHTTP2_SETTINGS_INITIAL_WINDOW_SIZE\":4,\"HTTP_STATUS_OK\":200,\"HTTP2_HEADER_PATH\":\":path\",\"HTTP2_METHOD_GET\":\"GET\"}",
    sa_std_http2_get_default_settings_json:
      "{\"headerTableSize\":4096,\"enablePush\":true,\"initialWindowSize\":65535,\"maxFrameSize\":16384,\"maxConcurrentStreams\":4294967295,\"maxHeaderListSize\":65535,\"maxHeaderSize\":65535,\"enableConnectProtocol\":false}",
    sa_std_http2_sensitive_headers:
      "[\"authorization\",\"proxy-authorization\",\"cookie\",\"set-cookie\",\"x-api-key\",\"x-auth-token\"]",
  };
  // interp settings-JSON -> packed SETTINGS payload (sci dialect);
  // null on any invalid entry. Order: customSettings, numeric keys,
  // maxHeader*, booleans (interp append order).
  const packSettings = (json) => {
    let obj;
    try { obj = JSON.parse(json); } catch { return null; }
    if (obj === null || typeof obj !== "object" || Array.isArray(obj))
      return null;
    const out = [];
    let bad = false;
    const append = (id, value) => {
      out.push((id >> 8) & 0xff, id & 0xff, (value >>> 24) & 0xff,
               (value >>> 16) & 0xff, (value >>> 8) & 0xff, value & 0xff);
    };
    const num = (v) => (typeof v === "number" && Number.isInteger(v)
                        && v >= 0 && v <= 4294967295) ? v : null;
    if ("customSettings" in obj) {
      const cv = obj.customSettings;
      if (cv === null || typeof cv !== "object" || Array.isArray(cv))
        bad = true;
      else {
        const entries = Object.entries(cv);
        if (entries.length > 10) bad = true;
        for (const [k, value] of entries) {
          const id = /^[+-]?\d+$/.test(k) ? Number(k) : NaN;
          const n = num(value);
          if (Number.isInteger(id) && id > 0 && id <= 65535 && n !== null) {
            if (![1, 2, 3, 4, 5, 6, 8].includes(id)) append(id, n);
          } else bad = true;
        }
      }
    }
    const numeric = (key, id, minV, maxV) => {
      if (!(key in obj)) return;
      const n = num(obj[key]);
      if (n !== null && n >= minV && n <= maxV) append(id, n);
      else bad = true;
    };
    numeric("headerTableSize", 1, 0, 4294967295);
    numeric("maxConcurrentStreams", 3, 0, 4294967295);
    numeric("initialWindowSize", 4, 0, 2147483647);
    numeric("maxFrameSize", 5, 16384, 16777215);
    if ("maxHeaderSize" in obj || "maxHeaderListSize" in obj) {
      const n = num("maxHeaderSize" in obj ? obj.maxHeaderSize
                                           : obj.maxHeaderListSize);
      if (n !== null) append(6, n); else bad = true;
    }
    const boolean = (key, id) => {
      if (!(key in obj)) return;
      if (typeof obj[key] === "boolean") append(id, obj[key] ? 1 : 0);
      else bad = true;
    };
    boolean("enablePush", 2);
    boolean("enableConnectProtocol", 8);
    return bad ? null : Buffer.from(out);
  };
  const unpackSettingsJson = (buf) => {
    const fields = [], custom = [];
    for (let i = 0; i < buf.length; i += 6) {
      const id = (buf[i] << 8) | buf[i + 1];
      const value = buf.readUInt32BE(i + 2);
      switch (id) {
        case 1: fields.push(`"headerTableSize":${value}`); break;
        case 2: fields.push(`"enablePush":${value !== 0}`); break;
        case 3: fields.push(`"maxConcurrentStreams":${value}`); break;
        case 4: fields.push(`"initialWindowSize":${value}`); break;
        case 5: fields.push(`"maxFrameSize":${value}`); break;
        case 6:
          fields.push(`"maxHeaderSize":${value}`);
          fields.push(`"maxHeaderListSize":${value}`);
          break;
        case 8: fields.push(`"enableConnectProtocol":${value !== 0}`); break;
        default: custom.push([id, value]);
      }
    }
    if (custom.length)
      fields.push(`"customSettings":{${custom
        .map(([id, v]) => `"${id}":${v}`).join(",")}}`);
    return `{${fields.join(",")}}`;
  };
  const http2Json = (name) => (out) => {
    if (out === 0n) return -22n;
    storeU64(out, 0n);
    storeU64(out, BigInt(probeAlloc("http2", HTTP2_JSON[name])));
    return 0n;
  };
  Object.assign(env, {
    sa_std_http2_supported(out) {
      if (out === 0n) return -22n;
      storeU32(out, 1);
      return 0n;
    },
    sa_std_http2_status_json: http2Json("sa_std_http2_status_json"),
    sa_std_http2_constants_json: http2Json("sa_std_http2_constants_json"),
    sa_std_http2_get_default_settings_json:
      http2Json("sa_std_http2_get_default_settings_json"),
    sa_std_http2_sensitive_headers:
      http2Json("sa_std_http2_sensitive_headers"),
    sa_std_http2_nghttp2_version_json(out) {
      if (out === 0n) return -22n;
      storeU64(out, 0n);
      return -22n;
    },
    sa_std_http2_buffer_data(h) {
      const e = probeEntry("http2", h);
      return e ? hostAlloc(e.buf) : 0n;
    },
    sa_std_http2_buffer_len(h) {
      const e = probeEntry("http2", h);
      return BigInt(e ? e.buf.length : 0);
    },
    sa_std_http2_buffer_free(h) {
      if (h === 0n) return 0n;
      if (!probeEntry("http2", h)) return -22n;
      probeBuffers.delete(Number(h));
      return 0n;
    },
    sa_std_http2_get_packed_settings(ptr, len, out) {
      if (out === 0n) return -22n;
      storeU64(out, 0n);
      if (len < 0n) return -22n;
      const json = (ptr === 0n || len === 0n) ? "" : memStr(ptr, len);
      const packed = packSettings(json);
      if (packed === null) return -22n;
      storeU64(out, BigInt(probeAlloc("http2", packed)));
      return 0n;
    },
    sa_std_http2_get_unpacked_settings_json(ptr, len, out) {
      if (out === 0n) return -22n;
      storeU64(out, 0n);
      if (ptr === 0n || len < 0n || len % 6n !== 0n) return -22n;
      const buf = len === 0n ? Buffer.alloc(0) : memBytes(ptr, len);
      storeU64(out, BigInt(probeAlloc("http2", unpackSettingsJson(buf))));
      return 0n;
    },
    sa_std_http2_perform_server_handshake(inPtr, inLen, setPtr, setLen,
                                          outBytes, outJson) {
      if (outBytes === 0n) return -22n;
      storeU64(outBytes, 0n);
      if (outJson === 0n) return -22n;
      storeU64(outJson, 0n);
      const preface = "PRI * HTTP/2.0\r\n\r\nSM\r\n\r\n";
      if (inPtr === 0n || inLen < 0n
          || inLen < BigInt(preface.length + 9)) return -22n;
      const input = memBytes(inPtr, inLen);
      if (input.subarray(0, preface.length).toString("latin1") !== preface)
        return -22n;
      const fs = preface.length;
      const flen = (input[fs] << 16) | (input[fs + 1] << 8) | input[fs + 2];
      const ftype = input[fs + 3], flags = input[fs + 4];
      const sid = ((input[fs + 5] & 0x7f) << 24) | (input[fs + 6] << 16)
        | (input[fs + 7] << 8) | input[fs + 8];
      if (ftype !== 4 || sid !== 0 || (flags & 1) !== 0 || flen % 6 !== 0
          || fs + 9 + flen > input.length) return -22n;
      const clientJson = unpackSettingsJson(
        input.subarray(fs + 9, fs + 9 + flen));
      if (setLen < 0n) return -22n;
      const sjson = (setPtr === 0n || setLen === 0n) ? ""
        : memStr(setPtr, setLen);
      const serverSettings = packSettings(sjson);
      if (serverSettings === null) return -22n;
      const frame = (fl, payload) => {
        const hdr = Buffer.alloc(9);
        hdr[0] = (payload.length >> 16) & 0xff;
        hdr[1] = (payload.length >> 8) & 0xff;
        hdr[2] = payload.length & 0xff;
        hdr[3] = 4; hdr[4] = fl;
        return Buffer.concat([hdr, payload]);
      };
      const outbound = Buffer.concat(
        [frame(0, serverSettings), frame(1, Buffer.alloc(0))]);
      const meta = `{"preface":true,"clientSettings":${clientJson},`
        + `"clientSettingsBytes":${flen},`
        + `"serverSettingsBytes":${serverSettings.length},`
        + `"outboundBytes":${outbound.length},`
        + `"frames":["SETTINGS","SETTINGS_ACK"]}`;
      storeU64(outBytes, BigInt(probeAlloc("http2", outbound)));
      storeU64(outJson, BigInt(probeAlloc("http2", meta)));
      return 0n;
    },
  });
  // ---- http2 h2c client (unit 10c; interp client_request) ----
  const HUFF = [[0x1ff8,13],[0x7fffd8,23],[0xfffffe2,28],[0xfffffe3,28],[0xfffffe4,28],[0xfffffe5,28],[0xfffffe6,28],[0xfffffe7,28],[0xfffffe8,28],[0xffffea,24],[0x3ffffffc,30],[0xfffffe9,28],[0xfffffea,28],[0x3ffffffd,30],[0xfffffeb,28],[0xfffffec,28],[0xfffffed,28],[0xfffffee,28],[0xfffffef,28],[0xffffff0,28],[0xffffff1,28],[0xffffff2,28],[0x3ffffffe,30],[0xffffff3,28],[0xffffff4,28],[0xffffff5,28],[0xffffff6,28],[0xffffff7,28],[0xffffff8,28],[0xffffff9,28],[0xffffffa,28],[0xffffffb,28],[0x14,6],[0x3f8,10],[0x3f9,10],[0xffa,12],[0x1ff9,13],[0x15,6],[0xf8,8],[0x7fa,11],[0x3fa,10],[0x3fb,10],[0xf9,8],[0x7fb,11],[0xfa,8],[0x16,6],[0x17,6],[0x18,6],[0x0,5],[0x1,5],[0x2,5],[0x19,6],[0x1a,6],[0x1b,6],[0x1c,6],[0x1d,6],[0x1e,6],[0x1f,6],[0x5c,7],[0xfb,8],[0x7ffc,15],[0x20,6],[0xffb,12],[0x3fc,10],[0x1ffa,13],[0x21,6],[0x5d,7],[0x5e,7],[0x5f,7],[0x60,7],[0x61,7],[0x62,7],[0x63,7],[0x64,7],[0x65,7],[0x66,7],[0x67,7],[0x68,7],[0x69,7],[0x6a,7],[0x6b,7],[0x6c,7],[0x6d,7],[0x6e,7],[0x6f,7],[0x70,7],[0x71,7],[0x72,7],[0xfc,8],[0x73,7],[0xfd,8],[0x1ffb,13],[0x7fff0,19],[0x1ffc,13],[0x3ffc,14],[0x22,6],[0x7ffd,15],[0x3,5],[0x23,6],[0x4,5],[0x24,6],[0x5,5],[0x25,6],[0x26,6],[0x27,6],[0x6,5],[0x74,7],[0x75,7],[0x28,6],[0x29,6],[0x2a,6],[0x7,5],[0x2b,6],[0x76,7],[0x2c,6],[0x8,5],[0x9,5],[0x2d,6],[0x77,7],[0x78,7],[0x79,7],[0x7a,7],[0x7b,7],[0x7ffe,15],[0x7fc,11],[0x3ffd,14],[0x1ffd,13],[0xffffffc,28],[0xfffe6,20],[0x3fffd2,22],[0xfffe7,20],[0xfffe8,20],[0x3fffd3,22],[0x3fffd4,22],[0x3fffd5,22],[0x7fffd9,23],[0x3fffd6,22],[0x7fffda,23],[0x7fffdb,23],[0x7fffdc,23],[0x7fffdd,23],[0x7fffde,23],[0xffffeb,24],[0x7fffdf,23],[0xffffec,24],[0xffffed,24],[0x3fffd7,22],[0x7fffe0,23],[0xffffee,24],[0x7fffe1,23],[0x7fffe2,23],[0x7fffe3,23],[0x7fffe4,23],[0x1fffdc,21],[0x3fffd8,22],[0x7fffe5,23],[0x3fffd9,22],[0x7fffe6,23],[0x7fffe7,23],[0xffffef,24],[0x3fffda,22],[0x1fffdd,21],[0xfffe9,20],[0x3fffdb,22],[0x3fffdc,22],[0x7fffe8,23],[0x7fffe9,23],[0x1fffde,21],[0x7fffea,23],[0x3fffdd,22],[0x3fffde,22],[0xfffff0,24],[0x1fffdf,21],[0x3fffdf,22],[0x7fffeb,23],[0x7fffec,23],[0x1fffe0,21],[0x1fffe1,21],[0x3fffe0,22],[0x1fffe2,21],[0x7fffed,23],[0x3fffe1,22],[0x7fffee,23],[0x7fffef,23],[0xfffea,20],[0x3fffe2,22],[0x3fffe3,22],[0x3fffe4,22],[0x7ffff0,23],[0x3fffe5,22],[0x3fffe6,22],[0x7ffff1,23],[0x3ffffe0,26],[0x3ffffe1,26],[0xfffeb,20],[0x7fff1,19],[0x3fffe7,22],[0x7ffff2,23],[0x3fffe8,22],[0x1ffffec,25],[0x3ffffe2,26],[0x3ffffe3,26],[0x3ffffe4,26],[0x7ffffde,27],[0x7ffffdf,27],[0x3ffffe5,26],[0xfffff1,24],[0x1ffffed,25],[0x7fff2,19],[0x1fffe3,21],[0x3ffffe6,26],[0x7ffffe0,27],[0x7ffffe1,27],[0x3ffffe7,26],[0x7ffffe2,27],[0xfffff2,24],[0x1fffe4,21],[0x1fffe5,21],[0x3ffffe8,26],[0x3ffffe9,26],[0xffffffd,28],[0x7ffffe3,27],[0x7ffffe4,27],[0x7ffffe5,27],[0xfffec,20],[0xfffff3,24],[0xfffed,20],[0x1fffe6,21],[0x3fffe9,22],[0x1fffe7,21],[0x1fffe8,21],[0x7ffff3,23],[0x3fffea,22],[0x3fffeb,22],[0x1ffffee,25],[0x1ffffef,25],[0xfffff4,24],[0xfffff5,24],[0x3ffffea,26],[0x7ffff4,23],[0x3ffffeb,26],[0x7ffffe6,27],[0x3ffffec,26],[0x3ffffed,26],[0x7ffffe7,27],[0x7ffffe8,27],[0x7ffffe9,27],[0x7ffffea,27],[0x7ffffeb,27],[0xffffffe,28],[0x7ffffec,27],[0x7ffffed,27],[0x7ffffee,27],[0x7ffffef,27],[0x7fffff0,27],[0x3ffffee,26],[0x3fffffff,30]];
  const huffMap = new Map(HUFF.map(([c, l], i) => [`${l}:${c}`, i]));
  const HPACK_STATIC = [
    [":authority", ""], [":method", "GET"], [":method", "POST"],
    [":path", "/"], [":path", "/index.html"], [":scheme", "http"],
    [":scheme", "https"], [":status", "200"], [":status", "204"],
    [":status", "206"], [":status", "304"], [":status", "400"],
    [":status", "404"], [":status", "500"], ["accept-charset", ""],
    ["accept-encoding", "gzip, deflate"], ["accept-language", ""],
    ["accept-ranges", ""], ["accept", ""],
    ["access-control-allow-origin", ""], ["age", ""], ["allow", ""],
    ["authorization", ""], ["cache-control", ""],
    ["content-disposition", ""], ["content-encoding", ""],
    ["content-language", ""], ["content-length", ""],
    ["content-location", ""], ["content-range", ""], ["content-type", ""],
    ["cookie", ""], ["date", ""], ["etag", ""], ["expect", ""],
    ["expires", ""], ["from", ""], ["host", ""], ["if-match", ""],
    ["if-modified-since", ""], ["if-none-match", ""], ["if-range", ""],
    ["if-unmodified-since", ""], ["last-modified", ""], ["link", ""],
    ["location", ""], ["max-forwards", ""], ["proxy-authenticate", ""],
    ["proxy-authorization", ""], ["range", ""], ["referer", ""],
    ["refresh", ""], ["retry-after", ""], ["server", ""],
    ["set-cookie", ""], ["strict-transport-security", ""],
    ["transfer-encoding", ""], ["user-agent", ""], ["vary", ""],
    ["via", ""], ["www-authenticate", ""],
  ];
  const huffDecode = (data) => {
    const out = [];
    let code = 0, nbits = 0;
    for (let pos = 0; pos < data.length * 8; pos++) {
      const bit = (data[pos >> 3] >> (7 - (pos & 7))) & 1;
      code = (code << 1) | bit;
      nbits++;
      if (nbits > 30) throw new Error("hpack");
      const s = huffMap.get(`${nbits}:${code}`);
      if (s !== undefined) {
        if (s === 256) throw new Error("hpack");
        out.push(s);
        code = 0; nbits = 0;
      }
    }
    if (nbits >= 8 || code !== (1 << nbits) - 1) throw new Error("hpack");
    return Buffer.from(out);
  };
  const makeHpackDecoder = () => {
    const d = { dyn: [], dynSize: 0, maxSize: 4096 };
    const entrySize = ([n, v]) => n.length + v.length + 32;
    const evict = () => {
      const keep = [];
      let size = 0;
      for (const e of d.dyn) {
        const sz = entrySize(e);
        if (size + sz > d.maxSize) break;
        keep.push(e); size += sz;
      }
      d.dyn = keep; d.dynSize = size;
    };
    const lookup = (idx) => {
      if (idx <= 0) throw new Error("hpack");
      if (idx <= HPACK_STATIC.length) return HPACK_STATIC[idx - 1];
      const e = d.dyn[idx - HPACK_STATIC.length - 1];
      if (!e) throw new Error("hpack");
      return e;
    };
    d.decode = (block) => {
      let pos = 0;
      const byte = () => {
        if (pos >= block.length) throw new Error("hpack");
        return block[pos++];
      };
      const readInt = (prefix, first) => {
        const mask = (1 << prefix) - 1;
        let v = first & mask;
        if (v === mask) {
          let shift = 0;
          for (;;) {
            const b = byte();
            if (shift > 28) throw new Error("hpack");
            v += (b & 0x7f) * 2 ** shift;
            shift += 7;
            if ((b & 0x80) === 0) break;
          }
        }
        return v;
      };
      const readString = () => {
        const first = byte();
        const huff = (first & 0x80) !== 0;
        const slen = readInt(7, first);
        if (slen < 0 || pos + slen > block.length)
          throw new Error("hpack");
        const raw = block.subarray(pos, pos + slen);
        pos += slen;
        return (huff ? huffDecode(raw) : raw).toString("latin1");
      };
      const fields = [];
      while (pos < block.length) {
        const first = byte();
        if ((first & 0x80) !== 0) {
          fields.push(lookup(readInt(7, first)));
        } else if ((first & 0xc0) === 0x40) {
          const idx = readInt(6, first);
          const name = idx === 0 ? readString() : lookup(idx)[0];
          const e = [name, readString()];
          d.dyn.unshift(e);
          d.dynSize += entrySize(e);
          evict();
          fields.push(e);
        } else if ((first & 0xe0) === 0x20) {
          const newMax = readInt(5, first);
          if (newMax > 4096) throw new Error("hpack");
          d.maxSize = newMax;
          evict();
        } else {
          const idx = readInt(4, first);
          const name = idx === 0 ? readString() : lookup(idx)[0];
          fields.push([name, readString()]);
        }
      }
      return fields;
    };
    return d;
  };
  const hpackLiteral = (name, value) => {
    const encStr = (s) => {
      const b = Buffer.from(s, "latin1");
      const head = [];
      let v = b.length;
      if (v < 127) head.push(v);
      else {
        head.push(127);
        v -= 127;
        while (v >= 128) { head.push((v & 0x7f) | 0x80); v >>= 7; }
        head.push(v);
      }
      return Buffer.concat([Buffer.from(head), b]);
    };
    return Buffer.concat([Buffer.from([0]), encStr(name), encStr(value)]);
  };
  const jsonEscape = (s) => {
    let out = "\"";
    for (const ch of s) {
      const c = ch.charCodeAt(0);
      if (ch === "\"") out += "\\\"";
      else if (ch === "\\") out += "\\\\";
      else if (ch === "\n") out += "\\n";
      else if (ch === "\r") out += "\\r";
      else if (ch === "\t") out += "\\t";
      else if (c < 0x20) out += `\\u${c.toString(16).padStart(4, "0")}`;
      else out += ch;
    }
    return out + "\"";
  };
  const h2ParseUrl = (url) => {
    const marker = url.indexOf("://");
    if (marker < 0 || url.slice(0, marker) !== "http") return null;
    const rest = url.slice(marker + 3);
    const slash = rest.indexOf("/");
    const authority = slash < 0 ? rest : rest.slice(0, slash);
    const path = slash < 0 ? "/" : rest.slice(slash);
    let host, port;
    if (authority.startsWith("[")) {
      const e = authority.indexOf("]");
      if (e <= 1) return null;
      host = authority.slice(1, e);
      if (e + 1 === authority.length) port = 80;
      else if (authority[e + 1] === ":") {
        const p = authority.slice(e + 2);
        if (!/^\d+$/.test(p)) return null;
        port = Number(p);
        if (port <= 0 || port > 65535) return null;
      } else return null;
    } else {
      const ci = authority.lastIndexOf(":");
      if (ci >= 0) {
        const p = authority.slice(ci + 1);
        if (!/^[+-]?\d+$/.test(p)) return null;
        port = Number(p);
        if (port <= 0 || port > 65535) return null;
        host = authority.slice(0, ci);
      } else { host = authority; port = 80; }
    }
    return host === "" ? null : { host, port, path };
  };
  const h2ClientRequest = (withSettings) => (...a) => {
    const outIdx = withSettings ? 8 : 6;
    const out = a[outIdx];
    if (out === 0n) return -22n;
    storeU64(out, 0n);
    const register = (text) => BigInt(probeAlloc("http2", text));
    const strArg = (i, lenI) => {
      const n = Number(a[lenI]);
      if (n < 0) throw new Error("arg");
      if (n === 0) return "";
      if (a[i] === 0n) throw new Error("arg");
      return memBytes(a[i], a[lenI]).toString("latin1");
    };
    if (a[0] === 0n) return -22n;
    try {
      const url = strArg(0, 1);
      const method = a[2] === 0n ? "GET" : strArg(2, 3);
      const body = a[4] === 0n ? "" : memBytes(a[4], a[5]);
      if (a[4] !== 0n && Number(a[5]) < 0) throw new Error("arg");
      const parsed = h2ParseUrl(url);
      if (!parsed) return register("{\"error\":\"url\"}");
      const { host, port, path } = parsed;
      const conn = rpc({ op: "connect", host, port }, 10000);
      if (conn.error) return register("{\"error\":\"connect\"}");
      const id = conn.id;
      try {
        let settingsPayload = Buffer.alloc(0);
        if (withSettings) {
          settingsPayload = packSettings(strArg(6, 7));
          if (settingsPayload === null) { closeConn(id); return -22n; }
        }
        const frame = (ftype, flags, sid, payload) => {
          const hdr = Buffer.alloc(9);
          hdr[0] = (payload.length >> 16) & 0xff;
          hdr[1] = (payload.length >> 8) & 0xff;
          hdr[2] = payload.length & 0xff;
          hdr[3] = ftype; hdr[4] = flags;
          hdr.writeUInt32BE(sid & 0x7fffffff, 5);
          return Buffer.concat([hdr, payload]);
        };
        const authority = port === 80 ? host : `${host}:${port}`;
        const hblock = Buffer.concat([
          hpackLiteral(":method", method),
          hpackLiteral(":scheme", "http"),
          hpackLiteral(":authority", authority),
          hpackLiteral(":path", path),
        ]);
        const endStream = body.length === 0 ? 0x1 : 0;
        streamWriteAll(id, Buffer.concat([
          Buffer.from("PRI * HTTP/2.0\r\n\r\nSM\r\n\r\n", "latin1"),
          frame(0x4, 0, 0, settingsPayload),
          frame(0x1, 0x4 | endStream, 1, hblock),
        ]));
        for (let off = 0; off < body.length;) {
          const n = Math.min(16384, body.length - off);
          const last = off + n === body.length;
          streamWriteAll(id,
            frame(0x0, last ? 0x1 : 0, 1, body.subarray(off, off + n)));
          off += n;
        }
        const h2ReadExact = (n) => {
          const r = readerOf(id);
          while (r.buf.length < n) {
            if (!readMore(id, 10000)) throw new Error("eof");
          }
          const o = r.buf.subarray(0, n);
          r.buf = r.buf.subarray(n);
          return o;
        };
        const decoder = makeHpackDecoder();
        let status = 0, frames = 0, dataSinceWu = 0, done = false;
        const headers = [], respChunks = [];
        while (!done) {
          const hdr = h2ReadExact(9);
          const flen = (hdr[0] << 16) | (hdr[1] << 8) | hdr[2];
          if (flen > 16777215) throw new Error("frame");
          const ftype = hdr[3], flags = hdr[4];
          const sid = hdr.readUInt32BE(5) & 0x7fffffff;
          const payload = flen === 0 ? Buffer.alloc(0) : h2ReadExact(flen);
          frames++;
          if (ftype === 0x4) {
            if ((flags & 0x1) === 0)
              streamWriteAll(id, frame(0x4, 0x1, 0, Buffer.alloc(0)));
          } else if (ftype === 0x6) {
            if ((flags & 0x1) === 0 && flen === 8)
              streamWriteAll(id, frame(0x6, 0x1, 0, payload));
          } else if (ftype === 0x1 || ftype === 0x5) {
            let block = payload, fl = flags;
            let off = 0, pad = 0;
            if ((fl & 0x8) !== 0) {
              if (block.length < 1) throw new Error("pad");
              pad = block[0]; off = 1;
            }
            if (ftype === 0x5) off += 4;
            if ((fl & 0x20) !== 0) off += 5;
            if (off + pad > block.length) throw new Error("pad");
            block = block.subarray(off, block.length - pad);
            while ((fl & 0x4) === 0) {
              const chdr = h2ReadExact(9);
              const clen = (chdr[0] << 16) | (chdr[1] << 8) | chdr[2];
              if (chdr[3] !== 0x9) throw new Error("continuation");
              fl = chdr[4];
              const cpayload = clen === 0 ? Buffer.alloc(0)
                                          : h2ReadExact(clen);
              frames++;
              block = Buffer.concat([block, cpayload]);
            }
            if (sid === 1) {
              for (const [n, v] of decoder.decode(block)) {
                if (n === ":status")
                  status = /^[+-]?\d+$/.test(v) ? Number(v) : 0;
                else if (n.length === 0 || n[0] !== ":")
                  headers.push([n, v]);
              }
              if ((flags & 0x1) !== 0) done = true;
            }
          } else if (ftype === 0x0) {
            if (sid === 1) {
              let off = 0, pad = 0;
              if ((flags & 0x8) !== 0) {
                if (flen < 1) throw new Error("pad");
                pad = payload[0]; off = 1;
              }
              if (off + pad > flen) throw new Error("pad");
              respChunks.push(payload.subarray(off, flen - pad));
              dataSinceWu += flen;
              if (dataSinceWu >= 32768) {
                const inc = dataSinceWu;
                dataSinceWu = 0;
                const wu = Buffer.alloc(4);
                wu.writeUInt32BE(inc, 0);
                streamWriteAll(id, Buffer.concat(
                  [frame(0x8, 0, 0, wu), frame(0x8, 0, 1, wu)]));
              }
              if ((flags & 0x1) !== 0) done = true;
            }
          } else if (ftype === 0x7) {
            done = true;
          } else if (ftype === 0x3) {
            if (sid === 1) done = true;
          }
        }
        closeConn(id);
        if (status === 0) return -22n;
        const respBody = Buffer.concat(respChunks).toString("latin1");
        const hdrs = headers
          .map(([n, v]) => `${jsonEscape(n)}:${jsonEscape(v)}`).join(",");
        const json = `{"status":${status},"headers":{${hdrs}},`
          + `"body":${jsonEscape(respBody)},`
          + `"bodyLen":${respBody.length},"frames":${frames}}`;
        storeU64(out, BigInt(probeAlloc("http2", json)));
        return 0n;
      } catch {
        closeConn(id);
        return -22n;
      }
    } catch {
      return -22n;
    }
  };
  Object.assign(env, {
    sa_std_http2_client_request: h2ClientRequest(false),
    sa_std_http2_client_request_with_settings: h2ClientRequest(true),
  });
  // ---- quic/http3 surface (unit 10d) ----
  // Node has no QUIC stack, so the wasm host mirrors interp's
  // missing-library path exactly: supported=0, capabilities JSON
  // names the gap, constructors -1 (E_UNSUPPORTED) with out cleared,
  // and every handle op takes the stub's bad-handle code (mostly
  // -22; destroy/close of 0 is 0). Wrapper argument validation
  // (null outs, string bounds, port range) follows lib/interp.ml.
  const QUIC_CONSTANTS =
    "{\"cc\":{\"RENO\":\"reno\",\"CUBIC\":\"cubic\",\"BBR\":\"bbr\"},\"DEFAULT_CIPHERS\":\"TLS_AES_128_GCM_SHA256:TLS_AES_256_GCM_SHA384:TLS_CHACHA20_POLY1305_SHA256:TLS_AES_128_CCM_SHA256\",\"DEFAULT_GROUPS\":\"X25519:P-256:P-384:P-521\",\"ALPN_H3\":\"h3\",\"STREAM_DIRECTION_BIDIRECTIONAL\":0,\"STREAM_DIRECTION_UNIDIRECTIONAL\":1}";
  const HTTP3_CONSTANTS =
    "{\"ALPN_H3\":\"h3\",\"RFC_HTTP3\":9114,\"RFC_QPACK\":9204,\"RFC_HTTP_DATAGRAM\":9297,\"RFC_WEBSOCKETS_OVER_HTTP3\":9220}";
  const quicJson = (text) => (out) => {
    if (out === 0n) return -22n;
    storeU64(out, 0n);
    storeU64(out, BigInt(probeAlloc("quic", text)));
    return 0n;
  };
  const quicStr = (a, i, li, max) => {
    const len = a[li];
    if (len < 0n || len > BigInt(max)) return null;
    if (len === 0n) return "";
    if (a[i] === 0n) return null;
    return memBytes(a[i], len).toString("latin1");
  };
  Object.assign(env, {
    sa_std_quic_supported(out) {
      if (out === 0n) return -22n;
      storeU32(out, 0);
      return 0n;
    },
    sa_std_http3_supported(out) {
      if (out === 0n) return -22n;
      storeU32(out, 0);
      return 0n;
    },
    sa_std_quic_capabilities_json: quicJson(
      "{\"module\":\"quic\",\"supported\":false,\"ngtcp2\":false,"
      + "\"nghttp3\":false,\"gnutls\":false,\"openssl\":false,"
      + "\"alpn\":[\"h3\"],\"protocolMachine\":false,"
      + "\"reason\":\"wasm host has no QUIC stack (node:quic unavailable)\"}"),
    sa_std_quic_constants_json: quicJson(QUIC_CONSTANTS),
    sa_std_http3_constants_json: quicJson(HTTP3_CONSTANTS),
    sa_std_quic_buffer_data(h) {
      const e = probeEntry("quic", h);
      return e ? hostAlloc(e.buf) : 0n;
    },
    sa_std_quic_buffer_len(h) {
      const e = probeEntry("quic", h);
      return BigInt(e ? e.buf.length : 0);
    },
    sa_std_quic_buffer_free(h) {
      if (h === 0n) return 0n;
      if (!probeEntry("quic", h)) return -22n;
      probeBuffers.delete(Number(h));
      return 0n;
    },
    sa_std_quic_endpoint_create(out) {
      if (out === 0n) return -22n;
      storeU64(out, 0n);
      return -1n;
    },
    sa_std_http3_session_create(out) {
      if (out === 0n) return -22n;
      storeU64(out, 0n);
      return -1n;
    },
    sa_std_quic_endpoint_destroy: (h) => (h === 0n ? 0n : -22n),
    sa_std_quic_conn_close: (h) => (h === 0n ? 0n : -22n),
    sa_std_http3_session_destroy: (h) => (h === 0n ? 0n : -22n),
    sa_std_quic_client_connect(...a) {
      if (a[10] === 0n) return -22n;
      storeU64(a[10], 0n);
      const host = quicStr(a, 1, 2, 1048576);
      const sni = quicStr(a, 4, 5, 1048576);
      const ca = quicStr(a, 6, 7, 1048576);
      const alpn = quicStr(a, 8, 9, 1048576);
      if (host === null || sni === null || ca === null || alpn === null)
        return -22n;
      if (host === "" || a[3] <= 0n || a[3] > 65535n) return -22n;
      return -1n;
    },
    sa_std_quic_server_listen(...a) {
      const cert = quicStr(a, 2, 3, 1048576);
      const key = quicStr(a, 4, 5, 1048576);
      if (!cert || !key) return -22n;
      if (a[1] <= 0n || a[1] > 65535n) return -22n;
      return -22n; // bad endpoint handle (stub checks ep first)
    },
    sa_std_quic_server_poll: () => -22n,
    sa_std_quic_conn_poll: () => -22n,
    sa_std_quic_server_accept(ep, out) {
      if (out === 0n) return -22n;
      storeU64(out, 0n);
      return -22n;
    },
    sa_std_quic_conn_handshake_completed(h, out) {
      if (out === 0n) return -22n;
      return -22n;
    },
    sa_std_quic_stream_open(h, out) {
      if (out === 0n) return -22n;
      storeU64(out, BigInt.asUintN(64, -1n));
      return -22n;
    },
    sa_std_quic_stream_write(...a) {
      if (a[5] === 0n) return -22n;
      storeU64(a[5], 0n);
      if (a[3] < 0n || a[3] > 16777216n || a[2] === 0n) return -22n;
      return -22n;
    },
    sa_std_quic_stream_read(...a) { return quicStreamRead(a); },
    sa_std_http3_stream_read(...a) { return quicStreamRead(a); },
    sa_std_http3_session_bind: () => -22n,
    sa_std_http3_submit_request(...a) {
      if (a[9] === 0n) return -22n;
      storeU64(a[9], BigInt.asUintN(64, -1n));
      const m = quicStr(a, 1, 2, 16777216);
      const auth = quicStr(a, 3, 4, 16777216);
      const path = quicStr(a, 5, 6, 16777216);
      const body = quicStr(a, 7, 8, 16777216);
      if (m === null || auth === null || path === null || body === null)
        return -22n;
      if (m === "" || auth === "" || path === "") return -22n;
      return -22n;
    },
    sa_std_http3_server_next_request(h, out) {
      if (out === 0n) return -22n;
      storeU64(out, BigInt.asUintN(64, -1n));
      return -22n;
    },
    sa_std_http3_request_field(...a) {
      if (a[6] === 0n) return -22n;
      if (a[3] < 0n || a[3] > 1048576n
          || (a[3] > 0n && a[2] === 0n)) return -22n;
      if (a[5] < 0n) return -22n;
      return -22n;
    },
    sa_std_http3_submit_response(...a) {
      if (a[4] < 0n || a[4] > 16777216n
          || (a[4] > 0n && a[3] === 0n)) return -22n;
      return -22n;
    },
    sa_std_http3_response_status(h, sid, out) {
      if (out === 0n) return -22n;
      storeU32(out, 0);
      return -22n;
    },
  });
  function quicStreamRead(a) {
    if (a[4] === 0n) return -22n;
    storeU64(a[4], 0n);
    if (a[5] !== 0n) storeU32(a[5], 0);
    if (a[3] < 0n) return -22n;
    return -22n;
  }
  // ---- netx reactor surface (unit 10e; interp sa_netx_*) ----
  const netx = { init: false, capacity: 0, reactors: 0, listener: null,
                 listened: false, slots: new Map(), queue: [], nextSlot: 1 };
  const netxClassify = (slot, data) => {
    const lower = data.toString("latin1").toLowerCase();
    const isHttp = ["GET ", "POST ", "PUT ", "DELETE ", "HEAD ",
                    "OPTIONS ", "PATCH "]
      .some((m) => data.subarray(0, m.length).toString("latin1") === m);
    if (slot.proto === 2) {
      if (data.length >= 2) {
        const b1 = data[1];
        const masked = (b1 & 0x80) !== 0;
        const len0 = b1 & 0x7f;
        let plen, hdr;
        if (len0 < 126) { plen = len0; hdr = 2; }
        else if (len0 === 126 && data.length >= 4) {
          plen = (data[2] << 8) | data[3]; hdr = 4;
        } else if (data.length >= 10) {
          const raw = data.readBigUInt64BE(2);
          if (raw > 16777216n) { plen = -1; hdr = 10; }
          else { plen = Number(raw); hdr = 10; }
        } else { plen = 0; hdr = data.length; }
        if (masked) hdr += 4;
        if (plen < 0)
          return { proto: 2, op: 4, flags: masked ? 8 : 0,
                   payload: Buffer.alloc(0), rest: Buffer.alloc(0) };
        const avail = Math.max(0, Math.min(plen, data.length - hdr));
        const payload = Buffer.from(data.subarray(hdr, hdr + avail));
        if (masked)
          for (let i = 0; i < avail; i++)
            payload[i] ^= data[hdr - 4 + (i % 4)];
        const rest = hdr + plen < data.length
          ? data.subarray(hdr + plen) : Buffer.alloc(0);
        return { proto: 2, op: 4, flags: masked ? 8 : 0, payload, rest };
      }
      return { proto: 2, op: 4, flags: 0, payload: data,
               rest: Buffer.alloc(0) };
    }
    if (isHttp) {
      const upgrade = lower.includes("upgrade: websocket")
        || lower.includes("upgrade:websocket");
      if (upgrade) {
        slot.proto = 2;
        return { proto: 2, op: 3, flags: 2, payload: data,
                 rest: Buffer.alloc(0) };
      }
      return { proto: 1, op: 2, flags: 0, payload: data,
               rest: Buffer.alloc(0) };
    }
    slot.proto = 3;
    return { proto: 3, op: 5, flags: 0, payload: data,
             rest: Buffer.alloc(0) };
  };
  Object.assign(env, {
    sa_netx_init(cap, reactors) {
      const r = Number(reactors);
      if (cap === 0n || r === 0 || netx.init || cap > 4294967295n || cap < 0n)
        return 1n;
      netx.init = true;
      netx.capacity = Number(cap);
      netx.reactors = r;
      netx.listener = null;
      netx.listened = false;
      netx.slots.clear();
      netx.queue = [];
      netx.nextSlot = 1;
      return 0n;
    },
    sa_netx_listen(hostPtr, hostLen, port) {
      if (!netx.init) return 2n;
      if (netx.listened) return 1n;
      const hlen = Number(hostLen);
      const p = Number(port) & 0xffff;
      if (hlen < 0 || (hlen > 0 && hostPtr === 0n)) return 1n;
      const host = hlen === 0 ? "0.0.0.0" : memStr(hostPtr, hostLen);
      if (host.includes("\0")) return 1n;
      const r = rpc({ op: "listen", host, port: p }, 10000);
      if (r.error) return 7n;
      netx.listener = r.id;
      netx.listened = true;
      return 0n;
    },
    sa_netx_recv_ticket(reactor, out) {
      const r = Number(reactor);
      if (out === 0n) return 1n;
      if (!netx.init || r < 0 || r >= netx.reactors) return 2n;
      const deadline = Date.now() + BLOCK_CAP_MS;
      for (;;) {
        if (netx.queue.length) {
          const t = netx.queue.shift();
          const payload = t.payload.subarray(0, 4096);
          const struct = Buffer.alloc(24);
          struct.writeUInt32LE(t.slot, 0);
          struct.writeUInt16LE(t.op, 4);
          struct[6] = t.proto;
          struct[7] = t.flags;
          struct.writeBigUInt64LE(hostAlloc(payload), 8);
          struct.writeUInt32LE(payload.length, 16);
          struct.writeUInt32LE(0, 20);
          H.writeMem(out, struct);
          return 0n;
        }
        if (!netx.init) return 3n;
        if (netx.listener === null && netx.slots.size === 0) return 3n;
        if (Date.now() > deadline)
          throw new Error("wasm_run netx recv_ticket timed out");
        let progressed = false;
        if (netx.listener !== null) {
          const a = rpc({ op: "accept", id: netx.listener }, 20);
          if (!a.error && !a.timeout) {
            progressed = true;
            if (netx.slots.size >= netx.capacity) {
              rpc({ op: "close", id: a.id }, 5000);
            } else {
              const slot = netx.nextSlot++;
              netx.slots.set(slot,
                { id: a.id, proto: 1, buf: Buffer.alloc(0) });
              netx.queue.push({ slot, op: 1, proto: 1, flags: 0,
                                payload: Buffer.alloc(0) });
            }
          }
        }
        for (const [slot, s] of [...netx.slots]) {
          const resp = rpc({ op: "read", id: s.id, max: 4096 }, 5);
          if (resp.error) continue;
          const data = Buffer.from(resp.data, "base64");
          if (data.length === 0 && resp.eof) {
            progressed = true;
            netx.slots.delete(slot);
            rpc({ op: "close", id: s.id }, 5000);
            netx.queue.push({ slot, op: 6, proto: s.proto, flags: 4,
                              payload: Buffer.alloc(0) });
          } else if (data.length > 0) {
            progressed = true;
            const all = Buffer.concat([s.buf, data]);
            const c = netxClassify(s, all);
            s.buf = Buffer.from(c.rest);
            netx.queue.push({ slot, op: c.op, proto: c.proto,
                              flags: c.flags, payload: c.payload });
          }
        }
        if (!progressed) sleepMs(5);
      }
    },
    sa_netx_push_outbound(reactor, slot, msgPtr, msgLen) {
      return netxSend(reactor, [Number(slot)], msgPtr, msgLen);
    },
    sa_netx_broadcast(reactor, idsPtr, count, msgPtr, msgLen) {
      const n = Number(count);
      let ids = [];
      if (n > 0) {
        const raw = memBytes(idsPtr, BigInt(n * 4));
        ids = Array.from({ length: n }, (_, i) => raw.readUInt32LE(i * 4));
      }
      return netxSend(reactor, ids, msgPtr, msgLen);
    },
    sa_netx_close_slot(slot) {
      if (!netx.init) return 2n;
      const s = netx.slots.get(Number(slot));
      if (!s) return 2n;
      netx.slots.delete(Number(slot));
      rpc({ op: "close", id: s.id }, 5000);
      return 0n;
    },
    sa_netx_shutdown() {
      if (!netx.init) return 0n;
      if (netx.listener !== null)
        rpc({ op: "close", id: netx.listener }, 5000);
      for (const s of netx.slots.values())
        rpc({ op: "close", id: s.id }, 5000);
      netx.slots.clear();
      netx.queue = [];
      netx.listener = null;
      netx.listened = false;
      netx.init = false;
      return 0n;
    },
  });
  function netxSend(reactor, slots, msgPtr, msgLen) {
    const r = Number(reactor);
    if (!netx.init || r < 0 || r >= netx.reactors) return 2n;
    const mlen = Number(msgLen);
    if (mlen < 0 || (mlen > 0 && msgPtr === 0n)) return 1n;
    const data = mlen === 0 ? Buffer.alloc(0) : memBytes(msgPtr, msgLen);
    let bad = false;
    for (const slot of slots) {
      const s = netx.slots.get(slot);
      if (!s) { bad = true; continue; }
      try { streamWriteAll(s.id, data); } catch { bad = true; }
    }
    return bad ? 2n : 0n;
  }
  return env;
}
