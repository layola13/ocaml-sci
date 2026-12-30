// JS glue for the C float kernel compiled to wasm32
// (bear-c-float-20261230 lib/c_float.ml kernel_source, verbatim .c beside).
//
// ABI (fixed): double sa_c_f64_dot(const double* a, const double* b,
//                                  long n, long reps)
//   pointers i32 offsets into linear memory, result f64 returned
//   directly, shared n for a and b. NOTE: n/reps are i32, not i64 --
//   C `long` is 32-bit on wasm32 (type section: (i32,i32,i32,i32)->f64,
//   verified; the kernel rejects BigInt). The SA-side i64 declaration
//   narrows at this boundary; glue range-checks instead of wrapping.
// Memory: caller-allocated and caller-kept-alive. This glue owns the
//   WebAssembly.Memory and hands it to the module as env.memory (the
//   module's only import); allocations are 8-byte aligned bump offsets
//   that stay valid until reset(). After memory.grow the old
//   ArrayBuffer detaches, so views are always re-fetched from
//   memory.buffer at use time, never cached across an allocation.

export async function createDot(bytes) {
  const memory = new WebAssembly.Memory({ initial: 1 });
  const { instance } = await WebAssembly.instantiate(bytes, {
    env: { memory },
  });
  const kernel = instance.exports.sa_c_f64_dot;
  if (typeof kernel !== "function")
    throw new Error("sa_c_f64_dot export missing");

  let top = 0; // bump offset, always 8-byte aligned
  const live = []; // keep allocations reachable until reset()

  function ensure(bytesNeeded) {
    const have = memory.buffer.byteLength;
    if (top + bytesNeeded <= have) return;
    const pages = Math.ceil((top + bytesNeeded - have) / 65536);
    memory.grow(pages); // detaches memory.buffer; views re-fetched below
  }

  // Copy a Float64Array into linear memory; returns {ptr, view()}.
  // view() re-fetches after any later grow, so it never goes stale.
  function allocF64(values) {
    const ptr = top;
    ensure(values.byteLength);
    new Float64Array(memory.buffer, ptr, values.length).set(values);
    top += values.byteLength; // multiple of 8: alignment preserved
    const alloc = {
      ptr,
      length: values.length,
      view: () => new Float64Array(memory.buffer, ptr, values.length),
    };
    live.push(alloc);
    return alloc;
  }

  function check(ptr, n, name) {
    if (ptr % 8 !== 0) throw new Error(`${name} ptr ${ptr} not 8-aligned`);
    if (ptr < 0 || ptr + n * 8 > memory.buffer.byteLength)
      throw new Error(`${name} [${ptr}, ${ptr + n * 8}) out of bounds`);
  }

  // Raw pointer form: a/b are offsets from allocF64 (or any 8-aligned
  // in-bounds offset the caller keeps alive across the call).
  function dot(aPtr, bPtr, n, reps) {
    check(aPtr, n, "a");
    check(bPtr, n, "b");
    for (const [v, name] of [[n, "n"], [reps, "reps"]])
      if (!Number.isInteger(v) || v < 0 || v > 0x7fffffff)
        throw new Error(`${name} ${v} outside i32 range`);
    return kernel(aPtr, bPtr, n, reps);
  }

  // Convenience form: copies both arrays in, keeps them alive for the
  // call, returns the f64 result. n is the shared length.
  function dotArrays(a, b, reps) {
    if (a.length !== b.length)
      throw new Error(`length mismatch ${a.length} vs ${b.length}`);
    const mark = top;
    const aa = allocF64(a), bb = allocF64(b);
    try {
      return dot(aa.ptr, bb.ptr, a.length, reps);
    } finally {
      top = mark; // arrays were only borrowed for the call
      live.length = live.indexOf(aa);
    }
  }

  function reset() {
    top = 0;
    live.length = 0;
  }

  return { dot, dotArrays, allocF64, reset, memory };
}
