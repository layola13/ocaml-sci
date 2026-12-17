(* Native implementation of the public sa_parse_float binary64 ABI.
   The decimal scanner accepts the longest prefix, and the integer
   conversion rounds once, independently of the hardware rounding mode.

   A binary64 halfway point is a <=54-bit coefficient times 2^e with
   e >= -1075. Its exact significant decimal expansion has at most
   768 digits (negative e multiplies the coefficient by 5^(-e)).
   Keeping 800 significant input digits therefore cannot hide a
   midpoint strictly between the retained prefix and its next unit.
   A nonzero discarded tail only matters at exact halfway.

   If the decimal point position is in [-323,309], its exponent
   after counting retained digits is in [-1123,308]. A 48-word array
   fits the coefficient, the power of five, and the shifts needed to
   obtain and round at most 53 quotient bits, including subnormals.
   The three arrays and counters are private to each invocation. *)

let emit e =
  let asm = {|
    .set .Lpf_words, 48
    .set .Lpf_digits_limit, 800
    .set .Lpf_num, 0
    .set .Lpf_den, 384
    .set .Lpf_tmp, 768
    .set .Lpf_sign, 1152
    .set .Lpf_point, 1160
    .set .Lpf_ndigits, 1168
    .set .Lpf_tail, 1176
    .set .Lpf_any, 1184
    .set .Lpf_scale, 1192
    .set .Lpf_binade, 1200
    .set .Lpf_frame, 1240

sa_parse_float:
    push rbp
    mov rbp, rsp
    push rbx
    push r12
    push r13
    push r14
    push r15
    sub rsp, .Lpf_frame
    mov r12, rdi
    mov r13, rsi
    mov rdi, rsp
    xor eax, eax
    mov ecx, .Lpf_frame / 8
    cld
    rep stosq

    test r12, r12
    jz .Lpf_nan
    # No physically addressable Linux x86-64 slice is this large.
    # The bound also keeps point +/- exponent arithmetic signed.
    mov rax, 0x2000000000000000
    cmp r13, rax
    ja .Lpf_nan
    xor r14d, r14d
.Lpf_leading:
    cmp r14, r13
    jae .Lpf_nan
    movzx eax, byte ptr [r12+r14]
    cmp al, 32
    je .Lpf_space
    cmp al, 9
    jb .Lpf_signed_prefix
    cmp al, 13
    ja .Lpf_signed_prefix
.Lpf_space:
    inc r14
    jmp .Lpf_leading
.Lpf_signed_prefix:
    cmp al, 43
    je .Lpf_advance_sign
    cmp al, 45
    jne .Lpf_special
    mov rax, 0x8000000000000000
    mov [rsp+.Lpf_sign], rax
.Lpf_advance_sign:
    inc r14
.Lpf_special:
    mov rax, r13
    sub rax, r14
    cmp rax, 8
    jb .Lpf_mantissa
    mov rax, 0x7974696e69666e49
    cmp qword ptr [r12+r14], rax
    je .Lpf_inf

.Lpf_mantissa:
    xor ebx, ebx
.Lpf_mantissa_next:
    cmp r14, r13
    jae .Lpf_after_mantissa
    movzx edx, byte ptr [r12+r14]
    cmp dl, 46
    jne .Lpf_mantissa_digit
    test ebx, ebx
    jnz .Lpf_after_mantissa
    mov ebx, 1
    inc r14
    jmp .Lpf_mantissa_next
.Lpf_mantissa_digit:
    sub edx, 48
    cmp edx, 9
    ja .Lpf_after_mantissa
    mov qword ptr [rsp+.Lpf_any], 1
    cmp qword ptr [rsp+.Lpf_ndigits], 0
    jne .Lpf_significant_digit
    test edx, edx
    jnz .Lpf_significant_digit
    test ebx, ebx
    jz .Lpf_advance_mantissa
    dec qword ptr [rsp+.Lpf_point]
    jmp .Lpf_advance_mantissa
.Lpf_significant_digit:
    test ebx, ebx
    jnz .Lpf_keep_digit
    inc qword ptr [rsp+.Lpf_point]
.Lpf_keep_digit:
    cmp qword ptr [rsp+.Lpf_ndigits], .Lpf_digits_limit
    jae .Lpf_discard_digit
    mov ecx, edx
    mov edx, 10
    lea rdi, [rsp+.Lpf_num]
    call .Lpf_mul_small_add
    inc qword ptr [rsp+.Lpf_ndigits]
    jmp .Lpf_advance_mantissa
.Lpf_discard_digit:
    test edx, edx
    jz .Lpf_advance_mantissa
    mov qword ptr [rsp+.Lpf_tail], 1
.Lpf_advance_mantissa:
    inc r14
    jmp .Lpf_mantissa_next

.Lpf_after_mantissa:
    cmp qword ptr [rsp+.Lpf_any], 0
    je .Lpf_nan
    cmp qword ptr [rsp+.Lpf_ndigits], 0
    je .Lpf_zero
    cmp r14, r13
    jae .Lpf_ratio
    movzx eax, byte ptr [r12+r14]
    or eax, 32
    cmp eax, 101
    jne .Lpf_ratio
    inc r14
    xor r11d, r11d
    xor r10d, r10d
    cmp r14, r13
    jae .Lpf_ratio
    movzx eax, byte ptr [r12+r14]
    cmp al, 43
    je .Lpf_advance_exp_sign
    cmp al, 45
    jne .Lpf_exp_start
    mov r11d, 1
.Lpf_advance_exp_sign:
    inc r14
.Lpf_exp_start:
    mov r8, r14
    lea r9, [r13+1024]
.Lpf_exp_loop:
    cmp r14, r13
    jae .Lpf_exp_end
    movzx eax, byte ptr [r12+r14]
    sub eax, 48
    cmp eax, 9
    ja .Lpf_exp_end
    imul r10, r10, 10
    jo .Lpf_exp_large
    add r10, rax
    jo .Lpf_exp_large
    cmp r10, r9
    ja .Lpf_exp_large
    inc r14
    jmp .Lpf_exp_loop
.Lpf_exp_end:
    # Ignore an exponent marker with no following digits.
    cmp r14, r8
    je .Lpf_ratio
    test r11d, r11d
    jz .Lpf_add_exp
    neg r10
.Lpf_add_exp:
    add [rsp+.Lpf_point], r10
    jmp .Lpf_ratio
.Lpf_exp_large:
    # The mantissa can change the decimal point by at most the input
    # length, so an exponent this large already determines the range.
    test r11d, r11d
    jnz .Lpf_zero
    jmp .Lpf_inf

.Lpf_ratio:
    mov rbx, [rsp+.Lpf_point]
    cmp rbx, 309
    jg .Lpf_inf
    cmp rbx, -323
    jl .Lpf_zero
    sub rbx, [rsp+.Lpf_ndigits]
    mov [rsp+.Lpf_scale], rbx
    mov qword ptr [rsp+.Lpf_den], 1
    lea rdi, [rsp+.Lpf_num]
    test rbx, rbx
    jns .Lpf_scale_power
    neg rbx
    lea rdi, [rsp+.Lpf_den]
.Lpf_scale_power:
    # The value is (num/den) * 2^scale: only the factor 5 needs limbs.
    test rbx, rbx
    jz .Lpf_ratio_exp
    xor ecx, ecx
    mov edx, 5
    call .Lpf_mul_small_add
    dec rbx
    jmp .Lpf_scale_power

.Lpf_ratio_exp:
    lea rdi, [rsp+.Lpf_num]
    call .Lpf_bit_length
    mov rbx, rax
    lea rdi, [rsp+.Lpf_den]
    call .Lpf_bit_length
    sub rbx, rax
    lea rdi, [rsp+.Lpf_tmp]
    mov rdx, rbx
    test rbx, rbx
    js .Lpf_compare_shift_num
    lea rsi, [rsp+.Lpf_den]
    call .Lpf_shift_left
    lea rdi, [rsp+.Lpf_num]
    lea rsi, [rsp+.Lpf_tmp]
    call .Lpf_compare
    jmp .Lpf_floor_exp
.Lpf_compare_shift_num:
    neg rdx
    lea rsi, [rsp+.Lpf_num]
    call .Lpf_shift_left
    lea rdi, [rsp+.Lpf_tmp]
    lea rsi, [rsp+.Lpf_den]
    call .Lpf_compare
.Lpf_floor_exp:
    test eax, eax
    jns .Lpf_binary_exp
    dec rbx
.Lpf_binary_exp:
    add rbx, [rsp+.Lpf_scale]
    cmp rbx, 1023
    jg .Lpf_inf
    cmp rbx, -1075
    jl .Lpf_zero
    mov [rsp+.Lpf_binade], rbx

    # Quantize in units of 2^(max(binade,-1022)-52).
    mov rax, -1022
    cmp rbx, rax
    cmovg rax, rbx
    mov rdx, [rsp+.Lpf_scale]
    add rdx, 52
    sub rdx, rax
    jz .Lpf_division_start
    js .Lpf_shift_div_den
    lea rdi, [rsp+.Lpf_num]
    jmp .Lpf_shift_div_operand
.Lpf_shift_div_den:
    neg rdx
    lea rdi, [rsp+.Lpf_den]
.Lpf_shift_div_operand:
    mov rsi, rdi
    call .Lpf_shift_left

.Lpf_division_start:
    lea rdi, [rsp+.Lpf_tmp]
    lea rsi, [rsp+.Lpf_den]
    mov edx, 52
    call .Lpf_shift_left
    mov r15d, 53
    xor r12d, r12d
.Lpf_division_bit:
    shl r12, 1
    lea rdi, [rsp+.Lpf_num]
    lea rsi, [rsp+.Lpf_tmp]
    call .Lpf_compare
    test eax, eax
    js .Lpf_division_next
    call .Lpf_subtract
    inc r12
.Lpf_division_next:
    lea rdi, [rsp+.Lpf_tmp]
    call .Lpf_shift_right_one
    dec r15d
    jnz .Lpf_division_bit

    # The numerator now contains the exact remainder. For an exact
    # halfway prefix, any discarded nonzero digit breaks the tie upward.
    lea rdi, [rsp+.Lpf_num]
    mov rsi, rdi
    mov edx, 1
    call .Lpf_shift_left
    lea rsi, [rsp+.Lpf_den]
    call .Lpf_compare
    test eax, eax
    jg .Lpf_round_up
    jl .Lpf_pack
    cmp qword ptr [rsp+.Lpf_tail], 0
    jne .Lpf_round_up
    test r12b, 1
    jz .Lpf_pack
.Lpf_round_up:
    inc r12
.Lpf_pack:
    mov rbx, [rsp+.Lpf_binade]
    mov rax, r12
    cmp rbx, -1022
    jl .Lpf_apply_sign
    # Addition carries into the exponent if rounding crossed a binade.
    lea rdx, [rbx+1023]
    shl rdx, 52
    mov rcx, 0x0010000000000000
    sub rax, rcx
    add rax, rdx
    jmp .Lpf_apply_sign
.Lpf_zero:
    xor eax, eax
    jmp .Lpf_apply_sign
.Lpf_inf:
    mov rax, 0x7ff0000000000000
.Lpf_apply_sign:
    or rax, [rsp+.Lpf_sign]
    jmp .Lpf_return
.Lpf_nan:
    mov rax, 0x7ff8000000000000
.Lpf_return:
    movq xmm0, rax
    add rsp, .Lpf_frame
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    pop rbp
    ret

    # RDI: little-endian limbs, RDX: small multiplier, RCX: addend.
.Lpf_mul_small_add:
    mov r8, rdx
    xor r9d, r9d
.Lpf_mul_digit:
    mov rax, [rdi+r9*8]
    mul r8
    add rax, rcx
    adc rdx, 0
    mov [rdi+r9*8], rax
    mov rcx, rdx
    inc r9
    cmp r9, .Lpf_words
    jb .Lpf_mul_digit
    ret

.Lpf_bit_length:
    mov ecx, .Lpf_words
.Lpf_length_digit:
    dec ecx
    mov rax, [rdi+rcx*8]
    test rax, rax
    jnz .Lpf_length_found
    test ecx, ecx
    jnz .Lpf_length_digit
    ret
.Lpf_length_found:
    bsr rax, rax
    shl ecx, 6
    lea rax, [rax+rcx+1]
    ret

    # RDI: output, RSI: input, RDX: shift. High-to-low permits aliasing.
.Lpf_shift_left:
    mov ecx, edx
    and ecx, 63
    shr rdx, 6
    mov r8d, .Lpf_words - 1
.Lpf_shift_word:
    mov r9, r8
    sub r9, rdx
    xor eax, eax
    test r9, r9
    js .Lpf_save_shift
    mov rax, [rsi+r9*8]
    xor r10d, r10d
    test r9, r9
    jz .Lpf_shift_bits
    mov r10, [rsi+r9*8-8]
.Lpf_shift_bits:
    shld rax, r10, cl
.Lpf_save_shift:
    mov [rdi+r8*8], rax
    dec r8
    jns .Lpf_shift_word
    ret

.Lpf_shift_right_one:
    mov ecx, .Lpf_words
    clc
.Lpf_shift_down_word:
    rcr qword ptr [rdi+rcx*8-8], 1
    dec ecx
    jnz .Lpf_shift_down_word
    ret

    # Compare preserves both pointer arguments for subtraction.
.Lpf_compare:
    mov ecx, .Lpf_words
.Lpf_compare_word:
    dec ecx
    mov rax, [rdi+rcx*8]
    cmp rax, [rsi+rcx*8]
    jb .Lpf_less
    ja .Lpf_greater
    test ecx, ecx
    jnz .Lpf_compare_word
    xor eax, eax
    ret
.Lpf_less:
    mov eax, -1
    ret
.Lpf_greater:
    mov eax, 1
    ret

.Lpf_subtract:
    mov ecx, .Lpf_words
    xor r8d, r8d
    clc
.Lpf_subtract_word:
    mov rax, [rdi+r8*8]
    sbb rax, [rsi+r8*8]
    mov [rdi+r8*8], rax
    inc r8
    dec ecx
    jnz .Lpf_subtract_word
    ret
|} in
  List.iter e (String.split_on_char '\n' asm)
