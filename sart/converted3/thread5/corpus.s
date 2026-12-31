.intel_syntax noprefix
.text
.globl main
.type main, @function
.hidden helper
.weak weak_fn
.globl data_obj
.type data_obj, @object
.set main_alias, main
main:
    push rbp
    mov rbp, rsp
    push rbx
    push r12
    push 42
    push -8
    push 100000
    push qword ptr [rbp - 8]
    pop rax
    pop qword ptr [rbp - 16]
    mov rax, rbx
    mov eax, ecx
    mov ax, cx
    mov al, cl
    mov ah, bh
    mov spl, bpl
    mov r8b, r15b
    mov r8, r15
    mov rax, qword ptr [rbp - 8]
    mov eax, dword ptr [rbx + rcx*4 - 32]
    mov ax, word ptr [r12 + 16]
    mov al, byte ptr [rsp]
    mov qword ptr [rbp], rax
    mov dword ptr [r13 + r14*2 + 8], ecx
    mov byte ptr [rax], cl
    mov rax, 0
    mov rax, -1
    mov rax, 2147483647
    mov rax, 3000000000
    mov rax, 5000000000
    mov eax, 4294967295
    mov ax, 65535
    mov al, 255
    mov r9, -123456789
    movabs rax, -9223372036854775808
    movabs r10, 0x123456789abcdef0
    mov qword ptr [rbp - 24], 7
    mov qword ptr [rbp - 32], -100000
    mov dword ptr [rax], 305419896
    mov word ptr [rax], 4660
    mov byte ptr [rax], 127
    mov rax, ext_sym
    mov eax, ext_sym
    movabs rax, ext_sym
    lea rax, [rip + msg]
    lea rdi, [rip + .Lstr]
    lea rax, [rbx + rcx*8 + 64]
    lea rax, [rcx*4 + 16]
    lea rax, [4096]
    mov rax, [ext_sym]
    mov rax, [rbp]
    mov rax, [rsp + 8]
    mov rax, [r12]
    mov rax, [r13 + 8]
    add rax, rbx
    or eax, ecx
    adc ax, cx
    sbb al, cl
    and rax, qword ptr [rbp - 8]
    sub rax, 24
    xor eax, eax
    cmp rax, -1
    cmp qword ptr [rip + data_obj], 0
    add qword ptr [rbp - 8], 1
    sub dword ptr [rax], 100000
    xor byte ptr [rax], 255
    add r8, r9
    cmp r15b, 3
    test rax, rax
    test al, al
    test qword ptr [rbp - 8], rax
    test rax, 255
    test dword ptr [rax], 65535
    shl rax, 1
    shr rax, 63
    sar rbx, cl
    rol eax, 3
    ror al, 1
    rcl rax, cl
    rcr rax, 2
    shl qword ptr [rbp - 8], 4
    imul rax
    imul qword ptr [rbp - 8]
    imul rax, rbx
    imul rax, qword ptr [rbp - 16]
    imul rax, 7
    imul rax, -100000
    imul rax, rbx, 7
    imul rax, qword ptr [rbp - 8], -300
    movzx eax, byte ptr [rsi]
    movzx rax, cx
    movsx rax, word ptr [rdi + 2]
    movsx rax, dword ptr [rax + 24]
    movsx eax, edx
    movsxd rax, ecx
    movsxd rax, dword ptr [rbp - 4]
    xchg rax, rbx
    xchg al, cl
    xchg qword ptr [rbp - 8], rax
    xchg rax, qword ptr [rbp - 16]
    lock add qword ptr [rip + data_obj], rax
    lock inc qword ptr [rax]
    lock cmpxchg qword ptr [rbp - 8], rcx
    lock xadd dword ptr [rax], ecx
    cmpxchg al, cl
    xadd rax, rbx
    bt rax, rcx
    bts qword ptr [rbp - 8], 5
    btr rax, 63
    btc eax, edx
    setne al
    sete byte ptr [rbp - 1]
    seta r8b
    cmovne rax, rcx
    cmove rax, qword ptr [rbp - 8]
    cmovae r9, r10
    mul rbx
    div qword ptr [rbp - 8]
    idiv rcx
    neg rax
    not dword ptr [rax]
    inc rax
    dec byte ptr [rbp - 1]
    inc r15
    nop
    nop rax
    nop dword ptr [rax + rax]
    pause
    mfence
    sfence
    lfence
    rdtsc
    cld
    std
    int3
    int 128
    cqo
    cdq
    cwd
    cltq
    cbtw
    bsf rax, rbx
    bsr rax, qword ptr [rbp - 8]
    popcnt eax, ecx
    lzcnt rax, rbx
    tzcnt rax, rbx
    bswap eax
    bswap r9
    call ext_fn
    call helper
    call rax
    call qword ptr [rbp - 8]
    jmp .Lloop
.Lloop:
    dec rcx
    jne .Lloop
    je .Ldone
    ja .Ldone
    jae .Ldone
    jb .Ldone
    jbe .Ldone
    jg .Ldone
    jge .Ldone
    jl .Ldone
    jle .Ldone
    jo .Ldone
    jno .Ldone
    js .Ldone
    jns .Ldone
    jp .Ldone
    jnp .Ldone
    jz .Ldone
    jnz .Ldone
    jc .Ldone
    jnc .Ldone
    jnae .Ldone
    jnbe .Ldone
    jnge .Ldone
    jnle .Ldone
    jmp ext_fn
    jmp rax
    jmp qword ptr [rip + data_obj]
.Ldone:
    movsd xmm0, qword ptr [rbp - 8]
    movsd qword ptr [rbp - 16], xmm0
    movss xmm1, dword ptr [rax]
    movaps xmm2, xmm3
    movapd xmm4, [rax]
    movups [rax], xmm5
    movupd xmm6, [rbx]
    movdqa xmm7, xmm8
    movdqu [rax], xmm9
    movq xmm0, rax
    movq rax, xmm0
    movq xmm1, xmm2
    movd xmm3, eax
    movd eax, xmm3
    movq rax, rbx
    addsd xmm0, xmm1
    mulsd xmm0, qword ptr [rip + msg]
    subsd xmm0, xmm2
    divsd xmm0, xmm3
    minsd xmm0, xmm4
    maxsd xmm0, xmm5
    addss xmm1, xmm2
    mulss xmm1, xmm3
    subss xmm1, xmm4
    divss xmm1, xmm5
    minss xmm1, xmm6
    maxss xmm1, xmm7
    xorps xmm1, xmm1
    xorpd xmm0, xmm0
    andps xmm2, xmm3
    andpd xmm2, xmm4
    orps xmm2, xmm5
    orpd xmm2, xmm6
    addps xmm2, xmm7
    addpd xmm2, xmm8
    mulps xmm2, xmm9
    mulpd xmm2, xmm10
    subps xmm2, xmm11
    subpd xmm2, xmm12
    ucomisd xmm0, xmm1
    comisd xmm0, qword ptr [rbp - 8]
    ucomiss xmm1, xmm2
    comiss xmm1, xmm3
    cvtsi2sd xmm0, rax
    cvtsi2sd xmm0, dword ptr [rbp - 4]
    cvtsi2ss xmm1, eax
    cvttsd2si rax, xmm0
    cvtsd2si eax, xmm0
    cvttss2si rax, xmm1
    cvtss2si eax, xmm1
    cvtss2sd xmm0, xmm1
    cvtsd2ss xmm1, xmm0
    sqrtsd xmm0, xmm1
    sqrtss xmm1, xmm2
    roundsd xmm0, xmm1, 2
    roundss xmm1, xmm2, 9
    fld1
    fldl2t
    fldl2e
    fldpi
    fldlg2
    fldln2
    fldz
    fyl2x
    fptan
    fpatan
    fsqrt
    fld st(3)
    fst st(1)
    fstp st(2)
    fld dword ptr [rbp - 4]
    fld qword ptr [rbp - 8]
    fst dword ptr [rbp - 4]
    fstp qword ptr [rbp - 8]
    fild dword ptr [rbp - 4]
    fild qword ptr [rbp - 8]
    fistp dword ptr [rbp - 4]
    fistp qword ptr [rbp - 8]
    fadd st(0), st(1)
    fmul st(0), st(2)
    fsub st(0), st(3)
    fdiv st(0), st(4)
    faddp st(1), st(0)
    fmulp st(2), st(0)
    fsubp st(3), st(0)
    fdivp st(4), st(0)
    faddp
    fmulp
    fadd dword ptr [rbp - 4]
    fmul qword ptr [rbp - 8]
    fsub dword ptr [rbp - 4]
    fdiv qword ptr [rbp - 8]
    rep movsb
    rep movsq
    rep stosb
    rep lodsq
    repe cmpsb
    repne scasb
    movsb
    stosq
    leave
    ret
helper:
    ret 8
weak_fn:
    ud2
    .quad msg
    .quad main
    .pushsection .text.foo,"axG",@progbits,main,comdat
foo_fn:
    ret
    .popsection
    .section .rodata
msg:
    .ascii "hi\0"
    .align 8
.Lstr:
    .byte 7
    .section .data
data_obj:
    .quad 42
    .word 4660, -2
    .long 305419896, -1
    .fill 3, 2, 4660
    .section .bss
buf:
    .zero 16
    .section .note.GNU-stack,"",@progbits
