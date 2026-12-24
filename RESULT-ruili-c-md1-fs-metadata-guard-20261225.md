# RESULT ruili-c KF-NBR-01 sa_fs_metadata 守卫（2026-12-25）

依据 muse relay 91936「43段入账，第44段自选
最弱面续。」，基线
9ed90bc47f386ed17b03127b985c1476f156472d
（第四十三段头，suite1955/0/0 分段定版，登记
23/0/18 change_log83，478 match328/
mismatch0/timeout10 静默0），分支
ruili-c-panic-residual-design，工作区
~/workspace/ocaml-sci-panic-residual-design。
开工现读 HEAD/分支与基线一致、tracked 干净
（既有 untracked scratch 不入仓不删）。
不推送、不发 relay、不改水位/memory（完工后
watch 核推回读汇报 muse）；不碰 held 项
（residual11/21/24/25、inventory166/169、
resweep99、ococ hello、27、SAB）；残差挂账
不动，不扩大到 sa_fs_metadata 全 40 名以外
新面（sa_std_fs_metadata/_json/_free 仅作同表
观测连带）。

**结论：自选最弱面第四十四段实施闭合，段内
静默错值 0，闸过。** 选 KF-NBR-01 gaps[2]
null-OOB 邻簇 sa_fs_metadata 全 40 名
（metadata、metadata_json、37 字段 getter
含 st_ 别名、free）。方向以 interp 为准
（emit_c 原已对齐）：ASM 改 4096 条句柄表
（1000000 基 id、键全句柄+state，槽
(h-1000000)&4095），句柄/plen i63 归一
（bit63+live 命中、bit63+1 plen 真解析，
huge62+live 归负 miss），free 失效后字段
返 0，plen<=0 空路径返 3、null path
plen>0 返 6、内嵌 NUL 返 3、plen>4095
返 6；std metadata/json 同表同守卫。旧
分叉全在 ASM：句柄为 stat 裸指针
（unknown/neg/huge62/bit63/big32 字段
解引用 SIGSEGV，live+1/-1 移位读 stat
静默，free no-op 死后仍活静默），plen
无符号 >4095 返 6（bit63+1 拒、neg/
huge62 返 6 对空路径 3），null path
SIGSEGV，内嵌 NUL 截断前缀路径静默成功。
probe 61 形 before match25/fork36/静默12
→ after match61/fork0/段内静默0；pin
10 名；suite 1965/0/0 分段定版；登记
23/0/18 不变、change_log84；478 全扫
match328/mismatch0/timeout10 静默0，
mismatch 未解释0、timeout 未解释0。

选型：登记表 gaps[2] 已闭合面为 task/
thread/thr/pty/term/tui/time/net 纯助手/
ws/url_parse/compress/multipart/cookie
值层/json/yaml/toml/regex/deno/io/buffer/
modstate/sync/chan/growvec/idmap/env/
bytes_buffer/global/fmt/net-addr/DER/
crypto/string/str/mem 等簇；任务明列残差
子簇（cookie jar、bcrypt/rsa/ed25519/
ecdsa sign-verify 规格面等）均不碰。
sa_fs_metadata 为尚未覆盖的句柄/plen
同构邻簇（lstat 只读、无写副作用，字段
getter 纯表查），且 ASM 裸指针句柄、
free 不失效、plen 无符号、NUL 截断多处
静默，probe 实测 fork36/静默12，故取整簇
收口。sa_math 为 f64 末位面、keyring 依赖
libsecret 环境、sa_std_fd/pidfd 为真 fd
副作用面、sa_ts/sa_mysql/sa_pg emit_c 为
ruled weak stub 面，均避开。

## 提交链

| 序 | 提交 | 内容 |
|---|---|---|
| 基线 | 9ed90bc | 第四十三段头 |
| probe | 47f85e5 | 证据 before 61 形 match25/fork36/静默12 |
| 实施 | d1ca06b | ASM 句柄表+守卫修复 |
| 证据 after | e09a1d0 | after 61 形 match61/段内静默0 |
| pin | 507c18f | md1 pin 10 名（抽块单跑 10/10） |
| 登记+语料 | c7b9ddd | gaps 核正、change_log84、harness 锚、478 证据 gz |
| 名数核正 | bec1160 | 全40名口径（登记/pin 注释） |
| 收尾 | 本 RESULT 提交 | 只加本文件 |

## 实施面

- lib/emit_asm.ml：fs 族块首加
  .Lsa_meta_slot/.Lsa_meta_lookup/
  .Lsa_meta_register/.Lsa_meta_path_guard；
  metadata/std_metadata 成功后 register
  返回 1000000 基 id（原 stat 指针）；
  35 个非 rdev 字段 getter 改表查
  （rdev/st_rdev 恒 0 不变）；free/
  std_free 清 state；metadata/json/
  std 两名 plen 经 path_guard（i63、
  空路径、null 6、NUL 3、>4095 6）；
  BSS sa_meta_tab 98304 字节
  （4096×24）+sa_meta_next。
- interp/emit_c 未改，方向真值全在
  interp（emit_c sa_cx_fs_i63/meta 表
  原已对齐）。

## 读数

- probe（61 形×三端同源码，期望 rc+ok/bad
  或 fallible status rc，脚本
  .tmp/md1/probe.py 不入仓，静默=同 rc
  异 stdout）：before match25/fork36/
  静默12，after match61/fork0/段内静默0。
  证据 known-fork-registry-md1-evidence-
  20261225.jsonl 122 行（before61+after61）
  md5 7ec933584ad8fd3478606e08a220556c。
  fork36 构成：unknown 类字段 6、live
  句柄变换 6（bit63/huge62/big32/+1/-1/
  neg）、free 失效类 6、plen bit63 3、
  std 观测 5、path 错误类 10（plen
  neg/huge62/bit63、null、NUL 等）。
- pin：md1 10 名（fields unknown、live
  bit63、live plus1 miss、free then
  fields、free bit63、plen bit63+1、
  embedded nul、null path plen1、std
  metadata dot、asm guard text），抽块
  单跑 .tmp/md1/pin_test 10 passed/0/0
  rc0（stdin /dev/null），suite A 段日志
  内 10 名全 ok。净增 10 名。
- suite：**分段定版** 1965/0/0，非 full
  一次定版，如实披露。A 段一跑定版
  1526/0/0（.tmp/md1/suite-a.log 1707 行
  md5 f6cfdbf320ac272d13a9209ad7e79690，
  7m17s）、B 段 426/0/0（suite-b.log
  428 行 md5
  c6cf2b7d02eca91bd683cda623a3e3d2，与
  ta1 同）、尾段 13/0/0（suite-tail.log
  15 行 md5
  e8e342306cadafd7dacf95317498c98f，与
  ta1 同），合计 1965/0/0。逐名核：三段
  ok 行 1968、unique 1962，ta1 同口径
  1958/1952，新增恰 md1 10 名、无消失
  名，基线 1955+净增 10=1965 逐名合。
  TMPDIR 落 .tmp/md1/tmp、stdin
  /dev/null。full 未跑（10 分钟单次上限
  内分段定版，不冒充 full）。
- 登记表：KF-NBR-01 gaps[2] 核正+
  last_seen 更新，entries/candidates/
  tombstones 23/0/18 不变（不退役：
  null-OOB/累积帽仍在），change_log
  83→84（末条 md1-fs-metadata-guard，
  91936，type 改），layers A24/B12/C5
  不变，registry_sha256（视图登记）
  fdf37b98af04c826fc7a0b2c2c2a5147877928
  e56df9185dfaaa767cc4d80c9d。validate
  （--probes known-fork-registry-
  negative-probes.json）violations []、
  check-view diffs []、gate --expect
  23,0,18 --untested 0 ok；harness
  S6/T6/U6 全 PASS（证据行 73/104/138；
  锚同步 change_log84/末条 91936；
  segment1/2/3 证据文件已还原未入仓）。
- 478 全扫**已跑**：同 ta1 口径
  corpus.json 475（md5 41a2200a…）+
  examples 3，interp run 对 build-c+cc，
  单例 5s、4 并发。首跑 match327/
  timeout11（29755ec96b interp 时序超时），
  复跑定版 91.8s match328/mismatch0/
  emit_reject115/match_stub18/
  stub_surface7/timeout10，静默0；consumer
  判定 mismatch 面全 0、timeout 面登记
  等价10/未解释0。与 ta1 全扫 cat/
  interp_rc/interp_out/c_rc/c_out/
  interp_err diff 各 0，c_err diff 3 为
  server_src 弱 stub 文时序形。证据
  known-fork-registry-corpus478-md1-
  evidence-20261225.jsonl.gz 入仓（11 行，
  gz 754,606 字节 md5
  569c50c6deab4b31486a3182aadb26bc，解压
  md5 7842f351c700953076660ecb6ff4cbe1）；
  原始 sweep.jsonl 在 .tmp/md1/corpus478/
  （scratch 保留未清）。
- 性能：守卫常数次比较+NUL 扫描至多
  plen（<=4095），句柄表单槽校验与
  chan/sync/task 4096 活表帽同形，无整串
  拷贝新增、无新锁。

## 未验/残差/待裁明列

- ASM 4096 条帽：超 4096 metadata 后新
  句柄覆最旧槽，旧句柄字段 miss 返 0
  （与 modstate/env/idmap/chan/sync/task
  4096 活表帽同类），interp/emit_c 无帽；
  probe 只验 65/200 个。
- 句柄编号跨 fs 族交错：ASM 仅 metadata
  计数（1000000 起），interp/emit_c
  fs_next 与文件/dir/process 句柄共享
  计数，交错创建时编号值分叉（字段语义
  不分叉）；probe 只验 nz/相异。
- metadata_json 句柄值形：interp/emit_c
  fmt 小句柄、ASM alloc 指针，probe 只验
  nz/status，未验 dir_buffer 观测面。
- plen 4096..1MiB 长路径：三端同返 6
  （ASM 帽/interp ENAMETOOLONG/emit_c
  cap）未入 probe（越界读形风险）；
  wild 非 null path 指针属一般 null-OOB
  登记类，未动。
- 时间字段精确 ms：probe 只验 nz/别名
  相等/nsec 区间，float 截断与 timespec
  换算的 1ms 级差异未逐值核。
- KF-NBR-01 其余邻面维持：一般
  null/OOB SIGSEGV、bcrypt/rsa
  sign-verify-oaep/ed25519-ecdsa
  sign-verify 规格面、heap 累积超帽
  panic107、unicode 40M arena 残差、
  4096 活表帽（modstate/env/idmap/
  chan/sync/task/metadata）、cookie
  jar14 名子簇、RLIMIT_AS 代价，未动。
  超帽正数 malloc/realloc fork2 维持
  登记待裁。
- 待裁维持：40M arena 扩容、calloc
  ASM 面、RSA>2048 客户端
  CertificateVerify ASM 响亮拒、
  KF-TLS-01 连绿销登记阈值 N，未动。
- KF-NBR-04/05 shapes 陈旧、KF-SIG-01
  SIGPIPE 继承分叉维持登记未动。
