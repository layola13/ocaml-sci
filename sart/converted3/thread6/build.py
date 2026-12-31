#!/usr/bin/env python3
"""sart round3 thread6 obj_encode relax/entry/bucket.
Steps: 1 multi-crate app (obj_parse + obj_encode crates,
rattle --unproved + pilot pre/*.rti), 2 run probe + SA_NO_REL8
branch, 3 generate obj_parse/obj_encode .rti/.rtc/.rtg/.rts,
4 app vs prebuilt .rti, 5 differential vs OCaml original.
Exit 0 iff probes exit 42 and diff is byte/string identical."""
import subprocess, pathlib, time, sys, os
B = pathlib.Path(__file__).parent
R = str(pathlib.Path.home() / 'workspace/bear-ocaml/rattle-compare-20261227/pkg/rattle')
PRE = pathlib.Path.home() / 'workspace/bear-ocaml/rt-refactor-pilot-20261231/pre'
LIB = 'core,alloc,os,access,heap,global,std'
DEPS = [('core', []), ('os', ['core']), ('access', ['core', 'os']),
        ('global', ['core']), ('heap', ['core', 'access', 'os']),
        ('alloc', ['core', 'global']),
        ('std', ['core', 'access', 'alloc', 'global', 'heap', 'os'])]
(B / 'bin').mkdir(exist_ok=True)
(B / 'logs').mkdir(exist_ok=True)

def std_crates():
    return [n + '=' + str(PRE / f'{n}.rti') + (',' + ','.join(ds) if ds else '')
            for n, ds in DEPS]

def run(cmd, cwd=B):
    t = time.perf_counter()
    p = subprocess.run(cmd, cwd=cwd, capture_output=True, text=True)
    return p, time.perf_counter() - t

def build_app(name, extra):
    crates = std_crates() + list(extra)
    crates.append('app=main_crate.rt,core,std,obj_parse,obj_encode')
    p, dt = run([R, 'build'] + crates + ['--crate-name', 'app',
                                         '--output', f'bin/{name}',
                                         '--unproved',
                                         '--library-crates', LIB])
    (B / f'logs/{name}.build.log').write_text(p.stdout + p.stderr)
    rc = None
    if p.returncode == 0:
        r = subprocess.run([str(B / f'bin/{name}')], cwd=B,
                           capture_output=True, text=True)
        rc = r.returncode
        (B / f'logs/{name}.run.log').write_text(r.stdout + r.stderr)
        if name == 'probe':
            (B / 'logs/run.log').write_text(r.stdout + r.stderr)
            print(r.stdout, r.stderr, end='')
    size = (B / f'bin/{name}').stat().st_size if (B / f'bin/{name}').exists() else None
    print(f'{name}: build_rc={p.returncode} run_exit={rc} '
          f'compile_s={dt:.3f} size={size}')
    if p.returncode:
        print((p.stdout + p.stderr)[-6000:])
    return p.returncode == 0 and rc == 42

ok = True
main = (B / 'main.rt').read_text()
(B / 'main_crate.rt').write_text(
    main.replace('mod obj_parse;\nmod obj_encode;\n', ''))
ok &= build_app('probe', ['obj_parse=obj_parse.rt,core,std',
                          'obj_encode=obj_encode.rt,core,std,obj_parse'])
env = dict(os.environ, SA_NO_REL8='1', PROBE_NOREL8='1')
q2 = subprocess.run([str(B / 'bin/probe')], cwd=B,
                    capture_output=True, text=True, env=env)
(B / 'logs/run_norel8.log').write_text(q2.stdout + q2.stderr)
print(q2.stdout, q2.stderr, 'norel8_exit', q2.returncode)
ok = ok and q2.returncode == 42

def gen_interfaces(crate, extra_deps):
    args = []
    for n, _ in DEPS:
        args += ['--interface', str(PRE / f'{n}.rti'),
                 '--codegen-interface', str(PRE / f'{n}.rtc')]
    for d in extra_deps:
        args += ['--interface', f'{d}.rti',
                 '--codegen-interface', f'{d}.rtc']
    good = True
    for step, out in [('interface', f'{crate}.rti'),
                      ('codegen-interface', f'{crate}.rtc'),
                      ('bodies', f'{crate}.rtg')]:
        p, dt = run([R, step, f'{crate}.rt', '--crate-name', crate,
                     '--output', out] + args + ['--library-crates', LIB])
        (B / f'logs/{crate}_{step}.log').write_text(p.stdout + p.stderr)
        print(f'{crate} {step}: rc={p.returncode} '
              f'size={(B / out).stat().st_size if (B / out).exists() else None}')
        if p.returncode:
            print((p.stdout + p.stderr)[-4000:])
        good = good and p.returncode == 0
    rtgs = [str(PRE / f'{n}.rtg') for n, _ in DEPS]
    rtgs += [f'{d}.rtg' for d in extra_deps]
    p, dt = run([R, 'object', f'{crate}.rtg'] + rtgs +
                ['--crate-name', crate, '--output', f'{crate}.rts',
                 '--library-crates', LIB])
    (B / f'logs/{crate}_object.log').write_text(p.stdout + p.stderr)
    print(f'{crate} object: rc={p.returncode} '
          f'size={(B / f"{crate}.rts").stat().st_size if (B / f"{crate}.rts").exists() else None}')
    if p.returncode:
        print((p.stdout + p.stderr)[-4000:])
    return good and p.returncode == 0

ok &= gen_interfaces('obj_parse', [])
ok &= gen_interfaces('obj_encode', ['obj_parse'])
ok &= build_app('probe_rti', ['obj_parse=obj_parse.rti,core,std',
                              'obj_encode=obj_encode.rti,core,std,obj_parse'])
d = subprocess.run([sys.executable, 'diff_check.py'], cwd=B,
                   capture_output=True, text=True)
print(d.stdout, d.stderr, 'diff_rc', d.returncode)
ok = ok and d.returncode == 0
print('ALL OK' if ok else 'FAILURES PRESENT')
sys.exit(0 if ok else 1)
