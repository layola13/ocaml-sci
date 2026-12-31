# sart 第四轮 线程4/8 emit_builtins 批量第三批（2026-12-31）

帮助对象：我自己后端。结论：**源区间 36155..56198 共 20,044 行
全转，行账 accounted 20,044/20,044，人工队列空；9 个 scenario
与 OCaml oracle 段输出逐字节一致，模板 sha 329/329 且 329/329
模板至少在一个 scenario 实际发出，rattle 探针 exit 42。**
未 push，bob/sci 未碰，sart-wt 只读未改（git status 空）。

## 区间协调（自选不重叠并标注）

batch1（round3）9641..15467；thread3 batch2 为其后约 20k，
语句边界候选 15468..35105（19,638 行）或 ..36154（20,687 行，
ws_client 门 35106..36154）。本批取 **36155..56198**：36155 是
两个候选 batch2 终点之后第一个顶层语句（http_client_new_v2
门），无论 thread3 收在哪一端都不重叠；终点延到 +20k 后下一
语句边界（wsa_error 门 56198 结束）。若 batch2 实际收在
35105，则 35106..36154（1,049 行）为协调空档，组装时需补；
若收在 36154 则三批连续无空档。本批后剩余
**56199..145492 共 89,294 行**。

## 变换（tools/transform.py → src/batch3.rt 20,121 行）

行账：模板 span 18,608 行（329 个 const T3_nnnn，363,325B）、
代码变换 601、条件行 532、生成器行 157、注释 130、手工
pattern 16（emit_ascii 定义 48097..48112 → prelude fn）、
blank 0。扩模式（round3 P1..P7 之上）：

- P1' `if COND then begin e {|..|}`、raw 后缀 `end;`；
  P2' 一行多 `e "..";` 与一行 if 块（41910/41911）。
- P4' 条件扩：exists_names (declared||called)&&!defined 原始
  名单（44178 fs 门）、List.exists declared&&!defined 名单
  （48090）、**`!gate_x` 是 OCaml 解引用不是取反** →
  env.gate_x（http_server_v2/multipart/net_family_undef/
  net_undef 四门在 prelude 按序言 9697..9778 精确计算：
  any 门看任意声明名、undef 门看 declared&&!defined 前缀）。
- P5' concat 链 `e (".Lclose_" ^ nm ^ ":")`、`let lp = .. ^ nm`。
- P6 List.iter 生成器 ×13：字符串表/元组表/tuple_raw_si/
  tuple_raw_siii → 静态表 + while 循环（metadata kind 表、
  dirent、net close/clone/rawfd/nonblock/optset/optget/
  optstore/timeout/take_error/addr/connect_timeout）。
- P7 `(match kind with | N -> .. | _ -> ())` → match kind。
- P3' sprintf 参数扩：&lp、(16+a1)、concat 括号、
  if-then-else 整数（55153 timeout 偏移）；P9 emit_ascii
  调用 let _lN（长度回供后续 %d）。
- 无条件发出块照转（如 51658 起 net parse helper，空
  scenario 段 25,803B 非空与 oracle 一致，非误转）。

## 门禁（tools/gate.py，logs/gate.log）

Oracle 段差分：round3 逐字 oracle 副本（oracle/src +
manifest）仅在区间两端插入 `e "@@BATCH3_START/END@@"` 两行
（oracle/build.sh，插入点为唯一精确行匹配，oracle 行
29936/49980），gate 抽标记间字节与 rattle emit_batch3 全量
比对（非前缀）。Scenario 名单由 tools/make_scenarios.py 从
区间非模板代码提取 565 个名字生成：

1. 模板 sha：329/329 OK（源 raw 复算 + 生成 const 比对）。
2. rattle 探针：build.py 编译 rc=0（--unproved，std .rti
   复用），运行 exit 42。
3. 字节 diff 9/9 OK（负控 1 字节变异被检出）：

| scenario | batch3 B | oracle 段 B |
|---|---|---|
| 01_empty | 25,803 | 25,803 |
| 02_all_extern_static | 419,819 | 419,819 |
| 03_all_extern_thr_static | 419,799 | 419,799 |
| 04_all_extern_thr_dynamic | 419,819 | 419,819 |
| 05_all_defined_static | 100,356 | 100,356 |
| 06_all_normal_runtime | 419,819 | 419,819 |
| 07_subset_mixed | 243,096 | 243,096 |
| 08_called_only | 34,952 | 34,952 |
| 09_gate_prefixes_only | 122,946 | 122,946 |

覆盖：http client/server v2、multipart、compress、fmt_f64、
string、fs（含 exists_names called 门、emit_ascii、metadata
match 生成器）、net family/helpers/addr/tcp/udp 选项生成器、
thr/dynamic errno 分支、defined 抑制、runtime defined=false、
gate 前缀单独触发。未覆盖：带证明档（--unproved）；区间外
序言其余 gate（term/time/env/io/growvec/http_mega/tls/ecdsa，
本区间未用，后批补）；xmm15 本区间未用。

## 错误（实测并已修）

1. 模板分隔符判定过严：内容以 `"` 结尾误判 r# 不可用，
   52003 模板 abort；修正判定后通过。
2. scenario 名提取漏 sys_write_file/sys_read_file（sys_ 前缀
   被 sa_ 过滤）与 if-raw 首行条件名
   sa_std_compress_buffer_data，首轮模板覆盖 326/329；
   修提取器后 329/329，字节 diff 仍 9/9。

复现：`python3 tools/make_scenarios.py && sh oracle/build.sh
&& python3 build.py && python3 tools/gate.py`。
