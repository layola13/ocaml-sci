import re,pathlib,json,collections,subprocess,time,sys
sys.path.insert(0,str(pathlib.Path(__file__).parent))
from build_probe import build
SRC=pathlib.Path.home()/'workspace/bear-ocaml/sart-wt/sart/thread8'
OUT=pathlib.Path(__file__).parent
res={}
for name in ['main','test_sci','test_sla','test_wasm']:
    text=(SRC/f'{name}.rt').read_text(encoding='utf-8',errors='replace')
    lines=text.count('\n')
    # harness definitions: let check_foo / expect_foo / report / run_foo at col0
    defs=re.findall(r'^let (?:rec )?((?:check|expect|report|run|verify|assert)\w*)',text,re.M)
    shapes={}
    for d in sorted(set(defs)):
        occ=len(re.findall(r'\b'+re.escape(d)+r'\b',text))
        named=len(re.findall(r'(?m)^\s*'+re.escape(d)+r'\s+"',text))
        shapes[d]={'def':defs.count(d),'occurrences':occ,'callsite_named_literal':named}
    mods=collections.Counter(re.findall(r'\b([A-Z][A-Za-z0-9_]*)\.',text))
    pats={
      'assert_kw':r'\bassert\b','check_word':r'\bcheck\w*\b','expect_word':r'\bexpect\w*\b',
      'report_word':r'\breport\b','Printf':r'\bPrintf\.','Buffer':r'\bBuffer\.',
      'Unix':r'\bUnix\.','Sys':r'\bSys\.','Hashtbl':r'\bHashtbl\.',
      'let_ref':r'\blet \w+ = ref\b','assign_coloneq':r':=','incr':r'\bincr\b',
      'match':r'\bmatch\b','try':r'\btry\b','fun':r'\bfun\b','begin_end':r'\bbegin\b',
      'string_lit_lines':r'"','top_let':r'(?m)^let ','top_let_rec':r'(?m)^let rec ',
      'module_kw':r'(?m)^module ','open_kw':r'(?m)^open ',
    }
    counts={k:len(re.findall(v,text)) for k,v in pats.items()}
    # rattle first-error census on verbatim file
    t=time.perf_counter()
    try:
        p,dt=build(SRC/f'{name}.rt',OUT/f'probe/verbatim_{name}')
        err=(p.stdout+p.stderr).strip()
        rc=p.returncode
    except Exception as e:
        err=f'EXC {e}';rc=-1;dt=time.perf_counter()-t
    res[name]={'lines':lines,'counts':counts,'harness_shapes':shapes,
      'distinct_modules':len(mods),'top_modules':mods.most_common(15),
      'rattle_verbatim':{'rc':rc,'compile_s':round(dt,3),'error_count':len(re.findall(r'^error: ',err,re.M)),'error_kinds':collections.Counter(re.findall(r'^error: (.+)$',err,re.M)).most_common(),'error_head':err[:1500]}}
    print(name,lines,'rattle_rc',rc,err[:300].replace('\n',' | '))
(OUT/'census.json').write_text(json.dumps(res,indent=1,ensure_ascii=False),encoding='utf-8')
print(json.dumps({k:{'counts':v['counts'],'shapes':v['harness_shapes'],'mods':v['distinct_modules'],'top':v['top_modules'][:8]} for k,v in res.items()},indent=1,ensure_ascii=False))
