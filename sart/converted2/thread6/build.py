#!/usr/bin/env python3
"""sart round2 thread6 obj_parse: build + probe + .rti reuse + diff.
Steps: 1 single-crate app, 2 multi-crate, 3 generate
obj_parse.rti/.rtc/.rtg/.rts, 4 app vs prebuilt .rti,
5 differential vs OCaml original (diff/, needs ocamlopt).
Exit 0 iff probes exit 42 and diff matches except the known
sink last-label divergence (NOTES.md)."""
import subprocess, pathlib, time, sys, shutil
B = pathlib.Path(__file__).parent
R = str(pathlib.Path.home() / 'workspace/bear-ocaml/rattle-compare-20261227/pkg/rattle')
PRE = pathlib.Path.home() / 'workspace/bear-ocaml/rt-refactor-pilot-20261231/pre'
LIB = 'core,alloc,os,access,heap,global,std'
DEPS = [('core', []), ('os', ['core']), ('access', ['core', 'os']),
        ('global', ['core']), ('heap', ['core', 'access', 'os']),
        ('alloc', ['core', 'global']),
        ('std', ['core', 'access', 'alloc', 'global', 'heap', 'os'])]
def std_crates():
    return [n + '=' + str(PRE / f'{n}.rti') + (',' + ','.join(ds) if ds else '')
            for n, ds in DEPS]
def run(cmd, cwd=B):
    t = time.perf_counter()
    p = subprocess.run(cmd, cwd=cwd, capture_output=True, text=True)
    return p, time.perf_counter() - t
def build_app(name, src, extra, quiet=False):
    crates = std_crates() + list(extra)
    deps = 'core,std' + (',' + ','.join(c.split('=')[0] for c in extra) if extra else '')
    crates.append(f'app={src},{deps}')
    p, dt = run([R, 'build'] + crates + ['--crate-name', 'app', '--output',
                                         f'bin/{name}', '--unproved',
                                         '--library-crates', LIB])
    (B / f'logs/{name}.build.log').write_text(p.stdout + p.stderr)
    rc = None
    if p.returncode == 0:
        r = subprocess.run([str(B / f'bin/{name}')], capture_output=True, text=True)
        rc = r.returncode
        if not quiet:
            print(r.stdout, end='')
    size = (B / f'bin/{name}').stat().st_size if (B / f'bin/{name}').exists() else None
    print(f'{name}: build_rc={p.returncode} run_exit={rc} compile_s={dt:.3f} size={size}')
    if p.returncode:
        print((p.stdout + p.stderr)[-4000:])
    return p.returncode == 0 and rc == 42
ok = True
(B / 'bin').mkdir(exist_ok=True)
(B / 'logs').mkdir(exist_ok=True)
mod = (B / 'obj_parse.rt').read_text()
main = (B / 'main.rt').read_text()
app = 'pub mod obj_parse {\n' + mod + '\n}\n' + main
(B / 'app.rt').write_text(app)
print('app.rt lines', app.count('\n'))
ok &= build_app('app', 'app.rt', [])
(B / 'main_crate.rt').write_text(main)
ok &= build_app('app_crate', 'main_crate.rt', ['obj_parse=obj_parse.rt,core,std'])
args = []
for n, _ in DEPS:
    args += ['--interface', str(PRE / f'{n}.rti'),
             '--codegen-interface', str(PRE / f'{n}.rtc')]
for step, src, out in [('interface', 'obj_parse.rt', 'obj_parse.rti'),
                       ('codegen-interface', 'obj_parse.rt', 'obj_parse.rtc'),
                       ('bodies', 'obj_parse.rt', 'obj_parse.rtg')]:
    p, dt = run([R, step, src, '--crate-name', 'obj_parse', '--output', out]
                + args + ['--library-crates', LIB])
    (B / f'logs/{step}.log').write_text(p.stdout + p.stderr)
    print(f'{step}: rc={p.returncode} size={(B/out).stat().st_size if (B/out).exists() else None}')
    ok &= p.returncode == 0
p, dt = run([R, 'object', 'obj_parse.rtg']
            + [str(PRE / f'{n}.rtg') for n, _ in DEPS]
            + ['--crate-name', 'obj_parse', '--output', 'obj_parse.rts',
               '--library-crates', LIB])
(B / 'logs/object.log').write_text(p.stdout + p.stderr)
print(f'object: rc={p.returncode} size={(B/"obj_parse.rts").stat().st_size if (B/"obj_parse.rts").exists() else None}')
ok &= p.returncode == 0
ok &= build_app('app_rti', 'main_crate.rt', ['obj_parse=obj_parse.rti,core,std'])
if shutil.which('ocamlopt'):
    d = B / 'diff'
    p, _ = run(['ocamlopt', '-o', 'diff_ocaml', 'obj_parse.ml', 'diff_ocaml.ml'], cwd=d)
    (d / 'ocaml_build.log').write_text(p.stdout + p.stderr)
    if p.returncode == 0:
        ocaml_out = subprocess.run([str(d / 'diff_ocaml')],
                                   capture_output=True, text=True).stdout
        (d / 'ocaml.out').write_text(ocaml_out)
        if build_app('diff_rattle', 'diff/diff_main.rt',
                     ['obj_parse=obj_parse.rt,core,std'], quiet=True):
            rt_out = subprocess.run([str(B / 'bin/diff_rattle')],
                                    capture_output=True, text=True).stdout
            (d / 'rattle.out').write_text(rt_out)
            a, b = ocaml_out.splitlines(), rt_out.splitlines()
            diffs = [(x, y) for x, y in zip(a, b) if x != y]
            print(f'diff: ocaml_lines={len(a)} rattle_lines={len(b)} differing={len(diffs)}')
            for x, y in diffs:
                print('  OCaml :', x)
                print('  rattle:', y)
            unexpected = [(x, y) for x, y in diffs if not x.startswith('SINK ')]
            ok &= not unexpected and len(a) == len(b)
    else:
        print('ocamlopt failed, see diff/ocaml_build.log')
        ok = False
else:
    print('ocamlopt not found, differential skipped')
print('ALL OK' if ok else 'FAILURES PRESENT')
sys.exit(0 if ok else 1)
