# RESULT 段197 json 10 名登记臂（2027-01-01）

依据：用户 2026-12-31 18:30 CST 主会话放行「放行段173
执行，后续小族合并成每段约10名一批」；muse relay111790
段196收到、继续段197。本轮只收段197
（自盘点定族承 sa_json_as_bool 之后 residual
字母序前 10 名，change_log 只进一位）。
工作树 `~/workspace/ocaml-sci-panic-residual-design`，
分支 `ruili-c-panic-residual-design`，基线头 `7eeb761`
（段196 RESULT，已推远端回读）。

## 提交链（本地五提交，本段推送回读见汇报）

| 提交 | 内容 |
|---|---|
| `64bd666` | DESIGN：盘点（无臂 499 名）、选族、红探针、字节不变证明 |
| `e6485e2` | 实现：`core_batch_refs` 加 10 臂（lib/emit_c.ml +36 行） |
| `bea6ec3` | pin：blocklist197 7 检，红验先行（基线 4 pin 红/实现后绿；无旧 pin 计数同步需求） |
| `0ee7efe` | registry change_log 235->236 + evidence 9 行 |
| 本文件 | RESULT |

每提交带 user release 2026-12-31 18:30 与段号。
`bin/main.ml`、`lib/compile.ml` 相对基线 diff0。改动
文件全清单：DESIGN 本段文件、`lib/emit_c.ml`、
`test/test_sci.ml`、`known-fork-registry.json`、
`known-fork-registry.md`、
`known-fork-registry-stream197-evidence-20270101.jsonl`、
`tools/known_fork_registry_harness.py`、本 RESULT。

## 盘点与选族

core_externs 1217 名，core_batch_refs 登记臂 718 名
（简单臂706 + 特殊臂10 + ee_emit/push_f64 条件臂2），
**无登记臂 499 名**（含 process_ext 通用臂 16 名
本段不碰）：478 语料 uncovered0 只是语料触发面，
语料外无臂名 minim 仍 uncovered=1，残余面远未清。
选 residual 字母序前 10 名（承
sa_json_as_bool 之后，跳过已登记特殊臂
sa_global_*/sa_fmt_f64*/ee_emit/push_f64）：
sa_json_as_f64（564 行）、sa_json_as_i64
（565 行）、sa_json_buffer_data（565 行）、
sa_json_buffer_free（565 行）、
sa_json_buffer_len（566 行）、sa_json_free
（566 行）、sa_json_kind（566 行）、
sa_json_object_get（567 行）、
sa_json_object_get_bool（567 行）、
sa_json_object_get_f64（568 行），
无一已登记、无一在 held 名单
（残余名单中无 opendir/recvfrom/readv/recvmsg
形名）。helper 闭包已由既有 json 族承载；
10 名均不在 stream145 provider/override 名单，
逐名带引号出现恰 3 处（core_externs/族名单/
emit_core）。
本段后无臂残余 489 名（完工 fresh 盘点：
登记臂 728 名 = 简单臂716 + 特殊臂10 +
ee_emit/push_f64 条件臂2，core-简单臂 501 含
特殊/条件臂12，残余 489；其后首名
sa_json_object_get_i64）。

## 登记臂

`core_batch_refs` sa_json_as_bool 臂后加
10 臂，guard 镜像 emit_core
（sa_json_as_f64 58241、sa_json_as_i64
58231、sa_json_buffer_data 58336、
sa_json_buffer_free 58346、
sa_json_buffer_len 58341、sa_json_free
58326、sa_json_kind 58191、
sa_json_object_get 58196、
sa_json_object_get_bool 58216、
sa_json_object_get_f64 58236，均为基线行号）：
sa_json_as_f64 `n>=2` 经 sa_cx_json_get_f64；
sa_json_as_i64 `n>=2` 经 sa_cx_json_get_i64；
sa_json_buffer_data `n>=1` 经
sa_cx_json_buffer_data；
sa_json_buffer_free `n>=1` 经
sa_cx_json_buffer_free；
sa_json_buffer_len `n>=1` 经
sa_cx_json_buffer_len；
sa_json_free `n>=1` 经 sa_cx_json_free_node；
sa_json_kind `n>=1` 经 sa_cx_json_kind；
sa_json_object_get `n>=4` 经
sa_cx_json_object_get；
sa_json_object_get_bool `n>=4` 经
sa_cx_json_get_bool；
sa_json_object_get_f64 `n>=4` 经
sa_cx_json_get_f64。
10 名单 helper value、无条件引用（无 float_p 体）、
无空引用、无 status（无 sa_fr 真状态）。

红探针先行（基线 minim）：逐名 uncovered1/
`untagged|<名>||false|true`；10 名同形
aligned331/families13/declared239/named256/
unnamed75/ref_edges1353。C md5
sa_json_as_f64
`62f76ab7b301678f79ad1af602b9d9a6` 42359B、
sa_json_as_i64
`f30611ce968539388ac59f7daf8e8f7e` 44493B、
sa_json_buffer_data
`dc14e6665ef4885c2ebd122565133716` 22017B、
sa_json_buffer_free
`d5b2ccc5b245f914f0c99e65398bda97` 11723B、
sa_json_buffer_len
`6a7d1b4f7984216e240990c65711c5ef` 11696B、
sa_json_free
`e8caddafdfd0136f2fde4e0d4fd17947` 11560B、
sa_json_kind
`8e0a10edbf1e6702ac7c6af44c8b72fe` 11679B、
sa_json_object_get
`ca27493d0681d2c34512a65b2e83a913` 41489B、
sa_json_object_get_bool
`911781bb2aceba0224993e8033117690` 41834B、
sa_json_object_get_f64
`fc8bb166848b5d183aa0547e6053c9d4` 42556B；
10 名合源 aligned331/uncovered1（仅
sa_json_as_f64 一条 untagged：10 个
body 连续发射、细块记账只首个落 untagged 条，
如实登记不按 10 冒称）/families13/declared239/
named256/unnamed75/ref_edges1353，
C 59483B md5
`aeaeef7c692907f11482e57d6428783f`。

补臂后：逐名 uncovered0，aligned332/
families14/declared240/named257
（ref_edges as_f64/as_i64 1358、
buffer_data/buffer_free/buffer_len/free/kind
1357、object_get/object_get_bool/
object_get_f64 1360），
**C md5 逐名同基线**；合源
aligned341/uncovered0/families23/declared249/
named266/unnamed75/ref_edges1404，
**C md5 同基线**。
语义变化明示：10 名形状由 untagged 保守 root 转登记
extern_core root，生成字节不变。

pin 红验：blocklist197 7 检单独跑范围 2318-2324
7/0 全绿；对基线 emit_c（7eeb761）同范围跑
3 过/4 红（merged10_family_covers、
merged10_decl_conditional、verdict_registration_only、
report_fields_byte_eq 4 个 pin 检 FAIL；
synthetic_shadow_uncut、accounting_identities、
escapes_independent 三个不变式检 ok）。
旧 pin 无需同步（a4 全绿，无计数漂移）。

## 验证读数

- hello md5 `c522e7de0392ba0f47aab8e55550d8fc` 35049B
  不变（fresh 复核）。
- 478 四模式语料：with C 363，四模式总量与段196 全同
  （escape 32390255 / default 17616826 / shrink_only
  17620004 / pool_only 32385693），**对段196
  corpus-after 字段 diffs 0、dual 差 0**（1452 份 md5，
  478 行逐行相等，corpus-after.jsonl 逐字节同）；
  fam_aligned 94606、uncovered 0、families 5922、
  declared 55099、ref_edges_source 457150、
  cp_candidates 10456=cp_fine、cp_coarse 0、
  cp_pooled 53、cp_replacements 267、straddle 363
  全同（corpus log 除 elapsed 外与段196 逐字同）。
- suite 分段（TMPDIR 落 `.tmp/stream197/tmpdir`，judge
  by failing names）：A 450+450+450+1296、B 426、
  tail 13，合计 **3085 检**（基线 3078 + pin197 新增
  7 = 3085 检，A4 含 7 名全 ok），3085 过 0 红
  （首跑 A 被 560s 外层超时截断于 a3、test 变体未恢复，
  git checkout 恢复后 a3/a4 分跑全绿；
  无 loopback 红）。日志 md5：a1 `9d453a81`、
  a2 `1ffaca1d`、a3 `234c347d`、a4 `8fd14fe2`、
  b `c6cf2b7d`、tail `e8e34230`
  （a1/a2/a3/b/tail 同段196）。
- 478 全扫（interp vs C）：match344 / mismatch0 /
  emit_reject115 / match_stub5 / stub_surface3 /
  timeout11，silent0；单跑 30s 复核
  29755ec96b/acfa451075/ad9bab9cfa/e4bc24474d
  解决（interp/C rc0 stdout 同；9167d8f1f9
  本轮全扫已 match），有效口径
  match348/timeout7，与段196 同。
  b035b476ae thr_sig interp 30s 仍 timeout、C rc8（已知）。
- registry：change_log 235->236（合并段只进一位），
  末条 stream197-merged10-arms ruling_relay 0（用户
  主会话放行、无 relay 号）type 改 entry_id -；
  entries/candidates/tombstones 23/0/18 不变，
  layers A=24 B=12 C=5 不变；evidence
  `known-fork-registry-stream197-evidence-20270101.jsonl`
  9 行；validate ok、generate/check-view ok、
  gate --expect 23,0,18 ok；registry_sha256
  `33f44eb1d4544b0b091ac3ec9a5ac35e15b9d35daafd061c86b842bf4f5700d7`。

## 残留面（如实登记，不冒充全清）

1. core 名无 core_batch_refs 登记臂仍 489 名（本段盘点
   499 - 本批 10；含 process_ext 通用臂 16 名），语料外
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
（`.tmp/stream197/` 树内 scratch）。禁整 env/ps 探查已遵守，
凭证行未记录转发。只做这一段，未开下一段。
