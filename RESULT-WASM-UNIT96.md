# RESULT-WASM-UNIT96 — emit code 热点编译速度

Muse DM 66561 派 unit96
（ack 66566）。
基线远端 8904bdf6
（unit95 收官），
宿主缺口 0（1347/1347），
普查 1942/1942，
test_wasm 76/76。
契约项 export/import
名缩短与 memory64
仍等裁决，未动。
全程发射字节哈希对拍
不变（examples 180
与 unit95 基线全同）。

## 96a 定价（远端 52e0197b，DM 66583）

新增 profile 计数器
（owning 总耗时/调用数、
site_count 阈值达成
位置、whole 失败数）。
423 输入聚合（ms）：
code 471 = peephole
154（decode 102）+
analyses 121（owning/
escaped/fresh 53、
collect 19、prims 18、
defscan 13）+ whole
试发射 86（失败仅
34 次、emit 重发 ~0，
即 whole 即真实发射）+
expand 33 + uses 16；
code 外 site_count 88、
returns_owning 33、
layout 17。
owning_regs_of 全局
2619 次共 67ms
（三处重复：
returns_owning /
site_count /
emit_function）；
site_count 阈值
（alloc>=2 / release>=2
/ fresh>=1）样本内
从未提前全达成
（needed=fns=861），
早退无收益。
string_index code 69
= analyses 27 +
whole 20 + peephole
11，另 site_count 20。

## 96b site_count 瘦身（远端 352877d4，DM 66588）

单扫描计 alloc/
release；无 Release
函数跳过 owning/
escaped/fresh 分析与
raw reg_prim 推断；
owning 空跳 fresh。
聚合 site_count
88→62ms，owning
调用 2619→2503。

## 96c owning 内核（远端 717c8cb5，DM 66594）

owning_regs_of 融合
扫描：建表同时分类，
去每 reg body 列表与
二次遍历。键集/插入
序/表大小不变，候选
序与 16 pass cap
语义不变。
聚合 owning 总耗时
57→35ms、analyses
126→115、
returns_owning
33→26。

## 96d peephole decode（远端 a5ed272b，DM 66598）

单字节 LEB 快路径、
忽略操作数 skip_leb
免累加器、解码数组
按 body 预尺寸。
聚合 peep_decode
101→79ms、peephole
155→130、code
463→435。

## 96e prims 单 pass（远端 7f5a0414，DM 66602）

infer_reg_prims 单
pass：first-set-wins
且所有 dst 模式
无条件 set，第二
pass 必全 no-op
（证明见代码注释）。
聚合 prims 18→11ms、
analyses 120→108。

## 96f LEB 快路径（远端 9db9bdb8，DM 66604）

uleb/uleb_int/sleb
小值快路径。
聚合 code 434→424ms
（whole 发射本身
噪声内持平，披露）。

## 收官

聚合（423 输入）：
code 471→424ms、
site_count 88→49、
analyses 121→107、
peephole 154→128、
owning 总耗时
67→36ms。
bench：examples
build 总和 3894ms、
emit 总和 424ms，
string_index build
162ms（check 85 /
emit 77）。
普查复跑 1942/1942
全 pass；test_wasm
76/76；缺口审计
missing 0
（1347/1347）。
剩余热点：peephole
decode 80 / mid 28、
whole 发射 79、
owning/escaped/fresh
43、collect 19、
load 582（classify
等，unit95 后仍为
最大项）、startup
地板 ~14.5ms/进程。
契约项仍等裁决。
