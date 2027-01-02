# ruili-sart segment37 RESULT (2027-01-02)

Acceptance freeze: full 478 rerun + ococ194
units373 clean rebuild. Base b1574af9 (seg36),
no code change. Artifacts
~/workspace/rattle-refactor/seg37-out/.

## Compiler

Cold build rattle+.rti 17/17 rc0 3.832s,
bin 11,697,248B sha256 6543a8d2...
hello/fib/vtable C 10,115/11,920/12,497B
(same as seg36), cc+run rc0.

## Full 478 (same calibre as seg29, 3 slices)

| cat | seg29 | seg37 |
|---|---|---|
| match | 355 | 355 |
| both_reject | 115 | 115 |
| cc_fail_sart | 0 | 0 |
| mismatch | 1 | 1 |
| ocaml_reject_sart_run | 0 | 0 |
| timeout_both | 4 | 4 |
| timeout_ocaml | 3 | 3 |
| silent | 0 | 0 |

Identical to seg29 item for item: mismatch is
http2settings_src 9457cd26d3 calibre diff
(sart true impl rc0, OCaml weak stub rc233);
timeout_both = m design loop + 3 ssh server_src;
timeout_ocaml = httpasync/httpfetch oracle
timing + rsakeygen flaky window. No unclassified
differential. Slices 39.5/46.4/37.7s.

## ococ194 clean rebuild (no cached .o)

Fresh seg37-out/units (asserted empty of .c/.o),
provider+weak-state:
- build-c 373/373 bad0, wall 291.8s (4 parallel),
  C total 626,703,363B, child maxrss 72MB.
- cc -O0 -w 373/373 bad0, wall 317.5s
  (2 parallel, memory-capped), .o total
  301,490,224B, child maxrss 406MB.
- Link cc -O0 -w units/*.o -lm -lpthread -ldl
  -lssl -lcrypto rc0 6.7s, bin 278,308,832B
  (same size as seg36 relink).
- Total clean rebuild ~616s wall.

## Command matrix (fresh isolated HOME, /dev/null)

| cmd | rc | stdout | stderr |
|---|---|---|---|
| --version | 0 | 16B opencode v2.6.6 | 0 |
| --help | 0 | 2,741B | 0 |
| no-args | 0 | 0 | 585B |
| models | 0 | 344B model list | 0 |

opencode.db created 458,752B. All four rc0 on
clean-rebuilt binary, matching seg36 relink
readings. Deeper commands (run/serve/session)
untested. Freeze point: b1574af9 + this RESULT.
