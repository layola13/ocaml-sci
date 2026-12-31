# sart 第四轮 线程1/8 emit_function Alloc两臂+融合窥孔（2026-12-31）

帮助对象：我自己后端。结论：**967行全转，rattle+.rti探针76项
exit 42**（round3原39项+本轮37项）。产出只在本目录，未push，
未改sart-wt，bob/sci未碰。默认不可变+let mut（仅对应OCaml
ref/Hashtbl/while计数处）。

## 转完（src/emit_function.rt 2709→4105行）
接round3 thread3定版，源sart-wt/lib/emit_asm.ml 4818-5787：
- pending_fused 4818-4879（含未命中时invalidate_pending原样）
- word_copy 4901-4995（scan递归改循环、temps死性、fwd/rev）
- exn 4996-5021、bool_tag 5022-5056
- tick两形 5057-5139（sle形+放宽br-on-value形；第二形无
  not-pending守卫与源一致）
- index 5140-5307（dead_from、later_use扫描、pending登记）
- cmp-br 5308-5354（Release/Move跳过、cmp_dead_after、cc表
  compare_cc/is_int_compare 789-808一并转）
- Alloc堆臂 5355-5687：fixed/dyn inline快路（freelist校验+
  bump）、arena跳freelist、nozero、zero_fixed/zero_dyn、
  clear_outline、alloc_outline helper名、alloc_die、慢路
  test/jz/fail 235
- Alloc栈臂 5688-5787：固定区（clear_outline 32/48/64、
  稀疏零存、rep stosq）、dynstk ptr/cap复用+grow
- 求值顺序与源一致：pending→word→exn→bool→tick→index逐个
  求值（后守卫看已推进的idx），cmp-br仅全未命中时（||短路）
  且匹配原inst。env门改EmitOpts：alloc_die_on/zero_elide_on/
  mem2reg_on/index_fusion_on/heap_bytes(默认256MB)/out_cov。
- 依赖cov_labels/cov_analysis 1955-2060一并转（Cov_abort→
  None/abort旗，out_cov全局改opts传入），供zero-elide。

## 探针（src/main.rt，76项，exit 42）
Alloc：fixed32（freelist/movaps/头常量/call/fail）、dyn+
arena+nozero（无freelist无movaps）、dyn零填、outline64_die、
object+alloc_die、栈48六零存、clear_outline48、zero-elide
全覆盖零零存、dynstk grow/rep stosb。融合：word_copy 12对
fwd、exn cmp[rax+24]、bool shl/sar、tick两形dec-mem、index
[..*8+16]、pending直测[rax+rcx*8+8]、cmp-br cmp rax,5。
构建python3 build.py，编译约0.21s（.rti复用--unproved），
二进制617,672B。非与OCaml差分，未冒认字节等价；index
later_use→pending登记路径未探（需pin前置），pending消费
已直测。

## 错误
首编0错（round3探针39项原样过）；扩探针后一编过76项。
无实测错误需修。

## 剩余（emit_function内约179行，stub命中panic不静默错发）
- 头部pass 3565-3630（inline/mem2reg/cse/mirror/index/
  coalesce/tmp_color/move_elide）+constprop 4092-4122：恒等
- Call臂 5976-6038（emit_call/modify/alloc_st inline）、
  Op臂（emit_op他线程）、Panic imm32/stub臂 6090-6106
- Release_prov.extend、Sa_regalloc.areas全局写、
  emit_call_args栈参
下一步：Call臂接emit_call → 头部pass。
