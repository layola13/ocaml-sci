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
       "\x34\x12\x34\x12\x44\x33\x22\x11\xff\xff\xff\xff\x00\x00\x00\x00");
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
  check "imm32 sign-extended group out of range falls back"
    (encodes (hdr ^ "    add rax, 2147483647\n    ret\n")
     && encodes (hdr ^ "    add rax, -2147483648\n    ret\n")
     && encodes (hdr ^ "    add eax, 4294967295\n    ret\n")
     && encodes (hdr ^ "    movabs rax, 4294967296\n    ret\n")
     && not (encodes (hdr ^ "    add rax, 2147483648\n    ret\n"))
     && not (encodes (hdr ^ "    add rax, 4294967296\n    ret\n"))
     && not (encodes (hdr ^ "    add rax, -2147483649\n    ret\n"))
     && not (encodes
               (hdr ^ "    cmp qword ptr [rax], 4294967295\n    ret\n"))
     && not (encodes (hdr ^ "    test rax, 4294967296\n    ret\n"))
     && not (encodes (hdr ^ "    imul rax, rax, 4294967296\n    ret\n")));
  check "fill value is 32-bit as semantics"
    (contains
       (encoded_bytes
          (hdr ^ "    ret\n    .section .rodata\nt:\n"
           ^ "    .fill 1, 8, 0x8000000000000001\n"))
       "\x01\x00\x00\x00\x00\x00\x00\x00"
     && contains
          (encoded_bytes
             (hdr ^ "    ret\n    .section .rodata\nt:\n"
              ^ "    .fill 40, 8, 0x8000000000000001\n"))
          "\x01\x00\x00\x00\x00\x00\x00\x00\x01\x00\x00\x00\x00\x00\x00\x00"
     && contains
          (encoded_bytes
             (hdr ^ "    ret\n    .section .rodata\nt:\n"
              ^ "    .fill 1, 8, -9223372036854775808\n"))
          "\x00\x00\x00\x00\x00\x00\x00\x00");
  (* operand-width mismatch guards: shapes GNU as rejects must
     fall back whole-unit, never collapse to the 32-bit encoding
     (xmm/st register, reg-reg width mismatch, 8-bit dest where
     the form has none, wrong qualified SSE mem width, GP source
     for an SSE source).  Positive controls are the stock shapes
     that must keep direct-encoding: unqualified mem paired with
     a register, 8/16-bit forms where they exist.  Verified
     shape-by-shape against GNU as 2.42 (encoder-regwidth
     evidence RESULT.md). *)
  let rejects shapes =
    List.for_all
      (fun s -> not (encodes (hdr ^ "    " ^ s ^ "\n    ret\n")))
      shapes
  in
  let accepts shapes =
    List.for_all
      (fun s -> encodes (hdr ^ "    " ^ s ^ "\n    ret\n"))
      shapes
  in
  check "width guard inc/dec xmm/st fall back"
    (rejects [ "inc xmm0"; "dec xmm0"; "inc st(0)"; "dec st(0)" ]
     && accepts
          [ "inc al"; "dec ax"; "inc eax"; "dec rax";
            "inc byte ptr [rax]" ]);
  check "width guard single-op xmm/st fall back"
    (rejects
       [ "neg xmm0"; "mul xmm0"; "div xmm0"; "idiv xmm0"; "not xmm0";
         "imul xmm0"; "neg st(0)"; "mul st(0)"; "div st(0)";
         "idiv st(0)"; "not st(0)"; "imul st(0)" ]
     && accepts
          [ "neg al"; "mul ax"; "div eax"; "idiv rax"; "not byte ptr [rax]";
            "imul qword ptr [rax]" ]);
  check "width guard lea dest fall back"
    (rejects [ "lea al, [rax]"; "lea xmm0, [rax]"; "lea st(0), [rax]" ]
     && accepts
          [ "lea ax, [rax]"; "lea eax, [rax]"; "lea rax, [rax]";
            "lea rax, qword ptr [rbx]" ]);
  check "width guard test reg,reg fall back"
    (rejects
       [ "test eax, al"; "test al, eax"; "test xmm0, eax";
         "test eax, xmm0"; "test st(0), eax"; "test eax, st(0)";
         "test byte ptr [rax], eax"; "test xmm0, 1"; "test st(0), 1" ]
     && accepts
          [ "test al, bl"; "test ax, bx"; "test eax, ebx";
            "test rax, rbx"; "test [rax], eax";
            "test dword ptr [rax], eax" ]);
  check "width guard imul 2/3-operand fall back"
    (rejects
       [ "imul eax, al"; "imul al, bl"; "imul rax, xmm0";
         "imul st(0), rax"; "imul rax, st(0)";
         "imul eax, byte ptr [rax]"; "imul al, bl, 3";
         "imul eax, al, 3"; "imul rax, xmm0, 3";
         "imul eax, byte ptr [rax], 3" ]
     && accepts
          [ "imul ax, bx"; "imul eax, ebx"; "imul rax, rbx";
            "imul eax, [rax]"; "imul eax, dword ptr [rax]";
            "imul ax, bx, 3"; "imul rax, rbx, 3"; "imul eax, [rax], 3" ]);
  check "width guard SSE mov source fall back"
    (rejects
       [ "movsd xmm0, eax"; "movsd xmm0, rax"; "movsd xmm0, st(0)";
         "movsd xmm0, dword ptr [rax]"; "movsd xmm0, byte ptr [rax]";
         "movsd dword ptr [rax], xmm0"; "movss xmm0, qword ptr [rax]";
         "movss xmm0, eax"; "movaps xmm0, qword ptr [rax]";
         "movaps xmm0, rax"; "movups xmm0, dword ptr [rax]";
         "movdqa xmm0, qword ptr [rax]";
         "movupd qword ptr [rax], xmm0" ]
     && accepts
          [ "movsd xmm0, xmm1"; "movsd xmm0, [rax]";
            "movsd xmm0, qword ptr [rax]"; "movsd [rax], xmm0";
            "movss xmm0, dword ptr [rax]"; "movaps xmm0, [rax]";
            "movdqu xmm0, [rax]"; "movapd xmm0, xmm1" ]);
  check "width guard SSE binary source fall back"
    (rejects
       [ "addsd xmm0, eax"; "addsd xmm0, dword ptr [rax]";
         "addss xmm0, qword ptr [rax]"; "xorps xmm0, qword ptr [rax]";
         "xorpd xmm0, rax"; "ucomisd xmm0, dword ptr [rax]";
         "comiss xmm0, qword ptr [rax]" ]
     && accepts
          [ "addsd xmm0, qword ptr [rax]"; "addsd xmm0, [rax]";
            "addss xmm0, dword ptr [rax]"; "xorps xmm0, [rax]";
            "ucomisd xmm0, qword ptr [rax]";
            "comiss xmm0, dword ptr [rax]" ]);
  check "width guard cmpxchg/xadd reg,reg fall back"
    (rejects
       [ "cmpxchg eax, al"; "cmpxchg al, eax";
         "cmpxchg byte ptr [rax], eax"; "cmpxchg st(0), rax";
         "cmpxchg rax, st(0)"; "xadd eax, al"; "xadd st(0), st(1)" ]
     && accepts
          [ "cmpxchg al, bl"; "cmpxchg ax, bx"; "cmpxchg [rax], eax";
            "cmpxchg dword ptr [rax], eax"; "xadd al, bl";
            "xadd [rax], rax" ]);
  check "width guard bt group fall back"
    (rejects
       [ "bt al, bl"; "bt xmm0, rax"; "bt rax, xmm0"; "bt st(0), rax";
         "bt al, 1"; "bt byte ptr [rax], al"; "bts al, 1";
         "btr xmm0, 1" ]
     && accepts
          [ "bt ax, bx"; "bt eax, ebx"; "bt rax, rbx"; "bt ax, 1";
            "bt [rax], rax"; "bt dword ptr [rax], eax";
            "bt qword ptr [rax], 1"; "btc ax, bx" ]);
  check "width guard bsf/bsr/popcnt/tzcnt/lzcnt fall back"
    (rejects
       [ "bsf eax, al"; "bsf al, bl"; "bsf rax, xmm0"; "bsf st(0), rax";
         "bsf eax, byte ptr [rax]"; "bsr al, bl"; "popcnt eax, al";
         "popcnt al, bl"; "tzcnt eax, al"; "tzcnt al, bl";
         "lzcnt eax, al"; "lzcnt al, bl" ]
     && accepts
          [ "bsf ax, bx"; "bsf eax, ebx"; "bsf rax, rbx";
            "bsf eax, [rax]"; "popcnt ax, bx"; "tzcnt ax, bx";
            "lzcnt ax, bx"; "lzcnt rax, [rax]" ]);
  check "width guard alu xmm/st fall back"
    (rejects
       [ "add xmm0, [rax]"; "add [rax], xmm0"; "add xmm0, xmm1";
         "add st(0), [rax]"; "add [rax], st(0)"; "add st(0), st(1)";
         "add st(0), 1"; "xor xmm0, xmm0"; "sub [rax], xmm0" ]
     && accepts
          [ "add eax, [rax]"; "add [rax], eax"; "cmp rax, [rax]" ]);
  check "width guard shift xmm/st fall back"
    (rejects
       [ "shl xmm0, 1"; "shl xmm0, cl"; "shr st(0), 1"; "rol xmm0, 2" ]
     && accepts
          [ "sar al, 1"; "shl ax, cl"; "shl byte ptr [rax], 1" ]);
  check "width guard cmov fall back"
    (rejects
       [ "cmove eax, al"; "cmove al, bl"; "cmove rax, xmm0";
         "cmove st(0), rax"; "cmove eax, byte ptr [rax]" ]
     && accepts
          [ "cmove ax, bx"; "cmove eax, ebx"; "cmove eax, [rax]" ]);
  check "width guard movzx/movsx dest st fall back"
    (rejects
       [ "movzx st(0), al"; "movsx st(0), al"; "movzx al, bl";
         "movzx eax, xmm0"; "movsx eax, st(0)" ]
     && accepts
          [ "movzx eax, al"; "movzx rax, ax"; "movsx rax, eax" ]);
  check "width guard nop operand fall back"
    (rejects
       [ "nop xmm0"; "nop st(0)"; "nop al"; "nop byte ptr [rax]" ]
     && accepts
          [ "nop ax"; "nop eax"; "nop rax"; "nop word ptr [rax]";
            "nop dword ptr [rax]"; "nop qword ptr [rax]" ]);
  check "width guard SSE conversion source fall back"
    (rejects
       [ "cvttsd2si eax, rax"; "cvttsd2si eax, st(0)";
         "cvttsd2si eax, dword ptr [rax]";
         "cvtsd2si rax, dword ptr [rax]";
         "cvttss2si eax, qword ptr [rax]"; "cvtss2si eax, rax";
         "cvtss2sd xmm0, eax"; "cvtss2sd xmm0, qword ptr [rax]";
         "cvtsd2ss xmm0, dword ptr [rax]"; "cvtsd2ss xmm0, rax";
         "sqrtsd xmm0, dword ptr [rax]"; "sqrtsd xmm0, rax";
         "sqrtss xmm0, qword ptr [rax]"; "sqrtss xmm0, eax";
         "roundsd xmm0, dword ptr [rax], 1"; "roundsd xmm0, rax, 1";
         "roundss xmm0, qword ptr [rax], 1" ]
     && accepts
          [ "cvttsd2si eax, xmm0"; "cvttsd2si eax, [rax]";
            "cvttsd2si eax, qword ptr [rax]";
            "cvttss2si eax, dword ptr [rax]"; "cvtss2sd xmm0, xmm1";
            "cvtss2sd xmm0, [rax]"; "cvtss2sd xmm0, dword ptr [rax]";
            "cvtsd2ss xmm0, qword ptr [rax]";
            "sqrtsd xmm0, qword ptr [rax]";
            "sqrtss xmm0, dword ptr [rax]";
            "roundsd xmm0, qword ptr [rax], 1";
            "roundss xmm0, dword ptr [rax], 1"; "roundss xmm0, xmm1, 1" ]);
  check "width guard mov/xchg/movq st and narrow fall back"
    (rejects
       [ "mov st(0), st(1)"; "mov st(0), [rax]"; "mov [rax], st(0)";
         "xchg st(0), st(1)"; "movq eax, ebx"; "movq al, bl";
         "movq eax, [rbx]"; "movq dword ptr [rax], eax"; "movq eax, 5" ]
     && accepts
          [ "mov eax, ebx"; "xchg al, bl"; "movq rax, rbx";
            "movq rax, [rbx]"; "movq [rax], rbx"; "movq rax, 5";
            "movq qword ptr [rax], 5"; "movq xmm0, rax";
            "movq rax, xmm0" ]);
  if !failures > 0 then begin
    Printf.printf "%d failures\n%!" !failures;
    exit 1
  end else
    Printf.printf "all obj_encode tests passed\n%!"
