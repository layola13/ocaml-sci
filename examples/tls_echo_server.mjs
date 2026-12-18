// TLS echo server harness for examples/tls_client.sa (unit 42).
// Self-signed localhost cert (CA:TRUE, SAN DNS:localhost +
// IP:127.0.0.1); same PEM embedded in the example for
// add_ca_memory verification. Usage: node tls_echo_server.mjs [port]
import tls from "node:tls";
const cert = `-----BEGIN CERTIFICATE-----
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
const key = `-----BEGIN PRIVATE KEY-----
MIGHAgEAMBMGByqGSM49AgEGCCqGSM49AwEHBG0wawIBAQQgbpFWybq2aFHUXMbg
AHFfJ+UBLDKWWxyQVKP6LV1l2RyhRANCAAROTyBe3+20xvJ3d9pU4//YIpf5kXj+
ugqCsUBqkBarJ2sRRfBISrngwzDFd/qyjiQvTZikXLW0/VmJiMSmIC2L
-----END PRIVATE KEY-----
`;
const port = Number(process.argv[2] || 18443);
const srv = tls.createServer({ cert, key, ALPNProtocols: ["h2", "http/1.1"] },
  (sock) => { sock.on("data", (d) => sock.write(d)); sock.on("error", () => {}); });
srv.listen(port, "127.0.0.1", () => console.log("listening", port));
