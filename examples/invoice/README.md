# Small native invoice demo

The caller fills one 8-byte stack record with fixed-width fields. Its local
billing module imports the matching layout and reads the record during a
normal call. A counted loop totals the units, and a branch applies an
optional signed adjustment. The demo checks three exact amounts:

- 4 × 125 − 20 = **480**
- 3 × 80, with the adjustment disabled = **240**
- 0 units = **0**

The executable exits 0 if all three checks pass, otherwise 1. It writes
nothing, has no external dependencies, and does not use a network or a
database. Run from the repository root on Linux x86-64 with GNU as and ld:

```sh
dune build bin/main.exe
sa=_build/default/bin/main.exe
out=_build/invoice-demo
mkdir -p "$out"
"$sa" check examples/invoice/main.sa
"$sa" build-asm examples/invoice/main.sa -o "$out/invoice.s"
as --64 -o "$out/invoice.o" "$out/invoice.s"
ld -m elf_x86_64 -o "$out/invoice" "$out/invoice.o"
"$out/invoice"
```
