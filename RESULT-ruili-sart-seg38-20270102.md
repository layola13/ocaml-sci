# ruili-sart segment38 RESULT (2027-01-02)

278MB bin census + C vs OCaml shadow
four-side readings (BEAR request). Base
a19eba97 (seg37), no code change.
Artifacts ~/workspace/rattle-refactor/seg38-out/
(census.py/json, osample.py, runmeasure.py).

## Census: ococ194-seg37 bin 278,308,832B

Sections: .text 264,747,581B (95.1%),
.rodata 2,735,696B, .eh_frame+hdr 1,726,556B,
.rela.dyn 871,640B, .data 291,848B,
.bss 15,408B, symtab+strtab 7,569,672B
(non-alloc, strippable).
Symbols 124,579 sized 267,723,067B:
- user code sa_ocaml_fn 36,283 syms
  248,718,851B (89.4% of bin)
- sa_ocaml_init 698 syms 15,328,659B (5.5%)
- sa_const_OCAML 45,252 weak 2,345,815B,
  sa_const_VT 36,287 weak 290,296B
  (weak total 81,593 syms 2,636,811B)
- helpers sa_cx_ 703 syms 89,590B;
  gc/marshal/u/thr/raw ~205KB
- state .data+.bss 307KB total, negligible
Units .o duplication: 2,315 dup names,
excess approx 600,893B (per-unit static
sa_panic/sext/sdiv/f32/bits/udiv... x373,
sa_reg_add x333); weak in units 86,504
occurrences 2,698,030B, linker already
merges weak. Helper/state duplication is
NOT the size driver: user fn+init = 94.9%.

Cut estimates (measured, not claimed):
- strip: 278,308,832 -> 270,739,160B
  (-7,569,672B symtab/strtab, exact)
- cc -O2 vs -O0 sample (6 largest units,
  C 42,113,495B of 626,703,363B total):
  .o 20,078,264 -> 3,945,576B (-80.3%),
  cpu 77.1s -> 151.1s; -Os .o 5,498,304B
  (-72.6%), cpu 170.5s. Extrapolating the
  sample ratio to .text is an estimate only,
  full -O2 rebuild not run this segment.
  -O0 is the dominant size factor.
- shrink/blocklist/weak-merge further:
  bounded by helper+dup+const ~3.3MB
  (1.2%), cannot move 278MB materially.

## Four sides, same sample ococ194 units373

sart (seg37 clean rebuild, this segment
run re-measured) vs OCaml shadow seg145
(RESULT-ruili-c-stream145, 2026-12-29;
shadow artifacts not on disk, readings
cited from that RESULT, not re-measured):

| side | sart ruili-sart | OCaml shadow145 |
|---|---|---|
| emit/build-c | 291.8s wall 4par, C 626,703,363B, child maxrss 72MB | 307.73s wall, C 535,858,586B (1086 files), peak RSS 429,280KB |
| cc | -O0 -w 317.5s wall 2par, .o 301,490,224B, child maxrss 406MB | -std=c99 -O0 1086/1086, .o 336,264,208B, cc wall/RSS not recorded |
| link | 6.7s, bin 278,308,832B | 10.75s, RSS 622,852KB, bin 208,220,096B |
| run --version | rc0 0.90s warm (1.50s cold HOME), maxrss ~70MB | rc0 3.97s, RSS not recorded |
| run --help | rc0 0.17s, 2,741B | rc0 2.18s |
| run models | rc0 4.54s warm, maxrss ~86MB | not measured seg145 |

Caveats: parallelism differs (sart build-c
4par/cc 2par; OCaml emit serial, cc par
unrecorded), so wall rows are calibre-
adjacent not identical; bin gap +70MB is
-O0 user-code shape (fn+init 94.9%),
OCaml C is 91MB smaller yet .o larger,
its link discards more. Run side sart
faster on both recorded commands.
Deeper commands untested both sides.
