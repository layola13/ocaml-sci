# RESULT ruili-c KF-NBR-01 sa_pty 守卫（2026-12-25）

依据 muse relay 91659「第40段收到，第41段自选
最弱面续。」，基线
38fcdc054766fe102b2d46fa1caeec6a4a6f82c9
（第四十段头，suite1925/0/0 分段定版，登记
23/0/18 change_log80，478 match328/
mismatch0/timeout10 静默0），分支
ruili-c-panic-residual-design，工作区
~/workspace/ocaml-sci-panic-residual-design。
开工现读 HEAD/分支与基线一致、tracked 干净
（既有 untracked scratch 不入仓不删）。
不推送、不发 relay、不改水位/memory（完工后
watch 核推回读汇报 muse）；不碰 held 项
（residual11/21/24/25、inventory166/169、
resweep99、ococ hello、27、SAB）；残差挂账
不动，不扩大到 sa_pty 全 10 名以外新面。

**结论：自选最弱面第四十一段实施闭合，段内
静默错值 0，闸过。** 选 KF-NBR-01 gaps[2]
null-OOB 邻簇 sa_pty 全 10 名（spawn、read、
write、poll、resize、winsize、pid、kill、
try_wait、close）。方向以 interp 为准：
句柄与 spawn file/argv/entry len、read cap、
write len i63 归一（bit63+live 命中，负/
bit63 len 返 1 或 0/6，判定序不变），entry
null/负 slen 返 1，file/argv 内嵌 NUL 子
进程不 exec 退 127，read cap 非正返 0 且
钳 65536，write 负或超 DATA_MAX 返 6，
winsize rows>=32768 返 6（interp packed
符号位），kill sig i32 在 [-28,-1] 经 OCaml
信号编码映射（-1=SIGABRT、-7=SIGKILL 等），
try_wait 信号状态仅 interp proc 表子集
（1-4/6-15/17-22）作 128+sig、余作 128。
旧分叉：ASM 句柄精确匹配拒 bit63+live，
spawn/read/write len 无符号（负/huge62/
bit63 spawn 返 5 或走巨大循环、read cap
负/huge62/bit63 阻塞或返 6、write bit63
走巨大写），NUL 截断 exec 路径静默成功，
emit_c entry null/负返 6，ASM/emit_c
winsize rows>=32768 报真值、kill 负 sig
原样 EINVAL 返 6、try_wait 全信号
128+sig。probe 140 形 before match106/
fork34/静默34 → after match140/fork0/段内
静默0；pin 10 名；suite 1935/0/0 分段
定版（如实披露见读数）；登记 23/0/18
不变、change_log81；478 全扫 match328/
mismatch0/timeout10 静默0，mismatch
未解释0、timeout 未解释0。

选型：登记表 gaps[2] 已闭合面为 term/tui/
time/net 纯助手/ws/url_parse/compress/
multipart/cookie 值层/json/yaml/toml/regex/
deno/io/buffer/modstate/sync/chan/growvec/
idmap/env/bytes_buffer/global/fmt/net-addr/
DER/crypto/string/str/mem 等簇；任务明列
残差子簇均不碰。sa_pty 为尚未覆盖的句柄/
len/cap/sig 槽同构邻簇（与 term/tui 同终端
域，活 spawn cat/true 可测，无网络副作用），
且 ASM 句柄/len 无符号与 interp/emit_c i63
架构分叉、NUL 截断与负 sig 映射多处静默，
probe 实测 fork34/静默34，故取整簇收口。
sa_math 为 f64 末位面、keyring 依赖
libsecret 环境、idset 已随 idmap 段覆盖，
均避开。

## 提交链

| 序 | 提交 | 内容 |
|---|---|---|
| 基线 | 38fcdc0 | 第四十段头 |
| probe | 3f537b0 | 证据 before（137 形初版） |
| probe 定版 | a2cef32 | 追加 try_wait 信号状态 3 形，before 140 形 match106/fork34/静默34 |
| 实施 | 5022809 | ASM/emit_c 守卫修复（spawn len 归一误插 http 面，见修正） |
| 实施修正 | cd55fb8 | spawn len i63 归一移回 pty、误插撤回 |
| 证据 after | 3b7b314 | after 140 形 match140/段内静默0 |
| pin | 34077d4 | pt1 pin 10 名（抽块单跑 10/10） |
| 登记+语料 | ae79ba5 | gaps 核正、change_log81、harness 锚、478 证据 gz |
| 收尾 | 本 RESULT 提交 | 只加本文件 |

## 实施面

- lib/emit_asm.ml：.Lpty_find 句柄 i63 归一
  （shl/sar，零不命中空槽）；spawn file/argv
  len i63 归一且非正返 1、entry slen i63
  负返 1、file/argv 内嵌 NUL 置旗子进程
  退 127 不 exec；read cap i63 非正返 0
  且钳 65536；write len i63 负或超
  DATA_MAX 返 6；winsize rows 符号位返 6
  不写槽；kill sig [-28,-1] 查 .Lpty_sigtab
  OCaml 编码表；try_wait 信号子集外作 128。
- lib/emit_c.ml：spawn entry null/负 slen
  返 6 改 1（超 1MiB 帽仍 6）；winsize
  rows>=32768 返 6；kill 负 sig 同表映射；
  try_wait 信号子集外作 128。句柄/len/cap
  i63 与 NUL 退 127 原已对齐。
- interp 未改，方向真值全在 interp。

## 读数

- probe（140 形×三端同源码，期望 rc+
  ok/bad+槽字段，脚本 .tmp/pt1/probe.py
  不入仓，静默=同 rc 异 stdout）：before
  match106/fork34/静默34，after match140/
  fork0/段内静默0。证据
  known-fork-registry-pt1-evidence-
  20261225.jsonl 280 行（before140+
  after140）md5
  7a53f7d26a4251bd37244e5216164bad。
  fork34 构成：spawn flen/alen/entry/NUL
  14、winsize rows 2、write len 2、read
  cap 3、kill 负 sig 2、try_wait 信号
  状态 2、bit63+live 句柄 9。
- pin：pt1 10 名（spawn flen bit63、spawn
  entry null、spawn nul file、winsize
  rows32768、write len bit63、read cap
  neg、kill sig neg、kill sig5 wait128、
  close bit63 live、asm guard text），
  抽块单跑 .tmp/pt1/pin_test 10 passed/
  0/0 rc0（stdin /dev/null），suite A 段
  日志内 10 名全 ok。净增 10 名。
- suite：**分段定版** 1935/0/0，非 full
  一次定版，如实披露。A 段 1496/0/0
  （.tmp/pt1/suite-a.log 1677 行 md5
  631e95684fe8a9735f1bfca755b7846f；首跑
  1495/1 唯一 FAIL 为 tui pty interp
  main.exe not found，系分段二进制位置
  致 ../bin/main.exe 缺失，补 symlink 后
  复跑已消）、B 段 426/0/0（suite-b.log
  428 行 md5
  c6cf2b7d02eca91bd683cda623a3e3d2，与
  te1 同）、尾段 13/0/0（suite-tail.log
  15 行 md5
  e8e342306cadafd7dacf95317498c98f，与
  te1 同），合计 1935/0/0。逐名核：三段
  ok 名并集与 te1 分段名集+pt1 10 名
  完全吻合（unique 1931，缺 0、多 pt1
  10 名；3 个 tls mtls 名双跑与 te1
  同形），基线 1925+净增 10=1935 逐名
  合。TMPDIR 落 .tmp/pt1/tmp、stdin
  /dev/null。full 未跑（前段 full 均
  590–600s 超时尾部 FAIL0，10 分钟单次
  上限内分段定版，不冒充 full）。
- 登记表：KF-NBR-01 gaps[2] 核正+
  last_seen 更新，entries/candidates/
  tombstones 23/0/18 不变（不退役：
  null-OOB/累积帽仍在），change_log
  80→81（末条 pt1-pty-guard，91659，
  type 改），layers A24/B12/C5 不变，
  registry_sha256（视图登记）
  ed9bc6107b57bf21c26d80bc95d11f0e1e7b4
  82722dda8eb793f44f8470180d4。validate
  （--probes known-fork-registry-
  negative-probes.json）violations []、
  check-view diffs []、gate --expect
  23,0,18 --untested 0 ok；harness
  S6/T6/U6 全 PASS（证据行 73/104/138；
  锚同步 change_log81/末条 91659；
  segment1/2/3 证据文件已还原未入仓）。
- 478 全扫**已跑**：同 te1 口径
  corpus.json 475（md5 41a2200a…）+
  examples 3，interp run 对 build-c+cc，
  单例 5s、4 并发。首跑 match327/
  timeout11（29755ec96b interp 时序
  超时），复跑定版 89.4s match328/
  mismatch0/emit_reject115/match_stub18/
  stub_surface7/timeout10，静默0；
  consumer 判定 mismatch 面全 0、
  timeout 面登记等价10/未解释0。与 te1
  全扫 cat/interp_rc/interp_out/c_rc/
  c_out/interp_err diff 各 0，c_err diff
  3 为 server_src 弱 stub 文时序形。
  证据 known-fork-registry-corpus478-
  pt1-evidence-20261225.jsonl.gz 入仓
  （11 行，gz 813,711 字节 md5
  087e9fda68f757d69ef185820d679b6a，解压
  md5 07fdc19e01d7be365525d1f564b21e99）；
  原始 sweep.jsonl 在 .tmp/pt1/corpus478/
  （scratch 保留未清）。
- 性能：守卫常数次比较，spawn NUL 扫描
  与拷贝同阶线性，kill 查表常数，无整串
  拷贝新增、无锁。

## 未验/残差/待裁明列

- spawn 帽：ASM 64 槽/argv>256/串>7936
  返 5，emit_c flen>1MiB/alen>65536/
  entry slen>1MiB 返 6，interp 无帽
  （超 DATA_MAX panic101），登记残差；
  probe 未含超帽形。
- write len 超 DATA_MAX：interp
  bytes_of_ptr panic101，ASM/emit_c 返 6，
  panic101 明细文登记类，未动；probe
  未含此形。
- try_wait stopped 状态：三端 waitpid
  均无 WUNTRACED 不报 stopped，probe
  sig19 形验 done0；interp WSTOPPED
  映射面不可达，未动。
- kill sig [-28,-1] 表中 -23/-24
  （poll29/sys31）：interp 单测确认子
  进程死于未列信号作 128，映射值本身
  未逐一钉死，登记明列。
- live read 数据面：probe 只验 echo
  回读非空与 EOF 返 0；大 cap 钳 65536
  后多读序、tty 行规回显字节序未逐字
  钉（环境相关）。
- wild 非 null 指针（buf/argv/out 槽）
  属一般 null-OOB 登记类，未动；probe
  未含此形。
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
