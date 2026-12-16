(* Native implementation of the published sa_unicode_normalize buffer contract.
   All scratch state is invocation-local. The data tables come from the pinned
   Unicode 15.1 UCD, not from another emitter or the host locale. *)
let emit put ~panic =
  put {|
sa_unicode_normalize:
    test rsi, rsi
    je .Lsa_unorm_empty
    cmp rsi, 2147483647
    ja .Lsa_unorm_fail
    test rdi, rdi
    jz .Lsa_unorm_fail
    cmp edx, 3
    ja .Lsa_unorm_fail
    push rbp
    mov rbp, rsp
    push rbx
    push r12
    push r13
    push r14
    push r15
    sub rsp, 88
    mov [rsp], rdi                  # borrowed input
    mov [rsp+8], rsi
    mov [rsp+16], edx                # form, 0=NFC 1=NFD 2=NFKC 3=NFKD
    mov [rsp+24], rcx                 # caller's output
    mov [rsp+32], r8
    xor r12d, r12d
    xor r13d, r13d
.Lsa_unorm_count:
    cmp r12, [rsp+8]
    jae .Lsa_unorm_map
    mov rdi, [rsp]
    mov rsi, [rsp+8]
    mov rdx, r12
    call .Lsa_str_decode
    test eax, eax
    jz .Lsa_unorm_fail
    add r12, r9
    mov edi, r8d
    mov esi, [rsp+16]
    lea rdx, [rsp+56]
    call .Lsa_unorm_decomp
    add r13, rdx
    jmp .Lsa_unorm_count
.Lsa_unorm_map:
    # One 32-bit word per decomposed scalar, with a second run workspace.
    # The input has at most INT32_MAX bytes and each mapping fits in a byte.
    lea rsi, [r13*8]
    mov [rsp+40], rsi
    xor edi, edi
    mov edx, 3
    mov r10d, 0x22                   # anonymous, private
    mov r8, -1
    xor r9d, r9d
    mov eax, 9
    syscall
    test rax, rax
    js .Lsa_unorm_fail
    mov rbx, rax
    xor r12d, r12d
    xor r14d, r14d
.Lsa_unorm_fill:
    cmp r12, [rsp+8]
    jae .Lsa_unorm_sort
    mov rdi, [rsp]
    mov rsi, [rsp+8]
    mov rdx, r12
    call .Lsa_str_decode
    test eax, eax
    jz .Lsa_unorm_fail
    add r12, r9
    mov edi, r8d
    mov esi, [rsp+16]
    lea rdx, [rsp+56]
    call .Lsa_unorm_decomp
    lea rcx, [r14+rdx]
    cmp rcx, r13
    ja .Lsa_unorm_fail
    lea rdi, [rbx+r14*4]
    mov r14, rcx
    mov rsi, rax
    mov rcx, rdx
    cld
    rep movsd
    jmp .Lsa_unorm_fill
.Lsa_unorm_sort:
    cmp r14, r13
    jne .Lsa_unorm_fail
    mov rdi, rbx
    lea rsi, [rbx+r13*4]
    mov rdx, r14
    call .Lsa_unorm_order
    test dword ptr [rsp+16], 1
    jnz .Lsa_unorm_measure
    mov rdi, rbx
    mov rsi, r14
    call .Lsa_unorm_compose
    mov r14, rax
.Lsa_unorm_measure:
    xor r12d, r12d
    xor r15d, r15d
.Lsa_unorm_measure_next:
    cmp r12, r14
    jae .Lsa_unorm_output
    mov eax, [rbx+r12*4]
    and eax, 0x1fffff
    inc r12
    inc r15
    cmp eax, 0x80
    jb .Lsa_unorm_measure_next
    inc r15
    cmp eax, 0x800
    jb .Lsa_unorm_measure_next
    inc r15
    cmp eax, 0x10000
    jb .Lsa_unorm_measure_next
    inc r15
    jmp .Lsa_unorm_measure_next
.Lsa_unorm_output:
    cmp r15, 2147483647
    ja .Lsa_unorm_fail
    mov [rsp+48], r15
    mov rdi, [rsp+24]
    test rdi, rdi
    jz .Lsa_unorm_unmap
    cmp r15, [rsp+32]
    ja .Lsa_unorm_unmap               # no partial output on a short buffer
    cmp qword ptr [rsp+32], 2147483647
    ja .Lsa_unorm_fail
    xor r12d, r12d
.Lsa_unorm_write_next:
    cmp r12, r14
    jae .Lsa_unorm_output_end
    mov edx, [rbx+r12*4]
    and edx, 0x1fffff
    inc r12
    cmp edx, 0x80
    jb .Lsa_unorm_write_ascii
    cmp edx, 0x800
    jb .Lsa_unorm_write_two
    cmp edx, 0x10000
    jb .Lsa_unorm_write_three
    mov eax, edx
    shr eax, 18
    or eax, 0xf0
    mov [rdi], al
    inc rdi
    mov eax, edx
    shr eax, 12
    and eax, 63
    or eax, 0x80
    jmp .Lsa_unorm_write_mid
.Lsa_unorm_write_three:
    mov eax, edx
    shr eax, 12
    or eax, 0xe0
.Lsa_unorm_write_mid:
    mov [rdi], al
    inc rdi
    mov eax, edx
    shr eax, 6
    and eax, 63
    or eax, 0x80
    jmp .Lsa_unorm_write_pair
.Lsa_unorm_write_two:
    mov eax, edx
    shr eax, 6
    or eax, 0xc0
.Lsa_unorm_write_pair:
    mov [rdi], al
    inc rdi
    and edx, 63
    or edx, 0x80
.Lsa_unorm_write_ascii:
    mov [rdi], dl
    inc rdi
    jmp .Lsa_unorm_write_next
.Lsa_unorm_output_end:
    cmp r15, [rsp+32]
    jae .Lsa_unorm_unmap
    mov byte ptr [rdi], 0            # ICU terminates only if there is room
.Lsa_unorm_unmap:
    mov rdi, rbx
    mov rsi, [rsp+40]
    mov eax, 11
    syscall
    mov rax, [rsp+48]
    add rsp, 88
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    pop rbp
    ret
.Lsa_unorm_empty:
    xor eax, eax
    ret
.Lsa_unorm_fail:
    mov eax, 1
|};
  panic put;
  put {|
    # EDI scalar, ESI form, RDX 12 bytes of local scratch.
    # Returns RAX pointer to packed scalars and EDX count; top byte is CCC.
.Lsa_unorm_decomp:
    mov r10, rdx
    cmp edi, 0x80
    jb .Lsa_unorm_unmapped
    lea eax, [rdi-0xac00]
    cmp eax, 11172
    jae .Lsa_unorm_decomp_lookup
    xor edx, edx
    mov ecx, 588
    div ecx
    add eax, 0x1100
    mov [r10], eax
    mov eax, edx
    xor edx, edx
    mov ecx, 28
    div ecx
    add eax, 0x1161
    mov [r10+4], eax
    mov rax, r10
    test edx, edx
    jz .Lsa_unorm_decomp_lv
    add edx, 0x11a7
    mov [r10+8], edx
    mov edx, 3
    ret
.Lsa_unorm_decomp_lv:
    mov edx, 2
    ret
.Lsa_unorm_decomp_lookup:
    lea r8, [rip+.Lsa_unorm_entries]
    lea r9, [rip+.Lsa_unorm_entries_end]
    sub r9, r8
    shr r9, 4
    xor ecx, ecx
.Lsa_unorm_decomp_search:
    cmp ecx, r9d
    jae .Lsa_unorm_unmapped
    lea eax, [rcx+r9]
    shr eax, 1
    mov r11d, eax
    shl r11, 4
    add r11, r8
    cmp edi, [r11]
    jb .Lsa_unorm_decomp_left
    ja .Lsa_unorm_decomp_right
    mov ecx, [r11+4]
    mov edx, ecx
    test esi, 2
    jnz .Lsa_unorm_decomp_compat
    shr edx, 8
    mov eax, [r11+8]
    jmp .Lsa_unorm_decomp_result
.Lsa_unorm_decomp_compat:
    shr edx, 16
    mov eax, [r11+12]
.Lsa_unorm_decomp_result:
    and edx, 255
    jz .Lsa_unorm_decomp_single
    lea r8, [rip+.Lsa_unorm_pool]
    lea rax, [r8+rax*4]
    ret
.Lsa_unorm_decomp_left:
    mov r9d, eax
    jmp .Lsa_unorm_decomp_search
.Lsa_unorm_decomp_right:
    lea ecx, [rax+1]
    jmp .Lsa_unorm_decomp_search
.Lsa_unorm_decomp_single:
    mov edx, ecx
    and edx, 255
    jmp .Lsa_unorm_pack_single
.Lsa_unorm_unmapped:
    xor edx, edx
.Lsa_unorm_pack_single:
    shl edx, 24
    or edx, edi
    mov [r10], edx
    mov rax, r10
    mov edx, 1
    ret

    # RDI packed scalars, RSI workspace of the same capacity, RDX count.
    # Reorder only non-starter runs; use stable buckets for unordered runs.
.Lsa_unorm_order:
    push rbx
    push r12
    push r13
    push r14
    push r15
    sub rsp, 2048
    mov r12, rdi
    mov r13, rsi
    mov r14, rdx
    xor r15d, r15d
.Lsa_unorm_order_next:
    cmp r15, r14
    jae .Lsa_unorm_order_return
    mov eax, [r12+r15*4]
    shr eax, 24
    jnz .Lsa_unorm_order_start
    inc r15
    jmp .Lsa_unorm_order_next
.Lsa_unorm_order_start:
    mov rbx, r15
    xor r8d, r8d
    xor r9d, r9d
.Lsa_unorm_order_run:
    cmp r15, r14
    jae .Lsa_unorm_order_run_end
    mov eax, [r12+r15*4]
    shr eax, 24
    jz .Lsa_unorm_order_run_end
    cmp eax, r8d
    jae .Lsa_unorm_order_ordered
    mov r9d, 1
.Lsa_unorm_order_ordered:
    mov r8d, eax
    inc r15
    jmp .Lsa_unorm_order_run
.Lsa_unorm_order_run_end:
    test r9d, r9d
    jz .Lsa_unorm_order_next
    mov rdi, rsp
    xor eax, eax
    mov ecx, 256
    cld
    rep stosq
    mov rcx, rbx
.Lsa_unorm_order_count:
    cmp rcx, r15
    jae .Lsa_unorm_order_prefix
    mov eax, [r12+rcx*4]
    shr eax, 24
    inc qword ptr [rsp+rax*8]
    inc rcx
    jmp .Lsa_unorm_order_count
.Lsa_unorm_order_prefix:
    xor r8d, r8d
    mov ecx, 1
.Lsa_unorm_order_bucket:
    mov rax, [rsp+rcx*8]
    mov [rsp+rcx*8], r8
    add r8, rax
    inc ecx
    cmp ecx, 256
    jb .Lsa_unorm_order_bucket
    mov rcx, rbx
.Lsa_unorm_order_scatter:
    cmp rcx, r15
    jae .Lsa_unorm_order_copy
    mov edx, [r12+rcx*4]
    mov eax, edx
    shr eax, 24
    mov r8, [rsp+rax*8]
    mov [r13+r8*4], edx
    inc qword ptr [rsp+rax*8]
    inc rcx
    jmp .Lsa_unorm_order_scatter
.Lsa_unorm_order_copy:
    lea rdi, [r12+rbx*4]
    mov rsi, r13
    mov rcx, r15
    sub rcx, rbx
    rep movsd
    jmp .Lsa_unorm_order_next
.Lsa_unorm_order_return:
    add rsp, 2048
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    ret

    # RDI ordered scalars, RSI count; compact canonical composition in place.
.Lsa_unorm_compose:
    push rbx
    push r12
    push r13
    push r14
    push r15
    sub rsp, 16
    mov r12, rdi
    mov r13, rsi
    xor r14d, r14d
    xor r15d, r15d
    mov rbx, -1
    mov dword ptr [rsp], 0
.Lsa_unorm_compose_next:
    cmp r14, r13
    jae .Lsa_unorm_compose_return
    mov eax, [r12+r14*4]
    mov [rsp+4], eax
    test rbx, rbx
    js .Lsa_unorm_compose_emit
    mov edx, eax
    shr edx, 24
    cmp dword ptr [rsp], 0
    je .Lsa_unorm_compose_try
    cmp [rsp], edx
    jae .Lsa_unorm_compose_emit
.Lsa_unorm_compose_try:
    mov edi, [rsp+8]
    mov esi, eax
    and esi, 0x1fffff
    call .Lsa_unorm_pair
    test eax, eax
    jz .Lsa_unorm_compose_emit
    mov [r12+rbx*4], eax
    mov [rsp+8], eax
    jmp .Lsa_unorm_compose_advance
.Lsa_unorm_compose_emit:
    mov eax, [rsp+4]
    mov edx, eax
    shr edx, 24
    mov [rsp], edx
    test edx, edx
    jnz .Lsa_unorm_compose_write
    mov rbx, r15
    mov [rsp+8], eax
.Lsa_unorm_compose_write:
    mov [r12+r15*4], eax
    inc r15
.Lsa_unorm_compose_advance:
    inc r14
    jmp .Lsa_unorm_compose_next
.Lsa_unorm_compose_return:
    mov rax, r15
    add rsp, 16
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    ret

    # EDI starter, ESI next scalar; EAX composition, or 0 if none.
.Lsa_unorm_pair:
    lea eax, [rdi-0x1100]
    cmp eax, 19
    jae .Lsa_unorm_pair_lvt
    lea ecx, [rsi-0x1161]
    cmp ecx, 21
    jae .Lsa_unorm_pair_lookup
    imul eax, eax, 588
    imul ecx, ecx, 28
    lea eax, [rax+rcx+0xac00]
    ret
.Lsa_unorm_pair_lvt:
    lea eax, [rdi-0xac00]
    cmp eax, 11172
    jae .Lsa_unorm_pair_lookup
    lea r8d, [rsi-0x11a8]
    cmp r8d, 27
    jae .Lsa_unorm_pair_lookup
    xor edx, edx
    mov ecx, 28
    div ecx
    test edx, edx
    jnz .Lsa_unorm_pair_lookup
    lea eax, [rdi+r8+1]
    ret
.Lsa_unorm_pair_lookup:
    mov eax, edi
    shl rax, 32
    or rax, rsi
    lea r8, [rip+.Lsa_unorm_pairs]
    lea r9, [rip+.Lsa_unorm_pairs_end]
    sub r9, r8
    shr r9, 4
    xor ecx, ecx
.Lsa_unorm_pair_search:
    cmp ecx, r9d
    jae .Lsa_unorm_pair_missing
    lea edx, [rcx+r9]
    shr edx, 1
    mov r11d, edx
    shl r11, 4
    add r11, r8
    cmp rax, [r11]
    jb .Lsa_unorm_pair_left
    ja .Lsa_unorm_pair_right
    mov eax, [r11+8]
    ret
.Lsa_unorm_pair_left:
    mov r9d, edx
    jmp .Lsa_unorm_pair_search
.Lsa_unorm_pair_right:
    lea ecx, [rdx+1]
    jmp .Lsa_unorm_pair_search
.Lsa_unorm_pair_missing:
    xor eax, eax
    ret
|};
  put Unicode_normalization_data.tables
