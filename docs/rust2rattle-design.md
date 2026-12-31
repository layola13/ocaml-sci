# rust2rattle 设计（2026-12-31）

分支：`rust2rattle`，基线 `xiaomao-sla` = `b783723`（epoch114）。
用户令：新建分支 rust2rattle，用 rattle 实现 rust2rattle 转换器，
验收 symplect3d 无 rustc、用 rattle + .rti 编译；若 OCaml 更好也可以。

## 结论：OCaml 实现转换器（默认更快落地）

验收只要求「symplect3d 转换后能被 rattle + .rti 编译」，
不要求转换器本身自举。按到验收的最短路径选语言：**OCaml**。

### 三条路线对比

| 路线 | 复用 | 新写 | 风险 | 到验收速度 |
|---|---|---|---|---|
| A. OCaml（选） | `lib/sla/` 全套：`sla_lexer`、`sla_parser`（`parse_source : string -> Sla_ast.program`）、`Sla_ast`、`sla_rattle_mod`、`sla_import`、`sla_const_eval`、rattle_compat 模式、dune/GHA 工具链 | Rust 语法缺口补齐、AST 变换 pass、`.rt` + `.rti` 打印器、CLI | 低：单未知量（转换语义），parser 已被 bob 整程序编译验证 | 最快 |
| B. Rattle 自举（转换器本身 .rt，rattle + .rti 编） | 几乎无：OCaml 侧十万行前端不可复用 | 在 .rt 里从零写 lexer/parser/AST/变换/打印器 + .rti 接口 | 高：双未知量（转换器 bug 与 rattle/.rti 工具链 bug 互相掩盖）；字符串密集的编译器工作对 Rattle stdlib/调试体验未经验证；proof/contract 摩擦（只能 --unproved） | 最慢 |
| C. 混合（OCaml 前端 + Rattle 后端，或反之） | 部分 | 两侧 + AST 序列化/IPC 边界 | 中高：边界成本换不到验收收益，验收不查转换器构成 | 慢于 A |

理由要点：

1. **输入侧已大半建成**。SLA 前端本就是 Rust 形语法 + rattle_compat
   兼容层：`let mut` 映射、macro_rules、const 求值、模块/import 加载、
   `&mut` 参数、Vec/Box/RefCell/dyn Fn 等均已落地，bob（35,667 行 .rt）
   整程序编译+冒烟已通。Rust 源码与该 parser 的距离，远小于从零写
   一个 Rust parser 的距离。
2. **OCaml 适合 AST 变换**：代数数据类型 + 穷尽模式匹配正是
   parse → transform → print 管线的主力形态；变换 pass 可逐个小步
   落地、逐墙推进（沿用 slabob 打法）。
3. **自举不产生验收价值**。B 路线证明的是「Rattle 能写编译器」，
   与「symplect3d 能编」是两个目标；把前者压在后者前面只会推迟验收。
   若日后要自举，作为验收后的独立阶段（phase 2）再评估，届时已有
   A 的变换语义与金标测试可对照重写。
4. **工具链现成**：dune build、GHA 全量、子集/二分本地验证的既有
   纪律直接适用；SA 编译器不动，`&mut` 返回冻结等既有口径不变。

## 转换管线

```
symplect3d Rust 源码 (.rs, Cargo 工程)
  │  ① 普查 census：文件/行数/依赖/语法特征清单（先量后做，不猜）
  ▼
  ② Lex/Parse：复用 Sla_lexer + Sla_parser（rattle_compat 语义面）
     Rust 独有语法（显式 lifetime、where 子句、impl Trait、async、
     derive/属性、cfg、use 路径形态等）逐墙补齐；
     不支持的构造响亮报错（文件:行），绝不静默丢弃。
  ▼
  ③ AST：复用 Sla_ast.program；Rust-only 注记（lifetime、where、
     属性）进 side table，打印期丢弃或改写，不污染主 AST。
  ▼
  ④ 变换 pass（各自独立、可测）：
     - 路径/use 解析 → Rattle 模块形态（对齐 sla_rattle_mod / sla_import）
     - let / let mut 语义映射（与 compat 层既有映射一致）
     - & / &mut：参数侧直通；&mut 返回按冻结口径处理
       （compat 降级 warning 仅限源自 &mut self 的既有例外）
     - String / &str / Vec / 数组 / 切片、Option / Result / `?`
     - match / 枚举载荷 / 泛型（单态化提示或原样保留，按 rattle 形）
     - derive → 手写等价 impl（按 symplect3d 实际用到的 derive 清单）
     - macro_rules 展开（复用 parser 既有宏面）；过程宏不支持则响亮报错
     - 数值类型逐项对齐（i128/u128/f32/f64 等，不静默截断）
  ▼
  ⑤ 打印：.rt 源码 + .rti 接口（公开 API 签名面）
  ▼
  ⑥ 验收编译：rattle + .rti（--unproved，不查证明），全程无 rustc
```

落点：新库 `lib/rust2rattle/`（依赖 `sla` 库），CLI 子命令挂
`sla_cli` 或独立可执行文件（二选一，施工时按 sla_cli 形态定）；
不改 SA、不改 SLA 原生语义面，compat 拓宽仍守 `is_rattle_compat` 门。

## 验收路径

1. **普查先行**：symplect3d 的文件数/行数/外部依赖/语法特征清单
   落盘，未知项标未知，不预设规模。
2. **分拆验证**：先把 symplect3d 用到的 Rust 语法拆成小 demo 逐个
   转换+rattle 编译（沿用 RattleDemos 打法），再整包转换。
3. **整包验收**：`rust2rattle symplect3d/ → out/*.rt + out/*.rti`，
   随后仅用 rattle + .rti 编译通过（--unproved），无 rustc 参与。
4. **运行冒烟**：转换产物跑 symplect3d 的示例/数值核检查，exit 0；
   开发期可用 rustc 原版作数值差分 oracle（oracle 不进验收链）。
5. **回归**：转换金标（输入 .rs → 期望 .rt）进测试子集；全量进 GHA，
   本地子集/二分，沿用既有测试纪律。

## 与 SLA 前端的复用点（基线 b783723 实测）

- `lib/sla/sla_lexer.ml`：词法层，Rust token 面补齐点。
- `lib/sla/sla_parser.ml` + `.mli`：`parse_source` / `parse_program` /
  `scan_type_surface` / `macro_def_tokens` / `register_const_items`
  —— 多文件工程的种子面（type surface、宏、const）现成。
- `lib/sla/sla_ast.ml`：目标 AST，变换 pass 的工作面。
- `lib/sla/sla_rattle_mod.ml`、`sla_import.ml`：模块/use 形态对齐。
- `lib/sla/sla_const_eval.ml`：const 表达式求值。
- `lib/sla/sla_error.ml`：`is_rattle_compat` 门，compat 降级 warning
  （文件:行，默认开）沿用。
- `lib/sla/sla_frontend.mli`：`compile_to_sa` 等入口是 SLA 侧的；
  rust2rattle 只借前端（lex/parse/AST），不走 lowering 到 SA，
  产物是 .rt/.rti 源码而非 SA。

## 非目标（本阶段）

- 转换器自举（.rt 写转换器）：验收后另议。
- 通用 Rust 全语法：只覆盖 symplect3d 实际用到的面，缺口逐墙补、
  不支持响亮报错；不预先为假想语法付费。
- proof/contract 验证：--unproved，禁止查证明（既有口径）。
- SAB、SA 编译器改动：不动。
