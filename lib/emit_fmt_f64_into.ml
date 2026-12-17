(* The public caller-buffer formatters follow the versioned Zig contract:
   pick a nearest shortest decimal inside the binary64 rounding interval,
   then round that decimal to the requested places, with ties increasing
   the magnitude for fixed output. Shortest output uses the same digits
   without rounding and adds .0 to finite integral values. The inner and
   outer formatting bounds are independent.

   Use integer arithmetic for the shortest decimal. With binary exponent
   e and significand m, the interval centre is 4*m in units of 2^(e-2).
   Its upper margin is two units; the lower one is one unit at an exact
   normal power of two above the minimum normal, and two elsewhere.
   Midpoints belong to even significands. Scale the ratio into [1,10),
   then emit decimal digits until either neighbour fits in the interval.

   The biggest denominator is 2^1076. Normalizing the ratio needs fewer
   than four further bits, and each digit leaves a remainder below the
   denominator. Eighteen little-endian words leave ample room for the
   ratio, both margins, and the temporary used for interval comparisons.
   Scratch space is fixed and digit output is bounded before any padding. *)

let emit e ~fixed ~shortest =
  let emit_lines asm = String.split_on_char '\n' asm |> List.iter e in
  emit_lines {|
    .set .Locf_out, 0
    .set .Locf_cap, 8
    .set .Locf_count, 16
    .set .Locf_precision, 24
    .set .Locf_sign, 32
    .set .Locf_exp, 40
    .set .Locf_len, 48
    .set .Locf_point, 56
    .set .Locf_mantissa, 64
    .set .Locf_digits, 72
    .set .Locf_text, 96
    .set .Locf_mode, 608
    .set .Locf_frame, 616
|};
  if fixed then emit_lines {|
sa_fmt_f64_into:
    xor r9d, r9d
    jmp .Locf_begin
|};
  if shortest then emit_lines {|
sa_fmt_f64_shortest_into:
    mov r8, rcx
    mov rcx, rdx
    mov rdx, rsi
    xor esi, esi
    mov r9d, 1
|};
  emit_lines {|
.Locf_begin:
    sub rsp, .Locf_frame
    mov [rsp+.Locf_mode], r9
    mov [rsp+.Locf_out], rdx
    mov [rsp+.Locf_cap], rcx
    mov [rsp+.Locf_count], r8
    mov esi, esi
    mov [rsp+.Locf_precision], rsi
    mov rax, rdi
    shr rax, 63
    mov [rsp+.Locf_sign], rax
    mov rax, rdi
    shr rax, 52
    and eax, 2047
    cmp eax, 2047
    je .Locf_special
    # The inner decimal renderer requires at least precision + 2 bytes
    # for a finite number, independently of its actual output length.
    cmp rsi, 345
    ja .Locf_placeholder
    call .Locf_shortest
    movsxd rdx, edx
    mov [rsp+.Locf_exp], rdx
    mov [rsp+.Locf_mantissa], rax
    call .Locf_dec_len
    mov [rsp+.Locf_len], rcx
    cmp qword ptr [rsp+.Locf_mode], 0
    jne .Locf_measure
    mov r10, [rsp+.Locf_exp]
    test r10, r10
    jg .Locf_measure
    add r10, rcx
    add r10, [rsp+.Locf_precision]
    xor eax, eax
    test r10, r10
    cmovs r10, rax
    cmp r10, rcx
    jae .Locf_measure
    # Keep one extra decimal digit for the fixed-precision rounding step.
    sub rcx, r10
    dec rcx
    mov rax, [rsp+.Locf_mantissa]
    mov r8d, 10
    test rcx, rcx
    jz .Locf_round_digit
.Locf_discard:
    xor edx, edx
    div r8
    inc qword ptr [rsp+.Locf_exp]
    dec rcx
    jnz .Locf_discard
.Locf_round_digit:
    mov r9, rax
    xor edx, edx
    div r8
    cmp edx, 5
    jae .Locf_round_up
    mov rax, r9
    jmp .Locf_round_save
.Locf_round_up:
    inc rax
    inc qword ptr [rsp+.Locf_exp]
.Locf_round_save:
    mov [rsp+.Locf_mantissa], rax
    call .Locf_dec_len
    mov [rsp+.Locf_len], rcx

.Locf_measure:
    mov rax, [rsp+.Locf_exp]
    mov rcx, [rsp+.Locf_len]
    mov r8, [rsp+.Locf_precision]
    lea rdx, [rax+rcx]
    mov [rsp+.Locf_point], rdx
    test rax, rax
    js .Locf_inner_fraction
    lea rax, [rdx+r8+2]
    jmp .Locf_inner_size
.Locf_inner_fraction:
    neg rax
    add rax, rcx
    cmp rax, r8
    cmovb rax, r8
    add rax, 2
.Locf_inner_size:
    cmp rax, 347
    ja .Locf_placeholder
    # The shortest renderer measures the inner buffer without a precision
    # argument, and supplies the exact fractional span only when writing.
    cmp qword ptr [rsp+.Locf_mode], 0
    je .Locf_measure_output
    mov r8, [rsp+.Locf_exp]
    neg r8
    mov eax, 1
    cmp r8, 1
    cmovl r8, rax
    mov [rsp+.Locf_precision], r8
.Locf_measure_output:
    mov eax, 1
    cmp rdx, 1
    cmovl rdx, rax
    add rdx, [rsp+.Locf_sign]
    test r8, r8
    jz .Locf_outer_size
    lea rdx, [rdx+r8+1]
.Locf_outer_size:
    mov eax, 256
    mov r10d, 512
    cmp qword ptr [rsp+.Locf_mode], 0
    cmovne eax, r10d
    cmp rdx, rax
    ja .Locf_invalid

    lea r11, [rsp+.Locf_digits]
    mov rax, [rsp+.Locf_mantissa]
    mov r8d, 10
.Locf_digit_text:
    xor edx, edx
    div r8
    add dl, 48
    dec rcx
    mov [r11+rcx], dl
    jnz .Locf_digit_text

    lea rdi, [rsp+.Locf_text]
    mov rcx, [rsp+.Locf_sign]
    test rcx, rcx
    jz .Locf_integer_start
    mov byte ptr [rdi], 45
.Locf_integer_start:
    mov r9, [rsp+.Locf_point]
    test r9, r9
    jg .Locf_integer_digits
    mov byte ptr [rdi+rcx], 48
    inc rcx
    jmp .Locf_fraction
.Locf_integer_digits:
    xor r10d, r10d
.Locf_integer_loop:
    mov al, 48
    cmp r10, [rsp+.Locf_len]
    jae .Locf_integer_store
    mov al, [r11+r10]
.Locf_integer_store:
    mov [rdi+rcx], al
    inc rcx
    inc r10
    cmp r10, r9
    jb .Locf_integer_loop
.Locf_fraction:
    mov r8, [rsp+.Locf_precision]
    test r8, r8
    jz .Locf_copy
    mov byte ptr [rdi+rcx], 46
    inc rcx
.Locf_fraction_loop:
    mov al, 48
    cmp r9, [rsp+.Locf_len]
    # The unsigned comparison also excludes negative digit indices.
    jae .Locf_fraction_store
    mov al, [r11+r9]
.Locf_fraction_store:
    mov [rdi+rcx], al
    inc r9
    inc rcx
    dec r8
    jnz .Locf_fraction_loop
    jmp .Locf_copy

.Locf_special:
    mov rax, 0x000fffffffffffff
    test rdi, rax
    mov eax, 0x00666e69
    mov edx, 0x006e616e
    cmovne eax, edx
    lea rdi, [rsp+.Locf_text]
    mov byte ptr [rdi], 45
    mov rcx, [rsp+.Locf_sign]
    mov [rdi+rcx], eax
    add rcx, 3
    jmp .Locf_copy
.Locf_placeholder:
    lea rdi, [rsp+.Locf_text]
    mov rax, 0x002974616f6c6628
    mov [rdi], rax
    mov ecx, 7
    # The finite shortest wrapper appends .0 when the inner text has
    # neither a decimal point nor an exponent, including its placeholder.
    cmp qword ptr [rsp+.Locf_mode], 0
    je .Locf_copy
    mov word ptr [rdi+7], 0x302e
    add ecx, 2
.Locf_copy:
    mov rsi, rcx
    mov rdx, [rsp+.Locf_out]
    mov rcx, [rsp+.Locf_cap]
    mov r8, [rsp+.Locf_count]
    call .Lfmt_checked_into
    add rsp, .Locf_frame
    ret
.Locf_invalid:
    mov eax, 1
    add rsp, .Locf_frame
    ret

# Input rax; output rcx = number of decimal digits (including zero).
.Locf_dec_len:
    xor ecx, ecx
    mov r8d, 10
.Locf_dec_len_loop:
    xor edx, edx
    div r8
    inc ecx
    test rax, rax
    jnz .Locf_dec_len_loop
    ret

    .set .Locb_words, 18
    .set .Locb_r, 0
    .set .Locb_s, 144
    .set .Locb_down, 288
    .set .Locb_up, 432
    .set .Locb_tmp, 576
    .set .Locb_frame, 728

# Binary64 bits in rdi. Finite magnitude only; rax = mantissa, edx = decimal exponent.
.Locf_shortest:
    push rbx
    push r13
    push r14
    push r15
    sub rsp, .Locb_frame
    mov r14, rdi
    mov rax, r14
    shl rax, 1
    jz .Locb_zero
    mov r13, r14
    shr r13, 52
    and r13d, 2047
    mov rax, 0x000fffffffffffff
    and r14, rax
    mov ebx, 2
    test r13d, r13d
    jz .Locb_subnormal
    cmp r13d, 1
    jbe .Locb_normal
    test r14, r14
    jnz .Locb_normal
    mov ebx, 1
.Locb_normal:
    bts r14, 52
    sub r13d, 1077
    jmp .Locb_seed
.Locb_subnormal:
    mov r13d, -1076
.Locb_seed:
    mov r15d, r14d
    and r15d, 1
    xor r15d, 1
    shl r14, 2
    mov rdi, rsp
    xor eax, eax
    mov ecx, .Locb_words * 5
    cld
    rep stosq
    xor ecx, ecx
    test r13d, r13d
    cmovns ecx, r13d
    lea rdi, [rsp+.Locb_r]
    mov rax, r14
    call .Locb_shifted_word
    lea rdi, [rsp+.Locb_down]
    mov eax, ebx
    call .Locb_shifted_word
    lea rdi, [rsp+.Locb_up]
    mov eax, 2
    call .Locb_shifted_word
    xor ecx, ecx
    test r13d, r13d
    cmovs ecx, r13d
    neg ecx
    lea rdi, [rsp+.Locb_s]
    mov eax, 1
    call .Locb_shifted_word

    xor r13d, r13d
    lea rdi, [rsp+.Locb_r]
    lea rsi, [rsp+.Locb_s]
    call .Locb_cmp
    test eax, eax
    jns .Locb_scale_integer
.Locb_scale_fraction:
    call .Locb_scale_r_and_margins
    dec r13d
    lea rdi, [rsp+.Locb_r]
    lea rsi, [rsp+.Locb_s]
    call .Locb_cmp
    test eax, eax
    js .Locb_scale_fraction
    jmp .Locb_start_digits
.Locb_scale_integer:
    lea rdi, [rsp+.Locb_tmp]
    lea rsi, [rsp+.Locb_s]
    call .Locb_copy
    lea rdi, [rsp+.Locb_tmp]
    call .Locb_mul10
    lea rdi, [rsp+.Locb_r]
    lea rsi, [rsp+.Locb_tmp]
    call .Locb_cmp
    test eax, eax
    js .Locb_start_digits
    lea rdi, [rsp+.Locb_s]
    lea rsi, [rsp+.Locb_tmp]
    call .Locb_copy
    inc r13d
    jmp .Locb_scale_integer

.Locb_start_digits:
    xor r14d, r14d
.Locb_digit:
    xor ebx, ebx
.Locb_quotient:
    lea rdi, [rsp+.Locb_r]
    lea rsi, [rsp+.Locb_s]
    call .Locb_cmp
    test eax, eax
    js .Locb_lower
    call .Locb_sub
    inc ebx
    jmp .Locb_quotient
.Locb_lower:
    lea rdi, [rsp+.Locb_r]
    lea rsi, [rsp+.Locb_down]
    call .Locb_cmp
    test eax, eax
    js .Locb_include_lower
    jnz .Locb_upper
    test r15d, r15d
    jz .Locb_upper
.Locb_include_lower:
    or ebx, 16
.Locb_upper:
    # Compare S - R with the upper margin, retaining S - R for the
    # exact nearest-neighbour decision when both endpoints work.
    lea rdi, [rsp+.Locb_tmp]
    lea rsi, [rsp+.Locb_s]
    call .Locb_copy
    lea rdi, [rsp+.Locb_tmp]
    lea rsi, [rsp+.Locb_r]
    call .Locb_sub
    lea rsi, [rsp+.Locb_up]
    call .Locb_cmp
    test eax, eax
    js .Locb_include_upper
    jnz .Locb_choose
    test r15d, r15d
    jz .Locb_choose
.Locb_include_upper:
    or ebx, 32
.Locb_choose:
    mov eax, ebx
    and eax, 48
    and ebx, 15
    cmp eax, 48
    je .Locb_nearest
    cmp eax, 32
    je .Locb_digit_up
    cmp eax, 16
    je .Locb_finish_digit
    imul r14, r14, 10
    add r14, rbx
    call .Locb_scale_r_and_margins
    dec r13d
    jmp .Locb_digit
.Locb_nearest:
    lea rdi, [rsp+.Locb_r]
    lea rsi, [rsp+.Locb_tmp]
    call .Locb_cmp
    test eax, eax
    jg .Locb_digit_up
    jnz .Locb_finish_digit
    test bl, 1
    jz .Locb_finish_digit
.Locb_digit_up:
    inc ebx
.Locb_finish_digit:
    imul r14, r14, 10
    add r14, rbx
    mov r8d, 10
.Locb_normalize:
    mov rax, r14
    xor edx, edx
    div r8
    test edx, edx
    jnz .Locb_normalized
    mov r14, rax
    inc r13d
    jmp .Locb_normalize
.Locb_normalized:
    mov rax, r14
    mov edx, r13d
    jmp .Locb_ret
.Locb_zero:
    xor eax, eax
    xor edx, edx
.Locb_ret:
    add rsp, .Locb_frame
    pop r15
    pop r14
    pop r13
    pop rbx
    ret

.Locb_scale_r_and_margins:
    sub rsp, 8
    lea rdi, [rsp+16+.Locb_r]
    call .Locb_mul10
    lea rdi, [rsp+16+.Locb_down]
    call .Locb_mul10
    lea rdi, [rsp+16+.Locb_up]
    call .Locb_mul10
    add rsp, 8
    ret

# Set a zeroed array to rax shifted left by ecx.
.Locb_shifted_word:
    mov r8d, ecx
    shr r8d, 6
    xor edx, edx
    shld rdx, rax, cl
    shl rax, cl
    mov [rdi+r8*8], rax
    mov [rdi+r8*8+8], rdx
    ret
.Locb_copy:
    mov ecx, .Locb_words
    rep movsq
    ret
.Locb_cmp:
    mov ecx, .Locb_words-1
.Locb_cmp_word:
    mov rax, [rdi+rcx*8]
    cmp rax, [rsi+rcx*8]
    jb .Locb_cmp_lt
    ja .Locb_cmp_gt
    dec ecx
    jns .Locb_cmp_word
    xor eax, eax
    ret
.Locb_cmp_lt:
    mov eax, -1
    ret
.Locb_cmp_gt:
    mov eax, 1
    ret
.Locb_sub:
    xor ecx, ecx
    mov r8d, .Locb_words
    clc
.Locb_sub_word:
    mov rax, [rdi+rcx*8]
    sbb rax, [rsi+rcx*8]
    mov [rdi+rcx*8], rax
    inc ecx
    dec r8d
    jnz .Locb_sub_word
    ret
.Locb_mul10:
    xor ecx, ecx
    xor r10d, r10d
    mov r8d, 10
.Locb_mul_word:
    mov rax, [rdi+rcx*8]
    mul r8
    add rax, r10
    adc rdx, 0
    mov [rdi+rcx*8], rax
    mov r10, rdx
    inc ecx
    cmp ecx, .Locb_words
    jb .Locb_mul_word
    ret
|}
