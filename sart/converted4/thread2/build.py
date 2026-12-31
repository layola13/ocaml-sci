import subprocess,pathlib,sys
B=pathlib.Path(__file__).parent
R=str(pathlib.Path.home()/'workspace/bear-ocaml/rattle-compare-20261227/pkg/rattle')
PRE=pathlib.Path.home()/'workspace/bear-ocaml/rt-refactor-pilot-20261231/pre'
LIB='core,alloc,os,access,heap,global,std'
DEPS=[('core',[]),('os',['core']),('access',['core','os']),('global',['core']),('heap',['core','access','os']),('alloc',['core','global']),('std',['core','access','alloc','global','heap','os'])]
def build(src,out):
    crates=[]
    for n,ds in DEPS:
        crates.append(n+'='+str(PRE/f'{n}.rti')+(','+','.join(ds) if ds else ''))
    crates.append(f'app={src},core,std')
    cmd=[R,'build']+crates+['--crate-name','app','--output',out,'--unproved','--library-crates',LIB]
    print('+',' '.join(cmd),flush=True)
    p=subprocess.run(cmd,cwd=B,capture_output=True,text=True)
    print(p.stdout);print(p.stderr);print('rc=',p.returncode)
    return p.returncode
if __name__=='__main__':
    sys.exit(build(sys.argv[1],sys.argv[2]))
