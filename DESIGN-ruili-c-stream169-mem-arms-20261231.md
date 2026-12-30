# DESIGN ruili-c 段169 sa_mem_* 5 名登记臂（2026-12-31）

依据：muse relay 108753「下一段自取未覆盖面真实现带测试，
推报号」standing 派单；watch 本轮（2026-12-31 00:08 CST，
夜间静默期未发 relay 认领）自选段169。本轮只做这一段，
不开下一段。基线头 `9a77659`（段168 RESULT，已推远端
ruili-c-panic-residual-design 回读一致；suite2882/0/0 分段、
478 mismatch0 有效 match348/timeout7、change_log207、
hello md5 `c522e7de0392ba0f47aab8e55550d8fc` 35049B），
分支亲核一致，tracked 干净（既有 untracked .tmp* 等
scratch 不动、不纳入提交）。不碰 held（inventory166
opendir/169 recvfrom——inventory 编号与 segment 编号
无关、residual11/21/24/25、resweep99、SAB）；47 类型差
不碰待 BEAR（本段只加登记记账臂，不动任何类型面）；
默认流式不切（仍 shadow）；不合并 ruili-c；不推送、
不发 relay、不改 processed.json/memory，完工待 watch
核推回读汇报 muse。staging 只落树内 `.tmp/stream169/`，
禁 /tmp staging、禁整 env 探查，凭证不入文件/日志/
提交/进程参数。

## 盘点（基线亲核）

方法同段165-168：脚本解析 lib/emit_c.ml 三面——
core_externs 名单、core_batch_refs 登记臂（至
`| _ -> None`）、emit_core 臂。读数：core_externs 1217 名
（唯一 1217，326-1604 行）；core_batch_refs 登记臂
462 名（正则单 helper 形 452 名 + 10 名
sa_global_*/sa_fmt_f64* 特殊臂形，无重名、臂名全在
core_externs 内，臂区 14625-15742 行）；**core 名无
登记臂 755 名**，与段168 RESULT 残余读数一致。其中
15 名 `sa_std_process_*_command_ext*` 通用臂本段不碰。
478 语料 uncovered0 只是语料触发面，语料外无臂名
minim 仍 uncovered=1。后续段可继续按族自取，本段
只收一族。

选族：`sa_mem_*` 全 5 名——`sa_mem_free`、
`sa_mem_realloc`、`sa_mem_copy`、
`sa_mem_copy_nonoverlapping`、`sa_mem_set`。理由：
完整小族（core_externs 988-992 行恰 5 名、mem_externs
2250-2254 行同列 5 名、无一已登记、不留半族）、形状
最简（单 helper value、无 prelude、无 status 臂，与
段166-168 同形；copy/copy_nonoverlapping 共用一
helper）、helper 闭包已由既有族承载。

## 消费者盘点（5 名）

- 名单面：5 名都在 core_externs 与 mem_externs
  （F-class mem 组，其 core 定义需 sa_cx_mem_* helper
  块）内。
- emit_core 臂（58768-58786）：5 名四臂（copy 两名
  共臂），单 helper 调用、无 prelude、无 status：
  - free `n >= 1` -> `(sa_cx_mem_release(ptr_p 0), 0)`；
  - realloc `n >= 2` ->
    `sa_cx_mem_realloc(ptr_p 0, int_p 1)`；
  - copy/copy_nonoverlapping `n >= 3` ->
    `(sa_cx_mem_copy(ptr_p 0, ptr_p 1, int_p 2), 0)`；
  - set `n >= 3` ->
    `(sa_cx_mem_set(ptr_p 0, int_p 1, int_p 2), 0)`。
- helper 面：4 个 helper `sa_cx_mem_release`、
  `sa_cx_mem_realloc`、`sa_cx_mem_copy`、`sa_cx_mem_set`
  全在 mem_decl（6529 行起，fam_name=mem_present，
  fam_droppable_names 逐名登记 6534-6536 行、fam_refs
  逐名闭包 6554/6556/6558/6560 行）内，helper closure
  由既有族承载，无需新 helper、无新表面。
- 登记面缺口：core_batch_refs 5 名无臂。无臂时 externs
  发射循环走 `None -> emit_core s` 不登记 family，body
  作 untagged 保守 root（段164-168 同形）。此前无臂
  原因如实登记：历段按语料触发面/残留条目逐族补臂，
  本族未被语料触发、未登记挂账，非形状不可登记。
- test 面：test/test_sci.ml 93274 起 sa_mem 行为 pin
  已覆盖运行时语义，本段不改行为，只补登记记账；
  5 名无登记 pin。
- 语料面：478 语料 corpus.json（475 例）内 sa_mem_*
  出现 0 次，本族不在 478 触发面，预期 dual 差 0
  （实测为准）。

结论：5 名全部可登记，无一需排除，不发明新表面。

## 红探针（基线实测，改前）

逐名单源 minim（@extern 正确元数 + @main 调用，build-c
默认模式 + SA_EMIT_C_BLOCKLIST_REPORT），基线读数：5 名
全 aligned286/uncovered1/families13/declared192/named214/
unnamed72/ref_edges_source1066。untagged 列表逐名
`untagged|sa_mem_<名>||false|true`：

| 名 | C 字节 | C md5 |
|---|---|---|
| sa_mem_free | 19589 | 5f24fa88027d2d3dffc37094b1545455 |
| sa_mem_realloc | 22582 | 213ae3cbdc9a745e14ce79ce51952703 |
| sa_mem_copy | 36046 | 3267f576efefaff1b3f72f135e7a12ea |
| sa_mem_copy_nonoverlapping | 36091 | 91cbd88fe05087d5845e527345b8aa87 |
| sa_mem_set | 28551 | 770d3a87df908cf504870892951e3fc2 |

5 名合源 minim（5 个 @extern + @main 逐个调用）：C
45877B md5 `e2a307290b0fd96428feb1abfa2525f0`，
aligned286/uncovered1（untagged 列表只 sa_mem_free
一条：5 个 body 连续发射、细块记账只首个 body 落
untagged 条，余下 body 在同一连续块内不单独计
uncovered——合源 uncovered 不是 5，如实登记，不按 5
冒称）、families13/declared192/named214/unnamed72/
ref_edges_source1066。hello 对照 md5
`c522e7de0392ba0f47aab8e55550d8fc` 35049B。

## 登记臂设计

core_batch_refs 末臂（段168 hmac 臂）后加 5 臂，仿段168
单 helper 形，arity guard 逐名镜像 emit_core：

```
| "sa_mem_free" when n >= 1 ->
    Some ([ "sa_cx_mem_release" ], false)
| "sa_mem_realloc" when n >= 2 ->
    Some ([ "sa_cx_mem_realloc" ], false)
| "sa_mem_copy" when n >= 3 ->
    Some ([ "sa_cx_mem_copy" ], false)
| "sa_mem_copy_nonoverlapping" when n >= 3 ->
    Some ([ "sa_cx_mem_copy" ], false)
| "sa_mem_set" when n >= 3 ->
    Some ([ "sa_cx_mem_set" ], false)
```

refs 公式不变：SA_CORE_LINK + 自名 + helper + 每参
sa_p<i> + (sa_fallible iff fallible-or-status) +
(sa_fr iff status)；status=false，fallible 声明时公式
自带 sa_fallible（与 hmac 臂同）。登记后每名 body 成
extern_core 动态族 root unit（root_names=[该名]）。预期
口径变化（实测为准，写入 pin/RESULT）：逐名单源
uncovered 1->0、aligned +1、families +1、declared +1、
named +1；合源 uncovered 1->0，families/declared/named/
aligned 增量以实测为准（5 臂各成一 span，预期 aligned
286->291、families 13->18、declared 192->197、named
214->219，实测登记不预断）。生成 C 字节须不变（登记
只改记账/verdict 来源，body 文本与闭包保留集不变，逐名
+ 合源 md5 对基线证明）。

pin 同步面：新 pin blocklist169（沿 blocklist168 形状，
检数以实作为准）；旧 pin 若因计数变化红，逐处核因同步，
不机械改数掩盖回归。blocklist168/167 pin 源只含
hmac/idset，预期不受影响，suite 实测验证。

## 字节不变与验证口径

- hello md5 须仍 `c522e7de0392ba0f47aab8e55550d8fc`
  35049B；逐名 minim + 合源 minim C md5 对上表基线
  不变，uncovered 归 0。
- 478 四模式语料 1452 份 md5 对段168 corpus-after
  diffs 0、四模式总量全同、dual 计数全同（sa_mem 名
  不在 478 语料，预期 dual 差 0；若有差逐例核因）；
  fam_aligned/uncovered 对段168（94606/0）。
- suite 分段（SEG_ONLY 既有机制，仿段168 seg168.py 改
  stream169 路径）：A 四段 + B + tail，单次上限
  10 分钟，judge by failing names，如实报分段读数不
  冒充整跑；新 pin blocklist169 检查数以实作为准，基线
  2882 + 新增预期。红验先行：新 pin 对基线 emit_c 应红、
  实现后绿，读数如实（pin 插入后对基线 emit_c 的 A4
  段跑，口径在 RESULT 明示）。
- 478 全扫 interp vs C mismatch 须 0，分类口径同段168
  （match/timeout 等如实，30s 单跑复核 timeout 例）。
- registry change_log 207->208 + evidence jsonl 新文件，
  validate/generate/check-view/gate 全过，记
  registry_sha256；harness 计数 pin 同步（仿段168）。

## 提交序列

DESIGN（本文件）/ 实现（5 登记臂）/ pin（blocklist169
+ 受影响旧 pin 同步）/ registry / RESULT，提交信息带
relay 108753。`bin/main.ml`、`lib/compile.ml`
预期 diff0。
