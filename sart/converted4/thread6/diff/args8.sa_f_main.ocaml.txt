    .globl sa_f_main
    .type sa_f_main, @function
sa_f_main:
    push rbp
    mov rbp, rsp
    sub rsp, 16
.Lmain_L_ENTRY:
    push 8
    push 7
    mov rdi, 1
    mov rsi, 2
    mov rdx, 3
    mov rcx, 4
    mov r8, 5
    mov r9, 6
    call sa_f_sum8
    add rsp, 16
    mov [rbp-8], rax
    cmp rax, 36
    jne .Lmain_L_ERR
.Lmain_L_OK:
    lea rdi, [rip + sa_const_OK_MSG]
    mov rsi, 8
    call sa_print_bytes
    mov rax, 0
    jmp .Lmain_ret
.Lmain_L_ERR:
    mov rax, 1
    jmp .Lmain_ret
.Lmain_ret:
    leave
    ret
