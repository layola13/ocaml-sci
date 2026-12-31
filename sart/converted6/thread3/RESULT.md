# sart 第六轮 线程3/8 inline expand/splice 全转差分（2026-12-31）

帮助对象：我自己后端。结论：**inline_asm.ml 1095 行全转完**
（round5 thread7 判定层 + 本轮 expand_function/splice OCaml
578–1095 约 435 代码行，panic 桩已删）；**7 个环境模式与 OCaml
oracle dump 逐字节一致（含 stderr）**，探针 exit 42，负控变异被检出。
产出只在本目录，未 push，sart-wt 只读未改（git status 空），
bob/sci 未碰。默认不可变 + let mut（仅计数/累加器/表）。

## 转完（parts/18_inline.rtfrag 815→1712 行）

- expand_function：site 选择全门（site_budget/self/
  stack_recursive/arity/void/fallible_void/try_float、est_cost
  +inners>384、depth2 多 inner 预算预检）、递归 caller
  added_cap=min(128,max_added)+无 depth2、首展开物化前缀、
  sites=0 返回区间视图（None,lo,hi）、profile 计数
  （total/expanded/d2/rejects）。
- splice（递归）：sid 跳过 caller 已有 inl<N>_ 前缀（lazy 计算）、
  寄存器重命名 `inl<sid>\0<callee>\0<r>` memo、标签 `inl<sid>_`
  memo、end/tryerr<k>/tryok<k> fresh_lab 碰撞回避、params
  Assign+hints、ret hint、fallible Return status 拷贝
  （fallible_dsts 命中才拷、否则 Imm 0）、Try_op/Try_bare 改写
  （load status/br/err 臂/ok 臂，三种 dst 形态）、depth2 内层
  splice 全条件（chain/inners 清、arity/void/fallible/try_float、
  sites/added 预算）否则 d2_keep、全部 body 臂重命名
  （op/assign/load/store/ptr_add/borrow const-vs-reg 分表/
  move/release/jmp/br/br_null/label/return/try/raw_cast/
  assume_safe/borrow/cap 逐字/pred/transfer/alloc/
  call_indirect/call/fence/rdtsc/panic/panic_msg/memcpy/
  memmove/memset/atomic 四形）、end 标签 + ret/status 回拷。
- Plan 补 callee_facts（body_labels+fallible_dsts）与 cost_cache
  两张 memo 表，与 OCaml 同形。
- 适配：out/hints 时序 Vec（= OCaml cons+rev）；ExpandState
  显式穿线代闭包 ref；Hashtbl→Vec 对；verdict 存 fname 不变。

**差分抓获并修判定层旧 bug**：OCaml verdict inners 是 cons 表
逆序（check_all rev、verdict 列表不 rev），round5 转成正序、
当时无多 inner 样本未暴露；本轮 synthetic_expand b_fn
inners=[a_fn,leaf] 对 [leaf,a_fn] 暴露，已改逆序。

## 差分（diff_check.py，oracle 为 lib 十三文件逐字拷贝）

dump 扩 dump_expand：每模块共享 plan 正序 + 新 plan 逆序各展开
全部 caller，打印 mat/lo/hi/sites/added/hints（\0 转义）+
展开体逐条（body+source/expanded/origin/raw/macro/upstream
元数据）+ profile（reason token 排序归一：OCaml Hashtbl
tie 序无定义）。样本：case1–3、libunit、synthetic（round5）+
新 synthetic_expand（探针/oracle 镜像构造 24 函数：leaf
end/end_1/tryerr1 标签碰撞、void/fallible/fallvoid/try 三形/
tryfloat、exotic 全 body 形、mid/top/mid3/mid4 depth2 与
d2_keep、big_fn、stacky2、selfrec/a_fn/b_fn 递归、
caller_many 70 站、bad_sites 全 site 拒绝、main_caller
inl1_/inl2_ 前缀占用）。

| 模式 | 环境 | 字节 | 行 | stderr |
|---|---|---:|---:|---:|
| default | — | 1,666,492 | 44,855 | 0=0 |
| env | max_body2/depth2/added0x40/single0/profile | 1,531,749 | 43,889 | 2202=2202 |
| env2 | depth2/profile/body128/added1024 | 1,860,283 | 46,217 | 2202=2202 |
| env3 | depth2/profile/added40 | 1,593,455 | 44,347 | 2202=2202 |
| env4 | depth2/profile/added0 | 1,493,083 | 43,585 | 2202=2202 |
| env5 | depth2/profile/fallible0/indirect0/multi0/exported0/body128 | 1,641,861 | 44,703 | 2202=2202 |
| env6 | depth2/profile/inner1/body128/added1024 | 1,821,904 | 45,945 | 2202=2202 |

覆盖读数（env2 synthetic_expand）：total=112 expanded=93 d2=14，
rejects 含 d2_keep/gc_intrinsic/inner_arity/inner_self/
sig_kind_external/site_arity/site_budget×6/site_fallible_void/
site_self×2/site_stack_recursive/site_try_float/site_void×2/
unknown_sig；caller_many sites=64（上限）added=704；
main_caller sites=23 added=228、首 sid=3（跳 inl1/inl2）、
end 标签 inl3_end_2。audit：inline 顶层 let 19/19 无缺。
负控：end→enx 变异被 diff 检出，恢复后回绿。
构建 app.rt 16,362 行 rc=0 约 0.5s，二进制 1,000,328B，
正例（含 expand 断言）exit 42。

复现：`python3 build.py && for m in default env env2 env3 env4
env5 env6; do python3 diff_check.py $m; done && python3 audit.py`

## 未证 / 剩余

- Assume_cap/Assert_cap/Register_contract/Handle_fails/
  Assume_pred/Assert_pred 的 splice 臂已转但不可达
  （body_allowed=false，verdict 先拒），差分未 exercised；
  Return None fallible 臂同理被 site_void/fallible_void 双门
  挡死（fallvoid 两形都拒），已转未 exercised。
- profile_line tie 序归一后比（OCaml 侧本无定义）；
  `--unproved` 无证明；样本自写+合成，非全语料。
- 与 emit_function 的接线（头部 pass 恒等桩换真调用）不在本线，
  归组装轮；inline 本体至此全转，无剩余行。
