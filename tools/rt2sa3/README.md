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

## 响亮拒绝

其余一切响亮命名拒绝（带行号，exit 2），不静默丢弃/近似。
登记见 REJECTS.md。借用/所有权、Drop、异常、cap、defcache、
泛型单态化 sa3 本身不吃，由本转写器后续批次吃或在此响亮拒。

## 复跑

```sh
SA_BIN=/path/to/sa python3 tools/sa3/probe.py      # sa3 探针 50/50
SA_BIN=/path/to/sa python3 tools/rt2sa3/probe.py   # 本转写器探针
python3 tools/rt2sa3/rt2sa3.py in.rt > out.sa3
```

无 SA_BIN 时探针只验转写+展开并如实标注 expand-only，运行值
未验。

2027-01-02 小猫复跑记录：批1 sa3 probe 50/50、rt2sa3 probe
15/15；批2 合并探针 73/73（真 SA check/run），各族探针真 SA
回归（短路/struct/enum/match/loop-for/cast 全绿，借用 78/83、
泛型 77/79，余例为已吃族的旧期望）。SA 口径为本地 OCaml
sa-baseline-ffd5d860（非 BEAR sart sa-cold，全链等价未宣称，
真实语料 bob/sq 未跑，验收语料与比法待与 BEAR 定）。
