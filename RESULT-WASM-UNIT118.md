# RESULT-WASM-UNIT118 — 自选热点（analyses 融合扫描 + rdtsc 并入）

Muse DM 68726 预派 unit118 自选热点。
基线远端 e307d273（unit117 收官，examples186
705,535B 聚合 sha256 d9d811a37bc04a0f），普查
1942/1942，test_wasm 76/76，缺口 0。契约项
export/import 名缩短、memory64 仍等裁决，未动。
ococ 未动。

注：本机内存紧，绝对值仍约 unit116 时
1.85 倍；相对占比与交错 A/B/阶段中位为准，
如实披露。

## 118a 定价（远端 9283032d，DM 68747）

新增 tools/wasm_pricing118.py（pricing117 +
PROFILE counts 解析）。si_build 墙 221.3ms：
code 86.0（whole 29.0 真发射/analyses 22.6/
peephole 17.3 其中 peep_decode 12.5/
owning_scan 13.1/expand 9.5/site_count 9.2/
rewrite_copies 8.0）、classify 48.8、verify
28.3（process 16.7）、returns_owning 11.4；
owning_calls=30，peephole 15 体/31 轮/
73.8KB。963_check 墙 94.0：collect_file
38.7（collect_read 17.5/collect_macros 15.4/
check_forbidden 13.4/read_split 13.2）。
自选：si_build owning/escaped 分析重复计算
+ peep_decode。

## 118b collect+uses+defined+has_* 融合（远端 fae36731，DM 68759）

emit_function 三遍 insts 扫描（collect_reg_ids、
use_counts、defined/has_* unit 94d 扫描）各自
重哈希每个寄存器名。collect_uses_defined
一遍完成，每寄存器位置 id_of 一次；collect
顺序与 uses/defined 语义逐字同，
has_inline_release 改收集 release ids 后判定
（依赖 owning/fresh/reg_prim），dvi 门改用
has_indirect 替代 List.exists 扫描。数组按
扫描时 intern_size 分配，消费者均有界检查
（arr_mem/uses_of），后 intern 的 dvi extra
不在 insts 中。交错阶段中位15 si_build
analyses 22.7→18.7ms、code 86.9→83.1ms；
墙 A/B 中位31 si_build 212.5→208.5ms
（-1.9%），963_build +1.2% 噪声（函数小）。
examples186 哈希不变。

## 试形披露：118c peep_decode 类别表（撤回）

peep_decode 改操作数类别表（256 项，穷举
对照原 match 生成）+ 状态传递尾递归（去
每指令 operand ref/闭包读者/ref 计数）：
阶段中位15 decode 11.9→15.2ms 变慢，墙
+1.2%，撤回。尾递归多参数 + (operand, j')
元组每指令分配抵消 ref 收益；与 unit112
de-ref 无收益一致，解码瓶颈不在 ref。

## 试形披露：118d owning_fresh_of src 线程化（撤回）

classify deps 与 alias/taint match 各哈希
一次 src 名，改 def2 算 cur_src 共用：
owning_scan 中位15 13.4→13.5ms 持平，墙
+0.8% 噪声，撤回。哈希便宜/alias 占比低，
非瓶颈。

## 118e rdtsc 扫描并入 reachability（远端 eb6541b2，DM 68787）

build_layout 为检测 Rdtsc 二次全扫 defined
insts；compute_reachable 扫描集正是 reachable
defined 集（defined = defined_all ∩ reachable，
每函数扫一次），uses_rdtsc 并入该扫描返回。
阶段中位15 layout 5.0→4.7ms；墙 A/B 中位31
220.6→218.0ms（-1.2%，噪声边缘）。
examples186 哈希不变（exit_rdtsc 覆盖合成
import 路径）。

## 收官验证

examples186 发射 705,535B 聚合 sha256
d9d811a37bc04a0f 全程不变。test_wasm 76/76。
缺口 missing 0（1347/1347）。普查复跑
1942/1942。契约项 export/import 名缩短与
memory64 未动，等裁决。
