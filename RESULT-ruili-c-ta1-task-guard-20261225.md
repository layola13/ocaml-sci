# RESULT ruili-c KF-NBR-01 sa_task 守卫（2026-12-25）

依据 muse relay 91839「第42段收到，第43段自选
最弱面续。」，基线
def47240a252b30fe3dbc90f551e03d2cab32c6b
（第四十二段头，suite1945/0/0 分段定版，登记
23/0/18 change_log82，478 match328/
mismatch0/timeout10 静默0），分支
ruili-c-panic-residual-design，工作区
~/workspace/ocaml-sci-panic-residual-design。
开工现读 HEAD/分支与基线一致、tracked 干净
（既有 untracked scratch 不入仓不删）。
不推送、不发 relay、不改水位/memory（完工后
watch 核推回读汇报 muse）；不碰 held 项
（residual11/21/24/25、inventory166/169、
resweep99、ococ hello、27、SAB）；残差挂账
不动，不扩大到 sa_task 全 13 名以外新面
（sa_chan_recv/len/cap/destroy 仅作 monitor
chan 观测连带）。

**结论：自选最弱面第四十三段实施闭合，段内
静默错值 0，闸过。** 选 KF-NBR-01 gaps[2]
null-OOB 邻簇 sa_task 全 13 名（spawn、
spawn_supervised、join、detach、current、
live_count、deadlock_guard_arm、trap_info、
monitor、net_wait、sleep_ns、sleep_ms、
yield）。方向以 interp 为准：ASM 任务表
64 槽别名扩 4096 条真表（键全句柄+state），
detach/monitor 句柄 i63 归一（bit63+live
命中，huge62+live 归负 miss），net_wait
interest i63 归一（2^32+1/2^62+1 返 1，
bit63+1 归 1 返 2，槽 U32 先清零判定序
不变），spawn/supervised/current/
live_count/monitor/net_wait null out 槽
响亮 error[Runtime]: store to non-pointer
rc1（ASM exit_group 231，emit_c loud
store；entry null 先返 2 槽哨兵存活、entry
不运行，判定序不变）。旧分叉：ASM 64 槽
(h-1)&63 别名（第 65 spawn 覆槽 0，detach
第 65 后 detach/monitor 首句柄静默返 2，
反序同），detach/monitor 精确匹配拒
bit63+live 静默返 2，net_wait interest
esi 截 i32（2^32+1/2^62+1 静默作 interest
1 返 2），ASM null out SIGSEGV，emit_c
spawn/monitor/net_wait/current/live_count
null out 静默跳过返 0/2 且 spawn entry 照
运行。probe 88 形 before match73/fork15/
静默7 → after match88/fork0/段内静默0；
pin 10 名；suite 1955/0/0 分段定版（如实
披露见读数）；登记 23/0/18 不变、
change_log83；478 全扫 match328/
mismatch0/timeout10 静默0，mismatch
未解释0、timeout 未解释0。

选型：登记表 gaps[2] 已闭合面为 thread/thr/
pty/term/tui/time/net 纯助手/ws/url_parse/
compress/multipart/cookie 值层/json/yaml/
toml/regex/deno/io/buffer/modstate/sync/
chan/growvec/idmap/env/bytes_buffer/global/
fmt/net-addr/DER/crypto/string/str/mem 等
簇；任务明列残差子簇（cookie jar、bcrypt/
rsa/ed25519/ecdsa sign-verify 规格面等）均
不碰。sa_task 为尚未覆盖的句柄/null 槽/
表帽同构邻簇（与 chan/sync/thread 同并发
域，同步模型无网络副作用，spawn entry 可
测），且 ASM 64 槽别名、bit63 句柄拒、
interest i32 截断、null 面三端三形（interp
响亮、ASM SIGSEGV、emit_c 静默跳过）多处
静默，probe 实测 fork15/静默7，故取整簇
收口。sa_math 为 f64 末位面、keyring 依赖
libsecret 环境、sa_std_fd/pidfd 为真 fd
副作用面，均避开。

## 提交链

| 序 | 提交 | 内容 |
|---|---|---|
| 基线 | def4724 | 第四十二段头 |
| probe | 2b71ddb | 证据 before 88 形 match73/fork15/静默7 |
| 实施 | 2506e83 | ASM/emit_c 守卫修复 |
| 证据 after | 9a33ef9 | after 88 形 match88/段内静默0 |
| pin | 1cfcb49 | ta1 pin 10 名（抽块单跑 10/10） |
| 登记+语料 | 100c321 | gaps 核正、change_log83、harness 锚、478 证据 gz |
| 收尾 | 本 RESULT 提交 | 只加本文件 |

## 实施面

- lib/emit_asm.ml：.Lta_loud_store 响亮块
  （exit_group 231）；spawn/supervised entry
  文本域判定后 null out 响亮，任务表
  sa_task_state 512→65536 字节（4096 条×
  16，handle+state，槽 (h-1)&4095）；detach/
  monitor 句柄 shl1/sar1 i63 归一、槽键全
  句柄校验+state 校验；current/live_count
  null 响亮；monitor null out 先响亮、槽
  先清零、chan 消息值归一后句柄；net_wait
  null out 响亮、interest 全宽 i63 归一后
  判 0/&~7。
- lib/emit_c.ml：sa_cx_tk_spawn entry null
  返 2 后 null out 响亮（loud_store 前向
  声明），tk_monitor/tk_net_wait null out
  响亮且槽无条件写，current/live_count 改
  sa_cx_tk_zero_slot 响亮；loud/zero_slot
  入 task keep 名单。
- interp 未改，方向真值全在 interp。

## 读数

- probe（88 形×三端同源码，期望 rc+ok/bad
  +槽字段，脚本 .tmp/ta1/probe.py 不入仓，
  静默=同 rc 异 stdout）：before match73/
  fork15/静默7，after match88/fork0/段内
  静默0。证据 known-fork-registry-ta1-
  evidence-20261225.jsonl 176 行
  （before88+after88）md5
  37a931d06af0b0bede563bcfd8bded22。
  fork15 构成：null out 8（spawn/supervised/
  monitor unknown/live、current、live_count、
  netwait valid/bad interest）、detach/
  monitor bit63+live 2、netwait interest
  big32+1/huge62+1 2、many65 别名 3。
- pin：ta1 10 名（spawn entry null、detach
  live bit63、monitor live、monitor live
  bit63、netwait interest big32+1、netwait
  interest huge62+1、sleep ms over cap、
  many65 detach last then first、many65
  monitor first after detach last、asm guard
  text），抽块单跑 .tmp/ta1/pin_test
  10 passed/0/0 rc0（stdin /dev/null），
  suite A 段日志内 10 名全 ok。净增 10 名。
  loud 形 pin 因 try4 interp 抛 Runtime_
  error 未入 pin，probe 已覆盖。
- suite：**分段定版** 1955/0/0，非 full
  一次定版，如实披露。A 段三跑定版
  1516/0/0（.tmp/ta1/suite-a.log 1697 行
  md5 f10832cdece2fcd3be796be0a0c4775e；
  首跑 1514/2 FAIL emit_c core_pty+pt1
  write len bit63，次跑 1515/1 FAIL emit_c
  core_http_client，三跑 1516/0，时序边缘
  逐跑披露、定版取三跑）、B 段 426/0/0
  （suite-b.log 428 行 md5
  c6cf2b7d02eca91bd683cda623a3e3d2，与
  th1 同）、尾段 13/0/0（suite-tail.log
  15 行 md5
  e8e342306cadafd7dacf95317498c98f，与 th1
  同），合计 1955/0/0。逐名核：三段 ok
  行 1954、unique 1951（3 个 tls mtls 名
  双跑），th1 同口径 1944/1941，新增恰
  ta1 10 名、无消失名，基线 1945+净增
  10=1955 逐名合。TMPDIR 落 .tmp/ta1/tmp、
  stdin /dev/null。full 未跑（前段 full 均
  590–600s 超时尾部 FAIL0，10 分钟单次
  上限内分段定版，不冒充 full）。
- 登记表：KF-NBR-01 gaps[2] 核正+
  last_seen 更新，entries/candidates/
  tombstones 23/0/18 不变（不退役：
  null-OOB/累积帽仍在），change_log
  82→83（末条 ta1-task-guard，91839，
  type 改），layers A24/B12/C5 不变，
  registry_sha256（视图登记）
  4bd4443d4b897ec8eac720e497f4070c8e367d
  2837e0a3472dfe97b8e76023e4。validate
  （--probes known-fork-registry-
  negative-probes.json）violations []、
  check-view diffs []、gate --expect
  23,0,18 --untested 0 ok；harness
  S6/T6/U6 全 PASS（证据行 73/96/138；
  锚同步 change_log83/末条 91839；
  segment1/2/3 证据文件已还原未入仓）。
- 478 全扫**已跑**：同 th1 口径
  corpus.json 475（md5 41a2200a…）+
  examples 3，interp run 对 build-c+cc，
  单例 5s、4 并发。首跑 match327/
  timeout11（29755ec96b interp 时序超时），
  复跑定版 91.6s match328/mismatch0/
  emit_reject115/match_stub18/
  stub_surface7/timeout10，静默0；consumer
  判定 mismatch 面全 0、timeout 面登记
  等价10/未解释0。与 th1 全扫 cat/
  interp_rc/interp_out/c_rc/c_out/
  interp_err diff 各 0，c_err diff 3 为
  server_src 弱 stub 文时序形。证据
  known-fork-registry-corpus478-ta1-
  evidence-20261225.jsonl.gz 入仓（11 行，
  gz 787,175 字节 md5
  cfd9b130e27d372a1f44b4f8b29b3890，解压
  md5 f1d5e09a4df378d04a20b39df23a7055）；
  原始 sweep.jsonl 在 .tmp/ta1/corpus478/
  （scratch 保留未清）。
- 性能：守卫常数次比较，任务表探查单槽
  校验与 chan/sync 4096 活表帽同形，无整串
  拷贝新增、无新锁。

## 未验/残差/待裁明列

- ASM 4096 条帽：超 4096 spawn 后新句柄覆
  最旧槽，旧句柄 detach/monitor miss 返 2
  （与 modstate/env/idmap/chan/sync 4096
  活表帽同类），interp/emit_c 无帽；probe
  只验 65/200 spawn。
- entry 非函数非 null（数据指针/整数）：
  interp 非 VFn 返 2，ASM 文本域外返 2、
  文本域内误入调用，emit_c 非零即调用
  （wild 指针类）；probe 只含 entry null。
- spawn_supervised sink/sink_ctx 三端均
  忽略（trap 时不回调），trap_info 恒返 2
  槽不写、join 恒返 0、current/live_count
  恒槽 0，均为 interp 同步模型语义，未动。
- sleep_ns 大值（bit63/huge62）三端真睡
  不可测，sleep_ms 超帽返 1 已验；probe
  只含 sleep_ns 0/1ms。
- wild 非 null 指针（out 槽/entry）属一般
  null-OOB 登记类，未动；probe 未含此形。
- KF-NBR-01 其余邻面维持：一般
  null/OOB SIGSEGV、bcrypt/rsa
  sign-verify-oaep/ed25519-ecdsa
  sign-verify 规格面、heap 累积超帽
  panic107、unicode 40M arena 残差、
  4096 活表帽（modstate/env/idmap/
  chan/sync/task）、cookie jar14 名子簇、
  RLIMIT_AS 代价，未动。超帽正数
  malloc/realloc fork2 维持登记待裁。
- 待裁维持：40M arena 扩容、calloc
  ASM 面、RSA>2048 客户端
  CertificateVerify ASM 响亮拒、
  KF-TLS-01 连绿销登记阈值 N，未动。
- KF-NBR-04/05 shapes 陈旧、KF-SIG-01
  SIGPIPE 继承分叉维持登记未动。
