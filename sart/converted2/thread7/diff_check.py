# Differential vs OCaml original: compile a copy of
# sart-wt/lib/{obj_parse,obj_encode}.ml in a temp dir (worktree
# untouched), encode the asm equivalent of main.rt's scenario,
# byte-compare with bin/probe.o produced by the rattle probe.
import subprocess,pathlib,tempfile,hashlib,shutil
B=pathlib.Path(__file__).parent
SRC=pathlib.Path.home()/'workspace/bear-ocaml/sart-wt/lib'
DRV=r'''
let src = String.concat "\n" [
".intel_syntax noprefix"; ".text"; ".globl main";
".type main, @function"; ".hidden helper"; ".weak weak_fn";
".globl data_obj"; ".type data_obj, @object";
".set main_alias, main"; "main:"; "    call extern_fn";
".Lloop:"; "    jmp .Lloop"; "helper:"; "    ret";
"weak_fn:"; "    ret"; "    .quad msg"; "    .quad main";
"    .pushsection .text.foo,\"axG\",@progbits,main,comdat";
"foo_fn:"; "    ret"; "    .popsection";
"    .section .rodata"; "msg:"; "    .ascii \"hi\\0\"";
"    .align 8"; "msg2:"; "    .byte 7";
"    .section .data"; "data_obj:"; "    .quad 42";
"    .word 4660, -2"; "    .section .bss"; "buf:";
"    .zero 16"; "    .section .note.GNU-stack,\"\",@progbits"; ""] in
match Obj_encode.encode_string src with
| Ok b -> let oc = open_out_bin Sys.argv.(1) in output_string oc b;
          close_out oc; Printf.printf "ok %d\n" (String.length b)
| Error e -> Printf.printf "error %s\n" e; exit 1
'''
with tempfile.TemporaryDirectory() as td:
    td=pathlib.Path(td)
    for n in ('obj_parse.ml','obj_encode.ml'):
        shutil.copy(SRC/n, td/n)
    (td/'drv.ml').write_text(DRV)
    p=subprocess.run(['ocamlopt','-o','drv','obj_parse.ml','obj_encode.ml','drv.ml'],
                     cwd=td,capture_output=True,text=True)
    assert p.returncode==0, p.stderr
    q=subprocess.run(['./drv','orig.o'],cwd=td,capture_output=True,text=True)
    orig=(td/'orig.o').read_bytes()
    mine=(B/'bin/probe.o').read_bytes()
    log=(f"orig: {q.stdout.strip()} sha256={hashlib.sha256(orig).hexdigest()}\n"
         f"rattle: {len(mine)} sha256={hashlib.sha256(mine).hexdigest()}\n"
         f"byte_identical={orig==mine}\n")
    (B/'logs/diff.log').write_text(log)
    print(log)
