#!/usr/bin/env node
// Run an ocaml-sci build-wasm module under Node.
// Host contract (docs/WASM.md): imports from "env", memory exported as
// "memory", pointers/i64 values cross the boundary as BigInt, f64 as
// Number. Fallible exports return [status, payload]; exit code is the
// status when non-zero, else the payload (interp/asm convention).
// Usage: node tools/wasm_run.mjs prog.wasm [exportName]
import { readFileSync, writeFileSync } from "node:fs";
import { createRequire, enableCompileCache } from "node:module";
// Unit 88b startup: completeness rounds grew the lazy host files
// (pure 309KB / net 276KB / ext 199KB; first import 11-12ms each).
// V8 compile cache turns repeat parses into cache hits (~4-8ms
// measured on pure/ext programs). Enabled before any lazy require;
// this file's own parse is already paid. Cache dir under tmpdir
// (WASM_COMPILE_CACHE_DIR overrides, WASM_COMPILE_CACHE=0 opts
// out; NODE_COMPILE_CACHE already set also wins). Failures are
// swallowed: cache is an optimization, never a requirement.
if (process.env.WASM_COMPILE_CACHE !== "0" &&
    !process.env.NODE_COMPILE_CACHE &&
    typeof enableCompileCache === "function") {
  try {
    const os = createRequire(import.meta.url)("node:os");
    const dir = process.env.WASM_COMPILE_CACHE_DIR ||
      `${os.tmpdir()}/ocaml-sci-wasm-ccache`;
    enableCompileCache(dir);
  } catch { /* no cache, plain parse */ }
}
// Unit 18 startup: net host (4754 lines, ~13ms parse), zlib and os
// load lazily on first use; a hello-class program pays none of it.
// require(esm) loads the .mjs net host synchronously at first net
// call, which is the only point the wasm side can observe it.
// Unit 100: env-gated startup phase timing (WASM_STARTUP_TIMING=1
// prints phase ms to stderr; off = one env check + no-op calls).
// t0 is process start; "boot+parse" therefore covers node本体
// boot plus this file's parse/eval up to here.
const TIMING = process.env.WASM_STARTUP_TIMING === "1";
const tPhase = (label) => {
  if (TIMING)
    console.error(`[startup] ${label} ${(process.uptime() * 1000).toFixed(2)}ms`);
};
tPhase("boot+parse");
const require = createRequire(import.meta.url);
let zlib = null, osMod = null;
const Z = () => (zlib ??= require("node:zlib"));
const OS = () => (osMod ??= require("node:os"));
let fsMod = null;
const FS = () => (fsMod ??= require("node:fs"));
// unit 39: fs file handle registry, core-owned so the ext fs
// family and the net host send_file share handles
const fsFiles = new Map(); // handle -> {fd, path}

const path = process.argv[2];
let entry = "main";
let progArgs = [];
{
  const rest = process.argv.slice(3);
  const dd = rest.indexOf("--");
  if (dd >= 0) {
    if (dd > 0) entry = rest[0];
    progArgs = rest.slice(dd + 1);
  } else if (rest.length > 0) entry = rest[0];
}
if (!path) {
  console.error("usage: wasm_run.mjs prog.wasm [exportName]");
  process.exit(2);
}
const bytes = readFileSync(path);
tPhase("read-wasm");
let memory = null;
let heapGlobal = null;
let table = null;
// Host-side allocation for argv strings / fs buffers: grow memory,
// write at the old end, then bump the exported heap global past the
// region so program alloc never overwrites it. Leaked on free.
const hostAlloc = (buf) => {
  const oldPages = memory.buffer.byteLength / 65536;
  const needPages = Math.max(1, Math.ceil((buf.length + 16) / 65536));
  memory.grow(needPages);
  const ptr = oldPages * 65536 + 16;
  memU8().set(buf, ptr);
  const end = BigInt(ptr + buf.length + 16) & ~15n;
  if (heapGlobal && heapGlobal.value < end) heapGlobal.value = end;
  return BigInt(ptr);
};
let argvPtrs = null;
const buildArgv = () => {
  if (argvPtrs) return argvPtrs;
  argvPtrs = [path, ...progArgs].map((a) =>
    hostAlloc(Buffer.concat([Buffer.from(a, "utf8"), Buffer.from([0])])));
  return argvPtrs;
};
const fsBuffers = new Map(); // ptr(BigInt) -> length
const fsErr = (e) => {
  noteErrno(e);
  return e.code === "ENOENT" ? 3n : e.code === "EACCES" || e.code === "EPERM" ? 4n
  : e.code === "EINVAL" ? 1n : e.code === "EBADF" ? 2n
  : e.code === "ENOMEM" ? 5n : 6n;
};
// interp last_errno_state (units 78c/81d): raw errno of
// the most recent failing sa_fd_* / sa_fs_* call (interp
// fs_err_code notes every Unix_error), 0 until first
// failure, successes do not clear.
let lastErrno = 0n;
const ERRNO_OF = { EPERM: 1, ENOENT: 2, EINTR: 4, EIO: 5, EBADF: 9,
  ECHILD: 10, EAGAIN: 11, ENOMEM: 12, EACCES: 13, EFAULT: 14,
  EBUSY: 16, EEXIST: 17, EXDEV: 18, ENODEV: 19, ENOTDIR: 20,
  EISDIR: 21, EINVAL: 22, ENFILE: 23, EMFILE: 24, EFBIG: 27,
  ENOSPC: 28, ESPIPE: 29, EROFS: 30, EPIPE: 32, ENAMETOOLONG: 36,
  ENOSYS: 38, ENOTEMPTY: 39, ELOOP: 40, EOPNOTSUPP: 95,
  EAFNOSUPPORT: 97, EADDRINUSE: 98, EADDRNOTAVAIL: 99,
  ECONNRESET: 104, ETIMEDOUT: 110, ECONNREFUSED: 111 };
const noteErrno = (e) => {
  if (e && typeof e.code === "string")
    lastErrno = BigInt(ERRNO_OF[e.code] ?? 5);
};
const memBytes = (ptr, len) =>
  Buffer.from(new Uint8Array(memory.buffer, Number(ptr), Number(len)));
const memStr = (ptr, len) => memBytes(ptr, len).toString("utf8");
// unit 98c: zero-copy Buffer view over wasm memory for audited
// read-only immediate consumers (pure suBytes string scans).
// NOT a memBytes replacement: the view aliases live memory and
// detaches on memory.grow, so retaining/mutating callers must
// keep the copying memBytes. Out-of-bounds throws like the
// Uint8Array constructor in memBytes.
const memView = (ptr, len) =>
  Buffer.from(memory.buffer, Number(ptr), Number(len));
// unit 98c: cached whole-memory views, rebuilt only when
// memory.grow swaps the buffer (identity check). Constructing
// a Uint8Array/DataView per host call measured 55ns+ on this
// machine, on top of the ~14ns wasm->JS boundary.
let u8CacheBuf = null, u8Cache = null;
const memU8 = () => {
  const b = memory.buffer;
  if (b !== u8CacheBuf) { u8CacheBuf = b; u8Cache = new Uint8Array(b); }
  return u8Cache;
};
let dvCacheBuf = null, dvCache = null;
const memDV = () => {
  const b = memory.buffer;
  if (b !== dvCacheBuf) { dvCacheBuf = b; dvCache = new DataView(b); }
  return dvCache;
};
const sleepMs = (ms) => {
  if (ms > 0) Atomics.wait(new Int32Array(new SharedArrayBuffer(4)), 0, 0, ms);
  return 0n;
};

// ---- unit 6 host surface (interp stub semantics) ----
let nextHandle = 1;
const handles = new Map();      // id -> string (fmt/hash/ui/mp buffers)
const storeU64 = (ptr, v) =>
  memDV().setBigUint64(Number(ptr), BigInt(v), true);
const storeU32 = (ptr, v) =>
  memDV().setUint32(Number(ptr), Number(v) >>> 0, true);
const loadU64 = (ptr) =>
  memDV().getBigUint64(Number(ptr), true);
const loadU32 = (ptr) =>
  memDV().getUint32(Number(ptr), true);
const writeOut = (value, out, cap, lenPtr) => {
  const buf = Buffer.isBuffer(value) ? value : Buffer.from(value, "utf8");
  storeU64(lenPtr, BigInt(buf.length));
  if (Number(cap) < buf.length) return 9n;
  if (buf.length) memU8().set(buf, Number(out));
  return 0n;
};
const callEntry = (idx, ...args) => {
  const fn = table?.get(Number(idx));
  if (typeof fn !== "function") return null;
  return fn(...args);
};
const fmtHandle = (text) => {
  const h = nextHandle++;
  handles.set(h, text);
  return BigInt(h);
};
// interp finish_std / std_last_error_state (unit 57: core-owned so
// ext time family and net sa_std_* share one state, as in interp)
let stdLastError = 0n;
const finishStd = (code) => { stdLastError = BigInt(code); return BigInt(code); };
const getStdLastError = () => stdLastError;
let noteAllocSize = null; // ext realloc bookkeeping, set on ext load
const hostMalloc = (n) => {
  const len = Math.max(0, Number(n));
  const p = hostAlloc(Buffer.alloc(len));
  noteAllocSize?.(p, len);
  return p;
};
const modstate = new Map();
const tlCells = new Map(); // unit 71d thread_local cells
const tdScalars = []; // unit 87e test debug scalars
const panicArithmeticOverflow = () => { // unit 99b: Panic 9001
  FS().writeSync(2, "PANIC: code=9001 arithmetic overflow\n");
  throw { __wasm_exit: 169 };
};
const numChecked = (r) => { // unit 83d checked i64 arithmetic
  if (r > 9223372036854775807n || r < -9223372036854775808n)
    panicArithmeticOverflow();
  return r;
};
const envXdgHome = (key, subdir) => {
  const v = process.env[key];
  if (v) return fmtHandle(v);
  const home0 = process.env.HOME;
  if (home0 === undefined) return 0n;
  const home = home0 === "" ? "/" : home0;
  return fmtHandle(home.endsWith("/") ? home + subdir
                                      : home + "/" + subdir);
};
const envXdgDirs = (key, dflt) => fmtHandle(process.env[key] || dflt);
// unit 74c: interp json_escape_str, byte-wise over the
// UTF-8 encoding (control bytes -> \u00xx lowercase hex)
const jsonEscapeStr = (s) => {
  let out = '"';
  for (const b of Buffer.from(s, "utf8")) {
    if (b === 0x22) out += '\\"';
    else if (b === 0x5c) out += "\\\\";
    else if (b === 0x0a) out += "\\n";
    else if (b === 0x0d) out += "\\r";
    else if (b === 0x09) out += "\\t";
    else if (b < 0x20) out += "\\u" + b.toString(16).padStart(4, "0");
    else out += String.fromCharCode(b);
  }
  return out + '"';
};
// unit 74d: interp parse_json_string_array port; returns
// array of JS strings (UTF-8 decoded) or null. \u escapes
// encode as UTF-8 bytes in interp; lone surrogates keep
// their code point (3-byte form), mirrored via Buffer.
const parseJsonStringArray = (s) => {
  const n = s.length;
  let pos = 0;
  const skipWs = () => {
    while (pos < n && " \t\n\r".includes(s[pos])) pos++;
  };
  const parseString = () => {
    if (pos >= n || s[pos] !== '"') return null;
    pos++;
    const bytes = [];
    let ok = true, closed = false;
    while (ok && !closed && pos < n) {
      const c = s[pos];
      if (c === '"') { pos++; closed = true; }
      else if (c === "\\") {
        pos++;
        if (pos >= n) ok = false;
        else {
          const e = s[pos];
          if (e === '"') bytes.push(0x22);
          else if (e === "\\") bytes.push(0x5c);
          else if (e === "/") bytes.push(0x2f);
          else if (e === "b") bytes.push(8);
          else if (e === "f") bytes.push(12);
          else if (e === "n") bytes.push(10);
          else if (e === "r") bytes.push(13);
          else if (e === "t") bytes.push(9);
          else if (e === "u") {
            if (pos + 4 >= n) ok = false;
            else {
              const hex = s.slice(pos + 1, pos + 5);
              if (!/^[0-9a-fA-F]+$/.test(hex)) ok = false;
              else {
                let cp = parseInt(hex, 16);
                pos += 4;
                if (cp >= 0xd800 && cp <= 0xdbff &&
                    pos + 6 < n && s[pos + 1] === "\\" &&
                    s[pos + 2] === "u") {
                  const hex2 = s.slice(pos + 3, pos + 7);
                  const cp1 = /^[0-9a-fA-F]+$/.test(hex2)
                    ? parseInt(hex2, 16) : -1;
                  if (cp1 >= 0xdc00 && cp1 <= 0xdfff) {
                    pos += 6;
                    cp = 0x10000 + ((cp - 0xd800) << 10) +
                      (cp1 - 0xdc00);
                  }
                }
                for (const b of Buffer.from(
                  String.fromCodePoint(cp), "utf8")) bytes.push(b);
                // lone surrogate: fromCodePoint gives U+FFFD;
                // interp emits the 3-byte form of cp itself
                if (cp >= 0xd800 && cp <= 0xdfff) {
                  bytes.splice(bytes.length - 3, 3,
                    0xe0 | (cp >> 12),
                    0x80 | ((cp >> 6) & 0x3f),
                    0x80 | (cp & 0x3f));
                }
              }
            }
          } else ok = false;
          pos++;
        }
      } else {
        for (const b of Buffer.from(c, "utf8")) bytes.push(b);
        pos++;
      }
    }
    return ok && closed
      ? Buffer.from(bytes).toString("utf8") : null;
  };
  skipWs();
  if (pos >= n || s[pos] !== "[") return null;
  pos++;
  skipWs();
  const acc = [];
  for (;;) {
    if (pos < n && s[pos] === "]") { pos++; return acc; }
    const item = parseString();
    if (item === null) return null;
    acc.push(item);
    skipWs();
    if (pos < n && s[pos] === ",") { pos++; skipWs(); }
    else if (pos < n && s[pos] === "]") { pos++; return acc; }
    else return null;
  }
};
const envCmdlineArgs = () => {
  let raw = "";
  try { raw = FS().readFileSync("/proc/self/cmdline", "utf8"); }
  catch { raw = ""; }
  return raw.split("\0").filter((x) => x !== "");
};
const envTarget = {
    sa_print_bytes(ptr, len) { process.stdout.write(memBytes(ptr, len)); },
    // unit 39: sys_exit mirrors interp Exit_exn(code); unwind via a
    // sentinel so stdout flushes before the process exit code is set
    sys_exit(code) { throw { __wasm_exit: Number(code) }; },
    sa_sys_exit(code) { throw { __wasm_exit: Number(code) }; },
    // assert_eq family (unit 65b; interp Panic_exn(code,
    // "assert_eq")): equal -> void; unequal -> stderr
    // "PANIC: code=%d assert_eq" + exit 128+(code&0x7f),
    // mirroring bin/main.ml Panic_exn handling. _at file/line/
    // col args ignored, as in interp. code truncated to OCaml
    // int (63-bit) for both print and exit computation.
    // unit 87a: interp host probe, always 0 (not bun)
    sa_host_is_bun: () => 0n,
    // unit 87e: test debug scalar sink (interp keeps
    // newest 16 (name, value), faults swallowed, void)
    // + fallible value constructor (status 0, payload
    // the raw i64 arg).
    sa_test_debug_i64(name, nlen, v) {
      try {
        const n = Number(BigInt.asIntN(63, BigInt(nlen)));
        const s = n <= 0 ? "" : memStr(name, BigInt(n));
        tdScalars.unshift([s, BigInt(v)]);
        if (tdScalars.length > 16) tdScalars.length = 16;
      } catch {}
    },
    sa_test_fallible_i32_value(v) { return [0n, BigInt(v)]; },
    sa_assert_eq_i64(actual, expected, code) {
      if (BigInt(actual) === BigInt(expected)) return;
      const c = BigInt.asIntN(63, BigInt(code));
      FS().writeSync(2, `PANIC: code=${c} assert_eq\n`);
      throw { __wasm_exit: 128 + Number(c & 0x7fn) };
    },
    sa_assert_eq_i64_at(actual, expected, code) {
      return envTarget.sa_assert_eq_i64(actual, expected, code);
    },
    // checked i64 arithmetic (unit 83d; interp raises
    // Panic_exn(9001, "arithmetic overflow") on overflow,
    // mirrored as stderr + exit 128+(9001&0x7f)=169).
    // Exact BigInt result range-checked against i64,
    // same verdicts as interp's branchy checks.
    sa_num_add_checked(a, b) {
      return numChecked(BigInt(a) + BigInt(b));
    },
    sa_num_sub_checked(a, b) {
      return numChecked(BigInt(a) - BigInt(b));
    },
    sa_num_mul_checked(a, b) {
      return numChecked(BigInt(a) * BigInt(b));
    },
    // unit 99b: overflow sink for the emitter-intrinsic
    // checked arithmetic; never returns (stderr + exit 169,
    // same Panic 9001 shape as the host implementations).
    sa_panic_arithmetic_overflow() {
      panicArithmeticOverflow();
    },
    sys_print(ptr, len) { process.stdout.write(memBytes(ptr, len)); },
    sa_std_println(ptr, len) {
      process.stdout.write(memBytes(ptr, len));
      process.stdout.write("\n");
      return 0n;
    },
    sa_time_unix_s: () => BigInt(Math.floor(Date.now() / 1000)),
    sa_time_unix_ms: () => BigInt(Date.now()),
    sa_time_unix_ns: () => BigInt(Date.now()) * 1000000n,
    sa_time_instant_ns: () => process.hrtime.bigint(),
    sa_time_sleep_ms: (ms) => sleepMs(Number(ms)),
    sa_time_sleep_ns: (ns) => sleepMs(Number(ns) / 1e6),
    sa_env_has(ptr, len) {
      const key = memStr(ptr, len);
      if (key === "" || key.includes("\0") || key.includes("=")) return 1n;
      return key in process.env ? 0n : 3n;
    },
    sa_env_set_var(kptr, klen, vptr, vlen) {
      const key = memStr(kptr, klen);
      if (key === "" || key.includes("\0") || key.includes("=")) return 1n;
      process.env[key] = memStr(vptr, vlen);
      return 0n;
    },
    sa_env_remove_var(ptr, len) {
      const key = memStr(ptr, len);
      if (key === "" || key.includes("\0") || key.includes("=")) return 1n;
      delete process.env[key];
      return 0n;
    },
    // env get/home (unit 74a; interp env_lookup over
    // env_overrides + Unix.getenv; host process.env is the
    // shared state set/remove above mutate, same observable
    // lookup). get: empty/NUL/'=' key or absent -> 0, else
    // fmt handle (empty value -> len-0 handle, not 0).
    // home_dir: HOME absent -> 0, else handle verbatim
    // (empty HOME -> len-0 handle). len<=0 reads empty key.
    sa_env_get(ptr, len) {
      const key = Number(len) <= 0 ? "" : memStr(ptr, len);
      if (key === "" || key.includes("\0") || key.includes("=")) return 0n;
      const v = process.env[key];
      return v === undefined ? 0n : fmtHandle(v);
    },
    sa_env_home_dir() {
      const v = process.env.HOME;
      return v === undefined ? 0n : fmtHandle(v);
    },
    // env temp/set_current_dir (unit 74b; interp pick chain
    // TMPDIR>TMP>TEMP>"/tmp", empty values skipped;
    // Unix.chdir, any failure -> 3). len<=0 reads empty
    // path (chdir "" fails -> 3, as interp).
    sa_env_temp_dir() {
      for (const k of ["TMPDIR", "TMP", "TEMP"]) {
        const v = process.env[k];
        if (v) return fmtHandle(v);
      }
      return fmtHandle("/tmp");
    },
    sa_env_set_current_dir(ptr, len) {
      const path = Number(len) <= 0 ? "" : memStr(ptr, len);
      try { process.chdir(path); return 0n; } catch { return 3n; }
    },
    // env argc/args_json (unit 74c; interp reads
    // /proc/self/cmdline, splits NUL, drops empties).
    // Host reads its own cmdline the same way: argv names
    // the host image (node+wasm_run.mjs+prog.wasm here,
    // interp binary+run+file under interp), same shape,
    // different text by construction. JSON escaping
    // mirrors interp json_escape_str byte-wise.
    sa_env_argc() { return BigInt(envCmdlineArgs().length); },
    sa_env_args_json() {
      return fmtHandle("[" + envCmdlineArgs()
        .map(jsonEscapeStr).join(",") + "]");
    },
    // env vars_json/join_paths_json (unit 74d; interp
    // json_kv_array over environment+overrides, host
    // process.env entries in insertion order; join parses
    // a JSON string array with interp parse_json_string_
    // array, invalid or NUL part -> 0, else ':'-joined
    // handle; trailing text after ']' ignored, as interp)
    sa_env_vars_json() {
      const parts = Object.entries(process.env).map(([k, v]) =>
        `{"key":${jsonEscapeStr(k)},"value":${jsonEscapeStr(v)}}`);
      return fmtHandle("[" + parts.join(",") + "]");
    },
    sa_env_join_paths_json(ptr, len) {
      const input = Number(len) <= 0 ? "" : memStr(ptr, len);
      const parts = parseJsonStringArray(input);
      if (parts === null || parts.some((x) => x.includes("\0")))
        return 0n;
      return fmtHandle(parts.join(":"));
    },
    // env split_paths_json (unit 81d; interp
    // split_keep_empty on ':' then json_string_array:
    // empty input -> [""], leading/trailing/double ':'
    // keep empty parts; no try in interp, so null/bad ptr
    // len > 0 throws through, crash mirror. Input is
    // UTF-8 decoded like the rest of the env family:
    // non-UTF-8 bytes do not round-trip, disclosed.)
    sa_env_split_paths_json(ptr, len) {
      const n = Number(BigInt.asIntN(63, BigInt(len)));
      if (n > 0 && BigInt(ptr) === 0n)
        throw new Error("sa_env_split_paths_json null ptr");
      const input = n <= 0 ? "" : memStr(ptr, BigInt(n));
      return fmtHandle("[" + input.split(":")
        .map(jsonEscapeStr).join(",") + "]");
    },
    // env_xdg family (unit 59b; interp env_xdg_home/env_xdg_dirs):
    // result is an fmt handle (fmt_buffer_data/len/free read it,
    // same table as interp fmt_buffers). Non-empty XDG var wins
    // verbatim; home dirs fall back to $HOME + subdir (HOME unset
    // returns 0, HOME="" joins as "/"+subdir, trailing slash on
    // HOME not doubled); dirs fall back to the interp defaults.
    // Env state is process.env, shared with set/remove above
    // (interp env_overrides; same observable lookup). Values are
    // JS strings: non-UTF-8 env bytes do not round-trip.
    sa_env_xdg_data_home_dir: () => envXdgHome("XDG_DATA_HOME", ".local/share"),
    sa_env_xdg_config_home_dir: () => envXdgHome("XDG_CONFIG_HOME", ".config"),
    sa_env_xdg_state_home_dir: () => envXdgHome("XDG_STATE_HOME", ".local/state"),
    sa_env_xdg_cache_home_dir: () => envXdgHome("XDG_CACHE_HOME", ".cache"),
    sa_env_xdg_data_dirs: () =>
      envXdgDirs("XDG_DATA_DIRS", "/usr/local/share/:/usr/share/"),
    sa_env_xdg_config_dirs: () => envXdgDirs("XDG_CONFIG_DIRS", "/etc/xdg"),
    // env_current family (unit 68a; interp Unix.getcwd /
    // readlink /proc/self/exe, failure -> empty handle, never
    // 0). Handles share the fmt table. current_exe names the
    // host process image (node here, the interp binary under
    // interp): same shape, different path by construction.
    sa_env_current_dir() {
      let s = "";
      try { s = process.cwd(); } catch { s = ""; }
      return fmtHandle(s);
    },
    sa_env_current_exe() {
      let s = "";
      try { s = FS().readlinkSync("/proc/self/exe"); } catch { s = ""; }
      return fmtHandle(s);
    },
    // env_buffer trio (unit 63a; interp fmt_buffers table, same
    // Map as fmt_buffer_*/env_xdg handles): data intern ptr or
    // 0 when absent, len 0 when absent, free always 0 (absent,
    // 0 and negative handles included; interp Hashtbl.remove).
    // Returned ptr is a fresh hostAlloc (interp intern cache;
    // contents/length equal).
    sa_env_buffer_data(h) {
      const v = handles.get(Number(h));
      return v === undefined ? 0n
        : hostAlloc(Buffer.isBuffer(v) ? v : Buffer.from(v, "utf8"));
    },
    sa_env_buffer_len(h) {
      const v = handles.get(Number(h));
      return BigInt(v === undefined ? 0
        : Buffer.isBuffer(v) ? v.length : Buffer.byteLength(v));
    },
    sa_env_buffer_free(h) { handles.delete(Number(h)); return 0n; },
    // io std handles (unit 78a/b; interp constants 1/2/3,
    // the same handle space io_read/io_write check)
    sa_io_stdin() { return 1n; },
    sa_io_stdout() { return 2n; },
    sa_io_stderr() { return 3n; },
    // io_close (unit 78b; interp: handles 1..3 return 0,
    // anything else 2; no stream is actually closed)
    sa_io_close(h) {
      const hh = BigInt.asIntN(63, BigInt(h));
      return hh >= 1n && hh <= 3n ? 0n : 2n;
    },
    // io_flush (unit 78c; interp constant 0, args ignored)
    sa_io_flush() { return 0n; },
    // fd_close (unit 78c; interp Unix.close on the raw OS
    // fd, 0 on success, -1 with raw errno in last_errno on
    // failure). The argument is a raw OS fd exactly as
    // interp; host handle numbers from into_raw are not OS
    // fds (std_fd disclosure), so closing one of those
    // closes whatever OS fd shares the number.
    sa_fd_close(fd) {
      try { FS().closeSync(Number(BigInt.asIntN(63, BigInt(fd)))); return 0n; }
      catch (e) { noteErrno(e); return -1n; }
    },
    // fd_read/fd_write (unit 78d; interp single Unix.read /
    // Unix.write on the raw OS fd, byte count or -1 with
    // raw errno noted; cap/len < 0 is -1 with errno 22;
    // cap 0 reads nothing and returns 0 even on a bad fd;
    // len 0 write also returns 0 on a bad fd, probed
    // against interp, node writeSync would throw EBADF).
    // Bad buf faults are caught by interp's outer handler
    // and return -1; a null read buf silently drops the
    // data (interp mem_copy_in) and still returns n, a
    // null write buf faults in bytes_of_ptr and is -1.
    sa_fd_read(fd, buf, cap) {
      const c = BigInt.asIntN(63, BigInt(cap));
      if (c < 0n) { lastErrno = 22n; return -1n; }
      if (c === 0n) return 0n;
      try {
        const b = Buffer.alloc(Number(c));
        const n = FS().readSync(Number(BigInt.asIntN(63, BigInt(fd))),
          b, 0, b.length, null);
        if (n > 0 && BigInt(buf) !== 0n)
          memU8().set(b.subarray(0, n), Number(buf));
        return BigInt(n);
      } catch (e) { noteErrno(e); return -1n; }
    },
    sa_fd_write(fd, buf, len) {
      const l = BigInt.asIntN(63, BigInt(len));
      if (l < 0n) { lastErrno = 22n; return -1n; }
      if (l === 0n) return 0n;
      try {
        if (BigInt(buf) === 0n)
          throw new Error("sa_fd_write null buf");
        const data = memBytes(buf, l);
        return BigInt(FS().writeSync(Number(BigInt.asIntN(63, BigInt(fd))),
          data, 0, data.length, null));
      } catch (e) { noteErrno(e); return -1n; }
    },
    // last_errno reader (unit 81d; interp
    // last_errno_state verbatim)
    sa_last_errno() { return lastErrno; },
    // io_buffer trio (unit 63b; interp fmt_buffers table, same
    // Map and codes as env_buffer above)
    sa_io_buffer_data(h) {
      const v = handles.get(Number(h));
      return v === undefined ? 0n
        : hostAlloc(Buffer.isBuffer(v) ? v : Buffer.from(v, "utf8"));
    },
    sa_io_buffer_len(h) {
      const v = handles.get(Number(h));
      return BigInt(v === undefined ? 0
        : Buffer.isBuffer(v) ? v.length : Buffer.byteLength(v));
    },
    sa_io_buffer_free(h) { handles.delete(Number(h)); return 0n; },
    // io_read family (unit 63c; interp Unix.read on stdin,
    // handle 1 only, other handles return 2 with outs
    // untouched). read: one read up to cap, error/EOF gives
    // n=0, n stored to optional out, always 0 for h=1.
    // read_exact: loops to len, EOF/error before len returns
    // 6 and copies nothing. read_line: byte-wise to '\n'
    // inclusive, EOF, or maxb bytes; result is an fmt handle
    // (raw bytes) stored to out. Negative cap/len throws
    // (interp Bytes/Buffer.create Invalid_argument, crash
    // mirror). Blocking stdin reads have no cap, as interp.
    sa_io_read(h, ptr, cap, out) {
      if (h !== 1n) return 2n;
      const buf = Buffer.alloc(Number(cap));
      let n = 0;
      try { n = FS().readSync(0, buf, 0, buf.length, null); }
      catch { n = 0; }
      if (n > 0) memU8().set(buf.subarray(0, n), Number(ptr));
      if (out !== undefined) storeU64(out, BigInt(n));
      return 0n;
    },
    sa_io_read_exact(h, ptr, len) {
      if (h !== 1n) return 2n;
      const total = Number(len);
      const buf = Buffer.alloc(total);
      let got = 0;
      while (got < total) {
        let n = 0;
        try { n = FS().readSync(0, buf, got, total - got, null); }
        catch { n = 0; }
        if (n <= 0) return 6n;
        got += n;
      }
      if (total > 0)
        memU8().set(buf, Number(ptr));
      return 0n;
    },
    sa_io_read_line(h, maxb, out) {
      if (h !== 1n) return 2n;
      const chunks = [];
      let len = 0;
      const one = Buffer.alloc(1);
      while (len < Number(maxb)) {
        let n = 0;
        try { n = FS().readSync(0, one, 0, 1, null); }
        catch { n = 0; }
        if (n <= 0) break;
        chunks.push(one[0]);
        len++;
        if (one[0] === 10) break;
      }
      storeU64(out, fmtHandle(Buffer.from(chunks)));
      return 0n;
    },
    // io_write family (unit 71a; interp stdout_cb/stderr_cb,
    // handle 1 also writes stdout via Unix.write with errors
    // swallowed). Data is read before the handle check
    // (len<=0 reads empty, null ptr ok; bad ptr len>0 throws,
    // crash mirror bounded by wasm memory). Handle outside
    // 1..3 returns 2 with out untouched and nothing written.
    // write stores len (signed, i63) to optional out; both
    // return 0 on a valid handle regardless of sink errors.
    sa_io_write(h, ptr, len, out) {
      const blen = BigInt.asIntN(63, BigInt(len));
      if (blen > 0n && BigInt(ptr) === 0n)
        throw new Error("sa_io_write null buf");
      const data = blen <= 0n ? Buffer.alloc(0)
        : memBytes(ptr, blen);
      const hh = BigInt.asIntN(63, BigInt(h));
      if (hh < 1n || hh > 3n) return 2n;
      try {
        if (hh === 3n) process.stderr.write(data);
        else process.stdout.write(data);
      } catch { /* interp h=1 swallows write errors */ }
      if (out !== undefined) storeU64(out, blen);
      return 0n;
    },
    sa_io_write_all(h, ptr, len) {
      const blen = BigInt.asIntN(63, BigInt(len));
      if (blen > 0n && BigInt(ptr) === 0n)
        throw new Error("sa_io_write null buf");
      const data = blen <= 0n ? Buffer.alloc(0)
        : memBytes(ptr, blen);
      const hh = BigInt.asIntN(63, BigInt(h));
      if (hh < 1n || hh > 3n) return 2n;
      try {
        if (hh === 3n) process.stderr.write(data);
        else process.stdout.write(data);
      } catch { /* as sa_io_write */ }
      return 0n;
    },
    // io_writev family (unit 71b; interp segment walk).
    // writev_all(h, base, count, stride): h outside 1..3 or
    // stride<16 returns 2 before any read; each segment is
    // {ptr, len} at base+i*stride (len i63, len<=0 empty),
    // written in order to stdout (h=2) / stderr (h=3);
    // h=1 segments are read then dropped (interp has no
    // h=1 arm). Bad segment ptr/len throws (crash mirror).
    // writev_pairs(h, base, base_len, pairs, count): h
    // outside 1..3 returns 6; base read first, then each
    // {lo, hi} u64 pair clamped lo=max(0,lo),
    // hi=min(base_len,hi), lo<hi slice written (h=1
    // dropped); any read fault returns 6, earlier slices
    // already written stay written.
    sa_io_writev_all(h, base, count, stride) {
      const hh = BigInt.asIntN(63, BigInt(h));
      const st = BigInt.asIntN(63, BigInt(stride));
      if (hh < 1n || hh > 3n || st < 16n) return 2n;
      const n = BigInt.asIntN(63, BigInt(count));
      if (n > 0n && BigInt(base) === 0n)
        throw new Error("sa_io_writev_all null base");
      for (let i = 0n; i < n; i++) {
        const off = Number(BigInt(base) + i * st);
        const len2 = BigInt.asIntN(63, loadU64(off + 8));
        const pv = loadU64(off);
        if (len2 > 0n && pv === 0n)
          throw new Error("sa_io_writev_all null segment");
        const data = len2 <= 0n ? Buffer.alloc(0)
          : memBytes(pv, len2);
        if (hh === 2n) process.stdout.write(data);
        else if (hh === 3n) process.stderr.write(data);
      }
      return 0n;
    },
    sa_io_writev_pairs(h, base, baseLen, pairs, count) {
      const hh = BigInt.asIntN(63, BigInt(h));
      if (hh < 1n || hh > 3n) return 6n;
      try {
        const blen = BigInt.asIntN(63, BigInt(baseLen));
        if (blen > 0n && BigInt(base) === 0n)
          throw new Error("sa_io_writev_pairs null base");
        const data = blen <= 0n ? Buffer.alloc(0)
          : memBytes(base, blen);
        const n = BigInt.asIntN(63, BigInt(count));
        if (n > 0n && BigInt(pairs) === 0n)
          throw new Error("sa_io_writev_pairs null pairs");
        for (let i = 0n; i < n; i++) {
          const off = Number(BigInt(pairs) + i * 16n);
          let lo = BigInt.asIntN(63, loadU64(off));
          let hi = BigInt.asIntN(63, loadU64(off + 8));
          if (lo < 0n) lo = 0n;
          if (hi > blen) hi = blen;
          if (lo < hi) {
            const slice = data.subarray(Number(lo), Number(hi));
            if (hh === 2n) process.stdout.write(slice);
            else if (hh === 3n) process.stderr.write(slice);
          }
        }
        return 0n;
      } catch { return 6n; }
    },
    // mem_copy family (unit 71c; interp snapshot copy:
    // src bytes read whole, then written, so overlap acts
    // as memmove for both names). count i63, count<=0 is a
    // no-op even with null ptrs; null src/dst count>0
    // throws (interp Runtime_error; dst null is a no-op in
    // interp mem_copy_in, but bytes_of_ptr src is read
    // first -- dst null with valid src silently drops).
    // Interp pointer-overlay metadata has no wasm analog;
    // raw bytes are the observable state here.
    sa_mem_copy(dst, src, count) {
      const n = BigInt.asIntN(63, BigInt(count));
      if (n <= 0n) return;
      if (BigInt(src) === 0n)
        throw new Error("sa_mem_copy null src");
      const data = memBytes(src, n);
      if (BigInt(dst) === 0n) return;
      memU8().set(data, Number(dst));
    },
    sa_mem_copy_nonoverlapping(dst, src, count) {
      return envTarget.sa_mem_copy(dst, src, count);
    },
    // thread_local family (unit 71d; interp tl_cells).
    // supported(out): out null -> -22, else store u32 1
    // and return 0. slot(key): per-key 8-byte zero cell,
    // same key returns the same ptr, distinct keys
    // distinct ptrs; contents persist across calls.
    // Cells are hostAlloc'd (leaked, as interp blocks).
    sa_thread_local_supported(out) {
      if (BigInt(out) === 0n) return -22n;
      storeU32(out, 1);
      return 0n;
    },
    sa_thread_local_slot(key) {
      const k = BigInt(key);
      let p = tlCells.get(k);
      if (p === undefined) {
        p = hostAlloc(Buffer.alloc(8));
        tlCells.set(k, p);
      }
      return p;
    },
    sa_modstate_get_u64: (k) => modstate.get(k) ?? 0n,
    sa_modstate_set_u64(k, v) { modstate.set(k, v); return 0n; },
    sa_math_floor: Math.floor, sa_math_ceil: Math.ceil,
    sa_math_sqrt: Math.sqrt, sa_math_sin: Math.sin, sa_math_cos: Math.cos,
    sa_math_tan: Math.tan, sa_math_asin: Math.asin, sa_math_acos: Math.acos,
    sa_math_atan: Math.atan, sa_math_atan2: Math.atan2,
    sa_math_hypot: Math.hypot, sa_math_sinh: Math.sinh,
    sa_math_cosh: Math.cosh, sa_math_tanh: Math.tanh, sa_math_exp: Math.exp,
    sa_math_log: Math.log, sa_math_log10: Math.log10, sa_math_log2: Math.log2,
    sa_math_expm1: Math.expm1, sa_math_log1p: Math.log1p,
    // argv (interp sys_argc/sys_argv; argv[0] is the wasm path,
    // extra args after -- ; strings NUL-terminated)
    sys_argc: () => BigInt(buildArgv().length),
    sys_argv: (i) => buildArgv()[Number(i)] ?? 0n,
    // fs scalar subset (interp codes; read returns fallible
    // [status, handle], handle = data ptr in wasm memory)
    sa_fs_read_file(ptr, len, maxb) {
      try {
        const data = readFileSync(memStr(ptr, len));
        if (data.length > Number(maxb)) return [6n, 0n];
        const p = hostAlloc(data);
        fsBuffers.set(p, data.length);
        return [0n, p];
      } catch (e) { return [fsErr(e), 0n]; }
    },
    sa_fs_read_to_string(ptr, len, maxb) {
      try {
        const data = readFileSync(memStr(ptr, len));
        if (data.length > Number(maxb)) return [6n, 0n];
        new TextDecoder("utf-8", { fatal: true }).decode(data);
        const p = hostAlloc(data);
        fsBuffers.set(p, data.length);
        return [0n, p];
      } catch (e) { return [e instanceof TypeError ? 1n : fsErr(e), 0n]; }
    },
    sa_fs_read_buffer_data(h) {
      if (fsBuffers.has(h)) return h;
      const v = handles.get(Number(h));
      return v === undefined ? 0n
        : hostAlloc(Buffer.isBuffer(v) ? v : Buffer.from(v, "utf8"));
    },
    sa_fs_read_buffer_len(h) {
      if (fsBuffers.has(h)) return BigInt(fsBuffers.get(h));
      const v = handles.get(Number(h));
      return BigInt(v === undefined ? 0
        : Buffer.isBuffer(v) ? v.length : Buffer.byteLength(v));
    },
    sa_fs_read_buffer_free(h) {
      fsBuffers.delete(h);
      handles.delete(Number(h));
      return 0n;
    },
    sa_fs_write_file(ptr, len, dptr, dlen) {
      try {
        writeFileSync(memStr(ptr, len), memBytes(dptr, dlen));
        return 0n;
      } catch (e) { return fsErr(e); }
    },
    // math extras
    sa_math_pow: Math.pow,
    sa_math_random: () => Math.random(),
    sa_math_frexp(x, outExp) {
      if (x === 0) { storeU32(outExp, 0); return x; }
      const e = Math.floor(Math.log2(Math.abs(x))) + 1;
      storeU32(outExp, e);
      return x / 2 ** e;
    },

};
// Unit 6 host surface (fmt/chan/sync/multipart/...), split to
// tools/wasm_host_ext.mjs in unit 25; net/http surface (unit 7) in
// tools/wasm_net_host.mjs. Both load on first call to a name the
// core envTarget does not provide (unit 18 lazy mechanism);
// instantiation only needs a callable per import, so the proxy
// wrapper below satisfies it without parsing either file. Name
// routing only avoids parsing the wrong file first; the other is
// always tried before giving up, so semantics are unchanged.
let extLoaded = false;
let extEnv = null; // unit 88c: lazy-chunk proxy, not assigned
const loadExt = () => {
  if (extLoaded) return;
  extLoaded = true;
  const { makeExtEnv } = require("./wasm_host_ext.mjs");
  tPhase("load-ext");
  const H = {
    memBytes, memView, memU8, memStr, hostAlloc, storeU64, storeU32, loadU64, loadU32,
    writeOut, callEntry, sleepMs, fmtHandle, hostMalloc, handles,
    finishStd, noteErrno,
    allocHandle: () => nextHandle++, env, Z, OS, FS, fsFiles,
    getMemory: () => memory,
    // unit 41: process family rides the bridge worker (real
    // children); lazy require keeps bridge parse off ext load
    procRpc: (req) => require("./wasm_net_bridge.mjs").rpc(req),
  };
  // unit 88c: keep the lazy proxy separate; Object.assign would
  // enumerate and build every chunk. env fallback below consults
  // extEnv after envTarget.
  extEnv = makeExtEnv(H);
  noteAllocSize = H.noteAllocSize;
};
// Probe buffers (http2/quic family-tagged byte strings behind u64
// handles) are core-owned since unit 29: the pure surface lives in
// wasm_host_pure.mjs, the http2 client in the net host, and handles
// must read back across both.
const probeBuffers = new Map();
const probeAlloc = (fam, buf) => {
  const h = nextHandle++;
  probeBuffers.set(h, { fam, buf: Buffer.isBuffer(buf) ? buf
                         : Buffer.from(buf, "utf8") });
  return h;
};
const probeEntry = (fam, h) => {
  if (h < 0n) return null;
  const e = probeBuffers.get(Number(h));
  return e && e.fam === fam ? e : null;
};
const probeDelete = (h) => probeBuffers.delete(Number(h));
let pureLoaded = false;
let pureEnv = null; // unit 100b: lazy family-chunk proxy
let purePackSettings = null;
const loadPure = () => {
  if (pureLoaded) return;
  pureLoaded = true;
  const { makePureEnv, packSettings } = require("./wasm_host_pure.mjs");
  tPhase("load-pure");
  purePackSettings = packSettings;
  // unit 100b: keep the lazy proxy separate; Object.assign would
  // enumerate and compile every family chunk. env fallback below
  // consults pureEnv after envTarget.
  pureEnv = makePureEnv({
    memBytes, memView, memU8, memStr, hostAlloc, storeU32, storeU64,
    probeAlloc, probeEntry, probeDelete,
    writeMem: (ptr, buf) =>
      memU8().set(buf, Number(ptr)),
  });
};
let netLoaded = false;
let netEnv = null; // unit 100c: lazy family-chunk proxy
const loadNet = () => {
  if (netLoaded) return;
  netLoaded = true;
  const { makeNetEnv } = require("./wasm_net_host.mjs");
  tPhase("load-net");
  // unit 100c: keep the lazy proxy separate (Object.assign would
  // enumerate and compile every family chunk)
  netEnv = makeNetEnv({
    memBytes, memStr, hostAlloc, storeU64, storeU32,
    loadU64,
    allocHandle: () => nextHandle++,
    allocFmt: (text) => fmtHandle(text),
    finishStd, getStdLastError, noteErrno,
    callEntry,
    sleepMs,
    probeAlloc, probeEntry, probeDelete,
    packSettings: (json) => { loadPure(); return purePackSettings(json); },
    dataView: () => memDV(),
    writeMem: (ptr, buf) =>
      memU8().set(buf, Number(ptr)),
    stdoutWrite: (text) => process.stdout.write(text),
    fsFiles, FS,
  });
};
const NET_NAME = /^(sa_http_|sa_net_|sa_netx_|sa_mysql_|sa_pg_|sa_std_(?!compress_|multipart_|process_))/;
// Pure names (unit 29): http2 pure + quic/http3 missing-library
// surface; http2 client_request stays net (real h2c connection).
const PURE_NAME = /^(sa_std_url_parse$|sa_mfind_(u8|u32)$|sa_bcrypt_(hash|verify)$|sa_b64dec|sa_hexdec|sa_base64url_|sa_esc_html$|sa_pem_decode$|sa_x509_subject|sa_x509_(spki|public_key|validity)$|sa_unicode_normalize$|sa_rsa_pkcs1_|sa_rsa_(jwk_to_spki|spki_to_jwk|oaep_sha256_decrypt|generate_keypair)$|sa_hmac_sha256|sa_hmac_sha1|sa_sha1$|sa_sha256$|sa_sha384$|sa_sha512$|sa_md5$|sa_hmac_sha512$|sa_hkdf_sha256$|sa_pbkdf2_hmac_sha256$|sa_aes_gcm_|sa_ecdsa_p256_|sa_ecdsa_signature_|sa_ed25519_(public_|sign$|verify$|seed_from_pkcs8$)|sa_crypto_(random_bytes|timing_safe_equal)$|sa_string_index_|sa_string_last_|sa_string_starts_with$|sa_string_ends_with$|sa_string_code_point_at$|sa_str_trim_|sa_str_utf8_|sa_str_is_ascii$|sa_parse_float$|sa_str_eq_ignore_ascii_case$|sa_bytes_buffer_|sa_ts_|sa_cookie_|sa_toml_|sa_yaml_|sa_regex_|sa_std_(quic_|http3_|http2_(?!client_request)|ws_(accept_key|frame_|unmask|client_(supported|status_json|buffer_))|tui_))/;
const env = new Proxy(envTarget, {
  get(target, name) {
    if (name in target) return target[name];
    // unit 98b: the lazy-dispatch wrapper is what wasm binds as
    // the import, so it stays on the hot path for the life of
    // the instance. Resolve once (regex routing + host-file
    // load + table lookup) and cache the real function in the
    // closure; later calls are a null check + direct call.
    // Before this, every pure/ext/net extern call re-ran the
    // PURE_NAME/NET_NAME regexes (343-885ns/call measured on
    // small-string pure shapes, unit 98a). No name is defined
    // by two host files, so caching cannot shadow a later
    // Object.assign.
    let resolved = null;
    return (...args) => {
      if (resolved !== null) return resolved(...args);
      const isPure = PURE_NAME.test(name);
      const isNet = !isPure && NET_NAME.test(name);
      if (isPure) loadPure();
      else if (isNet) loadNet();
      else loadExt();
      // unit 88c/100b: ext/pure names live in lazy proxies; only
      // consult the routed file's proxy, or both after all load
      let fn = envTarget[name] ??
        (isPure ? pureEnv?.[name]
         : isNet ? netEnv?.[name] : extEnv?.[name]);
      if (typeof fn !== "function") {
        loadPure(); loadExt(); loadNet();
        fn = envTarget[name] ?? pureEnv?.[name] ?? extEnv?.[name]
          ?? netEnv?.[name];
      }
      if (typeof fn === "function") {
        resolved = fn;
        return fn(...args);
      }
      throw new Error(`env.${String(name)} not provided by wasm_run host`);
    };
  },
});
const mod = new WebAssembly.Module(bytes);
tPhase("compile");
// Unit 32: worker isolate boot (70-120ms) is the largest net
// startup item and cannot shrink; start the bridge before main
// runs when the module imports net names, so boot overlaps
// program execution up to the first rpc. The bridge module is
// small (net host parse stays lazy); worker is unref'd.
// WASM_NET_EAGER=0 restores lazy start (A/B measurement);
// WASM_NET_EAGER=1 forces the pre-unit-100 spawn-on-any-net-name.
// Unit 100e: default spawns only when an import can rpc from
// cold state. Net-local names (error codes, addr parse/format,
// hostname, supported/status/buffer queries, fd/epoll tables)
// never rpc without a handle an initiator created, and spawning
// for them cost a net_probe-class program ~33ms of worker boot
// + exit wait (unit 100a). to_socket_addr/reverse_lookup DO rpc
// (resolve/reverse) and stay initiators. pty_spawn/keyring ride
// the same bridge via ext procRpc and now also spawn eager.
const NET_LOCAL = /^(sa_std_last_error|sa_std_close|sa_std_net_error_|sa_std_net_(hostname|interface_addresses_json|sha256_hex|ja3_hash|ja4_hash12|addr_format|addr_list_)|sa_net_(addr_|ipv4_|ipv6_|socket_addr_)|sa_std_net_unix_addr_|sa_std_(tls|dtls|ssh)_(client_|server_|shaped_)?(supported|status_json|buffer_)|sa_std_tls_shaped_(hello_|session_blob|negotiated_json)|sa_mysql_supported|sa_pg_last_error|sa_std_fd_|sa_term_epoll_)/;
const rpcInitiator = (name) =>
  name.startsWith("sa_std_process_") ||
  name === "sa_pty_spawn" ||
  /^sa_keyring_(set|get|remove)/.test(name) ||
  (NET_NAME.test(name) && !PURE_NAME.test(name) &&
   !NET_LOCAL.test(name) &&
   // unit 35: core names matching the net pattern (today only
   // sa_std_println) never rpc
   !(name in envTarget));
if (process.env.WASM_NET_EAGER === "1" ||
    (process.env.WASM_NET_EAGER !== "0" &&
     WebAssembly.Module.imports(mod).some((i) =>
       rpcInitiator(i.name))))
  require("./wasm_net_bridge.mjs").startBridge();
const instance = new WebAssembly.Instance(mod, { env });
tPhase("instantiate");
memory = instance.exports.memory;
heapGlobal = instance.exports.heap ?? null;
table = instance.exports.table ?? null;
const fn = instance.exports[entry];
if (typeof fn !== "function") {
  console.error(`no exported function ${entry}`);
  process.exit(2);
}
let rc;
try {
  tPhase("before-main");
  rc = fn();
  tPhase("after-main");
} catch (e) {
  if (e && typeof e === "object" && "__wasm_exit" in e) {
    process.exitCode = e.__wasm_exit;
    rc = undefined;
  } else throw e;
}
if (rc !== undefined) {
  if (Array.isArray(rc)) rc = rc[0] !== 0n && rc[0] !== 0 ? rc[0] : rc[1];
  process.exitCode = typeof rc === "bigint" ? Number(rc) : (rc ?? 0);
}
