# RESULT-NGINX-CELL3-59527

Cell 3 of the ocaml-sci nginx target (muse 59527): the
slanginx .sla pipeline — slanginx@2f9f8e2 src/main.sla through
the sla frontend to slanginx-main.sa (40605 instructions), then
ocaml-sci check + build-asm + as/ld, verified against
slanginx's own live acceptance suite (scripts/acceptance.sh:
static files, traversal, alt roots, streaming run, reverse
proxy with dead pool, access logs) and GT (sci Zig arm on
25027) for the referee ownership probes. Harness in this
directory: aliasdrop.sa / vecgrow.sa / aliasuse.sa +
run_probes.sh (referee alias ownership), probe_keepalive.py
(three requests on one connection, pipelined empty line).

## Fixes landed in this cell

1. Referee worklist heap dequeue dropped one block
   (Array.blit h 1 h2 0 (n-1)): large functions were verified
   only partially, so releases in dropped blocks were never
   annotated and their frees were emitted unconditionally.
   Fixed to blit from index 0; check now covers all 40605
   instructions.
2. Op results of pointer arithmetic (add p, 0 and friends)
   were bound as plain owned registers, so releasing the
   result freed an interior pointer. Op/Ptr_add results now
   carry interior_ptr + parent + Ptr type when an operand is
   a pointer, exactly like ptr_add; loads of pointer fields
   carry fallible_ty and const-origin loads bind as immutable
   borrows (vtable slots are not owned).
3. Offset-0 alias ownership: struct drops free through an
   add-0 alias (fa = add f, 0; sa_mem_free(^fa); !f) and then
   release the owner. Moving the alias now consumes the
   aliased owner (alias chain walk stops at field loads and
   borrows), and releasing an alias-consumed owner is a
   no-op instead of a double free. Moving a field load does
   not consume the parent (vec grow pattern stays legal);
   using an owner after an alias move traps UseAfterMove.
   Store ^-moves likewise transfer ownership into the field
   (flattener/syntax Store.move); plain stores copy bits.
4. Allocator hardening kept from debugging: .Lsa_alloc pops
   validate heap range + magic + size class and fall back to
   bump on a bad pop; .Lsa_free ignores null, out-of-heap and
   bad-magic pointers (double frees are no-ops). The
   diagnostic 238 double-free trap used to localize the
   ownership bugs was removed before landing. Channel
   counters (_next ids) use lock xadd; the recycled-fd slot
   uses xchg/cmpxchg.
5. Accept loop skips empty lines before the request line
   (RFC 9112): a pipelined request following the previous
   head's trailing CRLF was misparsed and the connection
   starved. Sequential keep-alive verified by
   probe_keepalive.py.

## Differential readings

- slanginx acceptance (ours, slanginx@2f9f8e2 tree):
  PASS 49 / FAIL 0, all four runs (shipped TOML static,
  max_file_bytes streaming run, alt root, reverse proxy).
  Two earlier 48/49 runs each had one load flake (POST 000
  under concurrent test load); serial reruns are 49/0.
- Referee probes vs GT (25027, same .sa): aliasdrop check ok
  both arms, run exit 7 both; vecgrow check ok both, exit 9
  both; aliasuse rejected both (ours UseAfterMove at the
  load, GT MemoryLeak at return — same verdict, trap kind
  differs, see residuals).
- Keep-alive: three sequential requests on one connection
  (200, 200, 404) with pipelined empty lines; GT accept
  design (h01 PollOutcome polls listener + recycled pool +
  wake pipe) answers recycled requests without a new
  connection, matching ours after fix 5.
- Regression: test_sci 456 passed / 0 failed after this
  cell (serial rerun; one /tmp-full run voided);
  cell 1/cell 2 probes covered by test_sci http cells.

## Hark self-checks

1. Differential: acceptance suite is slanginx's own (not
   written against our behavior); referee probes run on GT
   and ours from identical .sa with exit codes compared.
2. Counterexamples: silent acceptance (partial verification
   from the dequeue bug; interior-pointer frees) caught by
   slanginx startup crashes and the 238 trap, each root
   cause fixed in the referee, not patched in emit; false
   rejection (consume-parents overreach trapping vec reuse
   and alias-drop releases) caught by check on
   slanginx-main.sa and narrowed to alias chains;
   mistranslation (double free through add-0 alias)
   reproduced by aliasdrop before the fix (238 trap at
   proxyconf_fill 0x450e5d) and green after.
3. Corpus hygiene: acceptance expectations are slanginx's;
   probe exit codes 7/9 are the probes' own return values,
   confirmed on GT independently.
4. Harness in-repo: this directory (probes + runner +
   keep-alive probe); acceptance runs from the slanginx
   clone at 2f9f8e2 with ./slanginx copied from our build.
5. Claim surface: check coverage (40605 instructions),
   startup (proxy config fill path), static/proxy/streaming
   acceptance runs, keep-alive reuse, alias ownership —
   each has a probe or acceptance cell above.

## Residuals

- aliasuse trap kind: GT rejects with MemoryLeak (agg still
  Active at return; GT does not consume the owner on an
  alias move and its runtime free guard absorbs the second
  free), ours rejects earlier with UseAfterMove. Same
  verdict; no silent acceptance either arm.
- GT full-slanginx differential not run: GT build rejects
  slanginx-main.sa (sa_http_server_try_ready_v2 is not
  declared in GT sa_std; GT build-asm tolerates it but the
  asm link archives libsa_std_asm.a are absent on 25027).
  GT pricing for this cell is probe-level plus GT source
  (h01/h02 recycle design).
- Pipelined requests in a single recv: bytes beyond the
  first request in one accept buffer are not carried into
  the next accept (cell 2 residual, unchanged). Sequential
  keep-alive and pipelined empty lines work.
- Recycled-connection pool is a single slot per server
  (GT pools 64 with poll sweep); a second concurrent
  keep-alive recycle closes the overflow connection.
- Interp arm http surface still diverges (cell 2 residual);
  asm arm is the target per AGENTS.md.
- test_sci tls mtls and acceptance POST each flaked once
  under concurrent load on this 1.5-CPU VM and passed on
  serial rerun; recorded, not hidden.

## Next

Cell 4 candidates: pipelined-request carry-over and a
multi-slot recycled pool (GT h01/h02 parity), then the
websocket v2 surface.

## Addendum (2026-12-17 evening watch round)

Long-run wedge found after the first acceptance pass: with
workers=16 the server answered 15-17 separate-connection
requests, then accepted and closed empty. Root causes, all
in the http server emit path, each reproduced before fixing:

6. sa_hs_req_server slot index wild write: the store used
   rbx*8 after rbx was shifted to slot*32 for the sreq
   stride, writing the server index at slot*256 into
   sa_netx_slots on every accept.
7. Request buffer leak: .Lh_alloc_raw bump-allocates the
   256 KiB accept buffer and never recycles; heap cursor at
   startup is already 10572032 of 16777216, so ~16 requests
   exhausted the heap and accept began failing. Added a
   spinlock-guarded buffer cache (accept pops, req_free
   pushes).
8. Recycled-connection EOF path jumped to fresh accept
   without returning its buffer (counter-instrumented:
   24 cache misses / 38 requests). allocbuf now reuses a
   buffer already held in [rsp+24].
9. try_ready_v2 polled only the listen fd; a recycled
   keep-alive connection with a pending request starved
   until a new connection arrived. It now polls the
   recycled fd first (GT h01 polls listener + pool).
10. sendto in .Lh_send_all lacked MSG_NOSIGNAL; a peer
    close killed the process with SIGPIPE (exit 141).

Readings after fixes 6-10: 200/200 separate-connection
GETs byte-exact, 30/30 keep-alive on one connection,
acceptance PASS 49 / FAIL 0 (acceptance_fixed.log md5
4289158438f20f1e8d8b5f23cb8cb264), test_sci 456 passed /
0 failed (test_sci_cell3_1925.log md5
7912a6f16da5d5ef02fab85c083b2200; one earlier 455/1 run
had a tls mtls openssl client flake, green on rerun).
Residuals: other sendto sites in std net externs still
lack MSG_NOSIGNAL; alloc_raw/fs_alloc bump leaks remain
in non-server paths; accept_v2 blocking mode does not
wake on recycled-conn data during its listen poll.
