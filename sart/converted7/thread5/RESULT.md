# sart 第七轮 线程5/8 interp extern 族 net/http/crypto 转子集（2026-12-31）

帮助对象：我自己后端。结论：**新增 241 个 extern 名**（第六轮
thread8 的 97 名之上，合计约 338/1396），`src/parts/23_nhc.rtfrag`
6,900 行拼入 interp mod；门禁 **38/38 PASS**（第六轮 33 项回归 +
crypto/net/http_server/http_stream/http_client 五样本与 OCaml
oracle 逐字节比 stdout+stderr+rc）。未 push，bob/sci 未碰，
sart-wt 只读未改（git status 空）。默认不可变 + let mut
（仅累加器/状态）。app.rt 33,919 行，rattle 编译约 1.6–2.5s，
bin/sa 2,880,976B，0 错误。

## 转了什么

- **crypto 全纯族**（interp.ml 26278–26460 + helper 8067–8870）：
  md5/sha1/sha256/sha384/sha512（自写实现）、hmac sha1/256/512
  及 hex 形、pbkdf2_hmac_sha256、hkdf_sha256、
  crypto_random_bytes（/dev/urandom）、timing_safe_equal、
  base64url encode/decode（含坏组前有效前缀已写入的原版语义）。
- **net 纯族**：std_net_sha256_hex/ja3/ja4、ws accept_key/
  frame_parse/unmask/frame_build(+unmasked)、url_parse
  （含 sci copyOut 截断/空指针/port 解析怪癖）、ipv4/ipv6/
  socket_addr v4/v6 parse+format ascii（ipv6 段小端存储怪癖
  照原版）、net error code 四映射+name+platform、hostname。
- **net 真 socket**（std::net，loopback 实测）：addr 句柄族
  （host/host_len/port/family/scope/free/format）、
  to_socket_addr_first/list + addr_list next/remaining/reset/
  free、TCP listen/accept/accept_addr/connect/
  connect_timeout(+addr/all)/read/peek/write/read+write
  vectored/local+peer addr/try_clone/set_nonblocking/
  take_error + fallible/legacy 形（bind/accept/local/connect/
  read/write_all/read_exact/shutdown/close/peek/write/
  peer_addr/flush）、UDP bind/send_to(+addr)/recv_from/
  peek_from/connect(+addr)/send/recv/peek/local+peer/
  try_clone/set_nonblocking + legacy 形全套 + multicast
  join/leave（原版 legacy 亦仅存在性检查）、socket opts
  set/get 全家（rtime/wtime/nodelay/ttl/rcvbuf/sndbuf/linger/
  quickack/deferaccept/keepalive(+params)/bcast，存值语义
  同原版 net_stream_opts，nodelay/broadcast 另真 applied）。
- **http client**：client_new(+v2)/req_new(+v2)/add_header
  (+v2 校验)/add_openai_auth/set_body(+v2)/set_timeout_v2/
  set_max_response_bytes_v2/send(+v2)/send_async(+v2)/
  async poll/take/cancel/free（同步模型同原版）、resp
  status/body_ptr/body_len/body_slice/get_header/
  header_count/header_at/body_reader/read_chunk、fetch_bytes、
  各 free。请求构造/1xx 跳过/chunked+clen+close-delimited
  body/状态行校验/重试包装（429/5xx、退避、Retry-After、
  非幂等限制）/http proxy（含 Proxy-Authorization）照原版
  6847–7060；https 原版 http_parse_url 本就不支持（fetch
  https 同样 io 错），照此。
- **http server**：server_new/start/accept/accept_v2/
  try_ready_v2（超时/try 语义、keep-alive 连接池+leftover
  复用、死池连接回收重试）、req method/path/target_v2/
  query_v2/header/body/free(+v2)、resp new/stream_new
  (+v2)/add_header_v2 校验/send_head_v2/set_content_type/
  stream write/flush/end/abort/send(+v2)/free 全家、
  hist_v2/hist_reset_v2/set_max_body_bytes/stop_serving/free。

## 拼装

基座 round6 thread8 原样拷贝；改动三处：22_interp 加
`nhc_id`/`next_handle` 字段（句柄计数同原版：net fs_next
4000000 起、http next_handle 100000 起）+ unknown-extern
fallback 前先试 `call_builtin_nhc`（未命中保持原版响亮
文案）；build.py 把 23_nhc 拼入 interp mod 闭合括号前。
socket/http 状态放全局表按 (interp 实例, 句柄) 键控
（Interp 派生 Clone 不能持有 socket）；阻塞 IO 一律
try_clone 后放锁执行，单程序 client+server 不死锁
（http_server 样本实证）。

## 亲测（gate.py → logs/gate.log，38/38）

- crypto：sha256/ja3/ja4/hmac hex 已知向量、sha512/md5/
  pbkdf2/hkdf 首字节、b64url 往返+坏组前缀、timing、
  random rc、ws accept 已知值 `s3pPLMBiTxaQ9kYGzzhZRbK+xOo=`、
  ws frame build/parse/unmask、url parse、ipv6/sockaddr
  往返、error code/name，acc=9024 双边同。
- net：TCP listen(0 端口)/connect/accept_addr/peek/
  read_exact/write_all/nodelay opts/shutdown/close、
  UDP bind/local/send 失败码/非阻塞 recv 失败码、
  localhost 解析（::1 展开形）、addr_list/format，acc=47。
- http_server：raw TCP 客户端 POST，method/path/query/
  header/body 全对，201 响应整字节同；try_ready 超时码 1。
- http_stream：chunked 两段 flush/end 整字节同。
- http_client：gate.py 本地 raw server，POST echo +
  header + fetch GET + v2 async poll/take，acc=204。
- 第六轮 run/test/version/check/build-asm 回归全过。

## 偏差 / 未转（响亮注）

1. **UDP 成功收发未亲测**：本机环境 UDP sendto 一律 EPERM
   （python 同证），样本只测到 send 失败码 6/-6 与非阻塞
   recv 失败码；recv 成功路径代码已转但无实测证据。
2. ipv6 命名 scope zone（%eth0）拒绝——原版靠 C stub
   if_nametoindex，未拼；数字 zone 正常。
3. hostname 读 /etc/hostname（std 无 gethostname）；
   addr_list 只给首地址（原版 gethostbyname 多地址 fallback
   未拼）；resolve 偏好首个 v6 结果以对齐 getaddrinfo 序
   （rattle std 对 localhost 给 v4 先行，实测修正）。
4. http header 校验简化（状态行+token 形；原版更严的
   obs-fold/控制字符/CL 冲突细节部分未拼，CL 冲突已查）；
   server v1 阻塞 accept 时池内无 leftover 连接的数据到达
   不唤醒（原版 select 全覆盖；leftover 池路径已覆盖）；
   stop_serving 直接 drop listener（原版 shutdown fd）；
   read cap >64MiB 回 6（原版按 cap 分配）。
5. 未转：tls/http2/http3/ws client/sse/cookie/netx/unix
   socket/raw_fd/sockopt bytes/poll_wait/udp recv_msg+multi/
   interface 地址/reverse lookup、client_new_with_profile/
   proxy 构造族（proxy 发送路径已转，构造入口未转）、
   crypto 非纯族（aes/rsa/ecdsa/ed25519/x25519/x509/
   bcrypt/mlkem 等）——命中仍原版响亮 unknown extern rc1。

## 错误（已修）

1. rattle Mutex::lock 直返 guard（无 unwrap），92 处改。
2. sha512 填充长度移位 ≥64 溢出污染长度字节，digest 错；
   crypto 样本 acc 差 79 定位，pad 修后向量全对。

复现：`python3 build.py && python3 gate.py`
（oracle 复用 /tmp/sart-r4t6-ocaml，lib/interp.ml sha256
与 sart-wt 一致；http_server/http_stream 样本用固定端口
18931/18932）。
