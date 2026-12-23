# RESULT ruili-c 回退开关移除（2026-12-23）

muse relay 84256 原文：「四法未解释0收到。回退开关移除确认,
执行推回读。——muse」YQ7 双签第二签：对账证据四法段头
7781702（未解释 15→0）+ muse 确认 84256。
工作区 ~/workspace/ocaml-sci-panic-residual-design、分支
ruili-c-panic-residual-design、基线
7781702a1e7aab81ad66d12204a9bbce48c3e6cd（开工现读
HEAD/分支一致、工作树干净、磁盘 113G 可用、已读 AGENTS.md）。
不推送、不发 relay、不改水位（watch 核推回读汇报 muse）；
不碰残项11/166/169/resweep99/ococ hello/SAB；
lib/test/bin 对基线零 diff（git diff 实测空）。

**结论先行：回退开关已真移除，正式判定为唯一路径。**
--known-fork-mode 参数与 off/shadow 分支全删（旧参数再传入
argparse 响亮报错 rc2），consumer judge 无 mode 参数、
无 off/shadow 判定路径、判定结果无 mode/shadow_column 键。
适用面口径：interp+emit_c 双端形齐备（--diff 且 --emit-c）
且双端分叉或任一端 timeout 才判定入计数（对账面
mismatch/timeout 人群）；无双端形的普通跑次与双端一致的
match 例不判定、不入计数、不冒充判定，原 status 语义
保留双记（original_status）。entries/candidates/
tombstones 40/0/0 与条目区逐字不变，change_log 23→24。

## 1. 改动逐文件（实现提交 603abcc）

- tools/corpus_runner.py：删 --known-fork-mode 参数与
  mode=off 早退、summary 计数不再以 mode=on 为条件
  （有正式判定即出 known_fork_counts）；known_fork_judge
  加适用面守门（双端齐备+分叉/timeout，见结论；冒烟实测
  hello ok 例初版被判未解释污染计数，收口后不判定）；
  interp 端形改全文 stdout/stderr 入形（原 finally 以
  stdout_tail 截尾+空 stderr 拼形，判定形不真，顺手收口）；
  --known-fork-registry 默认改仓库内路径（tools/ 上级
  known-fork-registry.json，与 cwd 无关，常开判定必需）。
- tools/known_fork_consumer.py：judge 删 mode 参数与
  off/shadow 路径，正式判定唯一路径；export_column 删
  shadow_column 兼容（无生产者）；文件头注释更新为
  开关已移除（84256）。历史文档/证据 off/shadow 字样
  保留不改（证据不回写）。
- tools/known_fork_registry_harness.py：U2 影子断言改写
  为正式判定一致性断言（N-D6 正式判定 V-NONORM+column
  未解释+无 shadow_column/mode 键；P-U2 正式判定与离线
  lookup 逐例一致+judge 无 mode 参机检，不删覆盖）；
  judge_ev 与 H3 调用方去 mode；U6 当前态断言同步终点
  （40/0/0+change_log24 末条 ruling_relay=84256）。
  段一/二/三证据随 harness 全量重跑刷新（3 个 jsonl）。
- known-fork-registry.json：change_log 追加移除记录一条
  （segment=switch-removal、type=定版〔既有枚举内〕、
  ruling_relay=84256、note 注明对账证据四法头 7781702
  未解释 0+muse 确认 84256+开关移除形+适用面）；
  entries/candidates/tombstones 与旧 change_log 逐字
  不变（python 对 HEAD 逐区相等实测）。
- known-fork-registry.md：generate 重生成，check-view 对账。

## 2. 验证读数（原文口径）

- validate ok、violations []、counts entries40/
  candidates0/tombstones0/change_log24、layers A23/C5/B12、
  sha256 02ec9a17de25ab1d540d1556dc47724fb320b763d3ad4a
  77923155a58494d965；check-view ok、diffs []；
  gate（--expect 40,0,0、段三证据、untested0）ok，
  七项 checks 全 true。
- harness 全量：段一 S6 PASS（证据 73 行、未跑 21、
  V-FAIL 0）、段二 T6 PASS（108 行、未跑 8、V-FAIL 0）、
  段三 U6 PASS（140 行、未跑 0、V-FAIL 0，含改写后
  U2 正式判定一致性断言）。
- 负向核验：旧 --known-fork-mode off/shadow/on 三值
  传入均 `error: unrecognized arguments` rc2 响亮失败；
  consumer judge 传 mode= 关键字 TypeError；grep
  tools/*.py 无 off/shadow 生产路径（残留 shadow 字样
  仅 harness 负向断言「无 shadow_column」与证据文）；
  正式判定正例 KF-CAP-01 登记形→归一-登记等价/
  登记等价列，emit_c stderr 一词形变→V-NONORM+
  V-FREEZE/未解释（判定未放宽）。
- 适用面冒烟（合成 sci-root hello.sa，cwd 在仓库外）：
  无 --diff/--emit-c 跑次 ok、无 known_fork 键、summary
  无 known_fork_counts，不崩溃；--diff --emit-c 双端
  一致 match 例同样不判定不入计数；asm-only/interp-only
  端形 known_fork_judge 返回 None（直测）。
- suite/语料全扫不重跑理由：本段只改 tools/登记表/
  文档，lib/test/bin 对基线零 diff；判定路径改动已由
  harness 全量+负向核验+冒烟覆盖，19 例对账面判定
  逻辑本身未改（lookup_one/归一期望零改动，四法证据
  头 7781702 仍为对账锚），不冒充全扫。

## 3. 提交链与工作树

603abcc 实现（开关移除+change_log+视图+证据刷新）、
本提交 RESULT。工作树干净。未推送、未发 relay、
未改水位；待 watch 核推回读汇报 muse。held 项
（残项11/166/169/resweep99/ococ hello）未碰。
未验项：suite/语料全扫未重跑（理由 §2）；真实语料
--diff --emit-c 全扫下 known_fork_counts 与四法
19 例构成的端到端对账待下一次全扫（判定逻辑未改，
预期同构，未实测不冒认）。
