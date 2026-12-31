# RESULT 段176 sa_thread_* 7 名登记臂（2026-12-31）

依据：用户 2026-12-31 18:30 CST 主会话放行「放行段173
执行，后续小族合并成每段约10名一批」；本轮只收段176。
工作树 `~/workspace/ocaml-sci-panic-residual-design`，
分支 `ruili-c-panic-residual-design`，基线头 `2663681`
（段175 RESULT，已推远端回读）。

## 提交链（本地，未推送，待主会话核推回读汇报）

| 提交 | 内容 |
|---|---|
| `9f33e07` | DESIGN：盘点（无臂 700 名）、选族、红探针、字节不变证明 |
| `97b1175` | 实现：`core_batch_refs` 加 7 臂（lib/emit_c.ml +29 行） |
| `3a97e35` | pin：blocklist176 7 检，红验先行（基线 4 pin 红/实现后绿） |
| `e0a6120` | registry change_log 214->215 + evidence 9 行 |
| 本文件 | RESULT |

每提交带 user release 2026-12-31 18:30 与段号。
`bin/main.ml`、`lib/compile.ml` 相对基线 diff0。改动
文件全清单：DESIGN 本段文件、`lib/emit_c.ml`、
`test/test_sci.ml`、`known-fork-registry.json`、
`known-fork-registry.md`、
`known-fork-registry-stream176-evidence-20261231.jsonl`、
`tools/known_fork_registry_harness.py`、本 RESULT。

## 盘点与选族

core_externs 1217 名，core_batch_refs 登记臂 517 名，
**无登记臂 700 名**（含 `sa_std_process_*_command_ext*`
通用臂本段不碰）：478 语料 uncovered0 只是语料触发面，
语料外无臂名 minim 仍 uncovered=1，残余面远未清。
选完整小族 `sa_thread_*` 全 7 名（local_supported/
local_slot/current_id/yield_now/as_pthread_t/
into_pthread_t/raw_pthread_join，core_externs 与
task_externs 同列 7 名、无一已登记），单 helper value
（yield_now 常量 `"0"` 空 helper）、无 prelude、
无 status 臂，helper `sa_cx_tk_local_supported/
local_slot/current_id/pthread_t/raw_join` 闭包已由
既有 task 族承载；7 名不在 stream145 provider
override 名单。yield_now 的 emit_core 共臂
（与 sa_task_deadlock_guard_arm/sa_task_yield/
sa_coop_finish 共臂 guard n>=0 -> `"0"`）未拆，
只加登记臂。本段后无臂残余 693 名（完工 fresh
盘点：登记臂 524 名、core-简单臂 703 含 10 特殊臂，
残余 693）。

## 登记臂

`core_batch_refs` sa_str 臂后加 7 臂，guard 镜像
emit_core：local_supported/local_slot `n>=1`、
current_id/yield_now `n>=0`、as_pthread_t/
into_pthread_t/raw_pthread_join `n>=2`，各经对应
`sa_cx_tk_*` helper（yield_now 空 helper）。
sa_thread 全族 7 名至此全登记。

红探针先行（基线 minim）：逐名 uncovered1/
`untagged|sa_thread_<名>||false|true`，7 名同形
aligned413/families12/declared226/named270/
unnamed143/ref_edges2440。C md5 local_supported
`23b5e7f1351266313ce9534285c7fc1c` 42051B、local_slot
`3c279a9f3f7683cfcae55ab26b2d4ede` 17143B、current_id
`5bf5d281bbb4cfb8992c8e0d14d8cffc` 17088B、yield_now
`c32c241c0be20646a69c0430af2f51f6` 16471B、as_pthread_t
`7c1755199b66babced72ff77a77ea485` 42617B、
into_pthread_t `58a4251888932bd95d799d4fcb1fa758`
42623B、raw_pthread_join
`f5ba6dbfdfd375d550ae6dc169d0d83a` 44899B；7 名合源
aligned413/uncovered1（仅 local_supported 一条
untagged：7 个 body 连续发射、细块记账只首个落
untagged 条，如实登记不按 7 冒称）/families12/
declared226/named270/unnamed143/ref_edges2440，
C 48761B md5 `197cd2d76cffa055566e5cff6bb55f19`。

补臂后：逐名 uncovered0、aligned414（7 名全）、
families13、declared227、named271、unnamed143、
ref_edges2444/2444/2443/2442/2445/2445/2445，
**C md5 逐名同基线**；合源 aligned420/uncovered0/
families19/declared233/named277/unnamed143/
ref_edges2468，**C md5 同基线**。
语义变化明示：7 名形状由 untagged 保守 root 转登记
extern_core root，生成字节不变。

pin 红验：blocklist176 7 检单独跑范围 2171-2177
7/0 全绿；对基线 emit_c（2663681）同范围跑
3 过/4 红（thread7_family_covers、
thread7_decl_conditional、verdict_registration_only、
report_fields_byte_eq 4 个 pin 检 FAIL；
synthetic_shadow_uncut、accounting_identities、
escapes_independent 三个不变式检 ok）。旧 pin 无一
需同步（suite 全段实测）。

## 验证读数

- hello md5 `c522e7de0392ba0f47aab8e55550d8fc` 35049B
  不变（fresh 复核）。
- 478 四模式语料：with C 363，四模式总量与段175 全同
  （escape 32390255 / default 17616826 / shrink_only
  17620004 / pool_only 32385693），**对段175
  corpus-after 字段 diffs 0、dual 差 0**（1452 份 md5）；
  fam_aligned 94606、uncovered 0、families 5922、
  declared 55099、ref_edges_source 457150、
  cp_candidates 10456=cp_fine、cp_coarse 0、
  cp_pooled 53、cp_replacements 267、straddle 363
  全同（corpus log 除 elapsed 外与段175 逐字同）。
- suite 分段（TMPDIR 落 `.tmp/stream176/tmpdir`，judge
  by failing names）：A 450+450+450+1149、B 426、
  tail 13，合计 **2937 passed / 1 failed / 0 skipped**
  （基线 2931 + pin176 新增 7 = 2938 检，A4 含 7 名
  全 ok）。唯一红名 `emit_c core_http_client` 在 a2
  （449/1）；基线 emit_c 单跑范围 533-533 复现同
  FAIL（0/1，环境 loopback，非回归）。日志 md5：
  a1 `9d453a81`、a2 `c927b9bb`、a3 `234c347d`、
  a4 `e2d7bc6a`、b `c6cf2b7d`、tail `e8e34230`
  （a1/a3/b/tail 同段175）。分段后 test 文件已还原
  纯 pin 版，tracked 干净（仅既有 untracked scratch）。
- 478 全扫（interp vs C）：match345 / mismatch0 /
  emit_reject115 / match_stub5 / stub_surface3 /
  timeout10，silent0；单跑 30s 复核
  acfa451075/ad9bab9cfa/e4bc24474d 解决
  （interp/C rc0 stdout 同），有效口径
  match348/timeout7，与段175 同。
  b035b476ae thr_sig interp 30s 仍 timeout、C rc8（已知）。
- registry：change_log 214->215，末条
  stream176-thread7-arms ruling_relay 0（用户主会话
  放行、无 relay 号）type 改 entry_id -；
  entries/candidates/tombstones 23/0/18 不变，
  layers A=24 B=12 C=5 不变；evidence
  `known-fork-registry-stream176-evidence-20261231.jsonl`
  9 行；validate ok、generate/check-view ok、
  gate --expect 23,0,18 ok；registry_sha256
  `10fa532b822dd4edf0ecc9078a8cc5b79fb89e3fe447f8d29d2739c35316695a`。

## 残留面（如实登记，不冒充全清）

1. core 名无 core_batch_refs 登记臂仍 693 名（本段盘点
   700 - 本族 7；含 process_ext 通用臂），语料外
   minim uncovered=1 形仍在，后续按用户放行小族合并
   每段约10名一批。
2. `family_span.fs_cut` 字段与分析侧 uncut 分支保留
   （段164 残留 1，shadow/cut 机制本身）。
3. 细块 refs 仍 span 词法标识符派生（段164 残留 2）。
4. 动态族 piece 名声明标识符匹配（段164 残留 3）。
5. report 退役字段恒 0 保留 JSON 形状（段164 残留 5）。
6. 47 类型差与本段正交，待 BEAR，未碰。
7. sa_thread 全族 7 名登记已闭合。

## 未动

held（residual11/21/24/25、inventory166 opendir/
169 recvfrom、resweep99、SAB）未碰；默认流式未切
（仍 shadow）；未合并 ruili-c；未推送、未发 relay、
未改 processed.json/memory——完工后主会话核推回读
汇报。staging 只落 `~/workspace` 内
（`.tmp/stream176/` 树内 scratch）。禁整 env/ps 探查已遵守，
凭证行未记录转发。只做这一段，未开下一段。
