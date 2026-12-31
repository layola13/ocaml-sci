# sart 第五轮 线程1/8 emit_builtins 批量第四批（2026-12-31）

帮助对象：我自己后端。结论：**源区间 56199..79496 共 23,298 行
全转，行账 accounted 23,298/23,298，人工队列空；10 个 scenario
与 OCaml oracle 段输出逐字节一致，模板 sha 85/85 且 85/85 模板
至少在一个 scenario 实际发出，rattle 探针 exit 42。**
未 push，bob/sci 未碰，sart-wt 只读未改（git status 空）。
默认不可变+let mut（仅生成器循环计数）。

## 区间（+20k 延到语句边界）

batch1 9641..15467、batch2 15468..36154、batch3 36155..56198。
本批 **56199..79496**：56199 起 +20k 落在 sa_toml 门
（73966..79496，单个 exists_undef + 单个 5,520 行模板）内部，
故延到该门结束——+20k 后第一个语句边界。累计
9641..79496 共 69,856/135,852 行（51.4%）；本批后剩余
**79497..145492 共 65,996 行**（unix sockets 门起）。

## 变换（tools/transform.py → src/batch4.rt 22,900 行）

行账：模板 span 22,468 行（85 个 const T4_nnnn，470,232B）、
条件行 590、代码变换 189、生成器行 47、注释 4、blank 0、
手工 pattern 0。沿用 batch3 变换器（P1..P9），本批扩模式：

- P10 `if COND then e {|..|};`（无 begin，hmac/uuid/pem 子门
  与 bytes_buffer grow 门 73126）→ if 块单模板。
- P6' List.iter 元组表字段扩 bool：(nm,true)、(nm,0,true)、
  (nm,true,0) → 静态表字段类型逐列推断（i64/bool），8 个
  生成器（ws_frame_build masked 变体、udp addr/io/clone/
  nonblock、net_udp io/recv_from、multicast 桩表）。
- P3' sprintf 参数 concat 括号泛化：`(lp ^ "bad1")`、
  `(".Ludpaddr_" ^ nm)`；if-then-else 整数参数
  `(if is_send then 44 else 45)` 沿用。
- P4' 多行条件：exists_undef 原始名单跨行且后缀
  `|| !gate_http_server_v2 || exists_undef {|..|}` 二段名单
  （57694/66499/67957 三处 mega 门）；`!gate_tls_shaped_undef`
  是 OCaml 解引用 → env.gate_tls_shaped_undef，prelude 按序言
  9779..9780 精确计算（declared&&!defined 且前缀
  sa_std_tls_shaped_），cookie 门 67957 用。
- 无条件发出照转（72969 b64urltab，空 scenario 段 1,207B
  非空与 oracle 一致，非误转）。

内容覆盖：net error/platform/name、raw_socket/poll/udp
recv_msg/multi、ws frame parse/unmask/build、url_parse、
tls/http mega sha256 块、net sha256_hex/ja4/ja3/ws_accept、
host/thread_local/crypto、hash alloc、md5/sha1/256/384/512、
hmac(+hex)/pbkdf2/hkdf、deno uuid/pem、cookie、base64url、
bytes_buffer(+grow)/fmt_buffer、udp 全家+net_udp+multicast、
sa_toml 文档层整门。

## 门禁（tools/gate.py，logs/gate.log）

Oracle 段差分：round3 逐字 oracle 副本（oracle/src +
manifest）仅在区间两端插入 `e "@@BATCH4_START/END@@"` 两行
（oracle/build.sh，插入点为唯一精确行匹配，oracle 行
49980/73278），gate 抽标记间字节与 rattle emit_batch4 全量
比对（非前缀）。Scenario 名单由 tools/make_scenarios.py 从
区间非模板代码提取 393 个名字生成：

1. 模板 sha：85/85 OK（源 raw 复算 + 生成 const 比对）。
2. rattle 探针：build.py 编译 rc=0（--unproved，std .rti
   复用，compile 0.069s），运行 exit 42，二进制 913,760B。
3. 字节 diff 10/10 OK（负控 1 字节变异被检出），模板覆盖
   85/85 实际发出：

| scenario | batch4 B | oracle 段 B |
|---|---|---|
| 01_empty | 1,207 | 1,207 |
| 02_all_extern_static | 481,592 | 481,592 |
| 03_all_extern_thr_static | 481,592 | 481,592 |
| 04_all_extern_thr_dynamic | 481,592 | 481,592 |
| 05_all_defined_static | 287,360 | 287,360 |
| 06_all_normal_runtime | 481,592 | 481,592 |
| 07_subset_mixed | 432,140 | 432,140 |
| 08_called_only | 1,207 | 1,207 |
| 09_gate_prefixes_only | 287,360 | 287,360 |
| 10_defined_suppression | 213,183 | 213,183 |

注：05 与 09 段字节全同（sha 同）——cookie/sha mega 门含
`!gate_http_server_v2` 解引用项，any-gate 一开即发，与
defined 状态无关，两侧一致，非误转。10 专测 defined 抑制
子门（hmac_sha1 已定义桩抑制、base64url_encode 已定义经
rsa extern 仍抑制、bytes append 已定义+append_byte extern
grow 仍发）。09 专测 gate 前缀单独触发（http_server
websocket any-gate + tls_shaped undef-gate，名字均不在
exists 名单内）。未覆盖：带证明档（--unproved）；thr/dynamic
本区间无分支（03/04 与 02 同字节，oracle 同）；xmm15 本
区间未用。

## 错误

无。变换首跑人工队列空、行账闭合；oracle/rattle 首编 rc=0；
gate 首跑 10/10 逐字节一致。无实测错误需修。

复现：`python3 tools/make_scenarios.py && sh oracle/build.sh
&& python3 build.py && python3 tools/gate.py`。
下一批：79497 起（unix sockets 门）约 20k 延语句边界。
