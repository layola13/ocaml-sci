# RESULT ruili-c KF-NBR-01 sa_term 守卫（2026-12-24）

依据 muse relay 91544「第40段自选最弱面续。」，基线
ea536cb6c576698c7c05c24aa01b10bfbba4dca8
（第三十九段头，suite1915/0/0 分段定版，登记
23/0/18 change_log79，478 match328/
mismatch0/timeout10 静默0），分支
ruili-c-panic-residual-design，工作区
~/workspace/ocaml-sci-panic-residual-design。
开工现读 HEAD/分支与基线一致、tracked 干净
（既有 untracked scratch 不入仓不删）。
不推送、不发 relay、不改水位/memory（完工后
watch 核推回读汇报 muse）；不碰 held 项
（residual11/21/24/25、inventory166/169、
resweep99、ococ hello、27、SAB）；残差挂账
不动，不扩大到 sa_term 全 7 名以外新面。

**结论：自选最弱面第四十段实施闭合，段内
静默错值 0，闸过。** 选 KF-NBR-01 gaps[2]
null-OOB 邻簇 sa_term 全 7 名（raw_enter、
raw_leave、winsize、epoll_create、
epoll_ctl、epoll_wait、epoll_close）。
方向以 interp 为准：ASM epoll 改纯表+poll
镜像 interp/emit_c 的 select 表（句柄/
flags/op/events/max/timeout i63 归一，
bit63+live 命中，flags 仅 524288 位，ctl
身份为原始 target 值、bit63 别名独立条目，
epoll 句柄非 fd、stdin target 可注册，wait
got 仅 1/4 位、ERR/HUP 映射请求位，timeout
i32 钳位负阻塞，max 非正返 1，close/leave
零句柄返 2 不命中空槽，epoll 槽 64/条目
64/raw 会话 64）。旧分叉：ASM 真 epoll fd
（flags/op/events/timeout edi/ecx 截 i32，
max 无符号钳 1024，bit63 句柄拒，epoll
句柄作 fd，stdin ctl EPERM 返 6，
close/leave(0) 命中空槽返 0，16 槽帽
返 5）。probe 133 形 before match101/
fork32/静默32 → after match133/fork0/段内
静默0；pin 10 名；suite 1925/0/0 分段
定版（如实披露见读数）；登记 23/0/18
不变、change_log80；478 全扫 match328/
mismatch0/timeout10 静默0，mismatch
未解释0、timeout 未解释0。

选型：登记表 gaps[2] 已闭合面为 tui/time/
net 纯助手/ws 帧面/url_parse/compress/
multipart/cookie 值层/json/yaml/toml/regex/
deno/io/buffer/modstate/sync/chan/growvec/
idmap/env/bytes_buffer/global/fmt/net-addr/
DER/crypto/string/str/mem 等簇；任务明列
残差子簇（cookie jar14 等）均不碰。
sa_term 为尚未覆盖的句柄/flags/op/events/
max/timeout 槽同构邻簇（与 tui 同终端域，
无文件/网络副作用，stdin/stdout/stderr
句柄面可测），且 ASM 真 epoll 与 interp/
emit_c 纯表架构分叉、i32 截断多处静默，
probe 实测 fork32/静默32，故取整簇收口。
sa_math 为 f64 末位面、env 余名属已做簇，
均避开。emit_c epoll_wait 缓冲小于
max*16 返 6 为 residual6 裁定保留 sentinel，
本段不碰（实施中一度误改、suite A 段
core_epoll_sentinel FAIL 检出后还原，
probe 形避开 sentinel 面并在基线 worktree
重跑 before 定版）。

## 提交链

| 序 | 提交 | 内容 |
|---|---|---|
| 基线 | ea536cb | 第三十九段头 |
| probe | 1e5eed1 | 证据 before（初版形，含 sentinel 面） |
| 实施定版 | 5476580 | ASM 表+poll 守卫修复，证据 after |
| pin | 3c226ea | te1 pin 10 名（抽块单跑 10/10） |
| 实施修正 | f7711ee | 还原 emit_c residual6 sentinel，probe 形避 sentinel 面基线重跑 before 133 形 match101/fork32/静默32→after match133/段内静默0，pin 换 over1024 抽块 10/10 |
| 登记+语料 | 0900aeb | gaps 核正、change_log80、harness 锚、478 证据 gz |
| 收尾 | 本 RESULT 提交 | 只加本文件 |

## 实施面

- lib/emit_asm.ml：.Lsa_term_fd 句柄 i63
  归一、stdio 1/2/3、fs/net 编码
  fd+1000000 加 fcntl 存活检、epoll 句柄
  非 fd；.Lsa_term_ep_find i63 槽查找
  （零句柄不命中空槽）；epoll_create
  flags i63 严判、64 槽；epoll_ctl op/
  events i63、原始 target 身份、64 条目、
  dup11/mod/del 镜像；epoll_wait max/
  timeout i63、poll 表、got 仅 1/4、
  timeout i32 钳位；epoll_close 表删；
  raw_leave i63+零守卫、raw 会话 64 槽。
  数据 sa_term_sessions 4096、sa_term_epolls
  2048、sa_term_ep_ents 131072（bss）。
- lib/emit_c.ml：净零改动（residual6
  sentinel 还原，git diff 基线为空）。
- interp 未改，方向真值全在 interp。

## 读数

- probe（133 形×三端同源码，期望 rc+
  ok/bad+槽/记录字段，脚本 .tmp/te1/
  probe.py 不入仓，静默=同 rc 异 stdout）：
  before match101/fork32/静默32（基线
  worktree ea536cb 重跑定版），after
  match133/fork0/段内静默0。证据
  known-fork-registry-te1-evidence-
  20261224.jsonl 266 行（before133+
  after133）md5
  6127e2219431403c819485176ebc3ce9。
  fork32 构成：create flags/cap 4、close
  零/bit63 2、ctl op/events/target/ep
  12、wait stdin/max/ep 7、winsize/raw
  bit63/ep 5、raw_leave 零 1（余 1 为
  ctl dup alias）。
- pin：te1 10 名（create big32 flags、
  create cap17、close bit63 live、ctl op
  big32 add、ctl events huge62、ctl target
  self、ctl dup alias bit63、wait max neg、
  wait max over1024、asm guard text），
  抽块单跑 .tmp/te1/pin_test 10 passed/
  0/0 rc0（stdin /dev/null），suite A 段
  日志内 10 名全 ok。净增 10 名。
- suite：**分段定版** 1925/0/0，非 full
  一次定版，如实披露。A 段 1486/0/0
  （.tmp/te1/suite-a.log 1667 行 md5
  4be5939e0aae54cb82c474d931818f36，尾行
  原文 `1486 passed; 0 failed;
  0 skipped`；首跑 1485/1 唯一 FAIL 为
  emit_c core_epoll_sentinel，系误改
  residual6 sentinel，还原后复跑已消）、
  B 段 426/0/0（suite-b.log 428 行 md5
  c6cf2b7d02eca91bd683cda623a3e3d2）、
  尾段 13/0/0（suite-tail.log 15 行 md5
  e8e342306cadafd7dacf95317498c98f），
  合计 1925/0/0。逐名核：三段 ok 名并集
  与 tu1 分段名集+te1 10 名完全吻合
  （unique 1921，缺 0、多 0；3 个 tls
  mtls 名双跑与 tu1 同形），基线 1915+
  净增 10=1925 逐名合。TMPDIR 落
  .tmp/te1/tmp、stdin /dev/null。full
  未跑（前段 full 均 590–600s 超时尾部
  FAIL0，10 分钟单次上限内分段定版，
  不冒充 full）。
- 登记表：KF-NBR-01 gaps[2] 核正+
  last_seen 更新，entries/candidates/
  tombstones 23/0/18 不变（不退役：
  null-OOB/累积帽仍在），change_log
  79→80（末条 te1-term-guard，91544，
  type 改），layers A24/B12/C5 不变，
  registry_sha256（视图登记）
  0c7671b39b8b68a5e48e84282c3a0a238e1063
  76b01395502ff4aef46381dc9d。validate
  （--probes known-fork-registry-
  negative-probes.json）violations []、
  check-view diffs []、gate --expect
  23,0,18 --untested 0 ok；harness
  S6/T6/U6 全 PASS（证据行 73/104/138；
  锚同步 change_log80/末条 91544；
  segment1/2/3 证据文件已还原未入仓）。
- 478 全扫**已跑**：同 tu1 口径
  corpus.json 475（md5 41a2200a…）+
  examples 3，interp run 对 build-c+cc，
  单例 5s、4 并发。首跑定版 92.3s
  match328/mismatch0/emit_reject115/
  match_stub18/stub_surface7/timeout10，
  静默0；consumer 判定 mismatch 面全 0、
  timeout 面登记等价10/未解释0。与 tu1
  全扫 cat/interp_rc/interp_out/c_rc/
  c_out/interp_err diff 各 0，c_err diff
  3 为 server_src 弱 stub 文时序形。
  证据 known-fork-registry-corpus478-
  te1-evidence-20261224.jsonl.gz 入仓
  （11 行，gz 804,302 字节 md5
  ac2782fca3aa0da559b057708fa777b8，解压
  md5 f6348a24a9d59849a9aaa084c93a3310）；
  原始 sweep.jsonl 在 .tmp/te1/corpus478/
  （scratch 保留未清）。
- 性能：守卫常数次比较，wait poll 条目
  ≤64 线性扫描，无整串拷贝新增、无锁；
  ASM 不再建 kernel epoll fd。

## 未验/残差/待裁明列

- emit_c residual6 sentinel：epoll_wait
  缓冲小于 max*16（或 max>DATA_MAX/16）
  返 6，interp 成功、ASM 表 poll 成功，
  裁定保留未动；probe 形避开此面。
- live fs 句柄面：interp term_fd 仅 net
  表、emit_c 含 fs 表、ASM fd+1000000
  编码+fcntl 存活检；伪造编码句柄
  （如 1000001）三端不一致，属 wild
  句柄登记类，未动；probe 未含此形
  （fsenc999 死 fd 三端返 2 已含）。
- 多 ready 记录序：interp Hashtbl 序、
  emit_c/ASM 插入序，未动；probe 只验
  单 ready/max1 计数。
- 64 槽/64 条目/64 raw 会话帽：interp/
  emit_c 无帽，ASM 满返 5，登记残差；
  probe cap17 已验 16→64。
- raw_enter/leave/winsize 活 tty 面：
  probe 只验非 tty 返 8/未知返 2；真 tty
  raw 进出、saved termios 恢复、winsize
  env 尺寸（interp/emit_c）对 ioctl 实际
  尺寸（ASM）未验（无 tty 环境）。
- wild 非 null 指针（out/buf 槽）属一般
  null-OOB 登记类，未动；probe 未含此形。
- KF-NBR-01 其余邻面维持：一般
  null/OOB SIGSEGV、bcrypt/rsa
  sign-verify-oaep/ed25519-ecdsa
  sign-verify 规格面、heap 累积超帽
  panic107、unicode 40M arena 残差、
  4096 活表帽（modstate/env/idmap/
  chan/sync）、cookie jar14 名子簇、
  RLIMIT_AS 代价，未动。超帽正数
  malloc/realloc fork2 维持登记待裁。
- 待裁维持：40M arena 扩容、calloc
  ASM 面、RSA>2048 客户端
  CertificateVerify ASM 响亮拒、
  KF-TLS-01 连绿销登记阈值 N，未动。
- KF-NBR-04/05 shapes 陈旧、KF-SIG-01
  SIGPIPE 继承分叉维持登记未动。
