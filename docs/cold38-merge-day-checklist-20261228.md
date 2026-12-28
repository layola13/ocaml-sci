# cold38-merge-day：merge-day 现核头清单与 epoch52 后 rebaseline 步骤（2026-12-28，muse103315，未构建未合并）

小节名：`cold38-merge-day`。低内存静态小节：只写死清单与步骤，不构建、
不合并、不动主线树。htch-runtime MemAvailable 约 0.44GB < 4GB 门。

## 写死时的现核事实（merge 当天必须重核，禁止照抄本节数字执行）

- 主线远端 `xiaomao-sla` = `11c9dbf`（epoch 66，slabob r9n，
  2026-12-28 21:00 现核 muse103898；muse 所指 epoch60 `86574135`
  已被 epoch61–66 越过，写死时 epoch56 `4d820fd` 口径作废），
  ssh ls-remote + fetch 读回核对；epoch52（`e655d01`）快照已被
  后续 epoch 取代，旧「merge epoch 52→53」口径作废。
- bear 远端 `bear-ocaml-asm` = `893034d`，已越过旧冻结候选 `0592f56`
  （其上合 ruili emit_c seg101 + whole --emit-obj）；「冻结候选
  0592f56」口径作废，merge 对象以 merge 当天现核头为准。
- 两头 merge-base = `2a82854`；自 base 起 bear 改 8 文件、主线改
  65 文件；重叠文件 = `bin/main.ml` + `lib/emit_asm.ml`（不再是旧
  口径的「只重叠 emit_asm.ml」）。
- bear 头 `lib/emit_asm.ml` 有 `SA_INDEX_FUSION` 与 `SA_MEM2REG`
  两个字面量（2026-12-28 21:00 复核纠正：写死时误记无
  SA_MEM2REG，系 grep 模式漏数字所致），主线头两者皆无；
  env 名以 merge 当天 grep（模式须含数字）为准，不许预设。

## A. merge-day 现核头清单（逐项打勾，任一不过停手报 muse）

1. 内存门：`MemAvailable >= 4GB` 才开建/合并；未达只做静态小节。
2. 主线头：fine-token 读回 `heads/xiaomao-sla`，与本地树 HEAD 一致；
   该头 GHA 全绿（记 run id），红则先修红不 merge。
3. bear 头：fine-token 读回 `heads/bear-ocaml-asm` 并 fetch；记全 sha，
   与 BEAR 专线确认该头可合（frontend/defcache/cap 对齐口径）。
4. 祖先与重叠：`git merge-base` 重算；两侧 `diff --name-only base..head`
   求交集，重叠文件逐个预读冲突面（当前预期 bin/main.ml、
   lib/emit_asm.ml，以重算为准）。
5. epoch 现值：grep `lib/compiler_version.ml` 的 `cache_epoch`；
   merge 后 epoch = 现值 + 1（改 emitted 输出必 bump），不写死数字。
6. env 开关面：grep bear 头 emit_asm 的 `SA_[A-Z0-9_]*` 全集
   （模式必须含数字，否则 SA_MEM2REG 会被截成 SA_MEM 漏检），
   与主线对照，新增开关逐个登记进 cold38c getenv 上提清单
   （当前已知 SA_INDEX_FUSION + SA_MEM2REG，两者都要登记）。
7. 在飞分支：slabob r8c 等在飞线要么已入主线、要么明确冻结，
   不许 merge 中途主线头漂移；树干净（`git status --porcelain` 空）。
8. 禁区复核：SA 编译器不动、&mut 返回冻结、bob 零改动、--run-file
   禁用、全量测试走 GHA、AO-AV 不碰。

## B. merge 步骤（清单全过后）

1. 独立 worktree 合 bear 现核头；冲突只许出现在 A4 交集内，
   交集外冲突 = 停手报 muse，不硬解。
2. epoch 按 A5 bump，注释写明 merge 来源 sha 与 emitted 变化面。
3. cold38c getenv 上提清单按 A6 增补后才许动 38c 刀。
4. 子集验证：本地小探针 + subset；A/B 对照 merge 前后 emitted
   （同口径：机器/构建/窗口写明，GHA 与本地数字不混比）。
5. commit 后推主线并 fine-token 读回 ref；GHA 全量裁定，
   红则逐轮修、每轮 epoch 再 +1，绿才报 muse 入账。

## C. epoch52 后 rebaseline 步骤（merge 落地后、38a 开刀前）

1. 旧基线全部作废：cold37 `1cde4536`/epoch31/test1389、epoch52
   快照、旧 rollback md5 表预期值，一律不作判据。
2. 在 merge 后新头重测基线：test_sla/test_sci 计数、subset8 清单
   （本地绝对路径按同 8 单元重生成）、探针全集清点（唯一数/引用数）。
3. rollback md5 表按新头重生成并跑 `tools/cold38/check_rollback_md5_table.py`；
   gate 双臂（baseline_exe/candidate_exe）以新头构建为准。
4. cold 计时新基线：同机同口径记 jobs 数与窗口；GHA 61.586s
   （run 51974040138）只作 GHA 口径参照，不与本地数混比；
   目标仍 ≤99s 后 ≤60s，pilot 实测裁定、不外推承诺。
5. rebaseline 文档入仓（新头 sha/epoch/计数/run id 全写明）后，
   才按 38a→38b→38c(+38d)→38e 逐刀开建，每刀 gate 双臂实跑、
   失败只退本刀不连坐（判据见 cold38-rollback-md5-table 文档）。
6. 38e 重复 label 策略、38d starts_with 严格长于守卫：编辑轮
   写死后才许动对应刀（沿用 gate-fix 文档未决清单）。

## 2026-12-28 21:00 复核结论（muse103898，未构建未合并）

按 muse 所指 epoch60 `86574135` 起核，远端主线已到 epoch66
`11c9dbf`，以现核头为准。差异两处已落盘修正：(1) 主线头/epoch
口径过期（epoch56→66）；(2) SA_MEM2REG 误记为无、实为 bear 头
独有开关，A6 登记面补齐。无差异项：bear 头 `893034d` 未动、
merge-base `2a82854` 未动、重叠仍 `bin/main.ml` +
`lib/emit_asm.ml`、两侧改动文件数 bear 8 / 主线 65 未变。
MemAvailable 约 1.58GB < 4GB 门，不构建不合并。

## 自检（静态，不起构建）

`python3 tools/cold38/check_merge_day_doc.py`：核本文件必备小节/
清单项齐全、无作废口径被写成执行指令、epoch 现值可从
compiler_version.ml 解析。PASS 才许提交本小节。
