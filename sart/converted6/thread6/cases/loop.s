    .globl sa_f_loop
    .type sa_f_loop, @function
sa_f_loop:
    push rax
    push rbx
    push rbp
    mov rbp, rsp
    sub rsp, 64
    mov rbx, rdi
    mov rax, 0
    mov [rbp-8], rax
.Lloop_head:
    mov rax, [rbp-8]
    cmp rax, rbx
    jge .Lloop_done
    mov rax, [rbp-8]
    add rax, 1
    mov [rbp-8], rax
    jmp .Lloop_head
.Lloop_done:
    mov rax, [rbp-8]
    jmp .Lloop_ret
.Lloop_ret:
    leave
    pop rbx
    pop rcx
    ret
