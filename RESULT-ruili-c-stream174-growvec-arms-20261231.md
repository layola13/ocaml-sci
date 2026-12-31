# RESULT 段174 sa_growvec_* 9 名登记臂（2026-12-31）

依据：用户 2026-12-31 18:30 CST 主会话放行「放行段173
执行，后续小族合并成每段约10名一批」；本轮只收段174。
工作树 `~/workspace/ocaml-sci-panic-residual-design`，分支
`ruili-c-panic-residual-design`，基线头 `4c3c61a`
（段173 RESULT，已推远端回读）。

## 提交链（本地，未推送，待主会话核推回读汇报）

| 提交 | 内容 |
|---|---|
| `129930e` | DESIGN：盘点（无臂 719 名）、选族、红探针、字节不变证明 |
| `fe808f6` | 实现：`core_batch_refs` 加 9 臂（lib/emit_c.ml +28 行） |
| `48c60f0` | pin：blocklist174 7 检，红验先行（基线 4 pin 红/实现后绿） |
| `ee875de` | registry change_log 212->213 + evidence 9 行 |
| 本文件 | RESULT |

每提交带 user release 2026-12-31 18:30 与段号。
`bin/main.ml`、`lib/compile.ml` 相对基线 diff0。改动
文件全清单：DESIGN 本段文件、`lib/emit_c.ml`、
`test/test_sci.ml`、`known-fork-registry.json`、
`known-fork-registry.md`、
`known-fork-registry-stream174-evidence-20261231.jsonl`、
`tools/known_fork_registry_harness.py`、本 RESULT。

## 盘点与选族

core_externs 1217 名，core_batch_refs 登记臂 498 名，
**无登记臂 719 名**（含 15 名
`sa_std_process_*_command_ext*` 通用臂本段不碰）：
478 语料 uncovered0 只是语料触发面，语料外无臂名
minim 仍 uncovered=1，残余面远未清。选完整小族
`sa_growvec_*` 全 9 名（new/len/reserved/capacity/
is_empty/data_ptr/push/extend_from_slice/free，
core_externs 与 string_externs 同列 9 名、无一已登记），
单 helper value、无 prelude、无 status 臂，helper
`sa_cx_st_gv_<短名>`（extend_from_slice 经
sa_cx_st_gv_extend）闭包已由既有族承载；9 名不在
stream145 provider override 名单。本段后无臂残余
710 名（完工 fresh 盘点：登记臂 507 名、core-简单臂
720 含 10 特殊臂，残余 710）。

## 登记臂

`core_batch_refs` sa_idmap 臂后加 9 臂，guard 镜像
emit_core（58419-58436）：new `n>=2`、len/reserved/
capacity/is_empty/data_ptr/free `n>=1`、push/
extend_from_slice `n>=3`，各经 `sa_cx_st_gv_<短名>`。
growvec 全族 9 名至此全登记。

红探针先行（基线 minim）：逐名 uncovered1/
`untagged|sa_growvec_<名>||false|true`，len/reserved/
capacity/is_empty/data_ptr/push/extend_from_slice
7 名 aligned342/families15/declared248/named264/
unnamed78/ref_edges1353，new/free 2 名 aligned334/
families13/declared245/named261/unnamed73/
ref_edges1345。C md5 new
`73d0549b8f6a120c476407a9eba928f1` 13624B、len
`ba92b3b0df488a587155368a82fd1ca1` 13907B、reserved
`39dbcbb780e29756e4f64c847964e5cf` 13937B、capacity
`c8e64585d4474592652f5645c7a627c7` 13937B、is_empty
`d27652e6190ffeb187981c4fcad342a4` 13941B、data_ptr
`31960356dffdaa06771f10769ea0ee82` 23733B、push
`7c03a02e595fe71ac4a57e6fc5d99ee1` 15281B、
extend_from_slice `f644d8ea55bade9ad3647416ec52bc7f`
15549B、free `e0a8b4300079a8166526314f994fe197` 19993B；
9 名合源 aligned342/uncovered1（仅 new 一条
untagged：9 个 body 连续发射、细块记账只首个落
untagged 条，如实登记不按 9 冒称）/families15/
declared248/named264/unnamed78/ref_edges1353，
C 33643B md5 `8dc02bff6eb15bc84d01f66cf7036cf1`。

补臂后：逐名 uncovered0、aligned335/343/343/343/
343/343/343/343/335、families14/16/16/16/16/16/
16/16/14、declared246/249/249/249/249/249/249/
249/246、named262/265/265/265/265/265/265/265/262、
unnamed73/78/78/78/78/78/78/78/73、
ref_edges1350/1357/1357/1357/1357/1357/1359/1359/1349，
**C md5 逐名同基线**；合源
aligned351/uncovered0/families24/declared257/
named273/unnamed78/ref_edges1394，**C md5 同基线**。
语义变化明示：9 名形状由 untagged 保守 root 转登记
extern_core root，生成字节不变。

pin 红验：blocklist174 7 检单独跑范围 2157-2163
7/0 全绿；对基线 emit_c（4c3c61a）同范围跑
3 过/4 红（growvec9_family_covers、
growvec9_decl_conditional、verdict_registration_only、
report_fields_byte_eq 4 个 pin 检 FAIL；
synthetic_shadow_uncut、accounting_identities、
escapes_independent 三个不变式检 ok）。旧 pin 无一
需同步（suite 全段实测）。

## 验证读数

- hello md5 `c522e7de0392ba0f47aab8e55550d8fc` 35049B
  不变（fresh 复核）。
- 478 四模式语料：with C 363，四模式总量与段173 全同
  （escape 32390255 / default 17616826 / shrink_only
  17620004 / pool_only 32385693），**对段173
  corpus-after 字段 diffs 0、dual 差 0**；fam_aligned
  94606、uncovered 0、families 5922、declared 55099、
  ref_edges_source 457150、cp_candidates 10456=cp_fine、
  cp_coarse 0、cp_pooled 53、cp_replacements 267、
  straddle 363 全同（corpus log 除 elapsed 外与段173
  逐字同）。
- suite 分段（TMPDIR 落 `.tmp/stream174/tmpdir`，judge
  by failing names）：A 450+450+450+1135、B 426、
  tail 13，合计 **2924 passed / 0 failed / 0 skipped**
  （基线 2917 + pin174 新增 7 = 2924 检，A4 含 7 名
  全 ok）。无红名；段173 的 flaky
  `pt1 write len bit63` 本轮 a4 过，环境红
  `emit_c core_http_client` 本轮 a2 过。日志 md5：
  a1 `9d453a81`、a2 `1ffaca1d`、a3 `234c347d`、
  a4 `aaca5d09`、b `c6cf2b7d`、tail `e8e34230`
  （a1/a2/a3/b/tail 同段173）。分段后
  test 文件已还原纯 pin 版，tracked 干净（仅既有
  untracked scratch）。
- 478 全扫（interp vs C）：match345 / mismatch0 /
  emit_reject115 / match_stub5 / stub_surface3 /
  timeout10，silent0；单跑 30s 复核
  acfa451075/ad9bab9cfa/e4bc24474d 解决
  （interp/C rc0 stdout 同），有效口径
  match348/timeout7，与段173 同。
  b035b476ae thr_sig interp 30s 仍 timeout、C rc8（已知）。
- registry：change_log 212->213，末条
  stream174-growvec9-arms ruling_relay 0（用户主会话
  放行、无 relay 号）type 改 entry_id -；
  entries/candidates/tombstones 23/0/18 不变，
  layers A=24 B=12 C=5 不变；evidence
  `known-fork-registry-stream174-evidence-20261231.jsonl`
  9 行；validate ok、generate/check-view ok、
  gate --expect 23,0,18 ok；registry_sha256
  `90f51e4e416a31d8ef160e15892665f4d74cd90425cfcf8f4708810aea0058e7`。

## 残留面（如实登记，不冒充全清）

1. core 名无 core_batch_refs 登记臂仍 710 名（本段盘点
   719 - 本族 9；含 process_ext 通用臂 15 名），语料外
   minim uncovered=1 形仍在，后续按用户放行小族合并
   每段约10名一批。
2. `family_span.fs_cut` 字段与分析侧 uncut 分支保留
   （段164 残留 1，shadow/cut 机制本身）。
3. 细块 refs 仍 span 词法标识符派生（段164 残留 2）。
4. 动态族 piece 名声明标识符匹配（段164 残留 3）。
5. report 退役字段恒 0 保留 JSON 形状（段164 残留 5）。
6. 47 类型差与本段正交，待 BEAR，未碰。
7. growvec 全族 9 名登记已闭合。

## 未动

held（residual11/21/24/25、inventory166 opendir/
169 recvfrom、resweep99、SAB）未碰；默认流式未切
（仍 shadow）；未合并 ruili-c；未推送、未发 relay、
未改 processed.json/memory——完工后主会话核推回读
汇报。staging 只落 `~/workspace` 内
（`.tmp/stream174/` 树内 scratch）。禁整 env/ps 探查已遵守，
凭证行未记录转发。只做这一段，未开下一段。
