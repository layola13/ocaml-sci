# RESULT 段190 cookie/fs 10 名登记臂（2027-01-01）

依据：用户 2026-12-31 18:30 CST 主会话放行「放行段173
执行，后续小族合并成每段约10名一批」；本轮只收段190
（自盘点定族承 sa_cookie_set_http_only 之后 residual
字母序前 10 名，change_log 只进一位）。
工作树 `~/workspace/ocaml-sci-panic-residual-design`，
分支 `ruili-c-panic-residual-design`，基线头 `2ffdb5f`
（段189 RESULT，已推远端回读）。

## 提交链（本地五提交，本段推送回读见汇报）

| 提交 | 内容 |
|---|---|
| `f9368c3` | DESIGN：盘点（无臂 569 名）、选族、红探针、字节不变证明 |
| `40dea11` | 实现：`core_batch_refs` 加 10 臂（lib/emit_c.ml +39 行） |
| `01556e7` | pin：blocklist190 7 检，红验先行（基线 4 pin 红/实现后绿） |
| `d8a0354` | registry change_log 228->229 + evidence 9 行 |
| 本文件 | RESULT |

每提交带 user release 2026-12-31 18:30 与段号。
`bin/main.ml`、`lib/compile.ml` 相对基线 diff0。改动
文件全清单：DESIGN 本段文件、`lib/emit_c.ml`、
`test/test_sci.ml`、`known-fork-registry.json`、
`known-fork-registry.md`、
`known-fork-registry-stream190-evidence-20270101.jsonl`、
`tools/known_fork_registry_harness.py`、本 RESULT。

## 盘点与选族

core_externs 1217 名，core_batch_refs 登记臂 648 名
（简单臂637 + 特殊臂10 + ee_emit 条件臂1），
**无登记臂 569 名**（含 process_ext 通用臂 16 名
本段不碰）：478 语料 uncovered0 只是语料触发面，
语料外无臂名 minim 仍 uncovered=1，残余面远未清。
选 residual 字母序前 10 名（承
sa_cookie_set_http_only 之后）：
sa_cookie_set_max_age（695 行）、
sa_cookie_set_partitioned（699 行）、
sa_cookie_set_path（693 行）、
sa_cookie_set_same_site（700 行）、
sa_cookie_set_secure（697 行）、
sa_cookie_value（682 行）、
sa_fs_chown（1115 行）、
sa_fs_dir_buffer_data（1082 行）、
sa_fs_dir_buffer_free（1084 行）、
sa_fs_dir_buffer_len（1083 行），无一已登记、
无一在 held 名单（残余名单中无 opendir/recvfrom/
readv/recvmsg 形名）。helper 闭包已由既有
cookie/fs 族承载；10 名不在 stream145
provider/override 名单。本段后无臂残余 559 名
（完工 fresh 盘点：登记臂 658 名 = 简单臂647 +
特殊臂10 + ee_emit 条件臂1，core-简单臂 570
含特殊/条件臂11，残余 559；其后首名
sa_fs_dir_entries_bulk）。

## 登记臂

`core_batch_refs` sa_cookie_set_http_only 臂后加
10 臂，guard 镜像 emit_core
（sa_cookie_set_max_age 58660、
sa_cookie_set_partitioned 58680、
sa_cookie_set_path 58650、sa_cookie_set_same_site
58685、sa_cookie_set_secure 58670、
sa_cookie_value 58595、sa_fs_chown 60021、
sa_fs_dir_buffer_data 59866、
sa_fs_dir_buffer_free 59874、
sa_fs_dir_buffer_len 59869）：
sa_cookie_set_max_age `n>=2` 经
sa_cx_cookie_set_expiry；
sa_cookie_set_partitioned `n>=2` 经
sa_cx_cookie_set_flag；
sa_cookie_set_path `n>=3` 经
sa_cx_cookie_set_path；
sa_cookie_set_same_site `n>=2` 经
sa_cx_cookie_set_same_site；
sa_cookie_set_secure `n>=2` 经
sa_cx_cookie_set_flag；
sa_cookie_value `n>=3` 经
sa_cx_cookie_read_string；
sa_fs_chown `n>=6` 经 sa_cx_fs_chown；
sa_fs_dir_buffer_data `n>=1` 经
sa_cx_fs_buffer_data；
sa_fs_dir_buffer_free `n>=1` 经
sa_cx_fs_i63 + sa_fmt_free；
sa_fs_dir_buffer_len `n>=1` 经
sa_cx_fs_i63 + sa_fmt_len。
8 名单 helper value + 2 名双 helper（偏差明示：
dir_buffer_free/len body 为
sa_fmt_free/sa_fmt_len((uint64_t)sa_cx_fs_i63(...))，
臂同列两 helper，仿段117 sa_fs_read_buffer_len/free
既有臂形；与段189 全单 helper 不同，逐名现读
发现、minim byte-identical 实测为准，10 名全合）、
无空引用、无条件引用（参数形只有 u64_p/ptr_p/int_p
纯铸型，无 float_p，故无 sa_f64 条件引用形）、
无 status 臂。

红探针先行（基线 minim）：逐名 uncovered1/
`untagged|<名>||false|true`；cookie 6 名同形
aligned330/families12/declared239/named255/
unnamed75/ref_edges1297，fs 4 名同形
aligned769/families13/declared434/named453/
unnamed316/ref_edges6935。C md5
sa_cookie_set_max_age
`99486c2d6ef63b6375476711d2799cf1` 11314B、
sa_cookie_set_partitioned
`ee37e83f48d5228aeb5c5690a32abaa6` 11237B、
sa_cookie_set_path
`c70abc09cef4945ce71ee3b548f8bbc2` 31225B、
sa_cookie_set_same_site
`4e2527946c1a129e7623bd22483c560e` 11076B、
sa_cookie_set_secure
`2047561b012294671cc4d1c600289a96` 11222B、
sa_cookie_value
`2ec5a8af7ff216de17a8d40f0a8a556f` 50237B、
sa_fs_chown
`f1be2ee5bdfd55c866a1ff7b64adae9e` 47099B、
sa_fs_dir_buffer_data
`ff631bbd58cfd818c20ddc05c47d185b` 38763B、
sa_fs_dir_buffer_free
`52a27068e115b65cebadc3830659366d` 34433B、
sa_fs_dir_buffer_len
`264f8db9e681aa2719f2a4f8aab2532b` 28172B；
10 名合源 aligned873/uncovered1（仅
sa_cookie_set_max_age 一条 untagged：10 个
body 连续发射、细块记账只首个落 untagged 条，
如实登记不按 10 冒称）/families15/declared530/
named549/unnamed324/ref_edges7445，
C 79528B md5
`200ead41905001ad3c7f027afc9bd760`。

补臂后：逐名 uncovered0，cookie 6 名
aligned331/families13/declared240/named256
（ref_edges set_max_age 1302、set_partitioned
1302、set_path 1303、set_same_site 1302、
set_secure 1302、value 1303），fs 4 名
aligned770/families14/declared435/named454
（ref_edges chown 6944、dir_buffer_data 6939、
dir_buffer_free 6940、dir_buffer_len 6940），
**C md5 逐名同基线**；合源
aligned883/uncovered0/families25/declared540/
named559/unnamed324/ref_edges7500，
**C md5 同基线**。
语义变化明示：10 名形状由 untagged 保守 root 转登记
extern_core root，生成字节不变。

pin 红验：blocklist190 7 检单独跑范围 2269-2275
7/0 全绿；对基线 emit_c（2ffdb5f）同范围跑
3 过/4 红（merged10_family_covers、
merged10_decl_conditional、verdict_registration_only、
report_fields_byte_eq 4 个 pin 检 FAIL；
synthetic_shadow_uncut、accounting_identities、
escapes_independent 三个不变式检 ok）。旧 pin 无一
需同步（suite 全段实测）。

## 验证读数

- hello md5 `c522e7de0392ba0f47aab8e55550d8fc` 35049B
  不变（fresh 复核）。
- 478 四模式语料：with C 363，四模式总量与段189 全同
  （escape 32390255 / default 17616826 / shrink_only
  17620004 / pool_only 32385693），**对段189
  corpus-after 字段 diffs 0、dual 差 0**（1452 份 md5，
  478 行逐行相等，corpus-after.jsonl 逐字节同）；
  fam_aligned 94606、uncovered 0、families 5922、
  declared 55099、ref_edges_source 457150、
  cp_candidates 10456=cp_fine、cp_coarse 0、
  cp_pooled 53、cp_replacements 267、straddle 363
  全同（corpus log 除 elapsed 外与段189 逐字同）。
- suite 分段（TMPDIR 落 `.tmp/stream190/tmpdir`，judge
  by failing names）：A 450+450+450+1247、B 426、
  tail 13，合计 **3036 检**（基线 3029 + pin190 新增
  7 = 3036 检，A4 含 7 名全 ok），3035 过 1 红：
  `emit_c core_http_client`（a2，loopback 环境红——
  impl 单跑范围533 复现 FAIL、基线 emit_c 同范围
  同 FAIL，基线复现判环境性，非本段引入；
  `emit_c core_pty` 本轮过）。A 分段跑（a1+a2/a3+a4，
  test 变体已恢复）。日志 md5：a1 `9d453a81`、
  a2 `c927b9bb`、a3 `234c347d`、a4 `7f31c99b`、
  b `c6cf2b7d`、tail `e8e34230`
  （a1/a3/b/tail 同段189）。
- 478 全扫（interp vs C）：match345 / mismatch0 /
  emit_reject115 / match_stub5 / stub_surface3 /
  timeout10，silent0；单跑 30s 复核
  acfa451075/ad9bab9cfa/e4bc24474d
  解决（interp/C rc0 stdout 同；29755ec96b/
  9167d8f1f9 本轮全扫已 match），有效口径
  match348/timeout7，与段189 同。
  b035b476ae thr_sig interp 30s 仍 timeout、C rc8（已知）。
- registry：change_log 228->229（合并段只进一位），
  末条 stream190-merged10-arms ruling_relay 0（用户
  主会话放行、无 relay 号）type 改 entry_id -；
  entries/candidates/tombstones 23/0/18 不变，
  layers A=24 B=12 C=5 不变；evidence
  `known-fork-registry-stream190-evidence-20270101.jsonl`
  9 行；validate ok、generate/check-view ok、
  gate --expect 23,0,18 ok；registry_sha256
  `683cf6262ad2ae230bc224fe3c744061ec8168b23cad12ce8b2d49244294d52f`。

## 残留面（如实登记，不冒充全清）

1. core 名无 core_batch_refs 登记臂仍 559 名（本段盘点
   569 - 本批 10；含 process_ext 通用臂 16 名），语料外
   minim uncovered=1 形仍在，后续按用户放行小族合并
   每段约10名一批。
2. `family_span.fs_cut` 字段与分析侧 uncut 分支保留
   （段164 残留 1，shadow/cut 机制本身）。
3. 细块 refs 仍 span 词法标识符派生（段164 残留 2）。
4. 动态族 piece 名声明标识符匹配（段164 残留 3）。
5. report 退役字段恒 0 保留 JSON 形状（段164 残留 5）。
6. 47 类型差与本段正交，待 BEAR，未碰。
7. cookie/fs 本批10名登记已闭合。

## 未动

held（residual11/21/24/25、inventory166 opendir/
169 recvfrom、resweep99、SAB）未碰；默认流式未切
（仍 shadow）；未合并 ruili-c；未发 relay、
未改 processed.json/memory。staging 只落 `~/workspace` 内
（`.tmp/stream190/` 树内 scratch）。禁整 env/ps 探查已遵守，
凭证行未记录转发。只做这一段，未开下一段。
