# RESULT ruili-c KF-NBR-01 DER/x509 cap 守卫（2026-12-24）

依据 muse relay 88313「第十二段入账5d195fb8
suite1645/0。第十三段自选继续。」基线
5d195fb8dc5e344ee5b267501829f3ddd935dc93
（第十二段头，已推 layola13/ocaml-sci
回读，suite1645/0/0，登记 23/0/18
change_log52，478 match328/mismatch0/
timeout10/静默0），分支
ruili-c-panic-residual-design，工作区
~/workspace/ocaml-sci-panic-residual-design。
开工现读 HEAD/分支与基线一致、tracked 干净
（既有 untracked scratch 不入仓不删）、磁盘
112G 可用。不推送、不发 relay、不改水位
（完工后 watch 核推回读汇报 muse）；不碰
held 项（residual11/21/24/25、
inventory166/169、resweep99、ococ hello、
27、SAB）；残差挂账不动（40M arena、超帽
fork2、calloc、i63 极大 len 待裁）。

**结论：自选最弱面第十三段实施闭合，段内
静默错值 0，闸过。** 选 KF-NBR-01 gaps[2]
null-OOB 邻簇 DER 产出型十二名
（sa_x509_spki / sa_x509_subject /
sa_x509_subject_cn / sa_x509_public_key /
sa_x509_validity / sa_ecdsa_signature_
der_to_raw / sa_ecdsa_signature_raw_to_der /
sa_rsa_jwk_to_spki / sa_rsa_spki_to_jwk /
sa_ecdsa_p256_public_key_from_spki /
sa_ed25519_public_key_from_spki /
sa_ed25519_seed_from_pkcs8），即第十二段
明列 x509/rsa/ecdsa/ed25519 邻簇的 DER
子簇。方向已锁且两端同值：interp/emit_c
负 len 返 1（null 负同）、cap 有符号判
（cap 负返 9、olen 先写、不写 out）、null
out 返 1（olen 已写）、null olen 返 1 不写、
public_key algo 先于 write_out 写、
validity/抽取型 null 槽返 1 不写。唯 ASM
分叉：cap 判无符号，cap 负放行写 out
返 0 静默错值。probe 78 形 before
match69/fork9/静默9 → after match78/
fork0/段内静默0；pin 10 名；full suite
1655/0/0；登记 23/0/18 不变、
change_log53；478 全扫 match328/
mismatch0/timeout10 未解释0。

选型排除（现读登记表 23/0/18 后）：
KF-DIR-05 held 随166；KF-LDN-01/02
writev/sendmsg 待实施批；KF-SIG-01 SIGPIPE
翻向无裁定；KF-NBR-04/05 shapes 陈旧纯证据；
PAN/TMO 登记等价与 flaky 无真推进面；
KF-TLS-01 残差待裁。DER 十二名方向已锁
（镜像既有两端守卫值）；bcrypt/rsa
sign-verify-oaep/ed25519-ecdsa sign-verify
规格面留邻簇；一般 null-OOB 与累积超帽
维持登记。i63 极大 len 形 p53 三端同返 1，
无 fork，不入残差新形。

## 提交链

| 序 | 提交 | 内容 |
|---|---|---|
| 基线 | 5d195fb | 第十二段头（已推回读） |
| probe | 630899f | PROBE+证据 before，match69/fork9/静默9（78 形） |
| 实施 | 7a93325 | ASM 三处 cap 判 ja→jg，after 静默0，证据补 78 行 |
| pin | ed32b56 | x1 pin 10 名，抽块单跑 10/10 后提交 |
| 登记+语料 | 913f74d | gaps 核正、change_log53、harness 锚、478 证据 gz |
| 收尾 | 本 RESULT 提交 | 只加本文件 |

## 实施面

- lib/emit_asm.ml .Lx_write_out（x509
  spki/subject/cn/public_key 与 ecdsa
  raw_to_der 共用）：cmp r8,rsi 后 ja 改
  jg .Lx_wo_trunc，cap 有符号判。
- .Lrsa_j_trunc（rsa_jwk_to_spki）、
  .Lrsa_s_trunc（rsa_spki_to_jwk）：ja 改
  jg。
- 仅三处判向，正常形路径不变；负 len/
  null 面 ASM 既有守卫未动；interp/emit_c
  未动（方向已锁端）。

## 读数

- probe（78 形×三端同源码，期望 rc+内容
  首字节/slot，哨兵 170 验不写，脚本
  .tmp/x1/probe.py 不入仓，静默=同 rc 异
  stdout，单形 8s 上限）：before
  match69/fork9/静默9——静默9 全为 ASM
  cap 负放行（p05/p08 spki、p14 subject、
  p20 cn、p26 public_key、p47/p52
  raw_to_der、p58 jwk_to_spki、p64
  spki_to_jwk）；interp/emit_c 78 形全
  ok。after match78/fork0/段内静默0。
  证据 known-fork-registry-x1-evidence-
  20261224.jsonl 156 行（before78+after78）
  md5 1b3b35ea5bc0a25a4e88a28f9a1dd25f。
- pin：x1 10 名（spki cap 负/负 len/正常、
  subject/cn cap 负、public_key cap 负
  algo/null olen、validity 负 len/null nb/
  正常、der/raw cap 负与正常、rsa jwk/
  spki cap 负与正常、抽取型负 len 与正常、
  pkcs8 负 len/null out、ASM 三标签 jg
  文本锁且无 ja），抽块单独编译跑 10/10
  （.tmp/x1/pin_only）后 checkpoint，
  suite 日志内 10 名全 ok（1101-1110
  行）。净增 10 名。
- full suite：日志 .tmp/x1/suite.log
  1836 行 md5 7542c9f0b31a587618ea5fbcb
  9862f16，尾行原文 `1655 passed;
  0 failed; 0 skipped`，rc0，510s
  <10 分钟，FAIL 逐名 0。基线 1645+净增
  10=1655 逐名合。
- 登记表：KF-NBR-01 gaps[2] 核正+
  last_seen 更新，entries/candidates/
  tombstones 23/0/18 不变（不退役：
  null-OOB/累积帽仍在），change_log
  52→53（末条 x1-der-cap-guard，88313，
  type 改），layers A24/B12/C5 不变，
  registry_sha256
  5d784cc8053a254090f8b6c8676accee82f836
  377212692257c989642bd6076a。
  validate（--probes）violations []、
  check-view diffs []、gate --expect
  23,0,18 --untested 0 ok；harness
  S6/T6/U6 全 PASS（证据行 73/104/
  138；锚同步 change_log53/末条
  88313）。
- 478 全扫**已跑**：同 cr1 口径
  corpus.json 475（md5 41a2200a…）+
  examples 3，interp run 对
  build-c+cc，单例 5s、4 并发。
  单跑 92.3s match328/mismatch0/
  emit_reject115/match_stub18/
  stub_surface7/timeout10，静默0；
  consumer 判定 mismatch 面全 0、
  timeout 面登记等价10/未解释0。
  逐名对照 cr1 全扫：cat/rc/stdout 差
  0 例，stderr 差 3 例 timeout
  server_src stub 刷屏量，非本段面。
  证据 known-fork-registry-corpus478-
  x1-evidence-20261224.jsonl.gz 入仓
  （11 行，gz 729,831 字节 md5
  49b603c2775e8536e7a770e92a2a2f9c，
  解压 md5 bb409d37f6b3a13a8451b415f
  8fe5191）；原始 sweep.jsonl 在
  .tmp/x1/corpus478/（scratch 保留
  未清）。

## 未验/残差/待裁明列

- KF-NBR-01 其余邻面维持：一般
  null/OOB SIGSEGV（含 null out slot、
  wild 非 null ptr）、bcrypt/rsa
  sign-verify-oaep/ed25519-ecdsa
  sign-verify 规格面、heap 累积超帽
  panic107、unicode 40M arena 残差、
  RLIMIT_AS 代价，未动。超帽正数
  malloc/realloc fork2 维持登记待裁。
- len 极大/i63 待裁维持（前段 p62/p47
  三形登记）；本段 p53 spki len=2^62
  三端同返 1，无新形。
- 待裁维持：40M arena 扩容、calloc
  ASM 面、RSA>2048 客户端
  CertificateVerify ASM 响亮拒、
  KF-TLS-01 连绿销登记阈值 N，未动。
- KF-NBR-04/05 shapes 陈旧、KF-SIG-01
  SIGPIPE 继承分叉维持登记未动。
