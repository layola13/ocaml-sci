# RESULT 段201 json 10 名登记臂（2027-01-01）

依据：用户 2026-12-31 18:30 CST 主会话放行「放行段173
执行，后续小族合并成每段约10名一批」；段200已完工推回读
（头 a238542、登记臂758、无臂残余459、suite3106/0、
478 mismatch0 有效 match348/timeout7、
change_log239、RESULT 219行）。本轮只收
段201（自盘点定族承 sa_json_writer_field_f64 之后
residual 字母序前 10 名，change_log 只进一位），
不发 relay、不开下一段。
工作树 `~/workspace/ocaml-sci-panic-residual-design`，
分支 `ruili-c-panic-residual-design`，基线头 `a238542`
（段200 RESULT，已推远端回读）。

## 提交链（本地五提交，本段推送回读见汇报）

| 提交 | 内容 |
|---|---|
| `85f788f` | DESIGN：盘点（无臂 459 名）、选族、红探针、字节不变证明 |
| `71b87b9` | 实现：`core_batch_refs` 加 10 臂（lib/emit_c.ml +52 行） |
| `c33d16d` | pin：blocklist201 7 检，红验先行（基线 4 pin 红/实现后绿；无旧 pin 计数同步需求） |
| `0052e73` | registry change_log 239->240 + evidence 9 行 |
| 本文件 | RESULT |

每提交带 user release 2026-12-31 18:30 与段号。
`bin/main.ml`、`lib/compile.ml` 相对基线 diff0。改动
文件全清单：DESIGN 本段文件、`lib/emit_c.ml`、
`test/test_sci.ml`、`known-fork-registry.json`、
`known-fork-registry.md`、
`known-fork-registry-stream201-evidence-20270101.jsonl`、
`tools/known_fork_registry_harness.py`、本 RESULT。

## 盘点与选族

core_externs 1217 名，core_batch_refs 登记臂 758 名
（简单臂743 + 特殊臂10 + ee_emit/push_f64/set_f64
条件臂3 + scanner_free/stream_free 三引用臂2），
**无登记臂 459 名**（含 process_ext 通用臂 16 名
本段不碰）：478 语料 uncovered0 只是语料触发面，
语料外无臂名 minim 仍 uncovered=1，残余面远未清。
选 residual 字母序前 10 名（承
sa_json_writer_field_bool 之后，跳过已登记特殊臂
sa_global_*/sa_fmt_f64*/ee_emit/push_f64/set_f64/
scanner_free/stream_free）：
sa_json_writer_field_f64（582 行）、
sa_json_writer_field_i64（583 行）、
sa_json_writer_field_node（583 行）、
sa_json_writer_field_null（584 行）、
sa_json_writer_field_string（584 行）、
sa_json_writer_finish（585 行）、
sa_json_writer_finish_buffer（585 行）、
sa_json_writer_free（586 行）、
sa_json_writer_new（586 行）、
sa_json_writer_object_field（587 行），
无一已登记、无一在 held 名单
（残余名单中无 opendir/recvfrom/readv/recvmsg
形名）。helper 闭包已由既有 json 族承载；
10 名均不在 stream145 provider/override 名单，
逐名带引号出现恰 3 处（core_externs/族名单/
emit_core）。
本段后无臂残余 449 名（完工 fresh 盘点：
登记臂 768 名 = 简单臂752 + 特殊臂10 +
ee_emit/push_f64/set_f64/field_f64 条件臂4 +
三引用臂2，core-简单臂 465 含特殊/条件/三引用
臂16，残余 449；其后首名
sa_json_writer_write_bool）。

## 登记臂

`core_batch_refs` sa_json_writer_field_bool 臂后加
10 臂，guard 镜像 emit_core
（sa_json_writer_field_f64 58608、
sa_json_writer_field_i64 58603、
sa_json_writer_field_node 58618、
sa_json_writer_field_null 58613、
sa_json_writer_field_string 58593、
sa_json_writer_finish 58623、
sa_json_writer_finish_buffer 58628、
sa_json_writer_free 58633、
sa_json_writer_new 58533、
sa_json_writer_object_field 58588，均为基线行号）：
sa_json_writer_field_f64 `n>=4` 经
sa_cx_json_writer_field，body float_p 3 故
param3 非 F64/F32 时条件引用 sa_f64（同段185
ee_emit/段196 push_f64/段198 set_f64 形；
无此引用实测 C -86B 且 body 调用未定义
sa_f64，首版单 helper 臂实测发现后修正，
DESIGN/实现本地未推时折回五提交链）；
sa_json_writer_field_i64 `n>=4` 经
sa_cx_json_writer_field；
sa_json_writer_field_node `n>=4` 经
sa_cx_json_writer_field；
sa_json_writer_field_null `n>=3` 经
sa_cx_json_writer_field；
sa_json_writer_field_string `n>=5` 经
sa_cx_json_writer_field；
sa_json_writer_finish `n>=2` 经
sa_cx_json_writer_finish；
sa_json_writer_finish_buffer `n>=1` 经
sa_cx_json_writer_finish_buffer；
sa_json_writer_free `n>=1` 经
sa_cx_json_writer_free；
sa_json_writer_new `n>=6` 经
sa_cx_json_writer_new；
sa_json_writer_object_field `n>=3` 经
sa_cx_json_writer_object_field。
9 名单 helper value + 1 条件臂、无空引用、
无 status（无 sa_fr 真状态）。

红探针先行（基线 minim）：逐名 uncovered1/
`untagged|<名>||false|true`；10 名同形
aligned331/families13/declared239/named256/
unnamed75/ref_edges1353。C md5
sa_json_writer_field_f64
`427b9b11dd6627322d14443ea9a6dc96` 44079B、
sa_json_writer_field_i64
`ac7201ad1242b5175a853d79d00c6feb` 43995B、
sa_json_writer_field_node
`778502b21e91207d10185eaf268829af` 43999B、
sa_json_writer_field_null
`eb4761b71deebdae3874bdb55d19af52` 43911B、
sa_json_writer_field_string
`38b0aa4eee8cd9c69d11c1fca8fb4892` 44090B、
sa_json_writer_finish
`4c34f52002772d0e694a00a3009dc8bf` 40323B、
sa_json_writer_finish_buffer
`bc79bf25ae683898142da2edd1d381d5` 13469B、
sa_json_writer_free
`e949d990b8a73929af7178d523598bc7` 11599B、
sa_json_writer_new
`f19a74ba8c69e9261f609fd7a8917663` 40225B、
sa_json_writer_object_field
`75ee142e80baf13b0a16dcc95098bcb9` 37645B；
10 名合源 aligned331/uncovered1（仅
sa_json_writer_field_f64 一条 untagged：10 个
body 连续发射、细块记账只首个落 untagged 条，
如实登记不按 10 冒称）/families13/declared239/
named256/unnamed75/ref_edges1353，
C 60562B md5
`451ec7b8c93d891d7dc2099b739b28c5`。

补臂后：逐名 uncovered0，aligned332/
families14/declared240/named257
（ref_edges field_f64/field_string 1361、
writer_new 1362、field_i64/field_node 1360、
field_null/object_field 1359、finish 1358、
finish_buffer/free 1357），
**C md5 逐名同基线**；合源
aligned341/uncovered0/families23/declared249/
named266/unnamed75/ref_edges1417，
**C md5 同基线**。
语义变化明示：10 名形状由 untagged 保守 root 转登记
extern_core root，生成字节不变。

pin 红验：blocklist201 7 检单独跑范围 2346-2352
7/0 全绿；对基线 emit_c（a238542）同范围跑
3 过/4 红（merged10_family_covers、
merged10_decl_conditional、verdict_registration_only、
report_fields_byte_eq 4 个 pin 检 FAIL；
synthetic_shadow_uncut、accounting_identities、
escapes_independent 三个不变式检 ok）。
旧 pin 无需同步（a4 全绿，无计数漂移）。

## 验证读数

- hello md5 `c522e7de0392ba0f47aab8e55550d8fc` 35049B
  不变（fresh 复核）。
- 478 四模式语料：with C 363，四模式总量与段200 全同
  （escape 32390255 / default 17616826 / shrink_only
  17620004 / pool_only 32385693），**对段200
  corpus-after 字段 diffs 0、dual 差 0**（1452 份 md5，
  478 行逐行相等，corpus-after.jsonl 逐字节同）；
  fam_aligned 94606、uncovered 0、families 5922、
  declared 55099、ref_edges_source 457150、
  cp_candidates 10456=cp_fine、cp_coarse 0、
  cp_pooled 53、cp_replacements 267、straddle 363
  全同（corpus log 除 elapsed 外与段200 逐字同）。
- suite 分段（TMPDIR 落 `.tmp/stream201/tmpdir`，judge
  by failing names）：A 450+450+450+1324、B 426、
  tail 13，合计 **3113 检**（基线 3106 + pin201 新增
  7 = 3113 检，A4 含 7 名全 ok），**3113 全绿**。
  日志 md5：a1 `9d453a81`、
  a2 `1ffaca1d`、a3 `234c347d`、a4 `19f2c60a`、
  b `c6cf2b7d`、tail `e8e34230`
  （a1/a2/a3/b/tail 同段200）。
- 478 全扫（interp vs C）：match344 / mismatch0 /
  emit_reject115 / match_stub5 / stub_surface3 /
  timeout11，silent0；单跑 30s 复核
  29755ec96b/acfa451075/ad9bab9cfa/e4bc24474d
  解决（interp/C rc0 stdout 同），有效口径
  match348/timeout7，与段200 同。
  b035b476ae thr_sig interp 30s 仍 timeout、C rc8（已知）。
- registry：change_log 239->240（合并段只进一位），
  末条 stream201-merged10-arms ruling_relay 0（用户
  主会话放行、无 relay 号）type 改 entry_id -；
  entries/candidates/tombstones 23/0/18 不变，
  layers A=24 B=12 C=5 不变；evidence
  `known-fork-registry-stream201-evidence-20270101.jsonl`
  9 行；validate ok、generate/check-view ok、
  gate --expect 23,0,18 ok；registry_sha256
  `31b2e98c04e09ce5a1de23aa2f10904da1554589491742e6453d989f0c1dda17`。

## 残留面（如实登记，不冒充全清）

1. core 名无 core_batch_refs 登记臂仍 449 名（本段盘点
   459 - 本批 10；含 process_ext 通用臂 16 名），语料外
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
（`.tmp/stream201/` 树内 scratch）。禁整 env/ps 探查已遵守，
凭证行未记录转发。只做这一段，未开下一段。
