import subprocess, pathlib, sys, time
B = pathlib.Path(__file__).parent
R = str(pathlib.Path.home()/'workspace/bear-ocaml/rattle-compare-20261227/pkg/rattle')
PRE = pathlib.Path.home()/'workspace/bear-ocaml/rt-refactor-pilot-20261231/pre'
LIB = 'core,alloc,os,access,heap,global,std'
DEPS = [('core',[]),('os',['core']),('access',['core','os']),('global',['core']),
        ('heap',['core','access','os']),('alloc',['core','global']),
        ('std',['core','access','alloc','global','heap','os'])]
def build():
    subprocess.run([sys.executable, str(B/'tools/census.py')], check=True,
                   capture_output=True, text=True)
    subprocess.run([sys.executable, str(B/'tools/transform.py')], check=True)
    crates = [n+'='+str(PRE/f'{n}.rti')+(','+','.join(ds) if ds else '') for n, ds in DEPS]
    crates.append('app=src/app.rt,core,std')
    (B/'bin').mkdir(exist_ok=True)
    cmd = [R,'build']+crates+['--crate-name','app','--output','bin/app',
                              '--unproved','--library-crates',LIB]
    t = time.perf_counter()
    p = subprocess.run(cmd, cwd=B, capture_output=True, text=True)
    dt = time.perf_counter()-t
    print(' '.join(cmd)); print(f'rc={p.returncode} compile_s={dt:.3f}')
    print(p.stdout[-3000:]); print(p.stderr[-3000:])
    return p.returncode
if __name__ == '__main__':
    sys.exit(build())
