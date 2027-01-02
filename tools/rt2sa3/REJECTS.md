# rt→sa3 响亮拒绝登记

规则：不支持的形状一律命名拒绝 + 行号 + exit 2，绝不静默吞掉、
绝不近似降级。每吃掉一族，在此划掉并注明批次与探针。

## 语义债（sa3 不吃，转写器吃或拒）

| 族 | v1 状态 | 拒绝名 |
|---|---|---|
| 借用/引用 &T、&mut | 拒 | BorrowUnsupported |
| 解引用 *p | 拒 | DerefUnsupported |
| Drop / 所有权移动语义 | 未建模（标量拷贝形） | —（struct 落地时定） |
| 异常 panic/Result/? | 拒 | MacroUnsupported / TryUnsupported |
| cap 计费 | 未建模 | — |
| defcache | 未建模 | — |
| 泛型单态化 | 拒 | GenericUnsupported |

## 语法面（v1 拒）

struct/enum/impl/trait/match/for/loop/unsafe/pub/use/mod/async/
dyn/static/type 别名（StructUnsupported 等同名族）、闭包
ClosureUnsupported、宏 MacroUnsupported、路径 PathUnsupported、
方法/字段 MethodOrFieldUnsupported、下标 IndexUnsupported、
数组 ArrayUnsupported、元组 TupleUnsupported、字符串/字符字面量
StringLiteralUnsupported/CharOrLifetimeUnsupported、浮点
FloatUnsupported、短路 && || ShortCircuitUnsupported（sa3 表达式
无短路形，须 if 形 lowering 后再吃）、cast CastUnsupported、
属性 AttributeUnsupported、while/if 条件内调用
WhileCondCallUnsupported/IfCondCallUnsupported、const 内调用
ConstCallUnsupported、未声明调用 CallUndeclared/CallArity。

## 已知展开器限制（转写器已绕开，报 BEAR）

- if/else 两分支都 return 时，展开器不发 end label，后续语句
  触发 SA FallthroughForbidden。转写器改发顺序形
  （if { return } + else 体内联）等价绕开。
- return 只收简单操作数，表达式须先 let 临时量。
- call 实参逐字透传，表达式实参须先 hoist 临时量。
- `let x = <call 临时量>` 的拷贝触发 SA move 双放
  （UseAfterMove），转写器把临时量定义直接改名为 x。
