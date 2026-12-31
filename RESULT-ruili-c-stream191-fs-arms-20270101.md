# RESULT 段191 fs 10 名登记臂（2027-01-01）

依据：用户 2026-12-31 18:30 CST 主会话放行「放行段173
执行，后续小族合并成每段约10名一批」；本轮只收段191
（自盘点定族承 sa_fs_dir_buffer_len 之后 residual
字母序前 10 名，change_log 只进一位）。
工作树 `~/workspace/ocaml-sci-panic-residual-design`，
分支 `ruili-c-panic-residual-design`，基线头 `810e430`
（段190 RESULT，已推远端回读）。

## 提交链（本地五提交，本段推送回读见汇报）

| 提交 | 内容 |
|---|---|
| `86bfe06` | DESIGN：盘点（无臂 559 名）、选族、红探针、字节不变证明 |
| `c85de15` | 实现：`core_batch_refs` 加 10 臂（lib/emit_c.ml +39 行） |
| `7e34684` | pin：blocklist191 7 检，红验先行（基线 4 pin 红/实现后绿） |
| `e4a442a` | registry change_log 229->230 + evidence 9 行 |
| 本文件 | RESULT |

每提交带 user release 2026-12-31 18:30 与段号。
`bin/main.ml`、`lib/compile.ml` 相对基线 diff0。改动
文件全清单：DESIGN 本段文件、`lib/emit_c.ml`、
`test/test_sci.ml`、`known-fork-registry.json`、
`known-fork-registry.md`、
`known-fork-registry-stream191-evidence-20270101.jsonl`、
`tools/known_fork_registry_harness.py`、本 RESULT。

## 盘点与选族

core_externs 1217 名，core_batch_refs 登记臂 658 名
（简单臂647 + 特殊臂10 + ee_emit 条件臂1），
**无登记臂 559 名**（含 process_ext 通用臂 16 名
本段不碰）：478 语料 uncovered0 只是语料触发面，
语料外无臂名 minim 仍 uncovered=1，残余面远未清。
选 residual 字母序前 10 名（承
sa_fs_dir_buffer_len 之后）：
sa_fs_dir_entries_bulk（1089 行）、
sa_fs_dir_entries_entry（1087 行）、
sa_fs_dir_entries_free（1088 行）、
sa_fs_dir_entries_len（1086 行）、
sa_fs_dir_entry_file_name_len（1093 行）、
sa_fs_dir_entry_file_name_ptr（1091 行）、
sa_fs_dir_entry_free（1096 行）、
sa_fs_dir_entry_ino（1095 行）、
sa_fs_dir_entry_kind（1094 行）、
sa_fs_dir_entry_name_len（1092 行），无一已登记、
无一在 held 名单（残余名单中无 opendir/recvfrom/
readv/recvmsg 形名）。helper 闭包已由既有 fs 族
承载；10 名不在 stream145 provider/override 名单。
本段后无臂残余 549 名（完工 fresh 盘点：
登记臂 668 名 = 简单臂657 + 特殊臂10 +
ee_emit 条件臂1，core-简单臂 560 含特殊/条件臂11，
残余 549；其后首名 sa_fs_dir_entry_name_ptr）。

## 登记臂

`core_batch_refs` sa_fs_dir_buffer_len 臂后加
10 臂，guard 镜像 emit_core
（sa_fs_dir_entries_bulk 59933、
sa_fs_dir_entries_entry 59923、
sa_fs_dir_entries_free 59929、
sa_fs_dir_entries_len 59918、
sa_fs_dir_entry_file_name_len 59945、
sa_fs_dir_entry_file_name_ptr 59939、
sa_fs_dir_entry_free 59929、
sa_fs_dir_entry_ino 59955、
sa_fs_dir_entry_kind 59950、
sa_fs_dir_entry_name_len 59944）：
sa_fs_dir_entries_bulk `n>=3` 经
sa_cx_fs_dir_bulk；
sa_fs_dir_entries_entry `n>=5` 经
sa_cx_fs_dir_entries_entry；
sa_fs_dir_entries_free `n>=1` 经
sa_cx_fs_dir_free；
sa_fs_dir_entries_len `n>=1` 经
sa_cx_fs_dir_entries_len；
sa_fs_dir_entry_file_name_len `n>=1` 经
sa_cx_fs_dir_entry_field；
sa_fs_dir_entry_file_name_ptr `n>=1` 经
sa_cx_fs_dir_entry_name_ptr；
sa_fs_dir_entry_free `n>=1` 经
sa_cx_fs_dir_free；
sa_fs_dir_entry_ino `n>=1` 经
sa_cx_fs_dir_entry_field；
sa_fs_dir_entry_kind `n>=1` 经
sa_cx_fs_dir_entry_field；
sa_fs_dir_entry_name_len `n>=1` 经
sa_cx_fs_dir_entry_field。
10 名单 helper value（6 个 helper，
sa_cx_fs_dir_free 两名共用、
sa_cx_fs_dir_entry_field 四名共用）、
无空引用、无条件引用（参数形只有 int_p/ptr_p
纯铸型，无 float_p，故无 sa_f64 条件引用形）、
无 status 臂。

红探针先行（基线 minim）：逐名 uncovered1/
`untagged|<名>||false|true`；10 名同形
aligned769/families13/declared434/named453/
unnamed316/ref_edges6935。C md5
sa_fs_dir_entries_bulk
`faad2b6c5c0ecea43f818e10e818dea8` 39265B、
sa_fs_dir_entries_entry
`adddc9fb6e24070d44441f79d89fe706` 62860B、
sa_fs_dir_entries_free
`4f6d4d0c4797ea13583a7b942bb7fc8e` 27183B、
sa_fs_dir_entries_len
`db6b1feeffd1c931db1fd0f4fde03867` 26969B、
sa_fs_dir_entry_file_name_len
`ec95d4d075a3f4419c8d9397576120c2` 27242B、
sa_fs_dir_entry_file_name_ptr
`78e811b03cedce1781688b9b74d1e1b5` 38204B、
sa_fs_dir_entry_free
`f51979071458475c829dcaf9c35504ac` 27177B、
sa_fs_dir_entry_ino
`52c30c74ebc362a6171f6008033ea656` 27212B、
sa_fs_dir_entry_kind
`811eb3408c7eb5b4520744764dd22519` 27215B、
sa_fs_dir_entry_name_len
`7e869e2386ab00c44cd41462389c09d8` 27227B；
10 名合源 aligned769/uncovered1（仅
sa_fs_dir_entries_bulk 一条 untagged：10 个
body 连续发射、细块记账只首个落 untagged 条，
如实登记不按 10 冒称）/families13/declared434/
named453/unnamed316/ref_edges6935，
C 68338B md5
`0c13daa798858920c02bf100441e5adc`。

补臂后：逐名 uncovered0，aligned770/families14/
declared435/named454（ref_edges bulk 6941、
entry 6943、余 8 名 6939），
**C md5 逐名同基线**；合源
aligned779/uncovered0/families23/declared444/
named463/unnamed316/ref_edges6981，
**C md5 同基线**。
语义变化明示：10 名形状由 untagged 保守 root 转登记
extern_core root，生成字节不变。

pin 红验：blocklist191 7 检单独跑范围 2276-2282
7/0 全绿；对基线 emit_c（810e430）同范围跑
3 过/4 红（merged10_family_covers、
merged10_decl_conditional、verdict_registration_only、
report_fields_byte_eq 4 个 pin 检 FAIL；
synthetic_shadow_uncut、accounting_identities、
escapes_independent 三个不变式检 ok）。旧 pin 无一
需同步（suite 全段实测）。

## 验证读数

- hello md5 `c522e7de0392ba0f47aab8e55550d8fc` 35049B
  不变（fresh 复核）。
- 478 四模式语料：with C 363，四模式总量与段190 全同
  （escape 32390255 / default 17616826 / shrink_only
  17620004 / pool_only 32385693），**对段190
  corpus-after 字段 diffs 0、dual 差 0**（1452 份 md5，
  478 行逐行相等，corpus-after.jsonl 逐字节同）；
  fam_aligned 94606、uncovered 0、families 5922、
  declared 55099、ref_edges_source 457150、
  cp_candidates 10456=cp_fine、cp_coarse 0、
  cp_pooled 53、cp_replacements 267、straddle 363
  全同（corpus log 除 elapsed 外与段190 逐字同）。
- suite 分段（TMPDIR 落 `.tmp/stream191/tmpdir`，judge
  by failing names）：A 450+450+450+1254、B 426、
  tail 13，合计 **3043 检**（基线 3036 + pin191 新增
  7 = 3043 检，A4 含 7 名全 ok），3042 过 1 红：
  `emit_c core_http_client_sse`（a2 范围535，
  loopback 环境红——impl 单跑范围535 过、基线
  emit_c 同范围同 FAIL，基线复现判环境性，非本段
  引入；`emit_c core_http_client` 与
  `emit_c core_pty` 本轮均过）。A 分段跑
  （test 变体已恢复）。日志 md5：a1 `9d453a81`、
  a2 `2972a148`、a3 `234c347d`、a4 `d66baf66`、
  b `c6cf2b7d`、tail `e8e34230`
  （a1/a3/b/tail 同段190）。
- 478 全扫（interp vs C）：match344 / mismatch0 /
  emit_reject115 / match_stub5 / stub_surface3 /
  timeout11，silent0；单跑 30s 复核
  29755ec96b/acfa451075/ad9bab9cfa/e4bc24474d
  解决（interp/C rc0 stdout 同；9167d8f1f9
  本轮全扫已 match），有效口径
  match348/timeout7，与段190 同。
  b035b476ae thr_sig interp 30s 仍 timeout、C rc8（已知）。
- registry：change_log 229->230（合并段只进一位），
  末条 stream191-merged10-arms ruling_relay 0（用户
  主会话放行、无 relay 号）type 改 entry_id -；
  entries/candidates/tombstones 23/0/18 不变，
  layers A=24 B=12 C=5 不变；evidence
  `known-fork-registry-stream191-evidence-20270101.jsonl`
  9 行；validate ok、generate/check-view ok、
  gate --expect 23,0,18 ok；registry_sha256
  `6fce98b331f6ce9aefb4023e05871cadc8958c76983f38cd41bcfddb57a7237b`。

## 残留面（如实登记，不冒充全清）

1. core 名无 core_batch_refs 登记臂仍 549 名（本段盘点
   559 - 本批 10；含 process_ext 通用臂 16 名），语料外
   minim uncovered=1 形仍在，后续按用户放行小族合并
   每段约10名一批。
2. `family_span.fs_cut` 字段与分析侧 uncut 分支保留
   （段164 残留 1，shadow/cut 机制本身）。
3. 细块 refs 仍 span 词法标识符派生（段164 残留 2）。
4. 动态族 piece 名声明标识符匹配（段164 残留 3）。
5. report 退役字段恒 0 保留 JSON 形状（段164 残留 5）。
6. 47 类型差与本段正交，待 BEAR，未碰。
7. fs 本批10名登记已闭合。

## 未动

held（residual11/21/24/25、inventory166 opendir/
169 recvfrom、resweep99、SAB）未碰；默认流式未切
（仍 shadow）；未合并 ruili-c；未发 relay、
未改 processed.json/memory。staging 只落 `~/workspace` 内
（`.tmp/stream191/` 树内 scratch）。禁整 env/ps 探查已遵守，
凭证行未记录转发。只做这一段，未开下一段。
