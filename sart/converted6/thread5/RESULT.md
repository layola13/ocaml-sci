# sart 第六轮 线程5/8 整链接 batch4-6 + b64 表整 .s 逐字节全等差分（2026-12-31）

帮助对象：我自己后端。结论：**整链 delta 1,207B → 0**——
hello/fib/args8/alloc 整 .s 与 OCaml 原版逐字节全等，batch4
无条件发出的 `.Lb64urltab`/`.Lb64url_rev` 两表（1,207B）已闭；
batch4/batch5 触发样本整 .s 亦全等（201,597B / 115,797B）；
batch6 触发样本 sart 是 oracle 的纯子序列，差额全部是未转的
空档+尾部两块纯 insert，batch4-6 链接本身 0 差异字节。
未 push，bob/sci 未碰，sart-wt 只读未改（git status 空，
头 7d89e3b）。

## 组装（build.py 机械拼装，断言守卫）

基座 round5 thread6 整链（batch1-3）原样拷贝 parts/samples/
obj_parse/obj_encode；新增件插入 builtins 模块同一
`@@BATCH123@@` 标记处，glue 按源序依次
`emit_batch1..6`：

| 件 | 来源 | 说明 |
|---|---|---|
| 18c batch4 | round5 thread1 `src/batch4.rt` 22,900 行 | 源 56199..79496，含 b64url 表（T4_0053 起） |
| 18d batch5 | round5 thread2 `src/batch5.rt` 17,958 行 | 源 79497..97615 |
| 18e batch6 | round5 thread3 `src/batch6.rt` 20,238 行 | 源 105328..125548，含 enclosing 门 guard、HPACK/ENCLOSING const |
| 17b HPACK helper | round5 thread3 prelude 手工段逐字抽取 62 行 | `ocaml_quote` + `emit_hpack_tables` |

Env 核对：基座 prelude Env 是 batch4-6 门字段超集
（gate_http_server_v2/gate_tls_shaped_undef/gate_http_mega/
dynamic 全有），顶层 const/fn 名与既有 parts 0 碰撞
（batch4/5/6 顶层名 86/137/49，脚本核）。`src/app.rt`
126,208 行，rattle 编译 rc=0 约 1.1–1.3s（--unproved，
std .rti 复用），`bin/sa` 4,604,552B，首编 0 错误。

未转区间（差额来源）：空档 97616..105327（tls mega 门，
8,712 行）+ 尾部 125549..145492（19,944 行）。

## 差分（diff_check.py → logs/diff.log，fails=0）

口径 `SA_NO_INLINE=1 SA_NO_CONSTPROP=1 SA_DCE=no`，relax 开。
Oracle 复用 /tmp/sart-r4t6-ocaml，跑前验其 lib/+bin/ 与
sart-wt（7d89e3b）`diff -rq` 空。样本自写（触发样本新增
b4_net_toml_b64 / b5_unix_mlkem / b6_netx_http2 / gate_v2 /
defined_suppress）。

| 样本 | sart .s | OCaml .s | delta | 裁定 |
|---|---:|---:|---:|---|
| hello | 57,380 | 57,380 | **0** | 全等（原差 1,207B b64 表闭） |
| fib | 58,265 | 58,265 | **0** | 全等 |
| args8 | 58,359 | 58,359 | **0** | 全等 |
| alloc | 60,047 | 60,047 | **0** | 全等 |
| b4_net_toml_b64 | 201,597 | 201,597 | **0** | 全等（net error+base64url+toml 门） |
| b5_unix_mlkem | 115,797 | 115,797 | **0** | 全等（unix+mlkem 门） |
| defined_suppress | 61,774 | 61,774 | **0** | 全等（defined 抑制 toml 门） |
| modify_allocst | 61,452 | 61,764 | 312 | 纯 insert：尾部 extern ocaml_modify_st stub（原差 1,519，b64 1,207 已闭） |
| b6_netx_http2 | 617,706 | 930,381 | 312,675 | 纯 insert 两块，见下 |
| gate_v2 | 683,532 | 996,368 | 312,836 | 纯 insert 两块，见下 |

b6/gate_v2 差块分解（行 opcode，sart 侧 0B、无 replace/delete）：

- 空档段 **163,241B**：oracle `# === probe/JSON buffer family`
  起、止于 batch6 首模板 `# tls client/server/shaped probe
  surface` 之前，即源 97616..105327 mega 门段。
- 尾部段 **149,434B**（b6）/ **149,595B**（gate_v2）：
  `sa_std_ws_client_supported:` 起、止于 `sa_f_main` 之前，
  即源 125549..145492 段（两样本尾部门触发量差 161B）。

即 batch6 本体（含 HPACK 表、enclosing guard）在整链中与
oracle 逐字节对齐；开 mega/enclosing 门时差额 = 空档+尾部，
不开时整 .s 全等。b64 表普查：10 样本两侧
`.Lb64urltab:`/`.Lb64url_rev:` 定义各恰 1 处。

附带门禁：hello/fib/args8/alloc 三路运行（sart .s / OCaml .s /
sart --emit-obj .o）stdout+rc 一致；obj_encode（relax 开）
.o sha 与 OCaml encode 一致（hello 27,496B，含 b64 表的
+320B 已兑现）；10 样本两侧 .s `as` 汇编 rc=0 且全等样本
.o 大小相同；负控 1 字节变异被检出。

obj_encode 覆盖缺口（两侧同拒，非 .s delta）：b4 样本
`fchs` 未知助记符、b5 样本 `jz 1f` 本地标签操作数，
sart 与 OCaml encode 同行同文拒绝（reject parity 已断言）。

## 剩余 / 下一步

1. 空档 97616..105327（mega 门，含 emit_dtls_server_asm
   helper 本体）+ 尾部 125549..145492 转完后，b6/gate_v2/
   modify 三样本 delta 应归 0，整 .s 全等面扩到 mega 门。
2. obj_encode 补 `fchs` 等 x87 助记符与 `1f` 本地标签，
   否则 batch4/5 触发程序直出 .o 仍拒（.s 路径无碍）。
3. inline/constprop/DCE 接线后去掉差分 env 关（其他线）；
   dynamic/object/runtime 姿态接 batch4-6（round5 thread8
   基座仍 batch1）。

复现：`python3 build.py && python3 diff_check.py`
（oracle 复用 /tmp/sart-r4t6-ocaml）。
