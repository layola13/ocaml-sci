    .globl sa_f_main
    .type sa_f_main, @function
sa_f_main:
    push rbp
    mov rbp, rsp
    sub rsp, 16
.Lmain_L_ENTRY:
    push 8
    push 7
    mov edi, 1
    mov esi, 2
    mov edx, 3
    mov ecx, 4
    mov r8d, 5
    mov r9d, 6
    call sa_f_sum8
    add rsp, 16
    mov [rbp-8], rax
    cmp rax, 36
    jne .Lmain_L_ERR
.Lmain_L_OK:
    lea rdi, [rip + sa_const_OK_MSG]
    mov esi, 8
    call sa_print_bytes
    mov eax, 0
    jmp .Lmain_ret
.Lmain_L_ERR:
    mov eax, 1
    jmp .Lmain_ret
.Lmain_ret:
    leave
    ret
