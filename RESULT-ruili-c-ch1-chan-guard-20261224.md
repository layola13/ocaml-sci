# RESULT ruili-c KF-NBR-01 sa_chan 守卫（2026-12-24）

依据 muse relay 89183「第二十段入账
e421c837 suite1725/0。下一段自选最弱面
即开工。」基线
e421c8371a236384378d19b461198582230fa25e
（第二十段头，suite1725/0/0，登记 23/0/18
change_log60，478 match328/mismatch0/
timeout10/静默0），分支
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

**结论：自选最弱面第二十一段实施闭合，段内
静默错值 0，闸过。** 选 KF-NBR-01 gaps[2]
null-OOB 邻簇 sa_chan 八名
（make/send/recv/len/cap/destroy/close/
select）。方向以 interp 为准：句柄基
100000 顺序分配，cap i63 归一只记不执法，
send 无界 FIFO 双字消息；unknown/0/负/
2^62/bit63 句柄 i63 归一后 send/recv/
select 自创队列（len 可读、cap 仍 3），
len/cap/destroy/close unknown 返 3 不写槽，
destroy/close 0 返 1；destroy 后自创，
close 后 send panic109、recv 排空、select
send 不查 closed；select count i63 归一
（负/2^62 走 default/blocked），op0 recv
其余 send，default out_index=-1 且
out_closed 不动，blocked 返 1073741824
两槽不动；null 槽响亮 error[Runtime]:
store to non-pointer rc1，null value/
cases/ops/slots 响亮 sa_chan_<名>: bad
pointer argument rc1（closed 先 panic109，
len/cap unknown null 槽仍返 3）；make
替换 unknown 自创队列并清 closed。旧分叉：
ASM 64 槽别名 (h-1)&63、64 消息环覆盖、
句柄自 1、unknown len 返 3、select count
无符号扫，emit_c null 静默跳过与 make
保留自创队列/closed，ASM null SIGSEGV。
probe 67 形 before match33/fork33/静默20
→ after match67/fork0/段内静默0；pin
10 名；full suite 1735/0/0；登记 23/0/18
不变、change_log61；478 全扫 match328/
mismatch0/timeout10 未解释0（flaky 披露
见下）。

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
sa_growvec；sa_chan 八名为未覆盖的句柄表
邻簇，方向已锁可真推进；一般 null-OOB 与
累积超帽维持登记。

## 提交链

| 序 | 提交 | 内容 |
|---|---|---|
| 基线 | e421c83 | 第二十段头 |
| probe | f8ce5df | PROBE+证据 before，66 形 match33/fork33/静默20（p67 make 替换形 before 行随实施提交补） |
| 实施 | 5fbe7b9 | ASM 真表/emit_c null 响亮，after 67/67 静默0，证据补 68 行 |
| pin | 8315653 | ch1 pin 10 名，抽块单跑 10/10 |
| 连带修 | 9e44528 | rsa_jwk 负 len 有符号守卫（suite 暴露，见下） |
| 登记+语料 | 403aa2c | gaps 核正、change_log61、harness 锚、478 证据 gz |
| 收尾 | 本 RESULT 提交 | 只加本文件 |

## 实施面

- lib/emit_asm.ml：sa_chan 改真表——4096
  entry（h/cap/len/head/tail/closed/
  has_cap/alive）按全宽 i63 句柄线性查、
  65536 消息 bump 池链表队列、句柄计数
  基 100000（sa_task_monitor 同表同计数，
  cap1 预置一消息）；八名入口 i63 归一、
  unknown 自创/返 3、null 响亮文三条
  （.Lch_loud_store/send/select）；select
  count 有符号判 + 超 DATA_MAX/16 blocked
  （镜像 emit_c 帽）；bss 净增约 2.3MiB。
  连带修 sa_rsa_jwk_to_spki 负 nlen/elen
  jz 改 jle（见读数 suite 段）。
- lib/emit_c.ml：chan 六名 null 响亮
  （make/recv/len/cap/select out 槽 store
  to non-pointer，send value 与 select
  cases/ops/slots bad pointer，顺序镜像
  interp：closed 先 panic109、recv 先 pop
  后响亮、len/cap unknown 先返 3）；make
  清自创队列与 closed；chan 名入
  store_out 选取表拉 guard base chunk。
- lib/interp.ml：未动（方向真值）。

## 读数

- probe（67 形×三端同源码，期望 rc+slot
  字节，脚本 .tmp/ch1/probe.py 不入仓，静默
  =同 rc 异 stdout，单形 8s 上限）：before
  match33/fork33/静默20——静默20 全为 ASM
  槽别名/环覆盖/句柄基差（句柄精确值、
  cap 2^62 未归一、65/70/200 消息环覆盖、
  65/130 chan 别名、unknown/0/负/2^62/
  bit63 自创队列 len 返 3、destroy 后自创、
  select count 负/2^62 无符号扫、select
  unknown 自创）；fork 非静默13（null 槽/
  value/cases/ops/slots interp 响亮对 ASM
  SIGSEGV 对 emit_c 静默跳过）+ p67 make
  替换形（interp ok 对 ASM bad 对 emit_c
  panic109）。after match67/fork0/段内
  静默0。证据 known-fork-registry-ch1-
  evidence-20261224.jsonl 134 行
  （before67+after67）md5
  3240bbdbab2e099eecd195133f5fdaa0。
- pin：ch1 10 名（句柄/cap/len、send70
  FIFO、65 chan、unknown send/len/cap、
  handle0 send、bit63 句柄、destroy 后
  send、select count 2^62、make 替换
  unknown、ASM 守卫文本锁），抽块单独
  编译跑 10/10（.tmp/ch1/pin_only），suite
  日志内 10 名全 ok。净增 10 名。panic/
  Runtime 响亮形由 probe 三端同文覆盖
  （try4_all 不收 Trap/Runtime 形，循
  前段先例不入 pin）。
- full suite：定版一跑日志
  .tmp/ch1/suite3.log 1916 行 md5
  0afaa75cdedf50bb63e27ff8a8ea59ec，尾行
  原文 `1735 passed; 0 failed; 0 skipped`，
  rc0，532.4s <10 分钟，FAIL 逐名 0。
  基线 1725+净增 10=1735 逐名合。
  TMPDIR 落 .tmp/ch1/tmp。flaky/连带披露：
  前两跑 1733/2 与 1734/1，FAIL 逐名
  emit_c core_http_client_sse（首跑，次跑
  ok，网络形 flaky）与 x1 rsa jwk cap neg
  len neg normal asm 139（两跑同，确定性）；
  定位为 sa_rsa_jwk_to_spki ASM 负 len
  无符号扫描内存找 '=' 字节、靠 bss 布局
  侥幸停下，本段 chan 表 bss 净增约
  2.3MiB 后扫出 bss 末尾 SIGSEGV（基线
  worktree 对照 ok、故障 RIP 在 scan
  循环、ptrace 证）；连带修 9e44528 负
  len 有符号守卫后 x1 单例 ok、定版
  suite 1735/0。
- 登记表：KF-NBR-01 gaps[2] 核正+
  last_seen 更新，entries/candidates/
  tombstones 23/0/18 不变（不退役：
  null-OOB/累积帽仍在），change_log
  60→61（末条 ch1-chan-guard，89183，
  type 改），layers A24/B12/C5 不变，
  registry_sha256（视图登记）
  261ccfab2334f3ca834253cbc0ba492fe8b748
  1360792a60b2e5033703b97997。
  validate（--probes known-fork-registry-
  negative-probes.json）violations []、
  check-view diffs []、gate --expect
  23,0,18 --untested 0 ok；harness
  S6/T6/U6 全 PASS（证据行 73/104/138；
  锚同步 change_log61/末条 89183；
  segment2/3 证据文件已还原未入仓）。
- 478 全扫**已跑**：同 gv1 口径
  corpus.json 475（md5 41a2200a…）+
  examples 3，interp run 对 build-c+cc，
  单例 5s、4 并发。定版跑 90.8s
  match328/mismatch0/emit_reject115/
  match_stub18/stub_surface7/timeout10，
  静默0；consumer 判定 mismatch 面全 0、
  timeout 面登记等价10/未解释0。timeout
  集与 gv1 全扫逐名同（10 哈希全等），
  cat/rc/stdout 逐名 diff 0（c_stderr
  diff 3 为 server_src weak-stub 重复文
  时序形）。语料 sa_chan 文本 0 处，守卫
  不触正常面。flaky 披露：首跑同为
  328/0/10 但 rsakeygen e4bc24474d
  interp 5s 内完成 ok（C 端 timeout），
  形未登记致未解释1；第二跑定版登记
  等价10。证据 known-fork-registry-
  corpus478-ch1-evidence-20261224.jsonl.gz
  入仓（11 行，gz 811,679 字节 md5
  d17bd13a4c83682f0e25f91ff79ce94b，解压
  md5 68627b15a917bcfb887c59dcaa128c64）；
  原始 sweep.jsonl 在 .tmp/ch1/corpus478/
  （scratch 保留未清）。
- 性能：ASM find 线性扫 entry 表，正常
  chan 在表头命中；send/recv 各一次扫 +
  池 bump，无锁无分配。bss 净增约
  2.3MiB（tab 256KiB+msgs 2MiB，旧槽
  约 67KiB）。suite 定版 532.4s 对 gv1
  587.9s，无回退读数。

## 未验/残差/待裁明列

- ASM 活表帽：4096 entry 满后 make 仍
  发句柄但不建表（len 返 3）、unknown
  自创失败 send 静默丢、select send
  跳过；65536 消息池满后 send 静默丢
  （len 不增）。interp/emit_c 无帽，
  活表/池帽残差登记未硬修，待裁。
- 跨族共享句柄计数：interp/emit_c
  next_handle 跨族共享，ASM chan 自有
  计数基 100000，混族分配时句柄精确值
  分叉，登记残差。
- select count 超 DATA_MAX/16
  （67108864）：emit_c/ASM blocked
  1073741824，interp 零增长逐项扫，
  既有登记形未动；null cases/ops 与
  超帽 count 并存时两端 blocked 先于
  响亮，未验。
- null wild 非 null 指针：守卫仅 null
  判，wild 槽/value 三端未齐，一般
  null-OOB/wild ptr 维持登记。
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
- suite/478 flaky：http sse 首跑 FAIL
  次跑 ok、rsakeygen 首跑 interp 完成
  形未解释1（见读数），未修（非本段面）。
