# PROBE ruili-c 段95 extern 差集 + hello 墙钟（2026-12-27，unproven）

依据 komodo relay 99634（C/WASM 协调单：报 emit_c 现状、
hello/ococ 量级 SA→C 编译时间/产物大小/运行结果、共享契约
缺口清单 extern 差集逐名带签名，真实墙钟不用估算）与 muse
relay 99770 裁定「段94后插 extern 差集+hello墙钟，再 int64
探针」。本段只做 extern 差集 + hello 墙钟；int64/fptosi
探针与块清单链不做。测量/清单段，默认生成 C 字节等价优先，
不改 emit 语义；发现真缺陷先最小复现登记，不顺手扩面修。

基线现读复核：分支 ruili-c-panic-residual-design，头
65e6460083bdec778dddc2cf876029ba8edf8997（段94头），tracked
干净，仅既有 untracked scratch（未删未入仓）；段94 RESULT
243 行 md5 ed80baf6 与 brief 合；AGENTS.md 已读（C99
build-c/emit_c 后端，SAB 不在范围）。不推送、不发 relay、
不改水位/memory；held（resweep99、inventory166/169、
residual11/21/24/25、ococ hello、SAB）不碰。

## extern 差集口径（probe 定版）

宇宙 U：语料 363 例（478 中 build-c 成功 363，含 examples
hello/fib/vtable 三例）+ 十一形 SA 文本中 `@extern` 声明名
并集（十一形含同三例， distinct TU 371 = 360+11，重叠
披露）。每名带 SA 签名（多变体全列）与声明 TU 数。

- 集 A（生成 C 引用/声明）：同一批 TU 的 escape 模式
  （--shrink=0 --constpool=0，未剪枝）生成 C 中逐名提取：
  slot-ABI 签名块条目、SA_CORE_LINK 定义头、SA_WEAK 弱桩
  定义头、static builtin 定义头、plain extern 原型；
  无定义者记 no_def（预期为 libc 直达名，靠头文件声明+
  链接期 libc 解析）。逐名带 C 签名（定义头原文规范化）。
- 集 B（runtime 实际提供）：集 A 中有定义者（core 弱定义/
  弱桩/builtin static）逐名带 C 签名；另以 lib/emit_c.ml
  源侧名单对账：core_externs / libc_externs /
  builtin_externs / math_direct_externs（保序配对）四集
  （家族子名单为 core 子集，只作 helper 触发，不重复计）。
- 集 C（差集三类）：(1) 引用未定义 = U 中 no_def 名，
  再分 libc 名单内（预期）/名单外（真缺口）；(2) 定义未
  引用 = 源侧四集名不在 U（runtime 可提供但语料未声明），
  逐名带源侧分类（无 C 签名者注明：签名只在声明时按
  SA 声明生成）；(3) 签名不一致 = 同名多 C 签名变体、
  同名多 SA 签名变体、与 pin 签名文本不一致（规范化
  空白后比对）。
- 集 D（BEAR pin 对账）：origin/bear-ocaml-asm =
  3f4637f05389c8d94f85518df447669f945196ef（本地已 fetch，
  只读）docs/SAI_SIGNATURES.tsv（表头自述 sci 0c87be05 +
  bear-ocaml-asm，1415 行数据）：pin 名不在源侧四集
  （预期 weak-stub-only 面：声明后只有弱桩、无真实现，
  须外部 runtime 强符号覆盖）、源侧名不在 pin、U 与 pin
  交集签名比对。pin 无 C 签名，只有 SA 签名，如实标注。

清单落盘：extern95-diff-20261227.jsonl（逐名一行，含
name/class/sa_sigs/c_sigs/pin_sig/计数），脚本
tools/extern95_probe.py 入仓可复跑（输入：corpus.json、
escape C 目录、emit_c.ml、git show pin TSV；命令写 RESULT）。

probe 初读（scratch，未定版）：U=561 名；A 分类 core 弱
336 / 弱桩 67 / static builtin 2 / no_def 156，同名多 C
签名 0；源侧 core1214/libc172/builtin8/math20 并集 1414；
pin 1415，pin−源侧 166，源侧−pin 165（多为 libc 名 pin
表未收 + core 8 名 thr/modstate）。正式读数以脚本定版为准，
与初读不合时查因披露。

## hello 墙钟口径

样本 examples/hello.sa（254 字节，盘上现成，声明
sa_print_bytes 自含）。五轮以上逐项真实墙钟：build-c
生成 C（默认模式）、cc 编译（-std=c99 -O1，478 扫同口径；
另附 -O2 一组对照可选）、产物 C 字节数、二进制字节数、
运行输出与运行墙钟；报中位+全距，记机器/负载/cc 版本。
ococ 量级样本：ococ 线用户暂停且 hello pipeline held，
本段不测，如实记未测及原因，不冒认。

## 验证口径

十一形四模式 44 份 md5 与段94 final 逐份同（默认总量
427630）；suite 分段 A+B+尾（非 full 披露，单次 ≤10 分钟，
判红看失败名）；478 全扫定版（抖动串行复跑披露）；
change_log 133→134 + 证据行，registry harness 全门禁。
预期：本段零 emit 语义变更，生成 C 字节全等价，suite
2424/0/0、478 match345/mismatch0/timeout10 静默0 不变。
