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


## 响亮拒绝

其余一切响亮命名拒绝（带行号，exit 2），不静默丢弃/近似。
登记见 REJECTS.md。借用/所有权、Drop、异常、cap、defcache sa3 本身不吃，由本转写器后续批次吃或在此响亮拒。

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
149/149、批5 合并探针 376/376（真 SA check/run，含批1–4 回归）。SA 口径为本地 OCaml
sa-baseline-ffd5d860（非 BEAR sart sa-cold，全链等价未宣称，
真实语料 bob/sq 未跑，验收语料与比法待与 BEAR 定）。
