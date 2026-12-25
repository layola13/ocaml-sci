# RESULT ruili-c KF-NBR-01 sa_std_process 句柄/状态 23 名守卫（2026-12-25）

依据 muse relay 92642「第50段f9e27568入账，
第51段自选最弱面实施。」，基线
f9e27568d5680cc49896068f8b7248e0fe6784a0
（第五十段头，suite2025/0/0 分段定版，登记
23/0/18 change_log90，478 match328/
mismatch0/timeout10 静默0），分支
ruili-c-panic-residual-design，工作区
~/workspace/ocaml-sci-panic-residual-design。
开工现读分支/HEAD 与基线一致、tracked 干净
（仅既有 untracked scratch，未删未入仓）。
不推送、不发 relay、不改水位/memory（完工后
watch 核推回读汇报 muse）；不碰 held 项
（residual11/21/24/25、inventory166/169、
resweep99、ococ hello、27、SAB）；残差挂账
不动，不扩大到 sa_std_process 句柄/状态
23 名以外新面（spawn/run/exec/abort 面明列
于下，未动）。

**结论：自选最弱面第五十一段实施闭合，段内
静默错值 0，闸过。** 选 KF-NBR-01 gaps[2]
null-OOB 邻簇 sa_std_process 句柄/状态
23 名（child_id、wait、wait_raw、try_wait、
try_wait_raw、kill、send_signal、
send_process_group_signal、kill_process_group、
pidfd、into_pidfd、read_stdout、read_stderr、
close、exit_status_code、exit_status_signal、
exit_status_core_dumped、
exit_status_stopped_signal、
exit_status_continued、id、parent_id、
user_id、group_id）。方向以 interp 为准：
ASM 经 .Lproc_blk 堆界 magic 校验（proc blk
magic+pid∈[2,2^31)，pidfd/file/small/伪造
句柄 miss 2），句柄/cap/signum i63 归一
（bit63+live 命中），child/pidfd/into miss
槽 0 且 null out 响亮 store rc1，wait/try
miss 槽不动且 null out/ready 归 6，read
miss/无 pipe 返 2 槽不动、cap<=0 存 0、
超 1GiB 归 6、null buf 消费、null out 归 6、
读错归 6，pgid 默认 -1（plain spawn 的
send/kill process group 返 2），close 只关
校验 pidfd/proc blk 并清 magic 墓碑（file/
伪造句柄 miss 2，不再通用关 raw fd），负信号
-1..-19 常量映射 OCaml Sys，status
continued 按 i63 全宽判；emit_c child/pidfd
null out 响亮、read null out 归 6。旧分叉：
ASM 伪造/小/描述符句柄解引用 SIGSEGV，
wait/try/read miss 预零槽，close 通用关 fd
（1000001 关 stdout）且不失效，pgid 默认
pid，负信号原样 EINVAL，read cap 无符号，
continued 按 edi 截断（big32+65535 误报 1）；
emit_c child/pidfd/read null out 静默跳过。
probe 140 形 before match40/fork100/静默23
→ after match140/fork0/段内静默0；pin
10 名；suite 2035/0/0 分段定版；登记
23/0/18 不变、change_log91；478 全扫
match328/mismatch0/timeout10 静默0，
mismatch 未解释0、timeout 未解释0。

选型：登记表 gaps[2] 已闭合面为 task/
thread/thr/pty/term/tui/time/net 纯助手/
ws/url_parse/compress/multipart/cookie
值层/json/yaml/toml/regex/deno/io/buffer/
modstate/sync/chan/growvec/idmap/env/
bytes_buffer/global/fmt/net-addr/DER/
crypto/string/str/mem/fs_metadata/fs_dir/
fs 整文件/fs 路径变更/fs_file/std_fs/
std_fd/pidfd 等簇；任务明列残差子簇
（cookie jar、bcrypt/rsa/ed25519/ecdsa
sign-verify 规格面等）均不碰。
sa_std_process 为 fd1/pidfd 的直接邻簇，
其句柄/状态面在 gaps[2] 未覆盖（process
一词零出现），本段取守卫面（句柄 miss/
伪造描述符/null out/信号映射/状态解码），
真进程副作用形只用 true/sleep/echo 子进程，
不扩大到 spawn/run/exec_command_ext/
exec_capture/abort 面。sa_fs_watch 为 stub
面、sa_fs_chroot/fchown 为进程副作用面、
sa_math 为 f64 末位面、keyring 依赖
libsecret 环境、sa_ts/sa_mysql/sa_pg
emit_c 为 ruled weak stub 面，均避开。
probe 实测 fork100/静默23，故取整簇收口。

## 提交链

| 序 | 提交 | 内容 |
|---|---|---|
| 基线 | f9e2756 | 第五十段头 |
| probe | 6554905 | 证据 before 140 形 match40/fork100/静默23 |
| 实施 | ae2a858 | proc blk 校验/i63/null 判定序/pgid-1/close 墓碑/负信号/status i63（checkpoint 未证） |
| 实施2 | 829e661 | pid 上界 shr 判修汇编立即数溢出 |
| 证据 after | 5708bff | after 140 形 match140/fork0/段内静默0 |
| pin | b3ad41f | pr1 pin 10 名（抽块单跑 10/10） |
| 登记+语料 | 89c8579 | gaps 核正、change_log91、harness 锚、478 证据 gz |
| 收尾 | 本 RESULT 提交 | 只加本文件 |

## 实施面

- lib/emit_asm.ml：.Lproc_blk validator
  （i63、堆界、magic、pid 界），wait/try/
  kill/send/sendpg/killpg/child/pidfd/into/
  read/close 全经校验，miss 槽判定序与
  interp 一致，null out loud（child/pidfd/
  into）或归 6（wait/try/read），pgid 默认
  -1（ext pgid 0 仍 pid），close 墓碑清
  magic 且删通用 raw-fd 关路，负信号映射，
  read cap i63/超 1GiB 归 6/null buf scratch
  消费，status continued i63。
- lib/emit_c.ml：child_id/pidfd/into null
  out 响亮 store、read_pipe null out 归 6。
  方向基准 interp 无改。lib 合计 emit_asm
  277 行变更、emit_c 15 行变更
  （f9e2756..b3ad41f）。fd1 文本 pin 的
  call .Lpfd_blk 计数 6→7（pr1 close 新增
  一处校验调用，pin 同步更新）。

## 读数

- probe（140 形×三端同源码，期望 rc+ok/
  bad，脚本 .tmp/pr1/probe.py 不入仓，
  静默=同 rc 异 stdout）：before match40/
  fork100/静默23，after match140/fork0/
  段内静默0。证据
  known-fork-registry-pr1-evidence-
  20261225.jsonl 280 行（before140+
  after140）md5
  12385b8e45da18c8e22c9f8681f0aed4。
  fork100 构成：null_out10、child_miss9、
  wait_miss9、kill_miss8、pidfd_miss8、
  read_live6、try_miss5、readout_miss5、
  readerr_miss5、send/sendpg/killpg/
  into_pidfd_miss 各4、close_live4、
  close_miss3、child_live3、send_live2、
  try/kill/killpg_plain/pidfd_bit63/
  readerr_plain/wait/status 各1；偏离端
  ASM 100 形、emit_c 5 形。
- pin：pr1 10 名（child miss forged、child
  live bit63、try sleep notready、send neg
  sig、sendpg plain、read cap neg、close
  live tombstone、close pidfd handle、status
  continued big32、asm guard text），抽块
  单跑 10/10，suite A 段日志内 10 名全 ok。
  净增 10 名。null loud 形不入 pin
  （try4_all interp 腿抛 Runtime_error），
  由 probe 三端形覆盖。
- suite：**分段定版** 2035/0/0，非 full
  一次定版，如实披露。A 段 1596/0/0
  （.tmp/pr1/suite-a.log 1777 行 md5
  0677c0d8b077d4132e3cdc4209b077da，
  7m53s）、B 段 426/0/0（suite-b.log
  428 行 md5 c6cf2b7d02eca91bd683cda623a
  3e3d2，与 fd1 同，3m09s）、尾段 13/0/0
  （suite-tail.log 15 行 md5
  e8e342306cadafd7dacf95317498c98f，
  与 fd1 同，5s），合计 2035/0/0，三段
  rc0、FAIL 行 0。逐名核：A 段与 fd1 diff
  恰新增 pr1 10 名、无消失名，B/尾 ok 行
  与 fd1 同序全等、日志 md5 逐字节同；
  基线 2025+净增 10=2035 逐名合。TMPDIR
  落 .tmp/pr1/tmp、stdin /dev/null。full
  未跑（10 分钟单次上限内分段定版，不
  冒充 full）。
- 登记表：KF-NBR-01 gaps[2] 核正+
  last_seen 更新，entries/candidates/
  tombstones 23/0/18 不变（不退役：
  null-OOB/累积帽仍在），change_log
  90→91（末条 pr1-std-process-guard，
  92642，type 改），layers A24/B12/C5
  不变，registry_sha256（视图登记）
  458e7cd106d022c7c61b318f24a6015e77dc9c
  73f92f8cd6632174e41568d173。validate
  （--probes known-fork-registry-negative-
  probes.json）violations []、check-view
  diffs []、gate --expect 23,0,18
  --untested 0 ok；harness S6/T6/U6 全
  PASS（证据行 73/104/138；锚同步
  change_log91/末条 92642；segment1/2/3
  证据文件已还原未入仓）。
- 478 全扫**已跑**：同 fd1 口径
  corpus.json 475（md5 41a2200a…）+
  examples 3，interp run 对 build-c+cc，
  单例 5s、4 并发。首跑即定版 92.0s
  match328/mismatch0/emit_reject115/
  match_stub18/stub_surface7/timeout10，
  静默0；consumer 判定 mismatch 面全 0、
  timeout 面登记等价10/未解释0。与 fd1
  全扫 cat/interp_rc/interp_out/c_rc/
  c_out/interp_err diff 各 0，c_err diff 2
  为时序形。证据 known-fork-registry-
  corpus478-pr1-evidence-20261225.jsonl.gz
  入仓（11 行，gz 821,709 字节 md5
  9082f378df185b7d689a0160f41449e4，解压
  md5 c722a318a8033182d466924f0ea2cf88）；
  原始 sweep.jsonl 在 .tmp/pr1/corpus478/
  （scratch 保留未清）。
- 性能：守卫常数次比较+堆界校验，无整串
  拷贝新增、无新锁；BSS 无新增（复用 proc
  blk magic）；read null buf scratch 在栈上
  64KiB（该臂栈帧增大，非常驻）。

## 未验/残差/待裁明列

- proc blk 字段形启发式误判维持登记（堆内
  伪造 magic+pid 形可命中）；句柄值形：
  ASM 堆指针，interp/emit_c fs_next 计数，
  跨 producer 句柄编号交错维持残差。
- pidfd/into 在 pidfd_open 失败时（子进程
  已回收等）ASM 归 6 槽 0，interp 铸表恒
  成功，维持登记；close pidfd 后
  process_pidfd 返同一墓碑 blk（pidfd 臂
  miss），interp 返同一 stale 值（pidfd 表
  miss），值形差维持残差。
- read null buf 超 64KiB 单读截断（interp
  单读至 cap），维持登记；wild 非 null
  out/buf 指针属一般 null-OOB 登记类，
  未动。负信号 -20 以下映射未逐形核。
- spawn/run/spawn_stream/spawn_bidi/
  exec_capture/exec_command_ext/command_ext
  全族与 abort 面未动（本段只取句柄/状态
  23 名）；ext pgid/setsid/uid/gid/groups/
  chroot 判定序未逐形核。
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
