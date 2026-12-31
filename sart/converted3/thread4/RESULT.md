# sart 第三轮 线程4/8 emit_builtins 批量+oracle（2026-12-31）

帮助对象：我自己后端。结论：**字节 oracle 已建（OCaml 原版
emit_builtins 逐字子集整编可跑），逐行变换器第一批 5,827 行转完，
9 个 scenario 与 oracle 逐字节前缀一致，模板 sha 88/88，rattle
探针 exit 42。** 未 push，bob/sci 未碰，sart-wt 只读未改
（git status 空）。

## Oracle（oracle/ + bin/oracle）

`tools/extract_oracle.py` 从 sart-wt/lib 逐字抽取（sha 清单
`oracle/manifest.json`）：整模块 sa_types/syntax/util/unicode_data/
tui_asm/hpack/dlcodec_asm/quic_h3_asm/dyn_loader_asm + emit_asm.ml
切片（类型/emit_error/sanitize/fn_label/escape_ascii/out_add/
builtin_externs_raw+set/exists_names/slice_set/tuple helpers/
emit_dtls_server_asm 6968..9639/emit_builtins 9641..145492 全量
135,852 行）。适配仅 2 处且字节中性：out_sink Structured 载荷
Obj_parse.line_sink→unit（只走 Text 路径）；Sa_regalloc 只留
xmm15_zero（env 逻辑逐字）。`oracle/build.sh` ocamlopt 整编
约 3.8s；driver `oracle/main.ml` 读 scenario 文件
（link/mode/env xmm15/sig/call，sig 序保留、重名允许），
stdout 出发出字节、stderr 报 tui_needed/bytes。
中途 1 错：漏 emit_dtls_server_asm 切片致 Unbound，已补。

## 变换器第一批（tools/transform.py → src/batch1.rt + src/app.rt）

首个 5k 块 9641..14640 切在 sa_json 模板/门中间，故延到下一
语句边界：**9641..15467 共 5,827 行**（emit_builtins 的 4.29%）。
序言 9641..9841 为手工 pattern env（src/prelude.rt：declared/
defined/called/exists_* 门、runtime defined 规则、has_main/
thr_mode、main/mmap first-match 捕获、escape_ascii、emit_table）；
正文 9842..15467 逐行变换，行账全 accounted（5,626/5,626）：
模板 span 5,210 行（88 个 const，105,757B）、代码变换 269、
注释 60、条件 raw 名单 27、手工 pattern 56（main match×2、
demo_form、emit_table def、unicode count lets、msg let）、
helper hoist 标记 4（math1/math_hyp 提升为显式 buf/env 的 fn）。
模式：P1 e {|..|}→e(buf,Tnnnn)；P2 e ".."；P3 sprintf %d/%s→
format!；P4 if/end/else→{ }（declared/defined/called/exists_*
→env 版、not→!、dynamic/has_main/thr_mode/mode=Runtime/xmm15
→env.*）；P5 name^":"→format!；P6 math 调用表；P7 注释→//。
Unicode 6 表机械抽 int 串（共 40,939 个 int）供 emit_table。
未处理行直接 abort——本批人工队列为空。中途 3 错已修：
SPECIAL 解包、多行 if 正则、begin 子串误报（sa_json_writer_
begin_object）、手工块模板行重复计数。

## 门禁（tools/gate.py，logs/gate.log）

1. 模板 sha：manifest 88 块逐块对源 raw 复算 + 对生成 const
   内容比对，**88/88 OK**。
2. rattle 探针：`python3 build.py` 编译 rc=0（0.051s，
   --unproved，std .rti 复用），运行 **exit 42**。
3. 字节 diff：9 scenario 的 batch1 输出 == oracle 全量输出
   同长前缀，逐字节一致（负控：1 字节变异被检出）。

| scenario | batch1 B | oracle B |
|---|---|---|
| 01_empty | 22,485 | 49,495 |
| 02_main_static | 26,125 | 53,135 |
| 03_main_dynamic_fallible | 26,731 | 54,599 |
| 04_runtime | 322,649 | 361,616 |
| 05_json_unicode | 331,659 | 1,284,295 |
| 06_math_mmap | 41,123 | 68,489 |
| 07_xmm15 | 22,884 | 49,894 |
| 08_defined_suppress | 58,898 | 91,498 |
| 09_full_oracle（dynamic+tui+dtls+dlcodec+stub） | 63,156 | 1,421,246，tui_needed=true |

覆盖面：heap/oom/_start（static/dynamic/fallible/void/thr/xmm15）、
sys_*/wide memcpy/memcmp/strlen/malloc/mmap demo+非 demo、math
全家（math1/math_hyp/exp/tanh/expm1/frexp/atan2/hypot）、
time_buffer、parse_float、unicode normalize（含 6 表 .long
逐字节）、json DOM 门内全部、defined 抑制、called 门、runtime
模式。未覆盖：序言前缀 any/undef 门（gate_term/time/env/io/
multipart/growvec/http_mega/net_*/tls_*/ecdsa_*，batch1 正文
未用，后批补）、emit_sigpipe_disposition 调用点（后段）、
xmm15+dynamic 的 panic 路径（oracle 抛 Emit_error，rattle
panic! 未亲测触发）、带证明档。

## 剩余

emit_builtins 剩 **15468..145492 共 130,025 行**（json_writer
门起）。变换器模式已覆盖本批全部形状；后段新形状预判：
tuple_raw 表、List/Array.iter 生成器、Buffer/String 拼装
（hpack 段）、Dyn_loader/Dlcodec/Tui 外部 emit 调用、尾部
stub 循环——逐批扩模式+oracle 前缀 diff 推进即可，oracle
与 scenario 格式可直接复用。复现：`sh oracle/build.sh &&
python3 build.py && python3 tools/gate.py`。
