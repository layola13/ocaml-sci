    .globl sa_f_main
    .type sa_f_main, @function
sa_f_main:
    push rax
    push rbx
    push rbp
    mov rbp, rsp
    sub rsp, 48
.Lmain_L_ENTRY:
    cmp qword ptr [rip + sa_heap_mt], 0
    jne .Lmain_alloc_slow_2
    mov rax, qword ptr [rip + sa_heap_freelist+0]
    test rax, rax
    jz .Lmain_alloc_bump_3
    test rax, 15
    jnz .Lmain_alloc_slow_2
    lea rcx, [rip + sa_heap]
    lea rdx, [rcx+16]
    cmp rax, rdx
    jb .Lmain_alloc_slow_2
    mov rdx, qword ptr [rip + sa_heap_cursor]
    add rdx, rcx
    lea r8, [rax+32]
    cmp r8, rdx
    ja .Lmain_alloc_slow_2
    mov r8, rax
    sub r8, rcx
    shr r8, 4
    lea r9, [rip + sa_heap_meta]
    cmp byte ptr [r9+r8], 65
    jne .Lmain_alloc_slow_2
    mov r8, qword ptr [rax-16]
    mov r9, r8
    shr r9, 32
    cmp r9d, 0xFEEE0001
    jne .Lmain_alloc_slow_2
    cmp r8d, 32
    jne .Lmain_alloc_slow_2
    mov rcx, qword ptr [rax]
    mov rdx, rax
    shr rdx, 12
    xor rcx, rdx
    mov qword ptr [rip + sa_heap_freelist+0], rcx
    lea rcx, [rip + sa_heap]
    mov r8, rax
    sub r8, rcx
    shr r8, 4
    lea r9, [rip + sa_heap_meta]
    mov byte ptr [r9+r8], 1
    mov rcx, 0xA110C00100000020
    mov qword ptr [rax-16], rcx
    mov qword ptr [rax-8], 16
    xorps xmm0, xmm0
    movaps [rax], xmm0
    movaps [rax+16], xmm0
    jmp .Lmain_alloc_done_1
.Lmain_alloc_bump_3:
    mov rcx, qword ptr [rip + sa_heap_cursor]
    add rcx, 15
    and rcx, -16
    lea rdx, [rcx+48]
    cmp rdx, SA_HEAP_BYTES
    ja .Lmain_alloc_slow_2
    mov qword ptr [rip + sa_heap_cursor], rdx
    lea rax, [rip + sa_heap]
    lea rax, [rax+rcx+16]
    mov r8, rcx
    shr r8, 4
    lea r9, [rip + sa_heap_meta]
    mov byte ptr [r9+r8+1], 1
    mov rcx, 0xA110C00100000020
    mov qword ptr [rax-16], rcx
    mov qword ptr [rax-8], 16
    xorps xmm0, xmm0
    movaps [rax], xmm0
    movaps [rax+16], xmm0
    jmp .Lmain_alloc_done_1
.Lmain_alloc_slow_2:
    mov rdi, 16
    call .Lsa_heap_alloc
    test rax, rax
    jz .Lmain_alloc_fail_4
    jmp .Lmain_alloc_done_1
.Lmain_alloc_fail_4:
    mov edi, 235
    call .Lsa_oom_die
.Lmain_alloc_done_1:
    mov rbx, rax
    mov rcx, 21
    mov [rax], rcx
    mov rcx, 21
    mov [rax + 8], rcx
    mov rax, [rax]
    mov [rbp-16], rax
    mov rax, rbx
    mov rax, [rax + 8]
    mov [rbp-24], rax
    mov rax, [rbp-16]
    add rax, [rbp-24]
    mov [rbp-32], rax
    cmp rax, 42
    sete al
    movzx rax, al
    mov [rbp-40], rax
    mov rdi, rbx
    call .Lsa_heap_free_root
    cmp qword ptr [rbp-40], 0
    je .Lmain_L_ERR
.Lmain_L_OK:
    lea rdi, [rip + sa_const_OK_MSG]
    mov rsi, 9
    call sa_print_bytes
    mov rax, 0
    jmp .Lmain_ret
.Lmain_L_ERR:
    lea rdi, [rip + sa_const_ERR_MSG]
    mov rsi, 10
    call sa_print_bytes
    mov rax, 1
    jmp .Lmain_ret
.Lmain_ret:
    leave
    pop rbx
    pop rcx
    ret
