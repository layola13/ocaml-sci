#!/usr/bin/env python3
# W1 recovery segment C v2 (muse 61815): replace eventfd
# herd wake with futex wake-one. v1 price counterexample:
# eventfd wakes every herd waiter per claim (c32 ctxt/1k
# 6189 vs B3 4997, cpu 0.2969 vs 0.2597) — the thundering
# herd moved from parked fds to the wakefd and claims
# serialized to one per herd wakeup. Futex FUTEX_WAKE(1)
# wakes exactly one waiter per token release; waiters
# FUTEX_WAIT on token==1 with a 10ms bound (try path then
# returns would_block, mirroring polltimeout).
P = "/home/hatch/workspace/ocaml-nginx/ocaml-sci/lib/emit_asm.ml"
src = open(P, encoding="utf-8").read()

def rep(old, new, n=1):
    global src
    c = src.count(old)
    assert c == n, f"anchor count {c} != {n}: {old[:80]!r}"
    src = src.replace(old, new)

# BSS comment: wake_fd array no longer used; keep token only
rep('''  (* W1 recovery segment C (muse 61815): per-server scan
     token (0 free / 1 held) and herd wake eventfd (fd+1,
     0 = not created yet) *)
  e "sa_hs_scan_token: .skip 256";
  e "sa_hs_wake_fd: .skip 256";''',
'''  (* W1 recovery segment C (muse 61815): per-server scan
     token (0 free / 1 held), futex-waited by herd workers *)
  e "sa_hs_scan_token: .skip 256";''')

# token comment at scanpool
rep('''         herd-wait on listen+wakefd instead of every waiter''',
'''         futex-wait on the token instead of every waiter''')
rep('''         release writes the wakefd so a herd waiter takes''',
'''         release futex-wakes one herd waiter so it takes''')

# herd wait block -> futex wait
old_herd_start = '''      e ".Lh_acc_herdwait:";
      (* segment C herd wait: poll listen + wakefd (created'''
i = src.index(old_herd_start)
j = src.index('''      e ".Lh_acc_herdtimeout:";''')
new_herd = '''      e ".Lh_acc_herdwait:";
      (* segment C herd wait (v2): futex-wait while the
         token is held, 10ms bound. FUTEX_WAIT rechecks
         token==1 in the kernel, so a release racing this
         entry returns EAGAIN instead of sleeping through
         the handoff. Timeout mirrors polltimeout: try
         path returns would_block, plain path retakes.
         Listener readiness needs no waiter wakeup: the
         token holder pollwaits on listen+parked and
         accepts fresh connections itself. *)
      e "    mov rcx, [rsp+240]";
      e "    lea rdi, [rip + sa_hs_scan_token]";
      e "    lea rdi, [rdi+rcx*8]";
      e "    mov qword ptr [rsp+304], 0";
      e "    mov qword ptr [rsp+312], 10000000";
      e "    xor esi, esi";
      e "    mov edx, 1";
      e "    lea r10, [rsp+304]";
      e "    xor r8d, r8d";
      e "    xor r9d, r9d";
      e "    mov eax, 202";
      e "    syscall";
      e "    cmp rax, -110";
      e "    je .Lh_acc_herdtimeout";
      e "    jmp .Lh_acc_scanpool";
'''
src = src[:i] + new_herd + src[j:]

# release blocks -> futex wake one (4 sites, same body)
for site in (1, 2, 3, 4):
    rep(f'''      e "    lea rdx, [rip + sa_hs_wake_fd]";
      e "    mov rax, [rdx+rcx*8]";
      e "    test rax, rax";
      e "    jz .Lh_acc_reldone{site}";
      e "    dec rax";
      e "    mov rdi, rax";
      e "    mov qword ptr [rsp+304], 1";
      e "    lea rsi, [rsp+304]";
      e "    mov edx, 8";
      e "    mov eax, 1";
      e "    syscall";''',
f'''      e "    lea rdi, [rip + sa_hs_scan_token]";
      e "    lea rdi, [rdi+rcx*8]";
      e "    mov esi, 1";
      e "    mov edx, 1";
      e "    xor r10d, r10d";
      e "    xor r8d, r8d";
      e "    xor r9d, r9d";
      e "    mov eax, 202";
      e "    syscall";''')

open(P, "w", encoding="utf-8").write(src)
print("patch2 applied")
