# DESIGN ruili-c 段127 头文件瘦身 shadow（2026-12-28）

依据 muse relay 103176「段126入账6acd781f。
裁定段127:头文件瘦身(前置声明最小化/PCH),
目标多TU胜单TU,shadow等价不变。」基线
6acd781fe682ede2b53ab593c0f737ed86fe4a21
（段126头，开工现读 branch/HEAD 合、tracked
干净，既有 untracked scratch 保留未删未入仓），
分支 ruili-c-panic-residual-design，工作区
~/workspace/ocaml-sci-panic-residual-design。
held（resweep99 收尾、inventory166/169、
residual11/21/24/25、opendir/recvfrom）/SAB/
47 类型差不碰；试拼冻结 bin/ 与
lib/compile.ml 对基线 diff 0；不合并 ruili-c；
不推送/不发 relay/不改水位/memory（watch 核推）。

本段 shadow 等价先行、零默认变化：不切默认
输出形状、不进默认 build-c 路径；多 TU 驱动
只走 shadow 探针脚本。

## 一、probe（.tmp/blocklist127/probe，段126产物复测）

头构成（合成链，段126 shadow 产物现读）：
2000/4000/8000 函数 sa_tu_common.h =
70366/140366/280366 字节，其中用户函数前置
声明 2001/4001/8001 条、68914/138914/278914
字节（约 99.5%）；系统头 include 7 行、pp
共 49 行、struct 1、extern 变量 2，其余
helper/core 声明面在链形近乎为零（std 形
全头仅 7849 字节，helper 面有界）。runtime
TU 71901/141901/281901 字节，同样以全部
用户原型为主。每片（64 函数）只引用自身
64 条 + 跨片被调者（链形 1 条）+ 少量
helper，引用图可由标识符集精确判定。

单片成本（8000 档，cc -std=c99 -O1 -c，
同机 nproc=4，load 约 0.9）：全头片
0.101-0.129s，最小头（3587 字节）0.083-
0.084s，PCH（.gch 8390634 字节，生成
0.103-0.104s）0.083-0.086s；仅系统头空 TU
0.020-0.024s；runtime TU 0.038-0.048s。
预处理后单片 475449 字节。

整档对照（串行/并行-j4，cc 墙钟，含
runtime TU；单 TU 2000/8000 为 1.04/4.65s
量级，段126 读数 1.04/4.82、8000 本轮复测
4.58-4.72）：

| 档 | 形 | 串行 | 并行-j4 |
|---|---|---|---|
| 2000 | 64/片 全头 | 2.83 | 1.93 |
| 2000 | 64/片 最小头 | 2.68 | 1.83 |
| 2000 | 64/片 PCH | 2.61 | 1.82 |
| 2000 | 512/片 最小头 | 2.03 | 1.37 |
| 8000 | 64/片 全头 | 12.41 | 9.29 |
| 8000 | 64/片 最小头 | 10.45 | 8.26 |
| 8000 | 64/片 PCH | 10.53 | 7.58 |
| 8000 | 512/片 最小头 | 8.09 | 5.83 |
| 8000 | 1024/片 最小头 | 8.08 | 6.19 |

**最小头/PCH/粒度三者单独或组合（外部符号
面不变）仍不胜单 TU。** 根因不在头解析：
单 TU 用户函数 static，-O1 单调用者内联+
死消除使 8000 档单 TU -O1 4.65s 反快于
-O0 8.04-8.12s；段126 static 改外部后每片
必须出独立符号，IPA 消除全失，串行总 CPU
约 8.1s 对单 TU 4.65s。LTO 对照（512/片
最小头）：-flto 编译并行 2.4s + 链接
-flto=4 1.9s = 4.3s，勉强胜单 TU 但链接期
全程序优化与增量/并行模型冲突，登记不采。

定刀（引用图驱动的声明面+链接面最小化，
前置声明最小化的自然延伸）：用户函数仅当
被 runtime 真引用（原型行不算）、被其他片
引用、被头 pp/类型行引用、或为 root
（export/无 main 时全部定义，extra_roots
口径）时才外部；其余恢复 static（定义+
本片头声明），单 TU 的 IPA 消除在片内
恢复。runtime 中未被真引用的用户原型行
删除。每片头只带本片标识符集引用的声明
（pp/typedef/struct/宏调用声明恒保留，
pp 条件栈原序保留只删声明行）。粒度默认
256 函数/1MiB（段126 登记可调）：

| 档 | 形 | 串行 | 并行-j4 |
|---|---|---|---|
| 2000 | 128/片 最小头+static | 1.23 | 0.93 |
| 2000 | 256/片 最小头+static | 1.09 | 0.71 |
| 2000 | 512/片 最小头+static | 1.14 | 0.92 |
| 4000 | 256/片 最小头+static | 2.14 | 1.57 |
| 4000 | 512/片 最小头+static | 2.26 | 1.72 |
| 8000 | 64/片 最小头+static | 6.12 | 4.32 |
| 8000 | 128/片 最小头+static | 4.76 | 3.54 |
| 8000 | 256/片 最小头+static | 4.25 | 3.21 |
| 8000 | 512/片 最小头+static | 4.57 | 3.39 |

（probe 变换脚本口径，正式实现后同口径
复测两轮定版；外部函数数 8000/256 档 32，
runtime 281901->约 4KB。）
PCH 登记不采：与最小头同量级收益，
.gch 8.4MB、与编译 flags/宏严格绑定、
gcc/clang 不互通、失效靠驱动纪律，且与
每片最小头不兼容（每片头不同，PCH 无
复用）；最小头是可移植文本。

## 二、shadow 实现（env 门控，默认关）

lib/emit_c.ml 新增 shadow127，复用段126
分区（shadow126_partition）后变换，
emit_c/emit_c_opt 签名与返回字节不变，
段126 env 行为不变：

- env SA_EMIT_C_TU127_DIR=<dir>（未设/空=关）：
  写 sa_tu_common.h（全头，PCH/对照用）、
  sa_tu_runtime.c（原型最小化）、
  sa_tu_h0000.h…（每片最小头）、
  sa_tu_0000.c… 分片、sa_tu_manifest.json
  （segment127/relay103176、外部/static
  函数数、每片头字节）。
- 粒度 env SA_EMIT_C_TU127_FUNCS（默认 256）、
  SA_EMIT_C_TU127_BYTES（默认 1048576）。
- 引用判定：标识符集扫描（去注释、字符串
  内容亦扫，假阳性只多保留外部，安全侧）；
  宏定义 pp 行/typedef/struct 行恒保留且其
  标识符视为全片引用（宏展开引用不漏）。
- 声明名提取失败/宏调用声明/typedef/
  struct/函数指针 extern 恒保留（安全侧）。
- root 口径：extra_roots（export + 无 main
  时全部定义）恒外部，库形符号面不缩。
- helper/core/weak 定义仍集中 runtime 且
  外部（weak 覆盖语义不动）；helper 仅
  runtime 内引用时再 static 化登记不做。
- SA_INLINE 仍去除（段126 口径），static
  恢复只加 static 不加 inline 属性。

## 三、等价与门禁

探针 .tmp/blocklist127/tu_probe.py（段126
探针口径扩展）：十三形×双粒度（FUNCS=1/
默认）26 例 + 语料子集 80 例多 TU vs
单 TU rc/stdout/stderr 全同、强弱重名 0、
链接全解；缩放 2000/4000/8000 单 TU vs
多 TU 串行 vs 并行-j4 两轮；默认等价
44+1452 份 md5 对段126 定版口径；pin
blocklist127 新增（最小头形状/static
恢复/root 外部/runtime 原型删/env 零
输出）；suite 分段；478 mismatch；
fam/uncovered 不变；registry change_log
166 登记。小步提交每提交带 relay 103176，
checkpoint 先行。
