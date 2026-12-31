    .globl sa_f_sum8
    .type sa_f_sum8, @function
sa_f_sum8:
    push rbp
    mov rbp, rsp
    sub rsp, 128
    mov [rbp-8], rdi
    mov [rbp-16], rsi
    mov [rbp-24], rdx
    mov [rbp-32], rcx
    mov [rbp-40], r8
    mov [rbp-48], r9
    mov rax, [rbp + 16]
    mov [rbp-56], rax
    mov rax, [rbp + 24]
    mov [rbp-64], rax
.Lsum8_L_ENTRY:
    mov rax, [rbp-8]
    add rax, [rbp-16]
    mov [rbp-72], rax
    add rax, [rbp-24]
    mov [rbp-80], rax
    add rax, [rbp-32]
    mov [rbp-88], rax
    add rax, [rbp-40]
    mov [rbp-96], rax
    add rax, [rbp-48]
    mov [rbp-104], rax
    add rax, [rbp-56]
    mov [rbp-112], rax
    add rax, [rbp-64]
    mov [rbp-120], rax
    jmp .Lsum8_ret
.Lsum8_ret:
    leave
    ret
