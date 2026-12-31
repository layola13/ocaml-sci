# sart 第六轮 线程2/8 emit_builtins 收尾 batch7（2026-12-31）

帮助对象：我自己后端。结论：**源区间 125549..145492 共 19,944 行
全转，行账 accounted 19,944/19,944，人工队列空；15 个 scenario
与 OCaml oracle 段输出逐字节一致（含 tui_needed 返回），模板
sha 87/87 且 87/87 模板至少在一个 scenario 实际发出，rattle
探针 exit 42。** 未 push，bob/sci 未碰，sart-wt 只读未改
（git status 空，头 7d89e3b）。默认不可变+let mut（仅 env 门
计算与循环计数）。

## 区间与结构

batch1..6 已转 9641..125548（空档 97616..105327 tls mega 门
归其他线程）；本批 125549..145492 是 emit_builtins 尾批，
转完后除空档外全函数覆盖。结构两段：

- 125549..135358 在 src 97616 enclosing 门内（exists_undef
  261 名 || !gate_http_server_v2 || exists_undef 3 名 ||
  !gate_http_server_v2，`!` 是 OCaml 解引用；135358 `end;`
  关闭）：ws_client、x509/ECDSA P-256+P-384（fe_*/q* helper
  调用点）、x25519、AES-GCM、Ed25519、RSA jwk/pkcs1/oaep/
  keygen、常量表。emit_batch7 头部重查 enclosing 门（名单
  由变换器从源 97616..97735 抽取，sha 入 manifest）。
- 135359..145492 顶层：Dyn_loader/Dlcodec 分发、bcrypt/
  keyring（not-dynamic 臂）、fs_dir_entries_bulk、pg、mysql、
  Tui_asm 调用、stub 循环、返回 !tui_needed。emit_batch7
  返回 bool tui_needed。

新门 gate_ecdsa_pfx_undef（127914，P-384 块析取项）：prelude
按序言 9778..9792 精确计算（declared 未 defined 且前缀命中
12 个前缀之一）；scenario 03（ssh_supported 单名，pfx 开、
P-384 块出 149,434B）与 04（v2 defined，enclosing 靠解引用
开、pfx 关，103,621B）成对钉死。

## 变换（tools/transform.py → src/batch7.rt 19,401 行）

行账：模板 span 19,002 行（87 个 const T7_nnnn，421,047B）、
条件行 526、代码变换 243、手工 pattern 146、注释 18、blank 9。
手工 pattern（prelude / round4 thread8 复用）：

- fe_* helper 定义 127474..127506、q* 定义 127916..127937 →
  prelude 函数（sl/qsl、fe_call/qcall 及 mul/add/sub/pow/copy/
  zero/is_zero），调用点机械变换（243 行代码变换主体）。
- 分发 135359..135410 → emit_dyn_dispatch；tui+stub+return
  145454..145492 → emit_tui_asm + emit_stub_loop +
  tui_needed(env)；外部本体（Dyn_loader/Dlcodec/Tui/Quic_h3
  + BUILTIN_EXTERNS_RAW）round4 thread8 generated.rt 逐字
  复用（10,576 行，sha256 e6f5818e… 入 manifest，gate 校验
  app.rt 内含原文）。
- prelude env 合并 batch6 门语义与 round4 tail（Sig kind/fid、
  sanitize/fn_label/stub、dyn 表生成器拼接原文 sha
  0ccb50ce…）；gate_http_server_v2 按序言 9697..9700 计算。

## 门禁（tools/gate.py，logs/gate.log）

Oracle 段差分：round3 逐字 oracle 副本（oracle/src+manifest，
经 round5 thread3 拷贝，文件 sha 与 sart-wt 现源一致，
sa_regalloc 为既有 stub 适配）插入三标记（oracle/build.sh，
上下文序列唯一锚定）：START 在 125549 前（enclosing 门内，
门关时缺席、gated 段定义为空）、MID 在 135359 前、END 在
145492 `!tui_needed` 前；段 = gated(START..MID) + tail
(MID..END)，与 emit_batch7 全量比对，tui_needed 与 oracle
stderr 比对。Scenario 名单由 tools/make_scenarios.py 从区间
非模板代码 + enclosing 名单提取 275 个名字生成，另加
tui/stub extras。首版 MID 标记误插条件中间（135380 then 前）
oracle 编译报错，改上下文锚定后全过；无字节 diff 失败。

1. 模板 sha：87/87 OK（源 raw 复算 + 生成 const 比对）；
   发射覆盖 87/87；外部复用 sha OK。
2. rattle 探针：build.py 编译 rc=0（0.265s，--unproved，
   std .rti 复用），bin/app 1,047,280B，运行 exit 42。
3. 字节 diff 15/15 OK + tui 15/15（负控 1 字节变异被检出）：

| scenario | batch7 B | oracle 段 B | gated/tail |
|---|---:|---:|---|
| 01_empty_static | 0 | 0 | 0/0 |
| 02_empty_dynamic | 0 | 0 | 0/0 |
| 03_enclosing_only | 149,434 | 149,434 | 149,434/0 |
| 04_gate_http_server_v2_defined | 103,621 | 103,621 | 103,621/0 |
| 05_all_extern_static | 481,422 | 481,422 | 231,222/250,200 |
| 06_all_extern_dynamic | 648,547 | 648,547 | 231,222/417,325 |
| 07_all_defined_static | 127,345 | 127,345 | 103,621/23,724 |
| 08_all_normal_runtime | 480,440 | 480,440 | 231,222/249,218 |
| 09_subset_mixed | 395,154 | 395,154 | 187,108/208,046 |
| 10_called_only | 0 | 0 | 0/0 |
| 11_dynamic_dispatch_only | 342,905 | 342,905 | 149,434/193,471 |
| 12_dlcodec_bcrypt_defined | 24,520 | 24,520 | 0/24,520 |
| 13_pg_mysql_fs_only | 181,700 | 181,700 | 0/181,700 |
| 14_tui_stub_static | 41,671 | 41,671 | 0/41,671 |
| 15_object_dynamic | 599,934 | 599,934 | 196,435/403,499 |

覆盖：ws_client/x509/ECDSA 双曲线 helper 生成/x25519/
AES-GCM/Ed25519/RSA 四门、enclosing 三析取项、ecdsa_pfx
开/关对、dynamic 分发四臂+dlcodec 双臂、bcrypt/keyring
defined 抑制与 not-dynamic 臂、pg/mysql/fs、tui 全节+stub
（unknown/export/sanitize）、runtime defined=false+stub 跳过、
object 模式、called-only 全关。未覆盖：带证明档
（--unproved）；差分只覆盖 15 个 scenario 门组合，非全组合
证明；xmm15 本区间未用。

## 产出与剩余

`src/batch7.rt`（19,401 行）、`src/prelude.rt`（628 行）、
`src/app.rt`（30,652 行探针）、`src/manifest.json`（模板/
enclosing/外部复用 sha + 行账）、`tools/{transform,gate,
make_scenarios}.py`、`oracle/`（build.sh 三标记重抽重编）、
`scenarios/` 15 个、`logs/`。emit_builtins 剩余仅空档
**97616..105327（7,712 行 tls mega 门，含 emit_dtls_server_asm
调用）**归其他线程；组装时 batch1..7 的 Env/prelude 合并、
enclosing 门与各批 helper 去重（本批 ENCLOSING_UNDEF 与
batch6 同源同名、emit_dyn_dispatch/emit_tui_asm/emit_stub_loop
与 round4 tail 同名）。
复现：`python3 tools/make_scenarios.py && sh oracle/build.sh
&& python3 build.py && python3 tools/gate.py`。
