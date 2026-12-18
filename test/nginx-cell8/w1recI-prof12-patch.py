#!/usr/bin/env python3
# Profiling-only (segment I, muse 62921): prof12 scan/try_ready/header/free.
# rdtsc: 0 qclaim 1 sv2_build 2 sv2_poll0sys 3 sv2_preaccept 4 get_header
#        5 req_free 6 acc_scanbody_build 7 acc_readyloop
# counters (n only): 8 scanpool 9 acc_build_iter 10 acc_ready_iter 11 herdwait
#        12 pollwait 13 sv2_build_iter 14 sv2_entries 15 qclaim_iter
P = "/home/hatch/workspace/ocaml-nginx/ocaml-sci/lib/emit_asm.ml"
src = open(P, encoding="utf-8").read()
_uid = [0]

def rep(old, new, n=1):
    global src
    c = src.count(old)
    assert c == n, f"anchor count {c} != {n}: {old[:100]!r}"
    src = src.replace(old, new)

def start(idx, base):
    off = base + idx * 8 + 24
    return f'''      e "    push rax";
      e "    push rcx";
      e "    push rdx";
      e "    rdtsc";
      e "    shl rdx, 32";
      e "    or rax, rdx";
      e "    mov [rsp+{off}], rax";
      e "    pop rdx";
      e "    pop rcx";
      e "    pop rax";'''

def accz(idx, base):
    _uid[0] += 1
    u = _uid[0]
    off = base + idx * 8 + 40
    return f'''      e "    push rax";
      e "    push rcx";
      e "    push rdx";
      e "    push r11";
      e "    push r9";
      e "    mov r11, [rsp+{off}]";
      e "    test r11, r11";
      e "    jz .Lp12skip{u}";
      e "    mov qword ptr [rsp+{off}], 0";
      e "    rdtsc";
      e "    shl rdx, 32";
      e "    or rax, rdx";
      e "    sub rax, r11";
      e "    lea r11, [rip + sa_prof_cyc]";
      e "    add [r11+{idx*64}], rax";
      e "    lea r11, [rip + sa_prof_n]";
      e "    inc qword ptr [r11+{idx*64}]";
      e ".Lp12skip{u}:";
      e "    pop r9";
      e "    pop r11";
      e "    pop rdx";
      e "    pop rcx";
      e "    pop rax";'''

def cnt(idx):
    return f'''      e "    push r11";
      e "    lea r11, [rip + sa_prof_n]";
      e "    inc qword ptr [r11+{idx*64}]";
      e "    pop r11";'''

rep('''  e "sa_hs_scan_token: .skip 256";''', '''  e "sa_hs_scan_token: .skip 256";
  e "sa_prof_cyc: .skip 1024";
  e "sa_prof_n: .skip 1024";''')

AB = 1472
rep('''      e "    sub rsp, 1536";
      e "    mov [rsp+848], rdx";''', '''      e "    sub rsp, 1600";
      e "    mov [rsp+848], rdx";''')
rep('''      e "    add rsp, 1536";''', '''      e "    add rsp, 1600";''', n=3)

rep('''      e ".Lh_acc_scanpool:";''', '''      e ".Lh_acc_scanpool:";
''' + cnt(8))
rep('''      e ".Lh_acc_scanbody:";''', '''      e ".Lh_acc_scanbody:";
''' + start(6, AB))
rep('''      e ".Lh_acc_build:";''', '''      e ".Lh_acc_build:";
''' + cnt(9))
rep('''      e ".Lh_acc_poll0:";''', '''      e ".Lh_acc_poll0:";
''' + accz(6, AB))
rep('''      e ".Lh_acc_gotclaim_b:";''', '''      e ".Lh_acc_gotclaim_b:";
''' + accz(6, AB))
rep('''      e ".Lh_acc_ready:";''', '''      e ".Lh_acc_ready:";
''' + start(7, AB))
rep('''      e ".Lh_acc_readyloop:";''', '''      e ".Lh_acc_readyloop:";
''' + cnt(10))
rep('''      e ".Lh_acc_readyend:";''', '''      e ".Lh_acc_readyend:";
''' + accz(7, AB))
rep('''      e ".Lh_acc_gotclaim_r:";''', '''      e ".Lh_acc_gotclaim_r:";
''' + accz(7, AB))
rep('''      e ".Lh_acc_serveown:";''', '''      e ".Lh_acc_serveown:";
''' + accz(6, AB) + '''
''' + accz(7, AB))
rep('''      e ".Lh_acc_herdwait:";''', '''      e ".Lh_acc_herdwait:";
''' + cnt(11))
rep('''      e ".Lh_acc_pollwait:";''', '''      e ".Lh_acc_pollwait:";
''' + cnt(12))
rep('''      e ".Lh_acc_store2:";''', '''      e ".Lh_acc_store2:";
''' + start(0, AB))
rep('''      e ".Lh_acc_qclaim:";''', '''      e ".Lh_acc_qclaim:";
''' + cnt(15))
rep('''      e ".Lh_acc_qgot:";''', '''      e ".Lh_acc_qgot:";
''' + accz(0, AB))

# get_header frame 32->48 base 32
rep('''      e "sa_http_server_req_get_header:";
      e "    push rbx";
      e "    push r12";
      e "    push r13";
      e "    push r14";
      e "    push r15";
      e "    sub rsp, 32";''', '''      e "sa_http_server_req_get_header:";
      e "    push rbx";
      e "    push r12";
      e "    push r13";
      e "    push r14";
      e "    push r15";
      e "    sub rsp, 48";
''' + start(4, 32))
rep('''      e "    xor eax, eax";
      e "    add rsp, 32";
      e "    pop r15";
      e "    pop r14";
      e "    pop r13";
      e "    pop r12";
      e "    pop rbx";
      e "    ret";
      e ".Lh_sgh_fail:";
      e "    mov eax, 2";
      e "    add rsp, 32";''', '''      e "    xor eax, eax";
''' + accz(4, 32) + '''
      e "    add rsp, 48";
      e "    pop r15";
      e "    pop r14";
      e "    pop r13";
      e "    pop r12";
      e "    pop rbx";
      e "    ret";
      e ".Lh_sgh_fail:";
      e "    mov eax, 2";
''' + accz(4, 32) + '''
      e "    add rsp, 48";''')

# req_free frame 32->48 base 32
rep('''      e "sa_http_server_req_free:";
      e "    push rbx";
      e "    push r12";
      e "    push r13";
      e "    push r14";
      e "    sub rsp, 32";''', '''      e "sa_http_server_req_free:";
      e "    push rbx";
      e "    push r12";
      e "    push r13";
      e "    push r14";
      e "    sub rsp, 48";
''' + start(5, 32))
rep('''      e ".Lh_rf_out:";
      e "    add rsp, 32";''', '''      e ".Lh_rf_out:";
''' + accz(5, 32) + '''
      e "    add rsp, 48";''')

# sv2 frame 544->608 base 544
SB = 544
rep('''      e "    sub rsp, 544";
      e "    mov rbx, rdi";''', '''      e "    sub rsp, 608";
      e "    mov rbx, rdi";''')
rep('''      e "    add rsp, 544";''', '''      e "    add rsp, 608";''')
rep('''      e "    mov r14, rcx";
      e "    test r13, r13";''', '''      e "    mov r14, rcx";
''' + cnt(14) + '''
''' + start(3, SB) + '''
      e "    test r13, r13";''')
rep('''      e "    mov r10, 1";
      e "    xor r8d, r8d";
      e ".Lsv2_acc_build:";''', '''      e "    mov r10, 1";
      e "    xor r8d, r8d";
''' + start(1, SB) + '''
      e ".Lsv2_acc_build:";
''' + cnt(13))
rep('''      e ".Lsv2_acc_poll0:";''', '''      e ".Lsv2_acc_poll0:";
''' + accz(1, SB))
rep('''      e "    lea rdi, [rsp+16]";
      e "    mov rsi, r10";
      e "    xor edx, edx";
      e "    mov eax, 7";
      e "    syscall";''', start(2, SB) + '''
      e "    lea rdi, [rsp+16]";
      e "    mov rsi, r10";
      e "    xor edx, edx";
      e "    mov eax, 7";
      e "    syscall";
''' + accz(2, SB))
rep('''      e ".Lsv2_acc_go:";''', '''      e ".Lsv2_acc_go:";
''' + accz(1, SB) + '''
''' + accz(3, SB))
rep('''      e ".Lsv2_acc_would:";''', '''      e ".Lsv2_acc_would:";
''' + accz(3, SB))
rep('''      e ".Lsv2_acc_invalid:";''', '''      e ".Lsv2_acc_invalid:";
''' + accz(3, SB))

open(P, "w", encoding="utf-8").write(src)
print("prof12 patch applied")
