# RESULT 段180 sa_std_pidfd_* 6 名登记臂（2026-12-31）

依据：用户 2026-12-31 18:30 CST 主会话放行「放行段173
执行，后续小族合并成每段约10名一批」；本轮只收段180。
工作树 `~/workspace/ocaml-sci-panic-residual-design`，
分支 `ruili-c-panic-residual-design`，基线头 `bc60d6b`
（段179 RESULT，已推远端回读）。

## 提交链（本地，未推送，待 watch 核推回读汇报）

| 提交 | 内容 |
|---|---|
| `e507f8c` | DESIGN：盘点（无臂 668 名）、选族、红探针、字节不变证明 |
| `5eb32c0` | 实现：`core_batch_refs` 加 6 臂（lib/emit_c.ml +25 行） |
| `3a63588` | pin：blocklist180 7 检，红验先行（基线 4 pin 红/实现后绿） |
| `8745c38` | registry change_log 218->219 + evidence 9 行 |
| 本文件 | RESULT |

每提交带 user release 2026-12-31 18:30 与段号。
`bin/main.ml`、`lib/compile.ml` 相对基线 diff0。改动
文件全清单：DESIGN 本段文件、`lib/emit_c.ml`、
`test/test_sci.ml`、`known-fork-registry.json`、
`known-fork-registry.md`、
`known-fork-registry-stream180-evidence-20261231.jsonl`、
`tools/known_fork_registry_harness.py`、本 RESULT。

## 盘点与选族

core_externs 1217 名，core_batch_refs 登记臂 549 名，
**无登记臂 668 名**（含 `sa_std_process_*_command_ext*`
通用臂本段不碰）：478 语料 uncovered0 只是语料触发面，
语料外无臂名 minim 仍 uncovered=1，残余面远未清。
选完整小族 `sa_std_pidfd_*` 全 6 名（kill/send_signal/
wait/wait_raw/try_wait/try_wait_raw，core_externs
1143-1148 行、无一已登记），单 helper value、无
prelude、无 status 臂，helper
`sa_cx_proc_signal/sa_cx_proc_wait/sa_cx_proc_try_wait_arm`
闭包已由既有 proc 族承载；6 名不在 stream145
provider/override 名单。sa_std_process_*pidfd* 5 名
未混入。本段后无臂残余 662 名（完工 fresh 盘点：
登记臂 555 名、core-简单臂 672 含 10 特殊臂，
残余 662）。

## 登记臂

`core_batch_refs` sa_std_fd 臂后加 6 臂，guard 镜像
emit_core（59844-59876）：kill `n>=1`、send_signal/
wait/wait_raw `n>=2`、try_wait/try_wait_raw `n>=3`，
各经对应 helper。sa_std_pidfd 全 6 名至此全登记。

红探针先行（基线 minim）：逐名 uncovered1/
`untagged|sa_std_pidfd_<名>||false|true`；6 名同形
aligned843/families14/declared458/named477/unnamed366/
ref_edges7120。C md5 kill
`87dcaa756c861093a721eed16f11a534` 30822B、send_signal
`f9c302e3e3226b1c16d87ea0485765c2` 30930B、wait
`c5d76c6e032fc7ba561ee290058aa844` 57075B、wait_raw
`72240cf248ee0097643e72c14821372f` 57087B、try_wait
`6d43cf6212dfd702f60f436116463b13` 57320B、try_wait_raw
`557674ca6a10f1153a593d67362cb4b6` 57332B；6 名合源
aligned843/uncovered1（仅 kill 一条 untagged：6 个
body 连续发射、细块记账只首个落 untagged 条，如实
登记不按 6 冒称）/families14/declared458/named477/
unnamed366/ref_edges7120，C 61711B md5
`18d50d94e558b5d9d871a79013a42c60`。

补臂后：逐名 uncovered0，aligned844 全/families15/
declared459/named478/unnamed366/ref_edges7124（kill）/
7125（send_signal/wait/wait_raw）/7126（try_wait/
try_wait_raw），**C md5 逐名同基线**；合源
aligned849/uncovered0/families20/declared464/
named483/unnamed366/ref_edges7151，**C md5 同基线**。
语义变化明示：6 名形状由 untagged 保守 root 转登记
extern_core root，生成字节不变。

pin 红验：blocklist180 7 检单独跑范围 2199-2205
7/0 全绿；对基线 emit_c（bc60d6b）同范围跑
3 过/4 红（pidfd6_family_covers、pidfd6_decl_conditional、
verdict_registration_only、report_fields_byte_eq
4 个 pin 检 FAIL；synthetic_shadow_uncut、
accounting_identities、escapes_independent 三个
不变式检 ok）。旧 pin 无一需同步（suite 全段实测）。

## 验证读数

- hello md5 `c522e7de0392ba0f47aab8e55550d8fc` 35049B
  不变（fresh 复核）。
- 478 四模式语料：with C 363，四模式总量与段179 全同
  （escape 32390255 / default 17616826 / shrink_only
  17620004 / pool_only 32385693），**对段179
  corpus-after 字段 diffs 0、dual 差 0**（1452 份 md5，
  478 行逐行相等，corpus-after.jsonl 逐字节同）；
  fam_aligned 94606、uncovered 0、families 5922、
  declared 55099、ref_edges_source 457150、
  cp_candidates 10456=cp_fine、cp_coarse 0、
  cp_pooled 53、cp_replacements 267、straddle 363
  全同（corpus log 除 elapsed 外与段179 逐字同）。
- suite 分段（TMPDIR 落 `.tmp/stream180/tmpdir`，judge
  by failing names）：A 450+450+450+1177、B 426、
  tail 13，合计 **2966 passed / 0 failed / 0 skipped**
  （基线 2959 + pin180 新增 7 = 2966 检，A4 含 7 名
  全 ok）。`emit_c core_http_client` 本轮 a2 过
  （环境 loopback flake，段178 基线复现红）。
  日志 md5：a1 `9d453a81`、a2 `1ffaca1d`、a3 `234c347d`、
  a4 `d1cc263f`、b `c6cf2b7d`、tail `e8e34230`
  （a1/a2/a3/b/tail 同段179）。分段后 test 文件已还原
  纯 pin 版，tracked 干净（仅既有 untracked scratch）。
- 478 全扫（interp vs C）：match344 / mismatch0 /
  emit_reject115 / match_stub5 / stub_surface3 /
  timeout11，silent0；单跑 30s 复核
  29755ec96b/acfa451075/ad9bab9cfa/e4bc24474d 解决
  （interp/C rc0 stdout 同），有效口径
  match348/timeout7，与段179 同。
  b035b476ae thr_sig interp 30s 仍 timeout、C rc8（已知）。
- registry：change_log 218->219，末条
  stream180-pidfd6-arms ruling_relay 0（用户主会话
  放行、无 relay 号）type 改 entry_id -；
  entries/candidates/tombstones 23/0/18 不变，
  layers A=24 B=12 C=5 不变；evidence
  `known-fork-registry-stream180-evidence-20261231.jsonl`
  9 行；validate ok、generate/check-view ok、
  gate --expect 23,0,18 ok；registry_sha256
  `0b4b568b65f4f15ab79e4f7090b0626e63326915486695ce20cd1712e08571f4`。

## 残留面（如实登记，不冒充全清）

1. core 名无 core_batch_refs 登记臂仍 662 名（本段盘点
   668 - 本族 6；含 process_ext 通用臂），语料外
   minim uncovered=1 形仍在，后续按用户放行小族合并
   每段约10名一批。
2. `family_span.fs_cut` 字段与分析侧 uncut 分支保留
   （段164 残留 1，shadow/cut 机制本身）。
3. 细块 refs 仍 span 词法标识符派生（段164 残留 2）。
4. 动态族 piece 名声明标识符匹配（段164 残留 3）。
5. report 退役字段恒 0 保留 JSON 形状（段164 残留 5）。
6. 47 类型差与本段正交，待 BEAR，未碰。
7. sa_std_pidfd 全 6 名登记已闭合
   （sa_std_process_*pidfd* 不在本段面）。

## 未动

held（residual11/21/24/25、inventory166 opendir/
169 recvfrom、resweep99、SAB）未碰；默认流式未切
（仍 shadow）；未合并 ruili-c；未推送、未发 relay、
未改 processed.json/memory——完工后 watch 核推回读
汇报。staging 只落 `~/workspace` 内
（`.tmp/stream180/` 树内 scratch）。禁整 env/ps 探查已遵守，
凭证行未记录转发。只做这一段，未开下一段。
