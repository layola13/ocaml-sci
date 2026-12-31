# RESULT 段175 sa_str_* 10 名登记臂（2026-12-31）

依据：用户 2026-12-31 18:30 CST 主会话放行「放行段173
执行，后续小族合并成每段约10名一批」；本轮只收段175，
与 sa_string_*（20 名另族）分开不混。工作树
`~/workspace/ocaml-sci-panic-residual-design`，分支
`ruili-c-panic-residual-design`，基线头 `c636758`
（段174 RESULT，已推远端回读）。

## 提交链（本地，未推送，待主会话核推回读汇报）

| 提交 | 内容 |
|---|---|
| `3f0fc87` | DESIGN：盘点（无臂 710 名）、选族、红探针、字节不变证明 |
| `8620205` | 实现：`core_batch_refs` 加 10 臂（lib/emit_c.ml +32 行） |
| `5d9f31b` | pin：blocklist175 7 检，红验先行（基线 4 pin 红/实现后绿） |
| `c7b80d7` | registry change_log 213->214 + evidence 9 行 |
| 本文件 | RESULT |

每提交带 user release 2026-12-31 18:30 与段号。
`bin/main.ml`、`lib/compile.ml` 相对基线 diff0。改动
文件全清单：DESIGN 本段文件、`lib/emit_c.ml`、
`test/test_sci.ml`、`known-fork-registry.json`、
`known-fork-registry.md`、
`known-fork-registry-stream175-evidence-20261231.jsonl`、
`tools/known_fork_registry_harness.py`、本 RESULT。

## 盘点与选族

core_externs 1217 名，core_batch_refs 登记臂 507 名，
**无登记臂 710 名**（含 15 名
`sa_std_process_*_command_ext*` 通用臂本段不碰）：
478 语料 uncovered0 只是语料触发面，语料外无臂名
minim 仍 uncovered=1，残余面远未清。选完整小族
`sa_str_*` 全 10 名（is_ascii/eq_ignore_ascii_case/
utf8_char_count/utf8_validate/utf8_char_at/
utf8_char_at_byte/utf8_lossy_next/utf8_char_range_at/
trim_ascii_start_index/trim_ascii_end_len，
core_externs 与 string_externs 同列 10 名、无一已登记，
与 sa_string_* 20 名另族分开），单 helper value、
无 prelude、无 status 臂，helper
`sa_cx_st_is_ascii/eq_fold/utf8_count/utf8_validate/
utf8_char_at/utf8_char_at_byte/utf8_lossy_next/
utf8_char_range_at/trim_start/trim_end` 闭包已由
既有族承载；10 名不在 stream145 provider override
名单。本段后无臂残余 700 名（完工 fresh 盘点：
登记臂 517 名、core-简单臂 710 含 10 特殊臂，
残余 700）。

## 登记臂

`core_batch_refs` sa_growvec 臂后加 10 臂，guard 镜像
emit_core（58371-58390）：is_ascii/utf8_char_count/
utf8_validate/trim_ascii_start_index/
trim_ascii_end_len `n>=2`、eq_ignore_ascii_case/
utf8_char_at `n>=4`、utf8_char_at_byte/
utf8_lossy_next/utf8_char_range_at `n>=5`，各经
对应 `sa_cx_st_<短名>`。sa_str 全族 10 名至此全登记。

红探针先行（基线 minim）：逐名 uncovered1/
`untagged|sa_str_<名>||false|true`，10 名同形
aligned334/families13/declared245/named261/
unnamed73/ref_edges1345。C md5 is_ascii
`6cf80aeff3e455b53ba9b57d6d5c5b3f` 29940B、
eq_ignore_ascii_case `c75b151b4557c9e87965aeaca706ae07`
30449B、utf8_char_count
`49408aab4ae4ce98063a25a70db24945` 31126B、
utf8_validate `765fd92539bbddf33f5be800cf711e4c`
31093B、utf8_char_at `35aa7ed4da1923470dd36aa4b72134ea`
39475B、utf8_char_at_byte
`f28c27879e75dd61ee23f984b2ca03ca` 39650B、
utf8_lossy_next `bbf8257a98651a6ef4c4492eb28f3fb5`
40050B、utf8_char_range_at
`0b79e6255db418a430bd530d8e377fd0` 39728B、
trim_ascii_start_index
`f0e6c894522d928608a060e27efb3219` 30139B、
trim_ascii_end_len `863c3f39d2c8a34e385eef4def763b28`
30132B；10 名合源 aligned334/uncovered1（仅
is_ascii 一条 untagged：10 个 body 连续发射、细块
记账只首个落 untagged 条，如实登记不按 10 冒称）/
families13/declared245/named261/unnamed73/
ref_edges1345，C 48475B md5
`032591299866b5467a209ad42b19c8d1`。

补臂后：逐名 uncovered0、aligned335（10 名全）、
families14、declared246、named262、unnamed73、
ref_edges1350/1352/1350/1350/1352/1353/1353/1353/
1350/1350，**C md5 逐名同基线**；合源
aligned344/uncovered0/families23/declared255/
named271/unnamed73/ref_edges1408，**C md5 同基线**。
语义变化明示：10 名形状由 untagged 保守 root 转登记
extern_core root，生成字节不变。

pin 红验：blocklist175 7 检单独跑范围 2164-2170
7/0 全绿；对基线 emit_c（c636758）同范围跑
3 过/4 红（str10_family_covers、
str10_decl_conditional、verdict_registration_only、
report_fields_byte_eq 4 个 pin 检 FAIL；
synthetic_shadow_uncut、accounting_identities、
escapes_independent 三个不变式检 ok）。旧 pin 无一
需同步（suite 全段实测）。

## 验证读数

- hello md5 `c522e7de0392ba0f47aab8e55550d8fc` 35049B
  不变（fresh 复核）。
- 478 四模式语料：with C 363，四模式总量与段174 全同
  （escape 32390255 / default 17616826 / shrink_only
  17620004 / pool_only 32385693），**对段174
  corpus-after 字段 diffs 0、dual 差 0**；fam_aligned
  94606、uncovered 0、families 5922、declared 55099、
  ref_edges_source 457150、cp_candidates 10456=cp_fine、
  cp_coarse 0、cp_pooled 53、cp_replacements 267、
  straddle 363 全同（corpus log 除 elapsed 外与段174
  逐字同）。
- suite 分段（TMPDIR 落 `.tmp/stream175/tmpdir`，judge
  by failing names）：A 450+450+450+1142、B 426、
  tail 13，合计 **2931 passed / 0 failed / 0 skipped**
  （基线 2924 + pin175 新增 7 = 2931 检，A4 含 7 名
  全 ok）。无红名；环境红
  `emit_c core_http_client` 本轮 a2 过。日志 md5：
  a1 `9d453a81`、a2 `1ffaca1d`、a3 `234c347d`、
  a4 `c810913d`、b `c6cf2b7d`、tail `e8e34230`
  （a1/a2/a3/b/tail 同段174）。分段后
  test 文件已还原纯 pin 版，tracked 干净（仅既有
  untracked scratch）。
- 478 全扫（interp vs C）：match344 / mismatch0 /
  emit_reject115 / match_stub5 / stub_surface3 /
  timeout11，silent0；单跑 30s 复核
  29755ec96b/acfa451075/ad9bab9cfa/e4bc24474d 解决
  （interp/C rc0 stdout 同），有效口径
  match348/timeout7，与段174 同。
  b035b476ae thr_sig interp 30s 仍 timeout、C rc8（已知）。
- registry：change_log 213->214，末条
  stream175-str10-arms ruling_relay 0（用户主会话
  放行、无 relay 号）type 改 entry_id -；
  entries/candidates/tombstones 23/0/18 不变，
  layers A=24 B=12 C=5 不变；evidence
  `known-fork-registry-stream175-evidence-20261231.jsonl`
  9 行；validate ok、generate/check-view ok、
  gate --expect 23,0,18 ok；registry_sha256
  `400b83aa92bf3c7f0b389609f817a48071ef2a4ab06af95e8ef64cca4e005a1a`。

## 残留面（如实登记，不冒充全清）

1. core 名无 core_batch_refs 登记臂仍 700 名（本段盘点
   710 - 本族 10；含 process_ext 通用臂 15 名），语料外
   minim uncovered=1 形仍在，后续按用户放行小族合并
   每段约10名一批。
2. `family_span.fs_cut` 字段与分析侧 uncut 分支保留
   （段164 残留 1，shadow/cut 机制本身）。
3. 细块 refs 仍 span 词法标识符派生（段164 残留 2）。
4. 动态族 piece 名声明标识符匹配（段164 残留 3）。
5. report 退役字段恒 0 保留 JSON 形状（段164 残留 5）。
6. 47 类型差与本段正交，待 BEAR，未碰。
7. sa_str 全族 10 名登记已闭合。

## 未动

held（residual11/21/24/25、inventory166 opendir/
169 recvfrom、resweep99、SAB）未碰；默认流式未切
（仍 shadow）；未合并 ruili-c；未推送、未发 relay、
未改 processed.json/memory——完工后主会话核推回读
汇报。staging 只落 `~/workspace` 内
（`.tmp/stream175/` 树内 scratch）。禁整 env/ps 探查已遵守，
凭证行未记录转发。只做这一段，未开下一段。
