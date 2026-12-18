// SSH peer server for examples/ssh_client.sa + ssh_sftp.sa
// (unit 43). Uses the wasm bridge SSH engine directly: exec
// sessions on 18444 (password hunter2 for alice, any ed25519
// key; exec replies stdout "out:<cmd>", stderr "err", exit 42),
// SFTP sessions on 18445 rooted at /tmp/sa-ssh43-root.
// Usage: node examples/ssh_echo_server.mjs
import { createRequire } from "node:module";
import { mkdirSync } from "node:fs";
import { writeKeys, KEY_DIR } from "./ssh_keys.mjs";
const require = createRequire(import.meta.url);
const ssh = require("../tools/wasm_ssh_bridge.cjs");
const b64 = (s) => Buffer.from(s).toString("base64");
writeKeys();
mkdirSync("/tmp/sa-ssh43-root/sub", { recursive: true });
async function authLoop(id) {
  for (;;) {
    const an = await ssh.handle({ op: "ssh_auth_next", id });
    if (an.status !== 0) return false;
    const secret = Buffer.from(an.secret, "base64").toString();
    const ok = an.kind === 2 || secret === "hunter2";
    await ssh.handle({ op: ok ? "ssh_auth_accept" : "ssh_auth_deny", id });
    if (ok && (an.kind === 1 || an.state === 1)) return true;
  }
}
async function execServer() {
  const listen = await ssh.handle({ op: "ssh_listen", addr: "127.0.0.1",
    port: 18444, hostkeyPath: KEY_DIR + "/hostkey" });
  if (listen.status !== 0) throw new Error("listen exec failed");
  console.log("listening exec 18444");
  for (;;) {
    const acc = await ssh.handle({ op: "ssh_accept", id: listen.id });
    if (acc.status !== 0) continue;
    (async () => {
      try {
        if (!await authLoop(acc.id)) return;
        const ca = await ssh.handle({ op: "ssh_channel_accept", id: acc.id });
        const ce = await ssh.handle({ op: "ssh_channel_exec", id: acc.id });
        const cmd = Buffer.from(ce.command, "base64").toString();
        await ssh.handle({ op: "ssh_channel_write", id: ca.id, stream: 0,
          data: b64("out:" + cmd) });
        await ssh.handle({ op: "ssh_channel_write", id: ca.id, stream: 1,
          data: b64("err") });
        await ssh.handle({ op: "ssh_channel_send_exit", id: ca.id, code: 42 });
        await ssh.handle({ op: "ssh_channel_close", id: ca.id });
      } catch {}
      await ssh.handle({ op: "ssh_server_close", id: acc.id });
    })();
  }
}
async function sftpServer() {
  const listen = await ssh.handle({ op: "ssh_listen", addr: "127.0.0.1",
    port: 18445, hostkeyPath: KEY_DIR + "/hostkey" });
  if (listen.status !== 0) throw new Error("listen sftp failed");
  console.log("listening sftp 18445");
  for (;;) {
    const acc = await ssh.handle({ op: "ssh_accept", id: listen.id });
    if (acc.status !== 0) continue;
    (async () => {
      try {
        if (!await authLoop(acc.id)) return;
        await ssh.handle({ op: "ssh_sftp_serve", id: acc.id,
          root: "/tmp/sa-ssh43-root" });
      } catch {}
      await ssh.handle({ op: "ssh_server_close", id: acc.id });
    })();
  }
}
execServer();
sftpServer();
