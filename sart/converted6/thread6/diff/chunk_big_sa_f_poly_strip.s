    .globl sa_f_poly
    .type sa_f_poly, @function
sa_f_poly:
    push rbx
    push r12
    push rbp
    mov rbp, rsp
    sub rsp, 480
    mov [rbp-216], rdi
.Lpoly_L_ENTRY:
    lea rax, [rbp-480]
    mov qword ptr [rax+192], 0
    mov qword ptr [rax+200], 0
    mov qword ptr [rax+208], 0
    mov qword ptr [rax+216], 0
    mov qword ptr [rax+224], 0
    mov qword ptr [rax+232], 0
    mov qword ptr [rax+240], 0
    mov qword ptr [rax+248], 0
    mov r12, rax
    mov ecx, 1
    mov [rax], rcx
    mov ecx, 2
    mov [rax + 8], rcx
    mov ecx, 3
    mov [rax + 16], rcx
    mov ecx, 4
    mov [rax + 24], rcx
    mov ecx, 5
    mov [rax + 32], rcx
    mov ecx, 6
    mov [rax + 40], rcx
    mov ecx, 7
    mov [rax + 48], rcx
    mov ecx, 8
    mov [rax + 56], rcx
    mov ecx, 9
    mov [rax + 64], rcx
    mov ecx, 10
    mov [rax + 72], rcx
    mov ecx, 11
    mov [rax + 80], rcx
    mov ecx, 12
    mov [rax + 88], rcx
    mov ecx, 13
    mov [rax + 96], rcx
    mov ecx, 14
    mov [rax + 104], rcx
    mov ecx, 15
    mov [rax + 112], rcx
    mov ecx, 16
    mov [rax + 120], rcx
    mov ecx, 17
    mov [rax + 128], rcx
    mov ecx, 18
    mov [rax + 136], rcx
    mov ecx, 19
    mov [rax + 144], rcx
    mov ecx, 20
    mov [rax + 152], rcx
    mov ecx, 21
    mov [rax + 160], rcx
    mov ecx, 22
    mov [rax + 168], rcx
    mov ecx, 23
    mov [rax + 176], rcx
    mov ecx, 24
    mov [rax + 184], rcx
    mov rbx, [rbp-216]
    add rbx, 0
    mov rax, [rax]
    mov [rbp-24], rax
    add rbx, [rbp-24]
    mov rax, r12
    mov rax, [rax + 8]
    mov [rbp-32], rax
    add rbx, [rbp-32]
    mov rax, r12
    mov rax, [rax + 16]
    mov [rbp-120], rax
    add rbx, [rbp-120]
    mov rax, r12
    mov rax, [rax + 24]
    mov [rbp-160], rax
    add rbx, [rbp-160]
    mov rax, r12
    mov rax, [rax + 32]
    mov [rbp-168], rax
    add rbx, [rbp-168]
    mov rax, r12
    mov rax, [rax + 40]
    mov [rbp-176], rax
    add rbx, [rbp-176]
    mov rax, r12
    mov rax, [rax + 48]
    mov [rbp-184], rax
    add rbx, [rbp-184]
    mov rax, r12
    mov rax, [rax + 56]
    mov [rbp-192], rax
    add rbx, [rbp-192]
    mov rax, r12
    mov rax, [rax + 64]
    mov [rbp-200], rax
    add rbx, [rbp-200]
    mov rax, r12
    mov rax, [rax + 72]
    mov [rbp-208], rax
    add rbx, [rbp-208]
    mov rax, r12
    mov rax, [rax + 80]
    mov [rbp-40], rax
    add rbx, [rbp-40]
    mov rax, r12
    mov rax, [rax + 88]
    mov [rbp-48], rax
    add rbx, [rbp-48]
    mov rax, r12
    mov rax, [rax + 96]
    mov [rbp-56], rax
    add rbx, [rbp-56]
    mov rax, r12
    mov rax, [rax + 104]
    mov [rbp-64], rax
    add rbx, [rbp-64]
    mov rax, r12
    mov rax, [rax + 112]
    mov [rbp-72], rax
    add rbx, [rbp-72]
    mov rax, r12
    mov rax, [rax + 120]
    mov [rbp-80], rax
    add rbx, [rbp-80]
    mov rax, r12
    mov rax, [rax + 128]
    mov [rbp-88], rax
    add rbx, [rbp-88]
    mov rax, r12
    mov rax, [rax + 136]
    mov [rbp-96], rax
    add rbx, [rbp-96]
    mov rax, r12
    mov rax, [rax + 144]
    mov [rbp-104], rax
    add rbx, [rbp-104]
    mov rax, r12
    mov rax, [rax + 152]
    mov [rbp-112], rax
    add rbx, [rbp-112]
    mov rax, r12
    mov rax, [rax + 160]
    mov [rbp-128], rax
    add rbx, [rbp-128]
    mov rax, r12
    mov rax, [rax + 168]
    mov [rbp-136], rax
    add rbx, [rbp-136]
    mov rax, r12
    mov rax, [rax + 176]
    mov [rbp-144], rax
    add rbx, [rbp-144]
    mov rax, r12
    mov rax, [rax + 184]
    mov [rbp-152], rax
    add rbx, [rbp-152]
    mov rdi, rbx
    call sa_f_sink
    mov rax, rbx
    jmp .Lpoly_ret
.Lpoly_ret:
    leave
    pop r12
    pop rbx
    ret
