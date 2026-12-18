// Fake MySQL/MariaDB server for examples/mysql_*.sa (unit 51):
// wire protocol v10, deterministic salt/version/conn-id, native +
// caching_sha2 auth (incl. switch / full-auth / bad-plugin /
// handshake-ERR modes), text + binary resultsets, prepare/execute
// with bind verification. Usage:
//   node examples/mysql_fake_server.mjs <port> <mode>
// mode: native | caching | switch | fullauth | badplugin | hserr
// Serves one connection, exits 0 on COM_QUIT / client close.
import net from "node:net";
import { createHash } from "node:crypto";

const port = Number(process.argv[2]);
const mode = process.argv[3] || "native";
const SALT = Buffer.from("12345678abcdefgh1234", "latin1"); // 20 bytes
const SALT2 = Buffer.from("ZYXWVUTS87654321zyxw", "latin1");
const PASSWORD = "secret";
const sha1 = (b) => createHash("sha1").update(b).digest();
const sha256 = (b) => createHash("sha256").update(b).digest();
const xor = (a, b) => Buffer.from(a.map((x, i) => x ^ b[i]));
function tokenFor(plugin, salt) {
  if (plugin === "mysql_native_password") {
    const s1 = sha1(PASSWORD), s2 = sha1(s1);
    return xor(s1, sha1(Buffer.concat([salt, s2])));
  }
  const s1 = sha256(PASSWORD), s2 = sha256(s1);
  return xor(s1, sha256(Buffer.concat([s2, salt])));
}

let seq = 0;
function packet(sock, payload) {
  const hdr = Buffer.alloc(4);
  hdr.writeUIntLE(payload.length, 0, 3);
  hdr[3] = seq & 0xff;
  seq = (seq + 1) & 0xff;
  sock.write(Buffer.concat([hdr, payload]));
}
const okPacket = (affected = 0, insert = 0, status = 2, warnings = 0) =>
  Buffer.concat([Buffer.from([0x00, affected, insert]),
                 Buffer.from([status & 0xff, status >> 8,
                              warnings & 0xff, warnings >> 8])]);
const eofPacket = (warnings = 0, status = 2) =>
  Buffer.from([0xfe, warnings & 0xff, warnings >> 8,
               status & 0xff, status >> 8]);
const errPacket = (errno, state, msg) => Buffer.concat([
  Buffer.from([0xff, errno & 0xff, errno >> 8, 0x23]),
  Buffer.from(state, "latin1"), Buffer.from(msg, "utf8")]);
const lenenc = (n) => n < 251 ? Buffer.from([n])
  : n < 65536 ? Buffer.from([0xfc, n & 0xff, n >> 8])
  : Buffer.from([0xfd, n & 0xff, (n >> 8) & 0xff, (n >> 16) & 0xff]);
const lenencStr = (s) => {
  const b = Buffer.isBuffer(s) ? s : Buffer.from(s, "utf8");
  return Buffer.concat([lenenc(b.length), b]);
};
function columnDef(name, type, flags = 0) {
  const fixed = Buffer.alloc(13);
  fixed[0] = 0x0c;
  fixed.writeUInt16LE(45, 1);          // charset
  fixed.writeUInt32LE(1024, 3);        // column length
  fixed[7] = type;
  fixed.writeUInt16LE(flags, 8);
  fixed[10] = 0;                        // decimals
  return Buffer.concat([
    lenencStr("def"), lenencStr(""), lenencStr("t"), lenencStr("t"),
    lenencStr(name), lenencStr(name), fixed]);
}
function textResult(sock, cols, rows, warnings = 0, status = 2) {
  packet(sock, lenenc(cols.length));
  for (const [name, type, flags] of cols) packet(sock, columnDef(name, type, flags));
  packet(sock, eofPacket());
  for (const row of rows)
    packet(sock, Buffer.concat(row.map((v) =>
      v === null ? Buffer.from([0xfb]) : lenencStr(v))));
  packet(sock, eofPacket(warnings, status));
}

const server = net.createServer((sock) => {
  let buf = Buffer.alloc(0);
  let stage = "auth";
  let plugin = mode === "caching" || mode === "fullauth" || mode === "switch"
    ? "caching_sha2_password"
    : mode === "badplugin" ? "sha256_password" : "mysql_native_password";
  seq = 0;
  if (mode === "hserr") {
    packet(sock, errPacket(1129, "HY000", "Host blocked"));
  } else {
    const caps = 0x1 | 0x4 | 0x8 | 0x200 | 0x2000 | 0x8000 | 0x80000;
    const hs = Buffer.concat([
      Buffer.from([10]), Buffer.from("8.0.0-fake\0", "latin1"),
      Buffer.from([0x92, 0x10, 0x00, 0x00]),            // conn id 4242
      SALT.subarray(0, 8), Buffer.from([0]),
      Buffer.from([caps & 0xff, (caps >> 8) & 0xff, 45,
                   2, 0, (caps >> 16) & 0xff, (caps >> 24) & 0xff, 21]),
      Buffer.alloc(10),
      SALT.subarray(8, 20), Buffer.from([0]),
      Buffer.from(plugin + "\0", "latin1"),
    ]);
    packet(sock, hs);
  }
  const fail = () => { sock.destroy(); server.close(); process.exit(3); };
  function handleCommand(payload) {
    const cmd = payload[0];
    if (cmd === 0x01) { sock.end(); server.close(); process.exit(0); }
    if (cmd === 0x0e) { packet(sock, okPacket()); return; }
    if (cmd === 0x03) {
      const sql = payload.subarray(1).toString("utf8");
      if (sql.startsWith("SELECT"))
        textResult(sock,
          [["id", 3, 0x20], ["name", 253, 0], ["score", 5, 0]],
          [["1", "alice", "1.5"], ["2", null, "-0.25"],
           ["4294967295", "bob", "0.10000000000000001"]], 1);
      else if (sql.startsWith("INSERT"))
        packet(sock, okPacket(3, 99, 2, 1));
      else if (sql.startsWith("MULTI")) {
        textResult(sock, [["x", 253, 0]], [["one"]], 0, 2 | 0x0008);
        packet(sock, okPacket(7, 0, 2, 0));
      } else if (sql.startsWith("LOCAL"))
        packet(sock, Buffer.concat([Buffer.from([0xfb]),
                                     Buffer.from("/etc/passwd")]));
      else if (sql.startsWith("EMPTY"))
        textResult(sock, [["e", 253, 0]], []);
      else
        packet(sock, errPacket(1064, "42000", "You have an error"));
      return;
    }
    if (cmd === 0x16) { // COM_STMT_PREPARE
      const head = Buffer.alloc(12);
      head[0] = 0x00;
      head.writeUInt32LE(77, 1);       // stmt id
      head.writeUInt16LE(7, 5);        // num columns
      head.writeUInt16LE(2, 7);        // num params
      packet(sock, head);
      packet(sock, columnDef("?", 253));
      packet(sock, columnDef("?", 253));
      packet(sock, eofPacket());
      for (const [n, t, f] of BIN_COLS) packet(sock, columnDef(n, t, f));
      packet(sock, eofPacket());
      return;
    }
    if (cmd === 0x17) { // COM_STMT_EXECUTE: verify binds
      let p = 1 + 4 + 1 + 4;
      const bitmap = payload[p]; p += 1;
      const newBound = payload[p]; p += 1;
      const types = [];
      if (newBound) {
        for (let i = 0; i < 2; i++) { types.push(payload.readUInt16LE(p)); p += 2; }
      }
      const i64 = (bitmap & 1) ? null : payload.readBigInt64LE(p);
      if (!(bitmap & 1)) p += 8;
      let bytes = null;
      if (!(bitmap & 2)) {
        const n = payload[p]; p += 1;
        bytes = payload.subarray(p, p + n); p += n;
      }
      if (i64 !== -1234567n || !bytes ||
          bytes.toString("latin1") !== "xy\0z" ||
          types[0] !== 8 || types[1] !== 253) {
        packet(sock, errPacket(9999, "HY000", "bind mismatch"));
        return;
      }
      binaryResult(sock);
      return;
    }
    if (cmd === 0x19) return; // COM_STMT_CLOSE: no reply
    fail();
  }
  const BIN_COLS = [["i", 3, 0], ["f", 5, 0], ["s", 253, 0],
                    ["dt", 12, 0], ["tm", 11, 0], ["d", 10, 0],
                    ["u", 8, 0x20]];
  function binaryResult(sock) {
    packet(sock, lenenc(BIN_COLS.length));
    for (const [n, t, f] of BIN_COLS) packet(sock, columnDef(n, t, f));
    packet(sock, eofPacket());
    // row 1: -7, 0.1, "héllo", 2026-12-18 17:30:05.123456,
    // -26:03:04.5, 2026-01-02, u64 max
    const row = [Buffer.from([0x00, 0x00, 0x00])]; // header + null bitmap
    const i32 = Buffer.alloc(4); i32.writeInt32LE(-7);
    const f64 = Buffer.alloc(8); f64.writeDoubleLE(0.1);
    const dt = Buffer.from([11, 0xea, 0x07, 12, 18, 17, 30, 5,
                            0x40, 0xe2, 0x01, 0x00]);
    const tm = Buffer.from([12, 1, 1, 0, 0, 0, 2, 3, 4,
                            0x20, 0xa1, 0x07, 0x00]);
    const d = Buffer.from([4, 0xea, 0x07, 1, 2]);
    const u = Buffer.alloc(8); u.writeBigUInt64LE(0xffffffffffffffffn);
    packet(sock, Buffer.concat([row[0], i32, f64,
      lenencStr("héllo"), dt, tm, d, u]));
    // row 2: all null (bitmap bits 2..8)
    packet(sock, Buffer.from([0x00, 0xfc, 0x01]));
    packet(sock, eofPacket(2, 2));
  }
  let lastSeq = 0;
  sock.on("data", (d) => {
    buf = Buffer.concat([buf, d]);
    for (;;) {
      if (buf.length < 4) return;
      const len = buf.readUIntLE(0, 3);
      if (buf.length < 4 + len) return;
      const payload = buf.subarray(4, 4 + len);
      seq = (buf[3] + 1) & 0xff;
      buf = buf.subarray(4 + len);
      if (stage === "auth") {
        if (mode === "hserr" || mode === "badplugin") fail();
        // parse handshake response: caps4 max4 charset1 reserved23
        let p = 32;
        const userEnd = payload.indexOf(0, p);
        const user = payload.subarray(p, userEnd).toString("latin1");
        p = userEnd + 1;
        const tokLen = payload[p]; p += 1;
        const tok = payload.subarray(p, p + tokLen); p += tokLen;
        if (user === "bad") {
          packet(sock, errPacket(1045, "28000", "Access denied"));
          stage = "cmd";
          continue;
        }
        if (!tok.equals(tokenFor(plugin, SALT))) fail();
        if (mode === "switch") {
          plugin = "mysql_native_password";
          packet(sock, Buffer.concat([
            Buffer.from([0xfe]),
            Buffer.from(plugin + "\0", "latin1"), SALT2,
            Buffer.from([0])]));
          stage = "switch";
          continue;
        }
        if (mode === "caching") {
          packet(sock, Buffer.from([0x01, 0x03]));
          packet(sock, okPacket());
        } else if (mode === "fullauth") {
          packet(sock, Buffer.from([0x01, 0x04]));
        } else packet(sock, okPacket());
        stage = "cmd";
        continue;
      }
      if (stage === "switch") {
        if (!payload.equals(tokenFor(plugin, SALT2))) fail();
        packet(sock, okPacket());
        stage = "cmd";
        continue;
      }
      lastSeq = seq;
      handleCommand(payload);
    }
  });
  sock.on("close", () => { server.close(); process.exit(0); });
  sock.on("error", () => { server.close(); process.exit(0); });
});
server.listen(port, "127.0.0.1");
setTimeout(() => process.exit(4), 60000);
