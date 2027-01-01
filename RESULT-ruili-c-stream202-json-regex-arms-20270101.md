# RESULT 段202 json/regex 10 名登记臂（2027-01-01）

依据：用户 2026-12-31 18:30 CST 主会话放行「放行段173
执行，后续小族合并成每段约10名一批」；段201已完工推回读
（头 3203ce0、登记臂768、无臂残余449、suite3113分段全绿、
478 mismatch0、change_log240、RESULT 224行）。本轮只收
段202（自盘点定族承 sa_json_writer_write_bool 之后
residual 字母序前 10 名，change_log 只进一位），
不发 relay、不开下一段。
工作树 `~/workspace/ocaml-sci-panic-residual-design`，
分支 `ruili-c-panic-residual-design`，基线头 `3203ce0`
（段201 RESULT，已推远端回读）。

## 提交链（本地五提交，本段推送回读见汇报）

| 提交 | 内容 |
|---|---|
| `f96bd6d` | DESIGN：盘点（无臂 449 名）、选族、红探针、字节不变证明 |
| `7027381` | 实现：`core_batch_refs` 加 10 臂（lib/emit_c.ml +51 行） |
| `67d41d9` | pin：blocklist202 7 检，红验先行（基线 4 pin 红/实现后绿；无旧 pin 计数同步需求） |
| `e6344db` | registry change_log 240->241 + evidence 9 行 |
| 本文件 | RESULT |

每提交带 user release 2026-12-31 18:30 与段号。
`bin/main.ml`、`lib/compile.ml` 相对基线 diff0。改动
文件全清单：DESIGN 本段文件、`lib/emit_c.ml`、
`test/test_sci.ml`、`known-fork-registry.json`、
`known-fork-registry.md`、
`known-fork-registry-stream202-evidence-20270101.jsonl`、
`tools/known_fork_registry_harness.py`、本 RESULT。

## 盘点与选族

core_externs 1217 名，core_batch_refs 登记臂 768 名
（简单臂752 + 特殊臂10 + ee_emit/push_f64/set_f64/
field_f64 条件臂4 + 三引用臂2），
**无登记臂 449 名**（含 process_ext 通用臂 16 名
本段不碰）：478 语料 uncovered0 只是语料触发面，
语料外无臂名 minim 仍 uncovered=1，残余面远未清。
选 residual 字母序前 10 名（承
sa_json_writer_object_field 之后，跳过已登记特殊/
条件/三引用臂）：
sa_json_writer_write_bool（587 行）、
sa_json_writer_write_f64（588 行）、
sa_json_writer_write_i64（588 行）、
sa_json_writer_write_node（589 行）、
sa_json_writer_write_null（589 行）、
sa_json_writer_write_string（590 行）、
sa_regex_buffer_data（548 行）、
sa_regex_buffer_free（550 行）、
sa_regex_buffer_len（549 行）、
sa_regex_compile（534 行），
无一已登记、无一在 held 名单
（残余名单中无 opendir/recvfrom/readv/recvmsg
形名）。helper 闭包已由既有 json/regex 族承载；
10 名均不在 stream145 provider/override 名单，
逐名带引号出现恰 3 处（core_externs/族名单/
emit_core）。
本段后无臂残余 439 名（完工 fresh 盘点：
登记臂 778 名 = 简单臂761 + 特殊臂10 +
ee_emit/push_f64/set_f64/field_f64/write_f64
条件臂5 + 三引用臂2，core-简单臂 456 含特殊/
条件/三引用臂17，残余 439；其后首名
sa_regex_free）。

## 登记臂

`core_batch_refs` sa_json_writer_object_field 臂后加
10 臂，guard 镜像 emit_core
（sa_json_writer_write_bool 58600、
sa_json_writer_write_f64 58610、
sa_json_writer_write_i64 58605、
sa_json_writer_write_node 58625、
sa_json_writer_write_null 58620、
sa_json_writer_write_string 58615、
sa_regex_buffer_data 58391、
sa_regex_buffer_free 58395、
sa_regex_buffer_len 58393、
sa_regex_compile 58336，均为基线行号）：
sa_json_writer_write_bool `n>=2` 经
sa_cx_json_writer_write；
sa_json_writer_write_f64 `n>=2` 经
sa_cx_json_writer_write，body float_p 1 故
param1 非 F64/F32 时条件引用 sa_f64（同段185
ee_emit/段196 push_f64/段198 set_f64/段201
field_f64 形）；
sa_json_writer_write_i64 `n>=2` 经
sa_cx_json_writer_write；
sa_json_writer_write_node `n>=2` 经
sa_cx_json_writer_write；
sa_json_writer_write_null `n>=1` 经
sa_cx_json_writer_write；
sa_json_writer_write_string `n>=3` 经
sa_cx_json_writer_write；
sa_regex_buffer_data `n>=1` 经
sa_cx_rx_buffer_data；
sa_regex_buffer_free `n>=1` 经
sa_cx_rx_free_buffer；
sa_regex_buffer_len `n>=1` 经
sa_cx_rx_buffer_len；
sa_regex_compile `n>=3` 经
sa_cx_rx_compile。
9 名单 helper value + 1 条件臂、无空引用、
无 status（无 sa_fr 真状态）。

红探针先行（基线 minim）：逐名 uncovered1/
`untagged|<名>||false|true`；json 六名同形
aligned331/families13/declared239/named256/
unnamed75/ref_edges1353，regex 四名同形
aligned319/families12/declared220/named238/
unnamed81/ref_edges1699。C md5
sa_json_writer_write_bool
`bdcda1745c0197e261408130712fe2ff` 43846B、
sa_json_writer_write_f64
`a9aa6344078c5bd285fc13968760a23f` 43927B、
sa_json_writer_write_i64
`73b3d6772b54183e181874bc9715267d` 43843B、
sa_json_writer_write_node
`3eb51c82bd69dfbf56fe692466ea8f84` 43847B、
sa_json_writer_write_null
`1d00733c79106f3cb0e3ab0e3b88d4ad` 43759B、
sa_json_writer_write_string
`b948a575a027b5534a8c9894ac6faff7` 43938B、
sa_regex_buffer_data
`f05fa3a3315728ff504181e7a43095a6` 23138B、
sa_regex_buffer_free
`606fc9b4a71dd2899f49b64b30dbcd92` 12844B、
sa_regex_buffer_len
`199c763a98fa4f9632e86bf553966113` 12817B、
sa_regex_compile
`0a8ac916e5d2e2737b2edbedcfc68094` 50605B；
10 名合源 aligned422/uncovered1（仅
sa_json_writer_write_bool 一条 untagged：10 个
body 连续发射、细块记账只首个落 untagged 条，
如实登记不按 10 冒称）/families14/declared314/
named333/unnamed89/ref_edges2260，
C 78052B md5
`3e0125a5c0d7a7bb3dc740a6940ebeef`。

补臂后：逐名 uncovered0，json 六名 aligned332/
families14/declared240/named257
（ref_edges write_bool/write_i64/write_node 1358、
write_f64/write_string 1359、write_null 1357），
regex 四名 aligned320/families13/declared221/
named239（ref_edges buffer_data/buffer_free/
buffer_len 1703、compile 1705），
**C md5 逐名同基线**；合源
aligned432/uncovered0/families24/declared324/
named343/unnamed89/ref_edges2309，
**C md5 同基线**。
语义变化明示：10 名形状由 untagged 保守 root 转登记
extern_core root，生成字节不变。

pin 红验：blocklist202 7 检单独跑范围 2353-2359
7/0 全绿；对基线 emit_c（3203ce0）同范围跑
3 过/4 红（merged10_family_covers、
merged10_decl_conditional、verdict_registration_only、
report_fields_byte_eq 4 个 pin 检 FAIL；
synthetic_shadow_uncut、accounting_identities、
escapes_independent 三个不变式检 ok）。
旧 pin 无需同步（a4 全绿，无计数漂移）。

## 验证读数

- hello md5 `c522e7de0392ba0f47aab8e55550d8fc` 35049B
  不变（fresh 复核）。
- 478 四模式语料：with C 363，四模式总量与段201 全同
  （escape 32390255 / default 17616826 / shrink_only
  17620004 / pool_only 32385693），**对段201
  corpus-after 字段 diffs 0、dual 差 0**（1452 份 md5，
  478 行逐行相等，corpus-after.jsonl 逐字节同）；
  fam_aligned 94606、uncovered 0、families 5922、
  declared 55099、ref_edges_source 457150、
  cp_candidates 10456=cp_fine、cp_coarse 0、
  cp_pooled 53、cp_replacements 267、straddle 363
  全同（corpus log 除 elapsed 外与段201 逐字同）。
- suite 分段（TMPDIR 落 `.tmp/stream202/tmpdir`，judge
  by failing names）：A 450+450+450+1331、B 426、
  tail 13，合计 **3120 检**（基线 3113 + pin202 新增
  7 = 3120 检，A4 含 7 名全 ok），**3120 全绿**。
  日志 md5：a1 `9d453a81`、
  a2 `1ffaca1d`、a3 `234c347d`、a4 `2c032ff9`、
  b `c6cf2b7d`、tail `e8e34230`
  （a1/a2/a3/b/tail 同段201）。
- 478 全扫（interp vs C）：原始 match345 / mismatch0 /
  emit_reject115 / match_stub5 / stub_surface3 /
  timeout10，silent0；单跑 30s 复核
  acfa451075/ad9bab9cfa/e4bc24474d
  解决（interp/C rc0 stdout 同；29755ec96b 本轮
  全扫内已 match），有效口径
  match348/timeout7，与段201 同。
  b035b476ae thr_sig interp 30s 仍 timeout、C rc8（已知）。
- registry：change_log 240->241（合并段只进一位），
  末条 stream202-merged10-arms ruling_relay 0（用户
  主会话放行、无 relay 号）type 改 entry_id -；
  entries/candidates/tombstones 23/0/18 不变，
  layers A=24 B=12 C=5 不变；evidence
  `known-fork-registry-stream202-evidence-20270101.jsonl`
  9 行；validate ok、generate/check-view ok、
  gate --expect 23,0,18 ok；registry_sha256
  `c0c3426c22baf657af1f20a840ff4c02dd3b6b8bfb5d7873d578cfa6d68496d5`。

## 残留面（如实登记，不冒充全清）

1. core 名无 core_batch_refs 登记臂仍 439 名（本段盘点
   449 - 本批 10；含 process_ext 通用臂 16 名），语料外
   minim uncovered=1 形仍在，后续按用户放行小族合并
   每段约10名一批。
2. `family_span.fs_cut` 字段与分析侧 uncut 分支保留
   （段164 残留 1，shadow/cut 机制本身）。
3. 细块 refs 仍 span 词法标识符派生（段164 残留 2）。
4. 动态族 piece 名声明标识符匹配（段164 残留 3）。
5. report 退役字段恒 0 保留 JSON 形状（段164 残留 5）。
6. 47 类型差与本段正交，待 BEAR，未碰。
7. json/regex 本批10名登记已闭合。

## 未动

held（residual11/21/24/25、inventory166 opendir/
169 recvfrom、resweep99、SAB）未碰；默认流式未切
（仍 shadow）；未合并 ruili-c；未发 relay、
未改 processed.json/memory。staging 只落 `~/workspace` 内
（`.tmp/stream202/` 树内 scratch）。禁整 env/ps 探查已遵守，
凭证行未记录转发。只做这一段，未开下一段。
