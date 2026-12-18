# RESULT ruili-c B 类 DER 族扩面 (2026-12-17)

基线：`ruili-c` 头 `a14259591fe721c6916a89a7691bc5053cf9d523`，本机
`~/workspace/ocaml-sci`，工作树干净，未连 25027，OCaml 5.3.0/dune
3.25.0，TMPDIR 指 workspace。全量基线 552 passed; 0 failed（tls
mtls 预存 flaky）。muse relay 60335 裁定 B 类按建议序扩面，本段
为序 1 DER 族 9 名；bcrypt 镜像不直连、RSA 照镜像为后续段口径。

提交链：checkpoint `0b3ed46`（3 族探针 + 2 pin 改 core 值）→
实现 `5cf7a1c`（lib/emit_c.ml +677/-2）→ 本 RESULT。

## 扩面名清单（9 core）

- `sa_ecdsa_p256_public_key_from_spki`：SPKI 校验 ecPublicKey +
  P-256 OID，BIT STRING 去 0x00，p256 点验（含压缩点解压，
  sqrt 指数 (p+1)/4），写 64B xy；任一不符返 1，out 不动。
- `sa_ed25519_public_key_from_spki`：Ed25519 OID，BIT STRING
  恰 33B 首字节 0，写 32B pk；不符返 1。
- `sa_ed25519_seed_from_pkcs8`：SEQ[version, alg, OCTET]，OID
  校验，内层 OCTET 恰 32B 写 seed；不符返 1。
- `sa_rsa_jwk_to_spki`：n/e base64url（无 pad，含 `=` 返 1）
  解码组装 SPKI；先写 out_len，cap 不足返 9，out null 返 1，
  成功 0；解码空/坏返 1 且 out_len 不动。
- `sa_rsa_spki_to_jwk`：SPKI 或裸 PKCS#1 取 n/e（首子 tag
  自动判别，SPKI 递归剥 BIT STRING），JSON
  `{"kty":"RSA","n":..,"e":..}`；out_len/9/1 口径同上。
- `sa_x509_spki` / `sa_x509_subject`：证书 DER 取 TBSCertificate
  内 SPKI / subject Name 全字节；解析失败返 1 且 out_len 不动，
  cap 口径 x509_write_out（out_len 先写，cap 不足 9，out null 1）。
- `sa_x509_subject_cn`：subject 内找 CN OID 55 04 03，值 tag
  限 0x0c/0x13/0x16/0x14；无 CN 时 out_len 清零返 3，解码坏
  返 1。
- `sa_x509_public_key`：SPKI alg OID→algo 码（rsa 1/ec 2/
  ed25519 3/rsa-pss 4，未知返 1），algo u32 先于 write_out
  写出（cap 9 时 algo 已写），写 BIT STRING 内容（去 0x00）。

形态：`sa_cx_der_*` helper 块（DER reader/children/OID/int
magnitude/rsa public 递归/base64url/write_out/cert parts +
p256 域运算 8x32 limb double-and-add mulmod），仅当 9 名之一
被声明时发出；core 定义 SA_CORE_LINK（GNU/Clang weak，余
static），arity 不符回落 weak stub，与既有 core 同构。语义逐字
镜像 lib/interp.ml：单字节 tag、定长至两字节 long form（非最
小长度照收、indefinite 拒）、der_children 全子元素校验后前缀
匹配（额外子元素忽略）、out/out_len/algo 写序与失败码
0/1/3/9、失败时 out 不清零不动。JWK 组装内容 ≥65536 时
der_len_bytes 越 0x82 形，解释器抛错收 1 且 out_len 未写，
C 同口径先判后写。零新链接依赖（仅 libc malloc/free）。

## 探针

新增 3 族例，源先经解释器 `sa run` 核期望（ok/rc=0）再入
test：core_der_spki（26 检查：未压缩/压缩/偶压缩点、坏点
out 不动、坏曲线、截断、ed spki 坏 OID、pkcs8 坏内层）、
core_der_rsa_jwk（38 检查：小/大 roundtrip 逐字节、PKCS#1
入、cap 9 + out_len、pad `=` 与坏 DER out_len 不动、空 n、
mod4=1）、core_der_x509（43 检查：spki/subject/cn/public_key
长度与字节、cap/algo 写序、截断 out_len 不动、无 CN 返 3、
坏 CN tag、未知 algo、rsa/ed algo 码）。B 盘点两 pin 改
core 值：core_der_rsa_jwk_pin（r=0/out_len=31）、
core_der_x509_cn_pin（r=1/out_len 不动，和 78）。

fail-before 全量 **549 passed; 6 failed; 0 skipped**，FAIL 正是
3 族例 + 2 pin + tls mtls 预存 flaky。
pass-after 全量 **555 passed; 0 failed; 0 skipped**（552 基线 + 3 族例，tls mtls 本轮通过），无新失败名。

手工 build-c 三例 `-std=c99 -pedantic-errors -Wall -Wextra`
零警告全过；core_der_x509 ASan/UBSan 无报告（SA alloc 泄漏
除外，既有 release 泄漏类）。

## 残差

- rsa_parse_public SPKI 递归剥层深度随输入长线性，C 栈帧
  小但无上限（解释器同为递归）；超深嵌套 SPKI 可栈溢出，
  登记未设限（设限即偏离镜像）。
- 长度/cap 以 int64 口径镜像（解释器 Int64.to_int 截断）；
  超大正 cap 声明为 u64 时高位翻负返 9，与解释器一致。
- B 类余 13 名按序待扩：AES-GCM → Ed25519 → ECDSA → RSA
  PKCS1 → bcrypt 镜像 → unicode。
- weak stub 哨兵、abort-vs-sentinel、AGENTS.md deferred、
  emit_asm 分叉等前段残差未变。

代推请求：请 muse 代推分支 `ruili-c` 本头并 ls-remote 回读
（fine token ref API 不能上传对象，未自行推送）。
