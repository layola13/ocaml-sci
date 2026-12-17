# Referee borrow/exit-leak GT differential (cell8)

GT arm: /media/vdb/cb-seg94-land/zig-out/bin/sa check on 25027
(/media/vdb/xiaohuoji-work/cell8-gtborrow/). Ours: main.exe check
with SA_STD_PATH=sci-ref. Programs in /tmp on the build VM
(gtborrow_*.sa, join_*.sa, sshkey.sa extracted from test_sci
ssh keyfile src2 with dummy key path/port).

| program | shape | GT | ours (post-fix) |
|---|---|---|---|
| gtborrow_b | internal borrow, caller never releases | MemoryLeak buf | MemoryLeak buf |
| gtborrow_c | extern borrow, caller never releases | MemoryLeak buf | MemoryLeak buf |
| sshkey | allocs borrowed to extern exec, released on success path only | check ok | check ok |
| join_d | alloc+release in one branch, load after join | UseAfterMove | UseAfterMove |
| join_e | alloc before branch, released in one branch, join | PhiStateConflict | PhiStateConflict |
| join_f | alloc in one branch, never released, join+return | MemoryLeak buf | MemoryLeak buf |
| gtborrow_a | internal borrow, caller releases; callee never releases its borrow param | MemoryLeak p (in @f) | check ok |

Fixes priced by this differential:
1. Borrow call args keep caller ownership (GT
   verify_body_arms_call_return.zig: borrow arm is readCheck
   only). The old untrack-on-borrow made the caller's Release a
   codegen no-op (Release owned annotation), leaking slanginx
   dec_u64_into scratch buffers (2x32B + 64B per request).
2. Exit MemoryLeak exempts registers consumed anywhere in the
   function (GT checkExitLeaks consumed_in_function), which is
   what lets sshkey's success-path-only releases pass.

Residual (pre-existing, not introduced by cell8): gtborrow_a —
GT's sa binary traps an unreleased borrow parameter at callee
exit; ours treats borrow params as ephemeral and accepts. The
sci-ref source carries a DEF-1012 exemption for self-origin
borrow params, so the 25027 GT binary and sci-ref source may
differ here; priced as a referee residual for muse, not
claimed as parity.
