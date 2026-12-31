# sart 第五轮 线程3/8 emit_builtins 批量第六批（2026-12-31）

帮助对象：我自己后端。结论：**源区间 105328..125548 共 20,221 行
全转，行账 accounted 20,221/20,221，人工队列空；13 个 scenario
与 OCaml oracle 段输出逐字节一致，模板 sha 44/44 且 44/44 模板
至少在一个 scenario 实际发出，rattle 探针 exit 42。**
未 push，bob/sci 未碰，sart-wt 只读未改（git status 空）。

## 区间协调（不重叠标注）

已落地：batch1 9641..15467、batch2 15468..36154、
batch3 36155..56198。batch4/batch5 为本轮并行线程，各从 56199
起约 20k；其语句边界最远候选终点为 79496（toml 门
73966..79496）/ 105327（tls 门 98115..105327 结束）。本批取
**105328..125548**：105328 是 105327 之后第一个语句（tls
probe surface 模板起），终点延到 +20k 后语句边界（netx 门
124752..125548 结束），无论 batch4/5 收在哪个 ~20k 边界都不
重叠。若 batch5 实际收在 105327 则四批连续无空档；若收在
98114（其前一边界），则 98115..105327（7,213 行）为协调
空档，组装时需补。本批后剩余 **125549..145492 共 19,944 行**
（约一批 batch7 收尾）。

## 变换（tools/transform.py → src/batch6.rt 20,238 行）

行账：模板 span 20,122 行（44 个 const T6_nnnn，414,480B）、
条件行 27、注释 37、代码变换 9、手工 pattern 24、blank 2。
区间形状极干净：44 个 `e {|..|}` 模板、7 个门
（exists_undef dtls/tls_server、tls_shaped、http2、netx；
declared&&!defined ssh_auth_keyfile；`if not dynamic` ×2）、
`e ".."` ×3、注释。沿用 round4 batch3 变换器模式，无新模式；
唯一手工 pattern：HPACK 表生成 124716..124739 → prelude
`emit_hpack_tables`（huff .long 对、static strings %S 引号
blob、static entries 四元组、ack frame 标签），数据 const
HPACK_HUFF（257 对）/ HPACK_STATIC（61 对）由变换器从
lib/hpack.ml 机械抽取，sha 入 manifest；OCaml `%S` 引号在
prelude 手写 `ocaml_quote`。

**enclosing 门（差分抓获并已修）**：区间同时套在
gate_http_mega 块（src 28786）与 src 97616
`exists_undef {|261 名|} || !gate_http_server_v2 ||
exists_undef {|3 名|} || !gate_http_server_v2` 块内（`!` 是
OCaml 解引用）。首版只查 mega，mega-only / all-defined 两
scenario oracle 段为 0 而本批误发 166,125B；补 guard 后
（名单由变换器从源 97616..97735 抽取、gate_http_server_v2
按序言 9697..9700 在 prelude 计算）全过。单名 oracle 探针
另钉死：sa_netx_init / sa_std_ssh_supported / sa_ts_available
/ sa_std_http2_supported 单独声明均触发段（无额外 tls_shaped
enclosing 门），gate_http_server_v2 名字 defined 时仍触发
（析取项真实）。

## 门禁（tools/gate.py，logs/gate.log）

Oracle 段差分：round3 逐字 oracle 副本仅在区间两端插入
`e "@@BATCH6_START/END@@"` 两行（oracle/build.sh，唯一精确行
匹配，oracle 行 99109/119330），gate 抽标记间字节与 rattle
emit_batch6 全量比对。标记在 mega/enclosing 门内，门关的
scenario 无标记、段定义为空且 emit_batch6 必须发 0B。
Scenario 名单由 tools/make_scenarios.py 从区间非模板代码
提取 36 个名字生成，另加 mega/enclosing/gate_http_server_v2
三个钉 guard 的 scenario。

1. 模板 sha：44/44 OK（源 raw 复算 + 生成 const 比对）；
   发射覆盖 44/44。
2. rattle 探针：build.py 编译 rc=0（0.126s，--unproved，
   std .rti 复用），运行 exit 42。
3. 字节 diff 13/13 OK（负控 1 字节变异被检出）：

| scenario | batch6 B | oracle 段 B |
|---|---|---|
| 01_empty | 0 | 0 |
| 02_mega_only_static | 0 | 0 |
| 03_mega_only_dynamic | 0 | 0 |
| 04_all_extern_static | 422,186 | 422,186 |
| 05_all_extern_dynamic | 417,511 | 417,511 |
| 06_all_defined_static | 0 | 0 |
| 07_all_normal_runtime | 422,186 | 422,186 |
| 08_subset_mixed | 408,734 | 408,734 |
| 09_called_only | 0 | 0 |
| 10_one_per_subgate | 422,186 | 422,186 |
| 11_enclosing_only | 166,125 | 166,125 |
| 12_enclosing_defined_mega | 0 | 0 |
| 13_gate_http_server_v2_defined | 166,125 | 166,125 |

覆盖：tls probe surface + EC/ssh 内部块（无条件段
166,125B）、dtls/tls_server S2、tls_shaped parser、ssh
keyfile/sftp、ts/quic JSON（not-dynamic 臂，dynamic 差
4,675B）、http2/h2c + HPACK 表生成、netx、defined 抑制、
runtime defined=false、enclosing 门三析取项。
未覆盖：带证明档（--unproved）；xmm15 本区间未用；
tui_needed 与本区间无关。

## 产出与剩余

`src/batch6.rt`（20,238 行）、`src/prelude.rt`（env +
gate_http_mega/gate_http_server_v2 + ocaml_quote +
emit_hpack_tables）、`src/app.rt` 探针、`src/manifest.json`
（模板/hpack/enclosing sha + 行账）、
`tools/{transform,gate,make_scenarios}.py`、`oracle/`
（round3 复用，build.sh 重抽重编）、`scenarios/` 13 个、
`logs/gate.log`。剩余 **125549..145492 共 19,944 行**
（ws_client 起，含 ecdsa 门 127914 与尾部 stub/外部 emit，
后者 round4 thread8 已转子集，组装时对账）。
复现：`python3 tools/make_scenarios.py && sh oracle/build.sh
&& python3 build.py && python3 tools/gate.py`。
