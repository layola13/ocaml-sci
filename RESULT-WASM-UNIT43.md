# RESULT-WASM-UNIT43 — 完整度续：SSH 族

Muse 派单 unit43 SSH 族（DM 63035，完整度优先续）。
基线头 cfaf4651，普查 1942/1942，test_wasm 76/76，
宿主缺口 630 名。真 SSH 引擎自研于
tools/wasm_ssh_bridge.cjs（bridge worker 懒加载，
主线程 Atomics.wait rpc，同 net 桥）；算法集镜像
interp lib/ssh_core.ml + ssh_transport.ml：
curve25519-sha256(+@libssh.org)、ssh-ed25519 host
key only、aes256/128-gcm@openssh.com、MAC 协商仍
要求 hmac-sha2-256（AEAD 下不用，镜像 interp）、
压缩 none only、版本串 SSH-2.0-ocaml-sci、20s
socket 超时、60s 握手期限（SA_SSH_HANDSHAKE_MS，
0 关）、junk 包预算、guessed-kex 丢弃、窗口记账、
exec/SFTP 64MiB 上限。状态码镜像
Ssh_core.status_of_error（1 invalid / 2 bad handle /
3 not found / 4 access denied / 6 io / 7 net /
8 unsupported / 9 truncated），校验顺序与 out 槽
清零处镜像 interp，buffer 走 family-tagged probe
buffer（family "ssh"）。大 exec/SFTP 结果 1MiB
分片拉取（bridge SAB 16MiB、base64 JSON），channel
读每 rpc 上限 1MiB（channel_read_some 短读合法），
SFTP write 内部分片 begin/chunk/end。

## 43a client 11 名（远端 2b30501c，DM 63081）

supported、buffer 三件、client_connect、
hostkey_fingerprint（截断回 9 且 out_len 先写）、
auth_password、auth_keyfile（未加密 OpenSSH
ed25519、bcrypt 加密 OpenSSH ed25519 自研
bcrypt_pbkdf、PKCS#8 ed25519；公钥路径参数忽略、
坏 passphrase 参数按空处理、读不到/超限/解析失败
收敛 4，均镜像 interp）、exec、session_close。
Blowfish P-array/S-box 常量由 pi 十六进制位
Machin 定点生成，首尾字 243f6a88…3ac372e6 与
已知表一致，Blowfish 向量过；bcrypt_hash 需
expand-with-salt 后 64 轮 expand0（salt 后 pass）、
magic 密文加密 64 次、小端字输出。
examples/ssh_client.sa 对 examples/ssh_echo_server.mjs
（exec 端口 18444）双路 ok，38 检查；系统 OpenSSH
client 以 key auth 连 peer server exec 通，exit 42。

## 43b SFTP 3 名（远端 6a6c43be，DM 63083）

sftp_read、sftp_write、sftp_stat（miss 回 3，
exec/SFTP io 收敛 6）。examples/ssh_sftp.sa 对
peer SFTP 端口 18445（root /tmp/sa-ssh43-root）
双路 ok，16 检查；系统 OpenSSH sftp client
下载 hello.txt 通。
披露并已裁修（见 43d）：interp sftp_stat 发
opcode 16（REALPATH）期望回复 104（NAME），
线缆上 STAT=17、ATTRS=105，interp 对真 SFTP
server 不通。

## 43c server 12 名（远端 35e44e62，DM 63087）

server_listen（空地址=any、非 IPv4 字面回 6，
镜像 interp）、server_bind_close、server_accept
（失败回 7）、server_auth_next/accept/deny、
server_channel_accept（失败回 6）/
server_channel_exec/write/read/send_exit/close、
server_session_close。examples/ssh_server.sa 双路
ok，45 检查（spawn peer client 做
setup/password/keyfile 会话）。
缺口 630→604，sa_std_ssh 26 名全清。

## 43d interp sftp_stat 裁修（远端 cf437ed2，DM 63099）

Muse DM 63085 裁定「裁修 interp sftp_stat」。
lib/ssh_transport.ml 改发 SSH_FXP_STAT=17、期望
ATTRS=105，注释注明裁定号；wasm sftpStat 同步
只收 105，peer serve 统一回 105（去掉按
peerVersion 分流 104/105，REALPATH "." 仍回
NAME 供 OpenSSH client）。三例 interp+wasm 双路
复跑全 ok，系统 sftp get 仍通。

## 验证与披露

dune build rc0，test_wasm 76/76，普查复跑
1942/1942 全 pass 无回归。契约项未动。
披露：accept 可阻塞，bridge rpc 上限沿用 120s
响亮失败（interp 可阻塞更久/永久）；无 rekey、
strict-kex、keyboard-interactive、RSA/ECDSA key、
agent/X11/tcpip channel、压缩、CTR/HMAC cipher
回退——与 interp transport 同范围。内部 peer-only
op（ssh_sftp_serve、ssh_client_channel_open/exec）
非 SA 面。剩余缺口 604 名（sa_json_writer 21 /
sa_std_ws 17 / sa_std_tui 15 / sa_cookie_jar 14 /
sa_ts_node 14 / sa_json_object 13 / sa_std_dtls 11
等），建议下一单元续完整度 json_writer 族。
未跟踪 tools/__pycache__/、wasm_probe.txt 未提交。
