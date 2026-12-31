# sart 第四轮 线程5/8 — emit_asm_to 入口/尾声/分析 pass

帮助对象：自己后端（SA→ASM 整链组装入口）。
源（只读未改）：`sart-wt/lib/emit_asm.ml` emit_asm_to 145494–146743
+ wrappers 146744–146801（共 1308 行），sha256
`eaf50c58a963da0c…2977daf`。未 push，未碰 bob/sci。
复现：`python3 build.py`（tools_gen.py 由源逐字提取尾声模板/
word-copy helper 行生成 src/emit_asm_to.rt，可重跑）。

## 转完（src/emit_asm_to.rt 1250 行，约 1016 行源）

接真 syntax ADT（round3 thread3 syntax.rt/sa_types.rt 原样拷贝）。
默认不可变，71 处 `let mut` 仅对应 OCaml ref/Hashtbl/while 计数。
env SA_* 读改 EnvOpts 调用方传值（round3 EmitOpts 先例），
错误文案逐字保留（Result 通道替代 Emit_error 异常）。

- 入口 helpers：sanitize 72–89、heap_bytes_of_env 97–111、
  is_crate_mangled/fn_label_in/fn_label/valid_crate_namespace
  136–168、escape_ascii 214–225、Dce mode 拼写（dce.ml 34–42）
- 入口选项解析 145494–145687 全转：dce_mode 裁定（显式 >
  SA_DCE > whole=full/其余 off，坏值报错原文）、inline/prof/
  alloc_inline、alloc/clear outline 三档、flush/modify/tick/
  word_copy/exn/bool_tag 开关、alloc_st_mode（含 NO_ 优先）、
  census 开关、structured+runtime 拒、object+dynamic 拒、
  crate namespace 两道校验，错误顺序与源一致；SA_DCE_STATS 行
- 头部 145688–145695 + word-copy 预扫数据流 145696–145795：
  run/any 递归原样（≥12 对 Load/Store 才发 helper），
  fwd/rev helper 57 行逐字提取
- 分析 pass：object 重名符号检查 146088–146111；
  pure_callees 反向 fixpoint 146112–146201 全转（候选判定、
  call_indirect/native/外调种子、callers 传播、重名毒化、
  runtime 空集）；const_alias 门+构建 146129–146147，
  Digest=MD5 自实现（u64 掩码算术，空串/abc/const key
  三向量对 hashlib 核对一致）
- 函数循环裁定子集 146202–146311：dce 注释行、fn_emitted
  过滤、comdat/fsec/bare-alias/ret_void 裁定、bare alias
  发射、bare_aliases/census 行格式
- 尾声 146308–146720 全转：panic stubs 排序去重、pro/epi
  stubs 排序发射（COMDAT 头）、sa_text_end/rodata/f64 常量
  （bits 展开为十进制字面量）、texts、consts（dup sa_k
  去重、dead 过滤、vtable .data.rel.ro、COMDAT 段、repeat
  .fill）、GNU-stack、dynamic __dso_handle、data/bss 全模板
  （6 块 {|…|} 逐字提取，heap_mt/tui/dynamic 条件行）、
  profile 行格式
- wrappers 子集 146744–146801：presize、runtime .globl
  重写（sa_*/builtin 标签、split_on_char 尾空片语义）
- 组合入口 prepare()：resolve→header→word-copy→object 检查→
  pure/const_alias 分析，产 EmitPlan{opts,pure,const_alias,
  prefix}；emit_tail() 串 stubs+rodata 尾。顺序 delta 明说：
  分析在 emit_builtins 之前跑（源在其后），结果相同，
  仅错误与 builtins 输出交错不同；texts 由调用方按序传入
  （源 Hashtbl.iter 序未定）；parse_i64 只建模十进制/符号
  （OCaml int_of_string_opt 的 0x/下划线未建模）

## 探针亲测：双路全过，73 项检查，exit 42

`python3 build.py`（rattle `--unproved` + pilot pre/*.rti）：

| 路径 | build rc | run | 编译 | 体积 |
|---|---:|---:|---:|---:|
| 源码（src/main.rt） | 0 | 42 | 0.121s | 373,384B |
| emit_asm_to 真 .rti 复用 | 0 | 42 | 0.101s | 393,920B |

emit_asm_to 真 .rti 已生成：interface 70,552B、
codegen-interface 34,594B、bodies 316,085B、object 594,773B。
探针覆盖：选项默认/覆盖/显式优先/alloc_st 优先序、5 条错误
原文、heap_bytes、sanitize/label/escape、MD5 三向量、
word-copy 12 对命中/11 对不命中、pure_callees 五函数图+
runtime 空集+重名毒化、object 重名报错原文、const_alias
门+两 key、comdat/fsec/bare/ret_void/filter 裁定、prepare
prefix、尾声 whole/dynamic/object/runtime 四姿态文本断言
（stub 排序、const/vtable/repeat/dead/dup、data/bss/tui）、
presize 三档、runtime 重写逐字、stats/profile/census 行。
非与 OCaml 差分，未冒认整链字节等价。

## 错误

首编即 0 错（源码路与 .rti 路均一次过）；生成器断言 1 处
（word-copy 提取跨界多收 sa_text_begin 行，收窄跨度后过）。

## 剩余（emit_asm_to 内约 342 行 + 外部模块）

- emit_builtins 调用 + alloc/clear-outline helper 体 +
  runtime 全局别名体 145796–146087，292 行（模板逐字可搬，
  待与 builtins 线程拼装时接；sa_text_begin/tui_needed
  接口已留）
- 函数循环本体 146262–146311 约 50 行：emit_function 调用
  （他线程）、regalloc 后处理（Sa_regalloc.optimize 外部）、
  flush_out structured sink（Obj_parse 外部）、pt 计时
- 外部模块未转：Dce.analyze、Inline_asm.prepare、
  Constprop_asm.enabled、Sa_regalloc.enabled、compute_out_cov
  （146130 调用点）、panic/pro/epi stub 的填充侧
  （emit_function/Sa_regalloc 内）
下一步：与 builtins/emit_function 线程拼整链时接
prepare→builtins→fn loop→emit_tail，闭整链 ASM 端到端差分。

## 产出（本目录，未 push）

`src/{emit_asm_to,main,crate_root,main_rti,sa_types,syntax}.rt`、
`tools_gen.py`、`build.py`、`emit_asm_to.{rti,rtc,rtg,rts}`、
`bin/{probe,probe_rti}`、`logs/*.log`。
