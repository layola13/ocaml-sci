# sart 第五轮 线程2/8 emit_builtins 批量第五批（2026-12-31）

帮助对象：我自己后端。结论：**源区间 79497..97615 共 18,119 行
全转，行账 accounted 18,119/18,119，人工队列空；10 个 scenario
与 OCaml oracle 段输出逐字节一致，模板 sha 136/136 且 136/136
模板至少在一个 scenario 实际发出，rattle 探针 exit 42。**
未 push，bob/sci 未碰，sart-wt 只读未改（git status 空）。

## 区间协调（自选不重叠并标注）

batch1（round3）9641..15467；batch2 15468..36154；batch3
36155..56198。batch4（本轮 thread1 并行）56199 起约 20k，
语句边界候选：56199..73965（17,767 行，toml 门
73966..79496 之前）或延过 toml 门至 56199..79496（23,298 行）。
本批取 **79497..97615**：79497 是两个候选 batch4 终点之后
第一行（net unix 段注释），无论 batch4 收在哪一端都不重叠；
若 batch4 收在 73965，则 toml 门 73966..79496（5,531 行）为
协调空档，组装时需补；若收在 79496 则五批连续无空档。
终点 97615 是 tls mega 门（97616..105327，含 97994 的
emit_dtls_server_asm 调用）之前的语句边界——79497+20k 会落进
该门内，故本批 18,119 行略短于 20k。初版误取 98114 为终点
（mega 门内、括号不平），编译报错后按 begin/end 平衡复核
改到 97615。本批后剩余 **97616..145492 共 47,877 行**
（尾部子集 round4 thread8 已转）。

内容：net unix sockets、pty、process（spawn/wait/kill/capture/
pidfd）、yaml 读写、regex、tls-shaped、hexdec/b64dec、mlkem768。

## 变换（tools/transform.py → src/batch5.rt 17,958 行）

行账：模板 span 16,601 行（136 个 const T5_nnnn，331,610B）、
代码变换 842、条件行 431、生成器行 194、注释 50、blank 1、
手工 pattern 0（emit_sigpipe_disposition 定义在 prelude，
源 9828..9841，区间内 3 处调用映射过去）。
扩模式（round4 batch3 之上）：

- List.iter 表扩：bool/`Variant 字段、tuple_raw_siis
  （第三字段 bool，源 6939..6950）、off 整数表迭代、
  一行式 List.iter、嵌套迭代。
- match 语句全形：int/"str"/`Variant 臂、同行臂体/模板、
  臂尾 `");` 收 match、variant 臂补 `_` 臂（&str tag）。
- if 扩：then 单语句、then/else 单语句、(if..then stmt);、
  (if..then (stmts) else ());、(if..then begin..end);、
  条件扩 ident = int/"str"、bool 标识、not dynamic。
- let 扩：let x = match..in（多行、嵌套 if 链臂）、
  let x = if..then..else..in、concat lp。
- for j = A to B do..done; → while；sprintf 参数扩算术/
  concat 括号/inline match/if-then-else；无参 sprintf/f。
- 门：exists_undef、exists_names（mlkem 96059）、
  !gate_http_server_v2（解引用→env.gate_http_server_v2，
  prelude 按序言 9697..9700 精确计算 any 门）、dynamic。

## 门禁（tools/gate.py，logs/gate.log）

Oracle 段差分：round3 逐字 oracle 副本（oracle/src +
manifest）仅在区间两端插入 `e "@@BATCH5_START/END@@"` 两行
（oracle/build.sh；起始行唯一，结束行 97616 为同文 6 处中
第 4 处、上下文校验）。Scenario 名单由
tools/make_scenarios.py 从区间非模板代码提取 397 个名字生成：

1. 模板 sha：136/136 OK（源 raw 复算 + 生成 const 比对），
   且 136/136 在至少一个 scenario 实际发出。
2. rattle 探针：build.py 编译 rc=0（约 0.27s，--unproved，
   std .rti 复用），bin/app 942,560B，运行 exit 42。
3. 字节 diff 10/10 OK（负控 1 字节变异被检出）：

| scenario | batch5 B | oracle 段 B |
|---|---:|---:|
| 01_empty | 0 | 0 |
| 02_all_extern_static | 439,561 | 439,561 |
| 03_all_extern_dynamic | 439,587 | 439,587 |
| 04_all_defined_static | 42,767 | 42,767 |
| 05_all_normal_runtime | 439,561 | 439,561 |
| 06_subset_mixed | 338,364 | 338,364 |
| 07_called_only | 28,235 | 28,235 |
| 08_gate_prefixes_only | 41,463 | 41,463 |
| 09_mlkem_only | 28,235 | 28,235 |
| 10_all_defined_dynamic | 42,767 | 42,767 |

复现：`python3 tools/make_scenarios.py && python3 build.py &&
sh oracle/build.sh && python3 tools/gate.py`。

## 剩余 / 未证

- emit_builtins 剩余 97616..145492（47,877 行），首件是 tls
  mega 门 97616..105327（内含 emit_dtls_server_asm
  6968..9639 的调用，helper 本体未转、归该批）；toml 门
  73966..79496 是否为空档取决于 batch4 实际终点。
- --unproved 无证明覆盖；差分只覆盖 10 个 scenario 的门
  组合（全 extern/defined/runtime/dynamic/子集/called-only/
  门前缀/mlkem），非全组合证明。
- prelude Env 只建模本区间用到的门（gate_http_server_v2/
  dynamic/declared/defined/called/exists_*）；组装时与
  batch1..4 的 Env 合并，emit_sigpipe_disposition 与各批
  helper 去重。
