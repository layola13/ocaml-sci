# rt→sa3 转写器（tools/rt2sa3）

用户 2027-01-02 定版「转 rt→sa3 转写器为主攻」。目标面是 BEAR 的 sa3
展开器（tools/sa3，sa3 分支 4de2a0a）：SA2 糖层 + 默认不可变
let / let mut，展开回普通 SA，零新语义，SA 本身不动。

链：`.rt` →（本转写器）→ sa3 文本 →（tools/sa3/sa3_expand.py）→ SA
→ `sa check/run`。

## 支持面

批1（整数标量核心）：fn（标量参数/返回）、let / let mut / const、
赋值与复合赋值、return 与尾表达式、if / else if / else、while、
break / continue、已定义函数调用（含递归）、整数/bool 字面量、
一元 - !、二元 + - * / % << >> & ^ | < <= > >= == !=。

批2 八族（2027-01-02，8 线程分族、串行合入、逐族真 SA 验）：

1. 短路 && ||：真短路 lowering，rhs 的 pre 语句（调用等）只进条件
   块、结果归一化 0/1；if 条件求值一次，while 条件每轮重估；
   const 短路响亮拒。
2. struct：顶层声明（i64 类字段）、字面量（简写、字段序任意、
   缺/未知/重字段拒）、字段读 hoist、字段写/复合字段写、字面量
   重赋改字段级 stores、绑定 alpha-rename（避 SA 同名重绑）；
   immutable 字段写由 sa3 层 ImmutableAssign 抓。struct 参数/
   返回/拷贝/嵌套字段/方法响亮拒。
3. enum（无 payload）：显式值/自动递增/负数、先用后声明、
   `Color::Green` 与裸变体（唯一才放行）、enum 类型标注、变体
   撞名 alpha-rename；payload/未知变体/跨 enum 同名变体响亮拒。
4. match：语句/表达式 match、臂块/臂表达式、_、绑定模式、
   或模式、负数/bool/const/enum 限定模式、穷尽性（catch-all 或
   true+false 或 enum 全变体覆盖）、break/continue 穿 match
   （标志位 lowering）；guard/范围/payload/解构响亮拒。
5. 借用/解引用拒绝收紧：&T/&mut self/let &r/ref 模式/裸 self
   命名拒绝；优先级按 rt 序重排（`a & b == 0` 是 `(a & b) == 0`）。
6. 泛型拒绝收紧：泛型 fn/struct/enum/impl/trait、turbofish、
   const 泛型、Vec<i64> 等标注命名拒绝，堵静默误读
   （`id<i64>(1)` 曾被读成比较链）；单态化未实现，登记在
   REJECTS.md。
7. loop/for：loop 结果槽 + break 值（let/赋值/return/fn 尾/臂尾）、
   for a..b / a..=b（边界只求值一次、continue 先自增、inclusive
   done 标志防 MAX 溢出、for 变量每轮新鲜拷贝、不可重赋、
   循环后出作用域响亮拒）；数组/迭代器/方法链响亮拒。
8. cast/复合赋值/if 表达式：as 恒等/bool 归一/u8/u16/u32 掩码/
   i8/i16/i32 符号扩展（不猜 shr 语义）、f*/指针/引用 cast 具体
   拒名；复合 /= %= &= |= ^= <<= >>= 展开，immutable 仍被抓；
   if 表达式语句级 lowering（臂调用留分支内）。

跨族组合（enum+match 穷尽、struct 字段 match、短路+struct、
for+match break、loop+match break 值、while match 条件等）在合并
探针内。


批3 六族（2027-01-02，逐族小探针真 SA 验）：

1. 表面：pub/pub(crate)（fn/struct/字段/enum/const/type）、
   type 别名（标量/enum/struct 目标与别名链）、use 本文件已定义
   名（未知 use 响亮拒）、#[allow/inline/cold/must_use]、
   顶层 const。derive 批7 部分已吃（见下），cfg 属性仍拒。
2. 字面量：char/byte 字面量作码点（转义/\x/\u{..}）、
   0x/0b/0o 与整数后缀（5i64/1_000u64）。生命周期仍拒。
3. tuple 扁平：let/标注/拷贝/解构/t.0 读与写（不可变拒）；
   参数/返回/嵌套响亮拒。
4. 定长 array 扁平：字面量/拷贝/标注/解构、a[const] 与
   a[变量] 读（if 链 select，越界除零陷阱 panic 不静默默认）、
   a[idx] 写/复合写、a.len()、for x in arr / [..]。
   [v; n] 重复形、嵌套数组拒。
5. impl 方法：关联函数 P::f(..)、&self 读拷贝、mut self/
   self 本地字段拷贝写；&mut self、&self 写字段、trait impl、
   泛型 impl 响亮拒。struct 返回仍拒。
6. 泛型单态化（标量）：fn id<T>(x: T) -> T 一份 i64 字实例
   （标量类型同字表示，实例表示等价）、turbofish 校验后擦除、
   未调用也发实例查本体；bound/const 泛型/泛型 struct/enum 拒。

跨族组合（impl+tuple+array+for+generic）在合并探针内。

批4 四族（2027-01-02，逐族小探针真 SA 验）：

1. enum payload：元组变体 `A(i64, i64)` 与 struct 变体
   `A { x: i64 }`，扁平 tag+payload 槽；构造（限定/裸）、
   let/赋值/拷贝/参数、match payload 绑定（含 struct 变体
   字段绑定与 `..`）、穷尽性按变体全覆盖。payload 槽只收
   标量/enum 一字；payload 返回、字面量/嵌套 payload 模式、
   or 模式绑定响亮拒。
2. struct 参数：字段逐槽传参、被调用方重构 struct（按值，
   字段写不回写调用方）、struct 拷贝 let/赋值、struct 实参
   字面量/变量/表达式。struct 返回批5 已吃（返回扁平，见下）。
3. Option/Result 内建：`Option<T>`/`Result<T,E>` 标量槽、
   Some/None/Ok/Err 构造（含限定形）、match、参数扁平、
   is_some/is_none/is_ok/is_err/unwrap（错 tag 除零陷阱）/
   unwrap_or。返回与 `?` 批5 已吃（见下）。文件自有同名变体/enum 时内建关闭。
4. 闭包：let 绑定闭包（表达式/块体、标注参数与返回、
   struct/payload 参数扁平）、标量捕获定义时快照拷贝进生成
   fn（后改原变量不见、捕获赋值拒、聚合捕获拒、嵌套捕获
   链式传递）、闭包参数 fn 按闭包特化（fn/impl Fn 形，
   字面量或 let 闭包实参，递归特化复用）。闭包返回/作值
   拷贝/多闭包参数响亮拒。

批5 五族（2027-01-02，五线程分族原型、串行合入、逐族真 SA 验）：

1. 返回扁平：struct/payload enum/Option/Result/tuple/array/
   String/Vec 的 fn 返回统一扁平为 n 个标量槽，slot0 走 SA
   返回字，slots[1:] 经隐藏尾随 out-ptr 参数（caller 每调用
   stack_alloc buffer、callee store、caller load，递归安全，
   不打包一字）。自由 fn/impl·trait 方法（含 -> Self）/泛型
   实例/闭包（标注返回）/closure-param 特化；let/assign/
   return/tail/arg/match scrutinee/for-in/丢弃/后缀读上下文。
2. `?` 传播：fn 返回同种 Option/Result 时 o?/r?/f()?/
   Some(v)?/p.m()? 产出 payload 标量，错 tag 经 out-ptr 早
   返回 None/Err(e)；标量返回 fn 内 ?、Option↔Result 混用、
   自定义 payload 操作数响亮拒。
3. 字符串扁平定长 cap32：33 槽（len+32 字节），字面量/
   byte string/raw/String::from/new/to_string/to_owned/clone、
   &str/String 类型、let/copy/assign/参数33槽/返回扁平、
   len/is_empty/==/!=/push/push_str/clear/+=/拼接/for bytes。
   超 cap 编译期拒或改动前除零陷阱，绝不静默截断。&str 为
   扁平拷贝无生命周期/回写（宽松口径）。
4. Vec<i64> 扁平定长 cap16：17 槽（len+16 元素），Vec::new/
   with_capacity/vec![..]/vec![e;n]、let/copy/assign/参数/
   返回扁平（仅 plain free fn）、push/pop(Option)/len/
   is_empty/clear/contains/capacity、下标读写、for 快照迭代。
   push 超 cap/下标越界/pop 空 unwrap 除零陷阱不静默。
5. trait：声明（必需签名+默认体+关联函数）、impl Trait for
   Struct、静态分发 p.m()、默认方法按实现 struct 生成、
   Trait::m(p) 限定调用、inherent 优先、两 trait 同名歧义
   响亮拒；缺必需/多余/签名不一致/dyn/bound/关联类型响亮拒。


批6 fam-corpus（2027-01-03，真实语料第一墙）：语料 =
RattleDemos 101 个 .sla（剥 `@rattle_compat;` 头后即 rt 本体）
+ bob-ref 小 .rt 11 个（≤350 行，未跑全量 bob）。逐个喂
transpile 分类第一墙：demos OK 7、BorrowUnsupported 14、
VecElemTypeUnsupported 11、EnumUnknown(std::) 6、Attribute/
Expected/TraitGeneric/Float/Path 各 5、Item/Generic 各 4、
Macro 3、ImplTrait/Use/Method/TypeAlias 各 2、其余 1×19；
bob 小文件 Float 6、BadChar($) 3、CharOrLifetime 1、
Array 1。挑最高频可安全吃两墙：

1. Vec<T> 标量元素（11/101，真实形 Vec<i32>/Vec<u8>/
   Vec<u64>/Vec::<u8>::new()）：本原型所有标量类型同为一
   i64 字（TYPES），元素类型与标量绑定/Option<T> payload
   槽一样擦除，无显式 `as` 之外的宽度截断（与标量口径
   一致，如实登记）；聚合/String/payload 元素
   （Vec<[u32;3]>、Vec<String>）仍 VecElemTypeUnsupported。
2. let-pattern 家族（真实形 06 if let Some(v)=o 尾表达式、
   07 let Some(v)=o else {return 0}、08 while let
   Some(x)=v.pop()、50/77 if let 语句形）：token 级
   desugar 到既有 match 机制（payload 绑定/break 标志/arm
   尾值均已真 SA 验），scrutinee 求值次数与 match 一致
   （while-let 每轮一次）；else-if 链、嵌套、let-else
   mut/无绑定/Ok 形同吃。let-chain（&&/||）、if/match/
   loop/block scrutinee、多绑定/struct let-else 模式、
   else 块不以 return/break/continue 起头、无 else 的
   refutable let：响亮命名拒（LetChainUnsupported/
   LetPatternScrutineeUnsupported/LetElsePatternUnsupported/
   LetElseDivergingUnsupported/LetPatternUnsupported）。

吃后 demos 整文件 transpile OK 7→11（03/06/07/08 新增，
且四文件原文真 SA check/run 均 42）；其余文件推进到下一墙
（MethodUnsupported 2→7：get_mut/iter/try_reserve_exact 等，
登记 REJECTS.md）。bob 小文件第一墙不变（float/$ 宏在前）。
批6 fam-borrow（2027-01-03，安全借用子集，真 SA 验）：

1. &T 标量参数只读（值槽拷贝）、&P 参数字段读（字段槽拷贝）、
   *r 读、r.field 读、r.m() &self 方法；临时 shared 借用
   &42/&(x+1)/&f()/&P{..}；&mut→& 强制转换（参数/标注）。
2. &mut T/&mut P 参数与 &mut self 方法真 ptr 形：caller
   stack_alloc buffer、store place、传 ptr、call 后 load 写回
   place；callee *r/self.field 写直接 store ptr，故所有返回
   路径（含 ? 早返回）写都保留。转发 &mut 参数/&mut self
   直接传 ptr，嵌套 &mut 方法后 reload 缓存字段。inherent/
   trait/限定 P::m(&mut p)/S::m(&mut p) 全形；闭包 &mut 参数、
   泛型 &mut T 参数同形。&mut p.x/&mut self.x 字段借用。
3. let r = &x/&mut x/&p/&mut p/&p.field 直达别名（无拷贝，
   *r 见 place 当前值）；let s = r shared 拷贝、&mut move
   （moved-from 使用拒）；let s = &mut *r 同 move；&*r shared
   重借仅 shared 源；let q = *r struct 拷贝；let mut r 重绑定。
4. 词法借用登记（root place + 作用域身份判活）：活 &mut 借用
   期间同 root 再借/读/赋值、活 shared 期间 &mut 借、call 内
   重叠借用（&x+&mut x、双 &mut x）、&mut 参数后同 call 再读
   该 root，一律 BorrowAliasUnsupported（method receiver 两
   阶段读豁免：p.add(p.x)、f(x, &mut x) 放行）。顺序重借须
   用内层块（if/while/match 臂块）结束前一借用——词法子集
   限制，非 NLL。
5. 逃逸/引用返回（&mut 返回冻结口径不破）/存容器/生命周期
   标注/双重可变别名一律响亮命名拒绝（见 REJECTS.md 批6）。
   &str 保持批5 扁平拷贝例外（不登记借用）；&mut String 仍拒。
   void fn/闭包块体补 fallthrough return（&mut self 写字段的
   自然 void 形）。
批6 fam-cont-a（2027-01-03，容器甲）：

- HashMap<i64, i64> 扁平定长 cap16：49 槽（len+16×occ/key/val，
  线性扫描、无哈希，迭代为 slot 序而非 Rust 哈希序）。
  HashMap::new/with_capacity/default（含
  std::collections:: 路径、turbofish、use 分组导入）、
  insert→Option 旧值/get(&k|k)→Option 拷贝/contains_key/
  remove→Option/len/is_empty/capacity/clear、索引读 m[k]
  （缺键除零陷阱 panic，不静默默认；索引写响亮拒，用 insert）、
  for (k, v) in m / &m / m.iter()（快照拷贝，源仍可用）。
  let/copy/assign/参数 49 槽按值、返回扁平（仅 plain free fn，
  同 Vec 口径）。满 cap 时更新已有键成功；第 17 个不同键
  insert 在改动前除零陷阱，绝不静默丢弃；with_capacity>16
  陷阱不扩容。
- HashSet<i64> 同布局（val 槽恒 0）：insert/contains/remove
  →bool、len/is_empty/capacity/clear、for x in s / &s /
  s.iter()（快照）；超 cap insert 陷阱。
- 非 i64 键/值/元素分别 HashMapKeyTypeUnsupported /
  HashMapValueTypeUnsupported / HashSetElemTypeUnsupported
  拒名；字段/const/捕获/get_mut/entry/keys/values/
  impl·generic·closure·main 返回响亮拒。get 返回 Option<i64>
  拷贝而非借用，无 Drop/所有权建模（同全转写器口径）。
批6 fam-cont-b（2027-01-03，容器乙：切片/迭代器链）：

1. `&[i64]` 切片只读：与 Vec 同 17 槽扁平（len+cap16 元素）。
   参数（自由/impl/trait/泛型 fn）、let（标注或由切片形推断）、
   赋值重绑、实参；来源 &vec/&array/&slice/&[字面量]/&vec![..]/
   v.as_slice()/a.as_slice()/切片变量拷贝，及子切片
   &v[lo..hi]/&v[lo..]/&v[..hi]/&v[..]/&v[..=hi]（边界只求值
   一次，越界除零陷阱）。读面 len/is_empty/contains、下标读
   （const/变量，越界陷阱）、for x in s/&v/v.iter()。
   **快照语义明说**：切片是借用点拍的扁平拷贝，源 Vec/数组
   后续 push/写不被切片看见，无回写；push/pop/clear/capacity/
   下标写一律 SliceMutateUnsupported/SliceMethodUnsupported
   （let mut 切片也只许重绑）。切片返回、&mut [i64]、字段/
   const/捕获/闭包参数、非 i64 元素、裸 [i64] 响亮拒。
2. 迭代器链：Vec/切片/数组变量（及 Vec/数组返回调用临时量、
   vec![..]/[..]/&[..] 临时量）`.iter()`/`.into_iter()` 后任意
   多个 `.map(闭包)`/`.filter(闭包)`，以 `.sum()`/`.count()`
   收尾，作标量表达式（let/赋值/return/尾/实参/条件/短路 rhs/
   match 臂）。**快照语义明说**：len+元素先拷贝、闭包捕获在链
   起始拷贝，元素按值传给闭包（写 |x| x+1；|&x|/|&&x| 为同义
   糖，*x 解引用仍拒）；into_iter 不消费源。collect/fold/
   for_each/next/enumerate/zip/rev 等终端、裸 .iter() 值、
   无终端 map/filter、range/字符串链响亮拒 IteratorUnsupported
   （range 链 RangeUnsupported）。
3. 嵌套容器本批不吃（批7 fam-nested 已吃三形，见下；
   Vec<struct> 仍拒）。

批7 fam-nested（2027-01-03，嵌套容器）：

- `Vec<Vec<scalar>>` 扁平定长：外 cap8 × 内 cap8 = 73 槽
  （外 len + 8×(内 len+8 元素)）。**cap 论证**：按既有
  cap16×17 槽直乘是 273 槽，拷贝/参数/返回每处 273 个
  标量槽、SA 代码量与 stack_alloc 缓冲同步膨胀；嵌套形
  取外8×内8 把槽数压到 73（约 1/4），语义面与既有 Vec
  一致、超 cap 响亮陷阱不静默丢，登记为原型 cap 限制。
- `Vec<Option<scalar>>` cap16 = 33 槽（len+16×tag/val）；
  `Option<Vec<scalar>>` = 18 槽（tag+内 Vec len/cap16 元素）。
- 面：Vec::new/with_capacity（超嵌套 cap 陷阱）、
  vec![vec![..]]/vec![Some(..), None]/vec![e; n]、
  Some(vec![..])/None、let/拷贝/赋值/参数按值/返回扁平
  （仅 plain free fn，同 Vec 口径）、push/pop/clear/len/
  is_empty/capacity、下标读/写、v[i][j] 读/写/复合写、
  v[i].push/pop/clear 真回写、for inner in v/&v/v.iter()、
  for o in w、o.is_some/is_none/unwrap/unwrap_or、
  vecvec pop→Option<Vec<..>>、match v[i]（vecopt 元素）。
- **快照/拷贝语义明说**：下标读 v[i] 是内层 Vec/Option 的
  扁平拷贝快照（let inner = v[i] 后改 inner 不回写源；
  语句形 v[i]=../v[i][j] op=../v[i].push(..) 才回写）；
  for 先整容器快照、每轮元素绑定是拷贝（for mut inner
  改的是拷贝）；拷贝/参数/返回全槽拷贝无别名，无
  Drop/所有权建模（同全转写器口径）。
- 超 cap push/内层 push/长内层（>8）push、下标越界、
  unwrap None：改动前除零陷阱，绝不静默丢弃/截断；
  宏字面量超 cap 编译期 NestedCapExceeded。
- 残余响亮拒：更深嵌套 Vec<Vec<Vec<..>>>、
  Vec<Result<..>>/Result<Vec<..>>/Option<Option<..>>、
  match/if-let 嵌套容器（含 Option<Vec<..>> Some(v) 绑定）
  NestedMatchUnsupported、Vec<Option<..>>.pop() 值形
  NestedPopUnsupported（语句 pop 丢弃可）、? 于
  Option<Vec<..>>、迭代器链、字段/const/捕获/闭包参数·
  返回/trait 签名/impl·generic·main 返回、turbofish 嵌套
  ctor。探针 b7n-* 46 例 + 旧 b5-vec-nested-vec/b6-opt-vec/
  b6-vec-opt/b6-vec-vec/b6-some-vec/b6-vec-vec-macro
  6 例翻转 run。

批7 fam-demos（2027-01-03，demos 第一墙续吃）：基线 demos
OK 11，墙 Dyn 7 / Method 6 / EnumUnknown(std::) 6 /
Attribute 5 / TraitGeneric·Float·Path 各 5。dyn 与 std::
fs/env/thread 无诚实 lowering，保持响亮拒；吃 Method 墙 +
Attribute 的 derive 部分：

1. Method：Option/Result `.map(闭包)`（闭包只在 Some/Ok
   跑，另一 tag 原样透传，捕获定义时快照；37 本体形）、
   Option `.copied()/.cloned()`（标量 payload 拷贝）、
   String `.starts_with(pat)`（扁平槽字节前缀，38）、
   Vec `.try_reserve(n)/.try_reserve_exact(n)` → Result
   （cap16 内 Ok(0)；超 cap/负数 Err(1)——容量失败本就是
   该 API 契约，不静默扩容，44/84）、标量 `.clone()/.into()`
   恒等与 `.try_into()` → Ok(值)（一字标量口径，目标宽度
   不建模、无截断，44/84 的 `v[0].try_into().unwrap()`）。
   `get_mut`（50/103 Option<&mut 元素/切片> 写回）仍
   MethodUnsupported 响亮拒。
2. Attribute derive：`#[derive(Clone/Copy/PartialEq/Eq/
   PartialOrd/Ord)]` 仅 struct（预扫描登记，item 顺序
   自由）：Clone 字段级拷贝临时量（用户 impl clone 优先，
   01）、Ord 等比较按声明序字段字典序（字段 i64 类，
   31 的 `if P{x:1}<P{x:42}` 条件内字面量比较形放行，
   裸字面量作整个条件仍拒）。其他 derive trait
   （Debug/Serialize…）、derive 在 fn/enum/字段上、
   cfg/macro_use/unconfined 仍 AttributeUnsupported；
   无 derive 的 struct 比较 DeriveCmpUnsupported。

吃后 demos 整文件 transpile OK 11→17（新增 01/31/37/38/
44/84，六文件原文真 SA check/run 均 42）；Method 残 2
（get_mut×2）、Attribute 残 3（macro_use/unconfined/cfg）；
bob 小文件第一墙不变（float/$ 宏在前）。

批7 fam-floatmacro（2027-01-03，浮点/宏）：

1. 浮点真吃（SA 有真浮点指令）：查证路径——sa3 展开器
   `tools/sa3/sa3_expand.py` 词法对 `\d+\.\d+` 抛
   FloatOutOfScope、OPS 全整数（sa3 探针 float 例同），但 SA
   本体有 fadd/fsub/fmul/fdiv/fneg/fcmp_eq/ne/lt/le/gt/ge/
   sitofp/uitofp/fptosi（SA 源码 syntax.ml Op_fadd 等 +
   sa-baseline-ffd5d860 小探针逐指令 check/run 真验；frem/
   fptoui/lit 后缀 f32 是假通 check 过 run 0，不用）。转写器
   经 sa3 的 `@sa:` 原样块发浮点指令，结果 temp 登记宽度。
   吃下：f64 字面量（1.5/1.5f64/1e3/1.5e-3/1./42f64）、
   f64/f32 标注（let/参数/返回/方法/trait/type 别名）、
   四则、比较（NaN != 自身真）、一元 -、复合赋值、cast
   （int->f64 sitofp、float->int fptosi+宽度掩码、f32->f64）。
   SA 浮点单宽度 f64（f32 参数不舍入，真验），故 f32 只吃
   编译期舍入可精确的面：f32 字面量（先舍入再以 f64 精确
   表示）、f32 绑定/参数/返回、f32 比较、f32->f64 cast；
   f32 四则与 f64->f32 cast 响亮拒（Float32ArithUnsupported/
   CastFloat32Unsupported），绝不拿 f64 近似冒充。无后缀
   字面量 flex 推断（f32 上下文按字面量重舍入）。% 无 SA
   指令 FloatRemUnsupported；.5 非 rt 语法
   FloatLiteralUnsupported；f16/f128 FloatWidthUnsupported；
   struct 浮点字段/Vec<f64>/Option<f64>/const/&f64/闭包/
   if-match-loop 浮点值响亮拒（见 REJECTS.md 批7）。
2. 宏：macro_rules! 简单形 token 级展开（单/多臂、
   $x:expr/$x:ident/$x:literal/$x:ty/$x:tt、$(...)*/+/?
   重复含嵌套与分隔符、trailing $(,)?、item 生成、
   #[macro_use] mod 仅宏定义时解包、#[macro_export]）；
   卫生子集：$x:expr 捕获加括号防优先级捕获、宏体引入的
   let/const/for 绑定 alpha-rename 防捕获/碰撞，$x:expr
   用两次即求值两次（与 Rust 文本展开一致，探针覆盖）；
   宏体自由名仍在调用点解析（与 Rust 卫生偏差，登记）。
   内建：assert!/debug_assert! 条件求值一次、假陷阱；
   assert_eq!/assert_ne! 两边各一次（浮点走 fcmp）；
   panic!/todo!/unimplemented! 响亮陷阱（除零习语 exit 228，
   消息/格式参数不求值不打印，登记）；matches!(e, pat)
   desugar 到 match（scrutinee 一次，Some(42) 字面量 payload
   变换为绑定+等值）；never 返回 -> !（falloff 陷阱）；
   块表达式 { stmts; tail }。format! 等未知宏仍
   MacroUnsupported。
3. 真实语料第一墙：demos 整文件 OK 11→18（新增 05_never/
   09_panic_macro/10_macro_rules/16_float_suffix/
   32_imported_macro/92_vec_assert_matches/
   97_numeric_suffixes，七文件原文真 SA check/run 均 42）；
   Float 第一墙 5→0（75 转 FloatFieldUnsupported），Macro
   3→1（18 format!）。bob 小 .rt 11：Float 6 与 BadChar($)
   3 两墙全消，推进到下一墙（UseUnsupported 5、
   TraitImplUnsupported 2、CharOrLifetime/LetElsePattern/
   Expected(#![targets])/ConstCall 各 1），OK 仍 0。
   探针新增 b7f-* 71 例，旧 cast-float 拒绝探针翻转 run；
   合并探针 630/630 真 SA check/run（含批1–6 回归）。
   SA_BIN=~/workspace/goals/goal/hidden_files/
   cold99-tonight-20261226/cold33-work/sa-baseline-ffd5d860。

批8 fam-dyn（2027-01-03，demos dyn 墙 7）：`&dyn Fn(..)->T`/
`impl Fn(..)`/`Box<dyn Fn(..)>` 参数与 `&dyn Trait`/`impl
Trait` 参数按具体闭包/struct 在调用点静态特化（闭包参数特化
泛化为 spec 参数，含多 spec 参数、inherent 方法 spec 参数；
无 vtable）；具体字段/捕获作尾随参数快照拷贝（`&self` trait
方法读调用点值，`&mut dyn Trait` 因写不回响亮拒
DynMutUnsupported）；未调用 spec 函数 dummy 特化查体。
`let q:&dyn Fn=&闭包`、`let f:Box<dyn Fn>=Box::new(闭包)`、
`let d:&dyn Trait=&place`、闭包别名绑定已吃；dyn 绑定只准
trait 方法分发（inherent 同名不抢）与 dyn/impl 转发，字段/
非 trait 方法/裸值逃逸响亮拒。Vec/slice 闭包捕获=17 槽扁平
快照（源后续修改闭包不见，同标量捕获口径）。
`Vec<dyn Fn(..)->scalar>`/`Vec<Box<dyn Fn(..)>>` 局部绑定：
定长 cap 8、元素 tag+≤4 捕获槽、`v[i](args)` tag if 链分发，
超 cap push/OOB 下标先 trap；call 后 push 新闭包响亮拒
DynVecPushAfterCallUnsupported（分发表 parse 时固定）。
demos 整文件（剥 `@rattle_compat;` 语料口径）目标 7 全过：
20_dyn_fn/35_nested_closure/57_dyn_fn_i32_leak/
71_dyn_fn_nested_capture/90_dyn_trait/
100_method_arg_dyn_impl_coerce/63_vec_dyn_fn 真 SA check 0、
run 全 42；顺带 56_box_dyn_fn_gap、91_impl_trait_param 同过。
邻近残余仍响亮拒：62 Box<dyn Fn> 返回逃逸
DynReturnUnsupported、64 for f in v.iter() 迭代
ForIteratorUnsupported（Vec<Box<dyn Fn>> push 本体已吃）、
101 impl Trait 返回 ImplTraitReturnUnsupported。
探针新增 b8dyn-* 55 例（demos 本体形 run+拒绝+trap），
翻转旧拒绝 5 例为 run（闭包别名/双闭包参数/Vec·slice 捕获/
impl Trait 参数，批8 已吃）；合并探针 759/759 真 SA
check/run。SA_BIN=~/workspace/goals/goal/hidden_files/
perf-bench-20270102/oc_main.exe（本地 OCaml sa，非 BEAR
sart，全链等价未宣称）。

## 批8 fam-std（std 纯计算面）

新 std 扁平值全部并入批6 cont 泛型 machinery（let/copy/assign/
参数按值/plain free fn 返回 fam-ret ABI/const 拒/closure 捕获拒
等泛型点自动覆盖）；impl/generic/closure/main 返回、struct 字段、
match arm 聚合值、Option<..> payload 槽限制同 HashMap。

- `std::mem::replace/take(&mut place[, v])`、`swap(&mut a, &mut b)`
  （语句位）：标量 place（变量/struct 字段/self.field/&mut 转发/
  `&mut *r`），旧值返回；swap 两 place 同一/重叠响亮拒，p.x/p.y
  不交字段可换。`use std::mem::{replace, swap}` 裸名可。值位 swap、
  缺 &mut、不可变 place、struct/聚合/float place 响亮命名拒。
- `std::mem::size_of::<T>()`/`align_of::<T>()`：标量宽度表
  （i8/u8/bool=1，i16/u16=2，i32/u32/f32/char=4，i64/u64/usize/
  isize/f64=8，Ordering=1）、`()`=0、引用/裸指针=8、`[T;n]`=
  宽×n；聚合/String/Vec/Duration/tuple 布局响亮拒，不按扁平槽猜。
- `BTreeMap<i64,i64>` 复用 cap16 cont 布局；`BTreeMap<String,i64>`
  真存 cap4（len+4×(occ+String cap32 键+val)，141 槽）：insert/
  get/contains_key/remove/len/is_empty/capacity/clear/clone、索引读
  缺键陷阱；第 5 个不同键改动前除零陷阱，满 cap 更新已有键成功。
  键参数收字面量/&str/String 变量/String::from/拼接（裸 &str
  insert 键按 owned 拷贝收，demos 形）。**无标注 `BTreeMap::new()`
  默认 String 键 kind**（单遍无法从后文 insert 推断，demos 需要）；
  i64 键须标注或 turbofish，错键 insert 响亮拒——推断偏差登记
  REJECTS.md。`for (k,v)` 仅 i64 键形，String 键迭代响亮拒。
  HashMap<String,_> 仍拒（KeyTypeUnsupported）。
- `VecDeque<scalar>` cap16、17 槽保序：push_back/push_front/
  insert（语句位）、pop_front/pop_back/front/back/get/remove→
  Option、len/is_empty/capacity/clear/contains/clone、索引读写
  （界内 len）、for/&q/q.iter() 快照、iter 链 sum/count；
  ctor new/default/with_capacity（>16 陷阱）/from([..])/from(vec![..])/
  turbofish。元素标量擦除同 Vec<T> 口径；聚合元素响亮拒。
  `&q`/`q.as_slice()` 不是切片源，响亮拒。
- `Duration` 1 槽 i64 纳秒：from_secs/millis/micros/nanos、
  new(secs,nanos) 归一化、ZERO、MAX（=i64::MAX 纳秒，模型上限）、
  default；负数/溢出界改动前陷阱绝不 wrap。as_secs/as_millis/
  as_micros/as_nanos、subsec_*、is_zero、clone、saturating_add/sub、
  mul/div 标量、min/max/cmp；运算符 +,-（负结果陷阱，合 Rust
  panic）、*,/ 标量、比较/等值；`d += e`/`-=`/`*=`/`/=`。
  checked_* 拒（Option<Duration> 未建模）。标注 Duration/
  std::time::Duration/core::time::Duration，&Duration 扁平拷贝。
- `Path`/`PathBuf` 33 槽同 String 真存字节：Path::new(s)/
  PathBuf::from(s)/PathBuf::new()；标注 &Path/PathBuf（裸 Path
  标注响亮拒，unsized）；is_absolute/is_relative（首字节 '/'）、
  clone/to_path_buf/to_owned、push（语句位，绝对路径替换、否则
  补 '/' 拼接、cap 陷阱在改动前）、join→PathBuf；等值 Path/
  PathBuf 互比及与字符串比。file_name/extension/parent/as_os_str/
  to_str/display/exists/is_dir/metadata/components/starts_with
  （组件语义不冒充字节前缀）/pop/set_extension 等响亮拒。
- `Ordering` 内建枚举 Less=-1/Equal=0/Greater=1（文件未定义
  Ordering 时登记，裸变体可用；用户自有 Ordering/同名变体不被
  覆盖，std::cmp::Ordering::Less 路径形恒指 std）；标量
  `.cmp(&other)`→Ordering 符号、is_lt/is_eq/is_gt/is_le/is_ge、
  then(other)；顺带标量 min/max/clamp（lo>hi 陷阱）/abs
  （i64::MIN 陷阱）/signum/is_positive/is_negative/is_zero。
- use 导入放行 VecDeque/BTreeMap/Duration/Path/PathBuf/Ordering/
  mem/cmp/time/path/collections（单/分组）；别名 use 仍拒。
  ctor 临时量可链方法/运算（Duration::from_millis(1).as_millis()、
  Path::new("x").is_absolute()、d + Duration::from_millis(1)）；
  裸 ctor 标量误用按 kind 命名拒。
批8 fam-fs（2027-01-03，fs/io 面；基线 xiaomao-rt2sa3=bbb6c1c、
探针 704/704）：先查证 SA 真 IO 能力，结论是 **SA run 无真
文件 IO**，证据（SA_BIN=perf-bench-20270102/oc_main.exe，
本地 OCaml sa，非 BEAR sart）：

- `@extern open/read/write/close/fopen/fread/fwrite/fclose/
  access/unlink/stat` 与 `@sys_open`：`sa check` 全过，
  `sa run` 全报 `unknown extern '<name>' (not implemented
  by the ocaml-sci interpreter)` exit 1；写探针
  open(577=O_WRONLY|O_CREAT|O_TRUNC)+write+close 后
  /tmp 文件不存在。
- 解释器真实现的 file 形 extern 只有 `fd_open/fd_read/
  fd_close`，且是恒值桩：fd_open 对真实/缺失/垃圾路径
  全返 3（两次调用返 3+3），fd_read(99) 与读 7 字节文件
  全返 3，fd_close(99) 返 0。拿它或内存 map 冒充
  std::fs 就是虚拟文件系统、静默语义偏差，禁用。
- `sa_print_bytes` 真能写 stdout，但不是文件 IO。
- sa3 `@sa:` 原样块能发任意 SA 指令（含 @extern 声明行
  透传），但 run 解释器不实现 libc extern，原样块救不了。

故 std::fs 全面响亮拒、只吃 io 类型面：

1. `std::fs::*` 表达式/类型/use 一律 `FsUnsupported`
   （demos 24/61/65 本体形即此拒，含死分支——编译期拒，
   不因不可达放行）。真 IO 可达前不实现
   write/read/read_to_string，绝不虚拟 fs。
2. `std::io::Result<T>`/`io::Result<T>`（T 标量或 `()`）
   为第三 payload 内建 IoResult：tag+Ok 值/Err kind 码
   两槽，与 Result 同布局但类型独立、互赋
   PayloadTypeMismatch 响亮拒。`use std::io::{Result,
   Error, ErrorKind}` 后裸 `Result<T>` 一参即 io::Result、
   两参仍普通 Result，共存。Ok/Err 构造、match、?（Err
   kind 槽真传播）、unwrap/is_ok/is_err/map、参数/返回
   （free/impl/trait/generic/闭包标注）全走 payload 机制。
   聚合 T（Vec<u8>/String，fs::read 形）
   IoResultPayloadUnsupported。
3. `std::io::Error` 为 kind 码一字：`Error::from(kind)`、
   `Error::new(kind, msg)`（msg 求值保留副作用、不存储
   ——kind-only 模型，Display/Debug 格式化仍响亮拒；
   raw_os_error 无 OS errno 来源，IoUnsupported 不假装
   None）。`ErrorKind::<Kind>` 为内部码（非 Rust 不稳定
   判别式，只建模相等），可作值比较与 match 模式；
   未知 kind 名 IoErrorKindUnknown。`e.kind()` 只许在
   跟踪的 io::Error 绑定上（io::Result 的 Err(e) 绑定、
   io::Error 参数/let 标注、map_err 闭包参数），普通
   标量 .kind() 仍 MethodUnsupported。
4. `and_then`（Option/Result/io::Result）与 `map_err`
   （Result/io::Result）：闭包只在匹配 tag 跑（panic
   闭包探针验不跑侧），捕获定义时快照；and_then 无标注
   闭包体按接收者族读（73 本体形 `|f| Ok(f+22)`），
   标注须同族；io::Result.map_err 产普通 Result 且闭包
   参数是跟踪 io::Error。Option.map_err 响亮拒。
   `std::io::stdin/stdout` 等其余 io 路径 IoUnsupported。

demos 过 2/5：51_io_result_errorkind、73_io_result_chain
整文件真 SA check/run 均 42；24/61/65 FsUnsupported
响亮拒（真 fs 待 SA run 有真 IO 或改走 build-asm 原生
链，届时 cap 限制再议）。探针 b8fs-* 49 例。

## 批9 fam-borrowcont（&Vec/&mut Vec、Vec<String>、env::args）

demos 13_mut_param / 79_cli_env_args_match / 82_option_u64_at
剥首行 @rattle_compat; 后整文件真 SA check 0、run 全 42
（13: 206 指令；79: 937；82: 270）。

- `&Vec<scalar>` / `&Vec<String>` 参数与标注绑定：扁平槽
  **快照** by value（同 &P 字段拷贝/&[i64] slice 口径，明说
  非别名：借用后源改动不见，源改动在词法借用活着时响亮拒
  BorrowAliasUnsupported）。len/is_empty/capacity/contains/
  index 读/get/first/last/for/clone 读面全通；push/clear/pop/
  index 写 BorrowMutateUnsupported。转发裸 r / &*r、临时
  &vec![..]/&Vec::new()/&make_vec() 快照 place 可；&mut 转
  共享 reborrow 可，共享转 &mut 拒。无标注 `let r = &v` 仍是
  fam-cont-b slice 快照绑定（登记 REJECTS）。
- `&mut Vec<scalar>` / `&mut Vec<String>` 参数：一根 ptr 到
  调用方 buffer，callee 槽 locals 从 ptr load，每条槽赋值后
  store-through 写回（early return / `?` 路径全覆盖，同 &mut
  struct 字段）。push/clear/pop/index 写全通。调用方 &mut v
  stack_alloc+存槽+call 后 load 写回；转发 &mut *r / 裸 r
  ptr 直传+reload。`let r = &mut v` 别名同槽 base（块内写
  直达源），`let s = r` move（源死），共享标注 retarget
  r = &w 快照拷贝入槽；&mut retarget BorrowAssignUnsupported。
  双 &mut / 共享+&mut 同调用、不可变源 &mut、&mut 临时量、
  &Vec 返回（&mut 返回冻结口径）一律响亮命名拒。
- `Vec<String>` 值：扁平 **cap4**（len + 4×String cap32 =
  133 槽，同 BTreeMap<String> cap4 先例）。let/assign/参数
  按值/plain free fn 返回（fam-ret ABI）/clone/for s in
  v/&v/v.iter()/push/clear/pop-discard/index 读 String 临时量
  （OOB 陷阱）/index 写/contains(&str 字节 eq)/len/is_empty/
  capacity、闭包捕获快照（133 槽）、闭包/generic/impl/trait
  &Vec 参数全通。**第 5 个元素 push 改动前除零陷阱（exit
  228），不静默截断**；with_capacity 超 cap4 同陷阱。
  Option<String> 形 get/first/last/pop 值位 VecMethodUnsupported
  （用 v[i]/for/contains）；struct 字段 VecFieldUnsupported、
  &Vec 字段 BorrowFieldUnsupported、Option<Vec<String>>
  EnumPayloadTypeUnsupported、Vec<Vec<String>>
  VecElemTypeUnsupported、match Vec<String> VecValueUnsupported。
- `Vec::get/first/last`（scalar Vec）：Option<&elem> 扁平为
  Option<elem> 拷贝，越界/负索引 None 不陷阱；Some(x) 绑定
  的 `*x` 是恒等（demo 82 本体形 Some(x)=>Some(*x)）。map
  get / deque front/back/get 的 Some(x) *x 同口径。get_mut
  保持 MethodUnsupported 响亮拒。Vec clone/to_vec 值面补齐。
- `std::env::args()`：**真读** SA extern sys_argc/sys_argv
  （argc 含程序名，argv[0] 程序路径，同 Rust）。for a in
  env::args()、.collect() 成 Vec<String>、.len()/.count()
  三形吃；collect argc 超 cap4（含程序名）改动前陷阱，单个
  arg 超 String cap32 陷阱不截断（程序路径超 32 字节亦陷阱，
  登记）。裸 args() 值、args_os、var、current_dir 等其余
  env 面 EnvUnsupported 响亮拒，不虚拟化。
- 顺带修：裸块语句 { stmts }（借用作用域）与 if arm 内
  v.push(..); 语句分发（批8 既有：块内 push 误报值位）；
  `let r:&Vec<i32>=&v` 无空格 >= 词法合并在 &Vec 标注扫描
  正确拆分。

探针新增 b9bc-* 59 例（demos 本体行 run + 拒绝 + cap 陷阱
exit 228），翻转 b6-vec-string-elem 拒绝为 run；合并探针
930/930 真 SA check/run（含批1–8 回归 871）。sa3 probe
同跑全过（展开器未改）。SA_BIN=~/workspace/goals/goal/
hidden_files/perf-bench-20270102/oc_main.exe（本地 OCaml
sa，非 BEAR sart，全链等价未宣称）。

批10 fam-const（2027-01-03，const-eval 墙）：
`const fn` 标量（无参/标量/enum/bool 参数与返回、mut
参数、let/赋值/if-else/early return/本地数组/const 数组
下标、const fn 链式调用）运行时普通 fn 化，const 上下文
（const 初始化、数组类型长度 `[i32; n()]`、const 数组
元素）token 级求值折叠，顺序无关。`const A: [i32; 3] =
[10, 20, 12]` 数组字面量（无标注/repeat/拷贝/本地
const 数组同吃，元素 const 表达式）折叠为 sa3 const 槽：
字面量与变量下标读（越界陷阱）、len/is_empty、for、拷贝、
iter/slice 快照/数组返回。i64 wrap + bool 单独跟踪、
执行路径求值（死分支除零不触发）。递归/循环/match/
浮点/借用/聚合/泛型/嵌套/impl const fn、!int、嵌套/
浮点 const 数组元素等响亮命名拒（见 REJECTS.md 批10）。
demo 22_const_eval 剥 `@rattle_compat;` 整文件真 SA
check 0、run 42。探针 b10c-* 90 例。

批11 fam-foriter（2027-01-03，demos 47/81 本体）：
for 头迭代器适配器 enumerate / zip / rev。吃：
`for (i,x) in [10,20].iter().enumerate(){s+=i as i32+*x}`、
`for k in (0..3).rev()`、
`for (p,o) in rest.iter().zip(now.iter()){s+=*p+*o}`，
及同形组合：序列源（数组字面量/变量/const 数组、Vec
变量/vec![..]/Vec 构造/Vec·数组返回调用、slice 变量/
&seq/&[..]/&v[lo..hi]/v.as_slice()、&Vec 参数）
`.iter()`/`.into_iter()` 后 enumerate/zip/rev，range
enumerate/rev、range 与裸序列作 zip 操作数（into_iter
值）、rev().enumerate()、rev 操作数 zip、空序列/空
range、不等长 zip 截短（短边停，Rust 语义）、
break/continue（先自增）、`_`/`(_,x)` 丢弃、嵌套。
语义快照（同 for x in v 口径，如实声明）：序列源在
循环前整份拷贝，体内改源不影响迭代，源事后仍可用
（into_iter 在此不消费源）；range 界只求值一次，
rev/inclusive 用 done 标志防 MAX/MIN 溢出；enumerate
下标为当前迭代序 0 起位置。`.iter()` 元素是每轮快照
拷贝的共享引用：`*x` 读、`let y=*x`、传 `f(x)` 借用
转发可；裸 x 逃逸、`*x` 写、mut 元素引用重绑响亮拒
（BorrowEscapeUnsupported/BorrowMutateUnsupported/
ForRefRebindUnsupported）。into_iter/裸 zip 操作数元素
为值拷贝，mut 绑定改的是拷贝。残余响亮拒：for 链中
map/filter/cloned/copied/skip/take/iter_mut/sum 等、
enumerate/zip 后 rev、HashMap/HashSet/VecDeque/
Vec<String>/嵌套/String/bytes/env::args/
chunks_exact_mut 类源的适配器、嵌套元组产出进二元
模式、模式元数不符（ForIteratorUnsupported/
ForPatternUnsupported，登记 REJECTS.md 批11）。
demos 47_zip_enumerate_rev / 81_for_tuple_deref 剥
`@rattle_compat;` 整文件转写+expand+真 SA check 0、
run 42。探针 b11i-* 60 例（34 run + 26 拒绝）。

批11 fam-chunks（2027-01-03，demos 102/64 墙）：
`for c in v.chunks(n)/chunks_exact(n)/rchunks(n)/
rchunks_exact(n)/windows(n)`（源 Vec<标量>/&[i64] 切片/
数组变量，含嵌套 chunk 绑定与 &Vec/切片参数源）：源在
for 头快照（体内改源不影响迭代、源仍可用，同 `for x in v`
既有快照口径登记），n 只求值一次，`n<=0` 进循环前除零
陷阱（Rust n=0 panic，空源亦陷阱；负数非 usize 同陷阱）。
顺序严格 Rust：chunks 尾 partial 保留、chunks_exact 余数
丢弃、rchunks 自尾向头且 partial 最后、rchunks_exact 头
余数丢弃、windows(n) 在 n>len 时为空、空源零轮。绑定是
只读切片形：`c[i]`（越界陷阱）/len/is_empty/contains/
get/first/last/`c.iter()` 链/嵌套 `for x in c`/嵌套
`c.chunks(..)` 均吃；break/continue 正确推进。
`for f in v.iter()/v.into_iter()/&v/v`（Vec<Box<dyn
Fn(..)->标量>> / Vec<dyn Fn(..)>）：tag+捕获槽快照，
每轮绑定只准 `f(args)`，走与 `v[i](args)` 同一 tag
分发（捕获值随轮切换）；空源零轮、break/continue 同吃。
残余响亮拒：chunks_mut 族 ChunkMutUnsupported（写回不
假装）、chunk 整值逃逸（let/assign/实参/clone/to_vec/
as_slice）ChunkEscapeUnsupported、表达式位迭代器
ChunkIteratorUnsupported、for 头后链 ForIterator-
Unsupported、非切片源 ChunkSourceUnsupported、`for mut
c` ChunkForMutUnsupported、下标写 SliceMutateUnsupported；
f 的拷贝/赋值/实参/push/return/方法 DynVecForValue-
Unsupported、`for mut f` DynVecForMutUnsupported、f 调用
点后 push 新闭包 DynVecPushAfterCallUnsupported（分发表
解析期固定，同 v[i] 口径）。demos 102_rchunks_windows_
for / 64_vec_box_dyn_fn 剥 `@rattle_compat;` 整文件真 SA
check 0、run 42。探针 b11c-* 59 例（32 run 含 4 陷阱
exit 228 + 27 拒绝）。

批11 fam-getmut（2027-01-03，Vec::get_mut 写回，demos
50/103 本体）：`if let Some(x)=v.get_mut(i){*x=2}` 与
`if let Some(s)=row.get_mut(0..2){s[1]=2}`（match /
while-let scrutinee 同路；范围 lo..hi/lo..=hi/lo../..hi/..
全吃，边界只求值一次）。绑定是真 &mut 别名直达 Vec 扁平
槽：*x/s[j] 读、写、复合写（*x+=/s[j]+=）select/store 源
槽，写回真落源；s.len()/is_empty() 读 hi-lo。OOB 索引与
坏范围（负数/lo>hi/hi>len）是 None 不陷阱；空范围
lo==hi<=len 是 Some(empty)，其上 s[0] 读写除零陷阱同
切片 OOB。绑定登记为臂作用域活 &mut 借用：臂内直读/直写/
push 源 Vec、再借、二次 get_mut 一律
BorrowAliasUnsupported，既有活借用挡 get_mut 本身；借用
止于臂尾，None/else 路径与 if-let 后源 Vec 自由可用。
接收者可 let mut Vec、&mut Vec 参数（槽 store-through
写回调用方）、let r=&mut v 绑定。Option<&mut ..> 值不
逃逸：let o=v.get_mut(..)/let-else 绑定/return/实参/方法
链/&mut *x 重借/绑定重赋/slice get_mut/Vec<String>·
array·HashMap·嵌套接收者/s.sort()·contains()·iter()
响亮命名拒（REJECTS.md 批11）。demos 50_get_mut_span_mut /
103_get_mut_range_packed 剥 `@rattle_compat;` 整文件真 SA
check 0、run 42。探针 b11g-* 60 例（32 run 含 OOB/空范围/
陷阱 exit228 + 28 拒绝），翻转 b7d-get-mut-still-loud /
b9bc-get-mut 为 run；全 probe 1304/1304 真 SA check/run
（基批10 1244）。SA_BIN=~/workspace/goals/goal/
hidden_files/perf-bench-20270102/oc_main.exe（本地 OCaml
sa，非 BEAR sart，全链等价未宣称）。

批12 fam-vecarray（2027-01-03，demo15）：`Vec<[scalar; n]>`
扁平定长，外 cap8 × 数组长 1..=8（槽 1+8n，最大 65；
同 vecvec 73 槽的刻意小 cap 口径，超 cap push 改动前除零
陷阱，绝不静默丢）。吃：标注（含 std::vec:: 路径、const
长度）、Vec::new/with_capacity（超 cap 陷阱）、turbofish
`Vec::<[scalar; n]>::new/with_capacity`、`vec![[..], ..]`/
`vec![[..]; k]`/`vec![arr, ..]` 推断、let/拷贝/赋值/clone、
按值参数、plain free fn 返回（fam-ret ABI）、push 数组
字面量/[v; n] 重复/数组变量/v[i] 快照/数组返回调用、
pop/clear 语句丢弃、len/is_empty/capacity/contains(&[..])、
v[i] 数组快照拷贝、v[i][j] 读、v[i]=[..] 与 v[i][j]
写/复合写回写、for a in v/&v/v.iter()/v.into_iter()/
vec![[..]]/调用（整容器快照、每轮数组拷贝，体内改源不
影响迭代、源仍可用，同既有 for 快照口径）。元素只收
标量/enum（一 i64 字擦除，同 Vec<scalar> 口径，无显式
as 外宽度截断）；浮点/String/嵌套数组元素、n∉1..=8、
元素长度不符、get/first/last/get_mut 的 Option<&[..; n]>、
pop 值 Option<[..; n]>、&Vec<[..]> 借用、struct 字段、
Option/Vec 再嵌套、match、闭包捕获/参数、trait 签名、
impl/generic/main 返回、迭代器链/chunks/enumerate、
sort/insert/remove/swap/extend 等响亮命名拒（REJECTS.md
批12）。顺带修既有 bug：nested_stmt 不再把语句/尾位
v[i][j] 读形误 claim 为写形（vecvec 同病）。demo
15_vec_fixed_array 剥 `@rattle_compat;` 整文件真 SA
check 0、run 42（310 指令）。探针 b12a-* 54 例
（31 run 含 4 陷阱 exit228 + 23 拒绝），翻转旧
b5-vec-elem-type 拒绝为 run；全 probe 1480/1480 真 SA
check/run（基批11 1426）。SA_BIN=~/workspace/goals/goal/
hidden_files/perf-bench-20270102/oc_main.exe（本地 OCaml
sa，非 BEAR sart，全链等价未宣称）。
批12 fam-mod（2027-01-03，demos 21_mod_inline 墙）：
inline `mod inner { pub fn v() -> i32 { 42 } }` +
`crate::inner::v()` 整文件真 SA check 0、run 42。吃：
mod 内 fn/struct/enum/const（含 const fn/const 数组）/
impl/trait/type/union/ghost、嵌套 mod、裸同模块名、
相对 `sub::item`、`crate::`/`self::`/`super::` 路径
（表达式/类型/模式/impl·trait 头/const/泛型实参位全
改写）、`Enum::Variant`/`Type::assoc` 后缀、turbofish
头；`use` 已知 mod 的 item/variant/module（单/分组/
嵌套组/as 改名/self 叶/已知 mod·enum 的 glob/re-export
链，含 pub use 与外部 std 名 re-export），外部
`use std::...` 叶重发为简单 use 交既有 parser。
lowering 是宏展开后的 token 级 flatten：mod item 与
enum variant 长度前缀改名防撞（前缀选到与所有源标识符
不撞，两 mod 可同名 fn/struct/variant），引用按声明
模块上下文改写，use 别名成记录不发 token。可见性真
执法：private 只在模块子树、pub/pub(crate) 全域、
pub(super)/pub(in path) 祖先子树，违例
ModPrivateUnsupported（含 private mod/use/字段构造）；
mod 内裸用根 item 名 ModUnqualifiedUnsupported；
let/param 遮蔽作用域跟踪（`let v=1; v` 不误改），
for/match/closure/if-let 绑定遮蔽改写名
ModShadowUnsupported 响亮拒；文件 mod
ModFileUnsupported，fn 体内嵌套 mod 仍 ModUnsupported。
mod 内 item 形状走既有 item 面：根上拒的形状（unit
struct/where/static/async 等）mod 内同名拒。探针
b12d-* 59 例（40 run + 19 拒绝）。

## 响亮拒绝

其余一切响亮命名拒绝（带行号，exit 2），不静默丢弃/近似。
登记见 REJECTS.md。所有权/Drop、异常、cap、defcache sa3 本身不吃，由本转写器后续批次吃或在此响亮拒（借用安全子集批6 已吃，残余借用形见 REJECTS.md）。

## 复跑

```sh
SA_BIN=/path/to/sa python3 tools/sa3/probe.py      # sa3 探针 50/50
SA_BIN=/path/to/sa python3 tools/rt2sa3/probe.py   # 本转写器探针
python3 tools/rt2sa3/rt2sa3.py in.rt > out.sa3
```

无 SA_BIN 时探针只验转写+展开并如实标注 expand-only，运行值
未验。

2027-01-02 小猫复跑记录：批1 sa3 probe 50/50、rt2sa3 probe
15/15；批2 合并探针 73/73、批3 合并探针 100/100、批4 合并探针
149/149、批5 合并探针 376/376、批6 fam-borrow 合并探针
433/433（新增 57 并翻转 5 个旧借用拒绝探针为 run）、批6
fam-cont-a 合并探针 416/416（新增 40）、批6 fam-cont-b 合并
探针 440/440（新增 64）；批6 四族合并探针 559/559
（真 SA check/run，含批1–5 回归）。SA 口径为本地 OCaml
sa-baseline-ffd5d860（非 BEAR sart sa-cold，全链等价未宣称，
真实语料 bob/sq 未跑，验收语料与比法待与 BEAR 定）。
批6 fam-corpus 探针 398/398（真 SA check/run，含批1–5
回归；新增 22 探针取真实语料行形状，b5-vec-elem-type
改真实聚合元素形）。SA 口径同上 oc_main.exe，全链等价
未宣称。
批7 fam-demos 合并探针 583/583（真 SA check/run，含批1–6
回归；新增 b7d-* 24 例取 demos 01/31/37/38/44/84 本体形，
旧探针无翻转——b3-derive 的 derive(Debug) 仍拒）。
SA_BIN=~/workspace/goals/goal/hidden_files/perf-bench-20270102/oc_main.exe
（本地 OCaml sa，check/run；非 BEAR sart，全链等价未宣称）。
批7 fam-nested 探针 605/605（真 SA check/run，含批1–6
回归 559；新增 b7n-* 46 例、翻转旧嵌套拒绝 6 例为 run）。
SA_BIN=~/workspace/goals/goal/hidden_files/perf-bench-20270102/oc_main.exe
（本地 OCaml sa-baseline 口径现成产物），SA3_DIR 指向
批7 tools/sa3。全链等价未宣称。

批7 三族合并探针 704/704（真 SA check/run，含批1–6 回归；
fam-demos b7d-* 24 + fam-nested b7n-* 46 + fam-floatmacro
b7f-* 71 + 合并 b7m-* 4）。demos 整文件 OK 11→24/101，
24 文件真 SA check 0、run 全 42（含 85_operators：合入复验
抓到批6 既有静默错——`!1` 整数位非被误作逻辑非，已修
整数字面量操作数走位非；`!int_var` 仍读逻辑非，登记
REJECTS.md）。bob 小 .rt 第一墙推进到 UseUnsupported 5 等。
SA_BIN=~/workspace/goals/goal/hidden_files/perf-bench-20270102/oc_main.exe
（本地 OCaml sa，非 BEAR sart，全链等价未宣称）。
批8 fam-dyn 探针 759/759（真 SA check/run，含批1–7 回归
704；新增 b8dyn-* 55 例，翻转旧拒绝 5 例）。demos dyn 墙
7 整文件全过（20/35/57/71/90/100/63，check 0 run 42），
顺带 56/91 过；62/64/101 残余响亮拒（见上节）。
SA_BIN=~/workspace/goals/goal/hidden_files/perf-bench-20270102/oc_main.exe
（本地 OCaml sa，非 BEAR sart，全链等价未宣称）。

批8 fam-std 探针 763/763（真 SA check/run，含批1–7 回归 704；
新增 b8std-* 59 例，b3-use-unknown 因 BTreeMap 已吃翻转为
LinkedList 形）。demos 43_mem_ops / 94_hashmap_set /
95_std_surface 剥首行 @rattle_compat; 后整文件真 SA check 0、
run 全 42。SA_BIN=~/workspace/goals/goal/hidden_files/perf-bench-20270102/oc_main.exe
（本地 OCaml sa，非 BEAR sart，全链等价未宣称）。
批8 fam-fs 探针 753/753（真 SA check/run，含批1–7 回归
704；新增 b8fs-* 49）。SA_BIN=~/workspace/goals/goal/
hidden_files/perf-bench-20270102/oc_main.exe（本地 OCaml
sa，非 BEAR sart，全链等价未宣称）。demos 51/73 整文件
42，24/61/65 FsUnsupported（SA run 无真文件 IO 查证见
批8 fam-fs 节）。

批8 三族合并探针 871/871（真 SA check/run，含批1–7 回归
704；b8dyn-* 55 + b8std-* 59 + b8fs-* 49 + 合并 b8m-* 4）。
合入抓跨族两处：VecDeque 方法被 Vec 路由抢（cont 分发序
前置）、std::io::Result 参数被 std 头分类抢成标量（io 分类
前置）。demos 整文件 OK 24→38/101，38 文件真 SA check 0、
run 全 42。下一墙 TraitGenericUnsupported 5、Item 4、
Use 4、BorrowContainer/Fs/Path 各 3。SA_BIN=~/workspace/
goals/goal/hidden_files/perf-bench-20270102/oc_main.exe
（本地 OCaml sa，非 BEAR sart，全链等价未宣称）。

批9 fam-traitgeneric（2027-01-03，demos TraitGeneric 墙）：
`trait Get<T>` 单标量类型参数（T 只准裸标量参数/返回形）、
单超 trait `trait B<T>: A<T>`（无参 `trait B: A` 同吃）、
`impl Get<i32> for W`（实参只准标量，签名按 T:=实参核对）、
bound 泛型 fn `fn take<T,G:Get<T>>(g:G)->T` 按具体 struct
特化（复用批8 impl Trait 特化，标量参数一字擦除，turbofish
与具体 impl 实参核对，未调用 dummy 特化查体）、
`impl Get<i32>`/`&dyn Get<i32>` 参数。超 trait 义务
（impl B 须有 impl A 且实参匹配）、超 trait 方法经
dyn/bound/`B::a(..)` 分发、默认体调超 trait 方法均吃。
demos 整文件（剥 `@rattle_compat;`）12_generic_trait/
60_generic_trait_default/66_supertrait_generic 真 SA
check 0、run 全 42。70/76 Span 切片形响亮拒
TraitGenericSliceUnsupported（`&[T]`/`&mut [T]` 切片槽形
未建模，登记 REJECTS.md 批9）。探针新增 b9tg-* 48 例
（20 run + 28 拒绝），翻转旧拒绝 3 例为 run
（b5-bound-generic/b5-bound-supertrait/b5-trait-generic）；
全 probe 919/919 真 SA check/run（含批1–8 回归 871）。
批9 fam-borrowcont 探针 930/930（真 SA check/run，含批1–8
回归 871；新增 b9bc-* 59 例，翻转 b6-vec-string-elem 为
run）。demos 13/79/82 整文件真 SA check 0、run 全 42。
SA_BIN=~/workspace/goals/goal/hidden_files/
perf-bench-20270102/oc_main.exe（本地 OCaml sa，非 BEAR
sart，全链等价未宣称）。
批9 fam-itemuse 探针 946/946（真 SA check/run，含批1–8
回归 871；新增 b9iu-* 75 例）。demos 整文件（含
@rattle_compat; 头，不再剥）真 SA run 42：04_ghost_ensures、
30_union、53_shader_cap、28_atomic_mutex、
42_rc_arc_cell_refcell、74_simd_clamp_chain；
59_shader_no_cap_reject 预期拒 ShaderCapabilityUnsupported，
26_simd 本体 f32x8 v+v 拒 SimdFloat32ArithUnsupported
（f32 四则不舍入诚实拒，子集已通）。SA_BIN=~/workspace/
goals/goal/hidden_files/perf-bench-20270102/oc_main.exe
（本地 OCaml sa，非 BEAR sart，全链等价未宣称）。

批9 三族合并探针 1057/1057（真 SA check/run，含批1–8 回归
871；b9tg-* 48 + b9bc-* 59 + b9iu-* 75 + 合并 b9m-* 4）。
demos 整文件 OK 38→50/101，50 文件真 SA check 0、run 全 42。
下一墙 Fs/Path 各 3，ForIterator/Method/VecElem/Expected/
Attribute/TraitGenericSlice/TypeAlias 各 2。
SA_BIN=~/workspace/goals/goal/hidden_files/
perf-bench-20270102/oc_main.exe（本地 OCaml sa，非 BEAR
sart，全链等价未宣称，真实语料 bob/sq 未跑）。
批10 fam-const 探针 1147/1147（真 SA check/run，含批1–9 回归 1057；新增 b10c-* 90 例）。demo22 整文件 check 0 run 42。SA_BIN=~/workspace/goals/goal/hidden_files/perf-bench-20270102/oc_main.exe（本地 OCaml sa，非 BEAR sart，全链等价未宣称）。

批10 fam-cfg 探针 1112/1112（真 SA check/run，含批1–9 回归
1057；新增 b10a-* 55 例：32 run + 23 拒绝）。`#[cfg(any())]`
剔 item、`#[cfg(all())]` 留 item、三值 any/all/not（未知谓词
不猜、未决定 CfgUnsupported）、`cfg!` bool 字面量；
`#[unconfined]`/`#[total]`/`#[derive(Drop)]` 证明面擦除并
记录注释（Drop trait/顺序未建模，登记 REJECTS.md 批10 节）。
demos 93_attrs_cfg / 55_derive_drop_unconfined 整文件真 SA
check 0 run 42。SA_BIN=~/workspace/goals/goal/hidden_files/
perf-bench-20270102/oc_main.exe（本地 OCaml sa，非 BEAR
sart，全链等价未宣称）。

批11 fam-foriter 探针 1304/1304（真 SA check/run，含批1–10
回归 1244；新增 b11i-* 60 例：34 run + 26 拒绝）。demos
47_zip_enumerate_rev / 81_for_tuple_deref 剥
`@rattle_compat;` 整文件转写+expand+真 SA check 0、run 42。
SA_BIN=~/workspace/goals/goal/hidden_files/
perf-bench-20270102/oc_main.exe（本地 OCaml sa，非 BEAR
sart，全链等价未宣称）。
批11 fam-chunks 探针 1303/1303（真 SA check/run，含批1–10
回归 1244；新增 b11c-* 59 例）。demos 102/64 整文件
（剥 @rattle_compat;）真 SA check 0、run 全 42。
SA_BIN=~/workspace/goals/goal/hidden_files/
perf-bench-20270102/oc_main.exe（本地 OCaml sa，非 BEAR
sart，全链等价未宣称）。
批11 fam-getmut 探针 1304/1304（真 SA check/run，含批1–10
回归 1244；新增 b11g-* 60，翻转旧 get_mut 拒绝 2 例为
run）。demos 50/103 整文件 check 0 run 42。SA_BIN=~/workspace/
goals/goal/hidden_files/perf-bench-20270102/oc_main.exe
（本地 OCaml sa，非 BEAR sart，全链等价未宣称）。

批11 合并（2027-01-03）：三族串行合入 + b11m-* 跨族 3 例，
合并探针 1426/1426 真 SA check/run（基批10 1244；本地 OCaml
sa，非 BEAR sart，全链等价未宣称，bob/sq 未跑）。RattleDemos
整文件 OK 56->62/101，62 件全 check 0 / run 42（新增
47/81/102/64/50/103）。下一墙 Fs/Path 各 3（fs 无真 IO 诚实
不吃）。
批12 fam-vecarray 探针 1480/1480（真 SA check/run，含批1–11
回归 1426；新增 b12a-* 54，翻转 b5-vec-elem-type 为 run）。
demo15 整文件 check 0 run 42。SA_BIN=~/workspace/goals/goal/
hidden_files/perf-bench-20270102/oc_main.exe（本地 OCaml
sa，非 BEAR sart，全链等价未宣称）。

批12 fam-span（2027-01-03，trait 泛型切片返回，demos
70_span_atmut_iter/76_render_span_mut_writeback）：
`impl<T> Span<T> for Vec<T>`（及具体形 impl Span<i64> for
Vec<i64>）的 span/span_mut 经 get/get_mut 范围体 token 级
校验、调用点内联。let s=v.span(lo,hi) 快照切片绑定（下标/
len/contains/get/iter/enumerate/for、&[i64] 实参、表达式位
物化）；let g=v.span_mut(lo,hi) 真 &mut 别名绑定（下标读写/
复合写直达源槽，借用至末次使用，源直访/二次 span_mut/push
BorrowAliasUnsupported）；&mut [i64] 参数 ptr buffer+槽
locals+store-through 写回，实参四形（span_mut 调用/绑定、
&mut v[lo..hi]、get_mut 范围绑定、转发参数），同调用重叠
&mut 借用拒、异 Vec 双 span_mut 可。坏范围 trap（None 臂
panic 语义，空范围合法）。Vec builtin at/at_mut 读写子集
（demo70 未声明 trait 的 *v.at_mut(i)=e）。demos 70/76 整
文件（剥 @rattle_compat;）真 SA check 0、run 42。探针
b12s-* 63 例；翻转旧拒绝 3 例（b6-mut-slice-param、
b9tg-span-slice、b9tg-spanmut-slice）为 run。残余响亮拒
见 REJECTS 批12 段（参数位 &[T]、default 体、非 Vec impl、
dyn/bound span、span_mut 值逃逸等）。
批12 fam-span 探针 1489/1489 真 SA check/run（基批11 合并
1426；新增 b12s-* 63，翻转旧拒绝 3 例为 run）。RattleDemos
整文件 OK 62->64/101（新增 70/76），64 件全 check 0 /
run 42。下一墙 Fs/Path 各 3。SA_BIN=~/workspace/goals/
goal/hidden_files/perf-bench-20270102/oc_main.exe（本地
OCaml sa，非 BEAR sart，全链等价未宣称，bob/sq 未跑）。
批12 fam-mod 探针 1485/1485 真 SA check/run（含批1–11
回归 1426；新增 b12d-* 59 例：40 run + 19 拒绝）。
demo21_mod_inline 本体形整文件 check 0、run 42（12 指令）。
SA_BIN=~/workspace/goals/goal/hidden_files/
perf-bench-20270102/oc_main.exe（本地 OCaml sa，非 BEAR
sart，全链等价未宣称）。sa3 probe 同跑全过（展开器未改）。

批12 fam-matchrange（2027-01-03，demos 86_or_range_pattern /
87_struct_ref_pattern / 19_match_patterns 本体）：match 范围
模式 `4..=6`/`7..9`/`..=b`/`..b`/`a..`（端点 int/char/const/
enum 变体，空范围 MatchRangeEmptyUnsupported、全 `..` 响亮拒）、
范围 or 模式、match guard（绑定在作用域内、guard 假落下一臂、
guard 臂不算 catch-all/覆盖）、@ 绑定（`v@1..=100`/`v@42`/
`v@(1|2)`/`v@Some(x)`）、payload 子模式（`Some(42)`/
`Some(ref v)`/`Some(ref mut v)` 对 payload 变量 scrutinee
写回）、定长数组/tuple 解构模式（`[x,..,y]`，rest 绑定
MatchSliceRestUnsupported 响亮拒）、struct/tuple-struct 模式、
ref/ref mut 绑定（match 内与 let 解构 `let P{x:ref a,..}=p;*a`、
`let [ref mut x,..]=a`、`let Jn(ref a,b)=j`，别名字段/元素
place，批6 词法借用规则，ref mut+另一字段 ref 仍整 root
冲突响亮拒）。复杂臂整 match 降 done-flag if 链（源序、
首中胜、scrutinee 求值一次、guard 前置语句仅模式中时跑）；
纯臂保持 sa3 switch 降级。探针新增 b12r-* 60 例（44 run +
16 拒绝），翻转旧拒绝 3 例为 run（match-guard/
b10t-tuple-match-pat/b10t-ts-match-pat）；全 probe 1486/1486
真 SA check/run（含批1–11 回归 1426）。demos 整文件 OK
62→65/101，65 件全 check 0 / run 42（新增 19/86/87）。
SA_BIN=~/workspace/goals/goal/hidden_files/
perf-bench-20270102/oc_main.exe（本地 OCaml sa，非 BEAR
sart，全链等价未宣称）。

批12 合并（2027-01-03）：四族串行合入（vecarray→span→mod→
matchrange，三方合并解尾部/文档冲突）+ b12m-* 跨族 5 例
（mod×Vec<[..]>×范围模式、span_mut×guard、mod×&mut [i64]
参数、Vec<[..]> for×数组解构、at_mut×Vec<[..]>），合并
探针 1667/1667 真 SA check/run（基批11 1426 + b12a 54 +
b12s 63 + b12d 59 + b12r 60 + b12m 5；本地 OCaml sa，非
BEAR sart，全链等价未宣称，bob/sq 未跑）。RattleDemos
整文件 OK 62->69/101，69 件全 check 0 / run 42（新增
15/70/76/21/86/87/19）。下一墙 Fs/Path 各 3（fs 无真 IO
诚实不吃）、SliceElemType 2（&[u8]/&mut [u8]）。
