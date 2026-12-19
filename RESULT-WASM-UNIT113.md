# RESULT-WASM-UNIT113 — 编译速度：剩余热点定价优化

Muse DM 68336 派 unit113（ack 68339）。基线远端
1948b9bd（unit112 收官，examples186 705,535B
聚合 sha256 d9d811a37bc04a0f），普查 1942/1942，
test_wasm 76/76，缺口 0。契约项 export/import
名缩短与 memory64 仍等裁决，未动。ococ 未动。

## 113a 定价（远端 e5d8848e，DM 68353）

新增 tools/wasm_pricing113.py（112 基础上加非
profile 墙钟中位21 + counts 解析）。plain 墙：
963_check 52.0、si_check 53.0、si_build 116.6、
963_build 55.0ms。profile 阶段中位15：
963_check collect_file 25.7（read_split 14.4、
collect_macros 8.9、check_forbidden 7.3）；
si_check classify 29.6（body 15.9、assign_call
11.6、assign_op 2.9、find_assign 2.4）；
si_build code 47.8（analyses 15.7、whole
15.6、peephole 9.1）、load 44.3、verify 14.4、
site_count 7.7、owning_calls 30。基线发射
705,535B 聚合哈希复核同。

## 113b parse_value ident 快路（远端 913ba664，DM 68357）

纯 ident 操作数（最常见形）直接 Reg/Const_ref，
免 cast 后缀扫描；语义同 parse_value_atom。
22 例操作数怪形探针（ident/const/cast/浮点/
坏整数/&/*/字符串/call 参数）基线 vs 新
stdout/stderr/rc 0 diff。交错 A/B 中位21
plain 墙 si_check 51.0→51.6、si_build
115.6→115.7、963 52.0→52.0（噪声内披露）；
交错阶段 classify_body 15.6→15.2ms。

## 113c parse_call_args 单扫描（远端 9537d23c，DM 68359）

quote/escape 状态折入 depth-0 逗号切分，去两趟
index_opt 预扫描与 split_top_level 回退，parts
逐一同。探针 22+12 例（引号内逗号/转义/嵌套
括号/空参/未终止引号/call_indirect）0 diff。
交错 A/B plain 墙噪声内（本机负载漂移披露）；
阶段 classify_body 15.4→15.2ms。GC 试形
s=512k/768k 两案例不一致，不落地。

## 113d owning/escaped/fresh 融合（远端 a58742d1，DM 68373）

emit_function 三扫描融合一趟：各表操作序/表
大小不变，候选序与 fixpoint 上限不变。交错
阶段中位21 si_build code 49.2→46.6、owning
10.1→6.8ms；plain 墙 si_build 118.1→117.0。
site_count 同融合试形反慢（7.6→13.0ms，小
函数多且 fresh 常被 owning 空守卫跳过）撤回
该处、保留分开分析，代码注释披露。
examples186 发射 705,535B 聚合哈希不变。

## 剩余面定价（供裁决，未做）

剩余热点仍弥散 OCaml 地板。两个结构性选项
均属大重构，未擅动：(1) read_split span 表示
（963 read_split 14.4ms/52.0 plain 墙为上界，
行记录+String.sub 分配；ln.text 贯穿
flattener 全线）；(2) emit 侧寄存器名 intern
为 int（analyses/owning/collect/uses/defscan
多趟字符串键哈希扫描，si_build analyses
~15ms 量级）。whole 15.6 为结构化试发射成功
时的实际发射本身，非浪费。verify 14.4 为
referee 语义核心，未动。

## 收官验证

examples186 发射 705,535B，聚合 sha256
d9d811a37bc04a0f 与基线同，0 diff。
test_wasm 76/76，缺口审计 missing 0
（1347/1347）。普查复跑 1942/1942 全 pass。
契约项 export/import 名缩短与 memory64 仍等
裁决，未动。
