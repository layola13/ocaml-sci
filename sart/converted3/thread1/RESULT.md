# sart 第三轮 线程1/8 flattener 后半 — RESULT 2026-12-31

源（只读未改）：`sart-wt/sart/thread1/flattener.rt` 后半行 2409..4801
共 **2393 行全转，剩余 0 行**。bob/sci 未碰。未 push，产出只在本目录。

## 转完

- 后半 50/50 顶层名字全有着落（脚本逐名核对 missing=[]，含
  `find_assignment` 与 `prescan`→`Prescan` 类型）：intern_*、
  cf_* 辅助、classify_fast（~395 行）、classify_line（~438 行）、
  subst/hygiene、target/prescan/materialize、emit_lines（~500 行，
  REP/IF/EXPAND 全 builtin：LINE!/COLUMN!/FILE!/MODULE_PATH!/ENV!/
  OPTION_ENV!/INCLUDE!/INCLUDE_STR!/INCLUDE_BYTES! + 宏展开）、
  flatten_lines/parse_file/dependency_manifest/dependency_closure/
  parse_string/parse_call_args_text。
- 产出 `flattener.rt` **5618 行**（前半 2667 + 后半约 2939 行 +
  ctx intern 预置），默认不可变 + **316 处 `let mut`**（后半 171 处）。
  ctx 预置字段（intern_buckets/fast_hit 等）直接续用；
  `ctx_new` 的 intern_buckets 由空 Vec 改为 1024 桶（与源
  flatten ctx 的 `Array.make 1024 []` 一致，intern_slice 另有空桶兜底）。
- **接真 syntax**：`syntax.rt` 换成第二轮 thread1 真版（916 行），
  桩与真版字段/变体口径一致，唯一调用点改动
  `fails_kind_bits()` → `fails_kind_bits` 数组。前半探针在真 syntax
  下回归 exit 42。`trap.rt` 仍是第二轮 7 变体桩（全量 trap 是
  其他线程模块，文件头已注）；sa_types/util 同第二轮拷贝。
- 语义保留要点亲测：classify_fast 各形状（op/alloc_nozero/take/
  store 负偏移/call 带 cap/float/borrow mut/raw_cast/try/!^?/label/
  br/memcpy/panic_msg/return）、@const 五 kind + 同值重复放行、
  宏 hygiene 改名（tmp__m1/__m2、REP 的 y0__m3/y1__m4 与源
  exclude 规则一致）、#def fold（K=40 进宏体）、[IF defined]/[ELSE]、
  @target native 过滤、#loc upstream、cap/pred/handle/contract 行、
  native $..$、LINE!/FILE! 合成、intern 3000 名触发 rehash 到
  2048 桶、extern 后定义覆盖、parse_file/INCLUDE!/INCLUDE_STR!/
  dependency_closure/manifest（deps=3、contents 2/3、root_lines
  复用再 parse）。

## 亲测

`python3 build.py main.rt bin/probe_flattener_full`（rattle+.rti
复用配方，--unproved）**rc=0、0 错误**（首编即 0 错）；探针
`main.rt` 293 行 74 处断言运行 **exit 42**，二进制 645,248B。
前半探针 `main_front.rt` 同配方 rc=0、exit 42。
`SA_PROFILE=1` 跑探针 exit 42，profile 分段输出见 `profile.log`。
首跑 exit 1 为探针期望错 3 处（REP hygiene 改名、root_lines
尾空段计 6 行），核对源语义后改期望全过——非转换 bug。见 `compile.log`。

## 已知适配差异（文件头/代码注释已注）

- Trap 异常→panic 不可捕获：emit_lines 的 macro_depth、
  INCLUDE 的 include_stack 只在正常退出时恢复（源 try/with
  异常恢复无对应物）；dependency failwith→panic! 同文案。
- sigs_rev/consts_rev 为插入序 Vec，flatten 正序输出 ==
  源 List.rev 序；dependency worklist 用 pop（源 hd/tl），
  deps 已排序、contents 相同，扫描序不影响结果。
- ENV!/OPTION_ENV! 用 `std::env::var`：非 UTF-8 环境值按未设置
  处理（源 getenv_opt 取字节）；read_all_file/dependency 读错
  文案来自 read_file_capped（源 Sys_error 原文）。
- 字节串按 UTF-8 切片（前半既有口径）：replace_word 中 ≥0x80
  字节成 Latin-1 char；cf_operand float 走 Rust parse（下划线
  形式回退慢路）；parse_ocaml_int 溢出→None（i64::MIN 边角除外）。
- 探针为自写用例，非与 OCaml 版差分；trap/panic 路径未行使；
  ENV!/OPTION_ENV! 合成行未行使（需 Option_tag 等 #def 语境）。

## 剩余

flattener 本文件剩余 **0 行**。整合待办（非本线程）：trap 桩换
全量 trap 模块、与 referee/emit 接通后整链差分。
