# RESULT 段179 sa_std_fd_* 7 名登记臂（2026-12-31）

依据：用户 2026-12-31 18:30 CST 主会话放行「放行段173
执行，后续小族合并成每段约10名一批」；本轮只收段179。
工作树 `~/workspace/ocaml-sci-panic-residual-design`，
分支 `ruili-c-panic-residual-design`，基线头 `cc25eb9`
（段178 RESULT，已推远端回读）。

## 提交链（本地，未推送，待主会话核推回读汇报）

| 提交 | 内容 |
|---|---|
| `01a3dc0` | DESIGN：盘点（无臂 675 名）、选族、红探针、字节不变证明 |
| `5b1e4e9` | 实现：`core_batch_refs` 加 7 臂（lib/emit_c.ml +29 行） |
| `78505be` | pin：blocklist179 7 检，红验先行（基线 4 pin 红/实现后绿） |
| `c706246` | registry change_log 217->218 + evidence 9 行 |
| 本文件 | RESULT |

每提交带 user release 2026-12-31 18:30 与段号。
`bin/main.ml`、`lib/compile.ml` 相对基线 diff0。改动
文件全清单：DESIGN 本段文件、`lib/emit_c.ml`、
`test/test_sci.ml`、`known-fork-registry.json`、
`known-fork-registry.md`、
`known-fork-registry-stream179-evidence-20261231.jsonl`、
`tools/known_fork_registry_harness.py`、本 RESULT。

## 盘点与选族

core_externs 1217 名，core_batch_refs 登记臂 542 名，
**无登记臂 675 名**（含 `sa_std_process_*_command_ext*`
通用臂本段不碰）：478 语料 uncovered0 只是语料触发面，
语料外无臂名 minim 仍 uncovered=1，残余面远未清。
选完整小族 `sa_std_fd_*` 全 7 名（as_raw/close_raw/
dup/dup_raw/from_raw/into_raw/is_terminal，
core_externs 1126-1132 行、无一已登记），单 helper
value、无 prelude、无 status 臂，helper
`sa_cx_fd_as_raw/close_raw/dup/dup_raw/from_raw/
into_raw/is_terminal` 闭包已由既有 fs 族承载；
7 名不在 stream145 provider 名单，其中 dup_raw/
is_terminal 在 provider override 名单，provider
模式 override 分支优先，登记臂只作用默认记账。
裸名 fd_close/fd_open/fd_read 与 sa_std_pidfd_*6 名
未混入。本段后无臂残余 668 名（完工 fresh 盘点：
登记臂 549 名、core-简单臂 678 含 10 特殊臂，
残余 668）。

## 登记臂

`core_batch_refs` sa_std_ws 臂后加 7 臂，guard 镜像
emit_core（59662-59696）：as_raw `n>=2`、close_raw
`n>=1`、dup/dup_raw/from_raw/into_raw/is_terminal
`n>=2`，各经对应 helper（参数形 int_p 0 + ptr_p 1，
close_raw 单参 int_p 0）。sa_std_fd 全 7 名至此
全登记。

红探针先行（基线 minim）：逐名 uncovered1/
`untagged|sa_std_fd_<名>||false|true`；7 名同形
aligned769/families13/declared434/named453/
unnamed316/ref_edges6935。C md5 as_raw
`32c7bc5b5693c1c31a209ebadd84c3c3` 55596B、close_raw
`e768ce1cd96b7c70f9e6bf43cde45ffb` 26617B、dup
`4140b41d9a95d33adc787545ad962779` 56267B、dup_raw
`22d570cee8d4dbfa0ab334f278a107c3` 56854B、from_raw
`cbe39e3e91e15ca0dadf87d4f181889b` 56743B、into_raw
`f01460c23e9ad79a2cc2c1f2bd5ce038` 56273B、is_terminal
`345ecbc643ea5eac9d9adf3e68e979ae` 54752B；7 名合源
aligned769/uncovered1（仅 as_raw 一条 untagged：
7 个 body 连续发射、细块记账只首个落 untagged 条，
如实登记不按 7 冒称）/families13/declared434/
named453/unnamed316/ref_edges6935，C 63862B md5
`afe4185dc4e06a884747caa092fd5acf`。

补臂后：逐名 uncovered0，aligned770 全/families14/
declared435/named454/unnamed316/ref_edges6940
（close_raw 6939），**C md5 逐名同基线**；合源
aligned776/uncovered0/families20/declared441/
named460/unnamed316/ref_edges6969，**C md5 同基线**。
语义变化明示：7 名形状由 untagged 保守 root 转登记
extern_core root，生成字节不变。

pin 红验：blocklist179 7 检单独跑范围 2192-2198
7/0 全绿；对基线 emit_c（cc25eb9）同范围跑
3 过/4 红（fd7_family_covers、fd7_decl_conditional、
verdict_registration_only、report_fields_byte_eq
4 个 pin 检 FAIL；synthetic_shadow_uncut、
accounting_identities、escapes_independent 三个
不变式检 ok）。旧 pin 无一需同步（suite 全段实测）。

## 验证读数

- hello md5 `c522e7de0392ba0f47aab8e55550d8fc` 35049B
  不变（fresh 复核）。
- 478 四模式语料：with C 363，四模式总量与段178 全同
  （escape 32390255 / default 17616826 / shrink_only
  17620004 / pool_only 32385693），**对段178
  corpus-after 字段 diffs 0、dual 差 0**（1452 份 md5，
  478 行逐行相等）；fam_aligned 94606、uncovered 0、
  families 5922、declared 55099、ref_edges_source
  457150、cp_candidates 10456=cp_fine、cp_coarse 0、
  cp_pooled 53、cp_replacements 267、straddle 363
  全同（corpus log 除 elapsed 外与段178 逐字同）。
- suite 分段（TMPDIR 落 `.tmp/stream179/tmpdir`，judge
  by failing names）：A 450+450+450+1170、B 426、
  tail 13，合计 **2959 passed / 0 failed / 0 skipped**
  （基线 2952 + pin179 新增 7 = 2959 检，A4 含 7 名
  全 ok）。`emit_c core_http_client` 本轮 a2 过
  （环境 loopback flake，段178 基线复现红）。
  日志 md5：a1 `9d453a81`、a2 `1ffaca1d`、a3 `234c347d`、
  a4 `1f8452fb`、b `c6cf2b7d`、tail `e8e34230`
  （a1/a3/b/tail 同段178，a2 同段177 绿）。分段后
  test 文件已还原纯 pin 版，tracked 干净（仅既有
  untracked scratch）。
- 478 全扫（interp vs C）：match344 / mismatch0 /
  emit_reject115 / match_stub5 / stub_surface3 /
  timeout11，silent0；单跑 30s 复核
  29755ec96b/acfa451075/ad9bab9cfa/e4bc24474d 解决
  （interp/C rc0 stdout 同），有效口径
  match348/timeout7，与段178 同。
  b035b476ae thr_sig interp 30s 仍 timeout、C rc8（已知）。
- registry：change_log 217->218，末条
  stream179-fd7-arms ruling_relay 0（用户主会话
  放行、无 relay 号）type 改 entry_id -；
  entries/candidates/tombstones 23/0/18 不变，
  layers A=24 B=12 C=5 不变；evidence
  `known-fork-registry-stream179-evidence-20261231.jsonl`
  9 行；validate ok、generate/check-view ok、
  gate --expect 23,0,18 ok；registry_sha256
  `88f584ccb0bdfacd18c58b9fef2813f5fdf2a62b40b07de72a5628d490c1251f`。

## 残留面（如实登记，不冒充全清）

1. core 名无 core_batch_refs 登记臂仍 668 名（本段盘点
   675 - 本族 7；含 process_ext 通用臂），语料外
   minim uncovered=1 形仍在，后续按用户放行小族合并
   每段约10名一批。
2. `family_span.fs_cut` 字段与分析侧 uncut 分支保留
   （段164 残留 1，shadow/cut 机制本身）。
3. 细块 refs 仍 span 词法标识符派生（段164 残留 2）。
4. 动态族 piece 名声明标识符匹配（段164 残留 3）。
5. report 退役字段恒 0 保留 JSON 形状（段164 残留 5）。
6. 47 类型差与本段正交，待 BEAR，未碰。
7. sa_std_fd 全 7 名登记已闭合（裸名 fd_* 与
   sa_std_pidfd_* 不在本段面）。

## 未动

held（residual11/21/24/25、inventory166 opendir/
169 recvfrom、resweep99、SAB）未碰；默认流式未切
（仍 shadow）；未合并 ruili-c；未推送、未发 relay、
未改 processed.json/memory——完工后主会话核推回读
汇报。staging 只落 `~/workspace` 内
（`.tmp/stream179/` 树内 scratch）。禁整 env/ps 探查已遵守，
凭证行未记录转发。只做这一段，未开下一段。
