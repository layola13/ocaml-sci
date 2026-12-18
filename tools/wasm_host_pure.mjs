// Pure host surface for tools/wasm_run.mjs (wasm unit 29):
// http2 pure surface (unit 10b) + quic/http3 missing-library
// surface (unit 10d), split out of wasm_net_host.mjs so a
// program calling only these names does not parse the 190KB
// net host. Loaded lazily on first call (unit 18 mechanism);
// probe-buffer state is core-owned (H.probe*) so handles from
// the net http2 client_request read back through buffer_* here.
import { createHash } from "node:crypto";
import { readSync, writeSync } from "node:fs";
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
export function makePureEnv(H) {
  const { memBytes, memStr, hostAlloc, storeU32, storeU64,
          probeAlloc, probeEntry, probeDelete, writeMem } = H;
  const env = {};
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
  return env;
}
