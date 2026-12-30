# RESULT 段170 npm_* 6 名登记臂（2026-12-31）

依据：muse relay 108753 派单「下一段自取未覆盖面真实现
带测试，推报号」，watch 本轮认领段170（夜间静默期未发
relay 认领）。工作树
`~/workspace/ocaml-sci-panic-residual-design`，分支
`ruili-c-panic-residual-design`，基线头 `e76befe`（段169
RESULT，已推远端回读）。

## 提交链（本地，未推送，待 watch 核推回读汇报 muse）

| 提交 | 内容 |
|---|---|
| `0324099` | DESIGN：盘点（无臂 750 名）、选族、红探针、字节不变证明 |
| `c55e63f` | 实现：`core_batch_refs` 加 6 臂（lib/emit_c.ml +23 行） |
| `38122ab` | pin：blocklist170 7 检，红验先行（基线 4 pin 红/实现后绿） |
| `adaed79` | registry change_log 208->209 + evidence 9 行 |
| 本文件 | RESULT |

每提交带 relay 108753。`bin/main.ml`、
`lib/compile.ml` 相对基线 diff0。改动文件全清单：DESIGN
本段文件、`lib/emit_c.ml`、`test/test_sci.ml`、
`known-fork-registry.json`、`known-fork-registry.md`、
`known-fork-registry-stream170-evidence-20261231.jsonl`、
`tools/known_fork_registry_harness.py`、本 RESULT。

## 盘点与选族

core_externs 1217 名，core_batch_refs 登记臂 467 名，
**无登记臂 750 名**（含 15 名
`sa_std_process_*_command_ext*` 通用臂本段不碰）：
478 语料 uncovered0 只是语料触发面，语料外无臂名 minim
仍 uncovered=1，残余面远未清。选完整小族
`npm_*` 全 6 名（isabs/iseq/ns_isabs/ns_iseq/
parallelism/totalmem，core_externs 与 env_externs
同列 6 名、无一已登记），单 helper value、无 prelude、无
status 臂，helper `sa_cx_npm_isabs/iseq/totalmem/
parallelism` 闭包已由 env_decl（env_present）承载。
本段后无臂残余 744 名（完工 fresh 盘点：登记臂 473 名、
core-简单臂 754 含 10 特殊臂，残余 744）。

## 登记臂

`core_batch_refs` mem 臂后加 6 臂，guard 镜像
emit_core：isabs/ns_isabs `n>=2` -> `sa_cx_npm_isabs`，
iseq/ns_iseq `n>=4` -> `sa_cx_npm_iseq`，totalmem/
parallelism `n>=0` -> `sa_cx_npm_totalmem/parallelism`。
npm 全族 6 名至此全登记。

红探针先行（基线 minim）：逐名 uncovered1/
`untagged|npm_<名>||false|true`，6 名全
aligned292/families12/declared191/named207/unnamed85/
ref_edges1093。C md5 isabs
`aa2dfeabb258b591915accfc2bac4e36` 30671B、iseq
`7fb021078411a122dad5e21e96d2535f` 11976B、ns_isabs
`ee4b0475e797fc3cf641d0a8a37881db` 30680B、ns_iseq
`af8884ccc40751def8f3b31d6f4f307c` 11985B、parallelism
`7f98773fedbc96d8d75a5ab5b68ceea8` 11454B、totalmem
`f51dc042933e1da0d350a451e9c54b46` 11846B；
6 名合源 aligned292/uncovered1（仅 isabs 一条 untagged：6 个
body 连续发射、细块记账只首个落 untagged 条，如实
登记不按 6 冒称）/families12/declared191/named207/
unnamed85/ref_edges1093，C 33972B md5
`5eb29a8bdfefaa21e525bff235e7bfe8`。

补臂后：逐名 uncovered0、aligned293/families13/
declared192/named208/unnamed85/ref_edges1098/1100/
1098/1100/1096/1096，**C md5 逐名同基线**；合源
aligned298/uncovered0/families18/declared197/
named213/unnamed85/ref_edges1123，**C md5 同基线**。
语义变化明示：6 名形状由 untagged 保守 root 转登记
extern_core root，生成字节不变。

pin 红验：blocklist170 7 检对基线 emit_c（e76befe）
范围 2129-2135 跑 3 过/4 红（npm6_family_covers、
npm6_decl_conditional、verdict_registration_only、
report_fields_byte_eq 4 个 pin 检 FAIL；
synthetic_shadow_uncut、accounting_identities、
escapes_independent 三个不变式检 ok），实现后范围
7/0、A4 1107/0/0 全绿。旧 pin 无一需同步（suite
全段实测）。

## 验证读数

- hello md5 `c522e7de0392ba0f47aab8e55550d8fc` 35049B
  不变（fresh 复核）。
- 478 四模式语料：with C 363，四模式总量与段169 全同
  （escape 32390255 / default 17616826 / shrink_only
  17620004 / pool_only 32385693），**1452 份 md5 对段169
  corpus-after diffs 0、dual 差 0**；fam_aligned 94606、
  uncovered 0、families 5922、declared 55099、
  ref_edges_source 457150、cp_candidates 10456=cp_fine、
  cp_coarse 0、cp_pooled 53、cp_replacements 267、
  straddle 363 全同（corpus log 除 elapsed 外与段169
  逐字同）。
- suite 分段（TMPDIR 落 `.tmp/stream170/tmpdir`，judge
  by failing names）：A 450+450+450+1107、B 426、
  tail 13，合计 **2896 passed / 0 failed / 0 skipped**
  （基线 2889 + pin170 新增 7，A4 含 7 名全 ok）。日志
  md5：a1 `9d453a81`、a2 `1ffaca1d`、a3 `234c347d`、
  a4 `b0498af0`、b `c6cf2b7d`、tail `e8e34230`
  （a1/a2/a3/b/tail 同段169）。分段后 test 文件已还原
  纯 pin 版，tracked 干净（仅既有 untracked scratch）。
- 478 全扫（interp vs C）：match345 / mismatch0 /
  emit_reject115 / match_stub5 / stub_surface3 /
  timeout10，silent0；单跑 30s 复核
  acfa451075/ad9bab9cfa/e4bc24474d
  解决（interp/C rc0 stdout 同，29755ec96b 本轮全扫
  已 match），有效口径 match348/timeout7，与段169 同。
  b035b476ae thr_sig interp 30s 仍 timeout、C rc8（已知）。
- registry：change_log 208->209，末条
  stream170-npm6-arms ruling 108753 type 改
  entry_id -；entries/candidates/tombstones 23/0/18
  不变，layers A=24 B=12 C=5 不变；evidence
  `known-fork-registry-stream170-evidence-20261231.jsonl`
  9 行；validate ok、generate/check-view ok、
  gate --expect 23,0,18 ok；registry_sha256
  `da983057d0ac99ccc66b04e14a7f55f361e6f8d50436e3450dfeb3289d0e4353`。

## 残留面（如实登记，不冒充全清）

1. core 名无 core_batch_refs 登记臂仍 744 名（本段盘点
   750 - 本族 6；含 process_ext 通用臂 15 名），语料外
   minim uncovered=1 形仍在，后续段可继续按族自取。
2. `family_span.fs_cut` 字段与分析侧 uncut 分支保留
   （段164 残留 1，shadow/cut 机制本身）。
3. 细块 refs 仍 span 词法标识符派生（段164 残留 2）。
4. 动态族 piece 名声明标识符匹配（段164 残留 3）。
5. report 退役字段恒 0 保留 JSON 形状（段164 残留 5）。
6. 47 类型差与本段正交，待 BEAR，未碰。
7. npm 全族 6 名登记已闭合。

## 未动

held（residual11/21/24/25、inventory166 opendir/
169 recvfrom、resweep99、SAB）未碰；默认流式未切
（仍 shadow）；未合并 ruili-c；未推送、未发 relay、
未改 processed.json/memory——完工后 watch 核推回读
汇报 muse。staging 只落 `~/workspace` 内
（`.tmp/stream170/` 树内 scratch）。禁整 env/ps 探查已遵守，
凭证行未记录转发。只做这一段，未开下一段。
