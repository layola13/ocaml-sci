# RESULT-WASM-UNIT119 — 自选热点（expand 恒等快路 + rewrite 扫描融合 + callees 懒建）

Muse DM 68822 派 unit119 自选热点。
基线远端 9a12f72d（unit118 收官，examples186
705,535B 聚合 sha256 d9d811a37bc04a0f），普查
1942/1942，test_wasm 76/76，缺口 0。契约项
export/import 名缩短、memory64 仍等裁决，未动。
ococ 未动。

注：本机内存紧，绝对值仍约 unit116 时
1.85 倍且阶段数漂移（defscan/peep_decode
单轮跳动）；相对占比与交错 A/B 为准，
如实披露。

## 119a 定价（远端 7ef2aef4，DM 68841）

新增 tools/wasm_pricing119.py。si_build 墙
221.1ms：code 84.0（whole 29.9/analyses
18.3/peephole 16.6/owning_scan 13.3/expand
11.7/returns_owning 11.5/rewrite_copies
10.1/site_count 9.2）、classify 49.0、
verify 28.7（process 16.7，referee 语义核
不动）；963_check 墙 95.9 collect_file
39.4。自选 expand + rewrite_copies。

口径更正（119b 计数后）：fn_phases 的
expand = expand_inline + rewrite_copies，
pricing 双计；真 expand_inline 1.5ms、
rewrite_copies 10.4ms（si），expand 站点
0/10 fns、963 亦 0。PROFILE counts 新增
expand_fns/expand_sites/expand_callee_insts。

## 119b expand 恒等快路（远端 df7a832b，DM 68869）

无内联候选 call 站点时 expand_inline_calls
恒等返回，跳 concat_map 全表重建（单例
列表分配）。余量 1.3ms 为 emit_function 的
List.init 物化。试形撤回：Array.sub+to_list
替 6 处 List.init 物化，墙 +1.6% 无收益。

## 119c rewrite 扫描融合（同 df7a832b）

released/move 集并入 use_counts 一遍扫描
（原独立一遍）；pass 未变跳 List.rev；
候选 dst/src 的 intern id 只算一次
（wty/uses/released 共用）。交错 A/B 中位21
si_build 持平（噪声披露）。

## 119d returns_owning callees 懒建（远端 6c8fec4f，DM 68876）

callee 表原对全部 defined 预建；首轮每函数
必评（last<0），只有首评未证成才需要表，
改懒建，intern 移入 dirty 分支。交错 A/B
中位21 si_build -0.5%、963_build -2.0%
（噪声披露）。

试形撤回：insts 列表 lay 共享缓存（四处
物化合一）墙 si +1.4%/963 +2.4%，保留
/GC 压力抵消，撤回。

## 收官验证

examples186 发射 705,535B 聚合 sha256
d9d811a37bc04a0f 全程不变。探针 dump-ir
（string_index/963/hello）与报错文案+rc
基线 vs 新逐字同。test_wasm 76/76。
缺口 missing 0（1347/1347）。普查复跑
1942/1942。契约项 export/import 名缩短与
memory64 未动，等裁决。
