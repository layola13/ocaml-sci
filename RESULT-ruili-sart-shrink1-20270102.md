# RESULT ruili-sart 移植段1：shrink shard 可达闭包（2027-01-02）

用户令：ocaml 暂停先推送、用 rattle+.rti 重构、按 BEAR 基座继续、
建自己分支。分支 ruili-sart，基线 4081b73，DESIGN 164cc38。

## 做了什么

- 盘点：build-c 的 --shrink/SA_EMIT_C_SHRINK 已解析但 no-op；
  ec_emit_module 无条件全发 29 个 extern shard helpers，
  hello C 493,908B 中 shard 占约 490,005B（99.2%）。
- 实现（sa_ec_d/p02.rt + app/glue/p06.rt 接线）：
  shrink 默认开（对齐 OCaml），逃逸 --shrink=0/--no-shrink/
  SA_EMIT_C_SHRINK=0。非 helper 文本先拼，种子 = rest 中
  sa_/SA_ token 减 head(prelude) token；shard 文本出现任一
  已需 token 即保留（保守引用判定），闭包迭代至不动点，
  跨 shard 依赖由此覆盖。shrink 关全发原序。
- 两次实测修正：通用 C 词入种子全保留 -> 只取 sa_/SA_；
  prelude token 入种子级联全保留 -> 种子/合并均排除 head token。
- constpool 仍 no-op（登记后续段），registry 臂级判定未做：
  本段是 shard 级，引用判定假阳性多发不多删。

## 读数（rattle+.rti 冷编 17/17 rc0 约 3.4s，bin 11,023,264B）

| 例 | shrink 开 | shrink 关 | cc+运行 |
|---|---|---|---|
| hello | 3,903B | 493,908B | hello, saasm rc0 |
| fib | 5,680B | 495,685B | ok rc0 |
| vtable | 6,042B | 496,047B | ok rc0 |
| wsprobe（自备，sa_std_ws_client_supported） | 493,851B | 495,408B | ok rc0 |

- hello shrink 开 -99.21%，且小于 OCaml 版 35,049B
  （口径不同：sart prelude+builtin 更小，不宣称语义等价全覆盖）。
- 逃逸 byte-identical：hello --shrink=0 与 SA_EMIT_C_SHRINK=0
  均 md5 c6df9c7c…，与基线 hello.sart.c 一致。
- wsprobe 闭包保留 28/29 shard：ws helper 引用面广 +
  引用判定保守，extern 重模块收益小——下一段做定义级判定
  或 registry 臂对账（段148-234 素材）再收。
- cc 仅 unused-label 警告（改前同有），无错误。
- 478/541 语料仓内未随附，未跑，不冒认。

## 边界/后续

- 宏/拼接生成符号名不在 shard 文本中时闭包可能漏保，
  本段以 examples+wsprobe cc/运行兜底；语料到位后须过门。
- 未推远端，等主会话推回读。未碰 OCaml 树/held/SAB。
