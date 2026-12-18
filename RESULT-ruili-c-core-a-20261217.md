# RESULT ruili-c A 类 core 扩面 (2026-12-17)

基线：`ruili-c` 头 `b70eff59eb31a9d680e2f0f7ea287d66448a1ef0`，本机
`~/workspace/ocaml-sci`，工作树干净，未连 25027，OCaml 5.3.0/dune
3.25.0，TMPDIR 指 workspace。全量基线 537 passed; 0 failed（tls
mtls 预存 flaky）。muse relay 60270 裁定：A 类扩面含邻名，sa_math
直连带 -lm，hypot/log2 core 镜像，C 类不镜像，210 口径认。

提交链：checkpoint `b175a1d`（8 族探针入 test_sci，差分对拍解释
器）→ 实现 `63ca406`（lib/emit_c.ml +1254/-4）→ 本 RESULT。

## 扩面名清单（31 core + 20 libm 直连）

A 类 17：sa_net_socket_addr_v6_parse_ascii、sa_net_ipv4_parse_ascii、
sa_net_ipv4_format_ascii、sa_net_socket_addr_v6_format_ascii、
sa_base64url_encode、sa_std_url_parse、sa_std_ws_frame_parse、
sa_mfind_u8、sa_time_get_date、sa_time_get_month、sa_b64dec、
sa_b64dec_simd、sa_hexdec、sa_hexdec_simd、
sa_net_socket_addr_v4_parse_ascii、sa_time_get_full_year、
sa_time_set_field。

同族邻名 14：sa_net_ipv6_parse_ascii、sa_net_ipv6_format_ascii、
sa_net_socket_addr_v4_format_ascii、sa_base64url_decode、
sa_mfind_u32、sa_time_get_hours/minutes/seconds/milliseconds/day、
sa_time_iso_from_unix_ms、sa_time_parse_iso、sa_time_format_utc、
sa_std_ws_unmask。

sa_math 直连 libm 20：floor/ceil/sqrt/sin/cos/tan/asin/acos/atan/
atan2/sinh/cosh/tanh/exp/log/log10/expm1/log1p/frexp/pow，SA_CORE_LINK
转发定义，生成 C 带 math.h 与「link with -lm」注释（test harness
已带 -lm 核实，build-c 用户自带）。sa_math_hypot/log2 core static
镜像解释器算法（sqrt(x*x+y*y) 溢出 inf、log(x)/log(2)），非 libm
同名。sa_math_random 有状态仍 weak stub。libm 名（floor…pow、hypot、
log2）入 libc 直连类，程序自声明同名 extern 不再被 stub 劫持。

C 类能力探针不镜像（stub_capability_http2_supported pin 不变）。

## 形态

core 定义 SA_CORE_LINK（GNU/Clang weak，runtime 强符号可覆盖），
arity 不符回落 weak stub。sa_cx_* helper 块逐字镜像 lib/interp.ml：
out 先清零、失败码、cap 口径（format 负 cap 按巨大、截断写前缀且
out_len 清零；base64url 先写 need、cap 无符号比较、顺序照 sci）、
ipv6 段小端布局与最长零段压缩、scope 数字 u32 溢出拒/非数字走
if_nametoindex（__has_include 守卫，无则拒）、url copy_out 顺序与
截断短路、ws 短帧/超长返 9、time civil_parts/set_field/iso 解析
（含偏移、分数位、闰年校验）/format_utc 四格式。time iso/format
走既有 sa_fmt buffer 句柄族。

## 探针（差分对拍解释器）

8 族例 core_net_parse / core_net_format / core_base64url /
core_b64_hex_mfind / core_ws / core_url / core_time / core_math，
源先经 `sa run` 解释器核期望（正常/边界/失败路径，文本面逐字
打印对拍），再入 test_sci；旧 stub_pure 6 pin 删除（族例覆盖），
sqrt pin 改 core 值 4.0。

fail-before 全量 **530 passed; 9 failed; 0 skipped**（5m05s），9 FAIL
正是 8 族例 + sqrt pin（weak stub 哨兵），tls 本轮通过，无其他
失败名。手工 build-c + cc -Wall -Wextra 八例全过（仅手工源未用
const 警告），core_time 过 -std=c11 -pedantic-errors，core_url
ASan/UBSan 无报告（泄漏除外，SA alloc 既有类）。

pass-after 全量 **538 passed; 1 failed; 0 skipped**（5m10s），唯一
FAIL `tls server asm 1302 mtls openssl` 预存 flaky（fail-before
轮通过），537 基线 +8 族例 −6 删 pin = 539 总数，无新失败名。

## 残差

- sa_b64dec null 输入：解释器抛 Runtime_error 退出，C 返 0；
  ws_frame_parse null out 槽：解释器逐槽写后抛错返 9（前槽已
  写），C 同序逐槽检查返 9，一致。url 非空垃圾指针解释器
  decode 失败按缺席处理，C 按有效指针写，属不可辨类。
- scope 非数字区名依赖 if_nametoindex 与本机接口表，探针未钉
  （环境相关）；无 net/if.h 平台拒非数字区名。
- weak stub 哨兵、abort-vs-sentinel、B 类纯重、C/D 类、仓
  AGENTS.md deferred、emit_asm 分叉等前段残差未变。

代推请求：请 muse 代推分支 `ruili-c` 本头并 ls-remote 回读
（fine token ref API 不能上传对象，未自行推送）。bundle
`~/workspace/ocaml-sci-ruili-c.bundle` 已更新至本头。
