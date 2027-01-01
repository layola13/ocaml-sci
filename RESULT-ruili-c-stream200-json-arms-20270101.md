# RESULT 段200 json 10 名登记臂（2027-01-01）

依据：用户 2026-12-31 18:30 CST 主会话放行「放行段173
执行，后续小族合并成每段约10名一批」；段199已完工推回读
（头 7d867df、登记臂748、无臂残余469、suite3099分段
3098过1红 core_http_client loopback 基线复现判环境性、
478 mismatch0 有效 match348/timeout7、
change_log238、RESULT 220行）。本轮只收
段200（自盘点定族承 sa_json_stream_next 之后
residual 字母序前 10 名，change_log 只进一位），
不发 relay、不开下一段。
工作树 `~/workspace/ocaml-sci-panic-residual-design`，
分支 `ruili-c-panic-residual-design`，基线头 `7d867df`
（段199 RESULT，已推远端回读）。

## 提交链（本地五提交，本段推送回读见汇报）

| 提交 | 内容 |
|---|---|
| `6521511` | DESIGN：盘点（无臂 469 名）、选族、红探针、字节不变证明 |
| `bc73bba` | 实现：`core_batch_refs` 加 10 臂（lib/emit_c.ml +41 行） |
| `5c80ed3` | pin：blocklist200 7 检，红验先行（基线 4 pin 红/实现后绿；无旧 pin 计数同步需求） |
| `40b1344` | registry change_log 238->239 + evidence 9 行 |
| 本文件 | RESULT |

每提交带 user release 2026-12-31 18:30 与段号。
`bin/main.ml`、`lib/compile.ml` 相对基线 diff0。改动
文件全清单：DESIGN 本段文件、`lib/emit_c.ml`、
`test/test_sci.ml`、`known-fork-registry.json`、
`known-fork-registry.md`、
`known-fork-registry-stream200-evidence-20270101.jsonl`、
`tools/known_fork_registry_harness.py`、本 RESULT。

## 盘点与选族

core_externs 1217 名，core_batch_refs 登记臂 748 名
（简单臂733 + 特殊臂10 + ee_emit/push_f64/set_f64
条件臂3 + scanner_free/stream_free 三引用臂2），
**无登记臂 469 名**（含 process_ext 通用臂 16 名
本段不碰）：478 语料 uncovered0 只是语料触发面，
语料外无臂名 minim 仍 uncovered=1，残余面远未清。
选 residual 字母序前 10 名（承
sa_json_stream_new 之后，跳过已登记特殊臂
sa_global_*/sa_fmt_f64*/ee_emit/push_f64/set_f64/
scanner_free/stream_free）：
sa_json_stream_next（578 行）、
sa_json_string_len（578 行）、
sa_json_string_ptr（578 行）、
sa_json_stringify（579 行）、
sa_json_value_count（579 行）、
sa_json_writer_begin_array（580 行）、
sa_json_writer_begin_object（580 行）、
sa_json_writer_end_array（581 行）、
sa_json_writer_end_object（581 行）、
sa_json_writer_field_bool（582 行），
无一已登记、无一在 held 名单
（残余名单中无 opendir/recvfrom/readv/recvmsg
形名）。helper 闭包已由既有 json 族承载；
10 名均不在 stream145 provider/override 名单，
逐名带引号出现恰 3 处（core_externs/族名单/
emit_core）。
本段后无臂残余 459 名（完工 fresh 盘点：
登记臂 758 名 = 简单臂743 + 特殊臂10 +
ee_emit/push_f64/set_f64 条件臂3 + 三引用臂2，
core-简单臂 474 含特殊/条件/三引用臂15，
残余 459；其后首名 sa_json_writer_field_f64）。

## 登记臂

`core_batch_refs` sa_json_stream_new 臂后加
10 臂，guard 镜像 emit_core
（sa_json_stream_next 58627、
sa_json_string_len 58457、
sa_json_string_ptr 58452、
sa_json_stringify 58472、
sa_json_value_count 58462、
sa_json_writer_begin_array 58502、
sa_json_writer_begin_object 58497、
sa_json_writer_end_array 58542、
sa_json_writer_end_object 58537、
sa_json_writer_field_bool 58557，均为基线行号）：
sa_json_stream_next `n>=1` 经 sa_cx_json_stream_next；
sa_json_string_len `n>=1` 经
sa_cx_json_string_len；
sa_json_string_ptr `n>=1` 经
sa_cx_json_string_ptr；
sa_json_stringify `n>=2` 经
sa_cx_json_stringify_node；
sa_json_value_count `n>=2` 经
sa_cx_json_value_count；
sa_json_writer_begin_array `n>=1` 经
sa_cx_json_writer_write；
sa_json_writer_begin_object `n>=1` 经
sa_cx_json_writer_write；
sa_json_writer_end_array `n>=1` 经
sa_cx_json_writer_end；
sa_json_writer_end_object `n>=1` 经
sa_cx_json_writer_end；
sa_json_writer_field_bool `n>=4` 经
sa_cx_json_writer_field。
10 名单 helper value、无空引用、
无条件引用、无 status（无 sa_fr 真状态）。

红探针先行（基线 minim）：逐名 uncovered1/
`untagged|<名>||false|true`；10 名同形
aligned331/families13/declared239/named256/
unnamed75/ref_edges1353。C md5
sa_json_stream_next
`03467fa1e796b7277afdc81672d5a0ea` 19589B、
sa_json_string_len
`ee3502f0661ac698486ce58bc4e3cad1` 11735B、
sa_json_string_ptr
`9f902ec3bd84abd36c339d3fb2c9f443` 22024B、
sa_json_stringify
`6fee426f1b2507d53031aa30bf28fc01` 46297B、
sa_json_value_count
`e321e109bf8bb9448e2ae201b24bdf6a` 38675B、
sa_json_writer_begin_array
`e27c9e5e564882170bb63f3e5cf4e32c` 43762B、
sa_json_writer_begin_object
`8db77158857e6ae144352cd0e7afc34f` 43765B、
sa_json_writer_end_array
`a6e4c16dc8043d51b192a9f44542b822` 13089B、
sa_json_writer_end_object
`f0cdde2be9063055d453b5ff1f16bd53` 13092B、
sa_json_writer_field_bool
`97c9b8aaee3eed25a734e561fd8603d8` 43998B；
10 名合源 aligned331/uncovered1（仅
sa_json_stream_next 一条 untagged：10 个
body 连续发射、细块记账只首个落 untagged 条，
如实登记不按 10 冒称）/families13/declared239/
named256/unnamed75/ref_edges1353，
C 76294B md5
`ebe2ca6d0b63dada4810d06291c3ae29`。

补臂后：逐名 uncovered0，aligned332/
families14/declared240/named257
（ref_edges stringify/value_count 1358、
writer_field_bool 1360、其余 1357），
**C md5 逐名同基线**；合源
aligned341/uncovered0/families23/declared249/
named266/unnamed75/ref_edges1398，
**C md5 同基线**。
语义变化明示：10 名形状由 untagged 保守 root 转登记
extern_core root，生成字节不变。

pin 红验：blocklist200 7 检单独跑范围 2339-2345
7/0 全绿；对基线 emit_c（7d867df）同范围跑
3 过/4 红（merged10_family_covers、
merged10_decl_conditional、verdict_registration_only、
report_fields_byte_eq 4 个 pin 检 FAIL；
synthetic_shadow_uncut、accounting_identities、
escapes_independent 三个不变式检 ok）。
旧 pin 无需同步（a4 全绿，无计数漂移）。

## 验证读数

- hello md5 `c522e7de0392ba0f47aab8e55550d8fc` 35049B
  不变（fresh 复核）。
- 478 四模式语料：with C 363，四模式总量与段199 全同
  （escape 32390255 / default 17616826 / shrink_only
  17620004 / pool_only 32385693），**对段199
  corpus-after 字段 diffs 0、dual 差 0**（1452 份 md5，
  478 行逐行相等，corpus-after.jsonl 逐字节同）；
  fam_aligned 94606、uncovered 0、families 5922、
  declared 55099、ref_edges_source 457150、
  cp_candidates 10456=cp_fine、cp_coarse 0、
  cp_pooled 53、cp_replacements 267、straddle 363
  全同（corpus log 除 elapsed 外与段199 逐字同）。
- suite 分段（TMPDIR 落 `.tmp/stream200/tmpdir`，judge
  by failing names）：A 450+450+450+1317、B 426、
  tail 13，合计 **3106 检**（基线 3099 + pin200 新增
  7 = 3106 检，A4 含 7 名全 ok），**3106 全绿**
  （段199 环境红 emit_c core_http_client loopback
  本轮 a2 通过；a3 首跑被 runtime 重启中断、
  test 变体已恢复后单独重跑绿，如实登记）。
  日志 md5：a1 `9d453a81`、
  a2 `1ffaca1d`、a3 `234c347d`、a4 `3b6f93f2`、
  b `c6cf2b7d`、tail `e8e34230`
  （a1/a3/b/tail 同段199）。
- 478 全扫（interp vs C）：match345 / mismatch0 /
  emit_reject115 / match_stub5 / stub_surface3 /
  timeout10，silent0；单跑 30s 复核
  acfa451075/ad9bab9cfa/e4bc24474d
  解决（interp/C rc0 stdout 同），有效口径
  match348/timeout7，与段199 同。
  b035b476ae thr_sig interp 30s 仍 timeout、C rc8（已知）。
- registry：change_log 238->239（合并段只进一位），
  末条 stream200-merged10-arms ruling_relay 0（用户
  主会话放行、无 relay 号）type 改 entry_id -；
  entries/candidates/tombstones 23/0/18 不变，
  layers A=24 B=12 C=5 不变；evidence
  `known-fork-registry-stream200-evidence-20270101.jsonl`
  9 行；validate ok、generate/check-view ok、
  gate --expect 23,0,18 ok；registry_sha256
  `4bbbe3a81784bdbfafbecc91e203fd9f9593f942ec1adaddb93b0bd26eec088d`。

## 残留面（如实登记，不冒充全清）

1. core 名无 core_batch_refs 登记臂仍 459 名（本段盘点
   469 - 本批 10；含 process_ext 通用臂 16 名），语料外
   minim uncovered=1 形仍在，后续按用户放行小族合并
   每段约10名一批。
2. `family_span.fs_cut` 字段与分析侧 uncut 分支保留
   （段164 残留 1，shadow/cut 机制本身）。
3. 细块 refs 仍 span 词法标识符派生（段164 残留 2）。
4. 动态族 piece 名声明标识符匹配（段164 残留 3）。
5. report 退役字段恒 0 保留 JSON 形状（段164 残留 5）。
6. 47 类型差与本段正交，待 BEAR，未碰。
7. json 本批10名登记已闭合。

## 未动

held（residual11/21/24/25、inventory166 opendir/
169 recvfrom、resweep99、SAB）未碰；默认流式未切
（仍 shadow）；未合并 ruili-c；未发 relay、
未改 processed.json/memory。staging 只落 `~/workspace` 内
（`.tmp/stream200/` 树内 scratch）。禁整 env/ps 探查已遵守，
凭证行未记录转发。只做这一段，未开下一段。
