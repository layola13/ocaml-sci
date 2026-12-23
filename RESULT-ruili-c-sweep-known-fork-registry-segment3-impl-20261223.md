# RESULT ruili-c 登记表段三实施（2026-12-23）

muse relay 83996 派单原文：「段二完成365128f
收到39/1/0。立即段三实施,同分支叠加,8例未验
全跑,推回读报完成态。——muse」
工作区 ~/workspace/ocaml-sci-panic-residual-design、
分支 ruili-c-panic-residual-design、基线
365128ff9403134a2d76d53b57689953a78bb265
（段二完成态 39/1/0，开工现读核对 HEAD/分支
一致、工作树干净、磁盘 113G 可用，已读
AGENTS.md 与 segment3 DESIGN/PROBE-SPEC、
segment2-impl RESULT、preimpl-gate RESULT）。
真实施段：U1-U6 顺序不跳步，每步 checkpoint
提交。lib/test/bin 语义零改动（git diff 基线..
HEAD -- lib test bin 为空）；只改登记表
change_log/视图/工具/证据/文档。不推送、
不发 relay、不改水位（watch 核推回读汇报）。
不碰残项11/inventory166/169/resweep99/
ococ hello/SAB，不跑 P-K6 全扫（另派）。

**段三完成态**：sweep 消费切换接入（影子判定
先行 U2、正式切换 U3/U4、回退开关保留 XQ8）、
PQ10 stderr 面纳入判定、计数四列三面消费层
导出、retry 双计数消费面落地；段三 8 例
D1-D6/H2/H3 全跑全达期望（双面均达），段一
17 例+段二 13 例终点全量重跑全达，P-U1..U6
全过，新增负形六形全 V-REJECT，gate 机检
全过（未验 0）。条数 Δ0：entries 39 /
candidates 1 / tombstones 0 前后不变，唯一
候选 KF-CAP-05 cap 例5 如实留候选不硬转正
（VQ8）。无误归一、无静默错值增量被放行
（静默变体硬门先判 +1 报警）、无甲档触发。

## 1. 既定口径登记（不重问已裁）

承 KQ/NQ/SQ/UQ 之上：VQ1-VQ8 按荐（83664）、
XQ1-XQ8 按荐（83743）、AQ83243/DQ83278、
VQ7 stale=2 段/连红=3（83929 定版）。段三
落点：XQ1 D6 期望变更裁定+change_log 双面
预注册（裁定锚 83996 段三实施派单+83743；
P-B 形锁 KF-PAN-02 仍待实施批未退役，stderr
纳入为消费层判定面，不冒认 P-A/P-B 批落地）；
XQ2 U2 影子判定与离线 lookup 同形一致后
U3 切换；XQ3 扩 corpus_runner 采 emit_c 端
（--emit-c）+stderr 全文+hash 键，suite 面
tls pin 经消费层 suite 面判定（UG8）；XQ4
wait 双记信号号+shell 形、判定以信号号为准；
XQ5 连红阈值 3 承 VQ7、retry 恒一次；XQ6
形锁/登记邻面分列子列、held 并非等价+held
列；XQ7 P-K6 U6 后另派开跑前重锚；XQ8
回退开关 mode=off/shadow/on 保留至 P-K6
对账通过。

## 2. 提交链（U1-U6 checkpoint + 本 RESULT）

| 步 | 提交 | 内容 |
|---|---|---|
| U1 | 148c8d5 | 段一/段二基线全量重跑+条数分支预注册 39/1/0（GM-U1/P-U1） |
| U2 | d4c1ab9 | 消费层接缝+影子判定+corpus_runner emit_c/stderr 采集（GM-U2/P-U2/D6 切换前面） |
| U3 | 25da6c3 | D1/D2/D3 切换一+V3-1/V3-2（GM-U3/P-U3） |
| U4 | be6ee36 | D4/D5/D6 stderr 纳入+V3-3+change_log 83996（GM-U4/P-U4） |
| U5 | 5db8874 | H2 retry 双计数+H3 四列三面导出（GM-U5/P-U5） |
| U6 | 3263cad | 全量回归段一/二/三+gate 39/1/0 未验 0（GM-U6/P-U6） |
| 收尾 | 本提交 | RESULT 段三完成态 |

交付文件：known-fork-registry.json（单源，
2308 行，md5 df4c85c86544f6aad4de673f4d6c5ac4，
规范化 sha256
2ed58d8ec4e6ff6125af9208c8af148ebbe150da8ddd3bd7f6a9da9e5f65cbc5；
change_log 18→20 仅追加段三定版+D6 期望
放宽 2 条带裁定号 83996，条目区逐字不变）、
known-fork-registry.md（生成视图，2533 行，
md5 e49c2a93df5cfb147eb1465802525432，随
change_log 重生成）、tools/known_fork_consumer.py
（新增消费层 141 行：加载器接口/形记录/影子
与正式判定/四列三面导出/计数验收）、
tools/known_fork_registry.py（676 行：V3-1..
V3-3、C3-1 静默硬门/C3-3 stderr 前缀/C3-5
面断言+变端定位/C3-6 retry 双报、XQ4 wait
信号等价）、tools/corpus_runner.py（319 行：
--known-fork-mode off/shadow/on 回退开关、
--emit-c 端采集、stderr 全文入形、summary
四列三面导出；默认 off 既有 status 语义
不变，判定为叠加层原 status 双记）、
tools/known_fork_registry_harness.py（1239 行，
--segment3 模式 U1-U6）、证据
known-fork-registry-segment3-evidence-20261223.jsonl
（139 行，md5 355f260ecc4bfb20908144168576f2ed，
逐例 11 字段齐 actual 与 expected 逐行全同）、
门证据 known-fork-registry-segment3-gate-20261223.jsonl
（1 行）。段一/段二证据保留不覆盖（UQ1）。

## 3. 条数衔接（Δ0 预注册对账）

段三前后 entries/candidates/tombstones 均为
39/1/0，落乙支 cap 例5 未转正+VQ3 -1 分支
（segment3 DESIGN §3.1），差 0。change_log
增量只含消费切换定版与 D6 期望放宽 2 条
（均带裁定号 83996，V3-1 机检），不含条目
增删改；视图随 change_log 重生成并 check-view
对账一致。KF-CAP-05 候选面键命中仍
V-NONORM（D4 cap 例5 面实测），不因消费
切换生效。

## 4. 段三 8 例逐例结果（全跑）

- N-D1（U3）：登记形 134/-6 双记正例归一-
  登记等价；双端 rc0 同值 V-NONORM+V-FREEZE
  （E6=rc/wait）；双端 rc0 值分叉静默变体
  V-NONORM+静默增量 1 硬门先于查表。
- N-D2（U3）：panic101 前缀异逐形（后缀有/无）
  V-NONORM+V-FREEZE 不被可选后缀掩盖；规范
  前缀+可选后缀正例归一（applicability 仅
  检索定版只验收 VQ6）。
- N-D3（U3）：一端 timeout 变同值返
  V-NONORM+V-FREEZE 定位变端 emit_c；双端
  未登记组合定位双端；已登记组合正例入
  timeout 面（登记条原文 13 条均为双端
  timeout 组合一种，另两组合无登记条，
  不构造冒认，见 §6）。
- N-D4（U4）：cap stdout 超短传输形
  V-NONORM+V-FREEZE（C3-4）；登记短传输正例
  入等价列；cap 例5 候选面 V-NONORM 双面。
- N-D5（U4）：emit_c stderr 差一词
  （length→size）全文比对 V-NONORM+V-FREEZE；
  登记文正例命中。
- N-D6（U2/U4 双面）：切换前仅 stderr 文
  差异影子判定 V-NONORM 未解释；纳入后落
  白名单归一入对应列、超白名单
  V-NONORM+V-FREEZE，期望变更 change_log
  带裁定号 83996。
- N-H2（U5）：首跑失败 retry 同值/转绿双报
  入 flaky 边缘列、首跑计数不改写；retry
  仍失败/失败文变 V-NONORM 未解释；连红 3
  达阈 V-NONORM+V-FREEZE、连红 2 未达正例；
  tls pin suite 面转绿双报。
- N-H3（U5）：aa997 入等价列/flaky 入基集/
  timeout 入 mismatch 面/静默数被抵销四形
  逐形 V-REJECT 定位列/面，总数不抵列错；
  正确四列三面导出逐条对账（形锁/邻面
  子列、aa997+held 非等价+held 列、静默数
  独立呈现、suite 面单列）。

新增负形六形全 V-REJECT：P-U2 三形（形记录
缺面/hash 键非法/stderr 截尾入判定）、P-U3
二形（change_log 段三记录缺裁定号 V3-1/
邻面白名单归一字段 V3-2）、P-U4 一形（形锁
条类级 V3-3）。P-U1..U6 全过（基线/影子
一致/切换对账/纳入对账/计数对账/全量回归
+P-K6 就绪清单）。

## 5. 回归读数（口径分清）

U6 最终状态全量重跑不抽样：段一 17 例
（S2 十一/S4 五 V-REJECT、A2 V-NONORM）+
P-S1..S6、段二 13 例（B1-B5/E1-E4/G1/G2
双面/G4/G5）+P-T1..T6+负形八形、段三 8 例
+P-U1..U6+负形六形，全达期望，证据 139 行
11 字段齐、无 V-FAIL。gate 机检全过
（validate/条数 39,1,0/check-view/sha256
登记/11 字段/未验 0）。38 例归属全闭合
17+13+8，无未验负例；P-K6 全扫未跑（另派，
未验表只此一项，无判定词不冒认全扫读数）。
suite/语料实测未跑（段三验收为离线构造形
消费判定，P-K1/P-K6 另派口径不变）。

失败处置记录（乙档一轮，U3）：D1 正例 wait
双记与登记形 rc/wait 呈现差、D2 前缀判定
空串 startswith 洞致前缀变被误归一——均
步内修复（XQ4 信号等价判定、规范前缀取
登记文 + 前段）后 U3 全量重跑+段一/段二
子集（S5/T2/T3/T5）重跑 PASS，checkpoint
前修复。无期望放宽、无删例。

## 6. 缺口去向（UG 逐条复述）

- UG1 消费方采集面：U2 补齐（emit_c 端/
  stderr 全文/hash 键/retry 形记录）；真实
  语料 sweep 实测取形 P-K1 另派。
- UG2 P-A/P-B：P-B 形锁 KF-PAN-02 仍待
  实施批未退役；stderr 纳入以 83996+83743
  XQ1 为裁定锚落消费层，批落地退役后续段。
- UG3 D6 期望转换：已裁定锚+change_log
  落盘（§3），闭合。
- UG4 连红阈值：承 VQ7 定版 3，H2 实测
  双界，闭合。
- UG5 形锁/邻面/held 列呈现：XQ6 定版
  落地 H3 验收，闭合。
- UG6 P-K6 锚时效：就绪清单标锚时点
  （残项23 mismatch9/suite1428），另派
  开跑前重锚（XQ7）。
- UG7 wait 规范化：XQ4 双记信号为准落地
  D1 实测，闭合。
- UG8 suite 接缝：tls pin 经消费层 suite
  面判定（H2 tls 面），suite runner 真实
  接入随 P-K6 另派核。
- 既有缺口不变：G1 cap 例5 留候选、G2
  server 源码差异另段、G4 inferred 实测
  另段、G5 pin 补锁另段、G6 guard 文对表
  核 guard 段（D5 文变判定已闭合）；D3 另
  两 timeout 组合无登记条原文，正例只验
  双端 timeout 登记组合，如实登记不冒认。

## 7. 下一段建议

段三完成态已立（GM-U6 出口），P-K6 全扫
可另派（开跑前重锚 XQ7/GM-K6，回退开关
保留至对账通过 XQ8）；等 muse 派单，不自开
全扫。待裁问题：无段三遗留待裁（cap 例5
定位、G2/G4/G5/G6、P-A/P-B 批落地为另段
缺口，§6），不新问已裁事项。
