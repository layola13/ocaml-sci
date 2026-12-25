# RESULT ruili-c KF-NBR-01 sa_std_net tcp_stream opt 22 名守卫（2026-12-25）

依据 muse relay 93253「第54段入账，第55段
自选小节开工，推后报号。」，基线
f3e68812e3a4fdd9b88fe5ebde794fdd69ad6fb9
（第五十四段头，suite2065/0/0 分段定版，登记
23/0/18 change_log94，478 match328/
mismatch0/timeout10 静默0），分支
ruili-c-panic-residual-design，工作区
~/workspace/ocaml-sci-panic-residual-design。
开工现读 HEAD/分支与交接一致、tracked 干净
（仅既有 untracked scratch，未删未入仓）。
不推送、不发 relay、不改水位/memory（完工后
watch 核推回读汇报 muse）；不碰 held 项
（residual11/21/24/25、inventory166/169、
resweep99、ococ hello、27、SAB）；残差挂账
不动，不扩大到 tcp_stream opt 22 名以外新面
（stream 其余句柄面、udp/unix 句柄面明列于
下，未动；共享 opt 侧表键改 i63 同涉
listener ttl/only_v6，属同一 interp 语义）。

**结论：自选最弱面第五十五段实施闭合，段内
静默错值 0，闸过。** 选 KF-NBR-01 gaps[2]
null-OOB 邻簇 sa_std_net tcp_stream opt
22 名（set_read_timeout/read_timeout/
set_write_timeout/write_timeout/set_nodelay/
nodelay/set_ttl/ttl/set_recv_buffer_size/
recv_buffer_size/set_send_buffer_size/
send_buffer_size/set_linger/linger/
set_quickack/quickack/set_deferaccept/
deferaccept/set_keepalive/keepalive/
set_keepalive_params/take_error）。ASM opt
侧表扩 4096x144 共 15 键、键改 i63 归一，
未知句柄 id 亦存全宽 i64（与 interp
net_stream_opts 一致），live sock blk magic
校验后镜像 blk 偏移+setsockopt，linger/kap
走侧表全宽，getter/linger/take_error null
out 响亮 store；interp/emit_c 本已同形，
零改。probe 112 形 before match20/fork92/
静默2 → after match112/fork0/段内静默0；
pin 10 名；suite 2075/0/0 分段定版；登记
23/0/18 不变、change_log95；478 全扫
match328/mismatch0/timeout10 静默0，
mismatch 未解释0、timeout 未解释0。

选型：登记表 gaps[2] 已闭合面至第54段
tcp_listener 14 名，残差明列 tcp_stream/
udp/unix 句柄面。tcp_stream opt 子簇与
listener opt 同形（interp 侧表存储、未知
句柄存取），probe 实测 fork92/静默2 且
偏离端全 ASM，故取整簇收口；stream 其余
句柄面（connect/read/write 等）留后续段。

## 提交链

| 序 | 提交 | 内容 |
|---|---|---|
| 基线 | f3e6881 | 第五十四段头 |
| probe | c6dc0ad | 证据 before 112 形 match20/fork92/静默2 |
| 实施 | b53a201 | ASM 侧表扩15键 i63 键/opt/linger/kap/take_error（checkpoint 未证） |
| 证据 after | c854104 | after 112 形 match112/fork0/段内静默0 |
| pin | 2fcbbdf | ns1 pin 10 名 |
| pin 修正 | 3ef384d | loud 形换 ttl_roundtrip/take_error_small5 |
| 登记+语料 | 11fdac5 | gaps 核正、change_log95、harness 锚、478 证据 gz |
| 收尾 | 本 RESULT 提交 | 只加本文件 |

## 实施面

- lib/emit_asm.ml：opt 侧表 sa_nl1_opts
  4096x32→4096x144（key+15 值+valid@128，
  BSS 128KiB→576KiB），键 bit63 清零改
  i63（负句柄别名形与 interp/emit_c 一致），
  覆槽清零其余键值；.Lns1_blk heap+magic
  校验（任意 kind）；stream opt/timeout
  setter 侧表存全宽+live blk 镜像+
  setsockopt（timeout 无 sockopt），getter
  侧表读+null loud，linger 双键侧表+
  顺序 null loud，kap 三键侧表+live 镜像，
  take_error 任意句柄存 0、null loud。
  plain sa_net_ 旧名与 udp opt 臂未动。
- lib/interp.ml、lib/emit_c.ml：零改
  （probe before interp 与 emit_c 112 形
  全一致，偏离端全 ASM）。
- test/test_sci.ml：ns1 pin 10 名净增。

## 读数

- probe（112 形×三端同源码，期望 rc+ok/
  bad 或 loud rc1+stderr，脚本 .tmp/ns1/
  probe.py 不入仓，静默=同 rc 异 stdout）：
  before match20/fork92/静默2，after
  match112/fork0/段内静默0。证据
  known-fork-registry-ns1-evidence-
  20261225.jsonl 224 行（before112+
  after112）md5
  eb5ffdfe2659ef251b120419bdae59ff。
  fork92 构成：偏离端 ASM 92 形（SIGSEGV
  90：getter/linger/kap 解引用、null out
  解引用等；bad 2 静默：cross ttl
  stream→listener、live clone ttl 继承
  blk 偏移），interp/emit_c 分叉 0。
  期望口径核正（全三端一致、非分叉）：
  未知句柄 opt 存取往返全宽（neg/huge62/
  big32 值）、bit63 别名、负句柄 i63 别名
  （-5 与 2^63-5 同键）、stream/listener
  ttl 同键互通、clone opt 默认 0、
  take_error 任意句柄存 0 rc0、null out
  响亮 rc1。
- pin：ns1 10 名（unk_nodelay_negval、
  unk_rtime_hugeval、unk_ttl_roundtrip、
  unk_linger_roundtrip、unk_kap_small5、
  unk_take_error_small5、alias_neg5_ttl、
  cross_ttl_stream_to_listener、
  live_clone_ttl_default、asm guard text），
  suite A 段日志内 10 名全 ok。净增 10 名。
  首版 pin 两 loud 形在 try4_all 内 interp
  Runtime_error 未捕获致 A 段崩（1523 行
  处），换非 loud 形后定版（probe 证据仍
  含 loud 形三端读数）。
- suite：**分段定版** 2075/0/0，非 full
  一次定版，如实披露。分段口径同第54段
  （A=main 首段至 dtls、B=types 至 mtls、
  尾=tls01_pins+mlkem+tls_shaped，67 个
  main 语句恰覆盖一次）：A 1636/0/0
  （.tmp/ns1/suite-a.log 1817 行 md5
  8b770bad9c98ef1c94076832dbdfdaba，
  487s）；B 426/0/0（suite-b.log 428 行
  md5 c6cf2b7d02eca91bd683cda623a3e3d2，
  与 nl1 逐字节同，186s）；尾段 13/0/0
  （suite-tail.log 15 行 md5
  e8e342306cadafd7dacf95317498c98f，
  与 nl1 同）。合计 2075/0/0，三段 FAIL
  行 0。基线 2065+净增 10=2075 逐名合。
  TMPDIR 落 .tmp/ns1/tmp、stdin
  /dev/null。full 未跑（10 分钟单次上限
  内分段定版，不冒充 full）。
- 登记表：KF-NBR-01 gaps[2] 核正+
  last_seen 更新，entries/candidates/
  tombstones 23/0/18 不变（不退役：
  null-OOB/累积帽仍在），change_log
  94→95（末条 ns1-std-net-tcp-stream-
  opt-guard，93253，type 改），layers
  A24/B12/C5 不变，registry_sha256
  8caf45d0a559d76d11a0917a3949c64e44b9
  52f7feb34795ec1e81b1a1569bcc。validate
  （--probes known-fork-registry-negative-
  probes.json）violations []、check-view
  diffs []、gate --expect 23,0,18
  --untested 0 ok；harness S6/T6/U6 全
  PASS（证据行 73/96/138；锚同步
  change_log95/末条 93253；segment1/2/3
  证据文件已还原未入仓）。
- 478 全扫**已跑**：同 nl1 口径
  corpus.json 475（md5 41a2200a…）+
  examples 3，interp run 对 build-c+cc，
  单例 5s、4 并发。首跑 match327/
  timeout11（29755ec96b interp 时序
  timeout），二跑 match328/timeout10 但
  rsakeygen e4bc24474d c 端先完、interp
  timeout，判定未解释1，三跑定版 91.1s
  match328/mismatch0/emit_reject115/
  match_stub18/stub_surface7/timeout10，
  静默0；consumer 判定 mismatch 面全 0、
  timeout 面登记等价10/未解释0。counts
  与 nl1 定版逐项同、timeout10 hash 序
  同。证据 known-fork-registry-
  corpus478-ns1-evidence-20261225.jsonl.gz
  入仓（11 行，gz 812,444 字节 md5
  9f2176471a6044524f191de2552440b7，解压
  208,960,423 字节 md5
  991d5df943afdf725e7a24b0e569b001）；
  原始 sweep.jsonl 在 .tmp/ns1/corpus478/
  （scratch 保留未清）。
- 性能：侧表哈希探查 ≤64 步、常数次
  比较，无新锁；BSS 侧表 +448KiB
  （4096x144），sock blk 不变。

## 未验/残差/待裁明列

- tcp_stream 其余句柄面未动（connect/
  connect_timeout 三名、read/peek/write/
  read_vectored/write_vectored、local_addr/
  peer_addr、try_clone、from_raw_fd、
  set_nonblocking、send_file，同形 raw-fd
  启发式/解引用仍在，待后续段）；udp/unix
  句柄面未动；abort 面未动。wild 非 null
  out 指针属一般 null-OOB 登记类，未动。
- opt 侧表 4096 帽：探查 64 步满后覆盖
  home 槽（覆槽已清零其余键），超帽 id
  的 opt 可能互踩，维持 4096 活表帽
  登记类；plain sa_net_ 旧名 opt 臂
  （check_kind 语义）未动，登记残差。
- clone blk 偏移拷贝残差：try_clone 拷
  blk 176 字节，timeout 等 blk 偏移随
  clone 继承（getter 侧表默认 0 已核正，
  blk 消费面未验）；句柄值形维持残差
  （ASM 堆指针，interp/emit_c fs_next
  计数）；stream 经 fd_close 关闭后 blk
  仍可用（interp net_streams 表亦不随
  fs close 失效，三端同形未验）。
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
