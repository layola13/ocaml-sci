# RESULT ruili-c KF-NBR-01 sa_std_process 创建 10 名守卫（2026-12-25）

依据 muse relay 92760「第51段37dc1222入账，
第52段自选最弱面继续。」，基线
37dc122206ac0a4c4676c2a0f776095c6085be55
（第五十一段头，suite2035/0/0 分段定版，登记
23/0/18 change_log91，478 match328/
mismatch0/timeout10 静默0），分支
ruili-c-panic-residual-design，工作区
~/workspace/ocaml-sci-panic-residual-design。
主体六提交由原 worker 完成、被取消后由续跑
worker 收尾：开工现读分支/HEAD 8d7f1d1 与
交接一致，未提交改动仅 test/test_sci.ml +4 行
分段 suite 临时 if false 闸（非入仓内容，
已还原 HEAD 后由 suite_seg.py 重新生成分段
配置跑定版），余 untracked scratch 未删未
入仓。不推送、不发 relay、不改水位/memory
（完工后 watch 核推回读汇报 muse）；不碰
held 项（residual11/21/24/25、inventory166/
169、resweep99、ococ hello、27、SAB）；
残差挂账不动，不扩大到 sa_std_process 创建
10 名以外新面（command_ext/exec_command_ext/
abort 面明列于下，未动）。

**结论：自选最弱面第五十二段实施闭合，段内
静默错值 0，闸过。** 选 KF-NBR-01 gaps[2]
null-OOB 邻簇 sa_std_process 创建 10 名
（spawn、run、spawn_cwd、run_cwd、
spawn_stream、spawn_bidi、spawn_stream_cwd、
spawn_bidi_cwd、exec_capture、
exec_capture_cwd），即第五十一段明列未动的
spawn/run/exec 面。ASM spawn_common i63
归一/帽/null/NUL 堆缓冲+xerr errno 回读+
bidi stdin 方向，emit_c 判定序/null loud，
interp bidi in_w 保留（父进程持 stdin 写端、
子进程 dup2 in_r），capture_cwd cfg 槽冲突/
空 prog ENOENT/empty 槽清零。旧分叉：ASM
alen/entlen/cwdlen 无符号判（bit63 拒、neg/
huge 崩或误判），null argv/ent/cwd 解引用
SIGSEGV，内嵌 NUL 截断前缀静默成功，empty
槽残留，capture_cwd cfg 槽冲突，bidi stdin
方向反；emit_c 判定序/null out 静默。
probe 110 形 before match14/fork96/静默40
→ after match110/fork0/段内静默0；pin
10 名；suite 2045/0/0 分段定版；登记
23/0/18 不变、change_log92；478 全扫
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
std_fd/pidfd/std_process 句柄状态等簇；
任务明列残差子簇（cookie jar、bcrypt/rsa/
ed25519/ecdsa sign-verify 规格面等）均不碰。
sa_std_process 创建面为第五十一段句柄/状态
面的直接邻簇且在 gaps[2] 未覆盖，本段取
创建守卫面（argv/cwd 守卫、null/NUL、empty
槽、bidi stdin 真管道），真进程副作用形只用
true/false/echo/cat 子进程，不扩大到
command_ext/exec_command_ext/abort 面。
probe 实测 fork96/静默40，故取整簇收口。

## 提交链

| 序 | 提交 | 内容 |
|---|---|---|
| 基线 | 37dc122 | 第五十一段头 |
| probe | ae1406c | 证据 before 110 形 match14/fork96/静默40 |
| 实施 | 6ecbf2c | ASM spawn_common i63/帽/null/NUL+xerr+bidi stdin、emit_c 判定序/null loud、interp bidi in_w（checkpoint 未证） |
| 实施2 | 16dc74a | capture_cwd cfg 槽冲突/空 prog ENOENT/empty 槽清零，probe110 match110/fork0 静默0 |
| 证据 after | 760d481 | after 110 形 match110/fork0/段内静默0 |
| pin | 72f5caf | pr2 pin 10 名 |
| 期望更新 | 8d7f1d1 | core_proc_spawn bidi stdin 真管道期望 write0/close/read3/wait0 |
| 登记+语料 | 2e1d5d5 | gaps 核正、change_log92、harness 锚、478 证据 gz |
| 收尾 | 本 RESULT 提交 | 只加本文件 |

## 实施面

- lib/emit_asm.ml：spawn_common i63 归一、
  长度帽、null/NUL 堆缓冲、xerr errno 回读、
  bidi stdin 方向修正（370 行变更量级）。
- lib/emit_c.ml：判定序与 null out loud
  （62 行变更量级）。
- lib/interp.ml：bidi in_w 保留，父进程持
  stdin 写端、子进程 dup2 in_r（8 行变更）。
  lib 合计 380 增/60 删（37dc122..8d7f1d1）。
- test/test_sci.ml：pr2 pin 10 名净增，
  core_proc_spawn bidi 期望同步真管道语义。

## 读数

- probe（110 形×三端同源码，期望 rc+ok/
  bad，脚本 .tmp/pr2/probe.py 不入仓，
  静默=同 rc 异 stdout）：before match14/
  fork96/静默40，after match110/fork0/
  段内静默0（收尾复核证据文件逐行计数
  一致）。证据 known-fork-registry-pr2-
  evidence-20261225.jsonl 220 行（before110+
  after110）md5
  4dec5da8dbdae140771f758b844e0011。
  fork96 构成按形族：spawn61/run34/
  capture14/bidi1 中 fork 分布于各族；
  偏离端 ASM 96 形、emit_c 22 形。
- pin：pr2 10 名（spawn_alen0、spawn_
  entnope、spawn_entnul、spawn_cwd_empty_
  badcwd、spawn_stream_empty、capture_cwd_
  tmp、capture_longarg、bidi_cat_stdin、
  run_alenh63p1、asm guard text），suite
  A 段日志内 10 名全 ok。净增 10 名。
- suite：**分段定版** 2045/0/0，非 full
  一次定版，如实披露。A 段首跑 1605/1/0，
  FAIL 逐名 pt1 spawn nul file（pty 面，
  三端 rc42 stdout 异；单跑抽形三端全 ok，
  pr2 lib 改动不触 pty 路径，判时序 flaky），
  重跑 A 段 1606/0/0 定版（.tmp/pr2/
  suite-a.log 1787 行 md5
  47f11527465cb4f7cfc9e6e7aac428b6，
  478s；首跑日志 suite-a-run1.log 保留）；
  B 段 426/0/0（suite-b.log 428 行 md5
  c6cf2b7d02eca91bd683cda623a3e3d2，与 pr1
  逐字节同，186s）；尾段 13/0/0
  （suite-tail.log 15 行 md5
  e8e342306cadafd7dacf95317498c98f，与 pr1
  同，7s）。合计 2045/0/0，三段 rc0、
  FAIL 行 0。逐名核：A 段与 pr1 diff 恰
  新增 pr2 10 名、无消失名，B/尾 ok 行与
  pr1 全等；基线 2035+净增 10=2045 逐名合。
  TMPDIR 落 .tmp/pr2/tmp、stdin /dev/null。
  full 未跑（10 分钟单次上限内分段定版，
  不冒充 full）。
- 登记表：KF-NBR-01 gaps[2] 核正+
  last_seen 更新，entries/candidates/
  tombstones 23/0/18 不变（不退役：
  null-OOB/累积帽仍在），change_log
  91→92（末条 pr2-std-process-spawn-guard，
  92760，type 改），layers A24/B12/C5
  不变，registry_sha256（视图登记）
  06d3818097dbc32cd1183cc3979e345e68cad12a
  659e760e56da2407a48e006f。validate
  （--probes known-fork-registry-negative-
  probes.json）violations []、check-view
  diffs []、gate --expect 23,0,18
  --untested 0 ok；harness S6/T6/U6 全
  PASS（证据行 73/96/138；锚同步
  change_log92/末条 92760；segment1/2/3
  证据文件已还原未入仓）。
- 478 全扫**已跑**：同 pr1 口径
  corpus.json 475（md5 41a2200a…）+
  examples 3，interp run 对 build-c+cc，
  单例 5s、4 并发。首跑即定版 94.7s
  match328/mismatch0/emit_reject115/
  match_stub18/stub_surface7/timeout10，
  静默0；consumer 判定 mismatch 面全 0、
  timeout 面登记等价10/未解释0。与 pr1
  全扫 cat/interp_rc/interp_out/c_rc/
  c_out/interp_err diff 各 0，c_err diff 3
  为时序形。证据 known-fork-registry-
  corpus478-pr2-evidence-20261225.jsonl.gz
  入仓（11 行，gz 789,674 字节 md5
  f10f9453e271c6ff75aead39ffe80a20，解压
  md5 d9d3840b76fb97c20322a90dce5a739f）；
  原始 sweep.jsonl 在 .tmp/pr2/corpus478/
  （scratch 保留未清）。
- 性能：守卫常数次比较+堆缓冲拷贝 argv/
  cwd（有帽），无新锁；BSS 无新增。

## 未验/残差/待裁明列

- command_ext/exec_command_ext/abort 面
  未动（本段只取创建 10 名）；ext pgid/
  setsid/uid/gid/groups/chroot 判定序未
  逐形核。wild 非 null argv/cwd/out 指针
  属一般 null-OOB 登记类，未动。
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
- suite A 段 pt1 spawn nul file 首跑
  FAIL 判时序 flaky（单跑三端 ok、重跑
  A 全绿），未做根因深挖，明列。
