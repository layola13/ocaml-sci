(* Scalar implementation of the existing sa_b64dec_simd bulk contract.
   Only complete standard-alphabet quanta consume output; the caller
   supplies floor(input length / 4) * 3 writable bytes. *)
let alphabet_value c =
  if c >= 65 && c <= 90 then c - 65
  else if c >= 97 && c <= 122 then c - 97 + 26
  else if c >= 48 && c <= 57 then c - 48 + 52
  else if c = 43 then 62
  else if c = 47 then 63
  else 255

let emit put =
  put {|
sa_b64dec_simd:
    # rdi=input, rsi=remaining bytes, rdx=output; return committed bytes.
    xor r9d, r9d
    test rdi, rdi
    je .Lsa_b64bulk_done
    test rdx, rdx
    je .Lsa_b64bulk_done
    lea r8, [rip+.Lsa_b64bulk_table]
.Lsa_b64bulk_next:
    cmp rsi, 4
    jb .Lsa_b64bulk_done
    movzx eax, byte ptr [rdi]
    movzx ecx, byte ptr [rdi+1]
    movzx r10d, byte ptr [rdi+2]
    movzx r11d, byte ptr [rdi+3]
    movzx eax, byte ptr [r8+rax]
    movzx ecx, byte ptr [r8+rcx]
    movzx r10d, byte ptr [r8+r10]
    movzx r11d, byte ptr [r8+r11]
    cmp eax, 63
    ja .Lsa_b64bulk_done
    cmp ecx, 63
    ja .Lsa_b64bulk_done
    cmp r10d, 63
    ja .Lsa_b64bulk_done
    cmp r11d, 63
    ja .Lsa_b64bulk_done
    # Write only after validating the entire quantum.
    shl eax, 18
    shl ecx, 12
    shl r10d, 6
    or eax, ecx
    or eax, r10d
    or eax, r11d
    mov ecx, eax
    shr ecx, 16
    mov [rdx], cl
    mov ecx, eax
    shr ecx, 8
    mov [rdx+1], cl
    mov [rdx+2], al
    add rdi, 4
    sub rsi, 4
    add rdx, 3
    add r9, 3
    jmp .Lsa_b64bulk_next
.Lsa_b64bulk_done:
    mov rax, r9
    ret
    .section .rodata
.Lsa_b64bulk_table:
|};
  for row = 0 to 15 do
    let values =
      List.init 16 (fun i -> string_of_int (alphabet_value (row * 16 + i)))
    in
    put ("    .byte " ^ String.concat ", " values)
  done;
  put "    .text"
