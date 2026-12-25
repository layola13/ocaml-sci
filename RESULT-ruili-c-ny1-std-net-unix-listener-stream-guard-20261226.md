# RESULT ruili-c KF-NBR-01 sa_std_net unix listener/stream 18 名守卫（2026-12-26）

依据 muse relay 95307「段64入账。段65自选下一簇
开工，面界先报。」面界已报 muse（95308）：
sa_std_net unix listener/stream 句柄面，
datagram 留下一段。系段64 RESULT 明列残差
unix stream/listener/datagram 句柄面之
listener/stream 子面。基线
a4928687615ad6b681d9f0b5e2ecde2638a36460
（第六十四段头，suite2165/0/0 分段定版，
登记 23/0/18 change_log104，478 match328/
mismatch0/timeout10 静默0），分支
ruili-c-panic-residual-design，工作区
~/workspace/ocaml-sci-panic-residual-design。
开工现读 HEAD/分支与基线链一致、tracked 干净
（untracked 为既有 scratch，未删未入仓）。
不推送、不发 relay、不改水位/memory（完工后
watch 核推回读汇报 muse）；不碰 held 项
（residual11/21/24/25、inventory166/169、
resweep99、ococ hello、27、SAB）；残差挂账
不动，不扩大到本簇 18 名以外新面（unix
datagram 句柄 ops、from_* 生产面 len 形、
abort 面明列于下，未动；datagram 仅 kind2
盖章+pair 共享 helper null out 同形，见下）。

**结论：自选最弱面第六十五段实施闭合，段内
静默错值 0，闸过。** 选 KF-NBR-01 gaps[2]
null-OOB 邻簇 sa_std_net unix listener/stream
18 名（listen/listen_addr/accept/accept_addr/
connect/connect_addr/pair/listener
local_addr/try_clone/from_raw_fd/stream
local_addr/peer_addr/try_clone/from_raw_fd/
set_passcred/passcred/set_mark/peer_cred）。
ASM sock blk kind 盖章校验、plen/fd i63、
addr blk 校验、null out 响亮、passcred/mark
侧表、peer_cred 进程 ids；emit_c null out
响亮；interp 核正零改。probe before217 形
match79/fork138/静默87 → after217 形
match217/fork0/段内静默0；pin 10 名；
suite 2175/0/0 分段定版；登记 23/0/18 不变、
change_log105；478 全扫 match328/mismatch0/
timeout10 静默0，mismatch 未解释0、timeout
未解释0。

选型：段64 闭合 plain unix_addr 面后，unix
listener/stream 句柄面为 gaps[2] 明列残差；
ASM 旧走 raw-fd 启发式（伪造/小/跨类 tcp/
udp/datagram 句柄误收、try_clone dup 任意
fd、passcred/mark 裸 blk+144/+152 解引用
SIGSEGV 且 clone 复制/esi 截断、peer_cred
SO_PEERCRED 失败填 0、plen 105 帽截断合法
106/107 路径、null out 静默），probe 实测
fork138/静默87，故取整簇收口。unix datagram
句柄 ops 留下一段（本段仅 kind2 盖章使跨类
形 miss，不做 datagram ops）。

## 提交链

| 序 | 提交 | 内容 |
|---|---|---|
| 基线 | a492868 | 第六十四段头 |
| probe | 10dcb23 | 证据 before 217 形 match79/fork138/静默87 checkpoint |
| 实施 | 43d8605 | ASM/emit_c 18 名守卫：kind1/0 校验、addr blk、null out 响亮、i63 path/fd、passcred/mark 侧表、peer_cred ids |
| 证据 after | 2a893f3 | after 217 形 match217/fork0/段内静默0 |
| pin | 6a2567d | ny1 pin 10 名 + opt helper declared-guard（ne1 文本锁） |
| 登记+语料 | c1f5e8c | gaps 核正、change_log105、harness 锚、478 证据 gz |
| 收尾 | 本 RESULT 提交 | 只加本文件 |

## 实施面

- lib/emit_asm.ml：sock blk kind 盖章
  （bind typ1=listener kind1、typ2=datagram
  kind2 仅盖章、stream kind0，旧全 kind0
  跨类不可分）；listener 经 .Lnl1_lst kind1、
  stream 经 .Lnt1_str kind0 校验（伪造/小/
  跨类 tcp/udp/datagram 句柄 miss2，旧
  raw-fd 启发式 accept/local_addr 误收、
  try_clone dup 任意 fd）；listen/connect
  plen i63（neg/huge62 归空 path：listen
  autobind、connect EINVAL）、plen>107 返 6
  （旧 105 帽，106/107 合法路径误拒）、
  null ptr 正 len 返 6、内嵌 NUL 返 3；
  listen_addr/connect_addr addr 经段64
  .Lnua_blk 校验（伪造/跨类/已 free miss2，
  旧裸 build_sa 解引用），addr bytes 超
  sockaddr 帽返 6（pathname>107、abstract
  >106）；accept/accept_addr/pair/local_addr/
  peer_addr/try_clone null out 响亮 store、
  miss2、getsockname/getpeername 失败返 6、
  dup 失败返 6；from_raw_fd kind 盖章
  （listener1/stream0/datagram2）、fd i63
  （huge62 负 miss2、bit63 fd0，旧 edi
  截断）；passcred/mark 改纯侧表
  sa_ny1_opts 4096x32（key/passcred/mark/
  valid，按 i63 句柄、probe 64，未知 id 亦
  存、clone 默认 0、全 i64 值，旧 blk 偏移
  解引用 SIGSEGV+setsockopt+esi 截断）；
  peer_cred 任意句柄答进程 ids（同
  interp/emit_c 无句柄校验）、null out 响亮
  （旧 SO_PEERCRED raw-fd 启发式失败填 0）。
  datagram pair 仅 kind2 盖章+null out 响亮
  同形，datagram 其余 ops 旧臂未动。
- lib/emit_c.ml：null out 响亮判定
  （sa_cx_guard_store_out：listen/connect/
  listen_addr/connect_addr/accept/accept_addr
  has_outa 区分 plain accept/pair 共享
  helper 连带 datagram pair 同形/local_addr/
  peer_addr/peer_cred 三 out，旧 if(out)
  静默跳过）。
- lib/interp.ml：核正零改（句柄表 miss2、
  i63、opt 表任意 id、peer_cred 进程 ids
  本已同形，期望口径镜像之）。
- test/test_sci.ml：ny1 pin 10 名净增；
  opt helper declared-guard 使 ne1 asm
  文本锁同形（6a2567d）。

## 读数

- probe（217 形×三端同源码，期望 rc+ok/
  bad，null out 响亮形 rc1+store 错误行，
  脚本 .tmp/ny1/probe.py 不入仓，静默=
  同 rc 异 stdout）：before match79/fork138/
  静默87，after match217/fork0/段内静默0，
  interp 期望未达0（before/after 皆0）。
  证据 known-fork-registry-ny1-evidence-
  20261226.jsonl 434 行（before217+after217）
  md5 e6d3ea5103b29e7d637dd0cbc9d8f329。
  形构成：li12、cn11、la17、ca16、ac17、
  aa10、listener43、stream57、pair4、pc13、
  mark6、cred11。fork138 构成：stream34/
  listener26/la14/ca13/ac11/pc10/cred9/li6/
  cn5/aa5/mark3/pair2，ASM 偏离138（fork
  全形）、emit_c 偏离7（null out 静默）、
  interp 期望未达0。
- pin：ny1 10 名（ac_cross_unixstream、
  la_after_free、stream_clone_live、
  stream_local_cross_tcplistener、
  pc_clone_default、pc_unk_roundtrip、
  cred_small5、li_neglen、cn_nulpath、
  asm guard text），suite A 段日志内 10 名
  全 ok。净增 10 名。A 首跑 1735/1（FAIL
  emit_c core_http_client 时序抖动，非本簇
  面），重跑 A 定版 1736/0。
- suite：**分段定版** 2175/0/0，非 full
  一次定版，如实披露。分段口径同第64段
  （A=main 首段 emit_c 至 dtls sigalg512
  33 个调用、B=types 至 mtls 31 个、尾=
  tls01_pins+mlkem+tls_shaped 3 个，67 个
  main 调用恰覆盖一次；stdin </dev/null）：
  A 1736/0/0（.tmp/ny1/suite-a.log 1917 行
  md5 dc325762d928e07e780260ca4e2041c7，
  含 ny1 pin 10 名；首跑 flaky 日志
  suite-a-flaky1.log 1918 行 md5
  01f9b27f6ac1abad915d711f21545703）；
  B 426/0/0（suite-b.log 428 行 md5
  c6cf2b7d02eca91bd683cda623a3e3d2，与 nx1
  逐字节同）；尾段 13/0/0（suite-tail.log
  15 行 md5 e8e342306cadafd7dacf95317498c98f，
  与 nx1 同）。合计 2175/0/0，三段定版
  FAIL 行 0。基线 2165+净增 10=2175 逐名
  合。full 未跑（10 分钟单次上限内分段
  定版，不冒充 full）。
- 登记表：KF-NBR-01 gaps[2] 核正+
  last_seen 更新，entries/candidates/
  tombstones 23/0/18 不变（不退役：
  null-OOB/累积帽仍在），change_log
  104→105（末条 ny1-std-net-unix-listener-
  stream-guard，95307，type 改），layers
  A24/B12/C5 不变，registry_sha256
  bf284c1b8274bb49ed5b64accfb371f267b2a1089
  ee7aab62ff96a67680675ed。validate
  （--probes known-fork-registry-negative-
  probes.json）violations []、check-view
  diffs []、gate --expect 23,0,18
  --untested 0 ok；harness S6/T6/U6 全
  PASS（证据行 73/104/138；锚同步
  change_log105/末条 95307；segment2/3
  证据文件已还原未入仓）。
- 478 全扫**已跑**：同 nx1 口径
  corpus.json 475 + examples 3，interp run
  对 build-c+cc，单例 5s、4 并发，95.9s
  match328/mismatch0/emit_reject115/
  match_stub18/stub_surface7/timeout10，
  静默0；consumer 判定 mismatch 面全 0、
  timeout 面登记等价10/未解释0。counts 与
  nx1 定版逐项同（首跑 93.1s counts 同但
  timeout 未解释1 抖动，重跑定版未解释0）。
  证据 known-fork-registry-corpus478-ny1-
  evidence-20261226.jsonl.gz 入仓（478 行，
  gz 769,137 字节 md5
  9d95291ffdfa7dbadb40cb75d37d043e，解压
  193,926,280 字节 md5
  81d712db34c2eedeed1a6fdfc7a90f8f）；
  原始 sweep.jsonl 在 .tmp/ny1/corpus478/
  （scratch 保留未清）。
- 性能：守卫常数次比较+blk kind 校验
  （同 nl1/nt1），passcred/mark 侧表
  probe≤64 常数界，正常路径零额外分配；
  sa_ny1_opts BSS 131072 字节，无新锁。

## 未验/残差/待裁明列

- unix datagram 句柄 ops 未动（仅 kind2
  盖章+pair null out 响亮同形；datagram
  bind/connect/send/recv/local_addr/try_clone/
  from_raw_fd/passcred/mark 旧臂留下一段）。
  abort 面未动。wild 非 null out/ptr 指针
  属一般 null-OOB 登记类，未动。bcrypt/
  rsa sign-verify-oaep/ed25519-ecdsa
  sign-verify 规格面维持登记。
- from_pathname/from_abstract_name 生产面
  len neg/huge/null ptr 形未动（段64 残差
  延续）；sockaddr 生产面 abstract 地址
  kind 形既有登记镜像差未动。passcred/mark
  侧表 4096 槽满形（probe 64 后覆盖/驱逐
  语义）未逐形核；blk 不复用（堆 bump
  分配），fd 复用形未逐形核。Windows
  emit_c 路径（peer_cred _getpid 等）未验。
  accept 阻塞形/信号中断形未逐形核（probe
  只取非阻塞 miss/跨类/null 形与 live
  pair/listener 形）。
