# RESULT 段194 watch/write/io 10 名登记臂（2027-01-01）

依据：用户 2026-12-31 18:30 CST 主会话放行「放行段173
执行，后续小族合并成每段约10名一批」；muse relay111464
同口径续做、推后报号（段193 已完工）。本轮只收段194
（自盘点定族承 sa_fs_set_times_ms 之后 residual
字母序前 10 名，change_log 只进一位）。
工作树 `~/workspace/ocaml-sci-panic-residual-design`，
分支 `ruili-c-panic-residual-design`，基线头 `fde508d`
（段193 RESULT，已推远端回读）。

## 提交链（本地五提交，本段推送回读见汇报）

| 提交 | 内容 |
|---|---|
| `575c5cd` | DESIGN：盘点（无臂 529 名）、选族、红探针、字节不变证明 |
| `b73b1d7` | 实现：`core_batch_refs` 加 10 臂（lib/emit_c.ml +34 行） |
| `200e27e` | pin：blocklist194 7 检，红验先行（基线 4 pin 红/实现后绿；无旧 pin 计数同步需求） |
| `b39d0df` | registry change_log 232->233 + evidence 9 行 |
| 本文件 | RESULT |

每提交带 user release 2026-12-31 18:30 与段号。
`bin/main.ml`、`lib/compile.ml` 相对基线 diff0。改动
文件全清单：DESIGN 本段文件、`lib/emit_c.ml`、
`test/test_sci.ml`、`known-fork-registry.json`、
`known-fork-registry.md`、
`known-fork-registry-stream194-evidence-20270101.jsonl`、
`tools/known_fork_registry_harness.py`、本 RESULT。

## 盘点与选族

core_externs 1217 名，core_batch_refs 登记臂 688 名
（简单臂677 + 特殊臂10 + ee_emit 条件臂1），
**无登记臂 529 名**（含 process_ext 通用臂 16 名
本段不碰）：478 语料 uncovered0 只是语料触发面，
语料外无臂名 minim 仍 uncovered=1，残余面远未清。
选 residual 字母序前 10 名（承
sa_fs_set_times_ms 之后，跳过已登记特殊臂
sa_global_*/sa_fmt_f64*/ee_emit）：
sa_fs_watch_add（1121 行）、sa_fs_watch_close
（1125 行）、sa_fs_watch_create（1120 行）、
sa_fs_watch_next（1124 行）、sa_fs_watch_poll
（1123 行）、sa_fs_watch_remove（1122 行）、
sa_fs_write_file（1018 行）、
sa_fs_write_file_base64（1019 行）、
sa_io_buffer_data（884 行）、sa_io_buffer_free
（886 行），无一已登记、无一在 held 名单
（残余名单中无 opendir/recvfrom/readv/recvmsg
形名）。helper 闭包已由既有 fs/io 族承载；
10 名均不在 stream145 provider/override 名单，
逐名带引号出现恰 3 处（core_externs/族名单/
emit_core）。
本段后无臂残余 519 名（完工 fresh 盘点：
登记臂 698 名 = 简单臂687 + 特殊臂10 +
ee_emit 条件臂1，core-简单臂 530 含特殊/条件臂11，
残余 519；其后首名 sa_io_buffer_len）。

## 登记臂

`core_batch_refs` sa_fs_set_times_ms 臂后加
10 臂，guard 镜像 emit_core
（sa_fs_watch_create 60190、watch 五名同臂
60195-60197、sa_fs_write_file 59682、
sa_fs_write_file_base64 59687、
sa_io_buffer_data 59293、sa_io_buffer_free
59297）：
sa_fs_watch_add `n>=0` 空引用；
sa_fs_watch_close `n>=0` 空引用；
sa_fs_watch_create `n>=1` 经
sa_cx_fs_watch_create；
sa_fs_watch_next `n>=0` 空引用；
sa_fs_watch_poll `n>=0` 空引用；
sa_fs_watch_remove `n>=0` 空引用；
sa_fs_write_file `n>=4` 经 sa_cx_fs_write_file；
sa_fs_write_file_base64 `n>=4` 经
sa_cx_fs_write_file_b64；
sa_io_buffer_data `n>=1` 经 sa_fmt_data；
sa_io_buffer_free `n>=1` 经 sa_fmt_free。
5 名单 helper value、5 名 watch 空引用
Some([],false)（emit_core 常量体 `"8"`、
无 guard、无 helper 引用，guard n>=0 仿
sa_coop_finish 空臂先例；实测 byte-identical，
未改 Some 引用）、无 status（无 sa_fr 真状态）、
无条件引用（参数形只有 int_p/ptr_p/p 纯铸型，
无 float_p，故无 sa_f64 条件引用形）。

红探针先行（基线 minim）：逐名 uncovered1/
`untagged|<名>||false|true`；watch/write 8 名
aligned769/families13/declared434/named453/
unnamed316/ref_edges6935，io 两名 aligned300/
families11/declared160/named176/unnamed124/
ref_edges926。C md5
sa_fs_watch_add
`a173314363cffd7cd943c67f74da0e1f` 26133B、
sa_fs_watch_close
`92d81d44034884a9852ef8899228b5cb` 26139B、
sa_fs_watch_create
`5f7773836f68bc37d577e126b2c8ca68` 53052B、
sa_fs_watch_next
`0d0f7bec7c0ac7bf33db95447093ccaf` 26136B、
sa_fs_watch_poll
`f33bdcc6a8b03ea4d1e2e39add78ee6b` 26136B、
sa_fs_watch_remove
`cc59eeb150bddef97412fb9680d4a11d` 26142B、
sa_fs_write_file
`78a176d700d208cff096eab27cf70405` 48074B、
sa_fs_write_file_base64
`2b386f715f1443e507c29a240957db17` 49725B、
sa_io_buffer_data
`e20473673de608c2a352d1307274d2c7` 22755B、
sa_io_buffer_free
`47202c28f7bd7c505ddbbfbe397f23e3` 19763B；
10 名合源 aligned841/uncovered1（仅
sa_fs_watch_add 一条 untagged：10 个
body 连续发射、细块记账只首个落 untagged 条，
如实登记不按 10 冒称）/families13/declared449/
named468/unnamed373/ref_edges7069，
C 72771B md5
`eeb0ea1d7d0b2872c3d117d2e22b4af4`。

补臂后：逐名 uncovered0，watch/write 8 名
aligned770/families14/declared435/named454
（ref_edges watch_add/close/next/poll/remove
6937、watch_create6939、write_file/
write_file_base64 6942），io 两名 aligned301/
families12/declared161/named177/ref_edges930，
**C md5 逐名同基线**；合源
aligned851/uncovered0/families23/declared459/
named478/unnamed373/ref_edges7105，
**C md5 同基线**。
语义变化明示：10 名形状由 untagged 保守 root 转登记
extern_core root，生成字节不变。

pin 红验：blocklist194 7 检单独跑范围 2297-2303
7/0 全绿；对基线 emit_c（fde508d）同范围跑
3 过/4 红（merged10_family_covers、
merged10_decl_conditional、verdict_registration_only、
report_fields_byte_eq 4 个 pin 检 FAIL；
synthetic_shadow_uncut、accounting_identities、
escapes_independent 三个不变式检 ok）。
旧 pin 无需同步（a4 全绿，无计数漂移）。

## 验证读数

- hello md5 `c522e7de0392ba0f47aab8e55550d8fc` 35049B
  不变（fresh 复核）。
- 478 四模式语料：with C 363，四模式总量与段193 全同
  （escape 32390255 / default 17616826 / shrink_only
  17620004 / pool_only 32385693），**对段193
  corpus-after 字段 diffs 0、dual 差 0**（1452 份 md5，
  478 行逐行相等，corpus-after.jsonl 逐字节同）；
  fam_aligned 94606、uncovered 0、families 5922、
  declared 55099、ref_edges_source 457150、
  cp_candidates 10456=cp_fine、cp_coarse 0、
  cp_pooled 53、cp_replacements 267、straddle 363
  全同（corpus log 除 elapsed 外与段193 逐字同）。
- suite 分段（TMPDIR 落 `.tmp/stream194/tmpdir`，judge
  by failing names）：A 450+450+450+1275、B 426、
  tail 13，合计 **3064 检**（基线 3057 + pin194 新增
  7 = 3064 检，A4 含 7 名全 ok），3064 过 0 红
  （`emit_c core_http_client`、
  `emit_c core_http_client_sse`、`emit_c core_pty`
  本轮均过，无环境红需基线复现）。A 分段跑
  （test 变体已恢复）。日志 md5：a1 `9d453a81`、
  a2 `1ffaca1d`、a3 `234c347d`、a4 `c29c4810`、
  b `c6cf2b7d`、tail `e8e34230`
  （a1/a2/a3/b/tail 同段193）。
- 478 全扫（interp vs C）：match345 / mismatch0 /
  emit_reject115 / match_stub5 / stub_surface3 /
  timeout10，silent0；单跑 30s 复核
  acfa451075/ad9bab9cfa/e4bc24474d
  解决（interp/C rc0 stdout 同；29755ec96b/
  9167d8f1f9 本轮全扫已 match），有效口径
  match348/timeout7，与段193 同。
  b035b476ae thr_sig interp 30s 仍 timeout、C rc8（已知）。
- registry：change_log 232->233（合并段只进一位），
  末条 stream194-merged10-arms ruling_relay 0（用户
  主会话放行、无 relay 号）type 改 entry_id -；
  entries/candidates/tombstones 23/0/18 不变，
  layers A=24 B=12 C=5 不变；evidence
  `known-fork-registry-stream194-evidence-20270101.jsonl`
  9 行；validate ok、generate/check-view ok、
  gate --expect 23,0,18 ok；registry_sha256
  `79026c859e69e45bbc5441948da2052eb28ce39242975a9b885922c6fd567413`。

## 残留面（如实登记，不冒充全清）

1. core 名无 core_batch_refs 登记臂仍 519 名（本段盘点
   529 - 本批 10；含 process_ext 通用臂 16 名），语料外
   minim uncovered=1 形仍在，后续按用户放行小族合并
   每段约10名一批。
2. `family_span.fs_cut` 字段与分析侧 uncut 分支保留
   （段164 残留 1，shadow/cut 机制本身）。
3. 细块 refs 仍 span 词法标识符派生（段164 残留 2）。
4. 动态族 piece 名声明标识符匹配（段164 残留 3）。
5. report 退役字段恒 0 保留 JSON 形状（段164 残留 5）。
6. 47 类型差与本段正交，待 BEAR，未碰。
7. watch/write/io 本批10名登记已闭合。

## 未动

held（residual11/21/24/25、inventory166 opendir/
169 recvfrom、resweep99、SAB）未碰；默认流式未切
（仍 shadow）；未合并 ruili-c；未发 relay、
未改 processed.json/memory。staging 只落 `~/workspace` 内
（`.tmp/stream194/` 树内 scratch）。禁整 env/ps 探查已遵守，
凭证行未记录转发。只做这一段，未开下一段。
