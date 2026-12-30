# RESULT 段171 sa_term_* 7 名登记臂（2026-12-31）

依据：muse relay 108753 派单「下一段自取未覆盖面真实现
带测试，推报号」，watch 本轮（01:21 CST）认领段171
（夜间静默期未发 relay 认领）。工作树
`~/workspace/ocaml-sci-panic-residual-design`，分支
`ruili-c-panic-residual-design`，基线头 `2af834e`（段170
RESULT，已推远端回读）。

## 提交链（本地，未推送，待 watch 核推回读汇报 muse）

| 提交 | 内容 |
|---|---|
| `e2da033` | DESIGN：盘点（无臂 744 名）、选族、红探针、字节不变证明 |
| `45ff7de` | 实现：`core_batch_refs` 加 7 臂（lib/emit_c.ml +25 行） |
| `a01a1b0` | pin：blocklist171 7 检，红验先行（基线 4 pin 红/实现后绿） |
| `d132294` | registry change_log 209->210 + evidence 9 行 |
| 本文件 | RESULT |

每提交带 relay 108753。`bin/main.ml`、
`lib/compile.ml` 相对基线 diff0。改动文件全清单：DESIGN
本段文件、`lib/emit_c.ml`、`test/test_sci.ml`、
`known-fork-registry.json`、`known-fork-registry.md`、
`known-fork-registry-stream171-evidence-20261231.jsonl`、
`tools/known_fork_registry_harness.py`、本 RESULT。

## 盘点与选族

core_externs 1217 名，core_batch_refs 登记臂 473 名，
**无登记臂 744 名**（含 15 名
`sa_std_process_*_command_ext*` 通用臂本段不碰）：
478 语料 uncovered0 只是语料触发面，语料外无臂名 minim
仍 uncovered=1，残余面远未清。选完整小族
`sa_term_*` 全 7 名（raw_enter/raw_leave/winsize/
epoll_create/epoll_ctl/epoll_wait/epoll_close，
core_externs 与 term_externs 同列 7 名、无一已登记），
单 helper value、无 prelude、无 status 臂，helper
`sa_cx_tm_raw_enter/raw_leave/winsize/epoll_create/
epoll_ctl/epoll_wait/epoll_close` 闭包已由 term_decl
（term_present）承载；7 名同在 stream145 provider
override 名单，override 分支先于登记臂，登记臂只
作用于默认模式记账。本段后无臂残余 737 名（完工
fresh 盘点：登记臂 480 名、core-简单臂 747 含 10
特殊臂，残余 737）。

## 登记臂

`core_batch_refs` npm 臂后加 7 臂，guard 镜像
emit_core：raw_enter `n>=2` -> `sa_cx_tm_raw_enter`，
raw_leave `n>=1` -> `sa_cx_tm_raw_leave`，winsize
`n>=2` -> `sa_cx_tm_winsize`，epoll_create `n>=2` ->
`sa_cx_tm_epoll_create`，epoll_ctl `n>=5` ->
`sa_cx_tm_epoll_ctl`，epoll_wait `n>=5` ->
`sa_cx_tm_epoll_wait`，epoll_close `n>=1` ->
`sa_cx_tm_epoll_close`。term 全族 7 名至此全登记。

红探针先行（基线 minim）：逐名 uncovered1/
`untagged|sa_term_<名>||false|true`，7 名全
aligned912/families15/declared498/named517/unnamed395/
ref_edges8050。C md5 raw_enter
`771ae15e60d89dc4fdbc72178269696b` 60473B、raw_leave
`6ea833376405641191c992a7a9c6aa92` 31184B、winsize
`102ca1533af35ac80595341db1058c3b` 59371B、epoll_create
`89b8e980d86fb4380be30feb8112c5f0` 58429B、epoll_ctl
`90bc10e0ffca570c26fd3b22dc4e955d` 33657B、epoll_wait
`55135959f2148d523ceee7c1e97f914b` 60513B、epoll_close
`d186ef361e1589a726fbe2cb74242040` 30888B；
7 名合源 aligned912/uncovered1（仅 raw_enter 一条
untagged：7 个 body 连续发射、细块记账只首个落
untagged 条，如实登记不按 7 冒称）/families15/
declared498/named517/unnamed395/ref_edges8050，
C 70135B md5 `c20238bd0cc8b5d90e0de8d2aba04ba3`。

补臂后：逐名 uncovered0、aligned913/families16/
declared499/named518/unnamed395/ref_edges8055/8054/
8055/8055/8058/8058/8054，**C md5 逐名同基线**；合源
aligned919/uncovered0/families22/declared505/
named524/unnamed395/ref_edges8089，**C md5 同基线**。
语义变化明示：7 名形状由 untagged 保守 root 转登记
extern_core root，生成字节不变。

pin 红验：blocklist171 7 检对基线 emit_c（2af834e）
范围 2136-2142 跑 3 过/4 红（term7_family_covers、
term7_decl_conditional、verdict_registration_only、
report_fields_byte_eq 4 个 pin 检 FAIL；
synthetic_shadow_uncut、accounting_identities、
escapes_independent 三个不变式检 ok），实现后范围
7/0、A4 1114/0/0 全绿。旧 pin 无一需同步（suite
全段实测）。

## 验证读数

- hello md5 `c522e7de0392ba0f47aab8e55550d8fc` 35049B
  不变（fresh 复核）。
- 478 四模式语料：with C 363，四模式总量与段170 全同
  （escape 32390255 / default 17616826 / shrink_only
  17620004 / pool_only 32385693），**1452 份 md5 对段170
  corpus-after diffs 0、dual 差 0**；fam_aligned 94606、
  uncovered 0、families 5922、declared 55099、
  ref_edges_source 457150、cp_candidates 10456=cp_fine、
  cp_coarse 0、cp_pooled 53、cp_replacements 267、
  straddle 363 全同（corpus log 除 elapsed 外与段170
  逐字同）。
- suite 分段（TMPDIR 落 `.tmp/stream171/tmpdir`，judge
  by failing names）：A 450+450+450+1114、B 426、
  tail 13，合计 **2903 passed / 0 failed / 0 skipped**
  （基线 2896 + pin171 新增 7，A4 含 7 名全 ok）。日志
  md5：a1 `9d453a81`、a2 `1ffaca1d`、a3 `234c347d`、
  a4 `78a93a90`、b `c6cf2b7d`、tail `e8e34230`
  （a1/a2/a3/b/tail 同段170）。分段后 test 文件已还原
  纯 pin 版，tracked 干净（仅既有 untracked scratch）。
- 478 全扫（interp vs C）：match344 / mismatch0 /
  emit_reject115 / match_stub5 / stub_surface3 /
  timeout11，silent0；单跑 30s 复核
  29755ec96b/acfa451075/ad9bab9cfa/e4bc24474d
  解决（interp/C rc0 stdout 同），有效口径
  match348/timeout7，与段170 同。
  b035b476ae thr_sig interp 30s 仍 timeout、C rc8（已知）。
- registry：change_log 209->210，末条
  stream171-term7-arms ruling 108753 type 改
  entry_id -；entries/candidates/tombstones 23/0/18
  不变，layers A=24 B=12 C=5 不变；evidence
  `known-fork-registry-stream171-evidence-20261231.jsonl`
  9 行；validate ok、generate/check-view ok、
  gate --expect 23,0,18 ok；registry_sha256
  `b471bd12bc3faa2867a3fee9f2ff105297da2f5217015d27961e0fab82ac4016`。

## 残留面（如实登记，不冒充全清）

1. core 名无 core_batch_refs 登记臂仍 737 名（本段盘点
   744 - 本族 7；含 process_ext 通用臂 15 名），语料外
   minim uncovered=1 形仍在，后续段可继续按族自取。
2. `family_span.fs_cut` 字段与分析侧 uncut 分支保留
   （段164 残留 1，shadow/cut 机制本身）。
3. 细块 refs 仍 span 词法标识符派生（段164 残留 2）。
4. 动态族 piece 名声明标识符匹配（段164 残留 3）。
5. report 退役字段恒 0 保留 JSON 形状（段164 残留 5）。
6. 47 类型差与本段正交，待 BEAR，未碰。
7. term 全族 7 名登记已闭合。

## 未动

held（residual11/21/24/25、inventory166 opendir/
169 recvfrom、resweep99、SAB）未碰；默认流式未切
（仍 shadow）；未合并 ruili-c；未推送、未发 relay、
未改 processed.json/memory——完工后 watch 核推回读
汇报 muse。staging 只落 `~/workspace` 内
（`.tmp/stream171/` 树内 scratch）。禁整 env/ps 探查已遵守，
凭证行未记录转发。只做这一段，未开下一段。
