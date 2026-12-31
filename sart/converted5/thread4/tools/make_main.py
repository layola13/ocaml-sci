#!/usr/bin/env python3
"""Build src/main.rt from round4 thread1 main.rt (76 checks) +
round5 probes (tools/probes_round5.frag)."""
import pathlib

HERE = pathlib.Path(__file__).resolve().parent.parent
R4 = HERE.parent.parent / "sart-round4-20261231"
main = (R4 / "thread1/src/main.rt").read_text()
frag = (HERE / "tools/probes_round5.frag").read_text()

def rep(s, old, new, what):
    assert s.count(old) == 1, (what, s.count(old))
    return s.replace(old, new)

main = rep(main, "mod emit_function;\n",
           "mod emit_function;\nmod release_prov;\n", "mod")
helpers = '''
fn arg(v: Value) -> CallArg { CallArg { acap: Cap::By_value, aval: v } }
fn call_inst(dst: Option<&str>, func: &str, args: Vec<CallArg>) -> Instruction {
    inst(Body::Call {
        dst: match dst { Some(d) => Some(String::from(d)), None => None },
        func: String::from(func), args: args })
}
fn sig_kind(name: &str, entry: i64, kind: FuncKind, ty: PrimType,
            fallible: bool) -> FuncSig {
    FuncSig { fid: 0, fname: String::from(name), params: Vec::new(),
        fkind: kind, return_cap: None, return_ty: ty,
        return_nominal: None, return_fallible: fallible,
        fails_declared: None, entry: entry, is_variadic: false,
        ignored: false, should_panic: false }
}
fn run_mod(caller: &FuncSig, others: Vec<FuncSig>,
           insts: Vec<Instruction>, opts: &EmitOpts) -> String {
    let mut sigs: Vec<FuncSig> = vec![caller.clone()];
    let mut i: usize = 0;
    while i < others.len() { sigs.push(others[i].clone()); i += 1; }
    let m = Module { sigs: sigs, consts: Vec::new(), insts: insts };
    emit_function(&m, caller, HashMap::new(), opts)
}
'''
main = rep(main, "\nfn main() -> u8 {", helpers + "\nfn main() -> u8 {",
           "helpers")
tail = '    eprintln!("checks={} text_bytes={} pins={} text2_bytes={}", checks, text.len(), pins.len(), text2.len());\n    42\n}\n'
main = rep(main, tail,
           frag + '    eprintln!("checks={} text_bytes={} pins={} text2_bytes={}", checks, text.len(), pins.len(), text2.len());\n    if checks < 120 { eprintln!("checks too few {}", checks); return 99; }\n    42\n}\n',
           "probes")
dest = HERE / "src/main.rt"
dest.write_text(main)
print(f"wrote {dest} lines={main.count(chr(10))}")
