# RESULT ruili-c KF-NBR-01 sa_std_fd/pidfd 13 名守卫（2026-12-25）

依据 muse relay 92426「第49段入账，第50段
自选最弱面开工。」，基线
a1c4e477a0a90b381b357d2ef6dc6a29b633a880
（第四十九段头，suite2015/0/0 分段定版，登记
23/0/18 change_log89，478 match328/
mismatch0/timeout10 静默0），分支
ruili-c-panic-residual-design，工作区
~/workspace/ocaml-sci-panic-residual-design。
原 worker 被取消时主体近完未推送，续跑 worker
开工现读 HEAD cf10cab、六提交链与未提交登记
改动（known-fork-registry.json/.md、
tools/known_fork_registry_harness.py）与交接
一致后收尾：登记+语料提交、suite 分段复跑
定版、478 证据 gz 补齐、本 RESULT。
不推送、不发 relay、不改水位/memory（完工后
watch 核推回读汇报 muse）；不碰 held 项
（residual11/21/24/25、inventory166/169、
resweep99、ococ hello、27、SAB）；残差挂账
不动，不扩大到 sa_std_fd/pidfd 13 名以外
新面（ff1 句柄表注册/into 墓碑连带明列于下）。

**结论：自选最弱面第五十段实施闭合，段内
静默错值 0，闸过。** 选 KF-NBR-01 gaps[2]
null-OOB 邻簇 sa_std_fd 7 名（dup_raw、
from_raw、into_raw、close_raw、is_terminal、
as_raw、dup）+ sa_std_pidfd 6 名（kill、
send_signal、wait、wait_raw、try_wait、
try_wait_raw）。方向以 interp 为准：ASM fd
臂经 ff1 1024 条句柄表（dup/dup_raw/from_raw
注册返 fd+1000000、into_raw 墓碑失效、
unknown/小/stdio 句柄返 2、is_terminal miss
返 2 且槽不动），句柄/fd i63 归一（bit63+live
命中），raw fd 符号按 i63 判而 syscall edi
截断镜像 interp Unix stub/emit_c (int)
（2p31 截断形、big32+live 不关活 fd），null
out 响亮 store rc1（is_terminal miss 不存）；
pidfd/proc blk 先堆界校验后才解引用（pidfd
magic/proc 字段形，伪造描述符区 2000000
miss 返 2 不 SIGSEGV），dup_raw/from_raw
对 pidfd/proc blk 铸新 pidfd blk，as_raw/
into_raw 对 pidfd blk 返 proc blk，pidfd
miss 返 2 槽不动，wait/try_wait null
out/ready 归 6（interp catch-all），kill
ESRCH 归 6，负信号常量 -1..-19 映射 OCaml
Sys；emit_c null out 改响亮、wait/try null
归 6、负信号映射同判。旧分叉：ASM fd 臂
接受 1..3 stdio 与 unknown raw fd、描述符
区解引用 SIGSEGV、dup/from_raw 不注册、
into 不失效、is_terminal miss 返 0、raw fd
按 edi 判符号、null out SIGSEGV，pidfd 臂
描述符窗解引用、miss 轮询 raw fd（wait
miss 返 0 清槽、neg 挂）、kill 吞 ESRCH
返 0；emit_c null out 静默跳过、wait/try
null 静默。probe 158 形 before match49/
fork109/静默80 → after match157/fork1/
段内静默0（fork1 为登记残差 close-stdout
后 print 形，非静默，见下）；pin 10 名；
suite 2025/0/0 分段定版；登记 23/0/18
不变、change_log90；478 全扫 match328/
mismatch0/timeout10 静默0，mismatch
未解释0、timeout 未解释0。

选型：登记表 gaps[2] 已闭合面为 task/
thread/thr/pty/term/tui/time/net 纯助手/
ws/url_parse/compress/multipart/cookie
值层/json/yaml/toml/regex/deno/io/buffer/
modstate/sync/chan/growvec/idmap/env/
bytes_buffer/global/fmt/net-addr/DER/
crypto/string/str/mem/fs_metadata/fs_dir/
fs 整文件/fs 路径变更/fs_file/std_fs 等簇；
任务明列残差子簇（cookie jar、bcrypt/
rsa/ed25519/ecdsa sign-verify 规格面等）
均不碰。sa_std_fd/pidfd 为 sf1 RESULT
明列避开的真 fd 副作用面，本段取其守卫面
（句柄 miss/伪造描述符/null out/信号映射），
真进程副作用形只用 sleep/true 子进程与
/dev/null 活句柄，不扩大。sa_fs_watch 为
stub 面（恒返 8）、sa_fs_chroot/fchown 为
进程副作用面、sa_math 为 f64 末位面、
keyring 依赖 libsecret 环境、sa_ts/
sa_mysql/sa_pg emit_c 为 ruled weak stub
面，均避开。probe 实测 fork109/静默80，
故取整簇收口。

## 提交链

| 序 | 提交 | 内容 |
|---|---|---|
| 基线 | a1c4e47 | 第四十九段头 |
| probe | 02dc9f9 | 证据 before 158 形 match49/fork109/静默80 |
| 实施 | b940063 | sa_std_fd 7 名守卫 ff1 注册/into 失效/i63/null out 响亮/pidfd-proc blk 堆界校验（checkpoint 未证） |
| 实施 | b0109b3 | sa_std_pidfd 6 名守卫+emit_c null out 响亮（checkpoint 未证） |
| 实施2 | 3355ada | 恢复 process 臂误删/pidfd blk 校验/into 墓碑/负信号常量映射/wait-try null 归 6 |
| 证据 after | 9e1c625 | after 158 形 match157/fork1/段内静默0 |
| pin | cf10cab | fd1 pin 10 名（抽块单跑 10/10） |
| 登记+语料 | b109603 | gaps 核正、change_log90、harness 锚、478 证据 gz |
| 收尾 | 本 RESULT 提交 | 只加本文件 |

## 实施面

- lib/emit_asm.ml：fd 七名经 ff1 句柄表
  lookup/register（dup/dup_raw/from_raw
  注册、into_raw 墓碑、close_raw 表命中
  失效、unknown/小/stdio 返 2），句柄/fd
  i63，raw fd i63 符号判+edi 截断，
  is_terminal miss 返 2 槽不动，null out
  loud store rc1；pidfd 六名 blk 堆界
  校验（magic/proc 字段形）后解引用，
  miss 返 2 槽不动，dup_raw/from_raw 铸
  新 pidfd blk，as_raw/into_raw 返 proc
  blk，wait/try null 归 6，kill ESRCH
  归 6，负信号 -1..-19 常量映射。
- lib/emit_c.ml：null out 响亮 store、
  wait/try_wait null out/ready 归 6、
  负信号映射同 ASM。方向基准 interp
  无改。lib 合计 emit_asm 619 行变更、
  emit_c 31 行变更（a1c4e47..cf10cab）。

## 读数

- probe（158 形×三端同源码，期望 rc+ok/
  bad，脚本 .tmp/fd1/probe.py 不入仓，
  静默=同 rc 异 stdout）：before
  match49/fork109/静默80，after
  match157/fork1/段内静默0。证据
  known-fork-registry-fd1-evidence-
  20261225.jsonl 316 行（before158+
  after158）md5
  19ebde2ea2ad96dbfeb31acbd5c2522a。
  fork109 构成：pidfd_wait13、null_out
  12、pidfd_try12、term_miss11、dup_miss
  10、into_miss10、as_raw8、from_raw7、
  close_raw4、fd_dup4、dup_raw3、其余
  11（into_live/pidfd_kill/fd_into/
  fd_term/fd_from 各2、dup_after/
  term_after/pidfd_send0/pidfd_send/
  fd_as 各1）；偏离端 ASM 109 形、
  emit_c 13 形。after 唯一 fork
  p076_from_raw_big32_1：from_raw
  (2^32+1) 截断 fd1 后 print，interp
  响亮 Bad file descriptor rc1，ASM/
  emit_c rc42，非静默，登记残差
  （close-stdout print 形）。
- pin：fd1 10 名（as_raw forged
  descriptor、as_raw live bit63、
  dup_raw 2p31 trunc、from_raw 9999
  register、into live devnull、term miss
  null out、pidfd wait miss slot、pidfd
  wait true、pidfd send neg sig、asm
  guard text），抽块单跑 10/10
  （cf10cab 提交口径），suite A 段日志
  内 10 名全 ok。净增 10 名。
- suite：**分段定版** 2025/0/0，非 full
  一次定版，如实披露。续跑复跑定版：
  A 段 1586/0/0（.tmp/fd1/suite-a2.log
  1767 行 md5 dbe70ab8ffad4c99e75dd27
  a13c5672e，7m38s）、B 段 426/0/0
  （suite-b2.log 428 行 md5
  c6cf2b7d02eca91bd683cda623a3e3d2，
  与 sf1 同，3m01s）、尾段 13/0/0
  （suite-tail2.log 15 行 md5
  e8e342306cadafd7dacf95317498c98f，
  与 sf1 同，5s），合计 2025/0/0，
  三段 rc0、FAIL 行 0。逐名核：三段
  ok 行与原 worker 日志同序全等、日志
  md5 逐字节同；A 段与 sf1 diff 恰新增
  fd1 10 名、无消失名，基线 2015+净增
  10=2025 逐名合。TMPDIR 落
  .tmp/fd1/tmp、stdin /dev/null。full
  未跑（10 分钟单次上限内分段定版，
  不冒充 full）。
- 登记表：KF-NBR-01 gaps[2] 核正+
  last_seen 更新，entries/candidates/
  tombstones 23/0/18 不变（不退役：
  null-OOB/累积帽仍在），change_log
  89→90（末条 fd1-std-fd-pidfd-guard，
  92426，type 改），layers A24/B12/C5
  不变，registry_sha256（视图登记）
  e8b1eb790ab9f722c92bb2d24080021afa83
  d2dfa41fc5e737270d270c0f304d。
  validate（--probes known-fork-
  registry-negative-probes.json）
  violations []、check-view diffs []、
  gate --expect 23,0,18 --untested 0
  ok；harness S6/T6/U6 全 PASS（续跑
  复跑 rc0，证据行 73/96/138；锚同步
  change_log90/末条 92426；segment1/2/3
  证据文件已还原未入仓）。
- 478 全扫**已跑**：同 sf1 口径
  corpus.json 475（md5 41a2200a…）+
  examples 3，interp run 对 build-c+cc，
  单例 5s、4 并发。首跑即定版 94.4s
  match328/mismatch0/emit_reject115/
  match_stub18/stub_surface7/timeout10，
  静默0；consumer 判定 mismatch 面
  全 0、timeout 面登记等价10/未解释0。
  与 sf1 全扫 cat/interp_rc/interp_out/
  c_rc/c_out/interp_err diff 各 0，
  c_err diff 3 为 server_src 弱 stub
  文时序形。证据 known-fork-registry-
  corpus478-fd1-evidence-20261225.
  jsonl.gz 入仓（11 行，gz 835,181
  字节 md5 ffe193e76b3e474a82e728157f
  398b24，解压 md5
  996c082fe8f5bd0e599e7719204d6bc7）；
  原始 sweep.jsonl 在 .tmp/fd1/
  corpus478/（scratch 保留未清）。
- 性能：守卫常数次比较+句柄表 O(1)
  槽查、blk 堆界常数校验，无整串拷贝
  新增、无新锁；BSS 无新增（复用 ff1
  句柄表）。

## 未验/残差/待裁明列

- after fork1 登记残差：close-stdout
  后 print 形（from_raw 2^32+1 截断
  fd1），interp 响亮 Bad file
  descriptor rc1，ASM/emit_c 静默
  rc42，非静默维持登记。负信号 -20
  以下映射未逐形核；proc blk 字段形
  启发式误判维持登记。
- ASM 1024 条表帽：fd 差 1024 的两活
  句柄覆槽、close 后 fd 复用身份同值
  命中新句柄；伪造编码活 fd（非本族
  分配的 fd+1000000）经回退命中，
  interp/emit_c miss，维持残差。句柄
  值形：ASM fd+1000000/描述符指针，
  interp/emit_c fs_next 计数，跨
  producer 句柄编号交错维持残差。
- wild 非 null out/blk 指针属一般
  null-OOB 登记类，未动。pidfd 真
  进程信号副作用形只验 sleep/true
  子进程与 miss/neg 信号判定序，
  SIGKILL 真杀形未入 probe（副作用
  面）。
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
