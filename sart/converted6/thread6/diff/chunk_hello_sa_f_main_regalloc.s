    .globl sa_f_main
    .type sa_f_main, @function
sa_f_main:
    push rbp
    mov rbp, rsp
    sub rsp, 16
.Lmain_L_ENTRY:
    lea rdi, [rip + sa_const_GREETING]
    mov rsi, 16
    call sa_print_bytes
    mov rax, 0
    jmp .Lmain_ret
.Lmain_ret:
    leave
    ret
