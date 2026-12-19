# RESULT-WASM-UNIT102 — 二进制瘦身定价试形

Muse DM 67211 派单接续（101d 收官后接二进制
瘦身定价试形；契约项 export/import 名缩短与
memory64 不动）。基线远端 fa056dcf（unit101
收官）。本段只加定价工具与文档，未改编译器
代码，未落地新二进制——落地与否等 Muse 裁决。

## 体积构成定价（tools/wasm_slim_pricing.py）

full sa 24,194,296B。节构成：.data 8,691,240
/ .rela.dyn 5,053,416 / .text 4,735,194 /
.debug_* ~1.2MB / .eh_frame 247,632。
frametable 合计 5,971,176B（.data 主体），
其中 Emit_asm 4,479,896、Interp 780,904、
Emit_wasm 188,304、Tls_server 77,768、
Flattener 68,168。模块对象：emit_asm.o
20,989,080、interp.o 3,768,816、
dyn_loader_asm.o 882,808、emit_wasm.o
834,576、tls_server.o 469,816、
ssh_transport.o 437,664。emit_builtins 单函数
文本 2.46MB 是 frametable 膨胀源（巨函数
call site 密度）。

strip：full 24.2→19.3MB、启动不变
（17.0→17.3ms）；release profile 体积/启动
均无收益（unit101 复测）。启动 14.5ms/进程
为模块初始化 + frametable 注册绑定，GC 参数
不可压（unit101c）。

## 试形（同库子集链接）

关键事实：ocamlopt 只链接 sci.cmxa 中被引用
的 unit，未引用模块自动丢弃——瘦身形只需在
bin/dune 加 executable stanza over 同一 sci
库，无需拆代码。试形 main 仅 check /
check+build-wasm 两命令（GC minor heap 同
101b 设定）：

- slim_check（Flattener+Referee）2,326,776B
  （-90%），help 17.1→2.9ms，hello check
  17.5→3.1，string_index check 74.0→62.6，
  963 check 96.1→83.3。
- slim_wasm（+Emit_wasm）2,991,400B（-88%），
  help 3.1ms，si_check 60.2，963 82.4，
  si_build 160.2→141.1（-12%）。
- slim_wasm 发射与 full 逐字节同（examples
  每 6 取 1 共 30 例 0 diff）。

聚合口径：423 输入 check 墙钟 startup 占
~82%（unit101a），瘦身形把每进程地板
14.5→~1.5ms，普查 1942 进程量级省 ~25s
墙钟（串行口径）。

## 待裁决

是否落地 bin/sa_check.ml / bin/sa_wasm.ml
（或合并为 sa-slim 多命令）+ dune stanza；
命令面取舍（check/build-wasm 之外是否带
run/build-js 等，各加模块体积已定价）；
full sa 是否保留全命令面不变。契约项
export/import 名缩短与 memory64 未动。
