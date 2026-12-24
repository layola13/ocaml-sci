# RESULT ruili-c KF-NBR-01 sa_fs 路径变更守卫（2026-12-25）

依据 muse relay 92142「第46段入账，第47段
自选最弱面开工。」，基线
fc872c70c538a69a83f702bedc802d95b2b5acfa
（第四十六段头，suite1985/0/0 分段定版，登记
23/0/18 change_log86，478 match328/
mismatch0/timeout10 静默0），分支
ruili-c-panic-residual-design，工作区
~/workspace/ocaml-sci-panic-residual-design。
开工现读 HEAD/分支与基线一致、tracked 干净
（既有 untracked scratch 不入仓不删）。
不推送、不发 relay、不改水位/memory（完工后
watch 核推回读汇报 muse）；不碰 held 项
（residual11/21/24/25、inventory166/169、
resweep99、ococ hello、27、SAB）；残差挂账
不动，不扩大到 sa_fs 路径变更全 18 名以外
新面（sa_std_fs_remove 与 ASM metadata *_ms
仅作同守卫/观测连带，明列于下）。

**结论：自选最弱面第四十七段实施闭合，段内
静默错值 0，闸过。** 选 KF-NBR-01 gaps[2]
null-OOB 邻簇 sa_fs 路径变更全 18 名
（remove_file、remove_path、rename、
make_dir、create_dir、make_dir_mode、
create_dir_mode、mkdir_p、remove_dir、
remove_dir_all、copy_file、set_permissions、
set_times_ms、hard_link、symlink、chown、
lchown、mkfifo）。方向以 interp 为准：
ASM 全名经 .Lsa_meta_path_guard（plen i63
归一、plen<=0 空路径返 3/mkdir_p 返 0、
null plen>0 返 6、内嵌 NUL 返 3、plen>4095
返 6），双路径硬 6（null/huge）先于 NUL 3，
copy 源先打开判目录返 6、同文件（dev+ino）
返 0 不截断、目的 NUL 后判，lchown 改
chown 跟随 interp Unix.chown，mkfifo 改
mknod(133)+S_IFIFO，set_times 全宽 i64 ms
float 秒转换（负分数 EINVAL 返 1、bit63/
huge62 远时 float 舍入、零零 now）；std
remove 同守卫，ASM metadata *_ms 改 float
镜像 interp 作 set_times 观测连带。旧分叉：
ASM plen 无符号 >4095 返 6（bit63+len 拒、
neg/huge62 返 6 对空路径 3/mkdir_p 0），
null path SIGSEGV，内嵌 NUL 截断前缀静默
成功（remove/rename/copy 命中前缀文件），
lchown 用 lchown(94) 不跟随（悬空链返 0 对
interp 3），mkfifo 误调 chdir(80)（不存在
返 3、存在目录改 cwd），copy 先截断目的
再读（自拷贝清空静默、目录源建/截断目的），
set_times exact idiv（远 ms 差 float 舍入、
零零设 epoch 对 interp now）；emit_c 双路径
NUL 3 胜 null 第二路径 6 与目录 copy 源 6，
set_times i63 截 ms（bit63 设 epoch）；
interp fs_mkdir_p 原 NUL 部分创建先行组件
后失败，改预检 NUL 返 3 无副作用（改
interp 一处，依据：单路径 Unix stub 与
emit_c/ASM 守卫均为整路径预检，无效路径
不应产生部分变更）。三端同修。probe 165 形
before match84/fork81/静默61 → after
match165/fork0/段内静默0；pin 10 名；suite
1995/0/0 分段定版；登记 23/0/18 不变、
change_log87；478 全扫 match328/
mismatch0/timeout10 静默0，mismatch
未解释0、timeout 未解释0。

选型：登记表 gaps[2] 已闭合面为 task/
thread/thr/pty/term/tui/time/net 纯助手/
ws/url_parse/compress/multipart/cookie
值层/json/yaml/toml/regex/deno/io/buffer/
modstate/sync/chan/growvec/idmap/env/
bytes_buffer/global/fmt/net-addr/DER/
crypto/string/str/mem/fs_metadata/fs_dir/
fs 整文件等簇；任务明列残差子簇（cookie
jar、bcrypt/rsa/ed25519/ecdsa sign-verify
规格面等）均不碰。sa_fs 路径变更为尚未
覆盖的 plen 同构邻簇（变更只落 probe
fixture），且 ASM plen 无符号、NUL 截断
变更、mkfifo 误调 chdir、copy 先截断、
lchown 不跟随、set_times 判定序多处静默，
probe 实测 fork81/静默61，故取整簇收口。
sa_fs_file 句柄为 fd+1000000 编码且与
std/fd 族共享句柄空间、sa_fs_watch 为
stub 面（恒返 8）、sa_fs_chroot/fchown 为
真 fd/进程副作用面、sa_math 为 f64 末位面、
keyring 依赖 libsecret 环境、sa_std_fd/
pidfd 为真 fd 副作用面、sa_ts/sa_mysql/
sa_pg emit_c 为 ruled weak stub 面，均避开。

## 提交链

| 序 | 提交 | 内容 |
|---|---|---|
| 基线 | fc872c7 | 第四十六段头 |
| probe | 6504012 | 证据 before 160 形 match84/fork76/静默59 |
| probe 补形 | 9a84457 | 双路径判定序等 5 形，before 165 形 match84/fork81/静默61 |
| 实施 | f2ef58c | ASM 全名守卫/lchown/mkfifo/copy/set_times，emit_c 判定序/全宽，interp mkdir_p NUL 预检（checkpoint 未证） |
| 实施2 | 89d3c3d | ASM metadata *_ms float 镜像（checkpoint 未证） |
| 证据 after | 39cbff0 | after 165 形 match165/段内静默0 |
| pin | 47b6535 | mv1 pin 10 名（抽块单跑 10/10） |
| 登记+语料 | 852106f | gaps 核正、change_log87、harness 锚、478 证据 gz |
| 收尾 | 本 RESULT 提交 | 只加本文件 |

## 实施面

- lib/emit_asm.ml：单路径 14 wrapper
  （std_remove/remove_dir/create_dir/
  make_dir/make_dir_mode/mkdir_p/remove_path/
  remove_dir_all/create_dir_mode/
  set_permissions/set_times_ms/chown/lchown/
  mkfifo）plen 改经 .Lsa_meta_path_guard，
  err 原样返；双路径 rename/hard_link/
  symlink 双守卫硬 6 先于 NUL 3；copy 双
  守卫同判定序、源 fstat 目录返 6、目的
  NUL 后判、目的 stat 同 dev+ino 返 0；
  lchown syscall 94→92；mkfifo syscall
  80（chdir）→133 mknod 且 mode|S_IFIFO；
  set_times 零零 utimensat NULL、其余
  cvtsi2sd/divsd 1000/cvttsd2si float 转换
  （负分数 nsec 负 EINVAL）；metadata
  kind5 *_ms 改 float（sec+nsec/1e9)*1000
  trunc，观测连带。
- lib/emit_c.ml：sa_cx_fs_two_path 双路径
  先 materialize，硬 6 任一侧先于 NUL 3，
  copy 源读毕才判目的 NUL；set_times 去
  i63 截断（全宽 i64 ms float 秒），零零
  utimes(path,NULL) now。
- lib/interp.ml：fs_mkdir_p 预检内嵌 NUL
  raise ENOENT（返 3），不再部分创建先行
  组件；其余无改（方向基准）。

## 读数

- probe（165 形×三端同源码，期望 rc+ok/bad，
  脚本 .tmp/mv1/probe.py 不入仓，静默=同 rc
  异 stdout；每形每端独立 fixture 目录
  f5/out/empty/dir1/emptydir/tree 与
  linkfile/linkdir/dangling 预置，变更形
  同程序以 view/metadata 读回核内容/mode/
  uid/mtime）：before match84/fork81/
  静默61，after match165/fork0/段内静默0。
  证据 known-fork-registry-mv1-evidence-
  20261225.jsonl 330 行（before165+
  after165）md5
  c26656204a09c1b128b3f5fb0e0d800f。
  fork81 构成：copy 12、rename 9、fifo 8、
  sym 7、times 6、rmfile 5、mkdir 5、
  mkdirp 5、rmdir 4、rmpath 4、link 4、
  chmod 3、chown 3、std_rm 2、lchown 2、
  makedir 1、rmall 1。期望按 interp 现读
  定版（mkdir mode neg 1016、fifo mode
  neg/type EINVAL 1、times 零零 now/负分数
  1/远时 float 舍入）后 before 全量重跑，
  再补双路径判定序 5 形重跑定版。
- pin：mv1 10 名（plen neg miss、plen
  bit63 miss、embedded nul、null path、
  two path precedence、dot forms、mode
  miss、times miss、chown miss、asm guard
  text；dot/miss 形，cwd 无关、不建文件），
  抽块单跑 .tmp/mv1/pin_test 10 passed/0/0
  rc0（stdin /dev/null），suite A 段日志内
  10 名全 ok。净增 10 名。ASM 文本锁
  call .Lsa_meta_path_guard=22、mknod
  133/or S_IFIFO/set_times conv 各 1。
- suite：**分段定版** 1995/0/0，非 full
  一次定版，如实披露。A 段一跑定版
  1556/0/0（.tmp/mv1/suite-a.log 1737 行
  md5 1ac5e17945edbce098937feab10b6962，
  7m31s）、B 段 426/0/0（suite-b.log
  428 行 md5
  c6cf2b7d02eca91bd683cda623a3e3d2，与
  rf1 同，3m05s）、尾段 13/0/0
  （suite-tail.log 15 行 md5
  e8e342306cadafd7dacf95317498c98f，与
  rf1 同），合计 1995/0/0。逐名核：三段
  ok 行 1994、unique 1991，rf1 同口径
  1984/1981，新增恰 mv1 10 名、无消失
  名，基线 1985+净增 10=1995 逐名合。
  TMPDIR 落 .tmp/mv1/tmp、stdin
  /dev/null。full 未跑（10 分钟单次上限
  内分段定版，不冒充 full）。
- 登记表：KF-NBR-01 gaps[2] 核正+
  last_seen 更新，entries/candidates/
  tombstones 23/0/18 不变（不退役：
  null-OOB/累积帽仍在），change_log
  86→87（末条 mv1-fs-mutate-guard，
  92142，type 改），layers A24/B12/C5
  不变，registry_sha256（视图登记）
  b69ca59876ba3afedfe6a839191dbf7791be37
  074fdf2863f46bcf4733bbb7e6。validate
  （--probes known-fork-registry-
  negative-probes.json）violations []、
  check-view diffs []、gate --expect
  23,0,18 --untested 0 ok；harness
  S6/T6/U6 全 PASS（证据行 73/96/138；
  锚同步 change_log87/末条 92142；
  segment1/2/3 证据文件已还原未入仓）。
- 478 全扫**已跑**：同 rf1 口径
  corpus.json 475（md5 41a2200a…）+
  examples 3，interp run 对 build-c+cc，
  单例 5s、4 并发。首跑 match327/
  timeout11（29755ec96b interp+c 超时，
  时序边缘），复跑定版 91.7s match328/
  mismatch0/emit_reject115/match_stub18/
  stub_surface7/timeout10，静默0；
  consumer 判定 mismatch 面全 0、timeout
  面登记等价10/未解释0。与 rf1 全扫 cat/
  interp_rc/interp_out/c_rc/c_out/
  interp_err diff 各 0，c_err diff 3 为
  server_src 弱 stub 文时序形。证据
  known-fork-registry-corpus478-mv1-
  evidence-20261225.jsonl.gz 入仓（11 行，
  gz 800,312 字节 md5
  d772956847b7ecb4978e5a9821cfbc49，解压
  md5 e7394a6cf8c7aa3c9c5b1da1951fd55e）；
  原始 sweep.jsonl 在 .tmp/mv1/corpus478/
  （scratch 保留未清）。
- 性能：守卫常数次比较+NUL 扫描至多
  plen（<=4095），copy 增 fstat+stat 两
  syscall（常数），set_times/metadata ms
  常数次 float 运算，无整串拷贝新增、
  无新锁。

## 未验/残差/待裁明列

- copy 源 256MiB 帽：interp/emit_c 静默
  截断（读满帽即写出），ASM 流式无帽全
  拷贝；probe 只验小文件。同文件 mtime：
  interp 截断重写更新 mtime，ASM/emit_c
  （读毕写回/同 inode 短路）mtime 语义
  未逐形核。copy 源 fifo/设备阻塞读未验。
- plen 4096..1MiB 长路径：三端同返 6
  （ASM 帽/interp ENAMETOOLONG/emit_c
  cap）未入 probe（越界读形风险）；
  remove_path/dir_all 子项路径超 4079
  ASM 返 6、interp/emit_c 可删，维持
  残差。wild 非 null path 指针属一般
  null-OOB 登记类，未动。
- metadata json ms 字段（createdAtMs 等）
  ASM 整数形与 interp floor float 形远时
  差未动（本段只改 *_ms getter 观测面）；
  chown 非 root 权限面（本机 root 跑
  probe，uid1000 成功形三端同 root 语义，
  非 root EPERM 4 由同 syscall/Unix 序
  推定未逐形核）；set_times atime 单独
  远时只验 mtime 读回。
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
