# Vector statistics CLI

This standalone Linux x86-64 example stores three fixed integers, **12, 7,
and 23**, in a private vector. It matches one command-line option exactly,
walks the initialized elements, and prints one decimal number followed by
a newline:

- `sum` prints `42`.
- `max` prints `23`.

Both commands exit with status 0. The program takes no other data input,
does not open files or use the network, and has no libc dependency. The
declared helpers are supplied by the standalone ASM runtime.

From the repository root with Dune, GNU as, and GNU ld:

```sh
dune build bin/main.exe
sa=_build/default/bin/main.exe
out=_build/vector-stats-demo
mkdir -p "$out"
"$sa" check examples/vector-stats/main.sa
"$sa" build-asm examples/vector-stats/main.sa -o "$out/vector-stats.s"
as --64 -o "$out/vector-stats.o" "$out/vector-stats.s"
ld -m elf_x86_64 -o "$out/vector-stats" "$out/vector-stats.o"
"$out/vector-stats" sum
"$out/vector-stats" max
```
