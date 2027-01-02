# rt→sa3 响亮拒绝登记

规则：不支持的形状一律命名拒绝 + 行号 + exit 2，绝不静默吞掉、
绝不近似降级。每吃掉一族，在此划掉并注明批次与探针。

## 语义债（sa3 不吃，转写器吃或拒）

| 族 | 状态 | 拒绝名 |
|---|---|---|
| 借用/引用 &T、&mut、&self、ref 模式 | 拒（批2 fam5 收紧） | BorrowUnsupported / RefUnsupported / SelfUnsupported |
| 解引用 *p、*mut/*const | 拒（批2 fam5） | DerefUnsupported |
| Drop / 所有权移动语义 | 未建模（标量/struct 栈形拷贝） | —（struct 拷贝已拒，见下） |
| 异常 panic/Result/? | 拒 | MacroUnsupported / TryUnsupported |
| cap 计费 | 未建模 | — |
| defcache | 未建模 | — |
| 泛型单态化 | 标量 fn 已吃（批3）；bound/const/泛型类型拒 | GenericBoundUnsupported / ConstGenericUnsupported / StructGenericUnsupported / EnumGenericUnsupported |

## 批2 已吃（原 v1 拒，现支持）

- 短路 && ||（fam1，真短路 lowering；const 内仍拒
  ConstShortCircuitUnsupported）
- struct 声明/字面量/字段读/字段写（fam2；参数/返回/拷贝/
  嵌套/方法仍拒，见下）
- enum 无 payload（fam3；payload/跨 enum 同名变体仍拒）
- match 语句/表达式（fam4；guard/范围/payload/解构仍拒）
- loop/break 值、for a..b / a..=b（fam7；迭代器/数组仍拒）
- cast as（整数/bool，fam8；浮点/指针/引用 cast 仍拒）、
  复合赋值全形、if 表达式


## 批3 已吃（原拒，现支持）

- 表面：pub/pub(crate)、type 别名（标量/enum/struct）、
  use 本文件已定义名、#[allow/inline/cold/must_use/deprecated]、
  顶层 const（derive/cfg/未知 use 仍拒）
- char/byte 字面量码点、0x/0b/0o/后缀整数（生命周期仍拒）
- tuple 扁平 let/拷贝/解构/t.N 读+写（参数/返回/嵌套仍拒）
- 定长 array 扁平 let/拷贝/解构/索引读写/.len()/for-in
  （[v; n]、嵌套、参数/返回仍拒；变量越界除零陷阱）
- impl 方法：关联函数、&self 读拷贝、mut self 本地写
  （&mut self、&self 写、trait/泛型 impl 仍拒）
- 泛型标量 fn 单态化 + turbofish（bound/const 泛型仍拒）

## 残余拒绝面

trait、unsafe、mod、async、dyn、static、
闭包 ClosureUnsupported、宏 MacroUnsupported、
路径 PathUnsupported（enum 限定变体除外）、方法调用、
非数组下标 IndexUnsupported、字符串字面量
StringLiteralUnsupported、生命周期 CharOrLifetimeUnsupported、浮点
FloatUnsupported、属性 AttributeUnsupported、const 内调用
ConstCallUnsupported、未声明调用 CallUndeclared/CallArity。

struct 残余：参数 StructParamUnsupported、返回
StructReturnUnsupported、拷贝/别名、嵌套 struct 字段、字段链、
struct 更新语法 `..base` StructUpdateUnsupported、方法。
enum 残余：payload EnumPayloadUnsupported、判别式非整数字面量、
跨 enum 同名变体、嵌套 enum。
match 残余：guard MatchGuardUnsupported、范围模式、payload/
解构模式 MatchPayloadUnsupported、struct scrutinee、非穷尽
MatchNonExhaustiveUnsupported。
for 残余：数组/迭代器/方法链 ForIteratorUnsupported、缺界范围、
解构模式 ForPatternUnsupported、for 变量重赋
ForVarImmutableAssign、循环后引用 ForVarOutOfScope。
cast 残余：f32/f64 CastFloatUnsupported、指针/引用 cast。
泛型残余：bound/const/泛型 struct/enum/impl（上表）；
已知启发式误拒大写变量比较
`a<B>(c)`（按泛型调用形拒，宁误拒不静默误读）。

## 已知展开器/SA 限制（转写器已绕开，报 BEAR）

- **SA `br 1` 字面量分支走假边**（批2 真 SA 实证）：`while 1 {}`、
  `if 1 {}`（含 `if true`）展开后 run 错误；`while 1 == 1 {}` 或
  条件包 `({cond}) != 0` 正常。转写器统一条件归一化绕开。
  expand-only 探针看不见此病，探针必须真 SA check/run。
- struct 同名重绑触发 SA RegisterRedefinition（stack struct
  同名再 let）。转写器 struct 绑定一律 alpha-rename 新鲜名绕开；
  字面量重赋改字段级 stores。
- struct 字面量字段值逐字透传：enum 变体作字段值会以 `C.G`
  原样进 SA。转写器把变体字段值字面量化绕开。
- if/else 两分支都 return 时，展开器不发 end label，后续语句
  触发 SA FallthroughForbidden。转写器改发顺序形
  （if { return } + else 体内联）等价绕开。
- return 只收简单操作数，表达式须先 let 临时量。
- call 实参逐字透传，表达式实参须先 hoist 临时量。
- `let x = <call 临时量>` 的拷贝触发 SA move 双放
  （UseAfterMove），转写器把临时量定义直接改名为 x。
