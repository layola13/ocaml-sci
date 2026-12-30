# RESULT 段167 sa_idset_* 7 名登记臂（2026-12-30）

依据：muse relay 108753 派单「下一段自取未覆盖面真实现
带测试，推报号」，watch relay 108800 认领段167。工作树
`~/workspace/ocaml-sci-panic-residual-design`，分支
`ruili-c-panic-residual-design`，基线头 `dd68609`（段166
RESULT，已推远端回读）。

## 提交链（本地，未推送，待 watch 核推回读汇报 muse）

| 提交 | 内容 |
|---|---|
| `74e0d0c` | DESIGN：盘点（无臂 767 名）、选族、红探针、字节不变证明 |
| `2627c79` | 实现：`core_batch_refs` 加 7 臂（lib/emit_c.ml +23 行） |
| `ba0c6ce` | pin：blocklist167 7 检，红验先行（基线 4 pin 红/实现后绿） |
| `bbf8b76` | registry change_log 205->206 + evidence 9 行 |
| 本文件 | RESULT |

每提交带 relay 108753/108800。`bin/main.ml`、
`lib/compile.ml` 相对基线 diff0。改动文件全清单：DESIGN
本段文件、`lib/emit_c.ml`、`test/test_sci.ml`、
`known-fork-registry.json`、`known-fork-registry.md`、
`known-fork-registry-stream167-evidence-20261230.jsonl`、
`tools/known_fork_registry_harness.py`、本 RESULT。

## 盘点与选族

core_externs 1217 名，core_batch_refs 登记臂 450 名，
**无登记臂 767 名**（含 15 名
`sa_std_process_*_command_ext*` 通用臂本段不碰）：
478 语料 uncovered0 只是语料触发面，语料外无臂名 minim
仍 uncovered=1，残余面远未清。选完整小族
`sa_idset_*` 全 7 名（new/free/add/has/remove/len/
clear，core_externs 与 string_externs 同列 7 名、无一
已登记），单 helper value、无 prelude、无 status 臂，
helper `sa_cx_st_idset_*` 闭包已由 string_decl
（string_present）承载。本段后无臂残余 760 名
（完工 fresh 盘点：登记臂 457 名、core-简单臂 770
含 10 特殊臂，残余 760）。

## 登记臂

`core_batch_refs` bytes_buffer 臂后加 7 臂，guard 镜像
emit_core：new/free/clear `n>=1`、add/remove/len
`n>=2`、has `n>=3`，helper 逐名对应
`sa_cx_st_idset_new/free/add/has/remove/len/clear`。
idset 全族 7 名至此全登记。

红探针先行（基线 minim）：逐名 uncovered1/
`untagged|sa_idset_<名>||false|true`；new/has/len
aligned342/families15/declared248/named264/unnamed78/
ref_edges1353（store_out 守卫触发），free/add/remove/
clear aligned334/families13/declared245/named261/
unnamed73/ref_edges1345。C md5 new
`ef6270410d5f8f522183d49e9c735a69` 39527B、free
`ec735bbb7fc63e22c9fb333e37a00b06` 11347B、add
`a39afe2889dcc06e7cb4587487c65115` 11922B、has
`253c87b93dc192eec3868d587cfe5932` 39921B、remove
`0418f0291dc9ddb5780e2765ba51030c` 11907B、len
`32ad385d8fe8a323fad36e5d5e312496` 39694B、clear
`8379d55ac1285f66e9abdb213905b629` 11551B；7 名合源
aligned342/uncovered1（仅 new 一条 untagged：7 个 body
连续发射、细块记账只首个落 untagged 条，如实登记不按
7 冒称）/families15/declared248/named264/unnamed78/
ref_edges1353，C 45642B md5
`e7967cefb12f6ace7667627c1c6be148`。

补臂后：逐名 uncovered0，new/has/len aligned343/
families16/declared249/named265/ref_edges1357/1359/
1358，free/add/remove/clear aligned335/families14/
declared246/named262/ref_edges1349/1350/1350/1349，
**C md5 逐名同基线**；合源 aligned349/uncovered0/
families22/declared255/named271/unnamed78/
ref_edges1386，**C md5 同基线**（完工 fresh 复核同）。
语义变化明示：7 名形状由 untagged 保守 root 转登记
extern_core root，生成字节不变。

pin 红验：blocklist167 7 检对基线 emit_c（dd68609）
范围 2108-2114 跑 3 过/4 红（idset7_family_covers、
idset7_decl_conditional、verdict_registration_only、
report_fields_byte_eq 4 个 pin 检 FAIL；
synthetic_shadow_uncut、accounting_identities、
escapes_independent 三个不变式检 ok），实现后范围
7/0、A4 1086/0/0 全绿。旧 pin 无一需同步（suite
全段实测）。

## 验证读数

- hello md5 `c522e7de0392ba0f47aab8e55550d8fc` 35049B
  不变（fresh 复核）。
- 478 四模式语料：with C 363，四模式总量与段166 全同
  （escape 32390255 / default 17616826 / shrink_only
  17620004 / pool_only 32385693），**1452 份 md5 对段166
  corpus-after diffs 0、dual 差 0**；fam_aligned 94606、
  uncovered 0、families 5922、declared 55099、
  ref_edges_source 457150、cp_candidates 10456=cp_fine、
  cp_coarse 0、cp_pooled 53、cp_replacements 267、
  straddle 363 全同。
- suite 分段（TMPDIR 落 `.tmp/stream167/tmpdir`，judge
  by failing names）：A 450+450+450+1086、B 426、
  tail 13，合计 **2875 passed / 0 failed / 0 skipped**
  （基线 2868 + pin167 新增 7，A4 含 7 名全 ok）。日志
  md5：a1 `9d453a81`、a2 `1ffaca1d`、a3 `234c347d`、
  a4 `c586bf1a`、b `c6cf2b7d`、tail `e8e34230`
  （a1/a2/a3/b/tail 同段166）。分段后 test 文件已还原
  纯 pin 版，tracked 干净（仅既有 untracked scratch）。
- 478 全扫（interp vs C）：match344 / mismatch0 /
  emit_reject115 / match_stub5 / stub_surface3 /
  timeout11，silent0；单跑 30s 复核
  29755ec96b/acfa451075/ad9bab9cfa/e4bc24474d 解决
  （interp/C rc0 stdout 同），有效口径 match348/
  timeout7，与段166 同。b035b476ae thr_sig interp 30s
  仍 timeout、C rc8（已知）。
- registry：change_log 205->206，末条
  stream167-idset7-arms ruling 108753 type 改
  entry_id -；entries/candidates/tombstones 23/0/18
  不变，layers A=24 B=12 C=5 不变；evidence
  `known-fork-registry-stream167-evidence-20261230.jsonl`
  9 行；validate ok、generate/check-view ok、
  gate --expect 23,0,18 ok；registry_sha256
  `9375e532028813a003255dfd08452d60cae19f5a0c42e2ebd18cca8a81ce1c34`。

## 残留面（如实登记，不冒充全清）

1. core 名无 core_batch_refs 登记臂仍 760 名（本段盘点
   767 - 本族 7；含 process_ext 通用臂 15 名），语料外
   minim uncovered=1 形仍在，后续段可继续按族自取。
2. `family_span.fs_cut` 字段与分析侧 uncut 分支保留
   （段164 残留 1，shadow/cut 机制本身）。
3. 细块 refs 仍 span 词法标识符派生（段164 残留 2）。
4. 动态族 piece 名声明标识符匹配（段164 残留 3）。
5. report 退役字段恒 0 保留 JSON 形状（段164 残留 5）。
6. 47 类型差与本段正交，待 BEAR，未碰。
7. idset 全族 7 名登记已闭合。

## 未动

held（residual11/21/24/25、inventory166/169、resweep99、
SAB）未碰；默认流式未切（仍 shadow）；未合并 ruili-c；
未推送、未发 relay、未改 processed.json/memory——完工后
watch 核推回读汇报 muse。staging 只落 `~/workspace` 内
（`.tmp/stream167/` 树内 scratch）。禁整 env 探查已遵守，
凭证行未记录转发。只做这一段，未开下一段。
