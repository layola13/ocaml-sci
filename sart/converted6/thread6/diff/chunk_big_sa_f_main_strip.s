    .globl sa_f_main
    .type sa_f_main, @function
sa_f_main:
    push rbp
    mov rbp, rsp
    sub rsp, 32
.Lmain_L_ENTRY:
    mov edi, 0
    call sa_f_poly
    mov [rbp-8], rax
    mov edi, 4
    call sa_f_work
    mov [rbp-16], rax
    mov rax, [rbp-8]
    add rax, [rbp-16]
    mov [rbp-24], rax
    cmp rax, 339
    jne .Lmain_L_ERR
.Lmain_L_OK:
    lea rdi, [rip + sa_const_OK_MSG]
    mov esi, 7
    call sa_print_bytes
    mov eax, 0
    jmp .Lmain_ret
.Lmain_L_ERR:
    lea rdi, [rip + sa_const_ERR_MSG]
    mov esi, 8
    call sa_print_bytes
    mov eax, 1
    jmp .Lmain_ret
.Lmain_ret:
    leave
    ret
