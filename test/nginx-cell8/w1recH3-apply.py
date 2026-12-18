#!/usr/bin/env python3
# Segment H3: replace spinlock ring with lock-free Vyukov ring.
# Producer = token holder only (plain tail stores). Consumers claim
# head by cmpxchg. rq_count becomes a monotonic futex bump word:
# every push and every token release bumps it before waking.
P = "/home/hatch/workspace/ocaml-nginx/ocaml-sci/lib/emit_asm.ml"
src = open(P, encoding="utf-8").read()

def rep(old, new, n=1):
    global src
    c = src.count(old)
    assert c == n, f"anchor count {c} != {n}: {old[:90]!r}"
    src = src.replace(old, new)

def L(*lines):
    return "\n".join(f'      e "{x}";' for x in lines)

rep('''  e "sa_hs_rq_entries: .skip 32768";''',
'''  e "sa_hs_rq_entries: .skip 32768";
  e "sa_hs_rq_seq: .skip 16384";
  e "sa_hs_rq_init: .skip 256";''')

# ---- pop: lock-free ----
old_pop_start = '''      e "    mov rcx, [rsp+240]";
      e "    lea rdx, [rip + sa_hs_rq_lock]";
      e "    lea rdx, [rdx+rcx*8]";
      e ".Lh_acc_rqlock1:";'''
assert src.count(old_pop_start) == 1
i = src.index(old_pop_start)
j = src.index('''      e ".Lh_acc_rqempty:";
      e "    lea rdx, [rip + sa_hs_rq_lock]";
      e "    mov qword ptr [rdx+rcx*8], 0";''')
j_end = j + len('''      e ".Lh_acc_rqempty:";
      e "    lea rdx, [rip + sa_hs_rq_lock]";
      e "    mov qword ptr [rdx+rcx*8], 0";''')
new_pop = L(
 "    mov rcx, [rsp+240]",
 "    lea rdx, [rip + sa_hs_rq_init]",
 "    cmp qword ptr [rdx+rcx*8], 0",
 "    je .Lh_acc_rqempty",
 ".Lh_acc_rqpop:",
 "    mov rcx, [rsp+240]",
 "    lea rdx, [rip + sa_hs_rq_head]",
 "    mov rax, [rdx+rcx*8]",
 "    mov r11, rax",
 "    and r11, 63",
 "    mov r10, rcx",
 "    shl r10, 6",
 "    add r11, r10",
 "    lea rdx, [rip + sa_hs_rq_seq]",
 "    mov r10, [rdx+r11*8]",
 "    lea rdx, [rax+1]",
 "    cmp r10, rdx",
 "    jne .Lh_acc_rqempty",
 "    lea rdx, [rip + sa_hs_rq_head]",
 "    mov rcx, [rsp+240]",
 "    lea rdx, [rdx+rcx*8]",
 "    mov r10, rax",
 "    inc r10",
 "    lock cmpxchg [rdx], r10",
 "    jne .Lh_acc_rqpop",
 "    mov [rsp+1456], rax",
 "    mov r11, rax",
 "    and r11, 63",
 "    shl r11, 4",
 "    mov r10, rcx",
 "    shl r10, 10",
 "    add r11, r10",
 "    lea rdx, [rip + sa_hs_rq_entries]",
 "    add rdx, r11",
 "    mov rax, [rdx]",
 "    mov [rsp+1440], rax",
 "    mov rax, [rdx+8]",
 "    mov [rsp+1448], rax",
 "    mov rax, [rsp+1456]",
 "    mov r11, rax",
 "    and r11, 63",
 "    mov r10, rcx",
 "    shl r10, 6",
 "    add r11, r10",
 "    lea rdx, [rip + sa_hs_rq_seq]",
 "    lea rax, [rax+64]",
 "    mov [rdx+r11*8], rax",
 "    cmp qword ptr [rsp+1448], 0",
 "    je .Lh_acc_rqfresh",
 "    mov rax, [rsp+1440]",
 "    mov [rsp+296], rax",
 "    mov r14, [rsp+1448]",
 "    dec r14",
 "    jmp .Lh_acc_claimed",
 ".Lh_acc_rqfresh:",
 "    mov rax, [rsp+1440]",
 "    jmp .Lh_acc_accepted",
 ".Lh_acc_rqempty:",
)
src = src[:i] + new_pop + src[j_end:]

# ---- push cores B/R/F: lock-free producer ----
for tag in ("B", "R", "F"):
    start = f'''      e "    mov rcx, [rsp+240]";
      e "    lea rdx, [rip + sa_hs_rq_lock]";
      e "    lea rdx, [rdx+rcx*8]";
      e ".Lh_acc_rqlock{tag}:";'''
    assert src.count(start) == 1, tag
    i = src.index(start)
    endmark = f'''      e ".Lh_acc_rqpushdone{tag}:";'''
    j = src.index(endmark, i) + len(endmark)
    new_push = L(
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
     "    mov rax, [rdx+rcx*8]",
     "    mov r11, rax",
     "    and r11, 63",
     "    mov r10, rcx",
     "    shl r10, 6",
     "    add r11, r10",
     "    lea rdx, [rip + sa_hs_rq_seq]",
     "    lea rax, [rax+1]",
     "    mov [rdx+r11*8], rax",
     "    lea rdx, [rip + sa_hs_rq_tail]",
     "    inc qword ptr [rdx+rcx*8]",
     "    lea rdx, [rip + sa_hs_rq_count]",
     "    lock inc qword ptr [rdx+rcx*8]",
     "    lea rdx, [rip + sa_hs_herd_waiters]",
     "    cmp qword ptr [rdx+rcx*8], 0",
     f"    je .Lh_acc_rqpushdone{tag}",
     "    lea rdi, [rip + sa_hs_rq_count]",
     "    lea rdi, [rdi+rcx*8]",
     "    mov esi, 1",
     "    mov edx, 1",
     "    xor r10d, r10d",
     "    xor r8d, r8d",
     "    xor r9d, r9d",
     "    mov eax, 202",
     "    syscall",
     f".Lh_acc_rqpushdone{tag}:",
    )
    src = src[:i] + new_push + src[j:]

# ---- room checks: tail-head < 64 ----
rep('''      e "    mov rcx, [rsp+240]";
      e "    lea rdx, [rip + sa_hs_rq_count]";
      e "    cmp qword ptr [rdx+rcx*8], 64";
      e "    jae .Lh_acc_claimb_repark";''',
'''      e "    mov rcx, [rsp+240]";
      e "    lea rdx, [rip + sa_hs_rq_tail]";
      e "    mov rax, [rdx+rcx*8]";
      e "    lea rdx, [rip + sa_hs_rq_head]";
      e "    sub rax, [rdx+rcx*8]";
      e "    cmp rax, 64";
      e "    jae .Lh_acc_claimb_repark";''')
rep('''      e "    mov rcx, [rsp+240]";
      e "    lea rdx, [rip + sa_hs_rq_count]";
      e "    cmp qword ptr [rdx+rcx*8], 64";
      e "    jae .Lh_acc_ready_repark";''',
'''      e "    mov rcx, [rsp+240]";
      e "    lea rdx, [rip + sa_hs_rq_tail]";
      e "    mov rax, [rdx+rcx*8]";
      e "    lea rdx, [rip + sa_hs_rq_head]";
      e "    sub rax, [rdx+rcx*8]";
      e "    cmp rax, 64";
      e "    jae .Lh_acc_ready_repark";''')
rep('''      e "    mov rcx, [rsp+240]";
      e "    lea rdx, [rip + sa_hs_rq_count]";
      e "    cmp qword ptr [rdx+rcx*8], 64";
      e "    jae .Lh_acc_serveown";''',
'''      e "    mov rcx, [rsp+240]";
      e "    lea rdx, [rip + sa_hs_rq_tail]";
      e "    mov rax, [rdx+rcx*8]";
      e "    lea rdx, [rip + sa_hs_rq_head]";
      e "    sub rax, [rdx+rcx*8]";
      e "    cmp rax, 64";
      e "    jae .Lh_acc_serveown";''')

# ---- pollwait queued check: tail-head > 0 ----
rep('''      e ".Lh_acc_pollwait:";
      e "    mov rcx, [rsp+240]";
      e "    lea rdx, [rip + sa_hs_rq_count]";
      e "    cmp qword ptr [rdx+rcx*8], 0";
      e "    jne .Lh_acc_relpop";''',
'''      e ".Lh_acc_pollwait:";
      e "    mov rcx, [rsp+240]";
      e "    lea rdx, [rip + sa_hs_rq_tail]";
      e "    mov rax, [rdx+rcx*8]";
      e "    lea rdx, [rip + sa_hs_rq_head]";
      e "    sub rax, [rdx+rcx*8]";
      e "    jne .Lh_acc_relpop";''')

# ---- herdwait: snapshot futex on bump word ----
rep('''      e "    mov rcx, [rsp+240]";
      e "    lea rdi, [rip + sa_hs_rq_count]";
      e "    lea rdi, [rdi+rcx*8]";
      e "    mov qword ptr [rsp+304], 0";
      e "    mov qword ptr [rsp+312], 10000000";
      e "    xor esi, esi";
      e "    xor edx, edx";''',
'''      e "    mov rcx, [rsp+240]";
      e "    lea rdi, [rip + sa_hs_rq_count]";
      e "    lea rdi, [rdi+rcx*8]";
      e "    mov eax, [rdi]";
      e "    mov [rsp+1456], eax";
      e "    lea rdx, [rip + sa_hs_rq_tail]";
      e "    mov rax, [rdx+rcx*8]";
      e "    lea rdx, [rip + sa_hs_rq_head]";
      e "    sub rax, [rdx+rcx*8]";
      e "    jne .Lh_acc_herdrescan";
      e "    lea rdx, [rip + sa_hs_scan_token]";
      e "    cmp qword ptr [rdx+rcx*8], 0";
      e "    je .Lh_acc_herdrescan";
      e "    mov rcx, [rsp+240]";
      e "    lea rdi, [rip + sa_hs_rq_count]";
      e "    lea rdi, [rdi+rcx*8]";
      e "    mov edx, [rsp+1456]";
      e "    mov qword ptr [rsp+304], 0";
      e "    mov qword ptr [rsp+312], 10000000";
      e "    xor esi, esi";''')
rep('''      e "    mov rcx, [rsp+240]";
      e "    lea rdx, [rip + sa_hs_rq_count]";
      e "    cmp qword ptr [rdx+rcx*8], 0";
      e "    jne .Lh_acc_scanpool";
      e "    cmp qword ptr [rsp+848], 0";
      e "    jne .Lh_acc_would";
      e "    jmp .Lh_acc_scanpool";''',
'''      e "    cmp rax, -110";
      e "    jne .Lh_acc_scanpool";
      e "    cmp qword ptr [rsp+848], 0";
      e "    jne .Lh_acc_would";
      e "    jmp .Lh_acc_scanpool";''')
rep('''      e "    mov eax, 202";
      e "    syscall";
      e "    mov rcx, [rsp+240]";
      e "    lea rdx, [rip + sa_hs_herd_waiters]";
      e "    lock dec qword ptr [rdx+rcx*8]";
      e "    cmp rax, -110";''',
'''      e "    mov eax, 202";
      e "    syscall";
      e ".Lh_acc_herdrescan:";
      e "    mov rcx, [rsp+240]";
      e "    lea rdx, [rip + sa_hs_herd_waiters]";
      e "    lock dec qword ptr [rdx+rcx*8]";
      e "    cmp rax, -110";''')

# ---- releases: bump futex word before wake (4 sites + serveown + relpop) ----
rep('''      e "    mov qword ptr [rdx+rcx*8], 0";
      e "    lea rdi, [rip + sa_hs_rq_count]";''',
'''      e "    mov qword ptr [rdx+rcx*8], 0";
      e "    lea rdx, [rip + sa_hs_rq_count]";
      e "    lock inc qword ptr [rdx+rcx*8]";
      e "    lea rdi, [rip + sa_hs_rq_count]";''')
for lbl in ("reldone1", "reldone2", "reldone3", "serveown_go", "scanpool"):
    rep(f'''      e "    je .Lh_acc_{lbl}";
      e "    lea rdi, [rip + sa_hs_rq_count]";''',
f'''      e "    je .Lh_acc_{lbl}";
      e "    lea rdx, [rip + sa_hs_rq_count]";
      e "    lock inc qword ptr [rdx+rcx*8]";
      e "    lea rdi, [rip + sa_hs_rq_count]";''')

# ---- tokgo: lazy ring init ----
rep('''      e ".Lh_acc_tokgo:";
      e "    mov qword ptr [rsp+1392], 1";''',
'''      e ".Lh_acc_tokgo:";
      e "    mov qword ptr [rsp+1392], 1";
      e "    mov rcx, [rsp+240]";
      e "    lea rdx, [rip + sa_hs_rq_init]";
      e "    cmp qword ptr [rdx+rcx*8], 0";
      e "    jne .Lh_acc_scanbody";
      e "    xor r11d, r11d";
      e ".Lh_acc_rqinit:";
      e "    mov rcx, [rsp+240]";
      e "    shl rcx, 6";
      e "    add rcx, r11";
      e "    lea rdx, [rip + sa_hs_rq_seq]";
      e "    mov [rdx+rcx*8], r11";
      e "    inc r11";
      e "    cmp r11, 64";
      e "    jb .Lh_acc_rqinit";
      e "    mov rcx, [rsp+240]";
      e "    lea rdx, [rip + sa_hs_rq_init]";
      e "    mov qword ptr [rdx+rcx*8], 1";''')

open(P, "w", encoding="utf-8").write(src)
print("H3 patch applied")
