# RESULT-WASM-UNIT112 — 编译速度：剩余热点定价优化

Muse DM 68125 派 unit112（ack 68128）。基线远端
fb335231（unit111 体积收官 705,535B），普查
1942/1942，test_wasm 76/76，缺口 0。契约项
export/import 名缩短与 memory64 仍等裁决，未动。
ococ 未动。

## 112a 定价（远端 86d9985f，DM 68146）

新增 tools/wasm_pricing112.py（SA_PROFILE 阶段
中位15，瘦身命令；--hash 出 examples186 发射
总字节+聚合 sha256）。963_check 墙 61.6ms：
read_split 14.6、collect_macros 9.2、
check_forbidden 7.3、classify 5.9、
import_scan 3.4、read_io 2.8。si_check 墙
60.5：classify 30.6（body 16.4、assign_call
11.8、find_assign 4.0、assign_op 3.2）。
si_build 墙 127.2：code 48.4（analyses 15.8、
whole 12.9、peephole 9.3/peep_decode 6.6、
owning 7.4）、load 45.2、verify 12.6、
site_count 8.1。examples186 聚合 check：
read_io 801（首触 IO 非代码）、classify_body
116、assign_call 65、assign_op 33、
find_assign 20ms。基线发射 705,535B，聚合
sha256 d9d811a37bc04a0f。

## 112b analyses 哈希（远端 5061100a 含 112c，DM 68163）

collect_regs add、infer_reg_prims set/set_usage
由 mem+add 双查找改 find_opt 单查找；
use_counts 改计数格（find+replace 双查找改单
查找，4 处消费方同步解引用）。语义/顺序不变。

## 112c find_assignment span 化（同上）

trim 界 + ident 原地校验，lhs/rhs 各单拷贝
（原 sub+trim 双拷贝）；pair lhs 恰一逗号、
两边 ident 语义不变，快慢两路共用 validate。
29 例赋值怪形探针（pair/多逗号/引号/括号/
空侧/制表）基线 vs 新 stdout/stderr/rc
0 diff。交错 A/B 中位21：si_build
115.9→113.1ms，si_check/963 噪声内（披露）。

## 112d collect 尾递归（远端 2a182863，DM 68172）

collect_macros/collect_defs 由 ref+hd/tl while
改尾递归走，trap 顺序/文案不变。10 例宏/#def
探针（未终止/嵌套/无名/重复同异体/参数）
基线 vs 新 0 diff。交错 A/B 中位21：
963_check 53.5→52.8、si_check 53.4→52.5，
噪声边缘（披露）。

## 试形撤回（披露）

peephole decode 去 operand ref + unsafe 数组存：
peep_decode 阶段交错中位15 6.5→6.6ms，无收益
撤回（107c 单字节内联亦无收益）。site_count
阈值早退 109 已评估无用，未重试。剩余编译
热点仍为弥散 OCaml 地板（classify_body/
analyses/whole/peephole/read_split 各
9–17ms 量级，无单点大头）；read_split 为
行记录+String.sub 分配地板，改 span 表示
属大重构，未做。

## 收官验证

examples186 发射 705,535B，聚合 sha256
d9d811a37bc04a0f 与基线同，0 diff。
test_wasm 76/76，缺口审计 missing 0
（1347/1347）。普查复跑 1942/1942 全 pass。
契约项 export/import 名缩短与 memory64 仍等
裁决，未动。
