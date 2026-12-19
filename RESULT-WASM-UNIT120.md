# RESULT-WASM-UNIT120 — 自选热点（peephole decode 分配结构 + site_count owning 缓存）

Muse DM 68913 派 unit120 自选热点（ack 68915）。
基线远端 0dc6e85e（unit119 收官，examples186
705,535B 聚合 sha256 d9d811a37bc04a0f），普查
1942/1942，test_wasm 76/76，缺口 0。契约项
export/import 名缩短、memory64 仍等裁决，未动。
ococ 未动。

注：本机内存紧，绝对值仍约 unit116 时
1.85 倍；相对占比与交错 A/B 为准，如实披露。

## 120a 定价（远端 f90a71c0，DM 68942）

新增 tools/wasm_pricing120.py。si_build 墙
218.9ms：code 80.8（whole 28.4/peephole 22.6
其中 peep_decode 17.7、analyses 16.2、
owning_scan 12.2）、classify 49.1
（assign_call 21.7）、verify 28.5（process
17.0 referee 核）、returns_owning 9.8、
site_count 约 9.5；peephole 15 体/31 轮/
73.8KB。自选 peephole decode 分配结构
（de-ref/类别表微变体 unit112/118 已证
无收益，不重试）。

## 120b peephole decode（远端 e5d476dd，DM 68964）

operands int64 装箱数组改 int 数组：索引与
i32 常数恒合；超 (-2^62, 2^62) 的 i64 常数
存 min_int 哨兵 + 旁表（按指令下标，死代码
压缩时重映射，新键 ≤ 旧下标 < 后续下标无
冲突），const_fold 查旁表取精确值；哨兵
永不等于 0/1/-1/局部索引，其余 operand
判定不变。decode 四数组（ops/operands/
starts/stops）scratch 跨轮复用（peephole
不重入），免每轮 alloc/zero。

peep_decode 17.7→2.7ms、peephole 22.6→8.2ms
（profile 中位15）。交错 A/B 中位21 si_build
216.7→201.0ms（-7.2%）、963_build -0.3%
噪声。大常数探针（i64 极值 add/mul/eq
折叠）基线 vs 新发射逐字节同；临时插桩
确认 si 8 轮命中旁表路径（1–3 个大常数），
插桩已撤。

## 120c site_count owning 缓存（远端 a54d2335，DM 68991）

owning 只经 callees（Call func / Call_indirect
carried_sig）依赖 returns_owning，故
compute_returns_owning 末次评估的 owning
数组在无 callee 于其后被证成时与终态新鲜
扫描相等；site_count 复用（拷贝后清
escaped，intern 长度守卫），失效条目在
compute 末尾按 proven_tick 过滤。

owning_calls si 30→20（site_count 10 命中）、
site_count 9.4→7.4ms；returns_owning 阶段
含 callees 构建 9.8→12.5ms，披露。交错
A/B 中位21 vs 120b si_build -1.7%/-5.0%
两轮、反序 +2.8% 方向一致；963_build
-1.5%。累计 vs 基线 si_build A/B -11.5%
（单轮，噪声披露）。

## 收官验证

examples186 发射 705,535B 聚合 sha256
d9d811a37bc04a0f 全程不变。test_wasm
76/76。缺口 missing 0（1347/1347）。
普查复跑 1942/1942（rc=0；首跑 280s
超时截断 1350 全 pass，延长预算重跑全量）。
契约项 export/import 名缩短与 memory64
未动，等裁决。
