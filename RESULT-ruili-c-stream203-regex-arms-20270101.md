# RESULT 段203 regex 10 名登记臂（2027-01-01）

依据：用户 2026-12-31 18:30 CST 主会话放行「放行段173
执行，后续小族合并成每段约10名一批」；段202已完工推回读
（头 be1421c、登记臂778、无臂残余439、suite3120分段全绿、
478 mismatch0、change_log241、RESULT 224行）。本轮只收
段203（自盘点定族承 sa_regex_free 之后
residual 字母序前 10 名，change_log 只进一位），
不发 relay、不开下一段。
工作树 `~/workspace/ocaml-sci-panic-residual-design`，
分支 `ruili-c-panic-residual-design`，基线头 `be1421c`
（段202 RESULT，已推远端回读）。

## 提交链（本地五提交，本段推送回读见汇报）

| 提交 | 内容 |
|---|---|
| `1c6dcaa` | DESIGN：盘点（无臂 439 名）、选族、红探针、字节不变证明 |
| `165d1f4` | 实现：`core_batch_refs` 加 10 臂（lib/emit_c.ml +41 行） |
| `8e13a5f` | pin：blocklist203 7 检，红验先行（基线 4 pin 红/实现后绿；无旧 pin 计数同步需求） |
| `218e677` | registry change_log 241->242 + evidence 9 行 |
| 本文件 | RESULT |

每提交带 user release 2026-12-31 18:30 与段号。
`bin/main.ml`、`lib/compile.ml` 相对基线 diff0。改动
文件全清单：DESIGN 本段文件、`lib/emit_c.ml`、
`test/test_sci.ml`、`known-fork-registry.json`、
`known-fork-registry.md`、
`known-fork-registry-stream203-evidence-20270101.jsonl`、
`tools/known_fork_registry_harness.py`、本 RESULT。

## 盘点与选族

core_externs 1217 名，core_batch_refs 登记臂 778 名
（简单臂761 + 特殊臂10 + ee_emit/push_f64/set_f64/
field_f64/write_f64 条件臂5 + 三引用臂2），
**无登记臂 439 名**（含 process_ext 通用臂 16 名
本段不碰）：478 语料 uncovered0 只是语料触发面，
语料外无臂名 minim 仍 uncovered=1，残余面远未清。
选 residual 字母序前 10 名（承
sa_regex_compile 之后，跳过已登记特殊/
条件/三引用臂）：
sa_regex_free（540 行）、
sa_regex_group_count（539 行）、
sa_regex_group_len（537 行）、
sa_regex_group_ptr（536 行）、
sa_regex_group_start（538 行）、
sa_regex_match（535 行）、
sa_regex_match_all（542 行）、
sa_regex_match_free（541 行）、
sa_regex_match_list_at（544 行）、
sa_regex_match_list_count（543 行），
无一已登记、无一在 held 名单
（残余名单中无 opendir/recvfrom/readv/recvmsg
形名）。helper 闭包已由既有 regex 族承载；
10 名均不在 stream145 provider/override 名单，
逐名带引号出现恰 3 处（core_externs/族名单/
emit_core）。
本段后无臂残余 429 名（完工 fresh 盘点：
登记臂 788 名 = 简单臂771 + 特殊臂10 +
ee_emit/push_f64/set_f64/field_f64/write_f64
条件臂5 + 三引用臂2，core-简单臂 446 含特殊/
条件/三引用臂17，残余 429；其后首名
sa_regex_match_list_free）。

## 登记臂

`core_batch_refs` sa_regex_compile 臂后加
10 臂，guard 镜像 emit_core
（sa_regex_free 58414、
sa_regex_group_count 58412、
sa_regex_group_len 58402、
sa_regex_group_ptr 58397、
sa_regex_group_start 58407、
sa_regex_match 58392、
sa_regex_match_all 58418、
sa_regex_match_free 58416、
sa_regex_match_list_at 58425、
sa_regex_match_list_count 58423，均为基线行号）：
sa_regex_free `n>=1` 经
sa_cx_rx_free_prog；
sa_regex_group_count `n>=1` 经
sa_cx_rx_group_count；
sa_regex_group_len `n>=2` 经
sa_cx_rx_group_len；
sa_regex_group_ptr `n>=2` 经
sa_cx_rx_group_ptr；
sa_regex_group_start `n>=2` 经
sa_cx_rx_group_start；
sa_regex_match `n>=3` 经
sa_cx_rx_do_match；
sa_regex_match_all `n>=3` 经
sa_cx_rx_match_all；
sa_regex_match_free `n>=1` 经
sa_cx_rx_free_match；
sa_regex_match_list_at `n>=2` 经
sa_cx_rx_list_at；
sa_regex_match_list_count `n>=1` 经
sa_cx_rx_list_count。
10 名单 helper value、无空引用、无条件引用、
无 status（无 sa_fr 真状态）。

红探针先行（基线 minim）：逐名 uncovered1/
`untagged|<名>||false|true`；10 名同形
aligned319/families12/declared220/named238/
unnamed81/ref_edges1699。C md5
sa_regex_free
`4cb52cbd6a9586b143b049baeab60974` 12830B、
sa_regex_group_count
`6c75847dbd19a5f4ddf5556266ea2a64` 12864B、
sa_regex_group_len
`36e78b49916eef535b5de0aa2aa0f11f` 13232B、
sa_regex_group_ptr
`f2aa8ddfd773d696c57787f2df5343b7` 23748B、
sa_regex_group_start
`69c839a8dfcb7935a46a3b9537e4234f` 13227B、
sa_regex_match
`d20008671a4477e3cda9b59b2c307c89` 40634B、
sa_regex_match_all
`7c41d16f8ec83820e64257b9bf9f6eba` 40828B、
sa_regex_match_free
`20b254c6ea0f5ed7c938281c9d8d16c4` 12867B、
sa_regex_match_list_at
`225f4607bab1d32ffbacd788664e6924` 14891B、
sa_regex_match_list_count
`e991962251cad14d5337b79cccd92907` 12844B；
10 名合源 aligned319/uncovered1（仅
sa_regex_free 一条 untagged：10 个
body 连续发射、细块记账只首个落 untagged 条，
如实登记不按 10 冒称）/families12/declared220/
named238/unnamed81/ref_edges1699，
C 55253B md5
`cdc8f843c9f7326e359e297306fbae46`。

补臂后：逐名 uncovered0，10 名 aligned320/
families13/declared221/named239
（ref_edges free/group_count/match_free/
match_list_count 1703、group_len/group_ptr/
group_start/match_list_at 1704、match/
match_all 1705），
**C md5 逐名同基线**；合源
aligned329/uncovered0/families22/declared230/
named248/unnamed81/ref_edges1747，
**C md5 同基线**。
语义变化明示：10 名形状由 untagged 保守 root 转登记
extern_core root，生成字节不变。

pin 红验：blocklist203 7 检单独跑范围 2360-2366
7/0 全绿；对基线 emit_c（be1421c）同范围跑
3 过/4 红（merged10_family_covers、
merged10_decl_conditional、verdict_registration_only、
report_fields_byte_eq 4 个 pin 检 FAIL；
synthetic_shadow_uncut、accounting_identities、
escapes_independent 三个不变式检 ok）。
旧 pin 无需同步（a4 全绿，无计数漂移）。

## 验证读数

- hello md5 `c522e7de0392ba0f47aab8e55550d8fc` 35049B
  不变（fresh 复核）。
- 478 四模式语料：with C 363，四模式总量与段202 全同
  （escape 32390255 / default 17616826 / shrink_only
  17620004 / pool_only 32385693），**对段202
  corpus-after 字段 diffs 0、dual 差 0**（1452 份 md5，
  478 行逐行相等，corpus-after.jsonl 逐字节同）；
  fam_aligned 94606、uncovered 0、families 5922、
  declared 55099、ref_edges_source 457150、
  cp_candidates 10456=cp_fine、cp_coarse 0、
  cp_pooled 53、cp_replacements 267、straddle 363
  全同（corpus log 除 elapsed 外与段202 逐字同）。
- suite 分段（TMPDIR 落 `.tmp/stream203/tmpdir`，judge
  by failing names）：A 450+450+450+1338、B 426、
  tail 13，合计 **3127 检**（基线 3120 + pin203 新增
  7 = 3127 检，A4 含 7 名全 ok），**3127 全绿**。
  日志 md5：a1 `9d453a81`、
  a2 `1ffaca1d`、a3 `234c347d`、a4 `1a287701`、
  b `c6cf2b7d`、tail `e8e34230`
  （a1/a2/a3/b/tail 同段202）。
- 478 全扫（interp vs C）：原始 match345 / mismatch0 /
  emit_reject115 / match_stub5 / stub_surface3 /
  timeout10，silent0；单跑 30s 复核
  acfa451075/ad9bab9cfa/e4bc24474d
  解决（interp/C rc0 stdout 同；29755ec96b 本轮
  全扫内已 match），有效口径
  match348/timeout7，与段202 同。
  b035b476ae thr_sig interp 30s 仍 timeout、C rc8（已知）。
- registry：change_log 241->242（合并段只进一位），
  末条 stream203-merged10-arms ruling_relay 0（用户
  主会话放行、无 relay 号）type 改 entry_id -；
  entries/candidates/tombstones 23/0/18 不变，
  layers A=24 B=12 C=5 不变；evidence
  `known-fork-registry-stream203-evidence-20270101.jsonl`
  9 行；validate ok、generate/check-view ok、
  gate --expect 23,0,18 ok；registry_sha256
  `fa2075883c0822cce6ea327630101938f4ce3b65699617ae7e8e13aa07478cbb`。

## 残留面（如实登记，不冒充全清）

1. core 名无 core_batch_refs 登记臂仍 429 名（本段盘点
   439 - 本批 10；含 process_ext 通用臂 16 名），语料外
   minim uncovered=1 形仍在，后续按用户放行小族合并
   每段约10名一批。
2. `family_span.fs_cut` 字段与分析侧 uncut 分支保留
   （段164 残留 1，shadow/cut 机制本身）。
3. 细块 refs 仍 span 词法标识符派生（段164 残留 2）。
4. 动态族 piece 名声明标识符匹配（段164 残留 3）。
5. report 退役字段恒 0 保留 JSON 形状（段164 残留 5）。
6. 47 类型差与本段正交，待 BEAR，未碰。
7. regex 本批10名登记已闭合。

## 未动

held（residual11/21/24/25、inventory166 opendir/
169 recvfrom、resweep99、SAB）未碰；默认流式未切
（仍 shadow）；未合并 ruili-c；未发 relay、
未改 processed.json/memory。staging 只落 `~/workspace` 内
（`.tmp/stream203/` 树内 scratch）。禁整 env/ps 探查已遵守，
凭证行未记录转发。只做这一段，未开下一段。
