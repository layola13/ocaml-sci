import subprocess, pathlib, sys, time
B = pathlib.Path(__file__).parent
R = str(pathlib.Path.home()/'workspace/bear-ocaml/rattle-compare-20261227/pkg/rattle')
PRE = pathlib.Path.home()/'workspace/bear-ocaml/rt-refactor-pilot-20261231/pre'
LIB = 'core,alloc,os,access,heap,global,std'
DEPS = [('core',[]),('os',['core']),('access',['core','os']),('global',['core']),
        ('heap',['core','access','os']),('alloc',['core','global']),
        ('std',['core','access','alloc','global','heap','os'])]
def build(name='app'):
    subprocess.run([sys.executable, str(B/'tools/gen_batch1.py')], check=True)
    crates = [n+'='+str(PRE/f'{n}.rti')+(','+','.join(ds) if ds else '') for n, ds in DEPS]
    crates.append(f'app=src/{name}.rt,core,std')
    (B/'bin').mkdir(exist_ok=True)
    out = f'bin/{name}'
    cmd = [R,'build']+crates+['--crate-name','app','--output',out,
                              '--unproved','--library-crates',LIB]
    t = time.perf_counter()
    p = subprocess.run(cmd, cwd=B, capture_output=True, text=True)
    dt = time.perf_counter()-t
    print(' '.join(cmd)); print(f'rc={p.returncode} compile_s={dt:.3f}')
    print(p.stdout[-3000:]); print(p.stderr[-3000:])
    if p.returncode == 0:
        q = subprocess.run([str(B/out)], capture_output=True, text=True)
        print(f'run_rc={q.returncode} (42=all 15 probe checks pass) '
              f'stdout={q.stdout!r} stderr={q.stderr!r} size={(B/out).stat().st_size}')
    return p.returncode
if __name__ == '__main__':
    sys.exit(build(sys.argv[1] if len(sys.argv) > 1 else 'app'))
