#!/usr/bin/env python3
# Segment H2 (muse 62588): ready-queue direct dispatch.
# Token holder claims ALL ready fds from one poll snapshot: first
# becomes its own, extras go to a spinlock ring queue (64/server)
# with one futex wake per item. Waiters pop and serve directly,
# never taking a pollwait tenure. Waiters futex-wait on the queue
# count word (10ms bound, try-path would_block preserved).
# Stack: [rsp+1416] own flag, [rsp+1424] own fd, [rsp+1432] own
# slot+1 (0=fresh), [rsp+1440]/[rsp+1448] pop scratch.
P = "/home/hatch/workspace/ocaml-nginx/ocaml-sci/lib/emit_asm.ml"
src = open(P, encoding="utf-8").read()

def rep(old, new, n=1, occ=None):
    global src
    c = src.count(old)
    assert c == n, f"anchor count {c} != {n}: {old[:90]!r}"
    if occ is None:
        src = src.replace(old, new)
    else:
        parts = src.split(old)
        src = old.join(parts[:occ+1]) + new + old.join(parts[occ+1:])

def L(*lines):
    return "\n".join(f'      e "{x}";' for x in lines)

# ---------- globals ----------
rep('''  e "sa_hs_herd_waiters: .skip 256";''',
'''  e "sa_hs_herd_waiters: .skip 256";
  e "sa_hs_rq_lock: .skip 256";
  e "sa_hs_rq_head: .skip 256";
  e "sa_hs_rq_tail: .skip 256";
  e "sa_hs_rq_count: .skip 256";
  e "sa_hs_rq_entries: .skip 32768";''')

# ---------- own flag init ----------
rep('''      e "    mov qword ptr [rsp+24], 0";
      e "    mov qword ptr [rsp+1392], 0";''',
'''      e "    mov qword ptr [rsp+24], 0";
      e "    mov qword ptr [rsp+1392], 0";
      e "    mov qword ptr [rsp+1416], 0";''')

# ---------- scanpool: pop queue before token try ----------
rep('''      e ".Lh_acc_scanpool:";''',
'''      e ".Lh_acc_scanpool:";
      (* segment H2 (muse 62588): pop a queued ready fd before
         contending for the scan token. A popper serves at
         once; it never takes a pollwait tenure. *)
      e "    mov rcx, [rsp+240]";
      e "    lea rdx, [rip + sa_hs_rq_lock]";
      e "    lea rdx, [rdx+rcx*8]";
      e ".Lh_acc_rqlock1:";
      e "    xor eax, eax";
      e "    mov r10, 1";
      e "    lock cmpxchg [rdx], r10";
      e "    je .Lh_acc_rqlocked1";
      e "    pause";
      e "    jmp .Lh_acc_rqlock1";
      e ".Lh_acc_rqlocked1:";
      e "    mov rcx, [rsp+240]";
      e "    lea rdx, [rip + sa_hs_rq_count]";
      e "    cmp qword ptr [rdx+rcx*8], 0";
      e "    je .Lh_acc_rqempty";
      e "    lea rdx, [rip + sa_hs_rq_head]";
      e "    mov rax, [rdx+rcx*8]";
      e "    mov r11, rax";
      e "    and r11, 63";
      e "    shl r11, 4";
      e "    mov r10, rcx";
      e "    shl r10, 10";
      e "    add r11, r10";
      e "    lea rdx, [rip + sa_hs_rq_entries]";
      e "    add rdx, r11";
      e "    mov rax, [rdx]";
      e "    mov [rsp+1440], rax";
      e "    mov rax, [rdx+8]";
      e "    mov [rsp+1448], rax";
      e "    lea rdx, [rip + sa_hs_rq_head]";
      e "    inc qword ptr [rdx+rcx*8]";
      e "    lea rdx, [rip + sa_hs_rq_count]";
      e "    dec qword ptr [rdx+rcx*8]";
      e "    lea rdx, [rip + sa_hs_rq_lock]";
      e "    mov qword ptr [rdx+rcx*8], 0";
      e "    cmp qword ptr [rsp+1448], 0";
      e "    je .Lh_acc_rqfresh";
      e "    mov rax, [rsp+1440]";
      e "    mov [rsp+296], rax";
      e "    mov r14, [rsp+1448]";
      e "    dec r14";
      e "    jmp .Lh_acc_claimed";
      e ".Lh_acc_rqfresh:";
      e "    mov rax, [rsp+1440]";
      e "    jmp .Lh_acc_accepted";
      e ".Lh_acc_rqempty:";
      e "    lea rdx, [rip + sa_hs_rq_lock]";
      e "    mov qword ptr [rdx+rcx*8], 0";''')

# ---------- claimb: route verified claims to gotclaim_b ----------
rep('''      e "    cmp qword ptr [rax+rcx*8], 0";
      e "    jne .Lh_acc_claimed";
      e "    mov rax, [rsp+296]";
      e "    mov dword ptr [rsp+304], eax";
      e "    mov word ptr [rsp+308], 1";
      e "    mov word ptr [rsp+310], 0";
      e "    lea rdi, [rsp+304]";
      e "    mov esi, 1";
      e "    xor edx, edx";
      e "    mov eax, 7";
      e "    syscall";
      e "    test rax, rax";
      e "    jg .Lh_acc_claimed";
      e "    mov rcx, r15";''',
'''      e "    cmp qword ptr [rax+rcx*8], 0";
      e "    jne .Lh_acc_gotclaim_b";
      e "    mov rax, [rsp+296]";
      e "    mov dword ptr [rsp+304], eax";
      e "    mov word ptr [rsp+308], 1";
      e "    mov word ptr [rsp+310], 0";
      e "    lea rdi, [rsp+304]";
      e "    mov esi, 1";
      e "    xor edx, edx";
      e "    mov eax, 7";
      e "    syscall";
      e "    test rax, rax";
      e "    jg .Lh_acc_gotclaim_b";
      e ".Lh_acc_claimb_repark:";
      e "    mov rcx, r15";''', n=2, occ=0)

# ---------- readyloop: route verified claims to gotclaim_r ----------
rep('''      e "    cmp qword ptr [rax+rcx*8], 0";
      e "    jne .Lh_acc_claimed";
      e "    mov rax, [rsp+296]";
      e "    mov dword ptr [rsp+304], eax";
      e "    mov word ptr [rsp+308], 1";
      e "    mov word ptr [rsp+310], 0";
      e "    lea rdi, [rsp+304]";
      e "    mov esi, 1";
      e "    xor edx, edx";
      e "    mov eax, 7";
      e "    syscall";
      e "    test rax, rax";
      e "    jg .Lh_acc_claimed";
      e "    mov rcx, r15";''',
'''      e "    cmp qword ptr [rax+rcx*8], 0";
      e "    jne .Lh_acc_gotclaim_r";
      e "    mov rax, [rsp+296]";
      e "    mov dword ptr [rsp+304], eax";
      e "    mov word ptr [rsp+308], 1";
      e "    mov word ptr [rsp+310], 0";
      e "    lea rdi, [rsp+304]";
      e "    mov esi, 1";
      e "    xor edx, edx";
      e "    mov eax, 7";
      e "    syscall";
      e "    test rax, rax";
      e "    jg .Lh_acc_gotclaim_r";
      e ".Lh_acc_ready_repark:";
      e "    mov rcx, r15";''')

# ---------- poll0: own taken -> zero-timeout harvest ----------
rep('''      e ".Lh_acc_poll0:";
      (* segment E3: single bounded poll; ready exits go
         straight to the ready loop on the same snapshot *)
      e "    cmp r13, 1";
      e "    je .Lh_acc_fresh";
      e "    jmp .Lh_acc_pollwait";''',
'''      e ".Lh_acc_poll0:";
      (* segment E3: single bounded poll; ready exits go
         straight to the ready loop on the same snapshot *)
      e "    cmp qword ptr [rsp+1416], 0";
      e "    jne .Lh_acc_poll0own";
      e "    cmp r13, 1";
      e "    je .Lh_acc_fresh";
      e "    jmp .Lh_acc_pollwait";
      e ".Lh_acc_poll0own:";
      e "    cmp r13, 1";
      e "    je .Lh_acc_fresh";
      e "    lea rdi, [rsp+320]";
      e "    mov rsi, r13";
      e "    xor edx, edx";
      e "    mov eax, 7";
      e "    syscall";
      e "    test rax, rax";
      e "    jg .Lh_acc_ready";
      e "    jmp .Lh_acc_serveown";''')

# ---------- readyend: own taken -> serve own ----------
rep('''      e ".Lh_acc_readyend:";
      e "    movzx eax, word ptr [rsp+326]";
      e "    test eax, eax";
      e "    jnz .Lh_acc_fresh";
      e "    jmp .Lh_acc_pollwait";''',
'''      e ".Lh_acc_readyend:";
      e "    movzx eax, word ptr [rsp+326]";
      e "    test eax, eax";
      e "    jnz .Lh_acc_fresh";
      e "    cmp qword ptr [rsp+1416], 0";
      e "    jne .Lh_acc_serveown";
      e "    jmp .Lh_acc_pollwait";''')

# ---------- pollwait: queued work -> release + pop ----------
rep('''      e ".Lh_acc_pollwait:";
      e "    lea rdi, [rsp+320]";''',
'''      e ".Lh_acc_pollwait:";
      e "    mov rcx, [rsp+240]";
      e "    lea rdx, [rip + sa_hs_rq_count]";
      e "    cmp qword ptr [rdx+rcx*8], 0";
      e "    jne .Lh_acc_relpop";
      e "    lea rdi, [rsp+320]";''')

# ---------- herdwait: futex-wait on queue count ----------
rep('''      e "    mov rcx, [rsp+240]";
      e "    lea rdi, [rip + sa_hs_scan_token]";
      e "    lea rdi, [rdi+rcx*8]";
      e "    mov qword ptr [rsp+304], 0";
      e "    mov qword ptr [rsp+312], 10000000";
      e "    xor esi, esi";
      e "    mov edx, 1";''',
'''      e "    mov rcx, [rsp+240]";
      e "    lea rdi, [rip + sa_hs_rq_count]";
      e "    lea rdi, [rdi+rcx*8]";
      e "    mov qword ptr [rsp+304], 0";
      e "    mov qword ptr [rsp+312], 10000000";
      e "    xor esi, esi";
      e "    xor edx, edx";''')
rep('''      e "    cmp rax, -110";
      e "    je .Lh_acc_herdtimeout";
      e "    jmp .Lh_acc_scanpool";
      e ".Lh_acc_herdtimeout:";
      e "    cmp qword ptr [rsp+848], 0";
      e "    jne .Lh_acc_would";
      e "    jmp .Lh_acc_scanpool";''',
'''      e "    mov rcx, [rsp+240]";
      e "    lea rdx, [rip + sa_hs_rq_count]";
      e "    cmp qword ptr [rdx+rcx*8], 0";
      e "    jne .Lh_acc_scanpool";
      e "    cmp qword ptr [rsp+848], 0";
      e "    jne .Lh_acc_would";
      e "    jmp .Lh_acc_scanpool";''')

# ---------- release sites: wake queue count, not token ----------
rep('''      e "    lea rdi, [rip + sa_hs_scan_token]";
      e "    lea rdi, [rdi+rcx*8]";''',
'''      e "    lea rdi, [rip + sa_hs_rq_count]";
      e "    lea rdi, [rdi+rcx*8]";''', n=4)

# ---------- fresh: room check + accept loop ----------
rep('''      e "    jns .Lh_acc_accepted";
      e "    cmp rax, -11";
      e "    jne .Lh_acc_fail2";''',
'''      e "    jns .Lh_acc_freshgot";
      e "    cmp rax, -11";
      e "    jne .Lh_acc_fresherr";
      e "    cmp qword ptr [rsp+1416], 0";
      e "    jne .Lh_acc_serveown";''')
rep('''      e ".Lh_acc_fresh:";''',
'''      e ".Lh_acc_fresh:";
      e "    cmp qword ptr [rsp+1416], 0";
      e "    je .Lh_acc_freshgo";
      e "    mov rcx, [rsp+240]";
      e "    lea rdx, [rip + sa_hs_rq_count]";
      e "    cmp qword ptr [rdx+rcx*8], 64";
      e "    jae .Lh_acc_serveown";
      e ".Lh_acc_freshgo:";''')

# ---------- new blocks before .Lh_acc_claimed ----------
push_core = L(
 "    mov rcx, [rsp+240]",
 "    lea rdx, [rip + sa_hs_rq_lock]",
 "    lea rdx, [rdx+rcx*8]",
 ".Lh_acc_rqlockP:",
 "    xor eax, eax",
 "    mov r10, 1",
 "    lock cmpxchg [rdx], r10",
 "    je .Lh_acc_rqlockedP",
 "    pause",
 "    jmp .Lh_acc_rqlockP",
 ".Lh_acc_rqlockedP:",
 "    mov rcx, [rsp+240]",
 "    lea rdx, [rip + sa_hs_rq_tail]",
 "    mov rax, [rdx+rcx*8]",
 "    mov r11, rax",
 "    and r11, 63",
 "    shl r11, 4",
 "    mov r10, rcx",
 "    shl r10, 10",
 "    add r11, r10",
 "    lea rdx, [rip + sa_hs_rq_entries]",
 "    add rdx, r11",
 "    mov rax, [rsp+1440]",
 "    mov [rdx], rax",
 "    mov rax, [rsp+1448]",
 "    mov [rdx+8], rax",
 "    lea rdx, [rip + sa_hs_rq_tail]",
 "    inc qword ptr [rdx+rcx*8]",
 "    lea rdx, [rip + sa_hs_rq_count]",
 "    inc qword ptr [rdx+rcx*8]",
 "    lea rdx, [rip + sa_hs_rq_lock]",
 "    mov qword ptr [rdx+rcx*8], 0",
 "    lea rdx, [rip + sa_hs_herd_waiters]",
 "    cmp qword ptr [rdx+rcx*8], 0",
 "    je .Lh_acc_rqpushdone",
 "    lea rdi, [rip + sa_hs_rq_count]",
 "    lea rdi, [rdi+rcx*8]",
 "    mov esi, 1",
 "    mov edx, 1",
 "    xor r10d, r10d",
 "    xor r8d, r8d",
 "    xor r9d, r9d",
 "    mov eax, 202",
 "    syscall",
 ".Lh_acc_rqpushdone:",
 "    jmp [rsp+1456]",
)
# NOTE: indirect jmp through stack slot is not valid NASM-style here;
# instead duplicate push core per call site with explicit return jumps.
push_core = push_core.replace('      e "    jmp [rsp+1456]";', '')

gotclaim_b = L(
 ".Lh_acc_gotclaim_b:",
 "    cmp qword ptr [rsp+1416], 0",
 "    jne .Lh_acc_qpush_b",
 "    mov qword ptr [rsp+1416], 1",
 "    mov rax, [rsp+296]",
 "    mov [rsp+1424], rax",
 "    lea rax, [r14+1]",
 "    mov [rsp+1432], rax",
 "    jmp .Lh_acc_buildnext",
 ".Lh_acc_qpush_b:",
 "    mov rcx, [rsp+240]",
 "    lea rdx, [rip + sa_hs_rq_count]",
 "    cmp qword ptr [rdx+rcx*8], 64",
 "    jae .Lh_acc_claimb_repark",
 "    mov rax, [rsp+296]",
 "    mov [rsp+1440], rax",
 "    lea rax, [r14+1]",
 "    mov [rsp+1448], rax",
) + "\n" + push_core.replace(".Lh_acc_rqlockP", ".Lh_acc_rqlockB").replace(".Lh_acc_rqlockedP", ".Lh_acc_rqlockedB").replace(".Lh_acc_rqpushdone", ".Lh_acc_rqpushdoneB") + "\n" + L("    jmp .Lh_acc_buildnext")

gotclaim_r = L(
 ".Lh_acc_gotclaim_r:",
 "    cmp qword ptr [rsp+1416], 0",
 "    jne .Lh_acc_qpush_r",
 "    mov qword ptr [rsp+1416], 1",
 "    mov rax, [rsp+296]",
 "    mov [rsp+1424], rax",
 "    lea rax, [r14+1]",
 "    mov [rsp+1432], rax",
 "    jmp .Lh_acc_readynext",
 ".Lh_acc_qpush_r:",
 "    mov rcx, [rsp+240]",
 "    lea rdx, [rip + sa_hs_rq_count]",
 "    cmp qword ptr [rdx+rcx*8], 64",
 "    jae .Lh_acc_ready_repark",
 "    mov rax, [rsp+296]",
 "    mov [rsp+1440], rax",
 "    lea rax, [r14+1]",
 "    mov [rsp+1448], rax",
) + "\n" + push_core.replace(".Lh_acc_rqlockP", ".Lh_acc_rqlockR").replace(".Lh_acc_rqlockedP", ".Lh_acc_rqlockedR").replace(".Lh_acc_rqpushdone", ".Lh_acc_rqpushdoneR") + "\n" + L("    jmp .Lh_acc_readynext")

freshgot = L(
 ".Lh_acc_freshgot:",
 "    cmp qword ptr [rsp+1416], 0",
 "    jne .Lh_acc_freshq",
 "    mov qword ptr [rsp+1416], 1",
 "    mov [rsp+1424], rax",
 "    mov qword ptr [rsp+1432], 0",
 "    jmp .Lh_acc_fresh",
 ".Lh_acc_freshq:",
 "    mov [rsp+1440], rax",
 "    mov qword ptr [rsp+1448], 0",
) + "\n" + push_core.replace(".Lh_acc_rqlockP", ".Lh_acc_rqlockF").replace(".Lh_acc_rqlockedP", ".Lh_acc_rqlockedF").replace(".Lh_acc_rqpushdone", ".Lh_acc_rqpushdoneF") + "\n" + L(
 "    jmp .Lh_acc_fresh",
 ".Lh_acc_fresherr:",
 "    cmp qword ptr [rsp+1416], 0",
 "    jne .Lh_acc_serveown",
 "    jmp .Lh_acc_fail2",
)

serveown = L(
 ".Lh_acc_serveown:",
 "    cmp qword ptr [rsp+1392], 0",
 "    je .Lh_acc_serveown_go",
 "    mov qword ptr [rsp+1392], 0",
 "    mov rcx, [rsp+240]",
 "    lea rdx, [rip + sa_hs_scan_token]",
 "    mov qword ptr [rdx+rcx*8], 0",
 "    lea rdx, [rip + sa_hs_herd_waiters]",
 "    cmp qword ptr [rdx+rcx*8], 0",
 "    je .Lh_acc_serveown_go",
 "    lea rdi, [rip + sa_hs_rq_count]",
 "    lea rdi, [rdi+rcx*8]",
 "    mov esi, 1",
 "    mov edx, 1",
 "    xor r10d, r10d",
 "    xor r8d, r8d",
 "    xor r9d, r9d",
 "    mov eax, 202",
 "    syscall",
 ".Lh_acc_serveown_go:",
 "    cmp qword ptr [rsp+1432], 0",
 "    je .Lh_acc_serveown_fresh",
 "    mov rax, [rsp+1424]",
 "    mov [rsp+296], rax",
 "    mov r14, [rsp+1432]",
 "    dec r14",
 "    jmp .Lh_acc_claimed",
 ".Lh_acc_serveown_fresh:",
 "    mov rax, [rsp+1424]",
 "    jmp .Lh_acc_accepted",
 ".Lh_acc_relpop:",
 "    cmp qword ptr [rsp+1392], 0",
 "    je .Lh_acc_scanpool",
 "    mov qword ptr [rsp+1392], 0",
 "    mov rcx, [rsp+240]",
 "    lea rdx, [rip + sa_hs_scan_token]",
 "    mov qword ptr [rdx+rcx*8], 0",
 "    lea rdx, [rip + sa_hs_herd_waiters]",
 "    cmp qword ptr [rdx+rcx*8], 0",
 "    je .Lh_acc_scanpool",
 "    lea rdi, [rip + sa_hs_rq_count]",
 "    lea rdi, [rdi+rcx*8]",
 "    mov esi, 1",
 "    mov edx, 1",
 "    xor r10d, r10d",
 "    xor r8d, r8d",
 "    xor r9d, r9d",
 "    mov eax, 202",
 "    syscall",
 "    jmp .Lh_acc_scanpool",
)

rep('''      e ".Lh_acc_claimed:";''',
    gotclaim_b + "\n" + gotclaim_r + "\n" + freshgot + "\n" + serveown + '''
      e ".Lh_acc_claimed:";''')

open(P, "w", encoding="utf-8").write(src)
print("H2 patch applied")
