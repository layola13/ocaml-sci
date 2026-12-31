# RESULT 段177 sa_pty_* 10 名登记臂（2026-12-31）

依据：用户 2026-12-31 18:30 CST 主会话放行「放行段173
执行，后续小族合并成每段约10名一批」；本轮只收段177。
工作树 `~/workspace/ocaml-sci-panic-residual-design`，
分支 `ruili-c-panic-residual-design`，基线头 `c772d77`
（段176 RESULT，已推远端回读）。

## 提交链（本地，未推送，待主会话核推回读汇报）

| 提交 | 内容 |
|---|---|
| `3e7f053` | DESIGN：盘点（无臂 693 名）、选族、红探针、字节不变证明 |
| `63e6a6b` | 实现：`core_batch_refs` 加 10 臂（lib/emit_c.ml +32 行） |
| `258b4fa` | pin：blocklist177 7 检，红验先行（基线 4 pin 红/实现后绿） |
| `2b7c7bd` | registry change_log 215->216 + evidence 9 行 |
| 本文件 | RESULT |

每提交带 user release 2026-12-31 18:30 与段号。
`bin/main.ml`、`lib/compile.ml` 相对基线 diff0。改动
文件全清单：DESIGN 本段文件、`lib/emit_c.ml`、
`test/test_sci.ml`、`known-fork-registry.json`、
`known-fork-registry.md`、
`known-fork-registry-stream177-evidence-20261231.jsonl`、
`tools/known_fork_registry_harness.py`、本 RESULT。

## 盘点与选族

core_externs 1217 名，core_batch_refs 登记臂 524 名，
**无登记臂 693 名**（含 `sa_std_process_*_command_ext*`
通用臂本段不碰）：478 语料 uncovered0 只是语料触发面，
语料外无臂名 minim 仍 uncovered=1，残余面远未清。
选完整小族 `sa_pty_*` 全 10 名（spawn/read/write/poll/
resize/winsize/pid/kill/try_wait/close，core_externs
1565-1574 与 term_externs 2846-2855 同列 10 名、
无一已登记），单 helper value、无 prelude、
无 status 臂，helper `sa_cx_pty_spawn/read/write/poll/
resize/winsize/pid/kill/try_wait/close` 闭包已由
既有 term 族承载；10 名不在 stream145 provider
override 名单。sa_pty_spawn_cwd/sa_pty_master_fd 为
provider 名（不在 core_externs），未混入。本段后
无臂残余 683 名（完工 fresh 盘点：登记臂 534 名、
core-简单臂 693 含 10 特殊臂，残余 683）。

## 登记臂

`core_batch_refs` sa_thread 臂后加 10 臂，guard 镜像
emit_core（61020-61050）：spawn `n>=7`、read/write
`n>=4`、poll/resize/winsize/try_wait `n>=3`、
pid/kill `n>=2`、close `n>=1`，各经对应
`sa_cx_pty_*` helper。sa_pty 全族 10 名至此全登记。

红探针先行（基线 minim）：逐名 uncovered1/
`untagged|sa_pty_<名>||false|true`，10 名同形
aligned912/families15/declared498/named517/
unnamed395/ref_edges8050。C md5 spawn
`9bdf4fb389d1b63f1e95eafc02b34eb0` 62230B、read
`d83ae14702c0ede8ce2128e822064ffe` 59156B、write
`42b98f20eb87182b4ff2a4cf950ae3c7` 58602B、poll
`9ef0921bf0dff158554bee11bb541719` 58068B、resize
`0591a18478b226040307346cfbcb0f47` 32043B、winsize
`368aa561951f6943a083a13995a9959f` 32078B、pid
`1ea74063e61e213f63ac4693d997aa01` 57478B、kill
`d8198e186a220e57ccebff41e5c70e84` 31308B、try_wait
`462ece4e0560eba75bce085b440a349d` 58237B、close
`279728e425beef5a377e551b98b76222` 30851B；10 名合源
aligned912/uncovered1（仅 spawn 一条 untagged：10 个
body 连续发射、细块记账只首个落 untagged 条，如实
登记不按 10 冒称）/families15/declared498/named517/
unnamed395/ref_edges8050，C 72672B md5
`a15f5ea01518097c5da13474a4f85cd5`。

补臂后：逐名 uncovered0、aligned913（10 名全）、
families16、declared499、named518、unnamed395、
ref_edges8060/8057/8057/8056/8056/8056/8055/8055/
8056/8054，**C md5 逐名同基线**；合源 aligned922/
uncovered0/families25/declared508/named527/
unnamed395/ref_edges8112，**C md5 同基线**。
语义变化明示：10 名形状由 untagged 保守 root 转登记
extern_core root，生成字节不变。

pin 红验：blocklist177 7 检单独跑范围 2178-2184
7/0 全绿；对基线 emit_c（c772d77）同范围跑
3 过/4 红（pty10_family_covers、
pty10_decl_conditional、verdict_registration_only、
report_fields_byte_eq 4 个 pin 检 FAIL；
synthetic_shadow_uncut、accounting_identities、
escapes_independent 三个不变式检 ok）。旧 pin 无一
需同步（suite 全段实测）。

## 验证读数

- hello md5 `c522e7de0392ba0f47aab8e55550d8fc` 35049B
  不变（fresh 复核）。
- 478 四模式语料：with C 363，四模式总量与段176 全同
  （escape 32390255 / default 17616826 / shrink_only
  17620004 / pool_only 32385693），**对段176
  corpus-after 字段 diffs 0、dual 差 0**（1452 份 md5）；
  fam_aligned 94606、uncovered 0、families 5922、
  declared 55099、ref_edges_source 457150、
  cp_candidates 10456=cp_fine、cp_coarse 0、
  cp_pooled 53、cp_replacements 267、straddle 363
  全同（corpus log 除 elapsed 外与段176 逐字同）。
- suite 分段（TMPDIR 落 `.tmp/stream177/tmpdir`，judge
  by failing names）：A 450+450+450+1156、B 426、
  tail 13，合计 **2945 passed / 0 failed / 0 skipped**
  （基线 2938 + pin177 新增 7 = 2945 检，A4 含 7 名
  全 ok）。`emit_c core_http_client` 本轮在 a2 过
  （450/0；段176 同检红且基线复现，环境 loopback
  flake，非回归）。日志 md5：a1 `9d453a81`、
  a2 `1ffaca1d`、a3 `234c347d`、a4 `b00e165d`、
  b `c6cf2b7d`、tail `e8e34230`（a1/a3/b/tail 同段176，
  a2 同段175）。分段后 test 文件已还原纯 pin 版，
  tracked 干净（仅既有 untracked scratch）。
- 478 全扫（interp vs C）：match344 / mismatch0 /
  emit_reject115 / match_stub5 / stub_surface3 /
  timeout11，silent0；单跑 30s 复核
  29755ec96b/acfa451075/ad9bab9cfa/e4bc24474d 解决
  （interp/C rc0 stdout 同），有效口径
  match348/timeout7，与段176 同。
  b035b476ae thr_sig interp 30s 仍 timeout、C rc8（已知）。
- registry：change_log 215->216，末条
  stream177-pty10-arms ruling_relay 0（用户主会话
  放行、无 relay 号）type 改 entry_id -；
  entries/candidates/tombstones 23/0/18 不变，
  layers A=24 B=12 C=5 不变；evidence
  `known-fork-registry-stream177-evidence-20261231.jsonl`
  9 行；validate ok、generate/check-view ok、
  gate --expect 23,0,18 ok；registry_sha256
  `210fa8267d9878923c271e0d88de76b4bf1db1319e4984565ef1cbf8988cb9aa`。

## 残留面（如实登记，不冒充全清）

1. core 名无 core_batch_refs 登记臂仍 683 名（本段盘点
   693 - 本族 10；含 process_ext 通用臂），语料外
   minim uncovered=1 形仍在，后续按用户放行小族合并
   每段约10名一批。
2. `family_span.fs_cut` 字段与分析侧 uncut 分支保留
   （段164 残留 1，shadow/cut 机制本身）。
3. 细块 refs 仍 span 词法标识符派生（段164 残留 2）。
4. 动态族 piece 名声明标识符匹配（段164 残留 3）。
5. report 退役字段恒 0 保留 JSON 形状（段164 残留 5）。
6. 47 类型差与本段正交，待 BEAR，未碰。
7. sa_pty 全族 10 名登记已闭合（spawn_cwd/master_fd
   为 provider 名，不在此族 core 登记面）。

## 未动

held（residual11/21/24/25、inventory166 opendir/
169 recvfrom、resweep99、SAB）未碰；默认流式未切
（仍 shadow）；未合并 ruili-c；未推送、未发 relay、
未改 processed.json/memory——完工后主会话核推回读
汇报。staging 只落 `~/workspace` 内
（`.tmp/stream177/` 树内 scratch）。禁整 env/ps 探查已遵守，
凭证行未记录转发。只做这一段，未开下一段。
