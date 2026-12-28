# RESULT ruili-c 段128 多TU切默认 cap256 + 试拼准备（2026-12-28）

依据 muse relay 103300「段127入账1c7b5f3d。
裁定:多TU切默认,cap256函数/片,段128做
切换+试拼。」基线
1c7b5f3d8997b61c8e456f42ee1385ee8ca2db83
（段127头，开工现读 branch/HEAD 合、tracked
干净，既有 untracked scratch 保留未删未入仓），
分支 ruili-c-panic-residual-design，工作区
~/workspace/ocaml-sci-panic-residual-design。
held 项（resweep99 收尾、residual11/21/24/25、
inventory166/169）、SAB、47 类型差（待 BEAR）
一律未碰；不合并 ruili-c、不动 BEAR 分支；
不推送、不发 relay、不改水位/memory（完工后
watch 核推回读汇报 muse）。

**结论：多 TU 切默认落地（build-c 默认
cap256 函数/1MiB 每片，段126 分区 + 段127
最小头/static 恢复形态）。小规模（分区
<=1 片）默认输出与段127 单 TU 逐字节同，
真多片时 -o 为 runtime TU + 分片/最小头/
manifest 文件集，SA_EMIT_C_SINGLE_TU=1
回退旧形状。等价 26/26 + 80/80、478
mismatch0、suite 分段 2644/0/0、默认 md5
变化范围为语料/形状 0 份（全单片），只在
>256 函数程序变形状。缩放默认路径 4000
档并行-j4 1.70/1.68s 胜单 TU 2.18/2.18s。
试拼增量清单（相对段101头 3624355）见下，
供 BEAR 选择性移植，未实际合并。**

## 提交链

| 序 | 提交 | 内容 |
|---|---|---|
| 基线 | 1c7b5f3 | 段127头 |
| checkpoint | 81a2fc1 | DESIGN：切换定刀+验证口径 |
| 切换 | 8b82390 | emit_c_files_opt + build-c 接线 |
| pin | 29438ed | blocklist128 pin 5 名 |
| 登记+证据 | eb4ecd8 | change_log167、harness 锚、证据 12 行 |
| 收尾 | 本 RESULT 提交 | 只加本文件 |

每提交带 relay 103300。

## 切换实现与冻结面 diff（逐文件）

试拼期冻结 emit_c 接口与 build-c 接线，
本次为 muse 103300 裁定授权的唯一接口面
变更。相对基线 1c7b5f3：

- `lib/emit_c.ml` +172/-37：新增对外入口
  `emit_c_files_opt ~shrink ~constpool
  ~out_name m : (string * string) list`；
  内部抽 `emit_c_prepare`（共享计算，
  report/shadow env 副作用顺序不变）；
  `shadow127_partition` 加 ~prefix 形参
  （`shadow127_partition_prefixed`，shadow
  入口签名与 sa_tu 命名/字节不变，默认
  prefix 由 -o stem 派生 `<stem>_tu`，头
  guard 大写派生）。既有 `emit_c`/
  `emit_c_opt` 签名与返回字节不变（单 TU
  字符串 API 保留给嵌入方/测试）。
- `bin/main.ml` +23/-3：`do_build_c` 改走
  `emit_c_files_opt`，文件集写 -o 所在
  目录，多片时 stderr 一行提示文件数；
  usage 两处同步多 TU/回退说明。其余
  CLI 不动。
- `lib/compile.ml` 0 行。
- `test/test_sci.ml` +151/-0：pin 5 名。

输出形状：

- 分区 <=1 片（用户函数 <=256 且不超
  1MiB 的常态）：只写 -o 一份，内容 =
  段127 默认单 TU 逐字节同（constpool
  已应用）。hello 默认 build-c rc0，cc
  运行 rc0 输出 `hello, saasm`，与
  SINGLE_TU 回退逐字节同（md5
  c522e7de）。
- 分区 >=2 片：-o 本身写 runtime TU
  （helper/core/weak/main wrapper 集中，
  段126/127 口径），另写
  `<stem>_tu_NNNN.c` 分片、
  `<stem>_tu_hNNNN.h` 每片最小头、
  `<stem>_tu_manifest.json`（segment128/
  relay103300、片表、外部/static 数、
  compile_files 清单）。编译口径
  `cc -std=c99 -O1 <out> <stem>_tu_*.c -lm`
  或逐片 -c 并行后链接。chain300 合成
  默认 2 片（256+45，runtime 3011 字节），
  cc 链接运行 rc0 与单 TU 同。
- 多片源为 pre-constpool 文本（段126
  登记延续：constpool 池化文本不进分区
  源），语义等价对账非字节等价。
- 回退/覆盖 env：`SA_EMIT_C_SINGLE_TU=1`
  强制单文件旧形状逐字节同段127；
  `SA_EMIT_C_TU_FUNCS=<k>` 覆盖 cap
  （默认 256，探针强制多片用，登记可调
  不宣称最优）；既有 TU126/TU127 shadow
  env 语义不变（pin shadow127_compat 锚）。

## 等价证据（探针 .tmp/blocklist128/tu_probe.py）

1. 十三形（十一形+synth+trio）×
   TU_FUNCS=1 强制多片/默认 cap = 26 例：
   默认多 TU（manifest compile_files 逐片
   cc 编译链接运行）vs SINGLE_TU 单 TU，
   rc/stdout/stderr 全同 26/26，强符号
   重名 0、弱重名 0、链接全解。cap1
   max shards 5；默认 cap 十三形全单片
   逐字节同 13/13。
2. 语料子集：478 sweep match 确定性子集
   80 例 TU_FUNCS=1 同口径 80/80 全同、
   强弱重名 0、链接全解（首跑 79/80，
   29755ec96b 单 TU 运行 5s 超时负载抖动、
   同字节单片，单跑 rc0/1.09s，重跑
   80/80 定版）。子集多为单用户函数
   （max shards 5），口径如实写。
3. 缩放默认路径抽 4000 档（合成可达链，
   默认 cap256，两轮 cc 墙钟，nproc=4）：
   16 片，外部/static 17/3984，runtime
   3011，最小头合计 189228，emit 默认
   2.48s / 单 TU 2.06s（分区多算成本
   登记），cc 单 TU 2.18/2.18s、多 TU
   串行 2.20/2.23s、并行-j4 1.70/1.68s，
   run rc 同 229。**默认路径多 TU 并行
   胜单 TU，串行约平**，与段127 三档
   （2000/4000/8000 并行 0.84/1.57/3.38
   对单 TU 0.99/2.19/4.90）同口径引用，
   不重跑三档。合成口径，不冒充真实语料。

## 默认 md5 变化范围

- 十一形四模式 44 份默认输出与段127
  final 逐份同（全单片，默认总量
  427630），final-report 逐字节同。
- 语料 363 例四模式 1452 份：默认输出
  与段127 逐份同，四模式默认多片 0 例
  （语料保留用户函数全 <=256）；单 TU
  API md5/dual/shadow 字段逐例差 0：
  fam_aligned 94361/94606（99.7%）、
  fam_uncovered 245、named 59023、
  unnamed 35338、declared 54854、
  families 5677、fine_anchored 94606、
  fine_derived 0、ref_closure_extra_entry
  1031、ref_fallback 0、span_covered=
  span_exact=94361、constpool 候选
  10456/入池 53、ambig 403 chunk/10694
  字节、name_mismatch 1 例（const_fill
  __attribute__ 伪影，段79 登记延续）；
  语料总量逃生 32390255 / shrink_only
  17620004 / pool_only 32385693 / 默认
  17616826 不变。
- 变化只在 >256 函数真多片程序：形状
  由单文件变 runtime+分片+最小头+
  manifest（chain300/4000 合成实测）；
  语料与十一形无此类，md5 变化 0 份。

## 测试与门禁口径

- pin blocklist128 5 名：small_single_
  byte_eq、forced_multi_files、single_tu_
  escape、cap256_default（255+main 单片、
  256+main 两片首片 256）、shadow127_
  compat。A4 含 5 名全 ok。
- suite：**分段定版** 2644/0/0，非 full
  一次定版，如实披露。口径同段127
  （A=main 首段 33 调用计数门控四段、
  B=31、尾=3，67 调用恰覆盖一次，
  stdin </dev/null，门控补丁未入仓，
  test_sci.ml 还原 pin 版 md5 d373d168）：
  A 450+450+450+855=2205/0（段127
  A2200 + pin 净增 5；日志 631/631/631/
  1036 行 md5 9d453a81/1ffaca1d/
  234c347d/16d4339d，A1/A2/A3 与段127
  逐字节同）；B 426/0（428 行 md5
  c6cf2b7d 与段127同）；尾 13/0（15 行
  md5 e8e34230 与段127同）。TMPDIR 全程
  落 .tmp/blocklist128/tmpdir。A 链首跑
  外层 540s timeout 中断于 A3 中途，
  test_sci.ml 暂留门控版，已 git checkout
  还原并核 md5，A3/A4 单独重跑定版。
- 478 全扫（默认路径驱动，manifest
  compile_files 全编译，corpus 475+
  examples 3，interp 对 build-c+cc，单例
  5s，3 并发）：首扫 match343/mismatch0/
  emit_reject115/match_stub5/stub_surface3/
  timeout12，silent 0，默认多片 0 例；
  29755ec96b（interp rc0 1.62s/C rc0）、
  cf492840ed（interp rc0 0.014s/C rc0）
  单跑 stdout 同，有效口径 match345/
  timeout10，与段127 有效口径逐例分类
  差 0。
- 登记表：entries/candidates/tombstones
  23/0/18 不变，change_log 166->167
  （末条 blocklist128-tu-default，103300，
  type 改，entry_id -），layers A24/B12/C5
  不变，registry_sha256
  0a699ca47d164eba5ede81b2970302eb93a
  1076166602b500f6176850f4438aa。validate
  violations []、generate 后 check-view
  diffs []、gate --expect 23,0,18
  --untested 0 ok；harness S6/T6/U6 全
  PASS（证据行 73/96/138，锚同步
  change_log167/末条 103300，segment2/3
  证据文件已还原未入仓）。
- 证据：known-fork-registry-blocklist128-
  evidence-20261228.jsonl 12 行（十一形
  双跑 + 语料汇总含 tu128 探针/缩放/
  试拼 diffstat 与 sweep 定版）md5
  0614059af6be0f83b0d569b2157b7778。
  原始探针/语料双跑/suite 日志在
  .tmp/blocklist128/（scratch 保留未清）。

## 试拼增量清单（相对段101头 3624355）

`git diff --stat 3624355..HEAD --
lib/emit_c.ml bin/ lib/compile.ml`：

```
 bin/main.ml   |    26 +-
 lib/emit_c.ml | 12220 ++++++++++++++----
 2 files changed, 9387 insertions(+), 2859 deletions(-)
```

逐文件分类（供 BEAR 选择性移植
emit_c.ml + build-c 接线）：

| 文件 | numstat | 类别 |
|---|---|---|
| lib/emit_c.ml | +9364/-2856 | 内部实现为主（段102-123 family/extern 锚定、124-127 TU shadow、128 切换）；顶层名新增 56、删除 0，其中接口面仅 `emit_c_files_opt`（本段），`emit_c_prepare`/`emit_c_prepared` 与 shadow126/127 partition/write 等为内部实现（无 .mli 故技术上暴露）；`emit_c`/`emit_c_opt` 签名不变 |
| bin/main.ml | +23/-3 | 接口面（build-c 接线），全为本段段128；段102-127 bin 零触 |
| lib/compile.ml | 0 | 未触 |
| lib/interp.ml | +75/-0 | 内部（段125 thr trio interp 名，emit_c 移植不依赖则可不带） |
| test/test_sci.ml | +8948/-183 | pin 测试（段102-128） |
| known-fork-registry.json/.md、harness、evidence jsonl、RESULT/DESIGN | — | 登记/文档，不进移植 |

移植要点：emit_c.ml 整文件替换 +
bin/main.ml do_build_c 一处接线即可得
默认多 TU；只换 emit_c.ml 不换 bin 时
build-c 仍走单 TU 字符串 API（行为同
段101 形状，shrink/constpool/TU shadow
env 随 emit_c 生效）。未实际合并、未动
BEAR 分支、未合 ruili-c 主线。

## 残差挂账/下一批建议

- 刀五（删文本解析）仍未做。障碍量不变：
  fam_uncovered 245（extern core-link root
  唯一残差）。47 类型差待 BEAR。
- emit_c 字符串 API 仍单 TU：嵌入方切
  多 TU 须改走 emit_c_files_opt，登记；
  build-c 已默认多 TU。
- 多片源 pre-constpool、SA_INLINE 去除
  后 shadow 性能差、shrink 关时死函数
  分片引用，登记延续（段126/127）。
- 分区在默认路径每 build-c 多算一次
  （4000 档 emit 2.48 对单 TU 2.06s）；
  小规模成本未单独测，登记。
- ambig 回收上界不作体积宣称；constpool
  净省 0.018% 量级不宣称收益；生成 C
  字节与二进制体积口径分开。
- 逃生 env SA_EMIT_C_BLOCKLIST=0 与
  SA_EMIT_C_SINGLE_TU=1 保留，刀五时随
  文本判定一并议删。
- held 项与 SAB 维持登记，未动。suite
  full 未跑（分段定版如上披露）。
