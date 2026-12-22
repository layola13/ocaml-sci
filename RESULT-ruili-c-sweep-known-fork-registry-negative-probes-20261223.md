# RESULT ruili-c 登记表实施前探针负例设计细化段（2026-12-23）

muse relay 83500 派单：「裁定：KQ1-KQ10按荐。
下一段同分支续：登记表实施前探针负例设计
细化，推回读。——muse」
工作区 ~/workspace/ocaml-sci-panic-residual-design、
分支 ruili-c-panic-residual-design、基线
df5e92c298512e02695220b8c7918ee4e28a996d
（sweep known-fork 登记表设计头，开工现读
核对 HEAD/分支一致、工作树干净、磁盘 113G
可用，已读 AGENTS.md 与上一段 DESIGN/
PROBE-SPEC/RESULT sweep-known-fork-registry-
20261223）。未推送、未发 relay、未改水位；
挂起树只读引用未动，残项11/inventory166/
169/resweep99/ococ hello/SAB 未碰。

## 提交链（三文件三提交，lib/test 零改动）

| 序 | 提交 | 文件 | 行数 | md5 |
|---|---|---|---|---|
| 1 | af2b36f89e8221357d45cd950b3d067b2a37b650 | DESIGN-ruili-c-sweep-known-fork-registry-negative-probes-20261223.md | 450 | 071537615ead9f298c0ae3e275bf3691 |
| 2 | 8d0b81c758d4aa400eb9fbf60b1b496ac29bd0b9 | PROBE-SPEC-ruili-c-sweep-known-fork-registry-negative-probes-20261223.md | 173 | 64e36e175d6f6719f2e97680e6187ddc |
| 3 | 本 RESULT 提交 | RESULT-ruili-c-sweep-known-fork-registry-negative-probes-20261223.md | 见完工报告 | 见完工报告 |

## KQ1-KQ10 既定口径登记（83500 按荐裁）

KQ1 乙机器可读单源（JSON）+生成视图；
KQ2 落点仓库根 known-fork-registry.json
（本段不建表文件）；KQ3 id KF-<类>-<序号>
永不复用；KQ4 计数四列+静默错值数、
mismatch/timeout/suite 三面分表；KQ5
aa9973f338 非等价单列禁援引扩例；KQ6
无裁定原文候选区不生效补号转正；KQ7
合并次序四步；KQ8 退役墓碑保留同键
再现按未解释；KQ9 stale 复核沿 TQ4/FQ；
KQ10 消费切换与 PQ10 stderr 同段。
十条自本段为既定口径，负例以此为前提，
偏离须先改裁。盘点锚不变：A23/B12/C6，
mismatch9=abort1+cap5+DIR3。

## 负例计数与分类（DESIGN §3，共 38 例）

A 静默错值被归一 5（双端 rc0 值分叉
入表/实测、stdout 白名单、aa997 扩例、
类级短传输放行）；B 未登记新 fork 5
（名单外/同名新 hash、形全同新 hash、
pin 近似名、待实施批预归一）；C 主键
冲突/同名异 hash 5（同 hash 双条/异名、
server 三例合并、id 复用、键型错配）；
D 白名单外形 6（rc/wait 互变、stderr
前缀变、timeout 形互变、stdout 值变、
响亮文逐字变、stderr 未纳入期文归一）；
E 类名层误吞具体 hash 4（类规则吞新
hash/吞形变、邻面类吞、响亮名吞真
实现后形）；F 单源/视图漂移 5（视图
手改、未重生成、条数差、双写、半条
落盘原子性）；G 过期/裁定缺失 5
（stale 仍归一、候选键命中、裁定出处
缺失、墓碑再现、次序外提前生效）；
H schema/计数/retry 3（必填/枚举非法、
retry 掩盖、计数列错置）。其中细化
上一段既有期望 20 例、新增 18 例
（KQ 按荐后落点/次序/类层适用范围
三面补守门）。

## 关键判定口径

判定四词：V-FAIL 整段失败（负例被
归一放行，正例不抵销）/V-REJECT 响亮
拒绝（表记录层，拒绝信息含 id+字段+
值形）/V-NONORM 不归一记未解释
（实测形层）/V-FREEZE 冻结（形变/
stale 叠加）。逐例标明拒绝发生层，
防判定漏报误记校验已拒。每例证据
一行 11 字段（case_id/构造层/输入键/
形摘要/查表结果/白名单外差异字段集/
计数列/静默增量/实际判定/期望判定/
证据落点），缺字段=未验。构造只用
原文形/单字段变异/核撞后构造键，
G4 静态推断形不得作实测形。实施前
门槛四条、实施通过门槛 38 例全达
期望、实施后每次表变更全量重跑
38 例不抽样、负例期望放宽须裁定。
与 P-K1..K6 映射见 DESIGN §5（P-K2/
K4/K5 细化为主，E/G1/G5/D6/H3 为
新增整面，P-K1/P-K6 正例/全扫面
不细化）。探针规格 P-N1..N6 按面
分组、分段验收（表骨架/转正形锁/
消费切换三段建议），只写规格未运行。

## 缺口（DESIGN §6）

承 G1-G6：cap 例5 出处、server 三例
源码差异、AQ/DQ 裁定号（G3，实施前
门槛③）、ASM stub99 静态推断、pin 锁
待补、guard D1 文逐字。新增 NG1 判定器
接口/离线形数据格式未定；NG2 类规则
适用范围字段 schema 未设（保守默认
不归一守门）；NG3 连红阈值 N 未定版；
NG4 构造 hash 核撞清单维护方式未定。

## 待裁问题索引（DESIGN §8 NQ1-NQ8，逐条带荐）

NQ1 负例集与登记表同仓维护（荐）；
NQ2 schema 增适用范围字段默认仅检索
不归一（荐）；NQ3 未裁口径保守默认
不归一（荐）；NQ4 负例期望放宽须裁定
+变更记录（荐）；NQ5 实施拆三段（荐）；
NQ6 段二开工前补齐 AQ/DQ 裁定号（荐）；
NQ7 连红阈值/stale 数值实施段定版
回登记（荐）；NQ8 证据逐例一行结构化
记录随 RESULT 附表（荐）。

## 声明

纯静态设计细化段：未实施、未构建、
未跑 suite、未运行任何探针；lib/test
零改动，三提交只含三份 Markdown。
待 watch 核推回读并汇报 muse。
