# RESULT-WASM-UNIT45 — 完整度续：ws 族

Muse 派单 unit45 ws 族（DM 63148，完整度优先续）。
基线头 39a7c2d1，普查 1942/1942，test_wasm 76/76，
宿主缺口 578 名。sa_std_ws 17 名全清，缺口 578→561。

## 45a 纯面 10 名（远端 b5416508，DM 63166）

accept_key/frame_parse/unmask/frame_build/
frame_build_unmasked 入 pure 宿主
（tools/wasm_host_pure.mjs，PURE_NAME 路由扩 ws 纯名，
只用纯面的程序不解析 net 宿主、不起 bridge），
字节级镜像 interp：accept_key cap<28 回 9 且
out_len 先清零、frame_parse 短帧/127 长 >1e8 回 9、
mask 槽 unmasked 时写零、frame_build null mask
出 unmasked 帧、total>cap 回 9、坏指针回 1。
client_supported/status_json/buffer 三件同入，
probe fam "ws_client" 与 net 宿主 recv buffer 共用
core probe 表。examples/ws_frame.sa 39 检查
interp/wasm 双路字节等（RFC6455 accept 样例、
masked/unmasked build+parse、unmask、status JSON）。
缺口 578→568。

## 45b client 7 名（远端 cad63ac9，DM 63170）

connect/add_ca_file/send_text/send_binary/ping/
recv/close 入 net 宿主，复用既有 wsConnect/wsH
（sa_http_websocket_* 同表，server 句柄回 -22
镜像 interp http_ws 只含 client）。码 -22 无效/
坏句柄、-5 I/O 镜像 interp：connect 非 ws/wss
前缀 -22、失败 -5；ping >125 回 -22；recv
out 先清零、rsv/服务端 masked/控制帧违规/
127 长 >16MiB 回 -5、ping 自动 pong、pong 跳过、
close 帧回 opcode 8 + 空 probe buffer 且句柄不关、
分片重组；close 发 masked close 帧（payload
>125 不发）后关连接，发送错误吞掉仍回 0。
add_ca_file 存在即追加全局 CA 表（镜像 interp，
无绝对路径/证书校验）；wss connect 经 bridge
新 verifyTls 选项校验（系统根 + 全局 CA pem，
plain http wss 保持旧不校验）。
examples/ws_client.sa 29 检查对
examples/ws_echo_server.mjs（127.0.0.1:18445）
interp/wasm 双路字节等（echo text/binary、
server ping 自动 pong、close 帧 op8、错误码）。
缺口 568→561。

## 验证与披露

dune build rc0，test_wasm 76/76，普查复跑
1942/1942 全 pass（3m44s）无回归。契约项未动。
披露：recv 阻塞受 bridge rpc 120s 上限（interp
无限）；wss 校验走 node OpenSSL，interp 自研
TLS1.3-only，版本/密码套件面不完全等价；
connect 不支持自定义 header（interp 此面亦无）。
剩余缺口 561 名（tui 15 / cookie_jar 14 /
ts_node 14 / json_object 13 / dtls 11 等），
建议下一单元续完整度 sa_std_tui 15 名。
未跟踪 tools/__pycache__/、wasm_probe.txt 未提交。
