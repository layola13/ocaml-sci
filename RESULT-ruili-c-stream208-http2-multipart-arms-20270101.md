# RESULT 段208 http2/multipart 10 名登记臂（2027-01-01）

依据：用户 2026-12-31 18:30 CST 主会话放行「放行段173
执行，后续小族合并成每段约10名一批」；段207已完工推回读
（头 ec86ffd1861549130b4684bf27df9fbc360315df、登记臂828、
无臂残余389、suite3155分段全绿0红、478 mismatch0、
change_log246）。本轮只收段208
（自盘点定族承 sa_std_http2_nghttp2_version_json 起
residual 字母序前 10 名，change_log 只进一位），
不发 relay、不开下一段。
工作树 `~/workspace/ocaml-sci-panic-residual-design`，
分支 `ruili-c-panic-residual-design`，基线头 `ec86ffd`
（段207 RESULT，已推远端回读）。

## 提交链（本地五提交，本段推送回读见汇报）

| 提交 | 内容 |
|---|---|
| `56e7c58` | DESIGN：盘点（无臂 389 名）、选族、红探针、字节不变证明 |
| `38485c4` | 实现：`core_batch_refs` 加 10 臂（lib/emit_c.ml +44 行） |
| `6cf4cdc` | pin：blocklist208 7 检，红验先行（基线 4 pin 红/实现后绿；无旧 pin 计数同步需求） |
| `de17a3e` | registry change_log 246->247 + evidence 9 行 |
| 本文件 | RESULT |

每提交带 user release 2026-12-31 18:30 与段号。
`bin/main.ml`、`lib/compile.ml` 相对基线 diff0。改动
文件全清单：DESIGN 本段文件、`lib/emit_c.ml`、
`test/test_sci.ml`、`known-fork-registry.json`、
`known-fork-registry.md`、
`known-fork-registry-stream208-evidence-20270101.jsonl`、
`tools/known_fork_registry_harness.py`、本 RESULT。

## 盘点与选族

core_externs 1217 名，core_batch_refs 登记臂 828 名
（简单臂811 + 特殊臂10 + ee_emit/push_f64/set_f64/
field_f64/write_f64 条件臂5 + 三引用臂2），
**无登记臂 389 名**（含 process_ext 通用臂 16 名
本段不碰）：478 语料 uncovered0 只是语料触发面，
语料外无臂名 minim 仍 uncovered=1，残余面远未清。
选 residual 字母序前 10 名（承
sa_std_http2_get_default_settings_json 之后，跳过
已登记特殊/条件/三引用臂）：
sa_std_http2_nghttp2_version_json（413 行）、
sa_std_http2_sensitive_headers（412 行）、
sa_std_http2_status_json（409 行）、
sa_std_multipart_buffer_data（526 行）、
sa_std_multipart_buffer_free（528 行）、
sa_std_multipart_buffer_len（527 行）、
sa_std_multipart_builder_add_field（521 行）、
sa_std_multipart_builder_add_file（522 行）、
sa_std_multipart_builder_boundary（523 行）、
sa_std_multipart_builder_content_type（524 行），
无一已登记、无一在 held 名单
（残余名单中无 opendir/recvfrom/readv/recvmsg
形名）。helper 闭包已由既有 probe 族承载；
10 名均不在 stream145 provider/override 名单，
逐名带引号出现恰 3 处（core_externs/probe_externs/
emit_core）。
本段后无臂残余 379 名（完工 fresh 盘点：
登记臂 838 名 = 简单臂821 + 特殊臂10 +
ee_emit/push_f64/set_f64/field_f64/write_f64
条件臂5 + 三引用臂2，core-简单臂 396 含特殊/
条件/三引用臂17，残余 379；其后首名
sa_std_multipart_builder_finish）。

## 登记臂

`core_batch_refs`
sa_std_http2_get_default_settings_json 臂后加
10 臂，guard 镜像 emit_core
（sa_std_http2_nghttp2_version_json 58172、
sa_std_http2_sensitive_headers 58160、
sa_std_http2_status_json 58136、
sa_std_multipart_buffer_data 58596、
sa_std_multipart_buffer_free 58600、
sa_std_multipart_buffer_len 58598、
sa_std_multipart_builder_add_field 58568、
sa_std_multipart_builder_add_file 58573、
sa_std_multipart_builder_boundary 58580、
sa_std_multipart_builder_content_type 58585，
均为基线行号）：
sa_std_http2_nghttp2_version_json `n>=1` 经
sa_cx_probe_version；
sa_std_http2_sensitive_headers `n>=1` 经
sa_cx_probe_const；
sa_std_http2_status_json `n>=1` 经
sa_cx_probe_const；
sa_std_multipart_buffer_data `n>=1` 经
sa_cx_mp_buffer_data；
sa_std_multipart_buffer_free `n>=1` 经
sa_cx_mp_buffer_free；
sa_std_multipart_buffer_len `n>=1` 经
sa_cx_mp_buffer_len；
sa_std_multipart_builder_add_field `n>=5` 经
sa_cx_mp_add_field；
sa_std_multipart_builder_add_file `n>=9` 经
sa_cx_mp_add_file；
sa_std_multipart_builder_boundary `n>=4` 经
sa_cx_mp_builder_boundary；
sa_std_multipart_builder_content_type `n>=4` 经
sa_cx_mp_builder_content_type。
10 名单 helper value、无空引用、无条件引用、
无 status（无 sa_fr 真状态）。

红探针先行（基线 minim）：逐名 uncovered1/
`untagged|<名>||false|true`；http2 3 名同形
aligned291/families13/declared202/named219/
unnamed72/ref_edges1029，multipart 7 名同形
aligned282/families12/declared183/named199/
unnamed83/ref_edges1052。C md5
sa_std_http2_nghttp2_version_json
`a960df2990d273f2861339cab8e6bf79` 37705B、
sa_std_http2_sensitive_headers
`58e2abc1afd08cfce29cf0931ae66b05` 38997B、
sa_std_http2_status_json
`e9695a8cf622c0b1b247e7b38888c4db` 39173B、
sa_std_multipart_buffer_data
`1fedb9e999adfbe574af010624e186e2` 21378B、
sa_std_multipart_buffer_free
`db1af8170133d876813f488aee4d7ce0` 11084B、
sa_std_multipart_buffer_len
`7eee64e04f56fe392b43c0dc9384afe7` 11057B、
sa_std_multipart_builder_add_field
`a2ef354c1f874c10b465b0876376e4b8` 15646B、
sa_std_multipart_builder_add_file
`02d9df7d7d91b9a710a6e0cdd714de89` 16552B、
sa_std_multipart_builder_boundary
`8cb940554c674c65def2c7d468bd19bf` 39137B、
sa_std_multipart_builder_content_type
`2848157dc6b35d7aa90203334fb2551c` 39365B；
10 名合源 aligned347/uncovered1（仅
sa_std_http2_nghttp2_version_json 一条 untagged：
10 个 body 连续发射、细块记账只首个落 untagged 条，
如实登记不按 10 冒称）/families15/declared242/
named259/unnamed88/ref_edges1294，
C 59355B md5
`192fb66f4ccba4ac67de192994625444`。

补臂后：逐名 uncovered0，http2 3 名 aligned292/
families14/declared203/named220/unnamed72/
ref_edges1033，multipart 7 名 aligned283/
families13/declared184/named200/unnamed83
（ref_edges buffer_data/buffer_free/buffer_len
1056、builder_boundary/builder_content_type
1059、builder_add_field 1060、builder_add_file
1064），**C md5 逐名同基线**；合源
aligned357/uncovered0/families25/declared252/
named269/unnamed88/ref_edges1352，
**C md5 同基线**。
语义变化明示：10 名形状由 untagged 保守 root 转登记
extern_core root，生成字节不变。

pin 红验：blocklist208 7 检单独跑范围 2395-2401
7/0 全绿；对基线 emit_c（ec86ffd）同范围跑
3 过/4 红（merged10_family_covers、
merged10_decl_conditional、verdict_registration_only、
report_fields_byte_eq 4 个 pin 检 FAIL；
synthetic_shadow_uncut、accounting_identities、
escapes_independent 三个不变式检 ok）。
旧 pin 无需同步（a4 全绿，无计数漂移）。

## 验证读数

- hello md5 `c522e7de0392ba0f47aab8e55550d8fc` 35049B
  不变（fresh 复核）。
- 478 四模式语料：with C 363，四模式总量与段207 全同
  （escape 32390255 / default 17616826 / shrink_only
  17620004 / pool_only 32385693），**对段207
  corpus-after 字段 diffs 0、dual 差 0**（1452 份 md5，
  478 行逐行相等，corpus-after.jsonl 逐字节同）；
  fam_aligned 94606、uncovered 0、families 5922、
  declared 55099、ref_edges_source 457150、
  cp_candidates 10456=cp_fine、cp_coarse 0、
  cp_pooled 53、cp_replacements 267、straddle 363
  全同（corpus log 除 elapsed 外与段207 逐字同）。
- suite 分段（TMPDIR 落 `.tmp/stream208/tmpdir`，judge
  by failing names）：A 450+450+450+1373、B 426、
  tail 13，合计 **3162 检**（基线 3155 + pin208 新增
  7 = 3162 检，A4 含 7 名全 ok）。A2 一红
  emit_c core_http_client（已知 loopback 环境红），
  单独范围 533-533 重跑 1/0 绿恢复；其余分段全绿。
  日志 md5：a1 `9d453a81`、
  a2 `c927b9bb`、a3 `234c347d`、a4 `3ca66229`、
  b `c6cf2b7d`、tail `e8e34230`
  （a1/a3/b/tail 同段207）。
- 478 全扫（interp vs C）：原始 match343 / mismatch0 /
  emit_reject115 / match_stub5 / stub_surface3 /
  timeout12，silent0；单跑 30s 复核
  29755ec96b/cf492840ed/e4bc24474d/acfa451075/
  ad9bab9cfa 五例解决
  （interp/C rc0 stdout 同），
  有效口径 match348/timeout7，与段207 同。
  b035b476ae thr_sig interp 30s 仍 timeout、C rc8（已知）。
- registry：change_log 246->247（合并段只进一位），
  末条 stream208-merged10-arms ruling_relay 0（用户
  主会话放行、无 relay 号）type 改 entry_id -；
  entries/candidates/tombstones 23/0/18 不变，
  layers A=24 B=12 C=5 不变；evidence
  `known-fork-registry-stream208-evidence-20270101.jsonl`
  9 行；validate ok、generate/check-view ok、
  gate --expect 23,0,18 ok；registry_sha256
  `0ad54871e1f4d2b0607fffd38aa5fcc155c0111e49d4b2bb100c7dbed73bab3e`。

## 残留面（如实登记，不冒充全清）

1. core 名无 core_batch_refs 登记臂仍 379 名（本段盘点
   389 - 本批 10；含 process_ext 通用臂 16 名），语料外
   minim uncovered=1 形仍在，后续按用户放行小族合并
   每段约10名一批。
2. `family_span.fs_cut` 字段与分析侧 uncut 分支保留
   （段164 残留 1，shadow/cut 机制本身）。
3. 细块 refs 仍 span 词法标识符派生（段164 残留 2）。
4. 动态族 piece 名声明标识符匹配（段164 残留 3）。
5. report 退役字段恒 0 保留 JSON 形状（段164 残留 5）。
6. 47 类型差与本段正交，待 BEAR，未碰。
7. http2/multipart 本批10名登记已闭合。

## 未动

held（residual11/21/24/25、inventory166 opendir/
169 recvfrom、resweep99、SAB）未碰；默认流式未切
（仍 shadow）；未合并 ruili-c；未发 relay、
未改 processed.json/memory。staging 只落 `~/workspace` 内
（`.tmp/stream208/` 树内 scratch）。禁整 env/ps 探查已遵守，
凭证行未记录转发。只做这一段，未开下一段。
