import subprocess,pathlib,time
B=pathlib.Path(__file__).parent
R=str(pathlib.Path.home()/'workspace/bear-ocaml/rattle-compare-20261227/pkg/rattle')
PRE=pathlib.Path.home()/'workspace/bear-ocaml/rt-refactor-pilot-20261231/pre'
LIB='core,alloc,os,access,heap,global,std'
DEPS=[('core',[]),('os',['core']),('access',['core','os']),('global',['core']),('heap',['core','access','os']),('alloc',['core','global']),('std',['core','access','alloc','global','heap','os'])]
crates=[n+'='+str(PRE/f'{n}.rti')+(','+','.join(ds) if ds else '') for n,ds in DEPS]
crates.append('app=main.rt,core,std')
cmd=[R,'build']+crates+['--crate-name','app','--output','bin/probe','--unproved','--library-crates',LIB]
t=time.perf_counter(); p=subprocess.run(cmd,cwd=B,capture_output=True,text=True); dt=time.perf_counter()-t
(B/'logs/build.log').write_text(p.stdout+p.stderr)
print('build_rc',p.returncode,'compile_s',round(dt,3))
if p.returncode:
    print((p.stdout+p.stderr)[-4000:])
else:
    q=subprocess.run([str(B/'bin/probe')],capture_output=True,text=True)
    (B/'logs/run.log').write_text(q.stdout+q.stderr)
    print(q.stdout,q.stderr,'run_exit',q.returncode,'size',(B/'bin/probe').stat().st_size)
