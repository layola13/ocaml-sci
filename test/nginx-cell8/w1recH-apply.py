#!/usr/bin/env python3
# Segment H1 (muse 62588): cut voluntary ctxt/req in accept herd.
# Token states: 0 free / 1 held / 2 transferred to a woken waiter.
# - herdwait spins briefly (600 pauses) trying 0->1 / 2->1 before futex.
# - release with waiters>0 stores 2 + wakes one (direct handoff, no
#   cmpxchg race against finishing workers); no waiters stores 0.
# - scanpool acquire also tries 2->1.
P = "/home/hatch/workspace/ocaml-nginx/ocaml-sci/lib/emit_asm.ml"
src = open(P, encoding="utf-8").read()

def rep(old, new, n=1):
    global src
    c = src.count(old)
    assert c == n, f"anchor count {c} != {n}: {old[:90]!r}"
    src = src.replace(old, new)

# ---- scanpool acquire: also claim a transferred token
rep('''      e "    xor eax, eax";
      e "    mov r10, 1";
      e "    lock cmpxchg [rdx], r10";
      e "    je .Lh_acc_tokgo";
      e "    jmp .Lh_acc_herdwait";''',
'''      e "    xor eax, eax";
      e "    mov r10, 1";
      e "    lock cmpxchg [rdx], r10";
      e "    je .Lh_acc_tokgo";
      e "    mov eax, 2";
      e "    mov r10, 1";
      e "    lock cmpxchg [rdx], r10";
      e "    je .Lh_acc_tokgo";
      e "    jmp .Lh_acc_herdwait";''')

# ---- herdwait: spin before futex
rep('''      e ".Lh_acc_herdwait:";
      e "    mov rcx, [rsp+240]";
      e "    lea rdx, [rip + sa_hs_herd_waiters]";
      e "    lock inc qword ptr [rdx+rcx*8]";''',
'''      e ".Lh_acc_herdwait:";
      e "    mov rcx, [rsp+240]";
      e "    lea rdx, [rip + sa_hs_herd_waiters]";
      e "    lock inc qword ptr [rdx+rcx*8]";
      (* segment H1 (muse 62588): spin briefly for the token
         before futex-sleeping. Token turnover under load is
         per claim (microseconds), so most handoffs land in
         the spin window and cost no voluntary switch. The
         plain load first avoids cmpxchg cacheline hammering
         while the token is simply held (state 1). States
         0 (free) and 2 (transferred) are claimed by cmpxchg. *)
      e "    mov r11d, 600";
      e ".Lh_acc_herdspin:";
      e "    pause";
      e "    mov rcx, [rsp+240]";
      e "    lea rdx, [rip + sa_hs_scan_token]";
      e "    lea rdx, [rdx+rcx*8]";
      e "    mov rax, [rdx]";
      e "    cmp rax, 1";
      e "    je .Lh_acc_herdspinnext";
      e "    mov r10, 1";
      e "    lock cmpxchg [rdx], r10";
      e "    je .Lh_acc_herdclaim";
      e ".Lh_acc_herdspinnext:";
      e "    dec r11d";
      e "    jnz .Lh_acc_herdspin";
      e "    jmp .Lh_acc_herdfutex";
      e ".Lh_acc_herdclaim:";
      e "    mov rcx, [rsp+240]";
      e "    lea rdx, [rip + sa_hs_herd_waiters]";
      e "    lock dec qword ptr [rdx+rcx*8]";
      e "    jmp .Lh_acc_tokgo";
      e ".Lh_acc_herdfutex:";''')

# ---- release sites 1/2/3: transfer (state 2) when waiters exist
for n in (1, 2, 3):
    rep(f'''      e "    mov qword ptr [rsp+1392], 0";
      e "    mov rcx, [rsp+240]";
      e "    lea rdx, [rip + sa_hs_scan_token]";
      e "    mov qword ptr [rdx+rcx*8], 0";
      e "    lea rdx, [rip + sa_hs_herd_waiters]";
      e "    cmp qword ptr [rdx+rcx*8], 0";
      e "    je .Lh_acc_reldone{n}";''',
f'''      e "    mov qword ptr [rsp+1392], 0";
      e "    mov rcx, [rsp+240]";
      e "    lea rdx, [rip + sa_hs_herd_waiters]";
      e "    cmp qword ptr [rdx+rcx*8], 0";
      e "    je .Lh_acc_relfree{n}";
      e "    lea rdx, [rip + sa_hs_scan_token]";
      e "    mov qword ptr [rdx+rcx*8], 2";''')
    rep(f'''      e "    mov eax, 202";
      e "    syscall";
      e ".Lh_acc_reldone{n}:";''',
f'''      e "    mov eax, 202";
      e "    syscall";
      e "    jmp .Lh_acc_reldone{n}";
      e ".Lh_acc_relfree{n}:";
      e "    lea rdx, [rip + sa_hs_scan_token]";
      e "    mov qword ptr [rdx+rcx*8], 0";
      e ".Lh_acc_reldone{n}:";''')

# ---- release site 4 (fail2): same transfer discipline
rep('''      e "    mov qword ptr [rsp+1392], 0";
      e "    mov rcx, [rsp+240]";
      e "    lea rdx, [rip + sa_hs_scan_token]";
      e "    mov qword ptr [rdx+rcx*8], 0";
      e "    lea rdi, [rip + sa_hs_scan_token]";''',
'''      e "    mov qword ptr [rsp+1392], 0";
      e "    mov rcx, [rsp+240]";
      e "    lea rdx, [rip + sa_hs_herd_waiters]";
      e "    cmp qword ptr [rdx+rcx*8], 0";
      e "    je .Lh_acc_relfree4";
      e "    lea rdx, [rip + sa_hs_scan_token]";
      e "    mov qword ptr [rdx+rcx*8], 2";
      e "    lea rdi, [rip + sa_hs_scan_token]";''')
rep('''      e "    mov eax, 202";
      e "    syscall";
      e ".Lh_acc_reldone4:";''',
'''      e "    mov eax, 202";
      e "    syscall";
      e "    jmp .Lh_acc_reldone4";
      e ".Lh_acc_relfree4:";
      e "    lea rdx, [rip + sa_hs_scan_token]";
      e "    mov qword ptr [rdx+rcx*8], 0";
      e ".Lh_acc_reldone4:";''')

open(P, "w", encoding="utf-8").write(src)
print("H1 patch applied")
