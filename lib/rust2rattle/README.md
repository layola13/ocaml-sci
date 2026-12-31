# rust2rattle（首批骨架 + 批2 cfg/属性/可见性 + 批3 宏面 + 批4 trait 声明 + 批5 首墙/rayon + 批6 泛型/let/闭包/复合赋值 + 批7 自引用use/数组长度/Box<dyn多界>/const泛型，2026-12-31）

Rust 源码 → Rattle `.rt` 源码转换器。设计见
`docs/rust2rattle-design.md`（OCaml 实现，复用 `lib/sla`
lexer/parser/AST，不动 SA，`&mut` 返回冻结，禁止证明）。
验收目标：symplect3d 转换产物用 `rattle --unproved` + 预编译
std `.rti` 编译运行，无 rustc。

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
symplect3d 的 glam 是 `default-features=false + std` 标量路，
垫片逐分量 f32/f64 运算同形；与 glam 标量公式的比特等价
审计（如 normalize 除法 vs 倒数乘）是后续批次。
用法：垫片文件放进输出 crate 为 `glam.rt`，根文件声明
`pub mod glam;`，转换出的 `use glam::Vec3;` 即解析到垫片。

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
数组长度/Box<dyn 多界>/const 泛型类型实参。
探针 21/21 + 负探针 7/7（2026-12-31）。

## 已知差距（symplect3d 首墙普查，2026-12-31）

顶层 `src/*.rs` 51 文件逐个转换：首批 1/51，批2 后
5/51、9/70，批3/4 后 5/51、10/70，批5 后 14/51、
20/70，批6 后 27/51、33/70，**批7 后 30/51、36/70**
（新增 color/field/subsurface，envmap/main/proof
越过自引用 use 与 impl Into 墙）。每文件只记第一堵
墙；批7 清掉的类：`symplect3d::` 自引用 use/路径、
数组长度 const 表达式/跨模块 const、`Box<dyn .. + ..>`
多界、const 泛型类型实参、`impl Into<String>`。

剩余首墙（34 文件，按类）：嵌套 fn 项（cloth/
layered/bsdf/yarn 4）、fn 内 static（foam/tables/
clouds 3）、fn 类型字段/参数（asmr/bsdf）、match
或/结构体/引用模式（output/mesh/render 3）、元组
赋值解构语句（bvh）、union（post）、const 块表达式
（sunset/math/snow_shore 3）、字符串转义（fluid/
proof 2）、其余各 1（audio 块尾、contact `&&` 类型、
envmap `?.`、film `self` 类型、heightmap 赋值形、
leaf turbofish 形、machine 未知宏、main 路径形、
portable 内联 mod 闭包数组参数、json `??`、sea
结构体表达式、shishi const 求值）+ 排除面
（pollster/wgpu、include_str/bytes、test 文件）。
类型面残差：char→u32；元组字面量登记是启发式
（字段值位 `x: (1, 2)` 不登记）；模式重命名 binder
（`x: a`）映射丢失。`vec![...]` 脱糖块未回糖；
迭代器链/泛型单态化/dyn 分发是主体墙（见 CENSUS）。
