# DESIGN ruili-c 段166 sa_bytes_buffer_* 7 名登记臂（2026-12-30）

依据：muse relay 108753「下一段自取未覆盖面真实现带测试，
推报号」；watch relay 108755 认领段166。本轮只做这一段，
不开下一段。基线头 `a0c241d`（段165 RESULT，已推远端回读；
suite2861/0/0 分段、uncovered0、478 mismatch0 有效
match348/timeout7、change_log204、hello md5
`c522e7de0392ba0f47aab8e55550d8fc` 35049B），tracked 干净
（既有 untracked scratch 不动、不纳入提交）。不碰 held
（inventory166/169、residual11/21/24/25、resweep99、SAB）；
47 类型差避开待 BEAR；默认流式不切（仍 shadow）；不合并
ruili-c；不推送、不发 relay、不改 processed.json/memory，
完工待 watch 核推回读汇报 muse。staging 只落树内
`.tmp/stream166/`，禁 /tmp staging、禁整 env 探查，凭证不入
文件/日志/提交/进程参数。

## 盘点（基线亲核）

方法：脚本解析 lib/emit_c.ml 三面——core_externs 名单
（325 行起）、core_batch_refs 登记臂（14625 行起，至
`| _ -> None`）、emit_core 臂（55989 行起 body match）。
读数：core_externs 1217 名（唯一 1217）；core_batch_refs
登记臂 443 名（唯一 443、无重名、臂名全在 core_externs
内）；**core 名无登记臂 774 名**，其中 emit_core 有真
发射臂 759 名，其余 15 名是 `sa_std_process_*_command_ext*`
通用臂（proc_ext_call 构造名，非字面臂，本段不碰）。
即段164/165 compress 形残余面远未清：478 语料 uncovered0
只是语料触发面，语料外无臂名 minim 仍 uncovered=1。
后续段可继续按族自取，本段只收一族。

选族：`sa_bytes_buffer_*` 全 7 名——`new`、`append`、
`append_byte`、`data`、`len`、`clear`、`free`。理由：
完整小族（core_externs 789-795 行恰 7 名、string_externs
2057-2063 行同列、无一已登记、不留半族）、形状最简
（单 helper value、无 prelude、无 status 臂，与段165
compress 同形）、helper 闭包已由既有族承载。

## 消费者盘点（7 名）

- 名单面：7 名都在 core_externs 与 string_externs
  （F-class string 组，其 core 定义需 sa_cx_st_* helper
  块）内；string_externs 唯一消费者 22890（任一 extern
  命中即触发 helper 块发射判定）。
- emit_core 臂（58214-58227）：7 名各一臂，单 helper
  调用、无 prelude、无 status：
  - new `n >= 0` -> `sa_cx_st_bbuf_new()`；
  - append `n >= 3` -> `sa_cx_st_bbuf_append(u64_p 0,
    ptr_p 1, int_p 2)`；
  - append_byte `n >= 2` ->
    `sa_cx_st_bbuf_append_byte(u64_p 0, u64_p 1)`；
  - data `n >= 1` -> `sa_cx_st_bbuf_data(u64_p 0)`；
  - len `n >= 1` -> `sa_cx_st_bbuf_len(u64_p 0)`；
  - clear `n >= 1` -> `sa_cx_st_bbuf_clear(u64_p 0)`；
  - free `n >= 1` -> `sa_cx_st_bbuf_free(u64_p 0)`。
- helper 面：7 个 `sa_cx_st_bbuf_*` helper 全在
  string_decl（4997 行起，fam_name=string_present，
  fam_droppable_names 逐名登记、fam_refs 逐名闭包，
  5011-5014/5072-5078 行）内，helper closure 由既有族
  承载，无需新 helper、无新表面。
- 登记面缺口：core_batch_refs 7 名无臂。无臂时 externs
  发射循环走 `None -> emit_core s` 不登记 family，body
  作 untagged 保守 root（段164/165 同形）。此前无臂
  原因如实登记：历段按语料触发面/残留条目逐族补臂，
  本族未被语料触发、未登记挂账，非形状不可登记。
- test 面：test/test_sci.ml 86205 起 bytes_buffer 全族
  行为 pin 已覆盖 7 名运行时语义，本段不改行为，只补
  登记记账；7 名无登记 pin。
- 语料面：478 语料 corpus.json 内 `sa_bytes_buffer`
  出现 0 次，本族不在 478 触发面，预期 dual 差 0
  （实测为准）。

结论：7 名全部可登记，无一需排除，不发明新表面。

## 红探针（基线实测，改前）

逐名单源 minim（@extern 正确元数 + @main 调用，build-c
默认模式 + SA_EMIT_C_BLOCKLIST_REPORT），基线读数逐名
aligned334/uncovered1/families13/declared245/named261/
unnamed73/ref_edges_source1345，untagged 列表逐名
`untagged|sa_bytes_buffer_<名>||false|true`：

| 名 | C 字节 | C md5 |
|---|---|---|
| new | 11246 | 3da301353a71f7064753f3606bb83ce4 |
| append | 30701 | 875dec7b4dbe3e206e64d158a69efce6 |
| append_byte | 30782 | b4033b246b13e21442fae0270762d925 |
| data | 21488 | af4d2c740a1ce1e0ccab205f5ccc692c |
| len | 11150 | e0abc51da6106cef70f031cb5ae5c4b2 |
| clear | 11201 | 0bf4d26b2f6c309c81a851885930b5aa |
| free | 11166 | 847d5f71ea595b7fd5852749586c54e5 |

7 名合源 minim（7 个 @extern + @main 逐个调用）：C
40894B md5 `89e118f34637cd1eb385c68bd24f2080`，
aligned334/uncovered1（untagged 列表只 new 一条：7 个
body 连续发射、细块记账只首个 body 落 untagged 条，
余下 body 在同一连续块内不单独计 uncovered——合源
uncovered 不是 7，如实登记，不按 7 冒称）、families13/
declared245/named261/unnamed73/ref_edges_source1345。
hello 对照 md5 `c522e7de0392ba0f47aab8e55550d8fc`
35049B。

## 登记臂设计

core_batch_refs 末臂（段165 compress 臂）后加 7 臂，
仿段165 单 helper 形，arity guard 逐名镜像 emit_core：

```
| "sa_bytes_buffer_new" when n >= 0 ->
    Some ([ "sa_cx_st_bbuf_new" ], false)
| "sa_bytes_buffer_append" when n >= 3 ->
    Some ([ "sa_cx_st_bbuf_append" ], false)
| "sa_bytes_buffer_append_byte" when n >= 2 ->
    Some ([ "sa_cx_st_bbuf_append_byte" ], false)
| "sa_bytes_buffer_data" when n >= 1 ->
    Some ([ "sa_cx_st_bbuf_data" ], false)
| "sa_bytes_buffer_len" when n >= 1 ->
    Some ([ "sa_cx_st_bbuf_len" ], false)
| "sa_bytes_buffer_clear" when n >= 1 ->
    Some ([ "sa_cx_st_bbuf_clear" ], false)
| "sa_bytes_buffer_free" when n >= 1 ->
    Some ([ "sa_cx_st_bbuf_free" ], false)
```

refs 公式不变：SA_CORE_LINK + 自名 + helper + 每参
sa_p<i> + (sa_fallible iff fallible-or-status) +
(sa_fr iff status)；status=false，fallible 声明时公式
自带 sa_fallible（与 compress 臂同）。登记后每名 body
成 extern_core 动态族 root unit（root_names=[该名]）。
new 臂 guard `n >= 0` 恒真（emit_core 同），decl
条件 pin 对 new 只验 0 参即登记、无 below-guard 形，
如实登记不硬凑。预期口径变化（实测为准，写入
pin/RESULT）：逐名单源 uncovered 1->0、aligned
334->335、families 13->14、declared 245->246、named
261->262；合源 uncovered 1->0，families/declared/
named/aligned 增量以实测为准（7 臂各成一 span，预期
families 13->20、declared 245->252，aligned 增量受
细块连续块记账影响，实测登记不预断）。生成 C 字节须
不变（登记只改记账/verdict 来源，body 文本与闭包保留
集不变，逐名 + 合源 md5 对基线证明）。

pin 同步面：新 pin blocklist166（沿 blocklist165
形状，7 检）；旧 pin 若因计数变化红，逐处核因同步，
不机械改数掩盖回归。blocklist165/164 pin 源只含
compress，预期不受影响，suite 实测验证。

## 字节不变与验证口径

- hello md5 须仍 `c522e7de0392ba0f47aab8e55550d8fc`
  35049B；逐名 minim + 合源 minim C md5 对上表基线
  不变，uncovered 归 0。
- 478 四模式语料 1452 份 md5 对段165 corpus-after
  diffs 0、四模式总量全同、dual 计数全同（bytes_buffer
  名不在 478 语料，预期 dual 差 0；若有差逐例核因）；
  fam_aligned/uncovered 对段165（94606/0）。
- suite 分段（SEG_ONLY 既有机制，仿段165 seg165.py 改
  stream166 路径）：A 四段 + B + tail，单次上限
  10 分钟，judge by failing names，如实报分段读数不
  冒充整跑；新 pin blocklist166 检查数以实作为准，
  基线 2861 + 新增预期。红验先行：新 pin 对基线
  emit_c 应红、实现后绿，读数如实（pin 插入后对基线
  emit_c 的 A4 段跑，口径在 RESULT 明示）。
- 478 全扫 interp vs C mismatch 须 0，分类口径同段165
  （match/timeout 等如实，30s 单跑复核 timeout 例）。
- registry change_log 204->205 + evidence jsonl 新
  文件，validate/generate/check-view/gate 全过，记
  registry_sha256；harness 计数 pin 同步（仿段165）。

## 提交序列

DESIGN（本文件）/ 实现（7 登记臂）/ pin（blocklist166
+ 受影响旧 pin 同步）/ registry / RESULT，提交信息带
relay 108753/108755。`bin/main.ml`、`lib/compile.ml`
预期 diff0。
