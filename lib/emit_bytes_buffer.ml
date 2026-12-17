(* Linux x86-64 storage for the published sa_std bytes-buffer ABI.
   A live registry entry is an anonymous private mapping containing
   [id; next; length; capacity; bytes]. The handle is not a pointer.
   All entry lookup and publication is under the private registry lock.
   Borrowed bytes remain valid only until the next mutation of that entry. *)

let public_names =
  [ "sa_bytes_buffer_new"; "sa_bytes_buffer_append"; "sa_bytes_buffer_append_byte";
    "sa_bytes_buffer_data"; "sa_bytes_buffer_len"; "sa_bytes_buffer_clear";
    "sa_bytes_buffer_free" ]

let enabled ~needs = List.exists needs public_names

let tag = "0x424246"

let emit_close_dispatch e =
  (* This namespace must not fall through to the fd representation. *)
  e "    mov rax, rdi";
  e "    shr rax, 40";
  e ("    cmp eax, " ^ tag);
  e "    je .Lsa_bb_close"

let emit e ~needs ~generic_close =
  let body s = String.split_on_char '\n' s |> List.iter e in
  let define name s = if needs name then (e (name ^ ":"); body s) in
  if enabled ~needs then begin
    body {|    .pushsection .bss
    .balign 8
.Lsa_bb_head: .zero 8
.Lsa_bb_next_id: .zero 8
.Lsa_bb_lock_word: .zero 4
    .popsection
.Lsa_bb_lock:
    mov eax, 1
.Lsa_bb_lock_retry:
    xchg eax, dword ptr [rip + .Lsa_bb_lock_word]
    test eax, eax
    je .Lsa_bb_locked
    pause
    jmp .Lsa_bb_lock_retry
.Lsa_bb_locked:
    ret
.Lsa_bb_unlock:
    mov dword ptr [rip + .Lsa_bb_lock_word], 0
    ret
.Lsa_bb_find:
    lea rcx, [rip + .Lsa_bb_head]
.Lsa_bb_find_next:
    mov rax, [rcx]
    test rax, rax
    jz .Lsa_bb_find_done
    cmp [rax], rdi
    je .Lsa_bb_find_done
    lea rcx, [rax+8]
    jmp .Lsa_bb_find_next
.Lsa_bb_find_done:
    ret|};
    let append = needs "sa_bytes_buffer_append" in
    let append_byte = needs "sa_bytes_buffer_append_byte" in
    if needs "sa_bytes_buffer_new" || append || append_byte then
      body {|.Lsa_bb_map:
    xor edi, edi
    mov edx, 3
    mov r10d, 34
    mov r8, -1
    xor r9d, r9d
    mov eax, 9
    syscall
    cmp rax, -4095
    jb .Lsa_bb_map_done
    xor eax, eax
.Lsa_bb_map_done:
    ret|};
    if needs "sa_bytes_buffer_new" then begin
      body {|sa_bytes_buffer_new:
    sub rsp, 8
    call .Lsa_bb_lock
    mov rax, [rip + .Lsa_bb_next_id]
    movabs rdx, 0xffffffffff
    cmp rax, rdx
    jae .Lsa_bb_new_empty
    mov esi, 48
    call .Lsa_bb_map
    test rax, rax
    jz .Lsa_bb_new_empty
    mov rdx, [rip + .Lsa_bb_next_id]
    inc rdx
    mov [rip + .Lsa_bb_next_id], rdx|};
      e ("    movabs rcx, " ^ tag ^ "0000000000");
      body {|    or rdx, rcx
    mov [rax], rdx
    mov rcx, [rip + .Lsa_bb_head]
    mov [rax+8], rcx
    mov qword ptr [rax+16], 0
    mov qword ptr [rax+24], 16
    mov [rip + .Lsa_bb_head], rax
    mov rax, rdx
    jmp .Lsa_bb_new_done
.Lsa_bb_new_empty:
    xor eax, eax
.Lsa_bb_new_done:
    add rsp, 8
    jmp .Lsa_bb_unlock|}
    end;
    define "sa_bytes_buffer_append_byte"
      {|    sub rsp, 24
    mov byte ptr [rsp], sil
    mov rsi, rsp
    mov edx, 1
    call .Lsa_bb_append
    add rsp, 24
    ret|};
    if append || append_byte then begin
      if append then e "sa_bytes_buffer_append:";
      (* Build the complete replacement before publishing it. The old
         bytes stay mapped until both copies are complete. *)
      body {|.Lsa_bb_append:
    test rdx, rdx
    jz .Lsa_bb_append_begin
    test rsi, rsi
    jz .Lsa_bb_bad_input
.Lsa_bb_append_begin:
    sub rsp, 56
    mov [rsp+16], rsi
    mov [rsp+24], rdx
    call .Lsa_bb_lock
    call .Lsa_bb_find
    test rax, rax
    jz .Lsa_bb_append_bad_handle
    mov [rsp], rax
    mov [rsp+8], rcx
    test rdx, rdx
    jz .Lsa_bb_append_ok
    mov r9, [rax+16]
    mov r10, r9
    add r10, rdx
    jc .Lsa_bb_append_nomem
    mov [rsp+32], r10
    cmp r10, [rax+24]
    ja .Lsa_bb_append_grow
    lea rdi, [rax+r9+32]
    mov rcx, rdx
    cld
    rep movsb
    mov [rax+16], r10
    jmp .Lsa_bb_append_ok
.Lsa_bb_append_grow:
    mov rsi, r10
    add rsi, 32
    jc .Lsa_bb_append_nomem
    js .Lsa_bb_append_nomem
    mov rsi, [rax+24]
    add rsi, rsi
    js .Lsa_bb_append_exact_size
    cmp rsi, r10
    cmovb rsi, r10
    add rsi, 32
    jns .Lsa_bb_append_map
.Lsa_bb_append_exact_size:
    lea rsi, [r10+32]
.Lsa_bb_append_map:
    mov [rsp+48], rsi
    call .Lsa_bb_map
    test rax, rax
    jz .Lsa_bb_append_nomem
    mov [rsp+40], rax
    mov rdx, [rsp]
    mov r8, [rdx]
    mov [rax], r8
    mov r8, [rdx+8]
    mov [rax+8], r8
    mov r8, [rsp+32]
    mov [rax+16], r8
    mov r8, [rsp+48]
    sub r8, 32
    mov [rax+24], r8
    lea rdi, [rax+32]
    lea rsi, [rdx+32]
    mov rcx, [rdx+16]
    cld
    rep movsb
    mov rsi, [rsp+16]
    mov rcx, [rsp+24]
    rep movsb
    mov rdi, [rsp]
    mov rsi, [rdi+24]
    add rsi, 32
    mov eax, 11
    syscall
    test rax, rax
    jnz .Lsa_bb_append_discard
    mov rcx, [rsp+8]
    mov rax, [rsp+40]
    mov [rcx], rax
.Lsa_bb_append_ok:
    xor eax, eax
    jmp .Lsa_bb_append_done
.Lsa_bb_append_discard:
    mov rdi, [rsp+40]
    mov rsi, [rsp+48]
    mov eax, 11
    syscall
.Lsa_bb_append_nomem:
    mov eax, 5
    jmp .Lsa_bb_append_done
.Lsa_bb_append_bad_handle:
    mov eax, 2
.Lsa_bb_append_done:
    add rsp, 56
    jmp .Lsa_bb_unlock
.Lsa_bb_bad_input:
    mov eax, 1
    ret|}
    end;
    define "sa_bytes_buffer_data"
      {|    sub rsp, 8
    call .Lsa_bb_lock
    call .Lsa_bb_find
    test rax, rax
    jz .Lsa_bb_data_done
    cmp qword ptr [rax+16], 0
    je .Lsa_bb_data_empty
    add rax, 32
    jmp .Lsa_bb_data_done
.Lsa_bb_data_empty:
    xor eax, eax
.Lsa_bb_data_done:
    add rsp, 8
    jmp .Lsa_bb_unlock|};
    define "sa_bytes_buffer_len"
      {|    sub rsp, 8
    call .Lsa_bb_lock
    call .Lsa_bb_find
    test rax, rax
    jz .Lsa_bb_len_done
    mov rax, [rax+16]
.Lsa_bb_len_done:
    add rsp, 8
    jmp .Lsa_bb_unlock|};
    define "sa_bytes_buffer_clear"
      {|    sub rsp, 8
    call .Lsa_bb_lock
    call .Lsa_bb_find
    test rax, rax
    jz .Lsa_bb_clear_bad
    mov qword ptr [rax+16], 0
    xor eax, eax
    jmp .Lsa_bb_clear_done
.Lsa_bb_clear_bad:
    mov eax, 2
.Lsa_bb_clear_done:
    add rsp, 8
    jmp .Lsa_bb_unlock|};
    if needs "sa_bytes_buffer_free" || generic_close then begin
      if needs "sa_bytes_buffer_free" then e "sa_bytes_buffer_free:";
      body {|.Lsa_bb_close:
    sub rsp, 24
    call .Lsa_bb_lock
    call .Lsa_bb_find
    test rax, rax
    jz .Lsa_bb_close_bad
    mov [rsp], rcx
    mov rdx, [rax+8]
    mov [rsp+8], rdx
    mov rdi, rax
    mov rsi, [rax+24]
    add rsi, 32
    mov eax, 11
    syscall
    test rax, rax
    jnz .Lsa_bb_close_io
    mov rcx, [rsp]
    mov rdx, [rsp+8]
    mov [rcx], rdx
    jmp .Lsa_bb_close_done
.Lsa_bb_close_bad:
    mov eax, 2
    jmp .Lsa_bb_close_done
.Lsa_bb_close_io:
    mov eax, 6
.Lsa_bb_close_done:
    add rsp, 24
    jmp .Lsa_bb_unlock|}
    end
  end
