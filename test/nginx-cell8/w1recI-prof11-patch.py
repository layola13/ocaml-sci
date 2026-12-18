#!/usr/bin/env python3
# Profiling-only (segment I, muse 62921): rdtsc brackets on accept/parse path.
# idx: 0 find_sub_crlf 1 hv_cl 2 hv_te 3 recv_syscall 4 poll_probe
#      5 accept4 6 qclaim 7 store_parse 8 allocbuf 9 parse_total(gotdata->recvdone)
#      10 empty 11 acc_entry->recvdone
# Frame 1536->1600, stamps at rsp+1472+idx*8. Plain adds, stride 64.
P = "/home/hatch/workspace/ocaml-nginx/ocaml-sci/lib/emit_asm.ml"
src = open(P, encoding="utf-8").read()

def rep(old, new, n=1):
    global src
    c = src.count(old)
    assert c == n, f"anchor count {c} != {n}: {old[:100]!r}"
    src = src.replace(old, new)

def start(idx):
    off = 1472 + idx * 8 + 24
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

def acc(idx):
    off = 1472 + idx * 8 + 40
    return f'''      e "    push rax";
      e "    push rcx";
      e "    push rdx";
      e "    push r11";
      e "    push r9";
      e "    rdtsc";
      e "    shl rdx, 32";
      e "    or rax, rdx";
      e "    sub rax, [rsp+{off}]";
      e "    lea r11, [rip + sa_prof_cyc]";
      e "    add [r11+{idx*64}], rax";
      e "    lea r11, [rip + sa_prof_n]";
      e "    inc qword ptr [r11+{idx*64}]";
      e "    pop r9";
      e "    pop r11";
      e "    pop rdx";
      e "    pop rcx";
      e "    pop rax";'''

rep('''  e "sa_hs_scan_token: .skip 256";''', '''  e "sa_hs_scan_token: .skip 256";
  e "sa_prof_cyc: .skip 1024";
  e "sa_prof_n: .skip 1024";''')

# frame extend
rep('''      e "    sub rsp, 1536";
      e "    mov [rsp+848], rdx";''', '''      e "    sub rsp, 1600";
      e "    mov [rsp+848], rdx";''')
rep('''      e "    add rsp, 1536";''', '''      e "    add rsp, 1600";''', n=3)

# acc entry start(11) after frame init
rep('''      e "    mov qword ptr [rsp+1416], 0";
      e "    mov rax, rdi";''', '''      e "    mov qword ptr [rsp+1416], 0";
''' + start(11) + '''
      e "    mov rax, rdi";''')

# gotdata: start(9), empty bracket 10
rep('''      e ".Lh_acc_gotdata:";''', '''      e ".Lh_acc_gotdata:";
''' + start(9) + '''
''' + start(10) + '''
''' + acc(10))

# find_sub crlf at noskip
rep('''      e "    cmp qword ptr [rsp+40], -1";
      e "    jne .Lh_acc_havehdr";
      e "    mov rsi, r12";''', '''      e "    cmp qword ptr [rsp+40], -1";
      e "    jne .Lh_acc_havehdr";
''' + start(0) + '''
      e "    mov rsi, r12";''')
rep('''      e "    call .Lh_find_sub";
      e "    cmp rax, -1";
      (* GT HttpHeadersOversize''', '''      e "    call .Lh_find_sub";
''' + acc(0) + '''
      e "    cmp rax, -1";
      (* GT HttpHeadersOversize''')

# hv CL
rep('''      e ".Lh_acc_headfound:";
      e "    add rax, 4";
      e "    mov [rsp+40], rax";
      e "    mov rsi, r12";
      e "    mov rcx, [rsp+40]";
      e "    sub rcx, 4";
      e "    lea rdx, [rip + sa_h_cl_hdr]";''', '''      e ".Lh_acc_headfound:";
      e "    add rax, 4";
      e "    mov [rsp+40], rax";
''' + start(1) + '''
      e "    mov rsi, r12";
      e "    mov rcx, [rsp+40]";
      e "    sub rcx, 4";
      e "    lea rdx, [rip + sa_h_cl_hdr]";''')
rep('''      e "    call .Lh_header_value";
      e "    cmp rax, -1";
      e "    je .Lh_acc_cldone";''', '''      e "    call .Lh_header_value";
''' + acc(1) + '''
      e "    cmp rax, -1";
      e "    je .Lh_acc_cldone";''')

# hv TE
rep('''      e ".Lh_acc_cldone:";
      e "    mov rsi, r12";
      e "    mov rcx, [rsp+40]";
      e "    sub rcx, 4";
      e "    lea rdx, [rip + sa_h_te]";''', '''      e ".Lh_acc_cldone:";
''' + start(2) + '''
      e "    mov rsi, r12";
      e "    mov rcx, [rsp+40]";
      e "    sub rcx, 4";
      e "    lea rdx, [rip + sa_h_te]";''')
rep('''      e "    call .Lh_header_value";
      e "    cmp rax, -1";
      e "    je .Lh_acc_havehdr";''', '''      e "    call .Lh_header_value";
''' + acc(2) + '''
      e "    cmp rax, -1";
      e "    je .Lh_acc_havehdr";''')

# poll probe syscall
rep('''      e ".Lh_acc_probe:";
      e "    mov eax, 7";
      e "    syscall";''', '''      e ".Lh_acc_probe:";
''' + start(4) + '''
      e "    mov eax, 7";
      e "    syscall";
''' + acc(4))

# recv syscall
rep('''      e ".Lh_acc_flags:";
      e "    xor r8d, r8d";
      e "    xor r9d, r9d";
      e "    mov eax, 45";
      e "    syscall";''', '''      e ".Lh_acc_flags:";
      e "    xor r8d, r8d";
      e "    xor r9d, r9d";
''' + start(3) + '''
      e "    mov eax, 45";
      e "    syscall";
''' + acc(3))

# accept4
rep('''      e "    mov r10d, 524288";
      e "    mov eax, 288";
      e "    syscall";''', '''      e "    mov r10d, 524288";
''' + start(5) + '''
      e "    mov eax, 288";
      e "    syscall";
''' + acc(5))

# allocbuf
rep('''      e ".Lh_acc_allocbuf2:";''', '''      e ".Lh_acc_allocbuf2:";
''' + start(8))
rep('''      e ".Lh_acc_gotbuf:";''', acc(8) + '''
      e ".Lh_acc_gotbuf:";''')

# recvdone: acc9 acc11 start7
rep('''      e ".Lh_acc_recvdone:";''', '''      e ".Lh_acc_recvdone:";
''' + acc(9) + '''
''' + acc(11) + '''
''' + start(7))

# store2: acc7 start6
rep('''      e ".Lh_acc_store2:";''', '''      e ".Lh_acc_store2:";
''' + acc(7) + '''
''' + start(6))
rep('''      e ".Lh_acc_qgot:";''', acc(6) + '''
      e ".Lh_acc_qgot:";''')

open(P, "w", encoding="utf-8").write(src)
print("prof11 patch applied")
