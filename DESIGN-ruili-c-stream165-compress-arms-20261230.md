# DESIGN ruili-c 段165 其余 5 个 sa_std_compress_* 登记臂（2026-12-30）

依据：muse relay 108687「段164已记账。下一段自取残余面真实现
带测试，推报号」；watch relay 108688 回 muse 认领段165 =
其余 5 个 `sa_std_compress_*` 名登记臂真实现带测试（承段164
RESULT 残留面第 4 条：`compress_supported` 已登记，其余 5 名
仍无登记臂）。47 类型差避开（待 BEAR，不碰）。基线头
`876acf6`（段164 RESULT，已推远端回读，suite2854/0/0 分段、
uncovered0、478 mismatch0、change_log203），tracked 干净
（既有 untracked scratch 不动、不纳入提交）。本轮只收这一段，
不开下一段；不碰 held（inventory166/169、residual11/21/24/25、
resweep99、SAB）；不合并 ruili-c；默认流式不切（仍 shadow）；
不推送、不发 relay、不改 processed.json/memory，完工待 watch
核推回读汇报。staging 只落树内 `.tmp/stream165/`，禁 /tmp
staging、禁整 env 探查，凭证不入文件/日志/提交。

## 消费者盘点（基线亲核）

5 名：`sa_std_compress_encode`、`sa_std_compress_decode`、
`sa_std_compress_buffer_data`、`sa_std_compress_buffer_len`、
`sa_std_compress_buffer_free`。

- 名单面：5 名都在 core_externs（lib/emit_c.ml 668-672）与
  compress_externs（1940-1944，F-class compress 名，其 core
  定义需 sa_cx_comp_*/sa_nh_* helper 块）内，与已登记的
  supported 同列；compress_externs 唯一消费者 24161
  （任一 extern 命中即触发 helper 块发射判定）。
- emit_core 臂（57803-57821）：5 名各一臂，形状与 supported
  臂（57800）完全同形——单 helper 调用、无 prelude、无
  status 臂：
  - encode `n >= 4` -> `sa_cx_comp_encode(int_p 0, ptr_p 1,
    int_p 2, ptr_p 3)`；
  - decode `n >= 4` -> `sa_cx_comp_decode(int_p 0, ptr_p 1,
    int_p 2, ptr_p 3)`；
  - buffer_data `n >= 1` -> `sa_cx_comp_buffer_data(u64_p 0)`；
  - buffer_len `n >= 1` -> `sa_cx_comp_buffer_len(u64_p 0)`；
  - buffer_free `n >= 1` -> `sa_cx_comp_buffer_free(u64_p 0)`。
- helper 面：5 个 `sa_cx_comp_*` helper 全在 compress_decl
  （7631 起，fam_name=compress_present，17 名 droppable，
  fam_refs 逐名登记闭包）内，helper closure 由既有族承载，
  无需新 helper、无新表面。
- 登记面缺口：`core_batch_refs`（14858 起）只有段164 补的
  supported 臂（15656），5 名无臂。无臂时 externs 发射循环
  走 `None -> emit_core s` 不登记 family，body 作 untagged
  保守 root。此前无臂的原因如实登记：段164 口径只补
  supported 一名（段163 只实测该名 uncovered=1），其余 5 名
  未测、未登记挂账（段164 RESULT 残留 4），非形状不可登记。
- test 面：test/test_sci.ml 82988 起 compress 全族行为 pin
  已覆盖 6 名的运行时语义（encode/decode/buffer_* 调用面），
  本段不改行为，只补登记记账；blocklist164 pin 只钉
  supported 形状，5 名无登记 pin。

结论：5 名全部可登记，形状与 supported 臂同形（单 helper
value、无 prelude、无 status），无一需排除，不发明新表面。

## 红探针（基线实测，改前）

逐名单源 minim（@extern 正确元数 + @main 调用，build-c 默认
模式 + SA_EMIT_C_BLOCKLIST_REPORT），基线读数逐名
aligned246/uncovered1/families12/declared162/named178/
ref_edges_source864，untagged 列表逐名
`untagged|sa_std_compress_<名>||false|true`：

| 名 | C 字节 | C md5 |
|---|---|---|
| encode | 41670 | be352b1f46112b6d65bca05a5337ca1f |
| decode | 40934 | 63cb8b25deb53b74c7565935c5ba73e2 |
| buffer_data | 20725 | bed55313b548c1711545d784e2e671e0 |
| buffer_len | 10404 | ceb9e73ee932966d443a5017341f63e0 |
| buffer_free | 10431 | 770f67568867149df5f6c802a9a65084 |
| supported（对照，已登记） | 36636 | 53ddf5b4fd8d68d6140c312f003dac7b，aligned247/uncovered0 |

5 名合源 minim（5 个 @extern + @main 逐个调用）：C 52779B
md5 `068038d51ad3005f5f28cdc9c7068c2b`，aligned246/
uncovered1（untagged 列表只 encode 一条：5 个 body 连续
发射、细块记账只首个 body 落 untagged 条，余下 body 在同一
连续块内不单独计 uncovered——合源 uncovered 不是 5，
如实登记，不按 5 冒称）、families12/declared162/named178/
unnamed68/ref_edges_source864。hello 对照 md5
`c522e7de0392ba0f47aab8e55550d8fc` 35049B。

## 登记臂设计

`core_batch_refs` supported 臂后加 5 臂，仿段164 单 helper
形，arity guard 逐名镜像 emit_core：

```
| "sa_std_compress_encode" when n >= 4 ->
    Some ([ "sa_cx_comp_encode" ], false)
| "sa_std_compress_decode" when n >= 4 ->
    Some ([ "sa_cx_comp_decode" ], false)
| "sa_std_compress_buffer_data" when n >= 1 ->
    Some ([ "sa_cx_comp_buffer_data" ], false)
| "sa_std_compress_buffer_len" when n >= 1 ->
    Some ([ "sa_cx_comp_buffer_len" ], false)
| "sa_std_compress_buffer_free" when n >= 1 ->
    Some ([ "sa_cx_comp_buffer_free" ], false)
```

refs 公式不变：SA_CORE_LINK + 自名 + helper + 每参 sa_p<i> +
(sa_fallible iff fallible-or-status) + (sa_fr iff status)；
status=false，fallible 声明时公式自带 sa_fallible（与
supported 臂同）。登记后每名 body 成 extern_core 动态族
root unit（root_names=[该名]）。预期口径变化（实测为准，
写入 pin/RESULT）：逐名单源 uncovered 1->0、aligned
246->247、families 12->13、declared 162->163、named
178->179（仿 supported 实测形）；合源 uncovered 1->0，
families/declared/named 增量以实测为准（5 臂各成一 span，
预期 families 12->17、declared 162->167，aligned 增量受
细块连续块记账影响，实测登记不预断）。生成 C 字节须不变
（登记只改记账/verdict 来源，body 文本与闭包保留集不变，
逐名 + 合源 md5 对基线证明）。

pin 同步面：新 pin blocklist165（沿 blocklist164 形状）；
旧 pin 若因计数变化红，逐处核因同步，不机械改数掩盖回归。
blocklist164/163 pin 源只含 supported，预期不受影响，
suite 实测验证。

## 字节不变与验证口径

- hello md5 须仍 `c522e7de0392ba0f47aab8e55550d8fc`
  35049B；逐名 minim + 合源 minim C md5 对上表基线不变，
  uncovered 归 0。
- 478 四模式语料 1452 份 md5 对段164 corpus-after diffs 0、
  四模式总量全同、dual 计数全同（compress 名不在 478 语料
  触发面，预期 dual 差 0；若有差逐例核因）；fam_aligned/
  uncovered 对段164（94606/0）。
- suite 分段（SEG_ONLY 既有机制，仿段164 seg164.py 改
  stream165 路径）：A 四段 + B + tail，单次上限 10 分钟，
  judge by failing names，如实报分段读数不冒充整跑；新 pin
  blocklist165 检查数以实作为准，基线 2854 + 新增预期。
  红验先行：新 pin 对基线（实现前）应红、实现后绿，
  读数如实（以 pin 插入后对基线 emit_c 的单段跑或等价
  红探针证明，口径在 RESULT 明示）。
- 478 全扫 interp vs C mismatch 须 0，分类口径同段164
  （match/timeout 等如实，30s 单跑复核 timeout 例）。
- registry change_log 203->204 + evidence jsonl 新文件，
  validate/generate/check-view/gate 全过，记
  registry_sha256；harness 计数 pin 同步（仿段164）。

## 提交序列

DESIGN（本文件）/ 实现（5 登记臂，可 checkpoint）/ pin
（blocklist165 + 受影响旧 pin 同步）/ registry / RESULT，
提交信息带 relay 108687/108688。`bin/main.ml`、
`lib/compile.ml` 预期 diff0。
