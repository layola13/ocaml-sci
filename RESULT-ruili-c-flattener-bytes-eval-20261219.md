# RESULT ruili-c flattener Text_lit swallow / bytes_into 四参布局评估段 2026-12-19

## 基线与范围

- 基线：`ruili-c` 头 `a5289c471a6970fc7e197417e007d1cacc5866fa`
  （已推送远程，全量 761/0），本机 `~/workspace/ocaml-sci`，
  工作树干净，OCaml 5.3.0/dune 3.25.0，TMPDIR 指 workspace，
  未连 25027，未碰 SAB/仓 AGENTS.md（C deferred 与派工冲突按
  派工走）/emit_asm/解释器（asm 仅只读 build-asm+as/ld 实测）。
- 只读评估，无代码改动。探针/读数
  `~/workspace/ocaml-sci-tmp/flattener-bytes-eval/`
  （probe_flattener.py、probe_bytes.py、results-*.txt、suite.log），
  flattener 17 形 + bytes_into 7 形双端/三端实测。
- 登记来源：GNU 段（2026-12-17）assign 未识别 RHS 形吞成
  Text_lit；core-bool-bytes 段（2026-12-17）解释器
  `sa_fmt_bytes_into` 四参布局与 emit_asm/emit_c 五参分叉。
  两项均登记待 muse 裁，本段逐项实测 + 定价。

## 一、flattener Text_lit swallow（实测）

根源：`lib/flattener.ml` `parse_value_atom` 兜底——非引号、
非 ident、非整数、非浮点的 atom 一律 `Text_lit tok`
（注释本意：dotted/qualified 名作 text operand）。plain assign
兜底、op operand、store value、return、alloc size 等所有
`value_of_text` 位置共用此路，**多词形也整串吞**：

| 形 | check | 解释器 | C | 性质 |
|---|---|---|---|---|
| `c = atomic_cmpxchg p+0, 0, 1` | 0 | 打印原文 rc0 | 同左 rc0 | 注册形：拼写错的指令静默变字符串指针 |
| `x = addd a, b`（op 拼写错） | 0 | `addd a, b` rc0 | 同左 | 同上 |
| `x = calll @sa_print_bytes(&NL, 1)` | 0 | 原文 rc0 | 同左 | 同上 |
| `x = 1 + 2`（中缀） | 0 | `1 + 2` rc0 | 同左 | 高级语言习惯形静默吞 |
| `y = add a, hello world` | 0 | rc0（y=40+text 指针） | rc0 | op operand 位置同吞 |
| `store p+0, hello world as i64` | 0 | 存入 text 指针 rc0 | 同左 | store value 同吞 |
| `return hello world` | 0 | rc0 | rc4 | 吞且双端分叉 |
| `x = alloc hello world` | 0 | panic 107 exit 235 | rc0 | 吞且双端分叉 |
| `x = foo.bar` / `foo::bar` / `path/to` | 0 | 原文 rc0 | 同左 | 单 token text 面（注释本意） |
| `x = 1.2.3` | 0 | `1.2.3` rc0 | 同左 | 坏浮点也吞 |
| `x = "hi there"` | 0 | `hi there` rc0 | 同左 | 合法引号 Text_lit（对照） |
| `x = frobnicate` | 1 | UnknownRegister | — | 单 ident 走 Reg，referee 响亮拒（对照） |
| `call @sa_print_bytes(&hello world, 11)` | 1 | CapabilityMismatch | — | borrow call arg 被 referee 拦（对照） |
| `x = a.b.c.d` | 1 | ForbiddenSyntax | — | forbidden scan 拦 a.b.c 链（对照） |

即：**响亮拒绝只覆盖单 ident、borrow 参数、a.b.c 链；
多词垃圾形在所有 value 位置静默编译运行**，且三后端一致
（interp intern / C 字符串字面量 / asm .ascii 标签），
不是后端分叉，是前端静默错答——拼写错一个指令名，
程序照跑，值变成源码原文指针。return/alloc 两形还顺带
双端分叉（垃圾进、行为各异）。

合法 text 面：单 token dotted/qualified（foo.bar、foo::bar、
path/to）+ 引号串。test 树内 `= a.b` 仅 1 处（其余 dotted
命中均为 Python 脚本串）；引号 assign 19 处走引号路，
不受 atom 兜底影响。多词合法 value 形未见：cast 后缀
`0 as i64` 在 parse_value 先剥、borrow `&mut`/`&` 在
classify 先行，均不经 atom 兜底。

定价：
- A 保现状零成本：静默错答面保留，靠人眼。
- B atom 兜底全严：未识别 atom 一律 ForbiddenSyntax trap，
  仅留引号/ident/int/float。~10–20 行 flattener；单 token
  text 面（foo.bar 等）一并废，test/语料翻钉面需实测
  （树内疑似仅 1 处）；宏 %param 注入 dotted 名的外部
  程序会响亮报错（响亮优于静默，但属表面收缩，需裁）。
- C 窄严（多词 trap）：atom 含空白即 ForbiddenSyntax，
  单 token text 面保留。~3–5 行；上表多词八形全变响亮
  拒绝，foo.bar/1.2.3 仍吞（单 token 垃圾面残留）。
  合法多词 value 形按构造不存在（cast/borrow 先行剥离），
  翻钉预期近零，实施段全量核。
- D 警告不拒：CLI 无 warning 通道，需新建，~50+ 行且
  CI 不拦等于没拦，不推荐。

建议：**C 先行**（多词 trap，零表面收缩）；B 作为表面
裁定项请 muse 定单 token text 面去留。flattener 属前端
共享面（bear/asm 线同吃），实施前请 muse 确认归属/同步。

## 二、sa_fmt_bytes_into 四参/五参布局（实测）

根源：`lib/interp.ml` `_into` 家族分组——bool/shortest
值占 1 槽走四参 `(v, out, cap, out_len)`，i64/u64/f64
值+base/prec 占 2 槽走五参 `(v, base, out, cap, out_len)`；
bytes 值占 2 槽 `(ptr, len)` 却被分进四参组，
`out = need 1` 即 len 本身。emit_c（n>=5）、emit_asm
（rdi..r8）、test 语料声明均为五参
`(ptr, len, out, cap, out_len)`。

| 形 | 解释器 | C | asm |
|---|---|---|---|
| 五参 len5 cap64 | **exit 1** Runtime: store to non-pointer | `hello\|5` rc0 | `hello\|5` rc0 |
| 五参 cap2 | exit 1 同上 | `heXXX\|5` rc0 | 同 C |
| 五参 len-1 | exit 1 同上 | `XXXXX\|0` rc0 | `hello\|/`（写满+out_len-1） |
| 五参 cap-1 | exit 1 同上 | `XXXXX\|5` rc0 | `hello\|5`（忽略 cap） |
| 四参 (ptr,len,cap,out_len) | rc0 但 buf 未写 `XXXXX\|5` | exit 1（arity fallback fatal，hybrid 裁定） | segfault -11 |
| bool 四参（对照） | `trueX\|4` rc0 | 同左 | segfault（已知 dummy 五参分叉复现） |
| i64 五参（对照） | `42XXX\|2` rc0 | 同左 | 同左 |

即解释器是唯一异类：**规范五参形解释器跑不了**
（out_len 槽错位到 cap 值上 mem_store 非指针 exit 1），
四参形解释器能跑但静默不写 buf（out=len 整数解不出
指针，copy 跳过，只写 out_len）。C/asm/语料声明三方
一致五参。附带实测 asm 两处既有分叉：bytes_into
len/cap 负数不钳制、bool_into 四参 segfault，均登记
不展开（emit_asm 归属待裁既有项）。

定价：
- A 修解释器分组：bytes 移入五参组，~1–3 行 interp +
  探针。四参解释器形从「静默不写 rc0」变响亮
  missing-argument exit 1——该形 C 已 fatal、asm 已
  segfault，无任何后端能正确跑，兼容面实际为零。
  解释器归属（bear core STD 线）需 muse 指派/确认。
- B emit_c 镜像四参：废规范形、静默不写，不推荐。
- C 解释器双 arity：args 列表在手，按个数分派
  五参规范/四参旧形（旧形保 rc0+out_len）。~5–10 行；
  保一个无后端支持的静默不写形，价值低。
- D 保登记：解释器继续跑不了语料形，差分语料长期
  排除此名。

建议：**A**（解释器一行级分组修正，归属请 muse 裁）；
ruili 侧可随段补差分探针钉五参双端一致。

## 全量与产物

- 全量：761 passed; 0 failed; 0 skipped，无失败名
  （只读评估，基线读数复现）。
- RESULT 本文件；bundle 更新见报告。

## 残差

- 两项均待 muse 裁（flattener C/B、bytes_into A 归属）；
  recv/read cap sentinel 待裁不变（63269）；未知指针洞
  B 暂缓、AGENTS.md deferred、emit_asm 分叉（含本段
  复现 bool_into segfault、bytes_into 负 len/cap 不钳制）
  未变；剩余 stub 209 名全已裁集。
