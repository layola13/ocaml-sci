# sart 瘦身分批落正支计划（round15 线7，2027-01-01）

## 现状（实测）

- 远端 `sart` 起点 `4c7741e7b9af052e5ca96e2d33e68e537f3f6781`：
  树 2,626 文件 / 321,123,038 B，其中 `sart/converted7` 887 文件 / 143.6 MB，
  `converted6` 569 / 74.1 MB，`converted5` 284 / 37.2 MB，
  `converted4` 231 / 17.6 MB，`converted3` 199 / 11.3 MB，
  `converted2` 124 / 6.8 MB，`converted` 110 / 0.5 MB；
  已入库生成物 `*/build/*` 46 文件 / 27,114,111 B（全在
  `sart/converted7/thread3/build/`）。
- 本地 `sart-wt` 头 `e42f228` 领先 5 提交，差集 7,420 文件 /
  +9,996,612 行 / -0 行，树 9,936 文件 / 585,661,372 B；
  新增主要是 `converted8`–`converted13` 与 `split1` 多份拷贝。
  本地内容已备份：分支 `bear-sart-backup-e42f228-20270101` + 清单
  （round15 线7 工作目录 `BACKUP_MANIFEST.md`），本轮不丢、不改写。

## 约束与方法

- helper `push-branch` 只接受恰好 1 个 fast-forward 提交到 `sart`，
  无强推；每批本地提交建在当前远端头上，推后用 helper `branch`
  回读核对 `pushed_sha`，再 fetch 远端头作为下一批父提交。
- 每批变更 ≤1000 行（numstat add+del，二进制按生成物整文件删计入分组上限）。
- 顺序：先落文档与防再入库规则，再删生成物；多份拷贝
  （converted*/split1）只留 canonical 一份的裁定未定前不删正文拷贝。

## 本轮批次

1. 本计划 + `.gitignore` 增 `sart/**/build/`、`*.bodies`、`*.export`、`*.rtc`。
2. 落本地 `docs/IMMUTABLE_SWITCH.md`（483 行，e42f228 原文）。
3. 起：分批删除 `build/` 中单文件 ≤1000 行的生成物，每批删除行 ≤950。

## 已知卡点（不冒认完成）

- `build/` 中 15 个文件单文件 >1000 行（最大 `app.bodies` 38,793 行 /
  3.69 MB，合计约 24 MB）：在「每批 ≤1000 行」字面规则下整文件删除
  本身即超限，需用户裁定生成物删除是否豁免行数，或接受逐批截断删除。
- 本地 +999 万行差集按 ≤1000 行/批需约 1 万批，helper 单提交推送
  结构上不可行整落；须先定 canonical 拷贝并瘦身到可分批规模，
  或放宽批次行数。未瘦身前不硬推、不强推。
- 试点分支 `bear-sart-slim-pilot`（3824274）与 tag
  `sart-slim-pilot-20270101` 保持不动，作回退参照。
