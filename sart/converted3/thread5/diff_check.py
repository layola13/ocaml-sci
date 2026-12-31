#!/usr/bin/env python3
"""Differential vs OCaml original (sart-wt/lib/obj_{parse,encode}.ml
copied to a temp dir, worktree untouched):
 1 corpus.s success path: OCaml encode_string with SA_NO_REL8=1
   (relax_text is the one unconverted block; rattle build_elf
   takes fixups as-is) byte-compared with bin/probe.o.
 2 same corpus with relaxation ON: sizes reported only -- the
   expected delta that relax_text conversion must close.
 3 error snippets: stage|bucket|why from encode_string_classified
   on both sides, generated from the single list below.
Exit 0 iff (1) byte-identical and (3) all match."""
import subprocess, pathlib, tempfile, hashlib, shutil, os, sys, json

B = pathlib.Path(__file__).parent
SRC = pathlib.Path.home() / 'workspace/bear-ocaml/sart-wt/lib'
R = str(pathlib.Path.home()
        / 'workspace/bear-ocaml/rattle-compare-20261227/pkg/rattle')
PRE = (pathlib.Path.home()
       / 'workspace/bear-ocaml/rt-refactor-pilot-20261231/pre')
LIB = 'core,alloc,os,access,heap,global,std'
DEPS = [('core', []), ('os', ['core']), ('access', ['core', 'os']),
        ('global', ['core']), ('heap', ['core', 'access', 'os']),
        ('alloc', ['core', 'global']),
        ('std', ['core', 'access', 'alloc', 'global', 'heap', 'os'])]

ERRORS = [
    ".text\nadd rax, 5000000000\n",
    ".text\nlock mov rax, rbx\n",
    ".text\nmov ah, r8b\n",
    ".section .bss\nmov rax, rbx\n",
    ".text\nadd [rax], 1\n",
    ".text\nrep add rax, rbx\n",
    ".text\nshl rax, rcx\n",
    ".text\nfoo:\nret\nfoo:\nret\n",
    ".text\nfrobnicate rax\n",
    ".text\nmovzx eax, edx\n",
    ".text\npush 5000000000\n",
    ".text\nfild st(1)\n",
    ".text\nmov qword ptr [rax], 5000000000\n",
    ".text\ntest xmm0, xmm0\n",
    ".text\njmp .Lmissing\n",
]

DRV = r'''
let read_all path =
  let ic = open_in_bin path in
  let n = in_channel_length ic in
  let s = really_input_string ic n in
  close_in ic; s
let () =
  let src = read_all Sys.argv.(1) in
  (match Obj_encode.encode_string src with
   | Ok b ->
       let oc = open_out_bin Sys.argv.(2) in
       output_string oc b; close_out oc;
       Printf.printf "ok %d\n" (String.length b)
   | Error e -> Printf.printf "error %s\n" e; exit 1);
  List.iter (fun s ->
    match Obj_encode.encode_string_classified s with
    | Ok _ -> Printf.printf "OK\n"
    | Error rj ->
        Printf.printf "%s|%s|%s\n" rj.Obj_encode.rj_stage
          rj.Obj_encode.rj_bucket rj.Obj_encode.rj_why)
    ERRORS
'''

def ocaml_str(s):
    return '"' + s.replace('\\', '\\\\').replace('"', '\\"') \
                  .replace('\n', '\\n') + '"'

def rt_str(s):
    return json.dumps(s)

ok = True
log_lines = []
with tempfile.TemporaryDirectory() as td:
    td = pathlib.Path(td)
    for n in ('obj_parse.ml', 'obj_encode.ml'):
        shutil.copy(SRC / n, td / n)
    drv = DRV.replace('ERRORS',
                      '[' + '; '.join(ocaml_str(e) for e in ERRORS)
                      + ']')
    (td / 'drv.ml').write_text(drv)
    p = subprocess.run(['ocamlopt', '-o', 'drv', 'obj_parse.ml',
                        'obj_encode.ml', 'drv.ml'],
                       cwd=td, capture_output=True, text=True)
    assert p.returncode == 0, p.stderr

    def run_ocaml(no_rel8, out_name):
        env = dict(os.environ)
        if no_rel8:
            env['SA_NO_REL8'] = '1'
        q = subprocess.run(['./drv', str(B / 'corpus.s'),
                            str(td / out_name)],
                           cwd=td, capture_output=True, text=True,
                           env=env)
        assert q.returncode == 0, q.stdout + q.stderr
        return q.stdout, (td / out_name).read_bytes()

    out_norelax, orig = run_ocaml(True, 'orig_norelax.o')
    mine = (B / 'bin/probe.o').read_bytes()
    identical = orig == mine
    log_lines.append(
        f'corpus SA_NO_REL8=1: ocaml {len(orig)}B '
        f'sha256={hashlib.sha256(orig).hexdigest()}')
    log_lines.append(
        f'corpus rattle:       {len(mine)}B '
        f'sha256={hashlib.sha256(mine).hexdigest()}')
    log_lines.append(f'byte_identical={identical}')
    ok &= identical
    if not identical:
        for i, (a, b) in enumerate(zip(orig, mine)):
            if a != b:
                log_lines.append(
                    f'first diff at {i}: ocaml={a:#x} rattle={b:#x}')
                break

    _, orig_relax = run_ocaml(False, 'orig_relax.o')
    log_lines.append(
        f'corpus relax ON (known delta, relax_text unconverted): '
        f'ocaml {len(orig_relax)}B vs rattle {len(mine)}B '
        f'(delta {len(mine) - len(orig_relax)}B)')

    ocaml_errors = out_norelax.splitlines()[1:]

# rattle error side, generated from the same list
rt_main = ['use obj_encode::*;', 'fn main() -> u8 {']
for e in ERRORS:
    rt_main.append(
        f'    match encode_string_classified({rt_str(e)}) {{')
    rt_main.append('        Ok(_) => println!("OK"),')
    rt_main.append(
        '        Err(rj) => println!("{}|{}|{}", rj.rj_stage, '
        'rj.rj_bucket, rj.rj_why),')
    rt_main.append('    }')
rt_main.append('    42')
rt_main.append('}')
(B / 'diff/errors_main.rt').write_text('\n'.join(rt_main) + '\n')
crates = [n + '=' + str(PRE / f'{n}.rti')
          + (',' + ','.join(ds) if ds else '') for n, ds in DEPS]
crates += ['obj_parse=obj_parse.rti,core,std',
           'obj_encode=obj_encode.rti,core,std,obj_parse',
           'app=diff/errors_main.rt,core,std,obj_parse,obj_encode']
p = subprocess.run([R, 'build'] + crates
                   + ['--crate-name', 'app', '--output',
                      'bin/probe_errors', '--unproved',
                      '--library-crates', LIB],
                   cwd=B, capture_output=True, text=True)
(B / 'logs/errors.build.log').write_text(p.stdout + p.stderr)
assert p.returncode == 0, (p.stdout + p.stderr)[-4000:]
q = subprocess.run([str(B / 'bin/probe_errors')], cwd=B,
                   capture_output=True, text=True)
rattle_errors = q.stdout.splitlines()
(B / 'diff/ocaml_errors.out').write_text(
    '\n'.join(ocaml_errors) + '\n')
(B / 'diff/rattle_errors.out').write_text(
    '\n'.join(rattle_errors) + '\n')
diffs = [(a, b) for a, b in zip(ocaml_errors, rattle_errors)
         if a != b]
log_lines.append(
    f'errors: ocaml={len(ocaml_errors)} rattle={len(rattle_errors)} '
    f'differing={len(diffs)}')
for a, b in diffs:
    log_lines.append(f'  OCaml : {a}')
    log_lines.append(f'  rattle: {b}')
ok &= not diffs and len(ocaml_errors) == len(rattle_errors) \
    and q.returncode == 42

log = '\n'.join(log_lines) + '\n'
(B / 'logs/diff.log').write_text(log)
print(log, end='')
print('DIFF OK' if ok else 'DIFF FAILURES')
sys.exit(0 if ok else 1)
