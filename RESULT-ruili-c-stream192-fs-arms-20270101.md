# RESULT 段192 fs 10 名登记臂（2027-01-01）

依据：用户 2026-12-31 18:30 CST 主会话放行「放行段173
执行，后续小族合并成每段约10名一批」；本轮只收段192
（自盘点定族承 sa_fs_dir_entry_name_len 之后 residual
字母序前 10 名，change_log 只进一位）。
工作树 `~/workspace/ocaml-sci-panic-residual-design`，
分支 `ruili-c-panic-residual-design`，基线头 `fce97e5`
（段191 RESULT，已推远端回读）。

## 提交链（本地五提交，本段推送回读见汇报）

| 提交 | 内容 |
|---|---|
| `2733987` | DESIGN：盘点（无臂 549 名）、选族、红探针、字节不变证明 |
| `668d3d2` | 实现：`core_batch_refs` 加 10 臂（lib/emit_c.ml +37 行） |
| `abee810` | pin：blocklist192 7 检 + 旧 pin blocklist111 计数同步，红验先行（基线 4 pin 红/实现后绿） |
| `e3c3e39` | registry change_log 230->231 + evidence 9 行 |
| 本文件 | RESULT |

每提交带 user release 2026-12-31 18:30 与段号。
`bin/main.ml`、`lib/compile.ml` 相对基线 diff0。改动
文件全清单：DESIGN 本段文件、`lib/emit_c.ml`、
`test/test_sci.ml`、`known-fork-registry.json`、
`known-fork-registry.md`、
`known-fork-registry-stream192-evidence-20270101.jsonl`、
`tools/known_fork_registry_harness.py`、本 RESULT。

## 盘点与选族

core_externs 1217 名，core_batch_refs 登记臂 668 名
（简单臂657 + 特殊臂10 + ee_emit 条件臂1），
**无登记臂 549 名**（含 process_ext 通用臂 16 名
本段不碰）：478 语料 uncovered0 只是语料触发面，
语料外无臂名 minim 仍 uncovered=1，残余面远未清。
选 residual 字母序前 10 名（承
sa_fs_dir_entry_name_len 之后）：
sa_fs_dir_entry_name_ptr（1090 行）、
sa_fs_fchown（1117 行）、
sa_fs_file_close（1001 行）、
sa_fs_file_create（1000 行）、
sa_fs_file_flush（1006 行）、
sa_fs_file_open（999 行）、
sa_fs_file_read（1002 行）、
sa_fs_file_read_exact（1003 行）、
sa_fs_file_seek（1010 行）、
sa_fs_file_sync（1007 行），无一已登记、
无一在 held 名单（残余名单中无 opendir/recvfrom/
readv/recvmsg 形名）。helper 闭包已由既有 fs 族
承载；9 名不在 stream145 provider/override 名单，
sa_fs_file_sync 在 override 名单（16811 行，
emit_provider_override 16836 行），登记臂只作用于
默认模式记账，provider 字节不变（478 diffs0 核）。
本段后无臂残余 539 名（完工 fresh 盘点：
登记臂 678 名 = 简单臂667 + 特殊臂10 +
ee_emit 条件臂1，core-简单臂 550 含特殊/条件臂11，
残余 539；其后首名 sa_fs_file_sync_data）。

## 登记臂

`core_batch_refs` sa_fs_dir_entry_name_len 臂后加
10 臂，guard 镜像 emit_core
（sa_fs_dir_entry_name_ptr 59977、
sa_fs_fchown 60106、sa_fs_file_close 59539、
sa_fs_file_create 59534、sa_fs_file_flush 59556、
sa_fs_file_open 59529、sa_fs_file_read 59541、
sa_fs_file_read_exact 59546、sa_fs_file_seek 59564、
sa_fs_file_sync 59557）：
sa_fs_dir_entry_name_ptr `n>=1` 经
sa_cx_fs_dir_entry_name_ptr；
sa_fs_fchown `n>=5` 经 sa_cx_fs_fchown；
sa_fs_file_close `n>=1` 经 sa_cx_fs_file_close；
sa_fs_file_create `n>=2` 经 sa_cx_fs_file_create；
sa_fs_file_flush `n>=1` 空引用 Some([],false)
（常量 "0" 体、无 helper 调用，先例段181/185
空臂；实测 byte-identical，未改 Some 引用）；
sa_fs_file_open `n>=3` 经 sa_cx_fs_file_open；
sa_fs_file_read `n>=3` 经 sa_cx_fs_file_read；
sa_fs_file_read_exact `n>=3` 经
sa_cx_fs_file_read_exact；
sa_fs_file_seek `n>=3` 经 sa_cx_fs_file_seek；
sa_fs_file_sync `n>=1` 经 sa_cx_fs_file_sync。
9 名单 helper value（9 个 helper 各一名）+
1 名空引用、无条件引用（参数形只有 int_p/ptr_p
纯铸型，无 float_p，故无 sa_f64 条件引用形）、
无 status 臂。

红探针先行（基线 minim）：逐名 uncovered1/
`untagged|<名>||false|true`；10 名同形
aligned769/families13/declared434/named453/
unnamed316/ref_edges6935。C md5
sa_fs_dir_entry_name_ptr
`f28086db0eaafd2fae729f386f607e32` 38189B、
sa_fs_fchown
`36820dd34642287bc80f8afec2358e8c` 27945B、
sa_fs_file_close
`3dac6e9ee907bb7593fa41498a0ff0dd` 28131B、
sa_fs_file_create
`939c1b5e53388e863393efd3bf7ab6bc` 46401B、
sa_fs_file_flush
`acdfa3e002c873dc0a8970408d83b282` 26185B、
sa_fs_file_open
`e231a9939e67c5a11eaa4c880fde08fe` 48866B、
sa_fs_file_read
`f08977d9f9f6c8a0d9884b264a5d37f7` 43558B、
sa_fs_file_read_exact
`696b2f79156e4c610558324cae50f642` 43098B、
sa_fs_file_seek
`c231c5db5e526915fe13a06ffea4ce3d` 27800B、
sa_fs_file_sync
`51ae7288f3c7d1eafc586366dca58afb` 26933B；
10 名合源 aligned769/uncovered1（仅
sa_fs_dir_entry_name_ptr 一条 untagged：10 个
body 连续发射、细块记账只首个落 untagged 条，
如实登记不按 10 冒称）/families13/declared434/
named453/unnamed316/ref_edges6935，
C 67062B md5
`4638ccd95e7de137c3186be4bb5697e2`。

补臂后：逐名 uncovered0，aligned770/families14/
declared435/named454（ref_edges name_ptr6939、
fchown6943、close6939、create6940、flush6938、
open6941、read6941、read_exact6941、seek6941、
sync6939），**C md5 逐名同基线**；合源
aligned779/uncovered0/families23/declared444/
named463/unnamed316/ref_edges6987，
**C md5 同基线**。
语义变化明示：10 名形状由 untagged 保守 root 转登记
extern_core root，生成字节不变。

pin 红验：blocklist192 7 检单独跑范围 2283-2289
7/0 全绿；对基线 emit_c（fce97e5）同范围跑
3 过/4 红（merged10_family_covers、
merged10_decl_conditional、verdict_registration_only、
report_fields_byte_eq 4 个 pin 检 FAIL；
synthetic_shadow_uncut、accounting_identities、
escapes_independent 三个不变式检 ok）。
旧 pin 一处需同步：blocklist111 源含
sa_fs_file_close，a4 首跑 fs_nh_std_family_covers/
report_fs_nh_std_fields_byte_eq 2 红，计数同步
aligned825->826、named493->494、span/fine_anchored
825->826、report fam_aligned/ref_from_family
825->826（uncovered 仍 1），同步后 a4 重跑全绿，
同步并入 pin 提交 abee810 明示。

## 验证读数

- hello md5 `c522e7de0392ba0f47aab8e55550d8fc` 35049B
  不变（fresh 复核）。
- 478 四模式语料：with C 363，四模式总量与段191 全同
  （escape 32390255 / default 17616826 / shrink_only
  17620004 / pool_only 32385693），**对段191
  corpus-after 字段 diffs 0、dual 差 0**（1452 份 md5，
  478 行逐行相等，corpus-after.jsonl 逐字节同）；
  fam_aligned 94606、uncovered 0、families 5922、
  declared 55099、ref_edges_source 457150、
  cp_candidates 10456=cp_fine、cp_coarse 0、
  cp_pooled 53、cp_replacements 267、straddle 363
  全同（corpus log 除 elapsed 外与段191 逐字同）。
- suite 分段（TMPDIR 落 `.tmp/stream192/tmpdir`，judge
  by failing names）：A 450+450+450+1261、B 426、
  tail 13，合计 **3050 检**（基线 3043 + pin192 新增
  7 = 3050 检，A4 含 7 名全 ok），3050 过 0 红
  （`emit_c core_http_client`、
  `emit_c core_http_client_sse`、`emit_c core_pty`
  本轮均过，无环境红需基线复现）。A 分段跑
  （test 变体已恢复）。日志 md5：a1 `9d453a81`、
  a2 `1ffaca1d`、a3 `234c347d`、a4 `fb07542d`、
  b `c6cf2b7d`、tail `e8e34230`
  （a1/a3/b/tail 同段191）。
- 478 全扫（interp vs C）：match345 / mismatch0 /
  emit_reject115 / match_stub5 / stub_surface3 /
  timeout10，silent0；单跑 30s 复核
  acfa451075/ad9bab9cfa/e4bc24474d
  解决（interp/C rc0 stdout 同；29755ec96b/
  9167d8f1f9 本轮全扫已 match），有效口径
  match348/timeout7，与段191 同。
  b035b476ae thr_sig interp 30s 仍 timeout、C rc8（已知）。
- registry：change_log 230->231（合并段只进一位），
  末条 stream192-merged10-arms ruling_relay 0（用户
  主会话放行、无 relay 号）type 改 entry_id -；
  entries/candidates/tombstones 23/0/18 不变，
  layers A=24 B=12 C=5 不变；evidence
  `known-fork-registry-stream192-evidence-20270101.jsonl`
  9 行；validate ok、generate/check-view ok、
  gate --expect 23,0,18 ok；registry_sha256
  `ae52bd4ff84a59720dec2f44639cebaeb581f69cf15669eaeb60ec83844abbe1`。

## 残留面（如实登记，不冒充全清）

1. core 名无 core_batch_refs 登记臂仍 539 名（本段盘点
   549 - 本批 10；含 process_ext 通用臂 16 名），语料外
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
（`.tmp/stream192/` 树内 scratch）。禁整 env/ps 探查已遵守，
凭证行未记录转发。只做这一段，未开下一段。
