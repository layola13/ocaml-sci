# RESULT ruili-c KF-NBR-01 sa_std_net udp 数据面 12 名守卫（2026-12-25）

依据 muse relay 94200「段57入账，段58。」，
基线 8a22b735d568bf6bc6056c4651f74a6e103aba2c
（第五十七段头，suite2095/0/0 分段定版，登记
23/0/18 change_log97，478 match328/
mismatch0/timeout10 静默0），分支
ruili-c-panic-residual-design，工作区
~/workspace/ocaml-sci-panic-residual-design。
开工现读 HEAD/分支/tracked 干净与基线一致；
untracked 为既有 scratch，未删未入仓。不推送、
不发 relay、不改水位/memory（完工后 watch 核推
回读汇报 muse）；不碰 held 项
（residual11/21/24/25、inventory166/169、
resweep99、ococ hello、27、SAB）；残差挂账
不动，不扩大到 udp 数据面 12 名以外新面
（udp opt/vectored 等与 unix 面明列于下，未动；
from_raw_fd 仅 kind2 戳记、try_clone 靠 blk
拷贝带 kind）。

**结论：自选最弱面第五十八段实施闭合，段内
静默错值 0，闸过。** 选 KF-NBR-01 gaps[2]
null-OOB 邻簇 sa_std_net udp 数据面 12 名
（bind/connect/connect_addr/send/send_to/
send_to_addr/recv/recv_from/peek/peek_from/
local_addr/peer_addr，第57段 RESULT 明列残差
udp/unix 句柄面之 udp 数据面子簇）。ASM
kind2 sock blk 校验 .Lnu1_udp + addr blk
magic/fam 校验 .Lnu1_addr miss2，host/port/
len/cap i63，null 形，io 错归6；emit_c bind
nullout 响亮/解析失败6、std/plain 分流
nullout 成功6、null buf staging 丢弃；interp
零改。probe before110 形 match36/fork74/
静默42 → after111 形 match111/fork0/段内
静默0；pin 10 名；suite 2105/0/0 分段定版；
登记 23/0/18 不变、change_log98；478 全扫
match328/mismatch0/timeout10 静默0，
mismatch 未解释0、timeout 未解释0。

选型：第57段闭合 tcp_connect 族后，udp/unix
句柄面为 gaps[2] 明列残差；udp 数据面 12 名
ASM 仍走 .Lsa_net_fd raw-fd 启发式（误收
stdio/任意 fd）、connect 臂寄存器错位传句柄
作 host、local/peer null out 解引用 SIGSEGV，
probe 实测 fork74/静默42，故取整簇收口。
unix 面与 udp opt/vectored 面留后续段。

环境注记：probe before 中段起本机 unconnected
UDP sendto 全 EPERM（connected send 正常，
strace 实证 sendto=-1 EPERM，before 前段
send_to 正常），before 尾段约 p093 起队列形
timeout 污染、读数如实保留；after 队列改
connect+send，send_to 成功路径 after 未再验
（before p024 三端 match 已证，send_to 错误/
miss/host/len/nullout 形 after 全验，nullout
成功与 EPERM 同归6 不区分）。suite/478 未受
影响（478 counts 与 nc1 逐项同）。

## 提交链

| 序 | 提交 | 内容 |
|---|---|---|
| 基线 | 8a22b73 | 第五十七段头 |
| probe | d8369c3 | 证据 before 110 形 match36/fork74/静默42 checkpoint |
| 实施 | 20a0267 | ASM kind2/.Lnu1_udp/.Lnu1_addr/host-port-len-cap i63/null 形/io6/connect 寄存器修正（checkpoint 未证） |
| 实施 | e4fadd9 | emit_c bind loud/解析6、std/plain 分流、null buf staging；ASM len 负归6（checkpoint 未证） |
| 实施补 | 809f7ac | emit_c vectored 内部 send_to_na 补 std 参数 |
| 实施补2 | 5e2cfe5 | local/peer kind2 落点纠正（unix iter 还原）+parse4 inet_aton 短形 |
| 证据 after | c40b1a3 | after 110 形 match110/fork0/段内静默0 |
| pin | f0f91ed | nu1 pin 10 名 |
| cap 修正 | a3af26b | cap>1GiB 归6（DATA_MAX 哨兵/cut2 不变），probe cap2^40 形，pin 重生 |
| pin 修正 | 8d320af | 固定端口形与 try4 interp 残留 socket 冲突，换 ephemeral/无端口形，probe111/111 |
| 登记+语料 | e844a36 | gaps 核正、change_log98、harness 锚、478 证据 gz |
| 收尾 | 本 RESULT 提交 | 只加本文件 |

## 实施面

- lib/emit_asm.ml：.Lnu1_udp（i63 句柄须 heap
  sock blk magic+kind2，伪造/小/listener/
  stream/addr 句柄 miss2）、.Lnu1_addr（i63
  heap addr blk magic+fam2/10 miss2）；bind
  impl hlen i63<=0 空 host any、>1GiB/null
  host 归6、port 16 位 wrap、"0.0.0.0" 精确
  any、blk 戳 kind2，bind 臂 null out 响亮
  store 先行槽清0（plain bind 同 impl wrap）；
  connect miss2 先于 host、hlen i63<=0/null/
  >1GiB 归6、port wrap、寄存器修正（旧传
  句柄作 host 给 resolve）；connect_addr/
  send_to_addr 双 blk 校验 miss2；send/
  send_to len i63 负归6、len0 空包、>1GiB/
  null buf 归6、槽不动、null out 成功归6；
  recv cap i63<=0 槽0 不消费，peek/recv_from/
  peek_from cap 负归6、cap0 recv0、cap>1GiB
  归6，null buf 临时 mmap 丢弃，null out/
  outa 成功归6（out 先存）；local/peer null
  out 响亮、槽清0、miss2；全名 io 错归6
  （旧 map_err EPERM 归4 等）；from_raw_fd
  blk 戳 kind2；.Lsa_net_parse4 inet_aton
  短形（末段填剩余字节，"127.0"→127.0.0.0，
  interp getaddrinfo 同形，非末段 <=255）。
- lib/emit_c.ml：udp_bind null out 响亮、
  解析/host 失败归6（旧静默跳过/归3）；
  send/send_to/send_to_addr/recv/recv_from
  helper 加 std 分流（plain miss/失败 -2/-6
  不变，std null out/outa 成功归6、槽不动）；
  recv/recv_from null buf staging 丢弃，
  cap>DATA_MAX 与 cut2 out_ok 哨兵不变；
  vectored 内部调用补 std 参数。
- lib/interp.ml：零改（期望口径以 interp
  为准）。
- test/test_sci.ml：nu1 pin 10 名净增。

## 读数

- probe（before110/after111 形×三端同源码，
  期望 rc+ok/bad 或 loud rc1+stderr，脚本
  .tmp/nu1/probe.py 不入仓，静默=同 rc 异
  stdout）：before match36/fork74/静默42，
  after match111/fork0/段内静默0。证据
  known-fork-registry-nu1-evidence-
  20261225.jsonl 221 行（before110+
  after111）md5
  852083ede8611372eaeb6d2d241010c2。
  fork74 构成：ASM 偏离为主（null out/host
  解引用 SIGSEGV、raw-fd 误收、connect
  寄存器错位、port>65535 拒、hlen/len/cap
  无符号判、槽预清、io map 码），emit_c
  分叉（bind nullout 静默/解析归3、std
  nullout plain 化返计数、null buf 归6），
  interp 期望 ok/loud（loud bind/local/peer
  null out 3 形）。期望口径核正：bind 空
  host/0.0.0.0 any、port wrap 活绑、hlen
  i63<=0 空 host、connect/send_to 空 host
  归6、len 负归6（Unix.send len 负抛错）/
  len0 空包、recv cap<=0 槽0 不消费、peek/
  from cap 负归6、cap2^40 归6（interp OOM
  同形，cap2g interp 成功属 DATA_MAX 哨兵
  登记差）、null buf recv/peek 消费丢弃、
  null out 成功归6（mem_store 在 catch-all
  内）而 bind/local/peer 响亮、bit63 句柄/
  addr 别名活、big32/cross listener/stream/
  addr miss2。after 中途曾 match96/fork14
  （local/peer 落点误入 unix iter，已还原
  并纠正）与 cap 口径一轮（core_recv_
  huge_cap/cut2 FAIL，cap>1GiB 哨兵恢复后
  定版），均未计入定版读数。
- pin：nu1 10 名（ub_port_p65536、
  ub_host_lenneg、ub_host_trunc5、
  unk_sendto_fdalias、cross_listener_local、
  alias_bit63_local、cn_port_65536、
  send_unconnected、live_ephemeral、ASM
  文本锁），suite A 段日志内 10 名全 ok。
  净增 10 名。固定端口 pin 首版 5 名 FAIL
  （try4 interp 残留 socket 占端口），换
  ephemeral/无端口形后定版；nullout 响亮
  形 interp 进程内抛 Runtime_error，try4
  不可载，未入 pin（probe 3 形覆盖）。
- suite：**分段定版** 2105/0/0，非 full
  一次定版，如实披露。分段口径同第57段
  （A=main 首段 emit_c 至 dtls sigalg512
  33 个调用、B=types 至 mtls 31 个、尾=
  tls01_pins+mlkem+tls_shaped 3 个，67 个
  main 调用恰覆盖一次）：A 1666/0/0
  （.tmp/nu1/suite-a.log 1847 行 md5
  a7f34328740b6d3c8976642c97e60454；
  首跑 cap 口径 FAIL2 后挂起终止、pin
  固定端口 FAIL5 一跑，均未计入定版）；
  B 426/0/0（suite-b.log 428 行 md5
  c6cf2b7d02eca91bd683cda623a3e3d2，
  与 nc1 逐字节同）；尾段 13/0/0
  （suite-tail.log 15 行 md5
  e8e342306cadafd7dacf95317498c98f，
  与 nc1 同）。合计 2105/0/0，三段 FAIL
  行 0。基线 2095+净增 10=2105 逐名合。
  TMPDIR 落 .tmp/nu1/tmp、stdin
  /dev/null。full 未跑（10 分钟单次上限
  内分段定版，不冒充 full）。
- 登记表：KF-NBR-01 gaps[2] 核正+
  last_seen 更新，entries/candidates/
  tombstones 23/0/18 不变（不退役：
  null-OOB/累积帽仍在），change_log
  97→98（末条 nu1-std-net-udp-dataplane-
  guard，94200，type 改），layers
  A24/B12/C5 不变，registry_sha256
  105b3f284102dc5bb536e769eec000c71d2cb766
  81a770fc6f4f2981cc4eeba4。validate
  （--probes known-fork-registry-negative-
  probes.json）violations []、check-view
  diffs []、gate --expect 23,0,18
  --untested 0 ok；harness S6/T6/U6 全
  PASS（证据行 73/104/138；锚同步
  change_log98/末条 94200；segment1/2/3
  证据文件已还原未入仓）。
- 478 全扫**已跑**：同 nc1 口径
  corpus.json 475（md5 41a2200a…）+
  examples 3，interp run 对 build-c+cc，
  单例 5s、4 并发。首跑定版 94.7s
  match328/mismatch0/emit_reject115/
  match_stub18/stub_surface7/timeout10，
  静默0；consumer 判定 mismatch 面全 0、
  timeout 面登记等价10/未解释0。counts
  与 nc1 定版逐项同。证据
  known-fork-registry-corpus478-nu1-
  evidence-20261225.jsonl.gz 入仓（11 行，
  gz 834,536 字节 md5
  7f71018d67a8b244a4903aa7ef420c79，解压
  214,680,567 字节 md5
  017e1beacbc878e5bbba161786c8bff3）；原始
  sweep.jsonl 在 .tmp/nu1/corpus478/
  （scratch 保留未清）。
- 性能：守卫常数次比较，正常路径零额外
  分配（null buf 临时 mmap 仅该形）；无新
  锁/表。

## 未验/残差/待裁明列

- udp 其余面未动：opt 族（timeout/broadcast/
  ttl/buffer/multicast/only_v6 等）、
  vectored 三名、recv_msg/recv_multi、
  try_clone（clone 拷贝 kind2 blk 可用，
  miss 形未守卫）、from_raw_fd（仅 kind2
  戳，fd i63/null out 未守卫）、
  set_nonblocking、take_error、join/leave
  multicast。unix 句柄面未动（kind0 blk
  跨类）。abort 面未动。wild 非 null
  out/host/buf 指针属一般 null-OOB 登记
  类，未动。
- send_to 成功路径 after 未验（环境
  sendto EPERM，见上注记）；before p024
  三端 match 为据。cap 在 (1GiB,2^40)
  区间 interp 成功而 ASM/emit_c 哨兵归6，
  DATA_MAX 登记差维持。send len 超源块
  长（interp bounds 抛错归6）ASM 读 wild、
  emit_c staging 读，未逐形核。parse4
  单段大数（>16777215）/十六进制 inet_aton
  形 ASM 不识，登记残差。DNS 真解析
  （/etc/hosts 外）三端同走系统解析，
  未验。
- 伪造 heap 内 magic+kind2 齐的 blk 仍被
  ASM 接受，interp/emit_c 表 miss2，维持
  登记类。句柄值形维持残差（ASM 堆指针，
  interp/emit_c 计数句柄）。
- KF-NBR-01 其余邻面维持：一般
  null/OOB SIGSEGV、bcrypt/rsa
  sign-verify-oaep/ed25519-ecdsa
  sign-verify 规格面、heap 累积超帽
  panic107、unicode 40M arena 残差、
  4096 活表帽（modstate/env/idmap/chan/
  sync/task/metadata/dir）、cookie jar14
  名子簇、RLIMIT_AS 代价，未动。超帽
  正数 malloc/realloc fork2 维持登记
  待裁。
- 待裁维持：40M arena 扩容、calloc
  ASM 面、RSA>2048 客户端
  CertificateVerify ASM 响亮拒、
  KF-TLS-01 连绿销登记阈值 N，未动。
- KF-NBR-04/05 shapes 陈旧、KF-SIG-01
  SIGPIPE 继承分叉维持登记未动。
