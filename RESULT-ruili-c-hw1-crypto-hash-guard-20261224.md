# RESULT ruili-c KF-NBR-01 crypto hash/hmac 簇守卫（2026-12-24）

依据 muse relay 88144「第十段入账83ef3eda
suite1625/0。第十一段自选继续。」基线
83ef3eda3d2c20365b02e1cc60a87f711d5910a1
（第十段 KF-NBR-01 gaps null-OOB sa_string_*
产出型十名头，已推 layola13/ocaml-sci 回读
一致，suite1625/0/0，登记 23/0/18
change_log50，478 match329/mismatch0/
timeout9/静默0），分支
ruili-c-panic-residual-design，工作区
~/workspace/ocaml-sci-panic-residual-design。
开工现读 HEAD/分支与基线一致、tracked 干净
（既有 untracked scratch 不入仓不删）、磁盘
112G 可用；登记表现读 23/0/18。不推送、不发
relay、不改水位（完工后 watch 核推回读汇报
muse）；不碰 held 项（residual11/21/24/25、
inventory166/169、resweep99、ococ hello、27、
SAB）；残差挂账不动（len 极大 i63、40M
arena、超帽 fork2、calloc、一般 null-OOB
待裁面不自决）。

**结论：自选最弱面第十一段实施闭合，段内静默
错值 0，闸过。** 选 KF-NBR-01 gaps[2] null-OOB
面子簇 crypto hash/hmac 十名（sa_md5 / sa_sha1 /
sa_sha256 / sa_sha384 / sa_sha512 /
sa_hmac_sha1 / sa_hmac_sha256 / sa_hmac_sha512 /
sa_hmac_sha1_hex / sa_hmac_sha256_hex，ASM
.Lhw_* wrapper 同段）。方向已锁且两端同值：
interp bytes_of_ptr len<=0 作空串、null 正 len
与 null out 返 1、hmac_hex 先写 out_len=need
（40/64）再 cap<need 返 9（cap 判定先于 null
out）；emit_c sa_cx_cr_hash/hmac_entry/
hmac_hex 同值（digest/hmac 内 len<0 归一 0、
cap 有符号比）。唯 ASM wrapper 只判 len 零，
负 len 入 digest/hmac_gen 越界读 SIGSEGV、
null+负 len 误返 1、hmac_hex cap 无符号 jb
使 cap 负放行写 hex 静默错值。probe 47 形
before match22/fork25/静默10 → after match46/
fork1（fork 为 i63 len 残差待裁，见下）/段内
静默0；pin 10 名；full suite 1635/0/0；登记
23/0/18 不变、change_log51；478 全扫
match328/mismatch0/timeout10 未解释0
（rsakeygen flaky 本轮 timeout，见读数）。

选型排除（现读登记表 23/0/18 后）：
KF-DIR-05 held 随166；KF-LDN-01/02
writev/sendmsg 待实施批；KF-SIG-01 SIGPIPE
翻向无裁定；KF-NBR-04/05 shapes 陈旧纯证据；
PAN/TMO 登记等价与 flaky 无真推进面；
KF-TLS-01 残差待裁。hash/hmac 十名方向已锁
（镜像既有两端守卫值），邻簇 pbkdf2/hkdf/
random/timing_safe_equal/pem/x509 等规格面
与帽面（正数极大 len）不入段；一般
null-OOB 与累积超帽维持登记。

## 提交链

| 序 | 提交 | 内容 |
|---|---|---|
| 基线 | 83ef3ed | 第十段头（已推回读） |
| probe | 4523241 | PROBE+证据 before，match22/fork25/静默10（47 形） |
| 实施 | 2fc68b8 | ASM 十名守卫，after 段内静默0，证据补 47 行 |
| pin | 77077e8 | hw1 pin 10 名，抽块单跑 10/10 后提交 |
| 登记+语料 | b457880 | gaps 核正、change_log51、harness 锚、478 证据 gz |
| 收尾 | 本 RESULT 提交 | 只加本文件 |

## 实施面

- lib/emit_asm.ml hash 五名 wrapper：out null
  先返 1；len<=0 归一 0 跳 data null 判走
  digest（空摘要），len>0 且 data null 返 1。
- .Lhw_hmac（hmac 三名共用）：out null 先返
  1；klen/mlen 各自 <=0 归一 0 跳对应 null
  判，>0 且 ptr null 返 1。
- .Lhw_hex（hmac_hex 两名共用）：cap 比较
  jb 改 jl 有符号判 trunc（cap 负返 9 不写）；
  klen/mlen <=0 归一 0 写回栈槽跳 null 判；
  判定序（out_len null→写 need→cap→null 面）
  不变。
- 仅 ASM wrapper 入口常数判，正常形 digest
  路径不加检查；interp/emit_c 未动（方向
  已锁端）。

## 读数

- probe（47 形×三端同源码，期望 rc+摘要前
  8 字节/hex 前 8 字符+out_len 编码 ok/
  rc42、哨兵 170 验不写，脚本
  .tmp/hw1/probe.py 不入仓，静默=同 rc 异
  stdout）：before match22/fork25/静默10——
  静默10 全在段内（null+负 len 返 1×7、
  hmac_hex cap 负放行×3）；非静默 fork14
  为负 len ASM SIGSEGV rc-11；match22 为
  正常形与 null 正 len/null out/null
  out_len/cap 小/cap 精确/len0 形。interp
  47 形全 ok、emit_c 除 p47 外全 ok。
  after match46/fork1（p47）/段内静默0。
  证据 known-fork-registry-hw1-evidence-
  20261224.jsonl 94 行（before47+after47）
  md5 0848664f13c5c92cf38be6f27f0a2a12。
- pin：hw1 10 名（md5/sha1、sha256/sha384
  负 len 与 null 负 exact+摘要前 4 字节、
  sha512 负/null 正/正常、hmac sha1 klen/
  mlen 负、hmac sha256/512 负与双 null 负、
  hmac null 正/null out、hex1 klen 负与
  cap 负 trunc、hex256 mlen 负/cap 负/
  null out+cap 负、hex null out_len/null
  msg 正/正常精确 cap、ASM 守卫文本十
  标签锁+无 jb trunc），抽块单独编译跑
  10/10（.tmp/hw1/pin_only）后 checkpoint，
  suite 日志内 10 名全 ok（1081-1090 行）。
  净增 10 名。
- full suite：日志 .tmp/hw1/suite.log 1816 行
  md5 6b908a48bb443d99a4f1bf49040e9795，
  尾行原文 `1635 passed; 0 failed;
  0 skipped`，rc0，496s <10 分钟，FAIL
  逐名 0。基线 1625+净增10=1635 逐名合。
- 登记表：KF-NBR-01 gaps[2] 核正+
  last_seen 更新，entries/candidates/
  tombstones 23/0/18 不变（不退役：
  null-OOB/累积帽仍在），change_log
  50→51（末条 hw1-crypto-hash-guard，
  88144，type 改），layers A24/B12/C5 不变，
  registry_sha256
  6e2b2e27453bc1d92dc3d961bca26bef
  55e49891056e0375deed3653ff619bbd。
  validate（--probes）violations []、
  check-view diffs []、gate --expect
  23,0,18 --untested 0 ok；harness
  S6/T6/U6 全 PASS（证据行 73/104/
  138；锚同步 change_log51/末条
  88144）。
- 478 全扫**已跑**：同 sp1 口径
  corpus.json 475（md5 41a2200a…）+
  examples 3，interp run 对
  build-c+cc，单例 5s、4 并发。
  单跑 91.4s match328/mismatch0/
  emit_reject115/match_stub18/
  stub_surface7/timeout10，静默0；
  consumer 判定 mismatch 面全 0、
  timeout 面登记等价10/未解释0。
  逐名对照 sp1 全扫：cat/rc/stdout 差
  仅 e4bc24474d rsakeygen_src（sp1 轮
  match、本轮 timeout，flaky 边缘），
  stderr 差 3 例 timeout server_src
  stub 刷屏量，非本段面。证据
  known-fork-registry-corpus478-hw1-
  evidence-20261224.jsonl.gz 入仓
  （11 行，gz 799,555 字节 md5
  74e5c3568accdd51cfc313aea172016f，
  解压 205,635,659 字节 md5
  4ae713a492749f5fcc6ddf1fafa08f93
  一致）；原始 sweep.jsonl 在
  .tmp/hw1/corpus478/（scratch 保留
  未清）。

## 未验/残差/待裁明列

- len 极大残差 fork1（probe p47）：
  sa_sha256 len=2^62 时 interp Int64.to_int
  截断负作空串返空摘要 rc0，emit_c
  len>SA_CX_DATA_MAX（1GiB）返 1，ASM
  正数极大越界读 SIGSEGV，三端三形。
  同类极大正数 len/klen/mlen/cap ASM 仍
  越界/无符号面。属 len 极大/i63 待裁
  登记，本段不自决，形已探登记，不阻塞
  段内闸。
- KF-NBR-01 其余邻面维持：一般
  null/OOB SIGSEGV（含 null out slot、
  wild 非 null ptr、crypto 邻簇 pbkdf2/
  hkdf/random/timing_safe_equal/pem/
  x509 等规格面）、heap 累积超帽
  panic107、unicode 40M arena 残差、
  RLIMIT_AS 代价，未动。超帽正数
  malloc/realloc fork2 维持登记待裁。
- 待裁维持：40M arena 扩容、calloc
  ASM 面、RSA>2048 客户端
  CertificateVerify ASM 响亮拒、
  KF-TLS-01 连绿销登记阈值 N，未动。
- KF-NBR-04/05 shapes 陈旧、KF-SIG-01
  SIGPIPE 继承分叉维持登记未动。
