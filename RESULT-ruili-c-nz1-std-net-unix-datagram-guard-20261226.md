# RESULT ruili-c KF-NBR-01 sa_std_net unix datagram 19 名守卫（2026-12-26）

依据 muse relay 95432「段65入账。段66自选开工，
先报面界。」面界已由 watch 定（报 muse）：
段65 RESULT 明留残差 sa_std_net unix datagram
句柄面 19 名守卫。基线
92f5447d6fb8ab49d7ac82e76ca474530519471d
（第六十五段头，suite2175/0/0 分段定版，
登记 23/0/18 change_log105，478 match328/
mismatch0/timeout10 静默0），分支
ruili-c-panic-residual-design，工作区
~/workspace/ocaml-sci-panic-residual-design。
开工现读 HEAD/分支与基线一致、tracked 干净
（untracked 为既有 scratch，未删未入仓）。
不推送、不发 relay、不改水位/memory（完工后
watch 核推回读汇报 muse）；不碰 held 项
（residual11/21/24/25、inventory166/169、
resweep99、ococ hello、27、SAB）；残差挂账
不动，不扩大到本簇 19 名以外新面（from_*
生产面 len 形、abort 面明列于下，未动）。

**结论：自选最弱面第六十六段实施闭合，段内
静默错值 0，闸过。** 选 KF-NBR-01 gaps[2]
null-OOB 邻簇 sa_std_net unix datagram 19 名
（unbound/bind/bind_addr/pair/connect/
connect_addr/try_clone/from_raw_fd/local_addr/
peer_addr/set_passcred/passcred/set_mark/
shutdown/send_to/send_to_addr/recv_from/
peek_from/peer_cred）。ASM kind2 blk 校验、
plen/len/cap/how/fd i63、addr blk 校验、
null out 响亮/send-recv null 形、passcred/
mark 侧表、peer_cred 进程 ids；emit_c null
out 响亮 + send/recv null 形 + recv scratch；
interp 核正零改。probe before273 形
match91/fork182/静默131 → after273 形
match273/fork0/段内静默0；pin 10 名；
suite 2185/0/0 分段定版；登记 23/0/18 不变、
change_log106；478 全扫 match328/mismatch0/
timeout10 静默0，mismatch 未解释0、timeout
未解释0。

选型：段65 闭合 listener/stream 后，unix
datagram 句柄 ops 为明列残差（仅 kind2 盖章）；
ASM 旧走 raw-fd 启发式（伪造/小/跨类 stream/
listener/tcp 句柄误收、try_clone dup 任意 fd、
passcred/mark 裸 blk+144/+152 解引用 SIGSEGV
且 clone 复制/esi 截断、peer_cred SO_PEERCRED
失败填 0、plen 105 帽截断合法 106/107 路径、
bind_addr/connect_addr/send_to_addr 裸
build_sa 解引用、send/recv errno 映射+out
预清零、null out 静默/segv），probe 实测
fork182/静默131，故取整簇收口。跨 udp 句柄
三面同收（interp net_udps 共表、ASM kind2、
emit_c kind3），镜像之不拒。

## 提交链

| 序 | 提交 | 内容 |
|---|---|---|
| 基线 | 92f5447 | 第六十五段头 |
| probe | 95af756 | 证据 before 273 形 match91/fork182/静默131 checkpoint |
| 实施 | baf922a | ASM/emit_c 19 名守卫：kind2 校验、addr blk、null 形、i63 plen/len/cap/how/fd、passcred/mark 侧表、peer_cred ids |
| 证据 after | 20c543e | after 273 形 match273/fork0/段内静默0 |
| pin | 1c45358 | nz1 pin 10 名 + ny1 asm 文本锁 loud 计数 24 |
| pin 修正 | a7df926 | pin send_miss_path 替 senda_live（interp 进程内 abstract bind 跨 try4 三端存续） |
| 登记+语料 | 0214ec9 | gaps 核正、change_log106、harness 锚、478 证据 gz |
| 收尾 | 本 RESULT 提交 | 只加本文件 |

## 实施面

- lib/emit_asm.ml：datagram 19 名入 helper
  发射表（.Lnu1_udp kind2/.Lnua_blk/
  .Lnl1_loud_store）；句柄经 .Lnu1_udp kind2
  校验（伪造/小/跨类 stream/listener/tcp/
  addr miss2，跨 udp 接受同 interp，旧 raw-fd
  启发式误收/dup 任意 fd）；bind/connect/send
  plen i63（neg/huge62 归空 path：bind
  autobind、connect EINVAL、send 返 6）、
  plen>107 返 6（旧 105 帽）、null ptr 正 len
  返 6、bind/connect 内嵌 NUL 返 3、send
  内嵌 NUL 返 6；bind_addr/connect_addr/
  send_to_addr addr 经 .Lnua_blk 校验（伪造/
  跨类/已 free miss2，旧裸 build_sa 解引用），
  addr bytes 超 sockaddr 帽返 6（pathname
  >107、abstract >106）；unbound/bind/
  bind_addr/pair/local_addr/peer_addr/
  try_clone/passcred/peer_cred null out 响亮
  store、miss2、getsockname/getpeername 失败
  返 6、dup 失败返 6；from_raw_fd null out
  响亮 + fd i63（huge62 负 miss2、bit63 fd0，
  旧 edi 截断；大 fd 全宽存 blk、syscall 截断
  同 interp）；passcred/mark 改纯侧表
  sa_ny1_opts（与 stream 共享键、按 i63 句柄、
  未知 id 亦存、clone 默认 0、全 i64 值，旧
  blk 偏移解引用 SIGSEGV+setsockopt+esi
  截断）；peer_cred 任意句柄答进程 ids（同
  interp/emit_c 无句柄校验）、null out 响亮
  （旧 SO_PEERCRED raw-fd 启发式失败填 0）；
  shutdown how i63（0/1/余 all）、io 错返 6；
  send/recv len/cap i63（neg/>1GiB/null buf
  正 len 返 6、len0/cap0 空数据报、cap0 recv
  消费/peek 保留）、io 错返 6 且 out 槽不动
  （旧 errno 映射+预清零）、null out 成功后
  返 6（interp store 序：send 已达/recv 已
  消费、outa 不动）、null buf recv 临时缓冲
  丢弃 rc0（interp mem_copy_in null no-op）；
  .Lsa_net_unix_sa_to_addr abstract 改 kind1
  前导 NUL（同 interp/emit_c，旧 kind2 剥离）、
  非 unix sockaddr 归 unnamed kind0（跨 udp
  local/recv）。
- lib/emit_c.ml：unbound/bind/bind_addr null
  out 响亮（sa_cx_guard_store_out，旧 if(out)
  静默）；send null out 成功后返 6；recv 改
  scratch 接收（cap>alloc/null buf 同 interp：
  块生长/mem_copy_in null no-op，数据报消费、
  out 落槽，旧 out_ok 拒 cap>alloc/null buf
  返 6）、null out/outa 成功后返 6（store 序）、
  cap neg/>DATA_MAX 返 6 且 out 槽不动；
  of_sockaddr family 校验（非 unix 归 unnamed
  kind0）。
- lib/interp.ml：核正零改（net_udps 共表跨
  udp、i63、opt 表任意 id、peer_cred 进程
  ids、null buf no-op、send/recv null out
  store 抛错被臂 catch 返 6 本已同形，期望
  口径镜像之）。
- test/test_sci.ml：nz1 pin 10 名净增；
  ny1 asm 文本锁 loud 计数 23→24（datagram
  unbound 入 helper 表连带，1c45358）；pin
  senda_live 首跑 FAIL（interp 进程内 abstract
  bind 跨 try4 三端存续、后两端 EADDRINUSE），
  换 send_miss_path（a7df926）。

## 读数

- probe（273 形×三端同源码，期望 rc+ok/
  bad，null out 响亮形 rc1+store 错误行，
  脚本 .tmp/nz1/probe.py 不入仓，静默=
  同 rc 异 stdout）：before match91/fork182/
  静默131，after match273/fork0/段内静默0，
  interp 期望未达0（before/after 皆0）。
  证据 known-fork-registry-nz1-evidence-
  20261226.jsonl 546 行（before273+after273）
  md5 07eeb66a45ec1c713084bd738ebef16d。
  形构成：unb3、bind15、ba22、pair4、cn25、
  ca18、clone19、raw10、local20、peer13、
  pc13、mark6、shut26、send29、senda14、
  recv20、peek5、cred11。fork182 构成：
  send24/ba16/cn14/clone14/local14/ca13/
  senda13/pc11/shut10/cred10/bind8/peer6/
  raw4/mark3/peek3/pair2/unb1，ASM 偏离180、
  emit_c 偏离13、interp 期望未达0。
- pin：nz1 10 名（clone_cross_unixstream、
  ba_freed、clone_live、
  local_cross_tcplistener、pc_clone_default、
  pc_neg、cred_small5、bind_neglen、
  send_miss_path、asm guard text），suite A
  段日志内 10 名全 ok。净增 10 名。A 首跑
  1745/1（FAIL nz1 senda_live，abstract bind
  跨端存续，非守卫面），换 pin 后 A 定版
  1746/0。
- suite：**分段定版** 2185/0/0，非 full
  一次定版，如实披露。分段口径同第65段
  （A=main 首段 emit_c 至 dtls sigalg512
  33 个调用、B=types 至 mtls 31 个、尾=
  tls01_pins+mlkem+tls_shaped 3 个，67 个
  main 调用恰覆盖一次；stdin </dev/null）：
  A 1746/0/0（.tmp/nz1/suite-a.log 1927 行
  md5 ef7eb58f8127381454def6a7961781d0，
  含 nz1 pin 10 名）；B 426/0/0（suite-b.log
  428 行 md5 c6cf2b7d02eca91bd683cda623a3e3d2，
  与 ny1 逐字节同）；尾段 13/0/0
  （suite-tail.log 15 行 md5
  e8e342306cadafd7dacf95317498c98f，与 ny1
  同）。合计 2185/0/0，三段定版 FAIL 行 0。
  基线 2175+净增 10=2185 逐名合。full 未跑
  （10 分钟单次上限内分段定版，不冒充 full）。
- 登记表：KF-NBR-01 gaps[2] 核正+
  last_seen 更新，entries/candidates/
  tombstones 23/0/18 不变（不退役：
  null-OOB/累积帽仍在），change_log
  105→106（末条 nz1-std-net-unix-datagram-
  guard，95432，type 改），layers A24/B12/C5
  不变，registry_sha256
  5a9155edbcce84fc84f0630d5cda78ccd81411a7001
  95c941809ca83ceac3f97。validate
  （--probes known-fork-registry-negative-
  probes.json）violations []、check-view
  diffs []、gate --expect 23,0,18
  --untested 0 ok；harness S6/T6/U6 全
  PASS（证据行 73/104/138；锚同步
  change_log106/末条 95432；segment2/3
  证据文件已还原未入仓）。
- 478 全扫**已跑**：同 ny1 口径
  corpus.json 475 + examples 3，interp run
  对 build-c+cc，单例 5s、4 并发，93.0s
  match328/mismatch0/emit_reject115/
  match_stub18/stub_surface7/timeout10，
  静默0；consumer 判定 mismatch 面全 0、
  timeout 面登记等价10/未解释0。counts 与
  ny1 定版逐项同（首跑 101.4s timeout11
  未解释1、次跑 90.7s counts 同但 timeout
  未解释1 抖动，第三跑定版未解释0）。
  证据 known-fork-registry-corpus478-nz1-
  evidence-20261226.jsonl.gz 入仓（478 行，
  gz 798,946 字节 md5
  fccc962f6063978863cce6d850de4b5f，解压
  201,464,095 字节 md5
  9d881fb28ef04151af0be94d0fc7efb9）；
  原始 sweep.jsonl 在 .tmp/nz1/corpus478/
  （scratch 保留未清）。
- 性能：守卫常数次比较+blk kind 校验
  （同 nl1/nt1/nu1），passcred/mark 侧表
  probe≤64 常数界，正常路径零额外分配
  （recv 仅 null buf 形临时缓冲、emit_c recv
  scratch cap 字节 malloc/free）；无新锁、
  无新 BSS。

## 未验/残差/待裁明列

- from_pathname/from_abstract_name 生产面
  len neg/huge/null ptr 形未动（段64 残差
  延续）；sockaddr 生产面 abstract 地址
  kind 形既有登记镜像差未动。abort 面未动。
  wild 非 null out/ptr 指针属一般 null-OOB
  登记类，未动。bcrypt/rsa sign-verify-oaep/
  ed25519-ecdsa sign-verify 规格面维持登记。
- passcred/mark 侧表 4096 槽满形（probe 64
  后覆盖/驱逐语义）未逐形核；blk 不复用
  （堆 bump 分配），fd 复用形未逐形核。
  Windows emit_c 路径（peer_cred _getpid 等）
  未验。recv 阻塞形/信号中断形未逐形核
  （probe 只取已排队数据报与 miss/跨类/null
  形）；跨 udp recv_from 活形未逐形核（无数据
  会阻塞，family 校验已同形落地）。
  abstract 名尾随 NUL 形、空 abstract 名
  （bind 仅前导 NUL）local kind 形未逐形核。
