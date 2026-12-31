    .globl sa_f_fib
    .type sa_f_fib, @function
sa_f_fib:
    push rax
    push rbx
    push rbp
    mov rbp, rsp
    sub rsp, 64
    mov rbx, rdi
.Lfib_L_ENTRY:
    mov rax, rbx
    cmp rax, 2
    jge .Lfib_L_REC
.Lfib_L_BASE:
    mov rax, rbx
    jmp .Lfib_ret
.Lfib_L_REC:
    lea rax, [rbx-1]
    mov [rbp-24], rax
    mov rdi, [rbp-24]
    call sa_f_fib
    mov [rbp-32], rax
    lea rax, [rbx-2]
    mov [rbp-40], rax
    mov rdi, [rbp-40]
    call sa_f_fib
    mov [rbp-48], rax
    mov rax, [rbp-32]
    add rax, [rbp-48]
    mov [rbp-56], rax
    jmp .Lfib_ret
.Lfib_ret:
    leave
    pop rbx
    pop rcx
    ret
