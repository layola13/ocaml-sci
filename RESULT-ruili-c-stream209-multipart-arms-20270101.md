# RESULT 段209 multipart 10 名登记臂（2027-01-01）

依据：用户 2026-12-31 18:30 CST 主会话放行「放行段173
执行，后续小族合并成每段约10名一批」，2027-01-01 18:37
主会话确认维持约10名/段；muse relay112606 派段209；
段208已完工推回读（头
501e047de3630b13faa90176f164c0ba9213d7af、登记臂838、
无臂残余379、suite3162分段、478 mismatch0、
change_log247）。本轮只收段209
（自盘点定族承 sa_std_multipart_builder_finish 起
residual 字母序前 10 名，change_log 只进一位），
不发 relay、不开下一段。
工作树 `~/workspace/ocaml-sci-panic-residual-design`，
分支 `ruili-c-panic-residual-design`，基线头 `501e047`
（段208 RESULT，已推远端回读）。

## 提交链（本地五提交，本段推送回读见汇报）

| 提交 | 内容 |
|---|---|
| `720a74e` | DESIGN：盘点（无臂 379 名）、选族、红探针、字节不变证明 |
| `0563cc4` | 实现：`core_batch_refs` 加 10 臂（lib/emit_c.ml +42 行） |
| `621ffc2` | pin：blocklist209 7 检，红验先行（基线 4 pin 红/实现后绿；旧 pin blocklist111 计数同步，见下） |
| `a03bfae` | registry change_log 247->248 + evidence 9 行 |
| 本文件 | RESULT |

每提交带 user release 2026-12-31 18:30 与段号。
`bin/main.ml`、`lib/compile.ml` 相对基线 diff0。改动
文件全清单：DESIGN 本段文件、`lib/emit_c.ml`、
`test/test_sci.ml`、`known-fork-registry.json`、
`known-fork-registry.md`、
`known-fork-registry-stream209-evidence-20270101.jsonl`、
`tools/known_fork_registry_harness.py`、本 RESULT。

## 盘点与选族

core_externs 1217 名，core_batch_refs 登记臂 838 名
（简单臂821 + 特殊臂10 + ee_emit/push_f64/set_f64/
field_f64/write_f64 条件臂5 + 三引用臂2），
**无登记臂 379 名**（含 process_ext 通用臂 16 名
本段不碰）：478 语料 uncovered0 只是语料触发面，
语料外无臂名 minim 仍 uncovered=1，残余面远未清。
选 residual 字母序前 10 名（承
sa_std_multipart_builder_content_type 之后，跳过
已登记特殊/条件/三引用臂）：
sa_std_multipart_builder_finish（525 行）、
sa_std_multipart_builder_free（520 行）、
sa_std_multipart_builder_new（519 行）、
sa_std_multipart_count（513 行）、
sa_std_multipart_free（512 行）、
sa_std_multipart_parse（511 行）、
sa_std_multipart_part_body（518 行）、
sa_std_multipart_part_content_type（516 行）、
sa_std_multipart_part_filename（515 行）、
sa_std_multipart_part_header（517 行），
无一已登记、无一在 held 名单
（残余名单中无 opendir/recvfrom/readv/recvmsg
形名）。helper 闭包已由既有 probe 族承载；
10 名均不在 stream145 provider/override 名单，
逐名带引号出现恰 3 处（core_externs/probe_externs/
emit_core）。
本段后无臂残余 369 名（完工 fresh 盘点：
登记臂 848 名 = 简单臂831 + 特殊臂10 +
ee_emit/push_f64/set_f64/field_f64/write_f64
条件臂5 + 三引用臂2，core-简单臂 386 含特殊/
条件/三引用臂17，残余 369；其后首名
sa_std_multipart_part_name）。

## 登记臂

`core_batch_refs`
sa_std_multipart_builder_content_type 臂后加
10 臂，guard 镜像 emit_core
（sa_std_multipart_builder_finish 58635、
sa_std_multipart_builder_free 58609、
sa_std_multipart_builder_new 58607、
sa_std_multipart_count 58578、
sa_std_multipart_free 58576、
sa_std_multipart_parse 58571、
sa_std_multipart_part_body 58602、
sa_std_multipart_part_content_type 58590、
sa_std_multipart_part_filename 58585、
sa_std_multipart_part_header 58595，
均为基线行号）：
sa_std_multipart_builder_finish `n>=2` 经
sa_cx_mp_builder_finish；
sa_std_multipart_builder_free `n>=1` 经
sa_cx_mp_builder_free；
sa_std_multipart_builder_new `n>=1` 经
sa_cx_mp_builder_new；
sa_std_multipart_count `n>=1` 经
sa_cx_mp_count；
sa_std_multipart_free `n>=1` 经
sa_cx_mp_free_doc；
sa_std_multipart_parse `n>=5` 经
sa_cx_mp_parse；
sa_std_multipart_part_body `n>=4` 经
sa_cx_mp_part_body；
sa_std_multipart_part_content_type `n>=5` 经
sa_cx_mp_part_field；
sa_std_multipart_part_filename `n>=5` 经
sa_cx_mp_part_field；
sa_std_multipart_part_header `n>=7` 经
sa_cx_mp_part_header。
10 名单 helper value、无空引用、无条件引用、
无 status（无 sa_fr 真状态）。

红探针先行（基线 minim）：逐名 uncovered1/
`untagged|<名>||false|true`；10 名同形
aligned282/families12/declared183/named199/
unnamed83/ref_edges1052。C md5
sa_std_multipart_builder_finish
`233f92b22f439347fd17fc008376ca0c` 39513B、
sa_std_multipart_builder_free
`0bc3dcb436302c0b9a87072649ea9d0b` 11133B、
sa_std_multipart_builder_new
`0eed25c3335b83afc40f3f3fb8877461` 38963B、
sa_std_multipart_count
`96edd697f976753de32741d1c909f745` 11030B、
sa_std_multipart_free
`74bcdedae459d4cdd84905f5e9989ccc` 11057B、
sa_std_multipart_parse
`a39d67af2157b0f501893f3e94a808e4` 47847B、
sa_std_multipart_part_body
`6bdf3dd2d902eae3a0c7b0528919a472` 45408B、
sa_std_multipart_part_content_type
`e50c1df9debe451e476bd45499e32083` 39989B、
sa_std_multipart_part_filename
`a95f5d973aef37a28f818157fc5ab6bc` 39977B、
sa_std_multipart_part_header
`a9bb36ff1fb92141c6b835ccf1afceb5` 42443B；
10 名合源 aligned282/uncovered1（仅
sa_std_multipart_builder_finish 一条 untagged：
10 个 body 连续发射、细块记账只首个落 untagged 条，
如实登记不按 10 冒称）/families12/declared183/
named199/unnamed83/ref_edges1052，
C 65190B md5
`72f224f8d8ca41202f8a9f1ca85d5fd0`。

补臂后：逐名 uncovered0，10 名 aligned283/
families13/declared184/named200/unnamed83
（ref_edges builder_free/builder_new/count/free
1056、builder_finish 1057、part_body 1059、
parse/part_content_type/part_filename 1060、
part_header 1062），**C md5 逐名同基线**；合源
aligned292/uncovered0/families22/declared193/
named209/unnamed83/ref_edges1114，
**C md5 同基线**。
语义变化明示：10 名形状由 untagged 保守 root 转登记
extern_core root，生成字节不变。

pin 红验：blocklist209 7 检单独跑范围 2402-2408
7/0 全绿；对基线 emit_c（501e047）同范围跑
3 过/4 红（merged10_family_covers、
merged10_decl_conditional、verdict_registration_only、
report_fields_byte_eq 4 个 pin 检 FAIL；
synthetic_shadow_uncut、accounting_identities、
escapes_independent 三个不变式检 ok）。
旧 pin 计数同步明示：blocklist111 源含本批名
sa_std_multipart_free，A4 首跑 2 红
（fs_nh_std_family_covers、
report_fs_nh_std_fields_byte_eq），计数
aligned 826->827、uncovered 1->0、
named 494->495、fine_derived 1->0 同步进 pin
提交，A4 重跑 1380/0 全绿。

## 验证读数

- hello md5 `c522e7de0392ba0f47aab8e55550d8fc` 35049B
  不变（fresh 复核）。
- 478 四模式语料：with C 363，四模式总量与段208 全同
  （escape 32390255 / default 17616826 / shrink_only
  17620004 / pool_only 32385693），**对段208
  corpus-after 字段 diffs 0、dual 差 0**（1452 份 md5，
  478 行逐行相等，corpus-after.jsonl 逐字节同）；
  fam_aligned 94606、uncovered 0、families 5922、
  declared 55099、ref_edges_source 457150、
  cp_candidates 10456=cp_fine、cp_coarse 0、
  cp_pooled 53、cp_replacements 267、straddle 363
  全同（corpus log 除 elapsed 外与段208 逐字同）。
- suite 分段（TMPDIR 落 `.tmp/stream209/tmpdir`，judge
  by failing names）：A 450+450+450+1380、B 426、
  tail 13，合计 **3169 检**（基线 3162 + pin209 新增
  7 = 3169 检，A4 含 7 名全 ok）。A2 一红
  emit_c core_http_client_sse（loopback 环境红形），
  单独范围 535-535 重跑 1/0 绿恢复；A4 首跑
  blocklist111 2 红为旧 pin 计数漂移（上同步后
  重跑全绿）；其余分段全绿。
  日志 md5：a1 `9d453a81`、
  a2 `2972a148`、a3 `234c347d`、a4 `b93871d9`、
  b `c6cf2b7d`、tail `e8e34230`
  （a1/a3/b/tail 同段208）。
- 478 全扫（interp vs C）：原始 match345 / mismatch0 /
  emit_reject115 / match_stub5 / stub_surface3 /
  timeout10，silent0；单跑 30s 复核
  e4bc24474d/acfa451075/ad9bab9cfa 三例解决
  （interp/C rc0 stdout 同；29755ec96b/cf492840ed
  本轮原始即 match），
  有效口径 match348/timeout7，与段208 同。
  b035b476ae thr_sig interp 30s 仍 timeout、C rc8（已知）。
- registry：change_log 247->248（合并段只进一位），
  末条 stream209-merged10-arms ruling_relay 0（用户
  主会话放行、无 relay 号）type 改 entry_id -；
  entries/candidates/tombstones 23/0/18 不变，
  layers A=24 B=12 C=5 不变；evidence
  `known-fork-registry-stream209-evidence-20270101.jsonl`
  9 行；validate ok、generate/check-view ok、
  gate --expect 23,0,18 ok；registry_sha256
  `9c2864019b6db84b78db6b572a0ed6bb61298dfbc9205148b0fff6c3866b62c0`。

## 残留面（如实登记，不冒充全清）

1. core 名无 core_batch_refs 登记臂仍 369 名（本段盘点
   379 - 本批 10；含 process_ext 通用臂 16 名），语料外
   minim uncovered=1 形仍在，后续按用户放行小族合并
   每段约10名一批。
2. `family_span.fs_cut` 字段与分析侧 uncut 分支保留
   （段164 残留 1，shadow/cut 机制本身）。
3. 细块 refs 仍 span 词法标识符派生（段164 残留 2）。
4. 动态族 piece 名声明标识符匹配（段164 残留 3）。
5. report 退役字段恒 0 保留 JSON 形状（段164 残留 5）。
6. 47 类型差与本段正交，待 BEAR，未碰。
7. multipart 本批10名登记已闭合。

## 未动

held（residual11/21/24/25、inventory166 opendir/
169 recvfrom、resweep99、SAB）未碰；默认流式未切
（仍 shadow）；未合并 ruili-c；未发 relay、
未改 processed.json/memory。staging 只落 `~/workspace` 内
（`.tmp/stream209/` 树内 scratch）。禁整 env/ps 探查已遵守，
凭证行未记录转发。只做这一段，未开下一段。
