# RESULT ruili-c stub 高频纯函数面盘点 (2026-12-17)

基线：`ruili-c` 头 `dde5e153b715aa4c3f68141e99c0906b5ed5de51`，本机
`~/workspace/ocaml-sci`，未连 25027，OCaml 5.3.0/dune 3.25.0，
TMPDIR 指 workspace。全量基线 523 passed; 0 failed（tls mtls 预存
flaky）。本段只盘点 + 探针钉现状分类，不扩 core 表面（扩面属语义
裁定，清单报 muse）。

提交链：checkpoint `d3e436c`（7 分类探针入 test_sci）→ 本 RESULT。

## 计数口径（214 未复现，登记）

examples 段登记「stub_surface 68 例调用 214 个不同 weak-stub
extern」。本段从 sweep 产物（`~/workspace/ocaml-sci-tmp/sweep/
sweep.jsonl`，184 例）复算，214 无法复现：

| 口径 | distinct |
|---|---|
| 动态调用（c_err 诊断名），stub_surface 68 例 | 195 |
| 动态，stub_surface + match_stub 20 例 | 210 |
| 动态，全部类别（含 timeout） | 225 |
| 静态 @extern 声明 stub 类，stub_surface 68 例 | 495 |
| 静态声明+调用点 stub 类，68 例 | 492 |

下文频次以动态 210 名（68+20 例实际调到）为准：prog = 调到该名
的程序数，calls = 诊断总次数。静态声明面（495）远大于动态面，
多数声明未被执行到。214 与任一口径差 4–19，疑为修前 sweep 计数，
请 muse 以本表为准或回示原口径。

## 类别盘点（210 名）

| 类 | 名数 | prog 和 | calls | 说明 |
|---|---|---|---|---|
| A 纯小（core 候选） | 17 | 22 | 45 | 无状态、无 IO、解释器语义可逐字镜像 |
| B 纯重（crypto/unicode） | 22 | 25 | 59 | 纯但实现重（ecdsa/rsa/ed25519/aes/bcrypt/x509/unicode） |
| C 能力探针 | 9 | 17 | 19 | *_supported/*_available 常量 out-store |
| D 常量 JSON/buffer | 9 | 9 | 9 | 常量文本进 probe buffer 句柄 |
| E 句柄树 | 33 | 36 | 49 | json/toml/yaml/regex/multipart/ts 解析树 |
| F IO/有状态 | 120 | 157 | 192 | http/net/tls/ssh/fs/process/pty/tui/task/pthread/keyring/sleep/last_error/DNS/addr 句柄 |

高频头全是 F/C 类（ssh_client_connect 12 prog、ssh_auth_password
6、ssh_buffer_len/exec/supported 各 4）；纯函数面单名频次低，
价值在族覆盖与哨兵碰撞风险，不在单名热度。

## A 类候选清单（按 prog/calls 排序，语义要点）

| 名 | prog | calls | 解释器语义要点（lib/interp.ml） |
|---|---|---|---|
| sa_net_socket_addr_v6_parse_ascii | 3 | 7 | `[ip%scope]:port` → 32B out（16B addr+port LE+pad+scope LE），out 先清零，失败返 0、成功 1，null out 返 0 |
| sa_net_ipv4_parse_ascii | 2 | 6 | dotted quad → 4B out 先清零，成功 1/失败 0（parse_ipv4_ascii） |
| sa_net_ipv4_format_ascii | 2 | 4 | 4B → dotted text，cap 不足写截断前缀返 0 且 out_len 清零，成功写 out_len 返 1；cap 负数按 max_int |
| sa_net_socket_addr_v6_format_ascii | 2 | 2 | 32B 布局读 addr/port/scope → `[ip%scope]:port`（scope 0 省略），余同 format 口径 |
| sa_base64url_encode | 1 | 5 | 顺序：dlen<0 或 null data 返 1；out_len null 返 1；先写 need 到 out_len，cap 无符号比较不足返 9，out null 返 1，成功 0 |
| sa_std_url_parse | 1 | 5 | scheme://[user@]host[:port]/path 拆分，默认端口 https/wss 443 余 80，port 解析容 `+` 前缀与 `_` 分隔、溢出无效，`]` 后垃圾忽略 |
| sa_std_ws_frame_parse | 1 | 3 | RFC6455 头解析，out 槽 fin/opcode/masked/pstart/plen/consumed/mask 4B，短帧/超长（>100000000）返 9 |
| sa_mfind_u8 | 1 | 2 | 子串首现 index；空 needle 返 0，未中/needle 更长/null needle 返 hlen，异常返 hlen。哨兵 0 与「命中 0」碰撞 |
| sa_time_get_date | 1 | 2 | civil_parts(ms) 日（UTC） |
| sa_time_get_month | 1 | 2 | civil_parts 月-1（0-based） |
| sa_b64dec / sa_b64dec_simd | 1+1 | 1+1 | 标准字母表流式解码，遇非法字符停，尾组 2→1B、3→2B，写 out 返字节数；out null 时只计数不写 |
| sa_hexdec / sa_hexdec_simd | 1+1 | 1+1 | 成对 hex 解码，遇非法对停，奇尾丢弃；in/out null 且 len>0 返 0 |
| sa_net_socket_addr_v4_parse_ascii | 1 | 1 | `ip:port`（rindex ':'）→ 8B out（4B+port LE+pad），余同 parse 口径 |
| sa_time_get_full_year | 1 | 1 | civil_parts 年 |
| sa_time_set_field | 1 | 1 | time_set_field(ms, field, value)，未知 field 原样返 ms |

同族未被语料调到、建议一并裁定的 A 类邻名（解释器已实现）：
sa_net_ipv6_parse_ascii、sa_net_ipv6_format_ascii、
sa_net_socket_addr_v4_format_ascii、sa_base64url_decode、
sa_mfind_u32、sa_time_get_hours/minutes/seconds/milliseconds/day、
sa_time_iso_from_unix_ms、sa_time_parse_iso、sa_time_format_utc
（后三者走 fmt buffer 句柄，与 core sa_fmt 族同构）、
sa_std_ws_unmask。sa_net_addr_port/host_len/family/scope_id 是
net_addrs 句柄表读数，非纯函数，归 F 类。

## sa_math_* 族（语料未调到，libm 标注）

23 名：floor/ceil/sqrt/sin/cos/tan/asin/acos/atan/atan2/hypot/
sinh/cosh/tanh/exp/log/log10/log2/expm1/log1p/frexp/pow/random。
random 有状态（rand_state）排除；余 22 纯。其中 20 名与 libm
同名同义（floor…pow、frexp 带 i32 out 槽），可走 libc 直连类
但链接步须带 `-lm`（test harness 已带，build-c 用户自带，须在
扩面裁定中写明）；hypot 解释器是 sqrt(x²+y²)（溢出行为与 libm
hypot 不同）、log2 是 log(x)/log(2)（舍入与 libm log2 可能差
1ulp），逐字镜像须 core static 定义而非直连。

## C/D 类裁定要点

C 类 9 名解释器全是常量 out-store（http2/dtls/ws_client/
tls_server 存 u32 1，quic 存 0，ssh 存 3，tui 存 15，null out
返 -22 或 1 不一；ts_available/keyring_available 是环境探针）。
core 镜像常量等于向程序宣称 C 侧具备该能力，与 stub 现实不符，
是否镜像请 muse 裁定，本段只钉现状（stub_capability_http2_
supported：哨兵 -1 且 out 不动）。
D 类常量 JSON 进 probe_buffers 句柄，须连 buffer_data/len/free
族一起扩，单名无意义；tls_server_status_json 是动态文本
（Tls_server.status_json），非纯常量。

## 探针（钉现状分类，非扩面）

新增 7 例 emit_c 探针，解释器值已手工 `sa run` 核实
（ipv4_parse 192.168.0.1→1；base64url "hi"→0/out_len 3；
month(0)=0；mfind "cd" in "abcd"→2；hexdec "ff00"→2B；
http2_supported 存 1 返 0；floor(2.75)=2.0），生成 C 全走
weak stub 哨兵：stub_pure_net_ipv4_parse（-1）、
stub_pure_base64url_encode（-1）、stub_pure_time_get_month（-1）、
stub_pure_mfind_u8（0，碰撞类）、stub_pure_hexdec（0）、
stub_capability_http2_supported（-1 且 out 不动）、
stub_pure_math_floor（0.0）。

## 读数

全量 **530 passed; 0 failed; 0 skipped**（523 基线 + 7 新探针，
tls mtls 本轮通过），7 新探针全 ok，无新失败名。本段无实现改动，
探针即钉现状，无 fail-before 轮（分类现状与登记一致）。

## 残差

- 214 计数口径未复现（见上表），待 muse 回示或认本表。
- A 类扩面未做，候选清单待 muse 裁定（含同族邻名与 -lm 口径）。
- B 类纯重（crypto/unicode）未评估镜像成本，unicode_normalize
  依赖 unicode 表，crypto 族与 runtime 强符号覆盖路线重叠。
- weak stub 哨兵、abort-vs-sentinel、AGENTS.md deferred、
  emit_asm 分叉等前段残差未变。

代推请求：请 muse 代推分支 `ruili-c` 本头并 ls-remote 回读
（fine token ref API 不能上传对象，未自行推送）。
