# sart 第七轮 线程2/8 inline/constprop/dce/dataflow 接整链默认口径差分（2026-12-31）

帮助对象：我自己后端。结论：**四件全接整链、默认口径（无任何
SA_* env）整 .s 差分 fails=0**——15 样本中 11 个与 OCaml 原版
逐字节全等，余 4 个差额全是未接的 builtins 空档/尾部纯 insert
（sart 纯子序列，0 replace/delete）；6 个可运行样本三路
（sart .s / OCaml .s / sart --emit-obj .o）stdout+rc 一致。
未 push，bob/sci 未碰，sart-wt 只读未改（git status 空，
头 7cd763b）。

## 组装（build.py 机械拼装，断言守卫）

基座 round6 thread5 整链（builtins batch1-6）原样拷贝
parts/samples/obj_parse/obj_encode；新增件：

| 件 | 来源 | 说明 |
|---|---|---|
| 21 dce | round6 thread3 part16（510 行） | 逐字，pub mod dce |
| 22 constprop | round6 thread3 part17（784 行） | 逐字，pub mod constprop_asm |
| 23 inline | round6 thread3 part18（1712 行） | 逐字，pub mod inline_asm（判定+expand 全） |
| 24 dataflow1 | round5 thread5 dataflow.rt（851 行） | 包 pub mod dataflow：mem2reg/coalesce |
| 25 dataflow2 | round6 thread4 dataflow2.rt（2326 行） | 包 pub mod dataflow2：cse/mirror/index/tmp_color/move_elide/compute_out_cov |

接线（源序照 emit_asm.ml）：

- glue `emit_asm_min` 头：DCE 模式 = SA_DCE 否则 **full**（whole，
  145496-145516，非法值 panic 同文）、SA_DCE_STATS stderr 行、
  inline plan = SA_NO_INLINE 未设或 "0" 时 prepare（145527-145530）、
  constprop = `constprop_asm::enabled()`（SA_NO_CONSTPROP≠"1"，
  shipping_opts）、compute_out_cov（146130）+ opts.out_cov 快照。
- builtins 后：dce note 行（146202-146206，dead>0 才发）；函数循环
  跳 dead_fids，const 循环跳 dead_consts（146391）。
- 每函数头管线（3568-3610 源序）：inline expand_function →
  mem2reg → cse_copy → mirror_copy → index_disp → coalesce →
  tmp_color → move_elide（门 move_elide_on && SA_REGALLOC=1，
  默认惰性）；ty_hints 入 opts；结果 (owned,lo,hi) 传
  emit_function（None=range view，Some=物化 0 基）。
- emit_function 内：prescan 后 constprop transform
  （4092-4100，ty_map/single/targets 取 prescan reg_info/
  jump_targets），removed_uses/removed_br_uses 递减
  （4116-4122）在 alloc_roots/pins 前；物化时换 insts/lo/hi。
- SA_PROFILE：[profile] emit_builtins/emit_functions/emit_rest
  计时行（145670/146093/146356/146735）+ [inline] profile_line；
  main 退出前 me_stats_dump（OCaml at_exit 对应）。

`src/app.rt` 132,585 行，rattle 编译 rc=0 约 2.8-5.5s
（--unproved，std .rti 复用），`bin/sa` 5,083,752B，首编 0 错误。
默认不可变 + let mut（沿用各件原样）。

## 差分（diff_check.py → logs/diff.log，fails=0）

口径：**干净 env，无 SA_* 覆盖**（inline 开、constprop 开、
DCE full、dataflow 开）。Oracle 复用 /tmp/sart-r4t6-ocaml，
lib/ 与 sart-wt `diff -rq` 空。样本：round6 十样本 + case1-3
（round6 thread3）+ 新写 inline_const/dataflow。

| 样本 | sart .s | OCaml .s | delta | 裁定 |
|---|---:|---:|---:|---|
| hello | 57,380 | 57,380 | **0** | 全等+运行 |
| fib | 58,265 | 58,265 | **0** | 全等+运行 |
| args8 | 58,786 | 58,786 | **0** | 全等+运行（默认比关 pass 大 427B，inline 展开） |
| alloc | 60,047 | 60,047 | **0** | 全等+运行 |
| inline_const | 58,511 | 58,511 | **0** | 全等+运行，dce note dead_funcs=1 dead_consts=1 |
| dataflow | 60,698 | 60,698 | **0** | 全等+运行（SA_MEM2REG=0 时 61,495，dataflow 实发 -797B） |
| case2 | 60,720 | 60,720 | **0** | 全等（默认比关 pass 小 1,356B，constprop 折叠） |
| case3 | 57,641 | 57,641 | **0** | 全等（递归/mutual/big） |
| b4_net_toml_b64 | 201,597 | 201,597 | **0** | 全等 |
| b5_unix_mlkem | 115,797 | 115,797 | **0** | 全等 |
| defined_suppress | 61,822 | 61,822 | **0** | 全等 |
| case1 | 61,420 | 61,557 | 137 | 纯 insert：尾部 extern extfn stub（dce note 本身对齐） |
| modify_allocst | 61,452 | 61,764 | 312 | 纯 insert：尾部 extern ocaml_modify_st stub |
| b6_netx_http2 | 617,706 | 930,381 | 312,675 | 纯 insert 两块：空档 163,241B + 尾部 149,434B |
| gate_v2 | 683,532 | 996,368 | 312,836 | 纯 insert 两块：空档 163,241B + 尾部 149,595B |

附带门禁：15 样本两侧 .s `as` rc=0；obj_encode .o sha 与
OCaml encode 一致（b4/b5 两侧同拒 fchs/1f，reject parity）；
负控 1 字节变异被检出。

pass 实发证据（oracle 默认 vs 关）：inline_const -183B、
case2 -1,356B、args8 +427B、dataflow mem2reg 关 +797B——
不是两边同为 no-op 的假全等。

次级门控差分（同 env 对 oracle）：SA_DCE=std/off/no、
SA_NO_INLINE=1、SA_NO_CONSTPROP=1、SA_MEM2REG=0、
SA_INLINE_DEPTH2=1、全关——全等或仅尾部 stub 纯 insert；
SA_DCE_STATS 行逐字一致；SA_PROFILE [inline] 行一致
（sites=5 expanded=2 d2=0 sig_kind_external=2 multi_inner_leaf=1）。

## 剩余 / 未证

1. builtins 空档 97616..105327 + 尾部 125549..145492 未在本链
   （其他线程已转、待组装轮合入）；合入后 case1/modify/b6/
   gate_v2 四样本 delta 应归 0。
2. move_elide 默认惰性（需 SA_MOVE_ELIDE=1+SA_REGALLOC=1，
   regalloc 后处理不在本链），接线已按源门，未差分；
   zero_elide 同理默认关，compute_out_cov 已接。
3. range-view 路径 emit_function 内 clone 全 m.insts（正确性
   优先，性能未测）；--unproved 无证明；样本自写+case 复用，
   非全语料（test_sci 语料差分归其他线）。

复现：`python3 build.py && python3 diff_check.py`
（oracle 复用 /tmp/sart-r4t6-ocaml）。
