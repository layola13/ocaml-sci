    .globl sa_f_bail
    .type sa_f_bail, @function
sa_f_bail:
    push rbp
    mov rbp, rsp
    sub rsp, 16
    mov rax, rbp
    mov rdi, 5
    leave
    ret
