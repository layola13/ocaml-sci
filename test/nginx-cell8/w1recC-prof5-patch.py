#!/usr/bin/env python3
# Profiling-only: CLOCK_THREAD_CPUTIME_ID phase counters.
# Slot = 24B: [slot]=timespec(16), [slot+16]=start ns.
P = "/home/hatch/workspace/ocaml-nginx/ocaml-sci/lib/emit_asm.ml"
src = open(P, encoding="utf-8").read()

def rep(old, new, n=1):
    global src
    c = src.count(old)
    assert c == n, f"anchor count {c} != {n}: {old[:80]!r}"
    src = src.replace(old, new)

def start(slot):
    return f'''      e "    push rax";
      e "    push rcx";
      e "    push r11";
      e "    push rdi";
      e "    push rsi";
      e "    lea rsi, [rsp+{slot+40}]";
      e "    mov edi, 3";
      e "    mov eax, 228";
      e "    syscall";
      e "    mov rax, [rsp+{slot+40}]";
      e "    imul rax, rax, 1000000000";
      e "    add rax, [rsp+{slot+48}]";
      e "    mov [rsp+{slot+56}], rax";
      e "    pop rsi";
      e "    pop rdi";
      e "    pop r11";
      e "    pop rcx";
      e "    pop rax";'''

def acc(idx, slot, save_rax=False):
    return f'''      e "    push rax";
      e "    push rcx";
      e "    push r11";
      e "    push rdi";
      e "    push rsi";
      e "    push rdx";
      e "    lea rsi, [rsp+{slot+48}]";
      e "    mov edi, 3";
      e "    mov eax, 228";
      e "    syscall";
      e "    mov rax, [rsp+{slot+48}]";
      e "    imul rax, rax, 1000000000";
      e "    add rax, [rsp+{slot+56}]";
      e "    sub rax, [rsp+{slot+64}]";
      e "    lea rdx, [rip + sa_prof_cyc]";
      e "    lock add [rdx+{idx*8}], rax";
      e "    lea rdx, [rip + sa_prof_n]";
      e "    lock inc qword ptr [rdx+{idx*8}]";
      e "    pop rdx";
      e "    pop rsi";
      e "    pop rdi";
      e "    pop r11";
      e "    pop rcx";
      e "    pop rax";'''

rep('''  e "sa_hs_scan_token: .skip 256";''',
'''  e "sa_hs_scan_token: .skip 256";
  e "sa_prof_cyc: .skip 128";
  e "sa_prof_n: .skip 128";''')

# accept_common: frame 544->568, slot 536
rep('''      e "    sub rsp, 544";
      e "    mov rbx, rdi";''',
'''      e "    sub rsp, 576";
      e "    mov rbx, rdi";''')
rep('''      e "    mov r14, rcx";
      e "    test r13, r13";''',
'''      e "    mov r14, rcx";
''' + start(544) + '''
      e "    test r13, r13";''')
rep('''      e ".Lsv2_acc_out:";
      e "    add rsp, 544";''',
'''      e ".Lsv2_acc_out:";
''' + acc(0, 544, save_rax=True) + '''
      e "    add rsp, 576";''')

# accept_try scan 1400, parse 1424, recvdone 1448
rep('''      e "    mov qword ptr [rsp+1392], 0";
      e "    mov rax, rdi";''',
'''      e "    mov qword ptr [rsp+1392], 0";
''' + start(1400) + '''
      e "    mov rax, rdi";''')
rep('''      e ".Lh_acc_claimed:";
      (* segment C: release scan token, wake herd *)''',
'''      e ".Lh_acc_claimed:";
''' + acc(1, 1400) + '''
      (* segment C: release scan token, wake herd *)''')
rep('''      e ".Lh_acc_accepted:";
      e "    mov [rsp+16], rax";''',
'''      e ".Lh_acc_accepted:";
      e "    mov [rsp+16], rax";
''' + acc(1, 1400))
rep('''      e ".Lh_acc_would:";
      (* segment C: release scan token, wake herd *)''',
'''      e ".Lh_acc_would:";
''' + acc(1, 1400) + '''
      (* segment C: release scan token, wake herd *)''')
rep('''      e ".Lh_acc_fail2:";
      (* segment C: release scan token, wake herd *)''',
'''      e ".Lh_acc_fail2:";
''' + acc(1, 1400) + '''
      (* segment C: release scan token, wake herd *)''')
rep('''      e ".Lh_acc_allocbuf:";''',
'''      e ".Lh_acc_allocbuf:";
''' + start(1424))
rep('''      e ".Lh_acc_recvdone:";''',
'''      e ".Lh_acc_recvdone:";
''' + acc(2, 1424) + "\n" + start(1448))
rep('''      e "    mov [rcx], rax";
      e "    xor eax, eax";
      e "    add rsp, 1536";''',
'''      e "    mov [rcx], rax";
''' + acc(9, 1448) + '''
      e "    xor eax, eax";
      e "    add rsp, 1536";''')
rep('''      e ".Lh_acc_failclose:";
      e "    mov rax, [rsp+24]";''',
'''      e ".Lh_acc_failclose:";
''' + acc(2, 1424) + '''
      e "    mov rax, [rsp+24]";''')

# req_free_v2: frame +32, slot 8
rep('''      e "sa_http_server_req_free_v2:";
      e "    push rbx";
      e "    mov rbx, rdi";''',
'''      e "sa_http_server_req_free_v2:";
      e "    push rbx";
      e "    sub rsp, 48";
''' + start(8) + '''
      e "    mov rbx, rdi";''')
rep('''      e ".Lsv2_rf_out:";
      e "    pop rbx";''',
'''      e ".Lsv2_rf_out:";
''' + acc(3, 8, save_rax=True) + '''
      e "    add rsp, 48";
      e "    pop rbx";''')

# resp_send_file_v2: frame 48->96, idx4 slot 40, sub slot 64
rep('''      e "sa_http_server_resp_send_file_v2:";
      e "    push rbx";
      e "    push r12";
      e "    push r13";
      e "    push r14";
      e "    push r15";
      e "    sub rsp, 48";''',
'''      e "sa_http_server_resp_send_file_v2:";
      e "    push rbx";
      e "    push r12";
      e "    push r13";
      e "    push r14";
      e "    push r15";
      e "    sub rsp, 96";''')
rep('''      e "    mov r15, r9";
      e "    test r15, r15";''',
'''      e "    mov r15, r9";
''' + start(48) + '''
      e "    test r15, r15";''')
rep('''      e ".Lsv2_file_go:";
      e "    mov rax, qword ptr [rsp]";''',
'''      e ".Lsv2_file_go:";
''' + acc(10, 40, save_rax=True) + "\n" + start(64) + '''
      e "    mov rax, qword ptr [rsp]";''')
rep('''      e "    mov rsi, r14";
      e "    call .Lh_resp_headers";
      e "    test eax, eax";''',
'''      e "    mov rsi, r14";
      e "    call .Lh_resp_headers";
      e "    push rax";
''' + acc(11, 72) + "\n" + start(72) + '''
      e "    pop rax";
      e "    test eax, eax";''')
rep('''      e ".Lsv2_file_done:";
      e "    mov rax, qword ptr [rsp+16]";''',
'''      e ".Lsv2_file_done:";
''' + acc(12, 64, save_rax=True) + '''
      e "    mov rax, qword ptr [rsp+16]";''')
rep('''      e ".Lsv2_file_out:";
      e "    add rsp, 48";''',
'''      e ".Lsv2_file_out:";
''' + acc(4, 48, save_rax=True) + '''
      e "    add rsp, 96";''')

# get_header (+ twin getter): frame 32->48, slot 16
rep('''      e "sa_http_server_req_get_header:";
      e "    push rbx";
      e "    push r12";
      e "    push r13";
      e "    push r14";
      e "    push r15";
      e "    sub rsp, 32";''',
'''      e "sa_http_server_req_get_header:";
      e "    push rbx";
      e "    push r12";
      e "    push r13";
      e "    push r14";
      e "    push r15";
      e "    sub rsp, 64";
''' + start(32))
rep('''      e "    mov [rax], r9";
      e "    xor eax, eax";
      e "    add rsp, 32";''',
'''      e "    mov [rax], r9";
''' + acc(5, 32) + '''
      e "    xor eax, eax";
      e "    add rsp, 64";''', n=2)
rep('''      e ".Lh_sgh_fail:";
      e "    mov eax, 2";
      e "    add rsp, 32";''',
'''      e ".Lh_sgh_fail:";
''' + acc(5, 32) + '''
      e "    mov eax, 2";
      e "    add rsp, 64";''')

# resp_send_v2: frame 16->32, slot 8
rep('''      e "sa_http_server_resp_send_v2:";
      e "    push rbx";
      e "    push r12";
      e "    push r13";
      e "    push r14";
      e "    sub rsp, 16";''',
'''      e "sa_http_server_resp_send_v2:";
      e "    push rbx";
      e "    push r12";
      e "    push r13";
      e "    push r14";
      e "    sub rsp, 48";
''' + start(16))
rep('''      e ".Lsv2_send_out:";
      e "    add rsp, 16";''',
'''      e ".Lsv2_send_out:";
''' + acc(6, 16, save_rax=True) + '''
      e "    add rsp, 48";''')

open(P, "w", encoding="utf-8").write(src)
print("prof3 patch applied")
