# RESULT 段196 io/json 10 名登记臂（2027-01-01）

依据：用户 2026-12-31 18:30 CST 主会话放行「放行段173
执行，后续小族合并成每段约10名一批」；muse relay111464
同口径续做、推后报号（段195 已完工）。本轮只收段196
（自盘点定族承 sa_io_write_all 之后 residual
字母序前 10 名，change_log 只进一位）。
工作树 `~/workspace/ocaml-sci-panic-residual-design`，
分支 `ruili-c-panic-residual-design`，基线头 `6cd2243`
（段195 RESULT，已推远端回读）。

## 提交链（本地五提交，本段推送回读见汇报）

| 提交 | 内容 |
|---|---|
| `1cddbe4` | DESIGN：盘点（无臂 509 名）、选族、红探针、字节不变证明 |
| `3bba754` | 实现：`core_batch_refs` 加 10 臂（lib/emit_c.ml +44 行） |
| `a0092bc` | pin：blocklist196 7 检，红验先行（基线 4 pin 红/实现后绿；无旧 pin 计数同步需求） |
| `4026aeb` | registry change_log 234->235 + evidence 9 行 |
| 本文件 | RESULT |

每提交带 user release 2026-12-31 18:30 与段号。
`bin/main.ml`、`lib/compile.ml` 相对基线 diff0。改动
文件全清单：DESIGN 本段文件、`lib/emit_c.ml`、
`test/test_sci.ml`、`known-fork-registry.json`、
`known-fork-registry.md`、
`known-fork-registry-stream196-evidence-20270101.jsonl`、
`tools/known_fork_registry_harness.py`、本 RESULT。

## 盘点与选族

core_externs 1217 名，core_batch_refs 登记臂 708 名
（简单臂697 + 特殊臂10 + ee_emit 条件臂1），
**无登记臂 509 名**（含 process_ext 通用臂 16 名
本段不碰）：478 语料 uncovered0 只是语料触发面，
语料外无臂名 minim 仍 uncovered=1，残余面远未清。
选 residual 字母序前 10 名（承
sa_io_write_all 之后，跳过已登记特殊臂
sa_global_*/sa_fmt_f64*/ee_emit）：
sa_io_writev_all（889 行）、sa_io_writev_pairs
（890 行）、sa_json_array_get（561 行）、
sa_json_array_push_bool（561 行）、
sa_json_array_push_f64（562 行）、
sa_json_array_push_i64（562 行）、
sa_json_array_push_node（563 行）、
sa_json_array_push_null（563 行）、
sa_json_array_push_string（564 行）、
sa_json_as_bool（564 行），
无一已登记、无一在 held 名单
（残余名单中无 opendir/recvfrom/readv/recvmsg
形名）。helper 闭包已由既有 io/json 族承载；
10 名均不在 stream145 provider/override 名单，
逐名带引号出现恰 3 处（core_externs/族名单/
emit_core）。
本段后无臂残余 499 名（完工 fresh 盘点：
登记臂 718 名 = 简单臂706 + 特殊臂10 +
ee_emit/push_f64 条件臂2，core-简单臂 511 含
特殊/条件臂12，残余 499；其后首名
sa_json_as_f64）。

## 登记臂

`core_batch_refs` sa_io_write_all 臂后加
10 臂，guard 镜像 emit_core
（sa_io_writev_all 59377、sa_io_writev_pairs
59382、sa_json_array_get 58157、
sa_json_array_push_bool 58252、
sa_json_array_push_f64 58247、
sa_json_array_push_i64 58242、
sa_json_array_push_node 58262、
sa_json_array_push_null 58257、
sa_json_array_push_string 58237、
sa_json_as_bool 58177，均为基线行号）：
sa_io_writev_all `n>=4` 经 sa_cx_io_writev_all；
sa_io_writev_pairs `n>=5` 经
sa_cx_io_writev_pairs；
sa_json_array_get `n>=3` 经 sa_cx_json_array_get；
sa_json_array_push_bool `n>=2` 经
sa_cx_json_array_push；
sa_json_array_push_f64 `n>=2` 条件引用
（参数1 非 F64/F32 时引 sa_f64）+
sa_cx_json_array_push；
sa_json_array_push_i64 `n>=2` 经
sa_cx_json_array_push；
sa_json_array_push_node `n>=2` 经
sa_cx_json_array_push；
sa_json_array_push_null `n>=1` 经
sa_cx_json_array_push；
sa_json_array_push_string `n>=3` 经
sa_cx_json_array_push；
sa_json_as_bool `n>=2` 经 sa_cx_json_get_bool。
9 名单 helper value、1 名条件引用臂
（push_f64 体 float_p 1，仿段185 ee_emit；
省 sa_f64 则 u64 参形生成 C 调用未定义
sa_f64 而损坏，故明示条件引用）、
无空引用、无 status（无 sa_fr 真状态）。

红探针先行（基线 minim）：逐名 uncovered1/
`untagged|<名>||false|true`；io 两名同形
aligned300/families11/declared160/named176/
unnamed124/ref_edges926，json 八名同形
aligned331/families13/declared239/named256/
unnamed75/ref_edges1353。C md5
sa_io_writev_all
`d6388868b9bbdc24ca30f5e96dbc6176` 32378B、
sa_io_writev_pairs
`248ec7364db12325e4c422d0c5f722dc` 32640B、
sa_json_array_get
`4cdbcab51d51b3fa76b3b11b17198abd` 40124B、
sa_json_array_push_bool
`0ecede5c6b3b2e011ad7853720da52c6` 34313B、
sa_json_array_push_f64
`7115f2daf59749126780260963ebbc91` 34394B、
sa_json_array_push_i64
`223cf6ca9aaea5ced408f4f88404d46f` 34310B、
sa_json_array_push_node
`6ba8da944f583ae2f950f6f4cf3e5092` 34314B、
sa_json_array_push_null
`194b6dcb9011b6736eb574a02cd428f3` 34226B、
sa_json_array_push_string
`28245f9134bf8c97f6948ba863bcfd14` 34405B、
sa_json_as_bool
`3f6faedbc2402e549e7785793208c6b0` 41637B；
10 名合源 aligned405/uncovered1（仅
sa_io_writev_all 一条 untagged：10 个
body 连续发射、细块记账只首个落 untagged 条，
如实登记不按 10 冒称）/families14/declared256/
named273/unnamed132/ref_edges1492，
C 56338B md5
`01a8804815bd9f06413a73b1f887ec71`。

补臂后：逐名 uncovered0，io 两名 aligned301/
families12/declared161/named177
（ref_edges writev_all 933、writev_pairs 934），
json 八名 aligned332/families14/declared240/
named257（ref_edges array_get/push_f64/
push_string 1359、push_bool/push_i64/
push_node/as_bool 1358、push_null 1357），
**C md5 逐名同基线**；合源
aligned415/uncovered0/families24/declared266/
named283/unnamed132/ref_edges1549，
**C md5 同基线**。
语义变化明示：10 名形状由 untagged 保守 root 转登记
extern_core root，生成字节不变。

pin 红验：blocklist196 7 检单独跑范围 2311-2317
7/0 全绿；对基线 emit_c（6cd2243）同范围跑
3 过/4 红（merged10_family_covers、
merged10_decl_conditional、verdict_registration_only、
report_fields_byte_eq 4 个 pin 检 FAIL；
synthetic_shadow_uncut、accounting_identities、
escapes_independent 三个不变式检 ok）。
旧 pin 无需同步（a4 全绿，无计数漂移）。

## 验证读数

- hello md5 `c522e7de0392ba0f47aab8e55550d8fc` 35049B
  不变（fresh 复核）。
- 478 四模式语料：with C 363，四模式总量与段195 全同
  （escape 32390255 / default 17616826 / shrink_only
  17620004 / pool_only 32385693），**对段195
  corpus-after 字段 diffs 0、dual 差 0**（1452 份 md5，
  478 行逐行相等，corpus-after.jsonl 逐字节同）；
  fam_aligned 94606、uncovered 0、families 5922、
  declared 55099、ref_edges_source 457150、
  cp_candidates 10456=cp_fine、cp_coarse 0、
  cp_pooled 53、cp_replacements 267、straddle 363
  全同（corpus log 除 elapsed 外与段195 逐字同）。
- suite 分段（TMPDIR 落 `.tmp/stream196/tmpdir`，judge
  by failing names）：A 450+450+450+1289、B 426、
  tail 13，合计 **3078 检**（基线 3071 + pin196 新增
  7 = 3078 检，A4 含 7 名全 ok），3078 过 0 红
  （a2 首跑被服务重启截断、test 变体未恢复，
  git checkout 恢复后 a2 重跑 450/0 绿；
  无 loopback 红）。日志 md5：a1 `9d453a81`、
  a2 `1ffaca1d`、a3 `234c347d`、a4 `9914538a`、
  b `c6cf2b7d`、tail `e8e34230`
  （a1/a2/a3/b/tail 同段195）。
- 478 全扫（interp vs C）：match345 / mismatch0 /
  emit_reject115 / match_stub5 / stub_surface3 /
  timeout10，silent0；单跑 30s 复核
  acfa451075/ad9bab9cfa/e4bc24474d
  解决（interp/C rc0 stdout 同；29755ec96b/
  9167d8f1f9 本轮全扫已 match），有效口径
  match348/timeout7，与段195 同。
  b035b476ae thr_sig interp 30s 仍 timeout、C rc8（已知）。
- registry：change_log 234->235（合并段只进一位），
  末条 stream196-merged10-arms ruling_relay 0（用户
  主会话放行、无 relay 号）type 改 entry_id -；
  entries/candidates/tombstones 23/0/18 不变，
  layers A=24 B=12 C=5 不变；evidence
  `known-fork-registry-stream196-evidence-20270101.jsonl`
  9 行；validate ok、generate/check-view ok、
  gate --expect 23,0,18 ok；registry_sha256
  `b429447f5e2104aff03222cb5c0a4f137f861905bf72db93b332dd14855bb72b`。

## 残留面（如实登记，不冒充全清）

1. core 名无 core_batch_refs 登记臂仍 499 名（本段盘点
   509 - 本批 10；含 process_ext 通用臂 16 名），语料外
   minim uncovered=1 形仍在，后续按用户放行小族合并
   每段约10名一批。
2. `family_span.fs_cut` 字段与分析侧 uncut 分支保留
   （段164 残留 1，shadow/cut 机制本身）。
3. 细块 refs 仍 span 词法标识符派生（段164 残留 2）。
4. 动态族 piece 名声明标识符匹配（段164 残留 3）。
5. report 退役字段恒 0 保留 JSON 形状（段164 残留 5）。
6. 47 类型差与本段正交，待 BEAR，未碰。
7. io/json 本批10名登记已闭合。

## 未动

held（residual11/21/24/25、inventory166 opendir/
169 recvfrom、resweep99、SAB）未碰；默认流式未切
（仍 shadow）；未合并 ruili-c；未发 relay、
未改 processed.json/memory。staging 只落 `~/workspace` 内
（`.tmp/stream196/` 树内 scratch）。禁整 env/ps 探查已遵守，
凭证行未记录转发。只做这一段，未开下一段。
