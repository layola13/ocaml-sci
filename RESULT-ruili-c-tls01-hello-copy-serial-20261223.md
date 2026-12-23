# RESULT ruili-c KF-TLS-01 hello 拷贝帧溢出 + peer serial_hex（2026-12-23）

依据 muse relay 87028「下一段自选最弱面
开工,落地报」。基线
3e7ab37690627ec99b05c7e5d00f50864a05ae7e
（自选第二段 KF-NBR-07 头，已推回读，
suite1555/0/0，登记 23/0/18、
change_log42），分支
ruili-c-panic-residual-design，工作区
~/workspace/ocaml-sci-panic-residual-design。
开工现读 HEAD/分支一致、tracked 干净
（既有 untracked scratch 不入仓不删）；
已读仓内 AGENTS.md、上一段 RESULT 与
known-fork 登记表全部现行 23 条。不推送、
不发 relay、不改水位（待 watch 核推回读
汇报 muse）；不碰 held 项（残项11
strerror、inventory166 opendir、169
recvfrom、residual21/24/25、resweep99、
ococ hello、27 备份、SAB 封存）。

**结论：自选最弱面第三段实施闭合，静默
错值 0，闸过。** 选 KF-TLS-01：登记 gaps
旧记「SNI>768 借缓冲垃圾面」经现读代码
核正不成立（negotiated_json 无 sni 字段、
SNI 本体不存储、OpenSSL 客户端拒发
>253 servername），真形两处：①ASM
accept hello 拷贝把 record 缓冲改指帧
768 区，mtls client flight>768 溢出帧
（大证书 SIGSEGV）；②ASM peer_cert_
chain_json serial_hex 索引多 inc，输出
签名 OID hex 静默错值。probe 11 形
before match4/fork7/静默3 → after
match8/fork3/静默0（fork 仅 RSA>2048
客户端 CV 验签既有响亮面）；pin 5 名；
full suite 1560/0/0；登记 23/0/18 不变
（不退役，flaky 面仍在）、change_log43；
478 全扫 match328/mismatch0/timeout10
未解释0。

选型排除（现读登记表 23/0/18 后）：
KF-DIR-05 held 随166、KF-LDN-01/02
writev/sendmsg 待实施批 held 设计面；
KF-NBR-01 累积超帽动态扩容设计面；
KF-NBR-04/05 shapes 陈旧纯证据面；
KF-SIG-01 SIGPIPE 翻向无裁定不硬翻；
PAN/TMO 登记等价与 flaky 无真推进面。
KF-TLS-01 两处均为方向已锁真修复
（镜像 interp 语义），可闭合子段。

## 提交链

| 序 | 提交 | 内容 |
|---|---|---|
| 基线 | 3e7ab37 | 上一自选段头（已推回读） |
| probe | 3e415c7 | PROBE+证据 before，match4/fork4/静默3（8 形） |
| 实施 | 51a104e | 删 hello 拷贝+serial 去 inc，after 静默0 |
| 证据补全 | 2bd5ade | 11 形 before 基线版复跑+after 证据 46 行 |
| pin | c41fc80 | tls01 pin 5 名，抽块单跑 5/5 后提交 |
| 登记+语料 | b074c1c | gaps 核正、change_log43、harness 锚、478 证据 gz |
| 收尾 | 本 RESULT 提交 | 只加本文件 |

## 实施面（lib/emit_asm.ml 两处）

- accept ALPN 拷贝块：删 hello 整拷贝
  与 [rbp+64] 改指帧 rbp+2304，只留
  ALPN 拷 rbp+2048（≤255）。record
  缓冲恒为堆 65536；其余借 hello 指针
  （session id/cipher/sigalg/keyshare）
  均在 client flight 覆盖前用毕，SNI
  仅 has_sni 标志不存储。注释同步核正。
- peer serial：TBSCertificate 子索引
  去多余 inc（version 在场 child1、
  无 version child0 即 serialNumber），
  不再取 child2 signature 算法 OID。
- interp/emit_c 零改（emit_c tls_server
  weak-stub 响亮形不变，G5 锁维持）。

## 读数

- probe（11 形×interp/ASM+emit_c 1，
  服务端同源码打印 negotiated/peer
  json 原文+ok 计数，python TLS1.3
  客户端；脚本 .tmp/tls01/probe.py 不
  入仓；静默=同 rc 异 stdout）：
  before（基线版 emit_asm 复跑）
  match4（a1 plain 短 SNI/a2 SNI253/
  a3 长 ALPN CH>768/a8 SNI253 无
  ALPN）/fork7/静默3——a4 EC/a5
  RSA2048/a6 RSA2048+长 ALPN serial_
  hex 静默 OID 值，a7 RSA4096/a10
  RSA3072/a11 RSA2048 双证书链 ASM
  rc=-11 SIGSEGV（帧溢出），a9
  RSA4096+长 ALPN ASM rc1 decrypt_
  error alert（CH>768 基线不拷贝，
  证 RSA>2048 CV 验签为既有面）；
  after match8/fork3/静默0，a11 双链
  match（溢出根除），a7/a10 转 a9 同
  响亮形。emit_c a1 rc1 err weak-stub
  不变。证据 known-fork-registry-
  tls01-evidence-20261223.jsonl 46 行
  （before23+after23）md5
  57757553495c6c9dca5c23b638f6bca7。
- pin：tls01 5 名（asm/interp mtls
  RSA2048 serial exact〔-set_serial
  固定值逐字〕、asm mtls EC serial、
  asm mtls RSA2048 双链 flight 溢出
  回归、asm plain 长 ALPN negotiated
  h2），抽块单独编译跑 5/5
  （.tmp/tls01/pin_only）后 checkpoint，
  suite 日志内 5 名全 ok。净增 5 名。
- full suite：日志 .tmp/tls01/suite.log
  1741 行 md5
  6fd87f483b11d30cf9bcbaa2e970e093，
  尾行原文 `1560 passed; 0 failed;
  0 skipped`，rc0，469s <10 分钟，
  FAIL 逐名 0。基线 1555+净增5=1560
  逐名合（tls flaky 族本跑未现红，
  不冒认修复）。
- 登记表：KF-TLS-01 gaps[1] 核正+
  last_seen 更新，entries/candidates/
  tombstones 23/0/18 不变（不退役：
  flaky 登记面 stale=2/consecutive_
  red=3 不动，连绿销登记 N 未裁），
  change_log 42→43（末条 tls01-hello-
  copy-serial，87028，type 改），
  layers A24/B12/C5 不变，
  registry_sha256
  c5d61f99daae0b0d163dabb86b5869e2
  f7530db5430e55f6f08b97ec9e464fbb。
  validate（--probes）violations []、
  check-view diffs []、gate --expect
  23,0,18 --untested 0 ok；harness
  S6/T6/U6 全 PASS（证据行 73/104/
  138；锚同步 change_log43/末条
  87028）。
- 478 全扫**已跑**：同 PQ8/nbr7 口径
  corpus.json 475（md5 41a2200a…）+
  examples 3，interp run 对 build-c+cc，
  单例 5s、4 并发，91.0s。match328/
  mismatch0/emit_reject115/match_stub18/
  stub_surface7/timeout10，静默0；
  consumer 判定 mismatch 面全 0、
  timeout 面登记等价10/未解释0。
  逐名对照 nbr7 全扫：cat/rc 差仅
  29755ec96b（KF-TMO-11 flaky 本跑
  match，timeout11→10），stdout 差 0，
  stderr 差 3 例 timeout server_src
  stub 刷屏量，非本段面（本段只改
  emit_asm，interp/emit_c 零改）。
  证据 known-fork-registry-corpus478-
  tls01-evidence-20261223.jsonl.gz
  入仓（11 行，gz 762,214 字节 md5
  26c7a4613c70a95d16b1af7179fa4038，
  解压 196,020,784 字节 md5
  4520199de8078f26721ddecb628d200d
  一致）；原始 sweep.jsonl 在
  .tmp/tls01/corpus478/（scratch
  保留未清）。

## 未验/残差/待裁明列

- RSA>2048（3072/4096）客户端
  CertificateVerify 验签 ASM 响亮拒
  （decrypt_error alert，interp 通）：
  既有面，本段 probe a7/a9/a10 实证
  并登记 gaps，未修（深密码路径，
  Lt_verify_sig/Lt_rsa_verify 模长面
  另段）；响亮非静默，不阻塞本段闸。
  待 muse 裁是否开段。
- KF-TLS-01 flaky 登记面维持：stale/
  consecutive_red 不动，连绿销登记
  阈值 N 未裁，不退役。
- 无 version（v1）客户端证书 serial
  child0 形未实测（代码同路，openssl
  生成皆 v3）；chain>2、Ed25519 客户
  端证书 peer json 未探。
- CH 分片多 record、client flight
  分片、HelloRetryRequest 下大 flight
  未探；Windows/非 Linux 形未验。
- KF-NBR-04/05 shapes 陈旧、KF-SIG-01
  SIGPIPE 继承分叉、KF-NBR-01 累积
  超帽维持登记未动。
