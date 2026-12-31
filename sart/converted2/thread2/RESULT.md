# sart 第二轮 线程2/8 flattener 前半 — RESULT 2026-12-31

源（只读未改）：`sart-wt/sart/thread1/flattener.rt`（sart cd20751，4801 行）。
bob/sci 未编译未运行，例子全自写。未 push。

## 转完

- **前半界定：源行 1..2408**（类型 line/macro/ctx/line_buf + 全部顶层
  函数至 `classify_direct`；2409 起 intern/classify_fast 为后半）。
  顶层 80 个名字全有着落：函数逐个转（`is_ident_char`→`is_ident_char_b`
  避 util 同名、`_handle_line_ok`→`handle_line_ok`），全局
  resolve_cache/sidecar 两表→`Mutex` 静态，ident 两表→谓词函数，
  def_gate_cache→每调用重算 gate（判定不变、仅 perf）。
- 产出 `flattener.rt` **2667 行**（89 个 pub fn，含 ctx_new/辅助），
  默认不可变 + **143 处 `let mut`**；前半源 ref/mutable/`:=`
  命中 56/30/60（全文件 86/28/98 口径含注释）逐处落为
  let mut / `&mut Ctx` 穿线 / Mutex 全局。`macro` 类型改名
  `MacroDef`（rattle 关键字），Body 字段 move/mut/fn→move_/mut_/fn_。
- 依赖（同目录，标注可替换）：`sa_types.rt`（第一轮完整转，拷贝）、
  `util.rt`（第一轮 thread5 转，剥 wrapper）、`syntax.rt`/`trap.rt`
  为本线程**桩**（只含前半触及的类型/OpKind 58 变体表/7 个 Trap
  变体；thread1 第二轮 syntax 已出、命名口径一致，整合时换真模块）。
- 语义保留要点亲测/对照：fold_defs 无注释跳过且末尾补分隔符、
  parse_call_rhs 扫描 esc 初值 true、cmpxchg ordering 校验、
  #def 优先级/重复异值、macro 重复同体放行、header fails/variadic/
  Exported_decl、classify 两路主要形状。
- 已知适配差异（文件头已注）：Trap 异常→panic；inst_buf/line_buf
  array→Vec；dir_mtime 秒粒度；字节串按 UTF-8 切片、`\xNN≥0x80`
  成 Latin-1 char 非原字节；float 解析走 Rust parse（无 hex-float）。

## 亲测

`python3 build.py main.rt bin/probe_flattener_front`（rattle+.rti
复用配方，--unproved）**rc=0、0 错误**；探针 `main.rt` 198 行
59 处断言（路径/import/forbidden/macro/#def/fold/value/header/
classify_assignment+direct 14 条指令形状）运行 **exit 42**，
二进制 339,792B。见 `compile.log`。
首跑 exit 1 定位为探针期望错（fold 注释内也折+尾分隔符，
与 OCaml 一致），改期望后全过——非转换 bug。

## 剩余

- 后半 **源行 2409..4801 共 2393 行未转**（49 个顶层名字）：
  intern_*、classify_fast（~395 行）、classify_line（~438 行）、
  subst/hygiene、prescan、emit_lines（~500 行）、flatten_lines/
  parse_file/dependency_*/parse_string。ctx 字段已全量预置
  （intern_buckets/fast_hit 等），后半可直接续写同一文件。
- syntax/trap 桩换真模块、与后半接通后需整文件差分（本轮探针
  为自写用例，非与 OCaml 版差分；trap/panic 路径未行使）。
