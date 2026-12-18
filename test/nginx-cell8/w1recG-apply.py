#!/usr/bin/env python3
# Segment G (muse 62461): replace raw clock_gettime syscall in .Lh_now_ms
# with rdtsc calibrated once against CLOCK_MONOTONIC (16ms window).
# prof9 priced now_ms at 1893ns/req (1 call/req on file path);
# rdtsc path ~50ns. Fallback to syscall path on negative delta.
P = "/home/hatch/workspace/ocaml-nginx/ocaml-sci/lib/emit_asm.ml"
src = open(P, encoding="utf-8").read()

def rep(old, new, n=1):
    global src
    c = src.count(old)
    assert c == n, f"anchor count {c} != {n}: {old[:90]!r}"
    src = src.replace(old, new)

rep('''  e "sa_hs_scan_token: .skip 256";''',
'''  e "sa_hs_scan_token: .skip 256";
  e "sa_now_hz: .skip 8";
  e "sa_now_tsc0: .skip 8";
  e "sa_now_ms0: .skip 8";
  e "sa_now_lock: .skip 8";''')

OLD = '''      e ".Lh_now_ms:";
      e "    sub rsp, 32";
      e "    mov edi, 1";
      e "    lea rsi, [rsp]";
      e "    mov eax, 228";
      e "    syscall";
      e "    mov r10, qword ptr [rsp]";
      e "    imul r10, 1000";
      e "    mov rax, qword ptr [rsp+8]";
      e "    xor edx, edx";
      e "    mov ecx, 1000000";
      e "    div rcx";
      e "    add rax, r10";
      e "    add rsp, 32";
      e "    ret";'''

NEW = '''      e ".Lh_now_ms:";
      e "    lea r10, [rip + sa_now_hz]";
      e "    mov rcx, qword ptr [r10]";
      e "    test rcx, rcx";
      e "    jz .Lh_now_cal";
      e "    rdtsc";
      e "    shl rdx, 32";
      e "    or rax, rdx";
      e "    sub rax, qword ptr [r10+8]";
      e "    test rax, rax";
      e "    js .Lh_now_sys";
      e "    mov r10, 1000";
      e "    mul r10";
      e "    div rcx";
      e "    lea r10, [rip + sa_now_ms0]";
      e "    add rax, qword ptr [r10]";
      e "    ret";
      e ".Lh_now_cal:";
      e "    lea r10, [rip + sa_now_lock]";
      e "    xor eax, eax";
      e "    mov ecx, 1";
      e "    lock cmpxchg qword ptr [r10], rcx";
      e "    jne .Lh_now_wait";
      e "    sub rsp, 32";
      e "    mov edi, 1";
      e "    lea rsi, [rsp]";
      e "    mov eax, 228";
      e "    syscall";
      e "    mov r8, qword ptr [rsp]";
      e "    imul r8, 1000";
      e "    mov rax, qword ptr [rsp+8]";
      e "    xor edx, edx";
      e "    mov ecx, 1000000";
      e "    div rcx";
      e "    add r8, rax";
      e "    rdtsc";
      e "    shl rdx, 32";
      e "    or rax, rdx";
      e "    mov r9, rax";
      e ".Lh_now_spin:";
      e "    mov edi, 1";
      e "    lea rsi, [rsp]";
      e "    mov eax, 228";
      e "    syscall";
      e "    mov r10, qword ptr [rsp]";
      e "    imul r10, 1000";
      e "    mov rax, qword ptr [rsp+8]";
      e "    xor edx, edx";
      e "    mov ecx, 1000000";
      e "    div rcx";
      e "    add r10, rax";
      e "    mov rax, r10";
      e "    sub rax, r8";
      e "    cmp rax, 16";
      e "    jb .Lh_now_spin";
      e "    rdtsc";
      e "    shl rdx, 32";
      e "    or rax, rdx";
      e "    mov rcx, rax";
      e "    sub rcx, r9";
      e "    mov rax, r10";
      e "    sub rax, r8";
      e "    mov r11, rax";
      e "    mov rax, rcx";
      e "    mov r10, 1000";
      e "    mul r10";
      e "    div r11";
      e "    lea r10, [rip + sa_now_tsc0]";
      e "    mov qword ptr [r10], rcx";
      e "    add qword ptr [r10], r9";
      e "    lea r10, [rip + sa_now_ms0]";
      e "    mov rax, r8";
      e "    add rax, r11";
      e "    mov qword ptr [r10], rax";
      e "    lea r10, [rip + sa_now_hz]";
      e "    mov rax, rcx";
      e "    mov r10, 1000";
      e "    mul r10";
      e "    div r11";
      e "    lea r10, [rip + sa_now_hz]";
      e "    mov qword ptr [r10], rax";
      e "    lea r10, [rip + sa_now_lock]";
      e "    mov qword ptr [r10], 0";
      e "    add rsp, 32";
      e "    jmp .Lh_now_ms";
      e ".Lh_now_wait:";
      e "    pause";
      e "    lea r10, [rip + sa_now_hz]";
      e "    cmp qword ptr [r10], 0";
      e "    je .Lh_now_wait";
      e "    jmp .Lh_now_ms";
      e ".Lh_now_sys:";
      e "    sub rsp, 32";
      e "    mov edi, 1";
      e "    lea rsi, [rsp]";
      e "    mov eax, 228";
      e "    syscall";
      e "    mov r10, qword ptr [rsp]";
      e "    imul r10, 1000";
      e "    mov rax, qword ptr [rsp+8]";
      e "    xor edx, edx";
      e "    mov ecx, 1000000";
      e "    div rcx";
      e "    add rax, r10";
      e "    add rsp, 32";
      e "    ret";'''

rep(OLD, NEW)
open(P, "w", encoding="utf-8").write(src)
print("G PATCH OK")
