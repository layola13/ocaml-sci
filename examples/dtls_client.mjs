// DTLS example helper (unit 50): mode "write" materializes the
// cert/key files the server ctx_create reads; mode "client"
// spawns openssl s_client -dtls1_2, sends ping, expects the
// echo back, exits 0 on match.
import { writeFileSync } from "node:fs";
import { spawn } from "node:child_process";

const CERT = `-----BEGIN CERTIFICATE-----
MIIB2TCCAX+gAwIBAgIUe6ur2joOr4qr7pRc0AWEGIXFEVAwCgYIKoZIzj0EAwIw
MzELMAkGA1UEBhMCVVMxEDAOBgNVBAoMB3NhLXdhc20xEjAQBgNVBAMMCWxvY2Fs
aG9zdDAgFw0yNjEyMTgwNjE0MDlaGA8yMTI2MTEyNDA2MTQwOVowMzELMAkGA1UE
BhMCVVMxEDAOBgNVBAoMB3NhLXdhc20xEjAQBgNVBAMMCWxvY2FsaG9zdDBZMBMG
ByqGSM49AgEGCCqGSM49AwEHA0IABE5PIF7f7bTG8nd32lTj/9gil/mReP66CoKx
QGqQFqsnaxFF8EhKueDDMMV3+rKOJC9NmKRctbT9WYmIxKYgLYujbzBtMB0GA1Ud
DgQWBBQc3IEuHGM/axxh23tw5jiRLoybgTAfBgNVHSMEGDAWgBQc3IEuHGM/axxh
23tw5jiRLoybgTAaBgNVHREEEzARgglsb2NhbGhvc3SHBH8AAAEwDwYDVR0TAQH/
BAUwAwEB/zAKBggqhkjOPQQDAgNIADBFAiAKHy2W8Esid120N9deN7tzPljcwvIa
BTWjTTaejtBy+AIhAOD34GqVro9fJx+TnVLe0BiMnZVioB/ICGXffmp70n6R
-----END CERTIFICATE-----
`;
const KEY = `-----BEGIN PRIVATE KEY-----
MIGHAgEAMBMGByqGSM49AgEGCCqGSM49AwEHBG0wawIBAQQgbpFWybq2aFHUXMbg
AHFfJ+UBLDKWWxyQVKP6LV1l2RyhRANCAAROTyBe3+20xvJ3d9pU4//YIpf5kXj+
ugqCsUBqkBarJ2sRRfBISrngwzDFd/qyjiQvTZikXLW0/VmJiMSmIC2L
-----END PRIVATE KEY-----
`;

const [mode, port] = process.argv.slice(2);
if (mode === "write") {
  writeFileSync("/tmp/dtls50-cert.pem", CERT);
  writeFileSync("/tmp/dtls50-key.pem", KEY);
  process.exit(0);
}
const child = spawn("openssl", [
  "s_client", "-dtls1_2", "-connect", `127.0.0.1:${port}`,
  "-quiet", "-verify_quiet",
], { stdio: ["pipe", "pipe", "pipe"] });
let out = "";
const timer = setTimeout(() => { child.kill(); process.exit(2); }, 20000);
const sender = setInterval(() => child.stdin.write("ping\n"), 700);
child.stdout.on("data", (d) => {
  out += d.toString("utf8");
  if (out.includes("ping")) {
    clearTimeout(timer);
    clearInterval(sender);
    child.stdin.end();
    setTimeout(() => process.exit(0), 300);
  }
});
child.stderr.on("data", () => {});
child.on("error", () => process.exit(3));
child.on("exit", (code) => {
  if (!out.includes("ping")) process.exit(code === 0 ? 4 : code ?? 5);
});
