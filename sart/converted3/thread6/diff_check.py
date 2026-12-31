#!/usr/bin/env python3
# Differential vs OCaml original: compile a copy of
# sart-wt/lib/{obj_parse,obj_encode}.ml in a temp dir (worktree
# untouched). Compare (1) bin/probe.o vs OCaml encode_string of
# the equivalent asm (relax scenario A, real encode_inst there),
# (2) bin/entry.o vs OCaml encode_string of the directive-only
# source, (3) CASE lines from probe stdout vs OCaml
# encode_string_classified on the same 11 sources.
import subprocess, pathlib, tempfile, hashlib, shutil, sys
B = pathlib.Path(__file__).parent
SRC = pathlib.Path.home() / 'workspace/bear-ocaml/sart-wt/lib'
DRV = r'''
let asm_a = String.concat "\n" [
".intel_syntax noprefix"; ".text"; ".globl main";
".type main, @function"; ".hidden helper"; ".weak weak_fn";
".globl data_obj"; ".type data_obj, @object";
".set main_alias, main"; "main:"; "    call extern_fn";
".Lloop:"; "    jmp .Lloop"; "helper:"; "    ret";
"weak_fn:"; "    ret"; "    je .Lloop"; "    jmp .Lfwd";
"    ret"; ".Lfwd:"; "    .quad msg"; "    .quad main";
"    .pushsection .text.foo,\"axG\",@progbits,main,comdat";
"foo_fn:"; "    ret"; "    .popsection";
"    .section .rodata"; "msg:"; "    .ascii \"hi\\0\"";
"    .align 8"; "msg2:"; "    .byte 7";
"    .section .data"; "data_obj:"; "    .quad 42";
"    .word 4660, -2"; "    .section .bss"; "buf:";
"    .zero 16"; "    .section .note.GNU-stack,\"\",@progbits"; ""] in
let entry_src = ".intel_syntax noprefix\n.text\n.globl main\n.type main, @function\nmain:\n.quad msg\n.quad main\n.section .rodata\nmsg:\n.ascii \"hi\\0\"\n.align 8\nmsg2:\n.byte 7\n.section .data\n.globl data_obj\ndata_obj:\n.quad 42\n.word 4660, -2\n.section .bss\nbuf:\n.zero 16\n.section .note.GNU-stack,\"\",@progbits\n" in
let write name = function
  | Ok b -> let oc = open_out_bin name in output_string oc b;
            close_out oc; Printf.printf "%s ok %d\n" name (String.length b)
  | Error e -> Printf.printf "%s error %s\n" name e; exit 1 in
write "orig_a.o" (Obj_encode.encode_string asm_a);
write "orig_entry.o" (Obj_encode.encode_string entry_src);
write "orig_b.o" (Obj_encode.encode_string
  ".text\n    jmp .Ltarget\n    .p2align 4\n    .zero 4\n.Ltarget:\n    ret\n");
write "orig_c.o" (Obj_encode.encode_string
  ".text\n.Lback:\n    .zero 8\n    .align 8\n    jmp .Lback\n");
write "orig_d.o" (Obj_encode.encode_string
  ".text\n    jmp .Lend\n    jmp .Lmid\n    .zero 120\n.Lmid:\n    .zero 4\n.Lend:\n    ret\n");
write "orig_e.o" (Obj_encode.encode_string
  ".text\nnamed:\n    jmp named\n    jne named\n");
let cases = [
  "bogusmnem rax\n"; ".bogusdir 1\n"; "mov rax, [bogus+\n";
  "x:\nx:\n"; ".type ghost, @function\n"; ".set a, nowhere\n";
  ".set a, b\n.set b, a\n"; ".section .bogus\n";
  ".globl f\n.type f, @bogus\nf:\n.byte 1\n";
  "aaaaaaaaaaaaaaaaaaaaaaaaaaaaaa rax\n";
  ".section .text\n.globl f\nf:\n.quad f\n";
] in
List.iteri (fun i src ->
  match Obj_encode.encode_string_classified src with
  | Ok b -> Printf.printf "CASE %d OK %d\n" i (String.length b)
  | Error r -> Printf.printf "CASE %d %s|%s|%s\n" i r.rj_stage
                 r.rj_bucket r.rj_why) cases
'''
ok = True
lines = []
with tempfile.TemporaryDirectory() as td:
    td = pathlib.Path(td)
    for n in ('obj_parse.ml', 'obj_encode.ml'):
        shutil.copy(SRC / n, td / n)
    (td / 'drv.ml').write_text(DRV)
    p = subprocess.run(['ocamlopt', '-o', 'drv', 'obj_parse.ml',
                        'obj_encode.ml', 'drv.ml'],
                       cwd=td, capture_output=True, text=True)
    assert p.returncode == 0, p.stderr
    q = subprocess.run(['./drv'], cwd=td, capture_output=True, text=True)
    assert q.returncode == 0, q.stdout + q.stderr
    for orig_name, mine_name in [('orig_a.o', 'bin/probe.o'),
                                 ('orig_entry.o', 'bin/entry.o'),
                                 ('orig_b.o', 'bin/probe_b.o'),
                                 ('orig_c.o', 'bin/probe_c.o'),
                                 ('orig_d.o', 'bin/probe_d.o'),
                                 ('orig_e.o', 'bin/probe_e.o')]:
        orig = (td / orig_name).read_bytes()
        mine = (B / mine_name).read_bytes()
        same = orig == mine
        ok = ok and same
        lines.append(
            f"{mine_name}: orig {len(orig)}B sha256={hashlib.sha256(orig).hexdigest()}\n"
            f"  rattle {len(mine)}B sha256={hashlib.sha256(mine).hexdigest()}\n"
            f"  byte_identical={same}")
    orig_cases = [l for l in q.stdout.splitlines()
                  if l.startswith('CASE ')]
    run_log = (B / 'logs/run.log').read_text()
    mine_cases = [l for l in run_log.splitlines()
                  if l.startswith('CASE ')]
    cases_same = orig_cases == mine_cases
    ok = ok and cases_same
    lines.append(f"cases: orig={len(orig_cases)} rattle={len(mine_cases)} "
                 f"identical={cases_same}")
    if not cases_same:
        for a, b in zip(orig_cases, mine_cases):
            if a != b:
                lines.append(f"  OCaml : {a}\n  rattle: {b}")
log = "\n".join(lines) + "\n"
(B / 'logs/diff.log').write_text(log)
print(log)
sys.exit(0 if ok else 1)
