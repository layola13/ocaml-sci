import pathlib
H=pathlib.Path.home(); W=H/"workspace/bear-ocaml/sart-round7-20261231/thread7/work"
N=2000; G=20; PER=N//G
# SA: f_i identical to historical big2000.sa generation shape
sa=[]
for i in range(N):
    sa.append(f"""@f{i}(x: i64) -> i64:
L_ENTRY:
    t = mul x, 3
    a = add t, {i}
    !t
    !x
    u = shl a, 7
    b = xor a, u
    !u
    !a
    v = ashr b, 3
    c = add b, v
    !v
    !b
    w = mul c, 5
    !c
    r = sub w, {i}
    !w
    return r
""")
for g in range(G):
    body=[f"@g{g}() -> i64:\nL_ENTRY:\n    s_slot = stack_alloc 8\n    store s_slot+0, 0 as i64"]
    for k in range(PER):
        i=g*PER+k
        body.append(f"""    v{k} = call @f{i}({i})
    s{k} = load s_slot+0 as i64
    n{k} = add s{k}, v{k}
    store s_slot+0, n{k} as i64
    !v{k}
    !s{k}
    !n{k}""")
    body.append("    s = load s_slot+0 as i64\n    return s\n")
    sa.append("\n".join(body))
body=["@main() -> i32:\nL_ENTRY:\n    s_slot = stack_alloc 8\n    store s_slot+0, 0 as i64"]
for g in range(G):
    body.append(f"""    v{g} = call @g{g}()
    s{g} = load s_slot+0 as i64
    n{g} = add s{g}, v{g}
    store s_slot+0, n{g} as i64
    !v{g}
    !s{g}
    !n{g}""")
body.append("    s = load s_slot+0 as i64\n    r = and s, 255\n    !s\n    return r\n")
sa.append("\n".join(body))
(W/"big2000split.sa").write_text("\n".join(sa))
# RT equivalent
rt=[f"fn f{i}(x:i64)->i64 {{ let a=x*3+{i}; let b=a^(a<<7); let c=b+(b>>3); c*5-{i} }}" for i in range(N)]
for g in range(G):
    calls="".join(f"s+=f{g*PER+k}({g*PER+k});" for k in range(PER))
    rt.append(f"fn g{g}()->i64 {{ let mut s:i64=0; {calls} s }}")
rt.append("fn main() -> u8 { let mut s:i64=0; "+"".join(f"s+=g{g}();" for g in range(G))+"(s & 255) as u8 }")
d=W/"big2000split/src"; d.mkdir(parents=True,exist_ok=True)
(d/"main.rt").write_text("\n".join(rt)+"\n")
print("sa bytes",(W/"big2000split.sa").stat().st_size,"rt bytes",(d/"main.rt").stat().st_size)
