# rust2rattle（首批骨架 + 批2 cfg/属性/可见性 + 批3 宏面，2026-12-31）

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
（include_str/未知 env）。

## 已知差距（symplect3d 首墙普查，2026-12-31）

顶层 `src/*.rs` 51 文件逐个转换：首批 1 个整文件通过
（camera.rs），批2 后 5/51、含子目录 9/70，批3 后 5/51、10/70（新增 device/
lib/material/refraction/scenes/mod + soft_tissue 三件）。
首批首墙分类（每文件只记第一堵；批2 已清 cfg/属性/可见性
三类，余墙见各批）：

- parser 宏面：`write!`/`assert_eq!`/`debug_assert_eq!`/
  `unreachable!` 未知宏（~8 文件）——预扫描改写或 parser
  内建宏面扩展。
- trait 声明：默认方法/关联项解析失败（~6）——dyn Scene
  墙的前置。
- `pub(crate)`/`pub(super)` 可见性解析（~5）。
- 属性面：`#[repr]`/`#[non_exhaustive]` 未知属性（~4）。
- cfg 求值：`cfg(feature=...)`/`cfg(unix)`（~3）——按默认
  feature + unix 求值剥离是下一批。
- 未知 crate use：rayon（串行垫片待做）、pollster/wgpu
  （排除口径）、`symplect3d::` 自引用（bin 侧 crate 名映射）。
- 数值字面量下划线后缀 `1.0_f32`、闭包元组参数、
  `?Sized` 界、struct pattern `..`、`type _` 推断位、
  泛型关联调用等 parser 缺口（各 1-2）。
- 类型面丢失：usize/isize 仅 cast 站点按行恢复；参数/字段/
  返回位 usize 仍印 u64（探针已避开，主体转换前须补）；
  char→u32、String/&str 已区分（pstr）。
- `vec![...]` 被 parser 脱糖为块表达式（可编译，未回糖）；
  迭代器链/泛型单态化/dyn 分发是主体墙（见 CENSUS）。
