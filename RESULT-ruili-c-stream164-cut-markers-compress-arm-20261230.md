# RESULT 段164 extern_core 标记清 + compress 登记臂（2026-12-30）

依据：用户 2026-12-30 20:40 CST 主会话放行段164 执行 +
muse relay 108548 派单，范围 = 段163 RESULT 残留面第 3、4 条。
工作树 `~/workspace/ocaml-sci-panic-residual-design`，分支
`ruili-c-panic-residual-design`，基线头 `3328bf4`（段163
knife5 RESULT，已推远端回读）。

## 提交链（本地，未推送，待 watch 核推回读汇报 muse）

| 提交 | 内容 |
|---|---|
| `5431d10` | DESIGN：消费者盘点、34 标记逐个裁定、fs_cut 保留理由、字节不变证明、pin 同步面 |
| `817d27b` | 实现：删 34 个恒 true `*_cut` 标记 + cut plumbing 内联 + `core_batch_refs` compress 臂（lib/emit_c.ml +490/-750，71146->70885 行） |
| `bd0af47` | pin：blocklist164 7 检 + blocklist163 残差 pin 同步 |
| `6381b0a` | registry change_log 202->203 + evidence 9 行 |
| 本文件 | RESULT |

每提交带 relay 108548。`bin/main.ml`、`lib/compile.ml`
相对基线 diff0。改动文件全清单：DESIGN 本段文件、
`lib/emit_c.ml`、`test/test_sci.ml`、
`known-fork-registry.json`、`known-fork-registry.md`、
`known-fork-registry-stream164-evidence-20261230.jsonl`、
`tools/known_fork_registry_harness.py`、本 RESULT。

## 标记清口径（真删除）

- 34 个 `let *_cut = true in` 全删：cond_dyn/argc_builtin/
  fs_nh_std/thr_fd_sig/thr_other/header/extern_weak 7 个 +
  extern_core 批次 27 个（段116-162），连同专属注释块。
- plumbing 内联：`emit_family_pieces`/`dyn_close` 删 `?cut`
  形参，构造 `fs_cut = true` 直写，13 处 `~cut:` 去参；
  `core_batch_refs` 每臂三元组降二元组（437 臂去 cut 元），
  返回值只剩 refs，发射循环 `Some refs`。
- 改后 grep：`let \w+_cut = true` 0、`~cut:`/`?cut`/
  `batch_cut` 0；`_cut` 后缀仅剩 `fs_cut`（21 处提及）。

## compress 登记臂

`core_batch_refs` 末加 `sa_std_compress_supported` 臂
（n>=1，单 helper `sa_cx_comp_supported`，无 prelude、
无 status，guard 镜像 emit_core 58057 臂）。红探针先行：
基线 minim aligned246/uncovered1/
`untagged|sa_std_compress_supported||false|true`/
families12/declared162/named178/ref_edges_source864，
C 36636B md5 `53ddf5b4fd8d68d6140c312f003dac7b`；
补臂后 aligned247/uncovered0/families13/declared163/
named179/ref_edges_source868，**C md5 同基线**
（完工 fresh 复核同）。语义变化明示：该形状由 untagged
保守 root 转登记 extern_core root，生成字节不变。
blocklist163 残差 pin 改名
`residual_registered_stream164`，期望同步 uncovered0。

## 验证读数

- hello md5 `c522e7de0392ba0f47aab8e55550d8fc` 35049B
  不变（fresh 复核）。
- 478 四模式语料：with C 363，四模式总量与段163 全同
  （escape 32390255 / default 17616826 / shrink_only
  17620004 / pool_only 32385693），**1452 份 md5 对段163
  corpus-after diffs 0、dual 差 0**；fam_aligned 94606、
  uncovered 0、families 5922、declared 55099、
  ref_edges_source 457150、cp_candidates 10456=cp_fine、
  cp_coarse 0、cp_pooled 53、cp_replacements 267、
  straddle 363 全同。
- suite 分段（TMPDIR 落 `.tmp/stream164/tmpdir`，judge by
  failing names）：A 450+450+450+1065、B 426、tail 13，
  合计 **2854 passed / 0 failed / 0 skipped**（基线 2847
  + pin164 新增 7，A4 含 7 名全 ok）。A4 首跑遭 runtime
  重启中断（variant 未还原），纯 pin 版重施插入还原并
  提交 bd0af47 后全段复跑，如实登记。日志 md5：
  a1 `9d453a81`、a2 `1ffaca1d`、a3 `234c347d`、
  a4 `26017492`、b `c6cf2b7d`、tail `e8e34230`
  （a1/a2/a3/b/tail 同段163）。分段后 test 文件已还原
  纯 pin 版，tracked 干净（仅既有 untracked scratch）。
- 478 全扫（interp vs C）：match344 / mismatch0 /
  emit_reject115 / match_stub5 / stub_surface3 /
  timeout11，silent0；单跑 30s 复核
  acfa451075/ad9bab9cfa/e4bc24474d/29755ec96b 解决
  （interp/C rc0 stdout 同；29755ec96b 本轮全扫 timeout、
  段163 全扫 match，环境抖动），有效口径
  match348/timeout7，与段163 同。b035b476ae thr_sig
  interp 30s 仍 timeout、C rc8（已知）。
- registry：change_log 202->203，末条
  stream164-cut-markers-compress-arm ruling 108548
  type 改 entry_id -；entries/candidates/tombstones
  23/0/18 不变，layers A=24 B=12 C=5 不变；evidence
  `known-fork-registry-stream164-evidence-20261230.jsonl`
  9 行；validate ok、generate/check-view ok、
  gate --expect 23,0,18 ok；registry_sha256
  `80e65ee2734c7fe8aa1d36008322c53538bdf57eece2c4374886c3d1ccc377cf`。

## 残留面（如实登记，不冒充全清）

1. `family_span.fs_cut` 字段与分析侧 uncut 分支保留：
   它是 shadow/cut 语义机制本身（下一批新族仍走 shadow
   先行、dual 全零后切），test 116 处合成 uncut pin 是
   其 pin 面；生产路径清标记后恒 true。待 shadow 流程
   本身退役时再删。
2. 细块 refs 仍 span 词法标识符派生（段163 残留 1）。
3. 动态族 piece 名声明标识符匹配（段163 残留 2）。
4. 其余 5 个 `sa_std_compress_*` 名（encode/decode/
   buffer_data/buffer_len/buffer_free）仍无
   `core_batch_refs` 臂——本段口径只补 supported，
   其余未测、未登记，如实挂账。
5. report 退役字段恒 0 保留 JSON 形状（段163 残留 5）。
6. 47 类型差与本段正交，待 BEAR，未碰。

## 未动

held（residual11/21/24/25、inventory166/169、resweep99、
ococ hello、SAB）未碰；默认流式未切（仍 shadow）；未合并
ruili-c；未推送、未发 relay、未改水位/memory——完工后
watch 核推回读汇报 muse。staging 只落 `~/workspace` 内
（`.tmp/stream164/` 树内 scratch）。禁整 env 探查已遵守，
凭证行未记录转发。只做这一段，未开下一段。
