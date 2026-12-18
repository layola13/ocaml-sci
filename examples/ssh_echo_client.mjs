// SSH peer client for examples/ssh_server.sa (unit 43c).
// Modes: setup (write test keys), run (password auth: wrong
// then hunter2, exec, stdin ping, expect srv-out/srv-err),
// runkey (ed25519 keyfile auth, exec, expect srv-out2).
// Usage: node examples/ssh_echo_client.mjs <mode> [port]
import { createRequire } from "node:module";
import { writeKeys, KEY_DIR } from "./ssh_keys.mjs";
const require = createRequire(import.meta.url);
const ssh = require("../tools/wasm_ssh_bridge.cjs");
const b64 = (s) => Buffer.from(s).toString("base64");
const mode = process.argv[2] || "run";
const port = Number(process.argv[3] || 18446);
if (mode === "setup") {
  writeKeys();
  process.exit(0);
}
const conn = await ssh.handle({ op: "ssh_connect", host: "127.0.0.1", port });
if (conn.status !== 0) { console.error("connect", conn); process.exit(1); }
if (mode === "run") {
  const bad = await ssh.handle({ op: "ssh_auth_password", id: conn.id,
    user: b64("alice"), password: b64("wrong") });
  if (bad.status !== 4) { console.error("bad auth", bad); process.exit(1); }
  const ok = await ssh.handle({ op: "ssh_auth_password", id: conn.id,
    user: b64("alice"), password: b64("hunter2") });
  if (ok.status !== 0) { console.error("auth", ok); process.exit(1); }
} else {
  const ok = await ssh.handle({ op: "ssh_auth_keyfile", id: conn.id,
    user: b64("alice"), privPath: KEY_DIR + "/userkey", passphrase: "" });
  if (ok.status !== 0) { console.error("key auth", ok); process.exit(1); }
}
const ca = await ssh.handle({ op: "ssh_client_channel_open", id: conn.id });
if (ca.status !== 0) { console.error("channel", ca); process.exit(1); }
const ce = await ssh.handle({ op: "ssh_client_channel_exec", id: ca.id,
  command: b64("echo hi") });
if (ce.status !== 0) { console.error("exec", ce); process.exit(1); }
await ssh.handle({ op: "ssh_channel_write", id: ca.id, stream: 0,
  data: b64("ping") });
let got = "";
for (;;) {
  const r = await ssh.handle({ op: "ssh_channel_read", id: ca.id, cap: 4096 });
  if (r.status !== 0) break;
  const data = Buffer.from(r.data, "base64").toString();
  if (data === "") break;
  got += data;
}
await ssh.handle({ op: "ssh_channel_close", id: ca.id });
await ssh.handle({ op: "ssh_close", id: conn.id });
const want = mode === "run" ? "srv-out" : "srv-out2";
if (!got.includes(want)) { console.error("got", got); process.exit(1); }
console.log("client ok", got);
