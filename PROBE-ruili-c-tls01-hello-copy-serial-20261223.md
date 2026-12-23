# PROBE ruili-c KF-TLS-01 hello 拷贝帧溢出 + peer serial_hex（2026-12-23）

依据 muse relay 87028「下一段自选最弱面
开工,落地报」。基线 3e7ab376（自选第二段
KF-NBR-07 头，suite1555/0/0，登记
23/0/18、change_log42）。现读登记表
23 条后自选 KF-TLS-01：登记 gaps 记
「SNI>768 不拷贝仍借 ClientHello 缓冲，
超长 SNI negotiated sni 垃圾面未验」。
现读代码核正真形（登记描述有误）：

- negotiated_json 三端均无 sni 字段
  （version/cipher/alpn），SNI 本体不
  存储（ASM 仅 has_sni 标志 rbp+136）。
- emit_asm accept 的 hello 拷贝块
  （ALPN 拷贝后）：ClientHello 缓冲
  [rbp+64]/长度 [rbp+72] ≤768 时整
  hello 拷到帧 rbp+2304 并把缓冲指针
  改指帧区（768 字节，至 rbp+3072，
  字段区 rbp+3200 起）。其后 transcript
  读 hello 正常，但 client flight 追加
  解密明文仍写 [rbp+64]+[rbp+72]、上限
  判 65536——mtls 客户端证书 flight
  超 768 即溢出帧字段区，超约 1792
  触保存寄存器/返回地址。CH>768 时不
  拷贝、缓冲留堆 65536，反而安全。
  ALPN 指针已单独拷 rbp+2048，hello
  拷贝无必要且有害；其余借 hello 指针
  （session id/cipher/sigalg/keyshare）
  均在 client flight 覆盖前用毕。
- 同面 probe 另现静默错值：ASM
  peer_cert_chain_json serial_hex 取
  TBSCertificate 子索引多 inc 一位
  （version 在场应取 child1 serial，
  代码 inc 后取 child2 signature
  AlgorithmIdentifier），输出签名 OID
  字节 hex（如 EC 06082A8648CE3D040302、
  RSA 06092A864886F70D01010B0500），
  interp 为真 serial。rc 同为 0，静默。

选型排除：KF-DIR-05 held 随166、
KF-LDN-01/02 writev/sendmsg 待实施批
（held 设计面）、KF-NBR-01 残差累积
超帽动态扩容设计面、KF-NBR-04/05
shapes 陈旧纯证据面、KF-SIG-01
SIGPIPE 翻向无裁定、PAN/TMO 登记
等价与 flaky 无真推进面。KF-TLS-01
两处均为方向已锁的真修复（镜像
interp 语义），可闭合子段。

## probe 形状（11 形 × interp/ASM + emit_c 1）

服务端同一 SA 源码（ctx_create+
set_alpn h2,http/1.1+[require_client_
cert]+listen/accept/tls_accept/echo
9 字节/打印 negotiated_json 与
peer_cert_chain_json 原文/ok 计数），
python ssl 客户端 TLS1.3：

- a1 plain SNI=localhost ALPN h2
- a2 plain SNI=253 字符 ALPN h2
- a3 plain 长 ALPN 列表（30 proto+
  h2，CH>768）SNI=localhost
- a4 mtls EC P-256 客户端证书
- a5 mtls RSA2048 客户端证书
- a6 mtls RSA2048 + 长 ALPN 列表
- a7 mtls RSA4096 客户端证书
  （flight 最大，CH≤768）
- a8 plain SNI=253 无 ALPN
- a9 mtls RSA4096 + 长 ALPN 列表
  （CH>768 对照：基线不拷贝形）
- a10 mtls RSA3072 客户端证书
- a11 mtls RSA2048 双证书链
  （leaf+CA，flight>1792）
- emit_c a1（tls_server weak-stub
  响亮形，登记 G5 已锁）

注：OpenSSL 客户端拒发 >253 字符
servername（SSL3_EXT_INVALID_
SERVERNAME，probe 初跑实测），故
CH>768 形以长 ALPN 列表构造；登记
「SNI>768」面在真实客户端不可达，
真形为 CH≤768+大 client flight。

## before 读数

match4/fork7/静默3（11 形，基线版 emit_asm 复跑）：

- a1/a2/a3/a8 match（rc0，negotiated
  alpn=h2/h2/h2/空，peer 空链，echo
  hello-srv 三端同形）。
- a4/a5/a6 fork 静默：rc0 同、echo
  同，peer serial_hex ASM 为签名 OID
  hex、interp 为真 serial（逐字节
  首差在 serial_hex 值）。
- a7/a10/a11 fork 响亮：ASM rc=-11
  （SIGSEGV，stdout 空，客户端 echo
  空），interp rc0 全对。帧溢出实证
  （a11 双证书链 flight 溢出同形）。
- a9 fork 响亮：ASM rc1、客户端
  TLSV1_ALERT_DECRYPT_ERROR，interp
  rc0。CH>768 基线本就不拷贝，故
  RSA>2048 客户端 CertificateVerify
  验签失败为既有面（a7/a10 段错误
  掩盖之；实施后 a7/a10 同转此响亮
  形），响亮拒非静默，本段登记残差
  不修（深密码路径另段）。
- after：match8/fork3/静默0，fork
  仅 a7/a9/a10 RSA>2048 CV 响亮面；
  a11 双链 match（溢出根除实证）。
- emit_c a1：rc1 err、客户端 EOF，
  weak-stub 响亮形不变。

证据 known-fork-registry-tls01-
evidence-20261223.jsonl 46 行
（before 23+after 23，11 形×2 端+
emit_c 1；before 为基线 3e7ab37 版
emit_asm 复跑），md5
57757553495c6c9dca5c23b638f6bca7。
脚本 .tmp/tls01/probe.py 不入仓。

## 实施计划

1. emit_asm：删 hello 拷贝/改指针块，
   只留 ALPN 拷贝；缓冲恒为堆 65536。
2. emit_asm peer serial：去多余 inc，
   version 在场取 child1、无 version
   取 child0。
3. probe after 静默0（RSA>2048 CV
   响亮残差明列）；pin
   入 test（mtls RSA4096 ASM + serial
   exact + 长 ALPN negotiated）；
   full suite；登记 KF-TLS-01 gaps
   更新（不退役：flaky 登记面仍在，
   stale/consecutive_red 不动）。
