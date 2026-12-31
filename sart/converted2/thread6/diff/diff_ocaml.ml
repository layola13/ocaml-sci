
module P = Obj_parse
let render_reg r = Printf.sprintf "reg(%s,%d,%d)" r.P.rname r.P.rwidth r.P.rindex
let render_op = function
  | P.Reg r -> render_reg r
  | P.Imm v -> Printf.sprintf "imm(%Ld)" v
  | P.Label s -> Printf.sprintf "label(%s)" s
  | P.Mem m ->
      let base = match m.P.mbase with Some r -> render_reg r | None -> "-" in
      let idx = match m.P.mindex with Some (r,s) -> Printf.sprintf "%s*%d" (render_reg r) s | None -> "-" in
      let rip = match m.P.mrip_label with Some s -> s | None -> "-" in
      let lab = match m.P.mlabel with Some s -> s | None -> "-" in
      Printf.sprintf "mem(w=%d,base=%s,idx=%s,disp=%Ld,rip=%s,lab=%s)" m.P.mwidth base idx m.P.mdisp rip lab
let render_dir = function
  | P.D_intel_syntax -> "intel_syntax"
  | P.D_text -> "text"
  | P.D_section (n,g) -> Printf.sprintf "section(%s,%s)" n (match g with Some s -> s | None -> "-")
  | P.D_pushsection (n,g) -> Printf.sprintf "pushsection(%s,%s)" n (match g with Some s -> s | None -> "-")
  | P.D_popsection -> "popsection"
  | P.D_hidden s -> "hidden("^s^")"
  | P.D_globl s -> "globl("^s^")"
  | P.D_weak s -> "weak("^s^")"
  | P.D_type (a,b) -> Printf.sprintf "type(%s,%s)" a b
  | P.D_set (a,b) -> Printf.sprintf "set(%s,%s)" a b
  | P.D_p2align v -> Printf.sprintf "p2align(%d)" v
  | P.D_ascii s -> "ascii[" ^ String.concat "," (List.init (String.length s) (fun i -> string_of_int (Char.code s.[i]))) ^ "]"
  | P.D_byte v -> Printf.sprintf "byte(%d)" v
  | P.D_quad_imm v -> Printf.sprintf "quad_imm(%Ld)" v
  | P.D_quad_label s -> "quad_label("^s^")"
  | P.D_fill (a,b,c) -> Printf.sprintf "fill(%d,%d,%d)" a b c
  | P.D_data (sz,vs) -> Printf.sprintf "data(%d,[%s])" sz (String.concat "," (List.map Int64.to_string vs))
  | P.D_zero v -> Printf.sprintf "zero(%d)" v
  | P.D_align v -> Printf.sprintf "align(%d)" v
let render_item = function
  | P.Label_def s -> "label_def("^s^")"
  | P.Directive d -> "dir("^render_dir d^")"
  | P.Inst { mnem; prefix; ops; line } ->
      Printf.sprintf "inst(%s,%s,%d,[%s])" mnem (match prefix with Some p -> p | None -> "-") line
        (String.concat ";" (List.map render_op ops))
let lines = [
  "mov rax, rbx";
  "mov rax, qword ptr [rbp - 8]";
  "lea rax, [rip + sa_const_X]";
  "mov rax, [rbx + rcx*4 - 32]";
  "fld st(3)";
  "lock inc qword ptr [rax]";
  "movabs rax, -9223372036854775808";
  "call .Ltarget";
  "foo: mov rax, 1";
  "a: b: c: ret";
  "jne foo";
  "cmovne rax, rcx";
  "setne al";
  "movsd xmm0, [rax]";
  "xorps xmm1, xmm1";
  "push rbp";
  "pop r15";
  "add rsp, 24";
  "sub rsp, 0x18";
  "cmp rax, -1";
  "test al, al";
  "shl rax, cl";
  "imul rax, rbx, 7";
  "movzx eax, byte ptr [rsi]";
  "movsx rax, word ptr [rdi + 2]";
  "mov rax, [rsp]";
  "mov rax, [rbp]";
  "mov rax, [rip + .Lstr]";
  "mov rax, [sa_global]";
  "mov rax, [rax + rax*8]";
  "mov rax, [rcx*4 + 16]";
  "rep movsb";
  "repne scasb";
  "pause";
  "syscall";
  "ud2";
  "int3";
  "cqo";
  "cltq";
  ".text";
  ".intel_syntax noprefix";
  ".globl foo";
  ".weak foo";
  ".hidden foo";
  ".type foo, @function";
  ".type foo,@object";
  ".p2align 4";
  ".p2align 0";
  ".section .rodata.sa_k_X,\"aG\",@progbits,sa_k_X,comdat";
  ".pushsection .text.foo,\"ax\",@progbits";
  ".popsection";
  ".section .note.GNU-stack,\"\",@progbits";
  ".section .data,\"aw\",@progbits";
  ".section .rodata,\"aw\",@progbits";
  ".byte 255";
  ".byte 1, -1, 0x7f";
  ".quad foo";
  ".quad -1";
  ".quad 1, 2";
  ".long 1, 2";
  ".word 65535";
  ".short -2";
  ".zero 16";
  ".space 8";
  ".align 16";
  ".fill 3, 1, 65";
  ".set a, b";
  ".ascii \"hello\"";
  ".ascii \"a\\n\\101\\\"\\\\\"";
  ".ascii \"\\377\\0\"";
  "frobnicate rax";
  "mov rax, [rip]";
  "mov rax, @@";
  ".bogus x";
  ".p2align 99";
  ".byte 999";
  "mov rax, [rbx + rcx*3]";
  "mov rax, [rbx - rcx]";
  "mov rax, dword ptr rbx";
  ".globl 9x";
  "mov";
  "ret 8";
  "jmp *rax";
  "mov rax, 18446744073709551615";
  "mov rax, 0xffffffffffffffff";
  "mov rax, 0x10000000000000000";
  "add rax, SA_HEAP_BYTES";
  "  mov   rax ,  rbx  ";
  "mov rax,rbx # comment";
  ".L1: jmp .L1";
  "mov ah, al";
  "mov spl, dil";
  "mov r8b, r15w";
  "mov xmm15, xmm0";
  "cvtsi2sd xmm0, rax";
  "ucomisd xmm0, xmm1";
  "fld1";
  "fyl2x";
  "bswap rax";
  "popcnt rax, rbx";
  "tzcnt rax, rbx";
  "xchg rax, rbx";
  "cmpxchg [rax], rbx";
  "mov rax, [rbp + 8]";
  "mov rax, [rbp - 128]";
  "mov rax, [rbp - 129]"
]
let () =
  List.iteri (fun i l ->
    match (try Ok (P.parse_line ~line:(i+1) l) with P.Fallback fb -> Error fb) with
    | Ok items -> Printf.printf "%d OK %s\n" i (String.concat " | " (List.map render_item items))
    | Error fb -> Printf.printf "%d ERR %d %s\n" i fb.P.fb_line fb.P.fb_why) lines;
  (* whole-doc parse + shape stats + sink chunk *)
  let doc = ".equ SA_HEAP_BYTES, 4096\nfoo:\nmov rax, SA_HEAP_BYTES+8\n.ascii \"x\"\nret\n" in
  (match P.parse doc with
   | Ok items -> Printf.printf "DOC OK %s\n" (String.concat " | " (List.map render_item items))
   | Error fb -> Printf.printf "DOC ERR %d %s\n" fb.P.fb_line fb.P.fb_why);
  (match P.shape_stats "mov rax, rbx\nmov rcx, rdx\nret\n" with
   | Ok st ->
       let shapes = Hashtbl.fold (fun k v acc -> (k,v)::acc) st.P.st_shapes [] in
       let shapes = List.sort compare shapes in
       Printf.printf "SHAPES lines=%d insts=%d %s\n" st.P.st_lines st.P.st_insts
         (String.concat "," (List.map (fun (k,v) -> Printf.sprintf "%s=%d" k v) shapes))
   | Error fb -> Printf.printf "SHAPES ERR %s\n" fb.P.fb_why);
  let items = ref [] in
  let sk = P.sink_create (fun it -> items := it :: !items) in
  (try
     P.sink_add_chunk sk ".equ N, 7\nbar:\nadd rax, N*3\n.ascii \"x\"\n";
     let st = P.sink_stats sk in
     Printf.printf "SINK lines=%d fast=%d generic=%d equ=%d bytes=%d last=%s chunks=%d items=%s\n"
       st.P.sk_lines st.P.sk_fast st.P.sk_generic st.P.sk_equ st.P.sk_bytes st.P.sk_last_label st.P.sk_chunks
       (String.concat " | " (List.map render_item (List.rev !items)))
   with P.Fallback fb -> Printf.printf "SINK ERR %d %s\n" fb.P.fb_line fb.P.fb_why)
