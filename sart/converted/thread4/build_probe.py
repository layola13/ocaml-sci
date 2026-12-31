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
def nostd_cmd(src,out):
    return [R,'build',f'app={src}','--crate-name','app','--output',out,'--unproved']
jobs=[('probe_obj',nostd_cmd),('probe_obj_std',std_cmd)]
for name,fn in jobs:
    t=time.perf_counter(); p=subprocess.run(fn(f'{name}.rt',f'bin/{name}'),cwd=B,capture_output=True,text=True); dt=time.perf_counter()-t
    (B/f'logs/{name}.build.log').write_text(p.stdout+p.stderr)
    rc=None
    if p.returncode==0:
        rc=subprocess.run([str(B/f'bin/{name}')]).returncode
    print(name,'build_rc',p.returncode,'run_exit',rc,'compile_s',round(dt,3),'size',(B/f'bin/{name}').stat().st_size if (B/f'bin/{name}').exists() else None)
    if p.returncode: print((p.stdout+p.stderr)[-2000:])
