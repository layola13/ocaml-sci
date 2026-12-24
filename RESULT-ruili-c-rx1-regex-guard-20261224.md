# RESULT ruili-c KF-NBR-01 sa_regex 守卫（2026-12-24）

依据 muse relay 89858「第二十六段入账。
第二十七段自选最弱面。——muse」基线
7f438cc6b8481c14a74af4652987494fa1b0ad4e
（第二十六段头，suite1785/0/0，登记
23/0/18 change_log66，478 match328/
mismatch0/timeout10/静默0），分支
ruili-c-panic-residual-design，工作区
~/workspace/ocaml-sci-panic-residual-design。
开工现读 HEAD/分支与基线一致、tracked 干净
（既有 untracked scratch 不入仓不删）。
不推送、不发 relay、不改水位（完工后 watch
核推回读汇报 muse）；不碰 held 项
（residual11/21/24/25、inventory166/169、
resweep99、ococ hello、27、SAB）；残差挂账
不动（一般 null/OOB、bcrypt/rsa
sign-verify-oaep、ed25519/ecdsa
sign-verify 规格面、heap 超帽 panic107、
40M arena、超帽 fork2、calloc、i63 一般形、
4096 活表帽）。

**结论：自选最弱面第二十七段实施闭合，段内
静默错值 0，闸过。** 选 KF-NBR-01 gaps[2]
null-OOB 邻簇 sa_regex 全 22 名
（compile/match/group_ptr/group_len/
group_start/group_count/free/match_free/
match_all/match_list_count/match_list_at/
match_list_free/replace/replace_all/
buffer_data/buffer_len/buffer_free/split/
split_count/split_ptr/split_len/split_free）。
方向以 interp 为准：len/idx i63 归一
（Int64.to_int 截断，huge62 len 归负作空串、
bit63 idx 归 0、huge62 idx 归负 miss），
len<=0 空串、null 正 len 返 0、len 超
DATA_MAX（1073741824）返 0，free 五名毒化
（二 free 返 2、死后访问 miss、
match_after_free 返 0），split limit 有符号
（负 limit 首片即停，limit1 count1、
limit2 count2）。旧分叉：ASM len/idx 无符号
（负 len match/match_all/split/replace 返 0、
replace rlen 负/huge62 SIGSEGV、超 DATA_MAX
越界读编译/match、bit63 idx miss），free 不
毒化（二 free 返 0、死后全活），split limit
无符号（负作无界）；emit_c len/idx 未 i63
归一（huge62 len 超 DATA_MAX 返 0、bit63
idx miss）。probe 86 形 before match64/
fork22/静默20 → after match86/fork0/段内
静默0；pin 10 名；full suite 1795/0/0；
登记 23/0/18 不变、change_log67；478 全扫
match328/mismatch0/timeout10 未解释0
（首跑 flaky 327/11 复跑恢复）。

选型排除（现读登记表 23/0/18 后）：
KF-DIR-05 held 随166；KF-LDN-01/02
writev/sendmsg 待实施批；KF-SIG-01 SIGPIPE
翻向无裁定；KF-NBR-04/05 shapes 陈旧纯证据；
PAN/TMO 登记等价与 flaky 无真推进面；
KF-TLS-01 残差待裁；bcrypt/rsa
sign-verify-oaep/ed25519-ecdsa sign-verify
规格面残差挂账。前段已覆盖 mem_copy/null
helpers/unicode/malloc/sa_str/sa_string
检索+产出/crypto hash+余簇/DER/net 地址/
sa_fmt/sa_global/sa_bytes_buffer/sa_env/
sa_idmap/sa_idset/sa_growvec/sa_chan/
sa_sync/sa_modstate/buffer 句柄/sa_io/
sa_deno。第二十六段侦查 sa_regex 核心九名
仅三 fork，本段扩到全 22 名（match_all/
list/replace/split/buffer/free 毒化面）得
86 形 fork22/静默20，为未覆盖邻簇最弱，
故取 sa_regex。sa_time 确定性簇已强、
sa_math 特殊值面、sa_keyring 外部 OS 面、
sa_num_checked 三端已同形，不取。

## 提交链

| 序 | 提交 | 内容 |
|---|---|---|
| 基线 | 7f438cc | 第二十六段头 |
| probe | dfdd58d | 证据 before，86 形 match64/fork22/静默20 |
| 实施 | 40a0c04 | ASM len/idx i63/超帽返0/free 毒化/split limit 有符号，emit_c len/idx i63，after 86/86 段内静默0 |
| 修正 | 5f58e15 | p12 flags2 icase 期望核正，after 重跑 86/86 全 ok |
| pin | 396c1ff | rx1 pin 10 名，抽块单跑 10/10 |
| 登记+语料 | e6416d7 | gaps 核正、change_log67、harness 锚、478 证据 gz |
| 收尾 | 本 RESULT 提交 | 只加本文件 |

## 实施面

- lib/emit_asm.ml：compile/match/match_all/
  replace(tlen+rlen)/split 五入口 len i63
  归一（shl1/sar1），len 超 DATA_MAX 返 0，
  len<=0 钳 0 走既有空串路（null 负 len
  放行）；group_ptr/group_len/group_start/
  match_list_at/split_ptr/split_len 六名 idx
  i63 归一后既有无符号界判（负 idx 巨值
  miss、bit63 归 0 命中）；free/match_free/
  match_list_free/buffer_free/split_free
  五名校验通过后毒化 magic [rdi]=-1 再返 0
  （二 free/死后访问走既有 magic miss）；
  split limit 两处 cmp jb 改 jl 有符号。
- lib/emit_c.ml：新增 sa_cx_rx_i63（同
  sa_cx_st_i63 形）；sa_cx_rx_input 入口 len
  i63 归一（compile/match/match_all/replace/
  split 全覆盖），replace 入口 tlen/rlen 先
  归一再 null 预判；group 三名/list_at/
  split 两名 idx i63 归一。句柄不归一
  （live 句柄 bit63 形登记残差）。
- lib/interp.ml：方向真值，未动。

## 读数

- probe（86 形×三端同源码，期望 rc+
  ok/bad+buffer/group/split 内容打印，脚本
  .tmp/rx1/probe.py 不入仓，静默=同 rc 异
  stdout，单形 8s 上限、stdout 8192 字节
  限流捕获）：before match64/fork22/静默20
  ——静默含 compile huge62/over、match len
  neg/bit63、group idx bit63、free/match_free/
  list_free/buffer_free/split_free 二 free 与
  match_after_free、match_all len neg/huge62、
  list_at bit63、replace len neg/huge62、
  split limit neg/len neg/huge62/idx bit63；
  fork 其余为 replace rlen neg/huge62 ASM
  SIGSEGV 两形。after match86/fork0/段内
  静默0，86 形全 ok（p12 flags2 icase 期望
  首版误写三端同 bad，修正重跑）。证据
  known-fork-registry-rx1-evidence-
  20261224.jsonl 172 行（before86+after86，
  stdout/stderr 截 512）md5
  fb5e37de6d00d10ce51de0b9fe432b33。
- pin：rx1 10 名（compile len huge62、
  compile len over、match len neg、group idx
  bit63、free double、match_all len huge62、
  list at oob bit63、replace rlen neg、split
  limit neg、ASM 守卫文本锁），抽块单独编译
  跑 10/10（.tmp/rx1/pin_only），suite 日志
  内 10 名全 ok。净增 10 名。
- full suite：首跑即定版，日志
  .tmp/rx1/suite.log 1976 行 md5
  ff68628b52f618c369843cb3dc36ca42，尾行
  原文 `1795 passed; 0 failed; 0 skipped`，
  rc0，558.6s <10 分钟，FAIL 逐名 0。
  基线 1785+净增 10=1795 逐名合。TMPDIR
  落 .tmp/rx1/tmp、stdin /dev/null。无
  flaky、无首跑失败。
- 登记表：KF-NBR-01 gaps[2] 核正+
  last_seen 更新，entries/candidates/
  tombstones 23/0/18 不变（不退役：
  null-OOB/累积帽仍在），change_log
  66→67（末条 rx1-regex-guard，89858，
  type 改），layers A24/B12/C5 不变，
  registry_sha256（视图登记）
  20c7f935b83cf3e8647e8bd81d4e17abe0d3fe0
  c6321575b7dd39f279a8abf30。
  validate（--probes known-fork-registry-
  negative-probes.json）violations []、
  check-view diffs []、gate --expect
  23,0,18 --untested 0 ok；harness
  S6/T6/U6 全 PASS（证据行 73/96/138；
  锚同步 change_log67/末条 89858；
  segment1/2/3 证据文件已还原未入仓）。
- 478 全扫**已跑**：同 dn1 口径
  corpus.json 475（md5 41a2200a…）+
  examples 3，interp run 对 build-c+cc，
  单例 5s、4 并发。首跑 match327/
  timeout11（29755ec96b interp 5s timeout
  flaky），复跑定版 91.1s match328/
  mismatch0/emit_reject115/match_stub18/
  stub_surface7/timeout10，静默0；consumer
  判定 mismatch 面全 0、timeout 面登记
  等价10/未解释0。与 dn1 全扫 cat/rc/
  stdout/interp_stderr 逐名 diff 0
  （c_stderr diff 3 为 server_src weak-stub
  重复文时序形）。证据 known-fork-registry-
  corpus478-rx1-evidence-20261224.jsonl.gz
  入仓（11 行，gz 826,152 字节 md5
  e2e67833410346707b7f12dbf5154635，解压
  md5 27000977542f4ba6ffc8d8bcae20625c）；
  原始 sweep.jsonl 在 .tmp/rx1/corpus478/
  （scratch 保留未清）。
- 性能：守卫常数次比较，无锁无分配；
  suite 558.6s 对 dn1 541.3s，同量级
  （净增 10 pin，机器负载差异内）。

## 未验/残差/待裁明列

- live 句柄 bit63 形：interp i63 截断命中
  活句柄，ASM 指针 magic/emit_c 全宽 miss，
  登记残差（同 idmap 句柄 bit63 类）。
- replace/replace_all 产出超 65528 字节：
  ASM bufblk 固定 cap 静默截断，interp/
  emit_c 无帽，登记残差；probe 未含此形。
- len 在 DATA_MAX 内但超实际 buffer 的
  sub-cap over-read（interp panic101 界被
  try 捕获返 0、emit_c/ASM 越界读）属登记
  类，未动；probe 未含此形。
- KF-NBR-01 其余邻面维持：一般
  null/OOB SIGSEGV、bcrypt/rsa
  sign-verify-oaep/ed25519-ecdsa
  sign-verify 规格面、heap 累积超帽
  panic107、unicode 40M arena 残差、
  4096 活表帽（modstate/env/idmap/
  chan/sync）、RLIMIT_AS 代价，未动。
  超帽正数 malloc/realloc fork2 维持
  登记待裁。
- 待裁维持：40M arena 扩容、calloc
  ASM 面、RSA>2048 客户端
  CertificateVerify ASM 响亮拒、
  KF-TLS-01 连绿销登记阈值 N，未动。
- KF-NBR-04/05 shapes 陈旧、KF-SIG-01
  SIGPIPE 继承分叉维持登记未动。
