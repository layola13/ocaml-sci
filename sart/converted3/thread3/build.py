import subprocess,pathlib,sys,time
B=pathlib.Path(__file__).parent
R=str(pathlib.Path.home()/'workspace/bear-ocaml/rattle-compare-20261227/pkg/rattle')
PRE=pathlib.Path.home()/'workspace/bear-ocaml/rt-refactor-pilot-20261231/pre'
LIB='core,alloc,os,access,heap,global,std'
DEPS=[('core',[]),('os',['core']),('access',['core','os']),('global',['core']),('heap',['core','access','os']),('alloc',['core','global']),('std',['core','access','alloc','global','heap','os'])]
def build():
    crates=[n+'='+str(PRE/f'{n}.rti')+(','+','.join(ds) if ds else '') for n,ds in DEPS]
    crates.append('app=src/main.rt,core,std')
    cmd=[R,'build']+crates+['--crate-name','app','--output','bin/probe','--unproved','--library-crates',LIB]
    t=time.perf_counter(); p=subprocess.run(cmd,cwd=B,capture_output=True,text=True); dt=time.perf_counter()-t
    print(' '.join(cmd)); print(f'rc={p.returncode} compile_s={dt:.3f}')
    print(p.stdout[-6000:]); print(p.stderr[-6000:])
    if p.returncode==0:
        q=subprocess.run([str(B/'bin/probe')],capture_output=True,text=True)
        print(f'run_rc={q.returncode} stdout={q.stdout!r} stderr={q.stderr!r} size={(B/"bin/probe").stat().st_size}')
    return p.returncode
if __name__=='__main__':
    sys.exit(build())
