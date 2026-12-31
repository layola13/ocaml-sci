# sart 第四轮 线程3/8 emit_builtins 批量第二批（2026-12-31）

帮助对象：我自己后端。结论：**第二批 15468..36154 共 20,687 行
转完（json_writer 门起至 ws_client 门闭合，~20k 延到语句边界），
累计 emit_builtins 9641..36154 共 26,514/135,852 行（19.5%），
剩余 36155..145492 共 109,338 行。14 个 scenario 与 OCaml oracle
逐字节前缀一致，模板 sha 333/333，rattle 探针 exit 42。**
未 push，bob/sci 未碰，sart-wt 只读未改（git status 空）。

## 变换器扩模式（tools/transform.py，batch1+2 一遍）

行账全 accounted（26,313/26,313，人工队列空，未处理行 abort）：
模板 span 24,848 行（333 个 const、494,755B；batch2 新增 245 个、
388,998B）、代码变换 1,034、注释 251、条件 raw 行 100、
手工 pattern 65、helper hoist 标记 12、空白 3。
batch2 新模式（Q1–Q8，详见 transform.py 头注）：

- Q1 前缀门：`!gate_X`（OCaml ref 解引用）→ `env.gate_X`；
  prelude make_env 补全 any 门（http_server_v2/term/time/env/io/
  multipart/growvec_mem/http_mega）+ undef 门（net_family/net/
  tls_shaped/ecdsa_pfx，后三类本批未用、后批直接可用），与
  src 9667..9795 布尔等价（remaining_any 饱和不影响布尔值）。
- Q2 条件：`mode <> Runtime`→`!env.runtime_mode`；
  declared/defined/called <ident>；exists_undef unix_names。
- Q3 if-then 单语句（then e ".." / then 换行语句 / then e {|..|};）
  + else e / else 换行 / else begin..end;；Q4 单行 if begin..end;。
- Q5 e (a ^ nm ^ b) 拼接 → format!；Q8 let unix_names raw 名单。
- Q6 本地 helper 提升为显式 buf/env 的 fn：errno_write / simple /
  install / thr_stub（连同 batch1 math1/math_hyp 共 6 个）。
- Q7 List.iter (fun v -> body) [list]; → while 循环（ioctl req
  整数表、npm nm 字符串表），body 递归变换。

中途 1 错已修：npm List.iter 的 `end)` 是 if 的 end 与闭包括号
融合，首版少发两个 `}`（rattle 报错定位，变换器已补）。

## 门禁（tools/gate.py，logs/gate.log）

1. 模板 sha：manifest 333 块逐块对源 raw 复算 + 对生成 const
   比对，**333/333 OK**（batch1 88 + batch2 245）。
2. rattle 探针：`python3 build.py` 编译 rc=0（0.095s，
   --unproved，std .rti 复用），运行 **exit 42**。
3. 字节 diff：14 scenario 的 batch1+2 输出 == oracle 全量输出
   同长前缀，逐字节一致（负控：1 字节变异被检出）。
   新增 mega scenario（tools/gen_scenarios.py 机械抽取 batch2
   全部 476 个门名）：10 全 extern static / 11 全 extern dynamic
   / 12 全 extern runtime / 13 全 defined 抑制 / 14 半 defined
   混合 + xmm15；01–09 为 round3 回归（01 空场景 batch2 贡献 0B，
   与 round3 22,485B 相同，作 sanity）。

| scenario | batch12 B | oracle B |
|---|---|---|
| 01_empty | 22,485 | 49,495 |
| 02_main_static | 26,125 | 53,135 |
| 03_main_dynamic_fallible | 27,589 | 54,599 |
| 04_runtime | 330,563 | 361,616 |
| 05_json_unicode | 382,711 | 1,284,295 |
| 06_math_mmap | 41,123→41,479 | 68,489 |
| 07_xmm15 | 22,884 | 49,894 |
| 08_defined_suppress | 60,106 | 91,498 |
| 09_full_oracle | 132,667 | 1,421,246，tui_needed=true |
| 10_mega_static_extern | 471,973 | 1,899,212 |
| 11_mega_dynamic_extern | 466,758 | 1,887,377 |
| 12_mega_runtime_extern | 471,756 | 1,898,995 |
| 13_mega_static_defined | 227,389 | 1,091,807 |
| 14_mega_mixed_xmm15 | 385,068 | 1,714,627 |

覆盖面（batch2 新增）：json writer/scanner/stream、fmt buffer
trio + __sla_str retain/free、exists_undef 大门内 fmt/fd/signal/
sqlite/dl/npm/ee/hash/pthread、sa_unix_* 全家（errno_write 两分支
static-fs/dynamic-rip、simple/install/ioctl List.iter）、thr 全家
（dynamic thr_stub + static clone/mutex/cond）、task/chan/sync/
global/num/idmap/idset、gate_term/growvec_mem/time/env/io/
http_mega 五门内全部、http client/sse/async/ws_client。
未覆盖：xmm15+dynamic panic 路径（batch1 遗留）、tui_needed
返回值（env 未带，oracle 仅 stderr 报）、带证明档、
gate_net_*/multipart/http_server_v2 的使用点（后段）。

## 产出与剩余

`src/batch12.rt`（26,498 行：333 模板+unicode 表+6 helper+
emit_batch1+emit_batch2）、`src/batch2.rt`（20,811 行第二批
片段）、`src/prelude.rt`（env+门计算）、`src/app.rt` 探针、
`src/manifest.json`、`tools/{transform,gate,gen_scenarios,
extract_oracle}.py`、`oracle/`（round3 复用，build.sh 重抽重编）、
`scenarios/` 14 个、`logs/gate.log`。
剩余 **36155..145492 共 109,338 行**（http_client v2 门起）；
后段新形状预判同 round3：tuple_raw 表、Buffer/String 拼装
（hpack 段）、Dyn_loader/Dlcodec/Tui 外部 emit 调用、尾部
stub 循环。复现：`sh oracle/build.sh && python3
tools/gen_scenarios.py && python3 build.py && python3 tools/gate.py`。
