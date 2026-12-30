# RESULT 段165 其余 5 个 sa_std_compress_* 登记臂（2026-12-30）

依据：muse relay 108687 派单，watch relay 108688 认领段165，
范围 = 段164 RESULT 残留面第 4 条。工作树
`~/workspace/ocaml-sci-panic-residual-design`，分支
`ruili-c-panic-residual-design`，基线头 `876acf6`（段164
RESULT，已推远端回读）。

## 提交链（本地，未推送，待 watch 核推回读汇报 muse）

| 提交 | 内容 |
|---|---|
| `9960163` | DESIGN：消费者盘点（5 名全可登记）、红探针、字节不变证明 |
| `a519f15` | 实现：`core_batch_refs` 加 5 臂（lib/emit_c.ml +19 行） |
| `81ca854` | pin：blocklist165 7 检，红验先行（基线 4 红/实现后绿） |
| `c22c5d1` | registry change_log 203->204 + evidence 9 行 |
| 本文件 | RESULT |

每提交带 relay 108687/108688。`bin/main.ml`、`lib/compile.ml`
相对基线 diff0。改动文件全清单：DESIGN 本段文件、
`lib/emit_c.ml`、`test/test_sci.ml`、
`known-fork-registry.json`、`known-fork-registry.md`、
`known-fork-registry-stream165-evidence-20261230.jsonl`、
`tools/known_fork_registry_harness.py`、本 RESULT。

## 登记臂

`core_batch_refs` supported 臂后加 5 臂，单 helper value、
无 prelude、无 status 臂，guard 镜像 emit_core：
encode/decode `n>=4` -> `sa_cx_comp_encode`/`sa_cx_comp_decode`；
buffer_data/buffer_len/buffer_free `n>=1` ->
`sa_cx_comp_buffer_data`/`sa_cx_comp_buffer_len`/
`sa_cx_comp_buffer_free`。6 个 compress 名至此全登记。

红探针先行（基线 minim）：逐名单源 aligned246/uncovered1/
`untagged|sa_std_compress_<名>||false|true`/families12/
declared162/named178/ref_edges_source864，C md5 encode
`be352b1f46112b6d65bca05a5337ca1f` 41670B、decode
`63cb8b25deb53b74c7565935c5ba73e2` 40934B、buffer_data
`bed55313b548c1711545d784e2e671e0` 20725B、buffer_len
`ceb9e73ee932966d443a5017341f63e0` 10404B、buffer_free
`770f67568867149df5f6c802a9a65084` 10431B；5 名合源
aligned246/uncovered1（仅 encode 一条 untagged：5 个 body
连续发射、细块记账只首个落 untagged 条，如实登记不按 5
冒称）/families12/declared162/named178/unnamed68/
ref_edges864，C 52779B md5
`068038d51ad3005f5f28cdc9c7068c2b`。

补臂后：逐名 aligned247/uncovered0/families13/declared163/
named179/ref_edges871（encode/decode）/868（buffer 三名），
**C md5 逐名同基线**；合源 aligned251/uncovered0/
families17/declared167/named183/unnamed68/ref_edges890，
**C md5 同基线**（完工 fresh 复核同）。语义变化明示：5 名
形状由 untagged 保守 root 转登记 extern_core root，生成
字节不变。

pin 红验：blocklist165 7 检对基线 emit_c（876acf6）A4 段跑
1068 过/4 红（compress5_family_covers、
compress5_decl_conditional、verdict_registration_only、
report_fields_byte_eq FAIL；synthetic_shadow_uncut、
accounting_identities、escapes_independent 三个不变式检
ok），实现后 A4 1072/0/0 全绿。旧 pin 无一需同步（suite
全段实测）。

## 验证读数

- hello md5 `c522e7de0392ba0f47aab8e55550d8fc` 35049B
  不变（fresh 复核）。
- 478 四模式语料：with C 363，四模式总量与段164 全同
  （escape 32390255 / default 17616826 / shrink_only
  17620004 / pool_only 32385693），**1452 份 md5 对段164
  corpus-after diffs 0、dual 差 0**；fam_aligned 94606、
  uncovered 0、families 5922、declared 55099、
  ref_edges_source 457150、cp_candidates 10456=cp_fine、
  cp_coarse 0、cp_pooled 53、cp_replacements 267、
  straddle 363 全同。
- suite 分段（TMPDIR 落 `.tmp/stream165/tmpdir`，judge by
  failing names）：A 450+450+450+1072、B 426、tail 13，
  合计 **2861 passed / 0 failed / 0 skipped**（基线 2854
  + pin165 新增 7，A4 含 7 名全 ok）。日志 md5：
  a1 `9d453a81`、a2 `1ffaca1d`、a3 `234c347d`、
  a4 `bb7db337`、b `c6cf2b7d`、tail `e8e34230`
  （a1/a2/a3/b/tail 同段164）。分段后 test 文件已还原
  纯 pin 版，tracked 干净（仅既有 untracked scratch）。
- 478 全扫（interp vs C）：match345 / mismatch0 /
  emit_reject115 / match_stub5 / stub_surface3 /
  timeout10，silent0；单跑 30s 复核
  acfa451075/ad9bab9cfa/e4bc24474d 解决（interp/C rc0
  stdout 同），有效口径 match348/timeout7，与段164 同。
  b035b476ae thr_sig interp 30s 仍 timeout、C rc8（已知）。
- registry：change_log 203->204，末条
  stream165-compress5-arms ruling 108687 type 改
  entry_id -；entries/candidates/tombstones 23/0/18 不变，
  layers A=24 B=12 C=5 不变；evidence
  `known-fork-registry-stream165-evidence-20261230.jsonl`
  9 行；validate ok、generate/check-view ok、
  gate --expect 23,0,18 ok；registry_sha256
  `2eb11e2569f453de6b746745ba3541347a2cb8b392f833d0d9628373a96fa746`。

## 残留面（如实登记，不冒充全清）

1. `family_span.fs_cut` 字段与分析侧 uncut 分支保留
   （段164 残留 1，shadow/cut 机制本身）。
2. 细块 refs 仍 span 词法标识符派生（段164 残留 2）。
3. 动态族 piece 名声明标识符匹配（段164 残留 3）。
4. report 退役字段恒 0 保留 JSON 形状（段164 残留 5）。
5. 47 类型差与本段正交，待 BEAR，未碰。
6. compress 全族 6 名登记已闭合（段164 残留 4 清除）。

## 未动

held（residual11/21/24/25、inventory166/169、resweep99、
SAB）未碰；默认流式未切（仍 shadow）；未合并 ruili-c；
未推送、未发 relay、未改 processed.json/memory——完工后
watch 核推回读汇报 muse。staging 只落 `~/workspace` 内
（`.tmp/stream165/` 树内 scratch）。禁整 env 探查已遵守，
凭证行未记录转发。只做这一段，未开下一段。
