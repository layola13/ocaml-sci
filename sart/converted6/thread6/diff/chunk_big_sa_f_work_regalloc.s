    .globl sa_f_work
    .type sa_f_work, @function
sa_f_work:
    push rax
    push rbx
    push r12
    push r13
    push rbp
    mov rbp, rsp
    sub rsp, 128
    mov [rbp-8], rdi
.Lwork_L_ENTRY:
    lea rax, [rbp-128]
    mov qword ptr [rax+24], 0
    mov qword ptr [rax+32], 0
    mov qword ptr [rax+40], 0
    mov qword ptr [rax+48], 0
    mov qword ptr [rax+56], 0
    mov r13, rax
    mov rcx, 7
    mov [rax], rcx
    mov rcx, 11
    mov [rax + 8], rcx
    mov rcx, 13
    mov [rax + 16], rcx
    mov r12, 0
    mov rbx, 0
.Lwork_L_HEAD:
    mov rax, rbx
    cmp rax, [rbp-8]
    jge .Lwork_L_DONE
.Lwork_L_BODY:
    mov rax, r13
    mov rax, [rax]
    mov [rbp-48], rax
    add r12, [rbp-48]
    add rbx, 1
    jmp .Lwork_L_HEAD
.Lwork_L_DONE:
    mov rax, r13
    mov rax, [rax + 8]
    mov [rbp-56], rax
    add r12, [rbp-56]
    mov rax, r12
    jmp .Lwork_ret
.Lwork_ret:
    leave
    pop r13
    pop r12
    pop rbx
    pop rcx
    ret
