// Pure host surface for tools/wasm_run.mjs (wasm unit 29):
// http2 pure surface (unit 10b) + quic/http3 missing-library
// surface (unit 10d), split out of wasm_net_host.mjs so a
// program calling only these names does not parse the 190KB
// net host. Loaded lazily on first call (unit 18 mechanism);
// probe-buffer state is core-owned (H.probe*) so handles from
// the net http2 client_request read back through buffer_* here.
import { createHash, createHmac, createCipheriv, createDecipheriv,
         createPrivateKey, createPublicKey, sign as cryptoSign,
         generateKeyPairSync, randomBytes }
  from "node:crypto";
import { readSync, writeSync, readFileSync, writeFileSync } from "node:fs";
// interp settings-JSON -> packed SETTINGS payload (sci dialect);
// null on any invalid entry. Order: customSettings, numeric keys,
// maxHeader*, booleans (interp append order).
export const packSettings = (json) => {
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
// Unit 100b startup: family sections of the pure surface are
// top-level chunk functions; makePureEnv registers them behind a
// lazy proxy so a program's first pure call compiles only its
// own family. Before, makePureEnv was one 8150-line function
// whose first call compiled the whole body (~10.5ms measured,
// unit 100a) even for a one-name program. Chunk key sets are
// disjoint (305 keys); deps build first (der/sha256 helpers from
// the ecdsa_p256 chunk); su*/tmF64Text live in the prelude.
// A stale name index only loses speed: unknown names and
// enumeration build every remaining chunk.
function pureChunk0(H, S, env) {
  const { memBytes, memView, memU8, memStr, hostAlloc, storeU32, storeU64, probeAlloc, probeEntry, probeDelete, writeMem } = H;
  // ---- http2 pure surface (unit 10b; interp sa_std_http2_*) ----
  // Probe buffers mirror interp probe_buffers: family-tagged byte
  // strings behind u64 handles; buffer_data interns a fresh copy.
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
      probeDelete(h);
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
      probeDelete(h);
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
  
  // ---- ws pure surface (unit 45a; interp sa_std_ws_*) ----
  // accept_key/frame_parse/unmask/frame_build[_unmasked] mirror
  // lib/interp.ml byte-for-byte incl. codes (9 too-small/short,
  // 1 bad ptr) and out_len cleared before the cap check. A null
  // mask ptr in frame_build yields an unmasked frame (interp
  // decode_ptr None). client status/buffer ride probe fam
  // "ws_client" so recv buffers (net host) read back here.
  Object.assign(env, {
    sa_std_ws_accept_key(kPtr, kLen, out, cap, outLen) {
      try {
        storeU64(outLen, 0n);
        if (cap < 28n) return 9n;
        if (out === 0n) return 1n;
        const key = memBytes(kPtr, kLen);
        const accept = createHash("sha1")
          .update(key)
          .update("258EAFA5-E914-47DA-95CA-C5AB0DC85B11")
          .digest("base64");
        writeMem(out, Buffer.from(accept, "latin1"));
        storeU64(outLen, BigInt(accept.length));
        return 0n;
      } catch { return 1n; }
    },
    sa_std_ws_frame_parse(dPtr, dLen, oFin, oOp, oMasked, oOff,
                          oPlen, oFlen, oMask) {
      try {
        const data = memBytes(dPtr, dLen);
        const n = data.length;
        if (n < 2) return 9n;
        const b0 = data[0], b1 = data[1];
        const fin = (b0 & 0x80) !== 0;
        const opcode = b0 & 0x0f;
        const masked = (b1 & 0x80) !== 0;
        const plen0 = b1 & 0x7f;
        let plen, idx;
        if (plen0 < 126) { plen = plen0; idx = 2; }
        else if (plen0 === 126) {
          if (n < 4) return 9n;
          plen = (data[2] << 8) | data[3]; idx = 4;
        } else {
          if (n < 10) return 9n;
          const raw = data.readBigUInt64BE(2);
          if (raw > 100000000n) return 9n;
          plen = Number(raw); idx = 10;
        }
        let mask;
        if (masked) {
          if (n < idx + 4) return 9n;
          mask = data.subarray(idx, idx + 4);
        } else mask = Buffer.alloc(4);
        const pstart = masked ? idx + 4 : idx;
        if (n < pstart + plen) return 9n;
        writeMem(oFin, Buffer.from([fin ? 1 : 0]));
        writeMem(oOp, Buffer.from([opcode]));
        writeMem(oMasked, Buffer.from([masked ? 1 : 0]));
        storeU64(oOff, BigInt(pstart));
        storeU64(oPlen, BigInt(plen));
        storeU64(oFlen, BigInt(pstart + plen));
        writeMem(oMask, Buffer.from(mask));
        return 0n;
      } catch { return 9n; }
    },
    sa_std_ws_unmask(pPtr, pLen, mPtr) {
      try {
        const payload = Buffer.from(memBytes(pPtr, pLen));
        const mask = memBytes(mPtr, 4);
        for (let i = 0; i < payload.length; i++)
          payload[i] ^= mask[i % 4];
        if (payload.length) writeMem(pPtr, payload);
        return 0n;
      } catch { return 1n; }
    },
    sa_std_ws_frame_build(op, fin, pPtr, pLen, mPtr, out, cap, outLen) {
      return wsFrameBuild(op, fin, pPtr, pLen, mPtr, out, cap, outLen);
    },
    sa_std_ws_frame_build_unmasked(op, fin, pPtr, pLen, out, cap, outLen) {
      return wsFrameBuild(op, fin, pPtr, pLen, 0n, out, cap, outLen);
    },
    sa_std_ws_client_supported(out) {
      if (out === 0n) return -22n;
      storeU32(out, 1);
      return 0n;
    },
    sa_std_ws_client_status_json(out) {
      if (out === 0n) return -22n;
      storeU64(out, 0n);
      storeU64(out, BigInt(probeAlloc("ws_client",
        "{\"module\":\"ws_client\",\"backend\":\"pure-zig-rfc6455\",\"supported\":true,\"wss\":true}")));
      return 0n;
    },
    sa_std_ws_client_buffer_data(h) {
      const e = probeEntry("ws_client", h);
      return e ? hostAlloc(e.buf) : 0n;
    },
    sa_std_ws_client_buffer_len(h) {
      const e = probeEntry("ws_client", h);
      return BigInt(e ? e.buf.length : 0);
    },
    sa_std_ws_client_buffer_free(h) {
      if (h === 0n) return 0n;
      if (!probeEntry("ws_client", h)) return -22n;
      probeDelete(h);
      return 0n;
    },
  });
  const wsFrameBuild = (op, fin, pPtr, pLen, mPtr, out, cap, outLen) => {
    try {
      storeU64(outLen, 0n);
      const payload = memBytes(pPtr, pLen);
      const mask = mPtr === 0n ? null : memBytes(mPtr, 4);
      const plen = payload.length;
      const headerLen = 1 + (plen < 126 ? 1 : plen <= 0xffff ? 3 : 9)
        + (mask ? 4 : 0);
      const total = headerLen + plen;
      if (BigInt(total) > cap) return 9n;
      const buf = Buffer.alloc(total);
      buf[0] = (fin !== 0n ? 0x80 : 0) | (Number(op) & 0x0f);
      const mbit = mask ? 0x80 : 0;
      let i = 1;
      if (plen < 126) buf[i++] = mbit | plen;
      else if (plen <= 0xffff) {
        buf[i++] = mbit | 126;
        buf[i++] = (plen >> 8) & 0xff;
        buf[i++] = plen & 0xff;
      } else {
        buf[i++] = mbit | 127;
        buf.writeBigUInt64BE(BigInt(plen), i);
        i += 8;
      }
      if (mask) {
        mask.copy(buf, i); i += 4;
        for (let j = 0; j < plen; j++)
          buf[i + j] = payload[j] ^ mask[j % 4];
      } else payload.copy(buf, i);
      writeMem(out, buf);
      storeU64(outLen, BigInt(total));
      return 0n;
    } catch { return 1n; }
  };
}
function pureChunk1(H, S, env) {
  const { memBytes, memView, memU8, memStr, hostAlloc, storeU32, storeU64, probeAlloc, probeEntry, probeDelete, writeMem } = H;
  // ---- cookie value layer (unit 47a; interp sa_cookie_*, RFC 6265) ----
  // Byte strings ride as latin1 so non-ASCII path bytes survive 1:1.
  // Codes: 0 ok, 1 bad arg, 2 bad handle, 3 absent (out zeroed),
  // 6 io (jar save/load). Handles share one counter for cookies
  // and jars (interp next_handle is global; other families keep
  // their own counters, as with tui).
  const ckCookies = new Map();
  const ckJars = new Map();
  let ckNextHandle = 1;
  let ckErr = "";
  const ckKey = (h) => Number(BigInt.asIntN(63, h));
  const ckRead = (ptr, len) => {
    if (len < 0n) throw new Error("neg len");
    return memBytes(ptr, len).toString("latin1");
  };
  const ckOutString = (outPtr, outLen, v) => {
    if (outPtr === 0n || outLen === 0n) return 1n;
    storeU64(outPtr, 0n);
    storeU64(outLen, 0n);
    if (v === null) return 3n;
    if (v.length > 0)
      storeU64(outPtr, hostAlloc(Buffer.from(v, "latin1")));
    storeU64(outLen, BigInt(v.length));
    return 0n;
  };
  const ckIsTokenChar = (n) =>
    (n >= 48 && n <= 57) || (n >= 65 && n <= 90)
    || (n >= 97 && n <= 122)
    || "!#$%&'*+-.^_`|~".includes(String.fromCharCode(n));
  const ckValidName = (s) =>
    s.length > 0 && [...s].every((c) => ckIsTokenChar(c.charCodeAt(0)));
  const ckValidValue = (s) => [...s].every((c) => {
    const n = c.charCodeAt(0);
    return n === 0x21 || (n >= 0x23 && n <= 0x2b)
      || (n >= 0x2d && n <= 0x3a) || (n >= 0x3c && n <= 0x5b)
      || (n >= 0x5d && n <= 0x7e);
  });
  const ckTrimOws = (s) => s.replace(/^[ \t]+/, "").replace(/[ \t]+$/, "");
  const ckEqFold = (a, b) =>
    a.length === b.length && a.toLowerCase() === b.toLowerCase();
  const ckIsCtl = (n) => n < 0x20 || n === 0x7f;
  const ckValidDomain = (s) => s.length > 0 && [...s].every((c) => {
    const n = c.charCodeAt(0);
    return (n >= 48 && n <= 57) || (n >= 65 && n <= 90)
      || (n >= 97 && n <= 122) || c === "-" || c === "." || c === "_";
  });
  const ckNormalizeDomain = (s) => {
    const d = s.startsWith(".") ? s.slice(1) : s;
    return ckValidDomain(d) ? d.toLowerCase() : null;
  };
  const ckDaysFromCivil = (y0, m, d) => {
    const y = m <= 2 ? y0 - 1n : y0;
    const era = y >= 0n ? y / 400n : (y - 399n) / 400n;
    const yoe = y - era * 400n;
    const mp = BigInt(m > 2 ? m - 3 : m + 9);
    const doy = (153n * mp + 2n) / 5n + BigInt(d - 1);
    const doe = yoe * 365n + yoe / 4n - yoe / 100n + doy;
    return era * 146097n + doe - 719468n;
  };
  const ckCivilFromDays = (z0) => {
    const z = z0 + 719468n;
    const era = z >= 0n ? z / 146097n : (z - 146096n) / 146097n;
    const doe = z - era * 146097n;
    const yoe = (doe - doe / 1460n + doe / 36524n - doe / 146096n) / 365n;
    const y = yoe + era * 400n;
    const doy = doe - (365n * yoe + yoe / 4n - yoe / 100n);
    const mp = (5n * doy + 2n) / 153n;
    const d = Number(doy - (153n * mp + 2n) / 5n + 1n);
    const m = Number(mp < 10n ? mp + 3n : mp - 9n);
    return [m <= 2 ? y + 1n : y, m, d];
  };
  const CK_MONTHS = ["jan", "feb", "mar", "apr", "may", "jun",
                     "jul", "aug", "sep", "oct", "nov", "dec"];
  const ckIsDateDelim = (n) =>
    n === 0x09 || (n >= 0x20 && n <= 0x2f) || (n >= 0x3b && n <= 0x40)
    || (n >= 0x5b && n <= 0x60) || (n >= 0x7b && n <= 0x7e);
  const ckLeadingUint = (tok, maxDigits) => {
    let v = 0, i = 0;
    while (i < tok.length && i < maxDigits
           && tok[i] >= "0" && tok[i] <= "9") {
      v = v * 10 + (tok.charCodeAt(i) - 48);
      i++;
    }
    return i === 0 ? null : [v, i];
  };
  const ckTokenTime = (tok) => {
    const a = ckLeadingUint(tok, 2);
    if (!a) return null;
    let rest = tok.slice(a[1]);
    if (!rest.startsWith(":")) return null;
    const b = ckLeadingUint(rest.slice(1), 2);
    if (!b) return null;
    rest = rest.slice(1 + b[1]);
    if (!rest.startsWith(":")) return null;
    const c = ckLeadingUint(rest.slice(1), 2);
    return c ? [a[0], b[0], c[0]] : null;
  };
  // RFC 6265 5.1.1 cookie-date parser; null = not a cookie date.
  const ckParseDate = (s) => {
    let time = null, day = null, month = null, year = null;
    let i = 0;
    const n = s.length;
    while (i < n) {
      while (i < n && ckIsDateDelim(s.charCodeAt(i))) i++;
      if (i >= n) break;
      const start = i;
      while (i < n && !ckIsDateDelim(s.charCodeAt(i))) i++;
      const tok = s.slice(start, i);
      let consumed = false;
      if (time === null) {
        const t = ckTokenTime(tok);
        if (t) { time = t; consumed = true; }
      }
      if (!consumed && day === null) {
        const r = ckLeadingUint(tok, 2);
        if (r && (r[1] === tok.length
                  || !(tok[r[1]] >= "0" && tok[r[1]] <= "9"))) {
          day = r[0]; consumed = true;
        }
      }
      if (!consumed && month === null && tok.length >= 3) {
        const idx = CK_MONTHS.indexOf(tok.slice(0, 3).toLowerCase());
        if (idx >= 0) { month = idx + 1; consumed = true; }
      }
      if (!consumed && year === null) {
        const r = ckLeadingUint(tok, 4);
        if (r && r[1] >= 2 && (r[1] === tok.length
            || !(tok[r[1]] >= "0" && tok[r[1]] <= "9"))) {
          year = BigInt(r[1] === 2
            ? (r[0] >= 70 ? r[0] + 1900 : r[0] + 2000) : r[0]);
        }
      }
    }
    if (!time || day === null || month === null || year === null)
      return null;
    const [h, mi, sec] = time;
    if (day < 1 || day > 31 || year < 1601n || h > 23 || mi > 59
        || sec > 59) return null;
    return ckDaysFromCivil(year, month, day) * 86400n
      + BigInt(h * 3600 + mi * 60 + sec);
  };
  const CK_WEEKDAYS = ["Sun", "Mon", "Tue", "Wed", "Thu", "Fri", "Sat"];
  const CK_MONTHS_FULL = ["Jan", "Feb", "Mar", "Apr", "May", "Jun",
                          "Jul", "Aug", "Sep", "Oct", "Nov", "Dec"];
  const ckFormatImf = (unix) => {
    const days = unix >= 0n ? unix / 86400n : (unix - 86399n) / 86400n;
    const rem = unix - days * 86400n;
    const [y, mo, d] = ckCivilFromDays(days);
    let wd = Number((days + 4n) % 7n);
    if (wd < 0) wd += 7;
    const hh = Number(rem / 3600n);
    const mi = Number((rem - BigInt(hh * 3600)) / 60n);
    const sec = Number(rem - BigInt(hh * 3600 + mi * 60));
    const p2 = (v) => String(v).padStart(2, "0");
    const ys = y >= 0n && y <= 9999n
      ? String(y).padStart(4, "0") : String(y);
    return `${CK_WEEKDAYS[wd]}, ${p2(d)} ${CK_MONTHS_FULL[mo - 1]} `
      + `${ys} ${p2(hh)}:${p2(mi)}:${p2(sec)} GMT`;
  };
  const ckParseMaxAge = (s) => {
    if (s.length === 0) return null;
    const neg = s[0] === "-";
    const start = neg ? 1 : 0;
    if (start >= s.length) return null;
    const cap = 1n << 62n;
    let v = 0n;
    for (let i = start; i < s.length; i++) {
      const c = s[i];
      if (c < "0" || c > "9") return null;
      const digit = BigInt(c.charCodeAt(0) - 48);
      v = v >= (cap - 9n) / 10n ? cap : v * 10n + digit;
    }
    return neg ? -v : v;
  };
  const ckNewCookie = (name, value) => ({
    name, value, domain: null, path: null, expires: null,
    maxAge: null, secure: false, httpOnly: false,
    partitioned: false, sameSite: 0, hostOnly: true,
  });
  const ckParsePair = (segment) => {
    const eq = segment.indexOf("=");
    if (eq < 0) return null;
    const name = ckTrimOws(segment.slice(0, eq));
    if (!ckValidName(name)) return null;
    let value = ckTrimOws(segment.slice(eq + 1));
    if (value.length >= 2 && value[0] === '"'
        && value[value.length - 1] === '"')
      value = value.slice(1, -1);
    return ckValidValue(value) ? ckNewCookie(name, value) : null;
  };
  const ckParseSetCookie = (raw) => {
    const firstSemi = raw.indexOf(";");
    const pairEnd = firstSemi < 0 ? raw.length : firstSemi;
    const cookie = ckParsePair(ckTrimOws(raw.slice(0, pairEnd)));
    if (!cookie) return null;
    if (firstSemi >= 0) {
      for (const segment of raw.slice(firstSemi + 1).split(";")) {
        const attr = ckTrimOws(segment);
        if (attr === "") continue;
        const e = attr.indexOf("=");
        const aname = e < 0 ? attr : ckTrimOws(attr.slice(0, e));
        const avalue = e < 0 ? "" : ckTrimOws(attr.slice(e + 1));
        if (ckEqFold(aname, "expires")) {
          const ts = ckParseDate(avalue);
          if (ts !== null) cookie.expires = ts;
        } else if (ckEqFold(aname, "max-age")) {
          const ma = ckParseMaxAge(avalue);
          if (ma !== null) cookie.maxAge = ma;
        } else if (ckEqFold(aname, "domain")) {
          const d = ckNormalizeDomain(avalue);
          if (d !== null) { cookie.domain = d; cookie.hostOnly = false; }
        } else if (ckEqFold(aname, "path")) {
          if (avalue.startsWith("/")
              && ![...avalue].some((c) => ckIsCtl(c.charCodeAt(0))))
            cookie.path = avalue;
        } else if (ckEqFold(aname, "secure")) cookie.secure = true;
        else if (ckEqFold(aname, "httponly")) cookie.httpOnly = true;
        else if (ckEqFold(aname, "partitioned"))
          cookie.partitioned = true;
        else if (ckEqFold(aname, "samesite")) {
          if (ckEqFold(avalue, "lax")) cookie.sameSite = 1;
          else if (ckEqFold(avalue, "strict")) cookie.sameSite = 2;
          else if (ckEqFold(avalue, "none")) cookie.sameSite = 3;
        }
      }
    }
    return cookie;
  };
  const ckSerialize = (c, pairOnly) => {
    let out = c.name + "=" + c.value;
    if (!pairOnly) {
      if (c.domain !== null) out += "; Domain=" + c.domain;
      if (c.path !== null) out += "; Path=" + c.path;
      if (c.expires !== null)
        out += "; Expires=" + ckFormatImf(c.expires);
      if (c.maxAge !== null) out += `; Max-Age=${c.maxAge}`;
      if (c.secure) out += "; Secure";
      if (c.httpOnly) out += "; HttpOnly";
      if (c.sameSite === 1) out += "; SameSite=Lax";
      else if (c.sameSite === 2) out += "; SameSite=Strict";
      else if (c.sameSite === 3) out += "; SameSite=None";
      if (c.partitioned) out += "; Partitioned";
    }
    return out;
  };
  const ckHostIsIp = (host) => {
    if (host === "") return false;
    if (host.includes(":")) return true;
    const parts = host.split(".");
    return parts.length === 4 && parts.every((p) =>
      p.length >= 1 && p.length <= 3 && /^[0-9]+$/.test(p));
  };
  const ckDomainMatch = (domain, host) => {
    if (domain === "" || host === "") return false;
    if (ckEqFold(domain, host)) return true;
    if (ckHostIsIp(host)) return false;
    return host.length > domain.length
      && host[host.length - domain.length - 1] === "."
      && ckEqFold(host.slice(host.length - domain.length), domain);
  };
  const ckPathMatch = (cookiePath, requestPath) => {
    if (cookiePath === "") return false;
    const rp = requestPath === "" ? "/" : requestPath;
    if (cookiePath === rp) return true;
    return rp.length > cookiePath.length
      && rp.startsWith(cookiePath)
      && (cookiePath.endsWith("/")
          || rp[cookiePath.length] === "/");
  };
  const ckRegister = (c) => {
    const h = ckNextHandle++;
    ckCookies.set(h, c);
    return BigInt(h);
  };
  const ckGet = (h) => ckCookies.get(ckKey(h)) ?? null;
  const ckStrField = (pick) => (h, outPtr, outLen) => {
    const c = ckGet(h);
    if (!c) return 2n;
    return ckOutString(outPtr, outLen, pick(c));
  };
  const ckI64Field = (pick) => (h, out) => {
    if (out === 0n) return 1n;
    storeU64(out, 0n);
    const c = ckGet(h);
    if (!c) return 2n;
    const v = pick(c);
    if (v === null) return 3n;
    storeU64(out, v);
    return 0n;
  };
  const ckI32Field = (pick) => (h, out) => {
    if (out === 0n) return 1n;
    storeU32(out, 0);
    const c = ckGet(h);
    if (!c) return 2n;
    storeU32(out, pick(c));
    return 0n;
  };
  const ckSetter = (apply) => (h, v) => {
    const c = ckGet(h);
    if (!c) return 2n;
    apply(c, v);
    return 0n;
  };
  Object.assign(env, {
    sa_cookie_last_error(outPtr, outLen) {
      if (outPtr === 0n || outLen === 0n) return 1n;
      if (ckErr === "") {
        storeU64(outPtr, 0n);
        storeU64(outLen, 0n);
        return 3n;
      }
      storeU64(outPtr, hostAlloc(Buffer.from(ckErr, "latin1")));
      storeU64(outLen, BigInt(ckErr.length));
      return 0n;
    },
    sa_cookie_parse_set_cookie(ptr, len) {
      ckErr = "";
      if (len > 0n && ptr === 0n) {
        ckErr = "cookie: null bytes with nonzero length";
        return 0n;
      }
      try {
        const c = ckParseSetCookie(ckRead(ptr, len));
        if (!c) {
          ckErr = "cookie: invalid Set-Cookie value";
          return 0n;
        }
        return ckRegister(c);
      } catch {
        ckErr = "cookie: invalid Set-Cookie value";
        return 0n;
      }
    },
    sa_cookie_new(nptr, nlen, vptr, vlen) {
      ckErr = "";
      if ((nlen > 0n && nptr === 0n) || (vlen > 0n && vptr === 0n))
        return 0n;
      try {
        const name = ckRead(nptr, nlen);
        const value = ckRead(vptr, vlen);
        if (!ckValidName(name)) {
          ckErr = "cookie: invalid cookie name";
          return 0n;
        }
        if (!ckValidValue(value)) {
          ckErr = "cookie: invalid cookie value";
          return 0n;
        }
        return ckRegister(ckNewCookie(name, value));
      } catch { return 0n; }
    },
    sa_cookie_free(h) {
      return ckCookies.delete(ckKey(h)) ? 0n : 2n;
    },
    sa_cookie_name: ckStrField((c) => c.name),
    sa_cookie_value: ckStrField((c) => c.value),
    sa_cookie_domain: ckStrField((c) => c.domain),
    sa_cookie_path: ckStrField((c) => c.path),
    sa_cookie_serialize: ckStrField((c) => ckSerialize(c, false)),
    sa_cookie_serialize_pair: ckStrField((c) => ckSerialize(c, true)),
    sa_cookie_expires: ckI64Field((c) => c.expires),
    sa_cookie_max_age: ckI64Field((c) => c.maxAge),
    sa_cookie_flags(h, outSecure, outHttpOnly, outPartitioned) {
      if (outSecure === 0n || outHttpOnly === 0n
          || outPartitioned === 0n) return 1n;
      const c = ckGet(h);
      if (!c) return 2n;
      storeU32(outSecure, c.secure ? 1 : 0);
      storeU32(outHttpOnly, c.httpOnly ? 1 : 0);
      storeU32(outPartitioned, c.partitioned ? 1 : 0);
      return 0n;
    },
    sa_cookie_same_site: ckI32Field((c) => c.sameSite),
    sa_cookie_is_host_only: ckI32Field((c) => (c.hostOnly ? 1 : 0)),
    sa_cookie_set_domain(h, ptr, len) {
      const c = ckGet(h);
      if (!c) return 2n;
      if (len > 0n && ptr === 0n) return 1n;
      try {
        const d = ckNormalizeDomain(ckRead(ptr, len));
        if (d === null) return 1n;
        c.domain = d;
        c.hostOnly = false;
        return 0n;
      } catch { return 1n; }
    },
    sa_cookie_set_path(h, ptr, len) {
      const c = ckGet(h);
      if (!c) return 2n;
      if (len > 0n && ptr === 0n) return 1n;
      try {
        const raw = ckRead(ptr, len);
        if (raw.length === 0 || raw[0] !== "/"
            || [...raw].some((ch) => ckIsCtl(ch.charCodeAt(0))))
          return 1n;
        c.path = raw;
        return 0n;
      } catch { return 1n; }
    },
    sa_cookie_set_expires: ckSetter((c, v) => { c.expires = v; }),
    sa_cookie_set_max_age: ckSetter((c, v) => { c.maxAge = v; }),
    sa_cookie_clear_expiry(h) {
      const c = ckGet(h);
      if (!c) return 2n;
      c.expires = null;
      c.maxAge = null;
      return 0n;
    },
    sa_cookie_set_secure:
      ckSetter((c, v) => { c.secure = v !== 0n; }),
    sa_cookie_set_http_only:
      ckSetter((c, v) => { c.httpOnly = v !== 0n; }),
    sa_cookie_set_partitioned:
      ckSetter((c, v) => { c.partitioned = v !== 0n; }),
    sa_cookie_set_same_site(h, mode) {
      const c = ckGet(h);
      if (!c) return 2n;
      const m = BigInt.asUintN(32, mode);
      if (m > 3n) return 1n;
      c.sameSite = Number(m);
      return 0n;
    },
    sa_cookie_is_expired(h, now, out) {
      if (out === 0n) return 1n;
      storeU32(out, 0);
      const c = ckGet(h);
      if (!c) return 2n;
      if (c.expires !== null && c.expires <= now) storeU32(out, 1);
      return 0n;
    },
    sa_cookie_domain_match(aptr, alen, bptr, blen, out) {
      if (out === 0n) return 1n;
      storeU32(out, 0);
      if ((alen > 0n && aptr === 0n) || (blen > 0n && bptr === 0n))
        return 1n;
      try {
        let a = ckRead(aptr, alen);
        const b = ckRead(bptr, blen);
        if (a.startsWith(".")) a = a.slice(1);
        storeU32(out, ckDomainMatch(a, b) ? 1 : 0);
        return 0n;
      } catch { return 1n; }
    },
    sa_cookie_path_match(aptr, alen, bptr, blen, out) {
      if (out === 0n) return 1n;
      storeU32(out, 0);
      if ((alen > 0n && aptr === 0n) || (blen > 0n && bptr === 0n))
        return 1n;
      try {
        const flag = ckPathMatch(ckRead(aptr, alen), ckRead(bptr, blen));
        storeU32(out, flag ? 1 : 0);
        return 0n;
      } catch { return 1n; }
    },
    sa_cookie_header_pair_count(ptr, len, out) {
      if (out === 0n) return 1n;
      storeU64(out, 0n);
      if (len > 0n && ptr === 0n) return 1n;
      try {
        let count = 0;
        for (const segment of ckRead(ptr, len).split(";")) {
          const seg = ckTrimOws(segment);
          if (seg === "") continue;
          if (!ckParsePair(seg)) return 1n;
          count++;
        }
        storeU64(out, BigInt(count));
        return 0n;
      } catch { return 1n; }
    },
    sa_cookie_header_pair_at(ptr, len, want) {
      ckErr = "";
      if (len > 0n && ptr === 0n) return 0n;
      try {
        let idx = 0n;
        for (const segment of ckRead(ptr, len).split(";")) {
          const seg = ckTrimOws(segment);
          if (seg === "") continue;
          if (idx === want) {
            const c = ckParsePair(seg);
            if (c) return ckRegister(c);
            ckErr = "cookie: invalid Cookie header pair";
            return 0n;
          }
          idx++;
        }
        return 0n;
      } catch { return 0n; }
    },
  });
  // ---- cookie jar layer (unit 47b; interp sa_cookie_jar_*) ----
  const ckDefaultPath = (uriPath) => {
    if (uriPath.length === 0 || uriPath[0] !== "/") return "/";
    const last = uriPath.lastIndexOf("/");
    return last <= 0 ? "/" : uriPath.slice(0, last);
  };
  const ckSplitUrl = (url) => {
    const schemeEnd = url.indexOf("://");
    if (schemeEnd < 0) return null;
    const scheme = url.slice(0, schemeEnd);
    if (scheme === "" || [...scheme].some((c) =>
        ckIsCtl(c.charCodeAt(0)) || c === " " || c === "/"))
      return null;
    const rest = url.slice(schemeEnd + 3);
    let authEnd = rest.length;
    for (let i = 0; i < rest.length; i++)
      if ("/ ?#".includes(rest[i]) && rest[i] !== " " && i < authEnd)
        authEnd = i;
    let authority = rest.slice(0, authEnd);
    const tail = rest.slice(authEnd);
    const lastAt = authority.lastIndexOf("@");
    if (lastAt >= 0) authority = authority.slice(lastAt + 1);
    let host;
    if (authority.startsWith("[")) {
      const close = authority.indexOf("]");
      if (close < 0) return null;
      host = authority.slice(1, close);
    } else {
      const colon = authority.indexOf(":");
      host = colon >= 0 ? authority.slice(0, colon) : authority;
    }
    if (host === "") return null;
    let path = "";
    if (tail.startsWith("/")) {
      let pathEnd = tail.length;
      for (let i = 0; i < tail.length; i++)
        if ((tail[i] === "?" || tail[i] === "#") && i < pathEnd)
          pathEnd = i;
      path = tail.slice(0, pathEnd);
    }
    return { scheme, host, path };
  };
  const ckTrustworthy = (scheme, host) =>
    ckEqFold(scheme, "https") || ckEqFold(scheme, "wss")
    || ckEqFold(host, "localhost")
    || (host.length >= 10
        && ckEqFold(host.slice(host.length - 10), ".localhost"))
    || host === "127.0.0.1" || host === "::1";
  const ckCopy = (c) => ({ ...c });
  const ckJarFind = (jar, name, domain, path) =>
    jar.entries.find((e) => e.cookie.name === name
      && e.cookie.domain === domain && e.cookie.path === path) ?? null;
  const ckJarInsert = (jar, entry) => {
    const domain = entry.domain ?? "";
    const path = entry.path ?? "";
    const old = ckJarFind(jar, entry.name, domain, path);
    if (old) {
      old.cookie = entry;
      return 1; // replaced, keeps seq + position
    }
    jar.entries.push({ cookie: entry, seq: jar.nextSeq++ });
    return 0;
  };
  const ckJarEvict = (jar, now) => {
    const before = jar.entries.length;
    jar.entries = jar.entries.filter((e) =>
      e.cookie.expires === null || e.cookie.expires > now);
    return before - jar.entries.length;
  };
  // SA_COOKIE_STORE_* outcome: 0 stored, 1 replaced, 2 deleted,
  // 3 ignored-expired, 4 rejected.
  const ckJarStoreParsed = (jar, url, parsed, now) => {
    if (jar.policy === 1) return 4;
    const hostLower = url.host.toLowerCase();
    let domain, hostOnly;
    if (parsed.domain !== null && jar.policy !== 2) {
      if (!ckDomainMatch(parsed.domain, hostLower)) return 4;
      domain = parsed.domain;
      hostOnly = false;
    } else {
      domain = hostLower;
      hostOnly = true;
    }
    if (parsed.secure && !ckTrustworthy(url.scheme, hostLower))
      return 4;
    const path = parsed.path ?? ckDefaultPath(url.path);
    let expires;
    if (parsed.maxAge !== null) {
      if (parsed.maxAge <= 0n) expires = now;
      else {
        const sum = now + parsed.maxAge;
        expires = sum > 9223372036854775807n
          ? 9223372036854775807n : sum;
      }
    } else expires = parsed.expires;
    const entry = ckCopy(parsed);
    entry.domain = domain;
    entry.hostOnly = hostOnly;
    entry.path = path;
    entry.expires = expires;
    entry.maxAge = null;
    if (expires !== null && expires <= now) {
      const old = ckJarFind(jar, entry.name, domain, path);
      if (old) {
        jar.entries = jar.entries.filter((e) => e !== old);
        return 2;
      }
      return 3;
    }
    return ckJarInsert(jar, entry);
  };
  const ckJarHeaderValue = (jar, url, now) => {
    ckJarEvict(jar, now);
    const matches = jar.entries.filter((e) => {
      const c = e.cookie;
      const domain = c.domain ?? "";
      const path = c.path ?? "";
      return (c.hostOnly ? ckEqFold(domain, url.host)
                         : ckDomainMatch(domain, url.host))
        && ckPathMatch(path, url.path)
        && (!c.secure || ckTrustworthy(url.scheme, url.host));
    });
    if (matches.length === 0) return null;
    matches.sort((a, b) => {
      const pa = (a.cookie.path ?? "").length;
      const pb = (b.cookie.path ?? "").length;
      return pa !== pb ? pb - pa : a.seq - b.seq;
    });
    return matches.map((e) => ckSerialize(e.cookie, true)).join("; ");
  };
  const ckJarSaveText = (jar) => {
    let out = "# Netscape HTTP Cookie File\n"
      + "# Written by sa_std (sa_cookie_jar_save). "
      + "HttpOnly cookies carry the #HttpOnly_ prefix.\n\n";
    for (const e of jar.entries) {
      const c = e.cookie;
      if (c.httpOnly) out += "#HttpOnly_";
      if (!c.hostOnly) out += ".";
      out += (c.domain ?? "") + "\t"
        + (c.hostOnly ? "FALSE" : "TRUE") + "\t"
        + (c.path ?? "") + "\t"
        + (c.secure ? "TRUE" : "FALSE") + "\t"
        + (c.expires === null ? "0" : String(c.expires)) + "\t"
        + c.name + "\t" + c.value + "\n";
    }
    return out;
  };
  const ckParseBoolWord = (s) =>
    s === "TRUE" ? true : s === "FALSE" ? false : null;
  const ckParseI64Strict = (s) => {
    if (s.length === 0) return null;
    let neg = false, start = 0;
    if (s[0] === "-") { neg = true; start = 1; }
    else if (s[0] === "+") start = 1;
    if (start >= s.length) return null;
    const limit = neg ? 9223372036854775808n : 9223372036854775807n;
    let v = 0n;
    for (let i = start; i < s.length; i++) {
      const c = s[i];
      if (c < "0" || c > "9") return null;
      const digit = BigInt(c.charCodeAt(0) - 48);
      if (v > (limit - digit) / 10n) return null;
      v = v * 10n + digit;
    }
    return neg ? -v : v;
  };
  // Ok: entries array; Error: detail string for sa_cookie_last_error.
  const ckParseNetscape = (data) => {
    const pending = [];
    const lines = data.split("\n");
    for (let li = 0; li < lines.length; li++) {
      let line = lines[li];
      if (line.endsWith("\r")) line = line.slice(0, -1);
      if (line === "") continue;
      let httpOnly = false;
      if (line.startsWith("#HttpOnly_")) {
        httpOnly = true;
        line = line.slice(10);
      } else if (line[0] === "#") continue;
      const fields = line.split("\t");
      const nf = fields.length;
      const no = li + 1;
      if (nf > 7)
        return `cookie: netscape line ${no} has too many fields`;
      if (nf !== 7)
        return `cookie: netscape line ${no} has ${nf} fields, want 7`;
      const flagAll = ckParseBoolWord(fields[1]);
      const secure = ckParseBoolWord(fields[3]);
      const expiresRaw = ckParseI64Strict(fields[4]);
      if (flagAll === null)
        return `cookie: netscape line ${no} has a bad domain flag`;
      if (secure === null)
        return `cookie: netscape line ${no} has a bad secure flag`;
      if (expiresRaw === null)
        return `cookie: netscape line ${no} has a bad expiry`;
      const domain = fields[0].startsWith(".")
        ? fields[0].slice(1) : fields[0];
      if (!ckValidDomain(domain))
        return `cookie: netscape line ${no} has a bad domain`;
      if (!ckValidName(fields[5]))
        return `cookie: netscape line ${no} has a bad name`;
      if (!ckValidValue(fields[6]))
        return `cookie: netscape line ${no} has a bad value`;
      if (!fields[2].startsWith("/"))
        return `cookie: netscape line ${no} has a bad path`;
      const entry = ckNewCookie(fields[5], fields[6]);
      entry.domain = domain.toLowerCase();
      entry.hostOnly = !flagAll;
      entry.path = fields[2];
      entry.expires = expiresRaw === 0n ? null : expiresRaw;
      entry.secure = secure;
      entry.httpOnly = httpOnly;
      pending.push(entry);
    }
    return pending;
  };
  const ckJarGet = (h) => ckJars.get(ckKey(h)) ?? null;
  const ckJarStoreAt = (jarH, urlPtr, urlLen, scPtr, scLen, now, out) => {
    if (out === 0n) return 1n;
    const jar = ckJarGet(jarH);
    if (!jar) return 2n;
    if ((urlLen > 0n && urlPtr === 0n)
        || (scLen > 0n && scPtr === 0n)) return 1n;
    try {
      const url = ckSplitUrl(ckRead(urlPtr, urlLen));
      if (!url) return 1n;
      const parsed = ckParseSetCookie(ckRead(scPtr, scLen));
      if (!parsed) return 1n;
      storeU32(out, ckJarStoreParsed(jar, url, parsed, now));
      return 0n;
    } catch { return 1n; }
  };
  const ckJarHeaderAt = (jarH, urlPtr, urlLen, now, outPtr, outLen) => {
    if (outPtr === 0n || outLen === 0n) return 1n;
    storeU64(outPtr, 0n);
    storeU64(outLen, 0n);
    const jar = ckJarGet(jarH);
    if (!jar) return 2n;
    if (urlLen > 0n && urlPtr === 0n) return 1n;
    try {
      const url = ckSplitUrl(ckRead(urlPtr, urlLen));
      if (!url) return 1n;
      const header = ckJarHeaderValue(jar, url, now);
      if (header === null) return 3n;
      return ckOutString(outPtr, outLen, header);
    } catch { return 1n; }
  };
  Object.assign(env, {
    sa_cookie_jar_new() {
      const h = ckNextHandle++;
      ckJars.set(h, { policy: 0, entries: [], nextSeq: 1 });
      return BigInt(h);
    },
    sa_cookie_jar_free(h) {
      return ckJars.delete(ckKey(h)) ? 0n : 2n;
    },
    sa_cookie_jar_set_policy(h, policy) {
      const jar = ckJarGet(h);
      if (!jar) return 2n;
      const p = BigInt.asUintN(32, policy);
      if (p > 2n) return 1n;
      jar.policy = Number(p);
      return 0n;
    },
    sa_cookie_jar_policy(h, out) {
      if (out === 0n) return 1n;
      storeU32(out, 0);
      const jar = ckJarGet(h);
      if (!jar) return 2n;
      storeU32(out, jar.policy);
      return 0n;
    },
    sa_cookie_jar_store(jarH, urlPtr, urlLen, scPtr, scLen, now, out) {
      return ckJarStoreAt(jarH, urlPtr, urlLen, scPtr, scLen, now, out);
    },
    sa_cookie_jar_header(jarH, urlPtr, urlLen, now, outPtr, outLen) {
      return ckJarHeaderAt(jarH, urlPtr, urlLen, now, outPtr, outLen);
    },
    sa_cookie_jar_count(h, out) {
      if (out === 0n) return 1n;
      storeU64(out, 0n);
      const jar = ckJarGet(h);
      if (!jar) return 2n;
      storeU64(out, BigInt(jar.entries.length));
      return 0n;
    },
    sa_cookie_jar_at(h, index) {
      const jar = ckJarGet(h);
      if (!jar) return 0n;
      if (index < 0n || index >= BigInt(jar.entries.length))
        return 0n;
      const copy = ckCopy(jar.entries[Number(index)].cookie);
      copy.maxAge = null;
      return ckRegister(copy);
    },
    sa_cookie_jar_clear(h) {
      const jar = ckJarGet(h);
      if (!jar) return 2n;
      jar.entries = [];
      return 0n;
    },
    sa_cookie_jar_evict_expired(h, now, out) {
      if (out === 0n) return 1n;
      storeU64(out, 0n);
      const jar = ckJarGet(h);
      if (!jar) return 2n;
      storeU64(out, BigInt(ckJarEvict(jar, now)));
      return 0n;
    },
    sa_cookie_jar_save(h, pathPtr, pathLen) {
      const jar = ckJarGet(h);
      if (!jar) return 2n;
      if (pathLen > 0n && pathPtr === 0n) return 1n;
      if (pathLen === 0n) return 1n;
      try {
        writeFileSync(memStr(pathPtr, pathLen),
                      Buffer.from(ckJarSaveText(jar), "latin1"));
        return 0n;
      } catch { return 6n; }
    },
    sa_cookie_jar_load(h, pathPtr, pathLen, out) {
      if (out === 0n) return 1n;
      storeU64(out, 0n);
      const jar = ckJarGet(h);
      if (!jar) return 2n;
      if (pathLen > 0n && pathPtr === 0n) return 1n;
      if (pathLen === 0n) return 1n;
      try {
        const data = readFileSync(memStr(pathPtr, pathLen));
        if (data.length > 16 * 1024 * 1024) return 6n;
        const parsed = ckParseNetscape(data.toString("latin1"));
        if (typeof parsed === "string") {
          ckErr = parsed;
          return 1n;
        }
        for (const entry of parsed) ckJarInsert(jar, entry);
        storeU64(out, BigInt(parsed.length));
        return 0n;
      } catch { return 6n; }
    },
    sa_cookie_jar_request_header(jarH, urlPtr, urlLen, outPtr, outLen) {
      return ckJarHeaderAt(jarH, urlPtr, urlLen,
                           BigInt(Math.floor(Date.now() / 1000)),
                           outPtr, outLen);
    },
    sa_cookie_jar_store_response(jarH, urlPtr, urlLen, scPtr, scLen) {
      // outcome discarded, as in the sci hook; status still returned
      const scratch = hostAlloc(Buffer.alloc(8));
      return ckJarStoreAt(jarH, urlPtr, urlLen, scPtr, scLen,
                          BigInt(Math.floor(Date.now() / 1000)), scratch);
    },
  });
}
function pureChunk2(H, S, env) {
  const { memBytes, memView, memU8, memStr, hostAlloc, storeU32, storeU64, probeAlloc, probeEntry, probeDelete, writeMem } = H;
  // ---- tui surface (unit 46; interp sa_std_tui_*, lib/tui.ml) ----
  // Cell-buffer sessions with diff rendering; codes 0 ok, 1 bad
  // arg, 2 bad handle, 3 out of range, 5 capacity, 6 io, 8 not a
  // tty, 9 out too small (out_len still written, diff uncommitted).
  const TUI_MAX_COLS = 512, TUI_MAX_ROWS = 256, TUI_MAX_SESS = 16;
  const TUI_MAX_QUEUE = 4096;
  const tuiDefault = () => ({ cp: 32, fg: 0xFFFFFFFF, bg: 0xFFFFFFFF,
                              attrs: 0 });
  const tuiInvalid = () => ({ cp: -1, fg: 0, bg: 0, attrs: 0 });
  const tuiSessions = new Map();
  let tuiNextHandle = 1;
  const tuiKey = (h) => Number(BigInt.asIntN(63, h));
  const tuiGet = (h) => tuiSessions.get(tuiKey(h)) ?? null;
  const tuiU32 = (v) => Number(BigInt.asUintN(32, v));
  const tuiInvalidate = (s) => {
    s.prev = Array.from({ length: s.cols * s.rows }, tuiInvalid);
  };
  const tuiSetCell = (s, x, y, cp, fg, bg, attrs) => {
    if (x < 0 || x >= s.cols || y < 0 || y >= s.rows) return 3;
    if (cp < 0 || cp > 0x10FFFF || (cp >= 0xD800 && cp <= 0xDFFF))
      return 1;
    s.cur[y * s.cols + x] =
      { cp: cp === 0 ? 32 : cp, fg, bg, attrs: attrs & 0x7F };
    return 0;
  };
  // interp utf8_decode: invalid bytes decode as byte value, width 1
  const tuiUtf8Decode = (buf, i) => {
    const n = buf.length, b0 = buf[i];
    const cont = (j) => j < n && (buf[j] & 0xC0) === 0x80;
    if (b0 < 0x80) return [b0, 1];
    if ((b0 & 0xE0) === 0xC0 && cont(i + 1))
      return [((b0 & 0x1F) << 6) | (buf[i + 1] & 0x3F), 2];
    if ((b0 & 0xF0) === 0xE0 && cont(i + 1) && cont(i + 2))
      return [((b0 & 0x0F) << 12) | ((buf[i + 1] & 0x3F) << 6)
              | (buf[i + 2] & 0x3F), 3];
    if ((b0 & 0xF8) === 0xF0 && cont(i + 1) && cont(i + 2)
        && cont(i + 3))
      return [((b0 & 0x07) << 18) | ((buf[i + 1] & 0x3F) << 12)
              | ((buf[i + 2] & 0x3F) << 6) | (buf[i + 3] & 0x3F), 4];
    return [b0, 1];
  };
  const TUI_ATTR_SGR = [[1, "1"], [2, "2"], [4, "3"], [8, "4"],
                        [16, "5"], [32, "7"], [64, "9"]];
  const tuiAddUtf8 = (chunks, cp) => {
    if (cp < 0x80) chunks.push(Buffer.from([cp]));
    else if (cp < 0x800)
      chunks.push(Buffer.from([0xC0 | (cp >> 6), 0x80 | (cp & 0x3F)]));
    else if (cp < 0x10000)
      chunks.push(Buffer.from([0xE0 | (cp >> 12),
        0x80 | ((cp >> 6) & 0x3F), 0x80 | (cp & 0x3F)]));
    else
      chunks.push(Buffer.from([0xF0 | (cp >> 18),
        0x80 | ((cp >> 12) & 0x3F), 0x80 | ((cp >> 6) & 0x3F),
        0x80 | (cp & 0x3F)]));
  };
  // Diff render; commits prev := cur (interp Tui.render).
  const tuiRender = (s) => {
    const chunks = [];
    let any = false;
    for (let y = 0; y < s.rows; y++)
      for (let x = 0; x < s.cols; x++) {
        const i = y * s.cols + x, c = s.cur[i], p = s.prev[i];
        if (c.cp !== p.cp || c.fg !== p.fg || c.bg !== p.bg
            || c.attrs !== p.attrs) {
          any = true;
          let head = `\x1b[${y + 1};${x + 1}H\x1b[0`;
          for (const [bit, code] of TUI_ATTR_SGR)
            if (c.attrs & bit) head += ";" + code;
          if (c.fg !== 0xFFFFFFFF)
            head += `;38;2;${(c.fg >> 16) & 0xFF};${(c.fg >> 8) & 0xFF};${c.fg & 0xFF}`;
          if (c.bg !== 0xFFFFFFFF)
            head += `;48;2;${(c.bg >> 16) & 0xFF};${(c.bg >> 8) & 0xFF};${c.bg & 0xFF}`;
          chunks.push(Buffer.from(head + "m", "latin1"));
          tuiAddUtf8(chunks, c.cp === 0 ? 32 : c.cp);
        }
      }
    if (any) chunks.push(Buffer.from("\x1b[0m", "latin1"));
    s.prev = s.cur.map((c) => ({ ...c }));
    return Buffer.concat(chunks);
  };
  const tuiRenderPeek = (s) => {
    const saved = s.prev;
    const out = tuiRender(s);
    s.prev = saved;
    return out;
  };
  const TUI_ENTER_SEQ = "\x1b[?1049h\x1b[?1000h\x1b[?1006h\x1b[?25l\x1b[2J\x1b[H";
  const TUI_LEAVE_SEQ = "\x1b[?25h\x1b[?1006l\x1b[?1000l\x1b[?1049l";
  const tuiWriteStdout = (buf) => {
    let off = 0;
    while (off < buf.length) {
      const n = writeSync(1, buf, off, buf.length - off);
      if (n <= 0) throw new Error("EIO");
      off += n;
    }
  };
  const tuiLeave = (s) => {
    if (!s.entered) return 0;
    s.entered = false;
    let rc = 0;
    try { tuiWriteStdout(Buffer.from(TUI_LEAVE_SEQ, "latin1")); }
    catch { rc = 6; }
    if (s.rawSet) {
      s.rawSet = false;
      try { process.stdin.setRawMode(false); } catch { rc = 6; }
    }
    return rc;
  };
  const tuiEnter = (s) => {
    if (s.entered) return 0;
    if (!process.stdin.isTTY) return 8;
    try { process.stdin.setRawMode(true); } catch { return 6; }
    try { tuiWriteStdout(Buffer.from(TUI_ENTER_SEQ, "latin1")); }
    catch {
      try { process.stdin.setRawMode(false); } catch { /* keep 6 */ }
      return 6;
    }
    s.rawSet = true;
    s.entered = true;
    tuiInvalidate(s);
    return 0;
  };
  // ---- events (interp parse_queue / poll_event) ----
  const tuiNoEvent = () =>
    ({ kind: 0, code: 0, x: 0, y: 0, mods: 0, button: 0 });
  const tuiKeyEvent = (code, mods) =>
    ({ kind: 1, code, x: 0, y: 0, mods, button: 0 });
  const tuiConsume = (s, n) => { s.queue = s.queue.subarray(n); };
  const tuiParseQueue = (s) => {
    const q = s.queue, n = q.length;
    if (n === 0) return null;
    if (q[0] !== 0x1B) {
      const [cp, w] = tuiUtf8Decode(q, 0);
      if (w === 1 && q[0] >= 0xC0 && n < 4) {
        const need = (q[0] & 0xE0) === 0xC0 ? 2
          : (q[0] & 0xF0) === 0xE0 ? 3
          : (q[0] & 0xF8) === 0xF0 ? 4 : 1;
        if (n < need) return null;
      }
      tuiConsume(s, w);
      const mods = cp >= 1 && cp <= 26 && cp !== 9 && cp !== 13
        ? 4 : 0;
      return tuiKeyEvent(cp, mods);
    }
    if (n === 1) {
      tuiConsume(s, 1);
      return tuiKeyEvent(27, 0);
    }
    if (q[1] === 0x5B) { // CSI
      let i = 2;
      while (i < n && q[i] >= 0x30 && q[i] <= 0x3F) i++;
      const pEnd = i;
      while (i < n && q[i] >= 0x20 && q[i] <= 0x2F) i++;
      if (i >= n) return null;
      const final = String.fromCharCode(q[i]);
      const params = q.subarray(2, pEnd).toString("latin1");
      tuiConsume(s, i + 1);
      const nums = params === "" ? []
        : (params[0] === "<" ? params.slice(1) : params)
            .split(";")
            .map((p) => (/^[+-]?\d+$/.test(p) ? parseInt(p, 10) : 0));
      const nth = (k, d) => (k < nums.length ? nums[k] : d);
      const modOf = (m) => (m <= 1 ? 0 : (m - 1) & 7);
      if (params.length > 0 && params[0] === "<"
          && (final === "M" || final === "m")) {
        const b = nth(0, 0);
        const mods = (b & 4 ? 1 : 0) | (b & 8 ? 2 : 0)
          | (b & 16 ? 4 : 0);
        const button = b & 64 ? 64 + (b & 1) : b & 3;
        const code = final === "m" ? 0 : b & 32 ? 2 : 1;
        return { kind: 2, code, x: Math.max(0, nth(1, 1) - 1),
                 y: Math.max(0, nth(2, 1) - 1), mods, button };
      }
      const mods = modOf(nth(1, 1));
      let code = 0;
      if (final === "A") code = 1001;
      else if (final === "B") code = 1002;
      else if (final === "C") code = 1003;
      else if (final === "D") code = 1004;
      else if (final === "H") code = 1005;
      else if (final === "F") code = 1006;
      else if (final === "Z") code = 1023;
      else if (final === "~") {
        const map = { 1: 1005, 7: 1005, 2: 1009, 3: 1010, 4: 1006,
          8: 1006, 5: 1007, 6: 1008, 11: 1011, 12: 1012, 13: 1013,
          14: 1014, 15: 1015, 17: 1016, 18: 1017, 19: 1018,
          20: 1019, 21: 1020, 23: 1021, 24: 1022 };
        code = map[nth(0, 0)] ?? 0;
      }
      if (code === 0) return tuiNoEvent();
      return tuiKeyEvent(code, final === "Z" ? mods | 1 : mods);
    }
    if (q[1] === 0x4F) { // SS3
      if (n < 3) return null;
      const final = String.fromCharCode(q[2]);
      tuiConsume(s, 3);
      const map = { A: 1001, B: 1002, C: 1003, D: 1004, H: 1005,
                    F: 1006, P: 1011, Q: 1012, R: 1013, S: 1014 };
      const code = map[final] ?? 0;
      return code === 0 ? tuiNoEvent() : tuiKeyEvent(code, 0);
    }
    const [cp, w] = tuiUtf8Decode(q, 1); // Alt + key
    tuiConsume(s, 1 + w);
    return tuiKeyEvent(cp, 2);
  };
  const tuiSleepMs = (ms) => {
    if (ms > 0)
      Atomics.wait(new Int32Array(new SharedArrayBuffer(4)), 0, 0, ms);
  };
  // One stdin read of up to 1024 bytes; null = would block (only
  // when a deadline applies).  Throws on io error (interp rc 6).
  const tuiReadStdin = (blocking) => {
    const buf = Buffer.alloc(1024);
    const handle = process.stdin._handle;
    if (!blocking && handle && typeof handle.setBlocking === "function") {
      handle.setBlocking(false);
      try {
        const got = readSync(0, buf, 0, 1024, null);
        return buf.subarray(0, got);
      } catch (e) {
        if (e && e.code === "EAGAIN") return null;
        throw e;
      } finally {
        try { handle.setBlocking(true); } catch { /* ignore */ }
        process.stdin.unref?.();
      }
    }
    const got = readSync(0, buf, 0, 1024, null);
    return buf.subarray(0, got);
  };
  const tuiPollEvent = (s, timeoutMs) => {
    let ev = tuiParseQueue(s);
    if (ev) return [0, ev];
    const deadline = timeoutMs < 0 ? null : Date.now() + timeoutMs;
    for (;;) {
      if (deadline !== null && Date.now() >= deadline) {
        if (s.queue.length > 0 && s.queue[0] === 0x1B) {
          tuiConsume(s, 1);
          return [0, tuiKeyEvent(27, 0)];
        }
        return [0, tuiNoEvent()];
      }
      let chunk;
      try { chunk = tuiReadStdin(deadline === null); }
      catch { return [6, tuiNoEvent()]; }
      if (chunk === null) {
        tuiSleepMs(Math.min(5, deadline - Date.now()));
        continue;
      }
      if (chunk.length === 0)
        return [0, { ...tuiNoEvent(), kind: 4 }];
      s.queue = Buffer.concat([s.queue, chunk]);
      ev = tuiParseQueue(s);
      if (ev) return [0, ev];
    }
  };
  Object.assign(env, {
    sa_std_tui_supported(out) {
      if (out === 0n) return 1n;
      storeU32(out, 15);
      return 0n;
    },
    sa_std_tui_create(cols, rows, out) {
      if (out === 0n) return 1n;
      storeU64(out, 0n);
      if (cols < 1n || cols > BigInt(TUI_MAX_COLS)
          || rows < 1n || rows > BigInt(TUI_MAX_ROWS)) return 1n;
      if (tuiSessions.size >= TUI_MAX_SESS) return 5n;
      const c = Number(cols), r = Number(rows);
      const h = tuiNextHandle++;
      tuiSessions.set(h, {
        cols: c, rows: r,
        cur: Array.from({ length: c * r }, tuiDefault),
        prev: Array.from({ length: c * r }, tuiInvalid),
        entered: false, queue: Buffer.alloc(0),
      });
      storeU64(out, BigInt(h));
      return 0n;
    },
    sa_std_tui_destroy(h) {
      const s = tuiGet(h);
      if (!s) return 2n;
      tuiSessions.delete(tuiKey(h));
      tuiLeave(s);
      return 0n;
    },
    sa_std_tui_resize(h, cols, rows) {
      const s = tuiGet(h);
      if (!s) return 2n;
      if (cols < 1n || cols > BigInt(TUI_MAX_COLS)
          || rows < 1n || rows > BigInt(TUI_MAX_ROWS)) return 1n;
      const c = Number(cols), r = Number(rows);
      const cur = Array.from({ length: c * r }, tuiDefault);
      const w = Math.min(c, s.cols), hh = Math.min(r, s.rows);
      for (let y = 0; y < hh; y++)
        for (let x = 0; x < w; x++)
          cur[y * c + x] = s.cur[y * s.cols + x];
      s.cols = c; s.rows = r; s.cur = cur;
      tuiInvalidate(s);
      return 0n;
    },
    sa_std_tui_size(h, outCols, outRows) {
      const s = tuiGet(h);
      if (!s) return 2n;
      if (outCols === 0n || outRows === 0n) return 1n;
      storeU64(outCols, BigInt(s.cols));
      storeU64(outRows, BigInt(s.rows));
      return 0n;
    },
    sa_std_tui_clear(h) {
      const s = tuiGet(h);
      if (!s) return 2n;
      s.cur = Array.from({ length: s.cols * s.rows }, tuiDefault);
      return 0n;
    },
    sa_std_tui_invalidate(h) {
      const s = tuiGet(h);
      if (!s) return 2n;
      tuiInvalidate(s);
      return 0n;
    },
    sa_std_tui_set_cell(h, x, y, cp, fg, bg, attrs) {
      const s = tuiGet(h);
      if (!s) return 2n;
      if (x < 0n || x >= BigInt(s.cols)
          || y < 0n || y >= BigInt(s.rows)) return 3n;
      return BigInt(tuiSetCell(s, Number(x), Number(y), tuiU32(cp),
                               tuiU32(fg), tuiU32(bg), tuiU32(attrs)));
    },
    sa_std_tui_write_text(h, x, y, textPtr, len, fg, bg, attrs,
                          outWritten) {
      const s = tuiGet(h);
      if (!s) return 2n;
      if (outWritten === 0n) return 1n;
      storeU64(outWritten, 0n);
      if (x < 0n || x >= BigInt(s.cols)
          || y < 0n || y >= BigInt(s.rows)) return 3n;
      if (len < 0n || len > 1048576n) return 1n;
      if (len > 0n && textPtr === 0n) return 1n;
      const text = len === 0n ? Buffer.alloc(0)
                              : memBytes(textPtr, len);
      const x0 = Number(x);
      let cx = x0, cy = Number(y), written = 0, stop = false;
      for (let i = 0; i < text.length && !stop;) {
        const [cp, w] = tuiUtf8Decode(text, i);
        i += w;
        if (cp === 10) {
          cx = x0; cy++;
          if (cy >= s.rows) stop = true;
        } else if (cp === 13) cx = x0;
        else if (cp < 32 || cp === 127) { /* skip */ }
        else if (cx >= s.cols) stop = true;
        else {
          // interp counts the cell even when set_cell rejects cp
          tuiSetCell(s, cx, cy, cp, tuiU32(fg), tuiU32(bg),
                     tuiU32(attrs));
          cx++; written++;
        }
      }
      storeU64(outWritten, BigInt(written));
      return 0n;
    },
    sa_std_tui_render(h, out, cap, outLen) {
      const s = tuiGet(h);
      if (!s) return 2n;
      if (outLen === 0n) return 1n;
      const bytes = tuiRenderPeek(s);
      storeU64(outLen, BigInt(bytes.length));
      if (cap < 0n || cap < BigInt(bytes.length)) return 9n;
      if (bytes.length > 0 && out === 0n) return 1n;
      tuiRender(s);
      if (bytes.length > 0) writeMem(out, bytes);
      return 0n;
    },
    sa_std_tui_feed(h, bytesPtr, len) {
      const s = tuiGet(h);
      if (!s) return 2n;
      if (len < 0n || len > 1048576n) return 1n;
      if (len > 0n && bytesPtr === 0n) return 1n;
      const bytes = len === 0n ? Buffer.alloc(0)
                               : memBytes(bytesPtr, len);
      if (s.queue.length + bytes.length > TUI_MAX_QUEUE) return 5n;
      s.queue = Buffer.concat([s.queue, bytes]);
      return 0n;
    },
    sa_std_tui_enter(h) {
      const s = tuiGet(h);
      if (!s) return 2n;
      return BigInt(tuiEnter(s));
    },
    sa_std_tui_leave(h) {
      const s = tuiGet(h);
      if (!s) return 2n;
      return BigInt(tuiLeave(s));
    },
    sa_std_tui_flush(h) {
      const s = tuiGet(h);
      if (!s) return 2n;
      const bytes = tuiRender(s); // commits even if write fails
      try { tuiWriteStdout(bytes); return 0n; }
      catch { return 6n; }
    },
    sa_std_tui_poll_event(h, timeoutMs, outEvent) {
      const s = tuiGet(h);
      if (!s) return 2n;
      if (outEvent === 0n) return 1n;
      const t = timeoutMs > 2147483647n ? 2147483647
        : timeoutMs < -2147483648n ? -1 : Number(timeoutMs);
      const [rc, ev] = tuiPollEvent(s, t);
      const fields = [ev.kind, ev.code, ev.x, ev.y, ev.mods,
                      ev.button, 0, 0];
      fields.forEach((v, i) =>
        storeU32(outEvent + BigInt(4 * i), v));
      return BigInt(rc);
    },
  });
}
function pureChunk3(H, S, env) {
  const { memBytes, memView, memU8, memStr, hostAlloc, storeU32, storeU64, probeAlloc, probeEntry, probeDelete, writeMem } = H;
  // ---- tree-sitter core parse/node (unit 48a; interp sa_ts_*) ----
  // interp dlopens libtree-sitter + grammar .so files (lib/ts.ml);
  // the node host has no dlopen/FFI path, so this is the
  // missing-library surface exactly as interp behaves with no
  // core present: available=0, parser/parse paths return
  // ERR_UNSUPPORTED (8) after sci-order argument validation and
  // out-slot clearing, and every handle op returns ERR_HANDLE
  // (2) because the registries stay empty (no handle can ever be
  // minted). Codes: 0 ok, 1 invalid, 2 handle, 8 unsupported.
  const tsValidName = (ptr, len) => {
    if (ptr === 0n || len === 0n || len > 64n) return false;
    const b = memBytes(ptr, len);
    for (const n of b)
      if (!((n >= 97 && n <= 122) || (n >= 48 && n <= 57) || n === 95))
        return false;
    return true;
  };
  const tsOutHandle = (out, status) => {
    if (out === 0n) return 1n;
    storeU64(out, 0n);
    return status;
  };
  const tsOutU32 = (out) => {
    if (out === 0n) return 1n;
    storeU32(out, 0);
    return 2n;
  };
  const tsOutPair = (a, b) => {
    if (a === 0n || b === 0n) return 1n;
    storeU32(a, 0);
    storeU32(b, 0);
    return 2n;
  };
  Object.assign(env, {
    sa_ts_available() { return 0n; },
    sa_ts_parser_new(out) { return tsOutHandle(out, 8n); },
    sa_ts_parser_free() { return 2n; },
    sa_ts_parser_set_language(h, name, len) {
      // name validated before the core probe (interp order)
      if (!tsValidName(name, len)) return 1n;
      return 8n;
    },
    sa_ts_parse(h, src, len, out) {
      if (out === 0n) return 1n;
      storeU64(out, 0n);
      if (src === 0n || len > 0xffffffffn) return 1n;
      return 8n;
    },
    sa_ts_tree_free() { return 2n; },
    sa_ts_tree_root(h, out) { return tsOutHandle(out, 2n); },
    // buffer surface: handle checked first, out_len untouched
    sa_ts_tree_sexp() { return 2n; },
    sa_ts_node_free() { return 2n; },
    sa_ts_node_type() { return 2n; },
    sa_ts_node_text() { return 2n; },
    sa_ts_node_byte_range(h, a, b) { return tsOutPair(a, b); },
    sa_ts_node_child_count(h, out) { return tsOutU32(out); },
    sa_ts_node_named_child_count(h, out) { return tsOutU32(out); },
    sa_ts_node_child(h, index, named, out) {
      return tsOutHandle(out, 2n);
    },
    sa_ts_node_child_by_field(h, field, len, out) {
      if (out === 0n) return 1n;
      storeU64(out, 0n);
      if (field === 0n || len === 0n || len > 64n) return 1n;
      return 2n;
    },
    sa_ts_node_parent(h, out) { return tsOutHandle(out, 2n); },
    sa_ts_node_is_named(h, out) { return tsOutU32(out); },
    sa_ts_node_is_missing(h, out) { return tsOutU32(out); },
    sa_ts_node_has_error(h, out) { return tsOutU32(out); },
    sa_ts_node_start_point(h, a, b) { return tsOutPair(a, b); },
    sa_ts_node_end_point(h, a, b) { return tsOutPair(a, b); },
  });
  // ---- tree-sitter query + incremental (unit 48b) ----
  // Same missing-library surface: query/cursor creation returns
  // 8 after validation, every handle op returns 2.
  Object.assign(env, {
    sa_ts_query_new(lang, llen, src, slen, out, errOff, errKind) {
      if (out === 0n) return 1n;
      storeU64(out, 0n);
      if (errOff !== 0n) storeU32(errOff, 0);
      if (errKind !== 0n) storeU32(errKind, 0);
      if (!tsValidName(lang, llen)) return 1n;
      if (src === 0n || slen > 0xffffffffn) return 1n;
      return 8n;
    },
    sa_ts_query_free() { return 2n; },
    sa_ts_query_pattern_count(h, out) { return tsOutU32(out); },
    sa_ts_query_capture_count(h, out) { return tsOutU32(out); },
    // handle checked first, out_len untouched
    sa_ts_query_capture_name() { return 2n; },
    sa_ts_query_cursor_new(out) { return tsOutHandle(out, 8n); },
    sa_ts_query_cursor_free() { return 2n; },
    sa_ts_query_exec() { return 2n; },
    sa_ts_query_next_match(h, has, pattern, captures) {
      if (has === 0n || pattern === 0n || captures === 0n) return 1n;
      storeU32(has, 0);
      storeU32(pattern, 0);
      storeU32(captures, 0);
      return 2n;
    },
    sa_ts_query_match_capture(h, index, out, capture) {
      if (out === 0n || capture === 0n) return 1n;
      storeU64(out, 0n);
      storeU32(capture, 0);
      return 2n;
    },
    sa_ts_tree_edit() { return 2n; },
    sa_ts_parse_incremental(parser, old, src, len, out) {
      // old_tree = 0 rejected before the out slot is cleared
      if (old === 0n) return 1n;
      if (out === 0n) return 1n;
      storeU64(out, 0n);
      if (src === 0n || len > 0xffffffffn) return 1n;
      return 8n;
    },
  });
}
function pureChunk4(H, S, env) {
  const { memBytes, memView, memU8, memStr, hostAlloc, storeU32, storeU64, probeAlloc, probeEntry, probeDelete, writeMem } = H;
  const { tmF64Text } = S;
  // ---- toml parse + read layer (unit 52a; interp sa_toml_*) ----
  // TOML v1.0 document model mirroring lib/interp.ml toml_*:
  // kinds 1 string 2 int 3 float 4 bool 5 datetime(raw) 6 array
  // 7 table; insertion-ordered tables; created 0 implicit /
  // 1 dotted / 2 header / 3 inline. Byte strings ride as latin1.
  // Codes: 0 ok, 1 bad arg / wrong kind, 2 bad handle, 3 absent.
  const tmDocs = new Map();
  let tmNextHandle = 1;
  let tmErr = "";
  const tmKey = (h) => Number(BigInt.asIntN(63, BigInt(h)));
  const tmToInt = (v) => Number(BigInt.asIntN(63, BigInt(v)));
  const tmRead = (ptr, len) => {
    const n = tmToInt(len);
    if (n <= 0) return "";
    return memBytes(ptr, BigInt(n)).toString("latin1");
  };
  const tmOutStr = (outPtr, outLen, s) => {
    storeU64(outPtr, hostAlloc(Buffer.from(s, "latin1")));
    storeU64(outLen, BigInt(s.length));
  };
  const tmNewVal = (tk) => ({ tk, tb: false, ti: 0n, tf: 0, ts: "",
    ta: [], ttab: [], aot: false, created: 0, header: false });
  const tmNewTable = (created) => {
    const v = tmNewVal(7); v.created = created; return v;
  };
  class TmFail extends Error {}
  const tmParseDocument = (src) => {
    const n = src.length;
    let pos = 0;
    const fail = (dup, msg) => {
      let line = 1, col = 1;
      for (let i = 0; i < Math.min(pos, n); i++) {
        if (src[i] === "\n") { line++; col = 1; } else col++;
      }
      throw new TmFail(`toml: ${dup ? "duplicate key" : "syntax error"}`
        + ` (${msg}) at line ${line}, col ${col}`);
    };
    const peek = () => (pos < n ? src[pos] : null);
    const skipInlineWs = () => {
      while (pos < n && (src[pos] === " " || src[pos] === "\t")) pos++;
    };
    const skipComment = () => {
      if (peek() === "#")
        while (pos < n && src[pos] !== "\n") pos++;
    };
    const skipTrivia = () => {
      let go = true;
      while (go && pos < n) {
        const c = src[pos];
        if (c === " " || c === "\t" || c === "\n" || c === "\r") pos++;
        else if (c === "#") skipComment();
        else go = false;
      }
    };
    const expectEol = () => {
      skipInlineWs(); skipComment();
      if (pos < n) {
        if (src[pos] === "\r") pos++;
        if (pos < n && src[pos] === "\n") pos++;
        else fail(false, "expected end of line");
      }
    };
    const addUtf8 = (out, cp) => {
      if (cp < 0x80) out.push(String.fromCharCode(cp));
      else if (cp < 0x800) out.push(String.fromCharCode(
        0xc0 | (cp >> 6), 0x80 | (cp & 0x3f)));
      else if (cp < 0x10000) out.push(String.fromCharCode(
        0xe0 | (cp >> 12), 0x80 | ((cp >> 6) & 0x3f),
        0x80 | (cp & 0x3f)));
      else out.push(String.fromCharCode(
        0xf0 | (cp >> 18), 0x80 | ((cp >> 12) & 0x3f),
        0x80 | ((cp >> 6) & 0x3f), 0x80 | (cp & 0x3f)));
    };
    const parseEscape = (out) => {
      const c = peek();
      if (c === null) fail(false, "dangling escape");
      pos++;
      switch (c) {
        case "b": out.push("\b"); break;
        case "t": out.push("\t"); break;
        case "n": out.push("\n"); break;
        case "f": out.push("\f"); break;
        case "r": out.push("\r"); break;
        case '"': out.push('"'); break;
        case "\\": out.push("\\"); break;
        case "e": out.push("\x1b"); break;
        case "u": case "U": {
          const digits = c === "u" ? 4 : 8;
          if (pos + digits > n) fail(false, "short unicode escape");
          const hex = src.slice(pos, pos + digits);
          // OCaml int_of_string "0x..": underscores between digits ok
          if (!/^[0-9a-fA-F](_?[0-9a-fA-F])*$/.test(hex))
            fail(false, "bad unicode escape");
          const cp = parseInt(hex.replaceAll("_", ""), 16);
          pos += digits;
          if (cp > 0x10ffff || (cp >= 0xd800 && cp <= 0xdfff))
            fail(false, "invalid unicode scalar");
          addUtf8(out, cp);
          break;
        }
        default: fail(false, "unknown escape");
      }
    };
    const startsWith = (s) => src.startsWith(s, pos);
    const parseBasicString = (multiline) => {
      const out = [];
      if (multiline) {
        if (peek() === "\r") pos++;
        if (peek() === "\n") pos++;
      }
      let done = false;
      while (!done) {
        const c = peek();
        if (c === null) fail(false, "unterminated string");
        else if (multiline && startsWith('"""')) {
          pos += 3;
          let extra = 0;
          while (extra < 2 && peek() === '"') {
            out.push('"'); pos++; extra++;
          }
          done = true;
        } else if (!multiline && c === '"') { pos++; done = true; }
        else if (!multiline && c === "\n")
          fail(false, "newline in string");
        else if (c === "\\") {
          pos++;
          let trimmed = false;
          if (multiline) {
            let p = pos, sawWs = false;
            while (p < n && (src[p] === " " || src[p] === "\t"
                   || src[p] === "\n" || src[p] === "\r")) {
              sawWs = true; p++;
            }
            if (sawWs) { pos = p; trimmed = true; }
          }
          if (!trimmed) parseEscape(out);
        } else { out.push(c); pos++; }
      }
      return out.join("");
    };
    const parseLiteralString = (multiline) => {
      const out = [];
      if (multiline) {
        if (peek() === "\r") pos++;
        if (peek() === "\n") pos++;
      }
      let done = false;
      while (!done) {
        const c = peek();
        if (c === null) fail(false, "unterminated literal string");
        else if (multiline && startsWith("'''")) {
          pos += 3;
          let extra = 0;
          while (extra < 2 && peek() === "'") {
            out.push("'"); pos++; extra++;
          }
          done = true;
        } else if (!multiline && c === "'") { pos++; done = true; }
        else if (!multiline && c === "\n")
          fail(false, "newline in literal string");
        else { out.push(c); pos++; }
      }
      return out.join("");
    };
    const isBareKeyChar = (c) =>
      (c >= "A" && c <= "Z") || (c >= "a" && c <= "z")
      || (c >= "0" && c <= "9") || c === "_" || c === "-";
    const parseKeySegment = () => {
      skipInlineWs();
      const c = peek();
      if (c === null) fail(false, "expected key");
      if (c === '"') { pos++; return parseBasicString(false); }
      if (c === "'") { pos++; return parseLiteralString(false); }
      const start = pos;
      while (pos < n && isBareKeyChar(src[pos])) pos++;
      if (pos === start) fail(false, "expected key");
      return src.slice(start, pos);
    };
    const parseDottedKey = () => {
      const segs = [];
      let go = true;
      while (go) {
        segs.push(parseKeySegment());
        skipInlineWs();
        if (peek() === ".") pos++; else go = false;
      }
      return segs;
    };
    const findEntry = (table, key) => {
      const e = table.ttab.find(([k]) => k === key);
      return e ? e[1] : null;
    };
    const descend = (v) => {
      if (v.tk === 7) {
        if (v.created === 3)
          fail(false, "cannot extend an inline table");
        return v;
      }
      if (v.tk === 6 && v.aot) {
        const last = v.ta[v.ta.length - 1];
        if (last && last.tk === 7) return last;
        fail(false, "empty array of tables");
      }
      fail(false, "key conflicts with an existing value");
    };
    const navigate = (root, segs, flavor) => {
      let current = root;
      for (const seg of segs) {
        const entry = findEntry(current, seg);
        if (entry) current = descend(entry);
        else {
          const t = tmNewTable(flavor);
          current.ttab.push([seg, t]);
          current = t;
        }
      }
      return current;
    };
    const insertValue = (table, key, value) => {
      if (findEntry(table, key)) fail(true, key);
      table.ttab.push([key, value]);
    };
    const parseBareToken = () => {
      const start = pos;
      while (pos < n && !" \t\n\r,]}#".includes(src[pos])) pos++;
      return src.slice(start, pos);
    };
    const isDigit = (c) => c >= "0" && c <= "9";
    const looksLikeDatetime = (token) => {
      const m = token.length;
      return (m >= 5 && isDigit(token[0]) && isDigit(token[1])
              && isDigit(token[2]) && isDigit(token[3])
              && token[4] === "-")
        || (m >= 5 && isDigit(token[0]) && isDigit(token[1])
            && token[2] === ":");
    };
    const parseIntToken = (cleaned) => {
      const m = cleaned.length;
      if (m === 0) return null;
      let i = 0, neg = false;
      if (cleaned[0] === "+" || cleaned[0] === "-") {
        neg = cleaned[0] === "-"; i = 1;
      }
      let base = 10n;
      if (i + 1 < m && cleaned[i] === "0") {
        if (cleaned[i + 1] === "x") { base = 16n; i += 2; }
        else if (cleaned[i + 1] === "o") { base = 8n; i += 2; }
        else if (cleaned[i + 1] === "b") { base = 2n; i += 2; }
      }
      if (i >= m) return null;
      const limit = neg ? 0x8000000000000000n : 0x7fffffffffffffffn;
      let acc = 0n;
      for (; i < m; i++) {
        const c = cleaned[i];
        const d = isDigit(c) ? c.charCodeAt(0) - 48
          : c >= "a" && c <= "f" ? c.charCodeAt(0) - 87
          : c >= "A" && c <= "F" ? c.charCodeAt(0) - 55 : -1;
        if (d < 0 || BigInt(d) >= base) return null;
        if (acc > (limit - BigInt(d)) / base) return null;
        acc = acc * base + BigInt(d);
      }
      return neg ? -acc : acc;
    };
    const parseFloatToken = (cleaned) => {
      const m = cleaned.length;
      let i = 0;
      if (m > 0 && (cleaned[0] === "+" || cleaned[0] === "-")) i = 1;
      const rest = cleaned.slice(i);
      if (rest === "inf" || rest === "nan") {
        const v = Number(cleaned.replace("inf", "Infinity")
          .replace("nan", "NaN"));
        return Number.isNaN(v) && rest !== "nan" ? null : v;
      }
      let digits = 0;
      while (i < m && isDigit(cleaned[i])) { i++; digits++; }
      let fracDigits = 0;
      if (i < m && cleaned[i] === ".") {
        i++;
        while (i < m && isDigit(cleaned[i])) { i++; fracDigits++; }
      }
      if (digits === 0 && fracDigits === 0) return null;
      if (i < m && (cleaned[i] === "e" || cleaned[i] === "E")) {
        i++;
        if (i < m && (cleaned[i] === "+" || cleaned[i] === "-")) i++;
        let edigits = 0;
        while (i < m && isDigit(cleaned[i])) { i++; edigits++; }
        if (edigits === 0) i = -1;
      }
      if (i !== m) return null;
      const v = Number(cleaned);
      return Number.isNaN(v) ? null : v;
    };
    // strict scalar validation: 1 int 2 float 3 datetime 4 inf/nan
    const validateScalar = (token) => {
      const m = token.length;
      const digitAt = (i) => i < m && isDigit(token[i]);
      const num = (i, len) => {
        if (i + len > m) return null;
        let acc = 0;
        for (let j = i; j < i + len; j++) {
          if (!digitAt(j)) return null;
          acc = acc * 10 + (token.charCodeAt(j) - 48);
        }
        return acc;
      };
      const digitsUs = (i, isDig) => {
        let j = i, count = 0, prevDig = false;
        for (;;) {
          if (j < m && isDig(token[j])) { j++; count++; prevDig = true; }
          else if (j < m && token[j] === "_" && prevDig
                   && j + 1 < m && isDig(token[j + 1])) {
            j++; prevDig = false;
          } else return [count, j];
        }
      };
      const validDate = (i) => {
        const y = num(i, 4), mo = num(i + 5, 2), d = num(i + 8, 2);
        if (y === null || mo === null || d === null
            || i + 10 > m || token[i + 4] !== "-" || token[i + 7] !== "-"
            || mo < 1 || mo > 12) return null;
        const leap = y % 4 === 0 && (y % 100 !== 0 || y % 400 === 0);
        const dim = mo === 2 ? (leap ? 29 : 28)
          : [4, 6, 9, 11].includes(mo) ? 30 : 31;
        return d >= 1 && d <= dim ? i + 10 : null;
      };
      const validTime = (i) => {
        const h = num(i, 2), mi = num(i + 3, 2), sec = num(i + 6, 2);
        if (h === null || mi === null || sec === null
            || i + 8 > m || token[i + 2] !== ":" || token[i + 5] !== ":"
            || h > 23 || mi > 59 || sec > 59) return null;
        const j = i + 8;
        if (j < m && token[j] === ".") {
          let k = j + 1;
          while (digitAt(k)) k++;
          return k === j + 1 ? null : k;
        }
        return j;
      };
      let datetimeCat;
      if (m >= 10 && digitAt(0) && !digitAt(4) && token[4] === "-") {
        const j = validDate(0);
        if (j === null) datetimeCat = 0;
        else if (j === m) datetimeCat = 3;
        else if (token[j] === "T" || token[j] === "t") {
          const k = validTime(j + 1);
          if (k === null) datetimeCat = 0;
          else if (k === m) datetimeCat = 3;
          else if ((token[k] === "Z" || token[k] === "z")
                   && k + 1 === m) datetimeCat = 3;
          else if (token[k] === "+" || token[k] === "-") {
            const oh = num(k + 1, 2), om = num(k + 4, 2);
            datetimeCat = oh !== null && om !== null && k + 6 === m
              && token[k + 3] === ":" && oh <= 23 && om <= 59 ? 3 : 0;
          } else datetimeCat = 0;
        } else datetimeCat = 0;
      } else if (m >= 8 && digitAt(0) && digitAt(1) && token[2] === ":") {
        const k = validTime(0);
        datetimeCat = k !== null && k === m ? 3 : 0;
      } else datetimeCat = -1;
      if (datetimeCat >= 0) return datetimeCat;
      let i = 0, signed = false;
      if (m > 0 && (token[0] === "+" || token[0] === "-")) {
        signed = true; i = 1;
      }
      const rest = token.slice(i);
      if (rest === "inf" || rest === "nan") return 4;
      if (!signed && m >= 2 && token[0] === "0"
          && (token[1] === "x" || token[1] === "o" || token[1] === "b")) {
        const isDig = token[1] === "x"
          ? (c) => isDigit(c) || (c >= "a" && c <= "f")
              || (c >= "A" && c <= "F")
          : token[1] === "o" ? (c) => c >= "0" && c <= "7"
          : (c) => c === "0" || c === "1";
        const [count, j] = digitsUs(2, isDig);
        return count > 0 && j === m ? 1 : 0;
      }
      if (!digitAt(i)) return 0;
      let intOk, j;
      if (token[i] === "0") {
        intOk = !digitAt(i + 1) && !(i + 1 < m && token[i + 1] === "_");
        j = i + 1;
      } else {
        const [count, j2] = digitsUs(i, isDigit);
        intOk = count > 0; j = j2;
      }
      if (!intOk) return 0;
      let isFloat = false, ok = true;
      if (j < m && token[j] === ".") {
        isFloat = true;
        const [count, k] = digitsUs(j + 1, isDigit);
        if (count === 0) ok = false;
        j = k;
      }
      if (ok && j < m && (token[j] === "e" || token[j] === "E")) {
        isFloat = true;
        let k = j + 1;
        if (k < m && (token[k] === "+" || token[k] === "-")) k++;
        const [count, k2] = digitsUs(k, isDigit);
        if (count === 0) ok = false;
        j = k2;
      }
      if (!ok || j !== m) return 0;
      return isFloat ? 2 : 1;
    };
    const parseScalarToken = (token) => {
      if (token === "true" || token === "false") {
        const v = tmNewVal(4); v.tb = token === "true"; return v;
      }
      const cat = validateScalar(token);
      if (cat === 0) fail(false, "unrecognized value");
      if (cat === 3) {
        const v = tmNewVal(5); v.ts = token; return v;
      }
      if (token.length > 128) fail(false, "unrecognized value");
      const cleaned = token.replaceAll("_", "");
      if (cat === 1) {
        const iv = parseIntToken(cleaned);
        if (iv === null) fail(false, "unrecognized value");
        const v = tmNewVal(2); v.ti = iv; return v;
      }
      const fv = parseFloatToken(cleaned);
      if (fv === null) fail(false, "unrecognized value");
      const v = tmNewVal(3); v.tf = fv; return v;
    };
    const parseValue = () => {
      skipInlineWs();
      const c = peek();
      if (c === null) fail(false, "expected value");
      if (c === '"') {
        let s;
        if (startsWith('"""')) { pos += 3; s = parseBasicString(true); }
        else { pos++; s = parseBasicString(false); }
        const v = tmNewVal(1); v.ts = s; return v;
      }
      if (c === "'") {
        let s;
        if (startsWith("'''")) { pos += 3; s = parseLiteralString(true); }
        else { pos++; s = parseLiteralString(false); }
        const v = tmNewVal(1); v.ts = s; return v;
      }
      if (c === "[") {
        pos++;
        const items = [];
        let go = true;
        while (go) {
          skipTrivia();
          if (peek() === "]") { pos++; go = false; }
          else {
            items.push(parseValue());
            skipTrivia();
            if (peek() === ",") pos++;
            else if (peek() === "]") { pos++; go = false; }
            else fail(false, "expected ',' or ']' in array");
          }
        }
        const v = tmNewVal(6); v.ta = items; return v;
      }
      if (c === "{") {
        pos++;
        const table = tmNewTable(3);
        let go = true;
        while (go) {
          skipInlineWs();
          if (peek() === "}") { pos++; go = false; }
          else {
            parseKeyvalInto(table);
            skipInlineWs();
            if (peek() === ",") pos++;
            else if (peek() === "}") { pos++; go = false; }
            else fail(false, "expected ',' or '}' in inline table");
          }
        }
        return table;
      }
      const token = parseBareToken();
      if (token === "") fail(false, "expected value");
      // offset datetime with a space instead of 'T' (unvalidated join)
      let joined = null;
      if (looksLikeDatetime(token) && token.length >= 10
          && peek() === " ") {
        pos++;
        const tailStart = pos;
        while (pos < n && !" \t\n,]}#".includes(src[pos])) pos++;
        const tail = src.slice(tailStart, pos);
        if (tail.length >= 5 && isDigit(tail[0]) && isDigit(tail[1])
            && tail[2] === ":")
          joined = token + "T" + tail;
        else pos = tailStart - 1;
      }
      if (joined !== null) {
        const v = tmNewVal(5); v.ts = joined; return v;
      }
      return parseScalarToken(token);
    };
    const parseKeyvalInto = (table) => {
      const segs = parseDottedKey();
      skipInlineWs();
      if (peek() !== "=") fail(false, "expected '='");
      pos++;
      const value = parseValue();
      const parent = navigate(table, segs.slice(0, -1), 1);
      insertValue(parent, segs[segs.length - 1], value);
    };
    const parseHeader = (root) => {
      pos++;
      let isArray = false;
      if (peek() === "[") { isArray = true; pos++; }
      const segs = parseDottedKey();
      skipInlineWs();
      if (peek() !== "]") fail(false, "expected ']'");
      pos++;
      if (isArray) {
        if (peek() !== "]") fail(false, "expected ']]'");
        pos++;
      }
      expectEol();
      const parent = navigate(root, segs.slice(0, -1), 0);
      const last = segs[segs.length - 1];
      if (isArray) {
        const entry = findEntry(parent, last);
        if (entry) {
          if (entry.tk !== 6 || !entry.aot)
            fail(false, "array table conflicts with existing value");
          const t = tmNewTable(2); t.header = true;
          entry.ta.push(t);
          return t;
        }
        const t = tmNewTable(2); t.header = true;
        const arr = tmNewVal(6); arr.aot = true; arr.ta = [t];
        insertValue(parent, last, arr);
        return t;
      }
      const entry = findEntry(parent, last);
      if (entry) {
        if (entry.tk !== 7)
          fail(false, "table header conflicts with existing value");
        if (entry.created !== 0 || entry.header) fail(true, last);
        entry.created = 2; entry.header = true;
        return entry;
      }
      const t = tmNewTable(2); t.header = true;
      insertValue(parent, last, t);
      return t;
    };
    try {
      const root = tmNewTable(2);
      root.header = true;
      let current = root;
      for (;;) {
        skipTrivia();
        if (pos >= n) break;
        if (peek() === "[") current = parseHeader(root);
        else { parseKeyvalInto(current); expectEol(); }
      }
      return { root };
    } catch (e) {
      if (e instanceof TmFail) return { error: e.message };
      throw e;
    }
  };
  const tmSplitPath = (path) => {
    const n = path.length, segs = [];
    let i = 0;
    while (i < n) {
      if (path[i] === ".") i++;
      else if (path[i] === '"' || path[i] === "'") {
        const quote = path[i], start = i + 1;
        let j = start;
        while (j < n && path[j] !== quote) j++;
        segs.push(path.slice(start, j));
        i = j < n ? j + 1 : j;
      } else {
        const start = i;
        while (i < n && path[i] !== ".") i++;
        segs.push(path.slice(start, i));
      }
    }
    return segs;
  };
  const tmParseIndex = (seg) => {
    const n = seg.length;
    let i = 0;
    if (n > 0 && seg[0] === "+") i = 1;
    if (i >= n) return null;
    let acc = 0n;
    for (; i < n; i++) {
      const c = seg[i];
      if (c < "0" || c > "9") return null;
      const d = BigInt(c.charCodeAt(0) - 48);
      if (acc > (9223372036854775807n - d) / 10n) return null;
      acc = acc * 10n + d;
    }
    return acc;
  };
  const tmResolve = (root, path) => {
    const segs = tmSplitPath(path);
    if (segs.length === 0) return null;
    let currentTable = root, current = null;
    for (const seg of segs) {
      if (currentTable) {
        const e = currentTable.ttab.find(([k]) => k === seg);
        if (!e) return null;
        current = e[1];
      } else if (current && current.tk === 6) {
        const idx = tmParseIndex(seg);
        if (idx === null || idx < 0n
            || idx >= BigInt(current.ta.length)) return null;
        current = current.ta[Number(idx)];
      } else return null;
      currentTable = current.tk === 7 ? current : null;
    }
    return current;
  };
  const tmRegister = (root) => {
    const h = tmNextHandle++;
    tmDocs.set(h, { root, ser: "" });
    return BigInt(h);
  };
  // read-side prologue shared shape: doc or error code, path or null
  const tmDocPath = (h, pathPtr, pathLen) => {
    const doc = tmDocs.get(tmKey(h));
    if (!doc) return { code: 2n };
    if (tmToInt(pathLen) > 0 && pathPtr === 0n) return { code: 1n };
    try {
      return { doc, path: tmRead(pathPtr, pathLen) };
    } catch { return { code: 1n }; }
  };
  Object.assign(env, {
    sa_toml_parse(ptr, len) {
      tmErr = "";
      const n = tmToInt(len);
      if ((n > 0 && ptr === 0n) || n < 0) {
        tmErr = "toml: invalid argument (null bytes)";
        return 0n;
      }
      try {
        const r = tmParseDocument(tmRead(ptr, len));
        if (r.error) { tmErr = r.error; return 0n; }
        return tmRegister(r.root);
      } catch { return 0n; }
    },
    sa_toml_new() {
      const root = tmNewTable(2);
      root.header = true;
      return tmRegister(root);
    },
    sa_toml_free(h) {
      return tmDocs.delete(tmKey(h)) ? 0n : 2n;
    },
    sa_toml_last_error(outPtr, outLen) {
      if (outPtr === 0n || outLen === 0n) return 1n;
      if (tmErr === "") {
        storeU64(outPtr, 0n);
        storeU64(outLen, 0n);
        return 3n;
      }
      tmOutStr(outPtr, outLen, tmErr);
      return 0n;
    },
    sa_toml_kind(h, pathPtr, pathLen, out) {
      if (out === 0n) return 1n;
      storeU32(out, 0);
      const r = tmDocPath(h, pathPtr, pathLen);
      if (r.code) return r.code;
      if (r.path === "") { storeU32(out, 7); return 0n; }
      const v = tmResolve(r.doc.root, r.path);
      if (!v) return 3n;
      storeU32(out, v.tk);
      return 0n;
    },
    sa_toml_get_string(h, p, pl, outPtr, outLen) {
      return tmGetString(1, h, p, pl, outPtr, outLen);
    },
    sa_toml_get_datetime(h, p, pl, outPtr, outLen) {
      return tmGetString(5, h, p, pl, outPtr, outLen);
    },
    sa_toml_get_i64(h, p, pl, out) {
      if (out === 0n) return 1n;
      storeU64(out, 0n);
      const r = tmDocPath(h, p, pl);
      if (r.code) return r.code;
      const v = tmResolve(r.doc.root, r.path);
      if (!v) return 3n;
      if (v.tk !== 2) return 1n;
      storeU64(out, v.ti);
      return 0n;
    },
    sa_toml_get_f64(h, p, pl, out) {
      if (out === 0n) return 1n;
      const zero = Buffer.alloc(8);
      writeMem(out, zero);
      const r = tmDocPath(h, p, pl);
      if (r.code) return r.code;
      const v = tmResolve(r.doc.root, r.path);
      if (!v) return 3n;
      if (v.tk !== 3) return 1n;
      const buf = Buffer.alloc(8);
      buf.writeDoubleLE(v.tf);
      writeMem(out, buf);
      return 0n;
    },
    sa_toml_get_bool(h, p, pl, out) {
      if (out === 0n) return 1n;
      storeU32(out, 0);
      const r = tmDocPath(h, p, pl);
      if (r.code) return r.code;
      const v = tmResolve(r.doc.root, r.path);
      if (!v) return 3n;
      if (v.tk !== 4) return 1n;
      storeU32(out, v.tb ? 1 : 0);
      return 0n;
    },
    sa_toml_array_len(h, p, pl, out) {
      if (out === 0n) return 1n;
      storeU64(out, 0n);
      const r = tmDocPath(h, p, pl);
      if (r.code) return r.code;
      const v = tmResolve(r.doc.root, r.path);
      if (!v) return 3n;
      if (v.tk !== 6) return 1n;
      storeU64(out, BigInt(v.ta.length));
      return 0n;
    },
    sa_toml_table_len(h, p, pl, out) {
      if (out === 0n) return 1n;
      storeU64(out, 0n);
      const r = tmDocPath(h, p, pl);
      if (r.code) return r.code;
      if (r.path === "") {
        storeU64(out, BigInt(r.doc.root.ttab.length));
        return 0n;
      }
      const v = tmResolve(r.doc.root, r.path);
      if (!v) return 3n;
      if (v.tk !== 7) return 1n;
      storeU64(out, BigInt(v.ttab.length));
      return 0n;
    },
    sa_toml_array_get_string(h, p, pl, idx, outPtr, outLen) {
      if (outPtr === 0n || outLen === 0n) return 1n;
      storeU64(outPtr, 0n);
      storeU64(outLen, 0n);
      const r = tmDocPath(h, p, pl);
      if (r.code) return r.code;
      const v = tmResolve(r.doc.root, r.path);
      if (!v) return 3n;
      if (v.tk !== 6) return 1n;
      const i = BigInt(idx);
      if (i < 0n || i >= BigInt(v.ta.length)) return 3n;
      const item = v.ta[Number(i)];
      if (item.tk !== 1) return 1n;
      tmOutStr(outPtr, outLen, item.ts);
      return 0n;
    },
    sa_toml_array_get_i64(h, p, pl, idx, out) {
      if (out === 0n) return 1n;
      storeU64(out, 0n);
      const r = tmDocPath(h, p, pl);
      if (r.code) return r.code;
      const v = tmResolve(r.doc.root, r.path);
      if (!v) return 3n;
      if (v.tk !== 6) return 1n;
      const i = BigInt(idx);
      if (i < 0n || i >= BigInt(v.ta.length)) return 3n;
      const item = v.ta[Number(i)];
      if (item.tk !== 2) return 1n;
      storeU64(out, item.ti);
      return 0n;
    },
    sa_toml_table_key_at(h, p, pl, idx, outPtr, outLen) {
      if (outPtr === 0n || outLen === 0n) return 1n;
      storeU64(outPtr, 0n);
      storeU64(outLen, 0n);
      const r = tmDocPath(h, p, pl);
      if (r.code) return r.code;
      let table = null;
      if (r.path === "") table = r.doc.root;
      else {
        const v = tmResolve(r.doc.root, r.path);
        if (v && v.tk === 7) table = v;
        else return v ? 1n : 3n;
      }
      const i = BigInt(idx);
      if (i < 0n || i >= BigInt(table.ttab.length)) return 3n;
      tmOutStr(outPtr, outLen, table.ttab[Number(i)][0]);
      return 0n;
    },
  });
  function tmGetString(want, h, p, pl, outPtr, outLen) {
    if (outPtr === 0n || outLen === 0n) return 1n;
    storeU64(outPtr, 0n);
    storeU64(outLen, 0n);
    const r = tmDocPath(h, p, pl);
    if (r.code) return r.code;
    const v = tmResolve(r.doc.root, r.path);
    if (!v) return 3n;
    if (v.tk !== want) return 1n;
    tmOutStr(outPtr, outLen, v.ts);
    return 0n;
  }
  // ---- toml write layer (unit 52b; interp sa_toml set/push/
  // remove/stringify) ----
  // set_* replaces at path (intermediate tables created, inline
  // tables descendable, arrays by numeric segment only),
  // array_push_* appends creating the array when free, remove
  // deletes a key or array element, stringify emits TOML that
  // parse reads back. Mirrors interp toml_walk_parent et al.
  const tmWalkParent = (root, segs, create) => {
    let table = root, i = 0;
    const n = segs.length;
    while (i < n) {
      const seg = segs[i];
      const e = table.ttab.find(([k]) => k === seg);
      if (!e) {
        if (!create) return { notFound: true };
        const t = tmNewTable(1);
        table.ttab.push([seg, t]);
        table = t; i++;
      } else {
        const entry = e[1];
        if (entry.tk === 6 && i + 1 < n) {
          const idx = tmParseIndex(segs[i + 1]);
          if (idx === null || idx < 0n
              || idx >= BigInt(entry.ta.length))
            return { invalid: true };
          const elem = entry.ta[Number(idx)];
          if (elem.tk !== 7) return { invalid: true };
          table = elem; i += 2;
        } else if (entry.tk === 7) {
          table = entry; i++;
        } else return { invalid: true };
      }
    }
    return { table };
  };
  const tmSetValue = (doc, path, value) => {
    const segs = tmSplitPath(path);
    if (segs.length === 0) return 1n;
    const parentSegs = segs.slice(0, -1);
    if (tmWalkParent(doc.root, parentSegs, false).invalid) return 1n;
    const r = tmWalkParent(doc.root, parentSegs, true);
    if (!r.table) return 1n;
    const key = segs[segs.length - 1];
    const e = r.table.ttab.find(([k]) => k === key);
    if (e) e[1] = value;
    else r.table.ttab.push([key, value]);
    doc.ser = "";
    return 0n;
  };
  const tmPushValue = (doc, path, value, isTable) => {
    const segs = tmSplitPath(path);
    if (segs.length === 0) return 1n;
    const existing = tmResolve(doc.root, path);
    if (existing && (existing.tk !== 6
        || (existing.aot && !isTable))) return 1n;
    const parentSegs = segs.slice(0, -1);
    if (tmWalkParent(doc.root, parentSegs, false).invalid) return 1n;
    const r = tmWalkParent(doc.root, parentSegs, true);
    if (!r.table) return 1n;
    const key = segs[segs.length - 1];
    const e = r.table.ttab.find(([k]) => k === key);
    if (e) e[1].ta.push(value);
    else {
      const arr = tmNewVal(6);
      arr.aot = isTable;
      arr.ta = [value];
      r.table.ttab.push([key, arr]);
    }
    doc.ser = "";
    return 0n;
  };
  const tmRemoveAt = (doc, path) => {
    const segs = tmSplitPath(path);
    if (segs.length === 0) return 1n;
    const n = segs.length;
    let table = doc.root, i = 0;
    while (i + 1 < n) {
      const seg = segs[i];
      const e = table.ttab.find(([k]) => k === seg);
      if (!e) return 3n;
      const entry = e[1];
      if (entry.tk === 7) { table = entry; i++; }
      else if (entry.tk === 6) {
        const idx = tmParseIndex(segs[i + 1]);
        if (idx === null || idx < 0n
            || idx >= BigInt(entry.ta.length)) return 3n;
        if (i + 2 === n) {
          entry.ta.splice(Number(idx), 1);
          doc.ser = "";
          return 0n;
        }
        const elem = entry.ta[Number(idx)];
        if (elem.tk !== 7) return 3n;
        table = elem; i += 2;
      } else return 3n;
    }
    const key = segs[segs.length - 1];
    const at = table.ttab.findIndex(([k]) => k === key);
    if (at < 0) return 3n;
    table.ttab.splice(at, 1);
    doc.ser = "";
    return 0n;
  };
  const tmIsBareKey = (key) => key !== ""
    && [...key].every((c) => (c >= "A" && c <= "Z")
      || (c >= "a" && c <= "z") || (c >= "0" && c <= "9")
      || c === "_" || c === "-");
  const tmWriteEscaped = (out, s) => {
    const hexd = "0123456789ABCDEF";
    for (const c of s) {
      if (c === '"') out.push('\\"');
      else if (c === "\\") out.push("\\\\");
      else if (c === "\b") out.push("\\b");
      else if (c === "\t") out.push("\\t");
      else if (c === "\n") out.push("\\n");
      else if (c === "\f") out.push("\\f");
      else if (c === "\r") out.push("\\r");
      else {
        const code = c.charCodeAt(0);
        if (code < 0x20 || code === 0x7f)
          out.push("\\u00" + hexd[(code >> 4) & 15] + hexd[code & 15]);
        else out.push(c);
      }
    }
  };
  const tmWriteKey = (out, key) => {
    if (tmIsBareKey(key)) out.push(key);
    else { out.push('"'); tmWriteEscaped(out, key); out.push('"'); }
  };
  // interp json_f64_text: shortest round-trip digits, plain
  // notation; non-finite handled by caller
  // const tmF64Text moved to makePureEnv prelude (unit 100b)

  const tmWriteFloat = (out, v) => {
    if (Number.isNaN(v)) { out.push("nan"); return; }
    if (v === Infinity) { out.push("inf"); return; }
    if (v === -Infinity) { out.push("-inf"); return; }
    const text = tmF64Text(v);
    if (text === null) { out.push("nan"); return; }
    out.push(text);
    if (!text.includes(".") && !text.includes("e")
        && !text.includes("E")) out.push(".0");
  };
  const tmWriteValue = (out, v) => {
    switch (v.tk) {
      case 1:
        out.push('"'); tmWriteEscaped(out, v.ts); out.push('"');
        break;
      case 5: out.push(v.ts); break;
      case 2: out.push(v.ti.toString()); break;
      case 3: tmWriteFloat(out, v.tf); break;
      case 4: out.push(v.tb ? "true" : "false"); break;
      case 6:
        out.push("[");
        v.ta.forEach((item, idx) => {
          if (idx > 0) out.push(", ");
          tmWriteValue(out, item);
        });
        out.push("]");
        break;
      case 7:
        out.push("{");
        v.ttab.forEach(([k, item], idx) => {
          if (idx > 0) out.push(",");
          out.push(" ");
          tmWriteKey(out, k);
          out.push(" = ");
          tmWriteValue(out, item);
        });
        if (v.ttab.length > 0) out.push(" ");
        out.push("}");
        break;
      default: break;
    }
  };
  const tmChildPrefix = (prefix, key) => {
    const out = [];
    tmWriteKey(out, key);
    const seg = out.join("");
    return prefix === "" ? seg : prefix + "." + seg;
  };
  const tmWriteTable = (out, table, prefix) => {
    for (const [k, v] of table.ttab) {
      if (v.tk !== 7 && !(v.tk === 6 && v.aot)) {
        tmWriteKey(out, k);
        out.push(" = ");
        tmWriteValue(out, v);
        out.push("\n");
      }
    }
    for (const [k, v] of table.ttab) {
      if (v.tk === 7) {
        const p = tmChildPrefix(prefix, k);
        out.push("[", p, "]\n");
        tmWriteTable(out, v, p);
      }
    }
    for (const [k, v] of table.ttab) {
      if (v.tk === 6 && v.aot) {
        const p = tmChildPrefix(prefix, k);
        for (const elem of v.ta) {
          if (elem.tk === 7) {
            out.push("[[", p, "]]\n");
            tmWriteTable(out, elem, p);
          }
        }
      }
    }
  };
  const tmStringifyDoc = (doc) => {
    const out = [];
    tmWriteTable(out, doc.root, "");
    return out.join("");
  };
  // write-side prologue: handle first, then path/value null checks
  const tmDocWrite = (h, pathPtr, pathLen, valPtr, valLen) => {
    const doc = tmDocs.get(tmKey(h));
    if (!doc) return { code: 2n };
    if (tmToInt(pathLen) > 0 && pathPtr === 0n) return { code: 1n };
    if (valPtr !== undefined && tmToInt(valLen) > 0
        && valPtr === 0n) return { code: 1n };
    try {
      const r = { doc, path: tmRead(pathPtr, pathLen) };
      if (valPtr !== undefined) r.raw = tmRead(valPtr, valLen);
      return r;
    } catch { return { code: 1n }; }
  };
  const tmSetString = (kind) => (h, p, pl, vp, vl) => {
    const r = tmDocWrite(h, p, pl, vp, vl);
    if (r.code) return r.code;
    const v = tmNewVal(kind); v.ts = r.raw;
    return tmSetValue(r.doc, r.path, v);
  };
  const tmPushString = (kind) => (h, p, pl, vp, vl) => {
    const r = tmDocWrite(h, p, pl, vp, vl);
    if (r.code) return r.code;
    const v = tmNewVal(kind); v.ts = r.raw;
    return tmPushValue(r.doc, r.path, v, false);
  };
  const tmScalarVal = (kind, raw) => {
    const v = tmNewVal(kind);
    if (kind === 2) v.ti = BigInt(raw);
    else if (kind === 3) v.tf = raw;
    else v.tb = BigInt.asUintN(32, BigInt(raw)) !== 0n;
    return v;
  };
  const tmSetScalar = (kind) => (h, p, pl, raw) => {
    const r = tmDocWrite(h, p, pl);
    if (r.code) return r.code;
    return tmSetValue(r.doc, r.path, tmScalarVal(kind, raw));
  };
  const tmPushScalar = (kind) => (h, p, pl, raw) => {
    const r = tmDocWrite(h, p, pl);
    if (r.code) return r.code;
    return tmPushValue(r.doc, r.path, tmScalarVal(kind, raw), false);
  };
  Object.assign(env, {
    sa_toml_set_string: tmSetString(1),
    sa_toml_set_datetime: tmSetString(5),
    sa_toml_array_push_string: tmPushString(1),
    sa_toml_array_push_datetime: tmPushString(5),
    sa_toml_set_i64: tmSetScalar(2),
    sa_toml_set_f64: tmSetScalar(3),
    sa_toml_set_bool: tmSetScalar(4),
    sa_toml_array_push_i64: tmPushScalar(2),
    sa_toml_array_push_f64: tmPushScalar(3),
    sa_toml_array_push_bool: tmPushScalar(4),
    sa_toml_set_table(h, p, pl) {
      const r = tmDocWrite(h, p, pl);
      if (r.code) return r.code;
      const segs = tmSplitPath(r.path);
      if (segs.length === 0) return 1n;
      const parentSegs = segs.slice(0, -1);
      if (tmWalkParent(r.doc.root, parentSegs, false).invalid)
        return 1n;
      const w = tmWalkParent(r.doc.root, parentSegs, true);
      if (!w.table) return 1n;
      const key = segs[segs.length - 1];
      const e = w.table.ttab.find(([k]) => k === key);
      if (e) {
        if (e[1].tk !== 7) return 1n;
        r.doc.ser = "";
        return 0n;
      }
      w.table.ttab.push([key, tmNewTable(1)]);
      r.doc.ser = "";
      return 0n;
    },
    sa_toml_array_push_table(h, p, pl) {
      const r = tmDocWrite(h, p, pl);
      if (r.code) return r.code;
      const t = tmNewTable(2);
      t.header = true;
      return tmPushValue(r.doc, r.path, t, true);
    },
    sa_toml_remove(h, p, pl) {
      const r = tmDocWrite(h, p, pl);
      if (r.code) return r.code;
      return tmRemoveAt(r.doc, r.path);
    },
    sa_toml_stringify(h, outPtr, outLen) {
      if (outPtr === 0n || outLen === 0n) return 1n;
      storeU64(outPtr, 0n);
      storeU64(outLen, 0n);
      const doc = tmDocs.get(tmKey(h));
      if (!doc) return 2n;
      const text = tmStringifyDoc(doc);
      doc.ser = text;
      tmOutStr(outPtr, outLen, text);
      return 0n;
    },
  });
}
function pureChunk5(H, S, env) {
  const { memBytes, memView, memU8, memStr, hostAlloc, storeU32, storeU64, probeAlloc, probeEntry, probeDelete, writeMem } = H;
  const { tmF64Text } = S;
  // ---- yaml parse + read layer (unit 53a; interp sa_yaml_*) ----
  // Configuration-grade YAML 1.2 subset mirroring lib/interp.ml
  // y_*/yaml_*: kinds 1 null 2 bool 3 int 4 float 5 string
  // 6 array 7 table; block/flow, plain/single/double scalars,
  // literal/folded block scalars, multi-document streams,
  // anchors/aliases (deep copies), merge keys. Tags, complex
  // keys, tab indentation, duplicate keys are hard errors with
  // line/col. Byte strings ride as latin1.
  // Codes: 0 ok, 1 bad arg / wrong kind, 2 bad handle, 3 absent.
  const ymDocs = new Map();
  let ymNextHandle = 1;
  let ymErr = "";
  const ymKey = (h) => Number(BigInt.asIntN(63, BigInt(h)));
  const ymToInt = (v) => Number(BigInt.asIntN(63, BigInt(v)));
  const ymRead = (ptr, len) => {
    const n = ymToInt(len);
    if (n <= 0) return "";
    return memBytes(ptr, BigInt(n)).toString("latin1");
  };
  const ymOutStr = (outPtr, outLen, s) => {
    storeU64(outPtr, hostAlloc(Buffer.from(s, "latin1")));
    storeU64(outLen, BigInt(s.length));
  };
  const ymNewVal = (tk) => ({ tk, tb: false, ti: 0n, tf: 0, ts: "",
    ta: [], ttab: [] });
  class YmFail extends Error {}
  class YmUnterminated extends Error {}
  const ymFailAt = (line, col, msg) => {
    throw new YmFail(
      `yaml: syntax error (${msg}) at line ${line}, col ${col}`);
  };
  const ymFailUnsupported = (line, col, msg) => {
    throw new YmFail(
      `yaml: unsupported (${msg}) at line ${line}, col ${col}`);
  };
  const ymFailDup = (key, line, col) => {
    throw new YmFail(
      `yaml: duplicate key (${key}) at line ${line}, col ${col}`);
  };
  const ymFailAlias = (name, line, col) => {
    throw new YmFail(
      `yaml: unknown alias (${name}) at line ${line}, col ${col}`);
  };
  const ymRtrim = (s) => {
    let e = s.length;
    while (e > 0 && (s[e - 1] === " " || s[e - 1] === "\t"
                     || s[e - 1] === "\r")) e--;
    return s.slice(0, e);
  };
  const ymTrim = (s) => {
    let i = 0;
    while (i < s.length && (s[i] === " " || s[i] === "\t")) i++;
    return ymRtrim(s.slice(i));
  };
  const ymIsBlank = (s) => {
    for (const c of s) if (c !== " " && c !== "\t") return false;
    return true;
  };
  const ymIsComment = (s) => {
    let i = 0;
    while (i < s.length && (s[i] === " " || s[i] === "\t")) i++;
    return i < s.length && s[i] === "#";
  };
  const ymStripComment = (s) => {
    const n = s.length;
    let i = 0, quote = null;
    while (i < n) {
      const c = s[i];
      if (quote === "'") {
        if (c === "'") {
          if (i + 1 < n && s[i + 1] === "'") i += 2;
          else { quote = null; i++; }
        } else i++;
      } else if (quote === '"') {
        if (c === "\\") i += 2;
        else { if (c === '"') quote = null; i++; }
      } else if (c === "#"
                 && (i === 0 || s[i - 1] === " " || s[i - 1] === "\t"))
        return ymRtrim(s.slice(0, i));
      else {
        if ((c === "'" || c === '"')
            && (i === 0 || s[i - 1] === " " || s[i - 1] === "\t"
                || s[i - 1] === ":" || s[i - 1] === "["
                || s[i - 1] === "{" || s[i - 1] === ","))
          quote = c;
        i++;
      }
    }
    return ymRtrim(s);
  };
  const ymPeek = (cur) =>
    cur.i < cur.buf.length ? cur.buf[cur.i] : null;
  const ymPeekAt = (cur, off) =>
    cur.i + off < cur.buf.length ? cur.buf[cur.i + off] : null;
  const ymBump = (cur) => {
    const c = ymPeek(cur);
    if (c === null) return null;
    cur.i++;
    if (c === "\n") { cur.line++; cur.col = 1; }
    else cur.col++;
    return c;
  };
  const ymConsumeNewlineRun = (cur) => {
    let n = 0;
    while (ymPeek(cur) === "\n") {
      ymBump(cur); n++;
      while (ymPeek(cur) === " " || ymPeek(cur) === "\t") ymBump(cur);
    }
    return n;
  };
  const ymAppendFolded = (out, newlines) => {
    if (newlines <= 1) out.push(" ");
    else for (let k = 0; k < newlines - 1; k++) out.push("\n");
  };
  const ymSpacesBeforeNewline = (cur) => {
    let j = cur.i;
    const n = cur.buf.length;
    while (j < n && (cur.buf[j] === " " || cur.buf[j] === "\t")) j++;
    return j < n && cur.buf[j] === "\n";
  };
  const ymParseSingle = (cur) => {
    ymBump(cur);
    const out = [];
    for (;;) {
      const c = ymPeek(cur);
      if (c === null) throw new YmUnterminated();
      else if (c === "'") {
        if (ymPeekAt(cur, 1) === "'") {
          ymBump(cur); ymBump(cur); out.push("'");
        } else { ymBump(cur); return out.join(""); }
      } else if (c === "\n") {
        const n = ymConsumeNewlineRun(cur);
        const next = ymPeek(cur);
        if (next !== null && next !== "'" && out.length > 0)
          ymAppendFolded(out, n);
      } else if ((c === " " || c === "\t")
                 && ymSpacesBeforeNewline(cur)) {
        while (ymPeek(cur) === " " || ymPeek(cur) === "\t") ymBump(cur);
      } else { out.push(c); ymBump(cur); }
    }
  };
  const ymAppendCodepoint = (out, cp, line, col) => {
    if (cp > 0x10ffff || (cp >= 0xd800 && cp <= 0xdfff))
      ymFailAt(line, col,
        "escape sequence is not a valid unicode codepoint");
    if (cp < 0x80) out.push(String.fromCharCode(cp));
    else if (cp < 0x800) out.push(String.fromCharCode(
      0xc0 | (cp >> 6), 0x80 | (cp & 0x3f)));
    else if (cp < 0x10000) out.push(String.fromCharCode(
      0xe0 | (cp >> 12), 0x80 | ((cp >> 6) & 0x3f),
      0x80 | (cp & 0x3f)));
    else out.push(String.fromCharCode(
      0xf0 | (cp >> 18), 0x80 | ((cp >> 12) & 0x3f),
      0x80 | ((cp >> 6) & 0x3f), 0x80 | (cp & 0x3f)));
  };
  const ymParseDouble = (cur) => {
    ymBump(cur);
    const out = [];
    for (;;) {
      const c = ymPeek(cur);
      if (c === null) throw new YmUnterminated();
      else if (c === '"') { ymBump(cur); return out.join(""); }
      else if (c === "\n") {
        const n = ymConsumeNewlineRun(cur);
        const next = ymPeek(cur);
        if (next !== null && next !== '"' && out.length > 0)
          ymAppendFolded(out, n);
      } else if ((c === " " || c === "\t")
                 && ymSpacesBeforeNewline(cur)) {
        while (ymPeek(cur) === " " || ymPeek(cur) === "\t") ymBump(cur);
      } else if (c === "\\") {
        const escLine = cur.line, escCol = cur.col;
        ymBump(cur);
        const e = ymPeek(cur);
        if (e === null) throw new YmUnterminated();
        else if (e === "\n") ymConsumeNewlineRun(cur);
        else {
          ymBump(cur);
          switch (e) {
            case "0": out.push("\0"); break;
            case "a": out.push("\x07"); break;
            case "b": out.push("\b"); break;
            case "t": case "\t": out.push("\t"); break;
            case "n": out.push("\n"); break;
            case "v": out.push("\x0b"); break;
            case "f": out.push("\f"); break;
            case "r": out.push("\r"); break;
            case "e": out.push("\x1b"); break;
            case '"': out.push('"'); break;
            case "/": out.push("/"); break;
            case "\\": out.push("\\"); break;
            case " ": out.push(" "); break;
            case "N": ymAppendCodepoint(out, 0x85, escLine, escCol); break;
            case "_": ymAppendCodepoint(out, 0xa0, escLine, escCol); break;
            case "L": ymAppendCodepoint(out, 0x2028, escLine, escCol); break;
            case "P": ymAppendCodepoint(out, 0x2029, escLine, escCol); break;
            case "x": case "u": case "U": {
              const digits = e === "x" ? 2 : e === "u" ? 4 : 8;
              let cp = 0;
              for (let k = 0; k < digits; k++) {
                const h = ymPeek(cur);
                if (h === null) throw new YmUnterminated();
                let d;
                if (h >= "0" && h <= "9") d = h.charCodeAt(0) - 48;
                else if (h >= "a" && h <= "f") d = h.charCodeAt(0) - 87;
                else if (h >= "A" && h <= "F") d = h.charCodeAt(0) - 55;
                else ymFailAt(escLine, escCol,
                  "invalid hex digit in escape sequence");
                cp = cp * 16 + d;
                ymBump(cur);
              }
              ymAppendCodepoint(out, cp, escLine, escCol);
              break;
            }
            default:
              ymFailAt(escLine, escCol,
                "unknown escape character in double-quoted scalar");
          }
        }
      } else { out.push(c); ymBump(cur); }
    }
  };
  const ymIsNull = (t) =>
    t === "" || t === "~" || t === "null" || t === "Null"
    || t === "NULL";
  const ymDigitVal = (c) => {
    if (c >= "0" && c <= "9") return c.charCodeAt(0) - 48;
    if (c >= "a" && c <= "f") return c.charCodeAt(0) - 87;
    if (c >= "A" && c <= "F") return c.charCodeAt(0) - 55;
    return 0;
  };
  const ymIsDigitBase = (c, base) => {
    let v = null;
    if (c >= "0" && c <= "9") v = c.charCodeAt(0) - 48;
    else if (c >= "a" && c <= "f") v = c.charCodeAt(0) - 87;
    else if (c >= "A" && c <= "F") v = c.charCodeAt(0) - 55;
    return v !== null && v < base;
  };
  const ymValidDigitRun = (s, base) => {
    const n = s.length;
    if (n === 0 || s[0] === "_" || s[n - 1] === "_") return false;
    let prevUs = false, ok = true;
    for (const c of s) {
      if (c === "_") { if (prevUs) ok = false; prevUs = true; }
      else {
        if (!ymIsDigitBase(c, base)) ok = false;
        prevUs = false;
      }
    }
    return ok;
  };
  // [neg, base, digits] or null
  const ymIntSyntax = (text) => {
    const n = text.length;
    let neg = false, start = 0;
    if (n > 0 && (text[0] === "+" || text[0] === "-")) {
      neg = text[0] === "-"; start = 1;
    }
    const s = text.slice(start);
    const m = s.length;
    if (m === 0) return null;
    if (m > 2 && s[0] === "0" && (s[1] === "x" || s[1] === "X"))
      return ymValidDigitRun(s.slice(2), 16)
        ? [neg, 16, s.slice(2)] : null;
    if (m > 2 && s[0] === "0" && (s[1] === "o" || s[1] === "O"))
      return ymValidDigitRun(s.slice(2), 8)
        ? [neg, 8, s.slice(2)] : null;
    if (m > 2 && s[0] === "0" && (s[1] === "b" || s[1] === "B"))
      return ymValidDigitRun(s.slice(2), 2)
        ? [neg, 2, s.slice(2)] : null;
    if (m > 1 && s[0] === "0" && ymValidDigitRun(s, 8))
      return [neg, 8, s];
    if (ymValidDigitRun(s, 10)) return [neg, 10, s];
    return null;
  };
  const ymParseIntExact = ([neg, base, digits]) => {
    let mag = 0n, overflow = false;
    const b = BigInt(base);
    for (const c of digits) {
      if (c !== "_" && !overflow) {
        const d = BigInt(ymDigitVal(c));
        const limit = ((1n << 64n) - 1n - d) / b;
        if (mag > limit) overflow = true;
        else mag = mag * b + d;
      }
    }
    if (overflow) return null;
    if (neg) {
      if (mag > (1n << 63n)) return null;
      return mag === (1n << 63n) ? -(1n << 63n) : -mag;
    }
    if (mag > (1n << 63n) - 1n) return null;
    return mag;
  };
  const ymFloatFromInt = ([neg, base, digits]) => {
    let v = 0;
    for (const c of digits)
      if (c !== "_") v = v * base + ymDigitVal(c);
    return neg ? -v : v;
  };
  const ymParseFloat = (text) => {
    const n = text.length;
    let neg = false, start = 0;
    if (n > 0 && (text[0] === "+" || text[0] === "-")) {
      neg = text[0] === "-"; start = 1;
    }
    const s = text.slice(start);
    if (s === ".inf" || s === ".Inf" || s === ".INF")
      return neg ? -Infinity : Infinity;
    if (s === ".nan" || s === ".NaN" || s === ".NAN") return NaN;
    const ei = s.indexOf("e"), ej = s.indexOf("E");
    let mant, exp = null;
    if (ei >= 0 && ej >= 0) {
      const k = Math.min(ei, ej);
      mant = s.slice(0, k); exp = s.slice(k + 1);
    } else if (ei >= 0) { mant = s.slice(0, ei); exp = s.slice(ei + 1); }
    else if (ej >= 0) { mant = s.slice(0, ej); exp = s.slice(ej + 1); }
    else mant = s;
    let expOk = true;
    if (exp !== null) {
      const ed = exp.length > 0 && (exp[0] === "+" || exp[0] === "-")
        ? exp.slice(1) : exp;
      expOk = ymValidDigitRun(ed, 10);
    }
    let mantOk;
    const di = mant.indexOf(".");
    if (di >= 0) {
      const a = mant.slice(0, di), b = mant.slice(di + 1);
      mantOk = !(a === "" && b === "")
        && (a === "" || ymValidDigitRun(a, 10))
        && (b === "" || ymValidDigitRun(b, 10));
    } else mantOk = exp !== null && ymValidDigitRun(mant, 10);
    if (!(expOk && mantOk)) return null;
    let cleaned = (neg ? "-" : "") + s.replaceAll("_", "");
    if (cleaned.length >= 128) return null;
    const ci = cleaned.indexOf(".");
    if (ci >= 0 && (ci + 1 === cleaned.length
                    || cleaned[ci + 1] === "e"
                    || cleaned[ci + 1] === "E"))
      cleaned = cleaned.slice(0, ci + 1) + "0" + cleaned.slice(ci + 1);
    const v = Number(cleaned);
    return Number.isNaN(v) && cleaned !== "NaN" ? null : v;
  };
  const ymNull = () => ymNewVal(1);
  const ymString = (s) => { const v = ymNewVal(5); v.ts = s; return v; };
  const ymResolvePlain = (text) => {
    if (ymIsNull(text)) return ymNull();
    if (text === "true" || text === "True" || text === "TRUE") {
      const v = ymNewVal(2); v.tb = true; return v;
    }
    if (text === "false" || text === "False" || text === "FALSE")
      return ymNewVal(2);
    const syn = ymIntSyntax(text);
    if (syn) {
      const i = ymParseIntExact(syn);
      if (i !== null) { const v = ymNewVal(3); v.ti = i; return v; }
      const v = ymNewVal(4); v.tf = ymFloatFromInt(syn); return v;
    }
    const f = ymParseFloat(text);
    if (f !== null) { const v = ymNewVal(4); v.tf = f; return v; }
    return ymString(text);
  };
  const ymClone = (v) => {
    const out = ymNewVal(v.tk);
    out.tb = v.tb; out.ti = v.ti; out.tf = v.tf; out.ts = v.ts;
    out.ta = v.ta.map(ymClone);
    out.ttab = v.ttab.map(([k, x]) => [k, ymClone(x)]);
    return out;
  };
  const ymIsIndicator = (c) =>
    "!&*[]{},#|>@%`".includes(c);
  // [key, colonIndex] or null
  const ymScanBlockKey = (content, lineNo) => {
    const n = content.length;
    if (n === 0) return null;
    const c0 = content[0];
    if (c0 === "'" || c0 === '"') {
      const cur = { buf: content, i: 0, line: lineNo, col: 1 };
      try {
        const key = c0 === "'" ? ymParseSingle(cur)
                               : ymParseDouble(cur);
        let j = cur.i;
        while (j < n && content[j] === " ") j++;
        if (j < n && content[j] === ":"
            && (j + 1 === n || content[j + 1] === " "))
          return [key, j];
        return null;
      } catch (e) {
        if (e instanceof YmUnterminated) return null;
        throw e;
      }
    }
    if (ymIsIndicator(c0)) return null;
    let i = 0;
    while (i < n) {
      const c = content[i];
      if (c === ":" && (i + 1 === n || content[i + 1] === " ")) {
        const key = ymRtrim(content.slice(0, i));
        if (key !== "") return [key, i];
        return null;
      } else if (c === "#" && i > 0 && content[i - 1] === " ")
        return null;
      else i++;
    }
    return null;
  };
  const ymMarkerRest = (raw, marker) => {
    if (!raw.startsWith(marker)) return null;
    if (raw.length === marker.length) return "";
    const c = raw[marker.length];
    if (c !== " " && c !== "\t") return null;
    return raw.slice(marker.length + 1);
  };
  // [lines, ranges]
  const ymSplitDocuments = (src) => {
    const lines = [], ranges = [];
    let docOpen = false, afterEnd = false, curStart = 0;
    const phys = src.split("\n");
    phys.forEach((raw0, idx) => {
      const lineNo = idx + 1;
      const raw = raw0.length > 0 && raw0[raw0.length - 1] === "\r"
        ? raw0.slice(0, -1) : raw0;
      let handled = false;
      if (!docOpen && raw.length > 0 && raw[0] === "%") {
        handled = true;
        if (raw.startsWith("%YAML")) {
          const rest = ymTrim(raw.slice(5));
          const si = rest.indexOf(" "), ti = rest.indexOf("\t");
          let tok;
          if (si >= 0 && ti >= 0) tok = rest.slice(0, Math.min(si, ti));
          else if (si >= 0) tok = rest.slice(0, si);
          else if (ti >= 0) tok = rest.slice(0, ti);
          else tok = rest;
          const dot = tok.indexOf(".");
          let ok = false;
          if (dot >= 0) {
            const major = tok.slice(0, dot);
            const minor = tok.slice(dot + 1);
            ok = major === "1" && minor !== ""
              && /^[0-9]+$/.test(minor);
          }
          if (!ok) ymFailUnsupported(lineNo, 1,
            "only %YAML 1.x documents are supported");
        } else if (raw.startsWith("%TAG"))
          ymFailUnsupported(lineNo, 1, "%TAG directive");
        else ymFailUnsupported(lineNo, 1, "unknown directive");
      }
      if (!handled) {
        const rest = ymMarkerRest(raw, "---");
        if (rest !== null) {
          handled = true;
          if (docOpen) ranges.push([curStart, lines.length]);
          docOpen = true; afterEnd = false;
          curStart = lines.length;
          if (ymTrim(rest) !== "" && !ymIsComment(rest)) {
            let off = 0;
            while (off < rest.length
                   && (rest[off] === " " || rest[off] === "\t")) off++;
            lines.push({ no: lineNo, raw: rest.slice(off),
                         col0: 4 + off });
          }
        }
      }
      if (!handled) {
        const rest = ymMarkerRest(raw, "...");
        if (rest !== null) {
          handled = true;
          if (ymTrim(rest) !== "")
            ymFailAt(lineNo, 5,
              "unexpected content after document end marker");
          if (docOpen) {
            ranges.push([curStart, lines.length]);
            docOpen = false;
          }
          afterEnd = true;
        }
      }
      if (!handled) {
        const significant = !ymIsBlank(raw) && !ymIsComment(raw);
        if (significant && afterEnd)
          ymFailAt(lineNo, 1, "did not find expected <document start>");
        if (!docOpen) {
          if (significant) {
            docOpen = true; afterEnd = false;
            curStart = lines.length;
            lines.push({ no: lineNo, raw, col0: 0 });
          }
        } else lines.push({ no: lineNo, raw, col0: 0 });
      }
    });
    if (docOpen) ranges.push([curStart, lines.length]);
    return [lines, ranges];
  };
  const ymBuilderAdd = (parts, key, value, line, col) => {
    for (const p of parts)
      if (p.entry && p.entry[0] === key) ymFailDup(key, line, col);
    parts.push({ entry: [key, value] });
  };
  const ymBuilderMerge = (parts, value, line, col) => {
    if (value.tk === 7) parts.push({ merge: value });
    else if (value.tk === 6) {
      for (const item of value.ta) {
        if (item.tk !== 7) ymFailAt(line, col,
          "merge key value must be a mapping or a sequence of mappings");
        parts.push({ merge: item });
      }
    } else ymFailAt(line, col,
      "merge key value must be a mapping or a sequence of mappings");
  };
  const ymBuilderFinish = (parts) => {
    const table = ymNewVal(7);
    const hasExplicit = (key) =>
      parts.some((p) => p.entry && p.entry[0] === key);
    for (const p of parts) {
      if (p.entry) table.ttab.push(p.entry);
      else for (const [k, v] of p.merge.ttab)
        if (!table.ttab.some(([kk]) => kk === k) && !hasExplicit(k))
          table.ttab.push([k, v]);
    }
    return table;
  };
  const ymLineIndent = (line) => {
    const n = line.raw.length;
    let i = 0, firstTab = null;
    while (i < n && (line.raw[i] === " " || line.raw[i] === "\t")) {
      if (line.raw[i] === "\t" && firstTab === null) firstTab = i;
      i++;
    }
    if (i >= n) return 0;
    if (firstTab !== null)
      ymFailAt(line.no, line.col0 + firstTab + 1,
        "tab character used for indentation");
    return i;
  };
  const ymIsSeqStart = (content) =>
    (content.length === 1 && content[0] === "-")
    || (content.length > 1 && content[0] === "-"
        && content[1] === " ");
  const ymIsAnchorChar = (c) =>
    (c >= "a" && c <= "z") || (c >= "A" && c <= "Z")
    || (c >= "0" && c <= "9") || c === "_" || c === "-";
  const ymValidAnchor = (name) =>
    name !== "" && [...name].every(ymIsAnchorChar);
  // [anchor, rest, col]
  const ymStripPrefixes = (text, lineNo, col, existing) => {
    let rest = text, c = col, anchor = existing;
    for (;;) {
      let k = 0;
      while (k < rest.length && (rest[k] === " " || rest[k] === "\t"))
        k++;
      rest = rest.slice(k); c += k;
      if (rest === "") break;
      else if (rest[0] === "&") {
        if (anchor !== null)
          ymFailAt(lineNo, c, "duplicate anchor on the same node");
        let e = 1;
        while (e < rest.length && ymIsAnchorChar(rest[e])) e++;
        if (e === 1) ymFailAt(lineNo, c, "empty anchor name");
        anchor = rest.slice(1, e);
        rest = rest.slice(e); c += e;
      } else if (rest[0] === "!")
        ymFailUnsupported(lineNo, c, "explicit tags are not supported");
      else break;
    }
    return [anchor, rest, c];
  };
  const ymSkipBlank = (p) => {
    while (p.pos < p.end
           && (ymIsBlank(p.lines[p.pos].raw)
               || ymIsComment(p.lines[p.pos].raw))) p.pos++;
  };
  const ymPeekView = (p) => {
    const line = p.lines[p.pos];
    const ind = ymLineIndent(line);
    return { no: line.no, ind, content: line.raw.slice(ind),
             col: line.col0 + ind + 1, physical: true };
  };
  const ymRegister = (p, anchor, value) => {
    if (anchor !== null) p.anchors.set(anchor, value);
  };
  const ymParseBlockNode = (p, minIndent, anchor, parentIndent) => {
    let first = null;
    if (p.pending) { first = p.pending; p.pending = null; }
    else {
      ymSkipBlank(p);
      if (p.pos < p.end) {
        const v = ymPeekView(p);
        if (v.ind >= minIndent) first = v;
      }
    }
    if (!first) return ymNull();
    const content = ymStripComment(first.content);
    const [pfxAnchor, rest, pfxCol] =
      ymStripPrefixes(content, first.no, first.col, anchor);
    if (rest === "") {
      if (first.physical) p.pos++;
      ymSkipBlank(p);
      if (p.pos >= p.end) {
        ymRegister(p, pfxAnchor, ymNull());
        return ymNull();
      }
      const nv = ymPeekView(p);
      if (nv.ind < first.ind) {
        ymRegister(p, pfxAnchor, ymNull());
        return ymNull();
      }
      return ymParseBlockNode(p, first.ind, pfxAnchor, parentIndent);
    }
    if (ymIsSeqStart(rest))
      return ymParseBlockSequence(p, first.ind, pfxAnchor,
        { ...first, content: rest, col: pfxCol });
    if (ymScanBlockKey(rest, first.no) !== null)
      return ymParseBlockMapping(p, first.ind, pfxAnchor,
        { ...first, content: rest, col: pfxCol });
    if (first.physical) p.pos++;
    return ymParseInlineNode(p, rest, first.no, pfxCol,
      parentIndent, pfxAnchor);
  };
  const ymParseNestedValue = (p, keyIndent, anchor, allowSameSeq) => {
    ymSkipBlank(p);
    if (p.pos >= p.end) {
      ymRegister(p, anchor, ymNull());
      return ymNull();
    }
    const nv = ymPeekView(p);
    if (nv.ind > keyIndent)
      return ymParseBlockNode(p, keyIndent + 1, anchor, keyIndent);
    if (allowSameSeq && nv.ind === keyIndent) {
      const content = ymStripComment(nv.content);
      const [pfxAnchor, rest, pfxCol] =
        ymStripPrefixes(content, nv.no, nv.col, anchor);
      if (ymIsSeqStart(rest))
        return ymParseBlockSequence(p, keyIndent, pfxAnchor,
          { ...nv, content: rest, col: pfxCol });
      ymRegister(p, anchor, ymNull());
      return ymNull();
    }
    ymRegister(p, anchor, ymNull());
    return ymNull();
  };
  const ymParseValueAfterKey = (p, restRaw, lineNo, restCol,
                                keyIndent) => {
    const [anchor, rest, col] =
      ymStripPrefixes(restRaw, lineNo, restCol, null);
    if (rest === "") return ymParseNestedValue(p, keyIndent, anchor, true);
    return ymParseInlineNode(p, rest, lineNo, col, keyIndent, anchor);
  };
  const ymParseBlockMapping = (p, indent, anchor, first) => {
    const parts = [];
    let firstPending = first;
    for (;;) {
      let v = null;
      if (firstPending) { v = firstPending; firstPending = null; }
      else {
        ymSkipBlank(p);
        if (p.pos < p.end) {
          const pv = ymPeekView(p);
          if (pv.ind === indent) v = pv;
        }
      }
      if (!v) break;
      const content = ymStripComment(v.content);
      if (content === "") {
        if (v.physical) p.pos++;
      } else if (ymIsSeqStart(content)) {
        if (!v.physical) ymFailAt(v.no, v.col,
          "unexpected sequence entry inside a mapping");
        break;
      } else {
        if (content.length >= 2 && content[0] === "?"
            && content[1] === " ")
          ymFailUnsupported(v.no, v.col, "explicit (complex) keys");
        const scanned = ymScanBlockKey(content, v.no);
        if (!scanned)
          ymFailAt(v.no, v.col, "could not find expected ':'");
        const [key, colon] = scanned;
        if (v.physical) p.pos++;
        const rest = content.slice(colon + 1);
        const value = ymParseValueAfterKey(p, rest, v.no,
          v.col + colon + 1, indent);
        if (key === "<<") ymBuilderMerge(parts, value, v.no, v.col);
        else ymBuilderAdd(parts, key, value, v.no, v.col);
      }
    }
    const result = ymBuilderFinish(parts);
    ymRegister(p, anchor, result);
    return result;
  };
  const ymParseBlockSequence = (p, indent, anchor, first) => {
    const items = [];
    let firstPending = first;
    for (;;) {
      let v = null;
      if (firstPending) { v = firstPending; firstPending = null; }
      else {
        ymSkipBlank(p);
        if (p.pos < p.end) {
          const pv = ymPeekView(p);
          if (pv.ind === indent) v = pv;
        }
      }
      if (!v) break;
      const content = ymStripComment(v.content);
      if (!ymIsSeqStart(content)) {
        if (!v.physical)
          ymFailAt(v.no, v.col, "expected a sequence entry");
        break;
      }
      if (v.physical) p.pos++;
      let idx = 1;
      while (idx < content.length && content[idx] === " ") idx++;
      const rest = content.slice(idx);
      let item;
      if (rest === "") item = ymParseNestedValue(p, indent, null, false);
      else {
        p.pending = { no: v.no, ind: indent + idx, content: rest,
                      col: v.col + idx, physical: false };
        item = ymParseBlockNode(p, indent + idx, null, indent);
      }
      items.push(item);
    }
    const result = ymNewVal(6);
    result.ta = items;
    ymRegister(p, anchor, result);
    return result;
  };
  const ymParseInlineNode = (p, text, lineNo, col, parentIndent,
                             anchor) => {
    const c0 = text[0];
    let value;
    if (c0 === "|" || c0 === ">")
      value = ymParseBlockScalar(p, text, lineNo, col, parentIndent);
    else if (c0 === "[" || c0 === "{") {
      const buf = ymGatherFlow(p, text, lineNo);
      const cur = { buf, i: 0, line: lineNo, col };
      value = ymFlowParseNode(p, cur);
      ymFlowSkipWs(cur);
      if (cur.i !== buf.length)
        ymFailAt(cur.line, cur.col,
          "unexpected content after flow collection");
    } else if (c0 === "'" || c0 === '"')
      value = ymString(ymParseQuotedGathered(p, text, lineNo, col, c0));
    else if (c0 === "*") {
      const name = ymTrim(text.slice(1));
      if (!ymValidAnchor(name))
        ymFailAt(lineNo, col, "invalid alias name");
      const src = p.anchors.get(name);
      if (src === undefined) ymFailAlias(name, lineNo, col + 1);
      value = ymClone(src);
    } else value = ymParsePlainBlock(p, text, lineNo, col, parentIndent);
    ymRegister(p, anchor, value);
    return value;
  };
  const ymParseQuotedGathered = (p, firstText, lineNo, col, quote) => {
    let buf = firstText;
    for (;;) {
      const cur = { buf, i: 0, line: lineNo, col };
      try {
        const text = quote === "'" ? ymParseSingle(cur)
                                   : ymParseDouble(cur);
        let rest = buf.slice(cur.i);
        const nl = rest.indexOf("\n");
        if (nl >= 0) rest = rest.slice(0, nl);
        if (ymTrim(ymStripComment(rest)) !== "")
          ymFailAt(cur.line, cur.col,
            "unexpected content after quoted scalar");
        return text;
      } catch (e) {
        if (!(e instanceof YmUnterminated)) throw e;
        if (p.pos >= p.end)
          ymFailAt(lineNo, col, "unterminated quoted scalar");
        buf = buf + "\n" + p.lines[p.pos].raw;
        p.pos++;
      }
    }
  };
  const ymParsePlainBlock = (p, firstText, lineNo, col,
                             parentIndent) => {
    if (firstText.length > 1 && firstText[0] === "-"
        && firstText[1] === " ")
      ymFailAt(lineNo, col,
        "block sequence entries are not allowed in this context");
    if (firstText.length > 1 && firstText[0] === "?"
        && firstText[1] === " ")
      ymFailUnsupported(lineNo, col, "explicit (complex) keys");
    let hasColonSpace = false;
    for (let i = 0; i + 1 < firstText.length; i++)
      if (firstText[i] === ":" && firstText[i + 1] === " ")
        hasColonSpace = true;
    if (hasColonSpace)
      ymFailAt(lineNo, col, "mapping values are not allowed here");
    const parts = [[ymRtrim(firstText), 0]];
    let scan = p.pos, consumed = p.pos, pendingBlanks = 0;
    let go = true;
    while (go && scan < p.end) {
      const line = p.lines[scan];
      if (ymIsBlank(line.raw) || ymIsComment(line.raw)) {
        pendingBlanks++; scan++;
      } else {
        const ind = ymLineIndent(line);
        if (ind <= parentIndent) go = false;
        else {
          const content = ymStripComment(line.raw.slice(ind));
          if (content === "") { pendingBlanks++; scan++; }
          else if (ymIsSeqStart(content))
            ymFailAt(line.no, line.col0 + ind + 1,
              "block sequence entries are not allowed in this context");
          else if (ymScanBlockKey(content, line.no) !== null)
            ymFailAt(line.no, line.col0 + ind + 1,
              "mapping values are not allowed here");
          else {
            parts.push([content, pendingBlanks + 1]);
            pendingBlanks = 0;
            scan++; consumed = scan;
          }
        }
      }
    }
    p.pos = consumed;
    const out = [];
    parts.forEach(([text, gap], idx) => {
      if (idx > 0) ymAppendFolded(out, gap);
      out.push(text);
    });
    return ymResolvePlain(out.join(""));
  };
  const ymParseBlockScalar = (p, header, lineNo, col, parentIndent) => {
    const folded = header[0] === ">";
    let chomp = 0, indicator = null;
    let seenChomp = false, seenInd = false, i = 1;
    let go = true;
    while (go && i < header.length) {
      const c = header[i];
      if (c === "+" || c === "-") {
        if (seenChomp) ymFailAt(lineNo, col + i,
          "duplicate chomping indicator in block scalar header");
        seenChomp = true;
        chomp = c === "+" ? 2 : 1;
        i++;
      } else if (c >= "1" && c <= "9") {
        if (seenInd) ymFailAt(lineNo, col + i,
          "duplicate indent indicator in block scalar header");
        seenInd = true;
        indicator = c.charCodeAt(0) - 48;
        i++;
      } else go = false;
    }
    if (ymTrim(header.slice(i)) !== "")
      ymFailAt(lineNo, col + i, "invalid block scalar header");
    const countSpaces = (s) => {
      let k = 0;
      while (k < s.length && s[k] === " ") k++;
      return k;
    };
    let contentIndent = null;
    if (indicator !== null) contentIndent = parentIndent + indicator;
    else {
      let detected = null, j = p.pos;
      while (detected === null && j < p.end) {
        const line = p.lines[j];
        if (!ymIsBlank(line.raw)) detected = countSpaces(line.raw);
        j++;
      }
      if (detected !== null && detected > parentIndent)
        contentIndent = detected;
    }
    if (contentIndent === null) return ymString("");
    const collected = [];
    let j = p.pos;
    go = true;
    while (go && j < p.end) {
      const line = p.lines[j];
      if (ymIsBlank(line.raw)) { collected.push(""); j++; }
      else if (countSpaces(line.raw) < contentIndent) go = false;
      else { collected.push(line.raw.slice(contentIndent)); j++; }
    }
    p.pos = j;
    let trailing = 0;
    const body = [...collected];
    while (body.length > 0 && body[body.length - 1] === "") {
      trailing++; body.pop();
    }
    const out = [];
    if (!folded) {
      body.forEach((l, idx) => {
        if (idx > 0) out.push("\n");
        out.push(l);
      });
    } else {
      let idx = 0;
      while (idx < body.length && body[idx] === "") {
        out.push("\n"); idx++;
      }
      let havePrev = false, prev = "", gap = 0;
      while (idx < body.length) {
        const l = body[idx];
        if (havePrev) {
          if (gap === 1) {
            if ((prev !== "" && prev[0] === " ")
                || (l !== "" && l[0] === " ")) out.push("\n");
            else out.push(" ");
          } else for (let k = 0; k < gap - 1; k++) out.push("\n");
        }
        out.push(l);
        prev = l; havePrev = true;
        let blanks = 0, nxt = idx + 1;
        while (nxt < body.length && body[nxt] === "") {
          blanks++; nxt++;
        }
        gap = blanks + 1;
        idx = nxt;
      }
    }
    if (body.length > 0)
      for (let k = 0; k <= trailing; k++) out.push("\n");
    else for (let k = 0; k < trailing; k++) out.push("\n");
    let text = out.join("");
    const stripNl = (s) => {
      let e = s.length;
      while (e > 0 && s[e - 1] === "\n") e--;
      return s.slice(0, e);
    };
    if (chomp === 1) text = stripNl(text);
    else if (chomp === 0) {
      const s = stripNl(text);
      text = s === "" ? "" : s + "\n";
    }
    return ymString(text);
  };
  const ymGatherFlow = (p, firstText, lineNo) => {
    let buf = firstText;
    while (!ymFlowBalanced(buf)) {
      if (p.pos >= p.end)
        ymFailAt(lineNo, 1, "unterminated flow collection");
      buf = buf + "\n" + p.lines[p.pos].raw;
      p.pos++;
    }
    return buf;
  };
  const ymFlowBalanced = (buf) => {
    let depth = 0, quote = null, comment = false, i = 0;
    const n = buf.length;
    while (i < n) {
      const c = buf[i];
      if (comment) {
        if (c === "\n") comment = false;
        i++;
      } else if (quote === "'") {
        if (c === "'") {
          if (i + 1 < n && buf[i + 1] === "'") i += 2;
          else { quote = null; i++; }
        } else i++;
      } else if (quote === '"') {
        if (c === "\\") i += 2;
        else { if (c === '"') quote = null; i++; }
      } else if (c === "#"
                 && (i === 0 || buf[i - 1] === " "
                     || buf[i - 1] === "\t" || buf[i - 1] === "\n")) {
        comment = true; i++;
      } else {
        if (c === "'" || c === '"') quote = c;
        if (c === "[" || c === "{") depth++;
        if (c === "]" || c === "}") depth--;
        i++;
      }
    }
    return depth <= 0;
  };
  const ymFlowSkipWs = (cur) => {
    for (;;) {
      const c = ymPeek(cur);
      if (c === " " || c === "\t" || c === "\n" || c === "\r")
        ymBump(cur);
      else if (c === "#") {
        while (ymPeek(cur) !== null && ymPeek(cur) !== "\n")
          ymBump(cur);
      } else break;
    }
  };
  const ymFlowReadAnchor = (cur) => {
    const start = cur.i;
    for (;;) {
      const c = ymPeek(cur);
      if (c !== null && ymIsAnchorChar(c)) ymBump(cur);
      else break;
    }
    if (cur.i === start)
      ymFailAt(cur.line, cur.col, "empty anchor name");
    return cur.buf.slice(start, cur.i);
  };
  // [value, keyText]
  const ymFlowParseNodeFull = (p, cur) => {
    let anchor = null;
    for (;;) {
      ymFlowSkipWs(cur);
      const c = ymPeek(cur);
      if (c === null) ymFailAt(cur.line, cur.col,
        "unexpected end of flow collection");
      else if (c === "&") {
        if (anchor !== null) ymFailAt(cur.line, cur.col,
          "duplicate anchor on the same node");
        ymBump(cur);
        anchor = ymFlowReadAnchor(cur);
      } else if (c === "!") ymFailUnsupported(cur.line, cur.col,
        "explicit tags are not supported");
      else break;
    }
    const node = ymFlowParseAtom(p, cur);
    ymRegister(p, anchor, node[0]);
    return node;
  };
  const ymFlowParseNode = (p, cur) => ymFlowParseNodeFull(p, cur)[0];
  const ymFlowParseAtom = (p, cur) => {
    const c = ymPeek(cur);
    if (c === null) ymFailAt(cur.line, cur.col,
      "unexpected end of flow collection");
    if (c === "[") return ymFlowParseSequence(p, cur);
    if (c === "{") return ymFlowParseMapping(p, cur);
    if (c === "|" || c === ">") ymFailAt(cur.line, cur.col,
      "block scalars are not allowed in flow collections");
    if (c === "'" || c === '"') {
      let text;
      try {
        text = c === "'" ? ymParseSingle(cur) : ymParseDouble(cur);
      } catch (e) {
        if (e instanceof YmUnterminated)
          ymFailAt(cur.line, cur.col, "unterminated quoted scalar");
        throw e;
      }
      return [ymString(text), text];
    }
    if (c === "*") {
      ymBump(cur);
      const name = ymFlowReadAnchor(cur);
      const src = p.anchors.get(name);
      if (src === undefined) ymFailAlias(name, cur.line, cur.col);
      const v = ymClone(src);
      return [v, v.tk === 5 ? v.ts : null];
    }
    return ymFlowParsePlain(p, cur);
  };
  const ymFlowParsePlain = (p, cur) => {
    const startLine = cur.line, startCol = cur.col;
    const raw = [];
    let prev = null;
    for (;;) {
      const c = ymPeek(cur);
      if (c === null) break;
      if (c === "," || c === "[" || c === "]" || c === "{"
          || c === "}") break;
      if (c === ":") {
        const nx = ymPeekAt(cur, 1);
        if (nx === null || nx === " " || nx === "\t" || nx === "\n"
            || nx === "," || nx === "]" || nx === "}"
            || nx === "[" || nx === "{") break;
      }
      if (c === "#" && (prev === null || prev === " "
                        || prev === "\t" || prev === "\n")) break;
      raw.push(c);
      prev = c;
      ymBump(cur);
    }
    const text = ymFoldFlowPlain(raw.join(""));
    if (text === "") ymFailAt(startLine, startCol, "expected a value");
    return [ymResolvePlain(text), text];
  };
  const ymFoldFlowPlain = (raw) => {
    const out = [];
    let started = false, pending = 0;
    for (const seg0 of raw.split("\n")) {
      const seg = ymTrim(seg0);
      if (!started) {
        if (seg !== "") { out.push(seg); started = true; }
      } else if (seg === "") pending++;
      else {
        ymAppendFolded(out, pending + 1);
        out.push(seg);
        pending = 0;
      }
    }
    return out.join("");
  };
  const ymFlowParsePairValue = (p, cur) => {
    ymFlowSkipWs(cur);
    const c = ymPeek(cur);
    if (c === null || c === "," || c === "}" || c === "]")
      return ymNull();
    return ymFlowParseNode(p, cur);
  };
  const ymFlowParseSequence = (p, cur) => {
    ymBump(cur);
    const items = [];
    ymFlowSkipWs(cur);
    if (ymPeek(cur) === "]") {
      ymBump(cur);
      return [ymNewVal(6), null];
    }
    for (;;) {
      items.push(ymFlowParseEntry(p, cur));
      ymFlowSkipWs(cur);
      const c = ymPeek(cur);
      if (c === null) ymFailAt(cur.line, cur.col,
        "unterminated flow sequence");
      else if (c === ",") {
        ymBump(cur);
        ymFlowSkipWs(cur);
        if (ymPeek(cur) === "]") { ymBump(cur); break; }
      } else if (c === "]") { ymBump(cur); break; }
      else ymFailAt(cur.line, cur.col,
        "expected ',' or ']' in flow sequence");
    }
    const v = ymNewVal(6);
    v.ta = items;
    return [v, null];
  };
  const ymFlowParseEntry = (p, cur) => {
    const [firstValue, firstKey] = ymFlowParseNodeFull(p, cur);
    ymFlowSkipWs(cur);
    if (ymPeek(cur) === ":") {
      if (firstKey === null) ymFailAt(cur.line, cur.col,
        "mapping key in a flow sequence must be a scalar");
      const keyLine = cur.line, keyCol = cur.col;
      ymBump(cur);
      const parts = [];
      const value = ymFlowParsePairValue(p, cur);
      if (firstKey === "<<")
        ymBuilderMerge(parts, value, keyLine, keyCol);
      else ymBuilderAdd(parts, firstKey, value, keyLine, keyCol);
      return ymBuilderFinish(parts);
    }
    return firstValue;
  };
  const ymFlowParseMapping = (p, cur) => {
    ymBump(cur);
    const parts = [];
    ymFlowSkipWs(cur);
    if (ymPeek(cur) === "}") {
      ymBump(cur);
      return [ymBuilderFinish(parts), null];
    }
    for (;;) {
      ymFlowSkipWs(cur);
      if (ymPeek(cur) === "?") {
        const nx = ymPeekAt(cur, 1);
        if (nx === null || nx === " " || nx === "\t" || nx === "\n"
            || nx === "," || nx === "}")
          ymFailUnsupported(cur.line, cur.col,
            "explicit (complex) keys");
      }
      const keyLine = cur.line, keyCol = cur.col;
      const [, keyOpt] = ymFlowParseNodeFull(p, cur);
      if (keyOpt === null) ymFailAt(keyLine, keyCol,
        "mapping key must be a scalar (complex keys are unsupported)");
      ymFlowSkipWs(cur);
      let value;
      if (ymPeek(cur) === ":") {
        ymBump(cur);
        value = ymFlowParsePairValue(p, cur);
      } else value = ymNull();
      if (keyOpt === "<<") ymBuilderMerge(parts, value, keyLine, keyCol);
      else ymBuilderAdd(parts, keyOpt, value, keyLine, keyCol);
      ymFlowSkipWs(cur);
      const c = ymPeek(cur);
      if (c === null) ymFailAt(cur.line, cur.col,
        "unterminated flow mapping");
      else if (c === ",") {
        ymBump(cur);
        ymFlowSkipWs(cur);
        if (ymPeek(cur) === "}") { ymBump(cur); break; }
      } else if (c === "}") { ymBump(cur); break; }
      else ymFailAt(cur.line, cur.col,
        "expected ',' or '}' in flow mapping");
    }
    return [ymBuilderFinish(parts), null];
  };
  const ymParseRoot = (p) => {
    ymSkipBlank(p);
    if (p.pos >= p.end) return ymNull();
    const v = ymParseBlockNode(p, 0, null, 0);
    ymSkipBlank(p);
    if (p.pos < p.end)
      ymFailAt(p.lines[p.pos].no, 1,
        "unexpected content after the document's root node");
    return v;
  };
  // {root} or {error}
  const ymParseDocument = (src, index) => {
    try {
      const [lines, ranges] = ymSplitDocuments(src);
      if (index !== null && index >= ranges.length)
        return { error:
          `yaml: document index ${index} out of range `
          + `(${ranges.length} document(s) in stream)` };
      if (ranges.length === 0) return { root: ymNull() };
      const [start, finish] = ranges[index === null ? 0 : index];
      const p = { lines, end: finish, pos: start,
                  anchors: new Map(), pending: null };
      return { root: ymParseRoot(p) };
    } catch (e) {
      if (e instanceof YmFail) return { error: e.message };
      throw e;
    }
  };
  const ymCountDocuments = (src) => {
    try {
      const [, ranges] = ymSplitDocuments(src);
      return { count: ranges.length };
    } catch (e) {
      if (e instanceof YmFail) return { error: e.message };
      throw e;
    }
  };
  const ymParseIndex = (seg) => {
    if (seg === "" || !/^[0-9]+$/.test(seg)) return null;
    try {
      const v = BigInt(seg);
      return v < 0n ? null : v;
    } catch { return null; }
  };
  const ymResolve = (root, path) => {
    if (path === "") return root;
    let cursor = root;
    for (const seg of path.split(".")) {
      if (cursor === null) break;
      if (cursor.tk === 7) {
        const e = cursor.ttab.find(([k]) => k === seg);
        cursor = e ? e[1] : null;
      } else if (cursor.tk === 6) {
        const idx = ymParseIndex(seg);
        cursor = idx !== null && idx < BigInt(cursor.ta.length)
          ? cursor.ta[Number(idx)] : null;
      } else cursor = null;
    }
    return cursor;
  };
  const ymRegisterDoc = (root) => {
    const h = ymNextHandle++;
    ymDocs.set(h, { root, ser: "" });
    return BigInt(h);
  };
  // read-side prologue: doc or error code, path or null;
  // negative path_len is bad arg (interp), unlike toml
  const ymDocPath = (h, pathPtr, pathLen) => {
    const doc = ymDocs.get(ymKey(h));
    if (!doc) return { code: 2n };
    const plen = ymToInt(pathLen);
    if (plen < 0 || (plen > 0 && pathPtr === 0n)) return { code: 1n };
    try {
      return { doc, path: ymRead(pathPtr, pathLen) };
    } catch { return { code: 1n }; }
  };
  const ymParseEntry = (ptr, len, index) => {
    ymErr = "";
    const n = ymToInt(len);
    if (n < 0 || (n > 0 && ptr === 0n)) {
      ymErr = "yaml: invalid argument (null bytes)";
      return 0n;
    }
    try {
      const r = ymParseDocument(ymRead(ptr, len), index);
      if (r.error) { ymErr = r.error; return 0n; }
      return ymRegisterDoc(r.root);
    } catch { return 0n; }
  };
  Object.assign(env, {
    sa_yaml_parse(ptr, len) {
      return ymParseEntry(ptr, len, null);
    },
    sa_yaml_parse_at(ptr, len, index) {
      // interp: negative index raises in List.nth, caught, err
      // stays cleared; out-of-range sets the range message
      return ymParseEntry(ptr, len, ymToInt(index));
    },
    sa_yaml_count_documents(ptr, len, out) {
      ymErr = "";
      if (out === 0n) return 1n;
      storeU64(out, 0n);
      const n = ymToInt(len);
      if (n < 0 || (n > 0 && ptr === 0n)) return 1n;
      try {
        const r = ymCountDocuments(ymRead(ptr, len));
        if (r.error) { ymErr = r.error; return 1n; }
        storeU64(out, BigInt(r.count));
        return 0n;
      } catch { return 1n; }
    },
    sa_yaml_free(h) {
      return ymDocs.delete(ymKey(h)) ? 0n : 2n;
    },
    sa_yaml_last_error(outPtr, outLen) {
      if (outPtr === 0n || outLen === 0n) return 1n;
      if (ymErr === "") {
        storeU64(outPtr, 0n);
        storeU64(outLen, 0n);
        return 3n;
      }
      ymOutStr(outPtr, outLen, ymErr);
      return 0n;
    },
    sa_yaml_kind(h, p, pl, out) {
      if (out === 0n) return 1n;
      storeU32(out, 0);
      const r = ymDocPath(h, p, pl);
      if (r.code) return r.code;
      const v = ymResolve(r.doc.root, r.path);
      if (!v) return 3n;
      storeU32(out, v.tk);
      return 0n;
    },
    sa_yaml_get_string(h, p, pl, outPtr, outLen) {
      if (outPtr === 0n || outLen === 0n) return 1n;
      storeU64(outPtr, 0n);
      storeU64(outLen, 0n);
      const r = ymDocPath(h, p, pl);
      if (r.code) return r.code;
      const v = ymResolve(r.doc.root, r.path);
      if (!v) return 3n;
      if (v.tk !== 5) return 1n;
      ymOutStr(outPtr, outLen, v.ts);
      return 0n;
    },
    sa_yaml_get_i64(h, p, pl, out) {
      if (out === 0n) return 1n;
      storeU64(out, 0n);
      const r = ymDocPath(h, p, pl);
      if (r.code) return r.code;
      const v = ymResolve(r.doc.root, r.path);
      if (!v) return 3n;
      if (v.tk !== 3) return 1n;
      storeU64(out, v.ti);
      return 0n;
    },
    sa_yaml_get_f64(h, p, pl, out) {
      if (out === 0n) return 1n;
      writeMem(out, Buffer.alloc(8));
      const r = ymDocPath(h, p, pl);
      if (r.code) return r.code;
      const v = ymResolve(r.doc.root, r.path);
      if (!v) return 3n;
      if (v.tk !== 4) return 1n;
      const buf = Buffer.alloc(8);
      buf.writeDoubleLE(v.tf);
      writeMem(out, buf);
      return 0n;
    },
    sa_yaml_get_bool(h, p, pl, out) {
      if (out === 0n) return 1n;
      storeU32(out, 0);
      const r = ymDocPath(h, p, pl);
      if (r.code) return r.code;
      const v = ymResolve(r.doc.root, r.path);
      if (!v) return 3n;
      if (v.tk !== 2) return 1n;
      storeU32(out, v.tb ? 1 : 0);
      return 0n;
    },
    sa_yaml_array_len(h, p, pl, out) {
      if (out === 0n) return 1n;
      storeU64(out, 0n);
      const r = ymDocPath(h, p, pl);
      if (r.code) return r.code;
      const v = ymResolve(r.doc.root, r.path);
      if (!v) return 3n;
      if (v.tk !== 6) return 1n;
      storeU64(out, BigInt(v.ta.length));
      return 0n;
    },
    sa_yaml_table_len(h, p, pl, out) {
      if (out === 0n) return 1n;
      storeU64(out, 0n);
      const r = ymDocPath(h, p, pl);
      if (r.code) return r.code;
      const v = ymResolve(r.doc.root, r.path);
      if (!v) return 3n;
      if (v.tk !== 7) return 1n;
      storeU64(out, BigInt(v.ttab.length));
      return 0n;
    },
    sa_yaml_array_get_string(h, p, pl, idx, outPtr, outLen) {
      if (outPtr === 0n || outLen === 0n) return 1n;
      storeU64(outPtr, 0n);
      storeU64(outLen, 0n);
      const r = ymDocPath(h, p, pl);
      if (r.code) return r.code;
      const v = ymResolve(r.doc.root, r.path);
      if (!v) return 3n;
      if (v.tk !== 6) return 1n;
      const i = BigInt(idx);
      if (i < 0n || i >= BigInt(v.ta.length)) return 3n;
      const item = v.ta[Number(i)];
      if (item.tk !== 5) return 1n;
      ymOutStr(outPtr, outLen, item.ts);
      return 0n;
    },
    sa_yaml_array_get_i64(h, p, pl, idx, out) {
      if (out === 0n) return 1n;
      storeU64(out, 0n);
      const r = ymDocPath(h, p, pl);
      if (r.code) return r.code;
      const v = ymResolve(r.doc.root, r.path);
      if (!v) return 3n;
      if (v.tk !== 6) return 1n;
      const i = BigInt(idx);
      if (i < 0n || i >= BigInt(v.ta.length)) return 3n;
      const item = v.ta[Number(i)];
      if (item.tk !== 3) return 1n;
      storeU64(out, item.ti);
      return 0n;
    },
    sa_yaml_table_key_at(h, p, pl, idx, outPtr, outLen) {
      if (outPtr === 0n || outLen === 0n) return 1n;
      storeU64(outPtr, 0n);
      storeU64(outLen, 0n);
      const r = ymDocPath(h, p, pl);
      if (r.code) return r.code;
      const v = ymResolve(r.doc.root, r.path);
      if (!v) return 3n;
      if (v.tk !== 7) return 1n;
      const i = BigInt(idx);
      if (i < 0n || i >= BigInt(v.ttab.length)) return 3n;
      ymOutStr(outPtr, outLen, v.ttab[Number(i)][0]);
      return 0n;
    },
  });
  // ---- yaml write layer (unit 53b; interp sa_yaml new/set/
  // push/remove/stringify/to_json) ----
  // Path segments split on plain dots; set creates intermediate
  // tables and replaces in place, push appends creating the
  // array, remove deletes a key or numeric array element.
  // stringify emits block YAML parse reads back; to_json emits
  // compact JSON, non-finite floats are an error. Mirrors
  // interp yaml_walk_parent et al. Codes: 0 ok, 1 bad arg /
  // wrong kind, 2 bad handle, 3 absent / out of range.
  const ymWalkParent = (root, segs) => {
    let cursor = root, status = 0;
    for (const seg of segs) {
      if (status !== 0) break;
      if (cursor.tk === 7) {
        const e = cursor.ttab.find(([k]) => k === seg);
        if (e) cursor = e[1];
        else {
          const t = ymNewVal(7);
          cursor.ttab.push([seg, t]);
          cursor = t;
        }
      } else if (cursor.tk === 6) {
        const idx = ymParseIndex(seg);
        if (idx === null) status = 1;
        else if (idx >= BigInt(cursor.ta.length)) status = 3;
        else cursor = cursor.ta[Number(idx)];
      } else status = 1;
    }
    if (status !== 0) return { code: status };
    if (cursor.tk !== 7) return { code: 1 };
    return { parent: cursor };
  };
  const ymSetValue = (doc, path, value) => {
    if (path === "") return 1n;
    const segs = path.split(".");
    const r = ymWalkParent(doc.root, segs.slice(0, -1));
    if (r.code) return BigInt(r.code);
    const key = segs[segs.length - 1];
    const e = r.parent.ttab.find(([k]) => k === key);
    if (e) e[1] = value;
    else r.parent.ttab.push([key, value]);
    doc.ser = "";
    return 0n;
  };
  const ymPushValue = (doc, path, value) => {
    if (path === "") return 1n;
    const existing = ymResolve(doc.root, path);
    if (existing && existing.tk !== 6) return 1n;
    const segs = path.split(".");
    const r = ymWalkParent(doc.root, segs.slice(0, -1));
    if (r.code) return BigInt(r.code);
    const key = segs[segs.length - 1];
    const e = r.parent.ttab.find(([k]) => k === key);
    if (e) e[1].ta.push(value);
    else {
      const arr = ymNewVal(6);
      arr.ta = [value];
      r.parent.ttab.push([key, arr]);
    }
    doc.ser = "";
    return 0n;
  };
  const ymRemoveAt = (doc, path) => {
    if (path === "") return 1n;
    const segs = path.split(".");
    let cursor = doc.root, status = 0;
    for (const seg of segs.slice(0, -1)) {
      if (status !== 0) break;
      if (cursor.tk === 7) {
        const e = cursor.ttab.find(([k]) => k === seg);
        if (e) cursor = e[1];
        else status = 3;
      } else if (cursor.tk === 6) {
        const idx = ymParseIndex(seg);
        if (idx === null) status = 1;
        else if (idx >= BigInt(cursor.ta.length)) status = 3;
        else cursor = cursor.ta[Number(idx)];
      } else status = 1;
    }
    if (status !== 0) return BigInt(status);
    const last = segs[segs.length - 1];
    if (cursor.tk === 7) {
      const i = cursor.ttab.findIndex(([k]) => k === last);
      if (i < 0) return 3n;
      cursor.ttab.splice(i, 1);
      doc.ser = "";
      return 0n;
    }
    if (cursor.tk === 6) {
      const idx = ymParseIndex(last);
      if (idx === null) return 1n;
      if (idx >= BigInt(cursor.ta.length)) return 3n;
      cursor.ta.splice(Number(idx), 1);
      doc.ser = "";
      return 0n;
    }
    return 1n;
  };
  const ymPlainSafe = (s, isKey) => {
    const n = s.length;
    if (n === 0) return false;
    if (ymIsNull(s)) return false;
    if (["true", "True", "TRUE", "false", "False", "FALSE"]
        .includes(s)) return false;
    if (ymIntSyntax(s) !== null) return false;
    if (ymParseFloat(s) !== null) return false;
    if (isKey && s === "<<") return false;
    const c0 = s[0];
    if (ymIsIndicator(c0) || c0 === "'" || c0 === '"') return false;
    if ((c0 === "-" || c0 === "?") && (n === 1 || s[1] === " "))
      return false;
    if (c0 === ":") return false;
    if (s[0] === " " || s[n - 1] === " " || s[n - 1] === ":")
      return false;
    for (const c of s) {
      const code = c.charCodeAt(0);
      if (code < 0x20 || code === 0x7f || c === "\t") return false;
    }
    for (let i = 0; i + 1 < n; i++) {
      if (s[i] === ":" && s[i + 1] === " ") return false;
      if (s[i] === " " && s[i + 1] === "#") return false;
    }
    if (isKey && s.includes(":")) return false;
    return true;
  };
  const ymWriteString = (out, s, isKey) => {
    if (ymPlainSafe(s, isKey)) { out.push(s); return; }
    out.push('"');
    for (const c of s) {
      switch (c) {
        case '"': out.push('\\"'); break;
        case "\\": out.push("\\\\"); break;
        case "\n": out.push("\\n"); break;
        case "\r": out.push("\\r"); break;
        case "\t": out.push("\\t"); break;
        case "\0": out.push("\\0"); break;
        default: {
          const code = c.charCodeAt(0);
          if (code < 0x20 || code === 0x7f)
            out.push("\\x" + code.toString(16).toUpperCase()
              .padStart(2, "0"));
          else out.push(c);
        }
      }
    }
    out.push('"');
  };
  // interp yaml_write_float over json_f64_text (tmF64Text);
  // plain notation, ".0" appended when no dot/exp
  const ymWriteFloat = (out, v) => {
    if (Number.isNaN(v)) { out.push(".nan"); return; }
    if (v === Infinity) { out.push(".inf"); return; }
    if (v === -Infinity) { out.push("-.inf"); return; }
    const text = tmF64Text(v);
    if (text === null) { out.push(".nan"); return; }
    out.push(text);
    if (!text.includes(".") && !text.includes("e")
        && !text.includes("E")) out.push(".0");
  };
  const ymWriteScalar = (out, v) => {
    switch (v.tk) {
      case 2: out.push(v.tb ? "true" : "false"); break;
      case 3: out.push(v.ti.toString()); break;
      case 4: ymWriteFloat(out, v.tf); break;
      case 5: ymWriteString(out, v.ts, false); break;
      case 6: out.push("[]"); break;
      case 7: out.push("{}"); break;
      default: out.push("null"); break;
    }
  };
  const ymEmitMapping = (out, table, indent) => {
    for (const [k, v] of table.ttab) {
      out.push(" ".repeat(indent));
      ymWriteString(out, k, true);
      out.push(":");
      if (v.tk === 7) {
        if (v.ttab.length === 0) out.push(" {}\n");
        else { out.push("\n"); ymEmitMapping(out, v, indent + 2); }
      } else if (v.tk === 6) {
        if (v.ta.length === 0) out.push(" []\n");
        else { out.push("\n"); ymEmitSequence(out, v, indent + 2); }
      } else {
        out.push(" ");
        ymWriteScalar(out, v);
        out.push("\n");
      }
    }
  };
  const ymEmitSequence = (out, arr, indent) => {
    for (const item of arr.ta) {
      out.push(" ".repeat(indent));
      if (item.tk === 7) {
        if (item.ttab.length === 0) out.push("- {}\n");
        else {
          out.push("-\n");
          ymEmitMapping(out, item, indent + 2);
        }
      } else if (item.tk === 6) {
        if (item.ta.length === 0) out.push("- []\n");
        else {
          out.push("-\n");
          ymEmitSequence(out, item, indent + 2);
        }
      } else {
        out.push("- ");
        ymWriteScalar(out, item);
        out.push("\n");
      }
    }
  };
  const ymStringifyDoc = (doc) => {
    const out = [];
    const root = doc.root;
    if (root.tk === 7) {
      if (root.ttab.length === 0) out.push("{}\n");
      else ymEmitMapping(out, root, 0);
    } else if (root.tk === 6) {
      if (root.ta.length === 0) out.push("[]\n");
      else ymEmitSequence(out, root, 0);
    } else {
      ymWriteScalar(out, root);
      out.push("\n");
    }
    return out.join("");
  };
  class YmNonfinite extends Error {}
  const ymWriteJsonString = (out, s) => {
    out.push('"');
    for (const c of s) {
      switch (c) {
        case '"': out.push('\\"'); break;
        case "\\": out.push("\\\\"); break;
        case "\n": out.push("\\n"); break;
        case "\r": out.push("\\r"); break;
        case "\t": out.push("\\t"); break;
        case "\b": out.push("\\b"); break;
        case "\f": out.push("\\f"); break;
        default: {
          const code = c.charCodeAt(0);
          if (code < 0x20)
            out.push("\\u" + code.toString(16).toUpperCase()
              .padStart(4, "0"));
          else out.push(c);
        }
      }
    }
    out.push('"');
  };
  const ymEmitJson = (out, v) => {
    switch (v.tk) {
      case 1: out.push("null"); break;
      case 2: out.push(v.tb ? "true" : "false"); break;
      case 3: out.push(v.ti.toString()); break;
      case 4:
        if (!Number.isFinite(v.tf)) throw new YmNonfinite();
        ymWriteFloat(out, v.tf);
        break;
      case 5: ymWriteJsonString(out, v.ts); break;
      case 6:
        out.push("[");
        v.ta.forEach((item, idx) => {
          if (idx > 0) out.push(",");
          ymEmitJson(out, item);
        });
        out.push("]");
        break;
      case 7:
        out.push("{");
        v.ttab.forEach(([k, item], idx) => {
          if (idx > 0) out.push(",");
          ymWriteJsonString(out, k);
          out.push(":");
          ymEmitJson(out, item);
        });
        out.push("}");
        break;
      default: throw new YmNonfinite();
    }
  };
  const ymDocWrite = (h, p, pl) => ymDocPath(h, p, pl);
  const ymSetString = (isSet) => (h, p, pl, vp, vl) => {
    const r = ymDocWrite(h, p, pl);
    if (r.code) return r.code;
    const vlen = ymToInt(vl);
    if (vlen < 0 || (vlen > 0 && vp === 0n)) return 1n;
    let raw;
    try { raw = ymRead(vp, vl); } catch { return 1n; }
    const v = ymNewVal(5);
    v.ts = raw;
    return isSet ? ymSetValue(r.doc, r.path, v)
                 : ymPushValue(r.doc, r.path, v);
  };
  const ymSetScalar = (isSet, tk) => (h, p, pl, raw) => {
    const r = ymDocWrite(h, p, pl);
    if (r.code) return r.code;
    const v = ymNewVal(tk);
    if (tk === 3) v.ti = BigInt(raw);
    else if (tk === 4) v.tf = raw;
    else v.tb = (BigInt(raw) & 0xffffffffn) !== 0n;
    return isSet ? ymSetValue(r.doc, r.path, v)
                 : ymPushValue(r.doc, r.path, v);
  };
  const ymSetBare = (isSet, tk) => (h, p, pl) => {
    const r = ymDocWrite(h, p, pl);
    if (r.code) return r.code;
    const v = ymNewVal(tk);
    return isSet ? ymSetValue(r.doc, r.path, v)
                 : ymPushValue(r.doc, r.path, v);
  };
  Object.assign(env, {
    sa_yaml_new() {
      ymErr = "";
      return ymRegisterDoc(ymNewVal(7));
    },
    sa_yaml_set_string: ymSetString(true),
    sa_yaml_array_push_string: ymSetString(false),
    sa_yaml_set_i64: ymSetScalar(true, 3),
    sa_yaml_set_f64: ymSetScalar(true, 4),
    sa_yaml_set_bool: ymSetScalar(true, 2),
    sa_yaml_array_push_i64: ymSetScalar(false, 3),
    sa_yaml_array_push_f64: ymSetScalar(false, 4),
    sa_yaml_array_push_bool: ymSetScalar(false, 2),
    sa_yaml_set_null: ymSetBare(true, 1),
    sa_yaml_set_table: ymSetBare(true, 7),
    sa_yaml_array_push_null: ymSetBare(false, 1),
    sa_yaml_array_push_table: ymSetBare(false, 7),
    sa_yaml_remove(h, p, pl) {
      const r = ymDocWrite(h, p, pl);
      if (r.code) return r.code;
      return ymRemoveAt(r.doc, r.path);
    },
    sa_yaml_stringify(h, outPtr, outLen) {
      if (outPtr === 0n || outLen === 0n) return 1n;
      storeU64(outPtr, 0n);
      storeU64(outLen, 0n);
      const doc = ymDocs.get(ymKey(h));
      if (!doc) return 2n;
      const text = ymStringifyDoc(doc);
      doc.ser = text;
      ymOutStr(outPtr, outLen, text);
      return 0n;
    },
    sa_yaml_to_json(h, outPtr, outLen) {
      if (outPtr === 0n || outLen === 0n) return 1n;
      storeU64(outPtr, 0n);
      storeU64(outLen, 0n);
      const doc = ymDocs.get(ymKey(h));
      if (!doc) return 2n;
      try {
        const out = [];
        ymEmitJson(out, doc.root);
        const text = out.join("");
        doc.ser = text;
        ymOutStr(outPtr, outLen, text);
        return 0n;
      } catch (e) {
        if (e instanceof YmNonfinite) {
          ymErr =
            "yaml: non-finite number cannot be represented in JSON";
          return 1n;
        }
        throw e;
      }
    },
  });
}
function pureChunk6(H, S, env) {
  const { memBytes, memView, memU8, memStr, hostAlloc, storeU32, storeU64, probeAlloc, probeEntry, probeDelete, writeMem } = H;
  // ---- regex engine + match layer (unit 56a; interp sa_regex_*) ----
  // Byte-for-byte port of lib/interp.ml rx_* (self-written
  // backtracking engine, BRE/ERE by cflags bit0, icase bit1,
  // newline bit2): parser, compiler and exec mirror interp
  // including quirks (stacked quantifiers, \d = literal d,
  // \S includes newline, BRE ^/$ positional rules, interval
  // cap 255, 2M step cap per start position). Exec is an
  // explicit-stack version of interp's recursive run(); step
  // counting is identical (one per instruction visit), caps
  // snapshots at split points replace save/restore unwinding.
  // Byte strings ride as latin1. Handles: one local counter
  // shared by the regex families (interp fs_next global;
  // numeric values differ, cross-family collision possible
  // vs other host families, existing disclosure).
  const rxProgs = new Map(), rxMatches = new Map(),
        rxLists = new Map(), rxSplits = new Map(),
        rxBuffers = new Map();
  let rxNextHandle = 1;
  const rxKey = (h) => Number(BigInt.asIntN(63, BigInt(h)));
  const rxToInt = (v) => Number(BigInt.asIntN(63, BigInt(v)));
  const rxRead = (ptr, len) => {
    const n = rxToInt(len);
    if (n <= 0) return "";
    return memBytes(ptr, BigInt(n)).toString("latin1");
  };
  class RxFail extends Error {}
  const rxClassCharPred = (name, code) => {
    const c = String.fromCharCode(code);
    switch (name) {
      case "alpha": return (c >= "a" && c <= "z") || (c >= "A" && c <= "Z");
      case "digit": return c >= "0" && c <= "9";
      case "alnum": return (c >= "a" && c <= "z") || (c >= "A" && c <= "Z")
        || (c >= "0" && c <= "9");
      case "upper": return c >= "A" && c <= "Z";
      case "lower": return c >= "a" && c <= "z";
      case "space": return c === " " || c === "\t" || c === "\n"
        || code === 12 || code === 13;
      case "blank": return c === " " || c === "\t";
      case "punct": return (code >= 33 && code <= 47)
        || (code >= 58 && code <= 64) || (code >= 91 && code <= 96)
        || (code >= 123 && code <= 126);
      case "cntrl": return code < 32 || code === 127;
      case "xdigit": return (c >= "0" && c <= "9") || (c >= "a" && c <= "f")
        || (c >= "A" && c <= "F");
      case "graph": return code >= 33 && code <= 126;
      case "print": return code >= 32 && code <= 126;
      default: throw new RxFail();
    }
  };
  const rxWordBitmap = (neg) => {
    const bm = new Uint8Array(32);
    for (let code = 0; code < 256; code++) {
      const c = String.fromCharCode(code);
      const is = (c >= "a" && c <= "z") || (c >= "A" && c <= "Z")
        || (c >= "0" && c <= "9") || c === "_";
      if (is !== neg) bm[code >> 3] |= 1 << (code & 7);
    }
    return bm;
  };
  const rxSpaceBitmap = (neg) => {
    const bm = new Uint8Array(32);
    for (let code = 0; code < 256; code++) {
      const is = code === 32 || code === 9 || code === 10
        || code === 11 || code === 12 || code === 13;
      if (is !== neg) bm[code >> 3] |= 1 << (code & 7);
    }
    return bm;
  };
  // AST nodes: [kind, a, b]; kinds empty/char/any/class/bol/eol/
  // group/concat/alt/repeat/backref/wb (repeat: a=body b=[lo,hi])
  const rxParsePattern = (pat, extended, newline) => {
    const s = pat, n = s.length;
    let pos = 0, ngroups = 0;
    const peek = () => (pos < n ? s[pos] : null);
    const peek2 = () => (pos + 1 < n ? s[pos + 1] : null);
    const bump = () => (pos < n ? s[pos++] : null);
    const isAltSep = () => {
      const c = peek();
      if (c === "|" && extended) return true;
      if (c === "\\" && !extended) return peek2() === "|";
      return false;
    };
    const isGroupClose = () => {
      const c = peek();
      if (c === ")" && extended) return true;
      if (c === "\\" && !extended) return peek2() === ")";
      return false;
    };
    const parseAlt = () => {
      const first = parseConcat();
      if (isAltSep()) {
        pos += extended ? 1 : 2;
        return ["alt", first, parseAlt()];
      }
      return first;
    };
    const parseConcat = () => {
      let last = ["empty"], any = false;
      while (pos < n && !isAltSep() && !isGroupClose()) {
        const item = parseRepeat(!any);
        any = true;
        last = last[0] === "empty" ? item : ["concat", last, item];
      }
      return last;
    };
    const parseRepeat = (firstInConcat) => {
      let node = parseAtom(firstInConcat);
      const quantAhead = () => {
        const c = peek();
        if (c === "*") return true;
        if (extended && (c === "+" || c === "?" || c === "{")) return true;
        if (!extended && c === "\\") {
          const c2 = peek2();
          return c2 === "+" || c2 === "?" || c2 === "{";
        }
        return false;
      };
      while (quantAhead()) {
        const c = peek();
        if (c === "*") { pos++; node = ["repeat", node, [0, -1]]; }
        else if (c === "+") { pos++; node = ["repeat", node, [1, -1]]; }
        else if (c === "?") { pos++; node = ["repeat", node, [0, 1]]; }
        else if (c === "{") { pos++; node = parseInterval(node); }
        else { // backslash, BRE
          pos++;
          const c2 = bump();
          if (c2 === "+") node = ["repeat", node, [1, -1]];
          else if (c2 === "?") node = ["repeat", node, [0, 1]];
          else if (c2 === "{") node = parseInterval(node);
          else throw new RxFail();
        }
      }
      return node;
    };
    const parseInterval = (node) => {
      const readUint = () => {
        let acc = 0n, any = false;
        while (pos < n && s[pos] >= "0" && s[pos] <= "9") {
          acc = BigInt.asIntN(63, acc * 10n + BigInt(s.charCodeAt(pos) - 48));
          any = true;
          pos++;
        }
        return any ? acc : null;
      };
      const loB = readUint();
      if (loB === null) throw new RxFail();
      let hiB;
      if (peek() === ",") {
        pos++;
        const v = readUint();
        hiB = v === null ? -1n : v;
      } else hiB = loB;
      const closeOk = extended ? peek() === "}"
        : peek() === "\\" && peek2() === "}";
      if (!closeOk) throw new RxFail();
      pos += extended ? 1 : 2;
      const lo = Number(loB), hi = Number(hiB);
      if (lo > 255 || hi > 255 || (hi >= 0 && hi < lo)) throw new RxFail();
      return ["repeat", node, [lo, hi]];
    };
    const parseAtom = (first) => {
      const c = bump();
      if (c === null) return ["empty"];
      if (c === "(" && extended) {
        const slot = ++ngroups;
        const body = parseAlt();
        if (isGroupClose()) { pos++; return ["group", slot, body]; }
        throw new RxFail();
      }
      if (c === "\\" && !extended) {
        const c2 = bump();
        if (c2 === null) throw new RxFail();
        if (c2 === "(") {
          const slot = ++ngroups;
          const body = parseAlt();
          if (isGroupClose()) { pos += 2; return ["group", slot, body]; }
          throw new RxFail();
        }
        return rxEscapeAtom(c2, () => ngroups);
      }
      if (c === "\\") {
        const c2 = bump();
        if (c2 === null) throw new RxFail();
        return rxEscapeAtom(c2, () => ngroups);
      }
      if (c === ".") return ["any", !newline];
      if (c === "[") return ["class", parseClass()];
      if (c === "^") return (extended || first) ? ["bol"] : ["char", 94];
      if (c === "$") {
        const atEnd = pos >= n || isAltSep() || isGroupClose();
        return (extended || atEnd) ? ["eol"] : ["char", 36];
      }
      if (extended && (c === "*" || c === "+" || c === "?"))
        throw new RxFail();
      return ["char", c.charCodeAt(0)];
    };
    const rxEscapeAtom = (c2, getNg) => {
      if (c2 >= "1" && c2 <= "9") {
        const g = c2.charCodeAt(0) - 48;
        if (g > getNg()) throw new RxFail();
        return ["backref", g];
      }
      switch (c2) {
        case "b": return ["wb", 0];
        case "B": return ["wb", 1];
        case "<": return ["wb", 2];
        case ">": return ["wb", 3];
        case "w": return ["class", rxWordBitmap(false)];
        case "W": return ["class", rxWordBitmap(true)];
        case "s": return ["class", rxSpaceBitmap(false)];
        case "S": return ["class", rxSpaceBitmap(true)];
        default: return ["char", c2.charCodeAt(0)];
      }
    };
    const parseClass = () => {
      const bm = new Uint8Array(32);
      let negate = false;
      if (peek() === "^") { negate = true; pos++; }
      let first = true;
      const setChar = (code) => { bm[code >> 3] |= 1 << (code & 7); };
      for (;;) {
        const c = peek();
        if (c === null) throw new RxFail();
        if (c === "]" && !first) { pos++; break; }
        first = false;
        parseClassItem(setChar);
      }
      if (negate) {
        for (let i = 0; i < 32; i++) bm[i] = 255 - bm[i];
        if (newline) bm[10 >> 3] &= 255 - (1 << (10 & 7));
      }
      return bm;
    };
    const parseClassItem = (setChar) => {
      const c1 = bump();
      if (c1 === null) throw new RxFail();
      if (c1 === "[" && peek() === ":") {
        pos += 2;
        const start = pos;
        let e = -1;
        for (let i = start; ; i++) {
          if (i + 1 >= n) throw new RxFail();
          if (s[i] === ":" && s[i + 1] === "]") { e = i; break; }
        }
        const name = s.slice(start, e);
        pos = e + 2;
        for (let code = 0; code < 256; code++)
          if (rxClassCharPred(name, code)) setChar(code);
      } else if (c1 === "[" && (peek() === "." || peek() === "=")) {
        pos++;
        const x = bump();
        if (x === null) throw new RxFail();
        setChar(x.charCodeAt(0));
        if (bump() === null || bump() === null) throw new RxFail();
      } else if (peek() === "-") {
        pos++;
        const c2 = peek();
        if (c2 === "]") { setChar(c1.charCodeAt(0)); setChar(45); }
        else if (c2 !== null) {
          pos++;
          const lo = c1.charCodeAt(0), hi = c2.charCodeAt(0);
          if (hi < lo) throw new RxFail();
          for (let code = lo; code <= hi; code++) setChar(code);
        } else throw new RxFail();
      } else setChar(c1.charCodeAt(0));
    };
    const ast = parseAlt();
    if (pos < n) throw new RxFail();
    return [ast, ngroups];
  };
  // insts: [op, a, b]
  const rxCompileAst = (ast, ngroups, icase, newline) => {
    const prog = [];
    const emit = (inst) => { prog.push(inst); return prog.length - 1; };
    const gen = (node) => {
      switch (node[0]) {
        case "empty": break;
        case "char": emit(["char", node[1]]); break;
        case "any": emit(["any", node[1]]); break;
        case "class": emit(["class", node[1]]); break;
        case "bol": emit(["bol"]); break;
        case "eol": emit(["eol"]); break;
        case "group":
          emit(["save", node[1] * 2]);
          gen(node[2]);
          emit(["save", node[1] * 2 + 1]);
          break;
        case "concat": gen(node[1]); gen(node[2]); break;
        case "alt": {
          const splitAt = emit(["split", 0, 0]);
          const branchA = prog.length;
          gen(node[1]);
          const jmpAt = emit(["jmp", 0]);
          const branchB = prog.length;
          prog[splitAt] = ["split", branchA, branchB];
          gen(node[2]);
          prog[jmpAt] = ["jmp", prog.length];
          break;
        }
        case "repeat": {
          const body = node[1], lo = node[2][0], hi = node[2][1];
          if (hi < 0) {
            if (lo === 0) {
              const splitAt = emit(["split", 0, 0]);
              const bodyPc = prog.length;
              gen(body);
              emit(["jmp", splitAt]);
              prog[splitAt] = ["split", bodyPc, prog.length];
            } else {
              for (let i = 2; i <= lo; i++) gen(body);
              const bodyPc = prog.length;
              gen(body);
              const splitAt = emit(["split", bodyPc, 0]);
              prog[splitAt] = ["split", bodyPc, prog.length];
            }
          } else {
            for (let i = 1; i <= lo; i++) gen(body);
            const patches = [];
            for (let i = 0; i < hi - lo; i++) {
              const splitAt = emit(["split", 0, 0]);
              patches.push(splitAt);
              prog[splitAt] = ["split", prog.length, 0];
              gen(body);
            }
            const after = prog.length;
            for (const p of patches) prog[p] = ["split", prog[p][1], after];
          }
          break;
        }
        case "backref": emit(["backref", node[1]]); break;
        case "wb": emit(["wb", node[1]]); break;
      }
    };
    emit(["save", 0]);
    gen(ast);
    emit(["save", 1]);
    emit(["match"]);
    return { insts: prog, ngroups, icase, newline };
  };
  const rxCompilePattern = (pat, cflags) => {
    const extended = (cflags & 1) !== 0;
    const icase = (cflags & 2) !== 0;
    const newline = (cflags & 4) !== 0;
    try {
      const [ast, ngroups] = rxParsePattern(pat, extended, newline);
      return rxCompileAst(ast, ngroups, icase, newline);
    } catch (e) {
      if (e instanceof RxFail) return null;
      throw e;
    }
  };
  const rxLower = (code) =>
    (code >= 65 && code <= 90) ? code + 32 : code;
  const rxUpper = (code) =>
    (code >= 97 && code <= 122) ? code - 32 : code;
  const rxCharEq = (icase, a, b) =>
    icase ? rxLower(a) === rxLower(b) : a === b;
  const rxClassMatch = (bm, icase, code) => {
    const test = (ch) => (bm[ch >> 3] & (1 << (ch & 7))) !== 0;
    return test(code)
      || (icase && (test(rxUpper(code)) || test(rxLower(code))));
  };
  const rxIsWord = (code) =>
    (code >= 97 && code <= 122) || (code >= 65 && code <= 90)
    || (code >= 48 && code <= 57) || code === 95;
  // returns caps array or null; mirrors interp rx_exec
  const rxExec = (prog, text, rangeStart, rangeEnd) => {
    const insts = prog.insts, ntext = text.length;
    const ncaps = 2 * (prog.ngroups + 1);
    for (let start = rangeStart; start <= rangeEnd; start++) {
      let caps = new Array(ncaps).fill(-1);
      let steps = 0, pc = 0, sp = start;
      const stack = [];
      let matched = false;
      for (;;) {
        steps++;
        if (steps > 2000000) break;
        const inst = insts[pc];
        let advance = null; // [pc, sp] or null = backtrack
        switch (inst[0]) {
          case "char":
            if (sp < rangeEnd && rxCharEq(prog.icase,
                text.charCodeAt(sp), inst[1])) advance = [pc + 1, sp + 1];
            break;
          case "any":
            if (sp < rangeEnd && (inst[1] || text[sp] !== "\n"))
              advance = [pc + 1, sp + 1];
            break;
          case "class":
            if (sp < rangeEnd && rxClassMatch(inst[1], prog.icase,
                text.charCodeAt(sp))) advance = [pc + 1, sp + 1];
            break;
          case "bol":
            if (sp === rangeStart || (prog.newline && sp > 0
                && sp <= ntext && text[sp - 1] === "\n"))
              advance = [pc + 1, sp];
            break;
          case "eol":
            if (sp === rangeEnd || (prog.newline && sp < rangeEnd
                && text[sp] === "\n")) advance = [pc + 1, sp];
            break;
          case "save":
            caps[inst[1]] = sp;
            advance = [pc + 1, sp];
            break;
          case "split":
            stack.push([inst[2], sp, caps.slice()]);
            if (stack.length > 1000000)
              throw new RangeError("regex choice stack");
            advance = [inst[1], sp];
            break;
          case "jmp": advance = [inst[1], sp]; break;
          case "match": matched = true; break;
          case "backref": {
            const gs = caps[inst[1] * 2], ge = caps[inst[1] * 2 + 1];
            if (gs >= 0 && ge >= 0) {
              const len = ge - gs;
              if (sp + len <= rangeEnd) {
                let ok = true;
                for (let i = 0; i < len; i++)
                  if (!rxCharEq(prog.icase, text.charCodeAt(sp + i),
                      text.charCodeAt(gs + i))) { ok = false; break; }
                if (ok) advance = [pc + 1, sp + len];
              }
            }
            break;
          }
          case "wb": {
            const before = sp - 1 >= 0 && sp - 1 < ntext
              ? rxIsWord(text.charCodeAt(sp - 1)) : false;
            const after = sp >= 0 && sp < ntext
              ? rxIsWord(text.charCodeAt(sp)) : false;
            const ok = inst[1] === 0 ? before !== after
              : inst[1] === 1 ? before === after
              : inst[1] === 2 ? !before && after
              : before && !after;
            if (ok) advance = [pc + 1, sp];
            break;
          }
        }
        if (matched) break;
        if (advance) { pc = advance[0]; sp = advance[1]; continue; }
        const choice = stack.pop();
        if (!choice) break;
        pc = choice[0]; sp = choice[1]; caps = choice[2];
      }
      if (matched) return caps;
    }
    return null;
  };
  const rxCapsToGroups = (caps, ngroups) => {
    const groups = [];
    for (let i = 0; i <= ngroups; i++) {
      const so = caps[i * 2], eo = caps[i * 2 + 1];
      groups.push(so < 0 || eo < 0 ? null : [so, eo]);
    }
    return groups;
  };
  const rxCollectMatches = (prog, text) => {
    const n = text.length, acc = [];
    let pos = 0;
    while (pos <= n) {
      const caps = rxExec(prog, text, pos, n);
      if (!caps) break;
      const groups = rxCapsToGroups(caps, prog.ngroups);
      const [ms, me] = groups[0] ?? [pos, pos];
      acc.push(groups);
      pos = me === ms ? me + 1 : me;
    }
    return acc;
  };
  const rxGroupAt = (md, gi) => {
    if (!md || gi < 0 || gi >= md.groups.length) return null;
    return md.groups[gi];
  };
  Object.assign(env, {
    sa_regex_compile(ptr, len, cflags) {
      try {
        const plen = rxToInt(len);
        if (plen > 0 && BigInt(ptr) === 0n) return 0n;
        let pat = rxRead(ptr, len);
        const zi = pat.indexOf("\0");
        if (zi >= 0) pat = pat.slice(0, zi);
        const prog = rxCompilePattern(pat, rxToInt(cflags));
        if (!prog) return 0n;
        const h = rxNextHandle++;
        rxProgs.set(h, prog);
        return BigInt(h);
      } catch { return 0n; }
    },
    sa_regex_match(rh, ptr, len) {
      const prog = rxProgs.get(rxKey(rh));
      if (!prog) return 0n;
      try {
        const tlen = rxToInt(len);
        if (tlen > 0 && BigInt(ptr) === 0n) return 0n;
        const text = rxRead(ptr, len);
        if (text.includes("\0")) return 0n;
        const caps = rxExec(prog, text, 0, text.length);
        if (!caps) return 0n;
        const h = rxNextHandle++;
        rxMatches.set(h,
          { text, groups: rxCapsToGroups(caps, prog.ngroups) });
        return BigInt(h);
      } catch { return 0n; }
    },
    sa_regex_group_ptr(mh, gi) {
      const md = rxMatches.get(rxKey(mh));
      const g = rxGroupAt(md, rxToInt(gi));
      if (!g) return 0n;
      return hostAlloc(Buffer.from(md.text.slice(g[0], g[1]), "latin1"));
    },
    sa_regex_group_len(mh, gi) {
      const g = rxGroupAt(rxMatches.get(rxKey(mh)), rxToInt(gi));
      return g ? BigInt(g[1] - g[0]) : 0n;
    },
    sa_regex_group_start(mh, gi) {
      const g = rxGroupAt(rxMatches.get(rxKey(mh)), rxToInt(gi));
      return g ? BigInt(g[0]) : 0n;
    },
    sa_regex_group_count(rh) {
      const prog = rxProgs.get(rxKey(rh));
      return prog ? BigInt(prog.ngroups + 1) : 0n;
    },
    sa_regex_free(h) {
      return rxProgs.delete(rxKey(h)) ? 0n : 2n;
    },
    sa_regex_match_free(h) {
      return rxMatches.delete(rxKey(h)) ? 0n : 2n;
    },
    sa_regex_match_all(rh, ptr, len) {
      const prog = rxProgs.get(rxKey(rh));
      if (!prog) return 0n;
      try {
        const tlen = rxToInt(len);
        if (tlen > 0 && BigInt(ptr) === 0n) return 0n;
        const text = rxRead(ptr, len);
        if (text.includes("\0")) return 0n;
        const h = rxNextHandle++;
        rxLists.set(h, { text, matches: rxCollectMatches(prog, text) });
        return BigInt(h);
      } catch { return 0n; }
    },
    sa_regex_match_list_count(lh) {
      const ld = rxLists.get(rxKey(lh));
      return ld ? BigInt(ld.matches.length) : 0n;
    },
    sa_regex_match_list_at(lh, idx) {
      const ld = rxLists.get(rxKey(lh));
      if (!ld) return 0n;
      const i = rxToInt(idx);
      if (i < 0 || i >= ld.matches.length) return 0n;
      const h = rxNextHandle++;
      rxMatches.set(h, { text: ld.text, groups: ld.matches[i] });
      return BigInt(h);
    },
    sa_regex_match_list_free(h) {
      return rxLists.delete(rxKey(h)) ? 0n : 2n;
    },
  });
  // ---- regex replace + split layer (unit 56b) ----
  // rx_expand_replacement / rx_build_replace / rx_build_split
  // ported from interp: $& $` $' $$ $1..$99 (two-digit only
  // when in range, else one-digit, else literal $), split
  // keeps capture groups as pieces (None for unset), empty
  // match at piece start advances without splitting, limit
  // 0 = unlimited, negative limit stops after first piece.
  const rxExpandReplacement = (out, text, groups, replacement) => {
    const total = groups.length - 1;
    const appendGroup = (idx) => {
      if (idx < groups.length && groups[idx])
        out.push(text.slice(groups[idx][0], groups[idx][1]));
    };
    const n = replacement.length;
    let i = 0;
    while (i < n) {
      const c = replacement[i];
      if (c !== "$" || i + 1 >= n) { out.push(c); i++; continue; }
      const next = replacement[i + 1];
      if (next === "$") { out.push("$"); i += 2; }
      else if (next === "&") { appendGroup(0); i += 2; }
      else if (next === "`") {
        if (groups[0]) out.push(text.slice(0, groups[0][0]));
        i += 2;
      } else if (next === "'") {
        if (groups[0]) out.push(text.slice(groups[0][1]));
        i += 2;
      } else if (next >= "1" && next <= "9") {
        const d1 = next.charCodeAt(0) - 48;
        let consumed = 0;
        if (i + 2 < n && replacement[i + 2] >= "0"
            && replacement[i + 2] <= "9") {
          const nn = d1 * 10 + (replacement.charCodeAt(i + 2) - 48);
          if (nn >= 1 && nn <= total) {
            appendGroup(nn);
            consumed = 3;
          }
        }
        if (consumed === 0 && d1 <= total) {
          appendGroup(d1);
          consumed = 2;
        }
        if (consumed === 0) { out.push("$"); i++; }
        else i += consumed;
      } else { out.push("$"); i++; }
    }
  };
  const rxBuildReplace = (prog, text, replacement, global) => {
    const out = [];
    if (!global) {
      const caps = rxExec(prog, text, 0, text.length);
      if (!caps) out.push(text);
      else {
        const groups = rxCapsToGroups(caps, prog.ngroups);
        const [ms, me] = groups[0] ?? [0, 0];
        out.push(text.slice(0, ms));
        rxExpandReplacement(out, text, groups, replacement);
        out.push(text.slice(me));
      }
    } else {
      const matches = rxCollectMatches(prog, text);
      let last = 0;
      for (const groups of matches) {
        const [ms, me] = groups[0] ?? [last, last];
        out.push(text.slice(last, ms));
        rxExpandReplacement(out, text, groups, replacement);
        last = me;
      }
      out.push(text.slice(last));
    }
    return out.join("");
  };
  const rxBuildSplit = (prog, text, limit) => {
    const n = text.length;
    const limitN = limit === 0n ? null : limit; // null = unlimited
    const pieces = [];
    let count = 0n;
    const pushOpt = (o) => { pieces.push(o); count += 1n; };
    const hitLimit = () => limitN !== null && count >= limitN;
    if (n === 0) {
      if (!rxExec(prog, text, 0, 0)) pushOpt([0, 0]);
    } else {
      let p = 0, q = 0, done = false;
      while (!done && q <= n) {
        const caps = rxExec(prog, text, q, n);
        if (!caps) { q = n + 1; break; }
        const groups = rxCapsToGroups(caps, prog.ngroups);
        const [ms, me] = groups[0] ?? [q, q];
        if (me === p) {
          q = me + 1;
        } else {
          pushOpt([p, ms]);
          if (hitLimit()) done = true;
          else {
            for (let gi = 1; gi < groups.length && !done; gi++) {
              pushOpt(groups[gi]);
              if (hitLimit()) done = true;
            }
            if (!done) { p = me; q = me; }
          }
        }
      }
      if (!done) pushOpt([p, n]);
    }
    return pieces;
  };
  const rxReplaceImpl = (global) => (rh, ptr, len, rptr, rlen) => {
    const prog = rxProgs.get(rxKey(rh));
    if (!prog) return 0n;
    try {
      const tlen = rxToInt(len), replLen = rxToInt(rlen);
      if ((tlen > 0 && BigInt(ptr) === 0n)
          || (replLen > 0 && BigInt(rptr) === 0n)) return 0n;
      const text = rxRead(ptr, len);
      const repl = rxRead(rptr, rlen);
      if (text.includes("\0")) return 0n;
      const out = rxBuildReplace(prog, text, repl, global);
      const h = rxNextHandle++;
      rxBuffers.set(h, out);
      return BigInt(h);
    } catch { return 0n; }
  };
  Object.assign(env, {
    sa_regex_replace: rxReplaceImpl(false),
    sa_regex_replace_all: rxReplaceImpl(true),
    sa_regex_buffer_data(bh) {
      const s = rxBuffers.get(rxKey(bh));
      if (s === undefined) return 0n;
      return hostAlloc(Buffer.from(s, "latin1"));
    },
    sa_regex_buffer_len(bh) {
      const s = rxBuffers.get(rxKey(bh));
      return s === undefined ? 0n : BigInt(s.length);
    },
    sa_regex_buffer_free(h) {
      return rxBuffers.delete(rxKey(h)) ? 0n : 2n;
    },
    sa_regex_split(rh, ptr, len, limit) {
      const prog = rxProgs.get(rxKey(rh));
      if (!prog) return 0n;
      try {
        const tlen = rxToInt(len);
        if (tlen > 0 && BigInt(ptr) === 0n) return 0n;
        const text = rxRead(ptr, len);
        if (text.includes("\0")) return 0n;
        const h = rxNextHandle++;
        rxSplits.set(h,
          { text, pieces: rxBuildSplit(prog, text, BigInt(limit)) });
        return BigInt(h);
      } catch { return 0n; }
    },
    sa_regex_split_count(lh) {
      const sd = rxSplits.get(rxKey(lh));
      return sd ? BigInt(sd.pieces.length) : 0n;
    },
    sa_regex_split_ptr(lh, idx) {
      const sd = rxSplits.get(rxKey(lh));
      if (!sd) return 0n;
      const i = rxToInt(idx);
      if (i < 0 || i >= sd.pieces.length) return 0n;
      const piece = sd.pieces[i];
      if (!piece) return 0n;
      return hostAlloc(
        Buffer.from(sd.text.slice(piece[0], piece[1]), "latin1"));
    },
    sa_regex_split_len(lh, idx) {
      const sd = rxSplits.get(rxKey(lh));
      if (!sd) return 0n;
      const i = rxToInt(idx);
      if (i < 0 || i >= sd.pieces.length) return 0n;
      const piece = sd.pieces[i];
      return piece ? BigInt(piece[1] - piece[0]) : 0n;
    },
    sa_regex_split_free(h) {
      return rxSplits.delete(rxKey(h)) ? 0n : 2n;
    },
  });
    // ---- bytes_buffer family (unit 59a; interp sa_bytes_buffer_*) ----
  // Growable byte string behind a handle. Missing handle: append/
  // append_byte/clear/free return 2, len 0, data 0 (null_ptr);
  // data on an empty buffer is also 0. append with len <= 0 appends
  // nothing and returns 0 even for a null ptr (interp bytes_of_ptr);
  // len > 0 with a bad ptr returns 1. append_byte keeps the low
  // 8 bits. Handles are a pure-local counter (interp shares the
  // fs_next counter from 1000000; values may collide numerically
  // across families, as with toml/yaml/regex).
  const bbBufs = new Map();
  let bbNextHandle = 1;
  const bbKey = (h) => Number(BigInt.asIntN(63, BigInt(h)));
  Object.assign(env, {
    sa_bytes_buffer_new() {
      const h = bbNextHandle++;
      bbBufs.set(h, Buffer.alloc(0));
      return BigInt(h);
    },
    sa_bytes_buffer_append(h, ptr, len) {
      const cur = bbBufs.get(bbKey(h));
      if (cur === undefined) return 2n;
      const n = Number(BigInt.asIntN(63, BigInt(len)));
      if (n <= 0) return 0n;
      if (BigInt(ptr) === 0n) return 1n;
      try {
        bbBufs.set(bbKey(h), Buffer.concat([cur, memBytes(ptr, len)]));
        return 0n;
      } catch { return 1n; }
    },
    sa_bytes_buffer_append_byte(h, v) {
      const cur = bbBufs.get(bbKey(h));
      if (cur === undefined) return 2n;
      bbBufs.set(bbKey(h),
        Buffer.concat([cur, Buffer.from([Number(BigInt.asUintN(8, BigInt(v)))])]));
      return 0n;
    },
    sa_bytes_buffer_data(h) {
      const cur = bbBufs.get(bbKey(h));
      if (cur === undefined || cur.length === 0) return 0n;
      return hostAlloc(Buffer.from(cur));
    },
    sa_bytes_buffer_len(h) {
      const cur = bbBufs.get(bbKey(h));
      return cur === undefined ? 0n : BigInt(cur.length);
    },
    sa_bytes_buffer_clear(h) {
      if (!bbBufs.has(bbKey(h))) return 2n;
      bbBufs.set(bbKey(h), Buffer.alloc(0));
      return 0n;
    },
    sa_bytes_buffer_free(h) {
      return bbBufs.delete(bbKey(h)) ? 0n : 2n;
    },
  });
}
function pureChunk7(H, S, env) {
  const { memBytes, memView, memU8, memStr, hostAlloc, storeU32, storeU64, probeAlloc, probeEntry, probeDelete, writeMem } = H;
  const { suI63, suBytes, suSpan } = S;
  // ---- str_utf8 family (unit 61a; interp sa_str_utf8_*) ----
  // Strict scalar decoder mirroring interp utf8_scalar_at (no
  // TextDecoder): leads C2-DF/E0-EF/F0-F4 only, second-byte range
  // checks reject overlongs (E0/F0), surrogates (ED) and
  // >U+10FFFF (F4). len <= 0 reads as empty even for a null ptr
  // (interp bytes_of_ptr); len > 0 with null/bad ptr fails per
  // entry. char_count invalid -> 0 (same as empty); validate
  // 0 ok / 1 bad; char_at/char_range_at out-of-range, negative
  // index or invalid-before-target -> 3 with outs zeroed first;
  // char_at_byte invalid-in-range -> 1, at/past end or negative
  // -> 3; lossy_next at/past end or negative -> 1, invalid ->
  // U+FFFD with interp utf8_lossy_width (expected width capped
  // by continuation bytes present; second-byte range violations
  // still consume the full expected width).
  // unit 98c: asIntN(63) is identity inside [-2^62, 2^62), so
  // Number(v) there is exact-equal (incl. >2^53 rounding, which
  // the old path also applied); measured 47ns/call for asIntN.
  // const suI63 moved to makePureEnv prelude (unit 100b)

  // unit 98c: zero-copy view; all 29 callers are read-only
  // immediate string scans (index/last/starts/ends/trim/utf8/
  // ascii/eq_ignore/mfind/url/parse_float), none mutate or
  // retain. Copying memBytes measured 148ns/call.
  // const suBytes moved to makePureEnv prelude (unit 100b)

  // unit 98d: validated [u8, off, n] span over the cached
  // whole-memory view for the hottest scan families; even a
  // zero-copy Buffer view construction measured ~40ns/call.
  // Validation mirrors suBytes/memView throws: len <= 0 reads
  // empty (null u8), null/bad/OOB ptr with len > 0 throws.
  // const suSpan moved to makePureEnv prelude (unit 100b)

  const suScalar = (s, i) => {
    const n = s.length;
    if (i < 0) throw new Error("negative index");
    if (i >= n) return null;
    const b0 = s[i];
    if (b0 < 0x80) return [b0, 1];
    const width = b0 >= 0xc2 && b0 <= 0xdf ? 2
      : b0 >= 0xe0 && b0 <= 0xef ? 3
      : b0 >= 0xf0 && b0 <= 0xf4 ? 4 : 0;
    if (width === 0 || i + width > n) return null;
    const b1 = s[i + 1];
    if (b1 < 0x80 || b1 > 0xbf) return null;
    if (width === 2) return [((b0 & 0x1f) << 6) | (b1 & 0x3f), 2];
    const b2 = s[i + 2];
    if (b2 < 0x80 || b2 > 0xbf) return null;
    if (width === 3) {
      if ((b0 === 0xe0 && b1 < 0xa0) || (b0 === 0xed && b1 >= 0xa0))
        return null;
      return [((b0 & 0x0f) << 12) | ((b1 & 0x3f) << 6) | (b2 & 0x3f), 3];
    }
    const b3 = s[i + 3];
    if (b3 < 0x80 || b3 > 0xbf) return null;
    if ((b0 === 0xf0 && b1 < 0x90) || (b0 === 0xf4 && b1 >= 0x90))
      return null;
    return [((b0 & 0x07) << 18) | ((b1 & 0x3f) << 12) |
            ((b2 & 0x3f) << 6) | (b3 & 0x3f), 4];
  };
  const suLossyWidth = (s, i) => {
    const b0 = s[i];
    const expected = b0 >= 0xc2 && b0 <= 0xdf ? 2
      : b0 >= 0xe0 && b0 <= 0xef ? 3
      : b0 >= 0xf0 && b0 <= 0xf4 ? 4 : 1;
    let w = 1;
    while (w < expected && i + w < s.length &&
           s[i + w] >= 0x80 && s[i + w] <= 0xbf) w++;
    return w;
  };
  Object.assign(env, {
    sa_str_utf8_char_count(ptr, len) {
      try {
        const s = suBytes(ptr, len);
        let i = 0, acc = 0;
        while (i < s.length) {
          const r = suScalar(s, i);
          if (r === null) return 0n;
          i += r[1]; acc++;
        }
        return BigInt(acc);
      } catch { return 0n; }
    },
    sa_str_utf8_validate(ptr, len) {
      try {
        const s = suBytes(ptr, len);
        let i = 0;
        while (i < s.length) {
          const r = suScalar(s, i);
          if (r === null) return 1n;
          i += r[1];
        }
        return 0n;
      } catch { return 1n; }
    },
    sa_str_utf8_char_at(ptr, len, cidx, out) {
      storeU64(out, 0n);
      try {
        const s = suBytes(ptr, len);
        const want = suI63(cidx);
        let i = 0, cur = 0;
        while (i < s.length) {
          const r = suScalar(s, i);
          if (r === null) return 3n;
          if (cur === want) { storeU64(out, BigInt(r[0])); return 0n; }
          i += r[1]; cur++;
        }
        return 3n;
      } catch { return 3n; }
    },
    sa_str_utf8_char_at_byte(ptr, len, bidx, outCp, outW) {
      storeU64(outCp, 0n);
      storeU64(outW, 0n);
      try {
        const s = suBytes(ptr, len);
        const at = suI63(bidx);
        const r = suScalar(s, at);
        if (r !== null) {
          storeU64(outCp, BigInt(r[0]));
          storeU64(outW, BigInt(r[1]));
          return 0n;
        }
        return at >= s.length ? 3n : 1n;
      } catch { return 3n; }
    },
    sa_str_utf8_lossy_next(ptr, len, bidx, outCp, outW) {
      storeU64(outCp, 0n);
      storeU64(outW, 0n);
      try {
        const s = suBytes(ptr, len);
        const at = suI63(bidx);
        if (at >= s.length) return 1n;
        const r = suScalar(s, at);
        if (r !== null) {
          storeU64(outCp, BigInt(r[0]));
          storeU64(outW, BigInt(r[1]));
        } else {
          storeU64(outCp, 65533n);
          storeU64(outW, BigInt(suLossyWidth(s, at)));
        }
        return 0n;
      } catch { return 1n; }
    },
    sa_str_utf8_char_range_at(ptr, len, cidx, outStart, outW) {
      storeU64(outStart, 0n);
      storeU64(outW, 0n);
      try {
        const s = suBytes(ptr, len);
        const want = suI63(cidx);
        let i = 0, cur = 0;
        while (i < s.length) {
          const r = suScalar(s, i);
          if (r === null) return 3n;
          if (cur === want) {
            storeU64(outStart, BigInt(i));
            storeU64(outW, BigInt(r[1]));
            return 0n;
          }
          i += r[1]; cur++;
        }
        return 3n;
      } catch { return 3n; }
    },
  });
  // ---- string_index family (unit 61b; interp sa_string_index_*) ----
  // Byte search mirroring interp str_index_of_impl (no JS
  // indexOf): start = min(from, hay_len); empty needle returns
  // start (negative from returns itself); needle longer than
  // hay or start past last position -> -1; negative from with
  // a non-empty needle raises in interp (negative index) ->
  // -1. fold is ASCII A-Z only, both sides. index_rel/index_byte
  // return position relative to from and pre-check from > hlen
  // (the length argument, before reading) -> -1; index_byte
  // masks byte to low 8 bits. Bad ptr with len > 0 -> -1;
  // len <= 0 reads empty even for null ptr. stat always 0.
  const siFold = (b) => (b >= 65 && b <= 90 ? b + 32 : b);
  const siIndexOf = (hay, ndl, from, fold) => {
    const hl = hay.length, nl = ndl.length;
    const start = Math.min(from, hl);
    if (nl === 0) return start;
    if (nl > hl || start > hl - nl) return -1;
    if (start < 0) throw new Error("negative index");
    for (let i = start; i <= hl - nl; i++) {
      let ok = true;
      for (let j = 0; j < nl; j++) {
        const a = hay[i + j], b = ndl[j];
        if ((fold ? siFold(a) : a) !== (fold ? siFold(b) : b)) {
          ok = false; break;
        }
      }
      if (ok) return i;
    }
    return -1;
  };
  Object.assign(env, {
    sa_string_index_stat() { return 0n; },
    sa_string_index_of(hptr, hlen, nptr, nlen, from) {
      try {
        return BigInt(siIndexOf(suBytes(hptr, hlen),
                                suBytes(nptr, nlen), suI63(from), false));
      } catch { return -1n; }
    },
    sa_string_index_of_fold(hptr, hlen, nptr, nlen, from) {
      try {
        return BigInt(siIndexOf(suBytes(hptr, hlen),
                                suBytes(nptr, nlen), suI63(from), true));
      } catch { return -1n; }
    },
    sa_string_index_rel(hptr, hlen, nptr, nlen, from, fold) {
      const f = suI63(from);
      if (f > suI63(hlen)) return -1n;
      try {
        const r = siIndexOf(suBytes(hptr, hlen), suBytes(nptr, nlen),
                            f, BigInt(fold) !== 0n);
        return BigInt(r < 0 ? -1 : r - f);
      } catch { return -1n; }
    },
    sa_string_index_byte(hptr, hlen, from, byte) {
      const f = suI63(from);
      if (f > suI63(hlen)) return -1n;
      try {
        const hay = suBytes(hptr, hlen);
        const b = Number(BigInt.asUintN(8, BigInt(byte)));
        if (f < 0) throw new Error("negative index");
        for (let i = f; i < hay.length; i++)
          if (hay[i] === b) return BigInt(i - f);
        return -1n;
      } catch { return -1n; }
    },
  });
  // ---- str_trim family (unit 70a; interp sa_str_trim_*) ----
  // ASCII whitespace is exactly space \t \n \r \v \f (interp
  // is_ascii_ws; NBSP and other high bytes are not trimmed).
  // start_index counts leading ws bytes; end_len is the length
  // after dropping trailing ws (not a count). len <= 0 reads
  // empty -> 0 both; bad/null ptr with len > 0 -> 0 both
  // (interp catch-all), indistinguishable from empty/all-ws
  // start and empty end.
  const stWs = (b) => b === 32 || (b >= 9 && b <= 13);
  Object.assign(env, {
    sa_str_trim_ascii_start_index(ptr, len) {
      try {
        const s = suBytes(ptr, len);
        let i = 0;
        while (i < s.length && stWs(s[i])) i++;
        return BigInt(i);
      } catch { return 0n; }
    },
    sa_str_trim_ascii_end_len(ptr, len) {
      try {
        const s = suBytes(ptr, len);
        let e = s.length;
        while (e > 0 && stWs(s[e - 1])) e--;
        return BigInt(e);
      } catch { return 0n; }
    },
  });
  // ---- str_is_ascii (unit 76c; interp sa_str_is_ascii) ----
  // All bytes <= 0x7F -> 1 else 0; len <= 0 empty -> 1 even
  // for null ptr; null/bad ptr len > 0 -> 0 (interp
  // catch-all).
  Object.assign(env, {
    sa_str_is_ascii(ptr, len) {
      try {
        const [u, off, n] = suSpan(ptr, len);
        for (let i = 0; i < n; i++)
          if (u[off + i] > 0x7F) return 0n;
        return 1n;
      } catch { return 0n; }
    },
  });
  // ---- parse_float + str_eq_ignore_ascii_case (unit 76d) ----
  // parse_float mirrors interp float_of_string (String.trim
  // s): trim space \\t\\n\\v\\f\\r, strip all underscores
  // (OCaml parser skips them anywhere: "_1", "i_nf",
  // "0_x1" all parse), optional sign, case-insensitive
  // inf/infinity/nan, hex float 0x hex [.hex] [p sign
  // digits] (p optional), or decimal digits [.digits] /
  // .digits with optional e exponent. Any failure -> 0.0
  // (interp catch-all, incl. null ptr len > 0, len <= 0).
  // Decimal conversion via Number (correctly rounded both
  // sides); hex via exact BigInt mantissa rounded
  // half-even to f64 incl. subnormal/overflow-to-inf.
  const pfDv = new DataView(new ArrayBuffer(8));
  const pfHexToF64 = (neg, mant, exp2) => {
    if (mant === 0n) return neg ? -0 : 0;
    const bitlen = mant.toString(2).length;
    let t = Math.max(-1074, exp2, exp2 + bitlen - 53);
    const shift = t - exp2;
    let q;
    if (shift === 0) q = mant;
    else {
      const s = BigInt(shift);
      q = mant >> s;
      const rem = mant - (q << s);
      const half = 1n << (s - 1n);
      if (rem > half || (rem === half && (q & 1n) === 1n)) q += 1n;
    }
    if (q >= (1n << 53n)) { q >>= 1n; t += 1; }
    if (q === 0n) return neg ? -0 : 0;
    const v = Number(q) * Math.pow(2, t);
    return neg ? -v : v;
  };
  const parseFloatText = (raw) => {
    let a = 0, b = raw.length;
    const ws = (c) => c === 32 || (c >= 9 && c <= 13);
    while (a < b && ws(raw[a])) a++;
    while (b > a && ws(raw[b - 1])) b--;
    let s = "";
    for (let i = a; i < b; i++)
      if (raw[i] !== 95) s += String.fromCharCode(raw[i]);
    let i = 0, neg = false;
    if (s[i] === "+" || s[i] === "-") { neg = s[i] === "-"; i++; }
    const rest = s.slice(i).toLowerCase();
    if (rest === "inf" || rest === "infinity")
      return neg ? -Infinity : Infinity;
    if (rest === "nan") {
      pfDv.setBigUint64(0, neg ? 0xFFF8000000000000n
                               : 0x7FF8000000000000n);
      return pfDv.getFloat64(0);
    }
    if (rest.startsWith("0x")) {
      let j = i + 2, intDigits = "", fracDigits = "";
      while (j < s.length && /[0-9a-fA-F]/.test(s[j]))
        intDigits += s[j++];
      if (s[j] === ".") {
        j++;
        while (j < s.length && /[0-9a-fA-F]/.test(s[j]))
          fracDigits += s[j++];
      }
      if (intDigits.length + fracDigits.length === 0) return 0;
      let p = 0;
      if (s[j] === "p" || s[j] === "P") {
        j++;
        let pneg = false;
        if (s[j] === "+" || s[j] === "-") { pneg = s[j] === "-"; j++; }
        let pd = "";
        while (j < s.length && s[j] >= "0" && s[j] <= "9") pd += s[j++];
        if (pd.length === 0) return 0;
        p = Math.min(parseInt(pd, 10), 100000);
        if (pneg) p = -p;
      }
      if (j !== s.length) return 0;
      const mant = BigInt("0x" + intDigits + fracDigits);
      return pfHexToF64(neg, mant, p - 4 * fracDigits.length);
    }
    if (!/^(?:\d+(?:\.\d*)?|\.\d+)(?:[eE][+-]?\d+)?$/.test(s.slice(i)))
      return 0;
    return Number(s);
  };
  Object.assign(env, {
    sa_parse_float(ptr, len) {
      try { return parseFloatText(suBytes(ptr, len)); }
      catch { return 0; }
    },
    // eq_ignore_ascii_case: fold A-Z only; lengths (after
    // len<=0 reads empty) must match; null/bad ptr with
    // len > 0 on either side -> 0 (interp catch-all).
    sa_str_eq_ignore_ascii_case(aptr, alen, bptr, blen) {
      try {
        const [u, ao, an] = suSpan(aptr, alen);
        const [, bo, bn] = suSpan(bptr, blen);
        if (an !== bn) return 0n;
        for (let i = 0; i < an; i++) {
          let x = u[ao + i], y = u[bo + i];
          if (x >= 65 && x <= 90) x += 32;
          if (y >= 65 && y <= 90) y += 32;
          if (x !== y) return 0n;
        }
        return 1n;
      } catch { return 0n; }
    },
  });
  // ---- string_last family (unit 70b; interp sa_string_last_*) ----
  // last_index_of mirrors str_last_index_of_impl: start =
  // min(from, hay_len); empty needle returns start (negative
  // from returns itself); needle longer than hay -> -1; scan
  // down from min(start, hay_len - needle_len), so negative
  // from with a non-empty needle -> -1. last_byte's from is an
  // end-exclusive bound (min(from, hay_len)), scanning down
  // from bound-1; byte masked to low 8 bits. Bad/null ptr with
  // len > 0 -> -1; len <= 0 reads empty. Byte compare only,
  // no JS lastIndexOf.
  Object.assign(env, {
    sa_string_last_index_of(hptr, hlen, nptr, nlen, from) {
      try {
        const hay = suBytes(hptr, hlen);
        const ndl = suBytes(nptr, nlen);
        const hl = hay.length, nl = ndl.length;
        const start = Math.min(suI63(from), hl);
        if (nl === 0) return BigInt(start);
        if (nl > hl) return -1n;
        for (let i = Math.min(start, hl - nl); i >= 0; i--) {
          let ok = true;
          for (let j = 0; j < nl; j++)
            if (hay[i + j] !== ndl[j]) { ok = false; break; }
          if (ok) return BigInt(i);
        }
        return -1n;
      } catch { return -1n; }
    },
    sa_string_last_byte(hptr, hlen, from, byte) {
      try {
        const hay = suBytes(hptr, hlen);
        const b = Number(BigInt.asUintN(8, BigInt(byte)));
        const endpos = Math.min(suI63(from), hay.length);
        for (let i = endpos - 1; i >= 0; i--)
          if (hay[i] === b) return BigInt(i);
        return -1n;
      } catch { return -1n; }
    },
  });
  // ---- string starts/ends/code_point (unit 81; interp
  // sa_string_starts_with / ends_with / code_point_at) ----
  // Byte compare only. Empty needle -> 1 (even empty hay);
  // needle longer than hay -> 0; len <= 0 reads empty even
  // for null ptr; null/bad ptr len > 0 -> 0 (interp
  // catch-all). code_point_at returns the raw byte at idx
  // (interp Char.code, not a decoded code point); idx out
  // of range or bad ptr -> -1.
  Object.assign(env, {
    sa_string_starts_with(hptr, hlen, nptr, nlen) {
      try {
        const [u, ho, hn] = suSpan(hptr, hlen);
        const [, no, nn] = suSpan(nptr, nlen);
        if (nn > hn) return 0n;
        for (let i = 0; i < nn; i++)
          if (u[ho + i] !== u[no + i]) return 0n;
        return 1n;
      } catch { return 0n; }
    },
    sa_string_ends_with(hptr, hlen, nptr, nlen) {
      try {
        const [u, ho, hn] = suSpan(hptr, hlen);
        const [, no, nn] = suSpan(nptr, nlen);
        if (nn > hn) return 0n;
        const off = ho + hn - nn;
        for (let i = 0; i < nn; i++)
          if (u[off + i] !== u[no + i]) return 0n;
        return 1n;
      } catch { return 0n; }
    },
    sa_string_code_point_at(ptr, len, idx) {
      try {
        const s = suBytes(ptr, len);
        const i = suI63(idx);
        if (i < 0 || i >= s.length) return -1n;
        return BigInt(s[i]);
      } catch { return -1n; }
    },
  });
}
function pureChunk8(H, S, env) {
  const { memBytes, memView, memU8, memStr, hostAlloc, storeU32, storeU64, probeAlloc, probeEntry, probeDelete, writeMem } = H;
  const { suI63 } = S;
  // ---- ecdsa_p256 family (unit 62a; interp sa_ecdsa_p256_*) ----
  // Deterministic RFC 6979 HMAC-SHA256 signing exactly as interp
  // (no low-s normalization), raw r||s signatures, raw x||y public
  // keys. EC math on BigInt (node crypto signing is randomized,
  // so it cannot byte-mirror). Verify: off-curve / coordinate >= p
  // public key -> 1 (interp None); r/s zero or >= n -> valid=0,
  // status 0; e = digest int minus n once when >= n. SPKI parse
  // mirrors interp der_read/der_top/der_children (single-byte
  // tags, definite lengths up to two long-form bytes, trailing
  // children ignored) and p256_point_xy (uncompressed 65 and
  // compressed 33 forms). Null-arg / negative-len checks and the
  // out-u32 zeroing order mirror interp; bad out ptr in verify
  // throws through (interp mem_store uncaught, crash mirror).
  const P256_P = BigInt("0xffffffff00000001000000000000000000000000ffffffffffffffffffffffff");
  const P256_N = BigInt("0xffffffff00000000ffffffffffffffffbce6faada7179e84f3b9cac2fc632551");
  const P256_B = BigInt("0x5ac635d8aa3a93e7b3ebbd55769886bc651d06b0cc53b0f63bce3c3e27d2604b");
  const P256_G = [BigInt("0x6b17d1f2e12c4247f8bce6e563a440f277037d812deb33a0f4a13945d898c296"),
                  BigInt("0x4fe342e2fe1a7f9b8ee7eb4a7c0f9e162bce33576b315ececbb6406837bf51f5")];
  const p256Mod = (a, m) => ((a % m) + m) % m;
  const p256Pow = (a, e, m) => {
    let r = 1n, x = p256Mod(a, m);
    while (e > 0n) {
      if (e & 1n) r = (r * x) % m;
      x = (x * x) % m; e >>= 1n;
    }
    return r;
  };
  const p256Inv = (a, m) => p256Pow(a, m - 2n, m);
  const p256Add = (p1, p2) => {
    if (p1 === null) return p2;
    if (p2 === null) return p1;
    const [x1, y1] = p1, [x2, y2] = p2;
    let lam;
    if (x1 === x2) {
      if (p256Mod(y1 + y2, P256_P) === 0n) return null;
      lam = p256Mod((3n * x1 * x1 - 3n) * p256Inv(2n * y1, P256_P), P256_P);
    } else {
      lam = p256Mod((y2 - y1) * p256Inv(x2 - x1, P256_P), P256_P);
    }
    const x3 = p256Mod(lam * lam - x1 - x2, P256_P);
    return [x3, p256Mod(lam * (x1 - x3) - y1, P256_P)];
  };
  const p256Mul = (k, pt) => {
    let r = null, a = pt;
    while (k > 0n) {
      if (k & 1n) r = p256Add(r, a);
      a = p256Add(a, a); k >>= 1n;
    }
    return r;
  };
  const p256Int = (buf, off) =>
    BigInt("0x" + buf.subarray(off, off + 32).toString("hex"));
  const p256Be = (v) =>
    Buffer.from(v.toString(16).padStart(64, "0"), "hex");
  const p256Rhs = (x) =>
    p256Mod(x * x * x - 3n * x + P256_B, P256_P);
  const p256EOf = (digest) => {
    const e0 = p256Int(digest, 0);
    return e0 >= P256_N ? e0 - P256_N : e0;
  };
  // null = interp None (bad public key); else boolean valid.
  const p256Verify = (pk, digest, sig) => {
    const qx = p256Int(pk, 0), qy = p256Int(pk, 32);
    if (qx >= P256_P || qy >= P256_P ||
        p256Mod(qy * qy, P256_P) !== p256Rhs(qx)) return null;
    const r = p256Int(sig, 0), s = p256Int(sig, 32);
    if (r === 0n || r >= P256_N || s === 0n || s >= P256_N)
      return false;
    const e = p256EOf(digest);
    const w = p256Inv(s, P256_N);
    const pt = p256Add(p256Mul((e * w) % P256_N, P256_G),
                       p256Mul((r * w) % P256_N, [qx, qy]));
    if (pt === null) return false;
    const v = pt[0] >= P256_N ? pt[0] - P256_N : pt[0];
    return v === r;
  };
  const sha256 = (buf) => createHash("sha256").update(buf).digest();
  const hmac256 = (key, data) => {
    const k = key.length > 64 ? sha256(key) : key;
    const ipad = Buffer.alloc(64, 0x36), opad = Buffer.alloc(64, 0x5c);
    for (let i = 0; i < k.length; i++) {
      ipad[i] ^= k[i]; opad[i] ^= k[i];
    }
    return sha256(Buffer.concat([opad, sha256(Buffer.concat([ipad, data]))]));
  };
  const derRead = (bytes, pos) => {
    const n = bytes.length;
    if (pos + 2 > n) return null;
    const tag = bytes[pos], lb = bytes[pos + 1];
    let hdr = pos + 2, len = -1;
    if ((lb & 0x80) === 0) len = lb;
    else {
      const cnt = lb & 0x7f;
      if (cnt !== 0 && cnt <= 2 && hdr + cnt <= n) {
        let v = 0;
        for (let i = 0; i < cnt; i++) v = (v << 8) | bytes[hdr + i];
        hdr += cnt; len = v;
      }
    }
    if (len < 0 || hdr + len > n) return null;
    return { tag, content: bytes.subarray(hdr, hdr + len),
             start: pos, next: hdr + len };
  };
  const derChildren = (e) => {
    if (e.tag !== 0x30) return null;
    const acc = [];
    let pos = 0;
    while (pos < e.content.length) {
      const c = derRead(e.content, pos);
      if (c === null) return null;
      acc.push(c); pos = c.next;
    }
    return acc;
  };
  const p256PointXy = (point) => {
    if (point.length === 65 && point[0] === 4) {
      const x = p256Int(point, 1), y = p256Int(point, 33);
      if (x >= P256_P || y >= P256_P) return null;
      if (p256Mod(y * y, P256_P) !== p256Rhs(x)) return null;
      return Buffer.from(point.subarray(1, 65));
    }
    if (point.length === 33 && (point[0] === 2 || point[0] === 3)) {
      const x = p256Int(point, 1);
      if (x >= P256_P) return null;
      const alpha = p256Rhs(x);
      const y = p256Pow(alpha, (P256_P + 1n) / 4n, P256_P);
      if (p256Mod(y * y, P256_P) !== alpha) return null;
      const wantOdd = point[0] & 1;
      if (Number(y & 1n) === wantOdd)
        return Buffer.concat([point.subarray(1, 33), p256Be(y)]);
      if (y === 0n) return null;
      return Buffer.concat([point.subarray(1, 33),
                            p256Be(p256Mod(-y, P256_P))]);
    }
    return null;
  };
  const ecVerifyEntry = (pkPtr, digest, sigPtr, out) => {
    storeU32(out, 0);
    try {
      const pk = memBytes(pkPtr, 64n);
      const sig = memBytes(sigPtr, 64n);
      const valid = p256Verify(pk, digest, sig);
      if (valid === null) return 1n;
      if (valid) storeU32(out, 1);
      return 0n;
    } catch { return 1n; }
  };
  Object.assign(env, {
    sa_ecdsa_p256_verify(pk, msg, mlen, sig, out) {
      if (BigInt(out) === 0n) return 1n;
      storeU32(out, 0);
      const n = suI63(mlen);
      if (BigInt(pk) === 0n || BigInt(sig) === 0n || n < 0 ||
          (n > 0 && BigInt(msg) === 0n)) return 1n;
      try {
        const digest = sha256(n === 0 ? Buffer.alloc(0)
                                       : memBytes(msg, BigInt(n)));
        return ecVerifyEntry(pk, digest, sig, out);
      } catch { return 1n; }
    },
    sa_ecdsa_p256_verify_prehashed(pk, digestPtr, sig, out) {
      if (BigInt(out) === 0n) return 1n;
      storeU32(out, 0);
      if (BigInt(pk) === 0n || BigInt(digestPtr) === 0n ||
          BigInt(sig) === 0n) return 1n;
      try {
        return ecVerifyEntry(pk, memBytes(digestPtr, 32n), sig, out);
      } catch { return 1n; }
    },
    sa_ecdsa_p256_sign(privPtr, msg, mlen, outSig) {
      const n = suI63(mlen);
      if (BigInt(privPtr) === 0n || BigInt(outSig) === 0n || n < 0 ||
          (n > 0 && BigInt(msg) === 0n)) return 1n;
      try {
        const privBytes = memBytes(privPtr, 32n);
        const digest = sha256(n === 0 ? Buffer.alloc(0)
                                       : memBytes(msg, BigInt(n)));
        const priv = p256Int(privBytes, 0);
        if (priv === 0n || priv >= P256_N) return 1n;
        const e = p256EOf(digest);
        const h1 = p256Be(e);
        let v = Buffer.alloc(32, 1), k = Buffer.alloc(32, 0);
        k = hmac256(k, Buffer.concat([v, Buffer.from([0]), privBytes, h1]));
        v = hmac256(k, v);
        k = hmac256(k, Buffer.concat([v, Buffer.from([1]), privBytes, h1]));
        v = hmac256(k, v);
        for (;;) {
          v = hmac256(k, v);
          const nonce = p256Int(v, 0);
          let sig = null;
          if (nonce !== 0n && nonce < P256_N) {
            const pt = p256Mul(nonce, P256_G);
            if (pt !== null) {
              const r = pt[0] >= P256_N ? pt[0] - P256_N : pt[0];
              if (r !== 0n) {
                const s = (p256Inv(nonce, P256_N) *
                           p256Mod(e + r * priv, P256_N)) % P256_N;
                if (s !== 0n)
                  sig = Buffer.concat([p256Be(r), p256Be(s)]);
              }
            }
          }
          if (sig !== null) { writeMem(outSig, sig); return 0n; }
          k = hmac256(k, Buffer.concat([v, Buffer.from([0])]));
          v = hmac256(k, v);
        }
      } catch { return 1n; }
    },
    sa_ecdsa_p256_public_key_from_spki(derPtr, dlen, out) {
      if (BigInt(out) === 0n) return 1n;
      const n = suI63(dlen);
      if (n < 0 || (n > 0 && BigInt(derPtr) === 0n)) return 1n;
      try {
        const der = n === 0 ? Buffer.alloc(0)
                            : memBytes(derPtr, BigInt(n));
        const outer = derRead(der, 0);
        if (outer === null || outer.tag !== 0x30 ||
            outer.next !== der.length) return 1n;
        const kids = derChildren(outer);
        if (kids === null || kids.length < 2) return 1n;
        const algKids = derChildren(kids[0]);
        if (algKids === null || algKids.length < 2) return 1n;
        const oidEq = (e, hex) => e.tag === 0x06 &&
          e.content.equals(Buffer.from(hex, "hex"));
        if (!oidEq(algKids[0], "2a8648ce3d0201") ||
            !oidEq(algKids[1], "2a8648ce3d030107")) return 1n;
        const bits = kids[1];
        if (bits.tag !== 0x03 || bits.content.length === 0 ||
            bits.content[0] !== 0) return 1n;
        const xy = p256PointXy(bits.content.subarray(1));
        if (xy === null) return 1n;
        writeMem(out, xy);
        return 0n;
      } catch { return 1n; }
    },
  });
  
  Object.assign(S, { derRead, derChildren, sha256 });
}
function pureChunk9(H, S, env) {
  const { memBytes, memView, memU8, memStr, hostAlloc, storeU32, storeU64, probeAlloc, probeEntry, probeDelete, writeMem } = H;
  const { suI63 } = S;
  // ---- aes_gcm family (unit 65a; interp sa_aes_gcm_*) ----
  // (key,klen,nonce,aad,alen,data,dlen,out,cap,out_len); nonce
  // always 12 bytes, tag 16 appended (encrypt) / trailing
  // (decrypt). Check order mirrors interp: null/negative args
  // -> 1 (klen<0 not pre-checked; falls to the klen 16/32 test
  // after out_len store), decrypt dlen<16 -> 1 before out_len
  // store, out_len stored then cap -> 9, out null -> 1, klen
  // not 16/32 -> 1, tag mismatch -> 4 with out untouched.
  // Standard AES-GCM via node crypto (byte-equal to interp).
  const aesGcm = (encrypt) =>
    (key, klen, nonce, aad, alen, data, dlen, out, cap, outLen) => {
      const kl = suI63(klen), al = suI63(alen), dl = suI63(dlen);
      if ((kl > 0 && BigInt(key) === 0n) || BigInt(nonce) === 0n ||
          al < 0 || (al > 0 && BigInt(aad) === 0n) ||
          dl < 0 || (dl > 0 && BigInt(data) === 0n) ||
          BigInt(outLen) === 0n) return 1n;
      if (!encrypt && dl < 16) return 1n;
      const outN = encrypt ? dl + 16 : dl - 16;
      storeU64(outLen, BigInt(outN)); // bad ptr throws (crash mirror)
      if (outN > suI63(cap)) return 9n;
      if (BigInt(out) === 0n) return 1n;
      if (kl !== 16 && kl !== 32) return 1n;
      let keyB, nonceB, aadB, dataB;
      try {
        keyB = memBytes(key, BigInt(kl));
        nonceB = memBytes(nonce, 12n);
        aadB = al === 0 ? Buffer.alloc(0) : memBytes(aad, BigInt(al));
        dataB = dl === 0 ? Buffer.alloc(0) : memBytes(data, BigInt(dl));
      } catch { return 1n; }
      try {
        if (encrypt) {
          const c = createCipheriv(`aes-${kl * 8}-gcm`, keyB, nonceB,
                                   { authTagLength: 16 });
          c.setAAD(aadB);
          const ct = Buffer.concat([c.update(dataB), c.final()]);
          writeMem(out, Buffer.concat([ct, c.getAuthTag()]));
        } else {
          const d = createDecipheriv(`aes-${kl * 8}-gcm`, keyB, nonceB,
                                     { authTagLength: 16 });
          d.setAAD(aadB);
          d.setAuthTag(dataB.subarray(dl - 16));
          let pt;
          try {
            pt = Buffer.concat([d.update(dataB.subarray(0, dl - 16)),
                                d.final()]);
          } catch { return 4n; }
          writeMem(out, pt);
        }
        return 0n;
      } catch { return 1n; }
    };
  Object.assign(env, {
    sa_aes_gcm_encrypt: aesGcm(true),
    sa_aes_gcm_decrypt: aesGcm(false),
  });
  
}
function pureChunk10(H, S, env) {
  const { memBytes, memView, memU8, memStr, hostAlloc, storeU32, storeU64, probeAlloc, probeEntry, probeDelete, writeMem } = H;
  const { suI63, derRead, derChildren } = S;
  // ---- ecdsa_signature family (unit 65c; interp
  // sa_ecdsa_signature_*) ----
  // DER <-> raw r||s (32+32). der_to_raw mirrors interp
  // der_top/der_children/ecdsa_der_int: exact SEQ of exactly
  // two INTEGERs, negative (high bit) rejected, non-minimal
  // leading zero rejected, magnitude >32 rejected, zero
  // INTEGER (single 0x00) -> 32 zero bytes. raw_to_der:
  // zero component -> 1, minimal INTEGERs with 0x00 sign pad;
  // out via x509_write_out order (out_len store, cap -> 9,
  // out null -> 1), all inside the try (bad ptr -> 1).
  const ecdsaDerInt = (e) => {
    if (e.tag !== 0x02 || e.content.length === 0) return null;
    const b = e.content;
    if (b[0] & 0x80) return null;
    let start = 0;
    while (start < b.length - 1 && b[start] === 0 &&
           (b[start + 1] & 0x80) === 0) start++;
    if (start > 0 ||
        (b.length > 1 && b[0] === 0 && (b[1] & 0x80) === 0))
      return null;
    const mag = b[0] === 0 ? b.subarray(1) : b;
    if (mag.length > 32) return null;
    return Buffer.concat([Buffer.alloc(32 - mag.length), mag]);
  };
  Object.assign(env, {
    sa_ecdsa_signature_der_to_raw(derPtr, dlen, out) {
      if (BigInt(out) === 0n) return 1n;
      const n = suI63(dlen);
      if (n < 0 || (n > 0 && BigInt(derPtr) === 0n)) return 1n;
      try {
        const der = n === 0 ? Buffer.alloc(0)
                            : memBytes(derPtr, BigInt(n));
        const outer = derRead(der, 0);
        if (outer === null || outer.tag !== 0x30 ||
            outer.next !== der.length) return 1n;
        const kids = derChildren(outer);
        if (kids === null || kids.length !== 2) return 1n;
        const rb = ecdsaDerInt(kids[0]), sb = ecdsaDerInt(kids[1]);
        if (rb === null || sb === null) return 1n;
        writeMem(out, Buffer.concat([rb, sb]));
        return 0n;
      } catch { return 1n; }
    },
    sa_ecdsa_signature_raw_to_der(rawPtr, out, cap, outLen) {
      if (BigInt(rawPtr) === 0n) return 1n;
      try {
        const raw = memBytes(rawPtr, 64n);
        const comp = (off) => {
          let start = 0;
          while (start < 31 && raw[off + start] === 0) start++;
          const mag = raw.subarray(off + start, off + 32);
          if (mag.length === 1 && mag[0] === 0) return null;
          const body = (mag[0] & 0x80)
            ? Buffer.concat([Buffer.from([0]), mag]) : mag;
          return Buffer.concat(
            [Buffer.from([0x02, body.length]), body]);
        };
        const r = comp(0), s2 = comp(32);
        if (r === null || s2 === null) return 1n;
        const body = Buffer.concat([r, s2]);
        const der = Buffer.concat(
          [Buffer.from([0x30, body.length]), body]);
        if (BigInt(outLen) === 0n) return 1n;
        storeU64(outLen, BigInt(der.length));
        if (der.length > suI63(cap)) return 9n;
        if (BigInt(out) === 0n) return 1n;
        writeMem(out, der);
        return 0n;
      } catch { return 1n; }
    },
  });
  
  // ---- ed25519_public family (unit 65d; interp
  // sa_ed25519_public_*) ----
  // public_key: seed(32) -> pk(32), RFC 8032 clamp + scalar
  // mult; node derives via PKCS8 wrap + SPKI export (byte-
  // equal). public_key_from_spki mirrors interp der reader:
  // SEQ(alg SEQ(OID 1.3.101.112, ...), BIT STRING 33B 00||pk),
  // trailing children ignored. Null/negative -> 1.
  Object.assign(env, {
    sa_ed25519_public_key(seedPtr, out) {
      if (BigInt(seedPtr) === 0n || BigInt(out) === 0n) return 1n;
      try {
        const seed = memBytes(seedPtr, 32n);
        const der = Buffer.concat([
          Buffer.from("302e020100300506032b657004220420", "hex"), seed]);
        const spki = createPublicKey(createPrivateKey(
          { key: der, format: "der", type: "pkcs8" }))
          .export({ format: "der", type: "spki" });
        writeMem(out, spki.subarray(spki.length - 32));
        return 0n;
      } catch { return 1n; }
    },
    sa_ed25519_public_key_from_spki(derPtr, dlen, out) {
      if (BigInt(out) === 0n) return 1n;
      const n = suI63(dlen);
      if (n < 0 || (n > 0 && BigInt(derPtr) === 0n)) return 1n;
      try {
        const der = n === 0 ? Buffer.alloc(0)
                            : memBytes(derPtr, BigInt(n));
        const outer = derRead(der, 0);
        if (outer === null || outer.tag !== 0x30 ||
            outer.next !== der.length) return 1n;
        const kids = derChildren(outer);
        if (kids === null || kids.length < 2) return 1n;
        const algKids = derChildren(kids[0]);
        if (algKids === null || algKids.length < 1) return 1n;
        const oid = algKids[0];
        if (oid.tag !== 0x06 ||
            !oid.content.equals(Buffer.from("2b6570", "hex")))
          return 1n;
        const bits = kids[1];
        if (bits.tag !== 0x03 || bits.content.length !== 33 ||
            bits.content[0] !== 0) return 1n;
        writeMem(out, bits.content.subarray(1, 33));
        return 0n;
      } catch { return 1n; }
    },
  });
  // ---- ed25519 sign/verify (unit 82a; interp
  // sa_ed25519_sign/verify) ----
  // sign: node RFC 8032 deterministic, byte-equal to interp
  // ed_sign. verify: BigInt whole replica of interp
  // ed_verify (cofactorless equation, decode None -> status
  // 1, S >= L -> valid 0 status 0); node/OpenSSL would
  // diverge on small-order / non-canonical encodings.
  const ED_P = (1n << 255n) - 19n;
  const ED_D = BigInt("0x52036cee2b6ffe738cc740797779e89800700a4d4141d8ab75eb4dca135978a3");
  const ED_I = BigInt("0x2b8324804fc1df0b2b4d00993dfbd7a72f431806ad2fe478c4ee1b274a0ea0b0");
  const ED_L = BigInt("0x1000000000000000000000000000000014def9dea2f79cd65812631a5cf5d3ed");
  const edM = (x) => { const r = x % ED_P; return r < 0n ? r + ED_P : r; };
  const edPow = (a, e) => {
    let r = 1n, b = edM(a);
    while (e > 0n) { if (e & 1n) r = edM(r * b); b = edM(b * b); e >>= 1n; }
    return r;
  };
  const edLe = (buf, off, n) => {
    let v = 0n;
    for (let i = n - 1; i >= 0; i--) v = (v << 8n) | BigInt(buf[off + i]);
    return v;
  };
  const ED_BX = BigInt("0x216936d3cd6e53fec0a4e231fdd6dc5c692cc7609525a7b2c9562d608f25d51a");
  const ED_BY = BigInt("0x6666666666666666666666666666666666666666666666666666666666666658");
  const ED_BASE = [ED_BX, ED_BY, 1n, edM(ED_BX * ED_BY)];
  const edDecode = (buf) => {
    const sign = buf[31] >> 7;
    const yb = Buffer.from(buf.subarray(0, 32));
    yb[31] &= 0x7f;
    const y = edLe(yb, 0, 32);
    if (y >= ED_P) return null;
    const y2 = edM(y * y);
    const xx = edM(edM(y2 - 1n) * edPow(edM(ED_D * y2 + 1n), ED_P - 2n));
    let x = edPow(xx, (ED_P + 3n) / 8n);
    if (edM(x * x) !== xx) {
      x = edM(x * ED_I);
      if (edM(x * x) !== xx) return null;
    }
    if (x === 0n && sign === 1) return null;
    if (Number(x & 1n) !== sign) x = edM(-x);
    return [x, y, 1n, edM(x * y)];
  };
  const edAdd = (p, q) => {
    const a = edM(edM(p[1] - p[0]) * edM(q[1] - q[0]));
    const b = edM(edM(p[1] + p[0]) * edM(q[1] + q[0]));
    const c = edM(edM(2n * ED_D) * edM(p[3] * q[3]));
    const d = edM(edM(2n * p[2]) * q[2]);
    const e = edM(b - a), f = edM(d - c), g = edM(d + c), h = edM(b + a);
    return [edM(e * f), edM(g * h), edM(f * g), edM(e * h)];
  };
  const edMul = (scalar, pt) => {
    let r = [0n, 1n, 1n, 0n];
    for (let i = 255; i >= 0; i--) {
      r = edAdd(r, r);
      if ((scalar >> BigInt(i)) & 1n) r = edAdd(r, pt);
    }
    return r;
  };
  const edEncode = (pt) => {
    const zinv = edPow(pt[2], ED_P - 2n);
    const xa = edM(pt[0] * zinv), ya = edM(pt[1] * zinv);
    const b = Buffer.alloc(32);
    let v = ya;
    for (let i = 0; i < 32; i++) { b[i] = Number(v & 0xffn); v >>= 8n; }
    if (xa & 1n) b[31] |= 0x80;
    return b;
  };
  const edVerify = (pk, msg, sig) => {
    const aPt = edDecode(pk), rPt = edDecode(sig.subarray(0, 32));
    if (aPt === null || rPt === null) return null;
    const s = edLe(sig, 32, 32);
    if (s >= ED_L) return false;
    const hash = createHash("sha512")
      .update(sig.subarray(0, 32)).update(pk).update(msg).digest();
    const k = edLe(hash, 0, 64) % ED_L;
    return edEncode(edMul(s, ED_BASE))
      .equals(edEncode(edAdd(rPt, edMul(k, aPt))));
  };
  Object.assign(env, {
    sa_ed25519_sign(seed, msg, mlen, out) {
      const ml = suI63(mlen);
      if (BigInt(seed) === 0n || BigInt(out) === 0n || ml < 0 ||
          (ml > 0 && BigInt(msg) === 0n)) return 1n;
      try {
        const seedB = memBytes(seed, 32n);
        const msgB = ml === 0 ? Buffer.alloc(0) : memBytes(msg, BigInt(ml));
        const der = Buffer.concat([
          Buffer.from("302e020100300506032b657004220420", "hex"), seedB]);
        const key = createPrivateKey(
          { key: der, format: "der", type: "pkcs8" });
        writeMem(out, cryptoSign(null, msgB, key));
        return 0n;
      } catch { return 1n; }
    },
    sa_ed25519_verify(pk, msg, mlen, sig, outValid) {
      if (BigInt(outValid) === 0n) return 1n;
      storeU32(outValid, 0);
      const ml = suI63(mlen);
      if (BigInt(pk) === 0n || BigInt(sig) === 0n || ml < 0 ||
          (ml > 0 && BigInt(msg) === 0n)) return 1n;
      try {
        const pkB = memBytes(pk, 32n);
        const msgB = ml === 0 ? Buffer.alloc(0) : memBytes(msg, BigInt(ml));
        const sigB = memBytes(sig, 64n);
        const v = edVerify(pkB, msgB, sigB);
        if (v === null) return 1n;
        if (v) storeU32(outValid, 1);
        return 0n;
      } catch { return 1n; }
    },
  });
  // ---- ed25519 seed_from_pkcs8 + crypto_random_bytes
  // (unit 82b) ----
  // seed_from_pkcs8 mirrors interp der reader: SEQ(version,
  // alg SEQ(OID 1.3.101.112, ...), OCTET STRING wrapping
  // OCTET STRING 32B seed), trailing children ignored,
  // version unchecked. random_bytes: len 0 -> 0 even for
  // null out, null out -> 1, failure (incl. negative len)
  // -> 6; interp reads /dev/urandom, host node CSPRNG.
  Object.assign(env, {
    sa_ed25519_seed_from_pkcs8(derPtr, dlen, out) {
      if (BigInt(out) === 0n) return 1n;
      const n = suI63(dlen);
      if (n < 0 || (n > 0 && BigInt(derPtr) === 0n)) return 1n;
      try {
        const der = n === 0 ? Buffer.alloc(0)
                            : memBytes(derPtr, BigInt(n));
        const outer = derRead(der, 0);
        if (outer === null || outer.tag !== 0x30 ||
            outer.next !== der.length) return 1n;
        const kids = derChildren(outer);
        if (kids === null || kids.length < 3) return 1n;
        const algKids = derChildren(kids[1]);
        if (algKids === null || algKids.length < 1) return 1n;
        const oid = algKids[0];
        if (oid.tag !== 0x06 ||
            !oid.content.equals(Buffer.from("2b6570", "hex")))
          return 1n;
        const oct = kids[2];
        if (oct.tag !== 0x04) return 1n;
        const inner = derRead(oct.content, 0);
        if (inner === null || inner.tag !== 0x04 ||
            inner.next !== oct.content.length ||
            inner.content.length !== 32) return 1n;
        writeMem(out, inner.content);
        return 0n;
      } catch { return 1n; }
    },
    sa_crypto_random_bytes(out, len) {
      const n = suI63(len);
      if (n === 0) return 0n;
      if (BigInt(out) === 0n) return 1n;
      try {
        writeMem(out, randomBytes(n));
        return 0n;
      } catch { return 6n; }
    },
  });
  // ---- crypto_timing_safe_equal (unit 82d) ----
  // out null -> 1; out u32 zeroed first (bad ptr throws,
  // crash mirror); len <= 0 reads empty; equal iff raw
  // lens equal and bytes equal (both-negative lens with
  // empty reads count equal, interp shape); read failure
  // -> 1 with out left 0.
  Object.assign(env, {
    sa_crypto_timing_safe_equal(a, alen, b, blen, out) {
      if (BigInt(out) === 0n) return 1n;
      storeU32(out, 0);
      const al = suI63(alen), bl = suI63(blen);
      try {
        if ((al > 0 && BigInt(a) === 0n) ||
            (bl > 0 && BigInt(b) === 0n)) return 1n;
        const ab = al <= 0 ? Buffer.alloc(0) : memBytes(a, BigInt(al));
        const bb = bl <= 0 ? Buffer.alloc(0) : memBytes(b, BigInt(bl));
        if (al === bl && ab.equals(bb)) storeU32(out, 1);
        return 0n;
      } catch { return 1n; }
    },
  });
}
function pureChunk11(H, S, env) {
  const { memBytes, memView, memU8, memStr, hostAlloc, storeU32, storeU64, probeAlloc, probeEntry, probeDelete, writeMem } = H;
  const { suI63 } = S;
  // ---- bcrypt hash/verify (unit 86a; interp Bcrypt
  // EksBlowfish port, lib/bcrypt.ml) ----
  // hash(pw,pwlen,cost,out,cap,out_len): out_len null
  // -> 1, out_len u64 zeroed first (bad ptr throws,
  // crash mirror); cost u32-masked, pw null/pwlen<=0
  // -> 1, cost outside 4..31 -> 1; random 16B salt
  // (interp /dev/urandom, host node CSPRNG; failure
  // -> 6); 60-char $2b$ text, out_len=60 stored before
  // cap<60 -> 9 and out null -> 1. verify(pw,pwlen,
  // hash,hashlen,out): out null -> 1, out u32 zeroed
  // first; pw/hash null -> 1 (lens unchecked, len<=0
  // reads empty); stored hash not 60 chars or no "$2"
  // prefix -> 1; unprocessable 60-char hash (unknown
  // minor, cost outside 4..31, non-alphabet salt)
  // -> 0 match 0; $2x$ sign-extension emulated,
  // $2a$/$2b$/$2y$ identical; pw NUL-truncated with
  // terminator in key material. Bad pw/hash ptr
  // throws (interp bytes_of_ptr uncaught, crash
  // mirror).
  const BCRYPT_PI = new Uint32Array([
    0x243f6a88,0x85a308d3,0x13198a2e,0x03707344,0xa4093822,0x299f31d0,0x082efa98,0xec4e6c89,
    0x452821e6,0x38d01377,0xbe5466cf,0x34e90c6c,0xc0ac29b7,0xc97c50dd,0x3f84d5b5,0xb5470917,
    0x9216d5d9,0x8979fb1b,0xd1310ba6,0x98dfb5ac,0x2ffd72db,0xd01adfb7,0xb8e1afed,0x6a267e96,
    0xba7c9045,0xf12c7f99,0x24a19947,0xb3916cf7,0x0801f2e2,0x858efc16,0x636920d8,0x71574e69,
    0xa458fea3,0xf4933d7e,0x0d95748f,0x728eb658,0x718bcd58,0x82154aee,0x7b54a41d,0xc25a59b5,
    0x9c30d539,0x2af26013,0xc5d1b023,0x286085f0,0xca417918,0xb8db38ef,0x8e79dcb0,0x603a180e,
    0x6c9e0e8b,0xb01e8a3e,0xd71577c1,0xbd314b27,0x78af2fda,0x55605c60,0xe65525f3,0xaa55ab94,
    0x57489862,0x63e81440,0x55ca396a,0x2aab10b6,0xb4cc5c34,0x1141e8ce,0xa15486af,0x7c72e993,
    0xb3ee1411,0x636fbc2a,0x2ba9c55d,0x741831f6,0xce5c3e16,0x9b87931e,0xafd6ba33,0x6c24cf5c,
    0x7a325381,0x28958677,0x3b8f4898,0x6b4bb9af,0xc4bfe81b,0x66282193,0x61d809cc,0xfb21a991,
    0x487cac60,0x5dec8032,0xef845d5d,0xe98575b1,0xdc262302,0xeb651b88,0x23893e81,0xd396acc5,
    0x0f6d6ff3,0x83f44239,0x2e0b4482,0xa4842004,0x69c8f04a,0x9e1f9b5e,0x21c66842,0xf6e96c9a,
    0x670c9c61,0xabd388f0,0x6a51a0d2,0xd8542f68,0x960fa728,0xab5133a3,0x6eef0b6c,0x137a3be4,
    0xba3bf050,0x7efb2a98,0xa1f1651d,0x39af0176,0x66ca593e,0x82430e88,0x8cee8619,0x456f9fb4,
    0x7d84a5c3,0x3b8b5ebe,0xe06f75d8,0x85c12073,0x401a449f,0x56c16aa6,0x4ed3aa62,0x363f7706,
    0x1bfedf72,0x429b023d,0x37d0d724,0xd00a1248,0xdb0fead3,0x49f1c09b,0x075372c9,0x80991b7b,
    0x25d479d8,0xf6e8def7,0xe3fe501a,0xb6794c3b,0x976ce0bd,0x04c006ba,0xc1a94fb6,0x409f60c4,
    0x5e5c9ec2,0x196a2463,0x68fb6faf,0x3e6c53b5,0x1339b2eb,0x3b52ec6f,0x6dfc511f,0x9b30952c,
    0xcc814544,0xaf5ebd09,0xbee3d004,0xde334afd,0x660f2807,0x192e4bb3,0xc0cba857,0x45c8740f,
    0xd20b5f39,0xb9d3fbdb,0x5579c0bd,0x1a60320a,0xd6a100c6,0x402c7279,0x679f25fe,0xfb1fa3cc,
    0x8ea5e9f8,0xdb3222f8,0x3c7516df,0xfd616b15,0x2f501ec8,0xad0552ab,0x323db5fa,0xfd238760,
    0x53317b48,0x3e00df82,0x9e5c57bb,0xca6f8ca0,0x1a87562e,0xdf1769db,0xd542a8f6,0x287effc3,
    0xac6732c6,0x8c4f5573,0x695b27b0,0xbbca58c8,0xe1ffa35d,0xb8f011a0,0x10fa3d98,0xfd2183b8,
    0x4afcb56c,0x2dd1d35b,0x9a53e479,0xb6f84565,0xd28e49bc,0x4bfb9790,0xe1ddf2da,0xa4cb7e33,
    0x62fb1341,0xcee4c6e8,0xef20cada,0x36774c01,0xd07e9efe,0x2bf11fb4,0x95dbda4d,0xae909198,
    0xeaad8e71,0x6b93d5a0,0xd08ed1d0,0xafc725e0,0x8e3c5b2f,0x8e7594b7,0x8ff6e2fb,0xf2122b64,
    0x8888b812,0x900df01c,0x4fad5ea0,0x688fc31c,0xd1cff191,0xb3a8c1ad,0x2f2f2218,0xbe0e1777,
    0xea752dfe,0x8b021fa1,0xe5a0cc0f,0xb56f74e8,0x18acf3d6,0xce89e299,0xb4a84fe0,0xfd13e0b7,
    0x7cc43b81,0xd2ada8d9,0x165fa266,0x80957705,0x93cc7314,0x211a1477,0xe6ad2065,0x77b5fa86,
    0xc75442f5,0xfb9d35cf,0xebcdaf0c,0x7b3e89a0,0xd6411bd3,0xae1e7e49,0x00250e2d,0x2071b35e,
    0x226800bb,0x57b8e0af,0x2464369b,0xf009b91e,0x5563911d,0x59dfa6aa,0x78c14389,0xd95a537f,
    0x207d5ba2,0x02e5b9c5,0x83260376,0x6295cfa9,0x11c81968,0x4e734a41,0xb3472dca,0x7b14a94a,
    0x1b510052,0x9a532915,0xd60f573f,0xbc9bc6e4,0x2b60a476,0x81e67400,0x08ba6fb5,0x571be91f,
    0xf296ec6b,0x2a0dd915,0xb6636521,0xe7b9f9b6,0xff34052e,0xc5855664,0x53b02d5d,0xa99f8fa1,
    0x08ba4799,0x6e85076a,0x4b7a70e9,0xb5b32944,0xdb75092e,0xc4192623,0xad6ea6b0,0x49a7df7d,
    0x9cee60b8,0x8fedb266,0xecaa8c71,0x699a17ff,0x5664526c,0xc2b19ee1,0x193602a5,0x75094c29,
    0xa0591340,0xe4183a3e,0x3f54989a,0x5b429d65,0x6b8fe4d6,0x99f73fd6,0xa1d29c07,0xefe830f5,
    0x4d2d38e6,0xf0255dc1,0x4cdd2086,0x8470eb26,0x6382e9c6,0x021ecc5e,0x09686b3f,0x3ebaefc9,
    0x3c971814,0x6b6a70a1,0x687f3584,0x52a0e286,0xb79c5305,0xaa500737,0x3e07841c,0x7fdeae5c,
    0x8e7d44ec,0x5716f2b8,0xb03ada37,0xf0500c0d,0xf01c1f04,0x0200b3ff,0xae0cf51a,0x3cb574b2,
    0x25837a58,0xdc0921bd,0xd19113f9,0x7ca92ff6,0x94324773,0x22f54701,0x3ae5e581,0x37c2dadc,
    0xc8b57634,0x9af3dda7,0xa9446146,0x0fd0030e,0xecc8c73e,0xa4751e41,0xe238cd99,0x3bea0e2f,
    0x3280bba1,0x183eb331,0x4e548b38,0x4f6db908,0x6f420d03,0xf60a04bf,0x2cb81290,0x24977c79,
    0x5679b072,0xbcaf89af,0xde9a771f,0xd9930810,0xb38bae12,0xdccf3f2e,0x5512721f,0x2e6b7124,
    0x501adde6,0x9f84cd87,0x7a584718,0x7408da17,0xbc9f9abc,0xe94b7d8c,0xec7aec3a,0xdb851dfa,
    0x63094366,0xc464c3d2,0xef1c1847,0x3215d908,0xdd433b37,0x24c2ba16,0x12a14d43,0x2a65c451,
    0x50940002,0x133ae4dd,0x71dff89e,0x10314e55,0x81ac77d6,0x5f11199b,0x043556f1,0xd7a3c76b,
    0x3c11183b,0x5924a509,0xf28fe6ed,0x97f1fbfa,0x9ebabf2c,0x1e153c6e,0x86e34570,0xeae96fb1,
    0x860e5e0a,0x5a3e2ab3,0x771fe71c,0x4e3d06fa,0x2965dcb9,0x99e71d0f,0x803e89d6,0x5266c825,
    0x2e4cc978,0x9c10b36a,0xc6150eba,0x94e2ea78,0xa5fc3c53,0x1e0a2df4,0xf2f74ea7,0x361d2b3d,
    0x1939260f,0x19c27960,0x5223a708,0xf71312b6,0xebadfe6e,0xeac31f66,0xe3bc4595,0xa67bc883,
    0xb17f37d1,0x018cff28,0xc332ddef,0xbe6c5aa5,0x65582185,0x68ab9802,0xeecea50f,0xdb2f953b,
    0x2aef7dad,0x5b6e2f84,0x1521b628,0x29076170,0xecdd4775,0x619f1510,0x13cca830,0xeb61bd96,
    0x0334fe1e,0xaa0363cf,0xb5735c90,0x4c70a239,0xd59e9e0b,0xcbaade14,0xeecc86bc,0x60622ca7,
    0x9cab5cab,0xb2f3846e,0x648b1eaf,0x19bdf0ca,0xa02369b9,0x655abb50,0x40685a32,0x3c2ab4b3,
    0x319ee9d5,0xc021b8f7,0x9b540b19,0x875fa099,0x95f7997e,0x623d7da8,0xf837889a,0x97e32d77,
    0x11ed935f,0x16681281,0x0e358829,0xc7e61fd6,0x96dedfa1,0x7858ba99,0x57f584a5,0x1b227263,
    0x9b83c3ff,0x1ac24696,0xcdb30aeb,0x532e3054,0x8fd948e4,0x6dbc3128,0x58ebf2ef,0x34c6ffea,
    0xfe28ed61,0xee7c3c73,0x5d4a14d9,0xe864b7e3,0x42105d14,0x203e13e0,0x45eee2b6,0xa3aaabea,
    0xdb6c4f15,0xfacb4fd0,0xc742f442,0xef6abbb5,0x654f3b1d,0x41cd2105,0xd81e799e,0x86854dc7,
    0xe44b476a,0x3d816250,0xcf62a1f2,0x5b8d2646,0xfc8883a0,0xc1c7b6a3,0x7f1524c3,0x69cb7492,
    0x47848a0b,0x5692b285,0x095bbf00,0xad19489d,0x1462b174,0x23820e00,0x58428d2a,0x0c55f5ea,
    0x1dadf43e,0x233f7061,0x3372f092,0x8d937e41,0xd65fecf1,0x6c223bdb,0x7cde3759,0xcbee7460,
    0x4085f2a7,0xce77326e,0xa6078084,0x19f8509e,0xe8efd855,0x61d99735,0xa969a7aa,0xc50c06c2,
    0x5a04abfc,0x800bcadc,0x9e447a2e,0xc3453484,0xfdd56705,0x0e1e9ec9,0xdb73dbd3,0x105588cd,
    0x675fda79,0xe3674340,0xc5c43465,0x713e38d8,0x3d28f89e,0xf16dff20,0x153e21e7,0x8fb03d4a,
    0xe6e39f2b,0xdb83adf7,0xe93d5a68,0x948140f7,0xf64c261c,0x94692934,0x411520f7,0x7602d4f7,
    0xbcf46b2e,0xd4a20068,0xd4082471,0x3320f46a,0x43b7d4b7,0x500061af,0x1e39f62e,0x97244546,
    0x14214f74,0xbf8b8840,0x4d95fc1d,0x96b591af,0x70f4ddd3,0x66a02f45,0xbfbc09ec,0x03bd9785,
    0x7fac6dd0,0x31cb8504,0x96eb27b3,0x55fd3941,0xda2547e6,0xabca0a9a,0x28507825,0x530429f4,
    0x0a2c86da,0xe9b66dfb,0x68dc1462,0xd7486900,0x680ec0a4,0x27a18dee,0x4f3ffea2,0xe887ad8c,
    0xb58ce006,0x7af4d6b6,0xaace1e7c,0xd3375fec,0xce78a399,0x406b2a42,0x20fe9e35,0xd9f385b9,
    0xee39d7ab,0x3b124e8b,0x1dc9faf7,0x4b6d1856,0x26a36631,0xeae397b2,0x3a6efa74,0xdd5b4332,
    0x6841e7f7,0xca7820fb,0xfb0af54e,0xd8feb397,0x454056ac,0xba489527,0x55533a3a,0x20838d87,
    0xfe6ba9b7,0xd096954b,0x55a867bc,0xa1159a58,0xcca92963,0x99e1db33,0xa62a4a56,0x3f3125f9,
    0x5ef47e1c,0x9029317c,0xfdf8e802,0x04272f70,0x80bb155c,0x05282ce3,0x95c11548,0xe4c66d22,
    0x48c1133f,0xc70f86dc,0x07f9c9ee,0x41041f0f,0x404779a4,0x5d886e17,0x325f51eb,0xd59bc0d1,
    0xf2bcc18f,0x41113564,0x257b7834,0x602a9c60,0xdff8e8a3,0x1f636c1b,0x0e12b4c2,0x02e1329e,
    0xaf664fd1,0xcad18115,0x6b2395e0,0x333e92e1,0x3b240b62,0xeebeb922,0x85b2a20e,0xe6ba0d99,
    0xde720c8c,0x2da2f728,0xd0127845,0x95b794fd,0x647d0862,0xe7ccf5f0,0x5449a36f,0x877d48fa,
    0xc39dfd27,0xf33e8d1e,0x0a476341,0x992eff74,0x3a6f6eab,0xf4f8fd37,0xa812dc60,0xa1ebddf8,
    0x991be14c,0xdb6e6b0d,0xc67b5510,0x6d672c37,0x2765d43b,0xdcd0e804,0xf1290dc7,0xcc00ffa3,
    0xb5390f92,0x690fed0b,0x667b9ffb,0xcedb7d9c,0xa091cf0b,0xd9155ea3,0xbb132f88,0x515bad24,
    0x7b9479bf,0x763bd6eb,0x37392eb3,0xcc115979,0x8026e297,0xf42e312d,0x6842ada7,0xc66a2b3b,
    0x12754ccc,0x782ef11c,0x6a124237,0xb79251e7,0x06a1bbe6,0x4bfb6350,0x1a6b1018,0x11caedfa,
    0x3d25bdd8,0xe2e1c3c9,0x44421659,0x0a121386,0xd90cec6e,0xd5abea2a,0x64af674e,0xda86a85f,
    0xbebfe988,0x64e4c3fe,0x9dbc8057,0xf0f7c086,0x60787bf8,0x6003604d,0xd1fd8346,0xf6381fb0,
    0x7745ae04,0xd736fccc,0x83426b33,0xf01eab71,0xb0804187,0x3c005e5f,0x77a057be,0xbde8ae24,
    0x55464299,0xbf582e61,0x4e58f48f,0xf2ddfda2,0xf474ef38,0x8789bdc2,0x5366f9c3,0xc8b38e74,
    0xb475f255,0x46fcd9b9,0x7aeb2661,0x8b1ddf84,0x846a0e79,0x915f95e2,0x466e598e,0x20b45770,
    0x8cd55591,0xc902de4c,0xb90bace1,0xbb8205d0,0x11a86248,0x7574a99e,0xb77f19b6,0xe0a9dc09,
    0x662d09a1,0xc4324633,0xe85a1f02,0x09f0be8c,0x4a99a025,0x1d6efe10,0x1ab93d1d,0x0ba5a4df,
    0xa186f20f,0x2868f169,0xdcb7da83,0x573906fe,0xa1e2ce9b,0x4fcd7f52,0x50115e01,0xa70683fa,
    0xa002b5c4,0x0de6d027,0x9af88c27,0x773f8641,0xc3604c06,0x61a806b5,0xf0177a28,0xc0f586e0,
    0x006058aa,0x30dc7d62,0x11e69ed7,0x2338ea63,0x53c2dd94,0xc2c21634,0xbbcbee56,0x90bcb6de,
    0xebfc7da1,0xce591d76,0x6f05e409,0x4b7c0188,0x39720a3d,0x7c927c24,0x86e3725f,0x724d9db9,
    0x1ac15bb4,0xd39eb8fc,0xed545578,0x08fca5b5,0xd83d7cd3,0x4dad0fc4,0x1e50ef5e,0xb161e6f8,
    0xa28514d9,0x6c51133c,0x6fd5c7e7,0x56e14ec4,0x362abfce,0xddc6c837,0xd79a3234,0x92638212,
    0x670efa8e,0x406000e0,0x3a39ce37,0xd3faf5cf,0xabc27737,0x5ac52d1b,0x5cb0679e,0x4fa33742,
    0xd3822740,0x99bc9bbe,0xd5118e9d,0xbf0f7315,0xd62d1c7e,0xc700c47b,0xb78c1b6b,0x21a19045,
    0xb26eb1be,0x6a366eb4,0x5748ab2f,0xbc946e79,0xc6a376d2,0x6549c2c8,0x530ff8ee,0x468dde7d,
    0xd5730a1d,0x4cd04dc6,0x2939bbdb,0xa9ba4650,0xac9526e8,0xbe5ee304,0xa1fad5f0,0x6a2d519a,
    0x63ef8ce2,0x9a86ee22,0xc089c2b8,0x43242ef6,0xa51e03aa,0x9cf2d0a4,0x83c061ba,0x9be96a4d,
    0x8fe51550,0xba645bd6,0x2826a2f9,0xa73a3ae1,0x4ba99586,0xef5562e9,0xc72fefd3,0xf752f7da,
    0x3f046f69,0x77fa0a59,0x80e4a915,0x87b08601,0x9b09e6ad,0x3b3ee593,0xe990fd5a,0x9e34d797,
    0x2cf0b7d9,0x022b8b51,0x96d5ac3a,0x017da67d,0xd1cf3ed6,0x7c7d2d28,0x1f9f25cf,0xadf2b89b,
    0x5ad6b472,0x5a88f54c,0xe029ac71,0xe019a5e6,0x47b0acfd,0xed93fa9b,0xe8d3c48d,0x283b57cc,
    0xf8d56629,0x79132e28,0x785f0191,0xed756055,0xf7960e44,0xe3d35e8c,0x15056dd4,0x88f46dba,
    0x03a16125,0x0564f0bd,0xc3eb9e15,0x3c9057a2,0x97271aec,0xa93a072a,0x1b3f6d9b,0x1e6321f5,
    0xf59c66fb,0x26dcf319,0x7533d928,0xb155fdf5,0x03563482,0x8aba3cbb,0x28517711,0xc20ad9f8,
    0xabcc5167,0xccad925f,0x4de81751,0x3830dc8e,0x379d5862,0x9320f991,0xea7a90c2,0xfb3e7bce,
    0x5121ce64,0x774fbe32,0xa8b6e37e,0xc3293d46,0x48de5369,0x6413e680,0xa2ae0810,0xdd6db224,
    0x69852dfd,0x09072166,0xb39a460a,0x6445c0dd,0x586cdecf,0x1c20c8ae,0x5bbef7dd,0x1b588d40,
    0xccd2017f,0x6bb4e3bb,0xdda26a7e,0x3a59ff45,0x3e350a44,0xbcb4cdd5,0x72eacea8,0xfa6484bb,
    0x8d6612ae,0xbf3c6f47,0xd29be463,0x542f5d9e,0xaec2771b,0xf64e6370,0x740e0d8d,0xe75b1357,
    0xf8721671,0xaf537d5d,0x4040cb08,0x4eb4e2cc,0x34d2466a,0x0115af84,0xe1b00428,0x95983a1d,
    0x06b89fb4,0xce6ea048,0x6f3f3b82,0x3520ab82,0x011a1d4b,0x277227f8,0x611560b1,0xe7933fdc,
    0xbb3a792b,0x344525bd,0xa08839e1,0x51ce794b,0x2f32c9b7,0xa01fbac9,0xe01cc87e,0xbcc7d1f6,
    0xcf0111c3,0xa1e8aac7,0x1a908749,0xd44fbd9a,0xd0dadecb,0xd50ada38,0x0339c32a,0xc6913667,
    0x8df9317c,0xe0b12b4f,0xf79e59b7,0x43f5bb3a,0xf2d519ff,0x27d9459c,0xbf97222c,0x15e6fc2a,
    0x0f91fc71,0x9b941525,0xfae59361,0xceb69ceb,0xc2a86459,0x12baa8d1,0xb6c1075e,0xe3056a0c,
    0x10d25065,0xcb03a442,0xe0ec6e0e,0x1698db3b,0x4c98a0be,0x3278e964,0x9f1f9532,0xe0d392df,
    0xd3a0342b,0x8971f21e,0x1b0a7441,0x4ba3348c,0xc5be7120,0xc37632d8,0xdf359f8d,0x9b992f2e,
    0xe60b6f47,0x0fe3f11d,0xe54cda54,0x1edad891,0xce6279cf,0xcd3e7e6f,0x1618b166,0xfd2c1d05,
    0x848fd2c5,0xf6fb2299,0xf523f357,0xa6327623,0x93a83531,0x56cccd02,0xacf08162,0x5a75ebb5,
    0x6e163697,0x88d273cc,0xde966292,0x81b949d0,0x4c50901b,0x71c65614,0xe6c6c7bd,0x327a140a,
    0x45e1d006,0xc3f27b9a,0xc9aa53fd,0x62a80f00,0xbb25bfe2,0x35bdd2f6,0x71126905,0xb2040222,
    0xb6cbcf7c,0xcd769c2b,0x53113ec0,0x1640e3d3,0x38abbd60,0x2547adf0,0xba38209c,0xf746ce76,
    0x77afa1c5,0x20756060,0x85cbfe4e,0x8ae88dd8,0x7aaaf9b0,0x4cf9aa7e,0x1948c25c,0x02fb8a8c,
    0x01c36ae4,0xd6ebe1f9,0x90d4f869,0xa65cdea0,0x3f09252d,0xc208e69f,0xb74e6132,0xce77e25b,
    0x578fdfe3,0x3ac372e6]);
  const bcryptCiphertext = (pw, salt, cost, signExtend) => {
    const nul = pw.indexOf(0);
    const key = Buffer.concat(
      [nul < 0 ? pw : pw.subarray(0, nul), Buffer.from([0])]);
    const P = BCRYPT_PI.slice(0, 18);
    const S = BCRYPT_PI.slice(18, 1042);
    const f = (x) =>
      ((((S[x >>> 24] + S[256 + ((x >>> 16) & 0xff)]) >>> 0) ^
        S[512 + ((x >>> 8) & 0xff)]) +
       S[768 + (x & 0xff)]) >>> 0;
    const encrypt = (blk) => {
      let l = blk[0], r = blk[1];
      for (let i = 0; i < 16; i++) {
        l = (l ^ P[i]) >>> 0;
        r = (r ^ f(l)) >>> 0;
        const t = l; l = r; r = t;
      }
      const t = l; l = r; r = t;
      r = (r ^ P[16]) >>> 0;
      l = (l ^ P[17]) >>> 0;
      blk[0] = l; blk[1] = r;
    };
    const streamWord = (data, pos, signExt) => {
      let w = 0;
      for (let i = 0; i < 4; i++) {
        let b = data[pos.v];
        pos.v = (pos.v + 1) % data.length;
        if (signExt && b >= 0x80) b = 0xffffff00 | b;
        w = ((w << 8) | b) >>> 0;
      }
      return w;
    };
    const expandSalt = (k, s, signExt) => {
      const kpos = { v: 0 };
      for (let i = 0; i < 18; i++)
        P[i] = (P[i] ^ streamWord(k, kpos, signExt)) >>> 0;
      const spos = { v: 0 };
      const blk = [0, 0];
      const step = (arr, i) => {
        blk[0] = (blk[0] ^ streamWord(s, spos, false)) >>> 0;
        blk[1] = (blk[1] ^ streamWord(s, spos, false)) >>> 0;
        encrypt(blk);
        arr[i] = blk[0]; arr[i + 1] = blk[1];
      };
      for (let i = 0; i < 9; i++) step(P, 2 * i);
      for (let i = 0; i < 512; i++) step(S, 2 * i);
    };
    const expandZero = (k, signExt) => {
      const kpos = { v: 0 };
      for (let i = 0; i < 18; i++)
        P[i] = (P[i] ^ streamWord(k, kpos, signExt)) >>> 0;
      const blk = [0, 0];
      const step = (arr, i) => {
        encrypt(blk);
        arr[i] = blk[0]; arr[i + 1] = blk[1];
      };
      for (let i = 0; i < 9; i++) step(P, 2 * i);
      for (let i = 0; i < 512; i++) step(S, 2 * i);
    };
    expandSalt(key, salt, signExtend);
    for (let i = 0; i < 2 ** cost; i++) {
      expandZero(key, signExtend);
      expandZero(salt, false);
    }
    const magic = Buffer.from("OrpheanBeholderScryDoubt", "latin1");
    const cdata = new Uint32Array(6);
    for (let i = 0; i < 6; i++)
      cdata[i] = magic.readUInt32BE(4 * i);
    for (let n = 0; n < 64; n++)
      for (let i = 0; i < 3; i++) {
        const blk = [cdata[2 * i], cdata[2 * i + 1]];
        encrypt(blk);
        cdata[2 * i] = blk[0]; cdata[2 * i + 1] = blk[1];
      }
    const out = Buffer.alloc(24);
    for (let i = 0; i < 6; i++) out.writeUInt32BE(cdata[i], 4 * i);
    return out.subarray(0, 23);
  };
  const BCRYPT_B64 =
    "./ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789";
  const bcryptEncode64 = (data, len) => {
    let s = "";
    let i = 0;
    while (i < len) {
      let c1 = data[i++];
      s += BCRYPT_B64[c1 >> 2];
      c1 = (c1 & 0x03) << 4;
      if (i >= len) { s += BCRYPT_B64[c1]; break; }
      let c2 = data[i++];
      s += BCRYPT_B64[c1 | (c2 >> 4)];
      c1 = (c2 & 0x0f) << 2;
      if (i >= len) { s += BCRYPT_B64[c1]; break; }
      c2 = data[i++];
      s += BCRYPT_B64[c1 | (c2 >> 6)];
      s += BCRYPT_B64[c2 & 0x3f];
    }
    return s;
  };
  const bcryptDecode64 = (text, len) => {
    const out = [];
    let i = 0;
    const value = (c) => BCRYPT_B64.indexOf(c);
    while (out.length < len) {
      const c1 = value(text[i]), c2 = value(text[i + 1]);
      if (c1 < 0 || c2 < 0) return null;
      i += 2;
      out.push(((c1 << 2) | (c2 >> 4)) & 0xff);
      if (out.length < len) {
        const c3 = value(text[i]);
        if (c3 < 0) return null;
        i++;
        out.push((((c2 & 0x0f) << 4) | (c3 >> 2)) & 0xff);
        if (out.length < len) {
          const c4 = value(text[i]);
          if (c4 < 0) return null;
          i++;
          out.push((((c3 & 0x03) << 6) | c4) & 0xff);
        }
      }
    }
    return Buffer.from(out);
  };
  const bcryptFormat = (minor, cost, salt, ct) =>
    `$2${minor}$${String(cost).padStart(2, "0")}$` +
    bcryptEncode64(salt, 16) + bcryptEncode64(ct, 23);
  Object.assign(env, {
    sa_bcrypt_hash(pw, pwlen, cost, out, cap, outLen) {
      if (BigInt(outLen) === 0n) return 1n;
      storeU64(outLen, 0n);
      const c = Number(BigInt(cost) & 0xffffffffn);
      if (BigInt(pw) === 0n || BigInt(pwlen) <= 0n) return 1n;
      if (c < 4 || c > 31) return 1n;
      const pwB = memBytes(pw, BigInt(suI63(pwlen)));
      let salt;
      try { salt = randomBytes(16); } catch { return 6n; }
      const text = bcryptFormat("b", c, salt,
        bcryptCiphertext(pwB, salt, c, false));
      storeU64(outLen, 60n);
      if (BigInt(cap) < 60n) return 9n;
      if (BigInt(out) === 0n) return 1n;
      writeMem(out, Buffer.from(text, "latin1"));
      return 0n;
    },
    sa_bcrypt_verify(pw, pwlen, hash, hashlen, out) {
      if (BigInt(out) === 0n) return 1n;
      storeU32(out, 0);
      if (BigInt(pw) === 0n || BigInt(hash) === 0n) return 1n;
      const pl = suI63(pwlen), hl = suI63(hashlen);
      const pwB = pl <= 0 ? Buffer.alloc(0)
                          : memBytes(pw, BigInt(pl));
      const hashB = hl <= 0 ? Buffer.alloc(0)
                            : memBytes(hash, BigInt(hl));
      const text = hashB.toString("latin1");
      if (text.length !== 60 || !text.startsWith("$2")) return 1n;
      const minor = text[2];
      const digit = (ch) => ch >= "0" && ch <= "9";
      if (text[3] !== "$" || text[6] !== "$" ||
          !"abxy".includes(minor) ||
          !digit(text[4]) || !digit(text[5])) return 0n;
      const c = 10 * (text.charCodeAt(4) - 48) +
                (text.charCodeAt(5) - 48);
      if (c < 4 || c > 31) return 0n;
      const salt = bcryptDecode64(text.slice(7, 29), 16);
      if (salt === null) return 0n;
      const candidate = bcryptFormat(minor, c, salt,
        bcryptCiphertext(pwB, salt, c, minor === "x"));
      let diff = 0;
      for (let i = 0; i < 60; i++)
        diff |= candidate.charCodeAt(i) ^ text.charCodeAt(i);
      storeU32(out, diff === 0 ? 1 : 0);
      return 0n;
    },
  });
}
function pureChunk12(H, S, env) {
  const { memBytes, memView, memU8, memStr, hostAlloc, storeU32, storeU64, probeAlloc, probeEntry, probeDelete, writeMem } = H;
  const { suI63, sha256 } = S;
  // ---- hmac_sha1 family (unit 66a; interp sa_hmac_sha1*) ----
  // (key,klen,msg,mlen,out) raw 20B; _hex (...,out,cap,out_len)
  // 40B lower hex. len<=0 reads empty (interp bytes_of_ptr);
  // out/out_len null -> 1; _hex stores out_len before cap -> 9
  // and before null key/msg/out checks; bad out_len ptr throws
  // (interp mem_store uncaught, crash mirror); bad key/msg/out
  // ptr inside try -> 1. Node createHmac byte-equal.
  const hmacDigest = (alg, key, klen, msg, mlen) => {
    const kl = suI63(klen), ml = suI63(mlen);
    const keyB = kl <= 0 ? Buffer.alloc(0) : memBytes(key, BigInt(kl));
    const msgB = ml <= 0 ? Buffer.alloc(0) : memBytes(msg, BigInt(ml));
    return createHmac(alg, keyB).update(msgB).digest();
  };
  const hmacRaw = (alg) => (key, klen, msg, mlen, out) => {
    if (BigInt(out) === 0n) return 1n;
    const kl = suI63(klen), ml = suI63(mlen);
    if ((kl > 0 && BigInt(key) === 0n) ||
        (ml > 0 && BigInt(msg) === 0n)) return 1n;
    try {
      writeMem(out, hmacDigest(alg, key, klen, msg, mlen));
      return 0n;
    } catch { return 1n; }
  };
  const hmacHex = (alg, need) =>
    (key, klen, msg, mlen, out, cap, outLen) => {
      if (BigInt(outLen) === 0n) return 1n;
      storeU64(outLen, BigInt(need)); // bad ptr throws (crash mirror)
      if (suI63(cap) < need) return 9n;
      const kl = suI63(klen), ml = suI63(mlen);
      if ((kl > 0 && BigInt(key) === 0n) ||
          (ml > 0 && BigInt(msg) === 0n) ||
          BigInt(out) === 0n) return 1n;
      try {
        writeMem(out, Buffer.from(
          hmacDigest(alg, key, klen, msg, mlen).toString("hex")));
        return 0n;
      } catch { return 1n; }
    };
  Object.assign(env, {
    sa_hmac_sha1: hmacRaw("sha1"),
    sa_hmac_sha1_hex: hmacHex("sha1", 40),
  });

  // ---- hmac_sha256 family (unit 66b; interp sa_hmac_sha256*) ----
  // Same shape as hmac_sha1: raw 32B, _hex 64B lower hex,
  // out_len stored before cap -> 9 and null checks.
  Object.assign(env, {
    sa_hmac_sha256: hmacRaw("sha256"),
    sa_hmac_sha256_hex: hmacHex("sha256", 64),
  });
  // ---- digest family (unit 73a; interp sa_sha1/sa_sha256) ----
  // (data,len,out) raw digest. out null -> 1 first, then
  // len>0 && data null -> 1; len<=0 reads empty; bad ptr
  // inside try -> 1. Node createHash byte-equal.
  const digestRaw = (alg) => (data, len, out) => {
    if (BigInt(out) === 0n) return 1n;
    const dl = suI63(len);
    if (dl > 0 && BigInt(data) === 0n) return 1n;
    try {
      const buf = dl <= 0 ? Buffer.alloc(0) : memBytes(data, BigInt(dl));
      writeMem(out, createHash(alg).update(buf).digest());
      return 0n;
    } catch { return 1n; }
  };
  Object.assign(env, {
    sa_sha1: digestRaw("sha1"),
    sa_sha256: digestRaw("sha256"),
  });
  // ---- sha384+sha512 (unit 73b; same digestRaw shape) ----
  Object.assign(env, {
    sa_sha384: digestRaw("sha384"),
    sa_sha512: digestRaw("sha512"),
  });
  // ---- md5+hmac_sha512 (unit 73c) ----
  // md5 same digestRaw shape; hmac_sha512 reuses hmacRaw
  // (unit 66a shape, raw 64B, no _hex arm in interp).
  Object.assign(env, {
    sa_md5: digestRaw("md5"),
    sa_hmac_sha512: hmacRaw("sha512"),
  });
  // ---- hkdf+pbkdf2 (unit 73d; interp sa_hkdf_sha256 /
  // sa_pbkdf2_hmac_sha256) ----
  // hkdf (salt,slen,ikm,ilen,info,flen,out,out_len): out_len
  // <0 or >8160 -> 1, then out null (len>0), then null inputs
  // with len>0; empty salt = 32 zero bytes (interp), expand
  // counter from 1. pbkdf2 (pw,pwlen,salt,slen,iterations,
  // out,out_len): iterations<1 or out_len<0 -> 1, then out
  // null, then null pw/salt. len<=0 reads empty; out_len 0
  // writes nothing (null out ok). Manual HMAC-SHA256 loops
  // byte-equal to interp.
  const hmac256buf = (key, msg) =>
    createHmac("sha256", key).update(msg).digest();
  const readArg = (ptr, len) => {
    const l = suI63(len);
    return l <= 0 ? Buffer.alloc(0) : memBytes(ptr, BigInt(l));
  };
  Object.assign(env, {
    sa_hkdf_sha256: (salt, slen, ikm, ilen, info, flen, out, outLen) => {
      const ol = suI63(outLen);
      if (ol < 0 || ol > 255 * 32) return 1n;
      if (ol > 0 && BigInt(out) === 0n) return 1n;
      if ((suI63(slen) > 0 && BigInt(salt) === 0n) ||
          (suI63(ilen) > 0 && BigInt(ikm) === 0n) ||
          (suI63(flen) > 0 && BigInt(info) === 0n)) return 1n;
      try {
        let saltB = readArg(salt, slen);
        if (saltB.length === 0) saltB = Buffer.alloc(32);
        const prk = hmac256buf(saltB, readArg(ikm, ilen));
        const infoB = readArg(info, flen);
        const okm = Buffer.alloc(ol);
        let prev = Buffer.alloc(0), done = 0, counter = 1;
        while (done < ol) {
          prev = hmac256buf(prk,
            Buffer.concat([prev, infoB, Buffer.from([counter])]));
          prev.copy(okm, done);
          done += 32; counter++;
        }
        if (ol > 0) writeMem(out, okm);
        return 0n;
      } catch { return 1n; }
    },
    sa_pbkdf2_hmac_sha256: (pw, pwlen, salt, slen, iterations, out, outLen) => {
      const it = suI63(iterations), ol = suI63(outLen);
      if (it < 1 || ol < 0) return 1n;
      if (ol > 0 && BigInt(out) === 0n) return 1n;
      if ((suI63(pwlen) > 0 && BigInt(pw) === 0n) ||
          (suI63(slen) > 0 && BigInt(salt) === 0n)) return 1n;
      try {
        const pwB = readArg(pw, pwlen), saltB = readArg(salt, slen);
        const dk = Buffer.alloc(ol);
        let done = 0, block = 1;
        while (done < ol) {
          const idx = Buffer.alloc(4);
          idx.writeUInt32BE(block);
          let u = hmac256buf(pwB, Buffer.concat([saltB, idx]));
          const t = Buffer.from(u);
          for (let i = 2; i <= it; i++) {
            u = hmac256buf(pwB, u);
            for (let j = 0; j < 32; j++) t[j] ^= u[j];
          }
          t.copy(dk, done);
          done += 32; block++;
        }
        if (ol > 0) writeMem(out, dk);
        return 0n;
      } catch { return 1n; }
    },
  });
}
function pureChunk13(H, S, env) {
  const { memBytes, memView, memU8, memStr, hostAlloc, storeU32, storeU64, probeAlloc, probeEntry, probeDelete, writeMem } = H;
  const { suI63, derRead, derChildren, sha256 } = S;
  // ---- rsa_pkcs1 family (unit 66c; interp sa_rsa_pkcs1_*) ----
  // verify (key,klen,hash_alg,digest,dlen,sig,slen,out_valid),
  // sign (key,klen,hash_alg,digest,dlen,out,cap,out_len).
  // hash_alg 0/1/2 = sha256/384/512 DigestInfo prefixes, exact
  // digest length. Keys: SPKI or bare PKCS#1 public, PKCS#8 or
  // bare PKCS#1 private, auto-detected as interp (der reader,
  // trailing children ignored, INTEGER magnitude strips leading
  // zeros, negative rejected). k = modulus magnitude length;
  // k < prefix+digest+11 or k > 512 -> 1. Verify: out_valid
  // zeroed first (bad ptr throws, crash mirror), slen != k or
  // s >= n -> status 0 valid 0, EMSA-PKCS1-v1_5 compare.
  // Sign: out_len stored (inside try) before cap -> 9 and
  // out-null -> 1. BigInt modexp byte-equal to interp.
  const RSA_HASH = [
    [32, "3031300d060960864801650304020105000420"],
    [48, "3041300d060960864801650304020205000430"],
    [64, "3051300d060960864801650304020305000440"],
  ];
  const derIntMag = (e) => {
    if (e.tag !== 0x02 || e.content.length === 0) return null;
    if (e.content[0] & 0x80) return null;
    let i = 0;
    while (i + 1 < e.content.length && e.content[i] === 0) i++;
    return e.content.subarray(i);
  };
  const derTopSeq = (der) => {
    const outer = derRead(der, 0);
    if (outer === null || outer.tag !== 0x30 ||
        outer.next !== der.length) return null;
    return derChildren(outer);
  };
  const oidIs = (e, hex) => e.tag === 0x06 &&
    e.content.equals(Buffer.from(hex, "hex"));
  const rsaParsePublic = (der) => {
    const kids = derTopSeq(der);
    if (kids === null || kids.length === 0) return null;
    const first = kids[0];
    if (first.tag === 0x30) {
      if (kids.length < 2) return null;
      const algKids = derChildren(first);
      const bits = kids[1];
      if (algKids === null || algKids.length < 1 ||
          !oidIs(algKids[0], "2a864886f70d010101") ||
          bits.tag !== 0x03 || bits.content.length === 0 ||
          bits.content[0] !== 0) return null;
      return rsaParsePublic(bits.content.subarray(1));
    }
    if (kids.length < 2) return null;
    const n = derIntMag(first), e = derIntMag(kids[1]);
    return n === null || e === null ? null : [n, e];
  };
  const rsaParsePrivate = (der) => {
    const kids = derTopSeq(der);
    if (kids === null || kids.length < 2) return null;
    const second = kids[1];
    if (second.tag === 0x30) {
      if (kids.length < 3) return null;
      const algKids = derChildren(second);
      const oct = kids[2];
      if (algKids === null || algKids.length < 1 ||
          !oidIs(algKids[0], "2a864886f70d010101") ||
          oct.tag !== 0x04) return null;
      return rsaParsePrivate(oct.content);
    }
    if (kids.length < 4) return null;
    const n = derIntMag(second), d = derIntMag(kids[3]);
    return n === null || d === null ? null : [n, d];
  };
  const bnOf = (buf) =>
    buf.length === 0 ? 0n : BigInt("0x" + buf.toString("hex"));
  const bnPowmod = (base, exp, mod) => {
    let r = 1n, b = base % mod, e = exp;
    while (e > 0n) {
      if (e & 1n) r = (r * b) % mod;
      b = (b * b) % mod; e >>= 1n;
    }
    return r;
  };
  const rsaEmsa = (k, prefixHex, digest) => {
    const prefix = Buffer.from(prefixHex, "hex");
    const tLen = prefix.length + digest.length;
    const em = Buffer.alloc(k, 0xff);
    em[0] = 0; em[1] = 1; em[k - tLen - 1] = 0;
    prefix.copy(em, k - tLen);
    digest.copy(em, k - digest.length);
    return em;
  };
  Object.assign(env, {
    sa_rsa_pkcs1_verify(key, klen, alg, digest, dlen, sig, slen,
                        outValid) {
      if (BigInt(outValid) === 0n) return 1n;
      storeU32(outValid, 0); // bad ptr throws (crash mirror)
      const kl = suI63(klen), dl = suI63(dlen), sl = suI63(slen);
      if (kl < 0 || dl < 0 || sl < 0 ||
          (kl > 0 && BigInt(key) === 0n) ||
          (dl > 0 && BigInt(digest) === 0n) ||
          (sl > 0 && BigInt(sig) === 0n)) return 1n;
      try {
        const h = RSA_HASH[suI63(alg)];
        if (h === undefined || dl !== h[0]) return 1n;
        const parsed = rsaParsePublic(
          kl === 0 ? Buffer.alloc(0) : memBytes(key, BigInt(kl)));
        if (parsed === null) return 1n;
        const [nB, eB] = parsed;
        const k = nB.length;
        if (k < h[1].length / 2 + h[0] + 11 || k > 512) return 1n;
        if (sl !== k) return 0n;
        const sigB = memBytes(sig, BigInt(sl));
        const digB = memBytes(digest, BigInt(dl));
        const n = bnOf(nB), s = bnOf(sigB);
        if (s >= n) return 0n;
        const m = bnPowmod(s, bnOf(eB), n);
        const em = Buffer.from(
          m.toString(16).padStart(k * 2, "0"), "hex");
        if (em.equals(rsaEmsa(k, h[1], digB))) storeU32(outValid, 1);
        return 0n;
      } catch { return 1n; }
    },
    sa_rsa_pkcs1_sign(key, klen, alg, digest, dlen, out, cap,
                      outLen) {
      const kl = suI63(klen), dl = suI63(dlen);
      if (kl < 0 || dl < 0 ||
          (kl > 0 && BigInt(key) === 0n) ||
          (dl > 0 && BigInt(digest) === 0n) ||
          BigInt(outLen) === 0n) return 1n;
      try {
        const h = RSA_HASH[suI63(alg)];
        if (h === undefined || dl !== h[0]) return 1n;
        const parsed = rsaParsePrivate(
          kl === 0 ? Buffer.alloc(0) : memBytes(key, BigInt(kl)));
        if (parsed === null) return 1n;
        const [nB, dB] = parsed;
        const k = nB.length;
        if (k < h[1].length / 2 + h[0] + 11 || k > 512) return 1n;
        const digB = memBytes(digest, BigInt(dl));
        const em = rsaEmsa(k, h[1], digB);
        const s = bnPowmod(bnOf(em), bnOf(dB), bnOf(nB));
        const sigB = Buffer.from(
          s.toString(16).padStart(k * 2, "0"), "hex");
        storeU64(outLen, BigInt(k));
        if (k > suI63(cap)) return 9n;
        if (BigInt(out) === 0n) return 1n;
        writeMem(out, sigB);
        return 0n;
      } catch { return 1n; }
    },
  });
  // ---- x509_subject family (unit 66d; interp
  // sa_x509_subject*) ----
  // (cert,clen,out,cap,out_len): subject writes the subject
  // Name element full TLV, subject_cn writes the CN value
  // content. Cert parts mirror interp x509_cert_parts: outer
  // SEQ exact, tbs children, optional [0] version dropped,
  // subject is 5th. CN scan mirrors x509_subject_cn: RDNs
  // must be SET (0x31), ATV SEQ(oid,value), CN oid 55 04 03
  // with value tag UTF8/Printable/IA5/Teletex (0C/13/16/14)
  // else error -> 1; no CN -> out_len stored 0, status 3
  // (out_len null -> 1). Write-out order x509_write_out:
  // out_len null -> 1, store len, len > cap -> 9, out null
  // -> 1, all inside try (bad ptr -> 1). clen < 0 or null
  // cert with clen > 0 -> 1 before any store.
  const x509CertParts = (cert) => {
    const outer = derRead(cert, 0);
    if (outer === null || outer.tag !== 0x30 ||
        outer.next !== cert.length) return null;
    const outerKids = derChildren(outer);
    if (outerKids === null || outerKids.length < 1) return null;
    const tbs = outerKids[0];
    let kids = derChildren(tbs);
    if (kids === null) return null;
    if (kids.length > 0 && kids[0].tag === 0xa0) kids = kids.slice(1);
    if (kids.length < 6) return null;
    const wrap = (e) => ({ elem: e,
      full: tbs.content.subarray(e.start, e.next) });
    return { validity: wrap(kids[3]), subject: wrap(kids[4]),
             spki: wrap(kids[5]) };
  };
  const x509CertSubject = (cert) => {
    const parts = x509CertParts(cert);
    return parts === null ? null
      : { subject: parts.subject.elem, full: parts.subject.full };
  };
  const x509SubjectCn = (subject) => {
    // returns Buffer cn, null = absent, undefined = error
    let pos = 0;
    const content = subject.content;
    while (pos < content.length) {
      const rdn = derRead(content, pos);
      if (rdn === null || rdn.tag !== 0x31) return undefined;
      pos = rdn.next;
      let p2 = 0;
      while (p2 < rdn.content.length) {
        const atv = derRead(rdn.content, p2);
        if (atv === null) return undefined;
        p2 = atv.next;
        const pair = derChildren(atv);
        if (pair === null || pair.length < 2) return undefined;
        if (oidIs(pair[0], "550403")) {
          const v = pair[1];
          if (v.tag === 0x0c || v.tag === 0x13 ||
              v.tag === 0x16 || v.tag === 0x14) return v.content;
          return undefined;
        }
      }
    }
    return null;
  };
  const x509WriteOut = (out, cap, outLen, data) => {
    if (BigInt(outLen) === 0n) return 1n;
    storeU64(outLen, BigInt(data.length));
    if (data.length > suI63(cap)) return 9n;
    if (BigInt(out) === 0n) return 1n;
    writeMem(out, data);
    return 0n;
  };
  const x509SubjectEntry = (cn) =>
    (cert, clen, out, cap, outLen) => {
      const n = suI63(clen);
      if (n < 0 || (n > 0 && BigInt(cert) === 0n)) return 1n;
      try {
        const certB = n === 0 ? Buffer.alloc(0)
                              : memBytes(cert, BigInt(n));
        const parts = x509CertSubject(certB);
        if (parts === null) return 1n;
        if (!cn) return x509WriteOut(out, cap, outLen, parts.full);
        const found = x509SubjectCn(parts.subject);
        if (found === undefined) return 1n;
        if (found === null) {
          if (BigInt(outLen) === 0n) return 1n;
          storeU64(outLen, 0n);
          return 3n;
        }
        return x509WriteOut(out, cap, outLen, found);
      } catch { return 1n; }
    };
  Object.assign(env, {
    sa_x509_subject: x509SubjectEntry(false),
    sa_x509_subject_cn: x509SubjectEntry(true),
  });
  // ---- x509 spki/public_key pair (unit 84c) ----
  // spki (cert,clen,out,cap,out_len) writes the SPKI
  // element full TLV, same order as subject. public_key
  // (cert,clen,out,cap,out_len,algo_out): algo_out null
  // -> 1 first; alg oid rsa/ec/ed25519/rsa-pss -> 1/2/3/4,
  // unknown -> 1; bits must be BITSTRING with 0 unused
  // bits; algo u32 stored before write-out of the key
  // bytes (cap -> 9 keeps algo). Faults inside try -> 1.
  const X509_ALGO = [
    ["2a864886f70d010101", 1], ["2a8648ce3d0201", 2],
    ["2b6570", 3], ["2a864886f70d01010a", 4],
  ];
  Object.assign(env, {
    sa_x509_spki(cert, clen, out, cap, outLen) {
      const n = suI63(clen);
      if (n < 0 || (n > 0 && BigInt(cert) === 0n)) return 1n;
      try {
        const parts = x509CertParts(
          n === 0 ? Buffer.alloc(0) : memBytes(cert, BigInt(n)));
        if (parts === null) return 1n;
        return x509WriteOut(out, cap, outLen, parts.spki.full);
      } catch { return 1n; }
    },
    sa_x509_public_key(cert, clen, out, cap, outLen, algoOut) {
      if (BigInt(algoOut) === 0n) return 1n;
      const n = suI63(clen);
      if (n < 0 || (n > 0 && BigInt(cert) === 0n)) return 1n;
      try {
        const parts = x509CertParts(
          n === 0 ? Buffer.alloc(0) : memBytes(cert, BigInt(n)));
        if (parts === null) return 1n;
        const kids = derChildren(parts.spki.elem);
        if (kids === null || kids.length < 2) return 1n;
        const algKids = derChildren(kids[0]);
        if (algKids === null || algKids.length < 1) return 1n;
        let algo = 0;
        for (const [hex, code] of X509_ALGO)
          if (oidIs(algKids[0], hex)) algo = code;
        if (algo === 0) return 1n;
        const bits = kids[1];
        if (bits.tag !== 0x03 || bits.content.length === 0 ||
            bits.content[0] !== 0) return 1n;
        storeU32(algoOut, algo);
        return x509WriteOut(out, cap, outLen,
                            bits.content.subarray(1));
      } catch { return 1n; }
    },
  });
  // ---- x509 validity + unicode pair (unit 84d) ----
  // validity (cert,clen,nb_out,na_out): either out null
  // -> 1; UTCTime yy<50 -> 20yy else 19yy, GeneralizedTime
  // full year, both Z-only exact length, field ranges
  // mo 1..12 dy 1..31 hh<=23 mi<=59 ss<=60, Hinnant
  // days-from-civil, i64 unix seconds stored.
  // unicode normalize (ptr,len,form,out,cap) -> needed:
  // len<=0 -> 0 before form validation; form 0..3 =
  // NFC/NFD/NFKC/NFKD else Panic 1402; strict UTF-8
  // (overlong/surrogate/>U+10FFFF rejected) else Panic
  // 1402; cap >= needed and out non-null writes, else
  // writes nothing, needed returned either way. Node
  // String.normalize; Unicode data version may differ
  // from interp tables on newly-assigned codepoints.
  const x509DaysFromCivil = (y0, m, d) => {
    const y = m <= 2 ? y0 - 1 : y0;
    const era = y >= 0 ? Math.floor(y / 400)
                       : -Math.floor((-y + 399) / 400);
    const yoe = y - era * 400;
    const mp = m > 2 ? m - 3 : m + 9;
    const doy = Math.floor((153 * mp + 2) / 5) + d - 1;
    const doe = yoe * 365 + Math.floor(yoe / 4) -
      Math.floor(yoe / 100) + doy;
    return era * 146097 + doe - 719468;
  };
  const x509ParseUint = (b) => {
    if (b.length === 0) return null;
    let v = 0;
    for (const c of b) {
      if (c < 48 || c > 57) return null;
      v = v * 10 + c - 48;
    }
    return v;
  };
  const x509ParseTime = (e) => {
    const b = e.content;
    let year, rest;
    if (e.tag === 0x17) {
      if (b.length !== 13 || b[12] !== 90) return null;
      const yy = x509ParseUint(b.subarray(0, 2));
      if (yy === null) return null;
      year = yy < 50 ? 2000 + yy : 1900 + yy;
      rest = b.subarray(2, 12);
    } else if (e.tag === 0x18) {
      if (b.length !== 15 || b[14] !== 90) return null;
      year = x509ParseUint(b.subarray(0, 4));
      if (year === null) return null;
      rest = b.subarray(4, 14);
    } else return null;
    const f = [0, 2, 4, 6, 8].map(
      (i) => x509ParseUint(rest.subarray(i, i + 2)));
    if (f.some((x) => x === null)) return null;
    const [mo, dy, hh, mi, ss] = f;
    if (mo < 1 || mo > 12 || dy < 1 || dy > 31 || hh > 23 ||
        mi > 59 || ss > 60) return null;
    return BigInt(x509DaysFromCivil(year, mo, dy) * 86400 +
                  hh * 3600 + mi * 60 + ss);
  };
  const uniPanic = (msg) => {
    writeSync(2, `PANIC: code=1402 ${msg}\n`);
    throw { __wasm_exit: 128 + (1402 & 0x7f) };
  };
  const utf8StrictDecode = (buf) => {
    // returns JS string or null, interp byte rules
    const cps = [];
    let i = 0;
    const cont = (k) => k < buf.length &&
      (buf[k] & 0xc0) === 0x80;
    while (i < buf.length) {
      const b0 = buf[i];
      if (b0 < 0x80) { cps.push(b0); i += 1; }
      else if (b0 >= 0xc2 && b0 <= 0xdf) {
        if (!cont(i + 1)) return null;
        cps.push(((b0 & 0x1f) << 6) | (buf[i + 1] & 0x3f));
        i += 2;
      } else if (b0 >= 0xe0 && b0 <= 0xef) {
        if (!cont(i + 1) || !cont(i + 2)) return null;
        if (b0 === 0xe0 && buf[i + 1] < 0xa0) return null;
        if (b0 === 0xed && buf[i + 1] > 0x9f) return null;
        cps.push(((b0 & 0x0f) << 12) |
                 ((buf[i + 1] & 0x3f) << 6) | (buf[i + 2] & 0x3f));
        i += 3;
      } else if (b0 >= 0xf0 && b0 <= 0xf4) {
        if (!cont(i + 1) || !cont(i + 2) || !cont(i + 3))
          return null;
        if (b0 === 0xf0 && buf[i + 1] < 0x90) return null;
        if (b0 === 0xf4 && buf[i + 1] > 0x8f) return null;
        cps.push(((b0 & 0x07) << 18) |
                 ((buf[i + 1] & 0x3f) << 12) |
                 ((buf[i + 2] & 0x3f) << 6) | (buf[i + 3] & 0x3f));
        i += 4;
      } else return null;
    }
    return String.fromCodePoint(...cps);
  };
  Object.assign(env, {
    sa_x509_validity(cert, clen, nbOut, naOut) {
      if (BigInt(nbOut) === 0n || BigInt(naOut) === 0n) return 1n;
      const n = suI63(clen);
      if (n < 0 || (n > 0 && BigInt(cert) === 0n)) return 1n;
      try {
        const parts = x509CertParts(
          n === 0 ? Buffer.alloc(0) : memBytes(cert, BigInt(n)));
        if (parts === null) return 1n;
        const kids = derChildren(parts.validity.elem);
        if (kids === null || kids.length < 2) return 1n;
        const a = x509ParseTime(kids[0]);
        const b = x509ParseTime(kids[1]);
        if (a === null || b === null) return 1n;
        storeU64(nbOut, a);
        storeU64(naOut, b);
        return 0n;
      } catch { return 1n; }
    },
    sa_unicode_normalize(ptr, len, form, out, cap) {
      const n = suI63(len);
      if (n <= 0) return 0n;
      const f = suI63(form);
      if (f < 0 || f > 3)
        uniPanic("sa_unicode_normalize: invalid form code");
      const buf = memBytes(ptr, BigInt(n));
      const str = utf8StrictDecode(buf);
      if (str === null)
        uniPanic("sa_unicode_normalize: invalid UTF-8 input");
      const forms = ["NFC", "NFD", "NFKC", "NFKD"];
      const outB = Buffer.from(str.normalize(forms[f]), "utf8");
      if (suI63(cap) >= outB.length && BigInt(out) !== 0n)
        writeMem(out, outB);
      return BigInt(outB.length);
    },
  });
  // ---- rsa jwk/spki pair (unit 84a) ----
  // jwk_to_spki (n_b64,n_len,e_b64,e_len,out,cap,out_len):
  // no-pad base64url ('=' invalid), decoded n/e nonempty,
  // SPKI = SEQ(algId, BITSTRING(0||SEQ(INT n, INT e))) with
  // der_int_content magnitude rules. spki_to_jwk
  // (key_der,key_len,out,cap,out_len): rsa_parse_public
  // (SPKI or bare PKCS#1), JSON kty/n/e base64url no-pad.
  // Both: neg len / null ptr with len>0 / out_len null -> 1
  // before any store; out_len stored on success path, then
  // len > cap -> 9, out null -> 1; faults inside try -> 1.
  const derTlv = (tag, content) => {
    const len = content.length;
    const hdr = len < 128 ? [tag, len]
      : len < 256 ? [tag, 0x81, len]
      : [tag, 0x82, len >> 8, len & 0xff];
    return Buffer.concat([Buffer.from(hdr), content]);
  };
  const derIntContent = (mag) => {
    let i = 0;
    while (i + 1 < mag.length && mag[i] === 0) i++;
    const body = mag.subarray(i);
    return body.length > 0 && (body[0] & 0x80)
      ? Buffer.concat([Buffer.from([0]), body]) : body;
  };
  const b64urlEnc = (buf) => buf.toString("base64url");
  const b64urlDecStrict = (buf) => {
    const n = buf.length;
    if (n % 4 === 1) return null;
    const val = (c) => c >= 65 && c <= 90 ? c - 65
      : c >= 97 && c <= 122 ? c - 71
      : c >= 48 && c <= 57 ? c + 4
      : c === 45 ? 62 : c === 95 ? 63 : -1;
    const out = [];
    for (let i = 0; i < n;) {
      const rem = n - i;
      if (rem >= 4) {
        const v = [0, 1, 2, 3].map((k) => val(buf[i + k]));
        if (v.some((x) => x < 0)) return null;
        out.push((v[0] << 2) | (v[1] >> 4),
                 ((v[1] & 15) << 4) | (v[2] >> 2),
                 ((v[2] & 3) << 6) | v[3]);
        i += 4;
      } else if (rem === 3) {
        const v = [0, 1, 2].map((k) => val(buf[i + k]));
        if (v.some((x) => x < 0)) return null;
        out.push((v[0] << 2) | (v[1] >> 4),
                 ((v[1] & 15) << 4) | (v[2] >> 2));
        i = n;
      } else if (rem === 2) {
        const v = [0, 1].map((k) => val(buf[i + k]));
        if (v.some((x) => x < 0)) return null;
        out.push((v[0] << 2) | (v[1] >> 4));
        i = n;
      } else return null;
    }
    return Buffer.from(out);
  };
  const rsaWriteOut = (out, cap, outLen, data) => {
    storeU64(outLen, BigInt(data.length));
    if (data.length > suI63(cap)) return 9n;
    if (BigInt(out) === 0n) return 1n;
    writeMem(out, data);
    return 0n;
  };
  Object.assign(env, {
    sa_rsa_jwk_to_spki(nB64, nLen, eB64, eLen, out, cap, outLen) {
      const nl = suI63(nLen), el = suI63(eLen);
      if (nl < 0 || el < 0 ||
          (nl > 0 && BigInt(nB64) === 0n) ||
          (el > 0 && BigInt(eB64) === 0n) ||
          BigInt(outLen) === 0n) return 1n;
      try {
        const nS = nl === 0 ? Buffer.alloc(0)
                            : memBytes(nB64, BigInt(nl));
        const eS = el === 0 ? Buffer.alloc(0)
                            : memBytes(eB64, BigInt(el));
        if (nS.includes(61) || eS.includes(61)) return 1n;
        const nRaw = b64urlDecStrict(nS);
        const eRaw = b64urlDecStrict(eS);
        if (nRaw === null || eRaw === null ||
            nRaw.length === 0 || eRaw.length === 0) return 1n;
        const pkcs1 = derTlv(0x30, Buffer.concat([
          derTlv(0x02, derIntContent(nRaw)),
          derTlv(0x02, derIntContent(eRaw))]));
        const alg = derTlv(0x30, Buffer.concat([
          derTlv(0x06, Buffer.from("2a864886f70d010101", "hex")),
          derTlv(0x05, Buffer.alloc(0))]));
        const spki = derTlv(0x30, Buffer.concat([
          alg, derTlv(0x03,
            Buffer.concat([Buffer.from([0]), pkcs1]))]));
        return rsaWriteOut(out, cap, outLen, spki);
      } catch { return 1n; }
    },
    sa_rsa_spki_to_jwk(key, klen, out, cap, outLen) {
      const kl = suI63(klen);
      if (kl < 0 || (kl > 0 && BigInt(key) === 0n) ||
          BigInt(outLen) === 0n) return 1n;
      try {
        const parsed = rsaParsePublic(
          kl === 0 ? Buffer.alloc(0) : memBytes(key, BigInt(kl)));
        if (parsed === null) return 1n;
        const json = Buffer.from(
          `{"kty":"RSA","n":"${b64urlEnc(parsed[0])}",` +
          `"e":"${b64urlEnc(parsed[1])}"}`, "utf8");
        return rsaWriteOut(out, cap, outLen, json);
      } catch { return 1n; }
    },
  });
  // ---- rsa oaep/generate pair (unit 84b) ----
  // oaep decrypt (key,klen,label,llen,ct,clen,out,cap,
  // out_len): out_len null -> 1, else zeroed first; neg
  // lens / null ptrs -> 1; key parse fail -> 1; every
  // decryption failure past parsing -> 4 (clen != k,
  // k < 66 or k > 512, c >= n, em[0] != 0, label hash,
  // PS scan); success stores msg len, then cap -> 9,
  // out null -> 1. MGF1-SHA256 manual, BigInt modexp.
  // generate (bits,pub_out,pub_cap,pub_len,priv_out,
  // priv_cap,priv_len): len ptrs null -> 1, both zeroed,
  // bits outside even 1024..4096 -> 1; lens stored, then
  // either over cap -> 9, either out null -> 1; node
  // keygen SPKI + PKCS#8 e=65537, failure -> 5.
  const mgf1Sha256 = (seed, outLen) => {
    const parts = [];
    let got = 0;
    for (let counter = 0; got < outLen; counter++) {
      const cbe = Buffer.alloc(4);
      cbe.writeUInt32BE(counter, 0);
      const h = createHash("sha256").update(seed).update(cbe)
        .digest();
      parts.push(h); got += h.length;
    }
    return Buffer.concat(parts).subarray(0, outLen);
  };
  Object.assign(env, {
    sa_rsa_oaep_sha256_decrypt(key, klen, label, llen, ct, clen,
                               out, cap, outLen) {
      if (BigInt(outLen) === 0n) return 1n;
      storeU64(outLen, 0n);
      const kl = suI63(klen), ll = suI63(llen), cl = suI63(clen);
      if (kl < 0 || ll < 0 || cl < 0 ||
          (kl > 0 && BigInt(key) === 0n) ||
          (ll > 0 && BigInt(label) === 0n) ||
          (cl > 0 && BigInt(ct) === 0n)) return 1n;
      try {
        const parsed = rsaParsePrivate(
          kl === 0 ? Buffer.alloc(0) : memBytes(key, BigInt(kl)));
        if (parsed === null) return 1n;
        const [nB, dB] = parsed;
        const k = nB.length;
        if (cl !== k || k < 66 || k > 512) return 4n;
        const labelB = ll === 0 ? Buffer.alloc(0)
                                 : memBytes(label, BigInt(ll));
        const ctB = memBytes(ct, BigInt(cl));
        const n = bnOf(nB), c = bnOf(ctB);
        if (c >= n) return 4n;
        const m = bnPowmod(c, bnOf(dB), n);
        const em = Buffer.from(
          m.toString(16).padStart(k * 2, "0"), "hex");
        if (em[0] !== 0) return 4n;
        const maskedSeed = em.subarray(1, 33);
        const maskedDb = em.subarray(33);
        const seedMask = mgf1Sha256(maskedDb, 32);
        const seed = Buffer.from(maskedSeed.map(
          (b, i) => b ^ seedMask[i]));
        const dbMask = mgf1Sha256(seed, k - 33);
        const db = Buffer.from(maskedDb.map(
          (b, i) => b ^ dbMask[i]));
        const lHash = createHash("sha256").update(labelB).digest();
        if (!db.subarray(0, 32).equals(lHash)) return 4n;
        let sep = -1, bad = false;
        for (let i = 32; i < db.length; i++) {
          if (sep < 0) {
            if (db[i] === 1) sep = i;
            else if (db[i] !== 0) bad = true;
          }
        }
        if (bad || sep < 0) return 4n;
        const msg = db.subarray(sep + 1);
        storeU64(outLen, BigInt(msg.length));
        if (msg.length > suI63(cap)) return 9n;
        if (BigInt(out) === 0n) return 1n;
        writeMem(out, msg);
        return 0n;
      } catch { return 1n; }
    },
    sa_rsa_generate_keypair(bits, pubOut, pubCap, pubLen,
                            privOut, privCap, privLen) {
      if (BigInt(pubLen) === 0n || BigInt(privLen) === 0n)
        return 1n;
      storeU64(pubLen, 0n);
      storeU64(privLen, 0n);
      const b = suI63(bits);
      if (b < 1024 || b > 4096 || b % 2 !== 0) return 1n;
      try {
        const { publicKey, privateKey } = generateKeyPairSync(
          "rsa", { modulusLength: b, publicExponent: 65537,
            publicKeyEncoding: { type: "spki", format: "der" },
            privateKeyEncoding: { type: "pkcs8", format: "der" } });
        storeU64(pubLen, BigInt(publicKey.length));
        storeU64(privLen, BigInt(privateKey.length));
        if (publicKey.length > suI63(pubCap) ||
            privateKey.length > suI63(privCap)) return 9n;
        if (BigInt(pubOut) === 0n || BigInt(privOut) === 0n)
          return 1n;
        writeMem(pubOut, publicKey);
        writeMem(privOut, privateKey);
        return 0n;
      } catch { return 5n; }
    },
  });
}
function pureChunk14(H, S, env) {
  const { memBytes, memView, memU8, memStr, hostAlloc, storeU32, storeU64, probeAlloc, probeEntry, probeDelete, writeMem } = H;
  const { suI63, suBytes, suSpan } = S;
  // ---- b64 decode pair (unit 79a; interp stops at first
  // non-alphabet char incl '=', partial group 2->1B 3->2B
  // 1->0B; null out writes nothing, count still returned;
  // len<=0 reads empty; bad data ptr with len>0 raises in
  // interp (no try) -> throw here, crash mirror) ----
  const b64Val = (c) =>
    c >= 65 && c <= 90 ? c - 65 :
    c >= 97 && c <= 122 ? c - 71 :
    c >= 48 && c <= 57 ? c + 4 :
    c === 43 ? 62 : c === 47 ? 63 : -1;
  const b64dec = (data, len, out) => {
    const n = suI63(len);
    let buf = Buffer.alloc(0);
    if (n > 0) {
      if (BigInt(data) === 0n) throw new Error("expected pointer");
      buf = memBytes(data, BigInt(n));
    }
    const bytes = [];
    let acc = 0, nch = 0;
    for (let i = 0; i < buf.length; i++) {
      const v = b64Val(buf[i]);
      if (v < 0) break;
      acc = (acc << 6) | v; nch++;
      if (nch === 4) {
        bytes.push((acc >> 16) & 255, (acc >> 8) & 255, acc & 255);
        acc = 0; nch = 0;
      }
    }
    if (nch === 2) bytes.push((acc >> 4) & 255);
    else if (nch === 3) bytes.push((acc >> 10) & 255, (acc >> 2) & 255);
    if (BigInt(out) !== 0n) writeMem(out, Buffer.from(bytes));
    return BigInt(bytes.length);
  };
  Object.assign(env, { sa_b64dec: b64dec, sa_b64dec_simd: b64dec });
  // ---- hex decode pair (unit 79b; interp try-wrapped:
  // len>0 with null data or null out -> 0 before reading,
  // pairs until invalid nibble or odd tail, len<=0 -> 0,
  // any fault -> 0) ----
  const hexdec = (data, len, out) => {
    try {
      const n = suI63(len);
      if (n > 0 && BigInt(data) === 0n) return 0n;
      if (n > 0 && BigInt(out) === 0n) return 0n;
      const buf = n <= 0 ? Buffer.alloc(0) : memBytes(data, BigInt(n));
      const nib = (c) =>
        c >= 48 && c <= 57 ? c - 48 :
        c >= 97 && c <= 102 ? c - 87 :
        c >= 65 && c <= 70 ? c - 55 : -1;
      const bytes = [];
      for (let i = 0; i + 2 <= buf.length; i += 2) {
        const hi = nib(buf[i]), lo = nib(buf[i + 1]);
        if (hi < 0 || lo < 0) break;
        bytes.push((hi << 4) | lo);
      }
      if (bytes.length > 0) writeMem(out, Buffer.from(bytes));
      return BigInt(bytes.length);
    } catch { return 0n; }
  };
  Object.assign(env, { sa_hexdec: hexdec, sa_hexdec_simd: hexdec });
  // ---- base64url pair (unit 79c; interp order: len<0 or
  // null data -> 1, out_len null -> 1, out_len stored
  // before unsigned cap -> 9 and out null -> 1; encode
  // unpadded; decode strips all trailing '=', len%4=1
  // -> 1 with out_len untouched, group-wise decode
  // writes the valid prefix before a bad group -> 1) ----
  const B64URL_TBL =
    "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-_";
  const b64urlVal = (c) =>
    c >= 65 && c <= 90 ? c - 65 :
    c >= 97 && c <= 122 ? c - 71 :
    c >= 48 && c <= 57 ? c + 4 :
    c === 45 ? 62 : c === 95 ? 63 : -1;
  Object.assign(env, {
    sa_base64url_encode: (data, dlen, out, cap, outLen) => {
      const n = suI63(dlen);
      if (n < 0 || (n > 0 && BigInt(data) === 0n)) return 1n;
      if (BigInt(outLen) === 0n) return 1n;
      try {
        const buf = n === 0 ? Buffer.alloc(0) : memBytes(data, BigInt(n));
        let enc = "";
        for (let i = 0; i < buf.length; i += 3) {
          const rem = buf.length - i;
          const b0 = buf[i], b1 = rem > 1 ? buf[i + 1] : 0,
                b2 = rem > 2 ? buf[i + 2] : 0;
          enc += B64URL_TBL[b0 >> 2] +
                 B64URL_TBL[((b0 & 3) << 4) | (b1 >> 4)];
          if (rem > 1) enc += B64URL_TBL[((b1 & 15) << 2) | (b2 >> 6)];
          if (rem > 2) enc += B64URL_TBL[b2 & 63];
        }
        storeU64(outLen, BigInt(enc.length));
        if (BigInt(enc.length) > BigInt.asUintN(64, BigInt(cap)))
          return 9n;
        if (BigInt(out) === 0n) return 1n;
        writeMem(out, Buffer.from(enc, "latin1"));
        return 0n;
      } catch { return 1n; }
    },
    sa_base64url_decode: (data, dlen, out, cap, outLen) => {
      const n0 = suI63(dlen);
      if (n0 < 0 || (n0 > 0 && BigInt(data) === 0n)) return 1n;
      try {
        let buf = n0 === 0 ? Buffer.alloc(0) : memBytes(data, BigInt(n0));
        let end = buf.length;
        while (end > 0 && buf[end - 1] === 61) end--;
        buf = buf.subarray(0, end);
        if (BigInt(outLen) === 0n) return 1n;
        if (buf.length % 4 === 1) return 1n;
        const need = Math.floor(buf.length / 4) * 3 +
          (buf.length % 4 === 2 ? 1 : buf.length % 4 === 3 ? 2 : 0);
        storeU64(outLen, BigInt(need));
        if (BigInt(need) > BigInt.asUintN(64, BigInt(cap))) return 9n;
        if (BigInt(out) === 0n) return 1n;
        const bytes = [];
        let bad = false;
        for (let i = 0; i < buf.length && !bad; i += 4) {
          const take = Math.min(4, buf.length - i);
          const v = [];
          for (let j = 0; j < take; j++) v.push(b64urlVal(buf[i + j]));
          if (v.some((x) => x < 0)) { bad = true; break; }
          bytes.push((v[0] << 2) | (v[1] >> 4));
          if (take > 2) bytes.push(((v[1] & 15) << 4) | (v[2] >> 2));
          if (take > 3) bytes.push(((v[2] & 3) << 6) | v[3]);
        }
        if (bytes.length > 0) writeMem(out, Buffer.from(bytes));
        return bad ? 1n : 0n;
      } catch { return 1n; }
    },
  });
  // ---- html escape (unit 79d; interp try-wrapped like
  // the hex pair: len>0 null data/out -> 0, escape
  // <>&"' as &lt; &gt; &amp; &quot; &#39;, return length)
  // + pem decode (out_len null -> 1 first; BEGIN/END
  // label markers missing -> store 0, return 3; body
  // lines trimmed, empty and ':' header lines skipped,
  // strict 4-group decode incl. interp "AB=C" quirk
  // (byte0+byte2 emitted); out_len stored before signed
  // cap -> 9 and out null -> 1; faults -> 1) ----
  Object.assign(env, {
    sa_esc_html: (data, len, out) => {
      try {
        const n = suI63(len);
        if (n > 0 && BigInt(data) === 0n) return 0n;
        if (n > 0 && BigInt(out) === 0n) return 0n;
        const buf = n <= 0 ? Buffer.alloc(0) : memBytes(data, BigInt(n));
        const parts = [];
        for (const c of buf) {
          if (c === 60) parts.push("&lt;");
          else if (c === 62) parts.push("&gt;");
          else if (c === 38) parts.push("&amp;");
          else if (c === 34) parts.push("&quot;");
          else if (c === 39) parts.push("&#39;");
          else parts.push(String.fromCharCode(c));
        }
        const esc = Buffer.from(parts.join(""), "latin1");
        if (esc.length > 0) writeMem(out, esc);
        return BigInt(esc.length);
      } catch { return 0n; }
    },
    sa_pem_decode: (pem, pemLen, label, labelLen, out, cap, outLen) => {
      if (BigInt(outLen) === 0n) return 1n;
      try {
        const read = (ptr, len) => {
          const n = suI63(len);
          if (n <= 0) return Buffer.alloc(0);
          if (BigInt(ptr) === 0n) throw new Error("expected pointer");
          return memBytes(ptr, BigInt(n));
        };
        const pemB = read(pem, pemLen), labelB = read(label, labelLen);
        const begin = Buffer.concat(
          [Buffer.from("-----BEGIN "), labelB, Buffer.from("-----")]);
        const end = Buffer.concat(
          [Buffer.from("-----END "), labelB, Buffer.from("-----")]);
        const bpos = pemB.indexOf(begin);
        if (bpos < 0) { storeU64(outLen, 0n); return 3n; }
        const bodyStart = bpos + begin.length;
        const epos = pemB.indexOf(end, bodyStart);
        if (epos < 0) { storeU64(outLen, 0n); return 3n; }
        const body = pemB.subarray(bodyStart, epos).toString("latin1");
        let b64 = "";
        for (const rawLine of body.split("\n")) {
          const line = rawLine.replace(/^[\t\n\r\f ]+|[\t\n\r\f ]+$/g, "");
          if (line === "" || line.includes(":")) continue;
          b64 += line;
        }
        // strict group decode, interp base64_decode_exn port
        const bytes = [];
        for (let i = 0; i < b64.length; i += 4) {
          if (b64.length - i < 4) throw new Error("base64");
          const c2 = b64[i + 2], c3 = b64[i + 3];
          const v0 = b64Val(b64.charCodeAt(i));
          const v1 = b64Val(b64.charCodeAt(i + 1));
          const v2 = c2 === "=" ? 0 : b64Val(b64.charCodeAt(i + 2));
          const v3 = c3 === "=" ? 0 : b64Val(b64.charCodeAt(i + 3));
          if (v0 < 0 || v1 < 0 || v2 < 0 || v3 < 0)
            throw new Error("base64");
          bytes.push((v0 << 2) | (v1 >> 4));
          if (c2 !== "=") bytes.push(((v1 & 15) << 4) | (v2 >> 2));
          if (c3 !== "=") bytes.push(((v2 & 3) << 6) | v3);
        }
        storeU64(outLen, BigInt(bytes.length));
        if (bytes.length > suI63(cap)) return 9n;
        if (BigInt(out) === 0n) return 1n;
        if (bytes.length > 0) writeMem(out, Buffer.from(bytes));
        return 0n;
      } catch { return 1n; }
    },
  });
  // ---- memfind byte search (unit 87a; interp try-wrapped:
  // hay read first, null/bad hay ptr with hlen > 0 -> raw
  // hlen arg back; empty needle -> 0; needle longer than
  // hay or null needle ptr -> hay length; negative needle
  // len reads empty -> 0; not found -> hay length) ----
  Object.assign(env, {
    sa_mfind_u8: (hay, hlen, ndl, nlen) => {
      try {
        const [u, ho, hn] = suSpan(hay, hlen);
        const nl = suI63(nlen);
        if (nl <= 0) return 0n; // empty needle reads empty -> 0
        if (nl > hn) return BigInt(hn);
        if (nl > 0 && BigInt(ndl) === 0n) return BigInt(hn);
        const [, no] = suSpan(ndl, nlen);
        // naive scan (interp engine shape); first-byte skip
        const first = u[no];
        for (let i = 0; i + nl <= hn; i++) {
          if (u[ho + i] !== first) continue;
          let ok = true;
          for (let j = 1; j < nl; j++)
            if (u[ho + i + j] !== u[no + j]) { ok = false; break; }
          if (ok) return BigInt(i);
        }
        return BigInt(hn);
      } catch { return BigInt(hlen); }
    },
    // unit 87b: u32 word search, same try shape: null ptr
    // with cnt > 0 -> cnt, cnt <= 0 -> cnt (negative too),
    // needle masked u32, LE words, not found -> cnt, bad
    // ptr -> raw cnt arg back.
    sa_mfind_u32: (ptr, cnt, needle) => {
      try {
        const c = suI63(cnt);
        if (c > 0 && BigInt(ptr) === 0n) return BigInt(c);
        if (c <= 0) return BigInt(c);
        const data = memBytes(ptr, BigInt(c) * 4n);
        const ndl = Number(BigInt(needle) & 0xFFFFFFFFn);
        for (let i = 0; i < c; i++)
          if (data.readUInt32LE(i * 4) === ndl) return BigInt(i);
        return BigInt(c);
      } catch { return BigInt(cnt); }
    },
    // unit 87c: url parse port of interp: first "://"
    // splits scheme (nonempty), path from first '/' in
    // the rest (default "/"), first '@' strips userinfo,
    // bracket host with junk-after-']' ignored unless
    // ':' port span, else last ':' port; port parse
    // optional '+', underscores ignored, overflow
    // invalid; default 443 https/wss else 80. copy_out
    // scheme/host/path in order: len zeroed first, out
    // present + cap >= 0 + too long -> 9 (len stays 0,
    // later outs untouched), null out skips copy but
    // still stores len; port u32 last. Bad url/host/
    // port -> 1, faults -> 1.
    sa_std_url_parse: (urlPtr, urlLen, sOut, sCap, sLen,
                       hOut, hCap, hLen, pOut, pCap, pLen,
                       portOut) => {
      try {
        const url = suBytes(urlPtr, urlLen).toString("latin1");
        let spi = -1;
        {
          let i = 0;
          while (i + 2 < url.length &&
                 !(url[i] === ":" && url[i + 1] === "/" &&
                   url[i + 2] === "/")) i++;
          if (i < url.length && url[i] === ":" &&
              i + 2 < url.length) spi = i;
        }
        if (!(spi > 0 && spi + 3 <= url.length)) return 1n;
        const scheme = url.slice(0, spi);
        const rest0 = url.slice(spi + 3);
        const sl = rest0.indexOf("/");
        const path = sl >= 0 ? rest0.slice(sl) : "/";
        const rest1 = sl >= 0 ? rest0.slice(0, sl) : rest0;
        const at = rest1.indexOf("@");
        const rest2 = at >= 0 ? rest1.slice(at + 1) : rest1;
        const dflt = scheme === "https" || scheme === "wss"
          ? 443 : 80;
        const parsePort = (s) => {
          let i = s.length > 0 && s[0] === "+" ? 1 : 0;
          let v = 0, digits = 0;
          for (; i < s.length; i++) {
            const ch = s[i];
            if (ch === "_") continue;
            if (ch < "0" || ch > "9") return null;
            digits++;
            v = v * 10 + (ch.charCodeAt(0) - 48);
            if (v > 65535) return null;
          }
          return digits > 0 ? v : null;
        };
        let host, port, valid;
        if (rest2.length > 0 && rest2[0] === "[") {
          const ci = rest2.indexOf("]");
          if (ci < 0) { host = ""; port = dflt; valid = false; }
          else {
            host = rest2.slice(1, ci);
            const after = rest2.slice(ci + 1);
            if (after === "") { port = dflt; valid = true; }
            else if (after[0] === ":") {
              const p = parsePort(after.slice(1));
              if (p === null) { port = dflt; valid = false; }
              else { port = p; valid = true; }
            } else { port = dflt; valid = true; }
          }
        } else {
          const ci = rest2.lastIndexOf(":");
          if (ci >= 0) {
            const p = parsePort(rest2.slice(ci + 1));
            host = rest2.slice(0, ci);
            if (p === null) { port = dflt; valid = false; }
            else { port = p; valid = true; }
          } else { host = rest2; port = dflt; valid = true; }
        }
        if (!valid || host === "") return 1n;
        const copyOut = (src, out, cap, lenPtr) => {
          const lenPresent = lenPtr !== undefined &&
            BigInt(lenPtr) !== 0n;
          if (lenPresent) storeU64(lenPtr, 0n);
          if (out !== undefined && BigInt(out) !== 0n) {
            const c = BigInt(cap);
            if (c >= 0n && BigInt(src.length) > c) return false;
            if (src.length > 0)
              writeMem(out, Buffer.from(src, "latin1"));
          }
          if (lenPresent) storeU64(lenPtr, BigInt(src.length));
          return true;
        };
        if (!copyOut(scheme, sOut, sCap, sLen)) return 9n;
        if (!copyOut(host, hOut, hCap, hLen)) return 9n;
        if (!copyOut(path, pOut, pCap, pLen)) return 9n;
        if (portOut !== undefined && BigInt(portOut) !== 0n)
          storeU32(portOut, port);
        return 0n;
      } catch { return 1n; }
    },
  });
}
export function makePureEnv(H) {
  const { memView, memU8 } = H;
  const S = {};
  const suI63 = (v) => {
    const b = BigInt(v);
    return b > -4611686018427387904n && b < 4611686018427387904n
      ? Number(b) : Number(BigInt.asIntN(63, b));
  };
  const suBytes = (ptr, len) => {
    const n = suI63(len);
    if (n <= 0) return Buffer.alloc(0);
    if (BigInt(ptr) === 0n) throw new Error("null ptr");
    return memView(ptr, n);
  };
  const suSpan = (ptr, len) => {
    const n = suI63(len);
    if (n <= 0) return [null, 0, 0];
    if (BigInt(ptr) === 0n) throw new Error("null ptr");
    const u = memU8();
    const off = Number(ptr);
    if (off < 0 || off + n > u.length) throw new Error("oob ptr");
    return [u, off, n];
  };
  const tmF64Text = (v) => {
    if (!Number.isFinite(v)) return null;
    const neg = Object.is(v, -0) || v < 0;
    const av = Math.abs(v);
    let etxt = null;
    for (let ndig = 1; ndig <= 17; ndig++) {
      const txt = av.toExponential(ndig - 1);
      if (Number(txt) === av) { etxt = txt; break; }
    }
    if (etxt === null) etxt = av.toExponential(16);
    const [mant, expS] = etxt.split("e");
    const exp10 = parseInt(expS, 10);
    let digits = mant.replace(".", "");
    while (digits.length > 1 && digits.endsWith("0"))
      digits = digits.slice(0, -1);
    const n = digits.length;
    let body;
    if (exp10 >= n - 1) body = digits + "0".repeat(exp10 - (n - 1));
    else if (exp10 >= 0)
      body = digits.slice(0, exp10 + 1) + "."
        + digits.slice(exp10 + 1);
    else body = "0." + "0".repeat(-exp10 - 1) + digits;
    return (neg ? "-" : "") + body;
  };
  Object.assign(S, { suI63, suBytes, suSpan, tmF64Text });
  const chunks = [
    [pureChunk0, [], "sa_std_http2_supported sa_std_http2_status_json sa_std_http2_constants_json sa_std_http2_get_default_settings_json sa_std_http2_sensitive_headers sa_std_http2_nghttp2_version_json sa_std_http2_buffer_data sa_std_http2_buffer_len sa_std_http2_buffer_free sa_std_http2_get_packed_settings sa_std_http2_get_unpacked_settings_json sa_std_http2_perform_server_handshake sa_std_quic_supported sa_std_http3_supported sa_std_quic_capabilities_json sa_std_quic_constants_json sa_std_http3_constants_json sa_std_quic_buffer_data sa_std_quic_buffer_len sa_std_quic_buffer_free sa_std_quic_endpoint_create sa_std_http3_session_create sa_std_quic_endpoint_destroy sa_std_quic_conn_close sa_std_http3_session_destroy sa_std_quic_client_connect sa_std_quic_server_listen sa_std_quic_server_poll sa_std_quic_conn_poll sa_std_quic_server_accept sa_std_quic_conn_handshake_completed sa_std_quic_stream_open sa_std_quic_stream_write sa_std_quic_stream_read sa_std_http3_stream_read sa_std_http3_session_bind sa_std_http3_submit_request sa_std_http3_server_next_request sa_std_http3_request_field sa_std_http3_submit_response sa_std_http3_response_status sa_std_ws_accept_key sa_std_ws_frame_parse sa_std_ws_unmask sa_std_ws_frame_build sa_std_ws_frame_build_unmasked sa_std_ws_client_supported sa_std_ws_client_status_json sa_std_ws_client_buffer_data sa_std_ws_client_buffer_len sa_std_ws_client_buffer_free"],
    [pureChunk1, [], "sa_cookie_last_error sa_cookie_parse_set_cookie sa_cookie_new sa_cookie_free sa_cookie_name sa_cookie_value sa_cookie_domain sa_cookie_path sa_cookie_serialize sa_cookie_serialize_pair sa_cookie_expires sa_cookie_max_age sa_cookie_flags sa_cookie_same_site sa_cookie_is_host_only sa_cookie_set_domain sa_cookie_set_path sa_cookie_set_expires sa_cookie_set_max_age sa_cookie_clear_expiry sa_cookie_set_secure sa_cookie_set_http_only sa_cookie_set_partitioned sa_cookie_set_same_site sa_cookie_is_expired sa_cookie_domain_match sa_cookie_path_match sa_cookie_header_pair_count sa_cookie_header_pair_at sa_cookie_jar_new sa_cookie_jar_free sa_cookie_jar_set_policy sa_cookie_jar_policy sa_cookie_jar_store sa_cookie_jar_header sa_cookie_jar_count sa_cookie_jar_at sa_cookie_jar_clear sa_cookie_jar_evict_expired sa_cookie_jar_save sa_cookie_jar_load sa_cookie_jar_request_header sa_cookie_jar_store_response"],
    [pureChunk2, [], "sa_std_tui_supported sa_std_tui_create sa_std_tui_destroy sa_std_tui_resize sa_std_tui_size sa_std_tui_clear sa_std_tui_invalidate sa_std_tui_set_cell sa_std_tui_write_text sa_std_tui_render sa_std_tui_feed sa_std_tui_enter sa_std_tui_leave sa_std_tui_flush sa_std_tui_poll_event"],
    [pureChunk3, [], "sa_ts_available sa_ts_parser_new sa_ts_parser_free sa_ts_parser_set_language sa_ts_parse sa_ts_tree_free sa_ts_tree_root sa_ts_tree_sexp sa_ts_node_free sa_ts_node_type sa_ts_node_text sa_ts_node_byte_range sa_ts_node_child_count sa_ts_node_named_child_count sa_ts_node_child sa_ts_node_child_by_field sa_ts_node_parent sa_ts_node_is_named sa_ts_node_is_missing sa_ts_node_has_error sa_ts_node_start_point sa_ts_node_end_point sa_ts_query_new sa_ts_query_free sa_ts_query_pattern_count sa_ts_query_capture_count sa_ts_query_capture_name sa_ts_query_cursor_new sa_ts_query_cursor_free sa_ts_query_exec sa_ts_query_next_match sa_ts_query_match_capture sa_ts_tree_edit sa_ts_parse_incremental"],
    [pureChunk4, [], "sa_toml_parse sa_toml_new sa_toml_free sa_toml_last_error sa_toml_kind sa_toml_get_string sa_toml_get_datetime sa_toml_get_i64 sa_toml_get_f64 sa_toml_get_bool sa_toml_array_len sa_toml_table_len sa_toml_array_get_string sa_toml_array_get_i64 sa_toml_table_key_at sa_toml_set_string sa_toml_set_datetime sa_toml_array_push_string sa_toml_array_push_datetime sa_toml_set_i64 sa_toml_set_f64 sa_toml_set_bool sa_toml_array_push_i64 sa_toml_array_push_f64 sa_toml_array_push_bool sa_toml_set_table sa_toml_array_push_table sa_toml_remove sa_toml_stringify"],
    [pureChunk5, [], "sa_yaml_parse sa_yaml_parse_at sa_yaml_count_documents sa_yaml_free sa_yaml_last_error sa_yaml_kind sa_yaml_get_string sa_yaml_get_i64 sa_yaml_get_f64 sa_yaml_get_bool sa_yaml_array_len sa_yaml_table_len sa_yaml_array_get_string sa_yaml_array_get_i64 sa_yaml_table_key_at sa_yaml_new sa_yaml_set_string sa_yaml_array_push_string sa_yaml_set_i64 sa_yaml_set_f64 sa_yaml_set_bool sa_yaml_array_push_i64 sa_yaml_array_push_f64 sa_yaml_array_push_bool sa_yaml_set_null sa_yaml_set_table sa_yaml_array_push_null sa_yaml_array_push_table sa_yaml_remove sa_yaml_stringify sa_yaml_to_json"],
    [pureChunk6, [], "sa_regex_compile sa_regex_match sa_regex_group_ptr sa_regex_group_len sa_regex_group_start sa_regex_group_count sa_regex_free sa_regex_match_free sa_regex_match_all sa_regex_match_list_count sa_regex_match_list_at sa_regex_match_list_free sa_regex_replace sa_regex_replace_all sa_regex_buffer_data sa_regex_buffer_len sa_regex_buffer_free sa_regex_split sa_regex_split_count sa_regex_split_ptr sa_regex_split_len sa_regex_split_free sa_bytes_buffer_new sa_bytes_buffer_append sa_bytes_buffer_append_byte sa_bytes_buffer_data sa_bytes_buffer_len sa_bytes_buffer_clear sa_bytes_buffer_free"],
    [pureChunk7, [], "sa_str_utf8_char_count sa_str_utf8_validate sa_str_utf8_char_at sa_str_utf8_char_at_byte sa_str_utf8_lossy_next sa_str_utf8_char_range_at sa_string_index_stat sa_string_index_of sa_string_index_of_fold sa_string_index_rel sa_string_index_byte sa_str_trim_ascii_start_index sa_str_trim_ascii_end_len sa_str_is_ascii sa_parse_float sa_str_eq_ignore_ascii_case sa_string_last_index_of sa_string_last_byte sa_string_starts_with sa_string_ends_with sa_string_code_point_at"],
    [pureChunk8, [], "sa_ecdsa_p256_verify sa_ecdsa_p256_verify_prehashed sa_ecdsa_p256_sign sa_ecdsa_p256_public_key_from_spki"],
    [pureChunk9, [], "sa_aes_gcm_encrypt sa_aes_gcm_decrypt"],
    [pureChunk10, [8], "sa_ecdsa_signature_der_to_raw sa_ecdsa_signature_raw_to_der sa_ed25519_public_key sa_ed25519_public_key_from_spki sa_ed25519_sign sa_ed25519_verify sa_ed25519_seed_from_pkcs8 sa_crypto_random_bytes sa_crypto_timing_safe_equal"],
    [pureChunk11, [], "sa_bcrypt_hash sa_bcrypt_verify"],
    [pureChunk12, [8], "sa_hmac_sha1 sa_hmac_sha1_hex sa_hmac_sha256 sa_hmac_sha256_hex sa_sha1 sa_sha256 sa_sha384 sa_sha512 sa_md5 sa_hmac_sha512 sa_hkdf_sha256 sa_pbkdf2_hmac_sha256"],
    [pureChunk13, [8], "sa_rsa_pkcs1_verify sa_rsa_pkcs1_sign sa_x509_subject sa_x509_subject_cn sa_x509_spki sa_x509_public_key sa_x509_validity sa_unicode_normalize sa_rsa_jwk_to_spki sa_rsa_spki_to_jwk sa_rsa_oaep_sha256_decrypt sa_rsa_generate_keypair"],
    [pureChunk14, [], "sa_b64dec sa_b64dec_simd sa_hexdec sa_hexdec_simd sa_base64url_encode sa_base64url_decode sa_esc_html sa_pem_decode sa_mfind_u8 sa_mfind_u32 sa_std_url_parse"],
  ];
  const built = {};
  const done = new Set();
  const build = (idx) => {
    if (done.has(idx)) return;
    done.add(idx);
    const [fn, deps] = chunks[idx];
    for (const d of deps) build(d);
    fn(H, S, built);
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
  return new Proxy(built, {
    get(t, name) { return name in t ? t[name] : buildFor(name); },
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
}
