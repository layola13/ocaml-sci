// Fake PostgreSQL wire-v3 server for pg examples (unit 54).
// Speaks just enough of the protocol, deterministically, and
// verifies client bytes (startup packet, clear/md5/scram auth,
// simple-query SQL, Parse/Bind/Execute/Close shapes) the way
// lib/interp.ml sends them. Modes (argv: port mode):
//   clear    AuthCleartextPassword, password "secret"
//   md5      AuthMD5Password, fixed salt
//   scram    SCRAM-SHA-256, fixed salt/iterations/server nonce
//   badscram scram with a wrong server-final signature
//   badmech  SASL offering only SCRAM-SHA-256-PLUS (-> 8)
//   gss      AuthGSS code 7 (-> 8)
//   autherr  ErrorResponse during auth (-> 12)
//   tailerr  ErrorResponse in startup tail (-> 12)
// After auth, simple/extended query behavior is keyed by SQL
// text (see handleQuery / handleParse). One connection, then
// exit 0 on Terminate or socket close; exit 3 on any verify
// failure (examples reap and check the code).
import net from "node:net";
import { createHash, createHmac, pbkdf2Sync } from "node:crypto";

const port = Number(process.argv[2]);
const mode = process.argv[3] || "clear";
const USER = "alice", PASSWORD = "secret", DB = "app";
const VERSION = "16.2-fake";
let failed = false;
const fail = (msg) => {
  console.error("pg_fake_server:", msg);
  failed = true;
};
const msg = (kind, body) => {
  const head = Buffer.alloc(5);
  head[0] = kind.charCodeAt(0);
  head.writeUInt32BE(body.length + 4, 1);
  return Buffer.concat([head, body]);
};
const cstr = (s) => Buffer.from(s + "\0", "latin1");
const u32 = (v) => { const b = Buffer.alloc(4); b.writeUInt32BE(v >>> 0); return b; };
const u16 = (v) => { const b = Buffer.alloc(2); b.writeUInt16BE(v); return b; };
const errResp = (sev, code, m, det) => msg("E", Buffer.concat([
  Buffer.from("S", "latin1"), cstr(sev),
  Buffer.from("V", "latin1"), cstr(sev),
  Buffer.from("C", "latin1"), cstr(code),
  Buffer.from("M", "latin1"), cstr(m),
  ...(det ? [Buffer.from("D", "latin1"), cstr(det)] : []),
  Buffer.from([0]),
]));
const ready = (txn) => msg("Z", Buffer.from(txn, "latin1"));
const rowDesc = (cols) => msg("T", Buffer.concat([
  u16(cols.length),
  ...cols.map(([name, oid]) => Buffer.concat([
    cstr(name), u32(0), u16(0), u32(oid), u16(0xffff), u32(0xffffffff),
    u16(0),
  ])),
]));
const dataRow = (cells) => msg("D", Buffer.concat([
  u16(cells.length),
  ...cells.map((c) => c === null ? u32(0xffffffff)
    : Buffer.concat([u32(Buffer.byteLength(c)), Buffer.from(c, "utf8")])),
]));
const cmdComplete = (tag) => msg("C", cstr(tag));

const server = net.createServer((sock) => {
  let buf = Buffer.alloc(0);
  let stage = "startup";
  let scram = null;
  let txn = "I";
  const stmts = new Map(); // name -> sql
  let portal = null;       // {stmt, params}
  let skipUntilSync = false; // extended-protocol error recovery
  const send = (...parts) => sock.write(Buffer.concat(parts));
  const authOkTail = () => {
    send(msg("R", u32(0)),
         msg("S", Buffer.concat([cstr("server_version"), cstr(VERSION)])),
         msg("S", Buffer.concat([cstr("client_encoding"), cstr("UTF8")])),
         msg("K", Buffer.concat([u32(4242), u32(987654)])),
         ready(txn));
    stage = "query";
  };
  // Simple-query behavior keyed by SQL text.
  const handleQuery = (sql) => {
    if (sql === "select 1") {
      send(rowDesc([["n", 23], ["s", 25], ["b", 16], ["f", 701]]),
           dataRow(["42", "hello", "t", "2.5"]),
           dataRow([null, "", "f", "Infinity"]),
           dataRow(["-7", "  padded  ", "x", "nan-ish"]),
           cmdComplete("SELECT 3"), ready(txn));
    } else if (sql === "insert") {
      send(cmdComplete("INSERT 0 5"), ready(txn));
    } else if (sql === "update") {
      send(cmdComplete("UPDATE 12"), ready(txn));
    } else if (sql === "empty") {
      send(msg("I", Buffer.alloc(0)), ready(txn));
    } else if (sql === "begin") {
      txn = "T";
      send(cmdComplete("BEGIN"), ready(txn));
    } else if (sql === "boom") {
      txn = txn === "T" ? "E" : txn;
      send(errResp("ERROR", "42601", "syntax error at or near \"boom\"",
                   "detail here"),
           ready(txn));
    } else if (sql === "rollback") {
      txn = "I";
      send(cmdComplete("ROLLBACK"), ready(txn));
    } else if (sql === "multi") {
      // two result sets in one simple query: last one wins
      send(rowDesc([["a", 23]]), dataRow(["1"]),
           cmdComplete("SELECT 1"),
           rowDesc([["b", 25]]), dataRow(["two"]), dataRow(["2"]),
           cmdComplete("SELECT 2"), ready(txn));
    } else if (sql === "notice") {
      send(msg("N", Buffer.concat([
             Buffer.from("S", "latin1"), cstr("NOTICE"),
             Buffer.from("M", "latin1"), cstr("hi there"),
             Buffer.from([0])])),
           msg("A", Buffer.concat([u32(4242), cstr("chan"), cstr("pay")])),
           msg("S", Buffer.concat([cstr("server_version"),
                                   cstr(VERSION)])),
           rowDesc([["n", 23]]), dataRow(["9"]),
           cmdComplete("SELECT 1"), ready(txn));
    } else if (sql === "weird") {
      // unknown message kind: client must poison the conn
      send(msg("?", Buffer.from("junk", "latin1")), ready(txn));
    } else if (sql === "drop") {
      sock.destroy();
    } else {
      fail("unexpected SQL: " + JSON.stringify(sql));
      send(errResp("ERROR", "XX000", "unexpected sql"), ready(txn));
    }
  };
  const handleParse = (name, sql) => {
    if (sql === "badprep") {
      send(errResp("ERROR", "42P01", "relation \"badprep\" does not exist",
                   ""));
      skipUntilSync = true;
      return;
    }
    stmts.set(name, sql);
    send(msg("1", Buffer.alloc(0)));
  };
  const paramCount = (sql) =>
    sql === "prep4" ? 4 : sql === "prep0" ? 0 : 2;
  const handleDescribeStmt = (name) => {
    const sql = stmts.get(name);
    if (sql === undefined) {
      send(errResp("ERROR", "26000", "prepared statement missing", ""));
      return;
    }
    const n = paramCount(sql);
    const oids = [20, 25, 701, 16].slice(0, n);
    send(msg("t", Buffer.concat([u16(n), ...oids.map(u32)])));
    if (sql === "prep0")
      send(rowDesc([["n", 23]]));
    else
      send(msg("n", Buffer.alloc(0)));
  };
  const handleBind = (body) => {
    let i = 0;
    const rdCstr = () => {
      const j = body.indexOf(0, i);
      const s = body.subarray(i, j).toString("latin1");
      i = j + 1;
      return s;
    };
    const portalName = rdCstr();
    const stmtName = rdCstr();
    if (portalName !== "") fail("portal name not empty");
    const nFmt = body.readUInt16BE(i); i += 2;
    if (nFmt !== 0) fail("param format codes not 0");
    const n = body.readUInt16BE(i); i += 2;
    const params = [];
    for (let k = 0; k < n; k++) {
      const len = body.readInt32BE(i); i += 4;
      if (len === -1) params.push(null);
      else {
        params.push(body.subarray(i, i + len).toString("latin1"));
        i += len;
      }
    }
    const nResFmt = body.readUInt16BE(i); i += 2;
    if (nResFmt !== 0) fail("result format codes not 0");
    if (i !== body.length) fail("bind trailing bytes");
    portal = { stmt: stmtName, params };
    send(msg("2", Buffer.alloc(0)));
  };
  const handleExecute = () => {
    const sql = stmts.get(portal.stmt);
    const want = {
      prep2: ["42", "hello"],
      prep4: ["-7", null, "0.10000000000000001", "t"],
      prep0: [],
      preperr: ["1", "x"],
    }[sql];
    if (!want) { fail("execute unknown stmt sql " + sql); return; }
    if (JSON.stringify(portal.params) !== JSON.stringify(want))
      fail(`bind params ${JSON.stringify(portal.params)} != ` +
           JSON.stringify(want));
    if (sql === "preperr") {
      send(errResp("ERROR", "23505", "duplicate key", "Key exists."));
    } else if (sql === "prep0") {
      send(rowDesc([["n", 23]]), dataRow(["7"]),
           cmdComplete("SELECT 1"));
    } else {
      send(cmdComplete("INSERT 0 1"));
    }
  };
  const onFrontend = (kind, body) => {
    if (stage === "auth") {
      if (kind !== "p") { fail("expected password msg, got " + kind); return; }
      if (mode === "clear") {
        if (body.toString("latin1") !== PASSWORD + "\0")
          fail("clear password mismatch");
        authOkTail();
      } else if (mode === "md5") {
        const salt = Buffer.from([1, 2, 3, 4]);
        const hex = (parts) => {
          const h = createHash("md5");
          for (const p of parts) h.update(p);
          return h.digest("hex");
        };
        const want = "md5" + hex([
          Buffer.from(hex([Buffer.from(PASSWORD), Buffer.from(USER)]),
                      "latin1"), salt]) + "\0";
        if (body.toString("latin1") !== want) fail("md5 response mismatch");
        authOkTail();
      } else if (mode === "scram" || mode === "badscram") {
        if (!scram) {
          // SASLInitialResponse
          const nul = body.indexOf(0);
          const mech = body.subarray(0, nul).toString("latin1");
          if (mech !== "SCRAM-SHA-256") fail("mech " + mech);
          const len = body.readInt32BE(nul + 1);
          const first = body.subarray(nul + 5, nul + 5 + len)
            .toString("latin1");
          const m = /^n,,n=alice,r=([A-Za-z0-9+/=]+)$/.exec(first);
          if (!m) { fail("client-first " + first); return; }
          const salt = Buffer.from("0123456789abcdef", "latin1");
          const serverFirst =
            `r=${m[1]}SERVERNONCE,s=${salt.toString("base64")},i=4096`;
          scram = { bare: first.slice(3), serverFirst, salt };
          send(msg("R", Buffer.concat([
            u32(11), Buffer.from(serverFirst, "latin1")])));
        } else {
          const final = body.toString("latin1");
          const m = /^c=biws,r=([A-Za-z0-9+/=]+SERVERNONCE),p=([A-Za-z0-9+/=]+)$/
            .exec(final);
          if (!m) { fail("client-final " + final); return; }
          const salted = pbkdf2Sync(PASSWORD, scram.salt, 4096, 32,
                                    "sha256");
          const clientKey = createHmac("sha256", salted)
            .update("Client Key").digest();
          const storedKey = createHash("sha256").update(clientKey).digest();
          const authMsg = `${scram.bare},${scram.serverFirst},` +
                          `c=biws,r=${m[1]}`;
          const clientSig = createHmac("sha256", storedKey)
            .update(authMsg).digest();
          const proof = Buffer.from(
            clientKey.map((x, i) => x ^ clientSig[i]));
          if (proof.toString("base64") !== m[2])
            fail("scram proof mismatch");
          const serverKey = createHmac("sha256", salted)
            .update("Server Key").digest();
          let sig = createHmac("sha256", serverKey)
            .update(authMsg).digest();
          if (mode === "badscram") sig = Buffer.alloc(32, 9);
          send(msg("R", Buffer.concat([
            u32(12), Buffer.from("v=" + sig.toString("base64"), "latin1")])));
          authOkTail();
        }
      }
      return;
    }
    // stage query
    if (skipUntilSync && kind !== "S" && kind !== "X") return;
    if (kind === "Q") {
      const sql = body.subarray(0, body.length - 1).toString("latin1");
      handleQuery(sql);
    } else if (kind === "P") {
      let i = 0;
      const rd = () => {
        const j = body.indexOf(0, i);
        const s = body.subarray(i, j).toString("latin1");
        i = j + 1;
        return s;
      };
      const name = rd(), sql = rd();
      const nTypes = body.readUInt16BE(i);
      if (nTypes !== 0) fail("parse param types not 0");
      handleParse(name, sql);
    } else if (kind === "D") {
      const what = String.fromCharCode(body[0]);
      const name = body.subarray(1, body.length - 1).toString("latin1");
      if (what === "S") handleDescribeStmt(name);
      else if (what === "P") {
        const sql = stmts.get(portal.stmt);
        if (sql === "prep0") send(rowDesc([["n", 23]]));
        else send(msg("n", Buffer.alloc(0)));
      } else fail("describe " + what);
    } else if (kind === "B") {
      handleBind(body);
    } else if (kind === "E") {
      const name = body.subarray(0, body.indexOf(0)).toString("latin1");
      const maxRows = body.readUInt32BE(body.indexOf(0) + 1);
      if (name !== "" || maxRows !== 0) fail("execute shape");
      handleExecute();
    } else if (kind === "C") {
      const what = String.fromCharCode(body[0]);
      const name = body.subarray(1, body.length - 1).toString("latin1");
      if (what !== "S") fail("close " + what);
      stmts.delete(name);
      send(msg("3", Buffer.alloc(0))); // CloseComplete
    } else if (kind === "S") {
      skipUntilSync = false;
      send(ready(txn));
    } else if (kind === "X") {
      sock.end();
    } else {
      fail("unexpected frontend kind " + kind);
    }
  };
  sock.on("data", (chunk) => {
    buf = Buffer.concat([buf, chunk]);
    for (;;) {
      if (stage === "startup") {
        if (buf.length < 4) return;
        const len = buf.readUInt32BE(0);
        if (buf.length < len) return;
        const body = buf.subarray(4, len);
        buf = buf.subarray(len);
        const proto = body.readUInt32BE(0);
        if (proto !== 196608) fail("startup protocol " + proto);
        const kv = {};
        let i = 4;
        while (i < body.length && body[i] !== 0) {
          const kEnd = body.indexOf(0, i);
          const k = body.subarray(i, kEnd).toString("latin1");
          const vEnd = body.indexOf(0, kEnd + 1);
          kv[k] = body.subarray(kEnd + 1, vEnd).toString("latin1");
          i = vEnd + 1;
        }
        if (kv.user !== USER || kv.database !== DB ||
            kv.client_encoding !== "UTF8" ||
            kv.application_name !== "sa_std_pg")
          fail("startup kv " + JSON.stringify(kv));
        stage = "auth";
        if (mode === "clear") send(msg("R", u32(3)));
        else if (mode === "md5")
          send(msg("R", Buffer.concat([u32(5),
                                       Buffer.from([1, 2, 3, 4])])));
        else if (mode === "scram" || mode === "badscram")
          send(msg("R", Buffer.concat([
            u32(10), cstr("SCRAM-SHA-256"), Buffer.from([0])])));
        else if (mode === "badmech")
          send(msg("R", Buffer.concat([
            u32(10), cstr("SCRAM-SHA-256-PLUS"), Buffer.from([0])])));
        else if (mode === "gss") send(msg("R", u32(7)));
        else if (mode === "autherr")
          send(errResp("FATAL", "28P01",
                       "password authentication failed", ""));
        else if (mode === "tailerr") {
          send(msg("R", u32(0)),
               errResp("FATAL", "3D000", "database does not exist", ""));
        } else fail("unknown mode " + mode);
        continue;
      }
      if (buf.length < 5) return;
      const len = buf.readUInt32BE(1);
      if (buf.length < len + 1) return;
      const kind = String.fromCharCode(buf[0]);
      const body = buf.subarray(5, len + 1);
      buf = buf.subarray(len + 1);
      onFrontend(kind, body);
    }
  });
  sock.on("close", () => {
    server.close();
    process.exit(failed ? 3 : 0);
  });
  sock.on("error", () => {});
});
server.listen(port, "127.0.0.1");
