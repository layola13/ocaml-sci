# sart 第四轮 线程8/8 emit_builtins 尾部普查+stub/外部 emit 子集（2026-12-31）

帮助对象：我自己后端。结论：**尾部形状普查完成（行账闭合），stub 循环 +
Dyn_loader/Dlcodec/Tui/Quic_h3 外部 emit 子集转完，12 scenario 与 OCaml
原版 oracle 逐字节全等（含 tui_needed），模板/数据 const sha 205/205，
rattle 探针 exit 42。** 未 push，bob/sci 未碰，sart-wt 只读未改
（git status 空）。

## 普查（tools/census.py → CENSUS.md + census.json）

emit_builtins 9641..145492 共 135,852 行；第三轮 batch1 已转
9641..15467（5,827）；剩余 15468..145492 共 **130,025 行**，每行恰入一桶：
raw:template 123,632（95.1%，1,055 个 raw literal、2,675,249 raw bytes）、
raw:gate_names 2,111、e_string 926、end_else 715、if_gate 698、
code:other 629、comment 475、e_sprintf 338、e_expr 193、
raw:tuple_table 110、let_def 80、iter_list 60、string_elem 30、
external_ref 9、blank 16、sprintf 3。
尾部（定义 135359..145492，Dyn_loader 分发起到函数尾）10,134 行：
template 10,020（98.9%）、gate_names 45、其余 code/comment 共 69 行——
尾部除分发/stub 外几乎全是 bcrypt..mysql 模板。
剩余顶层门（indent=2 if）544 个：declared/defined/called 483、
exists_undef 48、exists_declared 3、dynamic/mode 1、other 9；
全部 if 764 个（按缩进 2:544/4:125/6:23/7:48/8:2/9:21/11:1）。
本地 helper 定义 30 个（errno_write/simple/install/thr_stub/
emit_ascii/go、cc_*、fe_*/q* 两组，清单在 census.json）。
外部调用点（emit_builtins 内全部）：Sa_regalloc.xmm15_zero 10743、
Unicode_data x10（12039..12613，batch1 已转）、Hpack x2
（124720/124730，未转）、Dyn_loader x4 + Dlcodec x3（135380..135410）、
Tui x1（145454）；另 emit_dtls_server_asm 本地定义 6968..9639
（2,672 行，template 1,799 + code:other 742 + comment 102 + let 29）、
调用点 97994，未转。builtin_externs_raw 6289..6795 实测 **1,459 names**
（源码注释写的 ~1100 已过时）。

## 转完（tools/transform.py → src/prelude.rt + src/generated.rt）

- 分发门 emit_asm.ml 135359..135410（52 行）：dynamic+exists_undef
  名单逐字 → emit_dl_streq/keyring/quic/ts，Dlcodec dynamic/static
  两臂（names 常量解码值入 const）。
- Tui 调用 + stub 循环 145454..145492（39 行，prelude 手工 pattern）：
  runtime 跳过、export_decl 或非 builtin extern 且未 defined 才出
  exit-99 stub、label 分别 fn_label/sanitize；依赖 sanitize/fn_label
  （76..149）、tui_needed 捕获（9689..9692，supported 除外）、
  BUILTIN_EXTERNS_RAW 生成 const（sha 入 manifest）。
- 外部本体全转：dyn_loader_asm.ml（dl_streq/keyring/quic_machine/
  quic_dynamic/ts_dynamic + quic/ts raw 表）、tui_asm.ml
  （helpers/16 sec/constants/emit 门序）、dlcodec_asm.ml
  （static/dynamic）、quic_h3_asm.ml（emit）。
  行账：transform accounted **10,273 行**（template_span 9,620、
  manual_pattern 265、comment 169、structural 123、
  code_transformed 95、blank 1；含分发 52 + tui emit 27），
  另 stub 39 行 + 数据 const 源 514 行（builtin 506/quic 4/ts 1/
  dlcodec names 3）。模板 201 个共 190,357B + 数据 const 4 个。
  手工 pattern：sym/fn/node_stack_call/esc 定义、quic/ts 表生成器、
  ts 三组 name 生成器（数据 tuple 解析后发调用）、tui 门序
  （sec 调用解析）、分发条件、stub/env helpers——全部字节门覆盖。
  未处理行直接 abort，本轮人工队列为空。
- 组装入口 emit_tail_subset = 分发 → tui → stub → 返回 tui_needed
  （真实 emit_builtins 中分发与 tui 之间隔 bcrypt..mysql 模板，
  子集拼接仅为字节门，顺序相对关系不变）。

## 门禁（oracle/ + tools/gate.py，logs/gate.log）

Oracle：外部四模块整文件逐字拷贝 + tail_oracle.ml 由 emit_asm.ml
逐字切片组装（sanitize/fn_label/builtin raw+set/分发/stub，
适配仅 sig 类型重声明、prologue 布尔语义复算、stub 的
mode/m.sigs 两处替换，均 assert）。ocamlopt 整编通过。
1. const sha：源 raw 复算 + 生成 const 比对，**205/205 OK**。
2. rattle 探针：`python3 build.py` rc=0（--unproved，std .rti 复用），
   运行 **exit 42**。
3. 字节 diff：12 scenario **精确全等**（非前缀）+ tui_needed 一致；
   负控 1 字节变异被检出。

| scenario | bytes | tui |
|---|---:|---|
| 01_empty | 0 | F |
| 02_stub_static（unknown/builtin 抑制/export/sanitize/dup 抑制） | 805 | F |
| 03_dynamic_keyring_dlcodec | 24,479 | F |
| 04_dynamic_quic（+machine+h3+表） | 98,470 | F |
| 05_dynamic_ts | 46,220 | F |
| 06_static_dlcodec | 905 | F |
| 07_tui_full（helpers+16 sec+constants） | 41,172 | T |
| 08_tui_supported+defined create（helpers/constants 出、sec 抑制） | 23,877 | T |
| 09_tui_supported_only（无 helpers，tui_needed=F） | 153 | F |
| 10_runtime_dynamic（stub 跳过） | 35,071 | T |
| 11_dynamic_all | 195,185 | T |
| 12_defined_suppress（分发全抑制、tui core 仍出） | 23,724 | T |

## 剩余

emit_builtins 剩余 **129,934 行**（130,025 − 分发 52 − stub/tui 39）：
尾前 119,891（15468..135358）+ 尾部模板 10,043（135411..145453
bcrypt..mysql）。外部 emit 本体无剩余（仅文件头注释、
quic_libs/ts_symbols 访问器被 word-scan 手工 pattern 替代、
tui_externs 清单被消费）。未转的外部形：emit_dtls_server_asm
2,672 行 + 其 97994 门、Hpack 表生成器（124715..124739）+ hpack
数据（291 行文件）、tuple_raw 表 110 行、30 个本地 helper。
下一批按普查形状：template/gate_names/e_string/sprintf 模式已覆盖
95%+ 行，code:other 629 + e_expr 193 + iter 60 是人工队列主体。

## 错误（已修）

1. transform 首跑 ts 生成器手工区间漏数据 tuple 8 行，unhandled
   abort 检出，区间扩到 4829/4880 后 accounted 闭合。
2. extract_oracle 切片行号 sed 误改 `sl(6797, 6816)` 语法，
   oracle 构建首跑 SyntaxError，修正后通过。
无字节 diff 失败。

复现：`python3 tools/census.py && sh oracle/build.sh && python3 build.py && python3 tools/gate.py`
