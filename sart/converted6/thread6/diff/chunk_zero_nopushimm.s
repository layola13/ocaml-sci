    .globl sa_f_z
    .type sa_f_z, @function
sa_f_z:
    push rbp
    mov rbp, rsp
    sub rsp, 48
    lea rax, [rbp-48]
    mov qword ptr [rax], 0
    mov qword ptr [rax+8], 0
    mov qword ptr [rax+16], 0
    mov qword ptr [rax+24], 0
    mov qword ptr [rax+32], 0
    lea rax, [rbp-16]
    mov qword ptr [rax+8], 0
    mov qword ptr [rax], 0
    mov rax, [rbp-48]
    leave
    ret
