#!/usr/bin/env python3
"""rt2sla (Kit, pc-thin subset): .rt -> .sla

Supported subset (loud reject outside it):
- top-level `pub fn name(args) -> ret { ... }` (bare names kept)
- `pub static NAME: Mutex<T> = Mutex::new(v);` / AtomicI64/AtomicBool
  / `static mut NAME: T = v;`  -> SLA `static mut`
- `unsafe extern "C" { fn name(args) -> ret; ... }` -> `extern fn`
- `*NAME.lock().unwrap()` read/write -> NAME
- `unsafe { expr }` / `unsafe { stmts }` unwrapped
- let / let mut, if/else, return, arithmetic, calls, `as` casts
f64 extern params: SLA extern takes f64; sart js emit passes bits,
host registers name and name__rt2sa_bits (pc_thin.mjs).
"""
import re, sys

def reject(msg):
    sys.exit(f"rt2sla: REJECT {msg}")

def convert(src):
    # extern block
    def extern_block(m):
        out = []
        for line in m.group(1).splitlines():
            line = line.strip()
            if not line:
                continue
            mm = re.fullmatch(r'fn\s+(\w+)\(([^)]*)\)\s*(?:->\s*([\w:]+))?;', line)
            if not mm:
                reject(f"extern line: {line}")
            name, args, ret = mm.group(1), mm.group(2), mm.group(3) or "void"
            if ret == "f64":
                reject(f"extern f64 return unsupported: {name}")
            out.append(f"extern fn {name}({args}) -> {ret};")
        return "\n".join(out)
    src = re.sub(r'unsafe\s+extern\s+"C"\s*\{(.*?)\}', extern_block, src, flags=re.S)
    # statics
    src = re.sub(r'pub\s+static\s+(\w+)\s*:\s*Mutex<([\w]+)>\s*=\s*Mutex::new\(([^)]*)\);',
                 r'static mut \1: \2 = \3;', src)
    src = re.sub(r'pub\s+static\s+(\w+)\s*:\s*AtomicI64\s*=\s*AtomicI64::new\(([^)]*)\);',
                 r'static mut \1: i64 = \2;', src)
    src = re.sub(r'pub\s+static\s+(\w+)\s*:\s*AtomicBool\s*=\s*AtomicBool::new\(([^)]*)\);',
                 r'static mut \1: bool = \2;', src)
    src = re.sub(r'pub\s+static\s+mut\s+', 'static mut ', src)
    # mutex access
    src = re.sub(r'\*\s*(\w+)\.lock\(\)\.unwrap\(\)', r'\1', src)
    src = re.sub(r'(\w+)\.load\([^)]*\)', r'\1', src)
    src = re.sub(r'(\w+)\.store\(([^,]+),[^)]*\);', r'\1 = \2;', src)
    # unsafe unwrap (expression and block, one level, repeat)
    for _ in range(8):
        new = re.sub(r'unsafe\s*\{\s*([^{}]*?)\s*\}', r'\1', src)
        if new == src:
            break
        src = new
    # pub fn -> fn
    src = re.sub(r'\bpub\s+fn\s+', 'fn ', src)
    src = re.sub(r'\blet\s+mut\s+', 'let ', src)
    # loud rejects for unsupported constructs in pc examples
    for pat, what in [(r'\bimpl\b', 'impl'), (r'\btrait\b', 'trait'),
                      (r'\bmatch\b', 'match'), (r'\bfor\s+\w+\s+in\b', 'for-in'),
                      (r'\bVec<', 'Vec'), (r'\bString\b', 'String'),
                      (r'#\[', 'attribute'), (r'\buse\s+', 'use')]:
        if re.search(pat, src):
            reject(f"unsupported construct: {what}")
    return src

if __name__ == "__main__":
    inp, outp = sys.argv[1], sys.argv[2]
    src = open(inp).read()
    open(outp, "w").write(convert(src))
    print(f"rt2sla: {inp} -> {outp}")
