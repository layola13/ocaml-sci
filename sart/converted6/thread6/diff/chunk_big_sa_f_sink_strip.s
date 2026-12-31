    .globl sa_f_sink
    .type sa_f_sink, @function
sa_f_sink:
    push rbp
    mov rbp, rsp
    sub rsp, 16
    mov [rbp-8], rdi
.Lsink_L_ENTRY:
    mov rax, [rbp-8]
    add rax, 1
    mov [rbp-16], rax
    jmp .Lsink_ret
.Lsink_ret:
    leave
    ret
