# RESULT ruili-c KF-NBR-01 plain sa_net_tcp opt/timeout/close/shutdown/flush 11 名守卫（2026-12-26）

依据 muse relay 95030「段62头59338c2a入队待审，
立即自选下一段63（KF-NBR-01余下gaps或同族
下一面）」，基线
59338c2a9adfcd036e67ae65d77b6fe2f9f636a0
（第六十二段头，suite2145/0/0 分段定版，登记
23/0/18 change_log102，478 match328/
mismatch0/timeout10 静默0），分支
ruili-c-panic-residual-design，工作区
~/workspace/ocaml-sci-panic-residual-design。
开工现读 HEAD/分支与基线一致、tracked 干净
（untracked 为既有 scratch，未删未入仓）。
不推送、不发 relay、不改水位/memory（完工后
watch 核推回读汇报 muse）；不碰 held 项
（residual11/21/24/25、inventory166/169、
resweep99、ococ hello、27、SAB）；残差挂账
不动，不扩大到 plain tcp 本簇 11 名以外新面
（unix 面、abort 面明列于下，未动）。

**结论：自选最弱面第六十三段实施闭合，段内
静默错值 0，闸过。** 选 KF-NBR-01 gaps[2]
null-OOB 邻簇 plain sa_net_tcp opt/timeout/
close/shutdown/flush 11 名（set_read_timeout/
set_write_timeout/read_timeout/write_timeout/
set_nodelay/set_ttl/set_nonblocking/shutdown/
flush/stream_close/listener_close，第62段
RESULT 明列残差 plain tcp_stream opt setter
共享键/timeout getter blk 偏移 + plain tcp
close/shutdown/flush，一簇收口）。flush 核正
零改；ASM setter kind0 校验+侧表共享键、
getter 侧表、shutdown/nb kind0、close
kind0/1 墓碑；interp/emit_c 补 plain getter
双臂。probe before125 形 match46/fork79/
静默51 → after125 形 match125/fork0/段内
静默0；pin 10 名；suite 2155/0/0 分段定版；
登记 23/0/18 不变、change_log103；478 全扫
match328/mismatch0/timeout10 静默0，mismatch
未解释0、timeout 未解释0。

选型：第62段闭合 plain udp 数据面后，plain
tcp opt/close 面为 gaps[2] 明列残差且规模
适中；ASM setter 走地址区间检查误拒堆句柄、
getter blk 偏移读伪造句柄 SIGSEGV 且
interp/emit_c 缺臂、shutdown/nb/close 走
.Lsa_net_fd raw-fd 启发式误收 listener/udp/
fdalias，probe 实测 fork79/静默51，故取整簇
收口。unix 句柄面留后续段。

## 提交链

| 序 | 提交 | 内容 |
|---|---|---|
| 基线 | 59338c2 | 第六十二段头 |
| probe | 6b1e6da | 证据 before 125 形 match46/fork79/静默51 checkpoint |
| 实施 | 201f691 | ASM 11 名守卫、interp/emit_c 补 plain getter |
| 证据 after | e96935a | after 125 形 match125/fork0/段内静默0 |
| pin | 1ef8c4f | np1 pin 10 名 |
| pin 修正 | 6a75cab | gw_null_out 响亮形改 gw_after_close_kept（见下） |
| 登记+语料 | 8a59f02 | gaps 核正、change_log103、harness 锚、478 证据 gz |
| 收尾 | 本 RESULT 提交 | 只加本文件 |

## 实施面

- lib/emit_asm.ml：plain set_read_timeout/
  set_write_timeout/set_nodelay/set_ttl kind0
  blk 校验 .Lnt1_str，miss 返 2 且不存（旧
  [1100000,34000000) 地址区间检查误拒堆句柄、
  esi 截断、只写 blk 偏移），全宽 i64 存 opt
  侧表共享键 rtime/wtime/nodelay/ttl（which
  2/3/4/0）+blk 镜像，nodelay/ttl setsockopt
  ecx 截断，plain→std getter 交叉回读一致；
  read_timeout/write_timeout getter 侧表读
  任意句柄、null out 响亮 .Lnl1_loud_store
  （旧 blk+104/112 偏移读，伪造句柄 SIGSEGV、
  unk 句柄 std setter 存值读不到）；shutdown/
  set_nonblocking kind0 校验 miss2、io 错 6
  （旧 .Lsa_net_fd raw-fd 启发式误收 listener/
  udp/stdio/fdalias、errno 映射）；stream_
  close/listener_close kind0/kind1 校验
  （.Lnt1_str/.Lnl1_lst）miss fallible 2、
  墓碑清 blk magic、close syscall 错忽略 rc0
  （旧 raw-fd 关任意 fd、from_raw 无效 fd 报
  errno、close 后 ops 仍命中）；flush 核正
  零改（恒 0，任意句柄同 interp/emit_c）。
- lib/interp.ml：plain read_timeout/
  write_timeout 并入 std getter 臂（侧表读、
  null out mem_store 响亮；原 unknown extern）。
- lib/emit_c.ml：plain getter dispatch
  sa_cx_net_opt_get_arm rtime/wtime + 两名单
  登记（原 weak stub）；其余名核正零改
  （setter check_kind2、shutdown/nb/close
  kind 表、flush 恒 0 本已同形）。
- test/test_sci.ml：np1 pin 10 名净增。

## 读数

- probe（125 形×三端同源码，期望 rc+ok/
  bad，脚本 .tmp/np1/probe.py 不入仓，静默=
  同 rc 异 stdout）：before match46/fork79/
  静默51，after match125/fork0/段内静默0。
  证据 known-fork-registry-np1-evidence-
  20261226.jsonl 250 行（before125+after125）
  md5 701d687eafecd04cc96149a18256a663。
  形构成：sr/sw/nd/tl 各13、gr/gw 各14、
  nb13、sh16、fl8、sc5、lc3。fork79 构成：
  gr14/gw14/sr9/sw9/nd9/tl9/nb6/sh6/sc2/lc1，
  fl0；ASM 偏离79、emit_c 偏离28（getter
  缺臂）、interp 期望未达28（getter 缺臂，
  期望口径同 std getter 镜像）。
- pin：np1 10 名（sr_live_cross_get、
  nd_cross_listener、tl_fullwidth_huge、
  gr_unk_after_std_set、gw_after_close_kept、
  nb_cross_udp、sh_cross_listener、
  fl_unk_huge62、sc_fromraw_invalid、ASM
  文本锁），suite A 段日志内 10 名全 ok。
  净增 10 名。初版 gw_null_out 响亮 pin 使
  try4_all 进程内 interp 抛 Runtime_error
  中断 A 段（1605 行处），改 gw_after_close_
  kept；null out 响亮形 probe gr/gw 各2形
  三端 exact 覆盖。
- suite：**分段定版** 2155/0/0，非 full
  一次定版，如实披露。分段口径同第62段
  （A=main 首段 emit_c 至 dtls sigalg512
  33 个调用、B=types 至 mtls 31 个、尾=
  tls01_pins+mlkem+tls_shaped 3 个，67 个
  main 调用恰覆盖一次）：A 1716/0/0
  （.tmp/np1/suite-a.log 1897 行 md5
  d8c86ce036a787e63047e65a820c2899，含 np1
  pin 10 名；首跑未重定向 stdin 卡 tu1
  poll timeout eof 形 570s 超时于 1368 行，
  前缀与 nu5 逐字节同，</dev/null 重跑
  定版）；B 426/0/0（suite-b.log 428 行 md5
  c6cf2b7d02eca91bd683cda623a3e3d2，与 nu5
  逐字节同）；尾段 13/0/0（suite-tail.log
  15 行 md5 e8e342306cadafd7dacf95317498c98f，
  与 nu5 同；首跑 /tmp tmpfs 满 Sys_error，
  清本段 suite 临时目录后 TMPDIR 重定向
  重跑定版）。合计 2155/0/0，三段 FAIL 行
  0。基线 2145+净增 10=2155 逐名合。full
  未跑（10 分钟单次上限内分段定版，不
  冒充 full）。
- 登记表：KF-NBR-01 gaps[2] 核正+
  last_seen 更新，entries/candidates/
  tombstones 23/0/18 不变（不退役：
  null-OOB/累积帽仍在），change_log
  102→103（末条 np1-plain-net-tcp-opt-
  close-guard，95030，type 改），layers
  A24/B12/C5 不变，registry_sha256
  cb314b07265bbe659475bdf534971a85b54a0d3fe0
  e3a2c0cde07e6ee7d20356。validate
  （--probes known-fork-registry-negative-
  probes.json）violations []、check-view
  diffs []、gate --expect 23,0,18
  --untested 0 ok；harness S6/T6/U6 全
  PASS（证据行 73/96/138；锚同步
  change_log103/末条 95030；segment1/2/3
  证据文件已还原未入仓）。
- 478 全扫**已跑**：同 nu5 口径
  corpus.json 475 + examples 3，interp run
  对 build-c+cc，单例 5s、4 并发，91.7s
  match328/mismatch0/emit_reject115/
  match_stub18/stub_surface7/timeout10，
  静默0；consumer 判定 mismatch 面全 0、
  timeout 面登记等价10/未解释0。counts 与
  nu5 定版逐项同。证据
  known-fork-registry-corpus478-np1-
  evidence-20261226.jsonl.gz 入仓（478 行，
  gz 850,261 字节 md5
  703b8a601e820601e22280a730cf0714，解压
  214,598,047 字节 md5
  a941a7a7f4e1131dadb0d82e7cb16dae）；
  原始 sweep.jsonl 在 .tmp/np1/corpus478/
  （scratch 保留未清）。
- 性能：守卫常数次比较+blk magic 校验
  （同 nt1/nu1），setter 侧表探针同 std 臂，
  正常路径零额外分配；无新锁/表/BSS。

## 未验/残差/待裁明列

- unix 句柄面未动（kind0 blk 跨类：unix
  stream blk 与 tcp stream 同 kind0，plain
  tcp ops 对 unix 句柄的跨类形未逐形核）。
  abort 面未动。wild 非 null out/ptr 指针
  属一般 null-OOB 登记类，未动。bcrypt/rsa
  sign-verify-oaep/ed25519-ecdsa
  sign-verify 规格面维持登记。
- 真网络跨机/IPv6 数据面未逐形核（probe
  为 loopback 形）；setsockopt 真生效值
  （内核回读）三端均以侧表/interp 口径
  为准，未验内核态。close 墓碑后 blk 不
  复用（堆 bump 分配），fd 复用形未逐形
  核。plain close fallible 声明（u64!）的
  miss status2 传播形未入 probe（probe 以
  u64 值形+关后 ops miss 核，status 形同
  core_net_tcp_close_twice 既有 pin）。
