# ruili-sart segment39 RESULT (2027-01-02)

ococ194 units373 cc -O2 full rebuild +
strip, size/run re-measure. Base 41319150
(seg38), no code change. Reuses seg37
clean-rebuild C (seg37-out/units/*.c,
373 files, C 626,703,363B). Artifacts
~/workspace/rattle-refactor/seg39-out/
(cc_o2.py, runmeasure.py, obj/, bins).

## Build

- cc -O2 -w -c, 2-parallel (memory-bound),
  373/373 bad0, wall 622.6s,
  child maxrss 415MB.
  .o total 64,961,272B vs -O0
  301,490,224B (-78.5%).
- Link cc -O2 -w obj/*.o -lm -lpthread
  -ldl -lssl -lcrypto rc0 3.0s,
  bin 44,066,560B.
- strip -> 36,611,800B
  (sha256 b1e966127854dba1...),
  text 36,310,146B data 291,808B
  bss 15,384B.
- vs seg37 -O0 bin 278,308,832B:
  -O2 bin 15.8%, -O2+strip 13.2%
  (-241,697,032B). seg38 sample
  extrapolation (-80.3% .o on 6 largest)
  confirmed at full scale (-78.5% .o,
  text 264,747,581 -> 36,310,146B
  -86.3%). -O0 was the size driver,
  as census said; no emit change needed
  for size.

## Run (isolated HOME seg39-out/home)

Stripped bin, stdin /dev/null:
- --version rc0 0.030s, 16B
  "opencode v2.6.6", maxrss 31MB
- --help rc0 0.035s, 2,741B
- no-args rc0 0.334s first (db create,
  err 585B), then 0.266s err0
- models rc0 0.403s, 344B;
  repeat 0.391s; child maxrss 38MB
Unstripped -O2 same rc/outputs,
--version 0.027s, models 0.394s.
All four stdout md5 identical to seg37
-O0 outputs (version c84fdf8f, help
83b5374a, noargs d41d8cd9 empty,
models 1bfafc5d).

vs seg38 -O0 run readings (--version
0.90s warm/~70MB, --help 0.17s, models
4.54s warm/~86MB): -O2+strip is faster
and lighter on every command, but
calibre note: seg39 HOME/db was created
in this run and page cache warm from
the 622s build; seg38 numbers were its
own HOME. Direction is not in doubt,
exact ratios are cache-adjacent.
Deeper commands still untested.
