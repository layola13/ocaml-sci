# RESULT 段173 sa_idmap_* 10 名登记臂（2026-12-31）

依据：用户 2026-12-31 18:30 CST 主会话放行「放行段173
执行，后续小族合并成每段约10名一批」。工作树
`~/workspace/ocaml-sci-panic-residual-design`，分支
`ruili-c-panic-residual-design`，基线头 `96728b8`
（段172 RESULT，已推远端回读）。

## 提交链（本地，未推送，待主会话核推回读汇报）

| 提交 | 内容 |
|---|---|
| `33fb475` | DESIGN：盘点（无臂 729 名）、选族、红探针、字节不变证明 |
| `36cef23` | 实现：`core_batch_refs` 加 10 臂（lib/emit_c.ml +30 行） |
| `37acce7` | pin：blocklist173 7 检，红验先行（基线 4 pin 红/实现后绿） |
| `979edb7` | registry change_log 211->212 + evidence 9 行 |
| 本文件 | RESULT |

每提交带 user release 2026-12-31 18:30 与段号。
`bin/main.ml`、`lib/compile.ml` 相对基线 diff0。改动
文件全清单：DESIGN 本段文件、`lib/emit_c.ml`、
`test/test_sci.ml`、`known-fork-registry.json`、
`known-fork-registry.md`、
`known-fork-registry-stream173-evidence-20261231.jsonl`、
`tools/known_fork_registry_harness.py`、本 RESULT。

## 盘点与选族

core_externs 1217 名，core_batch_refs 登记臂 488 名，
**无登记臂 729 名**（含 15 名
`sa_std_process_*_command_ext*` 通用臂本段不碰）：
478 语料 uncovered0 只是语料触发面，语料外无臂名
minim 仍 uncovered=1，残余面远未清。选完整小族
`sa_idmap_*` 全 10 名（new/free/set/set_u64/get/
get_u64/has/remove/len/clear，core_externs 与
string_externs 同列 10 名、无一已登记），单 helper
value、无 prelude、无 status 臂，helper
`sa_cx_st_idmap_<名>` 闭包已由既有族承载；10 名不在
stream145 provider override 名单。本段后无臂残余
719 名（完工 fresh 盘点：登记臂 498 名、core-简单臂
729 含 10 特殊臂，残余 719）。

## 登记臂

`core_batch_refs` sa_chan 臂后加 10 臂，guard 镜像
emit_core（58407-58425）：new/free/clear `n>=1`、
set `n>=4`、set_u64/get_u64/has `n>=3`、get `n>=5`、
remove/len `n>=2`，各经 `sa_cx_st_idmap_<名>`。
idmap 全族 10 名至此全登记。

红探针先行（基线 minim）：逐名 uncovered1/
`untagged|sa_idmap_<名>||false|true`，new/get/get_u64/
has/len 5 名 aligned342/families15/declared248/
named264/unnamed78/ref_edges1353，free/set/set_u64/
remove/clear 5 名 aligned334/families13/declared245/
named261/unnamed73/ref_edges1345。C md5 new
`347e1dfd67957022d3902f5f341ee392` 39527B、free
`2218c7a6cb02d13a3ce257be883e5ceb` 11347B、set
`fc8bf58e58f4168e228d5ccd78fc6cd3` 31321B、set_u64
`d040c3e9b0fa44c5b6ce62a767b60eab` 31521B、get
`2ac52b8109031758d3cc770083f484e7` 40487B、get_u64
`90f674c5f1feca97acc33ec099890a41` 39939B、has
`6269449d6d4581d57cb254f761a7c5a1` 39921B、remove
`af8fad104eda945f9d79d5aca34aee5a` 11907B、len
`1b9848ae40f1a3dc3b4479995b807f79` 39694B、clear
`a7ce883992e1440fc8423de0ee9f4a70` 11551B；
10 名合源 aligned342/uncovered1（仅 new 一条
untagged：10 个 body 连续发射、细块记账只首个落
untagged 条，如实登记不按 10 冒称）/families15/
declared248/named264/unnamed78/ref_edges1353，
C 49806B md5 `8d9d3647b48c79a230489e30a9b8ec84`。

补臂后：逐名 uncovered0、aligned343/335/335/335/
343/343/343/335/343/335、families16/14/14/14/16/16/
16/14/16/14、declared249/246/246/246/249/249/249/
246/249/246、named265/262/262/262/265/265/265/262/
265/262、unnamed78/73/73/73/78/78/78/73/78/73、
ref_edges1357/1349/1352/1351/1361/1359/1359/1350/
1358/1349，**C md5 逐名同基线**；合源
aligned352/uncovered0/families25/declared258/
named274/unnamed78/ref_edges1408，**C md5 同基线**。
语义变化明示：10 名形状由 untagged 保守 root 转登记
extern_core root，生成字节不变。

pin 红验：blocklist173 7 检单独跑范围 2150-2156
7/0 全绿；对基线 emit_c（96728b8）同范围跑
3 过/4 红（idmap10_family_covers、
idmap10_decl_conditional、verdict_registration_only、
report_fields_byte_eq 4 个 pin 检 FAIL；
synthetic_shadow_uncut、accounting_identities、
escapes_independent 三个不变式检 ok）。旧 pin 无一
需同步（suite 全段实测）。

## 验证读数

- hello md5 `c522e7de0392ba0f47aab8e55550d8fc` 35049B
  不变（fresh 复核）。
- 478 四模式语料：with C 363，四模式总量与段172 全同
  （escape 32390255 / default 17616826 / shrink_only
  17620004 / pool_only 32385693），**对段172
  corpus-after 字段 diffs 0、dual 差 0**；fam_aligned
  94606、uncovered 0、families 5922、declared 55099、
  ref_edges_source 457150、cp_candidates 10456=cp_fine、
  cp_coarse 0、cp_pooled 53、cp_replacements 267、
  straddle 363 全同（corpus log 除 elapsed 外与段172
  逐字同）。
- suite 分段（TMPDIR 落 `.tmp/stream173/tmpdir`，judge
  by failing names）：A 450+450+450+1127、B 426、
  tail 13，合计 **2916 passed / 1 failed / 0 skipped**
  （基线 2910 + pin173 新增 7 = 2917 检，A4 含 7 名
  全 ok）。唯一红 `pt1 write len bit63` 在 a4
  （pty 形，interp/c/asm rc42 但 stdout 不符），单跑
  范围 1385-1385 复跑 1/0 过，flaky、非本段回归，
  如实登记不冒称全绿；段172 的环境红
  `emit_c core_http_client` 本轮 a2 过。日志 md5：
  a1 `9d453a81`、a2 `1ffaca1d`、a3 `234c347d`、
  a4 `0df65ba7`、b `c6cf2b7d`、tail `e8e34230`
  （a1/a3/b/tail 同段172，a2 同段171）。分段后
  test 文件已还原纯 pin 版，tracked 干净（仅既有
  untracked scratch）。
- 478 全扫（interp vs C）：match344 / mismatch0 /
  emit_reject115 / match_stub5 / stub_surface3 /
  timeout11，silent0；单跑 30s 复核
  29755ec96b/acfa451075/ad9bab9cfa/e4bc24474d 解决
  （interp/C rc0 stdout 同），有效口径
  match348/timeout7，与段172 同。
  b035b476ae thr_sig interp 30s 仍 timeout、C rc8（已知）。
- registry：change_log 211->212，末条
  stream173-idmap10-arms ruling_relay 0（用户主会话
  放行、无 relay 号）type 改 entry_id -；
  entries/candidates/tombstones 23/0/18 不变，
  layers A=24 B=12 C=5 不变；evidence
  `known-fork-registry-stream173-evidence-20261231.jsonl`
  9 行；validate ok、generate/check-view ok、
  gate --expect 23,0,18 ok；registry_sha256
  `a6b493622e860e017f6e366a60f647eef56ec23e69c741453b210a4b0b99f7fc`。

## 残留面（如实登记，不冒充全清）

1. core 名无 core_batch_refs 登记臂仍 719 名（本段盘点
   729 - 本族 10；含 process_ext 通用臂 15 名），语料外
   minim uncovered=1 形仍在，后续按用户放行小族合并
   每段约10名一批。
2. `family_span.fs_cut` 字段与分析侧 uncut 分支保留
   （段164 残留 1，shadow/cut 机制本身）。
3. 细块 refs 仍 span 词法标识符派生（段164 残留 2）。
4. 动态族 piece 名声明标识符匹配（段164 残留 3）。
5. report 退役字段恒 0 保留 JSON 形状（段164 残留 5）。
6. 47 类型差与本段正交，待 BEAR，未碰。
7. idmap 全族 10 名登记已闭合。

## 未动

held（residual11/21/24/25、inventory166 opendir/
169 recvfrom、resweep99、SAB）未碰；默认流式未切
（仍 shadow）；未合并 ruili-c；未推送、未发 relay、
未改 processed.json/memory——完工后主会话核推回读
汇报。staging 只落 `~/workspace` 内
（`.tmp/stream173/` 树内 scratch）。禁整 env/ps 探查已遵守，
凭证行未记录转发。只做这一段，未开下一段。
