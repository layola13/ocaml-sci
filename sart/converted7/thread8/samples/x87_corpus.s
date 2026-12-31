# round7 self-written x87 / numeric-label / census-gap corpus
    .intel_syntax noprefix
    .text
    .globl _start
_start:
    fchs
    fabs
    ftst
    fxam
    fnop
    f2xm1
    fxtract
    fprem1
    fdecstp
    fincstp
    fprem
    fyl2xp1
    fsincos
    frndint
    fscale
    fsin
    fcos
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
    fucompp
    fcompp
    fninit
    fnclex
    finit
    fclex
    fwait
    wait
    fxch
    fxch st(3)
    fcom
    fcomp
    fucom
    fucomp
    fcom st(2)
    fcomp st(2)
    fucom st(2)
    fucomp st(2)
    ffree st(2)
    ffreep st(2)
    fcomi st(2)
    fucomi st(0), st(2)
    fcomip st, st(2)
    fucomip st(0), st(2)
    fcmovb st(0), st(2)
    fcmove st(0), st(2)
    fcmovbe st(0), st(2)
    fcmovu st(0), st(2)
    fcmovnb st(0), st(2)
    fcmovne st(0), st(2)
    fcmovnbe st(0), st(2)
    fcmovnu st(0), st(2)
    fld st(0)
    fst st(1)
    fstp st(1)
    fadd st(1)
    fmul st(0), st(1)
    fsub st(0), st(1)
    fdiv st(0), st(1)
    fsubr st(0), st(1)
    fdivr st(0), st(1)
    faddp
    fmulp
    fsubp
    fdivp
    fsubrp
    fdivrp
    faddp st(1), st(0)
    fsubp st(1), st(0)
    fdivp st(1), st(0)
    fsubrp st(1), st(0)
    fdivrp st(1), st(0)
    fld dword ptr [rsp]
    fld qword ptr [rsp]
    fld tbyte ptr [rsp]
    fst dword ptr [rsp]
    fst qword ptr [rsp]
    fstp dword ptr [rsp]
    fstp qword ptr [rsp]
    fstp tbyte ptr [rsp]
    fild word ptr [rsp]
    fild dword ptr [rsp]
    fild qword ptr [rsp]
    fist word ptr [rsp]
    fist dword ptr [rsp]
    fistp word ptr [rsp]
    fistp dword ptr [rsp]
    fistp qword ptr [rsp]
    fadd dword ptr [rsp]
    fmul qword ptr [rsp]
    fsub dword ptr [rsp]
    fsubr qword ptr [rsp]
    fdiv dword ptr [rsp]
    fdivr qword ptr [rsp]
    fiadd word ptr [rsp]
    fimul dword ptr [rsp]
    ficom word ptr [rsp]
    ficomp dword ptr [rsp]
    fisub word ptr [rsp]
    fisubr dword ptr [rsp]
    fidiv word ptr [rsp]
    fidivr dword ptr [rsp]
    fldcw word ptr [rsp]
    fnstcw word ptr [rsp]
    fstcw word ptr [rsp]
    fnstsw word ptr [rsp]
    fstsw word ptr [rsp]
    fnstsw ax
    fstsw ax
    fldenv [rsp]
    fnstenv [rsp]
    fstenv [rsp]
    frstor [rsp]
    fnsave [rsp]
    fsave [rsp]
    fbld tbyte ptr [rsp]
    fbstp tbyte ptr [rsp]
    clc
    stc
    cmc
    cli
    sti
    cpuid
    aesenc xmm0, xmm1
    aesenclast xmm0, xmm1
    aesdec xmm0, xmm1
    aesdeclast xmm0, xmm1
    aesimc xmm0, xmm1
    aeskeygenassist xmm0, xmm1, 1
    pshufb xmm0, xmm1
    pmulld xmm0, xmm1
    pclmulqdq xmm0, xmm1, 0x11
    pand xmm0, xmm1
    pandn xmm0, xmm1
    por xmm0, xmm1
    pxor xmm0, xmm1
    paddb xmm0, xmm1
    psubq xmm0, xmm1
    pcmpeqb xmm0, xmm1
    psllw xmm0, 4
    psrlw xmm0, xmm1
    psraw xmm0, 4
    pslld xmm0, 4
    psrld xmm0, xmm1
    psrad xmm0, 4
    psllq xmm0, 4
    psrlq xmm0, xmm1
    pslldq xmm0, 8
    psrldq xmm0, 8
    rep movsb
    rep movsd
    rep movsq
    rep stosb
    rep stosd
    repe cmpsb
    movsd xmm0, xmm1
    xor eax, eax
    test eax, eax
    jz 1f
    mov eax, 1
1:
    test eax, eax
    jnz 1f
    mov eax, 2
1:
    dec eax
    jnz 1b
    xor ecx, ecx
2:
    inc ecx
    cmp ecx, 3
    loop 2b
    jrcxz 3f
    mov eax, 3
3:
    jmp 1f
    mov eax, 4
1:
    mov edi, 0
    mov eax, 231
    syscall
    .section .note.GNU-stack,"",@progbits
