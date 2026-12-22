# RESULT ruili-c 残项19（2026-12-23）

muse relay 82412 派单：「先测 emit_c 守卫 perf
（同机同语料守卫开/关对照，报墙钟与代码体积），
再做 cap 双端形统一探针与 errno/panic 编码
分叉设计稿，三者分开提交 checkpoint；166/169/
resweep99/hello 与残项11 继续 held 不动。」
基线 9be3fea9c0ad58744c822f37d1f121cb89af9a7b
（残项18 头，suite 1369 名），隔离 worktree
~/workspace/ocaml-sci-residual19、分支
ruili-c-residual19。未推送、未发 relay、未更新
水位；held 项未碰。lib/ 零改动（守卫关变体
只本地临时构建、已还原，未提交）。

## 提交链

| 序 | 提交 | 内容 |
|---|---|---|
| 19-1 | d384979 checkpoint(unproven) | 守卫 perf 实测 RESULT |
| 19-2 | 745aa30 checkpoint(unproven) | cap 探针 RESULT + 7 pin |
| 19-3 | 704ad30 checkpoint(unproven) | errno/panic 编码 DESIGN |
| 收尾 | 本 RESULT 提交 | suite 读数登记 |

## 逐项读数

### 19-1 守卫 perf（RESULT-ruili-c-residual19-guard-perf-20261223.md）

478 语料（363 可编译，240 例受守卫影响），
守卫关为临时补丁变体（r18_guard_externs 置空
+ 调用点守卫/post 置空 + core helper 内 4 处
store_out 删除，补丁存 .tmp 不提交）：

- 生成 C：全量 27,961,106 -> 38,917,091 B
  （+39.2%）；受影响子集 +75.0%，均
  +45,650 B/例（helper 块整块发射）；产物
  文件受影响子集 +8.2%（均 +2,022 B/例）。
- cc 墙钟（-O1，4 worker，3 轮中位）：
  47.031s -> 51.812s（+10.2%）；emit 墙钟
  （5 轮中位）7.193s -> 7.294s（噪声内）。
- 合法热路径（-O2，9 轮中位）：feof 7.71x
  （+13.0 ns/调用）、snprintf 2.51x
  （+52.1 ns）、sscanf 1.37x（+18.5 ns）、
  write +3.6%、access/fopen-fclose 噪声内。
- 建议登记：守卫块按簇懒发射、格式扫描
  常量快速路径、FILE 注册表小表直查。

### 19-2 cap 双端形探针（RESULT-ruili-c-residual19-cap-probe-20261223.md）

41 形三端实测（interp / emit_c / 真 libc oracle）：

- 出站 39 形：双端统一 23、登记分叉 13
  （interp 截断 rc0 / C 响亮拒 rc1，const 源
  亦在 registry 内响亮拒）、新响亮形分叉 3
  （write wild 零长、越末端指针零长 send/write），
  无静默错值，与残项18 登记一致。
- **入站 2 形静默分叉标红**：read/recv 目标
  8 B、长 100，interp r=8 截断 / C r=100
  写穿分配，双端 rc0。残项18 定序未覆盖
  入站；本项不修、pin 只锁 interp 侧，
  建议下一项同形 bounds 守卫待 muse 定序。
- pin 新增 7 名（r19 cap unified c/interp、
  write wild zero c/interp、const over c/interp、
  inbound interp）。

### 19-3 errno/panic 编码设计稿（DESIGN-ruili-c-residual19-errno-panic-encoding-20261223.md，198 行）

- errno accmode3：成因 + oracle 五形表
  （普通文件形是返 fd vs -1 的值分叉，不止
  errno）；选项 E0 登记 / E1 interp 镜像内核
  / E2 半镜像 / E3 emit_c 守卫对齐 interp
  -1/EINVAL（推荐，改 pin 1 名）/ E4 sweep 归一。
- panic：出口公式双端同 128+(code&127)，
  分叉在码分配（interp 105 null / 101 OOB，
  emit_c null 并入 101）；选项 P0 登记 /
  P1 emit_c null-base 码 101->105（推荐，
  改 3 处、pin 1 名、13 处 229 pin 审计）/
  P2 interp 反向对齐（不推荐）/ P3 abort
  信号形对齐（不推荐，保持登记 + sweep 归一）
  / P4 sweep 归一。pin 影响清单在稿内。
- 只设计：语义零改动、pin 预期零改动，
  待 muse 定规格端。

## suite

全量一跑（704ad30 头，dune build 后
./_build/default/test/test_sci.exe）：
**1376 passed / 0 failed / 0 skipped**。
名集对残项18 基线 log diff：**+7 / -0**，
新增即 19-2 的 7 pin，全 ok；tls flaky
本跑未现（基线登记 flaky 名本跑 ok），
不掩盖、不冒认修复。语料复扫本项未跑
（lib/ 零改动，残项18 mismatch 10 读数
不因本项变化；入站 cap 形不在 478 语料
登记面内）。

## 工作树

除 .tmp/（探针/测量脚本与原始读数，关键
读数已落各 RESULT/DESIGN）外干净；测试
残留已清理。未推送、未发 relay、未更新
水位；待 watch 核推回读并汇报 muse。
