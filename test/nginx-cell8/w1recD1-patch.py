#!/usr/bin/env python3
# Segment D1 (muse 61973): resp header + sendfile reduction.
# 1) Lh_send_all gains a flags entry (.Lh_send_all_f, rcx=flags);
#    old entry defaults MSG_NOSIGNAL. resp_headers takes extra send
#    flags in rdx (0 or MSG_MORE=32768), held in r15.
# 2) MSG_MORE set only where a body send follows immediately in the
#    same call and body length > 0: resp_send_file_v2 (sendfile
#    follows) and resp_send path at .Lh_ss (body send follows).
#    Head-only and stream paths pass 0 (no held segment).
# 3) resp_headers builds small heads (ct+extra <= 200, total <=365B)
#    in a stack buffer at rsp+16..383, skipping heap alloc/free;
#    larger heads keep the heap path. Lsa_free on the stack pointer
#    is a range-checked no-op.
P = "/home/hatch/workspace/ocaml-nginx/ocaml-sci/lib/emit_asm.ml"
src = open(P, encoding="utf-8").read()

def rep(old, new, n=1):
    global src
    c = src.count(old)
    assert c == n, f"anchor count {c} != {n}: {old[:90]!r}"
    src = src.replace(old, new)

# --- Lh_send_all flags entry ---
rep('''      e ".Lh_send_all:";
      e "    push rbx";
      e "    push r12";
      e "    push r13";
      e "    push r14";
      e "    mov rbx, rdi";
      e "    mov r12, rsi";
      e "    mov r13, rdx";
      e "    xor r14, r14";''',
'''      e ".Lh_send_all:";
      e "    mov ecx, 16384";
      e ".Lh_send_all_f:";
      e "    push rbx";
      e "    push r12";
      e "    push r13";
      e "    push r14";
      e "    push r15";
      e "    mov rbx, rdi";
      e "    mov r12, rsi";
      e "    mov r13, rdx";
      e "    mov r15d, ecx";
      e "    xor r14, r14";''')

rep('''      e "    mov r10d, 16384";''',
'''      e "    mov r10d, r15d";''')

rep('''      e ".Lh_send_out:";
      e "    pop r14";''',
'''      e ".Lh_send_out:";
      e "    pop r15";
      e "    pop r14";''')

# --- resp_headers: r15 = extra flags; stack buffer for small heads ---
rep('''      e "    mov r12, rdi";
      e "    mov r13, rsi";
      e "    mov r8, 1024";
      e "    add r8, qword ptr [r12+88]";
      e "    add r8, qword ptr [r12+64]";
      e "    call .Lh_alloc_raw";
      e "    test rax, rax";
      e "    jz .Lh_rh_fail";
      e "    mov rbx, rax";
      e "    mov [rsp], rax";''',
'''      e "    mov r12, rdi";
      e "    mov r13, rsi";
      e "    mov r15, rdx";
      e "    mov r8, qword ptr [r12+88]";
      e "    add r8, qword ptr [r12+64]";
      e "    cmp r8, 200";
      e "    ja .Lh_rh_heap";
      e "    lea rax, [rsp+16]";
      e "    mov rbx, rax";
      e "    mov [rsp], rax";
      e "    jmp .Lh_rh_build";
      e ".Lh_rh_heap:";
      e "    add r8, 1024";
      e "    call .Lh_alloc_raw";
      e "    test rax, rax";
      e "    jz .Lh_rh_fail";
      e "    mov rbx, rax";
      e "    mov [rsp], rax";
      e ".Lh_rh_build:";''')

rep('''      e ".Lh_rh_send:";
      e "    mov rdi, [r12]";
      e "    mov rsi, [rsp]";
      e "    mov rdx, rbx";
      e "    sub rdx, [rsp]";
      e "    call .Lh_send_all";''',
'''      e ".Lh_rh_send:";
      e "    mov rdi, [r12]";
      e "    mov rsi, [rsp]";
      e "    mov rdx, rbx";
      e "    sub rdx, [rsp]";
      e "    mov rcx, r15";
      e "    or ecx, 16384";
      e "    call .Lh_send_all_f";''')

# --- callers: explicit rdx ---
rep('''      e "    jne .Lh_sf_body";
      e "    mov rdi, rdx";
      e "    mov rsi, -1";
      e "    call .Lh_resp_headers";''',
'''      e "    jne .Lh_sf_body";
      e "    mov rdi, rdx";
      e "    mov rsi, -1";
      e "    xor edx, edx";
      e "    call .Lh_resp_headers";''')

rep('''      e ".Lh_se_hdr_go:";
      e "    mov rdi, rdx";
      e "    call .Lh_resp_headers";''',
'''      e ".Lh_se_hdr_go:";
      e "    mov rdi, rdx";
      e "    xor edx, edx";
      e "    call .Lh_resp_headers";''')

rep('''      e "    mov rdi, rdx";
      e "    mov rsi, r13";
      e "    call .Lh_resp_headers";''',
'''      e "    mov rdi, rdx";
      e "    mov rsi, r13";
      e "    xor edx, edx";
      e "    test r13, r13";
      e "    jle .Lh_ss_hdrflags";
      e "    mov edx, 32768";
      e ".Lh_ss_hdrflags:";
      e "    call .Lh_resp_headers";''')

rep('''      e "    mov rdi, rax";
      e "    mov rsi, r12";
      e "    call .Lh_resp_headers";''',
'''      e "    mov rdi, rax";
      e "    mov rsi, r12";
      e "    xor edx, edx";
      e "    call .Lh_resp_headers";''')

rep('''      e "    mov rdi, rax";
      e "    mov rsi, r14";
      e "    call .Lh_resp_headers";''',
'''      e "    mov rdi, rax";
      e "    mov rsi, r14";
      e "    xor edx, edx";
      e "    test r14, r14";
      e "    jle .Lsv2_file_hdrflags";
      e "    mov edx, 32768";
      e ".Lsv2_file_hdrflags:";
      e "    call .Lh_resp_headers";''')

open(P, "w", encoding="utf-8").write(src)
print("D1 PATCH OK")
