# RESULT ruili-c D 类整族扩面 (2026-12-17)

基线：`ruili-c` 头 `49460595b89148dbe53ac695187c0a463b4c9fb6`
（已推送远程），本机 `~/workspace/ocaml-sci`，工作树干净，
未连 25027，OCaml 5.3.0/dune 3.25.0，TMPDIR 指 workspace。
全量基线 584 passed; 0 failed（tls mtls 预存 flaky）。
muse relay 60582 裁定：D 类整族扩，不切分（宣称面文本逐字
镜像）。盘点见 RESULT-ruili-c-stub-d-20261217.md，fs_next
共享计数器结论见 RESULT-ruili-c-stub-e-20261217.md。

提交链：checkpoint `a986e31c7b7f8c25f9acce07f67f7f0a69510b0d`
（4 族探针入 test_sci，替换 stub_d 6 例）→ 实现
`b0a1e3b1aae81d5c9a2ff1ab31202f273a95657b`
（lib/emit_c.ml +1028/-1）→ 本 RESULT。

## 扩面名清单（38 core）

- 常量生产者 11：sa_std_quic_capabilities_json（fam quic，
  237B）、sa_std_quic_constants_json（quic，298B）、
  sa_std_http3_constants_json（quic，108B）、
  sa_std_dtls_status_json（dtls，82B）、
  sa_std_tls_server_status_json（tls_server，88B）、
  sa_std_http2_status_json（http2，260B）、
  sa_std_tls_client_status_json（tls_client，90B）、
  sa_std_http2_constants_json（http2，651B）、
  sa_std_http2_get_default_settings_json（http2，201B）、
  sa_std_http2_sensitive_headers（http2，88B）、
  sa_std_ws_client_status_json（ws_client，79B）。
  out null 返 -22，否则先清 out 槽、句柄写 out、返 0；
  文本含 supported:true/libnghttp2 等宣称面逐字镜像，
  不切分。
- sa_std_http2_nghttp2_version_json：out null 返 -22，
  否则清槽返 -22，无句柄。
- sa_std_http2_get_packed_settings /
  sa_std_http2_get_unpacked_settings_json（fam http2）。
- buffer 三臂 8 族 × 3 = 24 名：quic/dtls/tls_server/
  http2/ws_client/tls_client/tls_shaped/ssh 的
  sa_std_<fam>_buffer_data/len/free。fam 校验表读数，
  跨族/未命中/已 free 返 null/0；free 命中返 0，
  跨族/未命中/double-free 返 -22，h=0 返 0；ssh_free
  异例照抄：任何未命中（含 h=0、负句柄）返 2。
  负句柄（i64 < 0）三臂全未命中，同解释器。

形态：新建 sa_probe 表（句柄+fam+文本拷贝，append-only）
与 sa_fmt 表并存，不复用（基数/fam/free 码四处分叉，
D 盘点已登记）；句柄取共享计数器 helper sa_fs_alloc
（sa_fs_next 初值 1000000，单调不复用），E/F 句柄族
（json/regex 等）后续复用同一 helper 保持跨表唯一与
交错跳号序列。helper 块 sa_cx_probe_*/sa_cx_j* 仅声明
时发出，SA_CORE_LINK，arity 不符回落 weak stub；
零新链接依赖。

## packed 的 JSON 解析裁剪登记

packed 依赖解释器 json_parse_document。本段只镜像
packed 观测到的最小子集（sa_cx_jparse_*，约 380 行 C），
不扩 E 类 json 族：kind 标签 0 null/1 bool/2 i64/3 f64/
5 string/6 array/7 object；重复键原位替换保首现位置；
深度 >128 拒；i64 溢出落 f64、非有限 f64 拒；字符串
转义含 \u 与代理对、控制字符拒；数字形严格
（01/+1/.5/1. 全拒）。settings 校验/打包逐字镜像：
customSettings ≤10 条（去重后计数）、标准 id
[1,2,3,4,5,6,8] 跳过、键走 OCaml int_of_string 语义
（+9/0x10/0o11/1_0/10_ 接受，空格/0x_10/溢出 63-bit
拒）、数值 json_number 口径（i64/f64 整数值
0..4294967295）、逐键域校验、append 序
custom→1→3→4→5→6→2→8、maxHeaderSize 优先于
maxHeaderListSize、坏输入 r=-22 且 out 清零、
json null/零长按 "" 解析失败、负长按 "\0" 失败。
unpacked 无解析依赖：6B/条，id 6 双字段
maxHeaderSize+maxHeaderListSize，customSettings 恒
末尾，重复标准 id 不去重，buf null（len 0 亦）/
负长/非 6 倍数返 -22 清槽。

## 探针与读数

新增 4 例 emit_c 探针替换 stub_d 6 例，期望值先经
解释器 sa run 逐项核实（常量文本逐字 len+加权字节
校验和、句柄序列 1000000..、跨族 len=0/data=null、
free 全码、packed 47 输入形、unpacked 11 形）：
core_d_consts 70 检查、core_d_buffer_free 63 检查、
core_d_packed 266 检查、core_d_unpacked 382 检查，
合计 781 检查。

- fail-before 全量 **576 passed; 6 failed; 0 skipped**，
  FAIL 正是 4 新探针（consts/packed/unpacked 哨兵
  null 解引用 code=139，buffer_free err）+ asm e2e pty
  与 tls mtls 两预存 flaky（基线 584 - 6 stub_d
  + 4 core_d = 582 例）。
- pass-after 全量 **582 passed; 0 failed; 0 skipped**，
  无新失败名（pty/tls 本轮通过）。
- 手工 build-c 四例 `-std=c99 -pedantic-errors -Wall
  -Wextra` 全过（仅探针源未用 sa_chkb 警告），四例
  ASan/UBSan 无报告（detect_leaks=0；unpacked 空
  fields/custom 未终止串一处 ASan 抓出已修）。

## 残差

- data 指针 identity：解释器 intern 同文本同指针、
  free 后存活；C 每句柄独立拷贝、free 后悬空，
  同 fmt/D 盘点残差类，未变。
- fs_next 跳号：stub 的 F 类生产者不分配句柄，
  与 F 面交错调用时 C 句柄序列与解释器跳号不一致；
  E 类 json/regex 扩面复用 sa_fs_alloc 后该面收窄，
  F 面仍登记。
- partial override 分裂面同 core-link 段：runtime
  只覆盖生产者或只覆盖读数/free，句柄语义分裂，
  无链接期强制；archive 成员不被 weak 引用自动拉取
  同前段登记。
- packed 超大正 jlen 配小 buffer 读越界与既有 core
  同类登记未探；JSON 递归深度 128 与解释器同限，
  C 栈帧大于 OCaml 帧，极深输入栈用量未测。
- weak stub 哨兵、abort-vs-sentinel、AGENTS.md
  deferred、emit_asm 分叉等前段残差未变。

代推请求：请主会话推送分支 `ruili-c` 本头并
ls-remote 回读（本段未自行推送）。
