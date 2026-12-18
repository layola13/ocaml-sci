# RESULT-WASM-UNIT42 — 完整度续：TLS 族

Muse 派单 unit42 TLS 族（DM 62984，完整度优先续）。
基线头 3cdaed01，普查 1942/1942，test_wasm 76/76，
宿主缺口 675 名。真 TLS 由 bridge worker 持有（node
tls/OpenSSL，主线程 Atomics.wait rpc，同 net 桥）；
状态码镜像 interp（0 / -1 不支持 / -5 io / -22 无效 /
-100 验证失败），out 槽先清零处与 interp 一致，JSON
文档走 family-tagged probe buffer（tls_client /
tls_server / tls_shaped），握手与读写 15s 超时镜像
interp SO_RCVTIMEO/SNDTIMEO。bridge 连接默认 pause、
read/poll 时 resume，保证 start_tls/accept 看到原始流
字节 0（ClientHello 不落入缓冲）。

## 42a client 20 名（远端 0907937b，DM 62997）

supported/status_json/buffer 三件、config 七件
（new/free/set_server_name/add_ca_file/add_ca_memory/
set_insecure_no_verification/set_verify_self_signed，
校验镜像 interp：相对 CA 路径 -22、PEM 形错 -22、
verify_self_signed 与 insecure/CA 并存 connect 时
-22）、全局 add_ca_file（绝对路径、读不到/无证 -5）、
connect/connect_config/start_tls（相邻
sa_std_fd_into_raw 一并补：wasm raw 值即 stream
句柄，条目停 rawFds）、read（close_notify 回 0 字节
置 dead、突断 -5、dead 后回 0）/write/close（发
close_notify）/peer_cert_json（镜像 interp 恒 -1）。
验证模式：默认系统根+附加 CA 链+主机名校验、
insecure 不验、verify_self_signed 手工验自签叶+
主机名+有效期；验证失败 -100、其余 -5。
examples/tls_client.sa 对 examples/tls_echo_server.mjs
自签 localhost（CA:TRUE，SAN DNS:localhost +
IP:127.0.0.1，PEM 内嵌）双路 ok：默认验 -100、
add_ca_memory/verify_self_signed/insecure+start_tls
echo 通，32 检查。缺口 675→657。

## 42b server 17 名（远端 c4c3b6cd，DM 63013）

supported/status_json/buffer 三件、ctx_create（首证
only、key 匹配延后 accept、路径 >=4096 -22、读不到
-5）/ctx_create_memory（全链、key 即检、PEM 形错
-22、坏 DER/key 不匹配 -5）、ctx_free、set_alpn
（csv trim、空清、空段/>255 -22 保旧值）、
require_client_cert（空路默认根、文件路、坏 PEM
-5）、set_version_bounds（0/2/3、min 先应用）、
accept（bounds 排除 1.3 回 -1 镜像 interp、mTLS
无证/坏证 -100）、read（EOF -5）/write（空写 -5）/
close、negotiated_json/peer_cert_chain_json
（subject/issuer OpenSSL spaced 形、sha256 指纹、
CN、SAN、有效期 epoch、serial_hex）/
session_verify_result。
node TLSSocket 服务端 wrap 已接受 socket 不握手
（实测），accept 改内部 tls server 临时端口代理
管道（缓冲 ClientHello 先行写上游）。
examples/tls_server.sa 双路 ok（ALPN h2 echo、
negotiated/peer 空链/verify 0、mTLS 无证 accept
-100，32 检查；spawn examples/tls_echo_client.mjs）。
缺口 657→642。

## 42c shaped 16 名（远端 e15ff373，DM 63023）

supported/buffer 三件、connect/start_tls、read/
write/close、negotiated_json（带 session_reused:
false）/peer_cert_chain_json、session_blob（恒
-1）、hello_ja3/hello_ja3_string/hello_ja4。
profile JSON 严格解析（未知键/类型错 -22、bool
拒 null）、preset chrome/firefox/safari/go/bun/
default + 显式键覆盖、grease -1 先于 preset 校验、
版本串/ca 冲突/空 sni/verify_host/cert-key 配对/
session base64 校验顺序镜像 shaped_profile；
connect 层校验镜像 interp tls_shaped_cfg（session
-1、max<1.3 -1、min>max -22、ALPN wire -22、
ciphersuites/groups/sigalgs 名表 -22、ca_file 替换
根读不到/无证 -5、ca_pem 无证 -22、client cert
文件读不到/坏 -5）。node 选项映射：ALPN、
ciphersuites、ciphers、sigalgs、ecdhCurve（ffdhe
组不进 ecdhCurve，仅 JA3 计数）、min/max 版本、
sni/verify_host 分离校验。JA3/JA4 按 interp
ClientHello 形状合成（扩展序、bun 17 cipher 与
BoringSSL 扩展集），截断回 9 且 out_len 先写。
examples/tls_shaped.sa 双路 ok（chrome insecure
echo、ja3 32/ja3_string 48/ja4 36、坏 profile
码、start_tls，26 检查）。缺口 642→630，
sa_std_tls 53 名全清。

## 验证与披露

dune build -j2 rc0，test_wasm 76/76，普查复跑
1942/1942 全 pass 无回归。契约项未动。
披露：node/OpenSSL 可协商 TLS 1.2（interp client/
server 1.3-only；server bounds 排除 1.3 仍镜像
interp 回 -1，shaped max<1.3 回 -1，shaped
min_version 1.2 时 node 可能协商 1.2，interp
不会）；JA3/JA4 描述 profile 形状（与 interp
值一致），node 实际 wire hello 为 OpenSSL 形状，
指纹与 wire 不符；peer chain serial_hex 为 node
serialNumber（去前导零），interp 为 raw INTEGER
内容；ffdhe 组不进 node ecdhCurve。剩余缺口
630 名（sa_std_ssh 26 / sa_json_writer 21 /
sa_std_ws 17 等），建议下一单元续完整度 ssh 族。
未跟踪 tools/__pycache__/、wasm_probe.txt 未提交。
