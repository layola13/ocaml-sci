import subprocess,pathlib,time,sys
B=pathlib.Path(__file__).parent
R=str(pathlib.Path.home()/'workspace/bear-ocaml/rattle-compare-20261227/pkg/rattle')
PRE=pathlib.Path.home()/'workspace/bear-ocaml/rt-refactor-pilot-20261231/pre'
LIB='core,alloc,os,access,heap,global,std'
DEPS=[('core',[]),('os',['core']),('access',['core','os']),('global',['core']),('heap',['core','access','os']),('alloc',['core','global']),('std',['core','access','alloc','global','heap','os'])]
def std_cmd(src,out):
    crates=[n+'='+str(PRE/f'{n}.rti')+(','+','.join(ds) if ds else '') for n,ds in DEPS]
    crates.append(f'app={src},core,std')
    return [R,'build']+crates+['--crate-name','app','--output',out,'--unproved','--library-crates',LIB]
for src in sys.argv[1:]:
    name=pathlib.Path(src).stem
    out=f'bin/{name}'
    t=time.perf_counter(); p=subprocess.run(std_cmd(src,out),cwd=B,capture_output=True,text=True); dt=time.perf_counter()-t
    (B/f'logs/{name}.build.log').write_text(p.stdout+p.stderr)
    rc=None
    if p.returncode==0:
        rc=subprocess.run([str(B/out)]).returncode
    print(name,'build_rc',p.returncode,'run_exit',rc,'compile_s',round(dt,3),'size',(B/out).stat().st_size if (B/out).exists() else None)
    if p.returncode: print((p.stdout+p.stderr)[-3000:])
