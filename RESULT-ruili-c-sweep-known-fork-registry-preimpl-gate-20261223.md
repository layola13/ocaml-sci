# RESULT ruili-c 登记表实施前总门设计细化段（2026-12-23）

muse relay 83743 派单：「裁定：XQ1-XQ8按荐。
下一段同分支续：实施前总门设计细化，推回读。——muse」
工作区 ~/workspace/ocaml-sci-panic-residual-design、
分支 ruili-c-panic-residual-design、基线
0e6848def7cac4daf3f560583f9433bc1f2bda77
（段三设计细化头，开工现读核对 HEAD/分支
一致、工作树干净、磁盘 113G 可用，已读
AGENTS.md 与同分支六组既有文档 registry/
negative-probes/skeleton/segment1-probe-
mapping/segment2/segment3 三文件组，另现读
tools/corpus_runner.py 257 行）。未推送、
未发 relay、未改水位；其他 worktree/挂起树
未动，残项11/inventory166/169/resweep99/
ococ hello/SAB 未碰。文件命名承前序形
（sweep-known-fork-registry-preimpl-gate
后缀），现读无命名冲突。

## 提交链（三文件三提交，lib/test 零改动）

| 序 | 提交 | 文件 | 行数 | md5 |
|---|---|---|---|---|
| 1 | e396a4a346ef04bd891abd3ba8062cbfa50148df | DESIGN-ruili-c-sweep-known-fork-registry-preimpl-gate-20261223.md | 469 | 93d200d3cffda45f2e69edeafc46325c |
| 2 | 659af6d2133f0f50be0c16e711252cf39518fba5 | PROBE-SPEC-ruili-c-sweep-known-fork-registry-preimpl-gate-20261223.md | 270 | dfb9dde83824339a6d5fb219bb743cc0 |
| 3 | 本 RESULT 提交 | RESULT-ruili-c-sweep-known-fork-registry-preimpl-gate-20261223.md | 见完工报告 | 见完工报告 |

## XQ1-XQ8 既定口径登记（83743 按荐裁）

XQ1 P-A/P-B 落地核对后 D6 期望变更裁定+
change_log U4 前下达双面预注册、未落地
段三只做 U1-U3（GM-U4 硬门）；XQ2 U2 影子
判定先行一致后 U3 切换（GM-U2 出口门）；
XQ3 扩 corpus_runner 采 emit_c 端、suite
接缝并裁（GM-U1/U2）；XQ4 wait 双记信号号
+shell 形判定以信号号为准（GM-U3 前置）；
XQ5 连红 N 承 VQ7 定版 retry 恒一次
（GM-U5 前置）；XQ6 形锁/邻面分列子列
held 并非等价+held 列 H3 随定版（GM-U5）；
XQ7 U6 后另派 P-K6 开跑前重锚（GM-K6）；
XQ8 回退开关保留至 P-K6 对账通过
（GM-RB）。八条自本段为既定口径（承
KQ1-KQ10/NQ1-NQ8/SQ1-SQ8/UQ1-UQ8/
VQ1-VQ8），偏离须改裁。盘点锚不变
A23/B12/C6，段一 20/4（分支 19/5）、
段二终点甲 41/0/0 乙 40/1 VQ3 -1、
段三 Δ0。

## 总门结论摘要

总门 25 门=步门 18（GM-S1..S6/GM-T1..T6/
GM-U1..U6，每门前置判据+出口判据+未过
处置）+跨段 7（GM-RUL 裁定号齐备含
AQ/DQ·数值·schema 外部号子门、GM-MAT
材料/证据/保守默认/防误跑、GM-NUM 条数
分支落支预注册对账、GM-EXP 期望变更
三件齐、GM-RERUN 全量重跑触发、GM-K6
P-K6 另派重锚、GM-RB 回退开关与整段停
五条件恢复）。每门可机检判据查文件/
字段/读数、查者实施 worker 自查+muse
抽查、时机步开工前与 checkpoint 前；
未过处置承四档（甲整段停/乙步内修复
全量重跑/丙冻结回滚/丁登记不阻塞）与
「对应步停等+已备步可先行+段不算完成」
（VQ1/XQ1 同形），不新发明处置。段间
依赖：S6 完成态→T1、T6 转正闭合→U1、
P-A/P-B→U4、AQ/DQ→T2、数值定版→
T5 G1/U5 H2、schema 升版→T3 邻面条。
映射：38 例每例恰一主步门（段一
S2 十一/S4 五/S5 一=17、段二 T2 二/
T3 二/T4 二/T5 七=13、段三 U3 三/U4 三/
U5 二=8），P-S/P-T/P-U 共 18 步探针
随步各一，新增负形 P-T 八形+P-U 六形
=14 不入 38 编号，双面对照（G2/B5/E1/
D6/D1 静默/H3 静默/cap 例5/SQ4 分支）
不重复计数。总门探针 P-V1..V6 覆盖
25 门，新增负形 29 形（5+4+5+5+5+5）
期望 V-REJECT（形变面叠加 V-NONORM+
V-FREEZE、误放行致误归一 V-FAIL），
38 例未覆盖原因逐项说明，不编入 38
编号。缺口总表承 G/NG/SG/TG/UG 去向
逐条落门，新增 VG1-VG8（执行载体/门
证据落点/外部前提认证/AQ·DQ 载体/
schema 升版号/开关落形/证据失效范围/
完成态载体，现读核对 VG 未用不重号）。

数字核对：25=18+7、38=17+13+8、
18=6+6+6 步探针、14=8+6 新增负形、
29=5+4+5+5+5+5 门负形、41=20+4+11+6、
Δ0、corpus_runner 257 行现读。一处
口径差明说：segment1-mapping §8「S2
12 例」含步探针 P-S2、§3.7「S2 十一例」
只计负例，本稿分记 11+P-S2 不改口径；
其余与既有文档数字无差异。

## 下一段建议

YQ 裁定后段一实施段按 GM-S1..S6 照单
开工（GM-RUL/GM-MAT 先过），逐段派单、
段完成态推回读后另派下一段（YQ8 荐）；
P-K6 全扫在段三 U6 后另派重锚（XQ7/
GM-K6），回退开关保留至对账通过（XQ8）。

## 待裁问题索引（DESIGN §9 YQ1-YQ8，逐条带荐）

现读核对已用 PQ/AQ/DQ/GQ/CQ/LQ/TQ/FQ/
KQ/NQ/SQ/UQ/VQ/XQ/WQ，取未用 YQ 续排。
YQ1 总门执行载体（荐 harness 扩 gate
机检）；YQ2 门证据落点命名（荐同仓带
段名日期+门号）；YQ3 外部前提与完成态
认证（荐原文锚+推回读哈希、转述不算）；
YQ4 schema 升版形（荐 T3 前定版登记）；
YQ5 恢复重跑与证据失效（荐自失败步
重跑+失效标记保留）；YQ6 P-K6 另派单
必备字段（荐重锚四件齐）；YQ7 回退开关
落形与移除验收（荐 U2 定版+muse 确认）；
YQ8 三段实施派单粒度（荐逐段派单）。

## 声明

纯静态设计细化段：未实施、未构建、未跑
suite、未运行任何探针；lib/test 零改动，
三提交只含三份 Markdown。待 watch 核推
回读并汇报 muse。
