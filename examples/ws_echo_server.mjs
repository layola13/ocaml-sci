// ws echo server for examples/ws_client.sa (unit 45b):
// 127.0.0.1:18445, echoes text/binary, ping->pong,
// "srvping" -> server ping + text "after", "bye" -> close frame.
import { createServer } from "node:http";
import { createHash } from "node:crypto";

const frame = (opcode, payload) => {
  const plen = payload.length;
  let hdr;
  if (plen < 126) hdr = Buffer.from([0x80 | opcode, plen]);
  else if (plen <= 0xffff) {
    hdr = Buffer.alloc(4);
    hdr[0] = 0x80 | opcode; hdr[1] = 126;
    hdr.writeUInt16BE(plen, 2);
  } else {
    hdr = Buffer.alloc(10);
    hdr[0] = 0x80 | opcode; hdr[1] = 127;
    hdr.writeBigUInt64BE(BigInt(plen), 2);
  }
  return Buffer.concat([hdr, payload]);
};

const srv = createServer((req, res) => { res.writeHead(426); res.end(); });
srv.on("upgrade", (req, sock) => {
  const key = req.headers["sec-websocket-key"];
  const accept = createHash("sha1")
    .update(key + "258EAFA5-E914-47DA-95CA-C5AB0DC85B11")
    .digest("base64");
  sock.write("HTTP/1.1 101 Switching Protocols\r\n"
    + "Upgrade: websocket\r\nConnection: Upgrade\r\n"
    + `sec-websocket-accept: ${accept}\r\n\r\n`);
  let buf = Buffer.alloc(0);
  sock.on("data", (chunk) => {
    buf = Buffer.concat([buf, chunk]);
    while (buf.length >= 2) {
      const b0 = buf[0], b1 = buf[1];
      const opcode = b0 & 0x0f;
      let plen = b1 & 0x7f, idx = 2;
      if (plen === 126) {
        if (buf.length < 4) return;
        plen = buf.readUInt16BE(2); idx = 4;
      } else if (plen === 127) {
        if (buf.length < 10) return;
        plen = Number(buf.readBigUInt64BE(2)); idx = 10;
      }
      const masked = !!(b1 & 0x80);
      const mask = masked ? buf.subarray(idx, idx + 4) : null;
      if (masked) idx += 4;
      if (buf.length < idx + plen) return;
      const payload = Buffer.from(buf.subarray(idx, idx + plen));
      if (mask) for (let i = 0; i < plen; i++) payload[i] ^= mask[i % 4];
      buf = buf.subarray(idx + plen);
      if (opcode === 9) sock.write(frame(10, payload));
      else if (opcode === 8) { sock.end(); return; }
      else if (opcode === 1 || opcode === 2) {
        const text = payload.toString("latin1");
        if (text === "srvping") {
          sock.write(frame(9, Buffer.from("p")));
          sock.write(frame(1, Buffer.from("after")));
        } else if (text === "bye") {
          sock.write(frame(8, Buffer.from([0x03, 0xe8])));
        } else sock.write(frame(opcode, payload));
      }
    }
  });
  sock.on("error", () => {});
});
srv.listen(18445, "127.0.0.1", () => console.log("listening"));
