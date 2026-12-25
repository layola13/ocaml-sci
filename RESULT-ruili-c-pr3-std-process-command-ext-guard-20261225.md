# RESULT ruili-c KF-NBR-01 sa_std_process command_ext 16 名守卫（2026-12-25）

依据 muse relay 93038「第52段入账，第53段自选面
实施推后报号。」，基线
8d71ec7695a05ed9a040840188a293e7b658e8f0
（第五十二段头，suite2045/0/0 分段定版，登记
23/0/18 change_log92，478 match328/
mismatch0/timeout10 静默0），分支
ruili-c-panic-residual-design，工作区
~/workspace/ocaml-sci-panic-residual-design。
开工现读 HEAD/分支与交接一致、tracked 干净
（仅既有 untracked scratch，未删未入仓）。
不推送、不发 relay、不改水位/memory（完工后
watch 核推回读汇报 muse）；不碰 held 项
（residual11/21/24/25、inventory166/169、
resweep99、ococ hello、27、SAB）；残差挂账
不动，不扩大到 command_ext 16 名以外新面
（abort 面明列于下，未动）。

**结论：自选最弱面第五十三段实施闭合，段内
静默错值 0，闸过。** 选 KF-NBR-01 gaps[2]
null-OOB 邻簇 sa_std_process command_ext
16 名（run/spawn/spawn_stream_command_ext
及 pidfd/uid_gid/groups/chroot 各 3 名、
exec_command_ext），即第五十二段明列未动的
command_ext/exec 面。ASM exec_command_ext
改走 spawn_common spawn+wait 返退出码（旧
execve 原地替换调用者、空/null argv
SIGSEGV、cwd/groups/chroot 守卫缺失），
非零 pgid 只记录不 setpgid（pgid0/setsid
结果忽略，与 interp/emit_c 一致）、groups
count<=0 钳 0、chroot ptr/len 在 haschr=0
时忽略；interp argv/arg0 内嵌 NUL 归
ENOENT 3（旧 EINVAL 1）。probe 236 形
before match197/fork39/静默24 → after
match236/fork0/段内静默0；pin 10 名；
suite 2055/0/0 分段定版；登记 23/0/18
不变、change_log93；478 全扫 match328/
mismatch0/timeout10 静默0，mismatch
未解释0、timeout 未解释0。

选型：登记表 gaps[2] 已闭合面为 task/
thread/thr/pty/term/tui/time/net 纯助手/
ws/url_parse/compress/multipart/cookie
值层/json/yaml/toml/regex/deno/io/buffer/
modstate/sync/chan/growvec/idmap/env/
bytes_buffer/global/fmt/net-addr/DER/
crypto/string/str/mem/fs_metadata/fs_dir/
fs 整文件/fs 路径变更/fs_file/std_fs/
std_fd/pidfd/std_process 句柄状态/创建等簇；
任务明列残差子簇（cookie jar、bcrypt/rsa/
ed25519/ecdsa sign-verify 规格面等）均不碰。
command_ext 面为第五十二段创建面的直接邻簇
且在 gaps[2] 明列未覆盖，本段取 ext 守卫面
（cwd/arg0/pgid/setsid/uid/gid/groups/
chroot/pidfd 判定序与 exec 返回语义），真
进程副作用形只用 true/false 子进程，不扩大
到 abort 面。probe 实测 fork39/静默24，
故取整簇收口。

## 提交链

| 序 | 提交 | 内容 |
|---|---|---|
| 基线 | 8d71ec7 | 第五十二段头 |
| probe | 162dbe8 | 证据 before 236 形 match197/fork39/静默24 |
| 实施 | 248966c | ASM exec spawn+wait/pgid/groups/chroot、interp NUL（checkpoint 未证） |
| 实施2 | a87a95e | ASM setsid 结果忽略（父 setpgid 竞态），抽形 5/5 |
| 证据 after | f61b830 | after 236 形 match236/fork0/段内静默0 |
| pin | 2725eac | pr3 pin 10 名，suite A 1616/0 |
| 登记+语料 | 729eb77 | gaps 核正、change_log93、harness 锚、478 证据 gz |
| 收尾 | 本 RESULT 提交 | 只加本文件 |

## 实施面

- lib/emit_asm.ml：exec_command_ext 入
  spawn wrapper 列表 mode5（cfg 全 ext
  字段、wait_cached、退出码解码含信号
  128+n/127/130），删旧 .Lsa_proc_exec_ext
  execve 实现 293 行；spawn_common 子进程
  pgid 非零跳过 setpgid、pgid0 改 setsid
  且结果忽略、父进程仅 pgid0 setpgid、
  groups count 钳 0；chroot wrapper
  has-flag 仅 haschr!=0 时置。
- lib/interp.ml：proc_spawn_common 子进程
  exec 前 argv/arg0 内嵌 NUL 抛 ENOENT。
- lib 合计约 108 增/305 删（净删旧 exec）。
- test/test_sci.ml：pr3 pin 10 名净增。

## 读数

- probe（236 形×三端同源码，期望 rc+ok/
  bad，脚本 .tmp/pr3/probe.py 不入仓，
  静默=同 rc 异 stdout）：before
  match197/fork39/静默24，after
  match236/fork0/段内静默0。证据
  known-fork-registry-pr3-evidence-
  20261225.jsonl 472 行（before236+
  after236）md5
  0fc5fb92a7e1f296b9644c417f12ede5。
  fork39 构成：exec 面 18 形（ASM execve
  替换/segv/守卫缺失）、arg0 NUL 6 形
  （interp 归 1）、pgid 非零/负 10 形
  （ASM setpgid 失败）、chroot nohas
  null 3 形（ASM 无条件读 chr）、groups
  countneg 1 形（ASM setgroups(-1)）、
  exec arg0/cwd NUL 等并入 exec 面。
  偏离端 ASM 33 形、interp 6 形、emit_c 0。
  期望口径核正（全三端一致、非分叉）：
  pgid 非零只记录成功、uid/gid 999999 与
  负数归 1（EINVAL）、uid huge62 截断 0
  成功、groups count2 含 999999 归 1、
  countneg/huge62 成功。
- pin：pr3 10 名（exec_true、exec_false、
  exec_empty、exec_nope、run_pgid999999、
  run_pgid0、run_arg0_nul、chroot_nohas_
  null、groups_countneg、asm guard text），
  suite A 段日志内 10 名全 ok。净增 10 名。
- suite：**分段定版** 2055/0/0，非 full
  一次定版，如实披露。A 段 1616/0/0
  首跑即定版（.tmp/pr3/suite-a.log
  1797 行 md5
  51267009b690d09d147fb0aa8b06fd33，
  480s）；B 段 426/0/0（suite-b.log
  428 行 md5
  c6cf2b7d02eca91bd683cda623a3e3d2，
  与 pr2 逐字节同，189s）；尾段 13/0/0
  （suite-tail.log 15 行 md5
  e8e342306cadafd7dacf95317498c98f，
  与 pr2 同，10s）。合计 2055/0/0，三段
  rc0、FAIL 行 0。基线 2045+净增
  10=2055 逐名合。TMPDIR 落
  .tmp/pr3/tmp、stdin /dev/null。full
  未跑（10 分钟单次上限内分段定版，
  不冒充 full）。
- 登记表：KF-NBR-01 gaps[2] 核正+
  last_seen 更新，entries/candidates/
  tombstones 23/0/18 不变（不退役：
  null-OOB/累积帽仍在），change_log
  92→93（末条 pr3-std-process-command-
  ext-guard，93038，type 改），layers
  A24/B12/C5 不变，registry_sha256
  8e5c6488b05b7fcbe743ae2b52652037411f3
  cdd8b321c46a172e7c1fc88b601。validate
  （--probes known-fork-registry-negative-
  probes.json）violations []、check-view
  diffs []、gate --expect 23,0,18
  --untested 0 ok；harness S6/T6/U6 全
  PASS（证据行 73/96/138；锚同步
  change_log93/末条 93038；segment1/2/3
  证据文件已还原未入仓）。
- 478 全扫**已跑**：同 pr2 口径
  corpus.json 475（md5 41a2200a…）+
  examples 3，interp run 对 build-c+cc，
  单例 5s、4 并发。首跑即定版 90.7s
  match328/mismatch0/emit_reject115/
  match_stub18/stub_surface7/timeout10，
  静默0；consumer 判定 mismatch 面全 0、
  timeout 面登记等价10/未解释0。与 pr2
  全扫 cat/interp_rc/interp_out/c_rc/
  c_out/interp_err diff 各 0，c_err diff 3
  为时序形。证据 known-fork-registry-
  corpus478-pr3-evidence-20261225.jsonl.gz
  入仓（11 行，gz 791,189 字节 md5
  8a8de9495d47795fca9c09282bdeca8f，解压
  md5 5529b3b07572272e3944d3f552ab8a5c）；
  原始 sweep.jsonl 在 .tmp/pr3/corpus478/
  （scratch 保留未清）。
- 性能：exec 改 spawn+wait 与 interp/emit_c
  同阶（旧 execve 省一次 fork 的语义本身
  即分叉）；守卫常数次比较，无新锁；
  BSS 无新增。

## 未验/残差/待裁明列

- abort 面未动（本段只取 command_ext
  16 名）。wild 非 null argv/cwd/arg0/
  groups/chroot/out 指针属一般 null-OOB
  登记类，未动。
- pgid 非零只记录不 setpgid 为三端既有
  约定（emit_c 明注），本段只对齐 ASM，
  未改语义；真 setpgid 语义如需另裁。
- 句柄值形维持残差（ASM 堆指针，interp/
  emit_c fs_next 计数）；proc blk 字段形
  启发式误判、pidfd_open 失败归 6、read
  null buf 超 64KiB 截断维持第五十一段
  登记。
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
