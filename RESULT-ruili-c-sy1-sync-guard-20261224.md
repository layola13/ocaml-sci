# RESULT ruili-c KF-NBR-01 sa_sync 守卫（2026-12-24）

依据 muse relay 89311「第二十一段入账
41270da9。第二十二段自选最弱面即开工。」
基线 41270da95dc2b57fb54c569cacdda4075ebef9e3
（第二十一段头，suite1735/0/0，登记
23/0/18 change_log61，478 match328/
mismatch0/timeout10/静默0），分支
ruili-c-panic-residual-design，工作区
~/workspace/ocaml-sci-panic-residual-design。
开工现读 HEAD/分支与基线一致、tracked 干净
（既有 untracked scratch 不入仓不删），
磁盘 110G。不推送、不发 relay、不改水位
（完工后 watch 核推回读汇报 muse）；不碰
held 项（residual11/21/24/25、
inventory166/169、resweep99、ococ hello、
27、SAB）；残差挂账不动（一般 null/OOB、
bcrypt/rsa sign-verify-oaep、ed25519/ecdsa
sign-verify 规格面、heap 超帽 panic107、
40M arena、超帽 fork2、calloc、i63 一般形）。

**结论：自选最弱面第二十二段实施闭合，段内
静默错值 0，闸过。** 选 KF-NBR-01 gaps[2]
null-OOB 邻簇 sa_sync 十六名
（mutex_new/lock/unlock/try_lock、
waitgroup_new/add/done/wait、rwlock_new/
rlock/runlock/lock/unlock、once_new/
once_do、destroy）。方向以 interp 为准：
句柄基 100000 四 kind 顺序分配；unknown/
0/负/2^62/bit63 句柄 i63 归一后 mutex
lock/unlock/try_lock 与 waitgroup add
自创（waitgroup done/wait unknown 无操作
返 0），rwlock 四名/once_do unknown 返 3
不调回调，destroy 0 返 1、unknown 返 3
且清四 kind，once_do 已 done 返 0 不调、
null entry 先标 done 返 2、unknown null
entry 返 3，new 替换 unknown 自创同 kind
状态，null out 槽（new 四名/try_lock）
响亮 error[Runtime]: store to non-pointer
rc1。旧分叉：ASM 64 槽别名 (h-1)&63/句柄
自 1/unknown rwlock/once/destroy 静默
返 0（once unknown 还调回调）、mutex_new/
waitgroup_new 不清别名槽，emit_c null
静默跳过与 new 保留自创状态，ASM null
SIGSEGV。probe 64 形 before match19/
fork45/静默36 → after match64/fork0/段内
静默0；pin 10 名；full suite 1745/0/0；
登记 23/0/18 不变、change_log62；478
全扫 match328/mismatch0/timeout10 未解释0
（flaky 披露见下）。

选型排除（现读登记表 23/0/18 后）：
KF-DIR-05 held 随166；KF-LDN-01/02
writev/sendmsg 待实施批；KF-SIG-01 SIGPIPE
翻向无裁定；KF-NBR-04/05 shapes 陈旧纯证据；
PAN/TMO 登记等价与 flaky 无真推进面；
KF-TLS-01 残差待裁；bcrypt/rsa
sign-verify-oaep/ed25519-ecdsa sign-verify
规格面残差挂账。前段已覆盖 mem_copy/
null helpers/unicode/malloc/sa_str/
sa_string 检索+产出/crypto hash+余簇/
DER/net 地址/sa_fmt/sa_global/
sa_bytes_buffer/sa_env/sa_idmap/sa_idset/
sa_growvec/sa_chan；sa_sync 十六名为未覆盖
的句柄表邻簇（与 sa_chan 同为 64 槽别名
旧形），方向已锁可真推进；一般 null-OOB
与累积超帽维持登记。

## 提交链

| 序 | 提交 | 内容 |
|---|---|---|
| 基线 | 41270da | 第二十一段头 |
| probe | 9029ea2 | 证据 before，64 形 match19/fork45/静默36 |
| 实施 | a19e5d7 | ASM 真表/emit_c null 响亮+new 清状态，after 64/64 静默0，证据补 128 行 |
| pin | 49b4797 | sy1 pin 10 名，抽块单跑 10/10 |
| 登记+语料 | 48f5c7a | gaps 核正、change_log62、harness 锚、478 证据 gz |
| 收尾 | 本 RESULT 提交 | 只加本文件 |

## 实施面

- lib/emit_asm.ml：sa_sync 改真表——4096
  entry（h/mask/mutex/rwlock/once/wg/
  alive，kind mask mutex1/rwlock2/once4/
  waitgroup8）按全宽 i63 句柄线性查、
  句柄计数基 100000（sa_sync_next 初值
  0→100000）；十六名入口 i63 归一、
  unknown 自创/返 3、destroy 0 返 1/
  unknown 返 3 清四 kind、once null entry
  标 done 返 2、null out 响亮文一条
  （.Lsy_loud_store）；旧四张 512B 别名
  数组删，bss 净增约 254KiB（tab
  256KiB−旧 2KiB）。
- lib/emit_c.ml：sync_new 清自创同 kind
  状态 + null out 响亮、mutex_try_lock
  null out 响亮（顺序镜像 interp：先改
  状态后响亮）；sync 五名（new 四名+
  try_lock）入 store_out 选取表拉 guard
  base chunk。
- lib/interp.ml：未动（方向真值）。

## 读数

- probe（64 形×三端同源码，期望 rc+slot/
  cell 字节，脚本 .tmp/sy1/probe.py 不入仓，
  静默=同 rc 异 stdout，单形 8s 上限）：
  before match19/fork45/静默36——静默36
  为 ASM 句柄基差（四 kind 顺序句柄）、
  unknown rwlock/once/destroy 返 0、65/
  130 别名覆盖、destroy 后/cross-kind
  状态串扰、emit_c new 保留自创状态
  （p42/p43）；fork 非静默9（null out
  七形 interp 响亮对 ASM SIGSEGV 对
  emit_c 静默跳过 + once null entry 两形
  ASM call 0 SIGSEGV）。after match64/
  fork0/段内静默0。证据
  known-fork-registry-sy1-evidence-
  20261224.jsonl 128 行（before64+
  after64）md5 d92b6d5fe378ae6279c74d21
  eb3a2980。
- pin：sy1 10 名（四 kind 句柄、65 mutex
  别名、unknown rwlock/once、bit63 句柄、
  destroy 后 rwlock、跨 kind、new 替换
  unknown、once null entry、ASM 守卫
  文本锁），抽块单独编译跑 10/10
  （.tmp/sy1/pin_only），suite 日志内
  10 名全 ok。净增 10 名。Runtime 响亮形
  由 probe 三端同文覆盖（try4_all 不收
  Runtime 形，循前段先例不入 pin）。
- full suite：一跑日志 .tmp/sy1/suite.log
  1926 行 md5 b38a9d9c5796955e17149c215
  2147ddc，尾行原文 `1745 passed; 0
  failed; 0 skipped`，rc0，541.7s <10
  分钟，FAIL 逐名 0。基线 1735+净增
  10=1745 逐名合。TMPDIR 落
  .tmp/sy1/tmp。无 flaky FAIL。
- 登记表：KF-NBR-01 gaps[2] 核正+
  last_seen 更新，entries/candidates/
  tombstones 23/0/18 不变（不退役：
  null-OOB/累积帽仍在），change_log
  61→62（末条 sy1-sync-guard，89311，
  type 改），layers A24/B12/C5 不变，
  registry_sha256（视图登记）
  12e31837c046fd5c5a5720eace07b2ea6389
  ba2dbc1c38fb110853039776c6c1。
  validate（--probes known-fork-registry-
  negative-probes.json）violations []、
  check-view diffs []、gate --expect
  23,0,18 --untested 0 ok；harness
  S6/T6/U6 全 PASS（证据行 73/104/138；
  锚同步 change_log62/末条 89311；
  segment2/3 证据文件已还原未入仓）。
- 478 全扫**已跑**：同 ch1 口径
  corpus.json 475（md5 41a2200a…）+
  examples 3，interp run 对 build-c+cc，
  单例 5s、4 并发。定版跑 90.3s
  match328/mismatch0/emit_reject115/
  match_stub18/stub_surface7/timeout10，
  静默0；consumer 判定 mismatch 面全 0、
  timeout 面登记等价10/未解释0。timeout
  集与 ch1 全扫逐名同（10 哈希全等），
  cat/rc/stdout 逐名 diff 0（c_stderr
  diff 3 为 server_src weak-stub 重复文
  时序形）。语料 sa_sync 文本 0 处，守卫
  不触正常面。flaky 披露：首跑
  match327/timeout11，29755ec96b interp
  5s timeout（C 端 rc0）与 e4bc24474d
  rsakeygen C 端完成形致未解释2；第二跑
  定版登记等价10。证据 known-fork-
  registry-corpus478-sy1-evidence-
  20261224.jsonl.gz 入仓（11 行，gz
  787,517 字节 md5 91f2f0a38819549abdb
  9239fb72dc044，解压 md5 1c58ae685855
  e48e2870ce796c8e8717）；原始
  sweep.jsonl 在 .tmp/sy1/corpus478/
  （scratch 保留未清）。
- 性能：ASM find 线性扫 entry 表，正常
  sync 对象在表头命中；各名一次扫、无锁
  无分配。bss 净增约 254KiB。suite
  541.7s 对 ch1 532.4s，同量级无回退
  读数（净增 10 pin）。

## 未验/残差/待裁明列

- ASM 活表帽：4096 entry 满（且无 mask0
  可复用槽）后 new 仍发句柄但不建表
  （rwlock/once/destroy 返 3、mutex/wg
  自创失败静默丢）。interp/emit_c 无帽，
  活表帽残差登记未硬修，待裁。
- 跨族共享句柄计数：interp/emit_c
  next_handle 跨族共享，ASM sync 自有
  计数基 100000，混族分配时句柄精确值
  分叉，登记残差（同 sa_chan 形）。
- waitgroup 计数三端均不可观测（wait
  恒返 0），add delta i63 归一/下限钳
  已对齐但计数溢出形未验；rwlock 读
  计数同理只验存在性 rc。
- once wild 非 null entry：interp 返 2，
  emit_c/ASM 按地址调用，一般 wild ptr
  维持登记；null wild 非 null out 槽
  守卫仅 null 判，三端未齐。
- KF-NBR-01 其余邻面维持：一般
  null/OOB SIGSEGV（含 wild 非 null ptr）、
  bcrypt/rsa sign-verify-oaep/
  ed25519-ecdsa sign-verify 规格面、heap
  累积超帽 panic107、unicode 40M arena
  残差、RLIMIT_AS 代价，未动。超帽正数
  malloc/realloc fork2 维持登记待裁。
- 待裁维持：40M arena 扩容、calloc
  ASM 面、RSA>2048 客户端
  CertificateVerify ASM 响亮拒、
  KF-TLS-01 连绿销登记阈值 N，未动。
- KF-NBR-04/05 shapes 陈旧、KF-SIG-01
  SIGPIPE 继承分叉维持登记未动。
- 478 flaky：首跑 29755ec96b interp
  timeout 与 rsakeygen C 端完成形未解释2
  （见读数），未修（非本段面）。
