# RESULT ruili-c examples/corpus 重扫 (2026-12-18, E 类五族后)

基线：`ruili-c` 头 `c6ab0b8ea23b08c994c83d2b4f9a9a98729ba462`
（已推送远程），本机 `~/workspace/ocaml-sci`，工作树干净，
未连 25027，OCaml 5.3.0/dune 3.25.0，TMPDIR 指 workspace。
全量基线 595 passed; 0 failed。

## 口径

同上次 resweep 口径：`~/workspace/ocaml-sci-tmp/sweep.py` 抽
`test/test_sci.ml` 内嵌含 `@main`/`@ffi_wrapper main` 程序 +
`examples/` 3 例，逐例解释器 `sa run` 对 `sa build-c` +
`cc -std=c99 -O1 -lm` 运行，exit/stdout 逐字比对，5s 超时，
4 线程并行。旧 sweep.jsonl（187 例）备份
`sweep-prev-resweep.jsonl`，按程序 hash 对照。

语料集合与上次**完全相同 187 例**（hash 集差为空）：E 类五族
与 -0.0 段新增探针均用变量拼接 prelude，抽取器按既定口径
跳过，未入扫（同前段登记）。口径未变，对照干净。

## 新旧分类对照（187 例）

| 类 | 旧 | 新 | 说明 |
|---|---|---|---|
| match | 51 | **59** | +8 由 stub_surface 转化（E 类五族） |
| match_stub | 20 | 21 | +1 malformed_src（见下） |
| stub_surface | 51 | **42** | 8 转 match、1 转 match_stub |
| emit_reject | 56 | 56 | 未变（上次 53+新增 3 merge 拒探针） |
| timeout | 9 | 9 | 同 9 例，edsign 仍解释器负载超时 |
| mismatch / cc_fail | 0 / 0 | **0 / 0** | 无新缺陷 |

stub_surface → match 8 例：regex_src、yaml_src、yaml2_src、
toml_src、toml2_src、tomlscalar_src、multipart_src、
jsonstream_src——E 类五族（multipart/regex/json/toml/yaml）
扩面的直接转化，无一例反向退化。

malformed_src stub_surface → match_stub：E 类名退出 stub 面后
仅剩 sa_cookie_parse_set_cookie 弱 stub（F 类），哨兵路径恰与
解释器同结果（ok）。cookie 本身未扩面，不算转化。

edsign_src：sweep 时解释器 5s 超时、C 侧 rc=0；手工单跑
解释器 3.1s 跑完 ok。4 线程并行负载波动，非缺陷（同上次）。

## 剩余 stub 面

新扫 stub 诊断 distinct **167 名**（旧 208，-41；同口径含
c_err 500 字符截断伪名 sa_std_tu/sa_ts_p 两轮皆有）。
高频（prog 数）：sa_std_ssh_client_connect 12、
sa_std_ssh_auth_password 6、sa_std_ssh_supported 6、
sa_std_ssh_server_accept/listen 各 5、sa_std_ssh_exec 4、
sa_std_ssh_session_close 4、sa_ts_available 3、
sa_http_client_new 与 _v2 各 3、sa_keyring_available 3。
前缀 distinct 分布：sa_http_client 30、sa_http_server 19、
sa_std_tls 18、sa_std_ssh 17（旧 20，buffer 三臂随 D 类
退出）、sa_net_udp 6、sa_std_tui 6、sa_net_addr 4、
sa_std_dtls 4、sa_std_ws 4——全是句柄树/IO/有状态面
（F 类）与 C 类能力探针，纯函数与 E 类句柄面已无剩余。

stub_surface 42 例中 6 例解引用哨兵 null 段错误（旧 13 例，
yaml/regex/toml/multipart 等 7 例随 E 类转化退出；余
timep×2/scope/http2settings/netif/src，诊断响亮在先，
非静默）。

## 探针

无 mismatch/cc_fail，无 emit_c 缺陷要修。新增 1 例组合探针
钉 E 类转化路径（源先经解释器核期望 ok，手工 build-c 双
ok，-pedantic-errors 过）：sweep_match_combo_e（json
parse/get_i64 + toml parse/get_string 缺路径 + yaml
parse/kind + regex compile/match + multipart parse/count，
13 检查，含 fs_next 1000000 与 next_handle 100000 两计数器
交错句柄值钉死）。

手工差分时 gcc 报 sa_cx_json_get_i64 的 code
maybe-uninitialized 警告：obj_child 返回 NULL 时写 code，
gcc 无法证明，属假阳性观察，登记不修。

提交链：checkpoint `801c32f`（探针入 test_sci）→
`8d49347`（补 ERR_MSG const，本地 prelude 无此名，首跑
全量该例 trap UnknownRegister 如实登记）→ 本 RESULT。

全量 **596 passed; 0 failed; 0 skipped**（595+1 探针），
无新失败名，sweep_match_combo_e ok。首跑 594/2（combo_e
编码缺陷 + tls mtls 预存 flaky），修正后全绿。

## 残差

- 剩余 stub 167 名为 F 类句柄/IO 面 + C 类能力探针（muse
  已裁 C 类不镜像）+ ts（已裁 runtime 强符号）；真 runtime
  强符号覆盖是既定路线。
- timeout 9 例同上次：server×3、m 双侧超时，
  httpfetch/httpasync/rsaoaep/rsakeygen 解释器等网络/慢，
  edsign 解释器负载波动；非 emit_c 缺陷。
- 变量拼接内嵌程序（E 类探针等）与 sci demos 仍未入扫；
  sweep 脚本/JSONL 在 `~/workspace/ocaml-sci-tmp/`
  （staging，不入仓）。
- weak stub 哨兵、abort-vs-sentinel、AGENTS.md deferred、
  emit_asm 分叉、json 空 key 崩溃对齐等前段残差未变。

代推请求：请主会话推送分支 `ruili-c` 本头并回读
（本段未自行推送）。
