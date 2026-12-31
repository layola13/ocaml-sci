#!/usr/bin/env python3
"""sart round3 thread5 obj_encode encode_inst: assemble +
rattle probes. Steps:
 1 multi-crate from source (obj_parse.rt + obj_encode.rt)
 2 obj_parse true .rti reuse (round2 thread6 artifacts, copied
   into this dir) + obj_encode.rt source
 3 generate obj_encode.rti/.rtc/.rtg/.rts
 4 app against both prebuilt .rti (obj_parse + obj_encode)
Exit 0 iff every probe run exits 42. Differential vs OCaml
original is diff_check.py."""
import subprocess, pathlib, time, sys

B = pathlib.Path(__file__).parent
R = str(pathlib.Path.home()
        / 'workspace/bear-ocaml/rattle-compare-20261227/pkg/rattle')
PRE = (pathlib.Path.home()
       / 'workspace/bear-ocaml/rt-refactor-pilot-20261231/pre')
LIB = 'core,alloc,os,access,heap,global,std'
DEPS = [('core', []), ('os', ['core']), ('access', ['core', 'os']),
        ('global', ['core']), ('heap', ['core', 'access', 'os']),
        ('alloc', ['core', 'global']),
        ('std', ['core', 'access', 'alloc', 'global', 'heap', 'os'])]


def std_crates():
    return [n + '=' + str(PRE / f'{n}.rti')
            + (',' + ','.join(ds) if ds else '') for n, ds in DEPS]


def run(cmd, cwd=B):
    t = time.perf_counter()
    p = subprocess.run(cmd, cwd=cwd, capture_output=True, text=True)
    return p, time.perf_counter() - t


def build_app(name, parse_src, encode_src):
    crates = std_crates() + [
        f'obj_parse={parse_src},core,std',
        f'obj_encode={encode_src},core,std,obj_parse',
        'app=main.rt,core,std,obj_parse,obj_encode',
    ]
    p, dt = run([R, 'build'] + crates
                + ['--crate-name', 'app', '--output', f'bin/{name}',
                   '--unproved', '--library-crates', LIB])
    (B / f'logs/{name}.build.log').write_text(p.stdout + p.stderr)
    rc = None
    if p.returncode == 0:
        r = subprocess.run([str(B / f'bin/{name}')], cwd=B,
                           capture_output=True, text=True)
        (B / f'logs/{name}.run.log').write_text(r.stdout + r.stderr)
        rc = r.returncode
        print(r.stdout, end='')
        if r.stderr:
            print(r.stderr, end='')
    size = ((B / f'bin/{name}').stat().st_size
            if (B / f'bin/{name}').exists() else None)
    print(f'{name}: build_rc={p.returncode} run_exit={rc} '
          f'compile_s={dt:.3f} size={size}')
    if p.returncode:
        print((p.stdout + p.stderr)[-6000:])
    return p.returncode == 0 and rc == 42


ok = True
(B / 'bin').mkdir(exist_ok=True)
(B / 'logs').mkdir(exist_ok=True)

p, _ = run([sys.executable, 'assemble.py'])
print(p.stdout, end='')
ok &= p.returncode == 0

ok &= build_app('probe_src', 'obj_parse.rt', 'obj_encode.rt')
ok &= build_app('probe_parse_rti', 'obj_parse.rti', 'obj_encode.rt')

args = []
for n, _ in DEPS:
    args += ['--interface', str(PRE / f'{n}.rti'),
             '--codegen-interface', str(PRE / f'{n}.rtc')]
args += ['--interface', 'obj_parse.rti',
         '--codegen-interface', 'obj_parse.rtc']
for step, src, out in [('interface', 'obj_encode.rt',
                        'obj_encode.rti'),
                       ('codegen-interface', 'obj_encode.rt',
                        'obj_encode.rtc'),
                       ('bodies', 'obj_encode.rt', 'obj_encode.rtg')]:
    p, dt = run([R, step, src, '--crate-name', 'obj_encode',
                 '--output', out] + args
                + ['--library-crates', LIB])
    (B / f'logs/encode_{step}.log').write_text(p.stdout + p.stderr)
    size = (B / out).stat().st_size if (B / out).exists() else None
    print(f'obj_encode {step}: rc={p.returncode} size={size} '
          f'{dt:.3f}s')
    if p.returncode:
        print((p.stdout + p.stderr)[-6000:])
    ok &= p.returncode == 0

p, dt = run([R, 'object', 'obj_encode.rtg']
            + [str(PRE / f'{n}.rtg') for n, _ in DEPS]
            + ['obj_parse.rtg', '--crate-name', 'obj_encode',
               '--output', 'obj_encode.rts',
               '--library-crates', LIB])
(B / 'logs/encode_object.log').write_text(p.stdout + p.stderr)
size = ((B / 'obj_encode.rts').stat().st_size
        if (B / 'obj_encode.rts').exists() else None)
print(f'obj_encode object: rc={p.returncode} size={size} {dt:.3f}s')
if p.returncode:
    print((p.stdout + p.stderr)[-6000:])
ok &= p.returncode == 0

if ok:
    ok &= build_app('probe_both_rti', 'obj_parse.rti',
                    'obj_encode.rti')

print('ALL OK' if ok else 'FAILURES PRESENT')
sys.exit(0 if ok else 1)
