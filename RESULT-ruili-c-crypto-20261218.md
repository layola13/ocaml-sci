# RESULT ruili-c crypto_rest 整族扩面段（2026-12-18）

muse relay 61117 裁定 F 族序序 3（compress→cookie→crypto_rest）。

## 基线与提交链

- 基线：`ruili-c` 头 `71689ff82144d4a0050814fc2a09384f91352502`
  （cookie 整族，已推远程），全量基线 605 passed; 1 failed
  （tls mtls 预存 flaky，该轮两跑均中）。
- checkpoint `c915849`（3 例探针入 test_sci，替换 stub_f_sha256 pin）
- 实现 `c009ea6`（lib/emit_c.ml +1425/-4）
- 本 RESULT 提交收尾。工作树干净（套件残留两文件已删）。
- 本机 `~/workspace/ocaml-sci`，OCaml 5.3.0/dune 3.25.0，
  TMPDIR 指 workspace，未连 25027，未碰 SAB/仓 AGENTS.md/
  emit_asm/解释器。未自行推送，待主会话推送远程并回读。

## 扩面名清单（24 core）

盘点 crypto_rest 23 名 + `buf_length`（盘点归 string 组，
是 hash 句柄三名的读臂，一并扩面登记）：

- 摘要 5：sa_md5 / sa_sha1 / sa_sha256 / sa_sha384 / sa_sha512
- HMAC 5：sa_hmac_sha1 / sa_hmac_sha256 / sa_hmac_sha512 /
  sa_hmac_sha1_hex / sa_hmac_sha256_hex
- KDF 2：sa_pbkdf2_hmac_sha256 / sa_hkdf_sha256
- 随机/比较 2：sa_crypto_random_bytes /
  sa_crypto_timing_safe_equal
- 解析/转换 4：sa_pem_decode / sa_x509_validity /
  sa_ecdsa_signature_der_to_raw / sa_ecdsa_signature_raw_to_der
- RSA 2：sa_rsa_oaep_sha256_decrypt / sa_rsa_generate_keypair
- hash 句柄 4：hash_new / hash_update / hash_digest / buf_length

句柄走共享 `sa_nh_alloc`（基数 100000，与
multipart/toml/yaml/compress/cookie 同计数器，toml 交错句柄
100006 探针钉死）；hash 表 append-only 无 free（解释器
handles 表对这组名无移除）。SA_CORE_LINK，零新链接依赖
（libc only，urandom 走 fopen/fread）；DER 解析与 30-bit 肢
bignum modexp 复用 B 类 `sa_cx_der_*`/`sa_cx_bn_*` 块
（门控扩到 crypto_present）；arity 不符回落 weak stub
（手验哨兵 -1），未声明 crypto 程序零 `sa_cx_cr_`/`sa_nh_`
符号（手验）。

## 语义镜像

逐字对 interp.ml 臂：

- 摘要/HMAC：out null 返 1、数据 null 且 len>0 返 1、
  len<=0 按 bytes_of_ptr 空读（负 len 钉空摘要）；HMAC 长
  key 先摘要、块长 sha1/256=64、sha512=128。
- hex 形：out_len null 返 1 且不写；先写 need_len
  （40/64），cap<need 返 9，再查 null 返 1；小写 hex。
- pbkdf2：iterations<1 或 out_len<0 返 1；out null 且
  out_len>0 返 1；out_len=0 且 out null 返 0。
- hkdf：out_len<0 或 >255*32 返 1；空 salt 用 32 零字节；
  其余同 pbkdf2 口径。
- random_bytes：len=0 返 0（out null 亦然）；out null
  返 1；负 len 返 6（解释器 really_input_string 抛错被
  捕获）；urandom 读失败返 6。
- timing_safe_equal：out null 返 1；先清 u32 低 4 字节
  （高 4 字节不动，探针钉死）；等长且等值写 1；数据
  null 且 len>0 返 1（out 已清）；负 len 两边等长按空
  比较返 0 写 1（C 侧 alen<0 归零，解释器 bytes_of_ptr
  同）；不等长返 0。
- pem_decode：首个 BEGIN/END label 标记对；body 行 trim，
  空行与含冒号行跳过；严格 base64（4 字符组、'=' 仅组
  尾）；标记缺失返 3 且 out_len 清零；坏 base64 返 1；
  先写 out_len，cap 不足返 9，out null 返 1；负 plen
  按空读返 3。
- x509_validity：证书 DER 取 validity 两时刻，
  UTCTime（yy<50→20xx 否则 19xx）/GeneralizedTime，
  须 Z 结尾，字段范围校验（ss<=60），unix 秒 i64 双槽；
  坏证书/负 clen/null 槽返 1。
- ecdsa sig 转换：DER int 须正、最小形（非最小前导零
  拒绝）、magnitude <=32；raw 分量全零返 1；raw_to_der
  走 x509_write_out 口径（out_len null 返 1、先写长度、
  cap 返 9、out null 返 1）；der_to_raw out null 返 1。
- rsa OAEP 解密：out_len null 返 1；先清 out_len；
  负长/null 数据返 1；私钥解析失败（PKCS#8/PKCS#1 自动
  识别）返 1；clen!=k 或 k 不在 66..512 返 4；c>=n、
  em[0]!=0、lHash 不符、PS 非零/无 0x01 分隔全返 4；
  成功先写 out_len，cap 返 9，out null 返 1。
  MGF1-SHA256，raw modexp 无 CRT/盲化同解释器。
- rsa keygen：bits 1024..4096 偶数，e=65537；lens 槽
  null 返 1 且不写；先清双 lens，bits 非法返 1；
  素数生成 top-two-bits 置位 + 奇数，小素数试除
  （3..251）后 Miller-Rabin 基 2..37 前 12 素数，
  lambda=lcm(p-1,q-1)，d 由 egcd 构造，dp/dq/qinv
  同解释器；SPKI + PKCS#8 DER；先写双 lens，cap 不足
  返 9，out null 返 1；urandom 失败返 5。
- hash 三名：new 空串句柄；update 拼接出新句柄（旧
  句柄不变，未命中 self 按空串）；digest 忽略 self
  出 32 零字节句柄；buf_length 未命中返 0。

## 探针与读数

三例替换 stub_f_sha256，期望先经解释器 `sa run` 三例
ok 核实再编码入套件；摘要/HMAC/PBKDF2 期望另经 Python
hashlib 互核，HKDF 用 RFC 5869 case 1，OAEP 密文与
x509 证书由 OpenSSL 产出（1024 位 RSA、label "lbl"、
证书 2026-12-17→2036-12-14），keygen 钉参数校验 +
生成密钥 sign/verify 往返（复用 core sa_rsa_pkcs1_*）。

- core_crypto_hash 630 检查：五摘要 abc/空/负 len/null
  形、HMAC 三形、hex 两形 cap/null、pbkdf2 4096 轮
  40 字节、hkdf 42 字节 + 空 salt、timing-equal 槽宽、
  random 形、hash 句柄交错与 toml 共计数器。
- core_crypto_pem_x509 197 检查：pem 全形/错 label/
  缺 END/坏 base64/cap/null/负 plen、validity 双时刻
  与坏形、sig DER<->raw 往返与拒绝表。
- core_crypto_rsa 34 检查：OAEP 解密/错 label/短 ct/
  坏 key/cap/null、keygen 校验表/cap 9/1024 往返。

- fail-before 全量 **605 passed; 3 failed; 0 skipped**，
  FAIL 正是 3 新探针（weak stub 哨兵），无其他失败名
  （tls mtls 本轮通过）。
- pass-after 全量 **608 passed; 0 failed; 0 skipped**，
  无新失败名。
- 手工 build-c 三例 `-std=c99 -pedantic-errors -Wall
  -Wextra` 零警告；ASan+UBSan
  （-fno-sanitize-recover=all，detect_leaks=0）三例 ok
  无报告。ASan 期间抓修 small_primes 数组多一零元
  （53 素数写 54 长）致 mod_small 除零。

## 产物

- RESULT：本文件。
- bundle `~/workspace/ocaml-sci-ruili-c.bundle` 已更新
  至头，前提 30b3d93。
- 本机 df 见完工报告。

## 残差

- next_handle 跳号在 stub 同计数器生产者交错时不可
  复现（同既有族）；hash 表与解释器 handles 表跨族
  （os_user_info 等未扩面）误用未命中口径同 E 类。
- hash_update 数据 null 且 len>0：解释器 bytes_of_ptr
  抛 Runtime_error 未捕获，C 按零字节拼接出句柄，
  更安全侧分叉登记未探。
- 超大正长度小缓冲过读、63 位截断同既有 core 族
  未探；narrow-declaration 截断 ABI 分叉不变。
- keygen 4096 位未探（1024 往返 + 校验表）；素数
  生成时延随 urandom 波动，探针只钉往返不钉字节。
- partial override 分裂、weak stub 哨兵、
  abort-vs-sentinel、仓 AGENTS.md C-deferred 注记、
  emit_asm 分叉、json 空 key 崩溃对齐未变。
- 剩余 stub 约 980 名，F 类序下一段 string 组。
