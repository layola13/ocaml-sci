# Internal policy table

Two local functions read the same row through the same borrowed-row
signature. An immutable vtable stores the two addresses. An ordinary
policy value chooses offset 0 or 8, and one indirect call site invokes
the selected function. This builds on the single-entry vtable example
without relying on output helpers.

The test row holds 21. Policy 0 doubles it to 42; policy 1 adds five to get
26. The original row must still hold 21. The executable exits 0 only if
all three checks pass. It uses no FFI, files, network, or printed output.

From the repository root on Linux x86-64:

```sh
dune build bin/main.exe
sa=_build/default/bin/main.exe
out=_build/policy-table-demo
mkdir -p "$out"
"$sa" check examples/policy-table/main.sa
"$sa" build-asm examples/policy-table/main.sa -o "$out/policy.s"
as --64 -o "$out/policy.o" "$out/policy.s"
ld -m elf_x86_64 -o "$out/policy" "$out/policy.o"
"$out/policy"
```
