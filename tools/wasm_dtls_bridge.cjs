// DTLS 1.2 server engine for tools/wasm_net_host.mjs (unit 50).
// Node has no DTLS stack, so this mirrors the interp session
// layer (lib/dtls.ml accept_fd/read/write/close) in the bridge
// worker: ECDHE P-256 + AES-128/256-GCM (0xc02b/0xc02c ECDSA,
// 0xc02f/0xc030 RSA), HelloVerifyRequest cookie (HMAC-SHA256
// over addr || 0 || client_random, per-accept secret),
// retransmitted-flight tolerance, Finished verification,
// app-data read/write with replay seq check, close_notify.
// Status codes mirror interp: 0 ok, -5 io/handshake failure.
// The UDP socket stays caller-owned: close never closes it.
"use strict";
const crypto = require("node:crypto");

const VERSION = 0xfefd;
const sessions = new Map(); // id -> session

const u16 = (n) => Buffer.from([(n >> 8) & 0xff, n & 0xff]);
const u24 = (n) => Buffer.from([(n >> 16) & 0xff, (n >> 8) & 0xff, n & 0xff]);
const seq48 = (s) => {
  const b = Buffer.alloc(6);
  let v = BigInt(s);
  for (let i = 5; i >= 0; i--) { b[i] = Number(v & 0xffn); v >>= 8n; }
  return b;
};
const getU16 = (b, o) => (b[o] << 8) | b[o + 1];
const getU24 = (b, o) => (b[o] << 16) | (b[o + 1] << 8) | b[o + 2];

function encodeRecord(type, epoch, seq, fragment, version = VERSION) {
  return Buffer.concat([
    Buffer.from([type & 0xff]), u16(version), u16(epoch), seq48(seq),
    u16(fragment.length), fragment,
  ]);
}
function decodeRecords(data) {
  const out = [];
  let off = 0;
  while (off + 13 <= data.length) {
    const ver = getU16(data, off + 1);
    if (ver !== VERSION && ver !== 0xfeff) break;
    const len = getU16(data, off + 11);
    if (off + 13 + len > data.length) break;
    let seq = 0n;
    for (let i = 0; i < 6; i++) seq = (seq << 8n) | BigInt(data[off + 5 + i]);
    out.push({
      type: data[off], epoch: getU16(data, off + 3), seq,
      fragment: data.subarray(off + 13, off + 13 + len),
    });
    off += 13 + len;
  }
  return out;
}
const hsMsg = (type, msgSeq, body) => Buffer.concat([
  Buffer.from([type]), u24(body.length), u16(msgSeq), u24(0),
  u24(body.length), body,
]);
function decodeHandshake(frag, off) {
  if (off + 12 > frag.length) return null;
  const fragLen = getU24(frag, off + 9);
  if (off + 12 + fragLen > frag.length) return null;
  return {
    type: frag[off], totalLen: getU24(frag, off + 1),
    msgSeq: getU16(frag, off + 4), fragOffset: getU24(frag, off + 6),
    body: frag.subarray(off + 12, off + 12 + fragLen),
    used: 12 + fragLen,
  };
}

const hmac = (hash, key, msg) =>
  crypto.createHmac(hash, key).update(msg).digest();
function prf(hash, secret, label, seed, len) {
  const full = Buffer.concat([Buffer.from(label, "ascii"), seed]);
  let a = full;
  const parts = [];
  let have = 0;
  while (have < len) {
    a = hmac(hash, secret, a);
    const out = hmac(hash, secret, Buffer.concat([a, full]));
    parts.push(out);
    have += out.length;
  }
  return Buffer.concat(parts).subarray(0, len);
}
const cookieMake = (secret, addrKey, params) =>
  hmac("sha256", secret,
    Buffer.concat([Buffer.from(addrKey, "utf8"), Buffer.from([0]), params]));

function aeadEncrypt(key, iv, epoch, seq, type, plaintext) {
  const nonce = Buffer.concat([iv, u16(epoch), seq48(seq)]);
  const aad = Buffer.concat([
    u16(epoch), seq48(seq), Buffer.from([type]), u16(VERSION),
    u16(plaintext.length),
  ]);
  const c = crypto.createCipheriv(
    key.length === 32 ? "aes-256-gcm" : "aes-128-gcm", key, nonce);
  c.setAAD(aad);
  const ct = Buffer.concat([c.update(plaintext), c.final()]);
  return Buffer.concat([nonce.subarray(4), ct, c.getAuthTag()]);
}
function aeadDecrypt(key, iv, record) {
  const frag = record.fragment;
  if (frag.length < 8 + 16) return null;
  const ctLen = frag.length - 8 - 16;
  const nonce = Buffer.concat([iv, frag.subarray(0, 8)]);
  const aad = Buffer.concat([
    u16(record.epoch), seq48(record.seq), Buffer.from([record.type]),
    u16(VERSION), u16(ctLen),
  ]);
  try {
    const d = crypto.createDecipheriv(
      key.length === 32 ? "aes-256-gcm" : "aes-128-gcm", key, nonce);
    d.setAAD(aad);
    d.setAuthTag(frag.subarray(8 + ctLen));
    return Buffer.concat([d.update(frag.subarray(8, 8 + ctLen)), d.final()]);
  } catch { return null; }
}

class DtlsFail extends Error {}
const dbg = process.env.SA_DTLS_DEBUG
  ? (...a) => console.error("dtls:", ...a) : () => {};
const fail = (why) => { dbg("fail", why || new Error().stack.split("\n")[2]); throw new DtlsFail("dtls -5"); };

function parseClientHello(body) {
  const n = body.length;
  const need = (c) => { if (!c) fail(); };
  need(n >= 34);
  const version = getU16(body, 0);
  need(version === VERSION || version === 0xfeff);
  const random = body.subarray(2, 34);
  let pos = 34;
  const vec8 = () => {
    need(pos < n);
    const len = body[pos];
    need(pos + 1 + len <= n);
    const v = body.subarray(pos + 1, pos + 1 + len);
    pos += 1 + len;
    return v;
  };
  vec8(); // session id
  const cookie = vec8();
  need(pos + 2 <= n);
  const cipherLen = getU16(body, pos);
  need(cipherLen % 2 === 0 && pos + 2 + cipherLen <= n);
  const ciphers = [];
  for (let i = 0; i < cipherLen / 2; i++)
    ciphers.push(getU16(body, pos + 2 + 2 * i));
  pos += 2 + cipherLen;
  vec8(); // compression
  let sigalgs = [], groups = [];
  if (pos + 2 <= n) {
    const extTotal = getU16(body, pos);
    pos += 2;
    const extEnd = Math.min(n, pos + extTotal);
    while (pos + 4 <= extEnd) {
      const typ = getU16(body, pos);
      const len = getU16(body, pos + 2);
      const start = pos + 4;
      if (start + len > extEnd) fail();
      const data = body.subarray(start, start + len);
      if ((typ === 13 || typ === 10) && len >= 2) {
        const cnt = Math.min(getU16(data, 0), len - 2) >> 1;
        const list = [];
        for (let i = 0; i < cnt; i++) list.push(getU16(data, 2 + 2 * i));
        if (typ === 13) sigalgs = list; else groups = list;
      }
      pos = start + len;
    }
  }
  return { random, cookie, ciphers, sigalgs, groups };
}

function keyKindAndMatch(certPem, keyPem) {
  let priv, cert;
  try {
    priv = crypto.createPrivateKey(keyPem);
    cert = new crypto.X509Certificate(certPem);
  } catch { return null; }
  let matches = false;
  try {
    const a = crypto.createPublicKey(priv)
      .export({ type: "spki", format: "der" });
    const b = cert.publicKey.export({ type: "spki", format: "der" });
    matches = a.equals(b);
  } catch { matches = false; }
  let kind = null;
  if (priv.asymmetricKeyType === "rsa") kind = "rsa";
  else if (priv.asymmetricKeyType === "rsa-pss") kind = "rsa-pss";
  else if (priv.asymmetricKeyType === "ec") {
    kind = priv.asymmetricKeyDetails?.namedCurve === "prime256v1"
      ? "ec256" : "ec384";
  } else if (priv.asymmetricKeyType === "ed25519") kind = "ed25519";
  return { priv, cert, matches, kind };
}

function signSke(priv, kind, sigalg, msg) {
  const hash = { 0x0401: "sha256", 0x0501: "sha384", 0x0601: "sha512",
                 0x0809: "sha256", 0x080a: "sha384", 0x080b: "sha512",
                 0x0403: "sha256", 0x0503: "sha384" }[sigalg];
  try {
    if (kind === "ed25519") return crypto.sign(null, msg, priv);
    if (kind === "rsa")
      return crypto.sign(hash, msg,
        { key: priv, padding: crypto.constants.RSA_PKCS1_PADDING });
    if (kind === "rsa-pss")
      return crypto.sign(hash, msg, {
        key: priv, padding: crypto.constants.RSA_PKCS1_PSS_PADDING,
        saltLength: hash === "sha256" ? 32 : hash === "sha384" ? 48 : 64,
        mgf1Hash: hash,
      });
    return crypto.sign(hash, msg, { key: priv, dsaEncoding: "der" });
  } catch { return null; }
}

// Sandbox note (same as interp): sendto on an unconnected UDP
// socket can EPERM; connect to the peer first, then plain send.
async function connectPeer(u, peer) {
  const key = `${peer.address}:${peer.port}`;
  if (u.dtlsPeer === key) return;
  if (u.dtlsPeer) { try { u.sock.disconnect(); } catch { /* */ } }
  await new Promise((resolve, reject) =>
    u.sock.connect(peer.port, peer.address,
      (e) => e ? reject(new DtlsFail("connect")) : resolve()));
  u.dtlsPeer = key;
}

async function accept(env, req) {
  const u = env.udps.get(req.udpId);
  if (!u) fail();
  const km = keyKindAndMatch(req.cert, req.key);
  if (!km || !km.kind || !km.matches) fail();
  const { priv, cert, kind } = km;
  let peer = null;
  let epoch0Seq = 0n;
  const send = async (data) => {
    if (!peer) fail("no peer");
    await connectPeer(u, peer);
    await new Promise((resolve, reject) => {
      u.sock.send(data, (e) => e ? reject(new DtlsFail("send")) : resolve());
    });
  };
  const recvRecords = async (timeoutMs) => {
    const ok = await env.waitFor(u, () => u.queue.length > 0, timeoutMs);
    if (!ok || !u.queue.length) return [];
    const d = u.queue.shift();
    if (!d.data.length) fail();
    peer = { address: d.address, port: d.port };
    return decodeRecords(d.data);
  };
  // handshake fragment reassembly keyed by msg_seq
  const fragments = new Map();
  const completeHandshake = (r) => {
    const out = [];
    let off = 0;
    while (off < r.fragment.length) {
      const h = decodeHandshake(r.fragment, off);
      if (!h) break;
      off += h.used;
      if (h.totalLen > 65536) continue;
      if (h.fragOffset === 0 && h.body.length === h.totalLen) {
        out.push(h);
        continue;
      }
      let re = fragments.get(h.msgSeq);
      if (!re || re.type !== h.type) {
        re = { type: h.type, buf: Buffer.alloc(h.totalLen),
               seen: new Uint8Array(h.totalLen), count: 0 };
        fragments.set(h.msgSeq, re);
      }
      if (h.fragOffset + h.body.length <= h.totalLen) {
        for (let i = 0; i < h.body.length; i++) {
          if (!re.seen[h.fragOffset + i]) {
            re.seen[h.fragOffset + i] = 1;
            re.count++;
          }
          re.buf[h.fragOffset + i] = h.body[i];
        }
        if (re.count >= h.totalLen)
          out.push({ type: h.type, msgSeq: h.msgSeq, body: re.buf });
      }
    }
    return out;
  };

  const cookieSecret = crypto.randomBytes(32);
  // phase 1: ClientHello + cookie exchange
  let hello = null;
  for (let attempts = 0; !hello; attempts++) {
    if (attempts >= 60) fail();
    const records = await recvRecords(2000);
    for (const r of records) {
      if (r.type === 21 && r.epoch === 0) fail();
      if (r.type !== 22 || r.epoch !== 0) continue;
      for (const h of completeHandshake(r)) {
        if (h.type !== 1 || hello) continue;
        const parsed = parseClientHello(h.body);
        const addrKey = `${peer.address}:${peer.port}`;
        const want = cookieMake(cookieSecret, addrKey, parsed.random);
        if (parsed.cookie.length === want.length &&
            crypto.timingSafeEqual(parsed.cookie, want)) {
          hello = { body: h.body, ...parsed };
        } else {
          const c = cookieMake(cookieSecret, addrKey, parsed.random);
          const hvrBody = Buffer.concat(
            [u16(VERSION), Buffer.from([c.length]), c]);
          const rec = encodeRecord(22, 0, epoch0Seq++,
            hsMsg(3, 0, hvrBody), 0xfeff);
          await send(rec);
        }
      }
    }
  }
  if (hello.groups.length && !hello.groups.includes(0x0017)) fail();
  const candidates = (kind === "rsa" || kind === "rsa-pss")
    ? [[0xc02f, 16], [0xc030, 32]] : [[0xc02b, 16], [0xc02c, 32]];
  const picked = candidates.find(([c]) => hello.ciphers.includes(c));
  if (!picked) fail();
  const [cipher, keyLen] = picked;
  const preferred = {
    rsa: [0x0401, 0x0501, 0x0601], "rsa-pss": [0x0809, 0x080a, 0x080b],
    ec256: [0x0403], ec384: [0x0503], ed25519: [0x0807],
  }[kind];
  const sigalg = hello.sigalgs.length
    ? preferred.find((a) => hello.sigalgs.includes(a)) : preferred[0];
  if (sigalg === undefined) fail();
  const serverRandom = crypto.randomBytes(32);
  const ecdh = crypto.createECDH("prime256v1");
  const ephPub = ecdh.generateKeys();
  // phase 2: server flight
  const shBody = Buffer.concat([
    u16(VERSION), serverRandom, Buffer.from([0]), u16(cipher),
    Buffer.from([0]), u16(11),
    u16(0xff01), u16(1), Buffer.from([0]),
    u16(0x000b), u16(2), Buffer.from([1, 0]),
  ]);
  const der = cert.raw;
  const certEntries = Buffer.concat([u24(der.length), der]);
  const certBody = Buffer.concat([u24(certEntries.length), certEntries]);
  const skeParams = Buffer.concat([
    Buffer.from([3]), u16(0x0017), Buffer.from([ephPub.length]), ephPub,
  ]);
  const signature = signSke(priv, kind, sigalg,
    Buffer.concat([hello.random, serverRandom, skeParams]));
  if (!signature) fail();
  const skeBody = Buffer.concat(
    [skeParams, u16(sigalg), u16(signature.length), signature]);
  const transcript = [];
  const addT = (type, seq, body) => transcript.push(hsMsg(type, seq, body));
  addT(1, 1, hello.body);
  addT(2, 1, shBody);
  addT(11, 2, certBody);
  addT(12, 3, skeBody);
  addT(14, 4, Buffer.alloc(0));
  const serverFlight = Buffer.concat(
    [[1, 2, shBody], [2, 11, certBody], [3, 12, skeBody],
     [4, 14, Buffer.alloc(0)]].map(([seq, type, body]) =>
      encodeRecord(22, 0, epoch0Seq++, hsMsg(type, seq, body))));
  await send(serverFlight);
  // phase 3: client flight (CKE, CCS, Finished)
  let ckeBody = null, ccsSeen = false, finishedRecord = null;
  for (let attempts = 0; !finishedRecord; attempts++) {
    if (attempts >= 60) fail();
    const records = await recvRecords(2000);
    if (!records.length) await send(serverFlight);
    for (const r of records) {
      if (r.type === 21 && r.epoch === 0) fail();
      else if (r.type === 20 && r.epoch === 0) ccsSeen = true;
      else if (r.type === 22 && r.epoch === 0) {
        for (const h of completeHandshake(r)) {
          if (h.type === 16) ckeBody = h.body;
          else if (h.type === 1) await send(serverFlight);
        }
      } else if (r.type === 22 && r.epoch === 1) finishedRecord = r;
    }
  }
  if (!ckeBody || !ccsSeen) fail();
  if (ckeBody.length < 1) fail();
  const pointLen = ckeBody[0];
  if (ckeBody.length !== 1 + pointLen) fail();
  let preMaster;
  try {
    preMaster = ecdh.computeSecret(ckeBody.subarray(1, 1 + pointLen));
  } catch { fail(); }
  const hash = keyLen === 32 ? "sha384" : "sha256";
  const master = prf(hash, preMaster, "master secret",
    Buffer.concat([hello.random, serverRandom]), 48);
  const kbRaw = prf(hash, master, "key expansion",
    Buffer.concat([serverRandom, hello.random]), 2 * keyLen + 8);
  const kb = {
    clientKey: kbRaw.subarray(0, keyLen),
    serverKey: kbRaw.subarray(keyLen, 2 * keyLen),
    clientIv: kbRaw.subarray(2 * keyLen, 2 * keyLen + 4),
    serverIv: kbRaw.subarray(2 * keyLen + 4, 2 * keyLen + 8),
  };
  addT(16, 2, ckeBody);
  const transcriptHash = crypto.createHash(hash)
    .update(Buffer.concat(transcript)).digest();
  const finPlain = aeadDecrypt(kb.clientKey, kb.clientIv, finishedRecord);
  if (!finPlain) fail();
  const expectedClient = prf(hash, master, "client finished",
    transcriptHash, 12);
  const finHs = decodeHandshake(finPlain, 0);
  if (!finHs || finHs.type !== 20 || finHs.body.length !== 12 ||
      !finHs.body.equals(expectedClient)) fail();
  addT(20, 3, finHs.body);
  const serverVerify = prf(hash, master, "server finished",
    crypto.createHash(hash).update(Buffer.concat(transcript)).digest(), 12);
  const finMsg = hsMsg(20, 5, serverVerify);
  const ccsRecord = encodeRecord(20, 0, epoch0Seq++, Buffer.from([1]));
  const finRecord = encodeRecord(22, 1, 0n,
    aeadEncrypt(kb.serverKey, kb.serverIv, 1, 0n, 22, finMsg));
  const finalFlight = Buffer.concat([ccsRecord, finRecord]);
  await send(finalFlight);
  const id = env.allocId();
  sessions.set(id, {
    u, peer, keyR: kb.clientKey, ivR: kb.clientIv,
    keyW: kb.serverKey, ivW: kb.serverIv,
    seqW: 1n, seqRMax: finishedRecord.seq,
    plain: Buffer.alloc(0), dead: false, finalFlight,
  });
  return { id };
}

async function sessionSend(s, data) {
  await connectPeer(s.u, s.peer);
  await new Promise((resolve, reject) => {
    s.u.sock.send(data,
      (e) => e ? reject(new DtlsFail("send")) : resolve());
  });
}
function encryptApp(s, type, plaintext) {
  const seq = s.seqW++;
  return encodeRecord(type, 1, seq,
    aeadEncrypt(s.keyW, s.ivW, 1, seq, type, plaintext));
}

async function read(env, req) {
  const s = sessions.get(req.id);
  if (!s || s.dead || req.cap <= 0) fail();
  try {
    while (!s.plain.length) {
      const ok = await env.waitFor(s.u, () => s.u.queue.length > 0,
        req.timeoutMs ?? -1);
      if (!ok || !s.u.queue.length) fail();
      const d = s.u.queue.shift();
      if (!d.data.length) fail();
      s.peer = { address: d.address, port: d.port };
      for (const r of decodeRecords(d.data)) {
        if (r.type === 23 && r.epoch === 1) {
          if (r.seq > s.seqRMax) {
            const plain = aeadDecrypt(s.keyR, s.ivR, r);
            if (plain) {
              s.seqRMax = r.seq;
              s.plain = Buffer.concat([s.plain, plain]);
            }
          }
        } else if (r.type === 21 && r.epoch === 1) {
          s.dead = true;
          fail();
        } else if (r.type === 22 && r.epoch === 1) {
          await sessionSend(s, s.finalFlight);
        }
      }
    }
  } catch (e) {
    if (!(e instanceof DtlsFail)) s.dead = true;
    throw e;
  }
  const take = Math.min(req.cap, s.plain.length);
  const out = s.plain.subarray(0, take);
  s.plain = s.plain.subarray(take);
  return { data: out.toString("base64") };
}

async function write(req) {
  const s = sessions.get(req.id);
  const data = Buffer.from(req.data, "base64");
  if (!s || s.dead || !data.length) fail();
  try {
    for (let off = 0; off < data.length; off += 8192)
      await sessionSend(s,
        encryptApp(s, 23, data.subarray(off, off + 8192)));
  } catch (e) {
    s.dead = true;
    throw e;
  }
  return { n: data.length };
}

async function close(req) {
  const s = sessions.get(req.id);
  if (s) {
    sessions.delete(req.id);
    if (!s.dead) {
      try { await sessionSend(s, encryptApp(s, 21, Buffer.from([1, 0]))); }
      catch { /* best effort, interp ignores */ }
      s.dead = true;
    }
  }
  return {};
}

async function handle(req, env) {
  try {
    switch (req.op) {
      case "dtls_accept": return await accept(env, req);
      case "dtls_read": return await read(env, req);
      case "dtls_write": return await write(req);
      case "dtls_close": return await close(req);
      default:
        throw Object.assign(new Error("unknown dtls op " + req.op),
          { code: "EINVAL" });
    }
  } catch (e) {
    if (e instanceof DtlsFail) return { error: "DTLS", code: -5 };
    throw e;
  }
}

module.exports = { handle };
