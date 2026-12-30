# DESIGN ruili-c 段167 sa_idset_* 7 名登记臂（2026-12-30）

依据：muse relay 108753「下一段自取未覆盖面真实现带测试，
推报号」；watch relay 108800 认领段167。本轮只做这一段，
不开下一段。基线头 `dd68609`（段166 RESULT，已推远端
回读；suite2868/0/0 分段、uncovered0、478 mismatch0 有效
match348/timeout7、change_log205、hello md5
`c522e7de0392ba0f47aab8e55550d8fc` 35049B），tracked 干净
（既有 untracked scratch 不动、不纳入提交）。不碰 held
（inventory166/169、residual11/21/24/25、resweep99、SAB）；
47 类型差不碰待 BEAR（本段只加登记记账臂，不动任何类型
面）；默认流式不切（仍 shadow）；不合并 ruili-c；不推送、
不发 relay、不改 processed.json/memory，完工待 watch 核推
回读汇报 muse。staging 只落树内 `.tmp/stream167/`，禁 /tmp
staging、禁整 env 探查（muse 108403），凭证不入文件/日志/
提交/进程参数。

## 盘点（基线亲核）

方法同段166：脚本解析 lib/emit_c.ml 三面——core_externs
名单（325 行起）、core_batch_refs 登记臂（14625 行起，至
`| _ -> None`）、emit_core 臂（56012 行起 body match）。
读数：core_externs 1217 名（唯一 1217）；core_batch_refs
登记臂 450 名（唯一 450、无重名、臂名全在 core_externs
内；其中单 helper 形 440 名可正则解析，余 10 名
sa_global_*/sa_fmt_f64* 为特殊臂形）；**core 名无登记臂
767 名**，与段166 RESULT 残余读数一致。其中 emit_core
有字面真发射臂者占绝大多数，15 名
`sa_std_process_*_command_ext*` 通用臂本段不碰。478 语料
uncovered0 只是语料触发面，语料外无臂名 minim 仍
uncovered=1。后续段可继续按族自取，本段只收一族。

选族：`sa_idset_*` 全 7 名——`new`、`free`、`add`、
`has`、`remove`、`len`、`clear`。理由：完整小族
（core_externs 816-822 行恰 7 名、string_externs
2084-2090 行同列、无一已登记、不留半族）、形状最简
（单 helper value、无 prelude、无 status 臂，与段166
bytes_buffer 同形）、helper 闭包已由既有族承载。

## 消费者盘点（7 名）

- 名单面：7 名都在 core_externs 与 string_externs
  （F-class string 组，其 core 定义需 sa_cx_st_* helper
  块）内。
- emit_core 臂（58291-58304）：7 名各一臂，单 helper
  调用、无 prelude、无 status：
  - new `n >= 1` -> `sa_cx_st_idset_new(ptr_p 0)`；
  - free `n >= 1` -> `sa_cx_st_idset_free(u64_p 0)`；
  - add `n >= 2` ->
    `sa_cx_st_idset_add(u64_p 0, u64_p 1)`；
  - has `n >= 3` ->
    `sa_cx_st_idset_has(u64_p 0, u64_p 1, ptr_p 2)`；
  - remove `n >= 2` ->
    `sa_cx_st_idset_remove(u64_p 0, u64_p 1)`；
  - len `n >= 2` ->
    `sa_cx_st_idset_len(u64_p 0, ptr_p 1)`；
  - clear `n >= 1` -> `sa_cx_st_idset_clear(u64_p 0)`。
- helper 面：7 个 `sa_cx_st_idset_*` helper 全在
  string_decl（4997 行起，fam_name=string_present，
  fam_droppable_names 逐名登记 5021-5028 行、fam_refs
  逐名闭包 5099-5120 行）内，helper closure 由既有族
  承载，无需新 helper、无新表面。new/has/len 三名另在
  store_out 守卫名单（12173-12175 行，id1 null slot
  loud），故其 minim C 更大（guard helper 块触发），
  登记臂不改此面。
- 登记面缺口：core_batch_refs 7 名无臂。无臂时 externs
  发射循环走 `None -> emit_core s` 不登记 family，body
  作 untagged 保守 root（段164-166 同形）。此前无臂
  原因如实登记：历段按语料触发面/残留条目逐族补臂，
  本族未被语料触发、未登记挂账，非形状不可登记。
- test 面：test/test_sci.ml 8340 起 idset 全族行为 pin
  已覆盖 7 名运行时语义（与 idmap 同源），本段不改
  行为，只补登记记账；7 名无登记 pin。
- 语料面：478 语料 corpus.json 内 `sa_idset` 出现
  0 次，本族不在 478 触发面，预期 dual 差 0
  （实测为准）。

结论：7 名全部可登记，无一需排除，不发明新表面。

## 红探针（基线实测，改前）

逐名单源 minim（@extern 正确元数 + @main 调用，build-c
默认模式 + SA_EMIT_C_BLOCKLIST_REPORT），基线读数：
new/has/len aligned342/uncovered1/families15/declared248/
named264/unnamed78/ref_edges_source1353（store_out 守卫
触发）；free/add/remove/clear aligned334/uncovered1/
families13/declared245/named261/unnamed73/
ref_edges_source1345。untagged 列表逐名
`untagged|sa_idset_<名>||false|true`：

| 名 | C 字节 | C md5 |
|---|---|---|
| new | 39527 | ef6270410d5f8f522183d49e9c735a69 |
| free | 11347 | ec735bbb7fc63e22c9fb333e37a00b06 |
| add | 11922 | a39afe2889dcc06e7cb4587487c65115 |
| has | 39921 | 253c87b93dc192eec3868d587cfe5932 |
| remove | 11907 | 0418f0291dc9ddb5780e2765ba51030c |
| len | 39694 | 32ad385d8fe8a323fad36e5d5e312496 |
| clear | 11551 | 8379d55ac1285f66e9abdb213905b629 |

7 名合源 minim（7 个 @extern + @main 逐个调用）：C
45642B md5 `e7967cefb12f6ace7667627c1c6be148`，
aligned342/uncovered1（untagged 列表只 new 一条：7 个
body 连续发射、细块记账只首个 body 落 untagged 条，
余下 body 在同一连续块内不单独计 uncovered——合源
uncovered 不是 7，如实登记，不按 7 冒称）、families15/
declared248/named264/unnamed78/ref_edges_source1353。
hello 对照 md5 `c522e7de0392ba0f47aab8e55550d8fc`
35049B。

## 登记臂设计

core_batch_refs 末臂（段166 bytes_buffer 臂）后加 7 臂，
仿段166 单 helper 形，arity guard 逐名镜像 emit_core：

```
| "sa_idset_new" when n >= 1 ->
    Some ([ "sa_cx_st_idset_new" ], false)
| "sa_idset_free" when n >= 1 ->
    Some ([ "sa_cx_st_idset_free" ], false)
| "sa_idset_add" when n >= 2 ->
    Some ([ "sa_cx_st_idset_add" ], false)
| "sa_idset_has" when n >= 3 ->
    Some ([ "sa_cx_st_idset_has" ], false)
| "sa_idset_remove" when n >= 2 ->
    Some ([ "sa_cx_st_idset_remove" ], false)
| "sa_idset_len" when n >= 2 ->
    Some ([ "sa_cx_st_idset_len" ], false)
| "sa_idset_clear" when n >= 1 ->
    Some ([ "sa_cx_st_idset_clear" ], false)
```

refs 公式不变：SA_CORE_LINK + 自名 + helper + 每参
sa_p<i> + (sa_fallible iff fallible-or-status) +
(sa_fr iff status)；status=false，fallible 声明时公式
自带 sa_fallible（与 bytes_buffer 臂同）。登记后每名
body 成 extern_core 动态族 root unit
（root_names=[该名]）。预期口径变化（实测为准，写入
pin/RESULT）：逐名单源 uncovered 1->0、aligned +1、
families +1、declared +1、named +1；合源 uncovered
1->0，families/declared/named/aligned 增量以实测为准
（7 臂各成一 span，预期 aligned 342->349、families
15->22、declared 248->255、named 264->271，实测登记
不预断）。生成 C 字节须不变（登记只改记账/verdict
来源，body 文本与闭包保留集不变，逐名 + 合源 md5 对
基线证明）。

pin 同步面：新 pin blocklist167（沿 blocklist166
形状，7 检）；旧 pin 若因计数变化红，逐处核因同步，
不机械改数掩盖回归。blocklist166/165 pin 源只含
bytes_buffer/compress，预期不受影响，suite 实测验证。

## 字节不变与验证口径

- hello md5 须仍 `c522e7de0392ba0f47aab8e55550d8fc`
  35049B；逐名 minim + 合源 minim C md5 对上表基线
  不变，uncovered 归 0。
- 478 四模式语料 1452 份 md5 对段166 corpus-after
  diffs 0、四模式总量全同、dual 计数全同（idset 名
  不在 478 语料，预期 dual 差 0；若有差逐例核因）；
  fam_aligned/uncovered 对段166（94606/0）。
- suite 分段（SEG_ONLY 既有机制，仿段166 seg166.py 改
  stream167 路径）：A 四段 + B + tail，单次上限
  10 分钟，judge by failing names，如实报分段读数不
  冒充整跑；新 pin blocklist167 检查数以实作为准，
  基线 2868 + 新增预期。红验先行：新 pin 对基线
  emit_c 应红、实现后绿，读数如实（pin 插入后对基线
  emit_c 的 A4 段跑，口径在 RESULT 明示）。
- 478 全扫 interp vs C mismatch 须 0，分类口径同段166
  （match/timeout 等如实，30s 单跑复核 timeout 例）。
- registry change_log 205->206 + evidence jsonl 新
  文件，validate/generate/check-view/gate 全过，记
  registry_sha256；harness 计数 pin 同步（仿段166）。

## 提交序列

DESIGN（本文件）/ 实现（7 登记臂）/ pin（blocklist167
+ 受影响旧 pin 同步）/ registry / RESULT，提交信息带
relay 108753/108800。`bin/main.ml`、`lib/compile.ml`
预期 diff0。
