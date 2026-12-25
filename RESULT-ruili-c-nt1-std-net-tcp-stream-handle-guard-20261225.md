# RESULT ruili-c KF-NBR-01 sa_std_net tcp_stream 句柄 11 名守卫（2026-12-25）

依据 muse relay 93437「第55段入账，第56段
继续。」，基线
47a2d26f76a514f82b85cfed61aa1bd3ec222718
（第五十五段头，suite2075/0/0 分段定版，登记
23/0/18 change_log95，478 match328/
mismatch0/timeout10 静默0），分支
ruili-c-panic-residual-design，工作区
~/workspace/ocaml-sci-panic-residual-design。
开工现读 HEAD/分支与交接一致、tracked 干净
（仅既有 untracked scratch，未删未入仓）。
不推送、不发 relay、不改水位/memory（完工后
watch 核推回读汇报 muse）；不碰 held 项
（residual11/21/24/25、inventory166/169、
resweep99、ococ hello、27、SAB）；残差挂账
不动，不扩大到 tcp_stream 句柄 11 名以外新面
（connect/connect_timeout 三名、udp/unix
句柄面明列于下，未动；emit_c peer/vectored
共享助手同涉 udp peer，属同一 interp 语义）。

**结论：自选最弱面第五十六段实施闭合，段内
静默错值 0，闸过。** 选 KF-NBR-01 gaps[2]
null-OOB 邻簇 sa_std_net tcp_stream 句柄
11 名（read/peek/write/read_vectored/
write_vectored/local_addr/peer_addr/
try_clone/from_raw_fd/set_nonblocking/
send_file）。ASM 新增 .Lnt1_str kind0 sock
blk magic 校验（伪造/小/listener/file 句柄
miss2，旧 .Lsa_net_fd raw-fd 启发式误收
stdio/任意 fd），cap/len/count/blen i63
归一，null buf/out 形核正，send_file 文件
编码 fd 活校验；emit_c peer/vectored/null
out/send_file offset 核正；interp 零改。
probe 149 形 before match60/fork89/静默53
→ after match149/fork0/段内静默0；pin
10 名；suite 2085/0/0 分段定版；登记
23/0/18 不变、change_log96；478 全扫
match328/mismatch0/timeout10 静默0，
mismatch 未解释0、timeout 未解释0。

选型：登记表 gaps[2] 已闭合面至第55段
tcp_stream opt 22 名，残差明列 tcp_stream
其余句柄面/udp/unix 句柄面。tcp_stream
句柄子簇与 listener 同形（interp 句柄表
kind 校验、miss2），probe 实测 fork89/
静默53 且偏离端以 ASM 为主（emit_c 14 形
分叉），故取整簇收口；connect 三名留后续段。

## 提交链

| 序 | 提交 | 内容 |
|---|---|---|
| 基线 | 47a2d26 | 第五十五段头 |
| probe | a015929 | 证据 before 149 形 match60/fork89/静默53 |
| 实施 | 4379515 | ASM kind0 blk/cap-len-count-blen i63/null 形/send_file + emit_c 核正（checkpoint 未证） |
| 证据 after | bbdfcc7 | after 149 形 match149/fork0/段内静默0 |
| pin | 146854d | nt1 pin 10 名 |
| 登记+语料 | 886e99f | gaps 核正、change_log96、harness 锚、478 证据 gz |
| 收尾 | 本 RESULT 提交 | 只加本文件 |

## 实施面

- lib/emit_asm.ml：.Lnt1_str（i63 句柄、heap
  界、magic、kind0）；read/peek/write 句柄
  miss2 槽不动、cap/len i63（read cap<=0
  槽0、peek/write neg 与 >1GiB 归6）、null
  buf read/peek mmap 临时丢弃、write null
  buf 归6、null out 成功归6、io 错归6；
  vectored count i63（0 响亮预存 rc1 在句柄
  校验前、neg 槽0 在 miss 后、>64M 归6、
  null iovs 归6）、blen i63（<=0 跳过、
  >1GiB 归6）、read null buf 临时消费后
  归6、write null buf 归6、null out 成功
  归6；local/peer/try_clone/from_raw_fd
  null out 响亮预存、miss2 槽0、错归6、
  raw fd i63 neg miss2；set_nonblocking
  miss2、fcntl 失败归6（plain 臂未动）；
  send_file stream kind0 + 文件编码 fd 活
  校验（i63 fh>=1000003、fd=fh-1000000
  fcntl 活，ff1 形）、miss2 槽0/outo
  offset、offset 负归1、count<=0 sent0、
  错 map fs 码并存 sent/outo。
- lib/emit_c.ml：peer_addr null out 响亮
  预存；stream_read null out 成功归6；
  peek null buf 临时丢弃；std peek/write
  包装（null out miss2/错6/成功6，plain
  负码形不变）；vectored count0 响亮、
  neg 槽0、read iov null buf 消费后归6、
  null out 成功归6；send_file offset 负
  归1（句柄校验后）。
- lib/interp.ml：零改（期望口径以 interp
  为准，emit_c 14 形分叉核正至 interp）。
- test/test_sci.ml：nt1 pin 10 名净增。

## 读数

- probe（149 形×三端同源码，期望 rc+ok/
  bad 或 loud rc1+stderr，脚本 .tmp/nt1/
  probe.py 不入仓，静默=同 rc 异 stdout）：
  before match60/fork89/静默53，after
  match149/fork0/段内静默0。证据
  known-fork-registry-nt1-evidence-
  20261225.jsonl 298 行（before149+
  after149）md5
  1625fd8adbc87c46ead71f491392bc97。
  fork89 构成：ASM 偏离 86 形（SIGSEGV22：
  null out 解引用、clone 伪造句柄等；
  SIGPIPE3：listener write/vectored/
  send_file；timeout11：cap/len/count/blen
  无符号大值 recv/send 阻塞；bad50 静默
  为主：raw-fd 启发式误收、cross listener/
  file、cap/len 截断形），emit_c 分叉
  14 形（count0/peer null out 静默跳过、
  std peek/write null out 负码、read/
  vectored null out 成功 rc0、peek/vectored
  null buf、send_file offset 负），interp
  期望全 ok/loud。期望口径核正（i63 截断
  形全三端一致或 interp 定版）：cap/len/
  count/blen huge62 i63 负形、rawfd huge62
  i63 负 miss2、null out 成功归6（mem_store
   raise 被臂捕获）对 count0/local/peer/
  clone/rawfd 响亮预存、vectored read null
  buf 归6、send_file offset 负归1。
- pin：nt1 10 名（unk_write_fdalias、
  cross_listener_local_addr、
  live_read_caphuge、live_peek_nullbuf、
  live_write_lenneg、
  live_read_vectored_nullbuf、
  live_try_clone_write、
  live_alias_bit63_write、
  live_send_file_offneg、asm guard text），
  suite A 段日志内 10 名全 ok。净增 10 名。
- suite：**分段定版** 2085/0/0，非 full
  一次定版，如实披露。分段口径同第55段
  （A=main 首段 emit_c 至 dtls sigalg512
  33 个调用、B=types 至 mtls 31 个、尾=
  tls01_pins+mlkem+tls_shaped 3 个，67 个
  main 调用恰覆盖一次）：A 1646/0/0
  （.tmp/nt1/suite-a.log 1827 行 md5
  294f874d974940aaf44f2f055a84da51，
  492s）；B 426/0/0（suite-b.log 428 行
  md5 c6cf2b7d02eca91bd683cda623a3e3d2，
  与 ns1 逐字节同，184s）；尾段 13/0/0
  （suite-tail.log 15 行 md5
  e8e342306cadafd7dacf95317498c98f，
  与 ns1 同，5s）。合计 2085/0/0，三段
  FAIL 行 0。基线 2075+净增 10=2085 逐名
  合。TMPDIR 落 .tmp/nt1/tmp、stdin
  /dev/null。full 未跑（10 分钟单次上限
  内分段定版，不冒充 full）。
- 登记表：KF-NBR-01 gaps[2] 核正+
  last_seen 更新，entries/candidates/
  tombstones 23/0/18 不变（不退役：
  null-OOB/累积帽仍在），change_log
  95→96（末条 nt1-std-net-tcp-stream-
  handle-guard，93437，type 改），layers
  A24/B12/C5 不变，registry_sha256
  710e1889118ea8aba111428e4316d5f4ff48d
  851f8024f92f3f4d9094052f53c。validate
  （--probes known-fork-registry-negative-
  probes.json）violations []、check-view
  diffs []、gate --expect 23,0,18
  --untested 0 ok；harness S6/T6/U6 全
  PASS（证据行 73/96/138；锚同步
  change_log96/末条 93437；segment1/2/3
  证据文件已还原未入仓）。
- 478 全扫**已跑**：同 ns1 口径
  corpus.json 475（md5 41a2200a…）+
  examples 3，interp run 对 build-c+cc，
  单例 5s、4 并发。首跑 match327/
  timeout11（29755ec96b interp 时序
  timeout，判定未解释1），二跑定版
  91.3s match328/mismatch0/
  emit_reject115/match_stub18/
  stub_surface7/timeout10，静默0；
  consumer 判定 mismatch 面全 0、timeout
  面登记等价10/未解释0。counts 与 ns1
  定版逐项同、timeout10 hash 序同。证据
  known-fork-registry-corpus478-nt1-
  evidence-20261225.jsonl.gz 入仓（11 行，
  gz 828,695 字节 md5
  636ac25c7f37982fee773d01646d1a8d，解压
  213,158,414 字节 md5
  e21c126a326805dd9a4e3edb7c82ef0b）；原始
  sweep.jsonl 在 .tmp/nt1/corpus478/
  （scratch 保留未清）。
- 性能：句柄校验常数次比较+heap 界，无
  新锁/表；null buf 临时 mmap 按 cap
  分配后即释放，正常路径零额外分配。

## 未验/残差/待裁明列

- tcp connect/connect_timeout/
  connect_timeout_addr/connect_timeout_all
  四名未动（host/port/timeout/null out 形
  仍在，待后续段）；udp/unix 句柄面未动；
  abort 面未动。wild 非 null out/buf/iovs
  指针属一般 null-OOB 登记类，未动。
- kind0 blk 跨类残差：udp/unix sock blk
  同 kind0，作 tcp_stream 句柄仍被 ASM
  接受（interp/emit_c kind 表 miss2）；
  plain sa_net_ 旧名臂（read/peek/write/
  nonblocking 等 raw-fd 启发式）未动，
  登记残差。
- cap/len/blen 1GiB..2^62 区间：interp
  分配成功时可读/写、emit_c/ASM DATA_MAX
  守卫归6，维持 DATA_MAX 登记类（probe
  只取 capmax63 分配失败形）；vectored
  count>64M interp 逐 iov 遍历垃圾形与
  emit_c/ASM 守卫归6 维持登记类。
- send_file 文件编码 fd 伪造活 fd
  （fh=1000000+活 foreign fd>=3）ASM 接受、
  interp/emit_c 表 miss2，ff1 同形残差；
  句柄值形维持残差（ASM 堆指针，interp/
  emit_c fs_next 计数，1000000 段小整数
  句柄跨端碰撞）；stream 经 fd_close 关闭
  后 blk 仍可用（三端同形未验）；clone
  blk 偏移拷贝残差同 ns1 明列。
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
