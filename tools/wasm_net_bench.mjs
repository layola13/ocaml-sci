// wasm unit 90: net bridge startup / hot-path bench.
// In-process against tools/wasm_net_bridge.mjs rpc: cold first rpc
// (worker boot), steady rpc round trip (unknown op = pure bridge
// cost), unix_pair ping-pong + bulk throughput, tcp loopback
// ping-pong, udp loopback ping-pong. Medians of per-op samples.
import { startBridge, rpc } from "./wasm_net_bridge.mjs";

const med = (xs) => xs.slice().sort((a, b) => a - b)[xs.length >> 1];
const p90 = (xs) => xs.slice().sort((a, b) => a - b)[Math.floor(xs.length * 0.9)];
function report(label, xs, unit = "ms") {
  console.log(`${label}\tmedian ${med(xs).toFixed(3)}${unit} p90 ${p90(xs).toFixed(3)}${unit} n=${xs.length}`);
}
function timed(fn, n) {
  const xs = [];
  for (let i = 0; i < n; i++) {
    const t = performance.now(); fn(i); xs.push(performance.now() - t);
  }
  return xs;
}

// cold: spawn -> first rpc answer (worker isolate boot + parse)
let t = performance.now();
startBridge();
rpc({ op: "__bench_noop" });
console.log(`cold_first_rpc\t${(performance.now() - t).toFixed(1)}ms`);

// steady rpc round trip, no socket work in the worker
report("rpc_noop", timed(() => rpc({ op: "__bench_noop" }), 200));

// unix pair ping-pong: write 64B left, read right, write back, read
const pair = rpc({ op: "unix_pair" });
const msg64 = Buffer.alloc(64, 0x61).toString("base64");
const pingpong = (a, b, data, max) => () => {
  rpc({ op: "write", id: a, data });
  rpc({ op: "read", id: b, max });
  rpc({ op: "write", id: b, data });
  rpc({ op: "read", id: a, max });
};
report("unix_pingpong64_4rpc", timed(pingpong(pair.left, pair.right, msg64, 64), 100));

// bulk: 1 MiB in 64 KiB writes, drain after (bridge chunk cap 1MiB
// payload incl base64, host chunks at 1MiB raw -> here 64KiB ops)
const chunk = Buffer.alloc(65536, 0x62).toString("base64");
{
  const xs = [];
  for (let r = 0; r < 10; r++) {
    const t0 = performance.now();
    for (let i = 0; i < 16; i++) rpc({ op: "write", id: pair.left, data: chunk });
    let got = 0;
    while (got < 16 * 65536) {
      const resp = rpc({ op: "read", id: pair.right, max: 262144 });
      got += Buffer.from(resp.data, "base64").length;
    }
    xs.push(performance.now() - t0);
  }
  report("unix_bulk_1MiB_64Kops", xs);
  console.log(`unix_bulk_MBps\t${(1048576 / (med(xs) / 1000) / 1048576).toFixed(1)}`);
}
// single 512 KiB write+read pair (base64 payload ~683 KiB < SAB)
const big = Buffer.alloc(524288, 0x63).toString("base64");
report("unix_write_read512K", timed(() => {
  rpc({ op: "write", id: pair.left, data: big });
  let got = 0;
  while (got < 524288)
    got += Buffer.from(rpc({ op: "read", id: pair.right, max: 524288 }).data, "base64").length;
}, 10));

// tcp loopback
const srv = rpc({ op: "listen", host: "127.0.0.1", port: 0 });
const cli = rpc({ op: "connect", host: "127.0.0.1", port: srv.local.port });
const acc = rpc({ op: "accept", id: srv.id });
report("tcp_pingpong64_4rpc", timed(pingpong(cli.id, acc.id, msg64, 64), 100));

// udp loopback
const u1 = rpc({ op: "udp_bind", host: "127.0.0.1", port: 0 });
const u2 = rpc({ op: "udp_bind", host: "127.0.0.1", port: 0 });
const a1 = u1.local, a2 = u2.local;
const probe = rpc({ op: "udp_send", id: u1.id, host: a2.address, port: a2.port, data: msg64 });
if (probe.error) console.log(`udp_pingpong64_4rpc\tskipped (${probe.error} sandbox)`);
else {
  rpc({ op: "udp_recv", id: u2.id, max: 64 }, 3000);
  report("udp_pingpong64_4rpc", timed(() => {
    rpc({ op: "udp_send", id: u1.id, host: a2.address, port: a2.port, data: msg64 });
    rpc({ op: "udp_recv", id: u2.id, max: 64 });
    rpc({ op: "udp_send", id: u2.id, host: a1.address, port: a1.port, data: msg64 });
    rpc({ op: "udp_recv", id: u1.id, max: 64 });
  }, 100));
}
process.exit(0);
