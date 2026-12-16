# A shared local dependency

Two local modules calculate an order total and a credit. Both import the
same helper: one uses `"quote"`, the other `"./quote.sa"`. The compiler
resolves both spellings to the same file and emits one definition. This
shows how to share ordinary SA code across an all-local module graph.

For four items, the shared helper returns 43. Checkout adds 2 to get 45;
credit subtracts 5 to get 38. The native executable checks both results
and exits 0 without any external calls or program I/O.

From the repository root on Linux x86-64:

```sh
dune build bin/main.exe
sa=_build/default/bin/main.exe
out=_build/shared-quote-demo
mkdir -p "$out"
"$sa" check examples/shared-quote/main.sa
"$sa" build-asm examples/shared-quote/main.sa -o "$out/quote.s"
as --64 -o "$out/quote.o" "$out/quote.s"
ld -m elf_x86_64 -o "$out/quote" "$out/quote.o"
"$out/quote"
```
