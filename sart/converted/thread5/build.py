#!/usr/bin/env python3
"""Assemble src/app.rt from src/parts/*.rtfrag and build+run the probe with
rattle, reusing the precompiled std .rti set (rt-refactor-pilot bench.py
pattern). Exit 42 from bin/app = all probe checks pass."""
import subprocess, pathlib, sys, time
B = pathlib.Path(__file__).parent
R = str(pathlib.Path.home() / 'workspace/bear-ocaml/rattle-compare-20261227/pkg/rattle')
PRE = pathlib.Path.home() / 'workspace/bear-ocaml/rt-refactor-pilot-20261231/pre'
LIB = 'core,alloc,os,access,heap,global,std'
DEPS = [('core', []), ('os', ['core']), ('access', ['core', 'os']),
        ('global', ['core']), ('heap', ['core', 'access', 'os']),
        ('alloc', ['core', 'global']),
        ('std', ['core', 'access', 'alloc', 'global', 'heap', 'os'])]
PARTS = ['01_sa_types', '02_util', '03_trap_head', '03_trap_table',
         '03_trap_tail', '04_capability', '05_layout', '06_main']

def assemble():
    src = ''.join((B / f'src/parts/{p}.rtfrag').read_text(encoding='utf-8') for p in PARTS)
    (B / 'src/app.rt').write_text(src, encoding='utf-8')
    return src.count('\n') + 1

def main():
    lines = assemble()
    crates = []
    for n, ds in DEPS:
        crates.append(n + '=' + str(PRE / f'{n}.rti') + (',' + ','.join(ds) if ds else ''))
    crates.append('app=src/app.rt,core,std')
    cmd = [R, 'build'] + crates + ['--crate-name', 'app', '--output', 'bin/app',
                                   '--unproved', '--library-crates', LIB]
    t = time.perf_counter()
    p = subprocess.run(cmd, cwd=B, capture_output=True, text=True)
    dt = time.perf_counter() - t
    (B / 'logs/build.log').write_text(p.stdout + p.stderr, encoding='utf-8')
    errs = (p.stdout + p.stderr).count('error:')
    print(f'app.rt lines={lines} build rc={p.returncode} errors={errs} wall={dt:.3f}s')
    if p.returncode:
        print((p.stdout + p.stderr)[-4000:])
        return p.returncode
    q = subprocess.run([str(B / 'bin/app')])
    size = (B / 'bin/app').stat().st_size
    print(f'probe run rc={q.returncode} (42=all pass) bin_size={size}')
    return 0 if q.returncode == 42 else 1

if __name__ == '__main__':
    sys.exit(main())
