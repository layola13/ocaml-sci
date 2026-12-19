# RESULT-WASM-UNIT94 — 发射热点 analyses/expand/peephole

Muse 预派单 DM 66337
（ack 66346）。
基线远端 fc6dbbcf
（unit93 收官），
宿主缺口 0（1347/1347），
普查 1942/1942，
test_wasm 76/76。
契约项 export/import
名缩短与 memory64
仍等裁决，未动。
全程发射字节哈希对拍
不变（examples 180
与 93c 基线全同）。

## 94a 定价（远端 4829a96b，DM 66392）

子阶段 profile 拆分
（env 门控，string_index，
code ~85ms）：

- expand 19.8 =
  expand_inline 0.7 +
  rewrite_copies 19.1
  （真热点）。
- analyses 23.3 =
  owning/escaped/fresh
  10.1 + collect_regs 5.5
  + infer_prims 3.9 +
  defscan 3.6 + seg 0.2。
- peephole 18.0 =
  decode 13.5 + mid 3.5
  + emit 1.3（11 bodies /
  71332B / 23 once）。
- whole 17.6（试发射即
  正式发射，emit 0.0）；
  uses 5.9。
- 963 对照 code 仅
  2.0ms（load 主导）。
- 顺带修 PROFILE counts
  无门控打印（93d 计数器
  遗留，if 只护首个
  Printf）。

## 94b rewrite_copies（远端 321b6166，DM 66405/66406）

reg_prim 与 owning/escaped
改 lazy（仅 copy 候选真正
需要时计算；string_index
候选基本不触发）：
rewrite_copies 19.1→4.7ms
（后续轮次归因噪声下
~9ms），code 85→~74ms。

## 94c peephole（远端 c03d7be6，DM 66426）

peephole_once 重写：
平行数组解码（去每 inst
tuple/list）、死码原地
压缩、verbatim 段合并、
无变化物理恒等返回
（body 循环改 == 判定）：
peephole 18.0→~8.5ms
（decode 13.5→6.1、
mid 3.5→1.3、emit
1.3→1.1），code
~70-74ms。匹配顺序与
原 pattern match 逐项
对齐（const_fold 先于
identity/drop/eqz 规则）。

## 94d analyses（远端 4b49a5e2，DM 66449）

四项，均保持原 pass
顺序/上限/早退语义：

1. owning defs 一次
   预分类（static_ok +
   dep regs），pass 只查
   成员；候选序 = defs
   迭代序，pass 内新增
   可见，16 上限结果同。
2. escaped alias 前沿
   淘汰（双侧已逃逸即
   出列），pass 序/上限/
   早退不变。
3. defscan 六扫描融合
   一遍（defined_regs +
   has_alloc / inline_
   release / cmpxchg_ok /
   indirect / branch）。
4. infer_reg_prims 的
   call_indirect usage
   类型静态预计算一遍
   （原每 indirect 每 pass
   全扫描 insts）；首个
   setter inst 胜、Call 内
   最后匹配参数位胜，
   与原语义一致；已定型
   reg 跳过。

string_index code
85（93c）→~68ms。
子阶段归因 GC 噪声大，
以 code 总量为准。

## 收官

普查复跑 1942/1942 全
pass；test_wasm 76/76；
缺口审计 missing 0
（1347/1347）。剩余
热点：whole 试发射
~14、owning/collect
字符串哈希扫描、uses、
site_count ~19、load
flatten ~56、verify ~36
（后三者非本单元范围）。
契约项仍等裁决。
