# RESULT 段198 json 10 名登记臂（2027-01-01）

依据：用户 2026-12-31 18:30 CST 主会话放行「放行段173
执行，后续小族合并成每段约10名一批」；段197已完工推回读
（头 d92653c、登记臂728、无臂残余489、suite3085分段
全绿、478 mismatch0 有效 match348/timeout7、
change_log236、RESULT 208行 md5 5b1e75e2）。本轮只收
段198（自盘点定族承 sa_json_object_get_f64 之后
residual 字母序前 10 名，change_log 只进一位），
不发 relay、不开下一段。
工作树 `~/workspace/ocaml-sci-panic-residual-design`，
分支 `ruili-c-panic-residual-design`，基线头 `d92653c`
（段197 RESULT，已推远端回读）。

## 提交链（本地五提交，本段推送回读见汇报）

| 提交 | 内容 |
|---|---|
| `47a1f1d` | DESIGN：盘点（无臂 489 名）、选族、红探针、字节不变证明 |
| `1d8da6c` | 实现：`core_batch_refs` 加 10 臂（lib/emit_c.ml +52 行） |
| `55a8b57` | pin：blocklist198 7 检，红验先行（基线 4 pin 红/实现后绿；无旧 pin 计数同步需求） |
| `2670274` | registry change_log 236->237 + evidence 9 行 |
| 本文件 | RESULT |

每提交带 user release 2026-12-31 18:30 与段号。
`bin/main.ml`、`lib/compile.ml` 相对基线 diff0。改动
文件全清单：DESIGN 本段文件、`lib/emit_c.ml`、
`test/test_sci.ml`、`known-fork-registry.json`、
`known-fork-registry.md`、
`known-fork-registry-stream198-evidence-20270101.jsonl`、
`tools/known_fork_registry_harness.py`、本 RESULT。

## 盘点与选族

core_externs 1217 名，core_batch_refs 登记臂 728 名
（简单臂716 + 特殊臂10 + ee_emit/push_f64 条件臂2），
**无登记臂 489 名**（含 process_ext 通用臂 16 名
本段不碰）：478 语料 uncovered0 只是语料触发面，
语料外无臂名 minim 仍 uncovered=1，残余面远未清。
选 residual 字母序前 10 名（承
sa_json_object_get_f64 之后，跳过已登记特殊臂
sa_global_*/sa_fmt_f64*/ee_emit/push_f64）：
sa_json_object_get_i64（568 行）、
sa_json_object_get_string（569 行）、
sa_json_object_key_at（569 行）、
sa_json_object_remove（570 行）、
sa_json_object_set_bool（570 行）、
sa_json_object_set_f64（571 行）、
sa_json_object_set_i64（571 行）、
sa_json_object_set_node（572 行）、
sa_json_object_set_null（572 行）、
sa_json_object_set_string（573 行），
无一已登记、无一在 held 名单
（残余名单中无 opendir/recvfrom/readv/recvmsg
形名）。helper 闭包已由既有 json 族承载；
10 名均不在 stream145 provider/override 名单，
逐名带引号出现恰 3 处（core_externs/族名单/
emit_core）。
本段后无臂残余 479 名（完工 fresh 盘点：
登记臂 738 名 = 简单臂725 + 特殊臂10 +
ee_emit/push_f64/set_f64 条件臂3，core-简单臂 492 含
特殊/条件臂13，残余 479；其后首名 sa_json_parse）。

## 登记臂

`core_batch_refs` sa_json_object_get_f64 臂后加
10 臂，guard 镜像 emit_core
（sa_json_object_get_i64 58262、
sa_json_object_get_string 58247、
sa_json_object_key_at 58242、
sa_json_object_remove 58312、
sa_json_object_set_bool 58297、
sa_json_object_set_f64 58292、
sa_json_object_set_i64 58287、
sa_json_object_set_node 58307、
sa_json_object_set_null 58302、
sa_json_object_set_string 58282，均为基线行号）：
sa_json_object_get_i64 `n>=4` 经 sa_cx_json_get_i64；
sa_json_object_get_string `n>=5` 经
sa_cx_json_object_get_string；
sa_json_object_key_at `n>=4` 经
sa_cx_json_object_key_at；
sa_json_object_remove `n>=3` 经
sa_cx_json_object_remove；
sa_json_object_set_bool `n>=4` 经
sa_cx_json_object_set；
sa_json_object_set_f64 `n>=4` 经
sa_cx_json_object_set，体 float_p 3 条件引用
sa_f64（参数 3 非 F64/F32 时，段185 ee_emit/
段196 push_f64 形，实测 u64 参体含
`sa_f64((uint64_t)sa_p3)`、f64 参体
`(double)sa_p3`）；
sa_json_object_set_i64 `n>=4` 经
sa_cx_json_object_set；
sa_json_object_set_node `n>=4` 经
sa_cx_json_object_set；
sa_json_object_set_null `n>=3` 经
sa_cx_json_object_set；
sa_json_object_set_string `n>=5` 经
sa_cx_json_object_set。
9 名单 helper value + 1 名条件引用、无空引用、
无 status（无 sa_fr 真状态）。

红探针先行（基线 minim）：逐名 uncovered1/
`untagged|<名>||false|true`；10 名同形
aligned331/families13/declared239/named256/
unnamed75/ref_edges1353。C md5
sa_json_object_get_i64
`f35ed0162c7a10dbdfde6f93ab83cc17` 44690B、
sa_json_object_get_string
`39ba68eec617c763838955b9f5a1beae` 48757B、
sa_json_object_key_at
`97fa037e62216b4cee5233dd88ae0e24` 46271B、
sa_json_object_remove
`addaf77def64a8af395d9087e5ddb69a` 32729B、
sa_json_object_set_bool
`2c944b814de4c67a23f657b1b5844e20` 35520B、
sa_json_object_set_f64
`4885783b421492a5b3889473f1e40245` 35601B、
sa_json_object_set_i64
`0bac8459411676b28d43a53f2051600b` 35517B、
sa_json_object_set_node
`79b30417cc1eb16de621983f6955d40d` 35521B、
sa_json_object_set_null
`aa0b9a15f02ba3aecc0faafbe50358a9` 35433B、
sa_json_object_set_string
`47588ae366ba8313955fd0f9a3d2a1bd` 35612B；
10 名合源 aligned331/uncovered1（仅
sa_json_object_get_i64 一条 untagged：10 个
body 连续发射、细块记账只首个落 untagged 条，
如实登记不按 10 冒称）/families13/declared239/
named256/unnamed75/ref_edges1353，
C 62207B md5
`7bbef6332037494713af4f27420ae825`。

补臂后：逐名 uncovered0，aligned332/
families14/declared240/named257
（ref_edges get_i64/key_at/set_bool/set_i64/
set_node 1360、get_string/set_f64/set_string
1361、remove/set_null 1359），
**C md5 逐名同基线**；合源
aligned341/uncovered0/families23/declared249/
named266/unnamed75/ref_edges1424，
**C md5 同基线**。set_f64 f64 参形 minim 亦
uncovered0、C md5
`33f7cc0ed40a65a6f4750e8680a0a3fc` 35584B 同基线。
语义变化明示：10 名形状由 untagged 保守 root 转登记
extern_core root，生成字节不变。

pin 红验：blocklist198 7 检单独跑范围 2325-2331
7/0 全绿；对基线 emit_c（d92653c）同范围跑
3 过/4 红（merged10_family_covers、
merged10_decl_conditional、verdict_registration_only、
report_fields_byte_eq 4 个 pin 检 FAIL；
synthetic_shadow_uncut、accounting_identities、
escapes_independent 三个不变式检 ok）。
旧 pin 无需同步（a4 全绿，无计数漂移）。

## 验证读数

- hello md5 `c522e7de0392ba0f47aab8e55550d8fc` 35049B
  不变（fresh 复核）。
- 478 四模式语料：with C 363，四模式总量与段197 全同
  （escape 32390255 / default 17616826 / shrink_only
  17620004 / pool_only 32385693），**对段197
  corpus-after 字段 diffs 0、dual 差 0**（1452 份 md5，
  478 行逐行相等，corpus-after.jsonl 逐字节同）；
  fam_aligned 94606、uncovered 0、families 5922、
  declared 55099、ref_edges_source 457150、
  cp_candidates 10456=cp_fine、cp_coarse 0、
  cp_pooled 53、cp_replacements 267、straddle 363
  全同（corpus log 除 elapsed 外与段197 逐字同）。
- suite 分段（TMPDIR 落 `.tmp/stream198/tmpdir`，judge
  by failing names）：A 450+450+450+1303、B 426、
  tail 13，合计 **3092 检**（基线 3085 + pin198 新增
  7 = 3092 检，A4 含 7 名全 ok），3092 过 0 红
  （首跑 a1/a2 被服务重启截断于 a2、test 变体未恢复，
  git checkout 恢复后 a2/a3/a4 分跑全绿；
  无 loopback 红）。日志 md5：a1 `9d453a81`、
  a2 `1ffaca1d`、a3 `234c347d`、a4 `89581340`、
  b `c6cf2b7d`、tail `e8e34230`
  （a1/a2/a3/b/tail 同段197）。
- 478 全扫（interp vs C）：match345 / mismatch0 /
  emit_reject115 / match_stub5 / stub_surface3 /
  timeout10，silent0；单跑 30s 复核
  acfa451075/ad9bab9cfa/e4bc24474d
  解决（interp/C rc0 stdout 同；29755ec96b/
  9167d8f1f9 本轮全扫已 match），有效口径
  match348/timeout7，与段197 同。
  b035b476ae thr_sig interp 30s 仍 timeout、C rc8（已知）。
- registry：change_log 236->237（合并段只进一位），
  末条 stream198-merged10-arms ruling_relay 0（用户
  主会话放行、无 relay 号）type 改 entry_id -；
  entries/candidates/tombstones 23/0/18 不变，
  layers A=24 B=12 C=5 不变；evidence
  `known-fork-registry-stream198-evidence-20270101.jsonl`
  9 行；validate ok、generate/check-view ok、
  gate --expect 23,0,18 ok；registry_sha256
  `618e8e21f143403107d689ffbe884cd8b4cc58100c6e46141c6d158bba23ebdc`。

## 残留面（如实登记，不冒充全清）

1. core 名无 core_batch_refs 登记臂仍 479 名（本段盘点
   489 - 本批 10；含 process_ext 通用臂 16 名），语料外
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
（`.tmp/stream198/` 树内 scratch）。禁整 env/ps 探查已遵守，
凭证行未记录转发。只做这一段，未开下一段。
