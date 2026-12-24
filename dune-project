(lang dune 3.0)

(name ocaml-sci)

(generate_opam_files false)

;; No (version ...) here on purpose: the compiler version has a
;; single source of truth in lib/compiler_version.ml (AL
;; 2026-12-24); a second literal here would drift from the
;; envtag / cache-key version.  Release packaging stamps its
;; version from that constant.
(package
 (name ocaml-sci)
 (synopsis "OCaml refactor of the SA (safe asm) compiler core (sci)")
 (description
  "A from-scratch OCaml implementation of the SA toolchain core: the
   Flattener (text -> flat IR), the linear-scan Referee (O(1) capability
   bitmask verification), an interpreter, JS / LLVM-IR / WASM emitters
   and the SAB v4 binary container. See docs/ARCHITECTURE.md for the
   sci (Zig) -> ocaml-sci module mapping and docs/MIGRATION.md for the
   phased porting ledger.")
 (depends
  (ocaml (>= 4.14))))
