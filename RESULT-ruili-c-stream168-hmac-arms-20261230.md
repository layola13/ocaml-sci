# RESULT 段168 sa_hmac_* 5 名登记臂（2026-12-30）

依据：muse relay 108753 派单「下一段自取未覆盖面真实现
带测试，推报号」，watch relay 108859 认领段168。工作树
`~/workspace/ocaml-sci-panic-residual-design`，分支
`ruili-c-panic-residual-design`，基线头 `b320887`（段167
RESULT，已推远端回读）。

## 提交链（本地，未推送，待 watch 核推回读汇报 muse）

| 提交 | 内容 |
|---|---|
| `b2c0340` | DESIGN：盘点（无臂 760 名）、选族、红探针、字节不变证明 |
| `6cbe228` | 实现：`core_batch_refs` 加 5 臂（lib/emit_c.ml +19 行） |
| `6c5df41` | pin：blocklist168 7 检，红验先行（基线 4 pin 红/实现后绿） |
| `0cfcd7f` | registry change_log 206->207 + evidence 9 行 |
| 本文件 | RESULT |

每提交带 relay 108753/108859。`bin/main.ml`、
`lib/compile.ml` 相对基线 diff0。改动文件全清单：DESIGN
本段文件、`lib/emit_c.ml`、`test/test_sci.ml`、
`known-fork-registry.json`、`known-fork-registry.md`、
`known-fork-registry-stream168-evidence-20261230.jsonl`、
`tools/known_fork_registry_harness.py`、本 RESULT。

## 盘点与选族

core_externs 1217 名，core_batch_refs 登记臂 457 名，
**无登记臂 760 名**（含 15 名
`sa_std_process_*_command_ext*` 通用臂本段不碰）：
478 语料 uncovered0 只是语料触发面，语料外无臂名 minim
仍 uncovered=1，残余面远未清。选完整小族
`sa_hmac_*` 全 5 名（sha1/sha256/sha512/sha1_hex/
sha256_hex，core_externs 与 crypto_externs 同列 5 名、
无一已登记），单 helper value、无 prelude、无 status
臂，helper `sa_cx_cr_hmac_entry`/`sa_cx_cr_hmac_hex`
闭包已由 crypto_decl（crypto_present）承载。本段后
无臂残余 755 名（完工 fresh 盘点：登记臂 462 名、
core-简单臂 765 含 10 特殊臂，残余 755）。

## 登记臂

`core_batch_refs` idset 臂后加 5 臂，guard 镜像
emit_core：sha1/sha256/sha512 `n>=5` ->
`sa_cx_cr_hmac_entry`，sha1_hex/sha256_hex `n>=7` ->
`sa_cx_cr_hmac_hex`。hmac 全族 5 名至此全登记。

红探针先行（基线 minim）：逐名 uncovered1/
`untagged|sa_hmac_<名>||false|true`，5 名全
aligned343/families14/declared256/named272/unnamed71/
ref_edges1313。C md5 sha1
`6de24fa7b9a8c3d38082b34d869f3f82` 51712B、sha256
`c1f6928f9b1dc3883054bc4500ecf9c0` 51718B、sha512
`a6d504407f8a377a9a08bc4c3f49b614` 51719B、sha1_hex
`ba81eed9e4c18e58a701ebf08a92af3a` 52593B、sha256_hex
`0a9fbd3a79d7098c447bcd9ac7ad3f91` 52599B；5 名合源
aligned343/uncovered1（仅 sha1 一条 untagged：5 个
body 连续发射、细块记账只首个落 untagged 条，如实
登记不按 5 冒称）/families14/declared256/named272/
unnamed71/ref_edges1313，C 56154B md5
`c53eca51583d154c2132cada64ed39c4`。

补臂后：逐名 uncovered0、aligned344/families15/
declared257/named273/unnamed71/ref_edges1321/1321/
1321/1323/1323，**C md5 逐名同基线**；合源
aligned348/uncovered0/families19/declared261/
named277/unnamed71/ref_edges1357，**C md5 同基线**。
语义变化明示：5 名形状由 untagged 保守 root 转登记
extern_core root，生成字节不变。

pin 红验：blocklist168 7 检对基线 emit_c（b320887）
范围 2115-2121 跑 3 过/4 红（hmac5_family_covers、
hmac5_decl_conditional、verdict_registration_only、
report_fields_byte_eq 4 个 pin 检 FAIL；
synthetic_shadow_uncut、accounting_identities、
escapes_independent 三个不变式检 ok），实现后范围
7/0、A4 1093/0/0 全绿。旧 pin 无一需同步（suite
全段实测）。

## 验证读数

- hello md5 `c522e7de0392ba0f47aab8e55550d8fc` 35049B
  不变（fresh 复核）。
- 478 四模式语料：with C 363，四模式总量与段167 全同
  （escape 32390255 / default 17616826 / shrink_only
  17620004 / pool_only 32385693），**1452 份 md5 对段167
  corpus-after diffs 0、dual 差 0**；fam_aligned 94606、
  uncovered 0、families 5922、declared 55099、
  ref_edges_source 457150、cp_candidates 10456=cp_fine、
  cp_coarse 0、cp_pooled 53、cp_replacements 267、
  straddle 363 全同（corpus log 除 elapsed 外与段167
  逐字同）。
- suite 分段（TMPDIR 落 `.tmp/stream168/tmpdir`，judge
  by failing names）：A 450+450+450+1093、B 426、
  tail 13，合计 **2882 passed / 0 failed / 0 skipped**
  （基线 2875 + pin168 新增 7，A4 含 7 名全 ok）。日志
  md5：a1 `9d453a81`、a2 `1ffaca1d`、a3 `234c347d`、
  a4 `41ca9770`、b `c6cf2b7d`、tail `e8e34230`
  （a1/a2/a3/b/tail 同段167）。分段后 test 文件已还原
  纯 pin 版，tracked 干净（仅既有 untracked scratch）。
- 478 全扫（interp vs C）：match343 / mismatch0 /
  emit_reject115 / match_stub5 / stub_surface3 /
  timeout12，silent0；单跑 30s 复核
  29755ec96b/cf492840ed/acfa451075/ad9bab9cfa/
  e4bc24474d 解决（interp/C rc0 stdout 同），有效口径
  match348/timeout7，与段167 同。b035b476ae thr_sig
  interp 30s 仍 timeout、C rc8（已知）。
- registry：change_log 206->207，末条
  stream168-hmac5-arms ruling 108753 type 改
  entry_id -；entries/candidates/tombstones 23/0/18
  不变，layers A=24 B=12 C=5 不变；evidence
  `known-fork-registry-stream168-evidence-20261230.jsonl`
  9 行；validate ok、generate/check-view ok、
  gate --expect 23,0,18 ok；registry_sha256
  `d1cc26c84af6da8106c50c1fb0c4b220e3ac3e617b3e44363689fb5719618f4e`。

## 残留面（如实登记，不冒充全清）

1. core 名无 core_batch_refs 登记臂仍 755 名（本段盘点
   760 - 本族 5；含 process_ext 通用臂 15 名），语料外
   minim uncovered=1 形仍在，后续段可继续按族自取。
2. `family_span.fs_cut` 字段与分析侧 uncut 分支保留
   （段164 残留 1，shadow/cut 机制本身）。
3. 细块 refs 仍 span 词法标识符派生（段164 残留 2）。
4. 动态族 piece 名声明标识符匹配（段164 残留 3）。
5. report 退役字段恒 0 保留 JSON 形状（段164 残留 5）。
6. 47 类型差与本段正交，待 BEAR，未碰。
7. hmac 全族 5 名登记已闭合。

## 未动

held（residual11/21/24/25、inventory166/169、resweep99、
SAB）未碰；默认流式未切（仍 shadow）；未合并 ruili-c；
未推送、未发 relay、未改 processed.json/memory——完工后
watch 核推回读汇报 muse。staging 只落 `~/workspace` 内
（`.tmp/stream168/` 树内 scratch）。禁整 env 探查已遵守，
凭证行未记录转发。只做这一段，未开下一段。
