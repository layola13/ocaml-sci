# sart — SA in rattle, copy-first skeleton

User order 2026-12-31: pause assisting colleagues, new branch `sart`,
implement SA in rattle, default immutable + `let mut`, 8 threads copy
existing code first. No compile, no run, no proof. Copy first.

- Source baseline: mainline tree 6fec80d equivalent (local 4aadde3).
- `thread1/` parse/flattener, `thread2/` verify/cap, `thread3/` emit_asm,
  `thread4/` obj_encode/emit-obj, `thread5/` runtime alloc/GC small files,
  `thread6/` interp, `thread7/` C/WASM/JS emit, `thread8/` CLI/test.
- Each `.rt` = header (default immutable, `let mut` for mutation,
  rattle + `.rti` precompiled-interface reuse reserved) + verbatim
  OCaml body, comments/structure preserved. Bodies are NOT yet rattle
  syntax; conversion is the next phase, not done here.
- `.rti` files are structural placeholders for precompiled interface
  reuse (std hot-package style): consumers reuse the interface instead
  of recompiling bodies. Not generated, not consumed, not verified.
- Nothing here was compiled, run, or proved. bob/sci untouched.
