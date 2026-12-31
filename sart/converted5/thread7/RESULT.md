# sart 第五轮 线程7/8 inline/constprop/DCE 子集 2026-12-31

源只读未改：`sart-wt/lib/{dce.ml 335行,constprop_asm.ml 438行,
inline_asm.ml 1095行}`。未 push，bob/sci 未碰，样本自写。
配方 `python3 build.py`（parts 组装 `src/app.rt` 15009 行，
rattle + std `.rti` 复用 `--unproved`；parts 01–15 复用 round4
thread7 整链 sa_types/util/trap/capability/syntax/cap_contract/
referee/flattener/compile）。

## 转完

- **dce 全转**（parts/16，510 行）：mode/mode_name/mode_of_string、
  empty_result、is_std_origin、is_root、name_set 切片哈希
  （hash_slice_go/slice_eq_go/find_in_bucket 折成循环，语义同）、
  analyze 全量（off/std/full、根 main/export/ffi/test/gpu/
  ocaml_modify_slow、vtable 槽、const 字节 token、raw_text token、
  sa_f_ 标签拼写、重名同生同死、std-origin、full 无根保全）。
  适配：Hashtbl 集 → Vec 成员表，dead_fids/dead_consts 为 Vec
  （emit 只查成员；OCaml Hashtbl 迭代序本无定义）。
- **constprop 全转**（parts/17，784 行）：enabled、mask/sign_extend、
  eval_op 全 op（div/rem wrap、INT64_MIN/-1、移位掩 63、比较
  unsigned、trunc/zext/sext/bitcast/ctsel）、def_of_body、
  transform 全量（single-def、entry 常量跨标签、非 entry 在跳转
  目标标签清、Op 折 Assign、Br/Br_null 折 Jmp、subst 全形、
  removed_uses/removed_br_uses、懒物化）。
  适配：ty_of_reg 闭包 → ty_map Vec（缺省 I64，同 emit）；
  ?single/?targets → Option<&Vec<String>>；结果 CpResult，
  insts=None 为未改区间视图、Some 为 0 基物化副本。
- **inline 判定层全转**（parts/18，815 行）：prepare（全部 env
  开关 + env_int OCaml 整数拼写含 0x/下划线）、recursive_funcs
  Kosaraju SCC、count_reject/profile_line、body_allowed、
  stack_bytes_of、is_sla_copy_helper、check_inlineable 全门
  （gc_intrinsic/sig_kind/variadic/ignored/should_panic/fallible/
  v128/params/sla_copy/empty/body:/try_src/try_order/
  stack_bytes/body 档/multi 档/single/multi disabled/inner_*/
  passthrough_ty/multi_inner_leaf）、inlineable 缓存。
  适配：Plan 不持有 module（入口传 &Module）；verdict 存 callee
  fname 而非 sig；sla_copy env 在 prepare 捕获（OCaml 模块加载时
  捕获）。**expand_function/splice（约 435 行重命名展开）未转**，
  桩响亮 panic，绝不静默返回未展开代码——下一轮。
- 机器审计 `audit.py`：constprop 8/8、inline 19/19 顶层 let 名
  齐（expand_function 为 panic 桩，名在体不在）；dce 14 中
  3 个递归辅助折成循环，其余齐。

## 亲测（错误 0）

- 编译 0 错误 wall ~0.5–1.9s，二进制 825,840B；正例 exit 42。
- **差分逐字节一致**（diff_check.py，oracle 为 lib 十三文件逐字
  拷贝 ocamlopt 编，sart-wt 未动；oracle 临时区在本目录，
  /tmp 已满）：默认环境 dump **1,479,532B / 43,412 行一致**
  （含 stderr 0）；env 环境（SA_INLINE_MAX_BODY=2/DEPTH2=1/
  MAX_ADDED=0x40/SINGLE_CALL=0/SLA_COPY=1/NO_CONSTPROP=1/
  PROFILE=1）**1,479,301B 一致**（含 stderr 2,202B 一致）。
  覆盖：mode 表、eval_op 网格 43,200 例（36 op × 5 lhs_ty ×
  8 a × 6 b × 5 target，含 INT64_MIN/MAX、div0、移位 63/64）、
  ctsel/mask、3 个解析样本（dce 三档、constprop 逐函数变换体、
  inline 逐 sig verdict/stack_bytes/body_allowed 普查）、
  sa_std-origin 整模块、libunit 无根、合成模块 21 sig
  （native/raw/const 字节 token、ffi/gpu 根、重名、std/user
  死函数、gc/sla/variadic/v128/try_src/passthrough/empty 拒绝、
  stack_bytes=128、try_wrap has_try）。
  注：recursive 集与 dead 集按集合语义排序/按 sig 序打印
  （OCaml Hashtbl 序无定义）；removed_uses 按时序打印
  （OCaml 为逆序 cons 表，oracle 侧 rev 后比）。

## 剩余 / 未证

1. **inline expand_function/splice 未转**（约 435/1095 行）：
   site 预算、深度2、寄存器/标签重命名、Try 改写、fallible
   ret/status、hints、profile 计数（total/expanded/d2 只在
   expand 里增，profile_line 本轮只验空行）。emit 合入前必须补。
2. constprop 的 caller-supplied single/targets 路径已转未单独
   差分（探针走 prescan 路径）；dce/constprop/inline 与 emit_asm
   的接线未做（其他线程/合入轮）。
3. 差分样本自写 3+合成，非全语料；`--unproved`，无证明覆盖；
   单 crate 内联，未生成自有 .rti。

产出：parts/01–19、src/app.rt、bin/probe_inline_constprop_dce、
cases/case{1,2,3}.sa、build.py、audit.py、diff_check.py+
diff/ocaml_diff.ml、logs/、本 RESULT。
