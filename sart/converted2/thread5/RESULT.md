# sart 第二轮 线程5/8 emit_builtins（2026-12-31）

帮助对象：我自己后端。结论：**emit_builtins 不是 13.5 万行代码，是
95.67% 的 asm 模板文本 + 5,557 行门控代码。第一批代表性 builtins 已转
rattle 并探针亲测通过（exit 42，15 项）；全部 1,148 个模板 run 已机械
抽成 rattle const 并整编通过（132,276 行，0.094s，exit 42），证明模板
部分可全量表驱动。剩余真手写量约 1,482 行代码（1.1%）。**

源：`sart-wt/lib/emit_asm.ml` 的 `emit_builtins` 9641..145492，共
**135,852 行 / 3,016,205B**（本地 sart-wt HEAD 9b40d6e，只读未改；
任务所述远端 cd20751 本地未核）。未 push，未碰 bob/sci。
产出只在本目录：`src/core.rt`（手写 468 行）+ `tools/gen_batch1.py`
机械抽模板组装 `src/app.rt`（1,467 行）；`python3 build.py` 复现。
rattle `--unproved`，std 走 rt-refactor-pilot `pre/*.rti` 预编译复用。

## 普查（tools/census.py，逐行词法分类）

| 类 | 行 | 占比 |
|---|---|---|
| raw 模板文本 `{|...|}` 内 | 129,973 | 95.67% |
| OCaml 代码 | 5,557 | 4.09% |
| 注释 | 306 | 0.23% |
| 空行 | 16 | 0.01% |

- 模板 run 1,148 个（中位 24 行，p90 152，最大 8,274；≥100 行 168 个），
  内容合计 2,783,070B；asm 标签 11,701 个，其中 `sa_` 入口 740 个；
  `# ----` 段头 23 个。
- 代码行形状（5,557 行）：`e {|` 开 1,051、`e "..."` 999、
  `e (Printf.sprintf` 347、`e (concat 等)` 197、`if ... then begin` 711、
  `if ... then e` 单行 33、`end/begin` 736 —— 这 4,074 行是 1:1 机械
  变换。余下 `let` 136、`if` 其他 122、`List/Array.iter` 64、helper
  调用 48、其他 1,112（含多行门条件续行与注释行）需手写/表设计。
- 门形状高度重复：`if declared "X" && not (defined "X") then begin`
  单形 527 处；`exists_undef {|NAMES|}` 43+5 处；`exists_declared` 9 处；
  `declared "X"` 共 1,008 次、`defined "X"` 652 次、`called` 仅 7 次。
- sprintf 354 处只有 `%s`(193)/`%d`(163) 两种动词，90 个不同格式串，
  头部是 `mov edx, %d`(29)、`je/jz/jl %s`(27/25/25) —— 全部可
  `format!` 机械替换，无浮点/宽度格式。
- `e "..."` 999 行只有 446 个不同串（`e "    ret"` 就 161 次）。
- 难段集中：无模板的纯代码段 ≥40 行只有 12 处共 748 行，最大是序言
  门控 9641..9803（163 行）；代码密度最高的 5k 块是 79641..84640
  （1,112 行代码，yaml 段）与 19641..24640（600 行）。其余大段
  （59641..64640、84641..89640、104641..114640 等）代码 ≤8 行/5k。
- 局部 helper 极少：`math1`/`math_hyp`（表驱动生成器原型）、
  `unix_names`、序言的 defined/declared/called/exists_* 与
  `emit_sigpipe_disposition`。`ref` 20、`:=` 18、Hashtbl 13、
  match 19、raise 0、Sys.getenv 0 —— 状态机比预想简单得多。

**可表驱动比例：(模板 129,973 + 机械代码 4,074) / 135,852 ≈ 98.7%。**
真手写约 1,482 行代码（1.1%）+ 306 行注释搬运。

## 第一批已转（代表全部重复模式，探针 15 项全过）

| 批 | 模式 | 源行 | 转法 |
|---|---|---|---|
| A | 门序言：declared/defined（runtime 规则）、exists_undef/declared 名单门、8 个前缀 any-gate、has_main/tui、undef 四门、thr_mode | 9641..9808 | `NameSets{declared,defined,runtime_mode,dynamic}` + `compute_gates` 一遍扫描，`let mut Gates` 累积，其余不可变 |
| B | 参数化模板 `emit_sigpipe_disposition`（%d） | 9828..9841 | `format!` + 抽取的尾模板 const |
| C | 大无条件静态 run `.Lsa_heap_alloc` | 9984..10737（754 行） | 生成器 verbatim 抽成 `r#"..."#` const，sha256 锚定 |
| D | exists_declared 门控 run + dynamic/declared/defined stub 三件套 | 11108..11273 | 门控 const + stub 名/目标双表循环 |
| E | math 家族：exp core 门、exp stub、math1 表 8 行、math_hyp 表 sinh/cosh、tanh、expm1 | 11632..11771（atan2/hypot 两块未含） | 表驱动 `math1_table()` + helper 帧函数 |
| F | exists_undef 门 + 逐名 defined 抑制 + 共享尾（hmac 三件套） | 67197..67219 | stub 三行表 + core const |

抽取模板合计正好 1,000 源行（12 个 const，`gen_batch1.py` 打印每块
源区间/字节/sha256 前缀）；`e` 在两边都是「文本+\n」，发出字节一致。
探针覆盖：门真值表正反例、tui_supported 不触发、runtime 模式
defined 恒假、sigpipe handler 0/1、大模板长度锚 18,837B、wide 门控
开/关/dynamic 抑制 stub、sinh-only 时 core+stub 且无 cosh、defined
sinh 时 core 在 stub 无、math1 八行全帧、hmac 门与全 defined 时零发出。
中途 3 错已修并留痕：main 须返 `u8`（i64 无 Termination）；探针阈值
写错；hmac 语义是「门为 any-undef、随后每个未 defined 的 stub 都发
（不管 declared 与否）」——转换忠实、探针期望已按源修正。

适配（非逐字等价）：Hashtbl/slice 集 → `&[&str]` 线性扫描（探针规模；
批量版保留哈希集，见下）；`remaining_any` 饱和计数丢弃（纯性能，
布尔等价）；`called_set` 惰性集、main/mmap sig 捕获未进第一批
（called 仅 7 处，后批补）；has_body 以 defined 集近似。

## 全量模板缩放验证（tools/gen_all_templates.py）

全部 1,148 个 raw run 抽成 const（`src/all_templates.rt` 132,276 行 /
2.87MB，含 `"#` 或以 `"` 结尾的块自动升 `r##"..."##`）：
**rattle 整编 rc=0、0.094s、运行 exit 42、二进制 63,344B**。
即 95.67% 的行数已证明可机械全量转换且编译不爆；剩下的只是把
1,051 个 `e {|` 调用点与门条件按序接回 const（顺序即语义，表必须
是有序表，禁止哈希迭代序）。

## 批量转换方案

1. **生成器扩到全量**（`gen_batch1.py` 的泛化）：逐行变换器按形状分派
   ——P1 `e {|...|}`→`e(buf, Tnnnn)`（const 表另文件）、P2 `e "..."`→
   同形、P3 `e (sprintf "%d/%s")`→`e(buf,&format!(...))`、P4
   `if declared&&!defined then begin/end`→`if declared(ns,"X") &&
   !defined(ns,"X") { }`、P5 exists_undef/declared 名单原样保留字符串、
   P6 `name ^ ":"`→`format!("{}:",name)`、P7 List.iter e 表→表循环、
   P8 其余 1,482 行进人工队列（12 个难段优先）。
2. **分批单位**：按 5k 块/段头切 27 批，代码稀的块（≤60 行代码）可
   5 块并一批；代码密的 79641..84640、19641..24640、44641..49640、
   9641..19640 单独成批。估 **6–8 个生成器批次**清完机械部分，
   人工队列约 1,482 行按难段清单逐段手转。
3. **每批门禁**：①模板 sha 清单与源逐块比对；②门真值探针（每批新增
   门的正反例）；③发出字节 oracle——同一 declared/defined 集下与
   OCaml 原版 `emit_builtins` 输出逐字节 diff（需在可写 checkout 构建
   原版取 oracle，本轮只读未做，是下一批第一件事）；④rattle 编译+
   探针 exit 42。未过 oracle 的批次不算转完。
4. **性能口径**：原版合并静态 run 是为省 frametable/启动（源注释
   9810）；rattle 侧 const 表 + `push_str` 同理保持合并，不要退回逐行
   调用。名字集批量版用哈希集（declared/defined 各一），exists_* 名单
   保持原字符串扫描，勿展开成 Vec 分配。

## 剩余估算

- 已转：模板 1,000 行 + 手写核心覆盖源约 650 行门控/表逻辑
  （序言+sigpipe+wide stub+math+hmac），探针亲测过。
- 已证明可机械全量：模板 129,973 行（全量整编过）。
- 待机械接线：代码 4,074 行（生成器 6–8 批）。
- 待手写：约 1,482 行代码 + called_set/main/mmap 捕获 + atan2/hypot
  等未含小块；难段 12 处 748 行是主战场。
- 未验：与 OCaml 原版的发出字节等价（oracle 未建）、带证明档、
  多 crate/.rti 拆分（本批单 crate，std .rti 已复用）、哈希集版门控
  性能。**不宣称 emit_builtins 已转完——完成度约 1.2% 行数亲测，
  98.7% 已定性为机械可转。**
