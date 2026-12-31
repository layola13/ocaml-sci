import re,pathlib,json,collections
SRC=pathlib.Path.home()/'workspace/bear-ocaml/sart-wt/sart/thread4'
pats={
 'top_let':r'^let (?:rec )?[a-z_(]','let_rec':r'\blet rec\b','type_decl':r'^type ','exception':r'^exception',
 'open':r'^open ','match':r'\bmatch\b','function_kw':r'\bfunction\b','if_then_else':r'\bif\b.*\bthen\b',
 'begin_end':r'\bbegin\b','mutable_field':r'\bmutable\b','ref_word':r'\bref\b','assign_coloneq':r':=','field_assign':r'<-',
 'incr_decr':r'\b(?:incr|decr)\b','raise':r'\braise\b','try':r'\btry\b','Hashtbl':r'\bHashtbl\.',
 'Buffer':r'\bBuffer\.','Bytes':r'\bBytes\.','String_mod':r'\bString\.','List_mod':r'\bList\.',
 'Array_mod':r'\bArray\.','Int64':r'\bInt64\.','Int32':r'\bInt32\.','Char_mod':r'\bChar\.',
 'Printf':r'\bPrintf\.','Sys':r'\bSys\.','Option_mod':r'\bOption\.','Some_None':r'\b(?:Some|None)\b',
 'Ok_Error':r'\b(?:Ok|Error)\b','labelled_arg':r'~[a-z_]+\b','optional_arg':r'\?[a-z_]+\b',
 'string_lit':r'"(?:[^"\\]|\\.)*"','char_lit':r"'(?:\\.|[^'])'",'int64_lit_L':r'\b\d+L\b',
 'lor_land_lsl_lsr':r'\b(?:lor|land|lsl|lsr|lxor)\b','cons_op':r'::','arrow':r'->','pipe_op':r'\|>',
 'comment_open':r'\(\*','unit_lit':r'\(\)','tuple_or_paren':r'\(','array_index':r'\.\(','string_index':r'\.\[',
 'for_loop':r'\bfor\b.*\bdo\b','while_loop':r'\bwhile\b','ignore':r'\bignore\b',
}
out={}
for name in ['obj_encode','obj_parse','obj_encode_test']:
    text=(SRC/f'{name}.rt').read_text()
    lines=text.splitlines()
    c={k:len(re.findall(p,text,re.M)) for k,p in pats.items()}
    # lines containing OCaml-only markers (rough conversion surface)
    marker=re.compile(r'\(\*|:=|<-|\bmutable\b|\bHashtbl\.|\bBytes\.|\bBuffer\.|~[a-z_]|\bmatch\b|\bfunction\b|\bexception\b|\braise\b|\blet rec\b|::|\bSome\b|\bNone\b|\d+L\b|\b(?:lor|land|lsl|lsr)\b')
    c['_lines_total']=len(lines); c['_lines_with_ocaml_marker']=sum(1 for l in lines if marker.search(l))
    out[name]=c
    print(name,json.dumps(c))
pathlib.Path('census.json').write_text(json.dumps(out,indent=1))
