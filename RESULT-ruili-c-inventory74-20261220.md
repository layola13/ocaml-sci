# RESULT inventory74 — interp extern census + exit mirror (2026-12-20)

Segment: muse relay 72902 ruling: census the remaining
interp-unimplemented extern names ranked by call surface,
then implement the first feasible name with dual-end pins.

## Baseline and isolation

- Isolated worktree `~/workspace/ocaml-sci-inventory74`,
  branch `ruili-c-inventory74`, baseline inventory73 head
  `1b1602e09160addbbf33f1c67804030c6a673e62` (isolation
  branch pushed and read back, suite 998/0).
- Main tree `~/workspace/ocaml-sci` (ee5ca90 + resweep99
  RESULT uncommitted) untouched throughout; remote
  `ruili-c` still f7ae4a0. Merge into ruili-c waits for
  the resweep99 release (72303). Not pushed by this
  segment.
- OCaml 5.3.0 / dune 3.25.0 (`~/workspace/tools/ocaml/`),
  TMPDIR under the worktree, no 25027, SAB untouched.
  Repo AGENTS.md read; its C deferred note conflicts
  with the dispatch, dispatch followed (prior segments).

## Census method (reproducible)

Universe = emit_c's three extern lists at baseline:
builtin_externs 8, core_externs 1135, libc_externs 172.
Interp-implemented = a literal arm `"name"` in the single
dispatch match in lib/interp.ml (lines 16344-35067 at
baseline). Result: builtin missing 0, core missing 0,
libc implemented 70, **libc missing 102**. Those 102 are
the remaining interp-unimplemented externs: an SA program
calling one gets `unknown extern` from the interpreter
(loud safe-side) while emit_c resolves it against libc.

The ruled strong-symbol / not-mirrored 209 weak-stub
family (tls42/ssh23/quic13/http3 10/dtls7/http2 4/ws11/
db61/ts34/keyring4, prefixes in emit_c
`ruled_stub_prefixes`) is a different set: those names
are sa_std_*/sqlite3_* runtime names, none is in
libc_externs, and none is re-listed here as to-do.

Ranking口径: primary = SA call sites `call @name(` in
test/test_sci.ml + examples/** at baseline; secondary =
quoted `"name"` occurrences in test/test_sci.ml (note:
read/open/rmdir quoted hits are perror labels, dup is a
const string, not calls); tertiary = word mentions in
lib/emit_c.ml (generated-C helper-call surface); ties
alphabetical. Only exit has a baseline SA call site
(stub_libc_exit, C end only); the other 101 have zero,
so their order is the secondary/tertiary surface.

Class split of the 102: terminator 4 (exit/_exit/_Exit/
abort), libm 22, fd/fs 34, process/id 14, net 25,
time 3. All are libc-direct names implementable in
principle; fd/fs/net/process ones need the interp fd/
process model extended per name, libm ones are pure
f64 forwards, terminators are Exit_exn-shaped.

## Ranked census (all 102, baseline)

```
1. exit calls=1 (baseline; 2 after this segment pin) quoted=1 emit_c=17
2. read calls=0 quoted=1 emit_c=50
3. dup calls=0 quoted=1 emit_c=8
4. open calls=0 quoted=1 emit_c=8
5. rmdir calls=0 quoted=1 emit_c=7
6. close calls=0 quoted=0 emit_c=60
7. write calls=0 quoted=0 emit_c=45
8. socket calls=0 quoted=0 emit_c=32
9. link calls=0 quoted=0 emit_c=25
10. select calls=0 quoted=0 emit_c=23
11. accept calls=0 quoted=0 emit_c=21
12. setsid calls=0 quoted=0 emit_c=19
13. recv calls=0 quoted=0 emit_c=18
14. send calls=0 quoted=0 emit_c=18
15. access calls=0 quoted=0 emit_c=15
16. stat calls=0 quoted=0 emit_c=15
17. chroot calls=0 quoted=0 emit_c=13
18. connect calls=0 quoted=0 emit_c=13
19. fcntl calls=0 quoted=0 emit_c=13
20. clock_gettime calls=0 quoted=0 emit_c=12
21. kill calls=0 quoted=0 emit_c=12
22. exp calls=0 quoted=0 emit_c=11
23. gethostbyname calls=0 quoted=0 emit_c=11
24. pipe calls=0 quoted=0 emit_c=11
25. recvfrom calls=0 quoted=0 emit_c=11
26. dup2 calls=0 quoted=0 emit_c=10
27. listen calls=0 quoted=0 emit_c=10
28. lstat calls=0 quoted=0 emit_c=10
29. nanosleep calls=0 quoted=0 emit_c=10
30. bind calls=0 quoted=0 emit_c=9
31. fork calls=0 quoted=0 emit_c=9
32. ioctl calls=0 quoted=0 emit_c=9
33. chown calls=0 quoted=0 emit_c=8
34. execvpe calls=0 quoted=0 emit_c=8
35. getpid calls=0 quoted=0 emit_c=8
36. inet_ntop calls=0 quoted=0 emit_c=8
37. realpath calls=0 quoted=0 emit_c=8
38. truncate calls=0 quoted=0 emit_c=8
39. waitpid calls=0 quoted=0 emit_c=8
40. _exit calls=0 quoted=0 emit_c=7
41. _getpid calls=0 quoted=0 emit_c=7
42. htons calls=0 quoted=0 emit_c=7
43. log calls=0 quoted=0 emit_c=7
44. mkdir calls=0 quoted=0 emit_c=7
45. ntohs calls=0 quoted=0 emit_c=7
46. shutdown calls=0 quoted=0 emit_c=7
47. sin calls=0 quoted=0 emit_c=7
48. symlink calls=0 quoted=0 emit_c=7
49. tcsetattr calls=0 quoted=0 emit_c=7
50. utimes calls=0 quoted=0 emit_c=7
51. abort calls=0 quoted=0 emit_c=6
52. chmod calls=0 quoted=0 emit_c=6
53. closedir calls=0 quoted=0 emit_c=6
54. floor calls=0 quoted=0 emit_c=6
55. getsockname calls=0 quoted=0 emit_c=6
56. log2 calls=0 quoted=0 emit_c=6
57. mkfifo calls=0 quoted=0 emit_c=6
58. opendir calls=0 quoted=0 emit_c=6
59. poll calls=0 quoted=0 emit_c=6
60. setsockopt calls=0 quoted=0 emit_c=6
61. unlink calls=0 quoted=0 emit_c=6
62. fsync calls=0 quoted=0 emit_c=5
63. getgid calls=0 quoted=0 emit_c=5
64. gethostname calls=0 quoted=0 emit_c=5
65. getpeername calls=0 quoted=0 emit_c=5
66. getuid calls=0 quoted=0 emit_c=5
67. hypot calls=0 quoted=0 emit_c=5
68. if_nametoindex calls=0 quoted=0 emit_c=5
69. isatty calls=0 quoted=0 emit_c=5
70. lseek calls=0 quoted=0 emit_c=5
71. readdir calls=0 quoted=0 emit_c=5
72. sendto calls=0 quoted=0 emit_c=5
73. sqrt calls=0 quoted=0 emit_c=5
74. fchown calls=0 quoted=0 emit_c=4
75. getppid calls=0 quoted=0 emit_c=4
76. inet_addr calls=0 quoted=0 emit_c=4
77. setgid calls=0 quoted=0 emit_c=4
78. setgroups calls=0 quoted=0 emit_c=4
79. setuid calls=0 quoted=0 emit_c=4
80. tcgetattr calls=0 quoted=0 emit_c=4
81. freeifaddrs calls=0 quoted=0 emit_c=3
82. frexp calls=0 quoted=0 emit_c=3
83. gethostbyaddr calls=0 quoted=0 emit_c=3
84. getifaddrs calls=0 quoted=0 emit_c=3
85. getsockopt calls=0 quoted=0 emit_c=3
86. gettimeofday calls=0 quoted=0 emit_c=3
87. socketpair calls=0 quoted=0 emit_c=3
88. _Exit calls=0 quoted=0 emit_c=2
89. acos calls=0 quoted=0 emit_c=2
90. asin calls=0 quoted=0 emit_c=2
91. atan calls=0 quoted=0 emit_c=2
92. atan2 calls=0 quoted=0 emit_c=2
93. ceil calls=0 quoted=0 emit_c=2
94. cos calls=0 quoted=0 emit_c=2
95. cosh calls=0 quoted=0 emit_c=2
96. expm1 calls=0 quoted=0 emit_c=2
97. log10 calls=0 quoted=0 emit_c=2
98. log1p calls=0 quoted=0 emit_c=2
99. pow calls=0 quoted=0 emit_c=2
100. sinh calls=0 quoted=0 emit_c=2
101. tan calls=0 quoted=0 emit_c=2
102. tanh calls=0 quoted=0 emit_c=2
```

## Implementation: exit (rank 1)

- `lib/interp.ml` +19: exit arm after getlogin, raising
  `Exit_exn code` (the sys_exit shape). Execution stops
  at the call; run_module reports the full code while
  the C end truncates to 8 bits at the process boundary
  (registered sys_exit divergence). No atexit registry
  is modelled (none reachable from SA externs here);
  interp stdout is an unbuffered callback, so glibc
  flush-on-exit has no observable counterpart.
- `lib/emit_c.ml` unchanged: exit is already in
  libc_externs and stdlib.h is in the preamble, so no
  self-declaration is needed (measured: generated C
  compiles under -Werror=implicit-function-declaration).
- `test/test_sci.ml` +20: dual-end pin (exit(3) before a
  print; both ends rc 3, no stdout).

## Verification

- Fail-before: probe interpreter rc1
  `unknown extern 'exit'`; generated C rc3, no stdout.
- Pass-after: probe both ends rc3, no stdout.
- Full suite: **1000 passed; 0 failed; 0 skipped**
  (998 + 2 new pins), `emit_c exit` / `interp exit`
  both ok, no failing names (no flaky judgement needed).

## Commits

- checkpoint `81cf18f41a9891290780a30943277c1d6177eaad`
  (interp exit + dual-end pin, committed before the
  long suite run)
- RESULT commit on top (this file).

## Residuals and next

Residuals 19 unchanged item by item. Remaining
interp-unimplemented libc-direct names: 101. Next by
the ranking is read (quoted=1, emit_c=50), then dup,
open, rmdir, close, write; the fd family (read/write/
open/close/dup) shares one fd-model decision, so the
next segment should either take read with that model
priced in, or muse may re-order toward the pure libm
forwards. resweep99 closing and ococ hello still await
the user's own release.
