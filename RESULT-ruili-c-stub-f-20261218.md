# RESULT ruili-c F 类整族盘点 (2026-12-18)

基线：`ruili-c` 头 `bcc2c9336c8c7686cc78122d85d922da754bf072`
（已推送远程），本机 `~/workspace/ocaml-sci`，工作树干净，
未连 25027，OCaml 5.3.0/dune 3.25.0，TMPDIR 指 workspace。
全量基线 596 passed; 0 failed（tls mtls 预存 flaky）。
本段只盘点 + 探针钉现状，不扩面；扩面分段报 muse 裁定。
A/B/D/E 类已扩面完工，C 类 muse 裁定不镜像，ts 已裁
runtime 强符号。

提交链：checkpoint `14e7dd9e220cbb1892c40d24d540ca192232216d`（6 例 pin 探针入 test_sci）
→ 本 RESULT。

## 计数口径（旧 1300 更正为 1364，登记）

interp.ml `call_builtin` 主 match（14219–31761 行）臂名全集
（含跨行臂 `| "a" | "b" |\n "c" ->`）：**1364 名**，无重名。
stub-inventory 段登记 1300 为少计（疑漏跨行臂续名）；
interp.ml 自基线 30b3d93 未改（`git log 30b3d93..HEAD --
lib/interp.ml` 空），非新增面，请 muse 以 1364 为准。

集差核对（emit_c.ml 名单抽取）：

| 类 | 名数 | 说明 |
|---|---|---|
| core（core_externs） | 275 | A/B/D/E + fmt/modstate/println，全在 dispatch |
| builtin inline | 8 | sa_print_bytes/sys_* |
| sa_math libm 直连 | 20 | math_direct_externs，-lm |
| libc 直连（dispatch 内） | 8 | malloc/realloc/free/memcpy/memmove/memset/memcmp/strlen |
| **剩余 weak stub** | **1053** | 1364 − 275 − 8 − 20 − 8 |

剩余 1053 分区（下表 23 族，和 = 1053，无重叠无遗漏；
抽取脚本 staging `~/workspace/ocaml-sci-tmp/f-inventory/`）。
其中 C 类能力探针 15 名散在各族（*_supported/*_available：
compress/dtls/http2/http3/quic/ssh/tls_client/tls_server/
tls_shaped/tui/ws_client/thread_local/mysql/keyring/ts），
ts 23 名单列。动态面（resweep2 sweep 187 例）：剩余 stub
distinct 167 名，族 prog 数 ssh 16、http_client 10、
net_plain/http_server/tls/std_net/quic组 各 5、fs/ts/tui/
keyring/time/crypto 各 3——热度集中 ssh/http，余族价值在
整族覆盖与哨兵碰撞，不在单名热度。

## 句柄计数器归属

两主计数器 + 四小计数器，扩面必须共用既有 helper
（sa_fs_alloc 基数 1000000 / sa_nh_alloc 基数 100000，
D/E 段已落地），不得各族自起：

- `fs_next` 1000000：fs 文件/元数据/目录表、net 两代
  （sa_net_*/sa_std_net_*）addr/listener/stream/udp/unix 表、
  tls 会话、process 表（proc_procs）、probe/json/regex
  （已 core）。
- `next_handle` 100000：cookie/jar、ssh 会话/bind/channel、
  mysql/pg conn/stmt/result、http client/server 全表、
  compress buffer、task/chan/sync、term/tui/epoll、
  idmap/idset、ee/handles、toml/yaml/multipart（已 core）。
- `pty_next` 1：pty 表。`netx_next_slot` 1：netx slot。
  ts 自有注册表 1（ts_stubs.c）。`next_fmt` 1：fmt buffer，
  string/env/io/time 的 buffer 读数多走此表（与 core
  sa_fmt 三名同表，扩面须共用 sa_fmt 表而非新表）。

跨族误用查表未命中（返 0/2/-22 随名而异）同 E 类口径；
stub 生产者不分配，交错跳号残差同 D/E 段登记。

## 族表（整族名数 / interp 臂行 / 成本 / 依赖 / 探针性）

臂行 = 该族 dispatch 臂在 interp.ml 的行数和（唯一臂，
不含 dispatch 前 helper 与独立模块，成本估计已含）。

| 族 | 名 | 臂行 | C 成本估 | 链接 | 环境 | 差分探针 |
|---|---|---|---|---|---|---|
| cookie | 43 | 444 | 900–1300 | libc | 无（纯解析+jar 状态） | 全差分，时间注入形 |
| compress | 6 | 60 | 250–400 | libc | 无（stored deflate 自研） | 全差分 |
| crypto_rest | 23 | 363 | 1200–2000 | libc | urandom（random/rsa keygen） | 向量差分，keygen 只验往返 |
| string/str/bytes/growvec/idmap/idset/global/num | 76 | 775 | 1400–2000 | libc | 无 | 全差分 |
| env/os | 32 | 248 | 500–800 | libc | environ/argv/HOME | env 注入差分 |
| io | 15 | 139 | 300–500 | libc | fd 0/1/2 | 管道/临时文件 |
| time_rest | 10 | 51 | 200–350 | libc | 时钟 | 单调/区间钉，不钉绝对值 |
| mem/dl/signal | 11 | 81 | 250–400 | -ldl（dl 三名） | .so 文件 | dlopen libc 自身差分 |
| js/deno/ee/misc | 16 | 108 | 300–500 | libc | urandom（uuid） | 全差分，uuid 只钉格式 |
| fs | 142 | 1253 | 3000–4500 | libc | 文件系统 | tmpdir 全差分 |
| process | 56 | 832 | 1800–2600 | libc | fork/exec/pidfd | /bin/true 等差分 |
| std_net | 166 | 1791 | 3500–5000 | libc | socket/DNS | loopback 差分 |
| net_plain+netx | 60 | 710 | 1500–2200 | libc | socket | loopback，与 std_net 共表 |
| http_client | 62 | 1598 | 3000–4500 | libc | 网络；https 依赖 tls 族 | loopback server 差分 |
| http_server | 54 | 911 | 2000–3000 | libc | socket/线程形 | loopback 差分 |
| tls | 42 | 559 | 6000–9000+ | libc（自研镜像）或 -lssl（分叉） | 网络/证书文件 | loopback 双端，shaped/JA3/MLKEM 另计 |
| ssh | 23 | 465 | 4000–6000 | libc | 网络/hostkey 文件 | loopback 双端 |
| quic/http3/dtls/http2/ws | 45 | 1123 | 3500–5500 | libc | UDP/TCP | loopback 差分 |
| db（mysql/pg/sqlite3） | 61 | 1130 | 3000–4500 | libc | DB 服务器 | 假服务器 loopback 或真库 |
| tui/term/pty | 32 | 536 | 1500–2200 | libc（openpty 可能 -lutil） | 终端/pty/epoll | 内存 session 差分，pty 冒烟 |
| task/thread/sync/chan/coop | 51 | 361 | 800–1200 | libc（同步模型镜像） | 无真线程 | 全差分（同步语义） |
| keyring | 4 | 56 | 300–450 | -ldl dlopen libsecret | 桌面 keyring | 假 libsecret fixture |
| ts | 23 | 291 | — | -ldl + grammar | libtree-sitter | 已裁不镜像 |

逐族要点：

- **cookie 43**（jar 14/set 8/余读数）：纯解析 + jar 状态机，
  next_handle，last_error 文本面；malformed_src 现仅剩
  cookie 弱 stub（resweep2），扩面直接转化该例。无 IO，
  是 F 类里最接近 E 类形态的一族。
- **compress 6**：gzip/zlib/deflate 全是 stored-block 自研
  （interp 5959–6041 行），fmt 4 返 8；buffer 三臂
  next_handle。不直连 -lz（字节形与 zlib 不同）。
- **crypto_rest 23**：sha1/256/384/512/md5/hmac/hkdf/
  pbkdf2/pem/x509_validity/ecdsa sig DER 转换纯函数，
  sha256/512 helper 已在 core（B 段）；rsa_generate_keypair
  与 oaep、crypto_random 有随机源。hash_new/update/digest
  句柄形。
- **string 组 76**：string/str 纯文本（fmt buffer 句柄）、
  bytes_buffer/growvec/idmap/idset/global/num 有状态小表。
  sa_fmt_buffer_write_to 在此组（core fmt 族唯一未扩名）。
- **env/os 32**：env get/set/xdg/args（buffer 读数 fmt 表）、
  npm_* 路径/并行度/内存、os_user_info/ui_username。
  env_overrides 是解释器内状态，C 镜像须自有 override 表
  与真 environ 分层，口径须探针钉死。
- **fs 142**（metadata 40/std_fs 27/dir 14/file 12/read 9/
  fd 7/watch 6）：fs_next，libc only；watch 是 inotify 形，
  chown/chroot/mkfifo 权限面。整族一段偏大，可按
  file+read+write / metadata+dir / 其余 三段切（同族共表，
  切分不破句柄口径，请 muse 裁定切与不切）。
- **process 56**（process 50/pidfd 6）：fs_next 表，
  fork/exec/pipe/wait；pidfd 是 Linux syscall 面，
  非 Linux 平台守卫同 GNU 段口径。
- **std_net 166**（tcp 51/udp 51/unix 39/addr 6/error 6/
  socket 4/余 9）：最大族，fs_next 共表；含 DNS 解析、
  sockopt 字节面、ja3/ja4 读数。**net_plain 60**
  （udp 21/tcp 19/unix 7/addr 6/netx 7）是旧代 API，
  与 std_net 共用 net_* 表——两族必须同段或先后段共用
  helper，先扩一族另一族句柄口径已定。netx slot 计数器 1。
- **http_client 62 / http_server 54**：next_handle；
  client 含 SSE/async/websocket 形，https 路径依赖 tls 族
  （先扩 client 纯 http 面、https 仍 stub 是可选切分，
  须 muse 裁定）。server 含 threaded serve 形（同步模型
  镜像与否同 task 口径）。
- **tls 42**：臂行小但独立模块 tls_server.ml 3847 行 +
  ja3ja4 393 + mlkem 396 + chacha 251；自研 TLS（含
  shaped/JA3/MLKEM768 hybrid）逐字镜像成本全场最高。
  直连 -lssl 语义面（错误码/negotiated_json/shaped
  hello 字节）全分叉，不建议；runtime 强符号是既定路线
  候选，请 muse 明示镜像/强符号/暂缓。
- **ssh 23**：ssh_transport.ml 2413 + ssh_core.ml 527；
  动态热度全场最高（16 prog）。同 tls，镜像成本高，
  强符号候选。
- **quic 组 45**（quic 13/ws 11/http3 10/dtls 7/http2 4）：
  D 类已扩其常量/buffer 面，剩余是活协议面；dtls.ml 791、
  hpack.ml 273。ws_client 活连接与 http_client websocket
  形重叠，扩面时须对齐两面。
- **db 61**（mysql 30/pg 28/sqlite3 3）：wire protocol
  自研（mysql v10/pg），next_handle；sqlite3 三名是
  dlopen 形还是直连 -lsqlite3 须查实后裁定（本段未深挖，
  登记）。探针需假服务器或真库，成本在探针不在实现。
- **tui/term/pty 32**：tui session 内存面可全差分
  （tui.ml 424），term raw/epoll、pty spawn（pty_next 1，
  pty_stubs.c 207）是终端面。
- **task 组 51**：解释器是同步模型（spawn 当场跑完，
  join/yield 恒 0），镜像即同步语义，零 -lpthread；
  与真线程 runtime 强符号覆盖时语义分裂，登记。
  entry 回调在 C 是函数指针槽，探针形态须先行验证。
- **keyring 4**：dlopen libsecret-1（keyring_stubs.c 189），
  与 ts 同维环境面，建议同 ts 口径不镜像走强符号，
  或 dlopen 镜像（-ldl）请 muse 裁定。
- **mem/dl/signal 11**：mmap/munmap/mprotect/signal 是
  libc 直连候选（同 sa_math 口径），dlopen/dlsym/dlclose
  须 -ldl 且句柄是真指针；sa_mem_* 小表。

## 哨兵碰撞风险（F 类特有）

- u32 状态族（http_client/server 多数名返 u32）：哨兵 0
  与成功码碰撞，程序查 r 也误判成功，out 槽陈旧句柄
  继续级联——F 类最危险面，pin 例 stub_f_http_client
  钉死（r=0 与解释器同码，slot 不动 vs 句柄 100000）。
- i32 状态族（net/tls/ssh/fs/process 多数）：哨兵 -1
  不与码集 {0,1,2,3,5,6,7,8,9,100,-22} 碰撞，查 r 即知；
  风险在 out 槽不动（解释器多先清零）。
- u64 句柄生产者（cookie/string/env buffer）：哨兵 0
  与失败码碰撞，查返回值走失败路径，不查则 0 句柄
  读数级联 0/null。
- i64 读数（time_unix_ms 等）：哨兵 -1 是合法值域内，
  静默算错类。

## 探针（钉现状，非扩面）

新增 6 例 emit_c 探针 stub_f_cookie/sha256/compress/
http_client/net_listen/string_time，解释器值手工 sa run
逐项核实（cookie 句柄 100000；sha256 r=0 摘要
ba7816bf…；compress r=0 句柄 100000；http_client r=0
句柄 100000；net_listen r=0 句柄 1000000 bound>0；
string_concat fmt 句柄 1、time_unix_ms>0），生成 C 全
weak stub 哨兵（u64 0、i32 -1 且 out 不动预置和数
76/164、u32 0 碰撞、i64 -1）。手工 build-c 六例
-pedantic-errors 全 ok。

## 读数

全量 **602 passed; 0 failed; 0 skipped**（596 基线 + 6 新探针），
无新失败名，6 新探针全 ok。本段无实现改动，探针即
钉现状，无 fail-before 轮（分类现状与登记一致）。

## 扩面分段建议（报 muse 裁定）

1. **先纯后 IO、先小后大**：compress（6）→ cookie（43，
   转 malformed_src）→ crypto_rest（23）→ string 组（76）
   → env/os（32）→ io+time_rest（25）→ js/deno/ee/misc
   （16）→ task 组（51，同步模型）→ mem/dl/signal（11）。
   合计约 283 名、9 段，零新链接依赖（dl 三名 -ldl
   除外，可单列裁定），全可差分。
2. **IO 主干**：fs（142，可三段切）→ process（56）→
   std_net+net_plain（226，共表同段或连段）→
   http_server（54）→ http_client（62，https 待 tls）。
3. **协议重族单独裁定**：tls（42）/ssh（23）/quic 组
   （45）/db（61）镜像成本 3000–9000+ 行/族且探针需
   双端/服务器；镜像、runtime 强符号、暂缓三选一
   请 muse 逐族明示（同 ts 先例）。keyring（4）同
   ts 口径建议不镜像。
4. **C 类 15 名**维持不镜像裁定；各族扩面时 supported
   名仍 weak stub，族面残缺登记（同 D 类切分教训，
   请 muse 确认接受或改裁）。
5. 每段差分探针须含句柄值序列（计数器基数/交错）、
   跨族误用未命中、double-free/close 码、out 槽清零序；
   IO 族用 loopback/tmpdir，禁止外网依赖。

## 残差

- F 类扩面未做，族序与协议重族路线待 muse 裁定；
  sqlite3 三名链接形态未深挖，登记。
- dispatch 旧计数 1300 更正 1364（见上），待 muse 认账。
- 句柄跳号、intern 指针 identity、partial override、
  abort-vs-sentinel、AGENTS.md deferred、emit_asm 分叉、
  json 空 key 崩溃对齐等前段残差未变。

代推请求：请主会话推送分支 `ruili-c` 本头并回读
（本段未自行推送）。
