# DESIGN ruili-c 段170 npm_* 6 名登记臂（2026-12-31）

依据：muse relay 108753「下一段自取未覆盖面真实现带测试，
推报号」standing 派单；watch 本轮认领段170（夜间静默期
未发 relay 认领），本轮只做这一段，不开下一段。基线头
`e76befe`（段169 RESULT，已推远端
ruili-c-panic-residual-design 回读一致；suite2889/0/0 分段、
478 mismatch0 有效 match348/timeout7、change_log208、
hello md5 `c522e7de0392ba0f47aab8e55550d8fc` 35049B），
分支亲核一致，tracked 干净（既有 untracked .tmp* 等
scratch 不动、不纳入提交）。不碰 held（inventory166
opendir/169 recvfrom——inventory 编号与 segment 编号
无关、residual11/21/24/25、resweep99、SAB）；47 类型差
不碰待 BEAR（本段只加登记记账臂，不动任何类型面）；
默认流式不切（仍 shadow）；不合并 ruili-c；不推送、
不发 relay、不改 processed.json/memory，完工待 watch
核推回读汇报 muse。staging 只落树内 `.tmp/stream170/`，
禁 /tmp staging、禁整 env/ps 探查，凭证不入文件/日志/
提交/进程参数。

## 盘点（基线亲核）

方法同段165-169：脚本解析 lib/emit_c.ml 三面——
core_externs 名单、core_batch_refs 登记臂（至
`| _ -> None`）、emit_core 臂。读数：core_externs 1217 名
（唯一 1217，326-1604 行）；core_batch_refs 登记臂
467 名（正则单 helper 形 457 名 + 10 名
sa_global_*/sa_fmt_f64* 特殊臂形，无重名，臂区
14625-15762 行）；**core 名无登记臂 750 名**，与段169
RESULT 残余读数一致。其中 15 名
`sa_std_process_*_command_ext*` 通用臂本段不碰。
478 语料 uncovered0 只是语料触发面，语料外无臂名
minim 仍 uncovered=1。后续段可继续按族自取，本段
只收一族。

选族：`npm_*` 全 6 名——`npm_isabs`、`npm_iseq`、
`npm_ns_isabs`、`npm_ns_iseq`、`npm_parallelism`、
`npm_totalmem`。理由：完整小族（core_externs 838-843
行恰 6 名、env_externs 2105-2110 行同列 6 名、无一
已登记、不留半族）、形状最简（单 helper value、无
prelude、无 status 臂，与段166-169 同形；isabs/ns_isabs
共用一 helper、iseq/ns_iseq 共用一 helper）、helper
闭包已由既有族承载。

## 消费者盘点（6 名）

- 名单面：6 名都在 core_externs 与 env_externs
  （F-class env/os 组，其 core 定义需
  sa_cx_env_*/sa_cx_npm_* helper 块）内。
- emit_core 臂（58449-58459）：6 名四臂（isabs 两名
  共臂、iseq 两名共臂），单 helper 调用、无 prelude、
  无 status：
  - isabs/ns_isabs `n >= 2` ->
    `sa_cx_npm_isabs(ptr_p 0, int_p 1)`；
  - iseq/ns_iseq `n >= 4` ->
    `sa_cx_npm_iseq(ptr_p 0, int_p 1, ptr_p 2, int_p 3)`；
  - totalmem `n >= 0` -> `sa_cx_npm_totalmem()`；
  - parallelism `n >= 0` -> `sa_cx_npm_parallelism()`。
- helper 面：4 个 helper `sa_cx_npm_isabs`、
  `sa_cx_npm_iseq`、`sa_cx_npm_totalmem`、
  `sa_cx_npm_parallelism` 全在 env_decl（6286 行起，
  fam_name=env_present，fam_droppable_names 逐名登记
  6300-6301 行、fam_refs 逐名闭包 6345-6348 行）内，
  helper closure 由既有族承载，无需新 helper、无新表面。
- 登记面缺口：core_batch_refs 6 名无臂。无臂时 externs
  发射循环走 `None -> emit_core s` 不登记 family，body
  作 untagged 保守 root（段164-169 同形）。此前无臂
  原因如实登记：历段按语料触发面/残留条目逐族补臂，
  本族未被语料触发、未登记挂账，非形状不可登记。
- test 面：test/test_sci.ml 89414 起 npm 行为 pin
  已覆盖运行时语义，本段不改行为，只补登记记账；
  6 名无登记 pin。
- 语料面：478 语料 corpus.json（475 例）内 npm_*
  出现 0 次，本族不在 478 触发面，预期 dual 差 0
  （实测为准）。

结论：6 名全部可登记，无一需排除，不发明新表面。

## 红探针（基线实测，改前）

逐名单源 minim（@extern 正确元数 + @main 调用，build-c
默认模式 + SA_EMIT_C_BLOCKLIST_REPORT），基线读数：6 名
全 aligned292/uncovered1/families12/declared191/named207/
unnamed85/ref_edges_source1093。untagged 列表逐名
`untagged|npm_<名>||false|true`：

| 名 | C 字节 | C md5 |
|---|---|---|
| npm_isabs | 30671 | aa2dfeabb258b591915accfc2bac4e36 |
| npm_iseq | 11976 | 7fb021078411a122dad5e21e96d2535f |
| npm_ns_isabs | 30680 | ee4b0475e797fc3cf641d0a8a37881db |
| npm_ns_iseq | 11985 | af8884ccc40751def8f3b31d6f4f307c |
| npm_parallelism | 11454 | 7f98773fedbc96d8d75a5ab5b68ceea8 |
| npm_totalmem | 11846 | f51dc042933e1da0d350a451e9c54b46 |

6 名合源 minim（6 个 @extern + @main 逐个调用）：C
33972B md5 `5eb29a8bdfefaa21e525bff235e7bfe8`，
aligned292/uncovered1（untagged 列表只 npm_isabs
一条：6 个 body 连续发射、细块记账只首个 body 落
untagged 条，余下 body 在同一连续块内不单独计
uncovered——合源 uncovered 不是 6，如实登记，不按 6
冒称）、families12/declared191/named207/unnamed85/
ref_edges_source1093。hello 对照 md5
`c522e7de0392ba0f47aab8e55550d8fc` 35049B。

## 登记臂设计

core_batch_refs 末臂（段169 mem 臂）后加 6 臂，仿段169
单 helper 形，arity guard 逐名镜像 emit_core：

```
| "npm_isabs" when n >= 2 ->
    Some ([ "sa_cx_npm_isabs" ], false)
| "npm_ns_isabs" when n >= 2 ->
    Some ([ "sa_cx_npm_isabs" ], false)
| "npm_iseq" when n >= 4 ->
    Some ([ "sa_cx_npm_iseq" ], false)
| "npm_ns_iseq" when n >= 4 ->
    Some ([ "sa_cx_npm_iseq" ], false)
| "npm_totalmem" when n >= 0 ->
    Some ([ "sa_cx_npm_totalmem" ], false)
| "npm_parallelism" when n >= 0 ->
    Some ([ "sa_cx_npm_parallelism" ], false)
```

refs 公式不变：SA_CORE_LINK + 自名 + helper + 每参
sa_p<i> + (sa_fallible iff fallible-or-status) +
(sa_fr iff status)；status=false，fallible 声明时公式
自带 sa_fallible（与 mem 臂同）。登记后每名 body 成
extern_core 动态族 root unit（root_names=[该名]）。预期
口径变化（实测为准，写入 pin/RESULT）：逐名单源
uncovered 1->0、aligned +1、families +1、declared +1、
named +1；合源 uncovered 1->0，families/declared/named/
aligned 增量以实测为准（6 臂各成一 span，预期 aligned
292->298、families 12->18、declared 191->197、named
207->213，实测登记不预断）。生成 C 字节须不变（登记
只改记账/verdict 来源，body 文本与闭包保留集不变，逐名
+ 合源 md5 对基线证明）。

pin 同步面：新 pin blocklist170（沿 blocklist169 形状，
检数以实作为准；n>=0 两名 decl_conditional 无更少元数
负例，只钉 exact 元数登记）；旧 pin 若因计数变化红，
逐处核因同步，不机械改数掩盖回归。blocklist169/168 pin
源只含 mem/hmac，预期不受影响，suite 实测验证。

## 字节不变与验证口径

- hello md5 须仍 `c522e7de0392ba0f47aab8e55550d8fc`
  35049B；逐名 minim + 合源 minim C md5 对上表基线
  不变，uncovered 归 0。
- 478 四模式语料 1452 份 md5 对段169 corpus-after
  diffs 0、四模式总量全同、dual 计数全同（npm 名
  不在 478 语料，预期 dual 差 0；若有差逐例核因）；
  fam_aligned/uncovered 对段169（94606/0）。
- suite 分段（SEG_ONLY 既有机制，仿段169 seg169.py 改
  stream170 路径）：A 四段 + B + tail，单次上限
  10 分钟，judge by failing names，如实报分段读数不
  冒充整跑；新 pin blocklist170 检查数以实作为准，基线
  2889 + 新增预期。红验先行：新 pin 对基线 emit_c 应红、
  实现后绿，读数如实（pin 插入后对基线 emit_c 的 A4
  段跑，口径在 RESULT 明示）。
- 478 全扫 interp vs C mismatch 须 0，分类口径同段169
  （match/timeout 等如实，30s 单跑复核 timeout 例）。
- registry change_log 208->209 + evidence jsonl 新文件，
  validate/generate/check-view/gate 全过，记
  registry_sha256；harness 计数 pin 同步（仿段169）。

## 提交序列

DESIGN（本文件）/ 实现（6 登记臂）/ pin（blocklist170
+ 受影响旧 pin 同步）/ registry / RESULT，提交信息带
relay 108753。`bin/main.ml`、`lib/compile.ml`
预期 diff0。
