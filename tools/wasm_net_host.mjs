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
import { createHash, createHmac, pbkdf2Sync, randomBytes, X509Certificate } from "node:crypto";
import { existsSync, readSync } from "node:fs";
import { hostname, networkInterfaces } from "node:os";
import { createSecureContext } from "node:tls";
import { isatty } from "node:tty";
import { CHUNK, BLOCK_CAP_MS, rpc } from "./wasm_net_bridge.mjs";


// interp fs_err_code mapping (node errno string -> status);
// unit 81d: also notes raw errno for the last-errno reader
const fsErrCodeRaw = (code) =>
  code === "ENOENT" ? 3 : code === "EACCES" || code === "EPERM" ? 4
  : code === "EINVAL" || code === "EFAULT" ? 1
  : code === "EBADF" ? 2 : code === "ENOMEM" ? 5 : 6;

// Unit 100c startup: family sections are top-level chunk
// functions behind a lazy proxy (same pattern as pure, unit
// 100b); first net call compiles only its family instead of the
// whole makeNetEnv body (~11ms measured, unit 100a). Shared
// helpers/state pass through S (deps build first); env is the
// proxy itself, so env.sa_* self-calls build their chunk on
// demand. Chunk key sets are disjoint; a stale name index only
// loses speed (unknown names / enumeration build all chunks).
function netChunk0(H, S, env, builtEnv) {
  const { memBytes, memStr, hostAlloc, storeU64, storeU32, loadU64, allocHandle, callEntry, sleepMs, probeAlloc, probeEntry, probeDelete, packSettings, fsFiles, FS, noteErrno } = H;
  const fsErrCode = (code) => {
    noteErrno?.({ code });
    return fsErrCodeRaw(code);
  };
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

  Object.assign(S, { asyncOps, clients, closeConn, fsErrCode, headerList, httpDo, httpDoOnce, intern, lookupHeader, newReq, profileOk, proxyOk, readBody, readExact, readMore, readUntilHeaders, readerOf, readersH, reason, reqs, resps, sendReq, servers, sreqs, sresps, sseH, storePtrLen, streamWriteAll, wsH });
}
function netChunk1(H, S, env, builtEnv) {
  const { memBytes, memStr, hostAlloc, storeU64, storeU32, loadU64, allocHandle, callEntry, sleepMs, probeAlloc, probeEntry, probeDelete, packSettings, fsFiles, FS, noteErrno } = H;
  const { asyncOps, clients, closeConn, headerList, httpDo, httpDoOnce, intern, lookupHeader, newReq, profileOk, proxyOk, readBody, readExact, readUntilHeaders, readerOf, readersH, reason, reqs, resps, sendReq, servers, sreqs, sresps, sseH, storePtrLen, streamWriteAll, tlsGlobalCaFiles, tlsReadFile, wsH } = S;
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
  const wsConnect = (url, headers, unixPath, tlsReq = null) => {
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
      : rpc({ op: "connect", host, port, tls: tlsScheme, servername: host,
              ...(tlsScheme && tlsReq ? tlsReq : {}) });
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
  const wsClientSend = (h, opcode, ptr, len) => {
    const ws = wsH.get(Number(h));
    if (!ws || ws.server) return -22n;
    const n = Number(len);
    if (n < 0 || (n > 0 && ptr === 0n)) return -22n;
    if (opcode === 9 && n > 125) return -22n;
    try {
      wsWriteFrame(ws.id, opcode,
                   n === 0 ? Buffer.alloc(0) : memBytes(ptr, len), true);
      return 0n;
    } catch { return -5n; }
  };
  const wsDeliver = (op, data, outOp, outPtr, outLen) => {
    const dv = H.dataView();
    dv.setUint8(Number(outOp), op);
    if (data.length === 0) { storeU64(outPtr, 0n); storeU64(outLen, 0n); }
    else storePtrLen(outPtr, outLen, data);
    return 0n;
  };

  Object.assign(builtEnv, {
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

    // ---- std ws client (unit 45b; interp sa_std_ws_client_*) ----
    // Codes mirror interp: -22 invalid/bad handle, -5 I/O. recv
    // delivers opcode + probe buffer (fam ws_client, read back via
    // the pure buffer_* surface); ping auto-pongs, close frame
    // returns opcode 8 with an empty buffer, handle stays open.
    sa_std_ws_client_connect(urlPtr, urlLen, out) {
      if (out === 0n) return -22n;
      storeU64(out, 0n);
      if (Number(urlLen) <= 0 || urlPtr === 0n) return -22n;
      const url = memStr(urlPtr, urlLen);
      if (!url.startsWith("ws://") && !url.startsWith("wss://"))
        return -22n;
      let tlsReq = null;
      if (url.startsWith("wss://")) {
        const caPems = [];
        for (const path of tlsGlobalCaFiles) {
          const pem = tlsReadFile(path);
          if (pem === null) return -5n;
          caPems.push(pem);
        }
        tlsReq = { verifyTls: true, caPems };
      }
      try {
        storeU64(out, BigInt(wsConnect(url, [], null, tlsReq)));
        return 0n;
      } catch { return -5n; }
    },
    sa_std_ws_client_add_ca_file(ptr, len) {
      if (Number(len) <= 0 || ptr === 0n) return -22n;
      const path = memStr(ptr, len);
      if (!existsSync(path)) return -22n;
      tlsGlobalCaFiles.push(path);
      return 0n;
    },
    sa_std_ws_client_send_text(h, ptr, len) {
      return wsClientSend(h, 1, ptr, len);
    },
    sa_std_ws_client_send_binary(h, ptr, len) {
      return wsClientSend(h, 2, ptr, len);
    },
    sa_std_ws_client_ping(h, ptr, len) {
      return wsClientSend(h, 9, ptr, len);
    },
    sa_std_ws_client_recv(h, outOp, outBuf) {
      if (outOp === 0n || outBuf === 0n) return -22n;
      storeU32(outOp, 0);
      storeU64(outBuf, 0n);
      const ws = wsH.get(Number(h));
      if (!ws || ws.server) return -22n;
      try {
        let fragOpcode = 0;
        let frag = Buffer.alloc(0);
        while (true) {
          const hdr = readExact(ws.id, 2);
          const b0 = hdr[0], b1 = hdr[1];
          if (b0 & 0x70) throw new Error("rsv bits");
          if (b1 & 0x80) throw new Error("masked server frame");
          const fin = !!(b0 & 0x80);
          const opcode = b0 & 0x0f;
          let plen = b1 & 0x7f;
          if (plen === 126) plen = readExact(ws.id, 2).readUInt16BE(0);
          else if (plen === 127) {
            const raw = readExact(ws.id, 8).readBigUInt64BE(0);
            if (raw > 16777216n) throw new Error("too large");
            plen = Number(raw);
          }
          if (opcode >= 8 && (!fin || plen > 125))
            throw new Error("control frame");
          const payload = plen === 0 ? Buffer.alloc(0)
            : Buffer.from(readExact(ws.id, plen));
          if (opcode === 9) {
            wsWriteFrame(ws.id, 10, payload, true);
            continue;
          }
          if (opcode === 10) continue;
          if (opcode === 8) {
            storeU32(outOp, 8);
            storeU64(outBuf,
              BigInt(probeAlloc("ws_client", Buffer.alloc(0))));
            return 0n;
          }
          if (opcode === 1 || opcode === 2) {
            if (fragOpcode !== 0) throw new Error("fragment interleave");
            if (fin) {
              storeU32(outOp, opcode);
              storeU64(outBuf, BigInt(probeAlloc("ws_client", payload)));
              return 0n;
            }
            fragOpcode = opcode; frag = payload;
          } else if (opcode === 0) {
            if (fragOpcode === 0) throw new Error("stray continuation");
            frag = Buffer.concat([frag, payload]);
            if (fin) {
              storeU32(outOp, fragOpcode);
              storeU64(outBuf, BigInt(probeAlloc("ws_client", frag)));
              return 0n;
            }
          } else throw new Error("bad opcode");
        }
      } catch { return -5n; }
    },
    sa_std_ws_client_close(h, code, rPtr, rLen) {
      const ws = wsH.get(Number(h));
      if (!ws || ws.server) return -22n;
      try {
        const reason = Number(rLen) <= 0 ? Buffer.alloc(0)
          : memBytes(rPtr, rLen);
        const payload = Buffer.alloc(2 + reason.length);
        payload.writeUInt16BE(Number(code) & 0xffff, 0);
        reason.copy(payload, 2);
        if (payload.length <= 125)
          wsWriteFrame(ws.id, 8, payload, true);
      } catch { /* interp swallows send errors, still closes */ }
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
  });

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

}
function netChunk2(H, S, env, builtEnv) {
  const { memBytes, memStr, hostAlloc, storeU64, storeU32, loadU64, allocHandle, callEntry, sleepMs, probeAlloc, probeEntry, probeDelete, packSettings, fsFiles, FS, noteErrno } = H;
  const { httpDo, storePtrLen } = S;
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

}
function netChunk3(H, S, env, builtEnv) {
  const { memBytes, memStr, hostAlloc, storeU64, storeU32, loadU64, allocHandle, callEntry, sleepMs, probeAlloc, probeEntry, probeDelete, packSettings, fsFiles, FS, noteErrno } = H;
  const { closeConn, fsErrCode, intern, readExact, readMore, readerOf, streamWriteAll } = S;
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
  Object.assign(builtEnv, {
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
  // unit 57: std_last_error state is core-owned (shared with ext)
  const finishStd = H.finishStd;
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
  Object.assign(builtEnv, {
    sa_std_last_error: () => H.getStdLastError(),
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
  function streamOpt(sh, key, v) {
    const s = streams.get(Number(sh));
    if (!s) return 2n;
    s.opts[key] = v;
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
  function udpOpt(sh, key, v) {
    const u = udps.get(Number(sh));
    if (!u) return 2n;
    u.opts[key] = v;
    return 0n;
  }
  Object.assign(S, { addrs, allocAddr, closeEntry, listeners, optGet, optSet, resolveHost, sockoptBytes, storeOut, storeOut32, streamOpt, streams, udpOpt, udpRecv, udps, unixAddrs });
}
function netChunk4(H, S, env, builtEnv) {
  const { memBytes, memStr, hostAlloc, storeU64, storeU32, loadU64, allocHandle, callEntry, sleepMs, probeAlloc, probeEntry, probeDelete, packSettings, fsFiles, FS, noteErrno } = H;
  const { addrs, allocAddr, fsErrCode, listeners, optGet, optSet, readMore, readerOf, resolveHost, sockoptBytes, storeOut, storeOut32, streamOpt, streamWriteAll, streams, udpOpt, udpRecv, udps, unixAddrs } = S;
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
  Object.assign(builtEnv, {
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
  // ---- term_epoll family (unit 62c; interp sa_term_epoll_*) ----
  // Deliberately not in NET_NAME: fs/std-only epoll programs
  // avoid the eager bridge spawn; first call reaches here via
  // the env proxy fallback load.
  // Registry keyed by target handle value; wait is select(2)
  // over resolved fds (events bit1 read, bit4 write, other bits
  // stored but never ready). Target resolution mirrors interp
  // term_fd_of_handle: 1/2/3 std, fs files, net streams /
  // listeners / udps (raw-fd entries have no real socket in the
  // host and stay unresolved, as in poll_wait; proc pipe handles
  // likewise). Ready order is insertion order (interp Hashtbl
  // fold order is unspecified). Negative timeout blocks in
  // interp; host caps at BLOCK_CAP_MS. A registered fd closed
  // before wait makes interp select fail -> 0 ready, status 0;
  // mirrored. Local fd readiness: regular file/dir/char device
  // always ready both ways (select semantics); stdout/stderr
  // write-ready; stdin read-ready only for regular/char device
  // or buffered pipe data (approximation, disclosed).
  const epolls = new Map(); // h -> Map(targetBigInt -> {ev,data,kind,id,fd})
  const epollResolve = (target) => {
    const h = Number(BigInt.asIntN(63, target));
    // interp handles start at 100000, so 1/2/3 never collide
    // with fs/net handles there; host handles start at 1, so
    // table lookup precedes the std fallback (observable-equal).
    const f = fsFiles.get(h);
    if (f && !f.proc && f.fd !== undefined)
      return { kind: "fs", fd: f.fd, handle: h };
    const s = streams.get(h);
    if (s && s.rawFd === undefined && s.kind !== "unix-dgram")
      return { kind: "conn", id: s.id, handle: h };
    const l = listeners.get(h);
    if (l && l.rawFd === undefined)
      return { kind: "server", id: l.id, handle: h };
    const u = udps.get(h);
    if (u && u.rawFd === undefined && u.kind !== "unix-dgram")
      return { kind: "udp", id: u.id, handle: h };
    if (u && u.kind === "unix-dgram")
      return { kind: "udgram", id: u.id, handle: h };
    if (h === 1 || h === 2 || h === 3)
      return { kind: "std", fd: h - 1 };
    return null;
  };
  const epollLocalReady = (ent) => {
    // returns got mask (1/4) or -1 when the fd is gone
    try {
      const st = FS().fstatSync(ent.fd);
      let got = 0;
      if (ent.kind === "std" && ent.fd !== 0) {
        if (ent.ev & 4) got |= 4;
        return got;
      }
      if (ent.kind === "std" && ent.fd === 0 && st.isFIFO()) {
        if ((ent.ev & 1) && (process.stdin.readableLength > 0 ||
                             process.stdin.readableEnded)) got |= 1;
        return got;
      }
      if (st.isFile() || st.isDirectory() || st.isCharacterDevice()) {
        if (ent.ev & 1) got |= 1;
        if (ent.ev & 4) got |= 4;
        return got;
      }
      if (st.isFIFO()) {
        if (ent.ev & 4) got |= 4;
        return got;
      }
      return got;
    } catch { return -1; }
  };
  Object.assign(builtEnv, {
    sa_term_epoll_create(flags, out) {
      if (BigInt(out) === 0n) return 1n;
      storeU64(out, 0n);
      const fl = Number(BigInt.asIntN(63, BigInt(flags)));
      if ((fl & ~524288) !== 0) return 1n;
      const h = allocHandle();
      epolls.set(h, new Map());
      storeU64(out, BigInt(h));
      return 0n;
    },
    sa_term_epoll_ctl(ep, op, target, events, data) {
      const o = Number(BigInt.asIntN(63, BigInt(op)));
      const ev = Number(BigInt.asIntN(63, BigInt(events)));
      if (o < 1 || o > 3) return 1n;
      if (o !== 2 && ev === 0) return 1n;
      const tbl = epolls.get(Number(BigInt.asIntN(63, BigInt(ep))));
      if (!tbl) return 2n;
      const res = epollResolve(BigInt(target));
      if (!res) return 2n;
      const key = BigInt(target);
      if (o === 1) {
        if (tbl.has(key)) return 11n;
        tbl.set(key, { ...res, ev, data: BigInt(data) });
        return 0n;
      }
      if (!tbl.has(key)) return 3n;
      if (o === 3) tbl.set(key, { ...res, ev, data: BigInt(data) });
      else tbl.delete(key);
      return 0n;
    },
    sa_term_epoll_wait(ep, eventsBuf, maxEvents, timeoutMs, outCount) {
      if (BigInt(eventsBuf) === 0n || BigInt(outCount) === 0n)
        return 1n;
      storeU64(outCount, 0n);
      const max = Number(BigInt.asIntN(63, BigInt(maxEvents)));
      if (max <= 0) return 1n;
      const tbl = epolls.get(Number(BigInt.asIntN(63, BigInt(ep))));
      if (!tbl) return 2n;
      const tms = Number(BigInt.asIntN(63, BigInt(timeoutMs)));
      const wait = tms < 0 ? BLOCK_CAP_MS
                            : Math.min(tms, BLOCK_CAP_MS);
      const deadline = Date.now() + wait;
      const entries = [...tbl.values()];
      let ready = [];
      for (;;) {
        ready = [];
        let gone = false;
        const netItems = [];
        const netIdx = [];
        entries.forEach((ent, i) => {
          if (ent.kind === "std" || ent.kind === "fs") {
            if (ent.kind === "fs" && !fsFiles.has(ent.handle))
              gone = true;
            const got = gone ? 0 : epollLocalReady(ent);
            if (got < 0) gone = true;
            else if (got !== 0) ready.push([i, got]);
          } else if (ent.kind === "udgram") {
            netIdx.push(i);
            netItems.push({ kind: "udgram", id: ent.id,
                            interests: (ent.ev & 1 ? 1 : 0) |
                                       (ent.ev & 4 ? 2 : 0) });
          } else {
            netIdx.push(i);
            netItems.push({ kind: ent.kind, id: ent.id,
                            interests: (ent.ev & 1 ? 1 : 0) |
                                       (ent.ev & 4 ? 2 : 0) });
          }
        });
        if (gone) { ready = []; break; }
        if (netItems.length) {
          const remain = Math.max(0, deadline - Date.now());
          const tcp = netItems.filter((it) => it.kind !== "udgram");
          const dg = netItems.filter((it) => it.kind === "udgram");
          const evs = netItems.map(() => 0);
          let bad = false;
          if (tcp.length) {
            const r = rpc({ op: "poll_multi", items: tcp },
                          ready.length ? 0 : remain);
            if (r.error) bad = true;
            else {
              let j = 0;
              netItems.forEach((it, k) => {
                if (it.kind !== "udgram") evs[k] = r.events[j++];
              });
            }
          }
          if (!bad && dg.length) {
            const r = rpc({ op: "udgram_poll", items: dg },
                          tcp.length || ready.length ? 0 : remain);
            if (r.error) bad = true;
            else {
              let j = 0;
              netItems.forEach((it, k) => {
                if (it.kind === "udgram") evs[k] = r.events[j++];
              });
            }
          }
          if (bad) { ready = []; break; }
          evs.forEach((mask, k) => {
            const got = (mask & 1 ? 1 : 0) | (mask & 2 ? 4 : 0);
            if (got !== 0) ready.push([netIdx[k], got]);
          });
          ready.sort((a, b) => a[0] - b[0]);
        }
        if (ready.length || Date.now() >= deadline) break;
        if (!netItems.length)
          sleepMs(Math.min(10, Math.max(0, deadline - Date.now())));
      }
      const out = ready.slice(0, max);
      out.forEach(([i, got], k) => {
        const base = Number(eventsBuf) + 16 * k;
        H.dataView().setUint32(base, got, true);
        H.dataView().setUint32(base + 4, 0, true);
        H.dataView().setBigUint64(base + 8,
          BigInt.asUintN(64, entries[i].data), true);
      });
      storeU64(outCount, BigInt(out.length));
      return 0n;
    },
    sa_term_epoll_close(ep) {
      return epolls.delete(Number(BigInt.asIntN(63, BigInt(ep))))
        ? 0n : 2n;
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
  Object.assign(builtEnv, {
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
    // unit 39: real send_file over the shared fs handle registry;
    // interp order: outSent null -> 1, zero outs, bad stream/file
    // -> 2, else stream count bytes from offset (file position
    // restored), sent/nextOffset written on every finish.
    sa_std_net_tcp_stream_send_file(stream, file, offset, count,
                                    outSent, outNextOffset) {
      if (outSent === 0n) return 1n;
      storeU64(outSent, 0n);
      if (outNextOffset !== 0n) storeU64(outNextOffset, BigInt(offset));
      const s = streams.get(Number(stream));
      const f = fsFiles?.get(Number(file));
      if (!s || s.rawFd !== undefined || !f) return 2n;
      let sent = 0n;
      const finish = (code) => {
        storeU64(outSent, sent);
        if (outNextOffset !== 0n)
          storeU64(outNextOffset, BigInt(offset) + sent);
        return code;
      };
      try {
        while (sent < BigInt(count)) {
          const want = Number(BigInt(count) - sent > 8192n
            ? 8192n : BigInt(count) - sent);
          const buf = Buffer.alloc(want);
          const n = FS().readSync(f.fd, buf, 0, want,
                                  Number(BigInt(offset) + sent));
          if (n === 0) break;
          streamWriteAll(s.id, buf.subarray(0, n));
          sent += BigInt(n);
        }
        return finish(0n);
      } catch { return finish(6n); }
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
  Object.assign(builtEnv, {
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
  Object.assign(builtEnv, {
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
  // streamOpt moved to netChunk3 (unit 100c)

  // udpOpt moved to netChunk3 (unit 100c)

  // udpRecv moved to netChunk3 (unit 100c)

}
function netChunk5(H, S, env, builtEnv) {
  const { memBytes, memStr, hostAlloc, storeU64, storeU32, loadU64, allocHandle, callEntry, sleepMs, probeAlloc, probeEntry, probeDelete, packSettings, fsFiles, FS, noteErrno } = H;
  const { closeConn, readMore, readerOf, streamWriteAll } = S;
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
  Object.assign(builtEnv, {
    sa_std_http2_client_request: h2ClientRequest(false),
    sa_std_http2_client_request_with_settings: h2ClientRequest(true),
  });
  Object.assign(builtEnv, {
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

}
function netChunk6(H, S, env, builtEnv) {
  const { memBytes, memStr, hostAlloc, storeU64, storeU32, loadU64, allocHandle, callEntry, sleepMs, probeAlloc, probeEntry, probeDelete, packSettings, fsFiles, FS, noteErrno } = H;
  const { closeEntry, listeners, streams, tlsGlobalCaFiles, tlsReadFile, udps } = S;
  // ---- unit 42: sa_std_tls family (client/server/shaped) ----
  // Semantics mirror interp tls dispatch: status 0 / -1 unsupported
  // / -5 io / -22 invalid / -100 verify; out slots zeroed first
  // where interp does; handles behind allocHandle; JSON documents
  // behind family-tagged probe buffers. Real TLS is node tls in
  // the bridge worker (OpenSSL: TLS 1.2+1.3, where interp client
  // and server are 1.3-only -- disclosed in RESULT-WASM-UNIT42).
  const tlsHash = createHash;
  const TLS_VERIFY_CODES = new Set(["TLS_VERIFY",
    "DEPTH_ZERO_SELF_SIGNED_CERT", "SELF_SIGNED_CERT_IN_CHAIN",
    "UNABLE_TO_VERIFY_LEAF_SIGNATURE", "UNABLE_TO_GET_ISSUER_CERT",
    "UNABLE_TO_GET_ISSUER_CERT_LOCALLY", "CERT_HAS_EXPIRED",
    "CERT_NOT_YET_VALID", "ERR_TLS_CERT_ALTNAME_INVALID",
    "CERT_UNTRUSTED", "INVALID_CA", "CERT_REJECTED",
    "CERT_REVOKED", "CERT_SIGNATURE_FAILURE", "CRL_SIGNATURE_FAILURE",
    "UNABLE_TO_DECRYPT_CERT_SIGNATURE", "UNABLE_TO_DECODE_ISSUER_PUBLIC_KEY",
    "PATH_LENGTH_EXCEEDED", "HOSTNAME_MISMATCH"]);
  const tlsErrCode = (code) => TLS_VERIFY_CODES.has(code) ? -100n : -5n;
  // tlsReadFile moved to makeNetEnv prelude (unit 100c)
  const pemCertCount = (pem) =>
    (pem.match(/-----BEGIN CERTIFICATE-----/g) || []).length;
  // interp tls_pem_validate: at least one CERTIFICATE block with
  // strict base64 body (whitespace ignored)
  const pemValidate = (pem) => {
    let found = false;
    const re = /-----BEGIN CERTIFICATE-----([\s\S]*?)-----END CERTIFICATE-----/g;
    let m;
    while ((m = re.exec(pem)) !== null) {
      const body = m[1].replace(/\s+/g, "");
      if (!/^[A-Za-z0-9+/]+={0,2}$/.test(body) || body.length % 4 !== 0)
        return false;
      found = true;
    }
    return found;
  };
  const jsonEsc = (s) => s.replace(/\\/g, "\\\\").replace(/"/g, '\\"')
    .replace(/[\x00-\x1f]/g, (c) =>
      "\\u" + c.charCodeAt(0).toString(16).padStart(4, "0"));
  const renderName = (name) => name.split("\n").filter(Boolean)
    .map((line) => {
      const i = line.indexOf("=");
      return i < 0 ? line : line.slice(0, i) + " = " + line.slice(i + 1);
    }).join(", ");
  const peerChainJson = (dersB64) => {
    const certs = dersB64.map((b64) => {
      const der = Buffer.from(b64, "base64");
      const fp = tlsHash("sha256").update(der).digest("hex")
        .toUpperCase().match(/../g).join(":");
      let c;
      try { c = new X509Certificate(der); } catch {
        return `{"subject":"","issuer":"","sha256_fingerprint":"${fp}",` +
               `"fields_parsed":false}`;
      }
      const cn = (c.subject.split("\n")
        .find((l) => l.startsWith("CN=")) || "CN=").slice(3);
      const sanDns = [], sanIp = [];
      for (const part of (c.subjectAltName || "").split(", ")) {
        if (part.startsWith("DNS:")) sanDns.push(part.slice(4));
        else if (part.startsWith("IP Address:")) sanIp.push(part.slice(11));
      }
      const q = (arr) => arr.map((s) => `"${jsonEsc(s)}"`).join(",");
      return `{"subject":"${jsonEsc(renderName(c.subject))}",` +
        `"issuer":"${jsonEsc(renderName(c.issuer))}",` +
        `"sha256_fingerprint":"${fp}",` +
        `"common_name":"${jsonEsc(cn)}",` +
        `"san_dns":[${q(sanDns)}],"san_ip":[${q(sanIp)}],` +
        `"not_before":${Math.floor(Date.parse(c.validFrom) / 1000)},` +
        `"not_after":${Math.floor(Date.parse(c.validTo) / 1000)},` +
        `"serial_hex":"${c.serialNumber}"}`;
    });
    return `{"certificates":[${certs.join(",")}]}`;
  };
  const negotiatedJson = (s, shaped) => shaped
    ? `{"version":"${s.protocol || "TLSv1.3"}","cipher":"${s.cipher}",` +
      `"alpn":"${jsonEsc(s.alpn || "")}","session_reused":false}`
    : `{"version":"${s.protocol || "TLSv1.3"}","cipher":"${s.cipher}",` +
      `"alpn":"${jsonEsc(s.alpn || "")}"}`;
  // unit 58: buffer trio registered under literal names (was
  // dynamically keyed since unit 42, invisible to the gap audit);
  // semantics mirror interp probe_buffers dispatch: family must
  // match, absent/negative handle data 0 / len 0 / free -22,
  // free(0) is 0.
  const tlsBufferData = (fam) => (h) => {
    const e = probeEntry("tls_" + fam, h);
    return e ? hostAlloc(e.buf) : 0n;
  };
  const tlsBufferLen = (fam) => (h) => {
    const e = probeEntry("tls_" + fam, h);
    return BigInt(e ? e.buf.length : 0);
  };
  const tlsBufferFree = (fam) => (h) => {
    if (h === 0n) return 0n;
    return probeEntry("tls_" + fam, h) && probeDelete(h) ? 0n : -22n;
  };
  const tlsSupported = (out) => {
    if (out === 0n) return -22n;
    storeU32(out, 1);
    return 0n;
  };
  const tlsStatusJson = (fam, text) => (out) => {
    if (out === 0n) return -22n;
    storeU64(out, 0n);
    storeU64(out, BigInt(probeAlloc("tls_" + fam, text)));
    return 0n;
  };

  // client config objects + global CA files (interp tls_cfgs /
  // tls_global_ca_files)
  const rawFds = new Map(); // into_raw handle -> stream entry
  const rawFiles = new Map(); // into_raw handle -> fs file entry
  const tlsCfgs = new Map();
  // tlsGlobalCaFiles lives in prelude S (unit 100c)
  const tlsConns = new Map(); // h -> {id, dead, protocol, cipher, alpn, certs, hello}
  // interp tls_effective_cfg: returns {req} or {code}
  const tlsClientReq = (host, cfg) => {
    const serverName = cfg?.serverName ?? host;
    const caFiles = cfg?.caFiles ?? [];
    const caPem = cfg?.caPem ?? [];
    const insecure = cfg?.insecure ?? false;
    const verifySs = cfg?.verifySs ?? false;
    if (verifySs && (insecure || caFiles.length || caPem.length))
      return { code: -22n };
    const caPems = [];
    if (!insecure && !verifySs) {
      for (const path of [...tlsGlobalCaFiles, ...caFiles]) {
        const pem = tlsReadFile(path);
        if (pem === null) return { code: -5n };
        caPems.push(pem);
      }
      caPems.push(...caPem);
    }
    return { req: { servername: serverName, verifyHost: serverName,
                    caPems, useSystemRoots: true,
                    insecure, verifySelfSigned: verifySs } };
  };
  const tlsDial = (op, host, port, connId, cfgReq, out) => {
    const r = rpc({ op, host, port, id: connId, ...cfgReq }, 15000);
    if (r.error) return tlsErrCode(r.error);
    const h = allocHandle();
    tlsConns.set(h, { id: r.id, dead: false, protocol: r.protocol,
                      cipher: r.cipher, alpn: r.alpn, certs: r.certs,
                      hello: null });
    storeU64(out, BigInt(h));
    return 0n;
  };
  const tlsClientConnect = (kind) => (...a) => {
    // connect: host,len,port,out; connect_config: host,len,port,cfg,out
    // start_tls: fd,host,len,cfg,out
    const out = kind === "connect" ? a[3] : a[4];
    if (out === 0n) return -22n;
    storeU64(out, 0n);
    const hostIdx = kind === "start" ? 1 : 0;
    const hostLen = Number(a[hostIdx + 1]);
    if (hostLen <= 0 || a[hostIdx] === 0n) return -22n;
    const host = memStr(a[hostIdx], a[hostIdx + 1]);
    const cfgH = kind === "connect" ? 0 : Number(a[3]);
    let cfg = null;
    if (cfgH !== 0) {
      cfg = tlsCfgs.get(cfgH);
      if (!cfg) return -22n;
    }
    const eff = tlsClientReq(host, cfg);
    if (eff.code !== undefined) return eff.code;
    if (kind === "start") {
      const raw = Number(a[0]);
      if (raw < 0) return -22n;
      const s = rawFds.get(raw) ?? streams.get(raw);
      if (!s || s.id === undefined) return -22n;
      rawFds.delete(raw);
      streams.delete(raw);
      return tlsDial("tls_upgrade", host, 0, s.id, eff.req, out);
    }
    const port = Number(a[2]);
    if (port <= 0 || port > 65535) return -22n;
    return tlsDial("tls_connect", host, port, undefined, eff.req, out);
  };
  const tlsReadWrite = (fam, isRead) => (h, buf, n, out) => {
    if (out === 0n) return -22n;
    storeU64(out, 0n);
    const table = fam === "server" ? tlsServerSessions : tlsConns;
    const s = table.get(Number(h));
    if (!s) return -22n;
    if (buf === 0n) return -22n;
    if (fam !== "server" && s.dead) return 0n;
    const len = Number(n);
    if (len < 0) return -22n;
    if (isRead) {
      if (fam !== "server" && len === 0) return 0n;
      if (fam === "server" && len === 0) return -5n;
      const r = rpc({ op: "read", id: s.id, max: len }, 15000);
      if (r.error) { s.dead = true; return -5n; }
      const data = Buffer.from(r.data, "base64");
      if (data.length === 0) {
        if (r.timeout) { s.dead = true; return -5n; }
        // client: close_notify -> 0 bytes + dead; abrupt -> -5.
        // server: any EOF -> -5 (Tls_server.read).
        s.dead = true;
        return fam === "server" || !r.graceful ? -5n : 0n;
      }
      H.writeMem(buf, data);
      storeU64(out, BigInt(data.length));
      return 0n;
    }
    if (fam === "server" && len === 0) return -5n;
    const data = len === 0 ? Buffer.alloc(0) : memBytes(buf, n);
    for (let off = 0; off < data.length; off += CHUNK) {
      const r = rpc({ op: "write", id: s.id,
                      data: data.subarray(off, off + CHUNK)
                        .toString("base64") }, 15000);
      if (r.error) { s.dead = true; return -5n; }
    }
    storeU64(out, BigInt(data.length));
    return 0n;
  };
  const tlsCloseConn = (table) => (h) => {
    if (h === 0n) return 0n;
    const s = table.get(Number(h));
    if (!s) return -22n;
    table.delete(Number(h));
    rpc({ op: "tls_close", id: s.id }, 5000);
    return 0n;
  };
  Object.assign(builtEnv, {
    sa_std_tls_client_supported: tlsSupported,
    sa_std_tls_client_status_json: tlsStatusJson("client",
      '{"module":"tls_client","backend":"std.crypto.tls",' +
      '"supported":true,"protocolMachine":true}'),
    sa_std_tls_client_buffer_data: tlsBufferData("client"),
    sa_std_tls_client_buffer_len: tlsBufferLen("client"),
    sa_std_tls_client_buffer_free: tlsBufferFree("client"),
    sa_std_tls_client_config_new(out) {
      if (out === 0n) return -22n;
      storeU64(out, 0n);
      const h = allocHandle();
      tlsCfgs.set(h, { serverName: null, caFiles: [], caPem: [],
                       insecure: false, verifySs: false });
      storeU64(out, BigInt(h));
      return 0n;
    },
    sa_std_tls_client_config_free(h) {
      if (Number(h) !== 0) tlsCfgs.delete(Number(h));
      return 0n;
    },
    sa_std_tls_client_config_set_server_name(h, ptr, len) {
      const cfg = tlsCfgs.get(Number(h));
      if (!cfg) return -22n;
      if (Number(len) === 0) { cfg.serverName = null; return 0n; }
      if (ptr === 0n || Number(len) < 0) return -22n;
      cfg.serverName = memStr(ptr, len);
      return 0n;
    },
    sa_std_tls_client_config_add_ca_file(h, ptr, len) {
      const cfg = tlsCfgs.get(Number(h));
      if (!cfg) return -22n;
      if (Number(len) === 0 || ptr === 0n || Number(len) < 0) return -22n;
      const path = memStr(ptr, len);
      if (!path.startsWith("/")) return -22n;
      cfg.caFiles.push(path);
      return 0n;
    },
    sa_std_tls_client_config_add_ca_memory(h, ptr, len) {
      const cfg = tlsCfgs.get(Number(h));
      if (!cfg) return -22n;
      if (Number(len) === 0 || ptr === 0n || Number(len) < 0) return -22n;
      const pem = memStr(ptr, len);
      if (!pemValidate(pem)) return -22n;
      cfg.caPem.push(pem);
      return 0n;
    },
    sa_std_tls_client_config_set_insecure_no_verification(h, v) {
      const cfg = tlsCfgs.get(Number(h));
      if (!cfg) return -22n;
      cfg.insecure = v !== 0n;
      return 0n;
    },
    sa_std_tls_client_config_set_verify_self_signed(h, v) {
      const cfg = tlsCfgs.get(Number(h));
      if (!cfg) return -22n;
      cfg.verifySs = v !== 0n;
      return 0n;
    },
    sa_std_tls_client_add_ca_file(ptr, len) {
      if (ptr === 0n || Number(len) <= 0) return -22n;
      const path = memStr(ptr, len);
      if (!path.startsWith("/")) return -22n;
      const pem = tlsReadFile(path);
      if (pem === null || pemCertCount(pem) === 0) return -5n;
      tlsGlobalCaFiles.push(path);
      return 0n;
    },
    sa_std_tls_client_connect: tlsClientConnect("connect"),
    sa_std_tls_client_connect_config: tlsClientConnect("config"),
    sa_std_tls_client_start_tls: tlsClientConnect("start"),
    sa_std_tls_client_read: tlsReadWrite("client", true),
    sa_std_tls_client_write: tlsReadWrite("client", false),
    sa_std_tls_client_close: tlsCloseConn(tlsConns),
    // std_fd family (unit 60b): interp raw value is the OS fd;
    // wasm raw value is the handle itself, entry parked in
    // rawFds/rawFiles until from_raw/close_raw/upgrade. Bare OS
    // fds (never wrapped) still wrap/validate against the real
    // fd table. proc pidfd/proc handles live in the ext host
    // and are not visible here (unknown handle, disclosed).
    sa_std_fd_into_raw(h, out) {
      if (out !== 0n) storeU32(out, 0xffffffff);
      const n = Number(h);
      const s = streams.get(n) ?? listeners.get(n) ?? udps.get(n);
      if (s) {
        streams.delete(n); listeners.delete(n); udps.delete(n);
        rawFds.set(n, s);
        if (out !== 0n) storeU32(out, n);
        return 0n;
      }
      const f = fsFiles?.get(n);
      if (!f) return 2n;
      fsFiles.delete(n);
      rawFiles.set(n, f);
      if (out !== 0n) storeU32(out, n);
      return 0n;
    },
    sa_std_fd_as_raw(h, out) {
      if (out !== 0n) storeU32(out, 0xffffffff);
      const n = Number(h);
      if (!streams.has(n) && !listeners.has(n) && !udps.has(n) &&
          !fsFiles?.has(n))
        return 2n;
      if (out !== 0n) storeU32(out, n);
      return 0n;
    },
    sa_std_fd_from_raw(fdnum, out) {
      storeU64(out, 0n);
      const n = Number(fdnum);
      if (n < 0) return 2n;
      const s = rawFds.get(n);
      if (s) {
        rawFds.delete(n);
        streams.set(n, s);
        storeU64(out, BigInt(n));
        return 0n;
      }
      const f = rawFiles.get(n);
      if (f) {
        rawFiles.delete(n);
        fsFiles.set(n, f);
        storeU64(out, BigInt(n));
        return 0n;
      }
      // interp wraps the OS fd unconditionally, no validation;
      // bare: wasm raw numbers are handles, closing the entry
      // must not closeSync a coincidental real fd (disclosed)
      const h = allocHandle();
      fsFiles.set(h, { fd: n, path: "", pos: 0, bare: true });
      storeU64(out, BigInt(h));
      return 0n;
    },
    sa_std_fd_dup(h, out) {
      storeU64(out, 0n);
      const n = Number(h);
      const s = streams.get(n) ?? listeners.get(n) ?? udps.get(n);
      const table = streams.has(n) ? streams
        : listeners.has(n) ? listeners : udps;
      if (s) {
        s.refs = (s.refs ?? 1) + 1;
        const nh = allocHandle();
        table.set(nh, s);
        storeU64(out, BigInt(nh));
        return 0n;
      }
      const f = fsFiles?.get(n);
      if (!f) return 2n;
      f.refs = (f.refs ?? 1) + 1;
      const nh = allocHandle();
      fsFiles.set(nh, f);
      storeU64(out, BigInt(nh));
      return 0n;
    },
    sa_std_fd_dup_raw(fdnum, out) {
      storeU64(out, 0n);
      const n = Number(fdnum);
      if (n < 0) return 2n;
      const s = rawFds.get(n);
      if (s) {
        s.refs = (s.refs ?? 1) + 1;
        const nh = allocHandle();
        streams.set(nh, s);
        storeU64(out, BigInt(nh));
        return 0n;
      }
      const rf = rawFiles.get(n);
      if (rf) {
        rf.refs = (rf.refs ?? 1) + 1;
        const nh = allocHandle();
        fsFiles.set(nh, rf);
        storeU64(out, BigInt(nh));
        return 0n;
      }
      // bare OS fd: interp Unix.dup, failure -> 6
      try { FS().fstatSync(n); } catch { return 6n; }
      let entry = null;
      for (const f of fsFiles.values())
        if (f.fd === n && !f.proc && !f.bare) { entry = f; break; }
      if (!entry) entry = { fd: n, path: "", pos: 0 };
      entry.refs = (entry.refs ?? 1) + 1;
      const nh = allocHandle();
      fsFiles.set(nh, entry);
      storeU64(out, BigInt(nh));
      return 0n;
    },
    sa_std_fd_close_raw(fdnum) {
      const n = Number(fdnum);
      if (n < 0) return 1n;
      const s = rawFds.get(n);
      if (s) { rawFds.delete(n); closeEntry(s); return 0n; }
      const f = rawFiles.get(n);
      if (f) {
        rawFiles.delete(n);
        f.refs = (f.refs ?? 1) - 1;
        if (f.refs <= 0 && f.fd !== undefined)
          try { FS().closeSync(f.fd); } catch {}
        return 0n;
      }
      // interp Unix.close ignoring errors; wasm only closes a
      // tracked real fd (bare untracked fds stay open, disclosed)
      for (const e of fsFiles.values())
        if (e.fd === n && !e.proc && !e.bare) {
          try { FS().closeSync(n); } catch {}
          break;
        }
      return 0n;
    },
    sa_std_fd_is_terminal(h, out) {
      const f = fsFiles?.get(Number(h));
      if (!f) return 2n; // out untouched, as interp
      let tty = false;
      if (f.fd !== undefined)
        try { tty = isatty(f.fd); } catch { tty = false; }
      storeU64(out, tty ? 1n : 0n);
      return 0n;
    },
    sa_std_tls_client_peer_cert_json(h, out) {
      if (out === 0n) return -22n;
      storeU64(out, 0n);
      return h === 0n ? -22n : -1n;
    },
  });

  // server ctx/session tables
  const tlsServerCtxs = new Map();
  const tlsServerSessions = new Map();
  const pemBlocks = (pem, label) => {
    const re = new RegExp(
      `-----BEGIN ${label}-----([\\s\\S]*?)-----END ${label}-----`, "g");
    const out = [];
    let m;
    while ((m = re.exec(pem)) !== null) {
      const body = m[1].replace(/\s+/g, "");
      if (!/^[A-Za-z0-9+/]+={0,2}$/.test(body) || body.length % 4 !== 0)
        return null;
      out.push(`-----BEGIN ${label}-----\n${m[1].trim()}\n` +
               `-----END ${label}-----\n`);
    }
    return out;
  };
  const keyBlock = (pem) => {
    for (const label of ["PRIVATE KEY", "RSA PRIVATE KEY",
                         "EC PRIVATE KEY"]) {
      const blocks = pemBlocks(pem, label);
      if (blocks === null) return null;
      if (blocks.length) return blocks[0];
    }
    return "";
  };
  const tlsCtxCreate = (memory, table = tlsServerCtxs) =>
    (aPtr, aLen, bPtr, bLen, out) => {
    if (out === 0n) return -22n;
    storeU64(out, 0n);
    const l0 = Number(aLen), l1 = Number(bLen);
    if (aPtr === 0n || bPtr === 0n || l0 < 0 || l1 < 0) return -22n;
    const a = memStr(aPtr, aLen), b = memStr(bPtr, bLen);
    let certPem, keyPem;
    if (memory) {
      certPem = a; keyPem = b;
    } else {
      if (l0 >= 4096 || l1 >= 4096) return -22n;
      certPem = tlsReadFile(a);
      keyPem = tlsReadFile(b);
      if (certPem === null || keyPem === null) return -5n;
    }
    const pemErr = memory ? -22n : -5n;
    const certs = pemBlocks(certPem, "CERTIFICATE");
    if (certs === null || certs.length === 0) return pemErr;
    const key = keyBlock(keyPem);
    if (key === null || key === "") return pemErr;
    // files: first cert only, key match deferred to accept;
    // memory: full chain, key checked now (node secure context)
    const cert = memory ? certs.join("") : certs[0];
    if (memory) {
      try {
        createSecureContext({ cert, key });
      } catch { return -5n; }
    } else {
      // still reject unparseable DER/key material at create
      try { new X509Certificate(certs[0]); } catch { return -5n; }
    }
    const h = allocHandle();
    table.set(h, { cert, key, alpn: [], requireCert: false,
                           caPem: null, minV: 0, maxV: 0 });
    storeU64(out, BigInt(h));
    return 0n;
  };
  Object.assign(builtEnv, {
    sa_std_tls_server_supported: tlsSupported,
    sa_std_tls_server_status_json: tlsStatusJson("server",
      '{"module":"tls_server","backend":"native-ocaml",' +
      '"supported":true,"protocolMachine":true}'),
    sa_std_tls_server_buffer_data: tlsBufferData("server"),
    sa_std_tls_server_buffer_len: tlsBufferLen("server"),
    sa_std_tls_server_buffer_free: tlsBufferFree("server"),
    sa_std_tls_server_ctx_create: tlsCtxCreate(false),
    sa_std_tls_server_ctx_create_memory: tlsCtxCreate(true),
    sa_std_tls_server_ctx_free(h) {
      if (h === 0n) return 0n;
      return tlsServerCtxs.delete(Number(h)) ? 0n : -22n;
    },
    sa_std_tls_server_ctx_set_alpn(h, ptr, len) {
      const ctx = tlsServerCtxs.get(Number(h));
      if (!ctx) return -22n;
      if (Number(len) < 0 || ptr === 0n) return -22n;
      const csv = Number(len) === 0 ? "" : memStr(ptr, len);
      if (csv === "") { ctx.alpn = []; return 0n; }
      const pieces = csv.split(",").map((p) => p.replace(/^[ \t]+|[ \t]+$/g, ""));
      if (pieces.some((p) => p === "" || Buffer.byteLength(p) > 255))
        return -22n;
      ctx.alpn = pieces;
      return 0n;
    },
    sa_std_tls_server_ctx_require_client_cert(h, ptr, len) {
      const ctx = tlsServerCtxs.get(Number(h));
      if (!ctx) return -22n;
      const n = Number(len);
      if (n < 0) return -22n;
      let pem;
      if (n === 0) {
        pem = ["/etc/ssl/certs/ca-certificates.crt",
               "/etc/pki/tls/certs/ca-bundle.crt",
               "/etc/ssl/cert.pem", "/etc/pki/tls/cert.pem"]
          .map(tlsReadFile).find((p) => p !== null) ?? null;
        if (pem === null) return -5n;
      } else {
        if (ptr === 0n || n >= 4096) return -22n;
        pem = tlsReadFile(memStr(ptr, len));
        if (pem === null) return -5n;
      }
      const blocks = pemBlocks(pem, "CERTIFICATE");
      if (blocks === null || blocks.length === 0) return -5n;
      const anchors = blocks.filter((b) => {
        try { new X509Certificate(b); return true; } catch { return false; }
      });
      if (anchors.length === 0) return -5n;
      ctx.caPem = pem;
      ctx.requireCert = true;
      return 0n;
    },
    sa_std_tls_server_ctx_set_version_bounds(h, mn, mx) {
      const ctx = tlsServerCtxs.get(Number(h));
      if (!ctx) return -22n;
      const valid = (v) => v === 0 || v === 2 || v === 3;
      if (!valid(Number(mn))) return -22n;
      ctx.minV = Number(mn);
      if (!valid(Number(mx))) return -22n;
      ctx.maxV = Number(mx);
      return 0n;
    },
    sa_std_tls_server_accept(h, fd, out) {
      if (out === 0n) return -22n;
      storeU64(out, 0n);
      const ctx = tlsServerCtxs.get(Number(h));
      if (!ctx) return -22n;
      const fdInt = Number(fd);
      if (fdInt < 0) return -22n;
      // interp bounds excluding TLS 1.3 fail -1 at accept
      if (ctx.maxV === 2) return -1n;
      const s = streams.get(fdInt) ?? rawFds.get(fdInt);
      if (!s || s.id === undefined) return -5n;
      streams.delete(fdInt);
      rawFds.delete(fdInt);
      const r = rpc({ op: "tls_accept", id: s.id, cert: ctx.cert,
                      key: ctx.key, alpn: ctx.alpn,
                      requestCert: ctx.requireCert,
                      caPems: ctx.caPem ? [ctx.caPem] : [],
                      useSystemRoots: false,
                      minVersion: ctx.minV === 3 ? "TLSv1.3" : undefined,
                      maxVersion: ctx.maxV === 3 ? "TLSv1.3" : undefined },
                    15000);
      if (r.error) return tlsErrCode(r.error);
      const sh = allocHandle();
      tlsServerSessions.set(sh, { id: r.id, dead: false,
        protocol: r.protocol, cipher: r.cipher, alpn: r.alpn,
        certs: ctx.requireCert ? r.certs : [], verifyResult: 0 });
      storeU64(out, BigInt(sh));
      return 0n;
    },
    sa_std_tls_server_read: tlsReadWrite("server", true),
    sa_std_tls_server_write: tlsReadWrite("server", false),
    sa_std_tls_server_close: tlsCloseConn(tlsServerSessions),
    sa_std_tls_server_negotiated_json(h, out) {
      if (out === 0n) return -22n;
      storeU64(out, 0n);
      const s = tlsServerSessions.get(Number(h));
      if (!s) return -22n;
      storeU64(out, BigInt(probeAlloc("tls_server",
                                      negotiatedJson(s, false))));
      return 0n;
    },
    sa_std_tls_server_peer_cert_chain_json(h, out) {
      if (out === 0n) return -22n;
      storeU64(out, 0n);
      const s = tlsServerSessions.get(Number(h));
      if (!s) return -22n;
      storeU64(out, BigInt(probeAlloc("tls_server",
                                      peerChainJson(s.certs))));
      return 0n;
    },
    sa_std_tls_server_session_verify_result(h, out) {
      if (out === 0n) return -22n;
      storeU32(out, 0);
      const s = tlsServerSessions.get(Number(h));
      if (!s) return -22n;
      storeU32(out, s.verifyResult);
      return 0n;
    },
  });

  Object.assign(S, { negotiatedJson, peerChainJson, pemCertCount, rawFds, tlsBufferData, tlsBufferFree, tlsBufferLen, tlsCloseConn, tlsConns, tlsCtxCreate, tlsDial, tlsReadWrite, tlsSupported });
}
function netChunk7(H, S, env, builtEnv) {
  const { memBytes, memStr, hostAlloc, storeU64, storeU32, loadU64, allocHandle, callEntry, sleepMs, probeAlloc, probeEntry, probeDelete, packSettings, fsFiles, FS, noteErrno } = H;
  const { negotiatedJson, peerChainJson, pemCertCount, rawFds, streams, tlsBufferData, tlsBufferFree, tlsBufferLen, tlsCloseConn, tlsConns, tlsCtxCreate, tlsDial, tlsGlobalCaFiles, tlsReadFile, tlsReadWrite, tlsSupported, udps } = S;
  // ---- unit 50: sa_std_dtls family (server only) ----
  // Semantics mirror interp dtls dispatch + lib/dtls.ml session:
  // status 0 / -5 io+handshake / -22 invalid; out slots zeroed
  // first where interp does; ctx from cert/key files (first cert,
  // key match deferred to accept); status JSON behind family
  // "dtls" probe buffers. Real DTLS 1.2 (ECDHE P-256 + AES-GCM,
  // HelloVerifyRequest cookie) is a JS engine in the bridge
  // worker (tools/wasm_dtls_bridge.cjs), node has no DTLS stack.
  const dtlsCtxs = new Map();
  const dtlsSessions = new Map();
  Object.assign(builtEnv, {
    sa_std_dtls_supported: tlsSupported,
    sa_std_dtls_status_json(out) {
      if (out === 0n) return -22n;
      storeU64(out, 0n);
      storeU64(out, BigInt(probeAlloc("dtls",
        '{"module":"dtls","backend":"native-ocaml",' +
        '"supported":true,"protocolMachine":true}')));
      return 0n;
    },
    sa_std_dtls_buffer_data(h) {
      const e = probeEntry("dtls", h);
      return e ? hostAlloc(e.buf) : 0n;
    },
    sa_std_dtls_buffer_len(h) {
      const e = probeEntry("dtls", h);
      return BigInt(e ? e.buf.length : 0);
    },
    sa_std_dtls_buffer_free(h) {
      if (h === 0n) return 0n;
      return probeEntry("dtls", h) && probeDelete(h) ? 0n : -22n;
    },
    sa_std_dtls_server_ctx_create: tlsCtxCreate(false, dtlsCtxs),
    sa_std_dtls_server_ctx_free(h) {
      if (h === 0n) return 0n;
      return dtlsCtxs.delete(Number(h)) ? 0n : -22n;
    },
    sa_std_dtls_server_accept(h, fd, out) {
      if (out === 0n) return -22n;
      storeU64(out, 0n);
      const ctx = dtlsCtxs.get(Number(h));
      if (!ctx) return -22n;
      const fdInt = Number(fd);
      if (fdInt < 0) return -22n;
      // interp resolves net_udps handle, else net_streams, else
      // raw fd; only a udp handle can handshake here (a stream or
      // unknown raw fd fails recvfrom in interp -> -5)
      const u = udps.get(fdInt);
      if (!u) return -5n;
      const r = rpc({ op: "dtls_accept", udpId: u.id,
                      cert: ctx.cert, key: ctx.key }, 125000);
      if (r.error) return -5n;
      const sh = allocHandle();
      dtlsSessions.set(sh, { id: r.id });
      storeU64(out, BigInt(sh));
      return 0n;
    },
    sa_std_dtls_server_read(h, buf, n, out) {
      if (out === 0n) return -22n;
      storeU64(out, 0n);
      const s = dtlsSessions.get(Number(h));
      if (!s) return -22n;
      if (buf === 0n) return -22n;
      const len = Number(n);
      if (len < 0) return -22n;
      if (len === 0) return -5n;
      const r = rpc({ op: "dtls_read", id: s.id, cap: len });
      if (r.error) return -5n;
      const data = Buffer.from(r.data, "base64");
      H.writeMem(buf, data);
      storeU64(out, BigInt(data.length));
      return 0n;
    },
    sa_std_dtls_server_write(h, buf, n, out) {
      if (out === 0n) return -22n;
      storeU64(out, 0n);
      const s = dtlsSessions.get(Number(h));
      if (!s) return -22n;
      if (buf === 0n) return -22n;
      const len = Number(n);
      if (len < 0) return -22n;
      if (len === 0) return -5n;
      const data = memBytes(buf, n);
      const r = rpc({ op: "dtls_write", id: s.id,
                      data: data.toString("base64") }, 15000);
      if (r.error) return -5n;
      storeU64(out, BigInt(r.n));
      return 0n;
    },
    sa_std_dtls_server_close(h) {
      if (h === 0n) return 0n;
      const s = dtlsSessions.get(Number(h));
      if (!s) return -22n;
      dtlsSessions.delete(Number(h));
      rpc({ op: "dtls_close", id: s.id }, 5000);
      return 0n;
    },
  });

  // shaped profile: descriptor resolve mirrors shaped_profile.ml
  // + interp tls_shaped_cfg validation order and error codes
  const TLS13_SUITES =
    "TLS_AES_128_GCM_SHA256:TLS_AES_256_GCM_SHA384:TLS_CHACHA20_POLY1305_SHA256";
  const BROWSER_SIGALGS =
    "ecdsa_secp256r1_sha256:rsa_pss_rsae_sha256:rsa_pkcs1_sha256:" +
    "ecdsa_secp384r1_sha384:rsa_pss_rsae_sha384:rsa_pkcs1_sha384:" +
    "rsa_pss_rsae_sha512:rsa_pkcs1_sha512";
  const shapedPreset = (name) => {
    const base = { alpn: [], ciphersuites: null, ciphers: null,
      groups: null, sigalgs: null, minVersion: null, maxVersion: null,
      caFile: null, caPem: null, sni: null, verifyHost: null,
      certFile: null, keyFile: null, insecure: false, session: null,
      bun: false };
    switch (name) {
      case "chrome": return { ...base, alpn: ["h2", "http/1.1"],
        ciphersuites: TLS13_SUITES,
        ciphers: "ECDHE-ECDSA-AES128-GCM-SHA256:ECDHE-RSA-AES128-GCM-SHA256:" +
          "ECDHE-ECDSA-AES256-GCM-SHA384:ECDHE-RSA-AES256-GCM-SHA384:" +
          "ECDHE-ECDSA-CHACHA20-POLY1305:ECDHE-RSA-CHACHA20-POLY1305:" +
          "ECDHE-RSA-AES128-SHA:ECDHE-RSA-AES256-SHA:" +
          "AES128-GCM-SHA256:AES256-GCM-SHA384:AES128-SHA:AES256-SHA",
        groups: "X25519:P-256:P-384", sigalgs: BROWSER_SIGALGS };
      case "firefox": return { ...base, alpn: ["h2", "http/1.1"],
        ciphersuites: TLS13_SUITES,
        ciphers: "ECDHE-ECDSA-AES128-GCM-SHA256:ECDHE-RSA-AES128-GCM-SHA256:" +
          "ECDHE-ECDSA-CHACHA20-POLY1305:ECDHE-RSA-CHACHA20-POLY1305:" +
          "ECDHE-ECDSA-AES256-GCM-SHA384:ECDHE-RSA-AES256-GCM-SHA384:" +
          "ECDHE-ECDSA-AES256-SHA:ECDHE-RSA-AES256-SHA:" +
          "ECDHE-ECDSA-AES128-SHA:ECDHE-RSA-AES128-SHA",
        groups: "X25519:P-256:P-384:P-521:ffdhe2048:ffdhe3072",
        sigalgs: BROWSER_SIGALGS };
      case "safari": return { ...base, alpn: ["h2", "http/1.1"],
        ciphersuites: TLS13_SUITES,
        ciphers: "ECDHE-ECDSA-AES256-GCM-SHA384:ECDHE-ECDSA-AES128-GCM-SHA256:" +
          "ECDHE-RSA-AES256-GCM-SHA384:ECDHE-RSA-AES128-GCM-SHA256:" +
          "ECDHE-ECDSA-CHACHA20-POLY1305:ECDHE-RSA-CHACHA20-POLY1305:" +
          "ECDHE-RSA-AES256-SHA:ECDHE-RSA-AES128-SHA:" +
          "ECDHE-ECDSA-AES256-SHA:ECDHE-ECDSA-AES128-SHA:" +
          "AES256-GCM-SHA384:AES128-GCM-SHA256:AES256-SHA:AES128-SHA",
        groups: "X25519:P-256:P-384:P-521", sigalgs: BROWSER_SIGALGS };
      case "go": return { ...base, ciphersuites: TLS13_SUITES,
        ciphers: "ECDHE-ECDSA-AES128-GCM-SHA256:ECDHE-RSA-AES128-GCM-SHA256:" +
          "ECDHE-ECDSA-AES256-GCM-SHA384:ECDHE-RSA-AES256-GCM-SHA384:" +
          "ECDHE-ECDSA-CHACHA20-POLY1305:ECDHE-RSA-CHACHA20-POLY1305:" +
          "ECDHE-RSA-AES128-SHA256:ECDHE-ECDSA-AES128-SHA256:" +
          "ECDHE-RSA-AES128-SHA:ECDHE-ECDSA-AES128-SHA:" +
          "ECDHE-RSA-AES256-SHA:ECDHE-ECDSA-AES256-SHA",
        groups: "X25519:P-256:P-384:P-521",
        sigalgs: "ecdsa_secp256r1_sha256:ecdsa_secp384r1_sha384:" +
          "ecdsa_secp521r1_sha512:rsa_pss_rsae_sha256:rsa_pss_rsae_sha384:" +
          "rsa_pss_rsae_sha512:rsa_pkcs1_sha256:rsa_pkcs1_sha384:" +
          "rsa_pkcs1_sha512" };
      case "bun": return { ...base, alpn: ["http/1.1"],
        ciphersuites: TLS13_SUITES,
        ciphers: "ECDHE-ECDSA-AES128-GCM-SHA256:ECDHE-RSA-AES128-GCM-SHA256:" +
          "ECDHE-ECDSA-AES256-GCM-SHA384:ECDHE-RSA-AES256-GCM-SHA384:" +
          "ECDHE-ECDSA-CHACHA20-POLY1305:ECDHE-RSA-CHACHA20-POLY1305:" +
          "ECDHE-RSA-AES128-SHA:ECDHE-RSA-AES256-SHA:" +
          "ECDHE-ECDSA-AES128-SHA:ECDHE-ECDSA-AES256-SHA:" +
          "AES128-GCM-SHA256:AES256-GCM-SHA384:AES128-SHA:AES256-SHA",
        groups: "X25519MLKEM768:X25519:P-256:P-384",
        sigalgs: "ecdsa_secp256r1_sha256:rsa_pss_rsae_sha256:" +
          "rsa_pkcs1_sha256:ecdsa_secp384r1_sha384:rsa_pss_rsae_sha384:" +
          "rsa_pkcs1_sha384:rsa_pss_rsae_sha512:rsa_pkcs1_sha512:ed25519:" +
          "ecdsa_secp521r1_sha512:rsa_pkcs1_sha1",
        bun: true };
      case "default": return base;
      default: return null;
    }
  };
  const SHAPED_KEYS = ["preset", "alpn", "ciphersuites", "ciphers",
    "groups", "sigalgs", "min_version", "max_version", "ca_file",
    "ca_pem", "sni", "verify_host", "cert_file", "key_file",
    "insecure_skip_verify", "session", "grease"];
  // returns {eff} or {code}
  const shapedResolve = (doc) => {
    if (doc === "") return { eff: shapedPreset("default") };
    let p;
    try { p = JSON.parse(doc); } catch { return { code: -22n }; }
    if (typeof p !== "object" || p === null || Array.isArray(p))
      return { code: -22n };
    for (const k of Object.keys(p))
      if (!SHAPED_KEYS.includes(k)) return { code: -22n };
    const strOpt = (k) => {
      const v = p[k];
      if (v === undefined || v === null) return null;
      return typeof v === "string" ? v : undefined;
    };
    const prof = {};
    for (const k of ["preset", "ciphersuites", "ciphers", "groups",
                     "sigalgs", "min_version", "max_version", "ca_file",
                     "ca_pem", "sni", "verify_host", "cert_file",
                     "key_file", "session"]) {
      prof[k] = strOpt(k);
      if (prof[k] === undefined) return { code: -22n };
    }
    if (p.alpn !== undefined && p.alpn !== null &&
        (!Array.isArray(p.alpn) ||
         p.alpn.some((x) => typeof x !== "string")))
      return { code: -22n };
    for (const k of ["insecure_skip_verify", "grease"])
      if (p[k] !== undefined && typeof p[k] !== "boolean")
        return { code: -22n };
    if (p.grease) return { code: -1n };
    const eff = prof.preset === null ? shapedPreset("default")
                                     : shapedPreset(prof.preset);
    if (!eff) return { code: -22n };
    if (p.alpn != null) eff.alpn = p.alpn;
    if (prof.ciphersuites !== null) eff.ciphersuites = prof.ciphersuites;
    if (prof.ciphers !== null) eff.ciphers = prof.ciphers;
    if (prof.groups !== null) eff.groups = prof.groups;
    if (prof.sigalgs !== null) eff.sigalgs = prof.sigalgs;
    const versionOk = (v) => v === null ||
      ["1.0", "1.1", "1.2", "1.3"].includes(v);
    if (!versionOk(prof.min_version) || !versionOk(prof.max_version))
      return { code: -22n };
    if (prof.min_version !== null) eff.minVersion = prof.min_version;
    if (prof.max_version !== null) eff.maxVersion = prof.max_version;
    if (prof.ca_file !== null) eff.caFile = prof.ca_file;
    if (prof.ca_pem !== null) eff.caPem = prof.ca_pem;
    if (eff.caFile !== null && eff.caPem !== null) return { code: -22n };
    if (prof.sni === "" || prof.verify_host === "") return { code: -22n };
    if (prof.sni !== null) eff.sni = prof.sni;
    if (prof.verify_host !== null) eff.verifyHost = prof.verify_host;
    if (prof.cert_file !== null) eff.certFile = prof.cert_file;
    if (prof.key_file !== null) eff.keyFile = prof.key_file;
    if ((eff.certFile === null) !== (eff.keyFile === null))
      return { code: -22n };
    eff.insecure = p.insecure_skip_verify ?? false;
    if (prof.session !== null) {
      const kept = prof.session.replace(/[ \t\r\n]/g, "");
      if (!/^[A-Za-z0-9+/]+={0,2}$/.test(kept) || kept.length % 4 !== 0 ||
          Buffer.from(kept, "base64").length === 0)
        return { code: -22n };
      eff.session = kept;
    }
    return { eff };
  };
  const GROUP_IDS = { X25519MLKEM768: 0x11ec, x25519: 0x1d, X25519: 0x1d,
    secp256r1: 0x17, "P-256": 0x17, prime256v1: 0x17, secp384r1: 0x18,
    "P-384": 0x18, secp521r1: 0x19, "P-521": 0x19, x448: 0x1e,
    ffdhe2048: 0x100, ffdhe3072: 0x101, ffdhe4096: 0x102,
    ffdhe6144: 0x103, ffdhe8192: 0x104 };
  const SIGALG_IDS = { ecdsa_secp256r1_sha256: 0x403,
    ecdsa_secp384r1_sha384: 0x503, ecdsa_secp521r1_sha512: 0x603,
    rsa_pss_rsae_sha256: 0x804, rsa_pss_rsae_sha384: 0x805,
    rsa_pss_rsae_sha512: 0x806, ed25519: 0x807, ed448: 0x808,
    rsa_pss_pss_sha256: 0x809, rsa_pss_pss_sha384: 0x80a,
    rsa_pss_pss_sha512: 0x80b, rsa_pkcs1_sha256: 0x401,
    rsa_pkcs1_sha384: 0x501, rsa_pkcs1_sha512: 0x601,
    ecdsa_sha1: 0x203, rsa_pkcs1_sha1: 0x201 };
  const SUITE_IDS = { TLS_AES_128_GCM_SHA256: 0x1301,
    TLS_AES_256_GCM_SHA384: 0x1302, TLS_CHACHA20_POLY1305_SHA256: 0x1303 };
  // interp tls_shaped_cfg: returns {req, hello} or {code}
  const shapedReq = (host, eff) => {
    let cert, key;
    if (eff.certFile !== null) {
      cert = tlsReadFile(eff.certFile);
      key = tlsReadFile(eff.keyFile);
      if (cert === null || key === null) return { code: -5n };
      try { createSecureContext({ cert, key }); }
      catch { return { code: -5n }; }
    }
    if (eff.session) return { code: -1n };
    const vconst = (v) => v === null ? null
      : { "1.0": 0x301, "1.1": 0x302, "1.2": 0x303, "1.3": 0x304 }[v];
    const minV = vconst(eff.minVersion), maxV = vconst(eff.maxVersion);
    if (minV !== null && maxV !== null && minV > maxV)
      return { code: -22n };
    if (maxV !== null && maxV < 0x304) return { code: -1n };
    const alpnTotal = eff.alpn.reduce((a, p) => a + 1 + Buffer.byteLength(p), 0);
    if (eff.alpn.some((p) => p === "" || Buffer.byteLength(p) > 255) ||
        alpnTotal > 512)
      return { code: -22n };
    const colon = (v) => v === null ? null
      : v.split(":").filter((x) => x !== "");
    const mapNames = (names, table) => {
      if (names === null) return null;
      if (names.length === 0) return undefined;
      const out = names.map((n) => table[n]);
      return out.some((x) => x === undefined) ? undefined : out;
    };
    const suites = mapNames(colon(eff.ciphersuites), SUITE_IDS);
    if (suites === undefined) return { code: -22n };
    if (colon(eff.ciphers)?.length === 0) return { code: -22n };
    const groups = mapNames(colon(eff.groups), GROUP_IDS);
    if (groups === undefined) return { code: -22n };
    const sigalgs = mapNames(colon(eff.sigalgs), SIGALG_IDS);
    if (sigalgs === undefined) return { code: -22n };
    let caPems = [], useSystemRoots = true;
    if (eff.caFile !== null) {
      const pem = tlsReadFile(eff.caFile);
      if (pem === null || pemCertCount(pem) === 0) return { code: -5n };
      caPems = [pem];
      useSystemRoots = false;
    } else if (eff.caPem !== null) {
      if (pemCertCount(eff.caPem) === 0) return { code: -22n };
      caPems = [eff.caPem];
      useSystemRoots = false;
    } else {
      for (const path of tlsGlobalCaFiles) {
        const pem = tlsReadFile(path);
        if (pem === null) return { code: -5n };
        caPems.push(pem);
      }
    }
    const sni = eff.sni ?? host;
    const verifyHost = eff.verifyHost ?? sni;
    const helloCiphers = eff.bun && eff.ciphersuites === TLS13_SUITES
      ? [0x1301, 0x1302, 0x1303, 0xc02b, 0xc02f, 0xc02c, 0xc030, 0xcca9,
         0xcca8, 0xc009, 0xc013, 0xc00a, 0xc014, 0x9c, 0x9d, 0x2f, 0x35]
      : (suites ?? [0x1301, 0x1302, 0x1303]);
    const helloGroups = groups ?? [0x1d];
    const curves = helloGroups.includes(0x1d) ? helloGroups
                                               : [...helloGroups, 0x1d];
    const isIp = /^[0-9.]+$/.test(sni) || sni.includes(":");
    const hasSni = sni !== "" && !isIp;
    const extensions = eff.bun
      ? [...(hasSni ? [0] : []), 23, 65281, 10, 11, 35,
         ...(eff.alpn.length ? [16] : []), 5, 13, 18, 51, 45, 43]
      : [...(hasSni ? [0] : []), ...(eff.alpn.length ? [16] : []),
         43, 10, 13, 51, 45];
    const hello = { ciphers: helloCiphers, extensions, curves,
      pointFormats: eff.bun ? [0] : [],
      supportedVersions: eff.bun ? [0x304, 0x303] : [0x304],
      sigalgs: sigalgs ?? [0x403, 0x503, 0x804, 0x401, 0x807, 0x808],
      hasSni,
      alpnFirst: eff.alpn[0]?.[0] ?? "\0",
      alpnLast: eff.alpn.length
        ? eff.alpn[eff.alpn.length - 1].slice(-1) : "\0" };
    const nodeGroups = (colon(eff.groups) ?? [])
      .filter((g) => ["X25519", "x25519", "P-256", "P-384", "P-521",
                      "secp256r1", "secp384r1", "secp521r1",
                      "prime256v1", "x448"].includes(g));
    const req = { servername: sni, verifyHost, caPems, useSystemRoots,
      insecure: eff.insecure, alpn: eff.alpn, cert, key,
      minVersion: eff.minVersion ? "TLSv" + eff.minVersion : undefined,
      maxVersion: eff.maxVersion ? "TLSv" + eff.maxVersion : undefined,
      ciphers: eff.ciphers ?? undefined,
      ciphersuites: eff.ciphersuites ?? undefined,
      sigalgs: eff.sigalgs ?? undefined,
      groups: nodeGroups.length ? nodeGroups.join(":") : undefined };
    return { req, hello };
  };
  const ja3String = (info) => [771, info.ciphers.join("-"),
    info.extensions.join("-"), info.curves.join("-"),
    info.pointFormats.join("-")].join(",");
  const ja4 = (info) => {
    const ver = Math.max(0x303, ...info.supportedVersions);
    const verCode = { 0x304: "13", 0x303: "12", 0x302: "11",
                      0x301: "10" }[ver] ?? "00";
    const hash12 = (s) => createHash("sha256").update(s)
      .digest("hex").slice(0, 12);
    const hex4 = (v) => v.toString(16).padStart(4, "0");
    const cipherPart = info.ciphers.length === 0 ? "000000000000"
      : hash12([...info.ciphers].sort((a, b) => a - b).map(hex4).join(","));
    const exts = info.extensions.filter((e) => e !== 0 && e !== 16);
    let extPart = "000000000000";
    if (exts.length || info.sigalgs.length) {
      let input = [...exts].sort((a, b) => a - b).map(hex4).join(",");
      if (info.sigalgs.length)
        input += "_" + info.sigalgs.map(hex4).join(",");
      extPart = hash12(input);
    }
    const cc = Math.min(info.ciphers.length, 99);
    const ec = Math.min(info.extensions.length, 99);
    const a = info.alpnFirst !== "\0" ? info.alpnFirst : "0";
    const l = info.alpnLast !== "\0" ? info.alpnLast : "0";
    return `t${verCode}${info.hasSni ? "d" : "i"}` +
      `${String(cc).padStart(2, "0")}${String(ec).padStart(2, "0")}` +
      `${a}${l}_${cipherPart}_${extPart}`;
  };
  const tlsShapedConnect = (kind) => (...a) => {
    // connect: host,len,port,profile,plen,out
    // start_tls: fd,host,len,profile,plen,out
    const out = a[5];
    if (out === 0n) return -22n;
    storeU64(out, 0n);
    const hostIdx = kind === "start" ? 1 : 0;
    const hostLen = Number(a[hostIdx + 1]);
    const profileLen = Number(a[4]);
    if (a[hostIdx] === 0n || hostLen <= 0 || profileLen < 0 ||
        (a[3] === 0n && profileLen > 0))
      return -22n;
    const host = memStr(a[hostIdx], a[hostIdx + 1]);
    const profile = profileLen === 0 ? "" : memStr(a[3], a[4]);
    const resolved = shapedResolve(profile);
    if (resolved.code !== undefined) return resolved.code;
    const shaped = shapedReq(host, resolved.eff);
    if (shaped.code !== undefined) return shaped.code;
    let code;
    if (kind === "start") {
      const raw = Number(a[0]);
      if (raw < 0) return -22n;
      const s = rawFds.get(raw) ?? streams.get(raw);
      if (!s || s.id === undefined) return -22n;
      rawFds.delete(raw);
      streams.delete(raw);
      code = tlsDial("tls_upgrade", host, 0, s.id, shaped.req, out);
    } else {
      const port = Number(a[2]);
      if (port <= 0 || port > 65535) return -22n;
      code = tlsDial("tls_connect", host, port, undefined, shaped.req, out);
    }
    if (code === 0n) {
      const h = Number(loadU64(out));
      const conn = tlsConns.get(h);
      if (conn) conn.hello = shaped.hello;
    }
    return code;
  };
  const tlsShapedJson = (kind) => (h, out) => {
    if (out === 0n) return -22n;
    storeU64(out, 0n);
    const s = tlsConns.get(Number(h));
    if (!s) return -22n;
    if (kind === "session") return -1n;
    const text = kind === "negotiated" ? negotiatedJson(s, true)
                                       : peerChainJson(s.certs);
    storeU64(out, BigInt(probeAlloc("tls_shaped", text)));
    return 0n;
  };
  const tlsShapedHello = (kind) => (h, buf, cap, outLen) => {
    if (outLen === 0n) return -22n;
    const s = tlsConns.get(Number(h));
    if (!s || !s.hello) return -22n;
    const text = kind === "ja3"
      ? createHash("md5").update(ja3String(s.hello)).digest("hex")
      : kind === "ja3_string" ? ja3String(s.hello) : ja4(s.hello);
    const capN = Number(cap);
    if (capN < 0) return -22n;
    if (capN > 0 && buf === 0n) return -22n;
    storeU64(outLen, BigInt(Buffer.byteLength(text)));
    if (capN === 0) return 0n;
    const bytes = Buffer.from(text, "utf8");
    H.writeMem(buf, bytes.subarray(0, capN));
    return capN < bytes.length ? 9n : 0n;
  };
  Object.assign(builtEnv, {
    sa_std_tls_shaped_supported: tlsSupported,
    sa_std_tls_shaped_buffer_data: tlsBufferData("shaped"),
    sa_std_tls_shaped_buffer_len: tlsBufferLen("shaped"),
    sa_std_tls_shaped_buffer_free: tlsBufferFree("shaped"),
    sa_std_tls_shaped_connect: tlsShapedConnect("connect"),
    sa_std_tls_shaped_start_tls: tlsShapedConnect("start"),
    sa_std_tls_shaped_read: tlsReadWrite("client", true),
    sa_std_tls_shaped_write: tlsReadWrite("client", false),
    sa_std_tls_shaped_close: tlsCloseConn(tlsConns),
    sa_std_tls_shaped_negotiated_json: tlsShapedJson("negotiated"),
    sa_std_tls_shaped_peer_cert_chain_json: tlsShapedJson("peer"),
    sa_std_tls_shaped_session_blob: tlsShapedJson("session"),
    sa_std_tls_shaped_hello_ja3: tlsShapedHello("ja3"),
    sa_std_tls_shaped_hello_ja3_string: tlsShapedHello("ja3_string"),
    sa_std_tls_shaped_hello_ja4: tlsShapedHello("ja4"),
  });

}
function netChunk8(H, S, env, builtEnv) {
  const { memBytes, memStr, hostAlloc, storeU64, storeU32, loadU64, allocHandle, callEntry, sleepMs, probeAlloc, probeEntry, probeDelete, packSettings, fsFiles, FS, noteErrno } = H;
  const { closeConn, myFmtG17, readMore, readerOf, storePtrLen, streamWriteAll } = S;
  // ---- unit 51: sa_mysql family (wire protocol v10 client) ----
  // Semantics mirror interp mysql dispatch: status 0 ok, -1
  // unsupported (local infile), -5 io, -22 invalid, -101 server
  // ERR (errno/sqlstate/message recorded on the conn), -102
  // protocol/dead, -103 caching_sha2 full auth, -104 unsupported
  // auth plugin; out handle slots zeroed first where interp does,
  // and a failed connect still registers the (dead) conn handle
  // so errno/version/connection_id stay readable. Real TCP rides
  // the bridge worker stream ops; interp's 10s socket timeouts
  // become a 10s cap per bridge read.
  const myConns = new Map();    // h -> conn
  const myStmts = new Map();    // h -> stmt (51c)
  const myResults = new Map();  // h -> result (51b)
  const MY_PROTO = { my: "proto" };
  const MY_SERVER = { my: "server" };
  const MY_UNSUPPORTED = { my: "unsupported" };
  const MY_IO = { my: "io" };
  const myInt = (v) => Number(BigInt.asIntN(63, v));
  const mySlice = (ptr, len) => {
    const n = myInt(len);
    if (n < 0 || (n > 0 && ptr === 0n)) return null;
    return memBytes(ptr, n);
  };
  const myOutStr = (buf, ptrOut, lenOut) => {
    if (ptrOut === 0n || lenOut === 0n) return -22n;
    storePtrLen(ptrOut, lenOut, buf);
    return 0n;
  };
  const myReadExact = (c, n) => {
    const r = readerOf(c.id);
    while (r.buf.length < n) {
      let more;
      try { more = readMore(c.id, 10000); } catch { throw MY_IO; }
      if (!more) throw MY_IO;
    }
    const out = r.buf.subarray(0, n);
    r.buf = r.buf.subarray(n);
    return out;
  };
  const myWritePacket = (c, payload) => {
    let rest = payload;
    for (;;) {
      const chunk = Math.min(rest.length, 0xffffff);
      const hdr = Buffer.alloc(4);
      hdr.writeUIntLE(chunk, 0, 3);
      hdr[3] = c.seq;
      c.seq = (c.seq + 1) & 0xff;
      try {
        streamWriteAll(c.id, hdr);
        if (chunk > 0) streamWriteAll(c.id, rest.subarray(0, chunk));
      } catch { throw MY_IO; }
      rest = rest.subarray(chunk);
      if (chunk !== 0xffffff) break;
    }
  };
  const myReadPacket = (c) => {
    const parts = [];
    for (;;) {
      const hdr = myReadExact(c, 4);
      const len = hdr.readUIntLE(0, 3);
      if (hdr[3] !== c.seq) { c.dead = true; throw MY_PROTO; }
      c.seq = (c.seq + 1) & 0xff;
      parts.push(myReadExact(c, len));
      if (len !== 0xffffff) break;
    }
    return Buffer.concat(parts);
  };
  const myRecordError = (c, p) => {
    if (p.length < 3) {
      c.errno = 0; c.sqlstate = "HY000"; c.errmsg = Buffer.alloc(0);
      return;
    }
    c.errno = p[1] | (p[2] << 8);
    if (p.length >= 9 && p[3] === 0x23) {
      const st = p.subarray(4, 9).toString("latin1");
      const valid = st !== "00000" && /^[0-9A-Z]{5}$/.test(st);
      c.sqlstate = valid ? st : "HY000";
      c.errmsg = p.subarray(9);
    } else {
      c.sqlstate = "HY000";
      c.errmsg = p.length > 3 && p[3] === 0x23
        ? Buffer.alloc(0) : p.subarray(3);
    }
  };
  const myClearError = (c) => {
    c.errno = 0; c.sqlstate = "00000"; c.errmsg = Buffer.alloc(0);
  };
  const myAuthToken = (plugin, password, salt) => {
    if (password.length === 0) return Buffer.alloc(0);
    const digest = (algo, parts) => {
      const h = createHash(algo);
      for (const part of parts) h.update(part);
      return h.digest();
    };
    if (plugin === "mysql_native_password") {
      const s1 = digest("sha1", [password]);
      const s2 = digest("sha1", [s1]);
      const mask = digest("sha1", [salt, s2]);
      return Buffer.from(s1.map((x, i) => x ^ mask[i]));
    }
    const s1 = digest("sha256", [password]);
    const s2 = digest("sha256", [s1]);
    const mask = digest("sha256", [s2, salt]);
    return Buffer.from(s1.map((x, i) => x ^ mask[i]));
  };
  Object.assign(builtEnv, {
    sa_mysql_supported(out) {
      if (out === 0n) return -22n;
      storeU32(out, 1);
      return 0n;
    },
    sa_mysql_connect(hptr, hlen, portV, uptr, ulen, pptr, plen,
                     dptr, dlen, out) {
      if (out === 0n) return -22n;
      storeU64(out, 0n);
      const port = myInt(portV);
      const host = mySlice(hptr, hlen), user = mySlice(uptr, ulen);
      const password = mySlice(pptr, plen), database = mySlice(dptr, dlen);
      if (!host || !user || !password || !database ||
          host.length === 0 || user.length === 0 ||
          host.includes(0) || user.includes(0) || database.includes(0) ||
          port <= 0 || port > 65535)
        return -22n;
      const c = { id: null, dead: true, seq: 0, version: Buffer.alloc(0),
                  connId: 0, status: 0, errno: 0, sqlstate: "00000",
                  errmsg: Buffer.alloc(0) };
      const h = allocHandle();
      myConns.set(h, c);
      storeU64(out, BigInt(h));
      try {
        const r = rpc({ op: "connect",
                        host: host.toString("utf8"), port }, 10000);
        if (r.error) throw MY_IO;
        c.id = r.id;
        c.dead = false;
        c.seq = 0;
        const hs = myReadPacket(c);
        if (hs.length > 0 && hs[0] === 0xff) {
          myRecordError(c, hs);
          c.dead = true;
          return -101n;
        }
        // parse HandshakeV10 (interp order/bounds)
        let pos = 1;
        const verEnd = hs.indexOf(0, pos);
        if (verEnd < 0) throw MY_PROTO;
        c.version = hs.subarray(pos, verEnd);
        pos = verEnd + 1;
        if (pos + 31 > hs.length) throw MY_PROTO;
        c.connId = hs.readUInt32LE(pos);
        pos += 4;
        const salt1 = hs.subarray(pos, pos + 8);
        pos += 9;
        const capLo = hs.readUInt16LE(pos);
        pos += 2 + 1 + 2;
        const capHi = hs.readUInt16LE(pos);
        pos += 2;
        const caps = capLo | (capHi << 16);
        const authDataLen = hs[pos];
        pos += 1 + 10;
        const part2Len = (caps & 0x8000) !== 0
          ? Math.max(13, authDataLen > 8 ? authDataLen - 8 : 0) : 0;
        if (pos + part2Len > hs.length) throw MY_PROTO;
        const copy2 = Math.min(part2Len, 12);
        const eff2 = copy2 > 0 && hs[pos + copy2 - 1] === 0
          ? copy2 - 1 : copy2;
        let salt = Buffer.concat([salt1, hs.subarray(pos, pos + eff2)]);
        pos += part2Len;
        let plugin = "mysql_native_password";
        if ((caps & 0x80000) !== 0 && pos < hs.length) {
          const e = hs.indexOf(0, pos);
          plugin = hs.subarray(pos, e < 0 ? hs.length : e)
            .toString("latin1");
        }
        if (plugin !== "mysql_native_password" &&
            plugin !== "caching_sha2_password") {
          c.dead = true;
          return -104n;
        }
        const baseCaps =
          (0x1 | 0x4 | 0x200 | 0x2000 | 0x8000 | 0x80000) & caps;
        const outCaps = baseCaps | 0x200 | 0x8000 | 0x80000 |
          (database.length > 0 ? 0x8 : 0);
        const token = myAuthToken(plugin, password, salt);
        const head = Buffer.alloc(32);
        head.writeUInt32LE(outCaps >>> 0, 0);
        head[8] = 45;
        myWritePacket(c, Buffer.concat([
          head, user, Buffer.from([0, token.length]), token,
          ...(database.length > 0
              ? [database, Buffer.from([0])] : []),
          Buffer.from(plugin + "\0", "latin1"),
        ]));
        let switched = false, fastDone = false, msgs = 0;
        for (;;) {
          if (++msgs > 8) throw MY_PROTO;
          const resp = myReadPacket(c);
          if (resp.length === 0) throw MY_PROTO;
          if (resp[0] === 0x00) return 0n;
          if (resp[0] === 0xff) {
            myRecordError(c, resp);
            return -101n;
          }
          if (resp[0] === 0xfe) {
            if (switched) throw MY_PROTO;
            switched = true;
            const nameEnd = resp.indexOf(0, 1);
            if (nameEnd < 0) throw MY_PROTO;
            const name = resp.subarray(1, nameEnd).toString("latin1");
            if (name !== "mysql_native_password" &&
                name !== "caching_sha2_password") {
              c.dead = true;
              return -104n;
            }
            plugin = name;
            let ns = resp.subarray(nameEnd + 1);
            if (ns.length > 0 && ns[ns.length - 1] === 0)
              ns = ns.subarray(0, ns.length - 1);
            if (ns.length > 20) throw MY_PROTO;
            salt = ns;
            myWritePacket(c, myAuthToken(plugin, password, salt));
            continue;
          }
          if (resp[0] === 0x01) {
            if (plugin !== "caching_sha2_password" || resp.length < 2)
              throw MY_PROTO;
            if (resp[1] === 0x03) {
              if (fastDone) throw MY_PROTO;
              fastDone = true;
              continue;
            }
            if (resp[1] === 0x04) {
              c.dead = true;
              return -103n;
            }
            throw MY_PROTO;
          }
          throw MY_PROTO;
        }
      } catch (e) {
        c.dead = true;
        return e === MY_PROTO ? -102n : -5n;
      }
    },
    sa_mysql_close(h) {
      const c = myConns.get(Number(h));
      if (!c) return -22n;
      if (!c.dead && c.id !== null) {
        c.seq = 0;
        try { myWritePacket(c, Buffer.from([0x01])); } catch {}
      }
      if (c.id !== null) closeConn(c.id);
      myConns.delete(Number(h));
      for (const [k, st] of myStmts)
        if (st.conn === Number(h)) myStmts.delete(k);
      for (const [k, r] of myResults)
        if (r.conn === Number(h)) myResults.delete(k);
      return 0n;
    },
    sa_mysql_ping(h) {
      const c = myConns.get(Number(h));
      if (!c) return -22n;
      if (c.dead) return -102n;
      myClearError(c);
      try {
        c.seq = 0;
        myWritePacket(c, Buffer.from([0x0e]));
        const pkt = myReadPacket(c);
        if (pkt.length > 0 && pkt[0] === 0xff) {
          myRecordError(c, pkt);
          return -101n;
        }
        if (pkt.length === 0 || pkt[0] !== 0x00) {
          c.dead = true;
          return -102n;
        }
        return 0n;
      } catch (e) {
        c.dead = true;
        return e === MY_PROTO ? -102n : -5n;
      }
    },
    sa_mysql_errno(h) {
      const c = myConns.get(Number(h));
      return BigInt(c ? c.errno : 0);
    },
    sa_mysql_sqlstate(h, ptrOut, lenOut) {
      const c = myConns.get(Number(h));
      if (!c) return -22n;
      return myOutStr(Buffer.from(c.sqlstate, "latin1"), ptrOut, lenOut);
    },
    sa_mysql_error_message(h, ptrOut, lenOut) {
      const c = myConns.get(Number(h));
      if (!c) return -22n;
      return myOutStr(c.errmsg, ptrOut, lenOut);
    },
    sa_mysql_server_version(h, ptrOut, lenOut) {
      const c = myConns.get(Number(h));
      if (!c) return -22n;
      return myOutStr(c.version, ptrOut, lenOut);
    },
    sa_mysql_connection_id(h) {
      const c = myConns.get(Number(h));
      return BigInt(c ? c.connId : 0);
    },
  });

  // unit 51b: query + result set (text rows; binary rows in 51c
  // execute share myReadResult/myDecodeBinary)
  const myLenenc = (s, pos) => {
    if (pos >= s.length) throw MY_PROTO;
    const b = s[pos];
    if (b < 0xfb) return [BigInt(b), pos + 1, false];
    if (b === 0xfb) return [0n, pos + 1, true];
    if (b === 0xfc) {
      if (pos + 3 > s.length) throw MY_PROTO;
      return [BigInt(s.readUInt16LE(pos + 1)), pos + 3, false];
    }
    if (b === 0xfd) {
      if (pos + 4 > s.length) throw MY_PROTO;
      return [BigInt(s.readUIntLE(pos + 1, 3)), pos + 4, false];
    }
    if (pos + 9 > s.length) throw MY_PROTO;
    return [s.readBigUInt64LE(pos + 1), pos + 9, false];
  };
  const myLenencBytes = (s, pos) => {
    const [n, np, isNull] = myLenenc(s, pos);
    if (isNull) throw MY_PROTO;
    const len = myInt(n);
    if (len < 0 || np + len > s.length) throw MY_PROTO;
    return [s.subarray(np, np + len), np + len];
  };
  const myPutLenenc = (v) => {
    // v: BigInt (bind byte length in 51c)
    if (v < 251n) return Buffer.from([Number(v)]);
    if (v < 65536n) {
      const b = Buffer.alloc(3);
      b[0] = 0xfc; b.writeUInt16LE(Number(v), 1);
      return b;
    }
    if (v < 16777216n) {
      const b = Buffer.alloc(4);
      b[0] = 0xfd; b.writeUIntLE(Number(v), 1, 3);
      return b;
    }
    const b = Buffer.alloc(9);
    b[0] = 0xfe; b.writeBigUInt64LE(BigInt.asUintN(64, v), 1);
    return b;
  };
  const myIsEof = (p) => p.length >= 1 && p[0] === 0xfe && p.length < 9;
  const myParseOk = (p) => {
    if (p.length === 0 || p[0] !== 0x00) throw MY_PROTO;
    const [affected, pos1] = myLenenc(p, 1);
    const [insertId, pos] = myLenenc(p, pos1);
    const [status, warnings] = p.length - pos >= 4
      ? [p.readUInt16LE(pos), p.readUInt16LE(pos + 2)] : [0, 0];
    return [affected, insertId, status, warnings];
  };
  const myParseColumn = (p) => {
    let pos = 0;
    const skip = () => { pos = myLenencBytes(p, pos)[1]; };
    skip(); skip(); skip(); skip();
    const [name, np] = myLenencBytes(p, pos);
    pos = np;
    skip();
    pos = myLenenc(p, pos)[1];
    if (pos + 12 > p.length) throw MY_PROTO;
    return [name, p[pos + 6], p.readUInt16LE(pos + 7)];
  };
  // OCaml Printf "%.17g"
  // myFmtG17 moved to makeNetEnv prelude (unit 100c)
  const myDecodeBinary = (col, p, pos) => {
    const [, typeCode, flags] = col;
    const unsigned = (flags & 0x20) !== 0;
    const take = (n) => {
      if (pos + n > p.length) throw MY_PROTO;
      return p.subarray(pos, pos + n);
    };
    const le = (n) => {
      const s = take(n);
      let v = 0n;
      for (let i = n - 1; i >= 0; i--) v = (v << 8n) | BigInt(s[i]);
      return v;
    };
    const fmtInt = (bits) => {
      let v = le(bits / 8);
      if (!unsigned) v = BigInt.asIntN(bits, v);
      // interp Int64.to_string: unsigned 64 wraps signed
      return [BigInt.asIntN(64, v).toString(), pos + bits / 8];
    };
    const fracTrim = (micros) => {
      if (micros === 0) return "";
      let s = "." + String(micros).padStart(6, "0");
      while (s.length > 1 && s.endsWith("0")) s = s.slice(0, -1);
      return s;
    };
    const pad = (n, w) => String(n).padStart(w, "0");
    switch (typeCode) {
      case 1: return fmtInt(8);
      case 2: return fmtInt(16);
      case 13: return [le(2).toString(), pos + 2];
      case 3: case 9: return fmtInt(32);
      case 8: return fmtInt(64);
      case 4: {
        const v = le(4);
        const buf = Buffer.alloc(4);
        buf.writeUInt32LE(Number(v));
        return [myFmtG17(buf.readFloatLE(0)), pos + 4];
      }
      case 5: {
        const buf = Buffer.alloc(8);
        buf.writeBigUInt64LE(le(8));
        return [myFmtG17(buf.readDoubleLE(0)), pos + 8];
      }
      case 10: {
        if (pos >= p.length) throw MY_PROTO;
        const n = p[pos], b = take(1 + n);
        if (n === 0) return ["0000-00-00", pos + 1];
        if (n < 4) throw MY_PROTO;
        return [`${pad(b.readUInt16LE(1), 4)}-${pad(b[3], 2)}-${pad(b[4], 2)}`,
                pos + 1 + n];
      }
      case 12: case 7: {
        if (pos >= p.length) throw MY_PROTO;
        const n = p[pos], b = take(1 + n);
        if (n === 0) return ["0000-00-00 00:00:00", pos + 1];
        if (n < 4) throw MY_PROTO;
        const year = b.readUInt16LE(1);
        if (n < 7)
          return [`${pad(year, 4)}-${pad(b[3], 2)}-${pad(b[4], 2)} 00:00:00`,
                  pos + 1 + n];
        const micros = n >= 11 ? b.readUInt32LE(8) : 0;
        return [`${pad(year, 4)}-${pad(b[3], 2)}-${pad(b[4], 2)} ` +
                `${pad(b[5], 2)}:${pad(b[6], 2)}:${pad(b[7], 2)}` +
                fracTrim(micros), pos + 1 + n];
      }
      case 11: {
        if (pos >= p.length) throw MY_PROTO;
        const n = p[pos], b = take(1 + n);
        if (n === 0) return ["00:00:00", pos + 1];
        if (n < 8) throw MY_PROTO;
        const days = b.readUInt32LE(2);
        const hours = days * 24 + b[6];
        const micros = n >= 12 ? b.readUInt32LE(9) : 0;
        return [`${b[1] !== 0 ? "-" : ""}${hours}:${pad(b[7], 2)}:` +
                `${pad(b[8], 2)}${fracTrim(micros)}`, pos + 1 + n];
      }
      default: {
        const [v, np] = myLenencBytes(p, pos);
        return [v, np];
      }
    }
  };
  const myReadResult = (c, first, binaryRows) => {
    if (first.length === 0) throw MY_PROTO;
    if (first[0] === 0xff) {
      myRecordError(c, first);
      throw MY_SERVER;
    }
    const r = { conn: 0, cols: [], rows: [], cursor: 0, hasSet: false,
                affected: 0n, insert: 0n, warnings: 0, status: 0 };
    if (first[0] === 0x00) {
      const [affected, insertId, status, warnings] = myParseOk(first);
      r.affected = affected;
      r.insert = insertId;
      r.status = status;
      r.warnings = warnings;
      c.status = status;
      return r;
    }
    if (first[0] === 0xfb) {
      c.dead = true;
      throw MY_UNSUPPORTED;
    }
    const [colCountV, , isNull] = myLenenc(first, 0);
    if (isNull) throw MY_PROTO;
    const colCount = myInt(colCountV);
    if (colCount < 0 || colCount > 4096) throw MY_PROTO;
    r.hasSet = true;
    for (let i = 0; i < colCount; i++) {
      const pkt = myReadPacket(c);
      if (pkt.length > 0 && pkt[0] === 0xff) {
        myRecordError(c, pkt);
        throw MY_SERVER;
      }
      r.cols.push(myParseColumn(pkt));
    }
    {
      const pkt = myReadPacket(c);
      if (pkt.length > 0 && pkt[0] === 0xff) {
        myRecordError(c, pkt);
        throw MY_SERVER;
      }
      if (!myIsEof(pkt)) throw MY_PROTO;
    }
    for (;;) {
      const pkt = myReadPacket(c);
      if (pkt.length === 0) throw MY_PROTO;
      if (pkt[0] === 0xff) {
        myRecordError(c, pkt);
        throw MY_SERVER;
      }
      if (myIsEof(pkt)) {
        if (pkt.length >= 5) {
          r.warnings = pkt.readUInt16LE(1);
          r.status = pkt.readUInt16LE(3);
          c.status = r.status;
        }
        break;
      }
      let row;
      if (binaryRows) {
        if (pkt[0] !== 0x00) throw MY_PROTO;
        const bitmapLen = Math.floor((colCount + 7 + 2) / 8);
        if (pkt.length < 1 + bitmapLen) throw MY_PROTO;
        let pos = 1 + bitmapLen;
        row = r.cols.map((col, i) => {
          const bitpos = i + 2;
          const isNull =
            ((pkt[1 + Math.floor(bitpos / 8)] >> (bitpos % 8)) & 1) === 1;
          if (isNull) return null;
          const [v, np] = myDecodeBinary(col, pkt, pos);
          pos = np;
          return Buffer.isBuffer(v) ? v : Buffer.from(v, "utf8");
        });
      } else {
        let pos = 0;
        row = Array.from({ length: colCount }, () => {
          const [n, np, isNull] = myLenenc(pkt, pos);
          pos = np;
          if (isNull) return null;
          const len = myInt(n);
          if (len < 0 || pos + len > pkt.length) throw MY_PROTO;
          const v = pkt.subarray(pos, pos + len);
          pos += len;
          return v;
        });
      }
      r.rows.push(row);
    }
    return r;
  };
  const myRunCommand = (c, connHandle, payload, binaryRows) => {
    myClearError(c);
    c.seq = 0;
    myWritePacket(c, payload);
    const first = myReadPacket(c);
    const r = myReadResult(c, first, binaryRows);
    r.conn = connHandle;
    while ((r.status & 0x0008) !== 0) {
      const extraFirst = myReadPacket(c);
      const extra = myReadResult(c, extraFirst, binaryRows);
      r.status = extra.status;
    }
    const h = allocHandle();
    myResults.set(h, r);
    return h;
  };
  const myCmdError = (c, e) => {
    if (e === MY_SERVER) return -101n;
    if (e === MY_UNSUPPORTED) return -1n;
    c.dead = true;
    return e === MY_PROTO ? -102n : -5n;
  };
  Object.assign(builtEnv, {
    sa_mysql_query(h, sptr, slen, out) {
      if (out === 0n) return -22n;
      storeU64(out, 0n);
      const c = myConns.get(Number(h));
      if (!c) return -22n;
      if (c.dead) return -102n;
      const sql = mySlice(sptr, slen);
      if (!sql || sql.length === 0 || sql.includes(0)) return -22n;
      try {
        const rh = myRunCommand(c, Number(h),
          Buffer.concat([Buffer.from([0x03]), sql]), false);
        storeU64(out, BigInt(rh));
        return 0n;
      } catch (e) { return myCmdError(c, e); }
    },
    sa_mysql_result_free(h) {
      if (!myResults.has(Number(h))) return -22n;
      myResults.delete(Number(h));
      return 0n;
    },
    sa_mysql_result_has_result_set(h) {
      const r = myResults.get(Number(h));
      return r && r.hasSet ? 1n : 0n;
    },
    sa_mysql_result_column_count(h) {
      const r = myResults.get(Number(h));
      return BigInt(r ? r.cols.length : 0);
    },
    sa_mysql_result_column_name(h, idx, ptrOut, lenOut) {
      const r = myResults.get(Number(h));
      if (!r) return -22n;
      const col = r.cols[myInt(idx)];
      if (!col) return -22n;
      return myOutStr(col[0], ptrOut, lenOut);
    },
    sa_mysql_result_column_type(h, idx) {
      const r = myResults.get(Number(h));
      if (!r) return 0xffffffffn;
      const col = r.cols[myInt(idx)];
      return col ? BigInt(col[1]) : 0xffffffffn;
    },
    sa_mysql_result_row_count(h) {
      const r = myResults.get(Number(h));
      return BigInt(r ? r.rows.length : 0);
    },
    sa_mysql_result_next(h, out) {
      const r = myResults.get(Number(h));
      if (!r) return -22n;
      if (out === 0n) return -22n;
      if (r.cursor >= r.rows.length) return 0n;
      storeU64(out, BigInt(r.cursor));
      r.cursor += 1;
      return 1n;
    },
    sa_mysql_result_value(h, rowV, colV, ptrOut, lenOut, nullOut) {
      const r = myResults.get(Number(h));
      if (!r) return -22n;
      if (ptrOut === 0n || lenOut === 0n || nullOut === 0n) return -22n;
      const row = r.rows[myInt(rowV)];
      if (!row) return -22n;
      const v = row[myInt(colV)];
      if (v === undefined) return -22n;
      if (v === null) {
        storePtrLen(ptrOut, lenOut, Buffer.alloc(0));
        storeU32(nullOut, 1);
      } else {
        storePtrLen(ptrOut, lenOut, v);
        storeU32(nullOut, 0);
      }
      return 0n;
    },
    sa_mysql_affected_rows(h) {
      const r = myResults.get(Number(h));
      return r ? BigInt.asIntN(64, r.affected) : 0n;
    },
    sa_mysql_last_insert_id(h) {
      const r = myResults.get(Number(h));
      return r ? BigInt.asIntN(64, r.insert) : 0n;
    },
    sa_mysql_result_warnings(h) {
      const r = myResults.get(Number(h));
      return BigInt(r ? r.warnings : 0);
    },
  });

  // unit 51c: prepare + stmt binds/execute/close (binary rows)
  const myBind = (kind) => (h, idx, v, vlen) => {
    const st = myStmts.get(Number(h));
    if (!st) return -22n;
    const i = myInt(idx);
    if (i < 0 || i >= st.binds.length) return -22n;
    let binding;
    if (kind === "null") binding = { kind };
    else if (kind === "bytes") {
      const s = mySlice(v, vlen);
      if (!s) return -22n;
      binding = { kind, v: s };
    } else binding = { kind, v };
    st.binds[i] = binding;
    return 0n;
  };
  Object.assign(builtEnv, {
    sa_mysql_prepare(h, sptr, slen, out) {
      if (out === 0n) return -22n;
      storeU64(out, 0n);
      const c = myConns.get(Number(h));
      if (!c) return -22n;
      if (c.dead) return -102n;
      const sql = mySlice(sptr, slen);
      if (!sql || sql.length === 0) return -22n;
      try {
        myClearError(c);
        c.seq = 0;
        myWritePacket(c, Buffer.concat([Buffer.from([0x16]), sql]));
        const first = myReadPacket(c);
        if (first.length === 0) throw MY_PROTO;
        if (first[0] === 0xff) {
          myRecordError(c, first);
          throw MY_SERVER;
        }
        if (first[0] !== 0x00 || first.length < 12) throw MY_PROTO;
        const stmtId = first.readUInt32LE(1);
        const numColumns = first.readUInt16LE(5);
        const numParams = first.readUInt16LE(7);
        const drainDefs = (n) => {
          for (let i = 0; i < n; i++) {
            const pkt = myReadPacket(c);
            if (pkt.length > 0 && pkt[0] === 0xff) {
              myRecordError(c, pkt);
              throw MY_SERVER;
            }
          }
          if (n > 0) {
            const pkt = myReadPacket(c);
            if (!myIsEof(pkt)) throw MY_PROTO;
          }
        };
        drainDefs(numParams);
        drainDefs(numColumns);
        const sh = allocHandle();
        myStmts.set(sh, { conn: Number(h), stmtId,
                          binds: Array.from({ length: numParams },
                                            () => ({ kind: "null" })) });
        storeU64(out, BigInt(sh));
        return 0n;
      } catch (e) {
        if (e === MY_SERVER) return -101n;
        c.dead = true;
        return e === MY_PROTO ? -102n : -5n;
      }
    },
    sa_mysql_stmt_bind_null: myBind("null"),
    sa_mysql_stmt_bind_i64: myBind("i64"),
    sa_mysql_stmt_bind_u64: myBind("u64"),
    sa_mysql_stmt_bind_f64: myBind("f64"),
    sa_mysql_stmt_bind_bytes: myBind("bytes"),
    sa_mysql_stmt_param_count(h) {
      const st = myStmts.get(Number(h));
      return BigInt(st ? st.binds.length : 0);
    },
    sa_mysql_stmt_execute(h, out) {
      if (out === 0n) return -22n;
      storeU64(out, 0n);
      const st = myStmts.get(Number(h));
      if (!st) return -22n;
      const c = myConns.get(st.conn);
      if (!c) return -22n;
      if (c.dead) return -102n;
      const n = st.binds.length;
      const head = Buffer.alloc(1 + 4 + 1 + 4);
      head[0] = 0x17;
      head.writeUInt32LE(st.stmtId, 1);
      head[5] = 0;
      head.writeUInt32LE(1, 6);
      const bitmap = Buffer.alloc(Math.floor((n + 7) / 8));
      st.binds.forEach((b, i) => {
        if (b.kind === "null")
          bitmap[Math.floor(i / 8)] |= 1 << (i % 8);
      });
      const types = [];
      const values = [];
      for (const b of st.binds) {
        const [t, unsigned] =
          b.kind === "null" ? [6, 0]
          : b.kind === "i64" ? [8, 0]
          : b.kind === "u64" ? [8, 0x80]
          : b.kind === "f64" ? [5, 0] : [253, 0];
        types.push(Buffer.from([t, unsigned]));
        if (b.kind === "i64" || b.kind === "u64") {
          const buf = Buffer.alloc(8);
          buf.writeBigUInt64LE(BigInt.asUintN(64, b.v));
          values.push(buf);
        } else if (b.kind === "f64") {
          const buf = Buffer.alloc(8);
          buf.writeDoubleLE(b.v);
          values.push(buf);
        } else if (b.kind === "bytes") {
          values.push(myPutLenenc(BigInt(b.v.length)), b.v);
        }
      }
      try {
        const rh = myRunCommand(c, st.conn, Buffer.concat([
          head, bitmap, Buffer.from([0x01]), ...types, ...values,
        ]), true);
        storeU64(out, BigInt(rh));
        return 0n;
      } catch (e) { return myCmdError(c, e); }
    },
    sa_mysql_stmt_close(h) {
      const st = myStmts.get(Number(h));
      if (!st) return -22n;
      const c = myConns.get(st.conn);
      if (c && !c.dead) {
        c.seq = 0;
        const payload = Buffer.alloc(5);
        payload[0] = 0x19;
        payload.writeUInt32LE(st.stmtId, 1);
        try { myWritePacket(c, payload); } catch {}
      }
      myStmts.delete(Number(h));
      return 0n;
    },
  });

}
function netChunk9(H, S, env, builtEnv) {
  const { memBytes, memStr, hostAlloc, storeU64, storeU32, loadU64, allocHandle, callEntry, sleepMs, probeAlloc, probeEntry, probeDelete, packSettings, fsFiles, FS, noteErrno } = H;
  // ---- unit 43: sa_std_ssh family (client/sftp/server) ----
  // Semantics mirror interp ssh dispatch: status 0 ok, 1 invalid,
  // 2 bad handle, 3 not found, 4 access denied, 6 io, 7 net,
  // 8 unsupported, 9 truncated; out slots cleared first where
  // interp does; buffers behind family-tagged probe buffers
  // ("ssh"). Real SSH is tools/wasm_ssh_bridge.cjs in the bridge
  // worker (curve25519-sha256 + ssh-ed25519 + aes-gcm, same
  // algorithm set as interp ssh_transport).
  const sshClients = new Map();  // h -> worker id
  const sshBinds = new Map();
  const sshServerSessions = new Map();
  const sshChannels = new Map();
  const sshStrArg = (ptr, len, cap) => {
    if (ptr === 0n || len < 0n || len > BigInt(cap)) return null;
    return memBytes(ptr, len);
  };
  const sshPullAll = (pullId) => {
    const parts = [];
    let offset = 0;
    for (;;) {
      const r = rpc({ op: "ssh_pull", id: pullId, offset });
      if (r.error || r.status !== 0) break;
      const chunk = Buffer.from(r.data, "base64");
      parts.push(chunk);
      offset += chunk.length;
      if (offset >= r.total || chunk.length === 0) break;
    }
    rpc({ op: "ssh_pull_free", id: pullId });
    return Buffer.concat(parts);
  };
  const sshRegisterBuffer = (buf) => BigInt(probeAlloc("ssh", buf));
  Object.assign(builtEnv, {
    sa_std_ssh_supported(out) {
      if (out === 0n) return 1n;
      storeU32(out, 3);
      return 0n;
    },
    sa_std_ssh_buffer_data(h) {
      const e = probeEntry("ssh", h);
      return e ? hostAlloc(e.buf) : 0n;
    },
    sa_std_ssh_buffer_len(h) {
      const e = probeEntry("ssh", h);
      return BigInt(e ? e.buf.length : 0);
    },
    sa_std_ssh_buffer_free(h) {
      return probeEntry("ssh", h) && probeDelete(h) ? 0n : 2n;
    },
    sa_std_ssh_client_connect(hostPtr, hostLen, port, out) {
      if (out === 0n) return 1n;
      storeU64(out, 0n);
      if (hostPtr === 0n || hostLen < 0n || hostLen > 65536n
          || port < 1n || port > 65535n) return 1n;
      const r = rpc({ op: "ssh_connect",
        host: memStr(hostPtr, hostLen), port: Number(port) });
      if (r.error) return 7n;
      if (r.status !== 0) return BigInt(r.status);
      const h = allocHandle();
      sshClients.set(h, r.id);
      storeU64(out, BigInt(h));
      return 0n;
    },
    sa_std_ssh_hostkey_fingerprint(h, out, cap, outLen) {
      const id = sshClients.get(Number(h));
      if (id === undefined) return 2n;
      if (outLen === 0n) return 1n;
      const r = rpc({ op: "ssh_fingerprint", id });
      if (r.error || r.status !== 0) return 6n;
      const fp = Buffer.from(r.fp, "utf8");
      storeU64(outLen, BigInt(fp.length));
      if (cap < 0n || cap < BigInt(fp.length)) return 9n;
      if (out === 0n) return 1n;
      H.writeMem(out, fp);
      return 0n;
    },
    sa_std_ssh_auth_password(h, userPtr, userLen, passPtr, passLen) {
      const id = sshClients.get(Number(h));
      if (id === undefined) return 2n;
      const user = sshStrArg(userPtr, userLen, 65536);
      const password = sshStrArg(passPtr, passLen, 65536);
      if (user === null || password === null) return 1n;
      const r = rpc({ op: "ssh_auth_password", id,
        user: user.toString("base64"),
        password: password.toString("base64") });
      return r.error ? 4n : BigInt(r.status);
    },
    sa_std_ssh_auth_keyfile(h, userPtr, userLen, pubPtr, pubLen,
                            privPtr, privLen, passPtr, passLen) {
      const id = sshClients.get(Number(h));
      if (id === undefined) return 2n;
      const user = sshStrArg(userPtr, userLen, 65536);
      const privPath = sshStrArg(privPtr, privLen, 65536);
      if (user === null || privPath === null) return 1n;
      const passphrase = sshStrArg(passPtr, passLen, 65536);
      const r = rpc({ op: "ssh_auth_keyfile", id,
        user: user.toString("base64"),
        privPath: privPath.toString("utf8"),
        passphrase: passphrase === null ? "" : passphrase.toString("utf8") });
      return r.error ? 4n : BigInt(r.status);
    },
    sa_std_ssh_exec(h, cmdPtr, cmdLen, outStdout, outStderr, outExit) {
      const id = sshClients.get(Number(h));
      if (id === undefined) return 2n;
      if (cmdPtr === 0n) return 1n;
      if (outStdout === 0n || outStderr === 0n || outExit === 0n) return 1n;
      storeU64(outStdout, 0n);
      storeU64(outStderr, 0n);
      storeU32(outExit, -1);
      const command = sshStrArg(cmdPtr, cmdLen, 1024 * 1024);
      if (command === null) return 1n;
      const r = rpc({ op: "ssh_exec", id,
        command: command.toString("base64") });
      if (r.error || r.status !== 0) return 6n;
      storeU64(outStdout, sshRegisterBuffer(sshPullAll(r.outPull)));
      storeU64(outStderr, sshRegisterBuffer(sshPullAll(r.errPull)));
      storeU32(outExit, r.exit);
      return 0n;
    },
    sa_std_ssh_sftp_read(h, pathPtr, pathLen, out) {
      const id = sshClients.get(Number(h));
      if (id === undefined) return 2n;
      if (out === 0n) return 1n;
      storeU64(out, 0n);
      const path = sshStrArg(pathPtr, pathLen, 65536);
      if (path === null) return 1n;
      const r = rpc({ op: "ssh_sftp_read", id,
        path: path.toString("base64") });
      if (r.error || r.status !== 0) return 6n;
      storeU64(out, sshRegisterBuffer(sshPullAll(r.pull)));
      return 0n;
    },
    sa_std_ssh_sftp_write(h, pathPtr, pathLen, dataPtr, dataLen) {
      const id = sshClients.get(Number(h));
      if (id === undefined) return 2n;
      const path = sshStrArg(pathPtr, pathLen, 65536);
      const data = sshStrArg(dataPtr, dataLen, 64 * 1024 * 1024);
      if (path === null || data === null) return 1n;
      const begin = rpc({ op: "ssh_sftp_write_begin", id,
        path: path.toString("base64") });
      if (begin.error || begin.status !== 0) return 6n;
      let status = 0;
      for (let off = 0; off < data.length; off += CHUNK) {
        const r = rpc({ op: "ssh_sftp_write_chunk", id: begin.id,
          data: data.subarray(off, off + CHUNK).toString("base64") });
        if (r.error || r.status !== 0) { status = 6; break; }
      }
      rpc({ op: "ssh_sftp_write_end", id: begin.id });
      return BigInt(status);
    },
    sa_std_ssh_sftp_stat(h, pathPtr, pathLen, outSize, outIsDir) {
      const id = sshClients.get(Number(h));
      if (id === undefined) return 2n;
      if (pathPtr === 0n || outSize === 0n || outIsDir === 0n) return 1n;
      const path = sshStrArg(pathPtr, pathLen, 65536);
      if (path === null) return 1n;
      const r = rpc({ op: "ssh_sftp_stat", id,
        path: path.toString("base64") });
      if (r.error || r.status !== 0) return 3n;
      storeU64(outSize, BigInt(r.size));
      storeU32(outIsDir, r.isDir ? 1 : 0);
      return 0n;
    },
    sa_std_ssh_session_close(h) {
      const id = sshClients.get(Number(h));
      if (id === undefined) return 2n;
      sshClients.delete(Number(h));
      rpc({ op: "ssh_close", id });
      return 0n;
    },
    sa_std_ssh_server_listen(addrPtr, addrLen, port,
                             hkPtr, hkLen, out) {
      if (out === 0n) return 1n;
      storeU64(out, 0n);
      if (hkPtr === 0n || addrLen < 0n || addrLen > 65536n
          || hkLen < 0n || hkLen > 65536n
          || port < 0n || port > 65535n
          || (addrLen > 0n && addrPtr === 0n)) return 1n;
      const addr = addrLen === 0n ? "" : memStr(addrPtr, addrLen);
      const r = rpc({ op: "ssh_listen", addr, port: Number(port),
        hostkeyPath: memStr(hkPtr, hkLen) });
      if (r.error || r.status !== 0) return 6n;
      const h = allocHandle();
      sshBinds.set(h, r.id);
      storeU64(out, BigInt(h));
      return 0n;
    },
    sa_std_ssh_server_bind_close(h) {
      const id = sshBinds.get(Number(h));
      if (id === undefined) return 2n;
      sshBinds.delete(Number(h));
      rpc({ op: "ssh_bind_close", id });
      return 0n;
    },
    sa_std_ssh_server_accept(h, out) {
      if (out === 0n) return 1n;
      storeU64(out, 0n);
      const id = sshBinds.get(Number(h));
      if (id === undefined) return 2n;
      const r = rpc({ op: "ssh_accept", id });
      if (r.error || r.status !== 0) return 7n;
      const sh = allocHandle();
      sshServerSessions.set(sh, r.id);
      storeU64(out, BigInt(sh));
      return 0n;
    },
    sa_std_ssh_server_auth_next(h, outKind, outUser, outSecret, outState) {
      const id = sshServerSessions.get(Number(h));
      if (id === undefined) return 2n;
      if (outKind === 0n || outUser === 0n || outSecret === 0n
          || outState === 0n) return 1n;
      const r = rpc({ op: "ssh_auth_next", id });
      if (r.error) return 6n;
      if (r.status !== 0) return BigInt(r.status);
      storeU32(outKind, r.kind);
      storeU64(outUser,
        sshRegisterBuffer(Buffer.from(r.user, "base64")));
      storeU64(outSecret,
        sshRegisterBuffer(Buffer.from(r.secret, "base64")));
      storeU32(outState, r.state);
      return 0n;
    },
    sa_std_ssh_server_auth_accept(h) {
      const id = sshServerSessions.get(Number(h));
      if (id === undefined) return 2n;
      const r = rpc({ op: "ssh_auth_accept", id });
      return r.error ? 6n : BigInt(r.status);
    },
    sa_std_ssh_server_auth_deny(h) {
      const id = sshServerSessions.get(Number(h));
      if (id === undefined) return 2n;
      const r = rpc({ op: "ssh_auth_deny", id });
      return r.error ? 6n : BigInt(r.status);
    },
    sa_std_ssh_server_channel_accept(h, out) {
      if (out === 0n) return 1n;
      storeU64(out, 0n);
      const id = sshServerSessions.get(Number(h));
      if (id === undefined) return 2n;
      const r = rpc({ op: "ssh_channel_accept", id });
      if (r.error || r.status !== 0) return 6n;
      const ch = allocHandle();
      sshChannels.set(ch, r.id);
      storeU64(out, BigInt(ch));
      return 0n;
    },
    sa_std_ssh_server_channel_exec(h, outKind, outCommand) {
      const id = sshServerSessions.get(Number(h));
      if (id === undefined) return 2n;
      if (outKind === 0n || outCommand === 0n) return 1n;
      storeU64(outCommand, 0n);
      const r = rpc({ op: "ssh_channel_exec", id });
      if (r.error) return 6n;
      if (r.status !== 0) return BigInt(r.status);
      storeU32(outKind, r.kind);
      if (r.kind === 1)
        storeU64(outCommand,
          sshRegisterBuffer(Buffer.from(r.command, "base64")));
      return 0n;
    },
    sa_std_ssh_channel_write(h, stream, dataPtr, dataLen, outWritten) {
      const id = sshChannels.get(Number(h));
      if (id === undefined) return 2n;
      if (dataPtr === 0n || outWritten === 0n) return 1n;
      if (dataLen < 0n || dataLen > BigInt(64 * 1024 * 1024)) return 1n;
      const data = memBytes(dataPtr, dataLen);
      let written = 0;
      for (let off = 0; off < data.length; off += CHUNK) {
        const chunk = data.subarray(off, off + CHUNK);
        const r = rpc({ op: "ssh_channel_write", id,
          stream: Number(stream), data: chunk.toString("base64") });
        if (r.error || r.status !== 0) return 6n;
        written += r.n;
      }
      storeU64(outWritten, BigInt(written));
      return 0n;
    },
    sa_std_ssh_channel_read(h, stream, out, cap, outRead) {
      const id = sshChannels.get(Number(h));
      if (id === undefined) return 2n;
      if (out === 0n || outRead === 0n) return 1n;
      if (cap < 0n || cap > BigInt(64 * 1024 * 1024)) return 1n;
      const r = rpc({ op: "ssh_channel_read", id, cap: Number(cap) });
      if (r.error || r.status !== 0) return 6n;
      const data = Buffer.from(r.data, "base64");
      if (data.length > 0) H.writeMem(out, data);
      storeU64(outRead, BigInt(data.length));
      return 0n;
    },
    sa_std_ssh_channel_send_exit(h, code) {
      const id = sshChannels.get(Number(h));
      if (id === undefined) return 2n;
      const r = rpc({ op: "ssh_channel_send_exit", id, code: Number(code) });
      return r.error ? 6n : BigInt(r.status);
    },
    sa_std_ssh_channel_close(h) {
      const id = sshChannels.get(Number(h));
      if (id === undefined) return 2n;
      sshChannels.delete(Number(h));
      rpc({ op: "ssh_channel_close", id });
      return 0n;
    },
    sa_std_ssh_server_session_close(h) {
      const id = sshServerSessions.get(Number(h));
      if (id === undefined) return 2n;
      sshServerSessions.delete(Number(h));
      rpc({ op: "ssh_server_close", id });
      return 0n;
    },
  });
}
function netChunk10(H, S, env, builtEnv) {
  const { memBytes, memStr, hostAlloc, storeU64, storeU32, loadU64, allocHandle, callEntry, sleepMs, probeAlloc, probeEntry, probeDelete, packSettings, fsFiles, FS, noteErrno } = H;
  const { closeConn, myFmtG17, readMore, readerOf, streamWriteAll } = S;
  // ---- unit 54: sa_pg family (PostgreSQL wire v3 client) ----
  // Semantics mirror interp pg dispatch: status 0 ok, 1 invalid,
  // 2 unknown handle, 3 no result/no error/null cell, 6 io (exec/
  // execute), 7 protocol/dead (connect/prepare io too), 8
  // unsupported (ssl_mode!=0, auth method), 9 copy-out cap,
  // 12 server ErrorResponse (recorded on the conn). Failed
  // connect registers no handle (out stays 0). Real TCP rides
  // the bridge worker stream ops; interp SO_RCVTIMEO/SNDTIMEO
  // (timeout_ms, 0 -> 10000) becomes a per-read cap, and the
  // connect rpc is capped the same (interp connect blocks).
  const pgConns = new Map();   // h -> conn
  const pgStmts = new Map();   // h -> stmt (54b)
  const PG_PROTO = { pg: "proto" };
  const PG_SERVER = { pg: "server" };
  const PG_IO = { pg: "io" };
  const pgInt = (v) => Number(BigInt.asIntN(63, v));
  const pgSlice = (ptr, len) => {
    const n = pgInt(len);
    if (n < 0 || (n > 0 && ptr === 0n)) return null;
    return memBytes(ptr, n);
  };
  const pgCopyOut = (text, out, cap, lenPtr) => {
    if (lenPtr !== 0n) storeU64(lenPtr, BigInt(text.length));
    if (text.length > pgInt(cap)) return 9n;
    if (text.length === 0) return 0n;
    if (out === 0n) return 1n;
    H.writeMem(out, text);
    return 0n;
  };
  const pgReadExact = (c, n) => {
    const r = readerOf(c.id);
    while (r.buf.length < n) {
      let more;
      try { more = readMore(c.id, c.timeoutMs); } catch { throw PG_IO; }
      if (!more) throw PG_IO;
    }
    const out = r.buf.subarray(0, n);
    r.buf = r.buf.subarray(n);
    return out;
  };
  const pgSend = (c, kind, body) => {
    const head = Buffer.alloc(kind ? 5 : 4);
    let off = 0;
    if (kind) head[off++] = kind.charCodeAt(0);
    head.writeUInt32BE(body.length + 4, off);
    try {
      streamWriteAll(c.id, head);
      if (body.length) streamWriteAll(c.id, body);
    } catch { throw PG_IO; }
  };
  const pgReadMsg = (c) => {
    const head = pgReadExact(c, 5);
    const len = head.readInt32BE(1);
    if (len < 4 || len > (1 << 30)) { c.dead = true; throw PG_PROTO; }
    return [String.fromCharCode(head[0]), pgReadExact(c, len - 4)];
  };
  const pgCstrAt = (s, i) => {
    const j = s.indexOf(0, i);
    if (j < 0) throw PG_PROTO;
    return [s.subarray(i, j), j + 1];
  };
  const pgParseError = (body) => {
    let sev = Buffer.alloc(0), code = Buffer.alloc(0),
        msg = Buffer.alloc(0), det = Buffer.alloc(0);
    let i = 0;
    try {
      while (i < body.length && body[i] !== 0) {
        const kind = String.fromCharCode(body[i]);
        const [v, ni] = pgCstrAt(body, i + 1);
        i = ni;
        if (kind === "S") { if (sev.length === 0) sev = v; }
        else if (kind === "V") sev = v;
        else if (kind === "C") code = v;
        else if (kind === "M") msg = v;
        else if (kind === "D") det = v;
      }
    } catch (e) { if (e !== PG_PROTO) throw e; }
    return { sev, code, msg, det };
  };
  const pgParamStatus = (c, body) => {
    try {
      const [name, i] = pgCstrAt(body, 0);
      const [value] = pgCstrAt(body, i);
      if (name.toString("latin1") === "server_version")
        c.version = value;
    } catch (e) { if (e !== PG_PROTO) throw e; }
  };
  // Drain until ReadyForQuery; 0, or 12 on ErrorResponse.
  const pgDrain = (c, collect) => {
    let sawError = false;
    for (;;) {
      const [kind, body] = pgReadMsg(c);
      switch (kind) {
        case "Z":
          if (body.length === 1) c.txn = String.fromCharCode(body[0]);
          return sawError ? 12 : 0;
        case "T":
          if (collect) {
            if (body.length < 2) throw PG_PROTO;
            const count = body.readUInt16BE(0);
            let i = 2;
            const fields = [];
            for (let k = 0; k < count; k++) {
              const [name, ni] = pgCstrAt(body, i);
              i = ni;
              if (i + 18 > body.length) throw PG_PROTO;
              fields.push([name, body.readInt32BE(i + 6)]);
              i += 18;
            }
            c.fields = fields; c.rows = []; c.tag = Buffer.alloc(0);
            c.hasResult = true;
          }
          break;
        case "D":
          if (collect) {
            if (body.length < 2) throw PG_PROTO;
            const count = body.readUInt16BE(0);
            let i = 2;
            const row = [];
            for (let k = 0; k < count; k++) {
              if (i + 4 > body.length) throw PG_PROTO;
              const len = body.readInt32BE(i);
              i += 4;
              if (len === -1) row.push(null);
              else if (len < 0 || i + len > body.length)
                throw PG_PROTO;
              else { row.push(body.subarray(i, i + len)); i += len; }
            }
            c.rows.push(row);
          }
          break;
        case "C":
          if (collect) {
            c.tag = body.length > 0 && body[body.length - 1] === 0
              ? body.subarray(0, body.length - 1) : body;
            c.hasResult = true;
          }
          break;
        case "E":
          c.err = pgParseError(body); sawError = true; break;
        case "I":
          if (collect) {
            c.fields = []; c.rows = []; c.tag = Buffer.alloc(0);
            c.hasResult = true;
          }
          break;
        case "n": case "t": case "1": case "2": case "s":
        case "N": case "A": case "K":
          break;
        case "S": pgParamStatus(c, body); break;
        default: c.dead = true; throw PG_PROTO;
      }
    }
  };
  const pgConnOf = (h) => pgConns.get(Number(h));
  const pgResultConn = (h) => {
    const c = pgConnOf(h);
    return c && c.hasResult ? c : undefined;
  };
  const pgCell = (c, row, col) => {
    if (row < 0 || col < 0) return undefined;
    const r = c.rows[row];
    return r ? r[col] : undefined;
  };
  const pgSaslEscape = (s) =>
    Buffer.from(s.toString("latin1").replaceAll("=", "=3D")
      .replaceAll(",", "=2C"), "latin1");
  // Authenticate after startup: 0 ok, 8 unsupported, 12 server
  // error; throws PG_PROTO/PG_IO/PG_SERVER (scram e= attr).
  const pgAuthenticate = (c, user, password) => {
    let method = null, scramBare = null, scramNonce = "",
        expectedSig = null, verified = false;
    const sha256 = (parts) => {
      const h = createHash("sha256");
      for (const p of parts) h.update(p);
      return h.digest();
    };
    const hmac = (key, data) =>
      createHmac("sha256", key).update(data).digest();
    for (let n = 0; ; n++) {
      if (n > 32) throw PG_PROTO;
      const [kind, body] = pgReadMsg(c);
      if (kind === "E") { c.err = pgParseError(body); return 12; }
      if (kind === "S") { pgParamStatus(c, body); continue; }
      if (kind === "N") continue;
      if (kind !== "R") throw PG_PROTO;
      if (body.length < 4) throw PG_PROTO;
      const code = body.readInt32BE(0);
      if (code === 0) {
        if (expectedSig !== null && !verified) throw PG_PROTO;
        return 0;
      }
      if (code === 3) {
        if (method !== null) throw PG_PROTO;
        method = "clear";
        pgSend(c, "p", Buffer.concat([password, Buffer.from([0])]));
      } else if (code === 5) {
        if (method !== null) throw PG_PROTO;
        if (body.length < 8) throw PG_PROTO;
        method = "md5";
        const salt = body.subarray(4, 8);
        const hex = (parts) => {
          const h = createHash("md5");
          for (const p of parts) h.update(p);
          return h.digest("hex");
        };
        const inner = hex([password, user]);
        const resp = "md5" + hex([Buffer.from(inner, "latin1"), salt]);
        pgSend(c, "p", Buffer.from(resp + "\0", "latin1"));
      } else if (code === 10) {
        if (method !== null) throw PG_PROTO;
        const mechs = body.subarray(4).toString("latin1")
          .split("\0");
        if (!mechs.includes("SCRAM-SHA-256")) return 8;
        method = "sasl";
        scramNonce = randomBytes(18).toString("base64");
        scramBare = Buffer.concat([
          Buffer.from("n=", "latin1"), pgSaslEscape(user),
          Buffer.from(",r=" + scramNonce, "latin1")]);
        const first = Buffer.concat([
          Buffer.from("n,,", "latin1"), scramBare]);
        const lenBuf = Buffer.alloc(4);
        lenBuf.writeUInt32BE(first.length, 0);
        pgSend(c, "p", Buffer.concat([
          Buffer.from("SCRAM-SHA-256\0", "latin1"), lenBuf, first]));
      } else if (code === 11) {
        if (method !== "sasl") throw PG_PROTO;
        const serverFirst = body.subarray(4);
        let serverNonce = "", saltB64 = "", iterations = 0;
        for (const part of serverFirst.toString("latin1").split(",")) {
          if (part.length < 2 || part[1] !== "=") throw PG_PROTO;
          const v = part.slice(2);
          if (part[0] === "r") serverNonce = v;
          else if (part[0] === "s") saltB64 = v;
          else if (part[0] === "i") {
            if (!/^[+-]?[0-9][0-9_]*$/.test(v)) throw PG_PROTO;
            iterations = Number(v.replaceAll("_", ""));
          }
          else if (part[0] === "e") throw PG_SERVER;
          else throw PG_PROTO;
        }
        if (serverNonce === "" || saltB64 === "" ||
            iterations === 0 || iterations > 1000000 ||
            serverNonce.length < scramNonce.length ||
            serverNonce.slice(0, scramNonce.length) !== scramNonce)
          throw PG_PROTO;
        if (!/^[A-Za-z0-9+/]*={0,2}$/.test(saltB64) ||
            saltB64.length % 4 !== 0) throw PG_PROTO;
        const salt = Buffer.from(saltB64, "base64");
        if (salt.length > 64) throw PG_PROTO;
        const salted = pbkdf2Sync(password, salt, iterations, 32,
                                   "sha256");
        const clientKey = hmac(salted, "Client Key");
        const storedKey = sha256([clientKey]);
        const withoutProof = "c=biws,r=" + serverNonce;
        const authMsg = Buffer.concat([
          scramBare, Buffer.from(",", "latin1"), serverFirst,
          Buffer.from("," + withoutProof, "latin1")]);
        const clientSig = hmac(storedKey, authMsg);
        const proof = Buffer.from(
          clientKey.map((x, i) => x ^ clientSig[i]));
        const serverKey = hmac(salted, "Server Key");
        expectedSig = hmac(serverKey, authMsg);
        pgSend(c, "p", Buffer.from(
          withoutProof + ",p=" + proof.toString("base64"), "latin1"));
      } else if (code === 12) {
        if (method !== "sasl") throw PG_PROTO;
        const serverFinal = body.subarray(4).toString("latin1");
        if (serverFinal.length < 2 || serverFinal[1] !== "=" ||
            serverFinal.includes(",")) throw PG_PROTO;
        if (serverFinal[0] === "v") {
          const b64 = serverFinal.slice(2);
          if (!/^[A-Za-z0-9+/]*={0,2}$/.test(b64) ||
              b64.length % 4 !== 0) throw PG_PROTO;
          const got = Buffer.from(b64, "base64");
          if (expectedSig === null || !got.equals(expectedSig))
            throw PG_PROTO;
          verified = true;
        } else if (serverFinal[0] === "e") throw PG_SERVER;
        else throw PG_PROTO;
      } else return 8;
    }
  };
  Object.assign(builtEnv, {
    sa_pg_connect(hptr, hlen, portV, uptr, ulen, pptr, plen,
                  dptr, dlen, timeoutV, sslModeV, out) {
      if (out === 0n) return 1n;
      storeU64(out, 0n);
      const port = pgInt(portV);
      if (pgInt(sslModeV) !== 0) return 8n;
      const host = pgSlice(hptr, hlen), user = pgSlice(uptr, ulen);
      const password = pgSlice(pptr, plen),
            database = pgSlice(dptr, dlen);
      if (!host || !user || !password || !database ||
          host.length === 0 || user.length === 0 ||
          database.length === 0 ||
          host.includes(0) || user.includes(0) ||
          password.includes(0) || database.includes(0) ||
          port < 0 || port > 65535)
        return 1n;
      const effPort = port === 0 ? 5432 : port;
      const t = pgInt(timeoutV);
      const timeoutMs = t === 0 ? 10000 : t;
      const c = { id: null, dead: false, txn: "I",
                  version: Buffer.alloc(0), fields: [], rows: [],
                  tag: Buffer.alloc(0), hasResult: false, err: null,
                  stmtCounter: 0, timeoutMs };
      try {
        const r = rpc({ op: "connect",
                        host: host.toString("utf8"), port: effPort },
                      Math.max(1, timeoutMs));
        if (r.error) throw PG_IO;
        c.id = r.id;
        const proto = Buffer.alloc(4);
        proto.writeUInt32BE(196608, 0);
        const kv = (k, v) => Buffer.concat([
          Buffer.from(k + "\0", "latin1"), v, Buffer.from([0])]);
        pgSend(c, null, Buffer.concat([
          proto, kv("user", user), kv("database", database),
          kv("client_encoding", Buffer.from("UTF8", "latin1")),
          kv("application_name", Buffer.from("sa_std_pg", "latin1")),
          Buffer.from([0])]));
        let authRc;
        try { authRc = pgAuthenticate(c, user, password); }
        catch (e) {
          if (e === PG_SERVER) authRc = 12; else throw e;
        }
        if (authRc !== 0) { closeConn(c.id); return BigInt(authRc); }
        for (;;) {
          const [kind, body] = pgReadMsg(c);
          if (kind === "Z") {
            if (body.length === 1)
              c.txn = String.fromCharCode(body[0]);
            break;
          }
          if (kind === "S") { pgParamStatus(c, body); continue; }
          if (kind === "E") {
            c.err = pgParseError(body);
            closeConn(c.id);
            return 12n;
          }
          if (kind === "N" || kind === "K") continue;
          throw PG_PROTO;
        }
        const h = allocHandle();
        pgConns.set(h, c);
        storeU64(out, BigInt(h));
        return 0n;
      } catch (e) {
        if (c.id !== null) closeConn(c.id);
        return 7n;
      }
    },
    sa_pg_close(h) {
      const c = pgConnOf(h);
      if (!c) return 2n;
      pgConns.delete(Number(h));
      for (const [k, st] of pgStmts)
        if (st.conn === Number(h)) pgStmts.delete(k);
      if (!c.dead) { try { pgSend(c, "X", Buffer.alloc(0)); } catch {} }
      if (c.id !== null) closeConn(c.id);
      return 0n;
    },
    sa_pg_server_version(h, out, cap, lenPtr) {
      const c = pgConnOf(h);
      if (!c) return 2n;
      return pgCopyOut(c.version, out, cap, lenPtr);
    },
    sa_pg_txn_status(h, out) {
      const c = pgConnOf(h);
      if (!c) return 2n;
      if (out === 0n) return 1n;
      storeU32(out, c.txn === "I" ? 0 : c.txn === "T" ? 1
                    : c.txn === "E" ? 2 : 3);
      return 0n;
    },
    sa_pg_last_sqlstate(h, out) {
      const c = pgConnOf(h);
      if (!c) return 2n;
      if (!c.err) return 3n;
      if (out === 0n) return 1n;
      H.writeMem(out, c.err.code.length === 5 ? c.err.code
                      : Buffer.from("00000", "latin1"));
      return 0n;
    },
    sa_pg_last_error(h, out, cap, lenPtr) {
      const c = pgConnOf(h);
      if (!c) return 2n;
      if (!c.err) return 3n;
      return pgCopyOut(c.err.msg, out, cap, lenPtr);
    },
    sa_pg_last_error_detail(h, out, cap, lenPtr) {
      const c = pgConnOf(h);
      if (!c) return 2n;
      if (!c.err) return 3n;
      return pgCopyOut(c.err.det, out, cap, lenPtr);
    },
    sa_pg_exec(h, sptr, slen) {
      const c = pgConnOf(h);
      if (!c) return 2n;
      if (c.dead) return 7n;
      const sql = pgSlice(sptr, slen);
      if (!sql || sql.length === 0 || sql.includes(0)) return 1n;
      c.err = null; c.fields = []; c.rows = [];
      c.tag = Buffer.alloc(0); c.hasResult = false;
      try {
        pgSend(c, "Q", Buffer.concat([sql, Buffer.from([0])]));
        return BigInt(pgDrain(c, true));
      } catch (e) {
        c.dead = true;
        return e === PG_PROTO ? 7n : 6n;
      }
    },
    sa_pg_result_rows(h, out) {
      const c = pgResultConn(h);
      if (!c) return 3n;
      if (out === 0n) return 1n;
      storeU64(out, BigInt(c.rows.length));
      return 0n;
    },
    sa_pg_result_cols(h, out) {
      const c = pgResultConn(h);
      if (!c) return 3n;
      if (out === 0n) return 1n;
      storeU64(out, BigInt(c.fields.length));
      return 0n;
    },
    sa_pg_col_name(h, colV, out, cap, lenPtr) {
      const c = pgResultConn(h);
      if (!c) return 3n;
      // interp List.nth_opt raises on negative col (crash mirror)
      if (pgInt(colV) < 0) throw new Error("List.nth");
      const f = c.fields[pgInt(colV)];
      if (!f) return 1n;
      return pgCopyOut(f[0], out, cap, lenPtr);
    },
    sa_pg_col_type_oid(h, colV, out) {
      const c = pgResultConn(h);
      if (!c) return 3n;
      if (pgInt(colV) < 0) throw new Error("List.nth");
      const f = c.fields[pgInt(colV)];
      if (!f) return 1n;
      if (out === 0n) return 1n;
      storeU32(out, f[1]);
      return 0n;
    },
    sa_pg_cell_is_null(h, rowV, colV, out) {
      const c = pgResultConn(h);
      if (!c) return 3n;
      const cell = pgCell(c, pgInt(rowV), pgInt(colV));
      if (cell === undefined) return 1n;
      if (out === 0n) return 1n;
      storeU32(out, cell === null ? 1 : 0);
      return 0n;
    },
    sa_pg_cell_len(h, rowV, colV, out) {
      const c = pgResultConn(h);
      if (!c) return 3n;
      const cell = pgCell(c, pgInt(rowV), pgInt(colV));
      if (cell === undefined) return 1n;
      if (out === 0n) return 1n;
      storeU64(out, BigInt(cell === null ? 0 : cell.length));
      return 0n;
    },
    sa_pg_cell_copy(h, rowV, colV, out, cap, lenPtr) {
      const c = pgResultConn(h);
      if (!c) return 3n;
      const cell = pgCell(c, pgInt(rowV), pgInt(colV));
      if (cell === undefined) return 1n;
      if (cell === null) return 3n;
      return pgCopyOut(cell, out, cap, lenPtr);
    },
    sa_pg_cell_i64(h, rowV, colV, out) {
      const c = pgResultConn(h);
      if (!c) return 3n;
      const cell = pgCell(c, pgInt(rowV), pgInt(colV));
      if (cell === undefined) return 1n;
      if (cell === null) return 3n;
      if (out === 0n) return 1n;
      const t = cell.toString("latin1").trim();
      // OCaml Int64.of_string_opt: sign, 0x/0o/0b, underscores
      const m = /^([+-]?)(0[xX][0-9a-fA-F_]+|0[oO][0-7_]+|0[bB][01_]+|[0-9][0-9_]*)$/
        .exec(t);
      if (!m) return 1n;
      let v;
      try { v = BigInt(m[2].replaceAll("_", "")); } catch { return 1n; }
      if (m[1] === "-") v = -v;
      if (v > 9223372036854775807n || v < -9223372036854775808n)
        return 1n;
      storeU64(out, v);
      return 0n;
    },
    sa_pg_cell_f64(h, rowV, colV, out) {
      const c = pgResultConn(h);
      if (!c) return 3n;
      const cell = pgCell(c, pgInt(rowV), pgInt(colV));
      if (cell === undefined) return 1n;
      if (cell === null) return 3n;
      if (out === 0n) return 1n;
      const t = cell.toString("latin1").trim();
      let v;
      if (t === "Infinity") v = Infinity;
      else if (t === "-Infinity") v = -Infinity;
      else if (t === "NaN") v = NaN;
      else if (/^[+-]?([0-9][0-9_]*(\.[0-9_]*)?|\.[0-9][0-9_]*)([eE][+-]?[0-9][0-9_]*)?$/
               .test(t))
        v = Number(t.replaceAll("_", ""));
      else if (/^[+-]?(inf(inity)?|nan)$/i.test(t))
        v = /nan/i.test(t) ? NaN : (t.startsWith("-") ? -Infinity : Infinity);
      else return 1n;
      H.dataView().setFloat64(Number(out), v, true);
      return 0n;
    },
    sa_pg_cell_bool(h, rowV, colV, out) {
      const c = pgResultConn(h);
      if (!c) return 3n;
      const cell = pgCell(c, pgInt(rowV), pgInt(colV));
      if (cell === undefined) return 1n;
      if (cell === null) return 3n;
      if (out === 0n) return 1n;
      const t = cell.toString("latin1").trim();
      if (t === "t") { storeU32(out, 1); return 0n; }
      if (t === "f") { storeU32(out, 0); return 0n; }
      return 1n;
    },
    sa_pg_rows_affected(h, out) {
      const c = pgResultConn(h);
      if (!c) return 3n;
      if (out === 0n) return 1n;
      const tag = c.tag.toString("latin1").trim();
      const m = /(?:^| )([0-9]+)$/.exec(tag);
      if (!m) return 3n;
      storeU64(out, BigInt(m[1]));
      return 0n;
    },
  });
  // unit 54b: prepare + stmt binds/execute/free
  const pgBind = (kind) => (h, idxV, v, vlen) => {
    const st = pgStmts.get(Number(h));
    if (!st) return 2n;
    const index = pgInt(idxV);
    if (index < 1 || index > st.binds.length) return 1n;
    let value;
    if (kind === "null") value = null;
    else if (kind === "text") {
      const s = pgSlice(v, vlen);
      if (!s) return 1n;
      value = s;
    } else if (kind === "i64") value = Buffer.from(v.toString(), "latin1");
    else if (kind === "f64")
      value = Buffer.from(myFmtG17(v), "latin1");
    else value = Buffer.from(v !== 0n ? "t" : "f", "latin1");
    st.binds[index - 1] = value;
    return 0n;
  };
  Object.assign(builtEnv, {
    sa_pg_prepare(h, sptr, slen, out) {
      if (out === 0n) return 1n;
      storeU64(out, 0n);
      const c = pgConnOf(h);
      if (!c) return 2n;
      if (c.dead) return 7n;
      const sql = pgSlice(sptr, slen);
      if (!sql || sql.length === 0 || sql.includes(0)) return 1n;
      c.err = null;
      c.stmtCounter += 1;
      const sname = Buffer.from("sa_pg_" + c.stmtCounter, "latin1");
      try {
        pgSend(c, "P", Buffer.concat([
          sname, Buffer.from([0]), sql, Buffer.from([0, 0, 0])]));
        pgSend(c, "D", Buffer.concat([
          Buffer.from("S", "latin1"), sname, Buffer.from([0])]));
        pgSend(c, "S", Buffer.alloc(0));
        let params = 0, sawError = false;
        for (;;) {
          const [kind, body] = pgReadMsg(c);
          if (kind === "Z") {
            if (body.length === 1)
              c.txn = String.fromCharCode(body[0]);
            break;
          }
          if (kind === "t") {
            if (body.length < 2) throw PG_PROTO;
            params = body.readUInt16BE(0);
          } else if (kind === "E") {
            c.err = pgParseError(body); sawError = true;
          } else if (kind === "T" || kind === "n" || kind === "1" ||
                     kind === "S" || kind === "N" || kind === "A" ||
                     kind === "K") {
            if (kind === "S") pgParamStatus(c, body);
          } else { c.dead = true; throw PG_PROTO; }
        }
        if (sawError) return 12n;
        const sid = allocHandle();
        pgStmts.set(sid, { conn: Number(h), name: sname,
                           binds: Array.from({ length: params },
                                             () => null) });
        storeU64(out, BigInt(sid));
        return 0n;
      } catch (e) {
        c.dead = true;
        return 7n;
      }
    },
    sa_pg_stmt_param_count(h, out) {
      const st = pgStmts.get(Number(h));
      if (!st) return 2n;
      if (out === 0n) return 1n;
      storeU64(out, BigInt(st.binds.length));
      return 0n;
    },
    sa_pg_stmt_free(h) {
      const st = pgStmts.get(Number(h));
      if (!st) return 2n;
      pgStmts.delete(Number(h));
      const c = pgConns.get(st.conn);
      if (c && !c.dead) {
        try {
          pgSend(c, "C", Buffer.concat([
            Buffer.from("S", "latin1"), st.name, Buffer.from([0])]));
          pgSend(c, "S", Buffer.alloc(0));
          pgDrain(c, false);
        } catch { c.dead = true; }
      }
      return 0n;
    },
    sa_pg_bind_null: pgBind("null"),
    sa_pg_bind_text: pgBind("text"),
    sa_pg_bind_i64: pgBind("i64"),
    sa_pg_bind_f64: pgBind("f64"),
    sa_pg_bind_bool: pgBind("bool"),
    sa_pg_execute(h, stmtH) {
      const c = pgConnOf(h);
      if (!c) return 2n;
      const st = pgStmts.get(Number(stmtH));
      if (!st) return 2n;
      if (st.conn !== Number(h)) return 1n;
      if (c.dead) return 7n;
      c.err = null; c.fields = []; c.rows = [];
      c.tag = Buffer.alloc(0); c.hasResult = false;
      try {
        const parts = [Buffer.from([0]), st.name, Buffer.from([0])];
        const u16b = (v) => {
          const b = Buffer.alloc(2); b.writeUInt16BE(v); return b;
        };
        const u32b = (v) => {
          const b = Buffer.alloc(4); b.writeUInt32BE(v >>> 0); return b;
        };
        parts.push(u16b(0), u16b(st.binds.length));
        for (const b of st.binds) {
          if (b === null) parts.push(u32b(0xffffffff));
          else parts.push(u32b(b.length), b);
        }
        parts.push(u16b(0));
        pgSend(c, "B", Buffer.concat(parts));
        pgSend(c, "D", Buffer.from("P\0", "latin1"));
        pgSend(c, "E", Buffer.concat([Buffer.from([0]), u32b(0)]));
        pgSend(c, "S", Buffer.alloc(0));
        return BigInt(pgDrain(c, true));
      } catch (e) {
        c.dead = true;
        return e === PG_PROTO ? 7n : 6n;
      }
    },
  });
}
export function makeNetEnv(H) {
  const { FS } = H;
  const S = { tlsGlobalCaFiles: [] };
  const tlsReadFile = (path) => {
    try { return FS().readFileSync(path, "utf8"); } catch { return null; }
  };
  const myFmtG17 = (f) => {
    if (Number.isNaN(f)) return "nan";
    if (!Number.isFinite(f)) return f > 0 ? "inf" : "-inf";
    if (f === 0) return Object.is(f, -0) ? "-0" : "0";
    const sign = f < 0 ? "-" : "";
    const [mant, expS] = Math.abs(f).toExponential(16).split("e");
    const exp = Number(expS);
    let digits = mant.replace(".", "").replace(/0+$/, "");
    if (digits === "") digits = "0";
    if (exp < -4 || exp >= 17) {
      const frac = digits.length > 1 ? "." + digits.slice(1) : "";
      const es = (exp < 0 ? "-" : "+") +
        String(Math.abs(exp)).padStart(2, "0");
      return `${sign}${digits[0]}${frac}e${es}`;
    }
    if (exp >= digits.length - 1)
      return sign + digits + "0".repeat(exp - digits.length + 1);
    if (exp >= 0)
      return `${sign}${digits.slice(0, exp + 1)}.${digits.slice(exp + 1)}`;
    return `${sign}0.${"0".repeat(-exp - 1)}${digits}`;
  };
  Object.assign(S, { tlsReadFile, myFmtG17 });
  const chunks = [
    [netChunk0, [], ""],
    [netChunk1, [0], "sa_http_client_new sa_http_client_new_v2 sa_http_client_new_with_profile sa_http_client_new_with_proxy sa_http_client_new_with_profile_proxy sa_http_client_req_new sa_http_client_req_new_v2 sa_http_client_req_new_joined sa_http_client_req_add_header sa_http_client_req_add_header_v2 sa_http_client_req_add_openai_auth sa_http_client_req_set_body sa_http_client_req_set_body_v2 sa_http_client_req_set_timeout_v2 sa_http_client_req_set_max_response_bytes_v2 sa_http_client_req_send sa_http_client_req_send_v2 sa_http_client_req_send_async sa_http_client_req_send_async_v2 sa_http_client_async_poll sa_http_client_async_poll_v2 sa_http_client_async_take_response sa_http_client_async_take_response_v2 sa_http_client_async_cancel_v2 sa_http_client_async_free sa_http_client_async_free_v2 sa_http_client_resp_status sa_http_client_resp_body_len sa_http_client_resp_body_ptr sa_http_client_resp_body_slice sa_http_client_resp_body_reader sa_http_client_resp_read_chunk sa_http_client_resp_get_header sa_http_client_resp_header_count sa_http_client_resp_header_at sa_http_fetch_bytes sa_http_client_resp_free sa_http_client_body_reader_free sa_http_client_req_free sa_http_client_free sa_http_client_sse_post sa_http_client_sse_read sa_http_client_sse_poll sa_http_client_sse_status sa_http_client_sse_free sa_http_client_sse_turn_free sa_http_client_sse_turn_free_all sa_http_client_websocket_connect sa_http_client_websocket_connect_v2 sa_http_client_websocket_connect_unix_v2 sa_http_client_req_websocket_connect_v2 sa_http_client_req_websocket_connect_unix_v2 sa_http_websocket_write sa_http_websocket_write_v2 sa_http_websocket_read sa_http_websocket_read_v2 sa_http_websocket_poll_v2 sa_http_websocket_close_v2 sa_http_websocket_free sa_http_websocket_free_v2 sa_std_ws_client_connect sa_std_ws_client_add_ca_file sa_std_ws_client_send_text sa_std_ws_client_send_binary sa_std_ws_client_ping sa_std_ws_client_recv sa_std_ws_client_close sa_http_server_new sa_http_server_new_v2 sa_http_server_start sa_http_server_start_v2 sa_http_server_accept sa_http_server_accept_v2 sa_http_server_try_ready_v2 sa_http_server_req_get_method sa_http_server_req_get_path sa_http_server_req_get_target_v2 sa_http_server_req_get_query_v2 sa_http_server_req_get_header sa_http_server_req_get_body sa_http_server_req_peer_addr_v2 sa_http_server_req_free sa_http_server_req_free_v2 sa_http_server_resp_stream_new sa_http_server_resp_stream_new_v2 sa_http_server_resp_new sa_http_server_resp_new_v2 sa_http_server_resp_add_header_v2 sa_http_server_resp_stream_add_header_v2 sa_http_server_resp_set_content_type sa_http_server_resp_send_head_v2 sa_http_server_resp_stream_write sa_http_server_resp_stream_write_v2 sa_http_server_resp_stream_flush sa_http_server_resp_stream_flush_v2 sa_http_server_resp_stream_end sa_http_server_resp_stream_end_v2 sa_http_server_resp_send sa_http_server_resp_send_v2 sa_http_server_resp_send_file_v2 sa_http_server_resp_stream_free sa_http_server_resp_stream_free_v2 sa_http_server_resp_free sa_http_server_resp_free_v2 sa_http_server_hist_v2 sa_http_server_hist_reset_v2 sa_http_server_free sa_http_server_free_v2 sa_http_server_set_max_body_bytes sa_http_server_stop_serving sa_http_server_serve_threaded sa_http_server_websocket_upgrade sa_http_server_websocket_upgrade_v2 sa_http_server_websocket_read sa_http_server_websocket_read_v2 sa_http_server_websocket_write sa_http_server_websocket_write_v2 sa_http_server_websocket_poll_v2 sa_http_server_websocket_close_v2 sa_http_server_websocket_free sa_http_server_websocket_free_v2"],
    [netChunk2, [0], "sa_http_client_sse_turn sa_http_client_sse_turn_ex"],
    [netChunk3, [0], "sa_net_tcp_connect sa_net_tcp_listener_bind sa_net_tcp_listener_accept sa_net_tcp_listener_local_addr sa_net_tcp_listener_close sa_net_tcp_stream_read sa_net_tcp_stream_read_exact sa_net_tcp_stream_write_all sa_net_tcp_stream_write sa_net_tcp_stream_peek sa_net_tcp_stream_flush sa_net_tcp_stream_shutdown sa_net_tcp_stream_close sa_net_tcp_stream_peer_addr sa_net_tcp_stream_set_read_timeout sa_net_tcp_stream_set_write_timeout sa_net_tcp_stream_set_ttl sa_net_tcp_stream_set_nodelay sa_net_tcp_stream_set_nonblocking sa_net_udp_bind sa_net_udp_connect sa_net_udp_local_addr sa_net_udp_send sa_net_udp_send_to sa_net_udp_recv sa_net_udp_peek sa_net_udp_recv_from sa_net_udp_peek_from sa_net_udp_set_read_timeout sa_net_udp_set_write_timeout sa_net_udp_set_broadcast sa_net_udp_set_ttl sa_net_udp_set_nonblocking sa_net_udp_join_multicast_v4 sa_net_udp_leave_multicast_v4 sa_net_udp_join_multicast_v6 sa_net_udp_leave_multicast_v6 sa_net_udp_set_multicast_loop_v4 sa_net_udp_set_multicast_ttl_v4 sa_net_udp_close sa_net_addr_host sa_net_addr_host_len sa_net_addr_port sa_net_addr_family sa_net_addr_scope_id sa_net_addr_free sa_net_unix_addr_kind sa_net_unix_addr_is_unnamed sa_net_unix_addr_path_ptr sa_net_unix_addr_path_len sa_net_unix_addr_abstract_ptr sa_net_unix_addr_abstract_len sa_net_unix_addr_free sa_net_ipv4_parse_ascii sa_net_ipv6_parse_ascii sa_net_socket_addr_v4_parse_ascii sa_net_socket_addr_v6_parse_ascii sa_net_ipv4_format_ascii sa_net_ipv6_format_ascii sa_net_socket_addr_v4_format_ascii sa_net_socket_addr_v6_format_ascii sa_std_last_error sa_std_net_error_code_from_status sa_std_net_error_code_from_posix_errno sa_std_net_error_code_from_wsa_error sa_std_net_error_code_from_native_error sa_std_net_error_platform sa_std_net_error_code_name sa_std_net_sha256_hex sa_std_net_ja3_hash sa_std_net_ja4_hash12 sa_std_net_hostname sa_std_net_interface_addresses_json sa_std_net_to_socket_addr_first sa_std_net_to_socket_addr_list sa_std_net_addr_list_next sa_std_net_addr_list_remaining sa_std_net_addr_list_reset sa_std_net_addr_list_free sa_std_net_addr_format sa_std_net_addr_reverse_lookup sa_std_close"],
    [netChunk4, [0, 3], "sa_std_net_tcp_connect sa_std_net_tcp_connect_timeout sa_std_net_tcp_connect_timeout_all sa_std_net_tcp_connect_timeout_addr sa_std_net_tcp_listen sa_std_net_tcp_accept sa_std_net_tcp_accept_addr sa_std_net_tcp_listener_local_addr sa_std_net_tcp_stream_read sa_std_net_tcp_stream_peek sa_std_net_tcp_stream_write sa_std_net_tcp_stream_read_vectored sa_std_net_tcp_stream_write_vectored sa_std_net_tcp_stream_local_addr sa_std_net_tcp_stream_peer_addr sa_std_net_poll_wait sa_term_epoll_create sa_term_epoll_ctl sa_term_epoll_wait sa_term_epoll_close sa_std_net_tcp_stream_set_linger sa_std_net_tcp_stream_linger sa_std_net_tcp_stream_set_keepalive_params sa_std_net_tcp_listener_set_reuseaddr sa_std_net_tcp_listener_set_reuseport sa_std_net_tcp_stream_set_nonblocking sa_std_net_tcp_listener_set_nonblocking sa_std_net_tcp_stream_take_error sa_std_net_tcp_listener_take_error sa_std_net_tcp_stream_try_clone sa_std_net_tcp_listener_try_clone sa_std_net_tcp_stream_from_raw_fd sa_std_net_tcp_listener_from_raw_fd sa_std_net_tcp_stream_send_file sa_std_net_udp_bind sa_std_net_udp_connect sa_std_net_udp_connect_addr sa_std_net_udp_send sa_std_net_udp_send_to sa_std_net_udp_send_to_addr sa_std_net_udp_recv sa_std_net_udp_peek sa_std_net_udp_recv_from sa_std_net_udp_peek_from sa_std_net_udp_send_vectored sa_std_net_udp_send_to_vectored sa_std_net_udp_recv_from_vectored sa_std_net_udp_local_addr sa_std_net_udp_peer_addr sa_std_net_udp_set_nonblocking sa_std_net_udp_take_error sa_std_net_udp_try_clone sa_std_net_udp_from_raw_fd sa_std_net_udp_join_multicast_v4 sa_std_net_udp_leave_multicast_v4 sa_std_net_udp_join_multicast_v6 sa_std_net_udp_leave_multicast_v6 sa_std_net_udp_set_multicast_if_v4 sa_std_net_udp_multicast_if_v4 sa_std_net_udp_set_multicast_if_v6 sa_std_net_udp_multicast_if_v6 sa_std_net_udp_recv_msg sa_std_net_udp_recv_multi sa_std_net_socket_setsockopt sa_std_net_socket_getsockopt sa_std_net_socket_setsockopt_int sa_std_net_socket_getsockopt_int sa_std_net_raw_socket sa_std_net_unix_listen sa_std_net_unix_listen_addr sa_std_net_unix_accept sa_std_net_unix_accept_addr sa_std_net_unix_connect sa_std_net_unix_connect_addr sa_std_net_unix_pair sa_std_net_unix_addr_from_abstract_name sa_std_net_unix_addr_from_pathname sa_std_net_unix_listener_local_addr sa_std_net_unix_stream_local_addr sa_std_net_unix_stream_peer_addr sa_std_net_unix_listener_try_clone sa_std_net_unix_stream_try_clone sa_std_net_unix_listener_from_raw_fd sa_std_net_unix_stream_from_raw_fd sa_std_net_unix_stream_set_passcred sa_std_net_unix_stream_passcred sa_std_net_unix_stream_set_mark sa_std_net_unix_stream_peer_cred sa_std_net_unix_datagram_unbound sa_std_net_unix_datagram_bind sa_std_net_unix_datagram_bind_addr sa_std_net_unix_datagram_pair sa_std_net_unix_datagram_connect sa_std_net_unix_datagram_connect_addr sa_std_net_unix_datagram_try_clone sa_std_net_unix_datagram_from_raw_fd sa_std_net_unix_datagram_local_addr sa_std_net_unix_datagram_peer_addr sa_std_net_unix_datagram_set_passcred sa_std_net_unix_datagram_passcred sa_std_net_unix_datagram_set_mark sa_std_net_unix_datagram_shutdown sa_std_net_unix_datagram_send_to sa_std_net_unix_datagram_send_to_addr sa_std_net_unix_datagram_recv_from sa_std_net_unix_datagram_peek_from sa_std_net_unix_datagram_peer_cred sa_std_net_tcp_stream_set_read_timeout sa_std_net_tcp_stream_read_timeout sa_std_net_tcp_stream_set_write_timeout sa_std_net_tcp_stream_write_timeout sa_std_net_tcp_stream_set_nodelay sa_std_net_tcp_stream_nodelay sa_std_net_tcp_stream_set_ttl sa_std_net_tcp_stream_ttl sa_std_net_tcp_stream_set_recv_buffer_size sa_std_net_tcp_stream_recv_buffer_size sa_std_net_tcp_stream_set_send_buffer_size sa_std_net_tcp_stream_send_buffer_size sa_std_net_tcp_stream_set_quickack sa_std_net_tcp_stream_quickack sa_std_net_tcp_stream_set_deferaccept sa_std_net_tcp_stream_deferaccept sa_std_net_tcp_stream_set_keepalive sa_std_net_tcp_stream_keepalive sa_std_net_tcp_listener_set_ttl sa_std_net_tcp_listener_ttl sa_std_net_tcp_listener_set_only_v6 sa_std_net_tcp_listener_only_v6 sa_std_net_udp_set_read_timeout sa_std_net_udp_read_timeout sa_std_net_udp_set_write_timeout sa_std_net_udp_write_timeout sa_std_net_udp_set_broadcast sa_std_net_udp_broadcast sa_std_net_udp_set_ttl sa_std_net_udp_ttl sa_std_net_udp_set_recv_buffer_size sa_std_net_udp_recv_buffer_size sa_std_net_udp_set_send_buffer_size sa_std_net_udp_send_buffer_size sa_std_net_udp_set_multicast_loop_v4 sa_std_net_udp_multicast_loop_v4 sa_std_net_udp_set_multicast_ttl_v4 sa_std_net_udp_multicast_ttl_v4 sa_std_net_udp_set_multicast_loop_v6 sa_std_net_udp_multicast_loop_v6 sa_std_net_udp_set_multicast_hops_v6 sa_std_net_udp_multicast_hops_v6 sa_std_net_udp_set_only_v6 sa_std_net_udp_only_v6"],
    [netChunk5, [0], "sa_std_http2_client_request sa_std_http2_client_request_with_settings sa_netx_init sa_netx_listen sa_netx_recv_ticket sa_netx_push_outbound sa_netx_broadcast sa_netx_close_slot sa_netx_shutdown"],
    [netChunk6, [3], "sa_std_tls_client_supported sa_std_tls_client_status_json sa_std_tls_client_buffer_data sa_std_tls_client_buffer_len sa_std_tls_client_buffer_free sa_std_tls_client_config_new sa_std_tls_client_config_free sa_std_tls_client_config_set_server_name sa_std_tls_client_config_add_ca_file sa_std_tls_client_config_add_ca_memory sa_std_tls_client_config_set_insecure_no_verification sa_std_tls_client_config_set_verify_self_signed sa_std_tls_client_add_ca_file sa_std_tls_client_connect sa_std_tls_client_connect_config sa_std_tls_client_start_tls sa_std_tls_client_read sa_std_tls_client_write sa_std_tls_client_close sa_std_fd_into_raw sa_std_fd_as_raw sa_std_fd_from_raw sa_std_fd_dup sa_std_fd_dup_raw sa_std_fd_close_raw sa_std_fd_is_terminal sa_std_tls_client_peer_cert_json sa_std_tls_server_supported sa_std_tls_server_status_json sa_std_tls_server_buffer_data sa_std_tls_server_buffer_len sa_std_tls_server_buffer_free sa_std_tls_server_ctx_create sa_std_tls_server_ctx_create_memory sa_std_tls_server_ctx_free sa_std_tls_server_ctx_set_alpn sa_std_tls_server_ctx_require_client_cert sa_std_tls_server_ctx_set_version_bounds sa_std_tls_server_accept sa_std_tls_server_read sa_std_tls_server_write sa_std_tls_server_close sa_std_tls_server_negotiated_json sa_std_tls_server_peer_cert_chain_json sa_std_tls_server_session_verify_result"],
    [netChunk7, [3, 6], "sa_std_dtls_supported sa_std_dtls_status_json sa_std_dtls_buffer_data sa_std_dtls_buffer_len sa_std_dtls_buffer_free sa_std_dtls_server_ctx_create sa_std_dtls_server_ctx_free sa_std_dtls_server_accept sa_std_dtls_server_read sa_std_dtls_server_write sa_std_dtls_server_close sa_std_tls_shaped_supported sa_std_tls_shaped_buffer_data sa_std_tls_shaped_buffer_len sa_std_tls_shaped_buffer_free sa_std_tls_shaped_connect sa_std_tls_shaped_start_tls sa_std_tls_shaped_read sa_std_tls_shaped_write sa_std_tls_shaped_close sa_std_tls_shaped_negotiated_json sa_std_tls_shaped_peer_cert_chain_json sa_std_tls_shaped_session_blob sa_std_tls_shaped_hello_ja3 sa_std_tls_shaped_hello_ja3_string sa_std_tls_shaped_hello_ja4"],
    [netChunk8, [0], "sa_mysql_supported sa_mysql_connect sa_mysql_close sa_mysql_ping sa_mysql_errno sa_mysql_sqlstate sa_mysql_error_message sa_mysql_server_version sa_mysql_connection_id sa_mysql_query sa_mysql_result_free sa_mysql_result_has_result_set sa_mysql_result_column_count sa_mysql_result_column_name sa_mysql_result_column_type sa_mysql_result_row_count sa_mysql_result_next sa_mysql_result_value sa_mysql_affected_rows sa_mysql_last_insert_id sa_mysql_result_warnings sa_mysql_prepare sa_mysql_stmt_bind_null sa_mysql_stmt_bind_i64 sa_mysql_stmt_bind_u64 sa_mysql_stmt_bind_f64 sa_mysql_stmt_bind_bytes sa_mysql_stmt_param_count sa_mysql_stmt_execute sa_mysql_stmt_close"],
    [netChunk9, [], "sa_std_ssh_supported sa_std_ssh_buffer_data sa_std_ssh_buffer_len sa_std_ssh_buffer_free sa_std_ssh_client_connect sa_std_ssh_hostkey_fingerprint sa_std_ssh_auth_password sa_std_ssh_auth_keyfile sa_std_ssh_exec sa_std_ssh_sftp_read sa_std_ssh_sftp_write sa_std_ssh_sftp_stat sa_std_ssh_session_close sa_std_ssh_server_listen sa_std_ssh_server_bind_close sa_std_ssh_server_accept sa_std_ssh_server_auth_next sa_std_ssh_server_auth_accept sa_std_ssh_server_auth_deny sa_std_ssh_server_channel_accept sa_std_ssh_server_channel_exec sa_std_ssh_channel_write sa_std_ssh_channel_read sa_std_ssh_channel_send_exit sa_std_ssh_channel_close sa_std_ssh_server_session_close"],
    [netChunk10, [0], "sa_pg_connect sa_pg_close sa_pg_server_version sa_pg_txn_status sa_pg_last_sqlstate sa_pg_last_error sa_pg_last_error_detail sa_pg_exec sa_pg_result_rows sa_pg_result_cols sa_pg_col_name sa_pg_col_type_oid sa_pg_cell_is_null sa_pg_cell_len sa_pg_cell_copy sa_pg_cell_i64 sa_pg_cell_f64 sa_pg_cell_bool sa_pg_rows_affected sa_pg_prepare sa_pg_stmt_param_count sa_pg_stmt_free sa_pg_bind_null sa_pg_bind_text sa_pg_bind_i64 sa_pg_bind_f64 sa_pg_bind_bool sa_pg_execute sa_std_pg sa_pg_"],
  ];
  const built = {};
  const done = new Set();
  let envProxy;
  const build = (idx) => {
    if (done.has(idx)) return;
    done.add(idx);
    const [fn, deps] = chunks[idx];
    for (const d of deps) build(d);
    fn(H, S, envProxy, built);
  };
  const buildFor = (name) => {
    if (name in built) return built[name];
    for (let i = 0; i < chunks.length; i++)
      if (chunks[i][2].split(" ").includes(name)) {
        build(i);
        if (name in built) return built[name];
        break;
      }
    for (let i = 0; i < chunks.length; i++) build(i);
    return built[name];
  };
  envProxy = new Proxy(built, {
    get(t, name) { return name in t ? t[name] : buildFor(name); },
    // direct write: chunk env.sa_* assignments must not run the
    // descriptor trap (would build-all mid-chunk)
    set(t, name, value) { t[name] = value; return true; },
    has(t, name) { return name in t || buildFor(name) !== undefined; },
    ownKeys(t) {
      for (let i = 0; i < chunks.length; i++) build(i);
      return Reflect.ownKeys(t);
    },
    getOwnPropertyDescriptor(t, name) {
      if (!(name in t)) buildFor(name);
      return Reflect.getOwnPropertyDescriptor(t, name);
    },
  });
  return envProxy;
}
