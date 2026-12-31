    .globl sa_f_c
    .type sa_f_c, @function
sa_f_c:
    push rax
    push rbx
    push r12
    push rbp
    mov rbp, rsp
    sub rsp, 48
    mov rax, rdi
    add rax, 3
    mov [rbp-8], rax
    mov rdi, [rbp-8]
    call sa_f_helper
    mov [rbp-16], rax
    mov rax, [rbp-8]
    add rax, [rbp-16]
    mov [rbp-24], rax
    mov rax, [rbp-24]
    cmp rax, 0
    je .Lc_zero
    mov rax, 1
    jmp .Lc_ret
.Lc_zero:
    xor eax, eax
.Lc_ret:
    leave
    pop r12
    pop rbx
    pop rcx
    ret
