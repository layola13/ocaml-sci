# RESULT-NGINX-CELL5-RATCHET (supplement to cell5 a95cffc)

Post-landing counterexample found by the watch round: the
cell5 slanginx build dies ~140 s into an idle run. Workers
serve correctly through every probe, then the supervisor
prints "trap intensity limit exceeded" (or the process exits
silently), the main thread zombifies, and requests time out.
GT slanginx survives 180 s idle plus post-idle probes
(25027 gt-idle-2245.log).

## Root cause

Imm-sized stack_alloc emitted `sub rsp, N` per execution and
never restored rsp until the epilogue. slanginx's merged
worker loop executes two stack_alloc 16 per idle iteration
(own + peer try_ready_v2 out-slots, ~1 ms per iteration), so
rsp ratcheted down ~32 KB/s. After ~140 s the slot-0 task
stack descended past sa_task_stacks and its per-iteration
writes overwrote .bss below it: sa_chan_closed[1] became
nonzero with no sa_chan_close call (diagnostic build printed
the select closed=1 store for slot 1 and no chan_close),
the supervisor read a closed results channel, and
serve_merged returned 3. In other runs the same descent
corrupted task state first and the process died silently.
The supervisor's own select stack_allocs ratcheted the main
stack the same way. This predates cell5 (the cell4 baseline
server log shows the same breach); cell5's longer probe
sequences plus idle waits exposed it.

## Fix

emit_asm: Imm-sized stack_alloc now uses a fixed
rbp-relative frame region per dst register (max size across
its allocs, 16-aligned), matching GT frame slots. Dynamic
sizes keep the rsp path. merged_worker now contains only
its frame `sub rsp, 1296`; its four stack_allocs compile to
`lea rax, [rbp-...]`.

## Evidence (own VM, this supplement)

- stackratchet.sa: 3,000,000 loop iterations each executing
  stack_alloc 16 with store/load checks; RATCHET_OK, rc 0
  (pre-fix shape descends 48 MB and crashes).
- slanginx rebuilt (cell5v4 .s byte-identical to the v3
  diagnostic-fix build): multislot 4/4, counter 3/3
  (overflow70 second_ok 70/70), gtdiff 9/9 ALLPASS,
  acceptance 49 PASS / 0 FAIL.
- Idle survival: 240 s idle after probes, process alive
  (Sl, no trap line), post-idle multislot 4/4 and counter
  3/3. Pre-fix builds breached at ~140 s in three runs
  (diag_server.log, diag2.log, diag_fg.log in cell5-run/).
- test_sci: see cell5-testsci-2315.log (456 target).
- GT differential: GT idle 180 s alive (gt-idle-2245.log);
  GT probe readings unchanged (multislot 4/4 identical,
  overflow70 second_ok 22-25/70 vs ours 70/70).

## Hark self-checks

1. Differential: GT arm idle survival + identical probe
   cells; ours now matches GT idle behavior.
2. Counterexamples: idle-death priced by timed idle runs
   (pre-fix breach ~140 s x3, post-fix 240 s alive);
   stackratchet.sa prices the ratchet directly at 3M
   iterations. Silent-acceptance: none (fix changes only
   stack_alloc addressing). False rejection: none observed
   (all probe cells still pass).
3. Corpus hygiene: expected idle behavior taken from GT's
   measured 180 s survival, not from our prior behavior.
4. Harness in-repo: stackratchet.sa + probe_multislot.py +
   probe_cell5_counter.py + probe_gtdiff.py; idle procedure
   is start server, run probes, sleep 240, re-run probes.
5. Claim surface: loop stack_alloc (stackratchet), worker
   idle loop (240 s idle), supervisor select loop (same
   idle run), probe parity (multislot/counter/gtdiff),
   acceptance 49/0.

## Residual

Dynamic (non-Imm) stack_alloc still subtracts from rsp per
execution; a non-Imm stack_alloc inside a hot loop would
still ratchet. No such site exists in slanginx-main.sa
(all 824 stack_allocs are Imm/#def sizes). Recorded for
muse ruling on whether to generalize the fix.
