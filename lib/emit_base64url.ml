(* RFC 4648 URL alphabet without padding. The caller owns both buffers
   and the separate length slot; nothing here acquires a runtime handle. *)
let emit put =
  put {|
sa_base64url_encode:
    # rdi=source, rsi=length, rdx=destination, rcx=capacity, r8=out length
    test rsi, rsi
    jz .Lsa_b64url_length_slot
    test rdi, rdi
    jz .Lsa_b64url_invalid
.Lsa_b64url_length_slot:
    test r8, r8
    jz .Lsa_b64url_invalid
    mov r9, rdx
    mov r11, rcx
    mov rax, rsi
    xor edx, edx
    mov ecx, 3
    div rcx
    mov rcx, 0x3fffffffffffffff
    cmp rax, rcx
    ja .Lsa_b64url_invalid
    lea rcx, [rax*4]
    test edx, edx
    jz .Lsa_b64url_have_length
    lea rcx, [rcx+rdx+1]
.Lsa_b64url_have_length:
    mov [r8], rcx
    cmp rcx, r11
    ja .Lsa_b64url_truncated
    test r9, r9
    jz .Lsa_b64url_invalid
    lea r8, [rip+.Lsa_b64url_alphabet]
.Lsa_b64url_group:
    cmp rsi, 3
    jb .Lsa_b64url_tail
    movzx eax, byte ptr [rdi]
    movzx ecx, byte ptr [rdi+1]
    movzx edx, byte ptr [rdi+2]
    shl eax, 16
    shl ecx, 8
    or eax, ecx
    or eax, edx
    mov ecx, eax
    shr ecx, 18
    mov dl, [r8+rcx]
    mov [r9], dl
    mov ecx, eax
    shr ecx, 12
    and ecx, 63
    mov dl, [r8+rcx]
    mov [r9+1], dl
    mov ecx, eax
    shr ecx, 6
    and ecx, 63
    mov dl, [r8+rcx]
    mov [r9+2], dl
    and eax, 63
    mov dl, [r8+rax]
    mov [r9+3], dl
    add rdi, 3
    add r9, 4
    sub rsi, 3
    jmp .Lsa_b64url_group
.Lsa_b64url_tail:
    test esi, esi
    jz .Lsa_b64url_ok
    movzx eax, byte ptr [rdi]
    mov ecx, eax
    shr ecx, 2
    mov dl, [r8+rcx]
    mov [r9], dl
    and eax, 3
    shl eax, 4
    cmp esi, 1
    je .Lsa_b64url_tail_one
    movzx edx, byte ptr [rdi+1]
    mov ecx, edx
    shr ecx, 4
    or eax, ecx
    mov cl, [r8+rax]
    mov [r9+1], cl
    and edx, 15
    shl edx, 2
    mov cl, [r8+rdx]
    mov [r9+2], cl
    jmp .Lsa_b64url_ok
.Lsa_b64url_tail_one:
    mov dl, [r8+rax]
    mov [r9+1], dl
.Lsa_b64url_ok:
    xor eax, eax
    ret
.Lsa_b64url_invalid:
    mov eax, 1
    ret
.Lsa_b64url_truncated:
    mov eax, 9
    ret
    .section .rodata
.Lsa_b64url_alphabet:
    .ascii "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-_"
    .text
|}
