# rt→sa3 响亮拒绝登记

规则：不支持的形状一律命名拒绝 + 行号 + exit 2，绝不静默吞掉、
绝不近似降级。每吃掉一族，在此划掉并注明批次与探针。

## 语义债（sa3 不吃，转写器吃或拒）

| 族 | 状态 | 拒绝名 |
|---|---|---|
| 借用/引用 &T、&mut、&self、ref 模式 | 安全子集已吃批6（见下）；&str 批5、&[i64] 切片批6 扁平快照拷贝例外；残余形拒 | Borrow*Unsupported（下）/ RefUnsupported / SelfUnsupported |
| 解引用 *p、*mut/*const | *r 引用解引用已吃批6；非引用解引用/裸指针类型拒 | DerefUnsupported |
| Drop / 所有权移动语义 | 未建模（标量/struct 栈形拷贝） | —（struct 拷贝已拒，见下） |
| 异常 panic/? | `?` 传播已吃批5；panic!/todo!/unimplemented! 陷阱、assert 家族批7 已吃（消息不打印，见批7） | MacroUnsupported（format! 等未知宏）/ TryUnsupported / TryTypeMismatch |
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
  顶层 const（derive 批7 部分已吃见下；cfg/未知 use 仍拒）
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
- 嵌套容器本批不吃（批7 fam-nested 已吃三形，见下；
  Vec<struct> 仍 VecElemTypeUnsupported）。

## 批7 fam-nested 已吃（原拒，现支持）

- Vec<Vec<scalar>> 外 cap8×内 cap8=73 槽（非 16×17=273，
  嵌套 cap 故意更小并登记）、Vec<Option<scalar>> cap16=
  33 槽、Option<Vec<scalar>> 18 槽：ctor/macro/Some/None、
  let/拷贝/赋值/参数/返回扁平（仅 plain free fn）、push/
  pop/clear/len/is_empty/capacity、下标读写、v[i][j] 读写、
  v[i].push/pop/clear 回写、for 快照、unwrap/unwrap_or、
  vecvec pop→Option<Vec<..>>、match v[i]。下标读/for/拷贝
  均为扁平快照拷贝（改拷贝不回写，语句写形才回写）。
  超 cap/OOB/unwrap-None 改动前除零陷阱；宏超 cap
  NestedCapExceeded。探针 b7n-* 46 例，旧
  b5-vec-nested-vec/b6-opt-vec/b6-vec-opt/b6-vec-vec/
  b6-some-vec/b6-vec-vec-macro 翻转 run。
- 残余拒：Vec<Vec<Vec<..>>>/Vec<Result<..>>/Vec<struct>/
  Vec<String> VecElemTypeUnsupported、Result<Vec<..>>/
  Option<Option<..>> EnumPayloadTypeUnsupported、match/
  if-let 嵌套容器 NestedMatchUnsupported、
  Vec<Option<..>>.pop() 值 NestedPopUnsupported（语句丢弃
  可）、? 于 Option<Vec<..>> TryUnsupported、字段
  VecFieldUnsupported、const NestedConstUnsupported、捕获
  ClosureCaptureUnsupported、闭包参数 NestedParamUnsupported/
  返回 NestedReturnUnsupported、trait 签名
  NestedTraitUnsupported、impl/generic/main 返回
  NestedReturnUnsupported、借用 &v BorrowPlaceUnsupported、
  迭代器链 IteratorUnsupported、标量上下文
  NestedValueUnsupported、类型不符 NestedTypeMismatch、
  turbofish 嵌套 ctor NestedCtorUnsupported、contains/clone/
  get/sort 等未列方法 MethodUnsupported。

## 批7 fam-demos 已吃（demos 第一墙续，2027-01-03）

基线 demos OK 11 / Dyn 7 / Method 6 / EnumUnknown(std::) 6 /
Attribute 5 / TraitGeneric·Float·Path 各 5。吃 Method +
Attribute-derive 两墙，OK 11→17（01/31/37/38/44/84 真 SA
42）；dyn、std:: fs/env/thread 无诚实 lowering 不吃。

- Option/Result `.map(闭包)`（Some/Ok 才跑闭包，None/Err
  透传；闭包一标量参一标量返，否则 MethodUnsupported）、
  Option `.copied()/.cloned()`、String `.starts_with(pat)`
  （字节串/str 混用 StringTypeMismatch；ends_with 未吃仍
  MethodUnsupported）、Vec `.try_reserve(_exact)(n)` →
  Result（cap16 内 Ok(0)，超 cap/负数 Err(1)，不可变
  ImmutableAssign，切片 SliceMethodUnsupported）、标量
  `.clone()/.into()` 恒等、`.try_into()` → Ok(值)（一字
  口径无宽度截断）。残余 Method 墙：`Vec.get_mut`
  （50 元素/103 范围切片写回）MethodUnsupported；
  and_then/map_err/unwrap_or_else/Vec.clone/get/sort 等
  未吃仍 MethodUnsupported。
- `#[derive(Clone/Copy/PartialEq/Eq/PartialOrd/Ord)]` 仅
  struct：clone 字段拷贝（无 derive 时 clone 仍
  MethodUnsupported，用户 impl 优先）、比较字典序（无
  对应 derive 时 DeriveCmpUnsupported；PartialEq 单独
  不给 <）。残余 Attribute 墙：derive 其他 trait
  （Debug/Serialize/Default/Hash…）、derive 在 fn/enum/
  字段/语句上、#[cfg]/#[macro_use]/#[unconfined] 一律
  AttributeUnsupported（32/55/93 仍此墙）。条件内 struct
  字面量仅比较/字段/方法操作数形放行，裸字面量整条件
  StructLiteralInCondUnsupported。

## 批7 fam-floatmacro 已吃（原拒，现支持，2027-01-03）

- 浮点（SA 真指令 fadd/fsub/fmul/fdiv/fneg/fcmp_*/sitofp/
  fptosi 经 sa3 `@sa:` 块；sa3 本身 FloatOutOfScope 不变）：
  f64 字面量/标注/四则/比较/复合赋值/cast、f32 字面量
  （编译期舍入）/标注/参数/返回/比较/f32->f64 cast。
  demos OK 11→18，bob 小文件 Float 6 + BadChar($) 3 两墙消。
- 宏：macro_rules! 单/多臂、$x:expr/ident/literal/ty/tt、
  $(...)*/+/? 重复（含嵌套/分隔/trailing $(,)?）、item 生成、
  #[macro_use] mod 解包；assert!/debug_assert!/assert_eq!/
  assert_ne!（假陷阱）、panic!/todo!/unimplemented!（陷阱
  exit 228）、matches!、never 返回 -> !、块表达式。
  探针 b7f-* 71 例 + cast-float 翻转，合并 630/630 真 SA。

批7 残余拒绝名（响亮命名，不静默近似）：

- Float32ArithUnsupported f32 四则（SA 浮点 f64 宽度不舍入，
  须显式 cast f64）；CastFloat32Unsupported f64/int->f32
  运行时舍入；FloatWidthUnsupported f16/f128；
  FloatLiteralUnsupported .5/畸形指数；FloatLiteralOutOfRange
  字面量溢出（SA 无 inf 字面量）；FloatRemUnsupported %（SA
  无 frem，真验 frem 为假通）；FloatOpUnsupported !/位运算；
  FloatTypeMismatch 浮点与整数混算/标注/参数/返回不符；
  FloatCondUnsupported 浮点作条件；FloatFieldUnsupported
  struct 浮点字段（sa3 字段类型 i64 类，demo 75）；
  FloatConstUnsupported const 浮点；BorrowFloatUnsupported
  &f64/&mut f64 参数；FloatClosureUnsupported 闭包浮点
  参数/返回、FloatCaptureUnsupported 浮点捕获；
  FloatValueUnsupported if/match/loop 浮点值、容器浮点元素；
  FloatMatchUnsupported 浮点 scrutinee；
  FloatMainReturnUnsupported main 返回浮点。Vec<f64>/
  Option<f64>/tuple/array 浮点元素沿用 VecElemTypeUnsupported/
  EnumPayloadTypeUnsupported/FloatValueUnsupported。
  语义登记：float->int cast 走 SA fptosi，不饱和（Rust 饱和，
  超界结果与 Rust 不同）；int->f64 走 sitofp，u64 大于
  i64::MAX 的值与全转写器一字模型一致不区分。
- MacroNoArmMatch 无臂匹配；MacroFragmentUnsupported
  $x:pat/stmt/block/path/vis/meta/lifetime 等未吃片段；
  MacroPatternUnsupported/MacroDefinitionUnsupported/
  MacroBodyUnsupported（语句体在表达式位、块表达式无尾值）；
  MacroRepeatUnsupported 重复变量裸用/非重复量词；
  MacroVariableUnknown $y 未绑定；MacroDollarUnsupported
  宏外 $；MacroRedefinitionUnsupported 同名重定义；
  MacroUseModUnsupported #[macro_use] mod 含非宏 item；
  MacroMatchesUnsupported matches! 畸形；
  MacroRecursionUnsupported 展开深度 >64；
  MacroMatchUnsupported 匹配预算超限。未知宏（含 format!/
  println!）仍 MacroUnsupported。
  语义登记：宏体自由名在调用点解析（Rust 卫生下宏体不能
  看见调用方局部变量，此处可捕获，偏差明说）；宏定义
  全文件收集后展开，使用可先于定义（宽松）；panic/assert
  消息与格式参数不求值不打印（assert 成功路径与 Rust
  一致不求值，失败时只陷阱无消息）；debug_assert 按
  assert 检查（保守，不静默放过假条件）。

## 批8 fam-dyn 已吃（demos dyn 墙，2027-01-03）

- `&dyn Fn(..)->T`/`&mut dyn Fn`/`impl Fn(..)` 参数+捕获闭包
  实参（20/35/57）：按具体闭包特化，同 fn 多闭包、多 spec
  参数、转发、零参、方法闭包参数均吃；未标注闭包参数按
  &dyn Fn 形推（57）。
- `let q:&dyn Fn=&闭包`、`let r` 捕获 q 再传参（71）：闭包
  捕获闭包与 Vec/slice 捕获（17 槽扁平快照，源后续修改不
  见）已吃；闭包别名绑定 `let g=f;` 已吃。
- `&dyn Trait`/`impl Trait` 参数（90/100/91）：按具体 struct
  特化，字段快照作尾随参数，trait 方法（含默认方法）静态
  分发，inherent 同名不抢；`&Sq{..}`/`&var`/`&mut var` 强制、
  impl 值形、dyn/impl 转发、let `&dyn Trait` 绑定已吃。
  方法参数 dyn/impl（100）、assoc 形同吃。
- `Box<dyn Fn(..)>` let 绑定与参数（56）：Box::new(闭包)
  快照捕获，调用/传参已吃。
- `Vec<dyn Fn(..)->scalar>`/`Vec<Box<dyn Fn(..)>>`（63）：
  局部绑定定长 cap 8，元素 tag+≤4 捕获槽，push/vec! 初始化/
  `v[i](args)` tag 分发/len/is_empty/capacity/clear/pop 丢弃
  已吃；超 cap/OOB 先 trap 不静默。

批8 残余拒绝（响亮，探针 b8dyn-* 覆盖）：
- 裸 `dyn Fn/Trait` 参数/let/返回 DynUnsupported（unsized）；
  `dyn + bound` DynBoundUnsupported；未知 trait TraitUnknown；
  generic trait TraitGenericUnsupported（批9 已吃单标量
  参数形，见批9 节；残余形仍拒）。
- `&mut dyn Trait` DynMutUnsupported（字段写不回快照）；
  `Box<dyn Trait>` DynBoxUnsupported；`Vec<dyn Trait>`
  DynUnsupported。
- 返回逃逸：`&dyn Trait`/`Box<dyn Fn>` DynReturnUnsupported
  （demo 62）、`impl Trait` 返回 ImplTraitReturnUnsupported
  （demo 101）、`impl Fn` 返回 ClosureReturnUnsupported。
- dyn 绑定：字段 DynFieldUnsupported、非 trait 方法
  DynMethodUnsupported、裸值逃逸 DynValueUnsupported、闭包
  捕获 ClosureCaptureUnsupported、trait 不符
  DynTraitMismatch、缺 `&`/impl 传借用 DynCoerceUnsupported、
  未实现 TraitNotImplemented、非 struct 实参 DynArgUnsupported。
- trait 方法 dyn/impl 参数（签名校验 DynUnsupported/
  ImplTraitUnsupported）、泛型 fn dyn 参数
  DynParamUnsupported、闭包 dyn 参数/返回
  DynParamUnsupported/DynReturnUnsupported。
- Vec<dyn Fn>：参数 DynVecParamUnsupported、返回
  DynVecReturnUnsupported、拷贝 DynVecCopyUnsupported、元素
  裸取 DynVecIndexUnsupported、iter 等方法
  DynVecMethodUnsupported、for 迭代 ForIteratorUnsupported
  （demo 64）、捕获槽>4 DynVecCaptureUnsupported、聚合返回
  元素 DynVecReturnUnsupported、非标量闭包参数
  DynVecClosureUnsupported、call 后 push 新闭包
  DynVecPushAfterCallUnsupported、vec![c;n]
  DynVecMacroUnsupported、初始化超 cap DynVecCapExceeded、
  不可变 push ImmutableAssign、闭包捕获 Vec<dyn Fn>
  ClosureCaptureUnsupported。
## 批8 fam-fs（2027-01-03，fs/io 面）

查证（oc_main.exe 本地 OCaml sa，check/run）：SA run
解释器**无真文件 IO**——`@extern open/read/write/close/
fopen/fread/fwrite/fclose/access/unlink/stat`、`@sys_open`
check 过、run 全 `unknown extern ... (not implemented by
the ocaml-sci interpreter)`；`fd_open/fd_read/fd_close`
是恒值桩（恒 3/3/0，缺失/垃圾路径、任意 fd、任意内容
不变）；`sa_print_bytes` 只有 stdout。sa3 `@sa:` 原样块
救不了（解释器不实现 libc extern）。拿桩或内存 map
冒充 std::fs = 虚拟文件系统静默偏差，禁用。

已吃：`std::io::Result<T>`/`io::Result<T>`（T 标量/`()`，
IoResult payload 内建，tag+值/kind 两槽，与 Result 类型
独立互赋拒）、`use std::io::{Result,Error,ErrorKind}`
（裸 Result<T> 一参=io、两参=普通）、`std::io::Error`
kind 码字（Error::from/new，msg 求值不存储）、
`ErrorKind::<Kind>` 内部码（值+match 模式）、跟踪绑定
`e.kind()`、Option/Result/io::Result `and_then`、
Result/io::Result `map_err`（io 版产普通 Result、闭包参
跟踪 io::Error）。demos 51/73 整文件真 SA 42；探针
b8fs-* 49 例。

残余响亮拒：

- FsUnsupported 一切 `std::fs::*` 表达式/类型/use
  （write/read/read_to_string/File/OpenOptions…，含死
  分支；demos 24/61/65 本体形）。真 IO 可达（SA run
  实现 libc extern 或改走 build-asm 原生链）前不实现，
  绝不虚拟 fs。
- IoUnsupported 其余 `std::io::*`（stdin/stdout/stderr/
  Read/Write trait 形、Error::last_os_error/raw_os_error
  ——无 OS errno，不假装 None）、io 类型路径杂形。
- IoResultPayloadUnsupported io::Result<聚合 T>
  （Vec<u8>/String，fs::read/read_to_string 返回形）。
- IoErrorKindUnknown 未知 ErrorKind 名。
- 普通标量 `.kind()` MethodUnsupported；Option.map_err
  MethodUnsupported；io::Result↔Result 互赋
  PayloadTypeMismatch；`?` 跨族 TryTypeMismatch；
  struct 字段 io::Result StructFieldTypeUnsupported；
  Vec<io::Result> VecElemTypeUnsupported。
- 语义登记：Error 只存 kind 码（msg/Display/Debug 不
  建模，格式化面仍响亮拒）；ErrorKind 码为内部编号，
  只建模相等；Err(标量) 的 err 槽按 kind 码字读（一字
  模型宽松口径，同标量宽度擦除）；let 绑定闭包作
  map_err 参数时其参未跟踪 io::Error，体内 e.kind()
  响亮拒（字面量闭包可）。

## 残余拒绝面

unsafe 残余形（块/fn 批9 已吃；impl/trait/extern 与裸指针
解引用仍拒，批9 节）、mod 残余形（inline mod 批12 已吃，见批12 节；文件 mod/fn 内嵌套 mod 仍拒）、async、dyn 残余形（批8 节）、static、
未知宏 MacroUnsupported（format! 等；macro_rules/assert/panic/
matches 批7 已吃）、
路径 PathUnsupported（enum 限定变体除外）、方法调用、
非数组下标 IndexUnsupported、生命周期 CharOrLifetimeUnsupported、
属性 AttributeUnsupported、const 内调用
ConstCallUnsupported、未声明调用 CallUndeclared/CallArity。

struct 残余：嵌套 struct 字段
（含 payload 字段）、字段链、struct 更新语法 `..base`
StructUpdateUnsupported。（参数/拷贝批4 已吃。）
enum 残余：payload
槽非标量 EnumPayloadTypeUnsupported、判别式非整数字面量/
payload 判别式、跨 enum 同名变体、嵌套 enum。（payload
构造/参数/match 绑定批4 已吃。）
match 残余：guard/范围/@/数组·tuple·struct 解构/ref 绑定
批12 已吃（见批12 节）；payload 嵌套模式、or 模式绑定、
整聚合绑定、& 模式、Vec/slice scrutinee 模式、非穷尽
MatchNonExhaustiveUnsupported 仍响亮拒。
闭包残余：返回 ClosureReturnUnsupported、捕获赋值
ClosureCaptureMutateUnsupported、闭包参数的闭包/
泛型/trait 方法。作值拷贝/多闭包参数/Vec·slice 聚合捕获
批8 已吃。捕获为定义时快照拷贝（非借用语义）。
Option/Result 残余：非标量槽、闭包内 ? 不继承外层（闭包自身返回同种才可）。
for 残余：map/filter 等方法链 ForIteratorUnsupported（&v/v.iter()/
子切片批6 已吃）、缺界范围、
解构模式 ForPatternUnsupported、for 变量重赋
ForVarImmutableAssign、循环后引用 ForVarOutOfScope。
cast 残余：f64->f32/int->f32 CastFloat32Unsupported（SA 无运行时舍入）、f16/f128 FloatWidthUnsupported、指针/引用 cast。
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

## 批7 合并已知限制（2027-01-03）

- `!int_var` 读逻辑非：一字标量模型不跟踪 bool 类型，
  整数字面量操作数（`!1`/`!(5)`/`!-1`）已修为位非
  （demos 85_operators 静默错根修，探针 b7m-*）；变量
  操作数保持逻辑非，整数变量取位非请写 `!1 & x` 形或
  `0 - x - 1`。bool 变量 `!sc` 正确。

## 批8 fam-std 已吃与残余（2027-01-03）

已吃（探针 b8std-* 59 例，demos 43/94/95 整文件真 SA run 42）：
std::mem::replace/swap/take（标量 &mut place）、size_of/align_of
标量宽度表、BTreeMap<i64,i64> cap16 与 BTreeMap<String,i64>
cap4 真存、VecDeque<scalar> cap16、Duration 纳秒槽、Path/PathBuf
String 槽真存、Ordering 内建枚举与标量 cmp/min/max/clamp/abs/
signum、std use 导入、ctor 临时量链方法/运算。

口径与偏差（如实登记）：
- 无标注 `BTreeMap::new()` 默认 String 键 kind（单遍推断偏差）；
  i64 键须标注/turbofish，错键 insert 响亮拒。裸 &str 作
  BTreeMap<String,_> insert 键按 owned 拷贝收（demos 形，Rust
  本需 String）。
- Duration::MAX = i64::MAX 纳秒（模型上限，非 Rust 真值）；
  ctor/运算溢出与负结果改动前除零陷阱（exit 228），不 wrap。
- &Path/&Duration 参数与实参是扁平拷贝（非借用别名语义，
  同 &str 口径）；&mut Duration 标注同扁平拷贝，&mut Path 拒。
- Ordering 裸变体 Less/Equal/Greater 可用（宽松登记）；用户
  自有同名变体保留裸名，Ordering::Less 与 std::cmp 路径仍指
  std。match Ordering 三臂无 _ 仍报非穷尽（标量 scrutinee
  不跟踪枚举型），加 _ 臂。
- BTreeMap<String,_> 键 eq：字面量键只比其字节，运行时键走
  字节循环；cap4 满后新键陷阱。整文件 fn 指令数随 btstr
  操作数涨（demo94 main 2124 指令，SA fn-size warn 2000/
  error 5000），多 btstr 操作的大函数可能撞 FnSizeLimitExceeded。

残余响亮拒绝（命名+行号）：
- mem：swap 值位 MemSwapValueUnsupported；缺 &mut
  MemReplaceUnsupported/MemSwapUnsupported/MemTakeUnsupported；
  不可变 place BorrowMutImmutableUnsupported；同 place swap
  BorrowAliasUnsupported；value 读被借 place 同名（Rust 借用错）；
  struct/聚合/float place Mem*Unsupported；drop
  MemDropUnsupported；size_of_val MemSizeOfValUnsupported；
  其余 std::mem::* MemUnsupported；size_of/align_of 聚合布局
  StdSizeOfUnsupported/StdAlignOfUnsupported。
- BTreeMap：键/值类型 BTreeMapKeyTypeUnsupported/
  BTreeMapValueTypeUnsupported；with_capacity/from
  BTreeMapMethodUnsupported；String 键 for ForIteratorUnsupported；
  索引写 BTreeMapIndexWriteUnsupported。HashMap<String,_> 仍
  HashMapKeyTypeUnsupported。
- VecDeque：元素 VecDequeElemTypeUnsupported；push_*/insert
  值位 VecDequeMethodUnsupported；pop/as_slice 等 MethodUnsupported；
  for (k,v) ForPatternUnsupported。
- Duration：checked_* DurationMethodUnsupported；与标量 +/-
  DurationOpUnsupported；比较异类 DurationTypeMismatch；for
  ForIteratorUnsupported；字段 DurationFieldUnsupported；
  Option<Duration> EnumPayloadTypeUnsupported。
- Path：裸 Path 标注 PathTypeUnsupported；PathBuf 标注收 Path
  值 PathTypeMismatch；push 值位/Path 上 push
  PathBufMethodUnsupported/PathMethodUnsupported；fs/组件面
  （exists/file_name/extension/parent/display/components 等）
  MethodUnsupported；Path 运算（除 ==/!=）PathOpUnsupported。
- 通用残余同 HashMap：impl/generic/closure/main 返回、struct
  字段、closure 捕获、const、trait 签名返回、match arm 聚合值
  对 Duration/Path/VecDeque/BTreeMap 一律同名响亮拒
  （*ReturnUnsupported/*FieldUnsupported 等）。

## 批9 fam-traitgeneric 已吃（2027-01-03）

- `trait Get<T>`：恰一个标量类型参数，T 只准裸标量参数/
  返回形；默认方法（含 T 参数）按 impl struct 生成，
  dummy 查体带超 trait 方法桩。
- 单超 trait `trait B<T>: A<T>` / `trait B: A` /
  `trait B: A<i32>`：链式传递，超 trait 方法经具体值、
  dyn/bound 接收者与 `B::a(..)` 限定形分发；impl B 义务
  须有 impl A 且实参匹配。
- `impl Get<i32> for W`：实参只准标量类型（别名解析后），
  方法签名按 T:=实参核对。
- bound 泛型 fn `fn take<T,G:Get<T>>(g:G)->T` 与具体实参形
  `fn take<G:Get<i32>>`：按具体 struct 特化（同批8 impl
  Trait 特化口径，字段快照尾随参数），转发/递归/未调用
  dummy 查体均吃；turbofish `take::<i32,W>` 核对。
- `impl Get<i32>` / `&dyn Get<i32>` 参数，实参与具体 impl
  核对。demos 12/60/66 整文件真 SA check 0 run 42。

批9 残余拒绝（响亮，探针 b9tg-* 覆盖）：
- 多参 trait TraitGenericMultiParamUnsupported；参数
  bound/默认 TraitGenericUnsupported/GenericBoundUnsupported；
  const 参数 ConstGenericUnsupported。
- 非标量实参（struct/String/Vec 等）、缺实参、非泛型
  trait 带实参、T 进容器（Vec<T>/Option<T>/&T）
  TraitGenericArgUnsupported；实参不符
  TraitGenericArgMismatch；同 struct 同 trait 不同实参
  双 impl TraitImplDuplicate（注册表按 (trait,struct)）。
- 切片形 `&[T]`/`&mut [T]`（demos 70/76 Span/SpanMut）
  TraitGenericSliceUnsupported；`impl<T> Span<T> for
  Vec<T>` ImplGenericUnsupported；`impl Get<i64> for
  Vec<i64>` TraitImplUnsupported。
- 超 trait：未知 TraitUnknown、义务缺失
  TraitSupertraitNotImplemented、环
  TraitSupertraitCycleUnsupported、与超 trait 同名方法
  TraitDuplicateMethod、多超 trait `+`
  TraitBoundUnsupported。
- bound：未定义 trait / `+` 多 bound
  GenericBoundUnsupported；where 子句 WhereUnsupported；
  bound 参数字段 DynFieldUnsupported、非 trait 方法
  DynMethodUnsupported、返回逃逸
  ImplTraitReturnUnsupported、`&G` 形 BorrowTypeMismatch；
  泛型 trait 方法 GenericUnsupported；未实现
  TraitNotImplemented。
## 批9 fam-borrowcont 已吃与残余（2027-01-03）

已吃（探针 b9bc-* 59 例，demos 13/79/82 整文件真 SA
run 42）：&Vec/&mut Vec<scalar/String> 参数+标注绑定+
转发+临时共享借用、Vec<String> cap4 值面、Vec get/first/
last Option 拷贝、env::args for/collect/len 真 sys_argv。

口径与偏差（如实登记）：
- &Vec/&Vec<String> 是扁平槽**快照**非别名（同 &P/&[i64]）：
  借用后源改动不见；词法借用活着时源改动（任何借用）/
  源读（&mut 借用）BorrowAliasUnsupported。无标注
  `let r = &v` 仍绑 slice 快照（&[i64] 语义），&Vec 须标注。
- Vec<String> cap4：第 5 元素 push / with_capacity 超 cap /
  env collect argc>4（含程序名）改动前除零陷阱 exit 228，
  不截断。单 arg 超 String cap32 陷阱（argv[0] 程序路径
  超 32 字节同陷阱，跑长路径时注意）。
- Option<&elem>（Vec get/first/last、map get、deque
  front/back/get）扁平为 elem 拷贝，Some(x) 的 *x 恒等；
  写穿 *x 不建模（get_mut MethodUnsupported）。
- &mut Vec 写回靠槽赋值后 store-through：callee 内经槽
  locals 的改动全覆盖；把 &mut Vec 再借给闭包捕获等逃逸
  形仍响亮拒（ClosureCaptureUnsupported 等）。

残余响亮拒绝（命名+行号）：
- 借用冲突 BorrowAliasUnsupported（双 &mut/共享+&mut 同
  调用、借用活着时源改/读）；共享写 BorrowMutateUnsupported；
  不可变源 &mut BorrowMutImmutableUnsupported；&mut 临时量
  BorrowMutTemporaryUnsupported；&Vec 返回
  BorrowReturnUnsupported（&mut 返回冻结）；&mut Vec
  retarget BorrowAssignUnsupported；&Vec 字段
  BorrowFieldUnsupported；嵌套 &&Vec BorrowNestedUnsupported。
- Vec<String>：Option<String> get/first/last/pop 值位
  VecMethodUnsupported；iter 链 IteratorUnsupported；
  struct 字段 VecFieldUnsupported；Option<Vec<String>>
  EnumPayloadTypeUnsupported；Vec<Vec<String>>
  VecElemTypeUnsupported；match scrutinee
  VecValueUnsupported；const VecConstUnsupported（同 Vec）。
- env：裸 args() 值/args_os/var/current_dir/其余 std::env::*
  EnvUnsupported；args() 方法链（除 collect/len/count）
  EnvUnsupported / for 头链 ForIteratorUnsupported。
## 批9 fam-itemuse 已吃与残余（2027-01-03）

已吃（探针 b9iu-* 75 例，全量 946/946 真 SA check/run；
demos 整文件含 @rattle_compat; 头真 SA run 42：
04_ghost_ensures、30_union、53_shader_cap、
28_atomic_mutex、42_rc_arc_cell_refcell、
74_simd_clamp_chain；59_shader_no_cap_reject 预期拒改名
ShaderCapabilityUnsupported；26_simd 子集推进后本体以
SimdFloat32ArithUnsupported 响亮拒，见下）：
- ghost { fn .. } 真擦除+注册名；requires/ensures 子句
  解析并在 prologue 输出降级注释记录（unproved，不证明、
  不运行时查，用户既定 contract 口径）；@rattle_compat;
  吃掉；@sublanguage shader; 标记登记；@capability(..)
  extern fn 仅声明登记不发射；unsafe 块/unsafe fn 透明
  下降+深度登记（内部操作仍走普通检查）；裸块语句。
- union：单 i64 槽存完整位模式，标量 int/bool/char 字段；
  字段写合并低字节保留其余字节（真 union 部分写语义），
  字段读提取+符号/零扩展；字面量恰一字段、其余字节零填；
  let/assign/参数/返回/字面量拷贝形。
- std::simd 局部绑定（elem×2/4/8/16 lane 扁平槽）：
  splat/from_array、比较 simd_lt/gt/le/ge/eq/ne→mask、
  mask.select、to_array()[i]/extract/replace、
  reduce_sum/max/min（整数/f64）、整数 lane 四则/位运算/
  移位逐 lane 宽度截断、f64 lane 四则、f32 splat/比较/
  select/取负（f64 中精确）、let 标注/assign/复合 assign/
  mask 绑定、use 与 std::simd:: 全路径 ctor。
- Atomic*（Bool/I8..U64/Isize/Usize，无 AtomicPtr）单槽：
  new/default/load/store/swap/fetch_add/sub/and/or/xor/
  nand/max/min/compare_exchange(_weak)→Result<old,old>
  （含 match scrutinee 形）/into_inner；Ordering 参数校验
  名字。Mutex 单值+锁标志槽、Cell 单槽、RefCell 值+借用
  状态槽（0 空/>0 共享计数/-1 mut）、Rc/Arc 单槽：
  new/default/clone（atomic/mutex 除外）、Cell
  get/set/replace/take/into_inner/swap、RefCell
  borrow/borrow_mut/into_inner、Mutex lock().unwrap()/
  expect()/into_inner、*rc/*arc 读、guard 临时解引用读/写、
  let guard 绑定/移动/drop(g)、参数/返回扁平形、use 路径
  校验（批9 名错路径 UseUnsupported）。

口径与偏差（如实登记）：
- contract 子句降级不查：ensures { x > 0 } 传 x=-1 也
  run 通过（降级注释记录，绝不静默吞）；ghost fn 真实
  代码调用 GhostCallUnsupported。
- capability extern 无 GPU/cap 运行时（同 fs 诚实原则）：
  声明登记、调用 CapabilityExternUnsupported；shader 内
  无 capability 的 extern ShaderCapabilityUnsupported
  （demo59 预期拒）；普通 extern/extern "C"/extern 块
  ExternUnsupported；非 shader sublanguage
  SublanguageUnsupported；未知 @x AttributeUnsupported。
- union 未初始化字节零填（Rust 读为 UB，此处确定性 0）；
  字段读须 unsafe（UnionUnsafeUnsupported），写不要求
  （Rust 本身安全）；float/聚合/指针字段
  UnionFieldTypeUnsupported（无 bitcast）；impl union
  方法仍 ImplUnsupported。
- SIMD f32 lane 四则/reduce 拒 SimdFloat32ArithUnsupported
  （SA 浮点 f64 宽度不舍入 f32，同标量 f32 批7 规则；
  demo26 v+v 因此响亮拒，use/splat/to_array 子集已通，
  f64xN 四则精确可跑）；参数/返回/struct 字段/closure
  捕获 SimdParamUnsupported/SimdReturnUnsupported/
  SimdFieldUnsupported/ClosureCaptureUnsupported；裸
  f32x8 名无 use 也可用（同 HashMap 裸名宽松口径）；
  Mask<..> 标注 SimdMaskTypeUnsupported（mask 绑定不
  标注）；to_array() 裸值 SimdToArrayUnsupported（仅
  [i] 形）；==/!= SimdCmpUnsupported（用 simd_eq）。
- 顺序 SA run 且全转写器无线程 spawn 建模，atomic/mutex/
  Rc/Arc/Cell/RefCell 顺序语义精确；Ordering 值不建模
  （只校验名字，未知 Ordering::X
  AtomicOrderingUnsupported）；Mutex 二次 lock 运行时
  陷阱 exit 228（Rust 死锁的响亮顺序对应）；RefCell
  借用冲突运行时陷阱（真状态槽）；poison 不可达（panic
  即整 run 陷阱、无 catch_unwind）。
- Rc/Arc 无 refcount：clone=扁平拷贝（标量不可变不可
  区分），strong_count/weak_count/ptr_eq/downgrade/
  make_mut/get_mut 等 RcMethodUnsupported/
  ArcMethodUnsupported 不假装；Rc<Cell<..>>/Rc<String>
  等嵌套元素 RcElemTypeUnsupported（标量元素 only）；
  *rc 写 RcMutateUnsupported。
- guard 释放点：临时 guard 解引用后、let guard 所在块
  fallthrough 末、显式 drop(g)；return/break/continue
  出块不释放（先 drop，登记限制）；lock() 非
  unwrap/expect 消费 MutexLockResultUnsupported；
  try_lock/try_borrow* *MethodUnsupported；guard 标量
  上下文 GuardValueUnsupported；drop 后用
  GuardUseAfterDropUnsupported。

批10 fam-const（2027-01-03，const fn 标量 + const 数组）：
- 已吃：顶层 const fn（无参/标量/enum/bool 参数与返回、
  mut 参数、let/let mut/const 本地、赋值/复合赋值、if/
  else-if/else 语句与表达式、early return、块尾值、本地
  let/const 数组字面量与下标、const 数组下标/len/is_empty、
  const fn 链式调用、cast/位运算/移位/负数除模、char、
  ensures/requires 子句降级同普通 fn）。运行时普通 fn 化，
  const 上下文（const 初始化、数组类型长度、const 数组
  元素）token 级求值折叠；顺序无关（先用后声明）。
- 已吃：const 数组字面量（标注 [scalar/enum/bool; len]、
  无标注字面量、[v; n] repeat、const 数组拷贝含前向引用、
  本地 const 数组），元素为 const 表达式。字面量/变量
  下标读（变量越界除零陷阱 exit 228）、len/is_empty、for、
  let 拷贝、iter().sum()、&A 切片快照、数组返回、闭包内
  下标。顶层槽为 sa3 const（base_i），只读。
- 口径：i64 字 wrap（同全转写器标量宽度擦除，显式 as
  cast 才掩码/符号扩展）；bool 单独跟踪（!true/比较 0/1
  精确，bool/int 混算 const 上下文响亮拒）；执行路径
  求值（未走 if/&&/|| 侧只查禁用构造不求值，死分支
  除零不触发，同运行时 fn）；const 数组 cap 1024
  （ConstArrayTooLargeUnsupported）。
- 响亮拒：递归 const fn（直接/互递归）
  ConstFnRecursionUnsupported、循环/ break/continue
  ConstFnLoopUnsupported、match ConstFnMatchUnsupported、
  浮点参数/返回/字面量/本地 ConstFnFloatUnsupported、
  借用参数/返回/体内 borrow/deref
  ConstFnBorrowUnsupported、聚合/void 参数返回
  ConstFnTypeUnsupported、泛型 ConstFnGenericUnsupported、
  调非 const fn ConstFnCallUnsupported、方法/字段
  ConstFnMethodUnsupported、宏 ConstFnMacroUnsupported、
  路径 ConstFnPathUnsupported、? ConstFnTryUnsupported、
  范围 ConstFnRangeUnsupported、字符串
  ConstFnStringUnsupported、unsafe const fn
  ConstFnUnsafeUnsupported、嵌套 const fn
  ConstFnNestedUnsupported、impl/trait const fn 方法
  ConstFnImplUnsupported（trait 声明仍
  TraitConstFnUnsupported）、!int 操作数
  ConstFnBitNotUnsupported（运行时 !var 读逻辑非的既有
  偏差防 const/runtime 分歧；!bool/!字面量可）、const fn
  作值 ConstFnValueUnsupported、const 数组调用
  ConstArrayCallUnsupported、const 数组 pattern
  ConstArrayPatternUnsupported、嵌套/浮点/引用元素
  ConstArrayNestedUnsupported/ConstArrayFloatUnsupported/
  ConstArrayElemUnsupported、长度不一致
  ConstArrayLengthMismatch、const tuple
  ConstTupleUnsupported、const mut ConstMutUnsupported、
  重定义 ConstRedefinition、const 周期
  ConstEvalCycleUnsupported、const 除零
  ConstEvalDivZero、移位越界 ConstEvalShiftUnsupported。
- 残余：const fn 内 loop/match（Rust 本可 const，此处
  子集外）、聚合参数/返回、&[T] 参数、嵌套/impl const
  fn、const 数组嵌套元素/字符串元素、static（仍
  StaticUnsupported）、数组参数本身仍
  ArrayParamUnsupported（const 数组作实参同拒）。
## 批10 fam-cfg 已吃与残余（2027-01-03）

已吃（探针 b10a-* 55 例，全量 1112/1112 真 SA check/run；
demos 93_attrs_cfg / 55_derive_drop_unconfined 剥
`@rattle_compat;` 与留头整文件均真 SA check 0 run 42）：
- `#[cfg(pred)]` 三值求值（token 级，宏展开前后各一遍）：
  `any()` 恒假剔除整个 item（fn/struct/enum/union/trait/
  impl/mod/const/static/type/use/macro_rules/宏调用 item，
  含 impl/trait 方法与宏生成 item；prescan 不登记，调被剔
  fn 是 CallUndeclared）、`all()` 恒真只去属性留 item
  （字段/参数/语句位同）、`any/all/not` 组合、多 `#[cfg]`
  相与。未知叶（`target_os="linux"`/`feature="x"`/裸
  `test` 等）不猜：结果被已知叶决定时用决定值
  （`any(all(),target_os=..)` 真、`all(any(),target_os=..)`
  假），未决定 `CfgUnsupported` 响亮拒。`cfg!(pred)` 同
  求值降 bool 字面量 0/1。`#[allow]`/`#[must_use]` 批3
  已吃，b10a-demo93 回归。
- `#[unconfined]`/`#[total]` 证明面：擦除并在 sa3 输出
  留记录注释（unproved 口径，同 contract 子句），不静默
  吞；带参形 `#[total(..)]` AttributeUnsupported。
- `#[derive(Drop)]` 仅 struct：擦除并记录注释。口径如实
  登记：本子集 struct 字段全 i64 类标量（聚合/嵌套字段
  struct_decl 响亮拒），扁平模型下运行时 drop 本是 no-op；
  Drop trait、drop() 调用、drop 顺序**未建模**，不假装
  支持 Drop 语义。`derive(Clone,Drop)` 中 Clone 照常登记。

残余响亮拒绝（命名+行号）：
- 未决定 cfg 谓词/畸形谓词/裸 `#[cfg]`：CfgUnsupported
  （属性与 `cfg!` 同名）；`#[cfg_attr(..)]`
  AttributeUnsupported。
- 假 cfg 在非 item 位不剔除、上下文响亮拒：字段/语句
  CfgUnsupported、enum 变体 EnumMalformed、match 臂
  MatchPatternUnsupported、fn 参数 Expected。
- `#[derive(Drop)]` 在 fn/enum/字段 AttributeUnsupported
  （only on a struct）；`impl Drop for P` TraitUnknown；
  `drop(p)` CallUndeclared；其他 derive trait
  （Debug/Serialize/...）仍 AttributeUnsupported。
- cfg item 范围识别限已知 item 形（见 rt2sa3.py 批10 节
  头注释）；签名内 const 泛型 `{..}` 等罕见形可能误判
  item 尾界，后续解析响亮报错不静默错译（登记）。

## 批11 fam-getmut 已吃与残余（2027-01-03）

划掉批7 残余 Method 墙 `Vec.get_mut`（50 元素/103 范围
切片写回）：已吃，探针 b11g-* 60 例 + 翻转
b7d-get-mut-still-loud/b9bc-get-mut 为 run，全量
1304/1304 真 SA check/run；demos 50/103 剥
`@rattle_compat;` 整文件 check 0 run 42。

已吃面与口径：
- scrutinee 形 `match/if let/while let Some(x)=v.get_mut(i)`
  与 `Some(s)=v.get_mut(lo..hi)`（范围 lo..hi/lo..=hi/
  lo../..hi/..，边界求值一次，参数可读接收者如
  v.get_mut(v.len()-1) 两阶段形）。绑定真 &mut 别名直达
  Vec 槽：*x/s[j] 读/写/复合写、s.len()/is_empty()。
- OOB/负索引、坏范围（负/lo>hi/hi>len，含 ..= 越界）=
  None 不陷阱；空范围 lo==hi<=len = Some(empty)，
  s[0] 读写陷阱 exit228（改动前）。写回真落源槽，
  &mut Vec 参数经槽 store-through 落调用方。
- 借用冲突响亮拒：绑定为臂作用域活 &mut 借用，臂内直
  读/直写/push 源、再借、二次 get_mut、Some(_) 臂内用源
  均 BorrowAliasUnsupported；既有 &/&mut 活借用挡
  get_mut 本身；&Vec 参数/共享接收 BorrowMutateUnsupported、
  不可变 Vec ImmutableAssign。借用止于臂尾：None/else
  路径（_ 臂在 Some 臂后即 None 路径）与 if-let 后源
  自由可用——真 match 中 _ 臂用源 Rust 本拒（scrutinee
  临时量活满 match），此处无引用到达该臂、语义无别名，
  宽松偏差明说。词法限制同批6：臂内 shadow 绑定后仍
  挡源访问至臂尾（非 NLL），响亮拒不静默。

残余响亮拒绝（命名+行号）：
- GetMutValueUnsupported：Option<&mut ..> 值逃逸——
  let o=v.get_mut(..)、return/实参/条件位、.is_some()/
  .unwrap() 链、临时量接收 vec![..].get_mut(..)、*s 切片
  值。let-else `let Some(x)=v.get_mut(..) else{..}` 绑定
  逃逸 GetMutEscapeUnsupported（desugar 后 x 裸用即此拒；
  绑定须活过 match 臂、子集不建模，明说不可行而非近似）。
- GetMutEscapeUnsupported：裸 x/s 作值、let y=x、&x/&s、
  &mut *x 重借、g(x) 传 &mut 参数位（裸形）、match 全绑
  o=>。GetMutAssignUnsupported：x=/x+=/s= 绑定重赋。
- SliceGetMutUnsupported：&[i64] 切片接收、get_mut 范围
  绑定 s.get_mut(..) 嵌套。GetMutReceiverUnsupported：
  Vec<String>/array/HashMap 等容器/嵌套容器接收
  （HashMap 值位 m.get_mut(&k) 仍旧 MethodUnsupported）。
  GetMutArgUnsupported：无参/多参/lo..= 缺端（范围变量
  本身 RangeUnsupported，既有）。GetMutMethodUnsupported：
  s.sort()/contains()/iter() 等未列切片方法、x.method
  自解引用方法。ClosureCaptureUnsupported：闭包捕获
  x/s。struct 自有 get_mut 方法不抢（inherent 方法照常）。

## 批11 fam-chunks 已吃与残余（2027-01-03）

已吃（探针 b11c-* 59 例：32 run 含 4 陷阱 + 27 拒绝，
全量 1303/1303 真 SA check/run；demos 102_rchunks_
windows_for / 64_vec_box_dyn_fn 剥 `@rattle_compat;`
整文件 check 0 run 42）：
- `for c in v.chunks(n)/chunks_exact(n)/rchunks(n)/
  rchunks_exact(n)/windows(n)`：源限 Vec<标量>/&[i64]
  切片/数组变量（&Vec、切片参数、嵌套 chunk 绑定同吃），
  头部快照（体内改源不影响迭代、源仍可用——同既有
  `for x in v` 快照残余口径，Rust 借用检查本会拒体内
  改源，此处不假装借用检查）。n 求值一次；`n<=0` 除零
  陷阱 exit 228（n=0 是 Rust panic，空源亦陷阱；负数
  非 usize）。chunks 尾 partial 保留、chunks_exact 余数
  丢、rchunks 自尾向头 partial 最后、rchunks_exact 头
  余数丢、windows n>len 为空、空源零轮。绑定只读切片
  形：下标（越界陷阱）/len/is_empty/contains/get/first/
  last/iter 链/嵌套 for/嵌套 chunks；break/continue 推进。
- `for f in v.iter()/into_iter()/&v/v` over Vec<Box<dyn
  Fn(..)->标量>>/Vec<dyn Fn(..)>：tag+捕获槽快照，
  `f(args)` 同 v[i](args) tag 分发；空源零轮、
  break/continue、arity 0/2、vec![闭包] 初始化同吃。

残余响亮拒绝（命名+行号）：
- chunks_mut/chunks_exact_mut/rchunks_mut/
  rchunks_exact_mut：ChunkMutUnsupported（可变 chunk
  写回未建模，不静默当只读跑）。
- chunk 整值逃逸 let/assign/&c/实参/return/clone/
  to_vec/as_slice：ChunkEscapeUnsupported（体内下标/
  len/is_empty/iter/嵌套 for 不是逃逸，照吃；闭包捕获
  chunk 走既有切片快照捕获）。
- 表达式位 `.chunks(n)` 等（let it=..、.count() 链）：
  ChunkIteratorUnsupported；for 头后 `.rev()` 等链：
  ForIteratorUnsupported；VecDeque/String/Vec<dyn Fn>
  等非切片源：ChunkSourceUnsupported；`for mut c`：
  ChunkForMutUnsupported；chunk 下标写/push/pop：
  SliceMutateUnsupported；浮点 n：FloatValueUnsupported。
- f 非调用使用（let g=f、push(f)、实参、return、
  f.clone()）：DynVecForValueUnsupported；`for mut f`：
  DynVecForMutUnsupported；f 调用点后 push 新闭包：
  DynVecPushAfterCallUnsupported；表达式位 v.iter()
  链：DynVecMethodUnsupported；闭包内 chunk/dynvec 源
  捕获：ClosureCaptureUnsupported；循环后用 c/f：
  ForVarOutOfScope。Vec<dyn Fn> 参数/返回/拷贝仍批8
  残余（DynVecCopyUnsupported 等），未动。
## 批11 fam-foriter 已吃与残余（2027-01-03）

已吃（探针 b11i-* 60 例：34 run + 26 拒绝；demos
47_zip_enumerate_rev / 81_for_tuple_deref 剥
`@rattle_compat;` 整文件转写+expand+真 SA check 0 run 42）：
- for 头 enumerate/zip/rev 适配器：序列源（数组字面量/
  变量/const 数组、Vec 变量/vec![..]/Vec 构造/Vec·数组
  返回调用、slice 变量/&seq/&[..]/&v[lo..hi]/
  v.as_slice()、&Vec 参数）`.iter()`/`.into_iter()` 后
  enumerate/zip/rev；range enumerate/rev；range 与裸序列
  作 zip 操作数；rev().enumerate()、rev 操作数 zip、
  rev().rev()；空序列/空 range；不等长 zip 截短到短边；
  break/continue；`_`/`(_,x)` 丢弃；嵌套。
- 语义口径如实登记：序列源循环前整份快照拷贝，体内改源
  不可见、源事后仍可用（into_iter 不消费源，同既有
  for x in v 口径）；range 界只求值一次，rev/inclusive
  done 标志防溢出；enumerate 下标为当前迭代序 0 起。
  `.iter()` 元素为每轮快照拷贝的共享引用（`*x` 读、
  `let y=*x`、借用转发可）；into_iter/裸 zip 操作数元素
  为值拷贝。

残余响亮拒绝（命名+行号）：
- for 链中 map/filter/cloned/copied/skip/take/chain/
  iter_mut/sum/count/collect 等非 enumerate/zip/rev 方法
  ForIteratorUnsupported（表达式位 iter 链 map/filter+
  sum/count 批6 已吃，不受影响；enumerate/zip/rev 作
  表达式终端仍 IteratorUnsupported）。
- enumerate/zip 后 rev、裸序列直接 enumerate/zip/rev
  （缺 .iter()/.into_iter()）、zip 元数不为 1、
  enumerate/rev 带参、链后尾随 token
  ForIteratorUnsupported。
- HashMap/HashSet/VecDeque/Vec<String>/嵌套容器/String/
  bytes/env::args/chunks_exact_mut 类源的适配器
  ForIteratorUnsupported（demo77 chunks_exact_mut 本体
  仍此拒，不静默）。
- 模式元数不符/嵌套元组产出进二元模式
  ForPatternUnsupported；元素引用裸逃逸
  BorrowEscapeUnsupported、`*x` 写
  BorrowMutateUnsupported、不可变元素绑定赋值
  ForVarImmutableAssign、mut 元素引用重绑
  ForRefRebindUnsupported（解析期 retarget 模型无法每轮
  重置，先 `let y=*x` 拷贝）；zip range 操作数缺界
  ForRangeMissingBoundUnsupported；循环变量出作用域
  ForVarOutOfScope。
## 批12 fam-vecarray 已吃与残余（2027-01-03）

已吃（探针 b12a-* 54 例：31 run 含 4 陷阱 exit228 +
23 拒绝，翻转 b5-vec-elem-type；demo15 整文件真 SA
check 0 run 42）：`Vec<[scalar; n]>` 外 cap8 × n 1..=8
扁平 1+8n 槽。标注/std::vec:: 路径/const 长度、
Vec::new/with_capacity、turbofish
`Vec::<[scalar; n]>::new/with_capacity`、
vec![[..], ..]/vec![[..]; k]/vec![arr, ..] 推断、
let/拷贝/赋值/clone、按值参数、plain free fn 返回、
push 数组字面量/[v; n]/数组变量/v[i] 快照/数组返回
调用、pop/clear 语句、len/is_empty/capacity/
contains(&[..])、v[i] 快照拷贝、v[i][j] 读、v[i]=[..]、
v[i][j] 写/复合写、for a in v/&v/iter/into_iter/
vec![[..]]/调用。语义口径如实登记：元素标量一 i64 字
擦除（同 Vec<scalar>，无显式 as 外不截断）；v[i] 与
for 绑定是快照拷贝（改拷贝不回写，语句形 v[i]=../
v[i][j] op= 才回写）；for 整容器快照、into_iter 不消费
源；第 9 个 push、with_capacity>8、下标越界改动前除零
陷阱 exit228，宏超 cap 编译期 VecArrayCapExceeded。

残余响亮拒绝（命名+行号）：
- n=0 或 n>8：VecArrayLenUnsupported；浮点/String/
  嵌套数组元素 ArrayElemTypeUnsupported；元素长度不符/
  push 标量 VecArrayElemMismatch；宏元素长不可推断
  VecArrayValueUnsupported；类型不符 VecArrayTypeMismatch。
- get/first/last/get_mut（Option<&[scalar; n]>）
  VecArrayMethodUnsupported / GetMutReceiverUnsupported；
  pop 值（Option<[scalar; n]>）VecArrayPopUnsupported
  （语句 pop 丢弃可）；push/clear 值位
  VecArrayMethodUnsupported；sort/insert/remove/swap/
  truncate/extend/as_slice 等 MethodUnsupported；
  iter 链 IteratorUnsupported、chunks ChunkSource-
  Unsupported、enumerate/zip/rev ForIteratorUnsupported。
- &Vec<[..]>/&mut Vec<[..]> 参数与 let r=&v
  BorrowContainerUnsupported/BorrowPlaceUnsupported；
  struct 字段 VecFieldUnsupported；Option<Vec<[..]>>
  EnumPayloadTypeUnsupported；Vec<Vec<[..]>>
  VecElemTypeUnsupported；match NestedMatchUnsupported；
  等值比较 NestedValueUnsupported；const
  NestedConstUnsupported；闭包捕获 ClosureCapture-
  Unsupported、闭包参数 NestedParamUnsupported；
  trait 签名 NestedTraitUnsupported；impl/main 返回
  NestedReturnUnsupported（plain free fn 返回已吃）；
  type 别名 TypeAliasUnsupported；Vec::from/default
  VecMethodUnsupported/NestedValueUnsupported。
- 不可变绑定 push/下标写 ImmutableAssign；常量下标
  ≥cap VecArrayIndexOutOfBounds（变量下标越界陷阱）。

## 批12 fam-span 已吃与残余（2027-01-03）

已吃（探针 b12s-* 63 例，demos 70/76 整文件真 SA run 42）：
trait 返回位 `&[T]`/`&mut [T]`（&self/&mut self + 两标量
lo/hi 参数窄形）；`impl<T> Span<T> for Vec<T>` 与具体形
`impl Span<i64> for Vec<i64>`，体限 match/if-let
self.get(lo..hi)/get_mut + None 臂 panic!/->! 调用，或
.unwrap()/.expect(..)，token 校验永不发射、调用内联。
let s=v.span(..) 快照切片；let g=v.span_mut(..) 真别名
写回（借用至末次使用，NLL 式 token 界）；&mut [i64] 参数
写回（实参 span_mut 调用/绑定、&mut v[lo..hi]、get_mut
范围绑定、转发）；at/at_mut 读写子集。批9 段「切片形
TraitGenericSliceUnsupported」自本批起仅参数位成立。

口径与偏差（如实登记）：
- 共享 span 是 17 槽**快照**（同 &[i64]）：源后续改动
  不见；span_mut 是真别名。元素槽 i64 类、cap16 固定。
- span_mut 借用词法+末次使用界：同名内层 shadow 会过延
  借用（响亮误拒方向）；坏范围 trap div-by-zero（None 臂
  panic 语义），与 panic! 的 exit 口径同为 trap。
- impl 体不执行：体形外任何写法响亮拒，不做语义求值。

残余拒绝（响亮，探针 b12s-* 覆盖）：
- 参数位 `&[T]`/`&mut [T]` TraitGenericSliceUnsupported；
  span default 体 SpanDefaultUnsupported；形状不符
  SpanShapeUnsupported；非 Vec 目标/非 get 体/含非切片
  方法/超 trait SpanImplUnsupported。
- dyn/bound/impl Span 参数 DynArgUnsupported（调用位）；
  &[i64]/&mut [i64] 返回 SliceReturnUnsupported；字段
  BorrowFieldUnsupported；span_mut 表达式逃逸/let 移动
  SpanEscapeUnsupported；slice/chunk/getmut 接收者 span
  SpanReceiverUnsupported；同调用重叠 &mut 实参
  BorrowAliasUnsupported；共享 span 喂 &mut [i64]
  BorrowTypeMismatch。
- &mut [i64] 参数 push/pop/clear SliceMutateUnsupported、
  capacity/as_slice SliceMethodUnsupported、get_mut
  SliceGetMutUnsupported；*v.at(i)= 写
  BorrowMutateUnsupported；闭包捕获 span_mut 绑定
  ClosureCaptureUnsupported；无 impl 的 span 调用
  MethodUnsupported。

## 批12 fam-mod 已吃与残余（2027-01-03）

已吃（探针 b12d-* 59 例：40 run + 19 拒绝；demo
21_mod_inline 本体形 `mod inner{pub fn v()->i32{42}}`
+ `crate::inner::v()` 整文件真 SA check 0 run 42）：
- inline mod（嵌套）内 fn/struct/enum/const/const fn/
  const 数组/impl（inherent/trait，含 super:: 目标）/
  trait（含默认体/超 trait/dyn/bound 路径）/type/union/
  ghost；裸同模块名、相对 sub::item、crate::/self::/
  super::（含多级）路径在表达式/类型/模式/impl·trait
  头/const/泛型实参位改写；Enum::Variant/Type::assoc
  后缀与 turbofish 头。
- use 已知 mod 的 item/variant/module：单/分组/嵌套组/
  as 改名/self 叶/已知 mod·enum glob（显式定义与显式
  use 优先于 glob，两 glob 同名 ModUseGlobAmbiguous）/
  re-export 链与 pub use glob/外部 std 名 re-export；
  外部 use std::... 叶重发简单 use 交既有 parser，
  mod 内 use std 形同吃。
- 名字改写防撞：mod item 与 enum variant 长度前缀
  mangling（前缀与所有源标识符不撞），两 mod 同名
  fn/struct/variant 互不干扰；bare variant 只认声明
  模块或显式 use，同模块两 enum 同 variant 裸用
  ModVariantAmbiguous（限定形照吃）。
- 可见性执法：private=模块子树、pub/pub(crate)=全域、
  pub(super)/pub(in 祖先路径)=祖先子树；cfg 在 mod 内/
  对 mod 照常剥/留，#[allow] mod 与 #![allow] 内属性
  吃，macro_rules 在 mod 内与宏生成 mod 吃（宏作用域
  仍是批7 调用点偏差：mod 内宏定义全局收集，宏体自由
  名按调用点模块解析，如实登记）。

残余响亮拒绝（命名+行号）：
- 文件 mod `mod foo;`/`#[path] mod`：ModFileUnsupported
  （只吃 inline mod { ... }，不读文件系统）。
- private item/mod/use 别名/struct 字段构造（含 tuple
  字段）越界访问：ModPrivateUnsupported；字段读
  p.x 接收者类型在 token 层未知，不执法（如实登记，
  构造位执法）。
- 未知路径段/super 越根：ModPathUnknown；mod 作值/
  类型、路径过深：ModPathUnsupported；mod 内裸用根
  item/variant 名：ModUnqualifiedUnsupported（写
  crate::名或 use）；未知 use（mod 内）：
  ModUseUnsupported，use 环 ModUseCycle。
- 同模块重名定义/variant 撞 item/use 别名撞定义：
  ModDuplicateItem（根上 mod 与 fn/const 同名不同
  命名空间照吃，mod 与 type 同名拒）。
- for/match 臂/closure/if-let/while-let 绑定与嵌套
  item 名遮蔽改写名：ModShadowUnsupported（let/param
  遮蔽作用域跟踪照吃，不拒）。
- #[derive] 等非 allow 属性上 mod：ModAttrUnsupported；
  #![非 allow] 内属性：ModInnerAttrUnsupported；
  #[macro_use] mod 含非宏 item 仍 MacroUseModUnsupported
  （批7）；fn 体内嵌套 mod 仍 ModUnsupported，fn 体内
  use 仍 UseUnsupported。
- mod 内 item 形状走既有 item 面，根上拒的形状同名拒：
  unit struct StructUnitUnsupported、where 子句
  WhereUnsupported、static StaticUnsupported、async
  AsyncUnsupported、泛型 struct StructGenericUnsupported、
  enum payload 为 enum 类型 EnumPayloadTypeUnsupported、
  type 别名限定 variant 路径 EnumUnknown 等，未因 mod
  放宽。

## 批12 fam-matchrange 已吃与残余（2027-01-03）

已吃（探针 b12r-* 60 例：44 run + 16 拒绝；demos
86_or_range_pattern / 87_struct_ref_pattern /
19_match_patterns 整文件真 SA check 0 run 42）：
- match 范围模式 `a..=b`/`a..b`/`..=b`/`..b`/`a..`，端点
  int/char/const/enum 变体；范围与字面量 or 模式、重叠
  范围/字面量按源序首中胜（重复字面量 case 仍
  MatchDuplicateCase 响亮拒，同旧口径）。
- match guard：绑定在作用域内，guard 假落下一臂，guard
  前置语句（调用/短路）仅模式中时执行；guard 臂不算
  catch-all/bool/enum/payload 覆盖（非穷尽仍
  MatchNonExhaustiveUnsupported）。
- @ 绑定 `v@范围/字面量/(or)/Some(x)`；payload 子模式
  `Some(42)`/`Some(v@1..=100)`/`Some(ref v)`/
  `Some(ref mut v)`（payload 变量 scrutinee 写回源槽，
  ctor/call scrutinee 写临时槽，同 Rust 临时量语义）。
- 定长数组/tuple 解构模式 `[x,..,y]`/`(x,y)`、struct/
  tuple-struct 模式 `P{x:ref a,y}`/`Jn(a,b)`，scrutinee
  变量/字面量/聚合返回调用；irrefutable 解构臂后 `_` 臂
  （if-let 脱糖形）可达性按 done 链源序，真不可达不跑
  （旧 switch 降级下 catch-all 后臂仍
  MatchUnreachableArmUnsupported）。
- ref/ref mut 绑定：match 内（标量 `ref r`、payload/数组/
  struct 子模式）与 let 解构（`let P{x:ref a,..}=p;*a`、
  `let [ref mut x,..]=a`、`let Jn(ref a,b)=j`、shorthand
  `P{ref x}`），别名字段/元素 place，批6 词法借用规则
  （整 root 粒度：ref mut 与另一字段 ref/直读源仍
  BorrowAliasUnsupported，不假装 disjoint 字段借用）。
- 复杂臂整 match 降 done-flag if 链：源序首中胜、
  scrutinee 求值一次、模式条件纯槽比较、break/continue/
  return/聚合结果同旧语义；纯臂保持 sa3 switch。

残余响亮拒绝（命名+行号）：
- 空/反转范围 MatchRangeEmptyUnsupported、全 `..` 与
  bool 范围 MatchRangeUnsupported、binding 作范围端点
  MatchRangeUnsupported。
- or 模式内绑定（payload/@/ref/解构）
  MatchOrBindingUnsupported；rest 绑定 `rest@..`
  MatchSliceRestUnsupported（裸 `..` 丢弃可）。
- 整聚合绑定 MatchAggBindingUnsupported、整聚合/payload
  ref 绑定 MatchRefPatternUnsupported、`&` 模式（match
  ergonomics）MatchRefPatternUnsupported、标量 place 上
  嵌套解构 MatchDestructureUnsupported/
  MatchPayloadNestedUnsupported、Vec/slice scrutinee 模式
  VecValueUnsupported/SliceValueUnsupported。
- get_mut scrutinee guard/范围/@/ref 子模式
  GetMutPatternUnsupported（绑 Some(x) 后测 *x）。
- let 解构 refutable 子模式（字面量/范围/@）
  DestructureUnsupported（用 match/let-else）；struct
  解构缺字段无 `..` StructMissingField；同模式重复绑定
  MatchDuplicateBindingUnsupported；plain `let ref r = e`
  仍 RefUnsupported（ref 只在解构/match 子模式内吃）。

## 批12 合并（2027-01-03）

四族（vecarray/span/mod/matchrange）串行合入，残余拒绝面
以上四节为准，合并未新增放宽：跨族组合（b12m-* 5 例）
只走各族已吃面。demos 整文件 OK 62->69/101；下一墙
Fs/Path 各 3（fs 无真 IO，不伪造）、SliceElemType 2
（&[u8]/&mut [u8] 仍只 &[i64]/&mut [i64]）。Drop/cap/
defcache 仍未建模；SA 未动。
