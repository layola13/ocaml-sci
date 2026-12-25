# RESULT ruili-c KF-NBR-01 sa_std_net tcp_connect 族 4 名守卫（2026-12-25）

依据 muse relay 93578「第56段入账，第57段
自选小节开工，探针先行、静默0为门。」，基线
778a9ef0a4dea75d2dd4836662ca1d30fa64ead7
（第五十六段头，suite2085/0/0 分段定版，登记
23/0/18 change_log96，478 match328/
mismatch0/timeout10 静默0），分支
ruili-c-panic-residual-design，工作区
~/workspace/ocaml-sci-panic-residual-design。
续跑接手现头 48b52b9（叠基线三提交：probe
before、C 侧 checkpoint、ASM 侧 checkpoint，
均未证），工作树未提交 M lib/emit_asm.ml
一处（.Lnct huge 跳转标签 jl .Lnct_go 改
.Lnct_nonzero）自核属本段实施，先提交
checkpoint f0421e4 防再丢；其余 untracked
为既有 scratch，未删未入仓。不推送、不发
relay、不改水位/memory（完工后 watch 核推
回读汇报 muse）；不碰 held 项
（residual11/21/24/25、inventory166/169、
resweep99、ococ hello、27、SAB）；残差挂账
不动，不扩大到 tcp_connect 族 4 名以外新面
（udp/unix 句柄面明列于下，未动）。

**结论：自选最弱面第五十七段实施闭合，段内
静默错值 0，闸过。** 选 KF-NBR-01 gaps[2]
null-OOB 邻簇 sa_std_net tcp_connect 族
4 名（connect/connect_timeout/
connect_timeout_all/connect_timeout_addr，
第56段 RESULT 明列残差）。null out 响亮
store 先行，port i63 归一+16 位 wrap，
hlen i63<=0 空 host 作 ::1，null/NUL/超限
host 归6，tmo0 归1、huge tmo select
EINVAL 上限归3，addr 句柄 blk 校验 miss2；
emit_c 同口径核正；interp 零改。probe
115 形 before match55/fork60/静默27
→ after match115/fork0/段内静默0；pin
10 名；suite 2095/0/0 分段定版；登记
23/0/18 不变、change_log97；478 全扫
match328/mismatch0/timeout10 静默0，
mismatch 未解释0、timeout 未解释0。

选型：第56段闭合 tcp_stream 句柄 11 名后，
connect 族 4 名为 gaps[2] 明列的下一整簇
（host/port/timeout/null out/addr 句柄形），
probe 实测 fork60/静默27，偏离端 ASM
59 形、emit_c 26 形，故取整簇收口。

## 提交链

| 序 | 提交 | 内容 |
|---|---|---|
| 基线 | 778a9ef | 第五十六段头 |
| probe | d99cdb7 | 证据 before 115 形 match55/fork60/静默27 |
| 实施 | b91daf6 | emit_c nullout 响亮/空 host ::1/host 失败6/tmohuge 上限3（checkpoint 未证） |
| 实施 | 48b52b9 | ASM nullout 响亮/port i63-wrap/空 ::1/addr blk/tmo0-上限（checkpoint 未证） |
| 实施补 | f0421e4 | 接手未提交改动 checkpoint：nct huge 跳转标签修正 |
| 实施补2 | 0f07a24 | 空 host ::1 按 parse6 u16-LE 填末字低字节（原填末字节连 ::100 静默13） |
| 证据 after | 836b57f | after 115 形 match115/fork0/段内静默0 |
| pin | ba8c4b1 | nc1 pin 10 名 |
| pin 修正 | 2cb1203..1eeb242 | nullout 响亮形 try4 不可载换 ct_portneg_badhost；中途 re.sub 转义损坏源码致 Trap，lambda 替换恢复，mini 10/10 预验 |
| 登记+语料 | ea008e9 | gaps 核正、change_log97、harness 锚、478 证据 gz |
| 收尾 | 本 RESULT 提交 | 只加本文件 |

## 实施面

- lib/emit_asm.ml：connect 臂 null out
  .Lnl1_loud_store 响亮、槽先清0、port
  and 65535 wrap、hlen i63（shl/sar）
  <=0 空 host 构造 ::1 addr blk（ip 按
  parse6 u16-LE 形末字低字节=1，build_sa
  16 位交换）、hlen>0 null host 归6、
  resolve 失败归6、连接失败 map_err；
  connect_timeout/_all 臂 null out 响亮、
  port i63>65535 归1 否则 wrap16、tmo0
  归1、hlen i63<=0 空 ::1、null host
  归6、连接失败归3；connect_timeout_addr
  臂 null out 响亮、tmo0 归1 在句柄校验
  前、ah i63 heap 界+剩余>=256+magic
  1380204878+fam 2/10 校验 miss2、连接
  失败归3；.Lsa_net_connect_timeout
  tmo>=2147483648000000000（select
  EINVAL 界）归3 活连接亦然，poll ms
  负/零归0、上限 2147483647。
- lib/emit_c.ml：connect/timeout/addr 三臂
  sa_cx_guard_store_out null out 响亮先行、
  槽清0；host 失败（null/NUL/超限）归6；
  空 host 构造 ::1 na（ip[15]=1、v6=1）；
  port i63（sockaddr 内 16 位 wrap）；
  connect_timeout 内核 tmo>=2^31 秒界
  返回失败归3。
- lib/interp.ml：零改（期望口径以 interp
  为准，emit_c 26 形分叉核正至 interp）。
- test/test_sci.ml：nc1 pin 10 名净增。

## 读数

- probe（115 形×三端同源码，期望 rc+ok/
  bad 或 loud rc1+stderr，脚本 .tmp/nc1/
  probe.py 不入仓，静默=同 rc 异 stdout）：
  before match55/fork60/静默27，after
  match115/fork0/段内静默0。证据
  known-fork-registry-nc1-evidence-
  20261225.jsonl 230 行（before115+
  after115）md5
  836a1966fdda42e76dfdd34a1833351b。
  fork60 构成：ASM 偏离 59 形（SIGSEGV33：
  null out 解引用、null host、addr 伪造/
  小/fdalias 句柄解引用；bad27 静默：
  port 截断/拒、空 host、tmo huge 等），
  emit_c 分叉 26 形（null out 静默跳过、
  空 host、host 失败码、tmohuge），interp
  期望 ok/loud（loud12 形 null out）。
  期望口径核正：connect port 16 位 wrap
  活连（port+65536/+2^32/bit63 均连通）、
  timeout 臂 port i63>65535 归1 而负/bit63
  wrap 活连、hlen i63<=0 空 host ::1
  （len0/neg/huge62/bit63 同形，拒连归6/
  3、活连 ::1 成功）、tmo0 归1 在 host/
  addr 校验前、tmohuge>=2^31s 归3 活连
  亦然、tmoneg/bit63 无符号大值活连、
  addr bit63 别名活连、big32/cross
  listener/stream miss2、badhost 优先于
  port 负（归6）。续跑中段 after 曾
  match102/静默13（空 host ::1 字节序
  填错连 ::100），修正 0f07a24 后定版
  match115。
- pin：nc1 10 名（cn_live_port_p65536、
  cn_host_len0_refused、cn_host_empty_
  live6、cn_host_nulbyte、ct_tmohuge_
  live、ct_host_lenhuge、ct_portneg_
  badhost、cd_cross_listener、
  cd_alias_bit63、asm guard text），
  suite A 段日志内 10 名全 ok，mini
  独立预验 10/10。净增 10 名。nullout
  响亮形 interp 进程内抛 Runtime_error，
  try4_all 不可载，未入 pin（probe
  12 形覆盖）。
- suite：**分段定版** 2095/0/0，非 full
  一次定版，如实披露。分段口径同第56段
  （A=main 首段 emit_c 至 dtls sigalg512
  33 个调用、B=types 至 mtls 31 个、尾=
  tls01_pins+mlkem+tls_shaped 3 个，67 个
  main 调用恰覆盖一次）：A 1656/0/0
  （.tmp/nc1/suite-a.log 1837 行 md5
  761f979e178ea1f7ee60571dd19e6764，
  506s；中途服务重启杀一跑、pin 修正前
  Trap 两跑，均未计入定版）；B 426/0/0
  （suite-b.log 428 行 md5
  c6cf2b7d02eca91bd683cda623a3e3d2，
  与 nt1 逐字节同，182s）；尾段 13/0/0
  （suite-tail.log 15 行 md5
  e8e342306cadafd7dacf95317498c98f，
  与 nt1 同，5s）。合计 2095/0/0，三段
  FAIL 行 0。基线 2085+净增 10=2095 逐名
  合。TMPDIR 落 .tmp/nc1/tmp、stdin
  /dev/null。full 未跑（10 分钟单次上限
  内分段定版，不冒充 full）。
- 登记表：KF-NBR-01 gaps[2] 核正+
  last_seen 更新，entries/candidates/
  tombstones 23/0/18 不变（不退役：
  null-OOB/累积帽仍在），change_log
  96→97（末条 nc1-std-net-tcp-connect-
  guard，93578，type 改），layers
  A24/B12/C5 不变，registry_sha256
  70fd72cf85e09d53bc9152c782c82dc63bcab
  776dfeca23f78a80b5d61fe6432。validate
  （--probes known-fork-registry-negative-
  probes.json）violations []、check-view
  diffs []、gate --expect 23,0,18
  --untested 0 ok；harness S6/T6/U6 全
  PASS（证据行 73/96/138；锚同步
  change_log97/末条 93578；segment1/2/3
  证据文件已还原未入仓）。
- 478 全扫**已跑**：同 nt1 口径
  corpus.json 475（md5 41a2200a…）+
  examples 3，interp run 对 build-c+cc，
  单例 5s、4 并发。首跑 match327/
  timeout11（29755ec96b interp 时序
  timeout，判定未解释1），二跑定版
  92.7s match328/mismatch0/
  emit_reject115/match_stub18/
  stub_surface7/timeout10，静默0；
  consumer 判定 mismatch 面全 0、timeout
  面登记等价10/未解释0。counts 与 nt1
  定版逐项同。证据
  known-fork-registry-corpus478-nc1-
  evidence-20261225.jsonl.gz 入仓（11 行，
  gz 796,828 字节 md5
  561a47962ffe8fa686bb4c0ac8f94c49，解压
  204,945,941 字节 md5
  1c69c2b05b49795a612bfd10bf8ddbf6）；原始
  sweep.jsonl 在 .tmp/nc1/corpus478/
  （scratch 保留未清）。
- 性能：守卫常数次比较，正常路径零额外
  分配（空 host addr blk 与 resolve 路径
  同形）；无新锁/表。

## 未验/残差/待裁明列

- udp/unix 句柄面未动；abort 面未动。
  wild 非 null out/host 指针属一般
  null-OOB 登记类，未动。
- addr blk 跨类残差：sock blk（kind0）
  magic 同、fam 字段为 kind 值非 2/10
  故 miss2 已核（cross listener/stream
  形）；伪造 heap 内 magic+fam 齐的 blk
  仍被 ASM 接受，interp/emit_c 表 miss2，
  维持登记类。句柄值形维持残差（ASM 堆
  指针，interp/emit_c 计数句柄）。
- host 超限形（len2g/huge62 正值）三端
  归6 已核；host 实际可读长于声明 len
  的截断形（trunc5）已核；DNS 真解析
  （/etc/hosts 外）三端同走系统解析，
  未验。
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
