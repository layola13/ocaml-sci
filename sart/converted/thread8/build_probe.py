import subprocess,pathlib,sys,time
R=str(pathlib.Path.home()/'workspace/bear-ocaml/rattle-compare-20261227/pkg/rattle')
PILOT=pathlib.Path.home()/'workspace/bear-ocaml/rt-refactor-pilot-20261231'
DEPS=[('core',[]),('os',['core']),('access',['core','os']),('global',['core']),('heap',['core','access','os']),('alloc',['core','global']),('std',['core','access','alloc','global','heap','os'])]
def build(src,out):
    crates=[n+'='+str(PILOT/f'pre/{n}.rti')+(','+','.join(ds) if ds else '') for n,ds in DEPS]
    crates.append(f'app={src},core,std')
    cmd=[R,'build']+crates+['--crate-name','app','--output',str(out),'--unproved','--library-crates','core,alloc,os,access,heap,global,std']
    t=time.perf_counter();p=subprocess.run(cmd,capture_output=True,text=True);dt=time.perf_counter()-t
    return p,dt
if __name__=='__main__':
    base=pathlib.Path(__file__).parent
    p,dt=build(base/'probe/cli_probe.rt',base/'probe/cli_probe')
    print('rc',p.returncode,'compile_s',round(dt,3));print((p.stdout+p.stderr)[-4000:])
    sys.exit(p.returncode)
