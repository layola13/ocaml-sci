# RESULT ruili-sart 段24：mismatch余30首批 2027-01-02

基线 39c36193（段23 match318/mismatch30/silent0）。
DESIGN ec21315a先行。

## 实现

1. registry最小实现（替at shard sa_reg_lookup stub）：
   线性表{base,size}，sa_reg_add登记、lookup返回
   内含余量（one-past=0）、derived恒0（OCaml derived
   是记录的ptr_add结果非任意登记块，初版误判致
   *_src约30件guard_bad_ptr误杀，实测修正）。
   登记点：@const数组（main入口逐个add）、Alloc
   指令（stack/heap）、descriptor（desc_new）。
   放行类write/send/sendto/recv/snprintf/sscanf/
   loud_cap等guard_cap/dest由此真判。
2. descriptor形对齐：an shard补desc_is/
   env_buffer_data/len/free + sa_cx_env_get_an
   （env_get名与既有cx2 helper冲突改名），
   ec_body_a早期臂改指新helper（ac臂同步），
   set_var/get同表。descriptor_src输出逐字同
   OCaml（len=10 s=hello-desc...），env_paths/
   asm_mirror同转match。
3. Alloc size guard：负或>1GiB panic107
   （235x4件转match）。

冷编17/17 rc0，bin 11,622,912B。
hello/fib/vtable生成C 10077/11896/12473B
（段23为8810/10587/10949，registry登记行代价），
cc运行rc0。逃逸hello两路md5同e69b3f47…，
887,905B。

## 478重跑（同口径三段，diff24.py）

| cat | 段23 | 段24 |
|---|---|---|
| match | 318 | 336 |
| both_reject | 96 | 96 |
| cc_fail_sart | 7 | 7 |
| mismatch | 30 | 13 |
| ocaml_reject_sart_run | 17 | 16 |
| timeout_both | 4 | 4 |
| timeout_ocaml | 4 | 3 |
| ocaml_reject_sart_cc_fail | 2 | 3 |
| silent | 0 | 0 |

mismatch 30中17转match（放行类+descriptor3+
alloc235x4等），时序件在timeout/cc_fail间移1件。

## mismatch余13（下一段）

http2settings 233/0（OCaml weak stub响亮、
sart真实现，口径差）、0f8cea 229/0、thr_gaps
0/7、gasm_store/empty_codes、ed9e/594c/279f/
b92e 1/0、f0f1/5d14 1/3、0cede 0/1、9c916a
1/-11。

证据：~/workspace/rattle-refactor/diff24.py、
diff24-out/sweep-{0-160,160-320,320-478}.jsonl（仓外）。
未推，等主会话推回读。未发relay/BEAR，未改memory，
未碰held/SAB/OCaml树（只读）。
