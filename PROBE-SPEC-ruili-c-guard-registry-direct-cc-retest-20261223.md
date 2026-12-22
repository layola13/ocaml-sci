# PROBE-SPEC ruili-c guard 注册表直查等价性 + cc 复测探针规格（2026-12-23）

配套 DESIGN-ruili-c-guard-registry-direct-cc-retest-20261223.md
（muse relay 83331 合并设计段，基线
ba43ffe7bdfa81443cfc59f6bb46edc07afc0b9d）。
**只写规格，不运行**：本段未构建、未跑 suite、
未运行任何探针/基准。规格供 muse 裁决后实施/
复测段执行；命令形为规格示意，路径以执行段
worktree 为准，中间产物只落该树 .tmp/ 不提交。

## 0. 通用约定

- 对照双端：候选头（V3 = 懒发射+快路+直查
  D1/D2）对现状头（V2 = 残项22 b275acc 形）；
  语义对照另加 interp 端（sa run 形）。
- 每形先验双端 stdout/stderr/rc 逐字相同，
  再比读数；响亮形 stderr 文案与 rc=1 逐字。
- 构建形：`dune build` 后
  `./_build/default/bin/main.exe build-c prog.sa -o prog.c`；
  cc 形：`cc -std=c99 -O1 prog.c -lm -o prog`
  （语义探针）/ `cc -O2`（微基准，残项19 口径）。
- 单次命令 ≤10 分钟，分片跑；原始读数落
  .tmp/ 并在执行段 RESULT 报中位与轮次原文。

## 1. 直查等价性探针（P-G）

### P-G1 memo 命中/未命中等价（cap 类）

输入形（.sa，每形一程序，buffer 为已登记
alloc 块）：

| 形 | 构造 | 预期（双端一致） |
|---|---|---|
| 命中合法 | 同 buffer 连发 write(fd,buf,8) xN，len≤rem | rc0，输出逐字同 |
| 命中越界 | 同 buffer 先合法 write 填 memo，再 write len=rem+1（可写 fd） | 响亮 `write: length past buffer bound`，rc1 |
| interior 命中 | buf+off（off<rem）write len=rem-off / rem-off+1 | 前者过、后者响亮同上 |
| end 指针 | buf+rem write len=1；相邻块 base==前块 end 形 | 不走 memo 捷径，结果与 V2 逐字同 |
| 未命中外来 | host/栈 buffer（未登记）write 合法 len | 过守卫，kernel 形与 V2 同 |
| 未命中 derived | ptr_add 越界形成指针 write len=1 | 响亮 `write: buffer pointer out of bounds`，rc1 |
| wild/null | write(fd, 小整数伪指针, 1) / write(fd,null,1) / write(fd,null,0) | 响亮 expected 形 / 响亮 / 过，与 V2 同 |
| memo 抖动 | 两 buffer 交替 write 合法形 | rc0；读数入 P-G5 微基准 |

判据：每形 V3/V2/interp 三端 rc+stdout+stderr
逐字一致（interp 响亮文案形按既有登记对照，
cap 响亮为 C 端裁定形时以 V2 为准并登记）。

### P-G2 derived 先行类等价（dest/snprintf 类）

| 形 | 构造 | 预期 |
|---|---|---|
| snprintf memo 命中 | 同 buf 连发 snprintf(buf,64,"v=%ld",i)，rem≥64 | 过，输出同 V2（残项22 pin 形回归） |
| snprintf 界形 | cap 恰 rem / 写长超 rem / null buf / cap0 null | 残项22 pin 预期不变（超界响亮、null 响亮、cap0 返 would-be 长） |
| derived dest | 越界形成指针作 snprintf/sscanf dest | 响亮 expected destination 形，不被 memo 捷径放行 |
| sscanf dest 界 | dest rem 小于转换写长 | 响亮 destination too small 形同 V2 |
| sprintf 外来 buf | 未登记 buf sprintf 合法形 | 过，输出同 |

判据同 P-G1；另核 snprintf_buf 谓词抽取后
生成 C 中 memo 谓词文本与 V2 逐字等价
（静态 diff 登记）。

### P-G3 生成 C 子集不变性（懒发射闭包）

输入：printf-only、access-only、feof-only、
send-only、snprintf-only、write-only 六单名
最小程序（残项22 单名生成法）。
命令形：双端 build-c 后逐字节 diff 生成 C。
预期：前三形逐字节不变（不选 reg_direct）；
后三形差仅限 reg_direct chunk 插入 +
目标 chunk 调用点文本差，逐 hunk 登记；
need_registry 判定不变（access/feof/printf
形仍无 registry 块，grep sa_reg_tab 缺席；
send/snprintf/write 形在场）。
判据：diff 范围外零差；85 名逐名 emit+cc
语法核 85/85（残项22 核法复用）。

### P-G4 stream 墓碑形（D3 裁决输入）

| 形 | 构造 | 读数 |
|---|---|---|
| 墓碑空 feof | 活流 feof x5,000,000 | 与残项22 约 1.36x 形对照 |
| 墓碑非空 feof | 先 fopen+fclose 他流，再活流 feof x5,000,000 | 增量 ns/调用（新读数） |
| 多墓碑 feof | 先开/关 64、1024 流（墓碑留存），活流 feof x5,000,000 | 增量随墓碑数曲线 |
| 已关流响亮 | fclose 后 feof 已关流 | 响亮 `feof: bad stream` rc1 双端同 |
| 地址复用 | fclose 后 fopen 得同地址（尽力构造，不保证）再 feof | 过（墓碑已清）或登记未构造出 |

判据：响亮形逐字同；读数只登记供 GQ1/D3
裁决，本探针不预设通过线（多墓碑增量
>20ns/调用时建议 D3 实施，阈值待 muse 定）。

### P-G5 运行时微基准（直查主判据）

形集：残项19 六形原样（feof 5M、snprintf/
sscanf/write/access 各 1M、fopen+fclose
200k 对，cc -O2、9 轮交替中位、双端输出
逐字校验先行）+ 新增四形：P-G4 墓碑非空
feof、双 buffer 交替 snprintf 1M、cap write
已登记 buffer 1M（/dev/null fd）、cap write
外来 buffer 1M。
读数口径：每形报 V2/V3 中位秒、比值、
增量 ns/调用（对守卫关锚若 V0 可得）。
判据（DESIGN 3.4 预注册）：目标形（cap
write 命中、双 buffer snprintf）增量下降
≥30%；非目标形退化 ≤5%（噪声内形登记
不判）；响亮形不入微基准。

### P-G6 并发冒烟（等价性守卫）

输入：多线程形（pthread extern 面可用时）：
线程 A 连发 write 已登记 buffer、线程 B
alloc/free 其他块 bump 代际；及 fclose 他流
与 feof 活流并发形。预期：无崩溃、无误响亮
（合法形 rc0），输出计数守恒。不可构造时
登记缺席原因，不冒认。判据：3 跑全过；
此形只守 D1 代际协议与既有竞态面不扩大，
不证无竞态。

## 2. cc 墙钟复测探针（P-C）

### P-C1 变体与语料准备

- 变体 V0/V1/V2/V3 定义见 DESIGN 3.1；
  各变体独立 worktree 构建 sa，478 语料
  清单 hash 随报，363 例可编译交集逐例
  生成 C 落盘 .tmp/cc-retest/<variant>/，
  生成失败例登记不入计时集（交集口径）。
- 环境登记：cc --version、旗标、nproc、
  taskset 可用性、每轮 loadavg 与时刻。

### P-C2 逐文件配对计时（主口径）

命令形（逐例逐变体，序 AB/BA 交替，
每例 3 次取中位）：

```
cc -std=c99 -O1 -c <variant>/<case>.c -o /dev/null  # 计时
cc -std=c99 -O1 <variant>/<case>.c -lm -o <tmp>/prog # 全形辅测
cc -std=c99 -O1 -fsyntax-only <variant>/<case>.c     # 前端面辅测
```

聚合：363 例总和比、逐例比值几何均值、
配对差中位、95% 置信区间（方法随报）；
分层报受影响 240 / 未受影响 123（阴性
对照）/ C 体积四分位层。热身 1 轮丢弃；
loadavg 作废规则按 CQ2 裁定预注册执行，
作废轮登记不挑轮。

### P-C3 整语料墙钟（辅口径）

4 worker 并行编译 363 例全形，7 轮 ABBA
交替，报中位与全部轮次原文，与残项19
（47.031s/51.812s）、残项22（51.095s/
52.597s）读数同表对照并注明口径差
（轮数/交替序）。

### P-C4 体积双指标

逐例生成 C 字节、产物文件字节（未 strip）、
size text+data+bss 合计；报 363 总量、
受影响 240 子集、未受影响 123 子集三口径
与残项19/22 原文同表。C 差为 0 子集的
cc 配对比单独报作噪声标尺。

### P-C5 判定（预注册，DESIGN 3.4）

- V1->V2：配对总和比 ≤0.97 且 95% 区间
  上界 <1.00 且阴性对照比 ∈[0.98,1.02]
  => 改善成立；区间跨 1 或效应 <3% 或
  阴性对照不合格 => 未证；比 ≥1.03 且
  区间下界 >1.00 => 退化。
- V2->V3：区间上界 ≤1.02 => 非退化过；
  否则登记退化量级待 muse 裁。
- 全部原始轮次/逐例读数落 .tmp 并在
  RESULT 报聚合口径，不只报中位。

## 3. 声明

本规格未运行：无构建、无 suite、无探针/
基准读数；执行须待 muse 对 GQ/CQ 裁决后
另段派单。lib/test 零改动。
