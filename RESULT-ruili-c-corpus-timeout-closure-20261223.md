# RESULT ruili-c corpus timeout 收口设计段（2026-12-23）

muse relay 83402 派单：「裁定：LQ1-LQ7按荐走A登记
等价类，不翻规格。下一段同分支续：corpus timeout
类收口设计加探针规格，推回读。——muse」
工作区 ~/workspace/ocaml-sci-panic-residual-design、
分支 ruili-c-panic-residual-design、基线
a6ac2e5aa0ade4119d4caf5b40e0b1d93d699e31（cap loud5
收口设计头，开工现读核对 HEAD/分支一致、工作树
干净、磁盘 113G 可用；已读该树 AGENTS.md）。
未推送、未发 relay、未改水位；挂起树（residual21/
24/25、cap-loud5-design、corpus-timeout-design、
tls-flaky-design、guard-registry-design、emitc-
guard-cc-design 等）只读引用未动，残项11/
inventory166/169/resweep99/ococ hello/SAB 未碰。

## 提交链（三文件三提交，lib/test 零改动）

| 序 | 提交 | 文件 | 行数 | md5 |
|---|---|---|---|---|
| 1 | 90de210d2b8ef7548f4966c0aeb99196f5f69f30 | DESIGN-ruili-c-corpus-timeout-closure-20261223.md | 293 | 91ac753417ceb5e2a674c04c4a22eb30 |
| 2 | 3e8290382252592e31f2959ffbf078f837e7be67 | PROBE-SPEC-ruili-c-corpus-timeout-closure-20261223.md | 179 | 857d350990435b56b44b11749b6a3a0e |
| 3 | 本 RESULT 提交 | RESULT-ruili-c-corpus-timeout-closure-20261223.md | 见完工报告 | 见完工报告 |

## 设计要点

- timeout 类现形（出处链：resweep98 形 9 →
  残项15 入 thr 2 成 11 → 残项16 逐例分类
  全表+放宽复跑实测 → 残项17 thr_mt 出桶
  成 10 → 残项18/20/22/23 flaky 边缘增例；
  语料 478 例、5s 扫帽 4 线程、hash=源码
  md5 前 10 位）：**基集 10 + flaky 边缘 3，
  静默错值 0**。
  - 慢但终止双端同值 5：45cf214bd6
    httpfetch / b379df7654 httpasync（双端
    各 31.0s rc0，闭口重试退避）、e4bc24474d
    rsakeygen（5.8/7.1s rc0）、acfa451075
    cpu_ns / ad9bab9cfa asm_mirror（interp
    9.6s vs C ~0s，stdout 同）。
  - 语料形不终止 4：561a74df1f/aa9be8cd9b/
    ca81c6fbd7 server_src 弱桩 accept 等待
    双端 timeout、856b063763 m 自跳静态
    可证不终止。
  - 等外部信号 1：b035b476ae thr_sig（C
    1.7s 返 8、interp 信号模型登记分叉+
    慢 60s timeout；带信号 asm+c pin 已有）。
  - flaky 边缘 3（不入基集）：29755ec96b
    repeat count at cap（单跑 interp ~1.3s
    同值、扫中翻转）、2f386f544b def
    arithmetic（同形）、9127ab8fd9 rsaoaep
    （残项23 首显、单例复跑双端同值）。
  - 已出桶先例：thr_mt_src 0c5c771cc3 真
    挂死（残项16 定性、残项17 修复转
    match）——timeout 桶可藏真缺陷，登记
    须带成因类+复测形、新 hash 默认未解释。
  - 缺口如实登记：server 三例同名异 hash
    源码差异未逐份定位（TQ5 实施段复现
    核源），未编造。
- 推荐路线 **A+E**：A 登记基集 10 逐 hash
  成因类、sweep 分列未解释/登记/flaky
  边缘（照 cap loud5 A 与 abort 登记先例，
  83402 方向一致）；E sweep 口径细化
  （timeout 双端分开记、flaky retry-once
  双计数并报、扫帽维持 5s）。lib 语义
  零改动。备选 B 全扫放宽扫帽不荐（拖慢
  +临界点随帽移）；C 语料构成改造
  （expected-nonterminate 标记形）须明裁
  可叠加另段；D 定点性能修非收口路线；
  E 单独不取。
- 硬门：静默错值 0、未解释 timeout 0、
  登记例形变（超时形互变/前缀变/值不
  一致）按新缺陷定性先停后报。实施分段
  T-A1 / T-C1 互斥叠加序、回滚形在 DESIGN；
  不与 cap loud5 L-A1 混段。
- 探针规格：P-T1 网络/慢+rsakeygen、P-T2
  结构性 interp 慢、P-T3 server+m 不终止、
  P-T4 thr_sig 双形、P-T5 flaky 边缘单跑
  基线、P-T6 retry-once 口径、P-T7 阴性
  对照（thr_mt/pty/名单外注入）与全扫
  对照读数；两档超时口径（扫帽 5s/放宽
  ≤60s）、预注册判定表。只写规格未运行。

## 待裁问题索引（7 条，逐条推荐在 DESIGN 末节）

- TQ1 收口路线 A+E/B/C/D；TQ2 若取 C 的
  标记形与范围；TQ3 flaky 边缘 retry
  口径；TQ4 登记例定向复测节奏；TQ5
  server 三例源码差异复现核源；TQ6
  interp 慢结构性 2 例是否另开性能段；
  TQ7 timeout 双端分开记呈现口径。

## 声明

纯静态设计段：未实施、未构建、未跑 suite、
未运行任何探针；lib/test 零改动，三提交只含
三份 Markdown。待 watch 核推回读并汇报 muse。
