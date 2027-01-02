// run_gen_js: byte-IO shim only. All generator logic lives in
// tools/gen_js.rt, compiled rt->sla->sa->js to gen_js.logic.mjs by
// build-rt.sh. This file only reads main.rt + host/pc.rt, feeds
// bytes to the RT program, and writes logic.mjs on success.
import { readFileSync, writeFileSync } from 'node:fs';
import { dirname, join, resolve } from 'node:path';
import { fileURLToPath } from 'node:url';
import * as gen from './gen_js.logic.mjs';

const dir = resolve(process.argv[2]);
const root = dirname(dirname(fileURLToPath(import.meta.url)));
const files = [readFileSync(join(dir, 'main.rt')), readFileSync(join(root, 'host/pc.rt'))];
const out = [];
gen.sa_set_host('io_read8', ([file, idx]) => {
  const buf = files[Number(file)];
  const i = Number(idx);
  let v = 0n;
  for (let k = 7; k >= 0; k--) v = (v << 8n) | BigInt(buf && i + k < buf.length ? buf[i + k] : 255);
  return v;
});
gen.sa_set_host('io_len', ([file]) => BigInt(files[Number(file)].length));
gen.sa_set_host('io_write_byte', ([b]) => { out.push(Number(b) & 255); return 0n; });
gen.sa_set_host('io_err_byte', ([b]) => { process.stderr.write(String.fromCharCode(Number(b) & 255)); return 0n; });
const rc = gen.generate();
if (rc !== 0) { console.error(`gen_js.rt: FAILED rc=${rc}, logic.mjs not written`); process.exit(rc); }
writeFileSync(join(dir, 'logic.mjs'), Buffer.from(out));
console.log(`gen_js.rt: ${dir.split('/').at(-1)}/logic.mjs ${out.length} bytes, direct PlayCanvas calls, no wrapper`);
