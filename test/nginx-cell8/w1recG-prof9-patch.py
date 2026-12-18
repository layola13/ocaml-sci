#!/usr/bin/env python3
# Profiling-only (segment G, muse 62461): rdtsc sub-phase counters on F1 head.
# idx: 0 total 1 pre(entry->rh call) 2 rh_call 3 rh_build 4 rh_senddl
#      5 sendto_syscall 6 sf_loop 7 sf_syscall 8 mark 9 now_ms
#      10 rh_epi_free 11 empty_bracket
# Plain (non-lock) adds, stride 64. Slots are 8B start stamps.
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
      e "    push rdx";
      e "    rdtsc";
      e "    shl rdx, 32";
      e "    or rax, rdx";
      e "    mov [rsp+{slot+24}], rax";
      e "    pop rdx";
      e "    pop rcx";
      e "    pop rax";'''

def acc(idx, slot):
    return f'''      e "    push rax";
      e "    push rcx";
      e "    push rdx";
      e "    push r11";
      e "    rdtsc";
      e "    shl rdx, 32";
      e "    or rax, rdx";
      e "    sub rax, [rsp+{slot+32}]";
      e "    lea r11, [rip + sa_prof_cyc]";
      e "    add [r11+{idx*64}], rax";
      e "    lea r11, [rip + sa_prof_n]";
      e "    inc qword ptr [r11+{idx*64}]";
      e "    pop r11";
      e "    pop rdx";
      e "    pop rcx";
      e "    pop rax";'''

rep('''  e "sa_hs_scan_token: .skip 256";''',
'''  e "sa_hs_scan_token: .skip 256";
  e "sa_prof_cyc: .skip 1024";
  e "sa_prof_n: .skip 1024";''')

# ---- send_all_dl: frame 32->40, syscall slot@32 idx5
rep('''      e ".Lh_send_all_dl:";
      e "    push rbx";
      e "    push r12";
      e "    push r13";
      e "    push r14";
      e "    push r15";
      e "    sub rsp, 32";''',
'''      e ".Lh_send_all_dl:";
      e "    push rbx";
      e "    push r12";
      e "    push r13";
      e "    push r14";
      e "    push r15";
      e "    sub rsp, 40";''')

rep('''      e "    mov r10d, r15d";
      e "    xor r8d, r8d";
      e "    xor r9d, r9d";
      e "    mov eax, 44";
      e "    syscall";
      e "    test rax, rax";
      e "    jg .Lh_sdl_adv";''',
'''      e "    mov r10d, r15d";
      e "    xor r8d, r8d";
      e "    xor r9d, r9d";
''' + start(32) + '''
      e "    mov eax, 44";
      e "    syscall";
''' + acc(5, 32) + '''
      e "    test rax, rax";
      e "    jg .Lh_sdl_adv";''')

# send_all_dl epilogue: find its add rsp, 32 (unique context)
rep('''      e ".Lh_sdl_out:";
      e "    add rsp, 32";''',
'''      e ".Lh_sdl_out:";
      e "    add rsp, 40";''')

# ---- resp_headers: frame 512->536 (both entries), slots build@512 senddl@520 epi@528
rep('''      e "    sub rsp, 512";
      e "    mov qword ptr [rsp], 0";
      e "    mov qword ptr [rsp+8], rcx";''',
'''      e "    sub rsp, 536";
      e "    mov qword ptr [rsp], 0";
      e "    mov qword ptr [rsp+8], rcx";''')
rep('''      e "    sub rsp, 512";
      e "    mov qword ptr [rsp], 0";
      e "    mov qword ptr [rsp+504], 0";''',
'''      e "    sub rsp, 536";
      e "    mov qword ptr [rsp], 0";
      e "    mov qword ptr [rsp+504], 0";''')
rep('''      e ".Lh_rh_common:";
      e "    mov r12, rdi";''',
'''      e ".Lh_rh_common:";
''' + start(512) + '''
      e "    mov r12, rdi";''')
rep('''      e ".Lh_rh_send:";
      e "    cmp qword ptr [rsp+504], 0";''',
'''      e ".Lh_rh_send:";
''' + acc(3, 512) + '''
      e "    cmp qword ptr [rsp+504], 0";''')
rep('''      e ".Lh_rh_send_dl:";
      e "    mov rdi, [r12]";''',
'''      e ".Lh_rh_send_dl:";
''' + start(520) + '''
      e "    mov rdi, [r12]";''')
rep('''      e "    call .Lh_send_all_dl";
      e "    test eax, eax";
      e "    jz .Lh_rh_mark";''',
'''      e "    call .Lh_send_all_dl";
''' + acc(4, 520) + '''
      e "    test eax, eax";
      e "    jz .Lh_rh_mark";''')
rep('''      e ".Lh_rh_out:";
      e "    push rax";
      e "    mov rdi, [rsp+8]";
      e "    call .Lsa_free";
      e "    pop rax";
      e "    add rsp, 512";''',
'''      e ".Lh_rh_out:";
      e "    push rax";
''' + start(528) + '''
      e "    mov rdi, [rsp+32]";
      e "    call .Lsa_free";
''' + acc(10, 528) + '''
      e "    pop rax";
      e "    add rsp, 536";''')

# ---- resp_send_file_v2: frame 80->144
rep('''      e "sa_http_server_resp_send_file_v2:";
      e "    push rbx";
      e "    push r12";
      e "    push r13";
      e "    push r14";
      e "    push r15";
      e "    sub rsp, 80";''',
'''      e "sa_http_server_resp_send_file_v2:";
      e "    push rbx";
      e "    push r12";
      e "    push r13";
      e "    push r14";
      e "    push r15";
      e "    sub rsp, 144";''')

rep('''      e "    mov r15, r9";
      e "    test r15, r15";
      e "    jz .Lsv2_file_invalid";''',
'''      e "    mov r15, r9";
''' + start(80) + "\n" + start(88) + "\n" + start(136) + "\n" + acc(11, 136) + '''
      e "    test r15, r15";
      e "    jz .Lsv2_file_invalid";''')

rep('''      e "    call .Lh_now_ms";
      e "    add rax, qword ptr [rsp+40]";''',
start(128) + '''
      e "    call .Lh_now_ms";
''' + acc(9, 128) + '''
      e "    add rax, qword ptr [rsp+40]";''')

rep('''      e "    call .Lh_resp_headers_dl";
      e "    test eax, eax";
      e "    jz .Lsv2_file_hdrok";''',
acc(1, 88) + "\n" + start(96) + '''
      e "    call .Lh_resp_headers_dl";
''' + acc(2, 96) + '''
      e "    test eax, eax";
      e "    jz .Lsv2_file_hdrok";''')

rep('''      e ".Lsv2_file_hdrok:";
      e "    mov qword ptr [rsp+8], r13";''',
'''      e ".Lsv2_file_hdrok:";
''' + start(104) + '''
      e "    mov qword ptr [rsp+8], r13";''')

rep('''      e "    mov r10, rax";
      e "    mov eax, 40";
      e "    syscall";''',
'''      e "    mov r10, rax";
''' + start(112) + '''
      e "    mov eax, 40";
      e "    syscall";
''' + acc(7, 112) + '''''')

rep('''      e ".Lsv2_file_done:";
      e "    mov rax, qword ptr [rsp+16]";''',
'''      e ".Lsv2_file_done:";
''' + acc(6, 104) + "\n" + start(120) + '''
      e "    mov rax, qword ptr [rsp+16]";''')

rep('''      e "    call .Lh_mark_sent";
      e "    cmp qword ptr [rsp+16], r14";''',
'''      e "    call .Lh_mark_sent";
''' + acc(8, 120) + '''
      e "    cmp qword ptr [rsp+16], r14";''')

rep('''      e ".Lsv2_file_out:";
      e "    add rsp, 80";''',
'''      e ".Lsv2_file_out:";
''' + acc(0, 80) + '''
      e "    add rsp, 144";''')

open(P, "w", encoding="utf-8").write(src)
print("PROF9 PATCH OK")
