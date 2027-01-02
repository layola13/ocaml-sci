# rt→sa3 响亮拒绝登记

规则：不支持的形状一律命名拒绝 + 行号 + exit 2，绝不静默吞掉、
绝不近似降级。每吃掉一族，在此划掉并注明批次与探针。

## 语义债（sa3 不吃，转写器吃或拒）

| 族 | 状态 | 拒绝名 |
|---|---|---|
| 借用/引用 &T、&mut、&self、ref 模式 | 安全子集已吃批6（见下）；&str 批5、&[i64] 切片批6 扁平快照拷贝例外；残余形拒 | Borrow*Unsupported（下）/ RefUnsupported / SelfUnsupported |
| 解引用 *p、*mut/*const | *r 引用解引用已吃批6；非引用解引用/裸指针类型拒 | DerefUnsupported |
| Drop / 所有权移动语义 | 未建模（标量/struct 栈形拷贝） | —（struct 拷贝已拒，见下） |
| 异常 panic/? | `?` 传播已吃批5（同种 Option/Result）；panic 宏拒 | MacroUnsupported / TryUnsupported（标量返回 fn）/ TryTypeMismatch |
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

## 批5 已吃（原拒，现支持）

- 返回扁平 struct/payload/Option/Result/tuple/array/String/Vec
  （out-ptr 槽形；main 聚合返回、标量上下文聚合、类型 mismatch
  仍拒；Vec 返回仅 plain free fn，impl/generic/closure/main
  VecReturnUnsupported；闭包聚合返回须标注）
- `?` 同种 Option/Result 传播（混用/标量 fn/自定义 payload 拒）
- 字符串 cap32 扁平（超 cap StringCapExceeded/陷阱；&mut String、
  裸 str、&'a str、容器内 String 槽、const 字符串、match 字符串、
  下标、contains/pop/chars/as_bytes 值形、format! 仍拒）
- Vec<i64> cap16 扁平（非 i64 元素、超 cap、字段/const/捕获、
  clone/get/sort/Vec::from 仍拒；iter 链批6 已吃，见下；for 快照
  拷贝非消费语义，with_capacity>16 陷阱不扩容）
- trait 静态分发+默认方法（dyn/bound/超 trait/关联类型·const/
  泛型 trait·方法/<P as Trait>::m 仍拒；默认体 dummy 检查实例
  为死代码进 SA 输出）


## 批6 已吃（真实语料第一墙，2027-01-03）

语料普查：RattleDemos 101（剥 @rattle_compat; 头）第一墙
OK 7 / Borrow 14 / VecElem 11 / EnumUnknown(std::) 6 /
Attribute·Expected·TraitGeneric·Float·Path 各 5 / Item·
Generic 各 4 / Macro 3 / ImplTrait·Use·Method·TypeAlias
各 2 / 其余 1×19；bob-ref 小 .rt 11（≤350 行）Float 6 /
BadChar($) 3 / CharOrLifetime 1 / Array 1。吃后 demos
OK 11，Method 升至 7（get_mut×2、iter、try_reserve_exact×2
等下一墙），bob 不变。

- Vec<T> 标量元素（i32/u8/u64/bool/…，含 Vec::<u8>::new()
  turbofish、参数/返回/trait 签名形）：元素类型按一字
  口径擦除，无宽度截断（同标量绑定口径）；聚合/String/
  payload 元素仍 VecElemTypeUnsupported。
- if let / while let / let-else（单绑定 Some/Ok/Err/
  E::A(v)、无绑定 None/Some(_)/字面量、else-if 链）：
  desugar 到 match。残余响亮拒：let-chain
  LetChainUnsupported、if/match/loop/block scrutinee
  LetPatternScrutineeUnsupported、多绑定/struct let-else
  LetElsePatternUnsupported、else 不以 return/break/
  continue 起头 LetElseDivergingUnsupported、无 else
  refutable let LetPatternUnsupported、值上下文 if-let
  无 else MatchArmNoValueUnsupported。
## 批6 fam-borrow 已吃（原拒，现支持）

- &T/&P 参数只读、*r/r.field 读、临时 shared 借用、&mut→&
  强制转换；&mut T/&mut P 参数与 &mut self（inherent/trait/
  限定形）真 ptr 写回（含 ? 早返回、转发、嵌套 reload）；
  let 别名/shared 拷贝/&mut move/*r struct 拷贝/ref 重绑定；
  词法借用登记防双重可变别名。探针 b6-* 57 例 + 旧
  borrow-param/borrow-let/borrow-mut-self/b3-impl-refmut/
  b5-trait-refmut-self 翻转 run；&self 写字段拒名
  SelfMutateUnsupported 改 BorrowMutateUnsupported。

批6 残余借用拒绝名（响亮命名，不静默降级）：

- BorrowReturnUnsupported 引用返回（类型/return/尾；&mut
  返回冻结，&str 扁平拷贝例外）
- BorrowEscapeUnsupported 借用当值用（运算/赋值标量/尾裸 ref）
- BorrowContainerUnsupported 引用存容器（tuple/array/struct
  字段/payload/Vec 元素与容器内引用类型）
- BorrowFieldUnsupported struct 引用字段
- BorrowAliasUnsupported 双重别名（活借用再借/读/赋值 root、
  call 内重叠、&mut 参数后读 root、&mut self 内借 self 字段）
- BorrowMutImmutableUnsupported &mut 不可变 place/receiver
- BorrowMutTemporaryUnsupported &mut 临时值/receiver
- BorrowMutateUnsupported shared 解引用写、&self 写字段、
  shared receiver 调 &mut self
- BorrowNestedUnsupported &&T/& &T/&r 引用之引用
- BorrowPlaceUnsupported &t.0/&a[i]/容器 place 借用
- BorrowTypeMismatch 借用标注/实参类型不符
- BorrowValueUnsupported *r struct 值上下文、*r = struct 赋值
- BorrowMovedUnsupported moved-from &mut 使用
- BorrowPatternUnsupported let &r / 参数引用模式
- BorrowConstUnsupported const 引用
- CharOrLifetimeUnsupported 生命周期标注（批3 名沿用）
- BorrowUnsupported &mut String（批5 名沿用）
- ClosureCaptureUnsupported 引用捕获；DerefUnsupported
  非引用解引用/裸指针类型

词法子集限制：借用活到作用域块尾（非 NLL），顺序重借须内层
块结束前一借用；&str 扁平拷贝不登记借用。
## 批6 fam-cont-a 已吃（原拒，现支持）

- HashMap<i64, i64> cap16 扁平 49 槽（len+16 occ/key/val，
  线性扫描、slot 序迭代非哈希序）：new/with_capacity/default、
  insert/get/contains_key/remove（Option 槽）、len/is_empty/
  capacity/clear、索引读缺键陷阱、for (k, v) in m/&m/m.iter()
  快照、let/copy/assign/参数/返回扁平（仅 plain free fn）。
  第 17 个不同键 insert 改动前陷阱、满 cap 更新已有键成功、
  with_capacity>16 陷阱。use std::collections::HashMap 与
  分组 use {HashMap, HashSet} 现支持（旧 b3-use-unknown 探针
  改 BTreeMap 守未知拒）。
- HashSet<i64> 同布局：insert/contains/remove→bool、len/
  is_empty/capacity/clear、for x in s/&s/s.iter() 快照；
  超 cap insert 陷阱。
- 残余拒：非 i64 键 HashMapKeyTypeUnsupported / 值
  HashMapValueTypeUnsupported / 元素
  HashSetElemTypeUnsupported、hasher 参
  HashMapTypeUnsupported、索引写
  HashMapIndexWriteUnsupported、字段 HashMapFieldUnsupported
  /HashSetFieldUnsupported、const HashMapConstUnsupported、
  捕获 ClosureCaptureUnsupported、get_mut/entry/keys/values
  MethodUnsupported/ForIteratorUnsupported、HashMap::from
  HashMapMethodUnsupported、impl/generic/closure/main 返回
  HashMapReturnUnsupported（Set 同理）、借用 &HashMap
  BorrowUnsupported、type 别名 TypeAliasUnsupported。
  get 返回 Option<i64> 拷贝非借用；for 快照非消费语义。
## 批6 fam-cont-b 已吃（原拒，现支持）

- `&[i64]` 切片只读快照（17 槽；参数/let/重绑/实参、&vec/&array/
  &[..]/&vec![..]/as_slice/子切片 &v[lo..hi] 等、len/is_empty/
  contains/下标读/for/iter 链）。残余：切片返回
  SliceReturnUnsupported、&mut [i64] BorrowUnsupported、字段
  SliceFieldUnsupported、const SliceConstUnsupported、闭包参数
  SliceParamUnsupported、非 i64 元素 SliceElemTypeUnsupported、
  裸 [i64] SliceTypeUnsupported、超 cap16 SliceCapExceeded、
  push/pop/clear/下标写 SliceMutateUnsupported、capacity/sort 等
  SliceMethodUnsupported、捕获 ClosureCaptureUnsupported。
  快照语义：借用点拷贝，源后续改动不可见，无回写。
- 迭代器链 iter/into_iter + map/filter* + sum/count（Vec/切片/
  数组及临时量接收者；快照拷贝+捕获链起始拷贝+元素按值，
  into_iter 非消费）。残余：collect/fold/for_each/next/
  enumerate/zip/rev/skip/take 等、裸 iter 值、无终端 map/filter
  IteratorUnsupported；闭包非一参一标量 IteratorClosureUnsupported；
  range 链 RangeUnsupported；for 头 map/filter ForIteratorUnsupported。
- 嵌套容器本批不吃（登记待后续批）：Vec<Vec<i64>>/Vec<Option<i64>>/
  Vec<struct> VecElemTypeUnsupported、Option<Vec<i64>>
  EnumPayloadTypeUnsupported、Some(vec![..])/vec![vec![..]]
  VecValueUnsupported。理由：payload/vec 两 kind 槽形交叉
  （tag+17 槽 / 每元素多槽）需动 agg kind 全链，本批先吃
  切片+迭代链两组可安全落地的。

## 残余拒绝面

unsafe、mod、async、dyn、static、
宏 MacroUnsupported、
路径 PathUnsupported（enum 限定变体除外）、方法调用、
非数组下标 IndexUnsupported、生命周期 CharOrLifetimeUnsupported、浮点
FloatUnsupported、属性 AttributeUnsupported、const 内调用
ConstCallUnsupported、未声明调用 CallUndeclared/CallArity。

struct 残余：嵌套 struct 字段
（含 payload 字段）、字段链、struct 更新语法 `..base`
StructUpdateUnsupported。（参数/拷贝批4 已吃。）
enum 残余：payload
槽非标量 EnumPayloadTypeUnsupported、判别式非整数字面量/
payload 判别式、跨 enum 同名变体、嵌套 enum。（payload
构造/参数/match 绑定批4 已吃。）
match 残余：guard MatchGuardUnsupported、范围模式、payload
字面量/嵌套模式、or 模式 payload 绑定、struct scrutinee、
非穷尽 MatchNonExhaustiveUnsupported。
闭包残余：返回 ClosureReturnUnsupported、作值拷贝
ClosureValueUnsupported、捕获赋值
ClosureCaptureMutateUnsupported、聚合捕获
ClosureCaptureUnsupported、多闭包参数、闭包参数的闭包/
泛型/impl 方法。捕获为定义时快照拷贝（非借用语义）。
Option/Result 残余：非标量槽、闭包内 ? 不继承外层（闭包自身返回同种才可）。
for 残余：map/filter 等方法链 ForIteratorUnsupported（&v/v.iter()/
子切片批6 已吃）、缺界范围、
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
