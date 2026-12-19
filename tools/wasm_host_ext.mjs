// Unit 6 host surface (fmt/malloc/fd/npm/ee/hash/task/chan/sync/
// global/compress/multipart; interp stub semantics), split out of
// wasm_run.mjs in unit 25 so hello-class programs do not parse it
// (~20KB, ~0.5ms). Loaded lazily on first call to a name the core
// env does not provide, same mechanism as the net host (unit 18).
// H: shared core helpers/state from wasm_run.mjs.
import { createRequire } from "node:module";
const require = createRequire(import.meta.url);
let cpMod = null;
const CP = () => (cpMod ??= require("node:child_process"));
// Unit 100d startup: chunk builders are top-level functions
// behind a lazy proxy with a direct name index (same pattern as
// pure/net, units 100b/c). Before, makeExtEnv was one giant
// function whose first call compiled the whole body, and
// buildUntil built every chunk up to the requested name's.
// Shared helpers/state pass through S (core chunk builds first);
// a stale name index only loses speed (unknown names and
// enumeration build all chunks).
function extChunkCore(H, S) {
  const { memBytes, memU8, memStr, hostAlloc, storeU64, storeU32, loadU64, loadU32, writeOut, callEntry, sleepMs, fmtHandle, hostMalloc, handles, allocHandle, env, Z, OS, FS, fsFiles, getMemory, procRpc, finishStd, noteErrno } = H;
  const memory = { get buffer() { return getMemory().buffer; } };
  const { allocSizes } = S;   // ptr(BigInt) -> length
  const chans = new Map();        // id -> {q:[], cap, closed}
  const idmaps = new Map();       // unit 69: h -> Map(key -> Buffer)
  const idsets = new Map();       // unit 80: h -> Set(key)
  const threadResults = new Map(); // unit 83c: h -> i64 result
  // growvec family (unit 77; interp 32-byte header
  // {data,len,cap,rsv} in memory over a page-rounded
  // zero reservation; header/data are hostAlloc'd and
  // leaked like interp blocks). Panics mirror Panic_exn:
  // stderr "PANIC: code=%d %s" + exit 128+(code&0x7f).
  // OCaml int arithmetic is 63-bit; args and header
  // fields truncate via gvI63 where interp uses to_int.
  const gvPanic = (code, msg) => {
    FS().writeSync(2, `PANIC: code=${code} ${msg}\n`);
    throw { __wasm_exit: 128 + (code & 0x7f) };
  };
  const gvI63 = (v) => BigInt.asIntN(63, BigInt(v));
  const mutexes = new Map(), waitgroups = new Map(), rwlocks = new Map(),
        onces = new Map(), eeListeners = new Map(), cbHandles = new Map(),
        globalsU64 = new Map(), globalsBytes = new Map(),
        mpParsed = new Map(), mpBuilders = new Map(), tasksDone = new Set();
  let cbQueue = [];
  let mpBndCounter = 0;
  // ---- time family (unit 57; interp civil_parts et al., all UTC,
  // i64 wrap arithmetic mirrored with asIntN) ----
  const W = (v) => BigInt.asIntN(64, v);
  const divFloor = (a, b) => {
    const q = a / b, r = a % b;
    return (r !== 0n && ((r < 0n) !== (b < 0n))) ? q - 1n : q;
  };
  const modFloor = (a, b) => {
    const r = a % b;
    return (r !== 0n && ((r < 0n) !== (b < 0n))) ? r + b : r;
  };
  const civilParts = (ms) => {
    const MPD = 86400000n;
    let days = divFloor(ms, MPD);
    let dayMs = modFloor(ms, MPD);
    if (dayMs < 0n) { dayMs += MPD; days -= 1n; }
    const z = W(days + 719468n);
    const era = divFloor(z, 146097n);
    const doe = W(z - W(era * 146097n));
    const yoe = divFloor(
      W(W(W(doe - divFloor(doe, 1460n)) + divFloor(doe, 36524n))
        - divFloor(doe, 146096n)), 365n);
    const y = W(yoe + W(era * 400n));
    const doy = W(doe - W(W(W(yoe * 365n) + divFloor(yoe, 4n))
      - divFloor(yoe, 100n)));
    const mp = divFloor(W(W(5n * doy) + 2n), 153n);
    const day = W(W(doy - divFloor(W(W(153n * mp) + 2n), 5n)) + 1n);
    const month = mp < 10n ? mp + 3n : mp - 9n;
    const year = month <= 2n ? W(y + 1n) : y;
    const hour = divFloor(dayMs, 3600000n);
    const minute = divFloor(modFloor(dayMs, 3600000n), 60000n);
    const second = divFloor(modFloor(dayMs, 60000n), 1000n);
    const milli = modFloor(dayMs, 1000n);
    return [year, month, day, hour, minute, second, milli, days];
  };
  const daysFromCivil = (yIn, mIn, d) => {
    const y = mIn <= 2n ? W(yIn - 1n) : yIn;
    const era = divFloor(y, 400n);
    const yoe = W(y - W(era * 400n));
    const mp = modFloor(W(mIn - 3n), 12n);
    const doy = W(divFloor(W(W(153n * mp) + 2n), 5n) + W(d - 1n));
    const doe = W(W(W(yoe * 365n) + divFloor(yoe, 4n))
      + W(doy - divFloor(yoe, 100n)));
    return W(W(W(era * 146097n) + doe) - 719468n);
  };
  const padNum = (v, width) => {
    const s = v.toString();
    const neg = v < 0n;
    const digits = neg ? s.slice(1) : s;
    const curLen = digits.length + (neg ? 1 : 0);
    const zeros = curLen < width ? "0".repeat(width - curLen) : "";
    return neg ? "-" + zeros + digits : zeros + digits;
  };
  const isoFromMs = (ms) => {
    const [year, month, day, hour, minute, second, milli] = civilParts(ms);
    return padNum(year, 4) + "-" + padNum(month, 2) + "-" + padNum(day, 2)
      + "T" + padNum(hour, 2) + ":" + padNum(minute, 2) + ":"
      + padNum(second, 2) + "." + padNum(milli, 3) + "Z";
  };
  const finishParseIso = (year, month, day, hour, minute, second,
                          milli, offsetMin) => {
    if (month < 1n || month > 12n) return null;
    const leap = modFloor(year, 4n) === 0n
      && (modFloor(year, 100n) !== 0n || modFloor(year, 400n) === 0n);
    const dim = [31n, leap ? 29n : 28n, 31n, 30n, 31n, 30n,
                 31n, 31n, 30n, 31n, 30n, 31n][Number(month) - 1];
    if (day < 1n || day > dim || hour > 23n || minute > 59n
        || second > 59n) return null;
    const days = daysFromCivil(year, month, day);
    const total = W(W(W(W(W(days * 86400n) + W(hour * 3600n))
      + W(W(minute * 60n) + second)) * 1000n) + milli);
    return W(total - W(offsetMin * 60000n));
  };
  const parseIsoMs = (s) => {
    const n = s.length;
    let pos = 0;
    const take = (k) => {
      if (pos + k > n) return null;
      let v = 0n;
      for (let i = 0; i < k; i++) {
        const c = s[pos + i];
        if (c < "0" || c > "9") return null;
        v = v * 10n + BigInt(c.charCodeAt(0) - 48);
      }
      pos += k;
      return v;
    };
    const expect = (ch) => {
      if (pos < n && s[pos] === ch) { pos++; return true; }
      return false;
    };
    const year = take(4);
    const month = expect("-") ? take(2) : null;
    if (year === null || month === null) return null;
    const day = expect("-") ? take(2) : null;
    if (day === null) return null;
    let hour = 0n, minute = 0n, second = 0n, milli = 0n, offsetMin = 0n;
    let bad = false;
    if (pos < n) {
      if (s[pos] === "Z" || s[pos] === "z" || s[pos] === "+"
          || s[pos] === "-") { /* zone directly */ }
      else if (s[pos] !== "T" && s[pos] !== "t" && s[pos] !== " ")
        bad = true;
      else {
        pos++;
        const h = take(2);
        if (h !== null && expect(":")) {
          hour = h;
          const mi = take(2);
          if (mi !== null && expect(":")) {
            minute = mi;
            const sec = take(2);
            if (sec !== null) {
              second = sec;
              if (pos < n && s[pos] === ".") {
                pos++;
                const fstart = pos;
                while (pos < n && s[pos] >= "0" && s[pos] <= "9") pos++;
                const flen = pos - fstart;
                if (flen === 0 || flen > 3) bad = true;
                else {
                  let f = 0n;
                  for (let i = fstart; i < pos; i++)
                    f = f * 10n + BigInt(s.charCodeAt(i) - 48);
                  milli = flen === 1 ? f * 100n
                    : flen === 2 ? f * 10n : f;
                }
              }
            } else bad = true;
          } else bad = true;
        } else bad = true;
      }
    }
    if (bad) return null;
    if (pos < n) {
      if (s[pos] === "Z" || s[pos] === "z") pos++;
      else if (s[pos] === "+" || s[pos] === "-") {
        const neg = s[pos] === "-";
        pos++;
        const oh = take(2);
        if (oh !== null && expect(":")) {
          const om = take(2);
          if (om !== null && oh <= 23n && om <= 59n) {
            const v = oh * 60n + om;
            offsetMin = neg ? -v : v;
          } else bad = true;
        } else bad = true;
      } else bad = true;
      if (bad || pos !== n) return null;
    }
    return finishParseIso(year, month, day, hour, minute, second,
                          milli, offsetMin);
  };
  const timeSetField = (ms, field, value) => {
    const [y0, mo0, d0, hour, minute, second, milli] = civilParts(ms);
    let y = y0, mo = mo0, d = d0;
    let tod = W(W(W(hour * 3600000n) + W(minute * 60000n))
      + W(W(second * 1000n) + milli));
    switch (field) {
      case 0n: y = value; break;
      case 1n: {
        const tm = W(W(y0 * 12n) + value);
        y = divFloor(tm, 12n);
        mo = W(modFloor(tm, 12n) + 1n);
        break;
      }
      case 2n: d = value; break;
      case 3n:
        tod = W(W(value * 3600000n) + modFloor(tod, 3600000n)); break;
      case 4n:
        tod = W(W(tod - modFloor(tod, 3600000n))
          + W(W(value * 60000n) + modFloor(tod, 60000n))); break;
      case 5n:
        tod = W(W(tod - modFloor(tod, 60000n))
          + W(W(value * 1000n) + modFloor(tod, 1000n))); break;
      case 6n:
        tod = W(W(tod - modFloor(tod, 1000n)) + value); break;
      default: return ms;   // interp Not_found -> unchanged
    }
    const tm = W(W(y * 12n) + W(mo - 1n));
    const y2 = divFloor(tm, 12n);
    const m2 = W(modFloor(tm, 12n) + 1n);
    const days = W(daysFromCivil(y2, m2, 1n) + W(d - 1n));
    const totalDays = W(days + divFloor(tod, 86400000n));
    const todNorm = W(tod - W(divFloor(tod, 86400000n) * 86400000n));
    return W(W(W(totalDays * 86400n) * 1000n) + todNorm);
  };
  // hostMalloc in core records sizes via this hook for realloc
  // H.noteAllocSize set in makeExtEnv (unit 100d)
  // ---- fmt_f64 family (unit 68b; interp Printf "%.*f" and
  // f64_shortest_text). Exact decimal rounding, half-even on
  // the true binary value (JS toFixed/toExponential round
  // half-up and diverge: 2.5 prec 0 -> "2", not "3").
  // Printf precision is abs(prec); nan keeps its sign bit
  // ("-nan" for 0/0), shortest drops it ("nan").
  const f64Dv = new DataView(new ArrayBuffer(8));
  const f64Bits = (v) => { f64Dv.setFloat64(0, v); return f64Dv.getBigUint64(0); };
  const f64Decomp = (v) => { // finite: |v| = M * 2^E
    const bits = f64Bits(v);
    const exp = Number((bits >> 52n) & 0x7FFn);
    const frac = bits & ((1n << 52n) - 1n);
    return exp === 0 ? [frac, -1074] : [frac | (1n << 52n), exp - 1075];
  };
  const roundHalfEvenDiv = (num, den) => {
    const q = num / den, r = num % den, twice = r * 2n;
    return (twice > den || (twice === den && (q & 1n) === 1n)) ? q + 1n : q;
  };
  const fmtF64Text = (v, precIn) => {
    const bits = f64Bits(v);
    const neg = (bits >> 63n) !== 0n;
    if (Number.isNaN(v)) return neg ? "-nan" : "nan";
    if (!Number.isFinite(v)) return neg ? "-inf" : "inf";
    let prec = BigInt.asIntN(63, BigInt(precIn));
    if (prec < 0n) prec = -prec;
    const p = Number(prec);
    const [m, e] = f64Decomp(v);
    const num = m * (10n ** prec);
    const scaled = e >= 0 ? num << BigInt(e)
      : roundHalfEvenDiv(num, 1n << BigInt(-e));
    const digits = scaled.toString().padStart(p + 1, "0");
    const body = p === 0 ? digits
      : digits.slice(0, digits.length - p) + "."
        + digits.slice(digits.length - p);
    return (neg ? "-" : "") + body;
  };
  // exact %.*e mantissa digits: ndig significant digits of
  // a > 0 rounded half-even, plus decimal exponent
  const f64ExpDigits = (a, ndig) => {
    const [m, e] = f64Decomp(a);
    let exp10 = Math.floor(Math.log10(a));
    for (;;) {
      const k = exp10 - ndig + 1; // value = sig * 10^k approx
      let num = m, den = 1n;
      if (e >= 0) num <<= BigInt(e); else den <<= BigInt(-e);
      if (k >= 0) den *= 10n ** BigInt(k); else num *= 10n ** BigInt(-k);
      const sig = roundHalfEvenDiv(num, den);
      if (sig >= 10n ** BigInt(ndig)) { exp10++; continue; }
      if (sig < 10n ** BigInt(ndig - 1)) { exp10--; continue; }
      return [sig.toString().padStart(ndig, "0"), exp10];
    }
  };
  const f64ShortestText = (v) => {
    if (Number.isNaN(v)) return "nan";
    if (v === Infinity) return "inf";
    if (v === -Infinity) return "-inf";
    const bits = f64Bits(v);
    const neg = (bits >> 63n) !== 0n;
    const a = Math.abs(v);
    let digits = "0", exp10 = 0;
    if (a !== 0) {
      for (let ndig = 1; ; ndig++) {
        const [mant, ex] = f64ExpDigits(a, ndig > 17 ? 17 : ndig);
        digits = mant; exp10 = ex;
        if (ndig > 17) break;
        const txt = mant[0] + (ndig > 1 ? "." + mant.slice(1) : "")
          + "e" + ex;
        if (f64Bits(parseFloat(txt)) === (bits & 0x7FFFFFFFFFFFFFFFn))
          break;
      }
      digits = digits.replace(/0+$/, "") || "0";
    }
    const n = digits.length;
    let body;
    if (exp10 < -4 || exp10 >= 16) {
      const frac = n > 1 ? "." + digits.slice(1) : "";
      const esign = exp10 < 0 ? "-" : "+";
      const eabs = Math.abs(exp10);
      body = digits[0] + frac + "e" + esign
        + (eabs < 10 ? "0" + eabs : String(eabs));
    } else if (exp10 >= n - 1) {
      body = digits + "0".repeat(exp10 - (n - 1));
    } else if (exp10 >= 0) {
      body = digits.slice(0, exp10 + 1) + "." + digits.slice(exp10 + 1);
    } else {
      body = "0." + "0".repeat(-exp10 - 1) + digits;
    }
    if (!body.includes(".") && !body.includes("e")) body += ".0";
    return (neg ? "-" : "") + body;
  };
  // interp *_into tail: store full length first, copy
  // min(cap, slen) bytes (cap 63-bit truncated; cap <= 0 or
  // null out copies nothing), always return 0. Null/OOB
  // lenp or OOB out throws, mirroring interp's raise.
  const fmtIntoBytes = (buf, out, cap, lenp) => {
    storeU64(lenp, BigInt(buf.length));
    const capB = BigInt(cap);
    const capN = capB > -4611686018427387904n &&
        capB < 4611686018427387904n
      ? Number(capB) : Number(BigInt.asIntN(63, capB));
    const toCopy = Math.min(capN, buf.length);
    if (toCopy > 0 && out !== 0n)
      memU8().set(buf.subarray(0, toCopy), Number(out));
    return 0n;
  };
  const fmtInto = (text, out, cap, lenp) =>
    fmtIntoBytes(Buffer.from(text, "utf8"), out, cap, lenp);
  // unit 98d: fmt i64/u64 *_into digit-direct path. The text
  // path paid BigInt toString (~64ns) + Buffer.from(text)
  // (~122ns) per call; digits are generated into a reused
  // scratch array and written straight into cached memU8.
  // Tail semantics identical to fmtIntoBytes: full length
  // stored first, copy min(cap, len), cap <= 0 / null out
  // copies nothing, OOB out throws (range pre-validated so
  // no partial write, matching Uint8Array.set).
  const fmtDigits = new Array(24);
  const fmtIntInto = (v, base, out, cap, lenp, signed) => {
    let n = 0; // digits written reversed into fmtDigits
    if (base === 16n) {
      let u = BigInt.asUintN(64, v);
      if (u <= 4294967295n) {
        let x = Number(u);
        do { const d = x & 15; fmtDigits[n++] = d < 10 ? 48 + d : 87 + d; x >>>= 4; } while (x > 0);
      } else {
        do { const d = Number(u & 15n); fmtDigits[n++] = d < 10 ? 48 + d : 87 + d; u >>= 4n; } while (u > 0n);
      }
    } else {
      let mag = signed && v < 0n ? -v : BigInt.asUintN(64, v);
      if (!signed) { /* mag already unsigned */ }
      else if (v >= 0n) mag = v;
      if (mag < 9007199254740992n) {
        let x = Number(mag);
        do { fmtDigits[n++] = 48 + (x % 10); x = Math.floor(x / 10); } while (x > 0);
      } else {
        do { fmtDigits[n++] = 48 + Number(mag % 10n); mag /= 10n; } while (mag > 0n);
      }
      if (signed && v < 0n) fmtDigits[n++] = 45; // '-'
    }
    storeU64(lenp, BigInt(n));
    const capB = BigInt(cap);
    const capN = capB > -4611686018427387904n &&
        capB < 4611686018427387904n
      ? Number(capB) : Number(BigInt.asIntN(63, capB));
    const toCopy = Math.min(capN, n);
    if (toCopy > 0 && out !== 0n) {
      const u = memU8();
      const off = Number(out);
      if (off < 0 || off + toCopy > u.length)
        throw new RangeError("fmt into out of bounds");
      for (let i = 0; i < toCopy; i++) u[off + i] = fmtDigits[n - 1 - i];
    }
    return 0n;
  };
  // unit 70c string_pad helper (see sa_string_pad_* below).
  const stringPad = (ptr, len, target, pptr, plen, atStart) => {
    const i63 = (v) => Number(BigInt.asIntN(63, BigInt(v)));
    const read = (p, n) => {
      if (n <= 0) return Buffer.alloc(0);
      if (BigInt(p) === 0n) throw new Error("null ptr");
      return Buffer.from(memBytes(p, BigInt(n)));
    };
    try {
      const s = read(ptr, i63(len));
      const pl = i63(plen);
      const pad = read(pptr, pl);
      const tgt = i63(target);
      let out;
      if (tgt <= s.length || pl === 0 || pad.length === 0) out = s;
      else {
        const fillLen = tgt - s.length;
        const fill = Buffer.alloc(fillLen);
        for (let i = 0; i < fillLen; i++) fill[i] = pad[i % pad.length];
        out = atStart ? Buffer.concat([fill, s])
                      : Buffer.concat([s, fill]);
      }
      const h = allocHandle();
      handles.set(h, out);
      return BigInt(h);
    } catch { return 0n; }
  };
  // unit 70d string_to helper (see sa_string_to_* below).
  const stringToCase = (ptr, len, upper) => {
    const n = Number(BigInt.asIntN(63, BigInt(len)));
    if (n > 0 && BigInt(ptr) === 0n) return 0n;
    try {
      const s = n <= 0 ? Buffer.alloc(0)
        : Buffer.from(memBytes(ptr, BigInt(n)));
      for (let i = 0; i < s.length; i++) {
        const b = s[i];
        if (upper && b >= 97 && b <= 122) s[i] = b - 32;
        else if (!upper && b >= 65 && b <= 90) s[i] = b + 32;
      }
      const h = allocHandle();
      handles.set(h, s);
      return BigInt(h);
    } catch { return 0n; }
  };
  Object.assign(S, { W, allocSizes, cbQueue, chans, civilParts, daysFromCivil, divFloor, f64Bits, f64Decomp, f64Dv, f64ExpDigits, f64ShortestText, finishParseIso, fmtDigits, fmtF64Text, fmtIntInto, fmtInto, fmtIntoBytes, gvI63, gvPanic, idmaps, idsets, isoFromMs, memory, modFloor, mpBndCounter, mutexes, padNum, parseIsoMs, roundHalfEvenDiv, stringPad, stringToCase, threadResults, timeSetField, waitgroups, rwlocks, onces, eeListeners, cbHandles, globalsU64, globalsBytes, mpParsed, mpBuilders, tasksDone });
}
function extChunk0(H, S) {
  const { memBytes, memU8, memStr, hostAlloc, storeU64, storeU32, loadU64, loadU32, writeOut, callEntry, sleepMs, fmtHandle, hostMalloc, handles, allocHandle, env, Z, OS, FS, fsFiles, getMemory, procRpc, finishStd, noteErrno } = H;
  const { allocSizes, cbQueue, chans, civilParts, f64ShortestText, fmtF64Text, fmtIntInto, fmtInto, isoFromMs, memory, modFloor, mutexes, padNum, parseIsoMs, stringPad, stringToCase, threadResults, timeSetField, waitgroups, rwlocks, onces, eeListeners, cbHandles, globalsU64, globalsBytes, mpParsed, mpBuilders, tasksDone } = S;
  return {
    // fmt family (interp fmt_new handles). Handle i64 base
    // 16/8 is Printf %Lx/%Lo (unsigned two's-complement
    // digits, unit 76a fix; previously signed "-ff" form);
    // u64 base 8 falls through to unsigned decimal.
    sa_fmt_i64(v, base) {
      const u = BigInt.asUintN(64, v);
      return fmtHandle(base === 16n ? u.toString(16)
        : base === 8n ? u.toString(8) : v.toString(10));
    },
    sa_fmt_u64(v, base) {
      const u = BigInt.asUintN(64, v);
      return fmtHandle(base === 16n ? u.toString(16) : u.toString(10));
    },
    // unit 76a fmt i64/u64 *_into: interp base 16 is %Lx for
    // both; i64 other bases (incl. 8) signed decimal, u64
    // other bases unsigned decimal. Tail is fmtInto.
    sa_fmt_i64_into(v, base, out, cap, lenp) {
      return fmtIntInto(v, base, out, cap, lenp, true);
    },
    sa_fmt_u64_into(v, base, out, cap, lenp) {
      return fmtIntInto(v, base, out, cap, lenp, false);
    },
    // unit 68b: handle forms share the exact text helpers
    // with the *_into forms below (previously toFixed/String,
    // which diverged on half-even ties, nan/inf, -0, prec
    // sign/range and shortest exponent thresholds).
    sa_fmt_f64(v, prec) { return fmtHandle(fmtF64Text(v, prec ?? 6n)); },
    sa_fmt_f64_shortest: (v) => fmtHandle(f64ShortestText(v)),
    sa_fmt_f64_into(v, prec, out, cap, lenp) {
      return fmtInto(fmtF64Text(v, prec ?? 6n), out, cap, lenp);
    },
    sa_fmt_f64_shortest_into(v, out, cap, lenp) {
      return fmtInto(f64ShortestText(v), out, cap, lenp);
    },
    sa_fmt_bool: (v) => fmtHandle(v !== 0n ? "true" : "false"),
    sa_fmt_bytes(ptr, len) {
      const h = allocHandle();
      handles.set(h, memBytes(ptr, len));
      return BigInt(h);
    },
    // unit 76b fmt bool/bytes *_into: bool is "true"/"false"
    // with the normal *_into tail. bytes_into mirrors an
    // interp arg-shift bug (disclosed): the shared tail
    // reads out/cap/lenp as args 1/2/3 (bool shape), so for
    // the 5-arg bytes form (ptr,len,out,cap,lenp) it stores
    // slen at the cap value as a pointer, copies nothing
    // (copy target is the len value, not a pointer), and
    // ignores out/lenp entirely. Cap value 0 throws
    // (interp mem_store raise). len 63-bit truncated;
    // len <= 0 empty even for null ptr; null/bad ptr
    // len > 0 throws before the store. ASM backend
    // implements the intended 5-arg semantics; interp is
    // the census oracle, so host mirrors interp pending a
    // bear-side interp fix.
    sa_fmt_bool_into(v, out, cap, lenp) {
      return fmtInto(v !== 0n ? "true" : "false", out, cap, lenp);
    },
    sa_fmt_bytes_into(ptr, len, out, cap, lenp) {
      const n = Number(BigInt.asIntN(63, BigInt(len)));
      let slen = 0;
      if (n > 0) {
        if (BigInt(ptr) === 0n) throw new Error("null ptr");
        slen = memBytes(ptr, BigInt(n)).length;
      }
      if (BigInt(cap) === 0n) throw new Error("store to non-pointer");
      storeU64(cap, BigInt(slen));
      return 0n;
    },
    sa_fmt_buffer_data(h) {
      const v = handles.get(Number(h));
      return v === undefined ? 0n
        : hostAlloc(Buffer.isBuffer(v) ? v : Buffer.from(v, "utf8"));
    },
    sa_fmt_buffer_len(h) {
      const v = handles.get(Number(h));
      return BigInt(v === undefined ? 0
        : Buffer.isBuffer(v) ? v.length : Buffer.byteLength(v));
    },
    sa_fmt_buffer_free(h) { handles.delete(Number(h)); return 0n; },
    // unit 76c fmt_buffer_write_to: absent buffer -> 2;
    // wh 1 stdout / 2 stderr write-all, wh 0 -> 2, other
    // wh -> 2 (interp resolves via net table; ext has no
    // net table, disclosed like term_raw). Write error
    // -> 6 (interp Unix_error arm).
    sa_fmt_buffer_write_to(bh, wh) {
      const v = handles.get(Number(bh));
      if (v === undefined) return 2n;
      if (wh !== 1n && wh !== 2n) return 2n;
      const buf = Buffer.isBuffer(v) ? v : Buffer.from(v, "utf8");
      try {
        let off = 0;
        while (off < buf.length)
          off += FS().writeSync(Number(wh), buf, off, buf.length - off);
        return 0n;
      } catch { return 6n; }
    },
    // string_from family (unit 64b; interp fmt_new handles).
    // char_code takes the low byte only (single raw byte, may be
    // invalid UTF-8); code_point maps out-of-range/surrogate to
    // U+FFFD then UTF-8 encodes; from_bytes copies raw bytes,
    // len <= 0 is the empty handle, null/OOB with len > 0 -> 0.
    sa_string_from_char_code(code) {
      const h = allocHandle();
      handles.set(h, Buffer.from([Number(code & 0xFFn)]));
      return BigInt(h);
    },
    sa_string_from_code_point(code) {
      let cp = Number(BigInt.asIntN(63, code));
      if (cp < 0 || cp > 0x10FFFF || (cp >= 0xD800 && cp <= 0xDFFF))
        cp = 0xFFFD;
      const h = allocHandle();
      handles.set(h, Buffer.from(String.fromCodePoint(cp), "utf8"));
      return BigInt(h);
    },
    sa_string_from_bytes(ptr, len) {
      if (ptr === 0n && len > 0n) return 0n;
      try {
        const h = allocHandle();
        handles.set(h, len <= 0n ? Buffer.alloc(0)
          : Buffer.from(memBytes(ptr, len)));
        return BigInt(h);
      } catch { return 0n; }
    },
    // repeat: count <= 0 or len == 0 -> empty handle (s is
    // still read first, so null ptr len > 0 -> 0 even when
    // count <= 0); count/len i63.
    sa_string_repeat(ptr, len, count) {
      const m = Number(BigInt.asIntN(63, BigInt(len)));
      const n = Number(BigInt.asIntN(63, BigInt(count)));
      try {
        if (m > 0 && BigInt(ptr) === 0n) throw new Error("null ptr");
        const s = m <= 0 ? Buffer.alloc(0)
          : Buffer.from(memBytes(ptr, BigInt(m)));
        const out = n <= 0 || m === 0 ? Buffer.alloc(0)
          : Buffer.concat(Array.from({ length: n }, () => s));
        const h = allocHandle();
        handles.set(h, out);
        return BigInt(h);
      } catch { return 0n; }
    },
    // string_pad family (unit 70c; interp fmt_new handles, so
    // ext like string_from). target <= len(s) or plen == 0
    // returns a copy of s; plen < 0 reads an empty pad and
    // tile_pad yields no fill, also s; fill tiles the pad
    // bytes truncated to the exact fill length. len/plen <= 0
    // read empty even for null ptr; null/bad ptr with len > 0
    // (s read first, then pad) -> 0. target is i63.
    sa_string_pad_start(ptr, len, target, pptr, plen) {
      return stringPad(ptr, len, target, pptr, plen, true);
    },
    sa_string_pad_end(ptr, len, target, pptr, plen) {
      return stringPad(ptr, len, target, pptr, plen, false);
    },
    // string_to family (unit 70d; interp fmt_new handles, ext
    // like string_pad). ASCII letters only, every other byte
    // unchanged (no locale/Unicode folding); len <= 0 is the
    // empty handle even for null ptr; null/bad ptr len > 0 -> 0.
    sa_string_to_lower_ascii(ptr, len) {
      return stringToCase(ptr, len, false);
    },
    sa_string_to_upper_ascii(ptr, len) {
      return stringToCase(ptr, len, true);
    },
    // string_concat/repeat/replace (unit 81; interp fmt_new
    // handles, ext like string_pad). len <= 0 reads empty
    // even for null ptr; null/bad ptr len > 0 -> 0 (interp
    // catch-all), reads in argument order.
    sa_string_concat(lptr, llen, rptr, rlen) {
      const read = (p, n) => {
        const m = Number(BigInt.asIntN(63, BigInt(n)));
        if (m <= 0) return Buffer.alloc(0);
        if (BigInt(p) === 0n) throw new Error("null ptr");
        return Buffer.from(memBytes(p, BigInt(m)));
      };
      try {
        const out = Buffer.concat([read(lptr, llen), read(rptr, rlen)]);
        const h = allocHandle();
        handles.set(h, out);
        return BigInt(h);
      } catch { return 0n; }
    },
    // replace: empty needle inserts rep at front (all=0)
    // or around every byte (all!=0, interp quirk shape);
    // needle longer than hay -> copy of hay; non-overlapping
    // left-to-right scan, first only when all=0. Reads hay,
    // needle, rep in order; null/bad len > 0 -> 0.
    sa_string_replace(hptr, hlen, nptr, nlen, rptr, rlen, all) {
      const read = (p, n) => {
        const m = Number(BigInt.asIntN(63, BigInt(n)));
        if (m <= 0) return Buffer.alloc(0);
        if (BigInt(p) === 0n) throw new Error("null ptr");
        return Buffer.from(memBytes(p, BigInt(m)));
      };
      try {
        const hay = read(hptr, hlen);
        const ndl = read(nptr, nlen);
        const rep = read(rptr, rlen);
        const hl = hay.length, nl = ndl.length;
        let out;
        if (nl === 0) {
          if (BigInt(all) === 0n) out = Buffer.concat([rep, hay]);
          else {
            const parts = [];
            for (let i = 0; i < hl; i++) {
              parts.push(rep, hay.subarray(i, i + 1));
            }
            parts.push(rep);
            out = Buffer.concat(parts);
          }
        } else if (nl > hl) out = hay;
        else {
          const parts = [];
          let i = 0, replaced = false;
          while (i + nl <= hl) {
            let ok = BigInt(all) !== 0n || !replaced;
            if (ok)
              for (let j = 0; j < nl; j++)
                if (hay[i + j] !== ndl[j]) { ok = false; break; }
            if (ok) { parts.push(rep); i += nl; replaced = true; }
            else { parts.push(hay.subarray(i, i + 1)); i++; }
          }
          if (i < hl) parts.push(hay.subarray(i));
          out = Buffer.concat(parts);
        }
        const h = allocHandle();
        handles.set(h, out);
        return BigInt(h);
      } catch { return 0n; }
    },
    // deno btoa/atob (unit 82c; interp fmt_new handles).
    // btoa: standard padded base64 of raw bytes. atob:
    // interp base64_decode_exn -- length must be a multiple
    // of 4, '=' only in group positions 2/3 (any group, so
    // "AB=C" -> [b0, v3] and mid-string padding emits short
    // groups), invalid -> handle 0. len <= 0 reads empty;
    // null/bad ptr len > 0 throws (interp Runtime_error
    // uncaught in both arms, crash mirror).
    sa_deno_btoa(ptr, len) {
      const n = Number(BigInt.asIntN(63, BigInt(len)));
      let data = Buffer.alloc(0);
      if (n > 0) {
        if (BigInt(ptr) === 0n) throw new Error("null ptr");
        data = Buffer.from(memBytes(ptr, BigInt(n)));
      }
      const h = allocHandle();
      handles.set(h, Buffer.from(data.toString("base64"), "utf8"));
      return BigInt(h);
    },
    sa_deno_atob(ptr, len) {
      const n = Number(BigInt.asIntN(63, BigInt(len)));
      let data = Buffer.alloc(0);
      if (n > 0) {
        if (BigInt(ptr) === 0n) throw new Error("null ptr");
        data = Buffer.from(memBytes(ptr, BigInt(n)));
      }
      const val = (c) => {
        if (c >= 65 && c <= 90) return c - 65;
        if (c >= 97 && c <= 122) return c - 71;
        if (c >= 48 && c <= 57) return c + 4;
        if (c === 43) return 62;
        if (c === 47) return 63;
        return -1;
      };
      if (data.length % 4 !== 0) return 0n;
      const out = [];
      for (let i = 0; i < data.length; i += 4) {
        const v0 = val(data[i]), v1 = val(data[i + 1]);
        const c2 = data[i + 2], c3 = data[i + 3];
        const v2 = c2 === 61 ? 0 : val(c2);
        const v3 = c3 === 61 ? 0 : val(c3);
        if (v0 < 0 || v1 < 0 || v2 < 0 || v3 < 0) return 0n;
        out.push((v0 << 2) | (v1 >> 4));
        if (c2 !== 61) out.push(((v1 & 15) << 4) | (v2 >> 2));
        if (c3 !== 61) out.push(((v2 & 3) << 6) | v3);
      }
      const h = allocHandle();
      handles.set(h, Buffer.from(out));
      return BigInt(h);
    },
    // deno random_uuid (unit 82d; interp fmt_new handle):
    // v4 uuid lowercase hex dashed, failure -> 0. Interp
    // reads /dev/urandom; host node CSPRNG via ext require.
    sa_deno_random_uuid() {
      try {
        const raw = require("node:crypto").randomBytes(16);
        raw[6] = (raw[6] & 0x0f) | 0x40;
        raw[8] = (raw[8] & 0x3f) | 0x80;
        const hex = raw.toString("hex");
        const uuid = hex.slice(0, 8) + "-" + hex.slice(8, 12) + "-" +
          hex.slice(12, 16) + "-" + hex.slice(16, 20) + "-" +
          hex.slice(20, 32);
        const h = allocHandle();
        handles.set(h, Buffer.from(uuid, "utf8"));
        return BigInt(h);
      } catch { return 0n; }
    },
    // time family (unit 57a; handles share the fmt table as in
    // interp fmt_buffers, so fmt_buffer_* reads time handles too)
    sa_time_get_full_year: (ms) => civilParts(ms)[0],
    sa_time_get_month: (ms) => civilParts(ms)[1] - 1n,
    sa_time_get_date: (ms) => civilParts(ms)[2],
    sa_time_get_hours: (ms) => civilParts(ms)[3],
    sa_time_get_minutes: (ms) => civilParts(ms)[4],
    sa_time_get_seconds: (ms) => civilParts(ms)[5],
    sa_time_get_milliseconds: (ms) => civilParts(ms)[6],
    sa_time_get_day: (ms) => modFloor(civilParts(ms)[7] + 4n, 7n),
    sa_time_set_field: (ms, field, value) => timeSetField(ms, field, value),
    sa_time_iso_from_unix_ms: (ms) => fmtHandle(isoFromMs(ms)),
    sa_time_parse_iso(ptr, len, out) {
      if (out === 0n) return finishStd(1);
      storeU64(out, 0n);
      if (ptr === 0n && len !== 0n) return finishStd(1);
      const text = len <= 0n ? ""
        : memBytes(ptr, len).toString("latin1");
      const ms = parseIsoMs(text);
      if (ms === null) { storeU64(out, 0n); return finishStd(1); }
      storeU64(out, BigInt.asUintN(64, ms));
      return finishStd(0);
    },
    // time family (unit 57b)
    sa_time_format_utc(ms, fmtId) {
      const [year, month, day, hour, minute, second, , days] =
        civilParts(ms);
      const wd = ["Sun", "Mon", "Tue", "Wed", "Thu", "Fri", "Sat"]
        [Number(modFloor(days + 4n, 7n))];
      const mon = ["Jan", "Feb", "Mar", "Apr", "May", "Jun",
                   "Jul", "Aug", "Sep", "Oct", "Nov", "Dec"]
        [Number(month) - 1];
      const p2 = (v) => padNum(v, 2);
      // interp appendFour: zero-pad before sign to total width 4
      // (year -1 -> "00-1", unlike iso pad_num "-001")
      const p4 = (v) => {
        const str = v.toString();
        return str.length >= 4 ? str : "0".repeat(4 - str.length) + str;
      };
      let text;
      switch (fmtId) {
        case 0n:
          text = `${wd} ${mon} ${p2(day)} ${p4(year)} ${p2(hour)}:`
            + `${p2(minute)}:${p2(second)}`
            + " GMT+0000 (Coordinated Universal Time)";
          break;
        case 1n: text = `${wd} ${mon} ${p2(day)} ${p4(year)}`; break;
        case 2n:
          text = `${p2(hour)}:${p2(minute)}:${p2(second)}`
            + " GMT+0000 (Coordinated Universal Time)";
          break;
        case 3n:
          text = `${wd}, ${p2(day)} ${mon} ${p4(year)} ${p2(hour)}:`
            + `${p2(minute)}:${p2(second)} GMT`;
          break;
        default: text = ""; break;
      }
      return fmtHandle(text);
    },
    sa_time_utc_now(out) {
      if (out === 0n) return finishStd(1);
      const nowMs = BigInt(Date.now());
      const sub = BigInt(Math.floor((performance.now() % 1) * 1e6));
      const nowNs = nowMs * 1000000n + sub;
      const [y, mo, d, h, mi, sec, milli] = civilParts(nowMs);
      const dv = new DataView(getMemory().buffer);
      const o = Number(out);
      dv.setBigUint64(o, BigInt.asUintN(64, nowMs), true);
      dv.setBigUint64(o + 8, BigInt.asUintN(64, nowNs), true);
      dv.setUint16(o + 16, Number(BigInt.asUintN(16, y)), true);
      dv.setUint8(o + 18, Number(mo));
      dv.setUint8(o + 19, Number(d));
      dv.setUint8(o + 20, Number(h));
      dv.setUint8(o + 21, Number(mi));
      dv.setUint8(o + 22, Number(sec));
      // offset 23 untouched (interp padding)
      dv.setUint16(o + 24, Number(milli), true);
      return finishStd(0);
    },
    sa_time_buffer_data(h) {
      const v = handles.get(Number(h));
      return v === undefined ? 0n
        : hostAlloc(Buffer.isBuffer(v) ? v : Buffer.from(v, "utf8"));
    },
    sa_time_buffer_len(h) {
      const v = handles.get(Number(h));
      return BigInt(v === undefined ? 0
        : Buffer.isBuffer(v) ? v.length : Buffer.byteLength(v));
    },
    sa_time_buffer_free(h) {
      if (handles.has(Number(h))) {
        handles.delete(Number(h));
        return finishStd(0);
      }
      return finishStd(2);
    },
    // interp Sys.time (process CPU) in ns
    sa_time_cpu_ns() {
      const u = process.cpuUsage();
      return BigInt(u.user + u.system) * 1000n;
    },
    // malloc family (hostAlloc-backed, leaked on free)
    malloc: (n) => hostMalloc(n),
    free() {},
    sa_mem_free() {},
    realloc(ptr, n) {
      const p = hostMalloc(n);
      const old = allocSizes.get(ptr) ?? 0;
      const copy = Math.min(old, Number(n));
      if (copy > 0 && ptr !== 0n)
        new Uint8Array(memory.buffer).set(
          memBytes(ptr, copy), Number(p));
      return p;
    },
    sa_mem_realloc(ptr, n) { return env.realloc(ptr, n); },
    mmap(_addr, n) { return Number(n) < 0 ? 0n : hostMalloc(n); },
    munmap: () => 0n,
    mprotect: () => 0n,
    // fd / signal / sqlite / dl stubs (interp values)
    fd_open: () => 3n,
    fd_read: () => 3n,
    fd_close: () => 0n,
    signal: (sig) => sig,
    sqlite3_prepare: () => 0n,
    sqlite3_step: () => 1n,
    sqlite3_finalize: () => 0n,
    dlopen: () => hostMalloc(8),
    dlsym: () => hostMalloc(8),
    dlclose: () => 0n,
    // npm os/path/util (interp semantics)
    npm_totalmem: () => BigInt(OS().totalmem()),
    npm_parallelism: () => BigInt(OS().availableParallelism()),
    npm_isabs(ptr, len) {
      return len > 0n && memBytes(ptr, 1)[0] === 0x2f ? 1n : 0n;
    },
    npm_ns_isabs(ptr, len) { return env.npm_isabs(ptr, len); },
    npm_iseq(ap, alen, bp, blen) {
      return alen === blen && memBytes(ap, alen).equals(memBytes(bp, blen))
        ? 1n : 0n;
    },
    npm_ns_iseq(ap, alen, bp, blen) { return env.npm_iseq(ap, alen, bp, blen); },
    // event emitter + js callbacks (interp handles)
    ee_new() {
      const h = allocHandle();
      handles.set(h, "");
      eeListeners.set(h, []);
      return BigInt(h);
    },
    ee_max_listeners: () => 10n,
    ee_on(self, evPtr, evLen, cb) {
      const ev = memStr(evPtr, evLen);
      const cur = eeListeners.get(Number(self)) ?? [];
      cur.push([ev, Number(cb)]);
      eeListeners.set(Number(self), cur);
      return self;
    },
    ee_emit(self, evPtr, evLen, arg) {
      const ev = memStr(evPtr, evLen);
      let fired = 0;
      for (const [name, cb] of eeListeners.get(Number(self)) ?? []) {
        if (name === ev && cbHandles.has(cb)) {
          cbQueue.push([cbHandles.get(cb), arg]);
          fired++;
        }
      }
      return BigInt(fired);
    },
    sa_js_make_callback(fnIdx) {
      const h = allocHandle();
      cbHandles.set(h, fnIdx);
      return BigInt(h);
    },
    sa_js_callback_poll(outFn, outHas, outArg) {
      if (!cbQueue.length) return 0n;
      const [fnIdx, arg] = cbQueue.shift();
      storeU64(outFn, fnIdx);
      storeU64(outHas, 1n);
      new DataView(memory.buffer).setFloat64(Number(outArg), arg, true);
      return 1n;
    },
    sa_js_value_release(h) {
      handles.delete(Number(h));
      eeListeners.delete(Number(h));
      cbHandles.delete(Number(h));
      return 0n;
    },
    os_user_info() {
      const h = allocHandle();
      let uname = "user";
      try { uname = OS().userInfo().username || "user"; } catch {}
      handles.set(h, uname);
      return BigInt(h);
    },
    ui_username(self, buf, cap, lenPtr) {
      const uname = handles.get(Number(self)) ?? "user";
      storeU64(lenPtr, BigInt(Buffer.byteLength(uname)));
      if (Number(cap) < Buffer.byteLength(uname)) return 1n;
      new Uint8Array(memory.buffer).set(Buffer.from(uname), Number(buf));
      return 0n;
    },
    hash_new() {
      const h = allocHandle();
      handles.set(h, Buffer.alloc(0));
      return BigInt(h);
    },
    hash_update(self, ptr, len) {
      const cur = handles.get(Number(self)) ?? Buffer.alloc(0);
      const h = allocHandle();
      handles.set(h, Buffer.concat(
        [Buffer.isBuffer(cur) ? cur : Buffer.from(cur), memBytes(ptr, len)]));
      return BigInt(h);
    },
    hash_digest() {
      const h = allocHandle();
      handles.set(h, Buffer.alloc(32));
      return BigInt(h);
    },
    buf_length(self) {
      const v = handles.get(Number(self));
      return BigInt(v === undefined ? 0
        : Buffer.isBuffer(v) ? v.length : Buffer.byteLength(v));
    },
    // threads/tasks: synchronous model, entry = table index.
    // Unit 83c: spawn records the entry result keyed by
    // handle (interp thread_results) so raw join can
    // consume it; non-function entry records 0, as interp.
    pthread_spawn(entry, arg) {
      const res = callEntry(entry, arg);
      const h = allocHandle();
      threadResults.set(h,
        typeof res === "bigint" ? res
        : typeof res === "number" ? BigInt(Math.trunc(res)) : 0n);
      return BigInt(h);
    },
    sa_pthread_join: () => 0n,
    pthread_drop() {},
    // thread identity/yield (unit 83a; interp current_id is
    // getpid, yield_now is a no-op returning 0). The pid
    // value is process-defined; shape (positive, stable
    // across calls) matches interp.
    sa_thread_current_id: () => BigInt(process.pid),
    sa_thread_yield_now: () => 0n,
    // as/into raw handle projection (unit 83b; interp
    // stores h itself as u64, 0 handle stores 0 and
    // returns 2; null out crashes in interp mem_store,
    // mirrored with a throw).
    sa_thread_as_pthread_t(h, out) {
      if (BigInt(out) === 0n)
        throw new Error("store to non-pointer");
      storeU64(out, BigInt(h));
      return BigInt(h) === 0n ? 2n : 0n;
    },
    sa_thread_into_pthread_t(h, out) {
      return env.sa_thread_as_pthread_t(h, out);
    },
    // raw join (unit 83c; interp stores u32 0 to out
    // first, raw 0 or unknown handle returns 2, known
    // handle stores u32 result, consumes it, returns 0.
    // Handle key truncates to OCaml int, as interp.
    // Null out crashes in interp mem_store, mirrored.)
    sa_thread_raw_pthread_join(raw, out) {
      if (BigInt(out) === 0n)
        throw new Error("store to non-pointer");
      storeU32(out, 0);
      const r = BigInt(raw);
      if (r === 0n) return 2n;
      const k = Number(BigInt.asIntN(63, r));
      if (!threadResults.has(k)) return 2n;
      storeU32(out, Number(threadResults.get(k) & 0xffffffffn));
      threadResults.delete(k);
      return 0n;
    },
    sa_task_spawn(entry, arg, outp) {
      const h = allocHandle();
      storeU64(outp, BigInt(h));
      if (callEntry(entry, arg) === null) return 2n;
      tasksDone.add(h);
      return 0n;
    },
    sa_task_spawn_supervised(entry, arg, _a, _b, outp) {
      return env.sa_task_spawn(entry, arg, outp);
    },
    sa_task_join: () => 0n,
    sa_task_detach(h) {
      if (tasksDone.has(Number(h))) { tasksDone.delete(Number(h)); return 0n; }
      return 2n;
    },
    sa_task_current(outp) { storeU64(outp, 0n); return 0n; },
    sa_task_live_count(outp) { storeU64(outp, 0n); return 0n; },
    sa_task_deadlock_guard_arm: () => 0n,
    sa_task_trap_info: () => 2n,
    // unit 87d: monitor mirror: done task -> fresh chan
    // (cap 1) preloaded (handle, 0), status 0; absent
    // -> out zeroed, 2. Null out crashes (mem_store).
    // net_wait mirror: out_ready u32 zeroed first (null
    // crashes), interest 0 or bits outside 1|2|4 -> 1,
    // else 2 (no net task ever ready in interp model).
    sa_task_monitor(h, out) {
      if (out === 0n) throw new Error("store to non-pointer");
      const id = Number(BigInt.asIntN(63, BigInt(h)));
      if (tasksDone.has(id)) {
        const ch = allocHandle();
        chans.set(ch, { q: [[BigInt(id), 0n]], cap: 1,
                        closed: false });
        storeU64(out, BigInt(ch));
        return 0n;
      }
      storeU64(out, 0n);
      return 2n;
    },
    sa_task_net_wait(_h, interest, _timeout, outReady) {
      if (outReady === 0n) throw new Error("store to non-pointer");
      storeU32(outReady, 0);
      const i = BigInt.asIntN(63, BigInt(interest));
      if (i === 0n || (i & ~7n) !== 0n) return 1n;
      return 2n;
    },
    sa_task_yield: () => 0n,
    sa_task_sleep_ms(ms) {
      if (BigInt.asUintN(64, ms) > 18446744073709n) return 1n;
      return sleepMs(Number(ms));
    },
    sa_task_sleep_ns(ns) { return sleepMs(Number(ns) / 1e6); },
    sa_coop_run_main(entry, arg) { callEntry(entry, arg); return 0n; },
    sa_coop_take_result(outp) { storeU32(outp, 0); return 1n; },
    sa_coop_finish: () => 0n,
    // channels (interp queue of u64 pairs)
    sa_chan_make(cap, outp) {
      const h = allocHandle();
      chans.set(h, { q: [], cap: Number(cap), closed: false });
      storeU64(outp, BigInt(h));
      return 0n;
    },
    sa_chan_send(h, ptr) {
      const c = chans.get(Number(h));
      if (!c) return 3n;
      if (c.closed) throw new Error("sa_task: send on closed channel");
      c.q.push([loadU64(ptr), loadU64(ptr + 8n)]);
      return 0n;
    },
    sa_chan_recv(h, outv, outc) {
      const c = chans.get(Number(h));
      if (!c || !c.q.length) {
        storeU64(outv, 0n); storeU64(outv + 8n, 0n); storeU64(outc, 1n);
        return 0n;
      }
      const [v, second] = c.q.shift();
      storeU64(outv, v); storeU64(outv + 8n, second); storeU64(outc, 0n);
      return 0n;
    },
    sa_chan_len(h, outp) {
      const c = chans.get(Number(h));
      if (!c) return 3n;
      storeU64(outp, BigInt(c.q.length));
      return 0n;
    },
    sa_chan_cap(h, outp) {
      const c = chans.get(Number(h));
      if (!c) return 3n;
      storeU64(outp, BigInt(c.cap));
      return 0n;
    },
    sa_chan_close(h) {
      if (h === 0n) return 1n;
      const c = chans.get(Number(h));
      if (!c) return 3n;
      c.closed = true;
      return 0n;
    },
    sa_chan_destroy(h) {
      if (h === 0n) return 1n;
      return chans.delete(Number(h)) ? 0n : 3n;
    },
    sa_chan_select(cases, ops, slots, count, hasDefault, _timeout,
                   outIndex, outClosed) {
      for (let i = 0; i < Number(count); i++) {
        const ch = Number(loadU64(cases + BigInt(i * 8)));
        const op = loadU32(ops + BigInt(i * 4));
        const c = chans.get(ch);
        if (!c) continue;
        if (op === 0) {
          if (c.q.length) {
            const [v, second] = c.q.shift();
            storeU64(slots + BigInt(i * 16), v);
            storeU64(slots + BigInt(i * 16 + 8), second);
            storeU64(outIndex, BigInt(i));
            storeU64(outClosed, 0n);
            return 0n;
          }
        } else {
          c.q.push([loadU64(slots + BigInt(i * 16)),
                    loadU64(slots + BigInt(i * 16 + 8))]);
          storeU64(outIndex, BigInt(i));
          storeU64(outClosed, 0n);
          return 0n;
        }
      }
      if (hasDefault !== 0n) {
        storeU64(outIndex, -1n);
        return 0n;
      }
      return 1073741824n;
    },
    // sync primitives (single-threaded interp state)
    sa_sync_mutex_new(outp) {
      const h = allocHandle();
      mutexes.set(h, false);
      storeU64(outp, BigInt(h));
      return 0n;
    },
    sa_sync_mutex_lock(h) { mutexes.set(Number(h), true); return 0n; },
    sa_sync_mutex_unlock(h) { mutexes.set(Number(h), false); return 0n; },
    sa_sync_mutex_try_lock(h, outp) {
      if (mutexes.get(Number(h))) { storeU32(outp, 0); return 0n; }
      mutexes.set(Number(h), true);
      storeU32(outp, 1);
      return 0n;
    },
    sa_sync_waitgroup_new(outp) {
      const h = allocHandle();
      waitgroups.set(h, 0);
      storeU64(outp, BigInt(h));
      return 0n;
    },
    sa_sync_waitgroup_add(h, delta) {
      waitgroups.set(Number(h),
        Math.max(0, (waitgroups.get(Number(h)) ?? 0) + Number(delta)));
      return 0n;
    },
    sa_sync_waitgroup_done(h) {
      waitgroups.set(Number(h),
        Math.max(0, (waitgroups.get(Number(h)) ?? 0) - 1));
      return 0n;
    },
    sa_sync_waitgroup_wait: () => 0n,
    sa_sync_rwlock_new(outp) {
      const h = allocHandle();
      rwlocks.set(h, 0);
      storeU64(outp, BigInt(h));
      return 0n;
    },
    sa_sync_rwlock_rlock(h) {
      if (!rwlocks.has(Number(h))) return 3n;
      if (rwlocks.get(Number(h)) >= 0)
        rwlocks.set(Number(h), rwlocks.get(Number(h)) + 1);
      return 0n;
    },
    sa_sync_rwlock_runlock(h) {
      if (!rwlocks.has(Number(h))) return 3n;
      if (rwlocks.get(Number(h)) > 0)
        rwlocks.set(Number(h), rwlocks.get(Number(h)) - 1);
      return 0n;
    },
    sa_sync_rwlock_lock(h) {
      if (!rwlocks.has(Number(h))) return 3n;
      rwlocks.set(Number(h), -1);
      return 0n;
    },
    sa_sync_rwlock_unlock(h) {
      if (!rwlocks.has(Number(h))) return 3n;
      rwlocks.set(Number(h), 0);
      return 0n;
    },
    sa_sync_once_new(outp) {
      const h = allocHandle();
      onces.set(h, false);
      storeU64(outp, BigInt(h));
      return 0n;
    },
    sa_sync_once_do(h, entry, arg) {
      if (!onces.has(Number(h))) return 3n;
      if (onces.get(Number(h))) return 0n;
      onces.set(Number(h), true);
      return callEntry(entry, arg) === null ? 2n : 0n;
    },
    sa_sync_destroy(h) {
      if (h === 0n) return 1n;
      const had = mutexes.delete(Number(h)) | rwlocks.delete(Number(h))
        | onces.delete(Number(h)) | waitgroups.delete(Number(h));
      return had ? 0n : 3n;
    },
    // globals
    sa_global_u64_add(ptr, len, delta, outp) {
      const key = memStr(ptr, len);
      const nv = (globalsU64.get(key) ?? 0n) + delta;
      globalsU64.set(key, nv);
      storeU64(outp, nv);
      return 0n;
    },
    sa_global_u64_set(ptr, len, v) {
      globalsU64.set(memStr(ptr, len), v);
      return 0n;
    },
    sa_global_u64_set_once(ptr, len, v, outp) {
      const key = memStr(ptr, len);
      const already = globalsU64.has(key);
      if (!already) globalsU64.set(key, v);
      storeU64(outp, already ? 1n : 0n);
      return 0n;
    },
    sa_global_u64_get(ptr, len, outp) {
      const key = memStr(ptr, len);
      if (!globalsU64.has(key)) { storeU64(outp, 0n); return 3n; }
      storeU64(outp, globalsU64.get(key));
      return 0n;
    },
    sa_global_bytes_set(ptr, len, vptr, vlen) {
      globalsBytes.set(memStr(ptr, len), memBytes(vptr, vlen));
      return 0n;
    },
    sa_global_bytes_get(ptr, len, out, cap, lenPtr) {
      const v = globalsBytes.get(memStr(ptr, len));
      if (v === undefined) { storeU64(lenPtr, 0n); return 3n; }
      return writeOut(v, out, cap, lenPtr);
    },
    // compress (node zlib; fmt 1=gzip 2=zlib 3=deflate-raw, interp codes)
    sa_std_compress_supported(outp) { storeU32(outp, 1); return 0n; },
    sa_std_compress_encode(fmt, ptr, len, outp) {
      const data = memBytes(ptr, len);
      let out;
      if (fmt === 1n) out = Z().gzipSync(data);
      else if (fmt === 2n) out = Z().deflateSync(data);
      else if (fmt === 3n) out = Z().deflateRawSync(data);
      else if (fmt === 4n) return 8n;
      else return 1n;
      const h = allocHandle();
      handles.set(h, out);
      storeU64(outp, BigInt(h));
      return 0n;
    },
    sa_std_compress_decode(fmt, ptr, len, outp) {
      const data = memBytes(ptr, len);
      let out;
      try {
        if (fmt === 1n) out = Z().gunzipSync(data);
        else if (fmt === 2n) out = Z().inflateSync(data);
        else if (fmt === 3n) out = Z().inflateRawSync(data);
        else if (fmt === 4n) return 8n;
        else return 1n;
      } catch { return 1n; }
      const h = allocHandle();
      handles.set(h, out);
      storeU64(outp, BigInt(h));
      return 0n;
    },
    sa_std_compress_buffer_data(h) {
      const v = handles.get(Number(h));
      return v === undefined ? 0n : hostAlloc(v);
    },
    sa_std_compress_buffer_len(h) {
      const v = handles.get(Number(h));
      return BigInt(v === undefined ? 0 : v.length);
    },
    sa_std_compress_buffer_free(h) {
      return handles.delete(Number(h)) ? 0n : 2n;
    },
    // multipart parse/builder (interp shapes; boundary from content-type)
    sa_std_multipart_parse(ptr, len, ctPtr, ctLen, outp) {
      const body = memBytes(ptr, len);
      const ct = memStr(ctPtr, ctLen);
      storeU64(outp, 0n);
      const m = ct.match(/boundary=([^;]+)/);
      const boundary = m ? m[1].trim().replace(/^"|"$/g, "")
        : (!ct.includes("/") && !ct.includes(";") ? ct : null);
      if (!boundary || boundary.length > 200) return 1n;
      const delim = Buffer.from("--" + boundary);
      const parts = [];
      let idx = body.indexOf(delim);
      if (idx < 0) return 1n;
      idx += delim.length;
      while (true) {
        if (body.subarray(idx, idx + 2).toString() === "--") break;
        if (body.subarray(idx, idx + 2).toString() === "\r\n") idx += 2;
        const headEnd = body.indexOf("\r\n\r\n", idx);
        if (headEnd < 0) return 1n;
        const head = body.subarray(idx, headEnd).toString("utf8");
        const bodyStart = headEnd + 4;
        const next = body.indexOf(delim, bodyStart);
        if (next < 0) return 1n;
        let bodyEnd = next;
        if (body.subarray(bodyEnd - 2, bodyEnd).toString() === "\r\n")
          bodyEnd -= 2;
        const headers = head.split("\r\n").map((line) => {
          const c = line.indexOf(":");
          return c < 0 ? [line.trim(), ""]
            : [line.slice(0, c).trim(), line.slice(c + 1).trim()];
        });
        const disp = headers.find(([k]) =>
          k.toLowerCase() === "content-disposition")?.[1] ?? "";
        const param = (n) =>
          disp.match(new RegExp(n + '="([^"]*)"'))?.[1] ?? null;
        parts.push({
          name: param("name"), filename: param("filename"),
          ct: headers.find(([k]) =>
            k.toLowerCase() === "content-type")?.[1] ?? null,
          headers, body: body.subarray(bodyStart, bodyEnd),
        });
        idx = next + delim.length;
      }
      const h = allocHandle();
      mpParsed.set(h, parts);
      storeU64(outp, BigInt(h));
      return 0n;
    },
    sa_std_multipart_free(h) {
      return mpParsed.delete(Number(h)) ? 0n : 2n;
    },
    sa_std_multipart_count(h) {
      return BigInt(mpParsed.get(Number(h))?.length ?? 0);
    },
    sa_std_multipart_part_name(h, idx, out, cap, lenPtr) {
      const p = mpParsed.get(Number(h))?.[Number(idx)];
      if (!p) return 3n;
      if (p.name === null) { storeU64(lenPtr, 0n); return 100n; }
      return writeOut(p.name, out, cap, lenPtr);
    },
    sa_std_multipart_part_filename(h, idx, out, cap, lenPtr) {
      const p = mpParsed.get(Number(h))?.[Number(idx)];
      if (!p) return 3n;
      if (p.filename === null) { storeU64(lenPtr, 0n); return 100n; }
      return writeOut(p.filename, out, cap, lenPtr);
    },
    sa_std_multipart_part_content_type(h, idx, out, cap, lenPtr) {
      const p = mpParsed.get(Number(h))?.[Number(idx)];
      if (!p) return 3n;
      if (p.ct === null) { storeU64(lenPtr, 0n); return 100n; }
      return writeOut(p.ct, out, cap, lenPtr);
    },
    sa_std_multipart_part_header(h, idx, nPtr, nLen, out, cap, lenPtr) {
      const p = mpParsed.get(Number(h))?.[Number(idx)];
      if (!p) return 3n;
      const name = memStr(nPtr, nLen).toLowerCase();
      const v = p.headers.find(([k]) => k.toLowerCase() === name)?.[1];
      if (v === undefined) return 3n;
      return writeOut(v, out, cap, lenPtr);
    },
    sa_std_multipart_part_body(h, idx, outPtr, outLen) {
      const p = mpParsed.get(Number(h))?.[Number(idx)];
      if (!p) return 3n;
      storeU64(outPtr, hostAlloc(p.body));
      storeU64(outLen, BigInt(p.body.length));
      return 0n;
    },
    sa_std_multipart_builder_new(outp) {
      const boundary =
        `----sa-std-multipart-${process.pid}-${S.mpBndCounter++}`;
      const h = allocHandle();
      mpBuilders.set(h, { boundary, body: Buffer.alloc(0), finished: false });
      storeU64(outp, BigInt(h));
      return 0n;
    },
    sa_std_multipart_builder_free(h) {
      return mpBuilders.delete(Number(h)) ? 0n : 2n;
    },
    sa_std_multipart_builder_add_field(h, nPtr, nLen, vPtr, vLen) {
      const b = mpBuilders.get(Number(h));
      if (!b) return 2n;
      if (b.finished) return 1n;
      const esc = (x) => x.replace(/"/g, '\\"');
      b.body = Buffer.concat([b.body, Buffer.from(
        `--${b.boundary}\r\nContent-Disposition: form-data; ` +
        `name="${esc(memStr(nPtr, nLen))}"\r\n\r\n`), memBytes(vPtr, vLen),
        Buffer.from("\r\n")]);
      return 0n;
    },
    sa_std_multipart_builder_add_file(h, nPtr, nLen, fPtr, fLen,
                                      ctPtr, ctLen, dPtr, dLen) {
      const b = mpBuilders.get(Number(h));
      if (!b) return 2n;
      if (b.finished) return 1n;
      const esc = (x) => x.replace(/"/g, '\\"');
      b.body = Buffer.concat([b.body, Buffer.from(
        `--${b.boundary}\r\nContent-Disposition: form-data; ` +
        `name="${esc(memStr(nPtr, nLen))}"; ` +
        `filename="${esc(memStr(fPtr, fLen))}"\r\n` +
        `Content-Type: ${memStr(ctPtr, ctLen)}\r\n\r\n`),
        memBytes(dPtr, dLen), Buffer.from("\r\n")]);
      return 0n;
    },
    sa_std_multipart_builder_boundary(h, out, cap, lenPtr) {
      const b = mpBuilders.get(Number(h));
      if (!b) return 2n;
      return writeOut(b.boundary, out, cap, lenPtr);
    },
    sa_std_multipart_builder_content_type(h, out, cap, lenPtr) {
      const b = mpBuilders.get(Number(h));
      if (!b) return 2n;
      return writeOut(`multipart/form-data; boundary=${b.boundary}`,
                      out, cap, lenPtr);
    },
    sa_std_multipart_builder_finish(h, outp) {
      storeU64(outp, 0n);
      const b = mpBuilders.get(Number(h));
      if (!b) return 2n;
      if (b.finished) return 1n;
      b.finished = true;
      const bytes = Buffer.concat(
        [b.body, Buffer.from(`--${b.boundary}--\r\n`)]);
      const bh = allocHandle();
      handles.set(bh, bytes);
      storeU64(outp, BigInt(bh));
      return 0n;
    },
    sa_std_multipart_buffer_data(h) {
      const v = handles.get(Number(h));
      return v === undefined ? 0n : hostAlloc(v);
    },
    sa_std_multipart_buffer_len(h) {
      const v = handles.get(Number(h));
      return BigInt(v === undefined ? 0 : v.length);
    },
    sa_std_multipart_buffer_free(h) {
      return handles.delete(Number(h)) ? 0n : 2n;
    },
    // ---- unit 39: fs file family (sa_std_fs_* + sa_fs_file_*),
    // interp semantics: status codes 1 inval / 2 bad handle /
    // 3 not found / 4 permission / 5 nomem / 6 other; out-params
    // zeroed before the attempt where interp does so.
  };
}
function extChunk1(H, S) {
  const { memBytes, memU8, memStr, hostAlloc, storeU64, storeU32, loadU64, loadU32, writeOut, callEntry, sleepMs, fmtHandle, hostMalloc, handles, allocHandle, env, Z, OS, FS, fsFiles, getMemory, procRpc, finishStd, noteErrno } = H;
  const { idmaps, idsets, memory } = S;

      const errCode = (e) => { noteErrno(e); return ({ ENOENT: 3n, EACCES: 4n, EPERM: 4n,
        EINVAL: 1n, EFAULT: 1n, EBADF: 2n, ENOMEM: 5n,
        EEXIST: 6n }[e?.code] ?? 6n); };
      const pathOf = (ptr, len) => memStr(ptr, len);
      const openFlags = (flags, custom) => {
        const F = FS().constants;
        const read = flags & 1, write = flags & 2, create = flags & 4,
              trunc = flags & 8, append = flags & 16;
        let fl = (read && (write || append)) ? F.O_RDWR
          : (write || append) ? F.O_WRONLY : F.O_RDONLY;
        if (create) fl |= F.O_CREAT;
        if (trunc) fl |= F.O_TRUNC;
        if (append) fl |= F.O_APPEND;
        if (custom & 128) fl |= F.O_EXCL;
        return fl;
      };
      const doOpen = (path, flags, cmode, custom) => {
        const fs = FS();
        if (custom & 131072) {
          if (fs.lstatSync(path).isSymbolicLink()) {
            const e = new Error("ELOOP"); e.code = "ELOOP"; throw e;
          }
        }
        if (custom & 65536) {
          if (!fs.statSync(path).isDirectory()) {
            const e = new Error("ENOTDIR"); e.code = "ENOTDIR"; throw e;
          }
        }
        const fd = fs.openSync(path, openFlags(flags, custom), cmode);
        const h = allocHandle();
        fsFiles.set(h, { fd, path });
        return h;
      };
      const getFile = (h) => fsFiles.get(Number(h)) ?? null;
      const readInto = (f, bufPtr, cap) => {
        if (cap <= 0) return 0;
        if (f.proc) { // unit 41: child stdio pipe handle
          const r = procRpc({ op: "proc_read", id: f.proc.wid,
            which: f.proc.which === "err" ? 1 : 0, max: cap });
          if (r.error) { const e = new Error(r.error); e.code = r.error; throw e; }
          const data = Buffer.from(r.data, "base64");
          if (data.length)
            new Uint8Array(memory.buffer).set(data, Number(bufPtr));
          return data.length;
        }
        const buf = Buffer.alloc(cap);
        const n = FS().readSync(f.fd, buf, 0, cap, f.pos ?? 0);
        f.pos = (f.pos ?? 0) + n;
        if (n > 0)
          new Uint8Array(memory.buffer).set(buf.subarray(0, n),
                                            Number(bufPtr));
        return n;
      };
      const writeAll = (f, data) => {
        if (f.proc) { // unit 41: child stdin pipe handle
          const r = procRpc({ op: "proc_write", id: f.proc.wid,
            data: Buffer.from(data).toString("base64") });
          if (r.error) { const e = new Error(r.error); e.code = r.error; throw e; }
          return;
        }
        let off = 0;
        while (off < data.length) {
          const n = FS().writeSync(f.fd, data, off, data.length - off,
                                   (f.pos ?? 0) + off);
          off += n;
        }
        f.pos = (f.pos ?? 0) + off;
      };
      const seek = (fd, whence, offset) => {
        const fs = FS();
        if (whence === 0) return fs.fstatSync(fd) && setPos(fd, offset);
        const cur = curPos(fd);
        if (whence === 1) return setPos(fd, cur + offset);
        if (whence === 2) return setPos(fd, fs.fstatSync(fd).size + offset);
        const e = new Error("whence"); e.code = "EINVAL"; throw e;
      };
      // node has no lseek; track position per handle instead.
      const posOf = (f) => f.pos ?? 0;
      const curPos = (fd) => {
        for (const f of fsFiles.values()) if (f.fd === fd) return posOf(f);
        return 0;
      };
      const setPos = (fd, pos) => {
        for (const f of fsFiles.values()) if (f.fd === fd) f.pos = pos;
        return pos;
      };
      const metaJson = (path) => {
        const st = FS().lstatSync(path);
        const ts = (t) => Math.floor(t);
        return JSON.stringify({
          createdAtMs: ts(st.ctimeMs), isDirectory: st.isDirectory(),
          isFile: st.isFile(), isSymlink: st.isSymbolicLink(),
          modifiedAtMs: ts(st.mtimeMs), accessedAtMs: ts(st.atimeMs),
          changedAtMs: ts(st.ctimeMs), size: st.size,
          mode: st.mode & 0o7777, uid: st.uid, gid: st.gid,
          dev: st.dev, ino: st.ino, nlink: st.nlink, rdev: 0,
          blksize: st.blksize ?? 4096, blocks: st.blocks ?? 0 });
      };
      const entries = new Map(); // dir entries handles
      const metas = new Map();
      return {
        sa_fs_file_open(ptr, len, flags) {
          try { return BigInt(doOpen(pathOf(ptr, len), Number(flags),
                                     0o666, 0)); }
          catch (e) { return errCode(e); }
        },
        sa_fs_file_create(ptr, len) {
          try {
            const fd = FS().openSync(pathOf(ptr, len), "w", 0o666);
            FS().closeSync(fd); return 0n;
          } catch (e) { return errCode(e); }
        },
        sa_fs_file_close(h) {
          const f = getFile(h);
          if (!f) return 2n;
          fsFiles.delete(Number(h));
          // unit 60b: std_fd dup aliases share the entry
          f.refs = (f.refs ?? 1) - 1;
          if (f.refs > 0) return 0n;
          if (f.proc) {
            if (f.proc.which === "in")
              procRpc({ op: "proc_stdin_close", id: f.proc.wid });
            return 0n;
          }
          if (!f.bare) try { FS().closeSync(f.fd); } catch {}
          return 0n;
        },
        sa_fs_file_read(h, buf, cap) {
          const f = getFile(h); if (!f) return 2n;
          try { readInto(f, buf, Number(cap)); return 0n; }
          catch (e) { return errCode(e); }
        },
        sa_fs_file_read_exact(h, buf, len) {
          const f = getFile(h); if (!f) return 2n;
          try {
            const want = Number(len), data = Buffer.alloc(want);
            let got = 0;
            while (got < want) {
              const n = FS().readSync(f.fd, data, got, want - got,
                                      (f.pos ?? 0) + got);
              if (n <= 0) return 6n;
              got += n;
            }
            f.pos = (f.pos ?? 0) + want;
            new Uint8Array(memory.buffer).set(data, Number(buf));
            return 0n;
          } catch { return 6n; }
        },
        sa_fs_file_write(h, ptr, len) {
          const f = getFile(h); if (!f) return 2n;
          try { writeAll(f, memBytes(ptr, len)); return 0n; }
          catch { return 6n; }
        },
        sa_fs_file_write_all(h, ptr, len) {
          return this.sa_fs_file_write(h, ptr, len);
        },
        sa_fs_file_flush() { return 0n; },
        sa_fs_file_sync(h) {
          const f = getFile(h); if (!f) return 2n;
          try { FS().fsyncSync(f.fd); return 0n; } catch { return 6n; }
        },
        sa_fs_file_sync_data(h) {
          const f = getFile(h); if (!f) return 2n;
          try { FS().fdatasyncSync(f.fd); return 0n; } catch { return 6n; }
        },
        sa_fs_file_truncate(h, size) {
          const f = getFile(h); if (!f) return 2n;
          if (!f.path) return 6n;
          try { FS().truncateSync(f.path, Number(size)); return 0n; }
          catch (e) { return errCode(e); }
        },
        sa_fs_file_seek(h, whence, offset) {
          const f = getFile(h); if (!f) return 2n;
          try { seek(f.fd, Number(whence), Number(offset)); return 0n; }
          catch (e) { return e.code === "EINVAL" ? 1n : errCode(e); }
        },
        // fs_watch family (unit 60a): interp/asm have no watcher
        // backend -- create zeroes the out handle and every entry
        // returns 8 (unsupported), out-params otherwise untouched.
        // Mirror exactly; a real inotify surface would diverge
        // from both other backends.
        sa_fs_watch_create(out) { storeU64(out, 0n); return 8n; },
        sa_fs_watch_add() { return 8n; },
        sa_fs_watch_remove() { return 8n; },
        sa_fs_watch_poll() { return 8n; },
        sa_fs_watch_next() { return 8n; },
        sa_fs_watch_close() { return 8n; },
        sa_std_fs_open_read(ptr, len, out) {
          storeU64(out, 0n);
          try {
            const fd = FS().openSync(pathOf(ptr, len), "r");
            const h = allocHandle();
            fsFiles.set(h, { fd, path: pathOf(ptr, len), pos: 0 });
            storeU64(out, BigInt(h)); return 0n;
          } catch (e) { return errCode(e); }
        },
        sa_std_fs_open_write(ptr, len, trunc, out) {
          storeU64(out, 0n);
          try {
            const F = FS().constants;
            let fl = F.O_RDWR | F.O_CREAT;
            if (trunc !== 0n) fl |= F.O_TRUNC;
            const fd = FS().openSync(pathOf(ptr, len), fl, 0o666);
            const h = allocHandle();
            fsFiles.set(h, { fd, path: pathOf(ptr, len), pos: 0 });
            storeU64(out, BigInt(h)); return 0n;
          } catch (e) { return errCode(e); }
        },
        sa_std_fs_open_options(ptr, len, flags, cmode, custom, out) {
          storeU64(out, 0n);
          try {
            const h = doOpen(pathOf(ptr, len), Number(flags),
                             Number(cmode), Number(custom));
            storeU64(out, BigInt(h)); return 0n;
          } catch (e) { return errCode(e); }
        },
        sa_std_fs_open_create_excl(ptr, len, out) {
          storeU64(out, 0n);
          try {
            const h = doOpen(pathOf(ptr, len), 1 | 2 | 4, 0o666, 128);
            storeU64(out, BigInt(h)); return 0n;
          } catch (e) { return errCode(e); }
        },
        sa_std_fs_file_from_raw_fd(fd, out) {
          storeU64(out, 0n);
          if (Number(fd) < 0) return 1n;
          const h = allocHandle();
          fsFiles.set(h, { fd: Number(fd), path: "", pos: 0 });
          storeU64(out, BigInt(h)); return 0n;
        },
        sa_std_fs_file_read(h, buf, cap, outN) {
          const f = getFile(h); if (!f) return 2n;
          try {
            const n = readInto(f, buf, Number(cap));
            if (outN !== 0n && outN !== undefined) storeU64(outN, BigInt(n));
            return 0n;
          } catch { return 6n; }
        },
        // unit 87c: std read mirror: out u64 zeroed first
        // (null out crashes like interp mem_store), absent
        // handle -> 2, cap <= 0 reads nothing -> 0, read
        // errors fs_err_code; null buf reads and drops
        // the data (interp mem_copy_in null is a no-op),
        // status 0 with out = n, position advanced.
        sa_std_read(h, buf, cap, outN) {
          if (outN === 0n) throw new Error("store to non-pointer");
          storeU64(outN, 0n);
          const f = getFile(h); if (!f) return 2n;
          try {
            const c = Number(BigInt.asIntN(63, BigInt(cap)));
            const n = readInto(f, buf === 0n && c > 0
              ? hostMalloc(c) : buf, c);
            storeU64(outN, BigInt(n));
            return 0n;
          } catch (e) { return errCode(e); }
        },
        sa_std_fs_file_read_at(h, buf, cap, offset, outN) {
          const f = getFile(h); if (!f) return 2n;
          try {
            const data = Buffer.alloc(Math.max(0, Number(cap)));
            const n = data.length
              ? FS().readSync(f.fd, data, 0, data.length, Number(offset))
              : 0;
            if (n > 0)
              new Uint8Array(memory.buffer).set(data.subarray(0, n),
                                                Number(buf));
            if (outN !== 0n && outN !== undefined) storeU64(outN, BigInt(n));
            return 0n;
          } catch { return 6n; }
        },
        sa_std_fs_file_read_exact_at(h, buf, len, offset) {
          const f = getFile(h); if (!f) return 2n;
          try {
            const want = Number(len), data = Buffer.alloc(want);
            let got = 0;
            while (got < want) {
              const n = FS().readSync(f.fd, data, got, want - got,
                                      Number(offset) + got);
              if (n <= 0) return 6n;
              got += n;
            }
            new Uint8Array(memory.buffer).set(data, Number(buf));
            return 0n;
          } catch { return 6n; }
        },
        sa_std_fs_file_write(h, ptr, len, outN) {
          const f = getFile(h); if (!f) return 2n;
          try {
            if (f.proc) {
              writeAll(f, memBytes(ptr, len));
              if (outN !== 0n && outN !== undefined)
                storeU64(outN, BigInt(len));
              return 0n;
            }
            const n = FS().writeSync(f.fd, memBytes(ptr, len), 0,
                                     Number(len), f.pos ?? 0);
            f.pos = (f.pos ?? 0) + n;
            if (outN !== 0n && outN !== undefined) storeU64(outN, BigInt(n));
            return 0n;
          } catch { return 6n; }
        },
        sa_std_fs_file_write_at(h, ptr, len, offset, outN) {
          const f = getFile(h); if (!f) return 2n;
          try {
            const n = FS().writeSync(f.fd, memBytes(ptr, len), 0,
                                     Number(len), Number(offset));
            if (outN !== 0n && outN !== undefined) storeU64(outN, BigInt(n));
            return 0n;
          } catch { return 6n; }
        },
        sa_std_fs_file_write_all_at(h, ptr, len, offset) {
          const f = getFile(h); if (!f) return 2n;
          try {
            const data = memBytes(ptr, len);
            let off = 0;
            while (off < data.length)
              off += FS().writeSync(f.fd, data, off, data.length - off,
                                    Number(offset) + off);
            return 0n;
          } catch { return 6n; }
        },
        sa_std_fs_file_seek(h, whence, offset, outPos) {
          const f = getFile(h); if (!f) return 2n;
          try {
            const pos = seek(f.fd, Number(whence), Number(offset));
            if (outPos !== 0n && outPos !== undefined)
              storeU64(outPos, BigInt(pos));
            return 0n;
          } catch (e) { return e.code === "EINVAL" ? 1n : errCode(e); }
        },
        sa_std_fs_remove(ptr, len) {
          try { FS().unlinkSync(pathOf(ptr, len)); return 0n; }
          catch (e) { return errCode(e); }
        },
        // unit 62b: sa_fs_remove family; interp unlink/rmdir and
        // rm_tree (lstat recursion: symlink-to-dir unlinks the
        // link, remove_dir_all on a file unlinks it, partial
        // failure propagates fs_err_code). len <= 0 reads the
        // empty path (interp bytes_of_ptr) -> ENOENT 3; null ptr
        // with len > 0 -> 6.
        ...(() => {
          const rmPath = (ptr, len) =>
            Number(BigInt.asIntN(63, BigInt(len))) <= 0
              ? "" : pathOf(ptr, len);
          const rmTree = (p) => {
            const fs = FS();
            if (fs.lstatSync(p).isDirectory()) {
              for (const n of fs.readdirSync(p))
                rmTree(p.endsWith("/") ? p + n : p + "/" + n);
              fs.rmdirSync(p);
            } else fs.unlinkSync(p);
          };
          const wrap = (f) => (ptr, len) => {
            try { f(rmPath(ptr, len)); return 0n; }
            catch (e) { return errCode(e); }
          };
          return {
            sa_fs_remove_file: wrap((p) => FS().unlinkSync(p)),
            sa_fs_remove_dir: wrap((p) => FS().rmdirSync(p)),
            sa_fs_remove_dir_all: wrap(rmTree),
            sa_fs_remove_path: wrap(rmTree),
          };
        })(),
        // unit 68c: sa_fs_create family; interp Unix.mkdir
        // (single level, mode 0o777 or arg, umask applies).
        // Existing dir/file -> EEXIST 6, missing parent ->
        // ENOENT 3, len <= 0 empty path -> 3, null ptr with
        // len > 0 -> 6. Mode masked to 0o7777 as the kernel
        // does (node rejects negative modes outright).
        ...(() => {
          const createDir = (ptr, len, mode) => {
            try {
              if (ptr === 0n && Number(BigInt.asIntN(63, BigInt(len))) > 0)
                return 6n;
              const p = Number(BigInt.asIntN(63, BigInt(len))) <= 0
                ? "" : pathOf(ptr, len);
              FS().mkdirSync(p, mode & 0o7777);
              return 0n;
            } catch (e) { return errCode(e); }
          };
          return {
            sa_fs_create_dir: (ptr, len) => createDir(ptr, len, 0o777),
            sa_fs_create_dir_mode: (ptr, len, mode) =>
              createDir(ptr, len,
                Number(BigInt.asIntN(63, BigInt(mode)))),
          };
        })(),
        // unit 68d: sa_fs_make family; interp fs_mkdir_p walks
        // '/'-split parts (skipping "" and "." only, ".." is
        // attempted and its EEXIST swallowed), mkdir each
        // prefix with mode, EEXIST swallowed at every level
        // (a file prefix passes, the next level fails
        // ENOTDIR -> 6). Empty path and "." are no-op 0;
        // null ptr with len > 0 -> 6.
        ...(() => {
          const mkdirP = (path, mode) => {
            let cur = path.startsWith("/") ? "/" : "";
            for (const part of path.split("/")) {
              if (part === "" || part === ".") continue;
              cur = cur === "" ? part
                : cur.endsWith("/") ? cur + part : cur + "/" + part;
              try { FS().mkdirSync(cur, mode & 0o7777); }
              catch (e) { if (e?.code !== "EEXIST") throw e; }
            }
          };
          const makeDir = (ptr, len, mode) => {
            try {
              const n = Number(BigInt.asIntN(63, BigInt(len)));
              if (ptr === 0n && n > 0) return 6n;
              mkdirP(n <= 0 ? "" : pathOf(ptr, len), mode);
              return 0n;
            } catch (e) { return errCode(e); }
          };
          return {
            sa_fs_make_dir: (ptr, len) => makeDir(ptr, len, 0o777),
            sa_fs_make_dir_mode: (ptr, len, mode) =>
              makeDir(ptr, len,
                Number(BigInt.asIntN(63, BigInt(mode)))),
          };
        })(),
        // unit 69a: sa_fs_read family; interp open O_RDONLY
        // then fs_read_all_fd capped at maxb (content is the
        // first maxb bytes, truncation is success; maxb <= 0
        // reads nothing but the open still happens, maxb < 0
        // then fails the length check -> 6). len <= 0 empty
        // path -> ENOENT 3, null ptr with len > 0 -> 6.
        // base64 returns fallible [status, fmt handle]; view
        // zeroes both outs before the attempt, on success
        // stores a fresh hostAlloc ptr (interp intern cache)
        // and the content length, returns status.
        ...(() => {
          const readCapped = (ptr, len, maxb) => {
            const n = Number(BigInt.asIntN(63, BigInt(len)));
            if (ptr === 0n && n > 0) throw { code: "EFAULT_HOST" };
            const fd = FS().openSync(n <= 0 ? "" : pathOf(ptr, len), "r");
            try {
              const cap = Number(BigInt.asIntN(63, BigInt(maxb)));
              const chunks = [];
              let total = 0;
              while (total < cap) {
                const want = Math.min(8192, cap - total);
                const buf = Buffer.alloc(want);
                const got = FS().readSync(fd, buf, 0, want, null);
                if (got <= 0) break;
                chunks.push(buf.subarray(0, got));
                total += got;
              }
              return { data: Buffer.concat(chunks), cap };
            } finally { FS().closeSync(fd); }
          };
          return {
            sa_fs_read_file_base64(ptr, len, maxb) {
              try {
                const { data, cap } = readCapped(ptr, len, maxb);
                if (data.length > cap) return [6n, 0n];
                return [0n, fmtHandle(data.toString("base64"))];
              } catch (e) {
                return [e?.code === "EFAULT_HOST" ? 6n : errCode(e), 0n];
              }
            },
            sa_fs_read_file_view(ptr, len, maxb, outPtr, outLen) {
              storeU64(outPtr, 0n);
              storeU64(outLen, 0n);
              try {
                const { data, cap } = readCapped(ptr, len, maxb);
                if (data.length > cap) return 6n;
                storeU64(outPtr, hostAlloc(data));
                storeU64(outLen, BigInt(data.length));
                return 0n;
              } catch (e) {
                return e?.code === "EFAULT_HOST" ? 6n : errCode(e);
              }
            },
          };
        })(),
        // unit 69b: sa_fs_set family; interp Unix.chmod /
        // Unix.utimes (both follow symlinks, fs_err_code).
        // len <= 0 empty path -> ENOENT 3, null ptr with
        // len > 0 -> 6. Mode masked to 0o7777 as the kernel
        // does (node rejects negative modes outright).
        // Times are ms since epoch converted to float
        // seconds, accessed first then modified.
        ...(() => {
          const setPath = (ptr, len) => {
            const n = Number(BigInt.asIntN(63, BigInt(len)));
            if (ptr === 0n && n > 0) throw { code: "EFAULT_HOST" };
            return n <= 0 ? "" : pathOf(ptr, len);
          };
          const wrap = (f) => (...args) => {
            try { f(...args); return 0n; }
            catch (e) {
              return e?.code === "EFAULT_HOST" ? 6n : errCode(e);
            }
          };
          return {
            sa_fs_set_permissions: wrap((ptr, len, mode) =>
              FS().chmodSync(setPath(ptr, len),
                Number(BigInt.asIntN(63, BigInt(mode))) & 0o7777)),
            // Date objects: numeric seconds < 0 become "now"
            // in node/libuv, interp sets pre-epoch times.
            // Both zero is interp Unix.utimes NULL times:
            // set both to the current time, not the epoch.
            sa_fs_set_times_ms: wrap((ptr, len, accessed, modified) => {
              const a = Number(BigInt.asIntN(63, BigInt(accessed)));
              const m = Number(BigInt.asIntN(63, BigInt(modified)));
              const now = a === 0 && m === 0 ? new Date() : null;
              FS().utimesSync(setPath(ptr, len),
                now ?? new Date(a), now ?? new Date(m));
            }),
          };
        })(),
        // unit 75a: sa_fs_mkdir_p + sa_fs_rename; interp
        // mkdir_p is fs_mkdir_p path 0o777 (same walk as
        // make_dir unit 68d), rename is Unix.rename. len
        // <= 0 reads the empty path (mkdir_p no-op 0,
        // rename ENOENT 3), null ptr with len > 0 -> 6.
        ...(() => {
          const pathArg = (ptr, len) => {
            const n = Number(BigInt.asIntN(63, BigInt(len)));
            if (ptr === 0n && n > 0) throw { code: "EFAULT_HOST" };
            return n <= 0 ? "" : pathOf(ptr, len);
          };
          const wrap = (f) => (...args) => {
            try { f(...args); return 0n; }
            catch (e) {
              return e?.code === "EFAULT_HOST" ? 6n : errCode(e);
            }
          };
          return {
            sa_fs_mkdir_p: wrap((ptr, len) => {
              const path = pathArg(ptr, len);
              let cur = path.startsWith("/") ? "/" : "";
              for (const part of path.split("/")) {
                if (part === "" || part === ".") continue;
                cur = cur === "" ? part
                  : cur.endsWith("/") ? cur + part : cur + "/" + part;
                try { FS().mkdirSync(cur, 0o777); }
                catch (e) { if (e?.code !== "EEXIST") throw e; }
              }
            }),
            sa_fs_rename: wrap((fptr, flen, tptr, tlen) =>
              FS().renameSync(pathArg(fptr, flen),
                              pathArg(tptr, tlen))),
          };
        })(),
        // unit 75b: sa_fs_symlink + sa_fs_hard_link; interp
        // Unix.symlink target linkp / Unix.link from to,
        // fs_err_code. Empty target/link path -> ENOENT 3,
        // existing link path -> EEXIST 6, null+len>0 -> 6.
        ...(() => {
          const pathArg = (ptr, len) => {
            const n = Number(BigInt.asIntN(63, BigInt(len)));
            if (ptr === 0n && n > 0) throw { code: "EFAULT_HOST" };
            return n <= 0 ? "" : pathOf(ptr, len);
          };
          const wrap = (f) => (...args) => {
            try { f(...args); return 0n; }
            catch (e) {
              return e?.code === "EFAULT_HOST" ? 6n : errCode(e);
            }
          };
          return {
            sa_fs_symlink: wrap((tptr, tlen, lptr, llen) =>
              FS().symlinkSync(pathArg(tptr, tlen),
                               pathArg(lptr, llen))),
            sa_fs_hard_link: wrap((fptr, flen, tptr, tlen) =>
              FS().linkSync(pathArg(fptr, flen),
                            pathArg(tptr, tlen))),
          };
        })(),
        // unit 75c: sa_fs_copy_file + sa_fs_write_file_base64;
        // interp copy reads source capped at 256MiB
        // (fs_read_all_fd) then writes O_WRONLY|O_CREAT|
        // O_TRUNC 0o666 (same path is safe: read completes
        // before trunc; dir source read fails EISDIR -> 6).
        // write_file_base64 strict-decodes first (interp
        // base64_decode_exn: length multiple of 4, '=' only
        // honoured at group positions 2/3, anything else
        // raises -> 6 and no file is created), then same
        // write. len <= 0 empty path/data, null+len>0 -> 6.
        ...(() => {
          const pathArg = (ptr, len) => {
            const n = Number(BigInt.asIntN(63, BigInt(len)));
            if (ptr === 0n && n > 0) throw { code: "EFAULT_HOST" };
            return n <= 0 ? "" : pathOf(ptr, len);
          };
          const dataArg = (ptr, len) => {
            const n = Number(BigInt.asIntN(63, BigInt(len)));
            if (ptr === 0n && n > 0) throw { code: "EFAULT_HOST" };
            return n <= 0 ? Buffer.alloc(0) : memBytes(ptr, n);
          };
          const writeAll = (path, data) => {
            const fd = FS().openSync(path, "w", 0o666);
            try {
              let off = 0;
              while (off < data.length)
                off += FS().writeSync(fd, data, off,
                                      data.length - off, null);
            } finally { FS().closeSync(fd); }
          };
          const b64Strict = (buf) => {
            const val = (c) => {
              if (c >= 65 && c <= 90) return c - 65;
              if (c >= 97 && c <= 122) return c - 71;
              if (c >= 48 && c <= 57) return c + 4;
              if (c === 43) return 62;
              if (c === 47) return 63;
              throw { code: "EFAULT_HOST" };
            };
            const out = [];
            for (let i = 0; i < buf.length; i += 4) {
              if (buf.length - i < 4) throw { code: "EFAULT_HOST" };
              const c2 = buf[i + 2], c3 = buf[i + 3];
              const v0 = val(buf[i]), v1 = val(buf[i + 1]);
              const v2 = c2 === 61 ? 0 : val(c2);
              const v3 = c3 === 61 ? 0 : val(c3);
              out.push((v0 << 2) | (v1 >> 4));
              if (c2 !== 61) out.push(((v1 & 15) << 4) | (v2 >> 2));
              if (c3 !== 61) out.push(((v2 & 3) << 6) | v3);
            }
            return Buffer.from(out);
          };
          const wrap = (f) => (...args) => {
            try { f(...args); return 0n; }
            catch (e) {
              return e?.code === "EFAULT_HOST" ? 6n : errCode(e);
            }
          };
          return {
            sa_fs_copy_file: wrap((fptr, flen, tptr, tlen) => {
              const from = pathArg(fptr, flen);
              const to = pathArg(tptr, tlen);
              const fd = FS().openSync(from, "r");
              let data;
              try {
                const chunks = [];
                let total = 0;
                while (total < 268435456) {
                  const want = Math.min(8192, 268435456 - total);
                  const buf = Buffer.alloc(want);
                  const got = FS().readSync(fd, buf, 0, want, null);
                  if (got <= 0) break;
                  chunks.push(buf.subarray(0, got));
                  total += got;
                }
                data = Buffer.concat(chunks);
              } finally { FS().closeSync(fd); }
              writeAll(to, data);
            }),
            sa_fs_write_file_base64: wrap((ptr, len, dptr, dlen) => {
              const path = pathArg(ptr, len);
              const data = b64Strict(dataArg(dptr, dlen));
              writeAll(path, data);
            }),
          };
        })(),
        // unit 75d: sa_fs_mkfifo + sa_fs_chown; interp
        // Unix.mkfifo path mode (umask applies) and
        // Unix.chown with -1 for absent uid/gid (has_uid/
        // has_gid flags; note interp lchown shares this
        // arm and also follows symlinks). Node has no
        // mkfifoSync, so mkfifo goes through a python3
        // ctypes libc call (keyring unit 67 route),
        // errno mapped through fs_err_code; no python3
        // -> 6. chownSync accepts -1 (verified).
        ...(() => {
          const pathArg = (ptr, len) => {
            const n = Number(BigInt.asIntN(63, BigInt(len)));
            if (ptr === 0n && n > 0) throw { code: "EFAULT_HOST" };
            return n <= 0 ? "" : pathOf(ptr, len);
          };
          const errnoCode = (e) => ({ 2: 3n, 13: 4n, 1: 4n,
            22: 1n, 14: 1n, 9: 2n, 12: 5n, 17: 6n }[e] ?? 6n);
          return {
            sa_fs_mkfifo(ptr, len, mode) {
              try {
                const path = pathArg(ptr, len);
                const m = Number(BigInt.asIntN(63, BigInt(mode)));
                const r = CP().spawnSync("python3", ["-c",
                  "import ctypes,sys;" +
                  "libc=ctypes.CDLL(None,use_errno=True);" +
                  "rc=libc.mkfifo(sys.argv[1].encode()," +
                  "int(sys.argv[2]));" +
                  "sys.exit(0 if rc==0 else ctypes.get_errno())",
                  path, String(m)], { encoding: "utf8" });
                if (r.error || r.status === null) return 6n;
                return r.status === 0 ? 0n : errnoCode(r.status);
              } catch (e) {
                return e?.code === "EFAULT_HOST" ? 6n : errCode(e);
              }
            },
            sa_fs_chown(ptr, len, uid, gid, hasUid, hasGid) {
              try {
                FS().chownSync(pathArg(ptr, len),
                  BigInt(hasUid) !== 0n
                    ? Number(BigInt.asIntN(63, BigInt(uid))) : -1,
                  BigInt(hasGid) !== 0n
                    ? Number(BigInt.asIntN(63, BigInt(gid))) : -1);
                return 0n;
              } catch (e) {
                return e?.code === "EFAULT_HOST" ? 6n : errCode(e);
              }
            },
          };
        })(),
        // unit 86b: sa_fs_chroot + sa_fs_fchown; interp
        // Unix.chroot / Unix.fchown (absent handle -> 2,
        // -1 for absent uid/gid flags, fs_err_code map).
        // Node has no chrootSync; chroot is attempted in
        // a python3 ctypes child (mkfifo route) so the
        // host process root never changes -- a successful
        // chroot therefore does not affect later host fs
        // ops, unlike interp which chroots itself
        // (disclosed fork; return codes mirror). No
        // python3 -> 6. fchownSync accepts -1.
        ...(() => {
          const pathArg = (ptr, len) => {
            const n = Number(BigInt.asIntN(63, BigInt(len)));
            if (ptr === 0n && n > 0) throw { code: "EFAULT_HOST" };
            return n <= 0 ? "" : memStr(ptr, len);
          };
          const errCode = (e) => { noteErrno(e); return ({
            ENOENT: 3n, EACCES: 4n, EPERM: 4n, EINVAL: 1n,
            EFAULT: 1n, EBADF: 2n, ENOMEM: 5n, EEXIST: 6n,
          }[e?.code] ?? 6n); };
          const errnoName = { 1: "EPERM", 2: "ENOENT",
            9: "EBADF", 12: "ENOMEM", 13: "EACCES",
            14: "EFAULT", 17: "EEXIST", 20: "ENOTDIR",
            22: "EINVAL", 36: "ENAMETOOLONG", 40: "ELOOP" };
          const errnoCode = (e) => {
            if (errnoName[e]) noteErrno({ code: errnoName[e] });
            return ({ 2: 3n, 13: 4n, 1: 4n, 22: 1n, 14: 1n,
              9: 2n, 12: 5n, 17: 6n }[e] ?? 6n);
          };
          return {
            sa_fs_chroot(ptr, len) {
              try {
                const path = pathArg(ptr, len);
                const r = CP().spawnSync("python3", ["-c",
                  "import ctypes,sys;" +
                  "libc=ctypes.CDLL(None,use_errno=True);" +
                  "rc=libc.chroot(sys.argv[1].encode());" +
                  "sys.exit(0 if rc==0 else ctypes.get_errno())",
                  path], { encoding: "utf8" });
                if (r.error || r.status === null) return 6n;
                return r.status === 0 ? 0n : errnoCode(r.status);
              } catch (e) {
                return e?.code === "EFAULT_HOST" ? 6n : errCode(e);
              }
            },
            sa_fs_fchown(h, uid, gid, hasUid, hasGid) {
              const f = fsFiles.get(
                Number(BigInt.asIntN(63, BigInt(h))));
              if (!f) return 2n;
              try {
                FS().fchownSync(f.fd,
                  BigInt(hasUid) !== 0n
                    ? Number(BigInt.asIntN(63, BigInt(uid))) : -1,
                  BigInt(hasGid) !== 0n
                    ? Number(BigInt.asIntN(63, BigInt(gid))) : -1);
                return 0n;
              } catch (e) { return errCode(e); }
            },
          };
        })(),
        // unit 86c: sa_fs_lchown + sa_if_nametoindex.
        // lchown shares interp's chown arm (Unix.chown,
        // follows symlinks -- the link itself is never
        // chowned; mirrored, not lchownSync).
        // nametoindex is an interp C stub name (not a
        // dispatch arm; direct SA call is unknown extern
        // in interp): SA-shaped projection
        // (ptr,len) -> ifindex, 0 = no such interface,
        // name truncated at first NUL like the C string
        // the stub receives; host reads
        // /sys/class/net/<name>/ifindex, names with '/'
        // rejected to 0 like libc. len<=0 -> 0; bad ptr
        // throws (bytes_of_ptr crash mirror).
        ...(() => {
          const pathArg = (ptr, len) => {
            const n = Number(BigInt.asIntN(63, BigInt(len)));
            if (ptr === 0n && n > 0) throw { code: "EFAULT_HOST" };
            return n <= 0 ? "" : memStr(ptr, len);
          };
          const errCode = (e) => { noteErrno(e); return ({
            ENOENT: 3n, EACCES: 4n, EPERM: 4n, EINVAL: 1n,
            EFAULT: 1n, EBADF: 2n, ENOMEM: 5n, EEXIST: 6n,
          }[e?.code] ?? 6n); };
          return {
            sa_fs_lchown(ptr, len, uid, gid, hasUid, hasGid) {
              try {
                FS().chownSync(pathArg(ptr, len),
                  BigInt(hasUid) !== 0n
                    ? Number(BigInt.asIntN(63, BigInt(uid))) : -1,
                  BigInt(hasGid) !== 0n
                    ? Number(BigInt.asIntN(63, BigInt(gid))) : -1);
                return 0n;
              } catch (e) {
                return e?.code === "EFAULT_HOST" ? 6n : errCode(e);
              }
            },
            sa_if_nametoindex(ptr, len) {
              const n = Number(BigInt.asIntN(63, BigInt(len)));
              if (n <= 0) return 0n;
              const raw = memBytes(ptr, BigInt(n));
              const nul = raw.indexOf(0);
              const name = (nul < 0 ? raw : raw.subarray(0, nul))
                .toString("utf8");
              if (!name || name.includes("/")) return 0n;
              try {
                const text = FS().readFileSync(
                  `/sys/class/net/${name}/ifindex`, "utf8");
                const idx = parseInt(text, 10);
                return Number.isInteger(idx) && idx > 0
                  ? BigInt(idx) : 0n;
              } catch { return 0n; }
            },
          };
        })(),
        // unit 86d: sa_ifaddrs_json + sa_monotonic_ns.
        // Both interp C stub names (not dispatch arms;
        // direct SA call is unknown extern in interp).
        // ifaddrs projection mirrors the dispatch
        // caller shape (out_handle) -> status: null -> 1,
        // out u64 zeroed, fmt handle stored, failure
        // -> 6; JSON schema matches the C getifaddrs
        // snapshot ({name,family,address,netmask,
        // prefix_len,broadcast,scope_id}, family 2/10)
        // via os.networkInterfaces (entry order and
        // broadcast derivation host-defined, same route
        // as the net host surface). monotonic_ns is
        // CLOCK_MONOTONIC ns (process.hrtime).
        ...(() => {
          const parseIpv4 = (s) => {
            const parts = String(s).split(".");
            if (parts.length !== 4) return null;
            const out = parts.map((p) => Number(p));
            return out.every((v) => Number.isInteger(v) &&
              v >= 0 && v <= 255) ? out : null;
          };
          return {
            sa_ifaddrs_json(outHandle) {
              if (BigInt(outHandle) === 0n) return 1n;
              storeU64(outHandle, 0n);
              try {
                const items = [];
                for (const [name, list] of Object.entries(
                       OS().networkInterfaces())) {
                  for (const a of list ?? []) {
                    const v6 = a.family === "IPv6";
                    let prefix = 0;
                    if (!v6) {
                      const mk = parseIpv4(a.netmask);
                      if (mk) for (const b of mk)
                        prefix += b.toString(2)
                          .split("1").length - 1;
                    } else {
                      // expand :: and count mask bits
                      const halves = String(a.netmask).split("::");
                      const groups = [];
                      const left = halves[0]
                        ? halves[0].split(":") : [];
                      const right = halves.length > 1 && halves[1]
                        ? halves[1].split(":") : [];
                      const fill = 8 - left.length - right.length;
                      for (const g of left) groups.push(g);
                      for (let i = 0; i < fill; i++)
                        groups.push("0");
                      for (const g of right) groups.push(g);
                      for (const g of groups) {
                        let v = parseInt(g, 16) || 0;
                        while (v) { prefix += v & 1; v >>= 1; }
                      }
                    }
                    let broadcast = null;
                    if (!v6 && !a.internal && prefix < 31) {
                      const ip = parseIpv4(a.address);
                      const mk = parseIpv4(a.netmask);
                      if (ip && mk)
                        broadcast = [0, 1, 2, 3]
                          .map((i) => ip[i] | (~mk[i] & 0xff))
                          .join(".");
                    }
                    items.push({ name, family: v6 ? 10 : 2,
                      address: a.address, netmask: a.netmask,
                      prefix_len: prefix, broadcast,
                      scope_id: v6 ? (a.scopeid ?? 0) : 0 });
                  }
                }
                const json = JSON.stringify(items);
                if (json === "") return 6n;
                storeU64(outHandle, fmtHandle(json));
                return 0n;
              } catch { return 6n; }
            },
            sa_monotonic_ns() {
              return process.hrtime.bigint();
            },
          };
        })(),
        // unit 69c: sa_idmap_set family (+ new/free: the
        // whole idmap family was unregistered and set/get
        // are unusable without new). Interp: handle 0 -> 1,
        // absent handle -> 3, values are byte strings
        // copy-in (len <= 0 stores empty), _u64 stores the
        // 8-byte little-endian encoding in the same map.
        // Handles from the shared host counter (interp
        // next_handle likewise shared; values may collide
        // numerically across families, standing disclosure).
        ...(() => {
          const hid = (h) => Number(BigInt.asIntN(63, BigInt(h)));
          return {
            sa_idmap_new(out) {
              const h = allocHandle();
              idmaps.set(h, new Map());
              storeU64(out, BigInt(h));
              return 0n;
            },
            sa_idmap_free(h) {
              const id = hid(h);
              if (id === 0) return 1n;
              return idmaps.delete(id) ? 0n : 3n;
            },
            sa_idmap_set(h, key, ptr, len) {
              const id = hid(h);
              if (id === 0) return 1n;
              const m = idmaps.get(id);
              if (!m) return 3n;
              const n = Number(BigInt.asIntN(63, BigInt(len)));
              m.set(BigInt(key),
                n <= 0 ? Buffer.alloc(0) : Buffer.from(memBytes(ptr, n)));
              return 0n;
            },
            sa_idmap_set_u64(h, key, v) {
              const id = hid(h);
              if (id === 0) return 1n;
              const m = idmaps.get(id);
              if (!m) return 3n;
              const b = Buffer.alloc(8);
              b.writeBigUInt64LE(BigInt.asUintN(64, BigInt(v)));
              m.set(BigInt(key), b);
              return 0n;
            },
          };
        })(),
        // unit 69d: sa_idmap_get family (+ get_u64/has/len/
        // remove/clear, same unregistered family as 69c).
        // Interp: handle 0 -> 1 and absent handle -> 3 with
        // outs untouched; absent key -> 3 (get zeroes
        // out_len, get_u64/has leave out untouched); get
        // stores full length, copies min(cap, vlen) (null
        // buf silently copies nothing), cap < vlen -> 9;
        // get_u64 on a non-8-byte value -> 1.
        ...(() => {
          const hid = (h) => Number(BigInt.asIntN(63, BigInt(h)));
          const lookup = (h) => {
            const id = hid(h);
            if (id === 0) return { rc: 1n };
            const m = idmaps.get(id);
            return m ? { m } : { rc: 3n };
          };
          return {
            sa_idmap_get(h, key, buf, cap, outLen) {
              const { m, rc } = lookup(h);
              if (!m) return rc;
              const v = m.get(BigInt(key));
              if (v === undefined) { storeU64(outLen, 0n); return 3n; }
              storeU64(outLen, BigInt(v.length));
              const c = Number(BigInt.asIntN(63, BigInt(cap)));
              const n = Math.min(c, v.length);
              if (n > 0 && buf !== 0n)
                new Uint8Array(memory.buffer).set(v.subarray(0, n),
                  Number(buf));
              return c < v.length ? 9n : 0n;
            },
            sa_idmap_get_u64(h, key, out) {
              const { m, rc } = lookup(h);
              if (!m) return rc;
              const v = m.get(BigInt(key));
              if (v === undefined) return 3n;
              if (v.length !== 8) return 1n;
              storeU64(out, v.readBigUInt64LE(0));
              return 0n;
            },
            sa_idmap_has(h, key, out) {
              const { m, rc } = lookup(h);
              if (!m) return rc;
              storeU64(out, m.has(BigInt(key)) ? 1n : 0n);
              return 0n;
            },
            sa_idmap_len(h, out) {
              const { m, rc } = lookup(h);
              if (!m) return rc;
              storeU64(out, BigInt(m.size));
              return 0n;
            },
            sa_idmap_remove(h, key) {
              const { m, rc } = lookup(h);
              if (!m) return rc;
              return m.delete(BigInt(key)) ? 0n : 3n;
            },
            sa_idmap_clear(h) {
              const { m, rc } = lookup(h);
              if (!m) return rc;
              m.clear();
              return 0n;
            },
          };
        })(),
        // unit 80a: identity-set new/free. Interp: handle
        // 0 -> 1, absent handle -> 3; handles from the
        // shared host counter (interp next_handle likewise
        // shared; values may collide numerically across
        // families, standing disclosure).
        ...(() => {
          const hid = (h) => Number(BigInt.asIntN(63, BigInt(h)));
          return {
            sa_idset_new(out) {
              const h = allocHandle();
              idsets.set(h, new Set());
              storeU64(out, BigInt(h));
              return 0n;
            },
            sa_idset_free(h) {
              const id = hid(h);
              if (id === 0) return 1n;
              return idsets.delete(id) ? 0n : 3n;
            },
          };
        })(),
        // unit 80b: identity-set add/has. Interp: handle
        // 0 -> 1, absent handle -> 3 (has out untouched);
        // keys are raw u64, re-add is a no-op success.
        ...(() => {
          const hid = (h) => Number(BigInt.asIntN(63, BigInt(h)));
          const lookup = (h) => {
            const id = hid(h);
            if (id === 0) return { rc: 1n };
            const s = idsets.get(id);
            return s ? { s } : { rc: 3n };
          };
          return {
            sa_idset_add(h, key) {
              const { s, rc } = lookup(h);
              if (!s) return rc;
              s.add(BigInt(key));
              return 0n;
            },
            sa_idset_has(h, key, out) {
              const { s, rc } = lookup(h);
              if (!s) return rc;
              storeU64(out, s.has(BigInt(key)) ? 1n : 0n);
              return 0n;
            },
          };
        })(),
        // unit 80c: identity-set remove/clear. Interp:
        // handle 0 -> 1, absent handle -> 3; remove of an
        // absent key -> 3.
        ...(() => {
          const hid = (h) => Number(BigInt.asIntN(63, BigInt(h)));
          const lookup = (h) => {
            const id = hid(h);
            if (id === 0) return { rc: 1n };
            const s = idsets.get(id);
            return s ? { s } : { rc: 3n };
          };
          return {
            sa_idset_remove(h, key) {
              const { s, rc } = lookup(h);
              if (!s) return rc;
              return s.delete(BigInt(key)) ? 0n : 3n;
            },
            sa_idset_clear(h) {
              const { s, rc } = lookup(h);
              if (!s) return rc;
              s.clear();
              return 0n;
            },
          };
        })(),
        // unit 80d: identity-set len. Interp: handle
        // 0 -> 1, absent handle -> 3, out untouched on
        // either error.
        ...(() => {
          const hid = (h) => Number(BigInt.asIntN(63, BigInt(h)));
          return {
            sa_idset_len(h, out) {
              const id = hid(h);
              if (id === 0) return 1n;
              const s = idsets.get(id);
              if (!s) return 3n;
              storeU64(out, BigInt(s.size));
              return 0n;
            },
          };
        })(),
        // unit 64a/85a: pty family. Handles start at 1 and are
        // never reused (interp pty_next); the real pty lives in
        // the bridge worker's python3 helper (unit 85, node has
        // no pty API). sa_pty_winsize mirrors interp dispatch:
        // both outs validated before the handle (null -> 1),
        // outs not zeroed, absent handle -> 2 outs untouched.
        // get/set are interp C
        // stub names (pty_stubs.c), not dispatch arms: a direct
        // call is unknown-extern in interp; the host mirrors the
        // stub fd semantics instead (packed cols|rows<<16, 0, or
        // -errno: EBADF 9 / ENOTTY 25). Node has no ioctl: std
        // tty size comes from process stdio columns/rows, set on
        // a std tty is a no-op success.
        ...(() => {
          const ptys = new Map();  // h -> {wid, pid}
          let ptyNext = 1;
          const hid = (h) => Number(BigInt.asIntN(63, BigInt(h)));
          const ptyRpc = (sub) => {
            try { return procRpc({ op: "pty", sub }); }
            catch { return { status: 6 }; }
          };
          const stdTty = (fd) => {
            const s = fd === 0 ? process.stdin
              : fd === 1 ? process.stdout
              : fd === 2 ? process.stderr : null;
            return s && s.isTTY ? s : null;
          };
          const fdErr = (fd) => {
            if (fd < 0 || fd > 2147483647) return -9n;
            try { FS().fstatSync(fd); } catch { return -9n; }
            return stdTty(fd) ? 0n : -25n;
          };
          return {
            // unit 85a: spawn+pid. interp: out null -> 1 (out
            // not touched), out zeroed, then file/argv null or
            // len <= 0 -> 1; every argv entry validated before
            // opening anything (null ptr / negative len -> 1,
            // unreadable entry table -> 1); cols/rows masked
            // u16; openpty/fork failure -> 6; exec failure is
            // child exit 127 with spawn still 0. pid: out null
            // -> 1, out i32 zeroed, absent -> 2, else child pid
            // (value process-defined, shape-equal).
            sa_pty_spawn(file, fileLen, argv, argvLen, cols, rows, out) {
              if (out === 0n) return 1n;
              storeU64(out, 0n);
              const fl = BigInt.asIntN(63, BigInt(fileLen));
              const al = BigInt.asIntN(63, BigInt(argvLen));
              if (file === 0n || fl <= 0n || argv === 0n || al <= 0n)
                return 1n;
              const entries = [];
              try {
                for (let i = 0n; i < al; i++) {
                  const sp = loadU64(argv + i * 16n);
                  const sl = BigInt.asIntN(63,
                    loadU64(argv + i * 16n + 8n));
                  if (sp === 0n || sl < 0n) return 1n;
                  entries.push([sp, sl]);
                }
              } catch { return 1n; }
              let fileB, argvB;
              try {
                fileB = memBytes(file, fl);
                argvB = entries.map(([sp, sl]) => memBytes(sp, sl));
              } catch { return 6n; }
              const r = ptyRpc({ op: "spawn",
                file: fileB.toString("base64"),
                argv: argvB.map((b) => b.toString("base64")),
                cols: Number(BigInt(cols) & 0xFFFFn),
                rows: Number(BigInt(rows) & 0xFFFFn) });
              if (!r || r.status !== 0) return 6n;
              const h = ptyNext++;
              ptys.set(h, { wid: r.id, pid: r.pid });
              storeU64(out, BigInt(h));
              return 0n;
            },
            sa_pty_pid(h, out) {
              if (out === 0n) return 1n;
              storeU32(out, 0);
              const p = ptys.get(hid(h));
              if (!p) return 2n;
              storeU32(out, p.pid);
              return 0n;
            },
            // unit 85b: read+write. interp: out null -> 1, out
            // u64 zeroed, buf null -> 1, absent -> 2; read
            // cap <= 0 -> 0 (n stays 0), single read capped
            // 65536, EIO/EINTR -> 0 with n=0, other io -> 6;
            // write len < 0 -> 6, len 0 -> 0, loop until all
            // written, partial count stored even on failure
            // -> 6. Blocking like interp; bridge rpc cap
            // 120s where interp blocks forever (disclosed).
            sa_pty_read(h, buf, cap, out) {
              if (out === 0n) return 1n;
              storeU64(out, 0n);
              if (buf === 0n) return 1n;
              const p = ptys.get(hid(h));
              if (!p) return 2n;
              const capI = BigInt.asIntN(63, BigInt(cap));
              if (capI <= 0n) return 0n;
              const r = ptyRpc({ op: "read", id: p.wid,
                                 cap: Number(capI) });
              if (!r || r.status !== 0) return 6n;
              const data = Buffer.from(r.data || "", "base64");
              if (data.length)
                new Uint8Array(memory.buffer).set(data, Number(buf));
              storeU64(out, BigInt(data.length));
              return 0n;
            },
            sa_pty_write(h, buf, len, out) {
              if (out === 0n) return 1n;
              storeU64(out, 0n);
              if (buf === 0n) return 1n;
              const p = ptys.get(hid(h));
              if (!p) return 2n;
              const lenI = BigInt.asIntN(63, BigInt(len));
              if (lenI < 0n) return 6n;
              if (lenI === 0n) return 0n;
              let data;
              try { data = memBytes(buf, lenI); }
              catch { return 6n; }
              const r = ptyRpc({ op: "write", id: p.wid,
                                 data: data.toString("base64") });
              if (!r || r.n === undefined) return 6n;
              storeU64(out, BigInt(r.n));
              return r.status === 0 ? 0n : 6n;
            },
            // unit 85c: poll+resize. interp poll: out null
            // -> 1, out u32 zeroed, absent -> 2, timeout i32
            // sign-extended (negative blocks, bridge rpc cap
            // 120s disclosed), events 1 readable / 2 hup|err,
            // EINTR -> 0 zero events, other io -> 6. resize:
            // absent -> 2, cols/rows u16 masked, ioctl fail
            // -> 6.
            sa_pty_poll(h, timeoutMs, out) {
              if (out === 0n) return 1n;
              storeU32(out, 0);
              const p = ptys.get(hid(h));
              if (!p) return 2n;
              const t = Number(BigInt.asIntN(32, BigInt(timeoutMs)));
              const r = ptyRpc({ op: "poll", id: p.wid,
                                 timeout_ms: t });
              if (!r || r.status !== 0) return 6n;
              storeU32(out, r.events);
              return 0n;
            },
            sa_pty_resize(h, cols, rows) {
              const p = ptys.get(hid(h));
              if (!p) return 2n;
              const r = ptyRpc({ op: "resize", id: p.wid,
                cols: Number(BigInt(cols) & 0xFFFFn),
                rows: Number(BigInt(rows) & 0xFFFFn) });
              return r && r.status === 0 ? 0n : 6n;
            },
            // unit 85d: kill+try_wait. interp kill: absent
            // -> 2, sig u32 masked, kill failure -> 6.
            // try_wait: either out null -> 1, done u32 / code
            // i32 zeroed, absent -> 2, running -> 0 done=0,
            // exited code, signaled 128+sig, stopped raw
            // status, waitpid error (already reaped) -> 6.
            sa_pty_kill(h, sig) {
              const p = ptys.get(hid(h));
              if (!p) return 2n;
              const r = ptyRpc({ op: "kill", id: p.wid,
                sig: Number(BigInt(sig) & 0xFFFFFFFFn) });
              return r && r.status === 0 ? 0n : 6n;
            },
            sa_pty_try_wait(h, doneOut, codeOut) {
              if (doneOut === 0n || codeOut === 0n) return 1n;
              storeU32(doneOut, 0);
              storeU32(codeOut, 0);
              const p = ptys.get(hid(h));
              if (!p) return 2n;
              const r = ptyRpc({ op: "try_wait", id: p.wid });
              if (!r || r.status !== 0) return 6n;
              if (r.done) {
                storeU32(doneOut, 1);
                storeU32(codeOut, r.code);
              }
              return 0n;
            },
            sa_pty_winsize(h, colsOut, rowsOut) {
              if (colsOut === 0n || rowsOut === 0n) return 1n;
              const p = ptys.get(hid(h));
              if (!p) return 2n;
              const r = ptyRpc({ op: "winsize", id: p.wid });
              if (!r || r.status !== 0) return 6n;
              const dv = new DataView(memory.buffer);
              dv.setUint16(Number(colsOut), r.cols & 0xFFFF, true);
              dv.setUint16(Number(rowsOut), r.rows & 0xFFFF, true);
              return 0n;
            },
            sa_pty_winsize_get(fd) {
              const n = Number(BigInt.asIntN(63, fd));
              const e = fdErr(n);
              if (e !== 0n) return e;
              const s = stdTty(n);
              const cols = (s.columns ?? 0) & 0xFFFF;
              const rows = (s.rows ?? 0) & 0xFFFF;
              return BigInt(cols | (rows << 16));
            },
            sa_pty_winsize_set(fd, cols, rows) {
              return fdErr(Number(BigInt.asIntN(63, fd)));
            },
            // unit 72a: sa_pty_ioctl_int / sa_pty_ioctl_ptr_int
            // are interp C stub names (pty_stubs.c ioctl(fd,
            // request, arg / &arg) -> 0 or -errno), not dispatch
            // arms: direct call is unknown-extern in interp (cf.
            // winsize get/set above). Host projection: bad fd
            // -EBADF 9, std tty 0 (no-op success, node has no
            // ioctl), valid non-tty fd -ENOTTY 25 (tty requests
            // on pipes/files; generic requests may differ in
            // interp, disclosed). request/arg ignored.
            sa_pty_ioctl_int(fd, request, arg) {
              return fdErr(Number(BigInt.asIntN(63, fd)));
            },
            sa_pty_ioctl_ptr_int(fd, request, arg) {
              return fdErr(Number(BigInt.asIntN(63, fd)));
            },
            // unit 87b: pts number C stub (TIOCGPTN on a
            // ptmx master -> number, else -errno), not a
            // dispatch arm: direct call unknown-extern in
            // interp. Host projection: bad fd -EBADF 9, any
            // valid fd -ENOTTY 25 (node has no ioctl and a
            // ptmx master fd is not identifiable host-side;
            // bridge pty masters are not exposed as fds).
            sa_pty_pts_number(fd) {
              const e = fdErr(Number(BigInt.asIntN(63, fd)));
              return e === -9n ? -9n : -25n;
            },
            // unit 72d/85a: sa_pty_close. interp dispatch:
            // absent handle -> 2, present -> remove + close
            // master -> 0 (close errors swallowed).
            sa_pty_close(h) {
              const id = hid(h);
              const p = ptys.get(id);
              if (!p) return 2n;
              ptys.delete(id);
              ptyRpc({ op: "close", id: p.wid });
              return 0n;
            },
          };
        })(),
        // unit 72b: sa_term_raw_enter/leave mirror interp
        // dispatch: out null -> 1 (checked first), out zeroed
        // before the handle check; handle 1/2/3 = std in/out/
        // err, other handles resolve via interp net tables
        // (host ext has none: absent -> 2, disclosed; cf.
        // term_epoll in net host). tcgetattr ENOTTY -> 8,
        // EBADF -> 2. On a std tty the session is registered
        // (stdin setRawMode; stdout/stderr raw mode has no
        // node equivalent, no-op), leave restores + drops it,
        // absent session -> 2.
        ...(() => {
          const sessions = new Map();   // BigInt -> fd
          const stdStream = (h) => {
            const n = Number(BigInt.asIntN(63, h));
            return n === 1 ? [0, process.stdin]
              : n === 2 ? [1, process.stdout]
              : n === 3 ? [2, process.stderr] : null;
          };
          return {
            sa_term_raw_enter(h, out) {
              if (out === 0n) return 1n;
              storeU64(out, 0n);
              const s = stdStream(h);
              if (!s) return 2n;
              const [fd, stream] = s;
              try { FS().fstatSync(fd); } catch { return 2n; }
              if (!stream.isTTY) return 8n;
              if (fd === 0 && stream.setRawMode)
                stream.setRawMode(true);
              const sess = allocHandle();
              sessions.set(BigInt(sess), fd);
              storeU64(out, BigInt(sess));
              return 0n;
            },
            sa_term_raw_leave(sess) {
              const key = BigInt.asIntN(63, sess);
              if (!sessions.has(key)) return 2n;
              const fd = sessions.get(key);
              sessions.delete(key);
              if (fd === 0 && process.stdin.isTTY &&
                  process.stdin.setRawMode)
                process.stdin.setRawMode(false);
              return 0n;
            },
            // unit 72c: sa_term_winsize (1-name pick, term
            // family). interp: out null -> 1, out u64 zeroed,
            // absent handle -> 2, tty -> rows u16 at out /
            // cols u16 at out+2 from LINES/COLUMNS env
            // (int_of_string, fallback 24/80), non-tty -> 8.
            // Same std-only resolution disclosure as enter.
            sa_term_winsize(h, out) {
              if (out === 0n) return 1n;
              storeU64(out, 0n);
              const s = stdStream(h);
              if (!s) return 2n;
              if (!s[1].isTTY) return 8n;
              const envInt = (name, dflt) => {
                const v = process.env[name];
                if (v === undefined ||
                    !/^[+-]?(0[xX][0-9a-fA-F_]+|0[oO][0-7_]+|0[bB][01_]+|[0-9][0-9_]*)$/
                      .test(v)) return dflt;
                const n = Number(v.replace(/_/g, ""));
                return Number.isSafeInteger(n) ? n : dflt;
              };
              const dv = new DataView(memory.buffer);
              dv.setUint16(Number(out),
                           envInt("LINES", 24) & 0xFFFF, true);
              dv.setUint16(Number(out) + 2,
                           envInt("COLUMNS", 80) & 0xFFFF, true);
              return 0n;
            },
          };
        })(),
        // unit 67: keyring family. interp dlopens libsecret-1
        // (SA_KEYRING_LIB override) via keyring_stubs.c; the
        // wasm host rides the bridge worker's persistent
        // python3 ctypes helper (tools/wasm_net_bridge.mjs),
        // same schema/attr/status codes (0 ok, 3 not found,
        // 5 nomem, 6 io, 8 unsupported, 1 invalid, 9 trunc).
        // The *_c names are interp C stub names, not dispatch
        // arms (direct call is unknown-extern in interp, cf.
        // unit 64a pty winsize get/set); the host registers
        // SA-shaped projections of the C helpers, skipping
        // the OCaml-side validation layer.
        ...(() => {
          const krLib = () =>
            process.env.SA_KEYRING_LIB || "libsecret-1.so.0";
          const krCall = (sub) => {
            try {
              return procRpc({ op: "keyring",
                               sub: { lib: krLib(), ...sub } });
            } catch { return { available: 0, status: 8 }; }
          };
          const krBytes = (ptr, len) =>
            len <= 0n || ptr === 0n ? Buffer.alloc(0)
              : Buffer.from(memBytes(ptr, len));
          const krAvailable = () => {
            const r = krCall({ op: "available" });
            return r && r.available ? 1n : 0n;
          };
          const krSet = (collection, key, secret) => {
            const r = krCall({ op: "set",
              collection: collection.toString("base64"),
              key: key.toString("base64"),
              secret: secret.toString("base64") });
            return BigInt(r && r.status !== undefined ? r.status : 6);
          };
          const krGet = (key, out, cap, outLen) => {
            const r = krCall({ op: "get",
                               key: key.toString("base64") });
            const status = r && r.status !== undefined ? r.status : 6;
            if (status !== 0) return BigInt(status);
            const secret = Buffer.from(r.secret ?? "", "base64");
            storeU64(outLen, BigInt(secret.length));
            if (BigInt(secret.length) > BigInt.asUintN(64, cap))
              return 9n;
            if (out === 0n) return 1n;
            new Uint8Array(memory.buffer).set(secret, Number(out));
            return 0n;
          };
          const krRemove = (key) => {
            const r = krCall({ op: "remove",
                               key: key.toString("base64") });
            return BigInt(r && r.status !== undefined ? r.status : 6);
          };
          return {
            sa_keyring_available: krAvailable,
            sa_keyring_available_c: krAvailable,
            // interp order: key/secret null or key_len 0 -> 1
            // before the libsecret probe; absent -> 8; null
            // collection with nonzero len -> 5; col_len 0 is
            // "default", negative lens read empty.
            sa_keyring_set(col, colLen, key, keyLen, secret, secretLen) {
              if (key === 0n || secret === 0n || keyLen === 0n)
                return 1n;
              if (krAvailable() === 0n) return 8n;
              if (colLen !== 0n && col === 0n) return 5n;
              const collection = colLen === 0n
                ? Buffer.from("default", "utf8")
                : krBytes(col, colLen);
              return krSet(collection, krBytes(key, keyLen),
                           krBytes(secret, secretLen));
            },
            sa_keyring_set_c(col, colLen, key, keyLen, secret, secretLen) {
              return krSet(krBytes(col, colLen), krBytes(key, keyLen),
                           krBytes(secret, secretLen));
            },
            // interp order: out_len null -> 1, out_len zeroed
            // (bad ptr crashes), key null/len 0 -> 1, lookup
            // status passthrough (3 absent, 6 io, 8 missing
            // library), out_len stored before cap -> 9 (cap
            // unsigned), out null -> 1 after cap.
            sa_keyring_get(key, keyLen, out, cap, outLen) {
              if (outLen === 0n) return 1n;
              storeU64(outLen, 0n);
              if (key === 0n || keyLen === 0n) return 1n;
              return krGet(krBytes(key, keyLen), out, cap, outLen);
            },
            sa_keyring_get_c(key, keyLen, out, cap, outLen) {
              if (outLen === 0n) return 1n;
              storeU64(outLen, 0n);
              return krGet(krBytes(key, keyLen), out, cap, outLen);
            },
            // interp: key null/len 0 -> 1 before the probe;
            // clear status passthrough (0 removed, 3 absent,
            // 6 io, 8 missing library).
            sa_keyring_remove(key, keyLen) {
              if (key === 0n || keyLen === 0n) return 1n;
              return krRemove(krBytes(key, keyLen));
            },
            sa_keyring_remove_c(key, keyLen) {
              return krRemove(krBytes(key, keyLen));
            },
          };
        })(),
        sa_std_fs_exists(ptr, len) {
          try { FS().accessSync(pathOf(ptr, len)); return 0n; }
          catch { return 3n; }
        },
        sa_std_fs_try_exists(ptr, len, out) {
          try {
            FS().accessSync(pathOf(ptr, len));
            storeU64(out, 1n);
          } catch { storeU64(out, 0n); }
          return 0n;
        },
        sa_std_fs_len(ptr, len, out) {
          try {
            storeU64(out, BigInt(FS().statSync(pathOf(ptr, len)).size));
            return 0n;
          } catch (e) { return errCode(e); }
        },
        sa_std_fs_read_file(ptr, len, maxb, out) {
          return this._stdReadFile(ptr, len, maxb, out, "raw");
        },
        sa_std_fs_read_to_string(ptr, len, maxb, out) {
          return this._stdReadFile(ptr, len, maxb, out, "utf8");
        },
        sa_std_fs_read_file_base64(ptr, len, maxb, out) {
          return this._stdReadFile(ptr, len, maxb, out, "b64");
        },
        _stdReadFile(ptr, len, maxb, out, kind) {
          storeU64(out, 0n);
          try {
            const data = FS().readFileSync(pathOf(ptr, len));
            if (data.length > Number(maxb)) return 6n;
            if (kind === "utf8") {
              const text = data.toString("utf8");
              if (!Buffer.from(text, "utf8").equals(data)) return 1n;
              storeU64(out, fmtHandle(text));
            } else if (kind === "b64") {
              storeU64(out, fmtHandle(data.toString("base64")));
            } else {
              const h = allocHandle();
              handles.set(h, data);
              storeU64(out, BigInt(h));
            }
            return 0n;
          } catch (e) { return errCode(e); }
        },
        sa_std_fs_read_dir_json(ptr, len, maxe, out) {
          storeU64(out, 0n);
          try {
            const path = pathOf(ptr, len);
            const names = FS().readdirSync(path).slice(0, Number(maxe));
            const items = names.map((n) => {
              let isd = false, isf = false;
              try {
                const st = FS().lstatSync(path + "/" + n);
                isd = st.isDirectory(); isf = st.isFile();
              } catch {}
              return { name: n, isDirectory: isd, isFile: isf };
            });
            storeU64(out, fmtHandle(JSON.stringify({ entries: items })));
            return 0n;
          } catch (e) { return errCode(e); }
        },
        sa_std_fs_read_dir_entries(ptr, len, maxe, out) {
          storeU64(out, 0n);
          try {
            const path = pathOf(ptr, len);
            const names = FS().readdirSync(path).slice(0, Number(maxe));
            const list = names.map((n) => {
              try {
                const st = FS().lstatSync(path + "/" + n);
                const kind = st.isFile() ? 1 : st.isDirectory() ? 2
                  : st.isSymbolicLink() ? 3 : 255;
                return { name: n, kind, ino: st.ino };
              } catch { return { name: n, kind: 255, ino: 0 }; }
            });
            const h = allocHandle();
            entries.set(h, list);
            storeU64(out, BigInt(h));
            return 0n;
          } catch (e) { return errCode(e); }
        },
        sa_std_fs_dir_entries_get(eh, idx, out) {
          const list = entries.get(Number(eh));
          if (!list) return 2n;
          const i = Number(idx);
          if (i < 0 || i >= list.length) return 3n;
          const h = allocHandle();
          entries.set(h, [list[i]]);
          storeU64(out, BigInt(h));
          return 0n;
        },
        sa_std_fs_metadata_json(ptr, len, out) {
          storeU64(out, 0n);
          try {
            storeU64(out, fmtHandle(metaJson(pathOf(ptr, len))));
            return 0n;
          } catch (e) { return errCode(e); }
        },
        sa_std_fs_metadata(ptr, len, out) {
          storeU64(out, 0n);
          try {
            const path = pathOf(ptr, len);
            const h = allocHandle();
            metas.set(h, FS().lstatSync(path));
            storeU64(out, BigInt(h));
            return 0n;
          } catch (e) { return errCode(e); }
        },
        sa_std_fs_metadata_free(h) { metas.delete(Number(h)); return 0n; },
        // unit 40: sa_fs_metadata family (fallible [status,payload];
        // accessors on the same metas table, bad handle -> 0;
        // mode = perm bits, rdev = 0, mirroring interp fs_meta).
        sa_fs_metadata(ptr, len) {
          try {
            const h = allocHandle();
            metas.set(h, FS().lstatSync(pathOf(ptr, len)));
            return [0n, BigInt(h)];
          } catch (e) { return [errCode(e), 0n]; }
        },
        sa_fs_metadata_json(ptr, len) {
          try { return [0n, fmtHandle(metaJson(pathOf(ptr, len)))]; }
          catch (e) { return [errCode(e), 0n]; }
        },
        sa_fs_metadata_free(h) { metas.delete(Number(h)); return 0n; },
        ...(() => {
          const acc = (f) => (h) => {
            const st = metas.get(Number(h));
            return st ? BigInt(f(st)) : 0n;
          };
          const ms = (t) => Math.trunc(t);
          const sec = (t) => Math.floor(t / 1000);
          const nsec = (t) => Math.trunc((t / 1000 - sec(t)) * 1e9);
          return {
            sa_fs_metadata_is_file: acc((s) => s.isFile() ? 1 : 0),
            sa_fs_metadata_is_directory: acc((s) => s.isDirectory() ? 1 : 0),
            sa_fs_metadata_is_symlink: acc((s) => s.isSymbolicLink() ? 1 : 0),
            sa_fs_metadata_is_block_device: acc((s) => s.isBlockDevice() ? 1 : 0),
            sa_fs_metadata_is_char_device: acc((s) => s.isCharacterDevice() ? 1 : 0),
            sa_fs_metadata_is_fifo: acc((s) => s.isFIFO() ? 1 : 0),
            sa_fs_metadata_is_socket: acc((s) => s.isSocket() ? 1 : 0),
            sa_fs_metadata_len: acc((s) => s.size),
            sa_fs_metadata_st_size: acc((s) => s.size),
            sa_fs_metadata_mode: acc((s) => s.mode & 0o7777),
            sa_fs_metadata_st_mode: acc((s) => s.mode & 0o7777),
            sa_fs_metadata_uid: acc((s) => s.uid),
            sa_fs_metadata_st_uid: acc((s) => s.uid),
            sa_fs_metadata_gid: acc((s) => s.gid),
            sa_fs_metadata_st_gid: acc((s) => s.gid),
            sa_fs_metadata_ino: acc((s) => s.ino),
            sa_fs_metadata_st_ino: acc((s) => s.ino),
            sa_fs_metadata_dev: acc((s) => s.dev),
            sa_fs_metadata_st_dev: acc((s) => s.dev),
            sa_fs_metadata_nlink: acc((s) => s.nlink),
            sa_fs_metadata_st_nlink: acc((s) => s.nlink),
            sa_fs_metadata_rdev: acc(() => 0),
            sa_fs_metadata_st_rdev: acc(() => 0),
            sa_fs_metadata_blksize: acc((s) => s.blksize ?? 4096),
            sa_fs_metadata_st_blksize: acc((s) => s.blksize ?? 4096),
            sa_fs_metadata_blocks: acc((s) => s.blocks ?? 0),
            sa_fs_metadata_st_blocks: acc((s) => s.blocks ?? 0),
            sa_fs_metadata_modified_ms: acc((s) => ms(s.mtimeMs)),
            sa_fs_metadata_created_ms: acc((s) => ms(s.ctimeMs)),
            sa_fs_metadata_accessed_ms: acc((s) => ms(s.atimeMs)),
            sa_fs_metadata_changed_ms: acc((s) => ms(s.ctimeMs)),
            sa_fs_metadata_st_atime: acc((s) => sec(s.atimeMs)),
            sa_fs_metadata_st_atime_nsec: acc((s) => nsec(s.atimeMs)),
            sa_fs_metadata_st_mtime: acc((s) => sec(s.mtimeMs)),
            sa_fs_metadata_st_mtime_nsec: acc((s) => nsec(s.mtimeMs)),
            sa_fs_metadata_st_ctime: acc((s) => sec(s.ctimeMs)),
            sa_fs_metadata_st_ctime_nsec: acc((s) => nsec(s.ctimeMs)),
          };
        })(),
        // unit 40: sa_fs_dir family + fallible read_dir variants,
        // sharing the entries table with sa_std_fs_read_dir_entries.
        sa_fs_read_dir_json(ptr, len, maxe) {
          try {
            const path = pathOf(ptr, len);
            const names = FS().readdirSync(path).slice(0, Number(maxe));
            const items = names.map((n) => {
              let isd = false, isf = false;
              try {
                const st = FS().lstatSync(path + "/" + n);
                isd = st.isDirectory(); isf = st.isFile();
              } catch {}
              return { name: n, isDirectory: isd, isFile: isf };
            });
            return [0n, fmtHandle(JSON.stringify({ entries: items }))];
          } catch (e) { return [errCode(e), 0n]; }
        },
        sa_fs_read_dir_entries(ptr, len, maxe) {
          try {
            const path = pathOf(ptr, len);
            const names = FS().readdirSync(path).slice(0, Number(maxe));
            const list = names.map((n) => {
              try {
                const st = FS().lstatSync(path + "/" + n);
                const kind = st.isFile() ? 1 : st.isDirectory() ? 2
                  : st.isSymbolicLink() ? 3 : 255;
                return { name: n, kind, ino: st.ino };
              } catch { return { name: n, kind: 255, ino: 0 }; }
            });
            const h = allocHandle();
            entries.set(h, list);
            return [0n, BigInt(h)];
          } catch (e) { return [errCode(e), 0n]; }
        },
        sa_fs_dir_buffer_data(h) {
          const v = handles.get(Number(h));
          return v === undefined ? 0n
            : hostAlloc(Buffer.isBuffer(v) ? v : Buffer.from(v, "utf8"));
        },
        sa_fs_dir_buffer_len(h) {
          const v = handles.get(Number(h));
          return BigInt(v === undefined ? 0
            : Buffer.isBuffer(v) ? v.length : Buffer.byteLength(v));
        },
        sa_fs_dir_buffer_free(h) { handles.delete(Number(h)); return 0n; },
        sa_fs_dir_entries_len(h) {
          const list = entries.get(Number(h));
          return BigInt(list ? list.length : 0);
        },
        sa_fs_dir_entries_entry(eh, idx, outPtr, outLen, outKind) {
          const list = entries.get(Number(eh));
          if (!list) return 2n;
          const i = Number(idx);
          if (i < 0 || i >= list.length) return 3n;
          const e = list[i];
          storeU64(outPtr, hostAlloc(Buffer.from(e.name, "utf8")));
          storeU64(outLen, BigInt(Buffer.byteLength(e.name)));
          storeU32(outKind, e.kind);
          return 0n;
        },
        sa_fs_dir_entries_free(h) { entries.delete(Number(h)); return 0n; },
        sa_fs_dir_entries_bulk(h, out, cap) {
          const list = entries.get(Number(h));
          if (!list || cap <= 0n || out === 0n) return 0n;
          const n = Math.min(Number(cap), list.length);
          for (let i = 0; i < n; i++) {
            const e = list[i];
            const nameBytes = Buffer.from(e.name, "utf8");
            const strRec = hostMalloc(16);
            storeU64(strRec, hostAlloc(nameBytes));
            storeU64(strRec + 8n, BigInt(nameBytes.length));
            const rec = hostMalloc(24);
            storeU64(rec, strRec);
            storeU64(rec + 8n, e.kind === 2 ? 1n : 0n);
            storeU64(rec + 16n, BigInt(e.kind));
            storeU64(out + BigInt(i * 8), rec);
          }
          return BigInt(n);
        },
        sa_fs_dir_entry_name_ptr(h) {
          const list = entries.get(Number(h));
          return list && list.length
            ? hostAlloc(Buffer.from(list[0].name, "utf8")) : 0n;
        },
        sa_fs_dir_entry_file_name_ptr(h) {
          return this.sa_fs_dir_entry_name_ptr(h);
        },
        sa_fs_dir_entry_name_len(h) {
          const list = entries.get(Number(h));
          return BigInt(list && list.length
            ? Buffer.byteLength(list[0].name) : 0);
        },
        sa_fs_dir_entry_file_name_len(h) {
          return this.sa_fs_dir_entry_name_len(h);
        },
        sa_fs_dir_entry_kind(h) {
          const list = entries.get(Number(h));
          return BigInt(list && list.length ? list[0].kind : 0);
        },
        sa_fs_dir_entry_ino(h) {
          const list = entries.get(Number(h));
          return BigInt(list && list.length ? list[0].ino : 0);
        },
        sa_fs_dir_entry_free(h) { entries.delete(Number(h)); return 0n; },
        sa_std_fs_canonicalize(ptr, len, out) {
          storeU64(out, 0n);
          const path = pathOf(ptr, len);
          const roots = (process.env.SA_FS_ROOT ?? "")
            .split(":").filter((r) => r !== "");
          try {
            if (roots.length === 0) {
              let canon;
              try { canon = FS().realpathSync(path); }
              catch { canon = path; }
              storeU64(out, fmtHandle(canon));
              return 0n;
            }
            const canon = FS().realpathSync(path);
            const ok = roots.some((r) => {
              try {
                const rr = FS().realpathSync(r);
                return canon === rr || canon.startsWith(rr + "/");
              } catch { return false; }
            });
            if (!ok) return 4n;
            storeU64(out, fmtHandle(canon));
            return 0n;
          } catch (e) { return errCode(e); }
        },
        sa_std_fs_read_link(ptr, len, out) {
          storeU64(out, 0n);
          try {
            storeU64(out, fmtHandle(FS().readlinkSync(pathOf(ptr, len))));
            return 0n;
          } catch (e) { return errCode(e); }
        },
      };
  }
function extChunk2(H, S) {
  const { memBytes, memU8, memStr, hostAlloc, storeU64, storeU32, loadU64, loadU32, writeOut, callEntry, sleepMs, fmtHandle, hostMalloc, handles, allocHandle, env, Z, OS, FS, fsFiles, getMemory, procRpc, finishStd, noteErrno } = H;
  const { memory } = S;

      const errCode = (e) => { noteErrno(e); return ({ ENOENT: 3n, EACCES: 4n, EPERM: 4n,
        EINVAL: 1n, EFAULT: 1n, EBADF: 2n, ENOMEM: 5n }[e?.code] ?? 6n); };
      const procs = new Map();   // handle -> {wid,pid,pgid,pidfd,status}
      const pidfds = new Map();  // pidfd handle -> proc handle
      const rpc = (req) => {
        const r = procRpc(req);
        if (r.error) { const e = new Error(r.message || r.error);
                       e.code = r.error; throw e; }
        return r;
      };
      const parseArgv = (ptr, len) => {
        const argv = [];
        for (let i = 0; i < Number(len); i++) {
          const sp = loadU64(BigInt(ptr) + BigInt(i * 16));
          const sl = loadU64(BigInt(ptr) + BigInt(i * 16 + 8));
          argv.push(memStr(sp, sl));
        }
        return argv;
      };
      const spawnCommon = (o) => {
        const r = rpc({ op: "proc_spawn", argv: o.argv, cwd: o.cwd ?? null,
          arg0: o.arg0 ?? null, pgid: o.pgid ?? null,
          setsid: !!o.setsid, uid: o.uid ?? null, gid: o.gid ?? null,
          groups: o.groups ?? null, chroot: o.chroot ?? null,
          mode: o.mode, env: process.env });
        const h = allocHandle();
        const st = { wid: r.id, pid: r.pid, pgid: r.pgid,
                     pidfd: -1, status: null, mode: o.mode };
        procs.set(h, st);
        if (o.createPidfd) {
          const pf = allocHandle();
          pidfds.set(pf, h);
          st.pidfd = pf;
        }
        return [h, st];
      };
      const waitRaw = (st) => {
        if (st.status !== null) return st.status;
        const r = rpc({ op: "proc_wait", id: st.wid });
        if (r.timeout) { const e = new Error("wait cap");
                         e.code = "EIO"; throw e; }
        st.status = r.raw;
        return r.raw;
      };
      const exitCodeOfRaw = (raw) => {
        const lo = raw & 0x7F;
        if (lo === 0) return (raw >> 8) & 0xFF;
        if (lo === 0x7F) return (raw & 0xFF) === 0x7F ? 130 : 127;
        return 128 + lo;
      };
      const getProc = (h) => procs.get(Number(h)) ?? null;
      const spawnOut = (argvPtr, argvLen, cwd, mode, out) => {
        storeU64(out, 0n);
        try {
          const argv = parseArgv(argvPtr, argvLen);
          if (!argv.length) return 1n;
          const [h, st] = spawnCommon({ argv, cwd, mode });
          storeU64(out, BigInt(h));
          return [0n, st];
        } catch (e) { return errCode(e); }
      };
      // run variants: mode 1 pipes + blocking wait before return
      const runOut = (argvPtr, argvLen, cwd, out) => {
        storeU64(out, 0n);
        try {
          const argv = parseArgv(argvPtr, argvLen);
          if (!argv.length) return 1n;
          const [h, st] = spawnCommon({ argv, cwd, mode: 1 });
          waitRaw(st);
          storeU64(out, BigInt(h));
          return 0n;
        } catch (e) { return errCode(e); }
      };
      const waitCommon = (h, rawMode, out) => {
        const st = getProc(h);
        if (!st) return 2n;
        try {
          const raw = waitRaw(st);
          storeU32(out, rawMode ? raw : exitCodeOfRaw(raw));
          return 0n;
        } catch (e) { return errCode(e); }
      };
      const tryWaitCommon = (h, rawMode, ready, out) => {
        const st = getProc(h);
        if (!st) return 2n;
        try {
          let raw = st.status;
          if (raw === null) {
            const r = rpc({ op: "proc_try", id: st.wid });
            if (r.ready) { raw = r.raw; st.status = raw; }
          }
          storeU32(ready, raw !== null ? 1 : 0);
          if (raw !== null)
            storeU32(out, rawMode ? raw : exitCodeOfRaw(raw));
          return 0n;
        } catch (e) { return errCode(e); }
      };
      const signalCommon = (h, sig, group) => {
        const st = getProc(h);
        if (!st) return 2n;
        if (group && st.pgid < 0) return 2n;
        try {
          rpc({ op: "proc_signal", id: st.wid, sig: Number(sig),
                group: !!group });
          return 0n;
        } catch (e) { return errCode(e); }
      };
      const killCommon = (h, group) => {
        const st = getProc(h);
        if (!st) return 2n;
        if (group && st.pgid < 0) return 2n;
        try {
          try {
            rpc({ op: "proc_signal", id: st.wid, sig: 9, group: !!group });
          } catch (e) { if (e.code !== "ESRCH") throw e; }
          try { waitRaw(st); } catch {}
          return 0n;
        } catch (e) { return errCode(e); }
      };
      const readPipe = (h, which, buf, cap, outN) => {
        const st = getProc(h);
        if (!st) return 2n;
        if (st.mode === 0) return 2n;
        try {
          const r = rpc({ op: "proc_read", id: st.wid, which,
                          max: Number(cap) });
          const data = Buffer.from(r.data, "base64");
          if (data.length)
            new Uint8Array(memory.buffer).set(data, Number(buf));
          storeU64(outN, BigInt(data.length));
          return 0n;
        } catch { return 6n; }
      };
      const parseGroups = (ptr, count) => {
        const gs = [];
        for (let i = 0; i < Number(count); i++)
          gs.push(loadU32(BigInt(ptr) + BigInt(i * 4)));
        return gs;
      };
      const fileHandle = (st, which) => {
        const fh = allocHandle();
        fsFiles.set(fh, { proc: { wid: st.wid, which }, path: "" });
        return fh;
      };
      const streamOut = (argvPtr, argvLen, cwd, mode, outs) => {
        for (const o of outs) storeU64(o, 0n);
        try {
          const argv = parseArgv(argvPtr, argvLen);
          if (!argv.length) return 1n;
          const [h, st] = spawnCommon({ argv, cwd, mode });
          storeU64(outs[0], BigInt(h));
          if (mode === 2) {
            storeU64(outs[1], BigInt(fileHandle(st, "in")));
            storeU64(outs[2], BigInt(fileHandle(st, "out")));
            storeU64(outs[3], BigInt(fileHandle(st, "err")));
          } else {
            storeU64(outs[1], BigInt(fileHandle(st, "out")));
            storeU64(outs[2], BigInt(fileHandle(st, "err")));
          }
          return 0n;
        } catch (e) { return errCode(e); }
      };
      const readAllPipe = (st, which) => {
        const chunks = [];
        for (;;) {
          const r = rpc({ op: "proc_read", id: st.wid, which,
                          max: 65536 });
          const data = Buffer.from(r.data, "base64");
          if (data.length) chunks.push(data);
          if (!data.length) break;
        }
        return Buffer.concat(chunks);
      };
      const execCapture = (argvPtr, argvLen, cwd, codeOut, outO, outE) => {
        storeU32(codeOut, 0);
        storeU64(outO, 0n);
        storeU64(outE, 0n);
        try {
          const argv = parseArgv(argvPtr, argvLen);
          if (!argv.length) return 1n;
          const [h, st] = spawnCommon({ argv, cwd, mode: 1 });
          const outS = readAllPipe(st, 0);
          const errS = readAllPipe(st, 1);
          const raw = waitRaw(st);
          storeU32(codeOut, raw);
          const oh = allocHandle(); handles.set(oh, outS);
          const eh = allocHandle(); handles.set(eh, errS);
          storeU64(outO, BigInt(oh));
          storeU64(outE, BigInt(eh));
          procs.delete(h);
          try { rpc({ op: "proc_close", id: st.wid }); } catch {}
          return 0n;
        } catch (e) { return errCode(e); }
      };
      const pidfdOut = (h, out, into) => {
        storeU64(out, 0n);
        const st = getProc(h);
        if (!st) return 2n;
        let pf = st.pidfd;
        if (pf < 0) {
          pf = allocHandle();
          pidfds.set(pf, Number(h));
          st.pidfd = pf;
        }
        if (into) st.pidfd = -1;
        storeU64(out, BigInt(pf));
        return 0n;
      };
      const commandExt = (kind, variant, a) => {
        const mode = kind === "spawn" ? 0 : 1;
        const extra = variant === "base" ? 0
          : variant === "pidfd" ? 1
          : variant === "uid_gid" ? 4 : 3;
        const outI = 11 + extra;
        const outs = kind === "spawn_stream"
          ? [a[outI], a[outI + 1], a[outI + 2]] : [a[outI]];
        for (const o of outs) storeU64(o, 0n);
        try {
          const argv = parseArgv(a[0], a[1]);
          if (!argv.length) return 1n;
          const o = { argv, mode,
            cwd: a[4] !== 0n ? memStr(a[2], a[3]) : null,
            arg0: a[7] !== 0n ? memStr(a[5], a[6]) : null,
            pgid: a[9] !== 0n ? Number(a[8]) : null,
            setsid: a[10] !== 0n };
          if (variant === "pidfd") o.createPidfd = a[11] !== 0n;
          if (variant === "uid_gid") {
            o.uid = a[12] !== 0n ? Number(a[11]) : null;
            o.gid = a[14] !== 0n ? Number(a[13]) : null;
          }
          if (variant === "groups")
            o.groups = a[13] !== 0n ? parseGroups(a[11], a[12]) : null;
          if (variant === "chroot")
            o.chroot = a[13] !== 0n ? memStr(a[11], a[12]) : null;
          const [h, st] = spawnCommon(o);
          if (kind === "run") waitRaw(st);
          storeU64(outs[0], BigInt(h));
          if (kind === "spawn_stream") {
            storeU64(outs[1], BigInt(fileHandle(st, "out")));
            storeU64(outs[2], BigInt(fileHandle(st, "err")));
          }
          return 0n;
        } catch (e) { return errCode(e); }
      };
      return {
        sa_std_process_run(argv, alen, out) {
          return runOut(argv, alen, null, out);
        },
        sa_std_process_spawn(argv, alen, out) {
          const r = spawnOut(argv, alen, null, 0, out);
          return Array.isArray(r) ? r[0] : r;
        },
        sa_std_process_run_cwd(argv, alen, cwd, clen, out) {
          return runOut(argv, alen, memStr(cwd, clen), out);
        },
        sa_std_process_spawn_cwd(argv, alen, cwd, clen, out) {
          const r = spawnOut(argv, alen, memStr(cwd, clen), 0, out);
          return Array.isArray(r) ? r[0] : r;
        },
        sa_std_process_child_id(h, out) {
          storeU32(out, 0);
          const st = getProc(h);
          if (!st) return 2n;
          storeU32(out, st.pid);
          return 0n;
        },
        sa_std_process_wait(h, out) { return waitCommon(h, false, out); },
        sa_std_process_wait_raw(h, out) { return waitCommon(h, true, out); },
        sa_std_process_try_wait(h, ready, out) {
          return tryWaitCommon(h, false, ready, out);
        },
        sa_std_process_try_wait_raw(h, ready, out) {
          return tryWaitCommon(h, true, ready, out);
        },
        sa_std_process_kill(h) { return killCommon(h, false); },
        sa_std_process_send_signal(h, sig) {
          return signalCommon(h, sig, false);
        },
        sa_std_process_send_process_group_signal(h, sig) {
          return signalCommon(h, sig, true);
        },
        sa_std_process_kill_process_group(h) {
          return killCommon(h, true);
        },
        sa_std_process_exit_status_code(raw) {
          return BigInt(exitCodeOfRaw(Number(raw)));
        },
        sa_std_process_exit_status_signal(raw) {
          const lo = Number(raw) & 0x7F;
          return BigInt(lo !== 0 && lo !== 0x7F ? lo : -1);
        },
        sa_std_process_exit_status_core_dumped(raw) {
          const r = Number(raw), lo = r & 0x7F;
          return BigInt(lo !== 0 && lo !== 0x7F && (r & 0x80) ? 1 : 0);
        },
        sa_std_process_exit_status_stopped_signal(raw) {
          const r = Number(raw);
          return BigInt((r & 0xFF) === 0x7F ? (r >> 8) & 0xFF : -1);
        },
        sa_std_process_exit_status_continued(raw) {
          return BigInt(Number(raw) === 0xFFFF ? 1 : 0);
        },
        sa_std_process_read_stdout(h, buf, cap, outN) {
          return readPipe(h, 0, buf, cap, outN);
        },
        sa_std_process_read_stderr(h, buf, cap, outN) {
          return readPipe(h, 1, buf, cap, outN);
        },
        sa_std_process_close(h) {
          const hn = Number(h);
          if (pidfds.has(hn)) { pidfds.delete(hn); return 0n; }
          const st = getProc(h);
          if (!st) return 2n;
          if (st.pidfd >= 0) pidfds.delete(st.pidfd);
          procs.delete(hn);
          try { rpc({ op: "proc_close", id: st.wid }); } catch {}
          return 0n;
        },
        sa_std_process_abort() { throw { __wasm_exit: 134 }; },
        sa_std_process_id: () => BigInt(process.pid),
        sa_std_process_parent_id: () => BigInt(process.ppid),
        sa_std_process_user_id: () => BigInt(process.getuid()),
        sa_std_process_group_id: () => BigInt(process.getgid()),
        sa_std_process_spawn_stream(argv, alen, outP, outO, outE) {
          return streamOut(argv, alen, null, 1, [outP, outO, outE]);
        },
        sa_std_process_spawn_stream_cwd(argv, alen, cwd, clen,
                                        outP, outO, outE) {
          return streamOut(argv, alen, memStr(cwd, clen), 1,
                           [outP, outO, outE]);
        },
        sa_std_process_spawn_bidi(argv, alen, outP, outI, outO, outE) {
          return streamOut(argv, alen, null, 2, [outP, outI, outO, outE]);
        },
        sa_std_process_spawn_bidi_cwd(argv, alen, cwd, clen,
                                      outP, outI, outO, outE) {
          return streamOut(argv, alen, memStr(cwd, clen), 2,
                           [outP, outI, outO, outE]);
        },
        sa_std_process_exec_capture(argv, alen, codeOut, outO, outE) {
          return execCapture(argv, alen, null, codeOut, outO, outE);
        },
        sa_std_process_exec_capture_cwd(argv, alen, cwd, clen,
                                        codeOut, outO, outE) {
          return execCapture(argv, alen, memStr(cwd, clen),
                             codeOut, outO, outE);
        },
        sa_std_process_exec_command_ext(argv, alen, cwdP, cwdL, cwdHas,
            arg0P, arg0L, arg0Has, pgid, pgidHas, setsid, uid, uidHas,
            gid, gidHas, groupsP, groupsN, groupsHas, chrootP,
            chrootL, chrootHas) {
          try {
            const av = parseArgv(argv, alen);
            if (!av.length) return 1n;
            const [h, st] = spawnCommon({
              argv: av, mode: 0,
              cwd: cwdHas !== 0n ? memStr(cwdP, cwdL) : null,
              arg0: arg0Has !== 0n ? memStr(arg0P, arg0L) : null,
              pgid: pgidHas !== 0n ? Number(pgid) : null,
              setsid: setsid !== 0n,
              uid: uidHas !== 0n ? Number(uid) : null,
              gid: gidHas !== 0n ? Number(gid) : null,
              groups: groupsHas !== 0n ? parseGroups(groupsP, groupsN)
                                       : null,
              chroot: chrootHas !== 0n ? memStr(chrootP, chrootL) : null,
            });
            const raw = waitRaw(st);
            procs.delete(h);
            try { rpc({ op: "proc_close", id: st.wid }); } catch {}
            return BigInt(exitCodeOfRaw(raw));
          } catch (e) { return errCode(e); }
        },
        sa_std_process_pidfd(h, out) { return pidfdOut(h, out, false); },
        sa_std_process_into_pidfd(h, out) {
          return pidfdOut(h, out, true);
        },
        sa_std_pidfd_kill(pf) {
          const h = pidfds.get(Number(pf));
          return h === undefined ? 2n : killCommon(BigInt(h), false);
        },
        sa_std_pidfd_send_signal(pf, sig) {
          const h = pidfds.get(Number(pf));
          return h === undefined ? 2n
            : signalCommon(BigInt(h), sig, false);
        },
        sa_std_pidfd_wait(pf, out) {
          const h = pidfds.get(Number(pf));
          return h === undefined ? 2n : waitCommon(BigInt(h), false, out);
        },
        sa_std_pidfd_wait_raw(pf, out) {
          const h = pidfds.get(Number(pf));
          return h === undefined ? 2n : waitCommon(BigInt(h), true, out);
        },
        sa_std_pidfd_try_wait(pf, ready, out) {
          const h = pidfds.get(Number(pf));
          return h === undefined ? 2n
            : tryWaitCommon(BigInt(h), false, ready, out);
        },
        sa_std_pidfd_try_wait_raw(pf, ready, out) {
          const h = pidfds.get(Number(pf));
          return h === undefined ? 2n
            : tryWaitCommon(BigInt(h), true, ready, out);
        },
        sa_std_process_run_command_ext(...a) { return commandExt("run", "base", a); },
        sa_std_process_run_command_ext_pidfd(...a) { return commandExt("run", "pidfd", a); },
        sa_std_process_run_command_ext_uid_gid(...a) { return commandExt("run", "uid_gid", a); },
        sa_std_process_run_command_ext_groups(...a) { return commandExt("run", "groups", a); },
        sa_std_process_run_command_ext_chroot(...a) { return commandExt("run", "chroot", a); },
        sa_std_process_spawn_command_ext(...a) { return commandExt("spawn", "base", a); },
        sa_std_process_spawn_command_ext_pidfd(...a) { return commandExt("spawn", "pidfd", a); },
        sa_std_process_spawn_command_ext_uid_gid(...a) { return commandExt("spawn", "uid_gid", a); },
        sa_std_process_spawn_command_ext_groups(...a) { return commandExt("spawn", "groups", a); },
        sa_std_process_spawn_command_ext_chroot(...a) { return commandExt("spawn", "chroot", a); },
        sa_std_process_spawn_stream_command_ext(...a) { return commandExt("spawn_stream", "base", a); },
        sa_std_process_spawn_stream_command_ext_pidfd(...a) { return commandExt("spawn_stream", "pidfd", a); },
        sa_std_process_spawn_stream_command_ext_uid_gid(...a) { return commandExt("spawn_stream", "uid_gid", a); },
        sa_std_process_spawn_stream_command_ext_groups(...a) { return commandExt("spawn_stream", "groups", a); },
        sa_std_process_spawn_stream_command_ext_chroot(...a) { return commandExt("spawn_stream", "chroot", a); },
      };
  }
function extChunk3(H, S) {
  const { memBytes, memU8, memStr, hostAlloc, storeU64, storeU32, loadU64, loadU32, writeOut, callEntry, sleepMs, fmtHandle, hostMalloc, handles, allocHandle, env, Z, OS, FS, fsFiles, getMemory, procRpc, finishStd, noteErrno } = H;
  const { memory } = S;

      const writers = new Map();  // handle -> writer state
      const buffers = new Map();  // handle -> Buffer
      const nodes = new Map();    // handle -> jval (unit 44b)
      // interp json_parse_document, byte-exact: depth cap 128,
      // dup keys replace in place, i64 overflow falls to f64,
      // float overflow fails, lone surrogates fail, raw >=128
      // bytes pass through. jval kinds mirror interp jk.
      const parseJson = (data) => {
        const n = data.length;
        let i = 0, failed = false;
        const peek = () => (i < n ? data[i] : -1);
        const skipWs = () => {
          while (i < n && (data[i] === 32 || data[i] === 9 ||
                 data[i] === 10 || data[i] === 13)) i++;
        };
        const parseString = () => {
          if (peek() !== 34) return null;
          i++;
          const out = [];
          const hexval = (ch) => ch >= 48 && ch <= 57 ? ch - 48
            : ch >= 97 && ch <= 102 ? ch - 87
            : ch >= 65 && ch <= 70 ? ch - 55 : -1;
          const readHex4 = () => {
            if (i + 4 > n) return -1;
            let v = 0;
            for (let k = 0; k < 4; k++) {
              const h = hexval(data[i + k]);
              if (h < 0) return -1;
              v = v * 16 + h;
            }
            i += 4;
            return v;
          };
          const addUtf8 = (cp) => {
            if (cp < 128) out.push(cp);
            else if (cp < 2048) out.push(192 | (cp >> 6), 128 | (cp & 63));
            else if (cp < 65536) out.push(224 | (cp >> 12),
              128 | ((cp >> 6) & 63), 128 | (cp & 63));
            else out.push(240 | (cp >> 18), 128 | ((cp >> 12) & 63),
              128 | ((cp >> 6) & 63), 128 | (cp & 63));
          };
          while (!failed) {
            if (i >= n) { failed = true; break; }
            const c = data[i];
            if (c === 34) { i++; break; }
            if (c === 92) {
              i++;
              if (i >= n) { failed = true; break; }
              const e = data[i++];
              if (e === 34) out.push(34);
              else if (e === 92) out.push(92);
              else if (e === 47) out.push(47);
              else if (e === 98) out.push(8);
              else if (e === 102) out.push(12);
              else if (e === 110) out.push(10);
              else if (e === 114) out.push(13);
              else if (e === 116) out.push(9);
              else if (e === 117) {
                const cp = readHex4();
                if (cp < 0) failed = true;
                else if (cp >= 55296 && cp <= 56319) {
                  if (i + 1 < n && data[i] === 92 && data[i + 1] === 117) {
                    i += 2;
                    const lo = readHex4();
                    if (lo >= 56320 && lo <= 57343)
                      addUtf8(65536 + ((cp - 55296) << 10) + (lo - 56320));
                    else failed = true;
                  } else failed = true;
                } else if (cp >= 56320 && cp <= 57343) failed = true;
                else addUtf8(cp);
              } else failed = true;
            } else if (c < 32) failed = true;
            else { out.push(c); i++; }
          }
          return failed ? null : Buffer.from(out);
        };
        const finishNumber = (start, isFloat) => {
          const txt = data.toString("latin1", start, i);
          if (!isFloat) {
            try {
              const iv = BigInt(txt);
              if (iv >= -(2n ** 63n) && iv < 2n ** 63n)
                return { k: 2, i: iv };
            } catch { /* fall through to f64 */ }
          }
          const f = Number(txt);
          if (!Number.isFinite(f)) return null;
          return { k: 3, f };
        };
        const parseNumber = () => {
          const start = i;
          if (peek() === 45) i++;
          if (i >= n || data[i] < 48 || data[i] > 57) return null;
          if (data[i] === 48) i++;
          else while (i < n && data[i] >= 48 && data[i] <= 57) i++;
          let isFloat = false;
          if (i < n && data[i] === 46) {
            isFloat = true;
            i++;
            if (i >= n || data[i] < 48 || data[i] > 57) return null;
            while (i < n && data[i] >= 48 && data[i] <= 57) i++;
          }
          if (i < n && (data[i] === 101 || data[i] === 69)) {
            isFloat = true;
            i++;
            if (i < n && (data[i] === 43 || data[i] === 45)) i++;
            if (i >= n || data[i] < 48 || data[i] > 57) return null;
            while (i < n && data[i] >= 48 && data[i] <= 57) i++;
          }
          return finishNumber(start, isFloat);
        };
        const parseValue = (depth) => {
          if (depth > 128) return null;
          skipWs();
          if (i >= n) return null;
          const c = data[i];
          if (c === 123) {
            i++;
            const v = { k: 7, o: [] };
            skipWs();
            if (i < n && data[i] === 125) { i++; return v; }
            for (;;) {
              skipWs();
              const key = parseString();
              if (key === null) return null;
              skipWs();
              if (i >= n || data[i] !== 58) return null;
              i++;
              const el = parseValue(depth + 1);
              if (el === null) return null;
              const at = v.o.findIndex(([k]) => k.equals(key));
              if (at >= 0) v.o[at][1] = el;
              else v.o.push([key, el]);
              skipWs();
              if (i < n && data[i] === 44) { i++; continue; }
              if (i < n && data[i] === 125) { i++; return v; }
              return null;
            }
          }
          if (c === 91) {
            i++;
            const v = { k: 6, a: [] };
            skipWs();
            if (i < n && data[i] === 93) { i++; return v; }
            for (;;) {
              const el = parseValue(depth + 1);
              if (el === null) return null;
              v.a.push(el);
              skipWs();
              if (i < n && data[i] === 44) { i++; continue; }
              if (i < n && data[i] === 93) { i++; return v; }
              return null;
            }
          }
          if (c === 34) {
            const txt = parseString();
            return txt === null ? null : { k: 5, s: txt };
          }
          const lit = (word, v) => {
            if (data.toString("latin1", i, i + word.length) === word) {
              i += word.length;
              return v;
            }
            return null;
          };
          if (c === 116) return lit("true", { k: 1, b: true });
          if (c === 102) return lit("false", { k: 1, b: false });
          if (c === 110) return lit("null", { k: 0 });
          if (c === 45 || (c >= 48 && c <= 57)) return parseNumber();
          return null;
        };
        const v = parseValue(0);
        if (v === null) return null;
        skipWs();
        return i === n ? v : null;
      };
      const bytesOf = (ptr, len) => {
        const n = Number(len);
        if (n <= 0) return Buffer.alloc(0);
        return memBytes(ptr, n); // throws out of bounds -> 1
      };
      const INDENT = ["", " ", "  ", "   ", "    ", "        ", "\t"];
      const escapeJson = (data, escUnicode) => {
        const out = [Buffer.from('"')];
        const hexd = "0123456789abcdef";
        const addU = (cp) => out.push(Buffer.from(
          "\\u" + hexd[(cp >> 12) & 15] + hexd[(cp >> 8) & 15] +
          hexd[(cp >> 4) & 15] + hexd[cp & 15]));
        let i = 0;
        const n = data.length;
        while (i < n) {
          const c = data[i];
          if (c === 34) { out.push(Buffer.from('\\"')); i++; }
          else if (c === 92) { out.push(Buffer.from("\\\\")); i++; }
          else if (c === 10) { out.push(Buffer.from("\\n")); i++; }
          else if (c === 13) { out.push(Buffer.from("\\r")); i++; }
          else if (c === 9) { out.push(Buffer.from("\\t")); i++; }
          else if (c === 8) { out.push(Buffer.from("\\b")); i++; }
          else if (c === 12) { out.push(Buffer.from("\\f")); i++; }
          else if (c < 32) { addU(c); i++; }
          else if (escUnicode && c >= 128) {
            const cont = (k) => (data[k] & 192) === 128;
            if (c >= 240 && i + 3 < n) {
              if (!(cont(i + 1) && cont(i + 2) && cont(i + 3))) return null;
              const cp = ((c & 7) << 18) | ((data[i + 1] & 63) << 12) |
                ((data[i + 2] & 63) << 6) | (data[i + 3] & 63);
              if (cp > 65535) {
                const v = cp - 65536;
                addU(55296 | (v >> 10));
                addU(56320 | (v & 1023));
              } else addU(cp);
              i += 4;
            } else if (c >= 224 && i + 2 < n) {
              if (!(cont(i + 1) && cont(i + 2))) return null;
              addU(((c & 15) << 12) | ((data[i + 1] & 63) << 6) |
                (data[i + 2] & 63));
              i += 3;
            } else if (c >= 192 && i + 1 < n) {
              if (!cont(i + 1)) return null;
              addU(((c & 31) << 6) | (data[i + 1] & 63));
              i += 2;
            } else return null;
          } else { out.push(data.subarray(i, i + 1)); i++; }
        }
        out.push(Buffer.from('"'));
        return Buffer.concat(out);
      };
      // interp json_f64_text: shortest round-trip digits (search
      // 1..17 significant digits like OCaml %.*e), always plain
      // notation, no trailing .0; non-finite -> null.
      const f64Text = (v) => {
        if (!Number.isFinite(v)) return null;
        const neg = Object.is(v, -0) || v < 0;
        const av = Math.abs(v);
        let etxt = null;
        for (let ndig = 1; ndig <= 17; ndig++) {
          const txt = av.toExponential(ndig - 1);
          if (Number(txt) === av) { etxt = txt; break; }
        }
        if (etxt === null) etxt = av.toExponential(16);
        const [mant, expS] = etxt.split("e");
        const exp10 = parseInt(expS, 10);
        let digits = mant.replace(".", "");
        while (digits.length > 1 && digits.endsWith("0"))
          digits = digits.slice(0, -1);
        const n = digits.length;
        let body;
        if (exp10 >= n - 1) body = digits + "0".repeat(exp10 - (n - 1));
        else if (exp10 >= 0)
          body = digits.slice(0, exp10 + 1) + "." + digits.slice(exp10 + 1);
        else body = "0." + "0".repeat(-exp10 - 1) + digits;
        return (neg ? "-" : "") + body;
      };
      const f64WriterText = (w, v) => {
        const t = f64Text(v);
        if (t !== null) return Buffer.from(t);
        if (!w.nonportable) return null;
        return escapeJson(Buffer.from(
          Number.isNaN(v) ? "nan" : v > 0 ? "inf" : "-inf"), false);
      };
      const stringText = (w, data) => {
        if (w.strArr)
          return Buffer.from("[" + [...data].join(",") + "]");
        return escapeJson(data, w.escUnicode);
      };
      // interp json_stringify_pretty_to (node strings/keys use
      // escape, never str_arr); null on any failure.
      const prettyNode = (w, v, depth) => {
        const out = [];
        const go = (v, depth) => {
          switch (v.k) {
            case 0: out.push(Buffer.from("null")); return true;
            case 1: out.push(Buffer.from(v.b ? "true" : "false"));
              return true;
            case 2: out.push(Buffer.from(v.i.toString())); return true;
            case 3: {
              const t = f64WriterText(w, v.f);
              if (t === null) return false;
              out.push(t);
              return true;
            }
            case 4: out.push(v.s); return true;
            case 5: {
              const t = escapeJson(v.s, w.escUnicode);
              if (t === null) return false;
              out.push(t);
              return true;
            }
            case 6: {
              out.push(Buffer.from("["));
              let first = true;
              for (const el of v.a) {
                if (w.ws !== 0) {
                  if (!first) out.push(Buffer.from(","));
                  out.push(Buffer.from(
                    "\n" + INDENT[w.ws].repeat(depth + 1)));
                } else if (!first) out.push(Buffer.from(","));
                first = false;
                if (!go(el, depth + 1)) return false;
              }
              if (w.ws !== 0 && !first)
                out.push(Buffer.from("\n" + INDENT[w.ws].repeat(depth)));
              out.push(Buffer.from("]"));
              return true;
            }
            case 7: {
              out.push(Buffer.from("{"));
              let first = true;
              for (const [key, el] of v.o) {
                if (w.ws !== 0) {
                  if (!first) out.push(Buffer.from(","));
                  out.push(Buffer.from(
                    "\n" + INDENT[w.ws].repeat(depth + 1)));
                } else if (!first) out.push(Buffer.from(","));
                first = false;
                const qt = escapeJson(key, w.escUnicode);
                if (qt === null) return false;
                out.push(qt, Buffer.from(w.ws !== 0 ? ": " : ":"));
                if (!go(el, depth + 1)) return false;
              }
              if (w.ws !== 0 && !first)
                out.push(Buffer.from("\n" + INDENT[w.ws].repeat(depth)));
              out.push(Buffer.from("}"));
              return true;
            }
            default: return false;
          }
        };
        return go(v, depth) ? Buffer.concat(out) : null;
      };
      const nodeText = (w, nh) => {
        const v = nodes.get(Number(nh));
        return v === undefined ? null
          : prettyNode(w, v, w.stack.length);
      };
      const append = (w, t) => w.chunks.push(
        Buffer.isBuffer(t) ? t : Buffer.from(t));
      const sep = (w) => {
        if (w.stack.length === 0) return true;
        const top = w.stack[w.stack.length - 1];
        if (top === 7 && w.pending) { w.pending = false; return false; }
        if (w.counts[w.counts.length - 1] > 0) append(w, ",");
        if (w.ws !== 0)
          append(w, "\n" + INDENT[w.ws].repeat(w.stack.length));
        return true;
      };
      const afterValue = (w, consumed) => {
        w.started = true;
        if (w.stack.length === 0) w.complete = true;
        else if (consumed) w.counts[w.counts.length - 1]++;
      };
      const writeScalar = (w, text) => {
        const consumed = sep(w);
        append(w, text);
        afterValue(w, consumed);
      };
      const objectField = (w, key) => {
        if (w.stack[w.stack.length - 1] !== 7) return false;
        if (w.counts[w.counts.length - 1] > 0) append(w, ",");
        if (w.ws !== 0)
          append(w, "\n" + INDENT[w.ws].repeat(w.stack.length));
        const qt = stringText(w, key);
        if (qt === null) return false;
        append(w, qt);
        append(w, w.ws !== 0 ? ": " : ":");
        w.pending = true;
        w.counts[w.counts.length - 1]++;
        return true;
      };
      const writerOf = (h) => {
        const w = writers.get(Number(h));
        return w && w.result === 0 ? w : null;
      };
      const finishInternal = (w) => {
        if (w.result !== 0) return w.result;
        if (!w.started || !w.complete || w.stack.length !== 0) return 0;
        const h = allocHandle();
        buffers.set(h, Buffer.concat(w.chunks));
        w.result = h;
        return h;
      };
      const begin = (kind) => (h) => {
        const w = writerOf(h);
        if (!w) return 2n;
        if (w.complete && w.stack.length === 0) return 1n;
        const hasParent = w.stack.length !== 0;
        const consumed = sep(w);
        append(w, kind === 7 ? "{" : "[");
        w.stack.push(kind);
        w.counts.push(0);
        w.started = true;
        w.complete = false;
        if (hasParent && consumed)
          w.counts[w.counts.length - 2]++;
        return 0n;
      };
      const end = (want) => (h) => {
        const w = writerOf(h);
        if (!w) return 2n;
        if (w.stack[w.stack.length - 1] !== want) return 1n;
        const count = w.counts[w.counts.length - 1];
        w.stack.pop();
        w.counts.pop();
        if (w.ws !== 0 && count > 0)
          append(w, "\n" + INDENT[w.ws].repeat(w.stack.length));
        append(w, want === 7 ? "}" : "]");
        if (w.stack.length === 0) w.complete = true;
        return 0n;
      };
      const writeVal = (make) => (h, a, b) => {
        const w = writerOf(h);
        if (!w) return 2n;
        if (w.complete && w.stack.length === 0) return 1n;
        let text;
        try { text = make(w, a, b); } catch { text = null; }
        if (text === null) return 1n;
        writeScalar(w, text);
        return 0n;
      };
      const fieldVal = (make) => (h, kptr, klen, a, b) => {
        const w = writerOf(h);
        if (!w) return 2n;
        if (w.complete && w.stack.length === 0) return 1n;
        try {
          const key = bytesOf(kptr, klen);
          const text = make(w, a, b);
          if (text === null) return 1n;
          if (!objectField(w, key)) return 1n;
          append(w, text);
          w.pending = false;
          w.started = true;
          if (w.stack.length === 0) w.complete = true;
          return 0n;
        } catch { return 1n; }
      };
      // ---- unit 49: sa_json_object family (13 names) on the
      // unit-44 node registry. Codes: 0 ok, 1 invalid/type,
      // 2 bad handle or non-object, 3 absent/out of range.
      // Validation order mirrors interp.ml per name (empty key
      // is 1 for get/get_string/set/remove and crashes the
      // typed getters; a negative key_len reads as empty key).
      const nodeOf = (h) => nodes.get(Number(h));
      const childOf = (root, key) => {
        const e = root.o.find(([k]) => k.equals(key));
        return e === undefined ? undefined : e[1];
      };
      const storeU8 = (ptr, v) =>
        new DataView(memory.buffer).setUint8(Number(ptr), v);
      const storeF64 = (ptr, v) =>
        new DataView(memory.buffer).setFloat64(Number(ptr), v, true);
      // typed getter shared shape: out cleared at its own width
      // (bool u8, i64 u64, f64 f64) before the handle check;
      // absent key is 3 on an object root, non-object root is
      // 2, wrong kind is 1. Empty/unreadable key on an object
      // root crashes interp (its try re-raises Not_found past
      // the match), so the host throws likewise instead of
      // inventing a code; verified by a dual crash probe.
      // unit 55a: shared typed conversions (object getters and
      // sa_json_as_* use the same interp conv), node clone
      // (set_node / array_push_node), compact stringify.
      const convBool = (c, out) => {
        if (c.k !== 1) return false;
        storeU8(out, c.b ? 1 : 0);
        return true;
      };
      const convI64 = (c, out) => {
        let iv;
        if (c.k === 2) iv = c.i;
        else if (c.k === 3) {
          if (!Number.isFinite(c.f) || Math.round(c.f) !== c.f)
            return false;
          // interp bound is jf > 9223372036854775807.0, whose
          // literal rounds to 2^63, so 2^63 itself passes and
          // Int64.of_float wraps it to the i64 minimum
          if (c.f > 9223372036854775807 || c.f < -(2 ** 63))
            return false;
          iv = c.f === 2 ** 63 ? -(2n ** 63n) : BigInt(c.f);
        } else if (c.k === 4) {
          try { iv = BigInt(c.s.toString("latin1")); }
          catch { return false; }
          if (iv < -(2n ** 63n) || iv >= 2n ** 63n) return false;
        } else return false;
        storeU64(out, iv);
        return true;
      };
      const convF64 = (c, out) => {
        let f;
        if (c.k === 2) f = Number(c.i);
        else if (c.k === 3) {
          if (!Number.isFinite(c.f)) return false;
          f = c.f;
        } else if (c.k === 4) {
          f = Number(c.s.toString("latin1"));
          if (!Number.isFinite(f)) return false;
        } else return false;
        storeF64(out, f);
        return true;
      };
      const cloneNode = (v) => ({
        ...v,
        s: v.s === undefined ? undefined : Buffer.from(v.s),
        a: v.a === undefined ? undefined : v.a.map(cloneNode),
        o: v.o === undefined ? undefined
          : v.o.map(([k, el]) => [Buffer.from(k), cloneNode(el)]),
      });
      const objGetTyped = (clear, conv) => (nh, kptr, klen, out) => {
        if (out === 0n) return 1n;
        clear(out);
        const root = nodeOf(nh);
        if (root === undefined) return 2n;
        let child;
        if (root.k === 7) {
          if (klen === 0n)
            throw new Error("sa_json_object_get_*: Not_found (interp crash mirror)");
          try {
            child = childOf(root, bytesOf(kptr, klen));
          } catch {
            throw new Error("sa_json_object_get_*: Not_found (interp crash mirror)");
          }
        }
        if (child === undefined) return root.k === 7 ? 3n : 2n;
        return conv(child, out) ? 0n : 1n;
      };
      return {
        sa_json_writer_new(ws, _emitNull, strArr, esc, nonport, out) {
          if (out === 0n) return 1n;
          storeU64(out, 0n);
          const wsn = Number(ws);
          if (wsn < 0 || wsn > 6) return 1n;
          const h = allocHandle();
          writers.set(h, {
            chunks: [], ws: wsn, escUnicode: esc !== 0n,
            nonportable: nonport !== 0n, strArr: strArr !== 0n,
            stack: [], counts: [], started: false, complete: false,
            pending: false, result: 0,
          });
          storeU64(out, BigInt(h));
          return 0n;
        },
        sa_json_writer_begin_object: begin(7),
        sa_json_writer_begin_array: begin(6),
        sa_json_writer_end_object: end(7),
        sa_json_writer_end_array: end(6),
        sa_json_writer_write_bool: writeVal((_w, v) =>
          Buffer.from(v !== 0n ? "true" : "false")),
        sa_json_writer_write_i64: writeVal((_w, v) =>
          Buffer.from(v.toString())),
        sa_json_writer_write_f64: writeVal((w, v) => f64WriterText(w, v)),
        sa_json_writer_write_string: writeVal((w, ptr, len) =>
          stringText(w, bytesOf(ptr, len))),
        sa_json_writer_write_null: writeVal(() => Buffer.from("null")),
        sa_json_writer_write_node: writeVal((w, nh) => nodeText(w, nh)),
        sa_json_writer_object_field(h, kptr, klen) {
          const w = writerOf(h);
          if (!w) return 2n;
          if (w.complete && w.stack.length === 0) return 1n;
          try {
            return objectField(w, bytesOf(kptr, klen)) ? 0n : 1n;
          } catch { return 1n; }
        },
        sa_json_writer_field_string: fieldVal((w, ptr, len) =>
          stringText(w, bytesOf(ptr, len))),
        sa_json_writer_field_bool: fieldVal((_w, v) =>
          Buffer.from(v !== 0n ? "true" : "false")),
        sa_json_writer_field_i64: fieldVal((_w, v) =>
          Buffer.from(v.toString())),
        sa_json_writer_field_f64: fieldVal((w, v) => f64WriterText(w, v)),
        sa_json_writer_field_null: fieldVal(() => Buffer.from("null")),
        sa_json_writer_field_node: fieldVal((w, nh) => nodeText(w, nh)),
        sa_json_writer_finish(h, out) {
          if (out === 0n) return 1n;
          storeU64(out, 0n);
          const w = writers.get(Number(h));
          if (!w) return 2n;
          const bh = finishInternal(w);
          if (bh === 0) return 1n;
          storeU64(out, BigInt(bh));
          return 0n;
        },
        sa_json_writer_finish_buffer(h) {
          const w = writers.get(Number(h));
          return w ? BigInt(finishInternal(w)) : 0n;
        },
        sa_json_writer_free(h) {
          return writers.delete(Number(h)) ? 0n : 2n;
        },
        sa_json_parse(ptr, len) {
          try {
            const v = parseJson(bytesOf(ptr, len));
            if (v === null) return 0n;
            const h = allocHandle();
            nodes.set(h, v);
            return BigInt(h);
          } catch { return 0n; }
        },
        sa_json_free(h) {
          return nodes.delete(Number(h)) ? 0n : 2n;
        },
        // unit 49a: object read surface (6 names)
        sa_json_object_get(nh, kptr, klen, out) {
          if (out === 0n) return 1n;
          storeU64(out, 0n);
          const root = nodeOf(nh);
          if (root === undefined || root.k !== 7) return 2n;
          try {
            if (klen === 0n) return 1n;
            const child = childOf(root, bytesOf(kptr, klen));
            if (child === undefined) return 3n;
            // alias: the new handle shares the child jval, so
            // mutation through it is visible from the parent
            const h = allocHandle();
            nodes.set(h, child);
            storeU64(out, BigInt(h));
            return 0n;
          } catch { return 1n; }
        },
        sa_json_object_key_at(nh, idx, outPtr, outLen) {
          if (outPtr === 0n || outLen === 0n) return 1n;
          storeU64(outPtr, 0n);
          storeU64(outLen, 0n);
          const root = nodeOf(nh);
          if (root === undefined || root.k !== 7) return 2n;
          if (idx < 0n || idx >= BigInt(root.o.length)) return 3n;
          const key = root.o[Number(idx)][0];
          storeU64(outPtr, hostAlloc(key));
          storeU64(outLen, BigInt(key.length));
          return 0n;
        },
        sa_json_object_get_string(nh, kptr, klen, outPtr, outLen) {
          if (outPtr === 0n || outLen === 0n) return 1n;
          storeU64(outPtr, 0n);
          storeU64(outLen, 0n);
          try {
            if (klen === 0n) return 1n;
            const key = bytesOf(kptr, klen);
            const root = nodeOf(nh);
            if (root === undefined || root.k !== 7) return 2n;
            const child = childOf(root, key);
            if (child === undefined) return 3n;
            if (child.k !== 5 && child.k !== 4) return 1n;
            storeU64(outPtr, hostAlloc(child.s));
            storeU64(outLen, BigInt(child.s.length));
            return 0n;
          } catch { return 1n; }
        },
        sa_json_object_get_bool: objGetTyped(
          (out) => storeU8(out, 0), convBool),
        sa_json_object_get_i64: objGetTyped(
          (out) => storeU64(out, 0n), convI64),
        sa_json_object_get_f64: objGetTyped(
          (out) => storeF64(out, 0), convF64),
        // unit 49b: object write surface (7 names). Empty key
        // is 1 before the handle check; set replaces in place
        // (order kept) or appends; set_node deep-clones.
        ...(() => {
          const setObj = (make) => (nh, kptr, klen, a, b) => {
            try {
              if (klen === 0n) return 1n;
              const key = bytesOf(kptr, klen);
              const root = nodeOf(nh);
              if (root === undefined || root.k !== 7) return 2n;
              const child = make(a, b);
              if (child === null) return 2n;  // set_node bad child
              const at = root.o.findIndex(([k]) => k.equals(key));
              if (at >= 0) root.o[at][1] = child;
              else root.o.push([key, child]);
              return 0n;
            } catch { return 1n; }
          };
          return {
            sa_json_object_set_string: setObj((ptr, len) =>
              ({ k: 5, s: bytesOf(ptr, len) })),
            sa_json_object_set_i64: setObj((v) => ({ k: 2, i: v })),
            sa_json_object_set_f64: setObj((v) => ({ k: 3, f: v })),
            sa_json_object_set_bool: setObj((v) =>
              ({ k: 1, b: v !== 0n })),
            sa_json_object_set_null: setObj(() => ({ k: 0 })),
            sa_json_object_set_node: setObj((ch) => {
              const cv = nodeOf(ch);
              return cv === undefined ? null : cloneNode(cv);
            }),
            sa_json_object_remove(nh, kptr, klen) {
              try {
                if (klen === 0n) return 1n;
                const key = bytesOf(kptr, klen);
                const root = nodeOf(nh);
                if (root === undefined || root.k !== 7) return 2n;
                const before = root.o.length;
                root.o = root.o.filter(([k]) => !k.equals(key));
                return root.o.length < before ? 0n : 3n;
              } catch { return 1n; }
            },
          };
        })(),
        // unit 55a: node surface (15 names). kind bad handle
        // is 4294967295; array_get aliases the child jval like
        // object_get; as_* share the object-getter conv and
        // clear widths; array_push_node deep-clones, bad child
        // is 2, unreadable string bytes 1; string_ptr/len only
        // kinds 5/4 (4 is never created by interp); value_count
        // scalar is 1; stringify is compact prettyNode into a
        // buffer handle, non-finite f64 is 1.
        sa_json_kind(nh) {
          const v = nodeOf(nh);
          return v === undefined ? 4294967295n : BigInt(v.k);
        },
        sa_json_array_get(nh, idx, out) {
          if (out === 0n) return 1n;
          storeU64(out, 0n);
          const root = nodeOf(nh);
          if (root === undefined || root.k !== 6) return 2n;
          if (idx < 0n || idx >= BigInt(root.a.length)) return 3n;
          const h = allocHandle();
          nodes.set(h, root.a[Number(idx)]);
          storeU64(out, BigInt(h));
          return 0n;
        },
        ...(() => {
          const asTyped = (clear, conv) => (nh, out) => {
            if (out === 0n) return 1n;
            clear(out);
            const root = nodeOf(nh);
            if (root === undefined) return 2n;
            return conv(root, out) ? 0n : 1n;
          };
          const push = (make) => (nh, a, b) => {
            try {
              const root = nodeOf(nh);
              if (root === undefined || root.k !== 6) return 2n;
              const child = make(a, b);
              if (child === null) return 2n;  // push_node bad child
              root.a.push(child);
              return 0n;
            } catch { return 1n; }
          };
          return {
            sa_json_as_bool: asTyped((out) => storeU8(out, 0), convBool),
            sa_json_as_i64: asTyped((out) => storeU64(out, 0n), convI64),
            sa_json_as_f64: asTyped((out) => storeF64(out, 0), convF64),
            sa_json_array_push_string: push((ptr, len) => {
              if (len > 0n && ptr === 0n) throw new Error("null data");
              return { k: 5, s: bytesOf(ptr, len) };
            }),
            sa_json_array_push_i64: push((v) => ({ k: 2, i: v })),
            sa_json_array_push_f64: push((v) => ({ k: 3, f: v })),
            sa_json_array_push_bool: push((v) =>
              ({ k: 1, b: v !== 0n })),
            sa_json_array_push_null: push(() => ({ k: 0 })),
            sa_json_array_push_node: push((ch) => {
              const cv = nodeOf(ch);
              return cv === undefined ? null : cloneNode(cv);
            }),
          };
        })(),
        sa_json_string_ptr(nh) {
          const v = nodeOf(nh);
          return v !== undefined && (v.k === 5 || v.k === 4)
            ? hostAlloc(v.s) : 0n;
        },
        sa_json_string_len(nh) {
          const v = nodeOf(nh);
          return v !== undefined && (v.k === 5 || v.k === 4)
            ? BigInt(v.s.length) : 0n;
        },
        sa_json_value_count(nh, out) {
          if (out === 0n) return 1n;
          storeU64(out, 0n);
          const v = nodeOf(nh);
          if (v === undefined) return 2n;
          if (v.k === 6) storeU64(out, BigInt(v.a.length));
          else if (v.k === 7) storeU64(out, BigInt(v.o.length));
          else return 1n;
          return 0n;
        },
        sa_json_stringify(nh, out) {
          if (out === 0n) return 1n;
          storeU64(out, 0n);
          const v = nodeOf(nh);
          if (v === undefined) return 2n;
          const text = prettyNode(
            { ws: 0, escUnicode: false, nonportable: false }, v, 0);
          if (text === null) return 1n;
          const h = allocHandle();
          buffers.set(h, text);
          storeU64(out, BigInt(h));
          return 0n;
        },
        // unit 55b: scanner + stream (10 names) on one token
        // scanner mirroring interp json_scan_token: separators
        // are ws , : (skipped anywhere); kinds {0 }1 [2 ]3
        // true4 false5 null6 number7 string9 eof15; slice is
        // decoded string / raw number text, else none. Status
        // partial vs invalid mirrors interp exactly, incl.
        // quirks: literal shorter than the word is partial
        // even on mismatch, high surrogate at end of input is
        // invalid (not partial), truncated \u hex is partial,
        // number ending exactly at input end is partial when
        // not ended. Partial/invalid leave pos and slice
        // untouched (scanner_next still clears the token out).
        ...(() => {
          const scanners = new Map();  // handle -> state
          const streams = new Map();   // handle -> state
          const PARTIAL = Symbol("partial");
          const INVALID = Symbol("invalid");
          const scanString = (text, start) => {
            const n = text.length;
            let i = start + 1;
            const out = [];
            const hexval = (ch) => ch >= 48 && ch <= 57 ? ch - 48
              : ch >= 97 && ch <= 102 ? ch - 87
              : ch >= 65 && ch <= 70 ? ch - 55 : -1;
            const readHex4 = () => {
              if (i + 4 > n) throw PARTIAL;
              let v = 0;
              for (let k = 0; k < 4; k++) {
                const h = hexval(text[i + k]);
                if (h < 0) throw INVALID;
                v = v * 16 + h;
              }
              i += 4;
              return v;
            };
            const addUtf8 = (cp) => {
              if (cp < 128) out.push(cp);
              else if (cp < 2048) out.push(192 | (cp >> 6), 128 | (cp & 63));
              else if (cp < 65536) out.push(224 | (cp >> 12),
                128 | ((cp >> 6) & 63), 128 | (cp & 63));
              else out.push(240 | (cp >> 18), 128 | ((cp >> 12) & 63),
                128 | ((cp >> 6) & 63), 128 | (cp & 63));
            };
            for (;;) {
              if (i >= n) throw PARTIAL;
              const c = text[i];
              if (c === 34) { i++; return [Buffer.from(out), i]; }
              if (c === 92) {
                i++;
                if (i >= n) throw PARTIAL;
                const e = text[i++];
                if (e === 34) out.push(34);
                else if (e === 92) out.push(92);
                else if (e === 47) out.push(47);
                else if (e === 98) out.push(8);
                else if (e === 102) out.push(12);
                else if (e === 110) out.push(10);
                else if (e === 114) out.push(13);
                else if (e === 116) out.push(9);
                else if (e === 117) {
                  const cp = readHex4();
                  if (cp >= 55296 && cp <= 56319) {
                    if (i + 1 < n && text[i] === 92 && text[i + 1] === 117) {
                      i += 2;
                      const lo = readHex4();
                      if (lo >= 56320 && lo <= 57343)
                        addUtf8(65536 + ((cp - 55296) << 10) + (lo - 56320));
                      else throw INVALID;
                    } else throw INVALID;
                  } else if (cp >= 56320 && cp <= 57343) throw INVALID;
                  else addUtf8(cp);
                } else throw INVALID;
              } else if (c < 32) throw INVALID;
              else { out.push(c); i++; }
            }
          };
          const scanNumber = (text, start) => {
            const n = text.length;
            let i = start;
            const digit = () => i < n && text[i] >= 48 && text[i] <= 57;
            if (i < n && text[i] === 45) i++;
            if (!digit()) throw i >= n ? PARTIAL : INVALID;
            if (text[i] === 48) i++;
            else while (digit()) i++;
            if (i < n && text[i] === 46) {
              i++;
              if (!digit()) throw i >= n ? PARTIAL : INVALID;
              while (digit()) i++;
            }
            if (i < n && (text[i] === 101 || text[i] === 69)) {
              i++;
              if (i < n && (text[i] === 43 || text[i] === 45)) i++;
              if (!digit()) throw i >= n ? PARTIAL : INVALID;
              while (digit()) i++;
            }
            return i;
          };
          // returns [kind, slice|null, newpos, status]
          // status 0 ok, 1 partial, 2 invalid
          const scanToken = (text, start, ended) => {
            const n = text.length;
            let i = start;
            const isSep = (c) => c === 32 || c === 9 || c === 10 ||
              c === 13 || c === 44 || c === 58;
            while (i < n && isSep(text[i])) i++;
            if (i >= n)
              return ended ? [15n, null, n, 0] : [100n, null, n, 1];
            const c = text[i];
            const lit = (word, kind) => {
              if (i + word.length > n)
                return ended ? [-1n, null, i, 2] : [100n, null, i, 1];
              return text.toString("latin1", i, i + word.length) === word
                ? [kind, null, i + word.length, 0]
                : [-1n, null, i, 2];
            };
            if (c === 123) return [0n, null, i + 1, 0];
            if (c === 125) return [1n, null, i + 1, 0];
            if (c === 91) return [2n, null, i + 1, 0];
            if (c === 93) return [3n, null, i + 1, 0];
            if (c === 116) return lit("true", 4n);
            if (c === 102) return lit("false", 5n);
            if (c === 110) return lit("null", 6n);
            if (c === 34) {
              try {
                const [decoded, endpos] = scanString(text, i);
                return [9n, decoded, endpos, 0];
              } catch (e) {
                if (e === PARTIAL)
                  return ended ? [-1n, null, i, 2] : [100n, null, i, 1];
                return [-1n, null, i, 2];
              }
            }
            if (c === 45 || (c >= 48 && c <= 57)) {
              try {
                const endpos = scanNumber(text, i);
                if (endpos >= n && !ended) return [100n, null, endpos, 1];
                return [7n, text.subarray(i, endpos), endpos, 0];
              } catch (e) {
                if (e === PARTIAL)
                  return ended ? [-1n, null, i, 2] : [100n, null, i, 1];
                return [-1n, null, i, 2];
              }
            }
            return [-1n, null, i, 2];
          };
          return {
            sa_json_scanner_new(out) {
              if (out === 0n) return 1n;
              storeU64(out, 0n);
              const h = allocHandle();
              scanners.set(h, {
                text: Buffer.alloc(0), pos: 0, slice: null, ended: false,
              });
              storeU64(out, BigInt(h));
              return 0n;
            },
            sa_json_scanner_feed(h, ptr, len) {
              const sc = scanners.get(Number(h));
              if (sc === undefined) return 2n;
              if (sc.ended) return 1n;
              try {
                if (len > 0n && ptr === 0n) return 1n;
                sc.text = Buffer.concat([sc.text, bytesOf(ptr, len)]);
                return 0n;
              } catch { return 1n; }
            },
            sa_json_scanner_end_input(h) {
              const sc = scanners.get(Number(h));
              if (sc === undefined) return 2n;
              sc.ended = true;
              return 0n;
            },
            sa_json_scanner_next(h, tok) {
              if (tok === 0n) return 1n;
              storeU32(tok, 4294967295);
              storeU64(tok + 8n, 0n);
              storeU64(tok + 16n, 0n);
              const sc = scanners.get(Number(h));
              if (sc === undefined) return 2n;
              const [kind, slice, newpos, status] =
                scanToken(sc.text, sc.pos, sc.ended);
              if (status === 1) return 9n;
              if (status === 2) return 1n;
              sc.pos = newpos;
              sc.slice = slice;
              storeU32(tok, Number(kind));
              if (slice !== null) {
                storeU64(tok + 8n, hostAlloc(slice));
                storeU64(tok + 16n, BigInt(slice.length));
              }
              return 0n;
            },
            sa_json_scanner_free(h) {
              return scanners.delete(Number(h)) ? 0n : 2n;
            },
            sa_json_stream_new(ptr, len) {
              try {
                if (len > 0n && ptr === 0n) return 0n;
                const h = allocHandle();
                streams.set(h, {
                  text: bytesOf(ptr, len), pos: 0, slice: null,
                  ended: true,
                });
                return BigInt(h);
              } catch { return 0n; }
            },
            sa_json_stream_next(h) {
              const sc = streams.get(Number(h));
              if (sc === undefined) return 4294967295n;
              const [kind, slice, newpos, status] =
                scanToken(sc.text, sc.pos, true);
              if (status !== 0) return 4294967295n;
              sc.pos = newpos;
              sc.slice = slice;
              return kind;
            },
            sa_json_stream_get_slice_ptr(h) {
              const sc = streams.get(Number(h));
              return sc !== undefined && sc.slice !== null
                ? hostAlloc(sc.slice) : 0n;
            },
            sa_json_stream_get_slice_len(h) {
              const sc = streams.get(Number(h));
              return sc !== undefined && sc.slice !== null
                ? BigInt(sc.slice.length) : 0n;
            },
            sa_json_stream_free(h) {
              return streams.delete(Number(h)) ? 0n : 2n;
            },
          };
        })(),
        sa_json_buffer_data(h) {
          const b = buffers.get(Number(h));
          return b === undefined ? 0n : hostAlloc(b);
        },
        sa_json_buffer_len(h) {
          const b = buffers.get(Number(h));
          return BigInt(b === undefined ? 0 : b.length);
        },
        sa_json_buffer_free(h) {
          return buffers.delete(Number(h)) ? 0n : 2n;
        },
      };
  }
function extChunk4(H, S) {
  const { memBytes, memU8, memStr, hostAlloc, storeU64, storeU32, loadU64, loadU32, writeOut, callEntry, sleepMs, fmtHandle, hostMalloc, handles, allocHandle, env, Z, OS, FS, fsFiles, getMemory, procRpc, finishStd, noteErrno } = H;
  const { gvI63, gvPanic, memory } = S;
  return {
    // unit 77a growvec new+len: max 0 defaults to
    // 1048576; overflow panics 1216 -- interp compares
    // eff_max against Int64.to_int(Int64.max_int/elem),
    // whose 63-bit truncation makes the elem=1
    // threshold -1, so every elem_size=1 reservation
    // with eff_max >= 0 panics (interp bug, disclosed;
    // mirrored). rsv is eff_max*elem
    // page-rounded with a 4096 floor (negative raw
    // truncates to 0 pages, so small negative
    // elem/max still reserve one page, as interp);
    // negative rsv / huge rsv throw (interp Bytes.make
    // raises). Header stores data/len0/cap/rsv.
    sa_growvec_new(elem_size, max_elems) {
      const es = gvI63(elem_size), mx = gvI63(max_elems);
      const eff = mx === 0n ? 1048576n : mx;
      if (es > 0n && eff > gvI63(9223372036854775807n / es))
        gvPanic(1216, "growvec reservation overflow");
      const raw = gvI63(eff * es);
      let rsv = gvI63((gvI63(raw + 4095n) / 4096n) * 4096n);
      if (rsv === 0n) rsv = 4096n;
      if (rsv < 0n) throw new Error("growvec negative reservation");
      const data = hostAlloc(Buffer.alloc(Number(rsv)));
      const gv = hostAlloc(Buffer.alloc(32));
      storeU64(gv, data);
      storeU64(gv + 8n, 0n);
      storeU64(gv + 16n, eff);
      storeU64(gv + 24n, rsv);
      return gv;
    },
    sa_growvec_len(gv) {
      if (BigInt(gv) === 0n) throw new Error("null growvec");
      return loadU64(BigInt(gv) + 8n);
    },
    // unit 77b growvec push+data_ptr: push stores at
    // data+len*elem_size with width 1/2/4 by elem_size
    // (any other size stores u64), no elem_size check
    // against new; len>=cap panics 1215. Returns gv.
    sa_growvec_data_ptr(gv) {
      if (BigInt(gv) === 0n) throw new Error("null growvec");
      return loadU64(BigInt(gv));
    },
    sa_growvec_push(gv, value, elem_size) {
      const g = BigInt(gv);
      if (g === 0n) throw new Error("null growvec");
      const es = gvI63(elem_size);
      const len = gvI63(loadU64(g + 8n));
      const cap = gvI63(loadU64(g + 16n));
      if (len >= cap)
        gvPanic(1215, "growvec push exceeds reservation");
      const slot = loadU64(g) + BigInt.asUintN(64, gvI63(len * es));
      const dv = new DataView(memory.buffer);
      if (es === 1n) dv.setUint8(Number(slot), Number(BigInt.asUintN(8, BigInt(value))));
      else if (es === 2n)
        dv.setUint16(Number(slot),
          Number(BigInt.asUintN(16, BigInt(value))), true);
      else if (es === 4n)
        dv.setUint32(Number(slot),
          Number(BigInt.asUintN(32, BigInt(value))), true);
      else dv.setBigUint64(Number(slot), BigInt(value), true);
      storeU64(g + 8n, len + 1n);
      return g;
    },
    // unit 77c growvec extend_from_slice+capacity:
    // slice is {ptr,len}; add_len 0 is a no-op (src
    // never loaded). Interp overflow check compares
    // len against Int64.to_int(Int64.max_int)-add_len
    // = -1-add_len (63-bit truncation, same bug family
    // as new), so every add_len>0 with len>=0 panics
    // 1216 and the copy path is unreachable in interp
    // (disclosed, please bear fix; mirrored here --
    // when interp is fixed this condition must change
    // with it). Copy code below is the intended path.
    sa_growvec_capacity(gv) {
      if (BigInt(gv) === 0n) throw new Error("null growvec");
      return loadU64(BigInt(gv) + 16n);
    },
    // unit 80d: header rsv field (page-rounded
    // reservation bytes stored by new).
    sa_growvec_reserved(gv) {
      if (BigInt(gv) === 0n) throw new Error("null growvec");
      return loadU64(BigInt(gv) + 24n);
    },
    sa_growvec_extend_from_slice(gv, slice, elem_size) {
      const g = BigInt(gv);
      if (g === 0n) throw new Error("null growvec");
      const add = gvI63(loadU64(BigInt(slice) + 8n));
      if (add !== 0n) {
        const es = gvI63(elem_size);
        const len = gvI63(loadU64(g + 8n));
        const cap = gvI63(loadU64(g + 16n));
        if (add < 0n || len > gvI63(-1n - add))
          gvPanic(1216, "growvec extend overflow");
        const needed = len + add;
        if (needed > cap)
          gvPanic(1215, "growvec extend exceeds reservation");
        const count = gvI63(add * es);
        if (count > 0n) {
          const data = memBytes(loadU64(BigInt(slice)), count);
          const dst = loadU64(g) + BigInt.asUintN(64, gvI63(len * es));
          new Uint8Array(memory.buffer).set(data, Number(dst));
        }
        storeU64(g + 8n, needed);
      }
      return g;
    },
    // unit 77d growvec is_empty+free: is_empty is
    // header len==0. free is a no-op (header/data are
    // leaked hostAlloc, as interp blocks elsewhere);
    // null free is a no-op in interp too. Disclosed:
    // use-after-free / double-free crash interp
    // (block removed) but read stale here.
    sa_growvec_is_empty(gv) {
      if (BigInt(gv) === 0n) throw new Error("null growvec");
      return loadU64(BigInt(gv) + 8n) === 0n ? 1n : 0n;
    },
    sa_growvec_free(gv) { return undefined; },

  };
}
export function makeExtEnv(H) {
  const S = { allocSizes: new Map() };
  H.noteAllocSize = (p, len) => S.allocSizes.set(p, len);
  const chunks = [
    [extChunk0, "sa_fmt_i64 sa_fmt_u64 sa_fmt_i64_into sa_fmt_u64_into sa_fmt_f64 sa_fmt_f64_shortest sa_fmt_f64_into sa_fmt_f64_shortest_into sa_fmt_bool sa_fmt_bytes sa_fmt_bool_into sa_fmt_bytes_into storeU64 sa_fmt_buffer_data sa_fmt_buffer_len sa_fmt_buffer_free sa_fmt_buffer_write_to sa_string_from_char_code sa_string_from_code_point sa_string_from_bytes sa_string_repeat sa_string_pad_start sa_string_pad_end sa_string_to_lower_ascii sa_string_to_upper_ascii sa_string_concat sa_string_replace sa_deno_btoa sa_deno_atob sa_deno_random_uuid sa_time_get_full_year sa_time_get_month sa_time_get_date sa_time_get_hours sa_time_get_minutes sa_time_get_seconds sa_time_get_milliseconds sa_time_get_day sa_time_set_field sa_time_iso_from_unix_ms sa_time_parse_iso sa_time_format_utc civilParts default sa_time_utc_now sa_time_buffer_data sa_time_buffer_len sa_time_buffer_free sa_time_cpu_ns malloc free sa_mem_free realloc memBytes sa_mem_realloc mmap munmap mprotect fd_open fd_read fd_close signal sqlite3_prepare sqlite3_step sqlite3_finalize dlopen dlsym dlclose npm_totalmem npm_parallelism npm_isabs npm_ns_isabs npm_iseq npm_ns_iseq ee_new ee_max_listeners ee_on ee_emit sa_js_make_callback sa_js_callback_poll sa_js_value_release os_user_info ui_username hash_new hash_update hash_digest buf_length pthread_spawn sa_pthread_join pthread_drop sa_thread_current_id sa_thread_yield_now sa_thread_as_pthread_t sa_thread_into_pthread_t sa_thread_raw_pthread_join storeU32 sa_task_spawn sa_task_spawn_supervised sa_task_join sa_task_detach sa_task_current sa_task_live_count sa_task_deadlock_guard_arm sa_task_trap_info sa_task_monitor closed sa_task_net_wait sa_task_yield sa_task_sleep_ms sa_task_sleep_ns sa_coop_run_main sa_coop_take_result sa_coop_finish sa_chan_make sa_chan_send sa_chan_recv sa_chan_len sa_chan_cap sa_chan_close sa_chan_destroy sa_chan_select loadU64 sa_sync_mutex_new sa_sync_mutex_lock sa_sync_mutex_unlock sa_sync_mutex_try_lock sa_sync_waitgroup_new sa_sync_waitgroup_add sa_sync_waitgroup_done sa_sync_waitgroup_wait sa_sync_rwlock_new sa_sync_rwlock_rlock sa_sync_rwlock_runlock sa_sync_rwlock_lock sa_sync_rwlock_unlock sa_sync_once_new sa_sync_once_do sa_sync_destroy sa_global_u64_add sa_global_u64_set sa_global_u64_set_once sa_global_u64_get sa_global_bytes_set sa_global_bytes_get sa_std_compress_supported sa_std_compress_encode sa_std_compress_decode sa_std_compress_buffer_data sa_std_compress_buffer_len sa_std_compress_buffer_free sa_std_multipart_parse name ct sa_std_multipart_free sa_std_multipart_count sa_std_multipart_part_name sa_std_multipart_part_filename sa_std_multipart_part_content_type sa_std_multipart_part_header sa_std_multipart_part_body sa_std_multipart_builder_new sa_std_multipart_builder_free sa_std_multipart_builder_add_field sa_std_multipart_builder_add_file sa_std_multipart_builder_boundary sa_std_multipart_builder_content_type sa_std_multipart_builder_finish sa_std_multipart_buffer_data sa_std_multipart_buffer_len sa_std_multipart_buffer_free"],
    [extChunk1, "EINVAL EEXIST which Number data createdAtMs isFile modifiedAtMs changedAtMs mode dev blksize sa_fs_file_open sa_fs_file_create FS sa_fs_file_close procRpc sa_fs_file_read sa_fs_file_read_exact sa_fs_file_write sa_fs_file_write_all sa_fs_file_flush sa_fs_file_sync sa_fs_file_sync_data sa_fs_file_truncate sa_fs_file_seek sa_fs_watch_create sa_fs_watch_add sa_fs_watch_remove sa_fs_watch_poll sa_fs_watch_next sa_fs_watch_close sa_std_fs_open_read storeU64 sa_std_fs_open_write sa_std_fs_open_options sa_std_fs_open_create_excl sa_std_fs_file_from_raw_fd sa_std_fs_file_read sa_std_read sa_std_fs_file_read_at sa_std_fs_file_read_exact_at sa_std_fs_file_write writeAll sa_std_fs_file_write_at sa_std_fs_file_write_all_at sa_std_fs_file_seek sa_std_fs_remove rmTree sa_fs_remove_file sa_fs_remove_dir sa_fs_remove_dir_all sa_fs_remove_path sa_fs_create_dir sa_fs_create_dir_mode createDir mkdirP sa_fs_make_dir sa_fs_make_dir_mode makeDir sa_fs_read_file_base64 sa_fs_read_file_view sa_fs_set_permissions sa_fs_set_times_ms sa_fs_mkdir_p sa_fs_rename pathArg sa_fs_symlink sa_fs_hard_link sa_fs_copy_file sa_fs_write_file_base64 sa_fs_mkfifo sa_fs_chown BigInt ENOENT EFAULT sa_fs_chroot sa_fs_fchown sa_fs_lchown sa_if_nametoindex sa_ifaddrs_json OS address prefix_len scope_id sa_monotonic_ns sa_idmap_new sa_idmap_free sa_idmap_set sa_idmap_set_u64 sa_idmap_get sa_idmap_get_u64 sa_idmap_has sa_idmap_len sa_idmap_remove sa_idmap_clear sa_idset_new sa_idset_free sa_idset_add sa_idset_has sa_idset_remove sa_idset_clear sa_idset_len sa_pty_spawn loadU64 file argv cols rows sa_pty_pid storeU32 sa_pty_read cap sa_pty_write sa_pty_poll timeout_ms sa_pty_resize sa_pty_kill sig sa_pty_try_wait sa_pty_winsize sa_pty_winsize_get sa_pty_winsize_set sa_pty_ioctl_int sa_pty_ioctl_ptr_int sa_pty_pts_number sa_pty_close ptyRpc sa_term_raw_enter sa_term_raw_leave sa_term_winsize envInt sub collection key secret sa_keyring_available sa_keyring_available_c sa_keyring_set krBytes sa_keyring_set_c sa_keyring_get sa_keyring_get_c sa_keyring_remove sa_keyring_remove_c sa_std_fs_exists sa_std_fs_try_exists sa_std_fs_len sa_std_fs_read_file sa_std_fs_read_to_string sa_std_fs_read_file_base64 _stdReadFile sa_std_fs_read_dir_json sa_std_fs_read_dir_entries sa_std_fs_dir_entries_get sa_std_fs_metadata_json sa_std_fs_metadata sa_std_fs_metadata_free sa_fs_metadata sa_fs_metadata_json sa_fs_metadata_free sa_fs_metadata_is_file sa_fs_metadata_is_directory sa_fs_metadata_is_symlink sa_fs_metadata_is_block_device sa_fs_metadata_is_char_device sa_fs_metadata_is_fifo sa_fs_metadata_is_socket sa_fs_metadata_len sa_fs_metadata_st_size sa_fs_metadata_mode sa_fs_metadata_st_mode sa_fs_metadata_uid sa_fs_metadata_st_uid sa_fs_metadata_gid sa_fs_metadata_st_gid sa_fs_metadata_ino sa_fs_metadata_st_ino sa_fs_metadata_dev sa_fs_metadata_st_dev sa_fs_metadata_nlink sa_fs_metadata_st_nlink sa_fs_metadata_rdev sa_fs_metadata_st_rdev sa_fs_metadata_blksize sa_fs_metadata_st_blksize sa_fs_metadata_blocks sa_fs_metadata_st_blocks sa_fs_metadata_modified_ms sa_fs_metadata_created_ms sa_fs_metadata_accessed_ms sa_fs_metadata_changed_ms sa_fs_metadata_st_atime sa_fs_metadata_st_atime_nsec sa_fs_metadata_st_mtime sa_fs_metadata_st_mtime_nsec sa_fs_metadata_st_ctime sa_fs_metadata_st_ctime_nsec sa_fs_read_dir_json sa_fs_read_dir_entries sa_fs_dir_buffer_data sa_fs_dir_buffer_len sa_fs_dir_buffer_free sa_fs_dir_entries_len sa_fs_dir_entries_entry sa_fs_dir_entries_free sa_fs_dir_entries_bulk sa_fs_dir_entry_name_ptr sa_fs_dir_entry_file_name_ptr sa_fs_dir_entry_name_len sa_fs_dir_entry_file_name_len sa_fs_dir_entry_kind sa_fs_dir_entry_ino sa_fs_dir_entry_free sa_std_fs_canonicalize sa_std_fs_read_link"],
    [extChunk2, "EINVAL arg0 setsid groups mode pidfd storeU64 waitRaw storeU32 rpc group max cwd pgid sa_std_process_run sa_std_process_spawn sa_std_process_run_cwd sa_std_process_spawn_cwd sa_std_process_child_id sa_std_process_wait sa_std_process_wait_raw sa_std_process_try_wait sa_std_process_try_wait_raw sa_std_process_kill sa_std_process_send_signal sa_std_process_send_process_group_signal sa_std_process_kill_process_group sa_std_process_exit_status_code sa_std_process_exit_status_signal sa_std_process_exit_status_core_dumped sa_std_process_exit_status_stopped_signal sa_std_process_exit_status_continued sa_std_process_read_stdout sa_std_process_read_stderr sa_std_process_close sa_std_process_abort sa_std_process_id sa_std_process_parent_id sa_std_process_user_id sa_std_process_group_id sa_std_process_spawn_stream sa_std_process_spawn_stream_cwd sa_std_process_spawn_bidi sa_std_process_spawn_bidi_cwd sa_std_process_exec_capture sa_std_process_exec_capture_cwd sa_std_process_exec_command_ext argv uid gid chroot sa_std_process_pidfd sa_std_process_into_pidfd sa_std_pidfd_kill sa_std_pidfd_send_signal sa_std_pidfd_wait sa_std_pidfd_wait_raw sa_std_pidfd_try_wait sa_std_pidfd_try_wait_raw sa_std_process_run_command_ext sa_std_process_run_command_ext_pidfd sa_std_process_run_command_ext_uid_gid sa_std_process_run_command_ext_groups sa_std_process_run_command_ext_chroot sa_std_process_spawn_command_ext sa_std_process_spawn_command_ext_pidfd sa_std_process_spawn_command_ext_uid_gid sa_std_process_spawn_command_ext_groups sa_std_process_spawn_command_ext_chroot sa_std_process_spawn_stream_command_ext sa_std_process_spawn_stream_command_ext_pidfd sa_std_process_spawn_stream_command_ext_uid_gid sa_std_process_spawn_stream_command_ext_groups sa_std_process_spawn_stream_command_ext_chroot"],
    [extChunk3, "addUtf8 skipWs addU default append afterValue writeScalar storeU8 storeU64 storeF64 s a o clear sa_json_writer_new chunks nonportable stack pending sa_json_writer_begin_object sa_json_writer_begin_array sa_json_writer_end_object sa_json_writer_end_array sa_json_writer_write_bool sa_json_writer_write_i64 sa_json_writer_write_f64 sa_json_writer_write_string stringText sa_json_writer_write_null sa_json_writer_write_node sa_json_writer_object_field sa_json_writer_field_string sa_json_writer_field_bool sa_json_writer_field_i64 sa_json_writer_field_f64 sa_json_writer_field_null sa_json_writer_field_node sa_json_writer_finish sa_json_writer_finish_buffer sa_json_writer_free sa_json_parse sa_json_free sa_json_object_get sa_json_object_key_at sa_json_object_get_string sa_json_object_get_bool sa_json_object_get_i64 sa_json_object_get_f64 sa_json_object_set_string sa_json_object_set_i64 sa_json_object_set_f64 sa_json_object_set_bool sa_json_object_set_null sa_json_object_set_node sa_json_object_remove sa_json_kind sa_json_array_get sa_json_as_bool sa_json_as_i64 sa_json_as_f64 sa_json_array_push_string sa_json_array_push_i64 sa_json_array_push_f64 sa_json_array_push_bool sa_json_array_push_null sa_json_array_push_node sa_json_string_ptr sa_json_string_len sa_json_value_count sa_json_stringify sa_json_scanner_new text sa_json_scanner_feed sa_json_scanner_end_input sa_json_scanner_next storeU32 scanToken sa_json_scanner_free sa_json_stream_new ended sa_json_stream_next sa_json_stream_get_slice_ptr sa_json_stream_get_slice_len sa_json_stream_free sa_json_buffer_data sa_json_buffer_len sa_json_buffer_free"],
    [extChunk4, "sa_growvec_new gvPanic storeU64 sa_growvec_len sa_growvec_data_ptr sa_growvec_push Number sa_growvec_capacity sa_growvec_reserved sa_growvec_extend_from_slice sa_growvec_is_empty sa_growvec_free"],
  ];
  const built = {};
  const done = new Set();
  let coreDone = false;
  const build = (idx) => {
    if (done.has(idx)) return;
    done.add(idx);
    if (!coreDone) { coreDone = true; extChunkCore(H, S); }
    Object.assign(built, chunks[idx][0](H, S));
  };
  const buildFor = (name) => {
    if (name in built) return built[name];
    for (let i = 0; i < chunks.length; i++)
      if (chunks[i][1].split(" ").includes(name)) {
        build(i);
        if (name in built) return built[name];
        break;
      }
    for (let i = 0; i < chunks.length; i++) build(i);
    return built[name];
  };
  return new Proxy(built, {
    get(t, name) { return name in t ? t[name] : buildFor(name); },
    has(t, name) { return name in t || buildFor(name) !== undefined; },
    ownKeys(t) {
      for (let i = 0; i < chunks.length; i++) build(i);
      return Reflect.ownKeys(t);
    },
    getOwnPropertyDescriptor(t, name) {
      if (!(name in t)) buildFor(name);
      return Reflect.getOwnPropertyDescriptor(t, name);
    },
  });
}
