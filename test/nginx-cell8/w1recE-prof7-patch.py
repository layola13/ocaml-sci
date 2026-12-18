#!/usr/bin/env python3
# Profiling-only (segment E, muse 62097): CLOCK_THREAD_CPUTIME_ID
# sub-phase counters for accept path. Frame 1536; prof slots at
# 1400/1432/1464/1496 (32B each), flag bytes at 1528..1535.
# idx: 0 build, 1 poll0, 2 ready_verify, 3 pollwait_cpu,
#      4 herd_futex_cpu, 5 carry_alloc, 6 recvparse, 7 scan_total
P = "/home/hatch/workspace/ocaml-nginx/ocaml-sci/lib/emit_asm.ml"
src = open(P, encoding="utf-8").read()

def rep(old, new, n=1):
    global src
    c = src.count(old)
    assert c == n, f"anchor count {c} != {n}: {old[:90]!r}"
    src = src.replace(old, new)

def start(slot):
    return f'''      e "    push rax";
      e "    push rcx";
      e "    push r11";
      e "    push rdi";
      e "    push rsi";
      e "    pushfq";
      e "    lea rsi, [rsp+{slot+48}]";
      e "    mov edi, 3";
      e "    mov eax, 228";
      e "    syscall";
      e "    mov rax, [rsp+{slot+48}]";
      e "    imul rax, rax, 1000000000";
      e "    add rax, [rsp+{slot+56}]";
      e "    mov [rsp+{slot+64}], rax";
      e "    popfq";
      e "    pop rsi";
      e "    pop rdi";
      e "    pop r11";
      e "    pop rcx";
      e "    pop rax";'''

def acc(idx, slot, tag):
    return f'''      e "    push rax";
      e "    push rcx";
      e "    push r11";
      e "    push rdi";
      e "    push rsi";
      e "    push rdx";
      e "    pushfq";
      e "    lea rsi, [rsp+{slot+56}]";
      e "    mov edi, 3";
      e "    mov eax, 228";
      e "    syscall";
      e "    mov rax, [rsp+{slot+56}]";
      e "    imul rax, rax, 1000000000";
      e "    add rax, [rsp+{slot+64}]";
      e "    sub rax, [rsp+{slot+72}]";
      e "    cmp rax, 20000000";
      e "    jbe .Lprof_ok_{tag}";
      e "    lea rdx, [rip + sa_prof_anom]";
      e "    lock inc qword ptr [rdx+{idx*64}]";
      e "    jmp .Lprof_done_{tag}";
      e ".Lprof_ok_{tag}:";
      e "    lea rdx, [rip + sa_prof_cyc]";
      e "    lock add [rdx+{idx*64}], rax";
      e "    lea rdx, [rip + sa_prof_n]";
      e "    lock inc qword ptr [rdx+{idx*64}]";
      e ".Lprof_done_{tag}:";
      e "    popfq";
      e "    pop rdx";
      e "    pop rsi";
      e "    pop rdi";
      e "    pop r11";
      e "    pop rcx";
      e "    pop rax";'''

def startf(idx, slot, f, tag):
    return f'''      e "    cmp byte ptr [rsp+{1528+f}], 0";
      e "    jne .Lprof_skip_{tag}";
      e "    mov byte ptr [rsp+{1528+f}], 1";
{start(slot)}
      e ".Lprof_skip_{tag}:";'''

def accf(idx, slot, f, tag):
    return f'''      e "    cmp byte ptr [rsp+{1528+f}], 0";
      e "    je .Lprof_skip_{tag}";
      e "    mov byte ptr [rsp+{1528+f}], 0";
{acc(idx, slot, tag)}
      e ".Lprof_skip_{tag}:";'''

# counters
rep('''  e "sa_hs_scan_token: .skip 256";''',
'''  e "sa_hs_scan_token: .skip 256";
  e "sa_prof_cyc: .skip 512";
  e "sa_prof_n: .skip 512";
  e "sa_prof_anom: .skip 512";''')

# flag init at accept entry (frame not zeroed; garbage flags poison deltas)
rep('''      e "    mov qword ptr [rsp+1392], 0";
      e "    mov rax, rdi";''',
'''      e "    mov qword ptr [rsp+1392], 0";
      e "    mov qword ptr [rsp+1528], 0";
      e "    mov rax, rdi";''')

# scanpool: acc herd (loop-back), start total
rep('''      e ".Lh_acc_scanpool:";''',
'''      e ".Lh_acc_scanpool:";
''' + accf(4, 1432, 4, "herd_sp") + '''
''' + startf(7, 1496, 7, "tot_sp"))

# scanbody: acc pollwait (loop-back), start build
rep('''      e ".Lh_acc_scanbody:";''',
'''      e ".Lh_acc_scanbody:";
''' + accf(3, 1432, 3, "pw_sb") + '''
''' + startf(0, 1400, 0, "build_sb"))

# poll0: acc build, start poll0 before syscall
rep('''      e ".Lh_acc_poll0:";
      e "    cmp r13, 1";
      e "    je .Lh_acc_fresh";
      e "    lea rdi, [rsp+320]";''',
'''      e ".Lh_acc_poll0:";
''' + accf(0, 1400, 0, "build_p0") + '''
      e "    cmp r13, 1";
      e "    je .Lh_acc_fresh";
''' + startf(1, 1432, 1, "poll0_p0") + '''
      e "    lea rdi, [rsp+320]";''')

# ready: acc poll0, start ready
rep('''      e ".Lh_acc_ready:";
      e "    mov r12, 1";''',
'''      e ".Lh_acc_ready:";
''' + accf(1, 1432, 1, "poll0_rd") + '''
''' + startf(2, 1464, 2, "ready_rd") + '''
      e "    mov r12, 1";''')

# readyend: acc ready
rep('''      e ".Lh_acc_readyend:";''',
'''      e ".Lh_acc_readyend:";
''' + accf(2, 1464, 2, "ready_re"))

# claimed: acc build/ready/total, start carry
rep('''      e ".Lh_acc_claimed:";''',
'''      e ".Lh_acc_claimed:";
''' + accf(0, 1400, 0, "build_cl") + '''
''' + accf(2, 1464, 2, "ready_cl") + '''
''' + accf(7, 1496, 7, "tot_cl") + '''
''' + startf(5, 1400, 5, "carry_cl"))

# pollwait: acc poll0, start pollwait
rep('''      e ".Lh_acc_pollwait:";
      e "    lea rdi, [rsp+320]";''',
'''      e ".Lh_acc_pollwait:";
''' + accf(1, 1432, 1, "poll0_pw") + '''
''' + startf(3, 1432, 3, "pw_pw") + '''
      e "    lea rdi, [rsp+320]";''')

# polltimeout: acc pollwait
rep('''      e ".Lh_acc_polltimeout:";''',
'''      e ".Lh_acc_polltimeout:";
''' + accf(3, 1432, 3, "pw_pt"))

# herdwait: start herd before futex setup
rep('''      e ".Lh_acc_herdwait:";''',
'''      e ".Lh_acc_herdwait:";
''' + startf(4, 1432, 4, "herd_hw"))

# herdtimeout: acc herd
rep('''      e ".Lh_acc_herdtimeout:";''',
'''      e ".Lh_acc_herdtimeout:";
''' + accf(4, 1432, 4, "herd_ht"))

# fresh: acc build/poll0/pollwait, start carry (fresh accept+setsockopt)
rep('''      e ".Lh_acc_fresh:";
      e "    mov qword ptr [rsp+248], 0";''',
'''      e ".Lh_acc_fresh:";
''' + accf(0, 1400, 0, "build_fr") + '''
''' + accf(1, 1432, 1, "poll0_fr") + '''
''' + accf(3, 1432, 3, "pw_fr") + '''
''' + startf(5, 1400, 5, "carry_fr") + '''
      e "    mov qword ptr [rsp+248], 0";''')

# accepted: acc total (carry already started at fresh)
rep('''      e ".Lh_acc_accepted:";''',
'''      e ".Lh_acc_accepted:";
''' + accf(7, 1496, 7, "tot_ac"))

# would: acc all scan phases
rep('''      e ".Lh_acc_would:";''',
'''      e ".Lh_acc_would:";
''' + accf(0, 1400, 0, "build_wd") + '''
''' + accf(1, 1432, 1, "poll0_wd") + '''
''' + accf(2, 1464, 2, "ready_wd") + '''
''' + accf(3, 1432, 3, "pw_wd") + '''
''' + accf(7, 1496, 7, "tot_wd"))

# recvloop: acc carry, start recvparse
rep('''      e ".Lh_acc_recvloop:";''',
'''      e ".Lh_acc_recvloop:";
''' + accf(5, 1400, 5, "carry_rl") + '''
''' + startf(6, 1464, 6, "recv_rl"))

# skiplf: acc carry, start recvparse (carry fast path)
rep('''      e ".Lh_acc_skiplf:";''',
'''      e ".Lh_acc_skiplf:";
''' + accf(5, 1400, 5, "carry_sl") + '''
''' + startf(6, 1464, 6, "recv_sl"))

# recvdone: acc recvparse
rep('''      e ".Lh_acc_recvdone:";''',
'''      e ".Lh_acc_recvdone:";
''' + accf(6, 1464, 6, "recv_rd"))

open(P, "w", encoding="utf-8").write(src)
print("prof7 patch applied")
