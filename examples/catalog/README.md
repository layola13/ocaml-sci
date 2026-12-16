# Read-only catalog lookup

A three-row immutable table stores fixed-width item IDs and prices. Each row
is eight bytes: a little-endian `u32` ID followed by an `i32` price. The program
uses the `sa layout` offsets and binary-searches the half-open range
`[low, high)`. It returns as soon as an ID matches and returns `-1` for a
missing item.

The native demo checks 101 → 125, 204 → 399, 430 → 875, and a miss for 300.
An exit status of 0 means all four checks passed. It makes no external calls,
does no file or network I/O at runtime, and does not modify the table.

From the repository root on Linux x86-64 with GNU as and ld:

```sh
dune build bin/main.exe
sa=_build/default/bin/main.exe
out=_build/catalog-demo
mkdir -p "$out"
"$sa" layout --name PriceRow --fields item_id:u32,unit_price:i32 --target 64 > "$out/main.sal"
cmp examples/catalog/main.sal "$out/main.sal"
"$sa" check examples/catalog/main.sa
"$sa" build-asm examples/catalog/main.sa -o "$out/catalog.s"
as --64 -o "$out/catalog.o" "$out/catalog.s"
ld -m elf_x86_64 -o "$out/catalog" "$out/catalog.o"
"$out/catalog"
```
