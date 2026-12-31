# rust2rattle（首批骨架 + 批2 cfg/属性/可见性 + 批3 宏面 + 批4 trait 声明 + 批5 首墙/rayon + 批6 泛型/let/闭包/复合赋值 + 批7 自引用use/数组长度/Box<dyn多界>/const泛型 + 批8 嵌套fn/static提升/const块/match模式残余 + 批8B fn指针类型/字符串续行/未初始化元组let/裸union + png/crc32垫片，2026-12-31）

Rust 源码 → Rattle `.rt` 源码转换器。设计见
`docs/rust2rattle-design.md`（OCaml 实现，复用 `lib/sla`
lexer/parser/AST，不动 SA，`&mut` 返回冻结，禁止证明）。
验收目标：symplect3d 转换产物用 `rattle --unproved` + 预编译
std `.rti` 编译运行，无 rustc。

## 第三方 crates 原则（用户裁定 2026-12-31）

**第三方 crates 尽量用 link，不重复造轮子**：走 C 原生库
`extern "C"`（单点 C shim + rattle imports → 系统 cc 链
image → `link --image`）或预编译 `.rti`，不手写垫片硬扛
等价。手写垫片只保留 link 收益为零/不可达且已审计等价
的面（glam 比特审计、rayon 串行语义、crc32fast 按构造
比特等价），逐项评估登记在
`docs/rust2rattle-thirdparty-link.md`；png 已 link 系统
zlib（DEFLATE 单点，默认 Sub 过滤）。完全通才（任意
crate 自动 link/转换）才开源建独立仓库，未达不建。
全程禁止安装/使用 rustc（含对照），禁止证明。

## 用法

```bash
dune build lib/rust2rattle/rust2rattle.exe
./_build/default/lib/rust2rattle/rust2rattle.exe <in.rs> -o <out.rt>
# --dump-decls 只打印解析出的声明面（parser 丢失面探针）
# --quiet 不打印 note（剥离/映射登记）
```

不支持构造响亮报错 `file:line:col` 并 exit 1，绝不静默丢弃；
每次剥离/映射都以 `note:` 登记到 stderr。

## 管线

1. **预扫描**（`r2r_convert.ml`）：回收 SLA parser 记录后跳过
   的面——`use` 行、`mod name;` 声明、`#[derive(...)]`、
   顶层/字段 `pub`、`impl Trait for Type` 头、`as usize/isize`
   cast 站点（AST prim 类型擦除 usize→u64）；逐项登记。
   未知外部 crate 的 `use`（rayon/png/crc32fast/wgpu…）响亮
   报错——垫片未到之前不假装支持。文件内子模块的相对
   `use bsdf::...` 按本地 mod 名放行。
   **cfg 求值（批2）**：验收口径 = 默认 feature（Cargo 无
   default；`wgpu`/`adult-motion` 关）+ unix/x86_64/gnu +
   release（`debug_assertions` 关）+ 非 test/doctest。
   `#[cfg(...)]`（含 all/any/not、feature/target_*）对
   项/语句/字段/结构体初始化字段/let/块/尾表达式求值：
   真保留、假整项剥离（保行号）；`cfg_attr` 同理；
   `cfg!(...)` 折叠为布尔字面量（macro_rules 内 `$` 形
   留给宏展开）。未知 cfg 名/键/feature 响亮报错，绝不
   静默按 false 丢代码。
   **属性（批2）**：derive/repr（C/transparent/align/packed/
   整数判别形，未知参数响亮拒）/non_exhaustive/inline/
   cold/track_caller/must_use/default/allow 等登记后由
   打印器原样重发（Rattle 全收，实测）；枚举显式判别值
   一并重发（`repr(u8)` + `v as u8` 语义）；doc/rustfmt::skip
   剥离登记；未知属性响亮报错。**可见性（批2）**：
   `pub(crate)`/`pub(super)`/`pub(in path)` 对 fn/类型/
   const/type/trait/字段/use/mod 登记原样重发，不拓宽
   为 `pub`；`const fn` 同理登记重发。
   **宏面（批3）**：parser 不知或脱糖丢消息的宏
   （write!/writeln!/assert!/assert_eq!/assert_ne!/
   debug_assert!/debug_assert_eq!/debug_assert_ne!/panic!/
   todo!/unimplemented!/unreachable!/format_args!）预扫描
   改名为 `__r2r_<name>` 占位调用，打印器原样恢复
   `<name>!(...)`（Rattle 全原生支持，实测）；format!/
   print!/println!/eprint!/eprintln! 走 parser 已知面
   （捕获式格式串 `{axis}` 保真，命名参 `x = 1` 形
   parser 响亮拒、语料无此形）；vec! 脱糖块打印为裸块
   （重复形 `vec![e; n]` 脱糖为逐个 push，e 重复求值，
   Copy/None 形无差）；matches!/concat! parser 脱糖/
   折叠；macro_rules! 定义与调用 parser 展开（any!/
   check!/json_from_display!），跨文件 any! 注入
   math::any 的 x86_64 定义（mask.any()）供展开，
   `pub(crate) use any;` 重导出剥离登记；thread_local!
   块原文提取提升到模块层（同名重复响亮拒）；
   env!/option_env! 按无 build.rs 口径折叠
   （CARGO_PKG_VERSION=0.5.0、GIT_* 的 option_env=None，
   未知变量响亮拒）；include_str!/include_bytes! 响亮拒
   （不内联文件，排除 feature 数据不进转换）。
   **trait/泛型（批4）**：trait 声明（超界 Send/Sync/Scene、
   关联类型带界 `type Cache: Default;`、关联常量、签名
   方法与默认方法、泛型方法 + where Fn 界）从 parser 的
   `__BtTrait_` 标记 impl 还原；泛型参数表/where 子句/
   impl 头（泛型+trait+目标类型）/fn 返回与参数类型/
   let 类型标注原文登记重发（AST 擦除 `&'static str`→
   String、`Result<(),E>` 的 `()`→i64、路径类型末段等）；
   `impl Trait` 参数/返回（plain 形经 `__BtDyn_` 还原，
   带关联绑定/Fn 形占位类型原文重发）、`Box<dyn Trait>`/
   `&dyn Trait` 还原；`?Sized` 界剥离（Rattle 全 sized，
   拒绝 ?Sized，实测）；unit/tuple struct、mut 参数、
   元组字段 `.0`、范围值 `a..b`、Ok(()) 还原。
   **Drop 映射**：Rust 值默认可 drop，Rattle 要求显式
   Drop——struct/enum derive 自动补 `Drop`（Copy/已有
   Drop/手写 Drop impl 除外），泛型参数自动补 `Drop`
   界，`impl Trait`/`dyn Trait` 自动补 `+ Drop`。
   **首墙面（批5）**：整文 post-pass（blank 后扫描，
   字符串/注释/char 字面量不误伤）——数值下划线后缀
   `1.0_f32`/`28_u32` 规范化、整数后缀打印去重
   （`1i32` 不再印 `1i32i32`）；`select` 保留字改名
   `__r2r_select` 打印还原（语料 29 处）；`type _`
   推断位（`Vec<_>`/`collect::<Vec<_>>()`/`Ok::<_, E>`/
   `None::<T>`）占位类型回收；闭包引用元组参数
   `|&(a, b)|`、重复 `_` 参数、元组模式尾 `..`；
   struct/enum 模式 `..` 按文件内声明字段展开
   （`Enum::Variant` 限定消歧，打印补野卡字段）；
   usize/isize 全部类型位占位回收（字段/参数/返回/
   let/const/泛型实参，见 shims/USIZE-ISIZE.md）；
   元组字面量登记打印 `(a, b)`、元组解构 `.0`/`.1`、
   方法 turbofish demangle（`collect::<Vec<_>>()`）；
   const 不可求值（关联调用初始化）按 parser 报错点名
   重试、原文捕获重发（glam 构造器改 const fn）；
   inline `mod name { ... }` 提取递归转换再包回
   （`pub(super) mod` 在模块文件内有效，crate 根
   rattle 拒 pub(super)，与 Rust 同）。
   **rayon 串行垫片（批5）**：`par_iter`/`par_iter_mut`/
   `into_par_iter`/`find_map_first` 改串行迭代形，
   `use rayon::prelude::*` 剥离登记，ThreadPool/
   Builder/install/current|max_num_threads 由
   `shims/rayon.rt` 骨架提供（普查 shims/RAYON-CENSUS.md；
   par_chunks 等不在面内响亮拒）。
   **泛型/关联调用（批6）**：匿名生命周期 `Formatter<'_>`
   占位删除（verbatim 参数类型重发）；`Fn(args) -> ret`
   界糖在泛型参数表内剥为裸 `Fn`（verbatim 泛型/where
   重发，fn 参数捕获跳过界内括号）；`impl<..> T where ..`
   where 子句删除（登记重发）；闭包返回类型
   `|| -> Result<..> { .. }` 登记删除、打印重发（推断
   需要）；const turbofish 实参 `walk::<true>`/
   `springs::<LANES>`/`Fbm2Batch::<4>::default()` 占位
   类型回收（自由/方法/关联三形，打印 demangle）；
   关联 turbofish 打印解码（`Vec::<i32>::new()` 的
   `Vec<p4>` 编码、`S::make::<i32>` 的 `make@i32`）；
   qualified path `<[f32]>::len` 改闭包、`<i32>::default()`
   /`<T as Trait>::m` 去尖括号；路径 trait 方法
   `__bt_dyn_fmt::Display_fmt` demangle 为 `fmt`。
   **let 模式（批6）**：无 else 的可反驳 let
   （`let Ok(()) = expr;`/`let Some(v) = expr;`/
   `let Err(e)`/`let None`）改 unwrap/unwrap_err/
   is_none 断言（内层 `&(a, b)` 剥引用层）；let-else
   panic/unreachable else 改 match 形（多 binder 元组
   回绑）；`let &S { .. }` 剥引用；or 模式
   `let (A(v) | B(v)) = expr;` 改 match。
   **闭包参数/复合赋值（批6）**：`|&&s|` 改名 temp +
   body 头 `let s = **temp;`，`|&&(a, b)|`/`|&[a, b]|`
   剥引用层；赋值作闭包体/match 臂表达式
   （`|v| *v /= scale`、`=> f *= f`、`|c| c.z = 0.0`）
   包块改语句形。
   **自引用 use（批7）**：bin 侧 `use symplect3d::render::Scene;`
   与路径 `symplect3d::gpu::Gpu` 的 crate 名映射为模块
   路径根 `crate::`（转换产物为单 crate）。
   **数组长度 const（批7）**：`[0; 3 * BLOCK]`/
   `[[u32; N]]`/`[f64; DEGREE + 1]`/`[points; OCTAVES]`
   长度表达式/跨模块 const/const 泛型改哨兵字面量
   （8192 向下，避开源码已有长度），打印恢复表达式；
   `vec![x; n]` 保留表达式（parser 脱糖 resize 循环）。
   **Box<dyn 多界>（批7）**：`Box<dyn T + Send>`/
   `Box<dyn T + 'a>`/`&(dyn Error + 'static)`/
   `&dyn Fn(..) -> T` 占位类型回收（verbatim + Drop
   重发）；`impl Into<String>` 等带泛型实参的
   impl Trait 同占位。
   **const 泛型类型实参（批7）**：`Batch<4>`/
   `Table<3, 65536>`/`Slow<N>` 类型位 const 实参占位
   回收（与批6 const turbofish 同登记）。
   **嵌套 fn/static 提升（批8）**：fn 体内嵌套 `fn`
   （含泛型/`#[inline]`/兄弟互调）提升到模块层改名
   `__r2rx_fn_<name>_<k>`，围合 fn 内调用位/值位引用
   同步改名，stub 声明（带简化泛型表）供 parser 认
   turbofish 调用、打印器跳过 stub，提升体递归转换
   （体内再嵌套/模式残余同管线）；引用 `Self` 的嵌套
   fn 响亮拒（提升丢 impl 上下文）。fn 内 `static`
   （含同名多处、`[const { OnceLock::new() }; N]`
   初始化）提升模块层改名 `__r2rx_static_<name>_<k>`
   原文重发，围合 fn 内引用改名；模块级 `static`
   同样原文提升——parser 此前静默丢弃模块 static，
   本批修复。static 原文不经转换（宏占位/impl Trait
   占位/`symplect3d::` 还原后重发，const 块保留，
   Rattle 原生收，thread_local 先例）。
   **const 块表达式（批8）**：`const { expr }` 剥
   `const` 留块（值位/结构体字段/const 声明）；数组
   重复 `[const { E }; N]`（字面量 N）展开为
   `[E, E, ...]`——const 重复逐元素求值（非 Copy
   元素正是其用途），普通重复只复制一份；提升
   static 内的 const 块原文保留。
   **match 模式残余（批8）**：引用 binder
   （`Some(&v)`/`&mut v`/`ref v`/`ref mut v`/
   `&(a, b)`）改名 temp + 臂体头解引用/取引用重绑，
   guard 内 binder 用法改写为提取表达式（render
   `Some(&offset) if ...` 形）；裸结构体模式
   （`S { x, y: 0, .. }`，含嵌套在元组/枚举内、
   重命名 binder、枚举/元组/切片/范围/or 字段子
   模式）改名 scrutinee binder，字段子模式变 guard
   条件 + 臂体头提取 let，字面量字段不合时落下一
   臂；if-let/while-let 同形（字段子模式带条件时
   响亮拒，无保 else 脱糖）。顶层结构体模式在
   place scrutinee（`match p`/`self.config` 等）上
   直接从 place 提取、模式替换 `_`，不逐臂 move
   整个 scrutinee（rattle move 检查拒）；引用
   scrutinee（`&S { .. }` 或 `&T` 参数 match
   ergonomics）字段 binder 按引用提取，ergonomics
   下枚举子模式响亮拒。
   **fn 指针类型（批8B）**：`fn(A) -> B` 类型位
   （字段/参数/闭包参数含 `fn(&Self, T)`/let 标注/
   type alias/泛型实参/嵌套/无返回/`for<'a> fn(..)`/
   `unsafe`/`extern "C"` 前缀）占位类型
   `__R2rFnTypeN` 回收，verbatim 重发（Rattle 原生
   收 fn 指针类型，实测）；关联 fn 值位
   `Self::scaled` 的 parser 一参闭包脱糖还原为裸
   路径（元数/闭包类型双错）。
   **字符串续行（批8B）**：普通/字节字符串
   `\<换行>` 续行按 Rust 语义 joining（换行 +
   次行前导空白不入串），保行号（删去的换行补在
   闭引号后）；raw string 不动。
   **未初始化元组 let（批8B）**：`let (a, b);`/
   `let (a, b): (T, U);`/嵌套/`mut` binder 展开为
   逐 binder 未初始化 `let mut`（元组赋值解构
   `(a, b) = f();` parser 本就收，打印 `.0`/`.1`；
   数组赋值保持 `[0]`）；非 binder 元素响亮拒。
   打印器补两漏：未初始化 let 不再印
   `__sla_uninit()`、切片表达式不再印
   `__str_slice(..)`（还原 `v[lo..hi]`）。
   **裸 `union` 标识符（批8B）**：`let union` +
   裸调用、字段声明/初始化/访问、shorthand、
   参数名改名 `__r2r_union`，打印器全位恢复
   （Rattle 收 `union`）；方法声明/调用、assoc
   路径 parser 本就收、不改；union 类型声明、
   无本地 binder 的裸调用（自由 fn 名 union）
   响亮拒。
   **路径形 impl Trait（批9A）**：`impl fmt::Display`
   参数/返回占位类型回收 + `+ Drop` 重发
   （main:213/proof:935；无 Drop 时 Rattle 拒丢弃
   该参数，实测）。
   **feature 检测垫片（批9A）**：`std::arch::
   is_x86_feature_detected!`/`is_aarch64_feature_
   detected!`（含 check! 式 macro_rules 体内
   `std::arch::$detected!`，machine:197）——Rattle
   std 无 arch 模块/此宏（实测），注入 macro_rules
   展开到运行时垫片读 `/proc/cpuinfo` flags
   （Linux 口径，flags 已被 OS 掩码；未知 feature
   名响亮 panic）。文件自带同名 macro 时不注入。
   **break 值臂/if-let 误改（批9A）**：match 臂
   `Ok(file) => break (temp, file),`（output:109）
   包块改语句形（`return 值,`/裸 break 本就通）；
   元组字面量登记补 `break (a, b)`/`=> (a, b)`
   前置形。let 模式改写此前误吃 `if let`/`while
   let`（丢条件 + `.unwrap()` 拼到后续语句，
   mesh:377 的真根因），现按前置词跳过，if-let
   元组尾 `..` 走既有 `, _)` 提取路。
   **推断切片元素（批9A）**：`&mut [_]`/`&[_]`/
   `<[_]>`/`[_; N]` 的 `_` 占位回收（render:1409）；
   `[_] =>` 一元数组模式不碰。
   **元组模式中段 `..`（批9A）**：`for ((at, lane),
   .., branch)`/`let (a, .., z)`（bvh:808）arity
   不在文本内，parser 见 dummy binder、打印器
   verbatim 重发原模式（Rattle 收中段 `..`，实测）；
   match 臂/if-let/闭包中段 `..` 仍响亮拒。
   组装阶段残差：loop 元组 break 值的 parser
   脱糖把 loop 值槽初始化为 `0`，Rattle 拒元组
   赋值（output 转换通、编译未通）；`vec![(a, b)]`
   元组登记同类启发式缺口（machine 的
   `vec![(name, detected)]`）。
   **批9B 墙面**：开区间 `for i in first..` 括号化
   （audio/layered，打印器还原开尾）；切片包含区间
   `v[lo..=hi]` 改 `v[lo..(hi) + 1]`（heightmap/
   sunset，hi=MAX 本就越界）；`??` 双 try 空格化、
   `expr?[i]`/`expr??[i]` 括号化 try 表达式
   （proof/json、envmap）；`let edge @ [a, b] = e;`
   拆两 let（layered，Copy 数组精确，非 Copy 会
   move 而非引用绑定——登记残差）、match 臂
   `c @ ('"' | '\\' | '/')` 改 binder + 等值 guard
   （json，char 字面量仍走既有 char→u32 残差）；
   闭包 `&&T` 参数类型占位回收（contact/sunset）、
   `&[x, y]: &[Vec4; 2]` 闭包参数（closure 参数表
   识别此前被类型内 `;` 误杀，portable simd）；
   嵌套 struct/enum/impl 提升（sea Wave、film
   Leave + impl Drop，stub 声明供 parser、合成
   AtomicUsize 去重、手工 Drop 不补 derive）；
   数组模式参数 `[a, b]: [usize; 2]` 的 fn 体此前
   被 hoist 段分类误判为普通块（cloth springs 嵌套
   fn 不提升的真根因）；`&'static [(f32, f32); N]`
   返回类型占位回收（material/tables）；fn 生命周期
   泛型 `fn row<'b>` 从 cleaned 剥离、verbatim 重发
   （film：parser 把同名参数比较 `row < self.rows`
   误读为泛型应用）；const 泛型花括号实参
   `Batch<{ Frame::OCT }>` 占位回收（snow_shore）；
   const 块语句 `const { assert!(..) };` 去尾分号
   （math）；导入泛型 fn 的 turbofish 调用
   `from_fn::<f32, 3, _>(..)` stub 声明（leaf）；
   fn 内浮点 const `1.0 / (1 << 27) as f32` 改 let
   （clouds，纯表达式等值）；模块 const 块 while+
   浮点算术按错误行定位包围 const 并 verbatim
   重试（shishi STATIONS）；闭包 `&mut _` 推断位
   占位（sunset）；unit 变体/Ordering/ErrorKind
   裸路径打印（此前印 `Ordering::Release()`）；
   元组访问登记排除浮点字面量 `9.0` 误登记；
   带生命周期元组结构体 verbatim 重发（Leave/
   OnTable 字段生命周期 AST 丢失）。
   **批9C 墙面**（main/proof/machine 最后 3 文件，
   66/70，剩排除面 4）：`let Err(e) = .. else { 发散 }`
   改 match 形（parser 只脱糖 Some/Ok/path ctor 的
   let-else，main:277；mut binder 保）；map/set 类型
   整形占位回收（parser 只收 `HashMap<str|i32, i32>`，
   proof:1072 `HashMap<_, _>`、main:610
   `HashMap<Target, PathBuf>`，含路径前缀 verbatim）；
   `env::var(` 路径段 `var` 保留字改名还原
   （machine:133）；`switch` 保留字 binder 全位改名
   还原（main:346 guard）；闭包重复 `_` 参数 offset
   修复（trim 后长度算偏移打在逗号上，`|qa, _, _|`
   proof:1142）；format 命名参数改位置参数
   （machine:465 `{w}x{h}`，占位序重排、保行数）；
   `for Trial { .. } in &trials` 结构体模式 temp +
   字段提取（machine:739，引用项按引用提取）；
   raw string `r#".."#` blank 修复（proof tests 的
   json raw string 使 cfg(test) 剥离少算一层花括号）；
   macro 生成 trait impl 登记（machine
   json_from_display! 展开的 From<bool/u32/u64/usize>
   无 head 行、AST 不可分 u64/usize，按调用实参逐个
   登记，打印器按 trait 名消费队列、head 形注销）；
   元组访问 `j1.0` 不再误判浮点；字符串 match 脱糖
   `str_eq(a, b)` 打印为 `a == b`（Rattle 无 str_eq）。
2. **解析**：`Sla_parser.parse_source`，rattle_compat 模式
   （同行前缀 `@rattle_compat; `，行号不变）。Rust
   `let mut` → AST `Let`，`let` → `Let_const`。
3. **打印**（`r2r_print.ml`）：AST → `.rt`。`let mut` 映射
   还原为 `.rt` 的 `let mut`/`let`；derive 从登记重发
   `#[derive(...)]`；trait impl 方法反 mangling
   （`__bt_dyn_Add_add` → `add`，`__slabob_assoc_Output` →
   `type Output = ...;`，marker 丢弃）；宏调用恢复 `!`
   （println!/format!/vec! 等已知面）；关联常量恢复裸路径
   （`Vec3::ZERO`）；struct-variant pattern 按声明恢复
   `{ w, h }` 形。

## glam 垫片（`shims/glam.rt`）

手写子集，零 vendoring：`Vec2`/`Vec3`/`DVec3`，构造
（new/splat/ZERO/ONE/X/Y/Z）、分量字段、四则（分量+标量，
含 `f32 * Vec3`）、Neg、复合赋值、dot/cross（Vec3/DVec3）、
length/length_squared/normalize/normalize_or_zero/distance/
lerp/abs/min/max/clamp/to_array、Vec2::extend、Vec3::truncate。
symplect3d 的 glam 是 `default-features=false + std`（x86_64
上 Vec4/Quat 仍走 SSE2，Vec2/Vec3/f64 标量）；垫片逐分量
f32/f64 运算，比特审计 8 项已做并修复（normalize 倒数乘、
dot 分组、sin_cos、Pixar any_orthonormal、inverse det 序、
Quat mul_vec3 展开、min/max/clamp NaN、is_normalized 2e-4），
见 `shims/GLAM-CENSUS.md` 与探针 probe80_glam_bits。
用法：垫片文件放进输出 crate 为 `glam.rt`，根文件声明
`pub mod glam;`，转换出的 `use glam::Vec3;` 即解析到垫片。

## png / crc32fast（`shims/png.rt` link zlib、`shims/crc32fast.rt`，批8B + link 路线）

普查见 `shims/PNG-CRC-CENSUS.md`，link 评估见
`docs/rust2rattle-thirdparty-link.md`：crc32fast 仅
`hash(&[u8]) -> u32` 一函数，手写 IEEE CRC-32 比特
等价（保留垫片，link 零收益）；png 纯编码 3 调用点
（Encoder/set_color/set_depth/set_filter/
set_source_srgb/write_header/write_chunk/
write_image_data/finish），枚举用元组变体适配转换
产物 `ColorType::Rgb()` 形。**IDAT 的 DEFLATE 本体
已 link 系统 zlib**（单点 C shim
`shims/png_zlib_shim.c`，level 1，默认过滤 Sub 与
png crate 默认同形；Adaptive/sub-byte/Indexed 响亮
拒，无 stored 回退）：像素/解码等价、体积约旧
stored 版一半，**与 png crate（fdeflate）不字节
等价、无原版参照不冒认 1:1**。用 png 的程序须走
imports → cc image（`-lz`）→ `link --image` 管线
（assemble.sh / run_probes.sh 已接），产物运行时
动态依赖 libz。组装方案见
`docs/rust2rattle-assembly.md`。

## 探针（`probes/`）

自写 `.rs` 探针 → 转换 → `rattle --unproved` + 预编译 std
`.rti` 编译运行 → 与 `.expected` 对拍：

```bash
RATTLE=<rattle 二进制> RATTLE_STD_PREBUILT=<预编译 std 目录> \
  sh lib/rust2rattle/probes/run_probes.sh
```

首批 5/5：01 基础（struct/enum/impl/Add/let mut/循环/match）、
02 glam 垫片、03 String/format!/Vec/Option/Result/`?`、
04 不支持 crate 响亮报错（负探针）、05 cfg(test) 剥离 +
derive 登记 + type alias + const。批2：20 cfg 求值/属性
重发/pub(crate)/const fn、21 cfg 项/字段/let/块/尾表达式
剥离；负探针 `reject20-23`（未知 cfg/feature/属性/repr
参数）+ pub(super)/pub(in) 仅转换校验走
`probes/run_reject_probes.sh`。批3：22 宏面全形、
23 thread_local/env/any 注入；负探针 reject24-25
（include_str/未知 env）。批4：24 trait 全形（超界/
关联类型/泛型默认方法/impl Trait/?Sized/dyn）、
25 unit/tuple struct/From impl/关联常量/mut 参数。
批5：26 数值后缀/select、27 usize/isize 类型位
（wall 转正）、28 type _/闭包/模式 `..`、29 const
原文/inline mod、30 rayon 串行面。批6：31 泛型/关联调用/let 模式/
闭包参数模式/复合赋值表达式。批7：32 自引用 use/
数组长度/Box<dyn 多界>/const 泛型类型实参。批8：33
嵌套 fn/static 提升/const 块/match 模式残余。批8B：40
fn 指针类型/字符串续行/未初始化元组 let/裸 union、
41 png/crc32 垫片（direct .rt，link 管线）、
81 png link 形（Sub 默认/zlib 头/BTYPE/Adaptive 响亮拒）；
负探针 reject26-27
（union 声明/无 binder 裸 union）。批9A：50 路径形
impl Trait/feature 检测垫片/break 值臂/if-let 元组
尾 `..`/`&mut [_]`/元组模式中段 `..`。批9B：60
开区间 for/包含切片/?? 与 ?[/@ 模式/闭包 && 类型
与数组模式参数/嵌套 struct+impl/&'static 元组数组
返回/生命周期泛型方法/const 泛型花括号/const 块
语句/导入 turbofish/浮点 const/const 块 while/
&mut _ 推断。批9C：70 Err let-else/map 类型/
env::var/switch/重复 _ 闭包/format 命名参数/
for 结构体模式/raw string cfg 剥离/macro From impl。
探针 27/27 + 负探针 9/9（2026-12-31，批9C 口径，
rattle --unproved + 预编译 std .rti 全对拍）。

## 已知差距（symplect3d 首墙普查，2026-12-31）

顶层 `src/*.rs` 51 文件逐个转换：首批 1/51，批2 后
5/51、9/70，批3/4 后 5/51、10/70，批5 后 14/51、
20/70，批6 后 27/51、33/70，批7 后 30/51、36/70，
批8A 后 38/70，批8B 后 34/51、42/70，批9A+9B 后
63/70，**批9C 后 66/70**（剩排除面 4：gpu
pollster/wgpu、gpu/render include_str、soft_tissue
include_bytes/test 文件）。每文件只记
第一堵墙；批8 清掉的类：嵌套 fn 项、fn 内/模块
static、const 块、match 引用/结构体模式残余、fn
指针类型、字符串续行、未初始化元组 let、裸
`union`。proof 越过字符串续行墙后停在 935 路径形，
bvh 越过元组 let 墙后停在元组模式中段 `..`
（`for ((at, lane), .., branch)`，arity 文本不可知）。

转换面已清（66/70，排除面 4 如上）；剩余是组装期
编译面（转换 OK ≠ rattle 能编，见
`docs/rust2rattle-assembly.md` §4/§5）：std 面差异
（PoisonError/Mutex poison、&'static str 字段擦除）、
RangeFrom zip、Ok(()) 印 Ok(0)、字节串印 &str、
元组数组字面量登记启发式（`[(a, 1), (b, 2)]` 第二
元组印数组形）等，逐个在组装时修。
类型面残差：char→u32；元组字面量登记是启发式
（字段值位 `x: (1, 2)` 不登记）；模式重命名 binder
（`x: a`）映射丢失。`vec![...]` 脱糖块未回糖；
迭代器链/泛型单态化/dyn 分发是主体墙（见 CENSUS）。
