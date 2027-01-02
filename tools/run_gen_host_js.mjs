// run_gen_host_js: byte-IO shim only. All generator logic and
// templates live in tools/gen_host_js.rt, compiled rt->sla->sa->js
// to gen_host_js.logic.mjs by build-rt.sh. This file only reads
// main.rt + host/pc.rt, feeds bytes to the RT program, and writes
// host.mjs when the RT program succeeds.
import { readFileSync, writeFileSync } from 'node:fs';
import { dirname, join, resolve } from 'node:path';
import { fileURLToPath } from 'node:url';
import * as gen from './gen_host_js.logic.mjs';

const dir = resolve(process.argv[2]);
const root = dirname(dirname(fileURLToPath(import.meta.url)));
const files = [readFileSync(join(dir, 'main.rt')), readFileSync(join(root, 'host/pc.rt'))];
const out = [];
gen.sa_set_host('io_read_byte', ([file, idx]) => {
  const buf = files[Number(file)];
  const i = Number(idx);
  return BigInt(buf && i >= 0 && i < buf.length ? buf[i] : -1);
});
gen.sa_set_host('io_write_byte', ([b]) => { out.push(Number(b) & 255); return 0n; });
gen.sa_set_host('io_err_byte', ([b]) => { process.stderr.write(String.fromCharCode(Number(b) & 255)); return 0n; });
const rc = gen.generate();
if (rc > 0) process.exit(rc);
writeFileSync(join(dir, 'host.mjs'), Buffer.from(out));
console.log(`gen_host_js.rt: ${dir.split('/').at(-1)}/host.mjs ${-rc} externs`);
