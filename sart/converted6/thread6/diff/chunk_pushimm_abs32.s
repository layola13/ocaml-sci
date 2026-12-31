    .globl sa_f_p
    .type sa_f_p, @function
sa_f_p:
    push rbp
    mov rbp, rsp
    sub rsp, 16
    mov edi, 127
    call sa_f_helper
    mov edi, 128
    call sa_f_helper
    mov rdi, -128
    call sa_f_helper
    mov rdi, -129
    call sa_f_helper
    mov eax, 0
    leave
    ret
