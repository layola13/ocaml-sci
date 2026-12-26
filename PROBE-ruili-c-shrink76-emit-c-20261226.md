# PROBE ruili-c 段76 emit_c shrink（2026-12-26）

依据 muse relay 97687「ruili段75入账，段76 emit_c
shrink开工」+ 用户主会话 2026-12-26 19:15 令
（moonbit 学习结论落地：emit_c 产物级 shrink
probe，导出根闭包未达 runtime 占比先测，三边
读数生成C字节/suite/冷编，opt-in 默认关；再
常量池去重；OCOC 暂停）。基线
8ddada703d2ec9fd11e871e15a63bcf3e4328f18
（段75头，开工现读复核，tracked 干净，仅既有
untracked scratch 未删未入仓），分支
ruili-c-panic-residual-design。参考笔记
~/workspace/NOTES-ruili-c-backend-20261226.md
与 NOTES-ruili-moonbit-size-mem-20261226.md
（只读）。held 不碰：residual11/21/24/25、
inventory166/169、resweep99、ococ hello、SAB。

## 口径（怎么算未达）

产物级闭包（moonbit shrink_wasmir 形）：生成 C
按顶层块切分（预处理行/函数定义/全局/原型/
typedef/struct/enum/extern），引用 = 块内标识符
（注释/字符串/字符字面量先剥离，避免文本误引）。
根 = main + SA_WEAK/SA_CORE_LINK/非 static 定义
（弱符号覆盖面，链接可见）+ constructor 函数 +
预处理/typedef/struct/enum/extern 块（#define
体标识符作根引用，宏展开保守）+ @export 定义名
（无 @main 时全部定义名，library 形保守）。
可剪 = 未达的 static 函数定义/static 全局/
static 原型。标识符同名误引（局部变量/字段名
撞 helper 名）只多留不多剪，保守方向。

## 读数（probe 原型 .tmp/shrink76/probe.py 不入仓）

| 形 | 生成C字节 | 未达字节 | 未达占比 | 剪后字节 |
|---|---|---|---|---|
| hello（examples/hello.sa） | 58323 | 23099 | 39.61% | 35224 |
| fib（examples/fib.sa） | 59669 | 23099 | 38.71% | 36570 |
| vtable（examples/vtable.sa） | 75070 | 22491 | 29.96% | 52579 |
| pure（纯计算无 extern） | 7062 | 3613 | 51.16% | 3449 |
| std（println/modstate/fmt） | 68127 | 25671 | 37.68% | 42456 |
| empty（仅 main return 0） | 6741 | 3613 | 53.60% | 3128 |
| exportonly（@export+helper 无 main，根含两定义） | 58278 | 23167 | 39.75% | 35111 |

未达大头：hello/fib/std 同为 out 漏斗族
（sa_cx_out_begin/copy/end/slot* + alias_snapshot
等 47-49 名）——need_out 随 builtin_stage/
core_declared 整块发，实际只用 stage 入漏斗；
pure/empty 未达为 glock/panic/f64 转换小件
（无条件发）。exportonly 若不加导出根未达
85.56%（误剪 greet/helper/const），实证根集
必须含 @export/无 main 全定义。

剪后产物 cc -O2 -std=c11 -Wall -Wextra 编译
运行对拍：hello/fib/pure/std/vtable/empty
exit/stdout 与未剪同（hello 警告
maybe-uninitialized 未剪同有，既有非本段）；
exportonly 剪后 cc -c 过（sa_greet/sa_helper
unused 警告为 library 形既有形）。

冷编（同机 cc -O2 -std=c11 -c，7 跑中位）：
hello 168.7ms -> 165.5ms，std 282.8 -> 282.8，
pure 20.7 -> 20.3。噪声内，称中性偏小降；
不冒充收益。产物二进制 hello 21608 ->
21616 字节基本同（cc 本就 DCE static 未用）：
本刀收益是生成 C 字节（-30~54%）与下游
解析/审阅面，非二进制体积。

## 判定

未达占比可观（30-54%）且剪法保守可做：
实施 opt-in shrink（默认关，默认路径字节
等价 pin），只剪未达 static 件，不改语义、
不动守卫面。下一刀建议（本段后）：常量池
去重（用户令序）；再后可议 need_out/registry
细粒度门控（hello 剪后仍 35KB，stage->registry
->shadow 链整块保留是剩余大头）。
