# RESULT 段210 multipart/net 10 名登记臂（2027-01-01）

依据：用户 2026-12-31 18:30 CST 主会话放行「放行段173
执行，后续小族合并成每段约10名一批」，2027-01-01 18:37
主会话确认维持约10名/段；muse relay112688 派段210；
段209已完工推回读（头
5a72b1c8f72c37f8ee0d14fbb9ebda1c9d9d0685、登记臂848、
无臂残余369、suite3169分段、478 mismatch0、
change_log248）。本轮只收段210
（自盘点定族承 sa_std_multipart_part_name 起
residual 字母序前 10 名，change_log 只进一位），
不发 relay、不开下一段。
工作树 `~/workspace/ocaml-sci-panic-residual-design`，
分支 `ruili-c-panic-residual-design`，基线头 `5a72b1c`
（段209 RESULT，已推远端回读）。

## 提交链（本地五提交，本段推送回读见汇报）

| 提交 | 内容 |
|---|---|
| `08e455d` | DESIGN：盘点（无臂 369 名）、选族、红探针、字节不变证明 |
| `acbf56c` | 实现：`core_batch_refs` 加 10 臂（lib/emit_c.ml +43 行） |
| `8cc2fa8` | pin：blocklist210 7 检，红验先行（基线 4 pin 红/实现后绿；无旧 pin 计数同步，见下） |
| `f4904f1` | registry change_log 248->249 + evidence 9 行 |
| 本文件 | RESULT |

每提交带 user release 2026-12-31 18:30 与段号。
`bin/main.ml`、`lib/compile.ml` 相对基线 diff0。改动
文件全清单：DESIGN 本段文件、`lib/emit_c.ml`、
`test/test_sci.ml`、`known-fork-registry.json`、
`known-fork-registry.md`、
`known-fork-registry-stream210-evidence-20270101.jsonl`、
`tools/known_fork_registry_harness.py`、本 RESULT。

## 盘点与选族

core_externs 1217 名，core_batch_refs 登记臂 848 名
（简单臂831 + 特殊臂10 + ee_emit/push_f64/set_f64/
field_f64/write_f64 条件臂5 + 三引用臂2），
**无登记臂 369 名**（含 process_ext 通用臂 16 名
本段不碰）：478 语料 uncovered0 只是语料触发面，
语料外无臂名 minim 仍 uncovered=1，残余面远未清。
选 residual 字母序前 10 名（承
sa_std_multipart_part_header 之后，跳过
已登记特殊/条件/三引用臂）：
sa_std_multipart_part_name（514 行）、
sa_std_net_addr_format（1403 行）、
sa_std_net_addr_list_free（1407 行）、
sa_std_net_addr_list_next（1404 行）、
sa_std_net_addr_list_remaining（1405 行）、
sa_std_net_addr_list_reset（1406 行）、
sa_std_net_addr_reverse_lookup（1408 行）、
sa_std_net_error_code_from_native_error（1418 行）、
sa_std_net_error_code_from_posix_errno（1416 行）、
sa_std_net_error_code_from_status（1415 行），
无一已登记、无一在 held 名单
（残余名单中无 opendir/recvfrom/readv/recvmsg
形名）。helper 闭包已由既有 probe 族承载；
10 名均不在 stream145 provider/override 名单，
逐名带引号出现恰 3 处（core_externs/probe_externs/
emit_core）。
本段后无臂残余 359 名（完工 fresh 盘点：
登记臂 858 名 = 简单臂841 + 特殊臂10 +
ee_emit/push_f64/set_f64/field_f64/write_f64
条件臂5 + 三引用臂2，core-简单臂 376 含特殊/
条件/三引用臂17，残余 359；其后首名
sa_std_net_error_code_from_wsa_error）。

## 登记臂

`core_batch_refs`
sa_std_multipart_part_header 臂后加
10 臂，guard 镜像 emit_core
（sa_std_multipart_part_name 58622、
sa_std_net_addr_format 61757、
sa_std_net_addr_list_free 61772、
sa_std_net_addr_list_next 61761、
sa_std_net_addr_list_remaining 61765、
sa_std_net_addr_list_reset 61769、
sa_std_net_addr_reverse_lookup 61775、
sa_std_net_error_code_from_native_error 61810、
sa_std_net_error_code_from_posix_errno 61804、
sa_std_net_error_code_from_status 61801，
均为基线行号）：
sa_std_multipart_part_name `n>=5` 经
sa_cx_mp_part_field；
sa_std_net_addr_format `n>=4` 经
sa_cx_net_addr_format；
sa_std_net_addr_list_free `n>=1` 经
sa_cx_net_alist_free；
sa_std_net_addr_list_next `n>=3` 经
sa_cx_net_alist_next；
sa_std_net_addr_list_remaining `n>=2` 经
sa_cx_net_alist_remaining；
sa_std_net_addr_list_reset `n>=1` 经
sa_cx_net_alist_reset；
sa_std_net_addr_reverse_lookup `n>=4` 经
sa_cx_net_addr_reverse；
sa_std_net_error_code_from_native_error `n>=1` 经
sa_cx_net_err_from_posix；
sa_std_net_error_code_from_posix_errno `n>=1` 经
sa_cx_net_err_from_posix；
sa_std_net_error_code_from_status `n>=1` 经
sa_cx_net_err_from_status。
10 名单 helper value、无空引用、无条件引用、
无 status（无 sa_fr 真状态）。

红探针先行（基线 minim）：逐名 uncovered1/
`untagged|<名>||false|true`；part_name
aligned282/families12/declared183/named199/
unnamed83/ref_edges1052，net 九名同形
aligned777/families15/declared437/named456/
unnamed321/ref_edges6943。C md5
sa_std_multipart_part_name
`bcff7261d3b2d828e59d047406f6d3a1` 39965B、
sa_std_net_addr_format
`4ac0b1c98c7b80796bbc9523ef5b57a4` 55974B、
sa_std_net_addr_list_free
`593542f9e93e78d2c138bee1b38e0df4` 27336B、
sa_std_net_addr_list_next
`223ef75ae2bb7f960ad7fc48d2fd3256` 56739B、
sa_std_net_addr_list_remaining
`d0065ed9f67eef49ed76bb972e806d34` 55084B、
sa_std_net_addr_list_reset
`285afe67f0f2f1dd7a506d71956638ff` 27165B、
sa_std_net_addr_reverse_lookup
`80888600a77cbdeb4e7f4615276ead5f` 55265B、
sa_std_net_error_code_from_native_error
`a14051ed2fc39aaa6208696383de78e4` 27393B、
sa_std_net_error_code_from_posix_errno
`f1ed20312517223eb7ae99b4d5fe14bd` 27390B、
sa_std_net_error_code_from_status
`abc479a02b0def59d34dc97781aee799` 27050B；
10 名合源 aligned833/uncovered1（仅
sa_std_multipart_part_name 一条 untagged：
10 个 body 连续发射、细块记账只首个落 untagged 条，
如实登记不按 10 冒称）/families17/declared477/
named496/unnamed337/ref_edges7208，
C 70406B md5
`84abec698cc0f1f380398b1e484ea3c4`。

补臂后：逐名 uncovered0，part_name
aligned283/families13/declared184/named200/
unnamed83/ref_edges1060，net 九名
aligned778/families16/declared438/named457/
unnamed321（ref_edges addr_list_free/
addr_list_reset/error 三名 6947、
addr_list_remaining 6948、addr_list_next 6949、
addr_format/addr_reverse_lookup 6950），
**C md5 逐名同基线**；合源
aligned843/uncovered0/families27/declared487/
named506/unnamed337/ref_edges7261，
**C md5 同基线**。
语义变化明示：10 名形状由 untagged 保守 root 转登记
extern_core root，生成字节不变。

pin 红验：blocklist210 7 检单独跑范围 2409-2415
7/0 全绿；对基线 emit_c（5a72b1c）同范围跑
3 过/4 红（merged10_family_covers、
merged10_decl_conditional、verdict_registration_only、
report_fields_byte_eq 4 个 pin 检 FAIL；
synthetic_shadow_uncut、accounting_identities、
escapes_independent 三个不变式检 ok）。
无旧 pin 计数同步需求：A4 首跑 1387/0 全绿，
本批名未撞旧 pin 计数（与段209 blocklist111
同步形不同，如实登记）。

## 验证读数

- hello md5 `c522e7de0392ba0f47aab8e55550d8fc` 35049B
  不变（fresh 复核）。
- 478 四模式语料：with C 363，四模式总量与段209 全同
  （escape 32390255 / default 17616826 / shrink_only
  17620004 / pool_only 32385693），**对段209
  corpus-after 字段 diffs 0、dual 差 0**（1452 份 md5，
  478 行逐行相等，corpus-after.jsonl 逐字节同）；
  fam_aligned 94606、uncovered 0、families 5922、
  declared 55099、ref_edges_source 457150、
  cp_candidates 10456=cp_fine、cp_coarse 0、
  cp_pooled 53、cp_replacements 267、straddle 363
  全同（corpus log 除 elapsed 外与段209 逐字同）。
- suite 分段（TMPDIR 落 `.tmp/stream210/tmpdir`，judge
  by failing names）：A 450+450+450+1387、B 426、
  tail 13，合计 **3176 检**（基线 3169 + pin210 新增
  7 = 3176 检，A4 含 7 名全 ok）。全分段全绿，
  本轮无 loopback 环境红。
  日志 md5：a1 `9d453a81`、
  a2 `1ffaca1d`、a3 `234c347d`、a4 `2fec47f0`、
  b `c6cf2b7d`、tail `e8e34230`
  （a1/a3/b/tail 同段209）。
- 478 全扫（interp vs C）：原始 match344 / mismatch0 /
  emit_reject115 / match_stub5 / stub_surface3 /
  timeout11，silent0；单跑 30s 复核
  29755ec96b/e4bc24474d/acfa451075/ad9bab9cfa
  四例解决（interp/C rc0 stdout 同；cf492840ed
  本轮原始即 match），
  有效口径 match348/timeout7，与段209 同。
  b035b476ae thr_sig interp 30s 仍 timeout、C rc8（已知）。
- registry：change_log 248->249（合并段只进一位），
  末条 stream210-merged10-arms ruling_relay 0（用户
  主会话放行、无 relay 号）type 改 entry_id -；
  entries/candidates/tombstones 23/0/18 不变，
  layers A=24 B=12 C=5 不变；evidence
  `known-fork-registry-stream210-evidence-20270101.jsonl`
  9 行；validate ok、generate/check-view ok、
  gate --expect 23,0,18 ok；registry_sha256
  `60efdf035678c585b4487e88f81bb36f34ae017862e61c8e9fe1c8d5d8160b44`。

## 残留面（如实登记，不冒充全清）

1. core 名无 core_batch_refs 登记臂仍 359 名（本段盘点
   369 - 本批 10；含 process_ext 通用臂 16 名），语料外
   minim uncovered=1 形仍在，后续按用户放行小族合并
   每段约10名一批。
2. `family_span.fs_cut` 字段与分析侧 uncut 分支保留
   （段164 残留 1，shadow/cut 机制本身）。
3. 细块 refs 仍 span 词法标识符派生（段164 残留 2）。
4. 动态族 piece 名声明标识符匹配（段164 残留 3）。
5. report 退役字段恒 0 保留 JSON 形状（段164 残留 5）。
6. 47 类型差与本段正交，待 BEAR，未碰。
7. multipart/net 本批10名登记已闭合。

## 未动

held（residual11/21/24/25、inventory166 opendir/
169 recvfrom、resweep99、SAB）未碰；默认流式未切
（仍 shadow）；未合并 ruili-c；未发 relay、
未改 processed.json/memory。staging 只落 `~/workspace` 内
（`.tmp/stream210/` 树内 scratch）。禁整 env/ps 探查已遵守，
凭证行未记录转发。只做这一段，未开下一段。
