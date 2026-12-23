# RESULT ruili-c 登记表段三设计细化段（2026-12-23）

muse relay 83664 派单：「裁定：VQ1-VQ8按荐。
下一段同分支续：段三设计细化，推回读。——muse」
工作区 ~/workspace/ocaml-sci-panic-residual-design、
分支 ruili-c-panic-residual-design、基线
71852be14138432ef8f8537f11979a3e4d1bfb9f
（段二设计细化头，开工现读核对 HEAD/分支
一致、工作树干净、磁盘 113G 可用，已读
AGENTS.md 与同分支五组既有文档 registry/
negative-probes/skeleton/segment1-probe-
mapping/segment2 三文件组，另现读
tools/corpus_runner.py 257 行消费方现形）。
未推送、未发 relay、未改水位；其他
worktree/挂起树未动，残项11/inventory166/
169/resweep99/ococ hello/SAB 未碰。

## 提交链（三文件三提交，lib/test 零改动）

| 序 | 提交 | 文件 | 行数 | md5 |
|---|---|---|---|---|
| 1 | efc39428a31c71cb124e5a96560fe446ce5e2119 | DESIGN-ruili-c-sweep-known-fork-registry-segment3-20261223.md | 607 | 040f3d85fe73a464b017df691657f8e3 |
| 2 | 198cb029f603f226a44bcc0536780cc9385e9193 | PROBE-SPEC-ruili-c-sweep-known-fork-registry-segment3-20261223.md | 320 | 6e37c413f6ca2fa986b5efb621537b92 |
| 3 | 本 RESULT 提交 | RESULT-ruili-c-sweep-known-fork-registry-segment3-20261223.md | 见完工报告 | 见完工报告 |

## VQ1-VQ8 既定口径登记（83664 按荐裁）

VQ1 AQ/DQ 号未齐 T2 停、B/C 先行段二不算
完成（段三开工前提=段二完成态）；VQ2 C6
形锁 6 条批级记录 batch 记子段；VQ3 响亮名
与乙形锁同记录防双计终点 -1；VQ4 neighbor
新增「登记邻面」枚举升 schema_version；
VQ5 loud-name/sigpipe key_type=class-rule；
VQ6 panic101 applicability 以段一核对记录
为准段二只验收；VQ7 stale/连红数值实施段
提出+muse 定版回登记；VQ8 cap 例5 转正须
定位记录+形对照齐。八条自本段为既定口径
（承 KQ1-KQ10/NQ1-NQ8/SQ1-SQ8/UQ1-UQ8），
段三以此为前提，偏离须改裁。盘点锚不变
A23/B12/C6，段一 entries 20（分支 19）、
candidates 4（分支 5）。

## 段三范围与核心设计结论

范围逐项引回既有文档出处（DESIGN §2）：
sweep 消费切换（registry §4 判定序/
skeleton §5.4 形记录接口/§5.6 加载器接缝，
判定序不改、原 status 保留双记）；PQ10
stderr 面纳入与切换同段（KQ10、P-A/P-B
后，D6 期望转换须裁定+change_log NQ4）；
计数四列三面消费层导出（KQ4，静默数独立
恒须 0，形锁/邻面列承 TG7 定版）；retry
双计数消费面（registry §4 双计数，首跑
计数不改写，连红 N 承 VQ7 定版）；验收
负例 8 例（D1-D6/H2/H3，现读核对与
segment1-mapping §5/segment2 防误跑清单
一致）。P-K6 全扫另派才跑，段三只做就绪
预注册不冒认读数；不实施 C 层任一批、
不退役条目、不改判定序与已裁口径。

条数衔接 Δ0 预注册（DESIGN §3.1）：段三
不增删条目，终点继承段二双分支——甲支
entries 41/candidates 0/tombstones 0，乙支
cap 例5 未转正 40/1，VQ3 同记录分支 -1
（40/0 或 39/1），B 报差分支逐项下调；
U1 以盘上单源对账落支预注册，对不上
丙冻结不开切换。change_log 段三只增
消费切换与 D6 期望放宽记录（须裁定号）。
采集落法（§3.2）：hash 键=源码 md5 前 10
位现算、stderr 全文入判定（截尾不比对）、
双端形/面/首跑重试形必填，现 corpus_runner
无 emit_c 端/stderr 比对/hash 键/retry
为 UG1 采集缺口。校验扩展 V3-1..V3-3
（放宽记录裁定号/邻面白名单/形锁类级）、
消费面 C3-1..C3-8（静默硬门先判/形变
冻结/stderr 白名单/stdout 永不白名单/
timeout 双端定位/retry 双报/计数列机检/
加载器边界），五子命令与判定序不变。
实施步 U1-U6（前置基线→采集接缝影子
判定→切换一 D1-D3→切换二 D4-D6+stderr
纳入→retry 与计数 H2/H3→全量回归+P-K6
就绪），每步输入/输出/停条件见 DESIGN
§5；8 例落步 U3 三例（D1/D2/D3）、U4 三例
（D4/D5/D6）、U5 二例（H2/H3），P-U1..U6
随步各一，双面对照（D6 切换前/纳入后、
D1 静默变体、H3 静默抵销）不重复计数。
新增负形六形登记 P-U2/U3/U4（采集字段/
hash 键形/截尾比对、放宽缺号/邻面白名单、
形锁类级），38 例未覆盖原因逐项说明，
不编入 38 编号。与段一/段二衔接：产物为
输入不改口径、每步消费层变更三段子集
全量重跑不借绿（UQ8 触发集延伸）、P-K6
防误跑。失败处置四档与整段停五条件段三
落点见 DESIGN §6。缺口 UG1-UG8 新增登记
（采集面缺口/P-A·P-B 状态/D6 裁定/连红 N/
列呈现/P-K6 锚时效/wait 规范化/suite 接缝，
现读核对 UG 未用不与 G/NG/SG/TG 重号），
承既有缺口去向表见 DESIGN §7。

数字核对：8=6+2、21=13+8、38=17+13+8、
41=20+4+11+6、Δ0 继承双分支、corpus_
runner 257 行现读；与既有文档数字无差异，
38 例归属至此全闭合无未分配例。

## 下一段建议

XQ 裁定后段三实施段按 U1-U6 照单执行
验收（段二完成态+P-A/P-B 落地为 U1/U4
前提），每步 checkpoint，U6 全绿推回读
后 P-K6 全扫另派（开跑前重锚承 XQ7）。
若 XQ2 裁影子先行，U2 影子与离线 lookup
一致性为 U3 切换门。

## 待裁问题索引（DESIGN §9 XQ1-XQ8，逐条带荐）

现读核对 WQ 已用于 writev/sendmsg 段，
段三待裁取未用 XQ 续排。XQ1 D6 期望转换
裁定+P-A/P-B 前提（荐裁定先行双面预注册）；
XQ2 切换方式（荐 U2 影子判定先行）；
XQ3 emit_c 端采集归属（荐扩 corpus_runner，
suite 接缝并裁）；XQ4 wait 形规范化（荐
信号号+shell 形双记）；XQ5 H2 连红 N 与
retry 口径（荐承 VQ7 定版 retry 恒一次）；
XQ6 计数列呈现定版（荐形锁/邻面分列子列）；
XQ7 P-K6 锚与另派时机（荐另派时重锚）；
XQ8 切换回退开关（荐保留至 P-K6 对账
通过）。

## 声明

纯静态设计细化段：未实施、未构建、未跑
suite、未运行任何探针；lib/test 零改动，
三提交只含三份 Markdown。待 watch 核推
回读并汇报 muse。
