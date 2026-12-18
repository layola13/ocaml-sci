// TLS echo client harness for examples/tls_server.sa (unit 42b).
// Connects insecure with ALPN h2, sends "ping", expects echo.
// Usage: node tls_echo_client.mjs [port]
import tls from "node:tls";
const port = Number(process.argv[2] || 18444);
const sock = tls.connect({ host: "127.0.0.1", port,
  servername: "localhost", rejectUnauthorized: false,
  ALPNProtocols: ["h2", "http/1.1"] }, () => sock.write("ping"));
sock.on("data", (d) => { sock.end(); process.exit(d.toString() === "ping" ? 0 : 1); });
sock.on("error", () => process.exit(1));
setTimeout(() => process.exit(1), 10000);
