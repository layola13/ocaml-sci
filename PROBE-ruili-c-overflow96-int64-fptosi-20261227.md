# PROBE ruili-c 段96 手写 C int64/fptosi 溢出探针（2026-12-27，unproven）

依据 muse relay 99881「段95入账fde48358，段96继续，47类型差
待BEAR」与序链 99621（metadata 后手写 C int64/fptosi 溢出
探针再 block-list 链）、99770（插段95 extern 差集+hello 墙钟
已完工）。本段只做手写 C int64/fptosi 溢出探针；47 类型差
待 BEAR 不做，块清单链不做。

基线现读复核：分支 ruili-c-panic-residual-design，头
fde48358ec8f84d6f39b28572102ccfc000345de（段95头），tracked
干净，仅既有 untracked scratch（未删未入仓）；AGENTS.md 已读
（C99 build-c/emit_c，SAB 不在范围）；段95 RESULT 203 行、
change_log134、tools/extern95_probe.py 惯例已读。不推送、
不发 relay、不改水位/memory（完工后 watch 核推回读汇报
muse）；held（resweep99、inventory166/169、residual11/21/
24/25、ococ hello、SAB）不碰。

## 已钉语义（不重开）

emit_c 溢出靠 uint64 slot 模 2^64 显式 wrap、不靠 -fwrapv
（全仓 grep fwrapv = 0，现读复核），移位 &63，INT64_MIN/-1
守卫，除零 panic100；BEAR 已确认 SA 语义模 wrap 与解释器
一致。本段攻手写面三类：(1) emit_c 内嵌手写 core runtime C
里 int64_t 局部运算的溢出 UB；(2) double→int64（fptosi）
超范围/NaN cast UB；(3) 负数算术右移/超范围 cast 的
implementation-defined 面。

## 快速定位初读（grep 计数，lib/emit_c.ml 60054 行，未定版）

| 模式 | 出现次数 | 行数 |
|---|---|---|
| int64_t | 5949 | 5260 |
| uint64_t | 3346 | 3096 |
| (int64_t) cast | 495 | 457 |
| (uint64_t) cast | 793 | 740 |
| double | 125 | 118 |
| (double) cast | 41 | 37 |
| >> / << | 326 / 230 | 321 / 211 |
| INT64_MIN / INT64_MAX | 17 / 18 | 17 / 18 |
| & 63 | 37 | 35 |
| isnan / isinf | 0 / 0 | 0 |
| int32_t | 1199 | 1139 |
| (int) cast | 135 | 127 |
| strtod | 18 | — |
| floor/ceil/trunc/round 调用 | 0 | 0 |

关键点初读（行号现读）：

- 生成路径 fptosi 裸 cast：lib/emit_c.ml:55506
  `Op_fptosi -> "((uint64_t)(int64_t)%s)"`，%s = sa_f64(ea)
  纯函数表达式；无范围/NaN 守卫（isnan/isinf 全仓 0）。
  对照语义源：emit_asm.ml:525-530 cvttsd2si（超范围/NaN →
  INT64_MIN indefinite）；interp.ml:1325 Int64.of_float。
  预期修法：内联范围守卫复刻 cvttsd2si（非模 wrap——
  fptosi 不是 wrap 语义，须在 RESULT 说明与钉语义关系），
  只改 fptosi 站点字节面，不加 preamble helper（避免全 TU
  字节 churn）；fa 三次求值为纯 sa_f64(reg) 无副作用。
- 生成路径 ashr/shr 负数右移：emit_c.ml:55444-55449
  `((uint64_t)(%s >> (%s & 63)))`，%s = ((int64_t)ea)；
  负数 >> 为 implementation-defined（gcc/clang 算术右移）。
  预期：登记 impl-defined 或改无符号移位+符号填充，
  字节面只及 ashr/shr-signed TU，探针实证后裁。
- (int64_t)uint64 超范围 cast：sa/sb 定义 emit_c.ml
  op_expr（`((int64_t)%s)`），遍布 signed 比较/div/rem/
  ashr；implementation-defined（gcc/clang 二补 wrap，
  C23 已定义）。预期登记，不全量改（字节 churn 不可控）。
- signed_div/rem 守卫在位：emit_c.ml:55403/55412
  （除零 panic100、INT64_MIN/-1 wrap），本段实跑复验。
- 手写 core C 本体：int64_t 声明式行约 3847 行（声明/参数/
  返回形），+=/-=/*= 行 265，(int64_t) 后带算术运算符行
  约 100；逐点分类须区分 OCaml 模板串/名单/注释与真手写 C
  语句，分母口径在脚本定版时写清并披露排除项。

## 探针口径（定版目标）

脚本 tools/overflow96_probe.py（沿 extern95_probe.py 惯例，
可复跑）：扫描 lib/emit_c.ml，逐点提取候选行并分类——
guarded（已有守卫）/ uint64-slot-safe（无符号 slot 运算）/
bare-int64-overflow（裸 int64 运算可溢出）/
fptosi-unguarded（double→int 无范围检查）/
impl-defined（负数 >>、超范围 cast）/ template-or-decl
（模板/声明/名单/注释，非运算点，作分母披露）。
输出逐点清单 overflow96-points-20261227.jsonl
（路径:行号/分类/原文摘录），计数口径写清分母与排除。

分类判定以行内模式 + 人工复核裸溢出/fptosi 类为准；
模式分类的误报/漏报边界在 RESULT 披露，不冒认全量语义
证明。手写 C 中变量类型跨行追踪不在本段（登记残差）。

## 实证口径

- 对裸溢出/fptosi 类构造最小 C 复现，cc -fsanitize=undefined
  实跑，记录 UBSan 报告原文（触发/未触发如实记）。
- 生成路径 slot wrap 在 -O2 实跑：INT64_MIN/-1、除零
  panic100、移位 &63、fptosi 超范围/NaN（修前 UBSan 触发、
  修后值与 cvttsd2si/解释器对齐）至少各一例。
- 解释器 fptosi 超范围/NaN 实际值实测（OCaml Int64.of_float
  本机行为），与 ASM cvttsd2si 对照后定修法语义。

## 修复范围（克制）

只修探针实证且修法明确、字节影响可控的点（预期 fptosi
内联守卫为首选；ashr 视字节面裁）。修不动或语义待裁的
登记残差，不发明语义。若改生成 C：十一形 44 份 + 语料
1452 份 md5 与段95基线逐份对比，差异逐份解释（预期仅
含 fptosi/ashr 的 TU 变）；不改则逐份同。

## 验证口径

test pin 新增（沿既有 pin 惯例，先单跑 pin 核输出再全
suite）；suite 分段 A+B+尾定版（报口径非 full，抖动/截断
披露复跑，单次 ≤10 分钟，判红看失败名）；478 语料
match/mismatch/timeout/静默读数；known-fork-registry
change_log135 + 证据行，harness 锚同步；RESULT 沿段95格式。

预期（unproven）：fptosi 裸 cast 为真 UB 点且可内联修；
手写 core 裸 int64 溢出点为少数且多为有界量（日期/长度/
计数），逐点登记或守卫；impl-defined 面以登记为主。
正式读数以脚本+实证定版为准，与预期不合时查因披露。
