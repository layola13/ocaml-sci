(* Regression tests for the direct .o parser/encoder
   (Obj_parse / Obj_encode).  Standalone: run
   ./_build/default/test/obj_encode_test.exe *)

let failures = ref 0

let check name cond =
  if cond then Printf.printf "ok   %s\n%!" name
  else begin
    incr failures;
    Printf.printf "FAIL %s\n%!" name
  end

let ascii_bytes src =
  match Obj_parse.parse src with
  | Error fb -> Error fb.Obj_parse.fb_why
  | Ok items ->
      let rec go = function
        | [] -> Error "no .ascii found"
        | Obj_parse.Directive (Obj_parse.D_ascii b) :: _ -> Ok b
        | _ :: r -> go r
      in
      go items

let () =
  (* strip_comment escaped-quote defect (muse relay 66463):
     an escaped quote inside .ascii must not end the string,
     so a following # is data, not a comment start. *)
  check "ascii escaped quote then hash"
    (ascii_bytes "    .ascii \"a\\\"#b\"\n" = Ok "a\"#b");
  check "ascii escaped backslash then hash inside"
    (ascii_bytes "    .ascii \"a\\\\#b\"\n" = Ok "a\\#b");
  check "ascii hash only"
    (ascii_bytes "    .ascii \"#not comment\"\n" = Ok "#not comment");
  check "ascii then real comment"
    (ascii_bytes "    .ascii \"x\" # comment\n" = Ok "x");
  check "ascii trailing escaped backslash then comment"
    (ascii_bytes "    .ascii \"a\\\\\" # comment\n" = Ok "a\\");
  check "ascii octal escape then hash"
    (ascii_bytes "    .ascii \"a\\012#b\"\n" = Ok "a\n#b");
  (* whole-unit fallback: unknown shape is Error, never partial *)
  check "unknown mnemonic falls back"
    (match
       Obj_encode.encode_string
         ".intel_syntax noprefix\n.text\nh:\n    vaddpd ymm0, ymm1, ymm2\n"
     with
     | Error _ -> true
     | Ok _ -> false);
  (* minimal direct encode produces an ELF relocatable *)
  check "minimal encode is ELF"
    (match
       Obj_encode.encode_string
         (".intel_syntax noprefix\n.text\n.globl f\nf:\n"
          ^ "    lea rax, [rip + msg]\n    ret\n"
          ^ "    .section .rodata\nmsg:\n    .ascii \"a\\\"#b\"\n"
          ^ "    .section .note.GNU-stack,\"\",@progbits\n")
     with
     | Ok bytes ->
         String.length bytes > 64
         && String.sub bytes 0 4 = "\x7fELF"
     | Error _ -> false);
  (* strict slice fast path: common shapes parse identically to
     the generic parser (mem scale/disp, rip label, width ptr,
     hex/negative imm, label+inst on one line, trailing comment
     and unknown operand still take the generic path) *)
  let encodes src =
    match Obj_encode.encode_string src with Ok _ -> true | Error _ -> false
  in
  let hdr = ".intel_syntax noprefix\n.text\n.globl f\nf:\n" in
  check "fast mem scale and disp"
    (encodes (hdr ^ "    lea rax, [rbx + rcx*4 - 32]\n    ret\n"));
  check "fast width ptr mem"
    (encodes (hdr ^ "    mov qword ptr [rbp-8], rax\n"
              ^ "    mov eax, dword ptr [rbp+16]\n    ret\n"));
  check "fast hex and negative imm"
    (encodes (hdr ^ "    mov rax, 0x1234\n    add rax, -7\n    ret\n"));
  check "fast label and inst same line"
    (encodes (hdr ^ ".Lf_loop: add rax, 1\n    jmp .Lf_loop\n"));
  check "fast trailing comment generic path"
    (encodes (hdr ^ "    mov rax, 1 # set one\n    ret\n"));
  check "unknown operand falls back"
    (not (encodes (hdr ^ "    mov rax, [rbp + ]\n    ret\n")));
  check "bad mem term falls back"
    (not (encodes (hdr ^ "    mov rax, [rbp * 3]\n    ret\n")));
  (* structured reject buckets: bounded keys, internal separate *)
  let bucket src =
    match Obj_encode.encode_string_classified src with
    | Ok _ -> "ok"
    | Error rj -> rj.Obj_encode.rj_bucket
  in
  check "reject bucket unknown mnemonic"
    (bucket (hdr ^ "    vaddpd ymm0, ymm1, ymm2\n")
     = "parse/unknown_mnemonic/vaddpd");
  check "reject bucket unknown operand drops identifier"
    (bucket (hdr ^ "    mov rax, [rbp + ]\n")
     = "parse/unknown_operand"
     || bucket (hdr ^ "    mov rax, [rbp + ]\n")
        = "parse/empty_term_in_mem_operand");
  check "reject bucket encode shape"
    (bucket (hdr ^ "    mov rax, xmm0\n") = "encode/mov:r64,xmm");
  check "reject bucket duplicate label"
    (bucket (hdr ^ "f:\n    ret\n") = "encode/duplicate_label");
  (* streaming fusion reject precedence is source order: an early
     encode reject beats a later parse reject, and vice versa *)
  check "streaming early encode reject wins"
    (bucket (hdr ^ "f:\n    vaddpd ymm0, ymm1, ymm2\n")
     = "encode/duplicate_label");
  check "streaming early parse reject wins"
    (bucket (hdr ^ "    vaddpd ymm0, ymm1, ymm2\nf:\n")
     = "parse/unknown_mnemonic/vaddpd");
  (* silent-misencode guards: forms as rejects or treats
     differently must fall back, never direct-encode *)
  check "pause with operand falls back"
    (not (encodes (hdr ^ "    pause rax\n    ret\n")));
  check "section flags fall back"
    (not (encodes (hdr ^ "    ret\n    .section .rodata,\"aw\",@nobits\nmsg:\n    .byte 1\n")));
  check "bss byte falls back"
    (not (encodes (hdr ^ "    ret\n    .section .bss\nx:\n    .byte 1\n")));
  check "bss quad imm falls back"
    (not (encodes (hdr ^ "    ret\n    .section .bss\nx:\n    .quad 1\n")));
  check "byte out of range falls back"
    (not (encodes (hdr ^ "    ret\n    .section .rodata\nmsg:\n    .byte 256\n")));
  check "alias to undefined falls back"
    (bucket (hdr ^ "    call g\n    ret\n    .globl g\n    .set g, ext\n")
     = "encode/alias_undefined");
  check "type-only symbol falls back"
    (bucket (hdr ^ "    ret\n    .type ghost, @function\n")
     = "encode/type_only_symbol");
  check "long unknown mnemonic bucket bounded"
    (bucket (hdr ^ "    vaddpdxxxxxxxxxxxxxxxxxxxxxxxxxxxx ymm0\n")
     = "parse/unknown_mnemonic/other");
  (* movsx 32-bit source = movsxd encoding (komodo relay 66621:
     Unix stat runtime block); movzx 32-bit and unsized movsx
     are rejected by as and must fall back *)
  let contains hay needle =
    let hl = String.length hay and nl = String.length needle in
    let rec go i = i + nl <= hl && (String.sub hay i nl = needle || go (i + 1)) in
    go 0
  in
  let encoded_bytes src =
    match Obj_encode.encode_string src with Ok b -> b | Error _ -> ""
  in
  check "movsx r64, dword ptr encodes as movsxd"
    (contains
       (encoded_bytes (hdr ^ "    movsx rax, dword ptr [rax+24]\n    ret\n"))
       "\x48\x63\x40\x18");
  check "movsx r32, dword ptr encodes as movsxd"
    (contains
       (encoded_bytes (hdr ^ "    movsx eax, dword ptr [rax+24]\n    ret\n"))
       "\x63\x40\x18");
  check "movsx r8, dword ptr [r9+24] rex bits"
    (contains
       (encoded_bytes (hdr ^ "    movsx r8, dword ptr [r9+24]\n    ret\n"))
       "\x4d\x63\x41\x18");
  check "movsx r64, r32 encodes as movsxd"
    (contains
       (encoded_bytes (hdr ^ "    movsx rax, eax\n    ret\n"))
       "\x48\x63\xc0");
  (* r15 fifth-pin forms (muse 77632): call/push through r15 and
     flush/reload/arg movs must direct-encode with REX.B *)
  check "call r15 encodes"
    (contains (encoded_bytes (hdr ^ "    call r15\n    ret\n"))
       "\x41\xff\xd7");
  check "push r15 encodes"
    (contains (encoded_bytes (hdr ^ "    push r15\n    pop r15\n    ret\n"))
       "\x41\x57\x41\x5f");
  check "mov slot, r15 flush encodes"
    (contains
       (encoded_bytes (hdr ^ "    mov qword ptr [rbp-8], r15\n    ret\n"))
       "\x4c\x89\x7d\xf8");
  check "mov r15, slot reload encodes"
    (contains
       (encoded_bytes (hdr ^ "    mov r15, qword ptr [rbp-8]\n    ret\n"))
       "\x4c\x8b\x7d\xf8");
  check "mov rdi, r15 arg encodes"
    (contains (encoded_bytes (hdr ^ "    mov rdi, r15\n    ret\n"))
       "\x4c\x89\xff");
  check "movzx 32-bit source falls back"
    (not (encodes (hdr ^ "    movzx rax, dword ptr [rax+24]\n    ret\n")));
  check "movsx unsized mem falls back"
    (not (encodes (hdr ^ "    movsx rax, [rax+24]\n    ret\n")));
  check "scale overflow falls back not crash"
    (not (encodes (hdr ^ "    mov rax, [rbx + rcx*99999999999999999999] # x\n    ret\n")));
  (* cc_code_at zero-alloc guard: every cc alias encodes in all
     three families, invalid cc still falls back *)
  let ccs =
    [ "o"; "no"; "b"; "c"; "nae"; "ae"; "nb"; "nc"; "e"; "z"; "ne";
      "nz"; "be"; "na"; "a"; "nbe"; "s"; "ns"; "p"; "pe"; "np"; "po";
      "l"; "nge"; "ge"; "nl"; "le"; "ng"; "g"; "nle" ]
  in
  check "all cc aliases j/set/cmov encode"
    (List.for_all
       (fun cc ->
         encodes (hdr ^ "    j" ^ cc ^ " f\n    ret\n")
         && encodes (hdr ^ "    set" ^ cc ^ " al\n    ret\n")
         && encodes (hdr ^ "    cmov" ^ cc ^ " rax, rcx\n    ret\n"))
       ccs);
  check "invalid cc falls back"
    (not (encodes (hdr ^ "    jxx f\n    ret\n"))
     && not (encodes (hdr ^ "    setxx al\n    ret\n"))
     && not (encodes (hdr ^ "    cmovxx rax, rcx\n    ret\n")));
  (* rel8 relaxation: same-section jmp .L / jcc shrink, named
     jmp and call keep rel32/PLT32, far branches stay rel32 *)
  check "rel8 jmp forward"
    (contains (encoded_bytes (hdr ^ "    jmp .Lx\n    ret\n.Lx:\n    ret\n"))
       "\xeb\x01\xc3\xc3");
  check "rel8 jne backward"
    (contains
       (encoded_bytes (hdr ^ ".Lx:\n    add rax, 1\n    jne .Lx\n    ret\n"))
       "\x48\x83\xc0\x01\x75\xfa\xc3");
  check "rel8 je to named same-section label"
    (contains (encoded_bytes (hdr ^ "    je g\n    ret\ng:\n    ret\n"))
       "\x74\x01\xc3\xc3");
  check "named jmp stays rel32 PLT"
    (contains (encoded_bytes (hdr ^ "    jmp ext\n    ret\n"))
       "\xe9\x00\x00\x00\x00");
  check "call .L stays rel32"
    (contains (encoded_bytes (hdr ^ "    call .Lx\n    ret\n.Lx:\n    ret\n"))
       "\xe8\x01\x00\x00\x00\xc3\xc3");
  let nops n = String.concat "" (List.init n (fun _ -> "    nop\n")) in
  check "far je stays rel32"
    (contains
       (encoded_bytes (hdr ^ "    je .Lx\n" ^ nops 200 ^ ".Lx:\n    ret\n"))
       "\x0f\x84\xc8\x00\x00\x00");
  check "rel8 boundary forward 127 shrinks, 128 stays"
    (contains
       (encoded_bytes (hdr ^ "    je .Lx\n" ^ nops 127 ^ ".Lx:\n    ret\n"))
       "\x74\x7f"
     && contains
          (encoded_bytes (hdr ^ "    je .Lx\n" ^ nops 128 ^ ".Lx:\n    ret\n"))
          "\x0f\x84\x80\x00\x00\x00");
  (* second-order: outer je is 131 bytes out at rel32 sizes, but
     40 inner short jmps shrink the gap into rel8 range *)
  let inner =
    String.concat ""
      (List.init 40 (fun i ->
         Printf.sprintf "    jmp .Li%d\n.Li%d:\n" i i))
  in
  check "rel8 second-order shrink"
    (contains
       (encoded_bytes
          (hdr ^ "    je .Lx\n" ^ inner ^ nops 11 ^ ".Lx:\n    ret\n"))
       "\x74");
  (* SA_NO_REL8=1 restores rel32 encoding *)
  Unix.putenv "SA_NO_REL8" "1";
  check "SA_NO_REL8 disables relaxation"
    (contains (encoded_bytes (hdr ^ "    jmp .Lx\n    ret\n.Lx:\n    ret\n"))
       "\xe9\x01\x00\x00\x00\xc3\xc3");
  Unix.putenv "SA_NO_REL8" "";
  (* push/pop byte samples (muse 88009): imm8/imm32, reg incl.
     REX.B, mem forms incl. the pro-stub [rsp+disp] shape *)
  check "push imm8 samples"
    (contains (encoded_bytes (hdr ^ "    push 7\n    push -1\n    push 127\n    ret\n"))
       "\x6a\x07\x6a\xff\x6a\x7f");
  check "push imm32 sample"
    (contains (encoded_bytes (hdr ^ "    push 128\n    ret\n"))
       "\x68\x80\x00\x00\x00");
  check "push/pop reg samples"
    (contains
       (encoded_bytes
          (hdr ^ "    push rax\n    push r8\n    pop rcx\n    pop r15\n    ret\n"))
       "\x50\x41\x50\x59\x41\x5f");
  check "push/pop mem samples"
    (contains
       (encoded_bytes
          (hdr
           ^ "    push qword ptr [rbp-8]\n"
           ^ "    push qword ptr [rsp+8]\n"
           ^ "    pop qword ptr [rbp-8]\n    ret\n"))
       "\xff\x75\xf8\xff\x74\x24\x08\x8f\x45\xf8");
  (* COMDAT (muse 88009): helper/stub pushsection axG, const
     rodata aG, function-section ax, .hidden visibility.
     Encoded .o must carry .group sections and the member
     section names; link-level dedup is verified against ld
     in the evidence run, not by byte search here. *)
  let comdat_src =
    hdr
    ^ "    call sa_pk_1\n    lea rax, [rip + sa_k_abc]\n    ret\n"
    ^ "    .pushsection .text.sa_pk_1,\"axG\",@progbits,sa_pk_1,comdat\n"
    ^ "    .globl sa_pk_1\n    .hidden sa_pk_1\nsa_pk_1:\n"
    ^ "    push rbp\n    mov edi, 1\n    pop rbp\n    ret\n"
    ^ "    .popsection\n"
    ^ "    .pushsection .text.f2,\"ax\",@progbits\n"
    ^ "    .globl f2\nf2:\n    ret\n    .popsection\n"
    ^ "    .section .rodata.sa_k_abc,\"aG\",@progbits,sa_k_abc,comdat\n"
    ^ "    .globl sa_k_abc\n    .hidden sa_k_abc\nsa_k_abc:\n"
    ^ "    .ascii \"xy\"\n    .byte 0\n"
    ^ "    .section .note.GNU-stack,\"\",@progbits\n"
  in
  check "comdat stub+const+function-section encodes"
    (let b = encoded_bytes comdat_src in
     b <> "" && contains b ".group" && contains b ".text.sa_pk_1"
     && contains b ".rodata.sa_k_abc" && contains b ".text.f2");
  check "popsection without pushsection falls back"
    (not (encodes (hdr ^ "    ret\n    .popsection\n")));
  check "unclosed pushsection falls back"
    (not
       (encodes
          (hdr
           ^ "    .pushsection .text.g,\"axG\",@progbits,g,comdat\n"
           ^ "    .globl g\ng:\n    ret\n")));
  check "comdat signature not defined global falls back"
    (not
       (encodes
          (hdr
           ^ "    .pushsection .text.g,\"axG\",@progbits,g,comdat\n"
           ^ "g:\n    ret\n    .popsection\n")));
  check "section flags without alloc falls back"
    (not
       (encodes
          (hdr
           ^ "    .pushsection .text.g,\"xG\",@progbits,g,comdat\n"
           ^ "    .globl g\ng:\n    ret\n    .popsection\n")));
  check "hidden-only symbol falls back"
    (not (encodes (hdr ^ "    ret\n    .hidden ghost\n")));
  (* .data/.bss/.data.rel.ro emitted shapes (muse 88172 next
     section): WA progbits, WA nobits via .zero only, and
     rel.ro quad-label relocation; unknown section and a
     flags redeclare that disagrees with the plain section
     fall back whole-unit. *)
  let data_src =
    hdr
    ^ "    lea rax, [rip + dval]\n    lea rcx, [rip + bbuf]\n"
    ^ "    lea rdx, [rip + rptr]\n    ret\n"
    ^ "    .section .data\n    .globl dval\ndval:\n"
    ^ "    .quad 7\n    .byte 1\n    .align 8\n"
    ^ "    .section .bss\n    .globl bbuf\nbbuf:\n"
    ^ "    .zero 32\n"
    ^ "    .section .data.rel.ro\n    .globl rptr\nrptr:\n"
    ^ "    .quad dval\n"
    ^ "    .section .note.GNU-stack,\"\",@progbits\n"
  in
  check "data/bss/data.rel.ro sections encode"
    (let b = encoded_bytes data_src in
     b <> "" && contains b ".data" && contains b ".bss"
     && contains b ".data.rel.ro" && contains b "dval"
     && contains b "bbuf" && contains b "rptr");
  check "data flags redeclare agreeing encodes"
    (encodes
       (hdr
        ^ "    ret\n    .section .data\nd1:\n    .quad 1\n"
        ^ "    .section .data,\"aw\",@progbits\nd2:\n    .quad 2\n"));
  check "data flags redeclare disagreeing falls back"
    (not
       (encodes
          (hdr
           ^ "    ret\n    .section .data\nd1:\n    .quad 1\n"
           ^ "    .section .data,\"a\",@progbits\nd2:\n    .quad 2\n")));
  check "unknown plain section falls back"
    (not
       (encodes
          (hdr ^ "    ret\n    .section .foo\nx:\n    .quad 1\n")));
  check "ascii in bss falls back"
    (not
       (encodes
          (hdr
           ^ "    ret\n    .section .bss\nx:\n    .ascii \"a\"\n")));
  check "fill in bss falls back"
    (not
       (encodes
          (hdr
           ^ "    ret\n    .section .bss\nx:\n    .fill 4,1,0\n")));
  (* .rodata plain + .note.GNU-stack emitted shapes (muse 88207
     next section): A progbits constants, empty note section;
     agreeing a redeclare encodes, disagreeing aw redeclare and
     any content/instruction in the note section fall back. *)
  let rodata_src =
    hdr
    ^ "    lea rax, [rip + msg]\n    ret\n"
    ^ "    .section .rodata\n    .globl msg\nmsg:\n"
    ^ "    .ascii \"hi\"\n    .byte 0\n    .align 8\n"
    ^ "    .quad 42\n"
    ^ "    .section .note.GNU-stack,\"\",@progbits\n"
  in
  check "rodata/note sections encode"
    (let b = encoded_bytes rodata_src in
     b <> "" && contains b ".rodata"
     && contains b ".note.GNU-stack" && contains b "msg");
  check "rodata flags redeclare agreeing encodes"
    (encodes
       (hdr
        ^ "    ret\n    .section .rodata\nr1:\n    .quad 1\n"
        ^ "    .section .rodata,\"a\",@progbits\nr2:\n    .quad 2\n"));
  check "rodata flags redeclare disagreeing falls back"
    (not
       (encodes
          (hdr
           ^ "    ret\n    .section .rodata\nr1:\n    .quad 1\n"
           ^ "    .section .rodata,\"aw\",@progbits\nr2:\n    .quad 2\n")));
  check "byte in note.GNU-stack falls back"
    (not
       (encodes
          (hdr
           ^ "    ret\n    .section .note.GNU-stack,\"\",@progbits\n"
           ^ "    .byte 1\n")));
  check "zero in note.GNU-stack falls back"
    (not
       (encodes
          (hdr
           ^ "    ret\n    .section .note.GNU-stack,\"\",@progbits\n"
           ^ "    .zero 8\n")));
  check "instruction in note.GNU-stack falls back"
    (not
       (encodes
          (hdr
           ^ "    .section .note.GNU-stack,\"\",@progbits\n"
           ^ "    ret\n")));
  (* unicode table emitted shape (muse 88217 next section):
     .section .rodata / .p2align 2 / .long list / .section .text
     return; out-of-range .long/.word, .long label and bad
     .p2align fall back whole-unit, never truncate. *)
  let table_src =
    hdr
    ^ "    lea rax, [rip + tab]\n    ret\n"
    ^ "    .section .rodata\n    .byte 1\n    .p2align 2\n"
    ^ "    .globl tab\ntab:\n"
    ^ "    .long 0x11223344, -1, 0\n"
    ^ "    .section .text\n"
    ^ "    .section .note.GNU-stack,\"\",@progbits\n"
  in
  check "rodata p2align long table encodes padded"
    (let b = encoded_bytes table_src in
     b <> "" && contains b "tab"
     && contains b "\x01\x00\x00\x00\x44\x33\x22\x11\xff\xff\xff\xff");
  check "long overflow falls back"
    (not
       (encodes
          (hdr ^ "    ret\n    .section .rodata\nt:\n"
           ^ "    .long 4294967296\n")));
  check "long underflow falls back"
    (not
       (encodes
          (hdr ^ "    ret\n    .section .rodata\nt:\n"
           ^ "    .long -2147483649\n")));
  check "word overflow falls back"
    (not
       (encodes
          (hdr ^ "    ret\n    .section .rodata\nt:\n"
           ^ "    .word 65536\n")));
  check "long label falls back"
    (not
       (encodes
          (hdr ^ "    ret\n    .section .rodata\nt:\n"
           ^ "    .long f\n")));
  check "p2align out of range falls back"
    (not (encodes (hdr ^ "    .p2align 17\n    ret\n"))
     && not (encodes (hdr ^ "    .p2align -1\n    ret\n")));
  (* repeat-const / padding emitted shapes (muse 88225 next
     section): .ascii + .fill n,1,b, .align byte padding and
     .zero/.space; bad fill arity/size/count, .align range and
     .zero range fall back whole-unit, never truncate. *)
  check "rodata fill align encodes padded"
    (let b =
       encoded_bytes
         (hdr
          ^ "    lea rax, [rip + rep]\n    ret\n"
          ^ "    .section .rodata\n    .globl rep\nrep:\n"
          ^ "    .ascii \"ab\"\n    .fill 3, 1, 90\n    .byte 1\n"
          ^ "    .align 8\n    .quad 42\n"
          ^ "    .section .note.GNU-stack,\"\",@progbits\n")
     in
     b <> "" && contains b "rep"
     && contains b "abZZZ\x01\x00\x00\x2a\x00\x00\x00\x00\x00\x00\x00");
  check "zero and space encode"
    (contains
       (encoded_bytes
          (hdr
           ^ "    ret\n    .section .rodata\nz:\n"
           ^ "    .byte 7\n    .zero 3\n    .space 2\n    .byte 9\n"))
       "\x07\x00\x00\x00\x00\x00\x09");
  check "fill bad size falls back"
    (not
       (encodes
          (hdr ^ "    ret\n    .section .rodata\nt:\n"
           ^ "    .fill 2, 9, 0\n"))
     && not
          (encodes
             (hdr ^ "    ret\n    .section .rodata\nt:\n"
              ^ "    .fill 2, 0, 0\n")));
  check "fill bad count or arity falls back"
    (not
       (encodes
          (hdr ^ "    ret\n    .section .rodata\nt:\n"
           ^ "    .fill -1, 1, 0\n"))
     && not
          (encodes
             (hdr ^ "    ret\n    .section .rodata\nt:\n"
              ^ "    .fill 2, 1\n")));
  check "align out of range falls back"
    (not (encodes (hdr ^ "    .align 0\n    ret\n"))
     && not (encodes (hdr ^ "    .align 65537\n    ret\n")));
  check "zero out of range falls back"
    (not
       (encodes
          (hdr ^ "    ret\n    .section .rodata\nt:\n"
           ^ "    .zero -1\n"))
     && not
          (encodes
             (hdr ^ "    ret\n    .section .rodata\nt:\n"
              ^ "    .zero 16777217\n")));
  (* data-directive aliases / escapes (muse 88242 next section):
     .int/.short/.value are .long/.word aliases, .byte takes a
     single signed byte, .ascii decodes quote/backslash/octal
     escapes only; multi-value .byte, .quad label+addend and
     unknown .ascii escapes fall back whole-unit. *)
  check "int short value aliases encode"
    (contains
       (encoded_bytes
          (hdr
           ^ "    ret\n    .section .rodata\nt:\n"
           ^ "    .int 0x11223344\n    .short -2\n    .value 0x5566\n"))
       "\x44\x33\x22\x11\xfe\xff\x66\x55");
  check "short overflow falls back"
    (not
       (encodes
          (hdr ^ "    ret\n    .section .rodata\nt:\n"
           ^ "    .short 65536\n"))
     && not
          (encodes
             (hdr ^ "    ret\n    .section .rodata\nt:\n"
              ^ "    .value -32769\n")));
  check "byte negative encodes"
    (contains
       (encoded_bytes
          (hdr
           ^ "    ret\n    .section .rodata\nt:\n"
           ^ "    .byte -1\n    .byte -128\n    .byte 255\n"))
       "\xff\x80\xff");
  check "byte multi value falls back"
    (not
       (encodes
          (hdr ^ "    ret\n    .section .rodata\nt:\n"
           ^ "    .byte 1, 2\n")));
  check "quad label addend falls back"
    (not
       (encodes
          (hdr ^ "    ret\n    .section .data.rel.ro\nt:\n"
           ^ "    .quad f + 8\n"))
     && not
          (encodes
             (hdr ^ "    ret\n    .section .data.rel.ro\nt:\n"
              ^ "    .quad f, f\n")));
  check "ascii octal and quote escapes encode"
    (contains
       (encoded_bytes
          (hdr
           ^ "    ret\n    .section .rodata\nt:\n"
           ^ "    .ascii \"a\\101\\012\\\"\\\\z\"\n"))
       "aA\n\"\\z");
  check "ascii unknown escape falls back"
    (not
       (encodes
          (hdr ^ "    ret\n    .section .rodata\nt:\n"
           ^ "    .ascii \"a\\nb\"\n"))
     && not
          (encodes
             (hdr ^ "    ret\n    .section .rodata\nt:\n"
              ^ "    .ascii \"a\\x41\"\n")));
  (* symbol directives (muse 88258 next section): .set alias to a
     defined label (incl. alias chain and same-target redeclare),
     .type @function/@object and .hidden on a defined global
     encode; conflicting .set, .set also defined as label, cyclic
     .set and unknown .type fall back whole-unit. *)
  check "set alias to defined label encodes"
    (contains
       (encoded_bytes
          (hdr ^ "    ret\n    .globl g\n    .set g, f\n"))
       "g");
  check "set alias chain and redeclare encode"
    (encodes
       (hdr
        ^ "    ret\n    .globl g\n    .set g, f\n    .set g, f\n"
        ^ "    .globl h\n    .set h, g\n"));
  check "set conflicting target falls back"
    (not
       (encodes
          (hdr
           ^ "    ret\n    .section .rodata\nt:\n    .byte 1\n"
           ^ "    .set g, f\n    .set g, t\n")));
  check "set alias also label falls back"
    (not
       (encodes (hdr ^ "    ret\ng:\n    ret\n    .set g, f\n")));
  check "set cyclic alias falls back"
    (not
       (encodes
          (hdr ^ "    ret\n    .set g, h\n    .set h, g\n")));
  check "type function object and hidden encode"
    (encodes
       (hdr
        ^ "    ret\n    .type f, @function\n"
        ^ "    .section .rodata\n    .globl tab\n    .hidden tab\n"
        ^ "    .type tab, @object\ntab:\n    .quad 42\n"));
  check "unknown type falls back"
    (not
       (encodes (hdr ^ "    ret\n    .type f, @tls_object\n")));
  (* header / unknown-directive guards + quad extremes + fill
     patterns (muse 88267 next section): only .intel_syntax
     noprefix and bare .text are modelled, unmodelled symbol
     directives (.global/.local/.weak/.size) fall back rather
     than being silently dropped; .quad takes full int64 range
     but not beyond, .fill repeats multi-byte patterns. *)
  check "quad int64 extremes encode"
    (contains
       (encoded_bytes
          (hdr
           ^ "    ret\n    .section .rodata\nt:\n"
           ^ "    .quad 0x7fffffffffffffff\n    .quad -1\n"
           ^ "    .quad -9223372036854775808\n"))
       "\xff\xff\xff\xff\xff\xff\xff\x7f\xff\xff\xff\xff\xff\xff\xff\xff\x00\x00\x00\x00\x00\x00\x00\x80");
  check "quad overflow falls back"
    (not
       (encodes
          (hdr ^ "    ret\n    .section .rodata\nt:\n"
           ^ "    .quad 0x10000000000000000\n")));
  check "fill multi-byte patterns encode"
    (contains
       (encoded_bytes
          (hdr
           ^ "    ret\n    .section .rodata\nt:\n"
           ^ "    .fill 2, 2, 0x1234\n    .fill 1, 4, 0x11223344\n"
           ^ "    .fill 1, 8, -1\n"))
       "\x34\x12\x34\x12\x44\x33\x22\x11\xff\xff\xff\xff\xff\xff\xff\xff");
  check "intel_syntax non-noprefix falls back"
    (not (encodes ".intel_syntax att\n.text\nf:\n    ret\n")
     && not (encodes ".intel_syntax\n.text\nf:\n    ret\n"));
  check "text with args falls back, bare text return encodes"
    (not (encodes ".intel_syntax noprefix\n.text foo\nf:\n    ret\n")
     && encodes
          (hdr
           ^ "    .section .rodata\nt:\n    .byte 1\n"
           ^ "    .text\ng:\n    ret\n"));
  check "unknown symbol directives fall back"
    (not (encodes (hdr ^ "    .global g\ng:\n    ret\n"))
     && not (encodes (hdr ^ "    .local g\ng:\n    ret\n"))
     && not (encodes (hdr ^ "    .weak g\ng:\n    ret\n"))
     && not (encodes (hdr ^ "    .size f, 1\n")));
  check "globl multi falls back, duplicate globl encodes"
    (not
       (encodes (hdr ^ "    .globl g, h\ng:\n    ret\nh:\n    ret\n"))
     && encodes (hdr ^ "    .globl f\n"));
  (* unmodelled-directive / label-value guards (muse 88302 next
     section): directives the encoder does not model fall back
     whole-unit instead of being dropped, only .quad takes a
     label value (relocation), and fill-argument forms of
     .align/.p2align/.space are not silently read as plain. *)
  check "unknown data directives fall back"
    (not
       (encodes
          (hdr ^ "    ret\n    .section .rodata\nt:\n    .string \"ab\"\n"))
     && not
          (encodes
             (hdr ^ "    ret\n    .section .rodata\nt:\n    .asciz \"ab\"\n"))
     && not (encodes (hdr ^ "    ret\n    .comm buf, 16, 8\n"))
     && not
          (encodes
             (hdr
              ^ "    ret\n    .section .rodata\nt:\n    .byte 1\n"
              ^ "    .org 8\n    .byte 2\n"))
     && not
          (encodes
             (hdr ^ "    ret\n    .section .rodata\nt:\n    .skip 4\n"))
     && not
          (encodes
             (hdr ^ "    ret\n    .section .rodata\nt:\n    .balign 8\n"))
     && not
          (encodes
             (hdr ^ "    ret\n    .section .rodata\nt:\n    .4byte 42\n"))
     && not
          (encodes
             (hdr ^ "    ret\n    .section .rodata\nt:\n    .hword 42\n")));
  check "unknown meta directives fall back"
    (not (encodes (hdr ^ "    ret\n    .ident \"x\"\n"))
     && not (encodes (hdr ^ "    ret\n    .file \"x.c\"\n"))
     && not
          (encodes
             (hdr
              ^ "    .cfi_startproc\n    ret\n    .cfi_endproc\n"))
     && not
          (encodes (hdr ^ "    .rept 2\n    nop\n    .endr\n    ret\n")));
  check "quad label encodes, narrower label values fall back"
    (encodes
       (hdr ^ "    ret\n    .section .rodata\nt:\n    .quad f\n")
     && not
          (encodes
             (hdr ^ "    ret\n    .section .rodata\nt:\n    .word f\n"))
     && not
          (encodes
             (hdr ^ "    ret\n    .section .rodata\nt:\n    .byte f\n"))
     && not
          (encodes
             (hdr
              ^ "    ret\n    .section .rodata\nt:\n    .long f + 4\n")));
  check "ascii multi string encodes concatenated"
    (contains
       (encoded_bytes
          (hdr
           ^ "    ret\n    .section .rodata\nt:\n"
           ^ "    .ascii \"xy\", \"zw\"\n"))
       "xyzw"
     && not
          (contains
             (encoded_bytes
                (hdr
                 ^ "    ret\n    .section .rodata\nt:\n"
                 ^ "    .ascii \"xy\", \"zw\"\n"))
             "xy\", \"zw")
     && not
          (encodes
             (hdr
              ^ "    ret\n    .section .rodata\nt:\n"
              ^ "    .ascii \"xy\" junk\n"))
     && not
          (encodes
             (hdr
              ^ "    ret\n    .section .rodata\nt:\n"
              ^ "    .ascii \"\\089\"\n")));
  check "align p2align space fill arg falls back"
    (not
       (encodes
          (hdr
           ^ "    ret\n    .section .rodata\nt:\n    .byte 1\n"
           ^ "    .align 8, 0x90\n    .byte 2\n"))
     && not
          (encodes
             (hdr
              ^ "    ret\n    .section .rodata\nt:\n    .byte 1\n"
              ^ "    .p2align 3, 0x90\n    .byte 2\n"))
     && not
          (encodes
             (hdr
              ^ "    ret\n    .section .rodata\nt:\n"
              ^ "    .space 4, 0x90\n")));
  check "globl undefined encodes, hidden undefined falls back"
    (encodes (hdr ^ "    ret\n    .globl ghost\n")
     && not (encodes (hdr ^ "    ret\n    .hidden ghost\n")));
  check "numeric local label and semicolon comment fall back"
    (not (encodes (hdr ^ "1:\n    jmp 1b\n"))
     && not (encodes (hdr ^ "    ret ; comment\n")));
  (* numeric-literal guards (muse 88428 next section): GNU as
     reads leading-zero literals as octal (010 = 8, 08 is an
     error) and rejects decimal magnitudes past 2^64-1; the
     parser used to decode decimal and wrap modulo 2^64, silently
     diverging from as.  .align likewise requires a power of 2. *)
  check "leading zero octal imm disp and data encode as as"
    (contains
       (encoded_bytes (hdr ^ "    mov rax, 010\n    ret\n"))
       "\x48\xc7\xc0\x08\x00\x00\x00"
     && contains
          (encoded_bytes (hdr ^ "    mov rax, [rbx+010]\n    ret\n"))
          "\x48\x8b\x43\x08"
     && contains
          (encoded_bytes
             (hdr
              ^ "    ret\n    .section .rodata\nt:\n"
              ^ "    .ascii \"Z\"\n    .byte 010\n    .ascii \"Y\"\n"))
          "Z\x08Y"
     && contains
          (encoded_bytes (hdr ^ "    mov rax, -010\n    ret\n"))
          "\x48\xc7\xc0\xf8\xff\xff\xff"
     && contains
          (encoded_bytes
             (hdr ^ "    lea rax, [rbx+rcx*010]\n    ret\n"))
          "\x48\x8d\x04\xcb");
  check "octal 08 and 09 fall back"
    (not (encodes (hdr ^ "    mov rax, 08\n    ret\n"))
     && not (encodes (hdr ^ "    mov rax, 019\n    ret\n"))
     && not
          (encodes
             (hdr ^ "    ret\n    .section .rodata\nt:\n    .byte 08\n")));
  check "decimal magnitude bound encodes max, overflow falls back"
    (encodes (hdr ^ "    mov rax, 18446744073709551615\n    ret\n")
     && encodes (hdr ^ "    mov rax, -9223372036854775808\n    ret\n")
     && not (encodes (hdr ^ "    mov rax, 18446744073709551616\n    ret\n"))
     && not
          (encodes
             (hdr
              ^ "    ret\n    .section .rodata\nt:\n"
              ^ "    .quad 18446744073709551616\n"))
     && not
          (encodes (hdr ^ "    mov rax, 99999999999999999999\n    ret\n")));
  check "align power of two encodes, non power falls back"
    (encodes
       (hdr
        ^ "    ret\n    .section .rodata\nt:\n    .byte 1\n"
        ^ "    .align 8\n    .byte 2\n")
     && encodes
          (hdr
           ^ "    ret\n    .section .rodata\nt:\n    .byte 1\n"
           ^ "    .align 010\n    .byte 2\n")
     && not
          (encodes
             (hdr
              ^ "    ret\n    .section .rodata\nt:\n    .byte 1\n"
              ^ "    .align 3\n    .byte 2\n"))
     && not
          (encodes
             (hdr
              ^ "    ret\n    .section .rodata\nt:\n    .byte 1\n"
              ^ "    .align 12\n    .byte 2\n")));
  (* imm32 sign-extended group (muse 88699): ALU 81 / test F7 /
     imul 69 with a 64-bit operand carry an imm32 that the CPU
     sign-extends, and GNU as rejects values outside i32 for
     them.  check_imm_width 64 accepted anything, so e.g.
     add rax, 4294967296 silently encoded add rax, 0 and
     add rax, 2147483648 encoded add rax, -2147483648.
     Out-of-i32 must fall back (as then errors loudly); the i32
     boundaries and 32-bit unsigned patterns as accepts must
     keep encoding. *)
  check "imm32 group 64-bit out of i32 falls back"
    (not (encodes (hdr ^ "    add rax, 2147483648\n    ret\n"))
     && not (encodes (hdr ^ "    add rax, 4294967296\n    ret\n"))
     && not (encodes (hdr ^ "    add rax, -2147483649\n    ret\n"))
     && not (encodes (hdr ^ "    cmp qword ptr [rbx], 2147483648\n    ret\n"))
     && not (encodes (hdr ^ "    test rax, 2147483648\n    ret\n"))
     && not (encodes (hdr ^ "    test qword ptr [rbx], 4294967296\n    ret\n"))
     && not (encodes (hdr ^ "    imul rax, rax, 2147483648\n    ret\n"))
     && not (encodes (hdr ^ "    imul rax, qword ptr [rbx], -2147483649\n    ret\n")));
  check "imm32 group i32 boundaries and u32 patterns encode"
    (contains
       (encoded_bytes (hdr ^ "    add rax, 2147483647\n    ret\n"))
       "\x48\x81\xc0\xff\xff\xff\x7f"
     && contains
          (encoded_bytes (hdr ^ "    add rax, -2147483648\n    ret\n"))
          "\x48\x81\xc0\x00\x00\x00\x80"
     && contains
          (encoded_bytes (hdr ^ "    add eax, 4294967295\n    ret\n"))
          "\x81\xc0\xff\xff\xff\xff"
     && contains
          (encoded_bytes (hdr ^ "    test eax, 4294967295\n    ret\n"))
          "\xf7\xc0\xff\xff\xff\xff"
     && contains
          (encoded_bytes (hdr ^ "    imul eax, eax, 4294967295\n    ret\n"))
          "\x69\xc0\xff\xff\xff\xff"
     && encodes (hdr ^ "    test rax, -2147483648\n    ret\n")
     && encodes (hdr ^ "    imul rax, rax, 2147483647\n    ret\n"));
  (* imm8 unsigned group (muse 88823): shift/rotate counts,
     bt-family bit index, roundsd/roundss mode and int vector
     are unsigned imm8 in GNU as: -1 is rejected, 255 encodes
     as 0xff.  check_imm_width 8 also accepted -128..-1
     (signed-or-unsigned, right for byte ALU/mov/test), so
     e.g. shl rax, -1 silently encoded shl rax, 255 instead
     of falling back to as, which errors loudly.  Negative
     and >255 must fall back; 0/255 boundaries and the
     signed byte forms must keep encoding. *)
  check "imm8 unsigned group negative or over falls back"
    (not (encodes (hdr ^ "    shl rax, -1\n    ret\n"))
     && not (encodes (hdr ^ "    shr rax, -128\n    ret\n"))
     && not (encodes (hdr ^ "    rol rax, 256\n    ret\n"))
     && not (encodes (hdr ^ "    bt rax, -1\n    ret\n"))
     && not (encodes (hdr ^ "    bts qword ptr [rbx], 256\n    ret\n"))
     && not (encodes (hdr ^ "    roundsd xmm0, xmm1, -1\n    ret\n"))
     && not (encodes (hdr ^ "    roundss xmm0, xmm1, 256\n    ret\n"))
     && not (encodes (hdr ^ "    int -1\n    ret\n"))
     && not (encodes (hdr ^ "    int 256\n    ret\n")));
  check "imm8 unsigned boundaries and signed byte forms encode"
    (contains
       (encoded_bytes (hdr ^ "    shl rax, 255\n    ret\n"))
       "\x48\xc1\xe0\xff"
     && contains
          (encoded_bytes (hdr ^ "    bt rax, 255\n    ret\n"))
          "\x48\x0f\xba\xe0\xff"
     && contains
          (encoded_bytes (hdr ^ "    int 255\n    ret\n"))
          "\xcd\xff"
     && contains
          (encoded_bytes (hdr ^ "    roundsd xmm0, xmm1, 255\n    ret\n"))
          "\x66\x0f\x3a\x0b\xc1\xff"
     && encodes (hdr ^ "    shl rax, 0\n    ret\n")
     && encodes (hdr ^ "    add al, -1\n    ret\n")
     && encodes (hdr ^ "    mov al, -128\n    ret\n")
     && encodes (hdr ^ "    test al, -1\n    ret\n"));
  (* reg,reg width group (muse 89119): imul/cmovcc/bsf-family/
     bt-family/cmpxchg/xadd/test checked only the mem operand
     width, never a register source, so GNU-as-rejected forms
     like imul rax, eax silently encoded at the dest width.
     The first four families also have no 8-bit form in as
     (imul/cmov/bsf/bt al, al rejected), while cmpxchg/xadd/
     test byte forms are real and must keep encoding. *)
  check "reg width mismatch falls back"
    (not (encodes (hdr ^ "    imul rax, eax\n    ret\n"))
     && not (encodes (hdr ^ "    imul eax, rax, 5\n    ret\n"))
     && not (encodes (hdr ^ "    cmove rax, eax\n    ret\n"))
     && not (encodes (hdr ^ "    bsf rax, eax\n    ret\n"))
     && not (encodes (hdr ^ "    popcnt eax, rax\n    ret\n"))
     && not (encodes (hdr ^ "    lzcnt rax, ax\n    ret\n"))
     && not (encodes (hdr ^ "    bt rax, eax\n    ret\n"))
     && not (encodes (hdr ^ "    bts eax, rax\n    ret\n"))
     && not (encodes (hdr ^ "    cmpxchg rax, eax\n    ret\n"))
     && not (encodes (hdr ^ "    xadd eax, rax\n    ret\n"))
     && not (encodes (hdr ^ "    test eax, rax\n    ret\n")));
  check "reg width byte forms without encoding fall back"
    (not (encodes (hdr ^ "    imul al, al\n    ret\n"))
     && not (encodes (hdr ^ "    cmove al, al\n    ret\n"))
     && not (encodes (hdr ^ "    bsf al, al\n    ret\n"))
     && not (encodes (hdr ^ "    bt al, al\n    ret\n"))
     && not (encodes (hdr ^ "    bt al, 1\n    ret\n")));
  check "reg width matched forms encode"
    (encodes (hdr ^ "    imul rax, rax\n    ret\n")
     && encodes (hdr ^ "    imul ax, ax\n    ret\n")
     && encodes (hdr ^ "    cmove ax, ax\n    ret\n")
     && encodes (hdr ^ "    bsf ax, ax\n    ret\n")
     && encodes (hdr ^ "    bt ax, ax\n    ret\n")
     && encodes (hdr ^ "    cmpxchg al, al\n    ret\n")
     && encodes (hdr ^ "    xadd al, al\n    ret\n")
     && encodes (hdr ^ "    test al, al\n    ret\n")
     && encodes (hdr ^ "    imul rax, qword ptr [rbx]\n    ret\n"));
  if !failures > 0 then begin
    Printf.printf "%d failures\n%!" !failures;
    exit 1
  end else
    Printf.printf "all obj_encode tests passed\n%!"
