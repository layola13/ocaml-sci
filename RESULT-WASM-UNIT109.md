# RESULT-WASM-UNIT109 — 编译速度：剩余热点定价

Muse DM 67913 派 unit109（ack 67914）。基线远端
9a6ec374（unit108 收官），普查 1942/1942，
test_wasm 76/76，缺口 0。契约项 export/import
名缩短与 memory64 仍等裁决，未动。ococ 未动。

## 109a 定价（远端 83978e8e，DM 67922）

新增 tools/wasm_pricing109.py（SA_PROFILE 阶段
中位9，瘦身命令）。963_check 墙 65.6ms：
collect_file 29.1（read_split 16.8 最大单项、
read_io 2.9）、collect_macros 9.3、
check_forbidden 7.5、classify 6.4。si_check
墙 65.4：classify 32.4（classify_body 17.3/
assign_call 12.7/find_assign 4.2/assign_op
3.2；profile 下每行 gettimeofday 抬高
阶段数，墙钟为准）。si_build 墙 127.2：code 47.8
（analyses 15.3/whole 12.7/peephole 9.4）、
load 45.1、verify 12.1、site_count 8.1。
examples186 聚合（check）：read_io 474.6ms
（186 进程首触 sa_std，IO 非代码）、
classify_body 116.6、assign_call 63.3、
read_split 11.0、check_forbidden 9.9ms。

## 109b read_split（远端 9aecaca2，DM 67924）

尾递归状态传递替代 ref+闭包。阶段交错中位15
15.3→14.5ms；墙钟交错21 963_check
54.3→54.2、si_check 54.2→53.7，噪声内披露。
行记录/String.sub 分配是剩余地板。

## 试形撤回（披露）

parse_value 纯 ident 快速路（省 cast 扫描）：
交错21 963_check 53.7→55.0、si_check
53.0→53.0，无收益撤回。site_count 早退
评估：si site_needed=10/10 全需，阈值早退
无用；verify 在 referee 语义核，未动；
collect_macros/check_forbidden 已近地板
（108）。剩余编译热点为弥散 OCaml 地板
（classify_body/analyses/whole/peephole
各 9–17ms 量级，无单点大头）。

## 收官验证

examples186 发射总字节 703,075B，基线 vs 新
聚合 sha256 同（fb6ad0d8dc12579d，本轮
口径：186 文件发射字节顺序拼接），0 diff。
test_wasm 76/76，缺口审计 missing 0
（1347/1347）。普查复跑 1942/1942 全
pass。契约项 export/import 名缩短（约
3200B）与 memory64 仍等裁决，未动。
