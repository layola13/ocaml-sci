#!/usr/bin/env python3
# Profiling-only (segment D, muse 61973): CLOCK_THREAD_CPUTIME_ID
# sub-phase counters for resp_send_file_v2 + resp_headers.
# Slot = 32B at [rsp+slot]: timespec(16) + start_ns(8) + pad(8).
# start(slot): 6 pushes (48B); timespec at orig+slot; start_ns orig+slot+16.
# acc(idx,slot): 7 pushes (56B); end timespec orig+slot; sub start at
# orig+slot+16. acc slot MUST equal start slot; slots >=32B apart.
# Counters padded to 64B per index (own cacheline).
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

def acc(idx, slot):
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
      e "    lea rdx, [rip + sa_prof_cyc]";
      e "    lock add [rdx+{idx*64}], rax";
      e "    lea rdx, [rip + sa_prof_n]";
      e "    lock inc qword ptr [rdx+{idx*64}]";
      e "    popfq";
      e "    pop rdx";
      e "    pop rsi";
      e "    pop rdi";
      e "    pop r11";
      e "    pop rcx";
      e "    pop rax";'''

# counters: 8 indices x 64B
rep('''  e "sa_hs_scan_token: .skip 256";''',
'''  e "sa_hs_scan_token: .skip 256";
  e "sa_prof_cyc: .skip 512";
  e "sa_prof_n: .skip 512";''')

# ---- resp_send_file_v2: frame 48->176; slots total@48 poll@80 sf@112 mark@144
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
      e "    sub rsp, 176";''')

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
''' + acc(1, 80) + '''
      e "    mov rax, qword ptr [rsp]";''')

rep('''      e "    mov rsi, r14";
      e "    call .Lh_resp_headers";
      e "    test eax, eax";
      e "    jnz .Lsv2_file_io";''',
'''      e "    mov rsi, r14";
      e "    call .Lh_resp_headers";
''' + start(112) + '''
      e "    test eax, eax";
      e "    jnz .Lsv2_file_io_sf";
      e ".Lsv2_file_sf_ok:";
      e "    jmp .Lsv2_file_sf_cont";
      e ".Lsv2_file_io_sf:";
''' + acc(6, 112) + '''
      e "    jmp .Lsv2_file_io";
      e ".Lsv2_file_sf_cont:";''')

rep('''      e ".Lsv2_file_done:";
      e "    mov rax, qword ptr [rsp+16]";''',
'''      e ".Lsv2_file_done:";
''' + acc(6, 112) + "\n" + start(144) + '''
      e "    mov rax, qword ptr [rsp+16]";''')

rep('''      e "    call .Lh_mark_sent";
      e "    cmp qword ptr [rsp+16], r14";''',
'''      e "    call .Lh_mark_sent";
''' + acc(7, 144) + '''
      e "    cmp qword ptr [rsp+16], r14";''')

rep('''      e ".Lsv2_file_out:";
      e "    add rsp, 48";''',
'''      e ".Lsv2_file_out:";
''' + acc(0, 48) + '''
      e "    add rsp, 176";''')

# ---- resp_headers: frame 512 unchanged; slots alloc@16 build@48 send@80 free@112
rep('''      e ".Lh_resp_headers:";
      e "    push rbx";
      e "    push r12";
      e "    push r13";
      e "    push r14";
      e "    push r15";
      e "    sub rsp, 512";
      e "    mov qword ptr [rsp], 0";''',
'''      e ".Lh_resp_headers:";
      e "    push rbx";
      e "    push r12";
      e "    push r13";
      e "    push r14";
      e "    push r15";
      e "    sub rsp, 512";
      e "    mov qword ptr [rsp], 0";
''' + start(16))

rep('''      e "    call .Lh_alloc_raw";
      e "    test rax, rax";
      e "    jz .Lh_rh_fail";
      e "    mov rbx, rax";''',
'''      e "    call .Lh_alloc_raw";
      e "    test rax, rax";
      e "    jz .Lh_rh_fail_alloc";
''' + acc(2, 16) + "\n" + start(48) + '''
      e "    mov rbx, rax";''')

rep('''      e ".Lh_rh_send:";
      e "    mov rdi, [r12]";''',
'''      e ".Lh_rh_send:";
''' + acc(3, 48) + "\n" + start(80) + '''
      e "    mov rdi, [r12]";''')

rep('''      e "    call .Lh_send_all";
      e "    test eax, eax";
      e "    jnz .Lh_rh_fail";
      e "    mov qword ptr [r12+16], 1";''',
'''      e "    call .Lh_send_all";
''' + acc(4, 80) + '''
      e "    test eax, eax";
      e "    jnz .Lh_rh_fail_send";
      e "    mov qword ptr [r12+16], 1";''')

rep('''      e ".Lh_rh_fail:";
      e "    test eax, eax";''',
'''      e ".Lh_rh_fail_alloc:";
''' + acc(2, 16) + '''
      e "    jmp .Lh_rh_fail";
      e ".Lh_rh_fail_send:";
      e "    jmp .Lh_rh_fail";
      e ".Lh_rh_fail:";
      e "    test eax, eax";''')

rep('''      e ".Lh_rh_out:";
      e "    push rax";
      e "    mov rdi, [rsp+8]";
      e "    call .Lsa_free";
      e "    pop rax";''',
'''      e ".Lh_rh_out:";
''' + start(112) + '''
      e "    push rax";
      e "    mov rdi, [rsp+8]";
      e "    call .Lsa_free";
      e "    pop rax";
''' + acc(5, 112))

open(P, "w", encoding="utf-8").write(src)
print("PROF6 PATCH OK")
