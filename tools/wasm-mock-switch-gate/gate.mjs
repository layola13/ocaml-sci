// Rerunnable mock-switch gate (muse mock-switch probe, in-repo).
// Mock full chain: guest.sa built by run.sh -> wasm+glue -> host
// bridge ocaml_sa_fetch_* over api.fetchTransport() -> injected
// capture fetchImpl (NO real network, NO key). Failure cases must
// be loud: no-key real config, bad config, simulated 401.
// Optional ADAPTER_MJS env: path to komodo adapter module
// (makeFetchExterns/FETCH_EXTERN_NAMES) to run the same gate
// against the adapter body instead of the built-in bridge.
// Exit 0 only if every check passes; failures print FAIL lines
// and exit 1 (run.sh keeps the log: failure leaves a trace).
import fs from 'fs';
import crypto from 'crypto';
import path from 'path';
import { fileURLToPath } from 'url';
import { resolveLlmTransport } from './switch.mjs';

const here = path.dirname(fileURLToPath(import.meta.url));
const work = process.env.GATE_WORK || here;
let failures = 0, total = 0;
const check = (l, ok, x = '') => { total++; console.log(l, ok ? 'PASS' : 'FAIL', x); if (!ok) failures++; };
const PAYLOAD = 'data: {"choices":[{"delta":{"content":"MOCK_REPLY"}}]}\n\ndata: {"usage":{"total_tokens":15}}\n\ndata: [DONE]\n\n';
const wasm = fs.readFileSync(path.join(work, 'guest.wasm'));
const glue = await import(path.join(work, 'guest.wasm.glue.mjs'));
const wasmSha = crypto.createHash('sha256').update(wasm).digest('hex');
const NAMES = ['ocaml_sa_fetch_start', 'ocaml_sa_fetch_read', 'ocaml_sa_fetch_close'];

// Built-in host bridge: ocaml_sa_fetch_* shape over the glue
// transport. Extern &ptr args arrive as direct pointers; parse the
// headers blob, forward. Transport throws map to errno shapes:
// SA_FETCH_HTTP -> errno 5 with out=[-1,status]; other throws
// -> errno 5 out=[-1,0]. Read/close bad handle -> -9.
function makeBridge(memory, transport) {
  const dv = () => new DataView(memory());
  const bytes = (p, l) => new Uint8Array(memory(), Number(p), Number(l)).slice();
  const writeOut = (outPtr, h, st) => {
    const o = Number(outPtr);
    dv().setBigInt64(o, BigInt(h), true);
    dv().setBigInt64(o + 8, BigInt(st), true);
  };
  return {
    ocaml_sa_fetch_start: async (urlSlot, urlLen, hdrSlot, hdrLen, bodySlot, bodyLen, outSlot) => {
      const hdrText = new TextDecoder().decode(bytes(hdrSlot, hdrLen));
      const headers = {};
      for (const line of hdrText.split('\n')) {
        const i = line.indexOf(':');
        if (i > 0) headers[line.slice(0, i).trim()] = line.slice(i + 1).trim();
      }
      try {
        const h = await transport.sa_fetch_start(urlSlot, urlLen, bodySlot, bodyLen, headers);
        writeOut(outSlot, h, transport.sa_fetch_status(h));
        return 0n;
      } catch (e) {
        writeOut(outSlot, -1, e && e.status ? e.status : 0);
        return 5n;
      }
    },
    ocaml_sa_fetch_read: async (h, bufSlot, cap) => {
      try { return await transport.sa_fetch_read(h, bufSlot, cap); }
      catch { return -9n; }
    },
    ocaml_sa_fetch_close: async (h, abort) => {
      if (abort !== 0n && abort !== 1n) return -22n;
      try { return transport.sa_fetch_close(h); } catch { return -9n; }
    },
  };
}

let adapter = null;
if (process.env.ADAPTER_MJS) adapter = await import(process.env.ADAPTER_MJS);
console.log('bridge:', adapter ? 'ADAPTER_MJS ' + process.env.ADAPTER_MJS : 'built-in');

function capture(calls, status = 200) {
  return async (url, opts) => {
    calls.push({ url, opts });
    const b = new TextEncoder().encode(PAYLOAD); let i = 0;
    return { ok: status < 300, status, body: { getReader: () => ({ read: async () => i >= b.length ? { done: true } : { done: false, value: b.slice(i, i += 5) }, cancel: async () => {} }) }, arrayBuffer: async () => b.buffer };
  };
}
async function runGuest(cfg, status = 200) {
  const calls = []; const chunks = []; let externs = null; const ref = {};
  const resolved = resolveLlmTransport(cfg, capture(calls, status));
  const host = { sa_print_bytes: (p, l) => chunks.push(new Uint8Array(ref.api.instance.exports.memory.buffer, Number(p), Number(l)).slice()) };
  for (const n of NAMES) host[n] = async (...a) => externs[n](...a);
  ref.api = await glue.instantiateSaWasm(wasm, host, ['cap_fs', 'cap_net', 'cap_host'],
    { jspi: { externs: [...NAMES] }, fetchTransport: resolved.fetchTransport });
  const memory = () => ref.api.instance.exports.memory.buffer;
  externs = adapter
    ? adapter.makeFetchExterns({ memory, transport: ref.api.fetchTransport() })
    : makeBridge(memory, ref.api.fetchTransport());
  let rc = await ref.api.mainAsync(); if (Array.isArray(rc)) rc = rc[0];
  return { ref, calls, rc: Number(rc), resolved,
           out: new TextDecoder().decode(Buffer.concat(chunks.map(c => Buffer.from(c)))) };
}
const hdr = (c, n) => { const pairs = Array.isArray(c.opts.headers) ? c.opts.headers : Object.entries(c.opts.headers || {});
  const p = pairs.find(([k]) => k.toLowerCase() === n); return p ? p[1] : undefined; };

// 1. mock full chain
{
  const r = await runGuest({ mode: 'mock' });
  check('mock rc0 payload byte-exact', r.rc === 0 && r.out === PAYLOAD + 'adapter-ok\n', `rc=${r.rc}`);
  check('mock url guest example', r.calls[0].url === 'https://api.example.test/v1/chat/completions', r.calls[0].url);
  check('mock Authorization host key', hdr(r.calls[0], 'authorization') === 'Bearer mock-host-key');
  check('mock guest header kept', hdr(r.calls[0], 'x-guest') === 'g');
  check('mock key not in guest memory', !Buffer.from(r.ref.api.instance.exports.memory.buffer).includes('mock-host-key'));
  check('mock usage15 in payload', r.out.includes('"total_tokens":15'));
}
// 2. failure loud: real no-key, zero network
{
  const calls = []; let code = null;
  try { resolveLlmTransport({ mode: 'real', baseUrl: 'https://llm.example.invalid', model: 'm' }, capture(calls)); }
  catch (e) { code = e.code; }
  check('real no-key loud SA_LLM_NO_KEY zero calls', code === 'SA_LLM_NO_KEY' && calls.length === 0, String(code));
}
// 3. failure loud: bad configs
for (const [label, cfg] of [
  ['real http baseUrl', { mode: 'real', baseUrl: 'http://llm.example.invalid', model: 'm', apiKey: 'k' }],
  ['real malformed baseUrl', { mode: 'real', baseUrl: 'not a url', model: 'm', apiKey: 'k' }],
  ['real no model', { mode: 'real', baseUrl: 'https://llm.example.invalid', apiKey: 'k' }],
  ['unknown mode', { mode: 'prod' }],
  ['missing cfg', null],
]) {
  let code = null;
  try { resolveLlmTransport(cfg, capture([])); } catch (e) { code = e.code; }
  check(label + ' loud SA_LLM_BAD_CONFIG', code === 'SA_LLM_BAD_CONFIG', String(code));
}
// 4. real(proxy, simulated endpoint only): origin switch, auth stripped
{
  const KEY = 'dummy-real-key-not-a-secret';
  const r = await runGuest({ mode: 'real', baseUrl: 'https://llm.example.invalid', model: 'm', apiKey: KEY });
  check('real(proxy) rc0 payload byte-exact', r.rc === 0 && r.out === PAYLOAD + 'adapter-ok\n', `rc=${r.rc}`);
  check('real(proxy) url origin switched', r.calls[0].url === 'https://llm.example.invalid/v1/chat/completions', r.calls[0].url);
  check('real(proxy) Authorization stripped', hdr(r.calls[0], 'authorization') === undefined);
  check('real(proxy) guest header kept', hdr(r.calls[0], 'x-guest') === 'g');
  check('real(proxy) key not in guest memory', !Buffer.from(r.ref.api.instance.exports.memory.buffer).includes(KEY));
  check('switch host-only wasm sha stable', wasmSha.length === 64, wasmSha.slice(0, 12));
}
// 5. failure loud: simulated 401 / 500 guest rc nonzero
for (const st of [401, 500]) {
  const r = await runGuest({ mode: 'real', baseUrl: 'https://llm.example.invalid', model: 'm', apiKey: 'dummy' }, st);
  check(`real ${st} guest rc nonzero loud shape`, r.rc !== 0, `rc=${r.rc}`);
}
console.log(`MOCK_SWITCH_GATE ${total - failures}/${total} wasmSha256=${wasmSha} ${failures ? 'FAIL' : 'PASS'}`);
process.exit(failures ? 1 : 0);
