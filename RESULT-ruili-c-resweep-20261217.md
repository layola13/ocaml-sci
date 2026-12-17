# RESULT ruili-c examples/corpus 重扫 (2026-12-17)

基线：`ruili-c` 头 `181b81d4eff106d32d64dd7f511102aaaf62f85f`（已推送
远程），本机 `~/workspace/ocaml-sci`，工作树干净，未连 25027，
OCaml 5.3.0/dune 3.25.0，TMPDIR 指 workspace。全量基线
575 passed; 1 failed（tls mtls 预存 flaky）。

## 口径

同 examples 段口径：`~/workspace/ocaml-sci-tmp/sweep.py` 抽
`test/test_sci.ml` 内嵌含 `@main`/`@ffi_wrapper main` 程序 +
`examples/` 3 例，逐例解释器 `sa run` 对 `sa build-c` +
`cc -std=c99 -O1 -lm` 运行，exit/stdout 逐字比对，5s 超时，
4 线程并行。旧 sweep.jsonl（184 例）备份
`sweep-old-examples.jsonl`，按程序 hash 对照。

语料自上次扫后新增 3 例（merge 段响亮拒探针程序），共 **187 例**，
原 184 例一例未丢。

## 新旧分类对照（原 184 例）

| 类 | 旧 | 新 | 说明 |
|---|---|---|---|
| match | 35 | **51** | +16 由 stub_surface 转化（A/B 扩面） |
| match_stub | 20 | 20 | 哨兵路径恰与解释器同结果，未变 |
| stub_surface | 68 | **51** | 16 转 match、1 转 timeout（见下） |
| emit_reject | 53 | 53 | verify trap 48 + native asm 3 + 符号碰撞 2，未变 |
| timeout | 8 | 9 | edsign_src 解释器侧并行负载超时 |
| mismatch / cc_fail | 0 / 0 | **0 / 0** | 无新缺陷 |

新增 3 例全 emit_reject（merge zext/printf、loop-carried zext
响亮拒，既定设计）。

stub_surface → match 16 例：ecsign_src、edimp_src、url_src、
iptime_src、bcrypt_src、trunc_src、rsaverify_src、aesgcm_src、
ipp1_src、p256_src、rsajwk_src、ecverify_src、wslen_src、
unicode_src、rsasign_src、b64url_src——A 类（net/url/ws/time/
base64url）与 B 类（DER/AES-GCM/Ed25519/ECDSA/RSA/bcrypt/
unicode）扩面的直接转化，无一例反向退化。

edsign_src：sweep 时解释器 5s 超时、C 侧 rc=0 输出 ok；手工单跑
解释器 2.1s 跑完 ok。4 线程并行负载波动，非缺陷；C 侧实际已转化。

## 剩余 stub 面

新扫 stub 诊断 distinct **208 名**（旧动态口径 210，A/B 扩面
31+22 名中语料实际调到者已退出 stub 面，余名多为未调到邻名
与句柄/IO 面）。高频（prog 数）：sa_std_ssh_client_connect 12、
sa_std_ssh_auth_password 6、sa_std_ssh_supported 6、
sa_std_ssh_server_accept/listen 各 5、sa_std_ssh_exec 4、
sa_std_ssh_buffer_len 4、sa_ts_available 3、sa_http_client_new
与 _v2 各 3、sa_std_net_to_socket_addr_first 3、
sa_keyring_available 3。前缀分布：sa_http_client 30、
sa_std_ssh 20、sa_http_server 19、sa_std_tls 18、
sa_std_http2 7、sa_net_udp 6、sa_std_tui 6——全是句柄树/IO/
有状态面（E/F 类）与 C 类能力探针，无纯函数小面剩余。

stub_surface 51 例中 13 例解引用哨兵 null 段错误（yaml/regex/
toml/multipart/http2settings/timep/scope/netif 等，诊断响亮在先，
非静默），与旧扫同数同类。

## 探针

无 mismatch/cc_fail，无 emit_c 缺陷要修。新增 2 例组合探针钉
转化路径（源先经解释器核期望 ok，手工 build-c 双 ok）：
sweep_match_combo_a（ipv4 parse/format 回环 + base64url
encode/decode 回环，A 类组合）、sweep_match_combo_b
（aes_gcm enc/dec 回环 + unicode_normalize NFC，B 类组合）。

提交链：checkpoint `aadfd59`（2 探针入 test_sci）→ 本 RESULT。

全量 **578 passed; 0 failed; 0 skipped**（575+2 探针+tls 本轮
通过），无新失败名，sweep_match 两例 ok。

## 残差

- 剩余 stub 208 名为 E/F 句柄/IO 面 + C 类能力探针（muse 已裁
  C 类不镜像）+ D 类常量 JSON/buffer（切分待裁定）；真 runtime
  强符号覆盖是既定路线。
- timeout 9 例：server×3、m 双侧超时，httpfetch/httpasync/
  rsaoaep/rsakeygen 解释器等网络/慢，edsign 解释器负载波动；
  非 emit_c 缺陷。
- weak stub 哨兵、abort-vs-sentinel、AGENTS.md deferred、
  emit_asm 分叉等前段残差未变。
- sweep 脚本/JSONL 在 `~/workspace/ocaml-sci-tmp/`（staging，
  不入仓）；内嵌语料变量拼接程序与 sci demos 仍未入扫。

代推请求：请主会话推送分支 `ruili-c` 本头并 ls-remote 回读
（本段未自行推送）。
