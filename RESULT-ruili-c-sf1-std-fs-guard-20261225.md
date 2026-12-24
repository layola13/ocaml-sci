# RESULT ruili-c KF-NBR-01 sa_std_fs 剩余 17 名守卫（2026-12-25）

依据 muse relay 92301「第48段入账，第49段
自选最弱面开工。」，基线
3e118e33f0a17c253d0919c36afb797b8c2ac1ec
（第四十八段头，suite2005/0/0 分段定版，登记
23/0/18 change_log88，478 match328/
mismatch0/timeout10 静默0），分支
ruili-c-panic-residual-design，工作区
~/workspace/ocaml-sci-panic-residual-design。
开工现读 HEAD/分支与基线一致、tracked 干净
（既有 untracked scratch 不入仓不删）。
不推送、不发 relay、不改水位/memory（完工后
watch 核推回读汇报 muse）；不碰 held 项
（residual11/21/24/25、inventory166/169、
resweep99、ococ hello、27、SAB）；残差挂账
不动，不扩大到 sa_std_fs 剩余 17 名以外新面
（sa_std_close 为关闭句柄的观测连带、ff1
句柄表注册连带，明列于下）。

**结论：自选最弱面第四十九段实施闭合，段内
静默错值 0，闸过。** 选 KF-NBR-01 gaps[2]
null-OOB 邻簇 sa_std_fs 剩余 17 名
（open_read、open_write、open_options、
open_create_excl、file_from_raw_fd、
file_read、file_read_at、file_read_exact_at、
file_write、file_write_at、file_write_all_at、
file_seek、exists、try_exists、len、
canonicalize、read_link；remove/read 整个/
metadata/dir 等 std 名已在 mv1/rf1/md1/dr1
观测连带闭合）。方向以 interp 为准：ASM
路径臂经 .Lsa_meta_path_guard（plen i63、
空路径返 3、null plen>0 返 6、内嵌 NUL
返 3、plen>4095 返 6；exists/try 同归
3/0，canonicalize 空/NUL 回显 fmt、
plen 4096..1MiB 回显或 root fallback），
open/from_raw 注册 ff1 1024 条句柄表
（fd+1000000 存路径，sa_fs_file_truncate
对 std 句柄连带按路径镜像 interp，ff1
残差此项消除），句柄 i63 归一（bit63+live
命中），unknown/小/未分配句柄返 2
（std_close 连带 1..3 返 0、表命中失效、
其余 miss 2），cap/len/off/whence i63
归一，超 1GiB cap/len 返 6 不消费，
read/read_at null buf 消费返 n，
read_exact_at scratch 短读 buf 不动且
null buf 消费，write 负 len 返 6、len0
返 0，custom 只留 EXCL/DIRECTORY/
NOFOLLOW 位，read_link 目标帽 512→4096，
null out 判定序（open/from_raw/try/
canonicalize/read_link 响亮 store rc1，
file 臂成功返 6，len 成功返 6，槽在
错误时不动）；emit_c null out 改响亮/
返 6 同判定序（缺参哨兵 (void*)1 区分），
write/write_at/write_all_at 超 DATA_MAX
先行返 6 不落位，read_exact_at null buf
消费返 0，write len0 跳 syscall（只读
句柄返 0），from_raw 超 INT_MAX fd 存 -1
（EBADF 形，不截断到活 fd）。旧分叉：ASM
plen 无符号 >4095 返 6（bit63+len 拒、
neg/huge62 返 6 对空路径 3），null path
SIGSEGV，内嵌 NUL 截断前缀静默成功
（exists/open 命中前缀），句柄裸
fd+1000000（unknown/0/1000000 命中
stdio 或 raw fd、bit63+live 拒、close
小 fd 真关、close 1000000 关 stdin），
cap/len/off raw（neg/huge62/bit63 读写
消费或 fault、huge40 读消费对哨兵 6、
read_exact_at 短读部分写 buf、只读句柄
write 返 2、seek whence esi 截 i32 且
offset huge62 接受），custom 位 or 进
open flags（512 静默截断文件），
read_link 600 字目标截 512，
canonicalize neg/bit63 plen 回显巨大
崩；emit_c null out 静默跳过（open 成功
建文件）、write 超帽 stage 落位、
read_exact_at null buf 返 6、write len0
只读返 6、from_raw 超 INT_MAX 截断。
probe 200 形 before match94/fork106/
静默82 → after match200/fork0/段内
静默0；pin 10 名；suite 2015/0/0 分段
定版；登记 23/0/18 不变、change_log89；
478 全扫 match328/mismatch0/timeout10
静默0，mismatch 未解释0、timeout
未解释0。

选型：登记表 gaps[2] 已闭合面为 task/
thread/thr/pty/term/tui/time/net 纯助手/
ws/url_parse/compress/multipart/cookie
值层/json/yaml/toml/regex/deno/io/buffer/
modstate/sync/chan/growvec/idmap/env/
bytes_buffer/global/fmt/net-addr/DER/
crypto/string/str/mem/fs_metadata/fs_dir/
fs 整文件/fs 路径变更/fs_file 等簇；
任务明列残差子簇（cookie jar、bcrypt/
rsa/ed25519/ecdsa sign-verify 规格面等）
均不碰。sa_std_fs 剩余 17 名为 fs 簇
最后未守卫邻簇（ff1 RESULT 明列 std 族
守卫未在本段、std 句柄 truncate 回退
残差），且 ASM 裸编码句柄、plen 无符号、
NUL 截断、cap/len raw 多处静默，probe
实测 fork106/静默82，故取整簇收口。
sa_fs_watch 为 stub 面（恒返 8）、
sa_fs_chroot/fchown 为真 fd/进程副作用
面、sa_math 为 f64 末位面、keyring
依赖 libsecret 环境、sa_std_fd/pidfd
为真 fd 副作用面、sa_ts/sa_mysql/sa_pg
emit_c 为 ruled weak stub 面，均避开。

## 提交链

| 序 | 提交 | 内容 |
|---|---|---|
| 基线 | 3e118e3 | 第四十八段头 |
| probe | 9bb5c3e | 证据 before 200 形 match94/fork106/静默82 |
| 实施 | 61593d8 | ASM 17 名守卫/句柄表注册/std_close 连带，emit_c loud/超帽/null buf（checkpoint 未证） |
| 实施2 | 152ac11 | canonicalize 标签改名避撞、注释引号修正（checkpoint 未证） |
| 实施3 | e848ab6 | write_at/all_at 负 len 有符号帽比、emit_c write len0 跳 syscall（checkpoint 未证） |
| 证据 after | 273a5f0 | after 200 形 match200/段内静默0 |
| pin | 605f814 | sf1 pin 10 名（抽块单跑 10/10） |
| 登记+语料 | f38e740 | gaps 核正、change_log89、harness 锚、478 证据 gz |
| 收尾 | 本 RESULT 提交 | 只加本文件 |

## 实施面

- lib/emit_asm.ml：.Lsf_loud_store/
  .Lsf_empty 入 fs 前导；.Lsa_fs_open
  custom 掩码 196736（EXCL|DIRECTORY|
  NOFOLLOW）；open 四名+from_raw 路径
  守卫/null out loud 后注册 ff1 句柄表
  返 fd+1000000 入槽；file 七名经
  .Lsa_file_lookup（miss 2、fd>INT_MAX
  按臂 EBADF 形），cap/len/off/whence
  i63，超 1GiB 返 6，null buf mmap
  scratch 消费，read_exact_at scratch
  满读才拷（短读 buf 不动、成功才恢复
  位置），write 负 len 6/len0 槽 0，
  write_at/all_at 数据守卫先于 seek、
  负 len 落位后返 6（interp 位序），
  seek whence i63 判 {0,1,2}、错误
  map、null out 成功返 6；std_close
  i63、1..3 返 0、表命中失效关 fd、
  描述符区间保留、其余返 2；exists/
  try/len/read_link 路径守卫（try/
  read_link null out loud，len 槽错误
  不动、成功 null out 返 6，read_link
  目标缓冲 4096）；canonicalize plen
  i63、null out loud、null path 返 6、
  NUL 回显（root 模式返 3）、plen
  4096..1MiB 回显/root fallback
  ENAMETOOLONG、超 1MiB 返 6。
- lib/emit_c.ml：open 四名/from_raw/
  try/canonicalize/read_link null out
  loud store；file 臂 out 缺参哨兵
  (void*)1、null out 成功返 6；std_len
  成功 null out 返 6；read_exact_at
  null buf 消费返 0；write/write_at/
  write_all_at 超 DATA_MAX 先行返 6；
  write/write_at len0 跳 syscall；
  from_raw fd>INT_MAX 存 -1。方向基准
  interp 无改。

## 读数

- probe（200 形×三端同源码，期望 rc+ok/
  bad，脚本 .tmp/sf1/probe.py 不入仓，
  静默=同 rc 异 stdout；每形每端独立
  fixture 目录 f5/out/empty/dir1/
  emptydir 与 linkfile/dangling/longlink
  预置，变更形同程序以 read_file_view
  读回核内容，SA_FS_ROOT 清除）：before
  match94/fork106/静默82，after
  match200/fork0/段内静默0。证据
  known-fork-registry-sf1-evidence-
  20261225.jsonl 400 行（before200+
  after200）md5
  35cdcf1414faa46fa07276f856a05abc。
  fork106 构成：read7、read_at8、
  exact_at8、write8、opts7、write_at7、
  open_read6、len6、canon6、readlink6、
  open_write5、excl5、rawfd5、miss5、
  write_all_at5、seek5、try4、exists3
  （null path/out 两类 ASM SIGSEGV 24
  形与 loud 8 形为非静默 fork，其余
  82 静默；emit_c bad 11 形、ASM bad
  82 形）。期望按 interp 现读定版
  （std write 负 len 返 6、file 臂 null
  out 返 6、open 臂 null out loud rc1）
  后 before 全量重跑定版；after 首跑
  剩 3 fork（write len0 emit_c、
  write_at/all_at 负 len ASM 无符号
  帽比）修后全量重跑定版。
- pin：sf1 10 名（plen neg miss、plen
  bit63 miss、embedded nul、null path、
  handle miss、dot dir、devnull、len
  guards devnull、cap whence guards、
  asm guard text；dot/miss/devnull 形，
  cwd 无关、不建文件），抽块单跑
  .tmp/sf1/pin_test 10 passed/0/0 rc0
  （stdin /dev/null），suite A 段日志
  内 10 名全 ok。净增 10 名。ASM 文本
  锁 call .Lsa_meta_path_guard=8、call
  .Lsa_file_register=5、call
  .Lsa_file_lookup=8、jz
  .Lsf_loud_store=8 各锁。
- suite：**分段定版** 2015/0/0，非 full
  一次定版，如实披露。A 段一跑定版
  1576/0/0（.tmp/sf1/suite-a.log 1757
  行 md5 ed00c029be2c9582d89e3018efe9e
  842，7m41s）、B 段 426/0/0
  （suite-b.log 428 行 md5
  c6cf2b7d02eca91bd683cda623a3e3d2，
  与 ff1 同，3m04s）、尾段 13/0/0
  （suite-tail.log 15 行 md5
  e8e342306cadafd7dacf95317498c98f，
  与 ff1 同），合计 2015/0/0。逐名核：
  三段 ok 行与 ff1 同口径 diff 恰新增
  sf1 10 名、无消失名，基线 2005+净增
  10=2015 逐名合。TMPDIR 落
  .tmp/sf1/tmp、stdin /dev/null。full
  未跑（10 分钟单次上限内分段定版，
  不冒充 full）。
- 登记表：KF-NBR-01 gaps[2] 核正+
  last_seen 更新，entries/candidates/
  tombstones 23/0/18 不变（不退役：
  null-OOB/累积帽仍在），change_log
  88→89（末条 sf1-std-fs-guard，
  92301，type 改），layers A24/B12/C5
  不变，registry_sha256（视图登记）
  cedc1c6330eb58e3769ddecac0847c5eb67
  35665dddbd09a6d0600f030dd4043。
  validate（--probes known-fork-
  registry-negative-probes.json）
  violations []、check-view diffs []、
  gate --expect 23,0,18 --untested 0
  ok；harness S6/T6/U6 全 PASS（证据
  行 73/96/138；锚同步 change_log89/
  末条 92301；segment1/2/3 证据文件
  已还原未入仓）。
- 478 全扫**已跑**：同 ff1 口径
  corpus.json 475（md5 41a2200a…）+
  examples 3，interp run 对 build-c+cc，
  单例 5s、4 并发。首跑即定版 95.3s
  match328/mismatch0/emit_reject115/
  match_stub18/stub_surface7/timeout10，
  静默0；consumer 判定 mismatch 面
  全 0、timeout 面登记等价10/未解释0。
  与 ff1 全扫 cat/interp_rc/interp_out/
  c_rc/c_out/interp_err diff 各 0，
  c_err diff 3 为 server_src 弱 stub
  文时序形。证据 known-fork-registry-
  corpus478-sf1-evidence-20261225.
  jsonl.gz 入仓（11 行，gz 780,916
  字节 md5 c79bb7e79208eb0c439fa4a34
  5dba8ee，解压 md5
  8ad305dd85856b6c3384f9c7c0f2fffc）；
  原始 sweep.jsonl 在 .tmp/sf1/
  corpus478/（scratch 保留未清）。
- 性能：守卫常数次比较+NUL 扫描至多
  plen（<=4095，canonicalize <=1MiB），
  句柄表 O(1) 槽查、回退多一次 fcntl，
  read_exact_at/null buf 多 mmap/
  munmap 一对（常数），无整串拷贝新增、
  无新锁；BSS 无新增（复用 ff1 句柄表）。

## 未验/残差/待裁明列

- ASM 1024 条表帽：fd 差 1024 的两活
  句柄覆槽（先者 truncate 走 ftruncate
  回退、close 后 fd 复用身份同值命中
  新句柄）；伪造编码活 fd（非本族分配
  的 fd+1000000）经回退命中，interp/
  emit_c miss，维持残差。句柄值形：
  ASM fd+1000000，interp/emit_c fs_next
  计数（首句柄 1000000），跨 producer
  句柄编号交错维持残差；close net 句柄
  （interp net 表）ASM 回退编码 fd 可关、
  emit_c 同表，跨族形未逐形核。
- canonicalize plen>1MiB：interp 合法
  长输入回显、emit_c/ASM 帽返 6，维持
  登记类；read_link 目标恰 4096 截断
  残差。cap/len 恰 1GiB+1..2^40 区间
  interp 分配读与 emit_c/ASM DATA_MAX
  哨兵 6 的分界维持登记类，probe 只验
  huge40。plen 4096..1MiB 长路径其余
  臂三端同返 6（ASM 帽/interp
  ENAMETOOLONG/emit_c cap）未入 probe
  （越界读形风险）；wild 非 null path/
  buf/data/out 指针属一般 null-OOB
  登记类，未动。open_options cmode
  高位、fifo open 阻塞形未验；SA_FS_ROOT
  root 模式 canonicalize 只守判定序
  未入 probe（env 形）。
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
