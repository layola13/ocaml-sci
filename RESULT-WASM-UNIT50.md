# RESULT-WASM-UNIT50 — 完整度续：dtls 族

Muse DM 63377 派单 unit50 dtls 族（完整度优先续，
前置 MoonBit 评估已收官 6f58eec3/DM 63411）。
基线头 287e9d28，普查 1942/1942，test_wasm 76/76，
宿主缺口 456 名。sa_std_dtls 11 名全清，缺口
456→445。

## 50a supported/status/buffer/ctx 7 名（远端 c4041b60，DM 63416）

supported/status_json/buffer_data/len/free/
server_ctx_create/server_ctx_free 入 net 宿主。
status_json 文本逐字镜像 interp（backend
"native-ocaml"），probe family "dtls"；ctx 文件版
复用 unit42 tlsCtxCreate 并参数化表：路径
≥4096/空指针/负长回 -22 且 out 先清零，文件或
PEM 错回 -5，首证入链、key 匹配延后 accept。
ctx_free 0 回 0、未知句柄 -22。缺口 456→449。

## 50b accept/read/write/close 4 名（远端 04c8f02d，DM 63435）

node 无 DTLS 栈，按 lib/dtls.ml 会话语义在 bridge
worker 自研引擎 tools/wasm_dtls_bridge.cjs（懒
require，同 ssh 引擎接法）：

- DTLS 1.2 server，ECDHE P-256 + AES-128/256-GCM
  （ECDSA 0xc02b/0xc02c、RSA 0xc02f/0xc030，PRF
  hash 随套件 SHA256/SHA384），groups 非空且无
  P-256 回 -5，无共同套件/sigalg 回 -5。
- HelloVerifyRequest cookie：HMAC-SHA256
  (addr || 0 || client_random)，每 accept 随机
  secret，常数时间比对；HVR record version
  0xfeff 镜像 interp。
- 握手分片重组（msg_seq 键、total>65536 弃）、
  transcript 序 CH(1)/SH(1)/Cert(2)/SKE(3)/
  SHD(4)/CKE(2)/Fin(3)，Finished 双向校验，
  epoch0 seq 跨阶段递增，final flight 留存供
  重传（client Finished 重传时回发）。
- key 种类 RSA（0401/0501/0601）/RSA-PSS
  （0809/080a/080b，salt=hash 长）/ECDSA
  P-256（0403）/P-384（0503）/Ed25519（0807）；
  SPKI 比对 key 匹配，不匹配 accept 前回 -5
  （interp ctx_key_matches 同位）。
- read：leftover 缓冲、epoch1 app-data 重放
  seq 须递增才解密入账、alert（含 close_notify）
  回 -5 且 dead、cap<=0 回 -5；write：8192
  分片、空/dead 回 -5；close：加密 close_notify
  \x01\x00、dead、回 0，不关 UDP fd（interp
  BIO_NOCLOSE 同）。
- 沙箱 sendto 未连接 UDP EPERM，照 interp 先
  connect peer 再 send；peer 变化 disconnect
  重连。
- accept 校验序镜像 interp：out 空 -22（不清
  槽）、清槽、ctx 未知 -22、fd 负 -22；fd 非
  udp 句柄（stream/未知 raw）回 -5（interp
  recvfrom 失败同码；真 raw udp fd 宿主无对应
  物，披露）。read/write 序：out 空 -22、清槽、
  会话未知 -22、buf 空 -22、负长 -22、零长 -5。

examples/dtls_server.sa 31 检查 interp/wasm
双路 ok（openssl s_client -dtls1_2 ping echo，
ECDSA P-256 证）。缺口 449→445。

披露：accept 内部 60×2s 尝试上限镜像 interp，
宿主 rpc cap 125s；read 阻塞 cap 为 bridge
默认 120s（interp 无限阻塞，net 宿主既有披露
同）。EC 非 P-256 key 按 interp ctx_key_kind
归 P-384 类（P-521 key node 可签、interp
ecdsa_sign P-384 曲线大概率失败，边缘分叉
未验）。ctx 链仅首证（interp chain:false 同）。

## 收官验证

dune build -j2 rc0，test_wasm 76/76，普查复跑
1942/1942 全 pass 无回归。契约项未动。未跟踪
tools/__pycache__/、wasm_probe.txt 未提交。
