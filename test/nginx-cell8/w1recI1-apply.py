#!/usr/bin/env python3
# Segment I1 (muse 62921): poll-density reduction on accept path.
# 1. recv-first: recycled claims recv(MSG_DONTWAIT) before poll-probe;
#    poll only on EAGAIN (50ms try / 30s plain bound unchanged).
# 2. sv2 try path: merge poll0 + pbwait into one poll(min(ms,50))
#    after task settle; plain path unchanged.
# 3. sv2 build: iterate parked bitmap bits instead of 64-slot scan.
P = "/home/hatch/workspace/ocaml-nginx/ocaml-sci/lib/emit_asm.ml"
src = open(P, encoding="utf-8").read()

def rep(old, new, n=1):
    global src
    c = src.count(old)
    assert c == n, f"anchor count {c} != {n}: {old[:110]!r}"
    src = src.replace(old, new)

# ---- 1. recv-first ----
rep('''      e ".Lh_acc_recvloop:";
      e "    mov rax, [rsp+32]";
      e "    cmp rax, 253952";
      e "    jae .Lh_acc_recvdone";
      (* poll-probe bound for recycled claims (see claim
         site): poll 50ms (try) / 30s (plain) before recv;
         timeout takes the same .Lh_acc_eof path an
         RCVTIMEO expiry took *)
      e "    cmp qword ptr [rsp+248], 1";
      e "    jne .Lh_acc_recvgo";
      e "    mov rax, [rsp+16]";
      e "    mov dword ptr [rsp+304], eax";
      e "    mov word ptr [rsp+308], 1";
      e "    mov word ptr [rsp+310], 0";
      e "    lea rdi, [rsp+304]";
      e "    mov esi, 1";
      e "    mov edx, 30000";
      e "    cmp qword ptr [rsp+848], 0";
      e "    je .Lh_acc_probe";
      e "    mov edx, 50";
      e ".Lh_acc_probe:";
      e "    mov eax, 7";
      e "    syscall";
      e "    test rax, rax";
      e "    jle .Lh_acc_eof";
      e "    movzx eax, word ptr [rsp+310]";
      e "    test eax, 25";
      e "    jz .Lh_acc_recvloop";''',
'''      e ".Lh_acc_recvloop:";
      e "    mov rax, [rsp+32]";
      e "    cmp rax, 253952";
      e "    jae .Lh_acc_recvdone";
      (* segment I1 (muse 62921): recv-first. A recycled
         claim recvs with MSG_DONTWAIT at once; the poll
         probe (50ms try / 30s plain, same bound and same
         .Lh_acc_eof timeout path as before) runs only on
         EAGAIN in .Lh_acc_eagain. The ready case (the hot
         path) drops one poll syscall per recv. *)''')

rep('''      e ".Lh_acc_eagain:";
      (* MSG_DONTWAIT raced the poll probe: re-probe instead
         of treating it as EOF; the fresh path never sets
         DONTWAIT, so its EAGAIN still means RCVTIMEO expiry *)
      e "    cmp qword ptr [rsp+248], 1";
      e "    je .Lh_acc_recvloop";
      e "    jmp .Lh_acc_eof";''',
'''      e ".Lh_acc_eagain:";
      (* segment I1: EAGAIN on a recycled claim enters the
         poll probe; readiness retries the recv, timeout
         takes .Lh_acc_eof. The fresh path never sets
         DONTWAIT, so its EAGAIN still means RCVTIMEO
         expiry. *)
      e "    cmp qword ptr [rsp+248], 1";
      e "    jne .Lh_acc_eof";
      e ".Lh_acc_probe:";
      e "    mov rax, [rsp+16]";
      e "    mov dword ptr [rsp+304], eax";
      e "    mov word ptr [rsp+308], 1";
      e "    mov word ptr [rsp+310], 0";
      e "    lea rdi, [rsp+304]";
      e "    mov esi, 1";
      e "    mov edx, 30000";
      e "    cmp qword ptr [rsp+848], 0";
      e "    je .Lh_acc_probe_go";
      e "    mov edx, 50";
      e ".Lh_acc_probe_go:";
      e "    mov eax, 7";
      e "    syscall";
      e "    test rax, rax";
      e "    jle .Lh_acc_eof";
      e "    movzx eax, word ptr [rsp+310]";
      e "    test eax, 25";
      e "    jz .Lh_acc_probe";
      e "    jmp .Lh_acc_recvgo";''')

# ---- 2+3. sv2 bitmap build + poll merge ----
rep('''      e "    mov r10, 1";
      e "    xor r8d, r8d";
      e ".Lsv2_acc_build:";
      e "    cmp r8, 64";
      e "    jae .Lsv2_acc_poll0";
      e "    mov rcx, r9";
      e "    add rcx, r8";''',
'''      e "    mov r10, 1";
      (* segment I1 (muse 62921): iterate parked bitmap
         bits instead of all 64 slots, mirroring the
         accept-body build. A stale bit (slot claimed or
         mid-park) reads recycled <= 0 and is skipped;
         the claimer serves that fd. *)
      e "    mov rcx, r9";
      e "    shr rcx, 6";
      e "    lea rdx, [rip + sa_hs_parked_bitmap]";
      e "    mov rax, [rdx+rcx*8]";
      e "    mov [rsp+536], rax";
      e ".Lsv2_acc_build:";
      e "    mov rax, [rsp+536]";
      e "    test rax, rax";
      e "    jz .Lsv2_acc_poll0";
      e "    bsf rcx, rax";
      e "    mov r8, rcx";
      e "    mov rax, 1";
      e "    shl rax, cl";
      e "    not rax";
      e "    and [rsp+536], rax";
      e "    mov rcx, r9";
      e "    add rcx, r8";''')

rep('''      e "    lea rdi, [rsp+16]";
      e "    mov rsi, r10";
      e "    xor edx, edx";
      e "    mov eax, 7";
      e "    syscall";
      e "    test rax, rax";
      e "    jg .Lsv2_acc_go";
      e "    cmp r14, 1";
      e "    jne .Lsv2_acc_listenonly";
      e ".Lsv2_acc_pbwait:";''',
'''      (* segment I1: the try path takes one poll with the
         pbwait bound directly; poll(timeout) returns at
         once when ready, so the separate zero-timeout
         poll0 is redundant there. Task settle is marked
         before the poll exactly as pbwait did (settle is
         once-only; the worker is executing either way).
         The plain path keeps poll0 + listenonly. *)
      e "    cmp r14, 1";
      e "    je .Lsv2_acc_pbwait";
      e "    lea rdi, [rsp+16]";
      e "    mov rsi, r10";
      e "    xor edx, edx";
      e "    mov eax, 7";
      e "    syscall";
      e "    test rax, rax";
      e "    jg .Lsv2_acc_go";
      e "    jmp .Lsv2_acc_listenonly";
      e ".Lsv2_acc_pbwait:";''')

open(P, "w", encoding="utf-8").write(src)
print("I1 patch applied")
