# RESULT 段193 fs 10 名登记臂（2027-01-01）

依据：用户 2026-12-31 18:30 CST 主会话放行「放行段173
执行，后续小族合并成每段约10名一批」；muse relay111464
段192收到、立即段193同口径续做。本轮只收段193
（自盘点定族承 sa_fs_file_sync 之后 residual
字母序前 10 名，change_log 只进一位）。
工作树 `~/workspace/ocaml-sci-panic-residual-design`，
分支 `ruili-c-panic-residual-design`，基线头 `3c70a49`
（段192 RESULT，已推远端回读）。

## 提交链（本地五提交，本段推送回读见汇报）

| 提交 | 内容 |
|---|---|
| `fb200e3` | DESIGN：盘点（无臂 539 名）、选族、红探针、字节不变证明 |
| `6670cfd` | 实现：`core_batch_refs` 加 10 臂（lib/emit_c.ml +40 行） |
| `ec39b3a` | pin：blocklist193 7 检，红验先行（基线 4 pin 红/实现后绿；无旧 pin 计数同步需求） |
| `27d395b` | registry change_log 231->232 + evidence 9 行 |
| 本文件 | RESULT |

每提交带 user release 2026-12-31 18:30 与段号。
`bin/main.ml`、`lib/compile.ml` 相对基线 diff0。改动
文件全清单：DESIGN 本段文件、`lib/emit_c.ml`、
`test/test_sci.ml`、`known-fork-registry.json`、
`known-fork-registry.md`、
`known-fork-registry-stream193-evidence-20270101.jsonl`、
`tools/known_fork_registry_harness.py`、本 RESULT。

## 盘点与选族

core_externs 1217 名，core_batch_refs 登记臂 678 名
（简单臂667 + 特殊臂10 + ee_emit 条件臂1），
**无登记臂 539 名**（含 process_ext 通用臂 16 名
本段不碰）：478 语料 uncovered0 只是语料触发面，
语料外无臂名 minim 仍 uncovered=1，残余面远未清。
选 residual 字母序前 10 名（承
sa_fs_file_sync 之后）：
sa_fs_file_sync_data（1008 行）、
sa_fs_file_truncate（1009 行）、
sa_fs_file_write（1004 行）、
sa_fs_file_write_all（1005 行）、
sa_fs_lchown（1116 行）、
sa_fs_read_file（1011 行）、
sa_fs_read_file_base64（1013 行）、
sa_fs_read_file_view（1014 行）、
sa_fs_read_to_string（1012 行）、
sa_fs_set_times_ms（1112 行），无一已登记、
无一在 held 名单（残余名单中无 opendir/recvfrom/
readv/recvmsg 形名）。helper 闭包已由既有 fs 族
承载；9 名不在 stream145 provider/override 名单，
sa_fs_file_truncate 在 override 名单（16849 行，
emit_provider_override 16875 行），登记臂只作用于
默认模式记账，provider 字节不变（478 diffs0 核）。
本段后无臂残余 529 名（完工 fresh 盘点：
登记臂 688 名 = 简单臂677 + 特殊臂10 +
ee_emit 条件臂1，core-简单臂 540 含特殊/条件臂11，
残余 529；其后首名 sa_fs_watch_add）。

## 登记臂

`core_batch_refs` sa_fs_file_sync 臂后加
10 臂，guard 镜像 emit_core
（sa_fs_file_sync_data 59594、
sa_fs_file_truncate 59596、sa_fs_file_write/
write_all 59588、sa_fs_lchown 60136、
sa_fs_read_file 59606、
sa_fs_read_file_base64 59618、
sa_fs_read_file_view 59624、
sa_fs_read_to_string 59612、
sa_fs_set_times_ms 60131）：
sa_fs_file_sync_data `n>=1` 经
sa_cx_fs_file_sync；
sa_fs_file_truncate `n>=2` 经
sa_cx_fs_file_truncate；
sa_fs_file_write `n>=3` 经 sa_cx_fs_file_write；
sa_fs_file_write_all `n>=3` 经
sa_cx_fs_file_write；
sa_fs_lchown `n>=6` 经 sa_cx_fs_chown；
sa_fs_read_file `n>=3` 经
sa_cx_fs_read_fallible status=true；
sa_fs_read_file_base64 `n>=3` 经
sa_cx_fs_read_fallible status=true；
sa_fs_read_file_view `n>=5` 经
sa_cx_fs_read_view；
sa_fs_read_to_string `n>=3` 经
sa_cx_fs_read_fallible status=true；
sa_fs_set_times_ms `n>=4` 经
sa_cx_fs_set_times。
10 名单 helper value（7 个 helper，write/write_all
共用、read 三名共用）、read 三名 status=true
（sa_fr.status 真状态，先例段117 metadata 四名）、
无空引用、无条件引用（参数形只有 int_p/ptr_p
纯铸型，无 float_p，故无 sa_f64 条件引用形）。

红探针先行（基线 minim）：逐名 uncovered1/
`untagged|<名>||false|true`；10 名同形
aligned769/families13/declared434/named453/
unnamed316/ref_edges6935。C md5
sa_fs_file_sync_data
`3369318ddcd85c5ad0aa1e8d1f3b9e3a` 26948B、
sa_fs_file_truncate
`5d23e163a1fe0badee5a2d1b758ec063` 27803B、
sa_fs_file_write
`9b154b042c1827201a13a210a15b0407` 46685B、
sa_fs_file_write_all
`b60a1950726d22947cd2f64441cf1532` 46697B、
sa_fs_lchown
`aad74bca4a2087a14a2e21294797f9f8` 47102B、
sa_fs_read_file
`95ae2959affc1d98e2df8707b84ed367` 51024B、
sa_fs_read_file_base64
`59b3392b79863e7835be7e35476a749a` 51045B、
sa_fs_read_file_view
`68000bc11f93cd2114557ea0d15e8f14` 64036B、
sa_fs_read_to_string
`acaec0e0b9692d143193a01adead904c` 51039B、
sa_fs_set_times_ms
`1dbe1a8874fdb9d1cdc90017294d791b` 47454B；
10 名合源 aligned769/uncovered1（仅
sa_fs_file_sync_data 一条 untagged：10 个
body 连续发射、细块记账只首个落 untagged 条，
如实登记不按 10 冒称）/families13/declared434/
named453/unnamed316/ref_edges6935，
C 77582B md5
`6adc9572c0d2fc468cf404c2f9792689`。

补臂后：逐名 uncovered0，aligned770/families14/
declared435/named454（ref_edges sync_data6939、
truncate6940、write6941、write_all6941、
lchown6944、read_file6943、read_file_base64 6943、
read_file_view6943、read_to_string6943、
set_times_ms6942），**C md5 逐名同基线**；合源
aligned779/uncovered0/families23/declared444/
named463/unnamed316/ref_edges7004，
**C md5 同基线**。
语义变化明示：10 名形状由 untagged 保守 root 转登记
extern_core root，生成字节不变。

pin 红验：blocklist193 7 检单独跑范围 2290-2296
7/0 全绿；对基线 emit_c（3c70a49）同范围跑
3 过/4 红（merged10_family_covers、
merged10_decl_conditional、verdict_registration_only、
report_fields_byte_eq 4 个 pin 检 FAIL；
synthetic_shadow_uncut、accounting_identities、
escapes_independent 三个不变式检 ok）。
旧 pin 无需同步（a4 全绿，无计数漂移）。

## 验证读数

- hello md5 `c522e7de0392ba0f47aab8e55550d8fc` 35049B
  不变（fresh 复核）。
- 478 四模式语料：with C 363，四模式总量与段192 全同
  （escape 32390255 / default 17616826 / shrink_only
  17620004 / pool_only 32385693），**对段192
  corpus-after 字段 diffs 0、dual 差 0**（1452 份 md5，
  478 行逐行相等，corpus-after.jsonl 逐字节同）；
  fam_aligned 94606、uncovered 0、families 5922、
  declared 55099、ref_edges_source 457150、
  cp_candidates 10456=cp_fine、cp_coarse 0、
  cp_pooled 53、cp_replacements 267、straddle 363
  全同（corpus log 除 elapsed 外与段192 逐字同）。
- suite 分段（TMPDIR 落 `.tmp/stream193/tmpdir`，judge
  by failing names）：A 450+450+450+1268、B 426、
  tail 13，合计 **3057 检**（基线 3050 + pin193 新增
  7 = 3057 检，A4 含 7 名全 ok），3057 过 0 红
  （`emit_c core_http_client`、
  `emit_c core_http_client_sse`、`emit_c core_pty`
  本轮均过，无环境红需基线复现）。A 分段跑
  （test 变体已恢复）。日志 md5：a1 `9d453a81`、
  a2 `1ffaca1d`、a3 `234c347d`、a4 `a727b201`、
  b `c6cf2b7d`、tail `e8e34230`
  （a1/a2/a3/b/tail 同段192）。
- 478 全扫（interp vs C）：match345 / mismatch0 /
  emit_reject115 / match_stub5 / stub_surface3 /
  timeout10，silent0；单跑 30s 复核
  acfa451075/ad9bab9cfa/e4bc24474d
  解决（interp/C rc0 stdout 同；29755ec96b/
  9167d8f1f9 本轮全扫已 match），有效口径
  match348/timeout7，与段192 同。
  b035b476ae thr_sig interp 30s 仍 timeout、C rc8（已知）。
- registry：change_log 231->232（合并段只进一位），
  末条 stream193-merged10-arms ruling_relay 0（用户
  主会话放行、无 relay 号）type 改 entry_id -；
  entries/candidates/tombstones 23/0/18 不变，
  layers A=24 B=12 C=5 不变；evidence
  `known-fork-registry-stream193-evidence-20270101.jsonl`
  9 行；validate ok、generate/check-view ok、
  gate --expect 23,0,18 ok；registry_sha256
  `03de9a0ddf6c5720e49bc529c5207f4c5a77f11c1bcd01e82bf5d03812d13201`。

## 残留面（如实登记，不冒充全清）

1. core 名无 core_batch_refs 登记臂仍 529 名（本段盘点
   539 - 本批 10；含 process_ext 通用臂 16 名），语料外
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
（`.tmp/stream193/` 树内 scratch）。禁整 env/ps 探查已遵守，
凭证行未记录转发。只做这一段，未开下一段。
