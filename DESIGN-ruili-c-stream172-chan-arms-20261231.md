# DESIGN ruili-c 段172 sa_chan_* 8 名登记臂（2026-12-31）

依据：muse relay 108753「下一段自取未覆盖面真实现带测试，
推报号」standing 派单；watch 本轮认领段172（夜间静默期
未发 relay 认领），本轮只做这一段，不开下一段。
基线头 `f5877e7b4e74ce2362586cc6d468c7aadc670c47`
（段171 RESULT，登记臂480、无臂残余737名、
suite2903/0/0 分段、478 mismatch0 有效 match348/timeout7、
change_log210、hello md5
`c522e7de0392ba0f47aab8e55550d8fc` 35049B），分支
`ruili-c-panic-residual-design` 亲核一致，tracked 干净
（既有 untracked .tmp* 等 scratch 不动、不纳入提交）。
不碰 held（inventory166 opendir/169 recvfrom——inventory
编号与 segment 编号无关、residual11/21/24/25、resweep99、
SAB）；47 类型差不碰待 BEAR（本段只加登记记账臂，
不动任何类型面）；默认流式不切（仍 shadow）；
不合并 ruili-c；不推送、不发 relay、不改
processed.json/memory，完工待 watch 核推回读汇报 muse。
staging 只落树内 `.tmp/stream172/`，禁 /tmp staging、
禁整 env/ps 探查，凭证不入文件/日志/提交/进程参数。

## 盘点（基线亲核）

方法同段165-171：脚本解析 lib/emit_c.ml 三面——
core_externs 名单、core_batch_refs 登记臂（至
`| _ -> None`）、emit_core 臂。读数：core_externs 1217 名
（唯一 1217，326-1604 行）；core_batch_refs 登记臂
480 名（正则单 helper 形 470 名 + 10 名
sa_global_*/sa_fmt_f64* 特殊臂形，无重名，臂区
14625-15810 行）；**core 名无登记臂 737 名**，与段171
RESULT 残余读数一致。其中 15 名
`sa_std_process_*_command_ext*` 通用臂本段不碰。
478 语料 uncovered0 只是语料触发面，语料外无臂名
minim 仍 uncovered=1。后续段可继续按族自取，本段
只收一族。

选族：`sa_chan_*` 全 8 名——`sa_chan_make`、
`sa_chan_send`、`sa_chan_recv`、`sa_chan_len`、
`sa_chan_cap`、`sa_chan_destroy`、`sa_chan_close`、
`sa_chan_select`。理由：完整小族（core_externs
943-950 行恰 8 名、task_externs 2207-2214 行同列 8 名、
无一已登记、不留半族）、形状最简（单 helper value、
无 prelude、无 status 臂，与段166-171 同形，8 名各一
helper）、helper 闭包已由既有族承载。残余按前缀分组
核过：sa_chan 8 名为 5-8 名完整族中单 helper 形最整者
（sa_thread 7 名含 yield_now 常量形 0、as/into 合臂，
形状不纯，本段不取）。

## 消费者盘点（8 名）

- 名单面：8 名都在 core_externs 与 task_externs
  （task/thread/sync/chan/coop 组，其 core 定义需
  sa_cx_tk_* helper 块）内。
- emit_core 臂（58681-58717）：8 名八臂，单 helper
  调用、无 prelude、无 status：
  - make `n >= 2` -> `sa_cx_tk_chan_make(int_p 0, ptr_p 1)`；
  - send `n >= 2` -> `sa_cx_tk_chan_send(int_p 0, ptr_p 1)`；
  - recv `n >= 3` ->
    `sa_cx_tk_chan_recv(int_p 0, ptr_p 1, ptr_p 2)`；
  - len `n >= 2` -> `sa_cx_tk_chan_len(int_p 0, ptr_p 1)`；
  - cap `n >= 2` -> `sa_cx_tk_chan_cap(int_p 0, ptr_p 1)`；
  - destroy `n >= 1` -> `sa_cx_tk_chan_destroy(int_p 0)`；
  - close `n >= 1` -> `sa_cx_tk_chan_close(int_p 0)`；
  - select `n >= 8` ->
    `sa_cx_tk_chan_select(ptr_p 0, ptr_p 1, ptr_p 2,
    int_p 3, int_p 4, ptr_p 6, ptr_p 7)`。
- helper 面：8 个 helper `sa_cx_tk_chan_make/send/recv/
  len/cap/destroy/close/select` 全在 task_decl
  （6007 行起，fam_name=task_present，
  fam_droppable_names 逐名登记 6019-6021 行、fam_refs
  逐名闭包 6068-6075 行）内，helper closure 由既有族
  承载，无需新 helper、无新表面。
- provider 面：8 名不在 stream145_override_externs
  （16139-16148 行），登记臂只作用于默认模式记账，
  provider 字节与形状不变。
- 登记面缺口：core_batch_refs 8 名无臂。无臂时 externs
  发射循环走 `None -> emit_core s` 不登记 family，body
  作 untagged 保守 root（段164-171 同形）。此前无臂
  原因如实登记：历段按语料触发面/残留条目逐族补臂，
  本族未被语料触发、未登记挂账，非形状不可登记。
- test 面：test/test_sci.ml 8723 起 chan 行为 pin
  已覆盖运行时语义，本段不改行为，只补登记记账；
  8 名无登记 pin。
- 语料面：478 语料 corpus.json 内 sa_chan_ 出现 0 次，
  本族不在 478 触发面，预期 dual 差 0（实测为准）。

结论：8 名全部可登记，无一需排除，不发明新表面。

## 红探针（基线实测，改前）

逐名单源 minim（@extern 正确元数 + @main 调用，build-c
默认模式 + SA_EMIT_C_BLOCKLIST_REPORT），基线读数：
make/send/recv/len/cap/select 6 名
aligned421/uncovered1/families14/declared229/named273/
unnamed148/ref_edges_source2448；destroy/close 2 名
aligned413/uncovered1/families12/declared226/named270/
unnamed143/ref_edges_source2440（无 store_out guard
chunk，形更小，如实登记）。untagged 列表逐名
`untagged|sa_chan_<名>||false|true`：

| 名 | C 字节 | C md5 |
|---|---|---|
| sa_chan_make | 45251 | 340b192541fb635761fdf2a08727d3bd |
| sa_chan_send | 21485 | 0f18a255d269460846ead934c1333ec4 |
| sa_chan_recv | 45304 | 8a727bf0bc6438983c267e3a214113cb |
| sa_chan_len | 44268 | 7e4d1433aa3eb784c08d727a06a5289d |
| sa_chan_cap | 44283 | b64139262288a5ce72d39f1752dfc61e |
| sa_chan_destroy | 17287 | d1e363f20b66a2c73c9cae57c199aea9 |
| sa_chan_close | 17583 | d592a7aadbe4e23aaec1580cf4aa649b |
| sa_chan_select | 47665 | 2f400975de356253e80211d9a6c4c490 |

8 名合源 minim（8 个 @extern + @main 逐个调用）：C
55319B md5 `acd0d60c636d1934852dde855f78fa08`，
aligned421/uncovered1（untagged 列表只 sa_chan_make
一条：8 个 body 连续发射、细块记账只首个 body 落
untagged 条，余下 body 在同一连续块内不单独计
uncovered——合源 uncovered 不是 8，如实登记，不按 8
冒称）、families14/declared229/named273/unnamed148/
ref_edges_source2448。hello 对照 md5
`c522e7de0392ba0f47aab8e55550d8fc` 35049B。

## 登记臂设计

core_batch_refs 末臂（段171 sa_term 臂）后加 8 臂，
仿段171 单 helper 形，arity guard 逐名镜像 emit_core：

```
| "sa_chan_make" when n >= 2 ->
    Some ([ "sa_cx_tk_chan_make" ], false)
| "sa_chan_send" when n >= 2 ->
    Some ([ "sa_cx_tk_chan_send" ], false)
| "sa_chan_recv" when n >= 3 ->
    Some ([ "sa_cx_tk_chan_recv" ], false)
| "sa_chan_len" when n >= 2 ->
    Some ([ "sa_cx_tk_chan_len" ], false)
| "sa_chan_cap" when n >= 2 ->
    Some ([ "sa_cx_tk_chan_cap" ], false)
| "sa_chan_destroy" when n >= 1 ->
    Some ([ "sa_cx_tk_chan_destroy" ], false)
| "sa_chan_close" when n >= 1 ->
    Some ([ "sa_cx_tk_chan_close" ], false)
| "sa_chan_select" when n >= 8 ->
    Some ([ "sa_cx_tk_chan_select" ], false)
```

refs 公式不变：SA_CORE_LINK + 自名 + helper + 每参
sa_p<i> + (sa_fallible iff fallible-or-status) +
(sa_fr iff status)；status=false，fallible 声明时公式
自带 sa_fallible（与 sa_term 臂同）。登记后每名 body 成
extern_core 动态族 root unit（root_names=[该名]）。预期
口径变化（实测为准，写入 pin/RESULT）：逐名单源
uncovered 1->0、aligned +1、families +1、declared +1、
named +1；合源 uncovered 1->0，families/declared/named/
aligned 增量以实测为准（8 臂各成一 span，预期 aligned
421->429、families 14->22、declared 229->237、named
273->281，实测登记不预断）。生成 C 字节须不变（登记
只改记账/verdict 来源，body 文本与闭包保留集不变，逐名
+ 合源 md5 对基线证明）。

pin 同步面：新 pin blocklist172（沿 blocklist171 形状，
检数以实作为准）；旧 pin 若因计数变化红，逐处核因
同步，不机械改数掩盖回归。blocklist171/170 pin 源只含
sa_term/npm，预期不受影响，suite 实测验证。

## 字节不变与验证口径

- hello md5 须仍 `c522e7de0392ba0f47aab8e55550d8fc`
  35049B；逐名 minim + 合源 minim C md5 对上表基线
  不变，uncovered 归 0。
- 478 四模式语料 1452 份 md5 对段171 corpus-after
  diffs 0、四模式总量全同、dual 计数全同（sa_chan 名
  不在 478 语料，预期 dual 差 0；若有差逐例核因）；
  fam_aligned/uncovered 对段171（94606/0）。
- suite 分段（SEG_ONLY 既有机制，仿段171 seg171.py 改
  stream172 路径）：A 四段 + B + tail，单次上限
  10 分钟，judge by failing names，如实报分段读数不
  冒充整跑；新 pin blocklist172 检查数以实作为准，基线
  2903 + 新增预期。红验先行：新 pin 对基线 emit_c 应红、
  实现后绿，读数如实（pin 插入后对基线 emit_c 的 A4
  段跑，口径在 RESULT 明示）。
- 478 全扫 interp vs C mismatch 须 0，分类口径同段171
  （match/timeout 等如实，30s 单跑复核 timeout 例）。
- registry change_log 210->211 + evidence jsonl 新文件，
  validate/generate/check-view/gate 全过，记
  registry_sha256；harness 计数 pin 同步（仿段171）。

## 提交序列

DESIGN（本文件）/ 实现（8 登记臂）/ pin（blocklist172
+ 受影响旧 pin 同步）/ registry / RESULT，提交信息带
relay 108753。`bin/main.ml`、`lib/compile.ml`
预期 diff0。
