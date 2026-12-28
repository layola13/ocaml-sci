# DESIGN ruili-c 段132 env131 契约（2026-12-28）

依据 muse relay 103895：「21:00整点检查放行：
段131入账612890a。下一段132不等逐项裁：接口
待裁清单里不涉held/SAB/47类型差的第一项先做
shadow/env门控默认零变化，真实现带测试，推后
报号；若清单全涉held则自选下一小节并先回小节
名。」段131 RESULT 接口待裁清单第一项 =
env131 名 SA_EMIT_C_STREAM131（RESULT-ruili-c-
stream131-runtime-unique-20261228.md 第143-153
行）。基线段131头 612890a。

## probe：当前解析语义（现读+实测）

- 唯一读点 bin/main.ml do_build_c（段131头
  第259-261行）：`stream131 = getenv_opt
  "SA_EMIT_C_STREAM131" = Some "1"`，再
  `|| getenv_opt "SA_EMIT_C_STREAM130" =
  Some "1"`。lib/emit_c.ml 不读这两个 env
  （只有注释提及），入口 emit_c_stream130_dir /
  emit_c_stream131_dir 无条件执行，门控全在 bin。
  两处读法不存在不一致，因为 lib 根本不读；
  但解析语义散在 bin 一处、无名、无测试。
- 激活集：恰好字符串 "1"（不 trim、不大小写、
  无别名）。实测（段131头二进制，examples/
  hello.sa 普通文件输入）：131=1 时 rc1
  「error: build-c stream131: ... is not a chunk
  directory」；131 未设/0/true/yes/01/空串/
  " 1"/2 全部 rc0 走默认单文件路径，产物 md5
  c522e7de... 与未设逐字节同。即非法/拼写近似
  值静默当关——用户以为开了流式 shadow，
  实际跑默认路径且无任何提示。
- 与 STREAM130 关系：同形状独立门；组合实测
  131=1+130=1 走 stream131（131 优先）；
  131=0+130=1 走 stream130；131=1+130=0 走
  stream131；131=garbage+130=1 静默降级走
  stream130；131=1+130=garbage 走 stream131
  且 garbage 被静默忽略。优先级是代码顺序
  副产物，无登记、无测试。
- 既有 env 风格先例：SA_EMIT_C_SINGLE_TU
  恰 "1" 开（lib）；SA_EMIT_C_SHRINK/
  CONSTPOOL 恰 "0" 关、其余全开（lib）；
  SA_MAX_SOURCE_BYTES 非法静默回默认（util）；
  bin --format 未知值响亮 exit 2。env 面整体
  是「恰值匹配+静默兜底」，无统一契约。

## 契约（本段真实现）

单一真相源移入 lib/emit_c.ml（bin 只接线）：

- 类型 `stream_env_mode = Stream_off |
  Stream130 | Stream131`。
- 纯解析 `stream_env_mode_of ~stream130
  ~stream131`（入参 string option，可单测，
  不碰真实 env）；`stream_env_mode ()` 读
  两个 env 后委托纯解析。bin/main.ml
  do_build_c 只调 `stream_env_mode ()` 分派，
  不再自己读 env。lib/compile.ml diff0。
- 合法值集（两变量同）：未设 = 关；"0" = 关
  （显式关，与 SHRINK/CONSTPOOL 的 "0" 逃生
  口径同形）；"1" = 开。其余一切值——空串、
  "true"/"yes"/"on"、"01"/"2"/"-1"、带空白
  " 1"/"1 "——响亮拒绝：raise Emit_error，
  消息含变量名、原值（截断64字）与合法集
  「unset, 0 or 1」；bin 捕获后
  `error: build-c: ...` exit 2（同 --format
  未知值的 usage 错误口径；build 失败仍 exit 1
  不变）。
- 组合：两变量先各自校验，任一非法即拒绝
  （即使另一变量已开——131=1+130=garbage
  不再静默忽略 garbage）；都合法时 131 优先
  于 130（保留现行实测优先级，登记为契约）；
  131=0+130=1 走 130；131=1+130=0 走 131；
  都关/未设走默认。
- 默认零变化：未设、"0"、"1" 三种现行合法
  用法行为逐字节不变（未设/"0" 默认路径，
  "1" shadow 路径）。行为变化只发生在现行
  静默兜底的非法值上：由静默当关/忽略改为
  响亮 exit 2。这是契约收紧，不是默认切换；
  流式仍 shadow、默认不切。

选响亮拒绝而非登记兜底的理由：shadow 门控
的用途是验证流式路径，静默当关会让验证者
以为在测 shadow、实际测默认，读数全错且
无信号（probe 实测 true/01/空串全静默）；
响亮拒绝与 bin 既有 --format 未知值 exit 2、
emit_c Emit_error「fail loudly, never
silently」口径一致。登记兜底（warn 后当关）
仍会产出默认产物冒充 shadow 产物，不取。

## 测试计划

test_sci.ml pin 新增 3 名（段131 pin 之后）：
stream132 env131_default_off（未设/"0" 关）、
env131_activates_and_precedence（131=1 开、
双开 131 优先、131=0+130=1 走130、
131=1+130=0 走131）、env131_illegal_loud
（空串/true/yes/01/" 1"/"1 "/2 逐个 raise
且消息含变量名；130 非法在 131=1 时仍 raise）。
另 bin 级实测：非法值 exit 2、未设 hello
md5 同段131、131=1 合成 chunk 目录仍走
stream131。suite 分段全绿（基线 2657/0/0，
新增 3 名后报新数）；478 四模式 md5+dual
逐例同段131 final、mismatch0。

## 冻结面 / 不碰

bin/main.ml 只改 env 解析接线；lib/emit_c.ml
只加解析入口+注释更新（emit 逻辑零改）；
lib/compile.ml diff0。held（resweep99、
residual11/21/24/25、inventory166/169）、
SAB、47 pin 类型差不碰；不合并 ruili-c；
不切流式默认；接口待裁清单其余项（lib 入口
名/common 头名/carrier 规则/hook 命名/
dispatcher 形状/manifest131 字段/link_order
文件/inits-segments 匹配规则/单 chunk 回退）
原样登记，不擅自定版。
