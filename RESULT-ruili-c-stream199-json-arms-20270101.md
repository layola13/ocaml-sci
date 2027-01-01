# RESULT 段199 json 10 名登记臂（2027-01-01）

依据：用户 2026-12-31 18:30 CST 主会话放行「放行段173
执行，后续小族合并成每段约10名一批」；段198已完工推回读
（头 233c02a、登记臂738、无臂残余479、suite3092分段
全绿、478 mismatch0 有效 match348/timeout7、
change_log237、RESULT 222行 md5 910a09f2）。本轮只收
段199（自盘点定族承 sa_json_object_set_string 之后
residual 字母序前 10 名，change_log 只进一位），
不发 relay、不开下一段。
工作树 `~/workspace/ocaml-sci-panic-residual-design`，
分支 `ruili-c-panic-residual-design`，基线头 `233c02a`
（段198 RESULT，已推远端回读）。

## 提交链（本地五提交，本段推送回读见汇报）

| 提交 | 内容 |
|---|---|
| `4760a47` | DESIGN：盘点（无臂 479 名）、选族、红探针、字节不变证明 |
| `4bcb8ad` | 实现：`core_batch_refs` 加 10 臂（lib/emit_c.ml +53 行） |
| `a86a114` | pin：blocklist199 7 检，红验先行（基线 4 pin 红/实现后绿；无旧 pin 计数同步需求） |
| `b9204bc` | registry change_log 237->238 + evidence 9 行 |
| 本文件 | RESULT |

每提交带 user release 2026-12-31 18:30 与段号。
`bin/main.ml`、`lib/compile.ml` 相对基线 diff0。改动
文件全清单：DESIGN 本段文件、`lib/emit_c.ml`、
`test/test_sci.ml`、`known-fork-registry.json`、
`known-fork-registry.md`、
`known-fork-registry-stream199-evidence-20270101.jsonl`、
`tools/known_fork_registry_harness.py`、本 RESULT。

## 盘点与选族

core_externs 1217 名，core_batch_refs 登记臂 738 名
（简单臂725 + 特殊臂10 + ee_emit/push_f64/set_f64
条件臂3），**无登记臂 479 名**（含 process_ext 通用臂 16 名
本段不碰）：478 语料 uncovered0 只是语料触发面，
语料外无臂名 minim 仍 uncovered=1，残余面远未清。
选 residual 字母序前 10 名（承
sa_json_object_set_string 之后，跳过已登记特殊臂
sa_global_*/sa_fmt_f64*/ee_emit/push_f64/set_f64）：
sa_json_parse（573 行）、
sa_json_scanner_end_input（574 行）、
sa_json_scanner_feed（574 行）、
sa_json_scanner_free（575 行）、
sa_json_scanner_new（575 行）、
sa_json_scanner_next（575 行）、
sa_json_stream_free（576 行）、
sa_json_stream_get_slice_len（576 行）、
sa_json_stream_get_slice_ptr（577 行）、
sa_json_stream_new（577 行），
无一已登记、无一在 held 名单
（残余名单中无 opendir/recvfrom/readv/recvmsg
形名）。helper 闭包已由既有 json 族承载；
10 名均不在 stream145 provider/override 名单，
逐名带引号出现恰 3 处（core_externs/族名单/
emit_core）。
本段后无臂残余 469 名（完工 fresh 盘点：
登记臂 748 名 = 简单臂733 + 特殊臂10 +
ee_emit/push_f64/set_f64 条件臂3 + 三引用臂2，
core-简单臂 484 含特殊/条件/三引用臂15，
残余 469；其后首名 sa_json_stream_next）。

## 登记臂

`core_batch_refs` sa_json_object_set_string 臂后加
10 臂，guard 镜像 emit_core
（sa_json_parse 58274、
sa_json_scanner_end_input 58554、
sa_json_scanner_feed 58549、
sa_json_scanner_free 58564、
sa_json_scanner_new 58544、
sa_json_scanner_next 58559、
sa_json_stream_free 58589、
sa_json_stream_get_slice_len 58584、
sa_json_stream_get_slice_ptr 58579、
sa_json_stream_new 58569，均为基线行号）：
sa_json_parse `n>=2` 经 sa_cx_json_parse；
sa_json_scanner_end_input `n>=1` 经
sa_cx_json_scanner_end_input；
sa_json_scanner_feed `n>=3` 经
sa_cx_json_scanner_feed；
sa_json_scanner_free `n>=1` 三引用
sa_cx_json_stream_free_in/sa_cx_json_scanners/
sa_cx_json_scanners_n（逐体引用）；
sa_json_scanner_new `n>=1` 经
sa_cx_json_scanner_new；
sa_json_scanner_next `n>=2` 经
sa_cx_json_scanner_next；
sa_json_stream_free `n>=1` 三引用
sa_cx_json_stream_free_in/sa_cx_json_streams/
sa_cx_json_streams_n（逐体引用）；
sa_json_stream_get_slice_len `n>=1` 经
sa_cx_json_stream_slice_len；
sa_json_stream_get_slice_ptr `n>=1` 经
sa_cx_json_stream_slice_ptr；
sa_json_stream_new `n>=2` 经
sa_cx_json_stream_new。
8 名单 helper value + 2 名三引用、无空引用、
无条件引用、无 status（无 sa_fr 真状态）。

红探针先行（基线 minim）：逐名 uncovered1/
`untagged|<名>||false|true`；10 名同形
aligned331/families13/declared239/named256/
unnamed75/ref_edges1353。C md5
sa_json_parse
`476537577832215209fe0682cf3f7549` 42679B、
sa_json_scanner_end_input
`303a230dfaf50e8165cec98de952b69d` 11824B、
sa_json_scanner_feed
`ab2d78ac18a0fa3c6c6c94467d2a0fdf` 32335B、
sa_json_scanner_free
`f8daf2010403d6903f5c551b2ca96433` 11851B、
sa_json_scanner_new
`987b024af37b01d9fb4e86a5842263fb` 39174B、
sa_json_scanner_next
`251c615799b1a577acdd0877954ed862` 46397B、
sa_json_stream_free
`4d85440038a76cae06dad4fe68a687a0` 11844B、
sa_json_stream_get_slice_len
`0a0da5b561ff70aa0fa35b236a974bdc` 11840B、
sa_json_stream_get_slice_ptr
`944175f93c5723f412330089a756150f` 22138B、
sa_json_stream_new
`b0db2f0699c528bcff86c78e343404be` 32345B；
10 名合源 aligned331/uncovered1（仅
sa_json_parse 一条 untagged：10 个
body 连续发射、细块记账只首个落 untagged 条，
如实登记不按 10 冒称）/families13/declared239/
named256/unnamed75/ref_edges1353，
C 71211B md5
`f1c48192301a0e5f4cf84dcce3c447a3`。

补臂后：逐名 uncovered0，aligned332/
families14/declared240/named257
（ref_edges parse/scanner_next/stream_new 1358、
scanner_end_input/scanner_new/get_slice_len/
get_slice_ptr 1357、scanner_feed/scanner_free/
stream_free 1359），
**C md5 逐名同基线**；合源
aligned341/uncovered0/families23/declared249/
named266/unnamed75/ref_edges1402，
**C md5 同基线**。
语义变化明示：10 名形状由 untagged 保守 root 转登记
extern_core root，生成字节不变。

pin 红验：blocklist199 7 检单独跑范围 2332-2338
7/0 全绿；对基线 emit_c（233c02a）同范围跑
3 过/4 红（merged10_family_covers、
merged10_decl_conditional、verdict_registration_only、
report_fields_byte_eq 4 个 pin 检 FAIL；
synthetic_shadow_uncut、accounting_identities、
escapes_independent 三个不变式检 ok）。
旧 pin 无需同步（a4 全绿，无计数漂移）。

## 验证读数

- hello md5 `c522e7de0392ba0f47aab8e55550d8fc` 35049B
  不变（fresh 复核）。
- 478 四模式语料：with C 363，四模式总量与段198 全同
  （escape 32390255 / default 17616826 / shrink_only
  17620004 / pool_only 32385693），**对段198
  corpus-after 字段 diffs 0、dual 差 0**（1452 份 md5，
  478 行逐行相等，corpus-after.jsonl 逐字节同）；
  fam_aligned 94606、uncovered 0、families 5922、
  declared 55099、ref_edges_source 457150、
  cp_candidates 10456=cp_fine、cp_coarse 0、
  cp_pooled 53、cp_replacements 267、straddle 363
  全同（corpus log 除 elapsed 外与段198 逐字同）。
- suite 分段（TMPDIR 落 `.tmp/stream199/tmpdir`，judge
  by failing names）：A 450+450+450+1310、B 426、
  tail 13，合计 **3099 检**（基线 3092 + pin199 新增
  7 = 3099 检，A4 含 7 名全 ok），3098 过 1 红
  （红名 emit_c core_http_client loopback；
  基线 emit_c 单跑 index533 同名 FAIL，
  基线复现判环境性，如实披露）。
  日志 md5：a1 `9d453a81`、
  a2 `c927b9bb`、a3 `234c347d`、a4 `6fc93ff1`、
  b `c6cf2b7d`、tail `e8e34230`
  （a1/a3/b/tail 同段198）。
- 478 全扫（interp vs C）：match344 / mismatch0 /
  emit_reject115 / match_stub5 / stub_surface3 /
  timeout11，silent0；单跑 30s 复核
  29755ec96b/acfa451075/ad9bab9cfa/e4bc24474d
  解决（interp/C rc0 stdout 同），有效口径
  match348/timeout7，与段198 同。
  b035b476ae thr_sig interp 30s 仍 timeout、C rc8（已知）。
- registry：change_log 237->238（合并段只进一位），
  末条 stream199-merged10-arms ruling_relay 0（用户
  主会话放行、无 relay 号）type 改 entry_id -；
  entries/candidates/tombstones 23/0/18 不变，
  layers A=24 B=12 C=5 不变；evidence
  `known-fork-registry-stream199-evidence-20270101.jsonl`
  9 行；validate ok、generate/check-view ok、
  gate --expect 23,0,18 ok；registry_sha256
  `b8d186e755f64ba48d889eecb8fad2a66e9240fff49a811e991f9b2e5f388a99`。

## 残留面（如实登记，不冒充全清）

1. core 名无 core_batch_refs 登记臂仍 469 名（本段盘点
   479 - 本批 10；含 process_ext 通用臂 16 名），语料外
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
（`.tmp/stream199/` 树内 scratch）。禁整 env/ps 探查已遵守，
凭证行未记录转发。只做这一段，未开下一段。
