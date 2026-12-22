# PROBE-SPEC ruili-c corpus timeout 收口探针规格（2026-12-23）

配套 DESIGN-ruili-c-corpus-timeout-closure-
20261223.md（muse relay 83402，基线
a6ac2e5aa0ade4119d4caf5b40e0b1d93d699e31）。
**只写规格，不运行**：本段未构建、未跑 suite、
未运行任何探针。规格供 muse 裁 TQ1-TQ7 后
实施/复测段执行；命令形为规格示意，路径以
执行段 worktree 为准，中间产物只落该树 .tmp/
不提交。

## 0. 通用约定（预注册）

- 双端：interp（sa run 形）对 emit_c（build-c +
  cc -std=c99 -O1 -lm，语料复扫口径）；每形
  双端**分开计时、分开记类**（interp 超时 /
  C 超时 / 双端超时），记 rc/stdout/stderr/
  墙钟四项。语料程序按 sweep 抽取口径取源
  （test_sci.ml 内嵌程序 + examples/，hash=
  源码 md5 前 10 位，先核 hash 与 DESIGN
  逐例表一致再跑，不一致停段上报）。
- 超时口径两档：**扫帽档 5s**（与语料复扫
  同口径，判「扫中形」）；**放宽档**逐探针
  定（判「终止性与双端值」），单例上限
  ≤60s、单次命令 ≤10 分钟，分片跑。放宽档
  只用于登记例定向复测，不改全扫扫帽
  （DESIGN 路线 B 不荐）。
- 对照基线：残项16 放宽复跑实测值（DESIGN
  逐例表双端形列）为预期基线；墙钟预期为
  量级判定（同机负载漂移内），rc/stdout
  为逐字判定。任一形出现静默错值（双端
  rc0 但 stdout 不一致、单端 rc0 另一端
  错值终止）即硬门失败、停段上报。
- 形变报警（预注册）：登记例双端超时形
  互变（单端↔双端）、stdout 前缀变化、
  放宽档双端值不一致——按新缺陷定性
  （thr_mt 先例），不以登记形解释，先停
  后报。
- 负载记录：每轮探针记并发形（单跑串行 /
  扫中 4 线程）与机器负载注记；flaky 判定
  只在同口径对照下成立，不跨口径比墙钟。

## 1. 慢但终止组（P-T1..T2，基集 5 例）

### P-T1 网络/慢 http 两例 + rsakeygen

对象：45cf214bd6 httpfetch_src、b379df7654
httpasync_src、e4bc24474d rsakeygen_src。
形：双端单跑串行，放宽档帽 60s（http）/
30s（rsakeygen），各 1 跑；另扫帽档 5s
各 1 跑核扫中形。

| 例 | 扫帽档预期 | 放宽档预期（基线） |
|---|---|---|
| httpfetch / httpasync | 双端 timeout | 双端 rc0、stdout 逐字同，墙钟量级 ~31s（闭口 127.0.0.1:9 重试退避） |
| rsakeygen | 双端 timeout（临界，单端先出亦登记不报警） | 双端 rc0、stdout 逐字同，interp ~5.8s / C ~7.1s 量级 |

判定：放宽档双端 rc0 且 stdout 同 = 登记形
成立；任一端放宽档仍 timeout 或值不一致
= 形变报警。http 两例依赖闭口端口形，
执行段须先核 127.0.0.1:9 无监听（环境
前提登记，端口被占则本探针读数作废重跑，
不记形变）。

### P-T2 结构性 interp 慢两例

对象：acfa451075 cpu_ns_src、ad9bab9cfa
asm_mirror_src。形：双端单跑串行，放宽档
帽 30s，各 1 跑；扫帽档 5s 核形。

预期：扫帽档 interp timeout / C rc0（单端
超时形）；放宽档 interp ~9.6s rc0 / C
~0.04s、0.01s rc0，stdout 逐字同。判定同
P-T1；interp 墙钟显著缩短（如 <5s）为
性能改善登记、非报警，但须注记（基线
更新待 muse 入账，不自改登记值）。

## 2. 不终止组（P-T3..T4，基集 5 例）

### P-T3 server stub 三例 + m 自跳

对象：561a74df1f / aa9be8cd9b / ca81c6fbd7
server_src、856b063763 m。形：双端单跑，
帽 10s（server）/ 5s（m），各 1 跑，记
超时前 stdout/stderr 前缀。

预期：双端 timeout；server 三例弱桩诊断
输出前缀与残项16 登记形一致（执行段先
按抽取口径复现三份源码、核 hash 与差异，
TQ5；前缀原文以复现首跑登记为准，后续
轮次逐字比对）；m 无输出（或登记形前缀）
双端同。判定：任一端在帽内 rc0 终止 =
形变（弱桩变真实现或自跳被优化掉），
停段上报定性，不自动改登记；双端前缀
不一致 = 形变报警。

### P-T4 thr_sig 等信号例

对象：b035b476ae thr_sig_src。两形：
(a) 无信号形（sweep 同形）：双端帽 10s，
预期 C ~1.7s rc8 形终止（stdout 含就绪
字节 R 登记形）、interp timeout（信号
模型登记分叉 + 轮询慢，60s 仍 timeout
为残项16 基线，本探针不重跑 60s，10s
帽内 timeout 即登记形成立）；
(b) 带信号形：harness 在就绪字节后外杀
SIGUSR1，预期双端（asm+c 已有 suite pin
`thr signal drain asm+c` 为对照）终止且
值同登记形；interp 面带信号形预期以
执行段首跑登记为准（interp 不建模异步
信号为登记分叉，带信号仍 timeout 不记
形变、只登记）。
判定：(a) C 侧帽内不终止或 rc 形变 =
报警；interp 侧 (a) 帽内终止 = 分叉
消解登记（非报警，报 muse 入账）。

## 3. flaky 边缘组（P-T5..T6，边缘 3 例）

### P-T5 边缘三例单跑基线

对象：29755ec96b repeat count at cap、
2f386f544b def arithmetic、9127ab8fd9
rsaoaep_src。形：双端单跑串行，帽 30s，
各 3 跑，记墙钟分布。

预期（基线）：29755ec96b interp ~1.3s /
C ~0.5-0.7s（resweep33/34 登记）；其余
两例无单跑墙钟登记，首跑三跑建基线
（双端 rc0、stdout 逐字同为硬预期，
墙钟只登记）。判定：任一跑双端值不
一致 = 硬门失败；单跑即超 5s 扫帽 =
临界点移位登记，报 muse 议是否入基集
（不自入）。

### P-T6 retry-once 口径验证（E 路线）

形：语料全扫（478 例，5s 帽 4 线程）中
timeout 例自动 retry-once（同口径单例
重跑，帽 5s），retry 结果单列登记：
首扫 timeout / retry match / retry 仍
timeout 三计数。预期：基集 10 retry 仍
timeout（登记列）；边缘例 retry 多为
match（flaky 列）；未解释列 0。判定：
retry 后未解释 timeout 非 0 = 停段
逐例定性；retry 吞读数（只报 retry 后
计数、不报首扫计数）为口径违规，RESULT
须双计数并报。

## 4. 阴性对照与守门（P-T7）

- thr_mt_src 0c5c771cc3：扫帽档双端预期
  match（残项17 出桶形），作「真挂死已
  修」阴性对照；若回 timeout = 回归报警，
  最高优先级停段。
- pty_src 6178197065：预期 match 或
  mismatch flaky 形，不入 timeout 桶；
  若入 timeout 桶按未解释新例定性。
- 名单外注入对照（规格形，执行段可选）：
  人为构造双端挂死小程序入扫，预期记
  未解释 timeout 且不被 known-timeout
  名单归一吞掉；构造程序只落 .tmp、
  不入语料、不提交。
- 全扫对照读数：478 例，mismatch 9 逐名
  与残项20/22/23 同集（abort 1 + cap
  loud5 + DIR held 3，cap A 路线实施后
  分列口径随其 RESULT），timeout 分列
  未解释 0 / 登记 10 / flaky 边缘单列，
  静默错值 0，cc_fail/buildc_fail 0。

## 5. 判定标准汇总（预注册，不事后改）

| 结果 | 判定 |
|---|---|
| P-T1/T2 放宽档双端 rc0 stdout 同 | 登记形成立，收口 A 可实施 |
| P-T3 双端 timeout 前缀同 / P-T4(a) 登记形 | 登记形成立（C 路线标记形亦以此为据） |
| P-T5 双端同值、单跑 <5s | flaky 边缘定性成立，retry 口径（TQ3）适用 |
| 任一静默错值 / 未解释 timeout 非 0 / thr_mt 回桶 | 硬门失败，停段上报，不实施收口 |
| 登记例形变（超时形互变/前缀变/值不一致） | 按新缺陷定性，先停后报 |
| 墙钟量级漂移、rc/stdout 不变 | 登记注记，不报警、不改基线（待 muse 入账） |
