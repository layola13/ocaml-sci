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
   顶层 const。derive/cfg 属性仍拒。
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
3. 嵌套容器本批不吃：Vec<Vec<i64>>/Vec<struct>/Option<Vec<i64>>/
   Vec<Option<i64>> 响亮拒并登记 REJECTS.md。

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
