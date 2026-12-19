#!/usr/bin/env python3
"""unit111 size pricing: examples186 section composition + contract-item
(name shortening) priced-but-not-implemented savings estimate."""
import glob, gzip, os, subprocess, sys, tempfile, collections

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
SA = os.path.join(ROOT, "_build/default/bin/sa_wasm.exe")
if not os.path.exists(SA):
    SA = os.path.join(ROOT, "_build/default/bin/main.exe")
CORPUS = os.path.expanduser("~/workspace/sci-corpus")
ENV = dict(os.environ, SA_STD_PATH=os.path.join(CORPUS, "sa_std"))
SEC = {1:"type",2:"import",3:"function",4:"table",5:"memory",6:"global",
       7:"export",8:"start",9:"element",10:"code",11:"data",12:"datacount"}

def uleb(d,i):
    n=s=0
    while True:
        b=d[i]; i+=1; n|=(b&0x7f)<<s
        if not b&0x80: return n,i
        s+=7

def parse(d):
    assert d[:4]==b"\0asm"
    i=8; secs={}; imp_names=[]; exp_names=[]; nfunc_body=[]
    while i<len(d):
        sid=d[i]; i+=1
        ln,i=uleb(d,i); end=i+ln
        secs[SEC.get(sid,str(sid))]=secs.get(SEC.get(sid,str(sid)),0)+ln+ (2 if ln<128 else 3)
        if sid==2:
            cnt,j=uleb(d,i)
            for _ in range(cnt):
                ml,j=uleb(d,j); mod=d[j:j+ml].decode(); j+=ml
                nl,j=uleb(d,j); nm=d[j:j+nl].decode(); j+=nl
                imp_names.append((mod,nm))
                kind=d[j]; j+=1
                if kind==0: _,j=uleb(d,j)
                elif kind==1: j+=1; _,j=uleb(d,j)
                elif kind==2:
                    fl=d[j]; j+=1; _,j=uleb(d,j)
                    if fl&1: _,j=uleb(d,j)
                elif kind==3: j+=2
        elif sid==7:
            cnt,j=uleb(d,i)
            for _ in range(cnt):
                nl,j=uleb(d,j); nm=d[j:j+nl].decode(); j+=nl
                exp_names.append(nm); j+=1; _,j=uleb(d,j)
        elif sid==10:
            cnt,j=uleb(d,i)
            for _ in range(cnt):
                bl,j=uleb(d,j); nfunc_body.append(bl); j+=bl
        i=end
    return secs,imp_names,exp_names,nfunc_body

def main():
    files=sorted(glob.glob(os.path.join(ROOT,"examples/*.sa")))
    tot=0; gz=0; sec_tot=collections.Counter(); imp_name_bytes=0
    exp_name_bytes=0; imp_count=0; exp_count=0; short_save=0
    body_sizes=[]; per_file=[]
    tmp=tempfile.mkdtemp(prefix="size111_")
    for f in files:
        out=os.path.join(tmp,"o.wasm")
        r=subprocess.run([SA,"build-wasm",f,"-o",out],env=ENV,
                         capture_output=True,text=True)
        if r.returncode!=0:
            print("FAIL",os.path.basename(f),r.stderr[:120]); continue
        d=open(out,"rb").read()
        tot+=len(d); gz+=len(gzip.compress(d,9))
        secs,imps,exps,bodies=parse(d)
        for k,v in secs.items(): sec_tot[k]+=v
        imp_count+=len(imps); exp_count+=len(exps)
        for mod,nm in imps:
            imp_name_bytes+=len(mod)+len(nm)+2
            # contract pricing: module "e" + 2-char id vs current
            short_save+=max(0,(len(mod)+len(nm))-(1+2))
        for nm in exps:
            exp_name_bytes+=len(nm)+1
            short_save+=max(0,len(nm)-2)
        body_sizes+=bodies
        per_file.append((len(d),os.path.basename(f)))
    print(f"files={len(per_file)} total={tot} gzip9={gz} ratio={gz/tot:.3f}")
    for k,v in sec_tot.most_common():
        print(f"  sec {k:9s} {v:8d} {v/tot*100:5.1f}%")
    print(f"imports={imp_count} name_bytes={imp_name_bytes} "
          f"exports={exp_count} name_bytes={exp_name_bytes}")
    print(f"contract name-shortening priced saving ~{short_save}B "
          f"({short_save/tot*100:.1f}% of total) [NOT implemented, awaiting ruling]")
    body_sizes.sort(reverse=True)
    print(f"func bodies={len(body_sizes)} sum={sum(body_sizes)} "
          f"top10={body_sizes[:10]} median={body_sizes[len(body_sizes)//2]}")
    per_file.sort(reverse=True)
    print("largest:",per_file[:8])
    print("smallest:",per_file[-4:])

if __name__=="__main__":
    main()
