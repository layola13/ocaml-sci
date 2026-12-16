# In-memory byte window

This example copies the eight bytes `ABCDEFGH` from a read-only constant into
one stack object, then moves a five-byte window in both directions. The
ranges overlap in both moves. No operation accesses data outside the eight
bytes, and no runtime service is required.

| Step | Expected buffer |
| ---- | --------------- |
| Copy eight bytes | `ABCDEFGH` |
| Move bytes [0, 5) to [2, 7) | `ABABCDEH` |
| Move bytes [2, 7) back to [0, 5) | `ABCDEDEH` |

The executable checks all three byte snapshots, then exits 0 without
printing anything. Run from the repository root on Linux x86-64:

```sh
dune build bin/main.exe
sa=_build/default/bin/main.exe
out=_build/byte-window-demo
mkdir -p "$out"
"$sa" check examples/byte-window/main.sa
"$sa" build-asm examples/byte-window/main.sa -o "$out/window.s"
as --64 -o "$out/window.o" "$out/window.s"
ld -m elf_x86_64 -o "$out/window" "$out/window.o"
"$out/window"
```
