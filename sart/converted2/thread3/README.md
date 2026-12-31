# sart 第二轮 线程3/8 referee（2026-12-31）

源（只读，未改）：`sart-wt/sart/thread2/referee.rt` 2193 行（逐字
lib/referee.ml 2188 行 + 5 行骨架头）。bob/sci 未编译未运行。未 push。
配方：rattle build + std `.rti` 预编译复用（rt-refactor-pilot bench.py
reuse 口径，同第一轮），`python3 build.py` 组装 `parts/*.rtfrag` →
`src/app.rt`（4393 行）编译并跑探针。

## 结果：referee 全量转写，编译 0 错误，探针 8/8 exit 42，负例 9/9 trap

- 转写覆盖：源 91 个顶层 let 中 86 个有对应物（函数同名、常量/全局
  ref 改 UPPER_SNAKE）；缺 5 个是刻意折叠的 `zero_row_val`（Row 是
  Copy 值，zero_row() 直接构造）与 `empty_locks/atomics/children/
  taken` 共享空表哨兵（owned HashMap 克隆即拷贝，见下）。4 个类型
  row/state/fctx/join_result 全转（Row/State/Fctx/JoinResult）。
  process_inst 全部 40 个 Body 变体臂、join_states、collect_setup、
  verify_func（worklist heap 顺序逐字复刻）、precheck_calls、verify
  （fn-size guard + profile）都在内，无删减子集。
- referee 转写本体 parts/09–13 共 2808 行（展开式 match/显式 Option
  故比原文长）。
- 接已转模块：sa_types/util/trap/capability 直接复用第一轮 thread5
  已编译通过的分片（parts/01–06，逐字拷贝，capability 的 MASK_*
  即 referee 的 Cap.mask_*，trap 63 变体全表）。
- 探针（parts/14，自写用例，非与 OCaml 差分）：alloc/release、
  borrow 视图 store 升级、分支 join、已知 callee move 参数 +
  sys_* 未声明调用、fallible extern + `?`、@const borrow/load、
  take 槽位 store 回填、loop 回边。8 checks 0 fails exit 42，
  二进制 467,648B，构建 wall ~0.1–0.3s（--unproved，无证明覆盖）。
- 负例（PROBE_CASE=<name> ./bin/probe_referee，见 negative.log）：
  double_release→UseAfterMove、leak→MemoryLeak、
  unknown_callee→CapabilityMismatch、borrow_conflict→BorrowConflict、
  duplicate_label→DuplicateLabel、fallthrough→FallthroughForbidden、
  phi_conflict→PhiStateConflict、fn_size→FnSizeLimitExceeded、
  taken_twice→UseAfterMove，9/9 以 rc=132 trap 且 trap 名/文案正确。

## stub（明确标注，未冒认）

1. **syntax stub**（parts/07，312 行）：syntax.ml 未转（其他线程）。
   只带 referee 引用的类型形状（Param/FuncSig/Value/CallArg/OpKind
   全表/Body 全 40 变体/Instruction/ConstDecl/Module，字段名不变，
   仅 `move/mut/fn` 是 rattle 关键字改 `move_/mut_/fn_`）与 helper
   （is_ffi_wrapper/is_extern/is_export_decl/is_test/has_body/
   write_header/value_text/is_terminator/fails_mask_*）。
   find_sig/find_const/func_range 是线性扫描（首定义胜出与
   module_indexes 缓存结果一致，无缓存）；inst_kind/op_kind
   name/tag/parse 表、kind_tag 未带（referee 不用）。真 syntax
   到位后整模块替换。
2. **cap_contract stub**（parts/08）：cap_contract.ml（1422 行，
   FS/NET 契约默认开）未转，`check` 是 no-op——**契约在本子集
   不执行**，是正确性缺口不是通过。referee 只在 verify 入口
   调一次，接入点已留。

## 语义映射（默认不可变 + let mut）

- IntMap/IntSet→BTreeMap/BTreeSet（升序迭代保留，leak 名单顺序
  与 OCaml cons+rev 一致，register 字段取升序末位=OCaml List.hd）；
  Hashtbl→HashMap；list→Vec；option→Option。
- 全局 ref（prof/stats/timers/fn_size_*）→ Mutex 静态（rattle 无
  static mut）；局部 ref→let mut；mutable 字段→&mut State。
- 可选/标签参数：fail 的 ?reg/?hint/?expected/?actual→显式 Option；
  bind 的 11 个可选参数→BindOpts 结构 + bind_opts() 默认值。
- COW 共享侧表：owned HashMap 克隆即深拷贝，ensure_owned 只清
  shared 标志（标志协议保留）；可观察语义等价，克隆成本高于
  OCaml 共享版（性能差异，未测）。
- verify_func 状态别名：OCaml in_chain 原地处理、propagate ~move
  传同一对象；rattle 侧用 arena Vec<State> + 索引复刻别名
  （同索引=别名，clone=新条目），块处理顺序不变。join 时对
  b 侧取快照克隆避借用冲突（join 只读 b，可观察等价）。
- Fctx 拥有克隆的 Module/FuncSig，callees 每函数克隆一份
  （OCaml 共享不可变记录；语义等价，拷贝成本未测）。
- Trap_exn 异常→panic（rc=132，panic 不带消息）；fail 路径先
  eprintln 人读报告再 panic，诊断可观察但不可捕获——与 OCaml
  可捕获异常不等价。
- Unix.gettimeofday→SystemTime，Sys.getenv_opt→env::var_os，
  Printf.sprintf/eprintf→format!/eprintln，synth 缓存键
  Bytes→String（含 NUL 分隔，键内容等价）。
- collect_setup 的 jump_targets/alloc_sites 按 OCaml cons 列表
  顺序（逆遭遇序）返回，unknown-label 扫描按遭遇序，trap
  优先级与原文一致。

## 剩余 / 未证

1. syntax 真模块、cap_contract 真 check 接入后复验（见 stub）。
2. 探针是自写 8 正例 + 9 负例，未与 OCaml referee 做差分；
   大函数/真实 SA 输入未测，克隆成本（COW→深拷贝、Fctx 克隆）
   对编译速度的影响未测。
3. --unproved 档；带证明档未测。单 crate 内联，未生成 referee
   自有 .rti（std .rti 已复用）。
4. ordering_strength/canon_base_id/row_of 等源函数已转但本子集
   内无调用者（与源一致，源内同样少用），保留待下游。
