# RESULT ruili-c KF-NBR-01 sa_fs_file 句柄守卫（2026-12-25）

依据 muse relay 92248「第47段入账，第48段
自选最弱面开工。」，基线
24441ee546058a66a4f071fccf590409ec5a11b4
（第四十七段头，suite1995/0/0 分段定版，登记
23/0/18 change_log87，478 match328/
mismatch0/timeout10 静默0），分支
ruili-c-panic-residual-design，工作区
~/workspace/ocaml-sci-panic-residual-design。
开工现读 HEAD/分支与基线一致、tracked 干净
（既有 untracked scratch 不入仓不删）。
不推送、不发 relay、不改水位/memory（完工后
watch 核推回读汇报 muse）；不碰 held 项
（residual11/21/24/25、inventory166/169、
resweep99、ococ hello、27、SAB）；残差挂账
不动，不扩大到 sa_fs_file 全 12 名以外新面
（emit_c 共享 read_into/read_exact_fd 的 null
buf 镜像为同守卫连带，明列于下）。

**结论：自选最弱面第四十八段实施闭合，段内
静默错值 0，闸过。** 选 KF-NBR-01 gaps[2]
null-OOB 邻簇 sa_fs_file 全 12 名（open、
create、close、read、read_exact、write、
write_all、flush、sync、sync_data、truncate、
seek）。方向以 interp 为准：ASM open/create
经 .Lsa_meta_path_guard（plen i63 归一、
plen<=0 空路径返 3、null plen>0 返 6、内嵌
NUL 返 3、plen>4095 返 6），1024 条句柄表
键 fd+1000000 编码存路径（truncate 按存路径
镜像 interp Unix.truncate：只读句柄可截、
已删路径返 3、目录返 6；close 失效），句柄
i63 归一（bit63+live 命中），表 miss 回退
编码 fd（>=3 且 fcntl 存活，std_fs_open_*
句柄连带可用），unknown/小/未分配句柄返 2
（flush 恒 0），cap/len/size/whence/offset
i63 归一，超 1GiB cap/len 返 6 不消费，
read_exact scratch 短读 buf 不动，null buf
读消费返 0，write/sync 错误归 6，seek 判定
序句柄 miss 2 先于 whence 1；emit_c null
buf read/read_exact 改消费返 0 镜像 interp
mem_copy_in null no-op。旧分叉：ASM plen
无符号 >4095 返 6（bit63+len 拒、neg/
huge62 返 6 对空路径 3），null path
SIGSEGV，内嵌 NUL 截断前缀静默成功，句柄
裸 fd+1000000（close/sync 0 与 1000000 命中
stdio、bit63+live 拒、truncate ftruncate 对
只读句柄返 1/已删返 0/目录返 1），cap/len
raw（neg/huge62/bit63 读写消费或 fault、
huge40 读消费对哨兵 6、read_exact 短读部分
写 buf、只读句柄 write 返 2、sync /dev/null
返 1、seek whence esi 截 i32 且 offset
huge62 接受）；emit_c null buf 返 6 对
interp 消费返 0。probe 124 形 before
match76/fork48/静默46 → after match124/
fork0/段内静默0；pin 10 名；suite 2005/0/0
分段定版；登记 23/0/18 不变、change_log88；
478 全扫 match328/mismatch0/timeout10
静默0，mismatch 未解释0、timeout 未解释0。

选型：登记表 gaps[2] 已闭合面为 task/
thread/thr/pty/term/tui/time/net 纯助手/
ws/url_parse/compress/multipart/cookie
值层/json/yaml/toml/regex/deno/io/buffer/
modstate/sync/chan/growvec/idmap/env/
bytes_buffer/global/fmt/net-addr/DER/
crypto/string/str/mem/fs_metadata/fs_dir/
fs 整文件/fs 路径变更等簇；任务明列残差
子簇（cookie jar、bcrypt/rsa/ed25519/
ecdsa sign-verify 规格面等）均不碰。
sa_fs_file 为 fs 簇剩余未覆盖的句柄邻簇
（变更只落 probe fixture），且 ASM 裸编码
句柄、plen 无符号、NUL 截断、cap/len raw
多处静默，probe 实测 fork48/静默46，故取
整簇收口。sa_fs_watch 为 stub 面（恒返 8）、
sa_fs_chroot/fchown 为真 fd/进程副作用面、
sa_math 为 f64 末位面、keyring 依赖
libsecret 环境、sa_std_fd/pidfd 为真 fd
副作用面、sa_ts/sa_mysql/sa_pg emit_c 为
ruled weak stub 面，均避开。

## 提交链

| 序 | 提交 | 内容 |
|---|---|---|
| 基线 | 24441ee | 第四十七段头 |
| probe | 37e9526 | 证据 before 124 形 match76/fork48/静默46 |
| 实施 | bf8a9a6 | ASM 全 12 名守卫/句柄表，emit_c null buf read 镜像（checkpoint 未证） |
| 实施2 | ed13b49 | emit_c read_exact null buf 消费返 0（checkpoint 未证） |
| 证据 after | 2c86ce4 | after 124 形 match124/段内静默0 |
| pin | de4a13c | ff1 pin 10 名（抽块单跑 10/10） |
| 登记+语料 | 029308a | gaps 核正、change_log88、harness 锚、478 证据 gz |
| 收尾 | 本 RESULT 提交 | 只加本文件 |

## 实施面

- lib/emit_asm.ml：.Lsa_file_slot/lookup/
  register 三 helper + sa_file_tab BSS
  1024×4128（key/fd/state/path[4096]）；
  open/create 路径守卫后 pathz，open 成功
  注册表返 fd+1000000；close/read/read_exact/
  write/write_all/sync/sync_data/truncate/
  seek 经 lookup（表命中取 fd/路径，miss
  回退编码 fd>=3 fcntl 存活检，否则返 2）；
  cap/len/size/whence/offset i63，超 1GiB
  cap/len 返 6，read null buf mmap scratch
  单读消费，read_exact mmap scratch 满读
  才拷（短读 buf 不动、null buf 消费返 0、
  错误归 6），write len<=0 返 0/null data
  与写错误返 6，sync 错误返 6，truncate
  表命中按存路径 syscall 76、回退 ftruncate
  77，seek whence i63 判 {0,1,2}。
- lib/emit_c.ml：sa_cx_fs_read_into 与
  sa_cx_fs_read_exact_fd 的 null buf 改消费
  返 0（interp mem_copy_in null no-op；
  read_exact 短读仍 buf 不动），其余无改
  （方向基准 interp 无改）。

## 读数

- probe（124 形×三端同源码，期望 rc+ok/bad，
  脚本 .tmp/ff1/probe.py 不入仓，静默=同 rc
  异 stdout；每形每端独立 fixture 目录
  f5/out/empty/dir1/emptydir 与 linkfile/
  dangling 预置，变更形同程序以
  read_file_view 读回核内容）：before
  match76/fork48/静默46，after match124/
  fork0/段内静默0。证据
  known-fork-registry-ff1-evidence-
  20261225.jsonl 248 行（before124+
  after124）md5
  e39c42d42e93eedf458cba503a18f9ae。
  fork48 构成：read_exact 7、open 6、read
  6、write 6、create 5、seek 5、truncate
  5、sync 3、close 2、sync_data 2、
  write_all 1（null path 两形 ASM SIGSEGV
  为非静默 fork，其余 46 静默）。期望按
  interp 现读定版（null buf 读消费返 0、
  flush 恒 0、truncate 按路径）后 before
  全量重跑定版。
- pin：ff1 10 名（plen neg miss、plen
  bit63 miss、embedded nul、null path、
  handle miss、dot dir、devnull、len guards
  miss、cap whence guards、asm guard text；
  dot/miss/devnull 形，cwd 无关、不建文件），
  抽块单跑 .tmp/ff1/pin_test 10 passed/0/0
  rc0（stdin /dev/null），suite A 段日志内
  10 名全 ok。净增 10 名。ASM 文本锁
  call .Lsa_file_lookup=9、call
  .Lsa_meta_path_guard=2、call
  .Lsa_file_register=1、sa_file_tab skip
  各 1。
- suite：**分段定版** 2005/0/0，非 full
  一次定版，如实披露。A 段一跑定版
  1566/0/0（.tmp/ff1/suite-a.log 1747 行
  md5 e362ccd07ed8f77506748fb63b529f0c，
  7m30s）、B 段 426/0/0（suite-b.log
  428 行 md5
  c6cf2b7d02eca91bd683cda623a3e3d2，与
  mv1 同，3m04s）、尾段 13/0/0
  （suite-tail.log 15 行 md5
  e8e342306cadafd7dacf95317498c98f，与
  mv1 同），合计 2005/0/0。逐名核：三段
  ok 行 2004、unique 2001，mv1 同口径
  1994/1991，新增恰 ff1 10 名、无消失
  名，基线 1995+净增 10=2005 逐名合。
  TMPDIR 落 .tmp/ff1/tmp、stdin
  /dev/null。full 未跑（10 分钟单次上限
  内分段定版，不冒充 full）。
- 登记表：KF-NBR-01 gaps[2] 核正+
  last_seen 更新，entries/candidates/
  tombstones 23/0/18 不变（不退役：
  null-OOB/累积帽仍在），change_log
  87→88（末条 ff1-fs-file-guard，
  92248，type 改），layers A24/B12/C5
  不变，registry_sha256（视图登记）
  49407f02f39fd1e93f4cbe33107c84835742eda
  6e942cd78c2879a4c3267a19e。validate
  （--probes known-fork-registry-
  negative-probes.json）violations []、
  check-view diffs []、gate --expect
  23,0,18 --untested 0 ok；harness
  S6/T6/U6 全 PASS（证据行 73/96/138；
  锚同步 change_log88/末条 92248；
  segment1/2/3 证据文件已还原未入仓）。
- 478 全扫**已跑**：同 mv1 口径
  corpus.json 475（md5 41a2200a…）+
  examples 3，interp run 对 build-c+cc，
  单例 5s、4 并发。首跑 match327/
  timeout11（29755ec96b interp 超时，
  时序边缘），复跑定版 90.7s match328/
  mismatch0/emit_reject115/match_stub18/
  stub_surface7/timeout10，静默0；
  consumer 判定 mismatch 面全 0、timeout
  面登记等价10/未解释0。与 mv1 全扫 cat/
  interp_rc/interp_out/c_rc/c_out/
  interp_err diff 各 0，c_err diff 3 为
  server_src 弱 stub 文时序形。证据
  known-fork-registry-corpus478-ff1-
  evidence-20261225.jsonl.gz 入仓（11 行，
  gz 828,273 字节 md5
  eed13aa2fc7d8bf493bc62dd8486da86，解压
  md5 cd4a5e51800401c7616f7ac94ab32d88）；
  原始 sweep.jsonl 在 .tmp/ff1/corpus478/
  （scratch 保留未清）。
- 性能：守卫常数次比较+NUL 扫描至多
  plen（<=4095），句柄表 O(1) 槽查、回退
  多一次 fcntl，read_exact/null buf 多
  mmap/munmap 一对（常数），无整串拷贝
  新增、无新锁；BSS 增 4,227,072 字节
  （1024 条×4128，含路径存储）。

## 未验/残差/待裁明列

- ASM 1024 条表帽：fd 差 1024 的两活句柄
  覆槽（先者 truncate 走 ftruncate 回退、
  close 后 fd 复用身份同值命中新句柄）；
  伪造编码活 fd（非本族分配的 fd+1000000）
  经回退命中，interp/emit_c miss，维持
  残差。std_fs_open_* 句柄 truncate 走
  ftruncate 回退（只读/已删形与 interp
  路径语义差），std 族守卫未在本段。
- 句柄值形：ASM fd+1000000，interp/emit_c
  fs_next 计数（首句柄 1000000），跨
  producer 句柄编号交错维持残差；close
  net 句柄（interp net_fd_of_handle 含
  net 表）ASM 回退编码 fd 可关、emit_c
  同表，跨族形未逐形核。cap/len 恰
  1GiB+1..2^40 区间 interp 分配读与
  emit_c/ASM DATA_MAX 哨兵 6 的分界维持
  登记类，probe 只验 huge40。
- plen 4096..1MiB 长路径：三端同返 6
  （ASM 帽/interp ENAMETOOLONG/emit_c
  cap）未入 probe（越界读形风险）；wild
  非 null path/buf/data 指针属一般
  null-OOB 登记类，未动。open flags 高位
  自定义位（custom 面不在本族签名内）
  未验；fifo open 阻塞形未验。
- KF-NBR-01 其余邻面维持：一般
  null/OOB SIGSEGV、bcrypt/rsa
  sign-verify-oaep/ed25519-ecdsa
  sign-verify 规格面、heap 累积超帽
  panic107、unicode 40M arena 残差、
  4096 活表帽（modstate/env/idmap/chan/
  sync/task/metadata/dir）、cookie jar14
  名子簇、RLIMIT_AS 代价，未动。超帽正数
  malloc/realloc fork2 维持登记待裁。
- 待裁维持：40M arena 扩容、calloc
  ASM 面、RSA>2048 客户端
  CertificateVerify ASM 响亮拒、
  KF-TLS-01 连绿销登记阈值 N，未动。
- KF-NBR-04/05 shapes 陈旧、KF-SIG-01
  SIGPIPE 继承分叉维持登记未动。
