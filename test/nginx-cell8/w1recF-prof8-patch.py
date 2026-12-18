#!/usr/bin/env python3
# Profiling-only (segment F, muse 62283): CLOCK_THREAD_CPUTIME_ID
# sub-phase counters for sendto/sendfile phases on E head c24aa8e.
# idx: 0 file_total, 1 file_poll, 2 rh_build, 3 rh_send,
#      4 sendto_syscall, 5 sendfile_loop, 6 sendfile_syscall, 7 file_mark
# Slots: send_file frame 208 (total@48 poll@80 loop@112 mark@144 sfsys@176);
# resp_headers frame 512 (build@416 send@448; head buf 16..383, itoa 384..415);
# send_all_f frame 32 (syscall@0).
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

# counters
rep('''  e "sa_hs_scan_token: .skip 256";''',
'''  e "sa_hs_scan_token: .skip 256";
  e "sa_prof_cyc: .skip 512";
  e "sa_prof_n: .skip 512";
  e "sa_prof_anom: .skip 512";''')

# ---- send_all_f: frame 32, syscall timing idx4 slot0
rep('''      e ".Lh_send_all_f:";
      e "    push rbx";
      e "    push r12";
      e "    push r13";
      e "    push r14";
      e "    push r15";
      e "    mov rbx, rdi";''',
'''      e ".Lh_send_all_f:";
      e "    push rbx";
      e "    push r12";
      e "    push r13";
      e "    push r14";
      e "    push r15";
      e "    sub rsp, 32";
      e "    mov rbx, rdi";''')

rep('''      e "    xor r8d, r8d";
      e "    xor r9d, r9d";
      e "    mov eax, 44";
      e "    syscall";
      e "    test rax, rax";
      e "    jle .Lh_send_fail";''',
'''      e "    xor r8d, r8d";
      e "    xor r9d, r9d";
''' + start(0) + '''
      e "    mov eax, 44";
      e "    syscall";
''' + acc(4, 0, "sendto") + '''
      e "    test rax, rax";
      e "    jle .Lh_send_fail";''')

rep('''      e ".Lh_send_out:";
      e "    pop r15";''',
'''      e ".Lh_send_out:";
      e "    add rsp, 32";
      e "    pop r15";''')

# ---- resp_headers: build@416 idx2, send@448 idx3
rep('''      e "    sub rsp, 512";
      e "    mov qword ptr [rsp], 0";
      e "    mov r12, rdi";''',
'''      e "    sub rsp, 512";
      e "    mov qword ptr [rsp], 0";
''' + start(416) + '''
      e "    mov r12, rdi";''')

rep('''      e ".Lh_rh_send:";
      e "    mov rdi, [r12]";''',
'''      e ".Lh_rh_send:";
''' + acc(2, 416, "rhbuild") + "\n" + start(448) + '''
      e "    mov rdi, [r12]";''')

rep('''      e "    call .Lh_send_all_f";
      e "    test eax, eax";
      e "    jnz .Lh_rh_fail";''',
'''      e "    call .Lh_send_all_f";
''' + acc(3, 448, "rhsend") + '''
      e "    test eax, eax";
      e "    jnz .Lh_rh_fail";''')

# ---- resp_send_file_v2: frame 208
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
      e "    sub rsp, 208";''')

rep('''      e "    mov r15, r9";
      e "    test r15, r15";
      e "    jz .Lsv2_file_invalid";''',
'''      e "    mov r15, r9";
''' + start(48) + "\n" + start(80) + '''
      e "    test r15, r15";
      e "    jz .Lsv2_file_invalid";''')

rep('''      e ".Lsv2_file_go:";
      e "    mov rax, qword ptr [rsp]";''',
'''      e ".Lsv2_file_go:";
''' + acc(1, 80, "fpoll") + '''
      e "    mov rax, qword ptr [rsp]";''')

rep('''      e "    call .Lh_resp_headers";
      e "    test eax, eax";
      e "    jnz .Lsv2_file_io";
      e "    mov qword ptr [rsp+8], r13";''',
'''      e "    call .Lh_resp_headers";
      e "    test eax, eax";
      e "    jnz .Lsv2_file_io";
''' + start(112) + '''
      e "    mov qword ptr [rsp+8], r13";''')

rep('''      e "    mov r10, rax";
      e "    mov eax, 40";
      e "    syscall";
      e "    test rax, rax";
      e "    jle .Lsv2_file_done";''',
'''      e "    mov r10, rax";
''' + start(176) + '''
      e "    mov eax, 40";
      e "    syscall";
''' + acc(6, 176, "sfsys") + '''
      e "    test rax, rax";
      e "    jle .Lsv2_file_done";''')

rep('''      e ".Lsv2_file_done:";
      e "    mov rax, qword ptr [rsp+16]";''',
'''      e ".Lsv2_file_done:";
''' + acc(5, 112, "sfloop") + "\n" + start(144) + '''
      e "    mov rax, qword ptr [rsp+16]";''')

rep('''      e "    call .Lh_mark_sent";
      e "    cmp qword ptr [rsp+16], r14";''',
'''      e "    call .Lh_mark_sent";
''' + acc(7, 144, "fmark") + '''
      e "    cmp qword ptr [rsp+16], r14";''')

rep('''      e ".Lsv2_file_out:";
      e "    add rsp, 48";''',
'''      e ".Lsv2_file_out:";
''' + acc(0, 48, "ftotal") + '''
      e "    add rsp, 208";''')

open(P, "w", encoding="utf-8").write(src)
print("PROF8 PATCH OK")
