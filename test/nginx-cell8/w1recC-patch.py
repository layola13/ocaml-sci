#!/usr/bin/env python3
# W1 recovery segment C (muse 61815): claim ctxt reduction.
# Anti-herd scan token: one worker per server runs the pool
# scan/pollwait tenure; the rest herd-wait on listen+eventfd
# and take the token on release. Cuts redundant 64-slot scans
# and thundering-herd wakeups (B3 price: ctxt/1k 4060-4997
# vs GT 1677-1739 at c8/c32).
import sys

P = "/home/hatch/workspace/ocaml-nginx/ocaml-sci/lib/emit_asm.ml"
src = open(P, encoding="utf-8").read()

def rep(old, new, n=1):
    global src
    c = src.count(old)
    assert c == n, f"anchor count {c} != {n}: {old[:80]!r}"
    src = src.replace(old, new)

# 1. BSS: scan token + wake eventfd arrays (32 servers)
rep('''  e "sa_hs_carry_tot: .skip 512";''',
'''  e "sa_hs_carry_tot: .skip 512";
  (* W1 recovery segment C (muse 61815): per-server scan
     token (0 free / 1 held) and herd wake eventfd (fd+1,
     0 = not created yet) *)
  e "sa_hs_scan_token: .skip 256";
  e "sa_hs_wake_fd: .skip 256";''')

# 2. prologue: token-held flag [rsp+1392] = 0
rep('''      e "    mov qword ptr [rsp+16], -1";
      e "    mov qword ptr [rsp+24], 0";''',
'''      e "    mov qword ptr [rsp+16], -1";
      e "    mov qword ptr [rsp+24], 0";
      e "    mov qword ptr [rsp+1392], 0";''')

# 3. scanpool entry: token try, then scanbody
rep('''      e ".Lh_acc_scanpool:";
      (* W1 recovery segment B step B2 (muse 61685): one''',
'''      e ".Lh_acc_scanpool:";
      (* W1 recovery segment C (muse 61815): anti-herd scan
         token. One worker per server holds the token and
         runs the scan/pollwait tenure below; other workers
         herd-wait on listen+wakefd instead of every waiter
         rescanning the 64-slot pool after each wakeup
         (B3 price: ctxt/1k 4060-4997 vs GT 1677-1739).
         The token is released (flag [rsp+1392]) at claim,
         fresh accept, would_block and fail exits, and the
         release writes the wakefd so a herd waiter takes
         over without a pollwait-timeout stall. Intra-tenure
         loops jump to .Lh_acc_scanbody; serve-phase
         re-entries (recycled EOF) jump here and retake. *)
      e "    mov rcx, [rsp+240]";
      e "    lea rdx, [rip + sa_hs_scan_token]";
      e "    lea rdx, [rdx+rcx*8]";
      e "    xor eax, eax";
      e "    mov r10, 1";
      e "    lock cmpxchg [rdx], r10";
      e "    je .Lh_acc_tokgo";
      e "    jmp .Lh_acc_herdwait";
      e ".Lh_acc_tokgo:";
      e "    mov qword ptr [rsp+1392], 1";
      e ".Lh_acc_scanbody:";
      (* W1 recovery segment B step B2 (muse 61685): one''')

# 4. intra-tenure loops -> scanbody
rep('''      e "    movzx eax, word ptr [rsp+326]";
      e "    test eax, eax";
      e "    jnz .Lh_acc_fresh";
      e "    jmp .Lh_acc_scanpool";''',
'''      e "    movzx eax, word ptr [rsp+326]";
      e "    test eax, eax";
      e "    jnz .Lh_acc_fresh";
      e "    jmp .Lh_acc_scanbody";''')

rep('''      e "    cmp qword ptr [rsp+848], 0";
      e "    jne .Lh_acc_would";
      e "    jmp .Lh_acc_scanpool";''',
'''      e "    cmp qword ptr [rsp+848], 0";
      e "    jne .Lh_acc_would";
      e "    jmp .Lh_acc_scanbody";''')

rep('''      e "    mov eax, 7";
      e "    syscall";
      e "    jmp .Lh_acc_scanpool";
      e ".Lh_acc_tryrescan:";''',
'''      e "    mov eax, 7";
      e "    syscall";
      e "    jmp .Lh_acc_scanbody";
      e ".Lh_acc_tryrescan:";''')

rep('''      e "    jg .Lh_acc_scanpool";
      e "    jmp .Lh_acc_would";''',
'''      e "    jg .Lh_acc_scanbody";
      e "    jmp .Lh_acc_would";''')

# 5. herd wait block, inserted after polltimeout (no fallthrough)
rep('''      e ".Lh_acc_carrytake:";
      (* pipelined carry-over: bytes read past the previous''',
'''      e ".Lh_acc_herdwait:";
      (* segment C herd wait: poll listen + wakefd (created
         lazily, published with cmpxchg; the loser closes
         its copy). Wakefd readable: drain and retake the
         token. Listen-only readable: the holder is about
         to accept; sleep 1ms before retaking so a readable
         listener cannot spin this loop. Timeout mirrors
         polltimeout: try path returns would_block, plain
         path retakes the token. *)
      e "    mov rcx, [rsp+240]";
      e "    lea rdx, [rip + sa_hs_wake_fd]";
      e "    mov rax, [rdx+rcx*8]";
      e "    test rax, rax";
      e "    jnz .Lh_acc_herdbuild";
      e "    xor edi, edi";
      e "    mov esi, 526336";
      e "    mov eax, 290";
      e "    syscall";
      e "    test rax, rax";
      e "    jl .Lh_acc_herdbuild";
      e "    mov rcx, [rsp+240]";
      e "    lea rdx, [rip + sa_hs_wake_fd]";
      e "    lea rdx, [rdx+rcx*8]";
      e "    mov r10, rax";
      e "    inc r10";
      e "    xor eax, eax";
      e "    lock cmpxchg [rdx], r10";
      e "    je .Lh_acc_herdbuild";
      e "    mov rdi, r10";
      e "    dec rdi";
      e "    mov eax, 3";
      e "    syscall";
      e ".Lh_acc_herdbuild:";
      e "    mov rcx, [rsp+240]";
      e "    shl rcx, 4";
      e "    lea rdx, [rip + sa_hs_servers]";
      e "    add rdx, rcx";
      e "    mov rax, [rdx]";
      e "    mov dword ptr [rsp+320], eax";
      e "    mov word ptr [rsp+324], 1";
      e "    mov word ptr [rsp+326], 0";
      e "    mov r13, 1";
      e "    mov rcx, [rsp+240]";
      e "    lea rdx, [rip + sa_hs_wake_fd]";
      e "    mov rax, [rdx+rcx*8]";
      e "    test rax, rax";
      e "    jz .Lh_acc_herdpoll";
      e "    dec rax";
      e "    mov dword ptr [rsp+328], eax";
      e "    mov word ptr [rsp+332], 1";
      e "    mov word ptr [rsp+334], 0";
      e "    mov r13, 2";
      e ".Lh_acc_herdpoll:";
      e "    lea rdi, [rsp+320]";
      e "    mov rsi, r13";
      e "    mov edx, 10";
      e "    mov eax, 7";
      e "    syscall";
      e "    test rax, rax";
      e "    jle .Lh_acc_herdtimeout";
      e "    cmp r13, 2";
      e "    jne .Lh_acc_herdsleep";
      e "    movzx eax, word ptr [rsp+334]";
      e "    test eax, eax";
      e "    jz .Lh_acc_herdsleep";
      e "    mov edi, dword ptr [rsp+328]";
      e "    lea rsi, [rsp+304]";
      e "    mov edx, 8";
      e "    xor eax, eax";
      e "    syscall";
      e "    jmp .Lh_acc_scanpool";
      e ".Lh_acc_herdsleep:";
      e "    mov qword ptr [rsp+304], 0";
      e "    mov qword ptr [rsp+312], 1000000";
      e "    lea rdi, [rsp+304]";
      e "    xor esi, esi";
      e "    mov eax, 35";
      e "    syscall";
      e "    jmp .Lh_acc_scanpool";
      e ".Lh_acc_herdtimeout:";
      e "    cmp qword ptr [rsp+848], 0";
      e "    jne .Lh_acc_would";
      e "    jmp .Lh_acc_scanpool";
      e ".Lh_acc_carrytake:";
      (* pipelined carry-over: bytes read past the previous''')

def release(site):
    return f'''      (* segment C: release scan token, wake herd *)
      e "    cmp qword ptr [rsp+1392], 0";
      e "    je .Lh_acc_reldone{site}";
      e "    mov qword ptr [rsp+1392], 0";
      e "    mov rcx, [rsp+240]";
      e "    lea rdx, [rip + sa_hs_scan_token]";
      e "    mov qword ptr [rdx+rcx*8], 0";
      e "    lea rdx, [rip + sa_hs_wake_fd]";
      e "    mov rax, [rdx+rcx*8]";
      e "    test rax, rax";
      e "    jz .Lh_acc_reldone{site}";
      e "    dec rax";
      e "    mov rdi, rax";
      e "    mov qword ptr [rsp+304], 1";
      e "    lea rsi, [rsp+304]";
      e "    mov edx, 8";
      e "    mov eax, 1";
      e "    syscall";
      e ".Lh_acc_reldone{site}:";'''

# 6. release at claim
rep('''      e ".Lh_acc_claimed:";
      e "    mov rax, [rsp+296]";''',
'''      e ".Lh_acc_claimed:";
''' + release(1) + '''
      e "    mov rax, [rsp+296]";''')

# 7. release at fresh accept (after fd saved to [rsp+16])
rep('''      e ".Lh_acc_accepted:";
      e "    mov [rsp+16], rax";''',
'''      e ".Lh_acc_accepted:";
      e "    mov [rsp+16], rax";
''' + release(2))

# 8. release at would_block return
rep('''      e ".Lh_acc_would:";
      e "    mov eax, 1";''',
'''      e ".Lh_acc_would:";
''' + release(3) + '''
      e "    mov eax, 1";''')

# 9. release at fail return
rep('''      e ".Lh_acc_fail2:";
      e "    mov eax, 2";''',
'''      e ".Lh_acc_fail2:";
''' + release(4) + '''
      e "    mov eax, 2";''')

open(P, "w", encoding="utf-8").write(src)
print("patch applied")
