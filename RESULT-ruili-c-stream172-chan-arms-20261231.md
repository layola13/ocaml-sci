# RESULT 段172 sa_chan_* 8 名登记臂（2026-12-31）

依据：muse relay 108753 派单「下一段自取未覆盖面真实现
带测试，推报号」，watch 本轮认领段172（夜间静默期未发
relay 认领）。工作树
`~/workspace/ocaml-sci-panic-residual-design`，分支
`ruili-c-panic-residual-design`，基线头 `f5877e7`
（段171 RESULT，已推远端回读）。

## 提交链（本地，未推送，待 watch 核推回读汇报 muse）

| 提交 | 内容 |
|---|---|
| `69dae43` | DESIGN：盘点（无臂 737 名）、选族、红探针、字节不变证明 |
| `1f928b9` | 实现：`core_batch_refs` 加 8 臂（lib/emit_c.ml +26 行） |
| `720e0d3` | pin：blocklist172 7 检，红验先行（基线 4 pin 红/实现后绿） |
| `d366a9b` | registry change_log 210->211 + evidence 9 行 |
| 本文件 | RESULT |

每提交带 relay 108753。`bin/main.ml`、
`lib/compile.ml` 相对基线 diff0。改动文件全清单：DESIGN
本段文件、`lib/emit_c.ml`、`test/test_sci.ml`、
`known-fork-registry.json`、`known-fork-registry.md`、
`known-fork-registry-stream172-evidence-20261231.jsonl`、
`tools/known_fork_registry_harness.py`、本 RESULT。

## 盘点与选族

core_externs 1217 名，core_batch_refs 登记臂 480 名，
**无登记臂 737 名**（含 15 名
`sa_std_process_*_command_ext*` 通用臂本段不碰）：
478 语料 uncovered0 只是语料触发面，语料外无臂名 minim
仍 uncovered=1，残余面远未清。选完整小族
`sa_chan_*` 全 8 名（make/send/recv/len/cap/destroy/
close/select，core_externs 与 task_externs 同列 8 名、
无一已登记），单 helper value、无 prelude、无 status 臂，
helper `sa_cx_tk_chan_make/send/recv/len/cap/destroy/
close/select` 闭包已由 task_decl（task_present）承载；
8 名不在 stream145 provider override 名单。本段后无臂
残余 729 名（完工 fresh 盘点：登记臂 488 名、
core-简单臂 739 含 10 特殊臂，残余 729）。

## 登记臂

`core_batch_refs` sa_term 臂后加 8 臂，guard 镜像
emit_core：make `n>=2` -> `sa_cx_tk_chan_make`，send
`n>=2` -> `sa_cx_tk_chan_send`，recv `n>=3` ->
`sa_cx_tk_chan_recv`，len `n>=2` -> `sa_cx_tk_chan_len`，
cap `n>=2` -> `sa_cx_tk_chan_cap`，destroy `n>=1` ->
`sa_cx_tk_chan_destroy`，close `n>=1` ->
`sa_cx_tk_chan_close`，select `n>=8` ->
`sa_cx_tk_chan_select`。chan 全族 8 名至此全登记。

红探针先行（基线 minim）：逐名 uncovered1/
`untagged|sa_chan_<名>||false|true`，make/send/recv/
len/cap/select 6 名 aligned421/families14/declared229/
named273/unnamed148/ref_edges2448，destroy/close 2 名
aligned413/families12/declared226/named270/unnamed143/
ref_edges2440。C md5 make
`340b192541fb635761fdf2a08727d3bd` 45251B、send
`0f18a255d269460846ead934c1333ec4` 21485B、recv
`8a727bf0bc6438983c267e3a214113cb` 45304B、len
`7e4d1433aa3eb784c08d727a06a5289d` 44268B、cap
`b64139262288a5ce72d39f1752dfc61e` 44283B、destroy
`d1e363f20b66a2c73c9cae57c199aea9` 17287B、close
`d592a7aadbe4e23aaec1580cf4aa649b` 17583B、select
`2f400975de356253e80211d9a6c4c490` 47665B；
8 名合源 aligned421/uncovered1（仅 make 一条
untagged：8 个 body 连续发射、细块记账只首个落
untagged 条，如实登记不按 8 冒称）/families14/
declared229/named273/unnamed148/ref_edges2448，
C 55319B md5 `acd0d60c636d1934852dde855f78fa08`。

补臂后：逐名 uncovered0、aligned422/422/422/422/422/
414/414/422、families15/15/15/15/15/13/13/15、
declared230/230/230/230/230/227/227/230、named274/
274/274/274/274/271/271/274、unnamed148/148/148/148/
148/143/143/148、ref_edges2453/2453/2454/2453/2453/
2444/2444/2459，**C md5 逐名同基线**；合源
aligned429/uncovered0/families22/declared237/named281/
unnamed148/ref_edges2493，**C md5 同基线**。语义变化
明示：8 名形状由 untagged 保守 root 转登记 extern_core
root，生成字节不变。

pin 红验：blocklist172 7 检对基线 emit_c（f5877e7）
范围 2143-2149 跑 3 过/4 红（chan8_family_covers、
chan8_decl_conditional、verdict_registration_only、
report_fields_byte_eq 4 个 pin 检 FAIL；
synthetic_shadow_uncut、accounting_identities、
escapes_independent 三个不变式检 ok），实现后范围
7/0、A4 1121/0/0 全绿。旧 pin 无一需同步（suite
全段实测）。

## 验证读数

- hello md5 `c522e7de0392ba0f47aab8e55550d8fc` 35049B
  不变（fresh 复核）。
- 478 四模式语料：with C 363，四模式总量与段171 全同
  （escape 32390255 / default 17616826 / shrink_only
  17620004 / pool_only 32385693），**1452 份 md5 对段171
  corpus-after diffs 0、dual 差 0**；fam_aligned 94606、
  uncovered 0、families 5922、declared 55099、
  ref_edges_source 457150、cp_candidates 10456=cp_fine、
  cp_coarse 0、cp_pooled 53、cp_replacements 267、
  straddle 363 全同（corpus log 除 elapsed 外与段171
  逐字同）。
- suite 分段（TMPDIR 落 `.tmp/stream172/tmpdir`，judge
  by failing names）：A 450+449+450+1121、B 426、
  tail 13，合计 **2909 passed / 1 failed / 0 skipped**
  （基线 2903 + pin172 新增 7 = 2910 检，A4 含 7 名
  全 ok）。唯一红 `emit_c core_http_client` 在 a2
  （449/1，复跑同红），基线 emit_c 范围 533-533 复现
  0/1，环境 loopback 形、非本段回归，如实登记不冒称
  全绿。日志 md5：a1 `9d453a81`、a2 `c927b9bb`、
  a3 `234c347d`、a4 `7937f1fa`、b `c6cf2b7d`、
  tail `e8e34230`（a1/a3/b/tail 同段171）。分段后
  test 文件已还原纯 pin 版，tracked 干净（仅既有
  untracked scratch）。
- 478 全扫（interp vs C）：match345 / mismatch0 /
  emit_reject115 / match_stub5 / stub_surface3 /
  timeout10，silent0；单跑 30s 复核
  acfa451075/ad9bab9cfa/e4bc24474d 解决（interp/C rc0
  stdout 同），有效口径 match348/timeout7，与段171 同。
  b035b476ae thr_sig interp 30s 仍 timeout、C rc8（已知）。
- registry：change_log 210->211，末条
  stream172-chan8-arms ruling 108753 type 改
  entry_id -；entries/candidates/tombstones 23/0/18
  不变，layers A=24 B=12 C=5 不变；evidence
  `known-fork-registry-stream172-evidence-20261231.jsonl`
  9 行；validate ok、generate/check-view ok、
  gate --expect 23,0,18 ok；registry_sha256
  `bacf97539fb730db4bf267d96f27fb580f8ad239709e5dec6f4947a1877c3240`。

## 残留面（如实登记，不冒充全清）

1. core 名无 core_batch_refs 登记臂仍 729 名（本段盘点
   737 - 本族 8；含 process_ext 通用臂 15 名），语料外
   minim uncovered=1 形仍在，后续段可继续按族自取。
2. `family_span.fs_cut` 字段与分析侧 uncut 分支保留
   （段164 残留 1，shadow/cut 机制本身）。
3. 细块 refs 仍 span 词法标识符派生（段164 残留 2）。
4. 动态族 piece 名声明标识符匹配（段164 残留 3）。
5. report 退役字段恒 0 保留 JSON 形状（段164 残留 5）。
6. 47 类型差与本段正交，待 BEAR，未碰。
7. chan 全族 8 名登记已闭合。

## 未动

held（residual11/21/24/25、inventory166 opendir/
169 recvfrom、resweep99、SAB）未碰；默认流式未切
（仍 shadow）；未合并 ruili-c；未推送、未发 relay、
未改 processed.json/memory——完工后 watch 核推回读
汇报 muse。staging 只落 `~/workspace` 内
（`.tmp/stream172/` 树内 scratch）。禁整 env/ps 探查已遵守，
凭证行未记录转发。只做这一段，未开下一段。
