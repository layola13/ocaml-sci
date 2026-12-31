    .globl sa_f_deep
    .type sa_f_deep, @function
sa_f_deep:
    push rbp
    mov rbp, rsp
    sub rsp, 256
    mov rax, rdi
    mov [rbp-200], rax
    mov rax, [rbp-200]
    add rax, 1
    mov [rbp-208], rax
    mov rax, [rbp-208]
    mov [rbp-16], rax
    mov rax, [rbp-16]
    leave
    ret
