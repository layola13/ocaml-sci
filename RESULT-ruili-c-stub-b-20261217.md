# RESULT ruili-c B 类纯重面盘点 (2026-12-17)

基线：`ruili-c` 头 `abd66e8cded0cdd4e68fdf3c96d6238a51540072`，本机
`~/workspace/ocaml-sci`，工作树干净，未连 25027，OCaml 5.3.0/dune
3.25.0，TMPDIR 指 workspace。全量基线 538 passed; 1 failed（tls
mtls 预存 flaky）。本段只盘点 + 探针钉现状，不扩面；扩面排序与
工作量报 muse 裁定。A 类已扩面完工，C 类 muse 裁定不镜像。

提交链：checkpoint `5f7d31a`（7 族探针入 test_sci）→ 本 RESULT。

B 类 22 名出处：stub-pure 段分类表
（`~/workspace/ocaml-sci-tmp/stubfreq/categories.json`），prog 和
25、calls 59 与登记一致（动态口径 stub_surface 68 + match_stub
20 例）。下表 prog/calls 为该口径。

## B 类清单（22 名，按族）

### DER 解析/转换族（9 名）——纯解析，无密码运算

| 名 | prog | calls | 解释器语义要点 |
|---|---|---|---|
| sa_ecdsa_p256_public_key_from_spki | 1 | 4 | SPKI DER 校验 ecPublicKey+P-256 OID，BIT STRING 去 0x00 前缀，p256_point_xy 验点在曲线上（含压缩点解压），写 64B xy；任一不符返 1 |
| sa_ed25519_public_key_from_spki | 1 | 3 | SPKI 校验 Ed25519 OID，BIT STRING 恰 33B 且首字节 0，写 32B pk；不符返 1 |
| sa_ed25519_seed_from_pkcs8 | 1 | 2 | PKCS8 SEQ[version, alg, OCTET]，OID 校验，内层 OCTET 恰 32B 写 seed；不符返 1 |
| sa_rsa_jwk_to_spki | 1 | 3 | n/e base64url（无 pad，含 `=` 返 1）解码→DER 组装 SPKI；先写 out_len，cap 不足返 9，out null 返 1，成功 0 |
| sa_rsa_spki_to_jwk | 1 | 2 | rsa_parse_public 取 n/e→JSON `{"kty":"RSA","n":..,"e":..}` base64url；out_len/9/1 口径同上 |
| sa_x509_spki | 1 | 2 | 证书 DER 取 TBSCertificate 内 SPKI 元素全字节写出；解析失败返 1，cap 口径 x509_write_out |
| sa_x509_subject | 1 | 1 | 同上取 subject Name 全字节 |
| sa_x509_subject_cn | 1 | 1 | subject 内找 CN OID 55 04 03 解码文本；无 CN 时 out_len 清零返 3，解码坏返 1 |
| sa_x509_public_key | 1 | 1 | SPKI alg OID→algo 码（rsa 1/ec 2/ed25519 3/rsa-pss 4，未知返 1），写 BIT STRING 内容（去 0x00）+ out_algo u32 |

镜像成本：解释器 der_* 约 160 行（interp.ml:4823–4984）+ x509_*
约 150 行（5417–5560）+ base64url 约 70 行（8175–8240）+
p256_point_xy 约 30 行。C 镜像估 600–800 行，无表、无依赖，
与 A 类 core 同构。直连系统库无必要（libcrypto X509 解析语义
与解释器的宽容度不同：解释器只走固定子元素路径、不验签不验
链，OpenSSL d2i 会拒更多输入）。

### AES-GCM 族（2 名）

| 名 | prog | calls | 语义要点 |
|---|---|---|---|
| sa_aes_gcm_encrypt | 1 | 3 | key 16/32、nonce 12、aad/data 任意长；out=ct‖tag16，先写 out_len=dlen+16，cap 不足 9，参数坏 1 |
| sa_aes_gcm_decrypt | 1 | 2 | dlen<16 返 1；tag 不符返 4（不写 out）；out_len=dlen-16 先写 |

镜像成本：解释器 aes_* 约 145 行（7780–7924，含 GHASH），
sbox 表 256B。C 镜像估 300–400 行。libcrypto EVP_aes_*_gcm
可直连，但须 -lcrypto 链接口径（见下）。

### Ed25519 族（3 名）

| 名 | prog | calls | 语义要点 |
|---|---|---|---|
| sa_ed25519_public_key | 1 | 1 | seed 32B→pk 32B（SHA512 clamp + 基点乘），null 返 1 |
| sa_ed25519_sign | 1 | 2 | seed+msg→sig 64B，确定性（RFC8032） |
| sa_ed25519_verify | 1 | 2 | out_valid 先清零 u32；解码失败返 1，验签不过返 0 且 valid=0，过 valid=1 |

镜像成本：ed_* 约 250 行（7925–8174），域运算复用 p256_*_m
通用模运算（5791–5817），另需 SHA512 约 95 行（7673–7766）。
C 镜像估 600–800 行（与 ECDSA 共用域核心时边际约 400 行）。

### ECDSA P-256 族（3 名，from_spki 在 DER 族）

| 名 | prog | calls | 语义要点 |
|---|---|---|---|
| sa_ecdsa_p256_verify | 2 | 5 | pk 64B xy + msg（内部 SHA256）+ sig 64B rs；out_valid 先清零；点/签名域外返 1，验不过 0/valid=0 |
| sa_ecdsa_p256_verify_prehashed | 1 | 1 | 同上但入参为 32B digest |
| sa_ecdsa_p256_sign | 1 | 2 | priv 32B 域内校验，RFC6979 确定性 nonce（HMAC-SHA256），写 rs 64B；priv 0 或 ≥n 返 1 |

镜像成本：p256_* 约 330 行（5627–5960）+ SHA256 约 160 行
（7461–7618）+ HMAC 约 15 行。C 镜像估 700–900 行；与 Ed25519
共用域核心后两族合计估 1000–1200 行。

### RSA PKCS1 族（2 名）

| 名 | prog | calls | 语义要点 |
|---|---|---|---|
| sa_rsa_pkcs1_verify | 1 | 5 | key DER（SPKI/PKCS1 公钥）+ hash_alg 0/1/2=SHA256/384/512 + digest + sig；out_valid 先清零；slen≠k 或 s≥n 返 0/valid=0（非错误）；k>512 或 k 太小返 1；EMSA 全字节比对 |
| sa_rsa_pkcs1_sign | 1 | 4 | 私钥 DER 取 n/d，EMSA 编码后 raw modexp（无 CRT、无盲化）；先写 out_len=k，cap 不足 9 |

镜像成本：bn_* 约 270 行（4985–5250，不含素数生成）+
rsa_parse_* 约 60 行（4924–4984）+ emsa 约 15 行。C 大数
modexp 镜像估 500–700 行。注意解释器 sign 无盲化/CRT，
镜像须照抄语义而非「更安全」实现，否则差分对拍（确定性
签名逐字节）仍过但时序面不同——登记，不在本段裁定。

### bcrypt 族（2 名）

| 名 | prog | calls | 语义要点 |
|---|---|---|---|
| sa_bcrypt_hash | 2 | 4 | cost 4..31（u32 掩码），out_len 先清零后写 60，cap<60 返 9；**salt 读 /dev/urandom，非确定性纯函数**；60 字符 $2b$ 文本 |
| sa_bcrypt_verify | 2 | 4 | out_match 先清零 u32；hash 长≠60 或不以 $2 开头返 1；60 字符但 libcrypt 不可处理（未知 minor/cost 越界/盐非字母表）返 0/match=0；$2x$ 符号扩展 bug 仿真 |

镜像成本：lib/bcrypt.ml 534 行（含 Blowfish pi 表 1042 字
约 4KB）。C 镜像估 600–800 行 + 表。sci 原路线是 libxcrypt
crypt_r/crypt_gensalt_rn，本机 libcrypt.so.1 + crypt.h 在；
直连 -lcrypt 可省镜像，但 $2x$ 仿真与错误码映射须逐项对拍，
且 hash 的 urandom salt 在 C 侧走 crypt_gensalt_rn 语义等价。

### unicode 族（1 名）

| 名 | prog | calls | 语义要点 |
|---|---|---|---|
| sa_unicode_normalize | 1 | 5 | form 0..3=NFC/NFD/NFKC/NFKD；len≤0 返 0（先于 form 校验）；两遍式：cap 不足只返 needed 不写；**form 非法或 UTF-8 非法 panic 1402（非错误码）** |

镜像成本：逻辑约 285 行（7175–7460）+ unicode_data.ml
2589 行/231KB（Unicode 15.0 分解/组合/ccc 表，Hangul 算法
生成）。C 镜像须生成等价表（估源 150–250KB）+ 逻辑约
500 行。ICU unorm2 本机在（libicuuc.so.74 + 头），但数据
版本与解释器 15.0 表可能漂移、panic 语义须外层仿真，
直连差分风险最高。

## 直连系统库口径（裁定项）

本机 libcrypto.so.3（OpenSSL 3.0.13，头在）、libcrypt.so.1、
libicuuc.so.74 均在。直连的代价不在本机可用性，在链接口径：
生成 C 现只依赖 libc（+ sa_math 的 -lm，A 段已裁定用户自带）。
core 定义是 weak 符号，真 sa_std runtime 强符号可覆盖；但
core 定义若调用 libcrypto，链接步仍须 -lcrypto 才能解析，
即使用户链了 runtime 覆盖——除非 core 定义整族不发、改走
「声明 + 用户链 runtime/libcrypto」路线，那等于不扩面。
另 OpenSSL 语义宽容度与解释器多处不同（DER 严格性、RSA
k 上限、ECDSA 点校验、bcrypt $2x$），直连须逐名差分钉
差异面，工作量不比镜像省多少。建议：镜像路线（与 A 类
同构、零新链接依赖），libcrypto 直连不取；bcrypt 可单议
-lcrypt（sci 原路线）或镜像，二选一请 muse 裁定。

## 哨兵碰撞风险

21 名返 i32 status，解释器码集 {0,1,3,4,9}，哨兵 -1 不碰撞，
程序查 status 即知失败——风险在 out 参数不写：out_valid/
out_match/out_len/out_algo 与 out 缓冲保持调用前内容。
程序若预置 valid=1 或复用上一轮 out_len，stub 后读到陈旧
「有效/长度」，是安全相关静默错（验签族最甚）。unicode
返 i64 needed≥0，哨兵 -1 不碰撞，但作长度用会变巨值。
bcrypt_hash 哨兵 -1 且 out_len 不写，同陈旧长度风险。
探针以 slot 预置 77 钉「r=-1 且 out 不动」现状。

## 探针（钉现状，非扩面）

新增 7 例 emit_c 探针，解释器值手工 `sa run` 核实（见
test_sci 注释）：stub_b_ecdsa_verify（解释器 r=1/valid=0）、
stub_b_bcrypt_verify（r=0/match=0）、stub_b_rsa_jwk_to_spki
（r=0/out_len=31）、stub_b_aes_gcm_encrypt（r=0/out_len=16）、
stub_b_ed25519_public_key（r=0/pk[0]=0x03）、
stub_b_x509_subject_cn（r=1/out_len 不动）、
stub_b_unicode_normalize（needed=2）。生成 C 全走 weak stub：
r=-1、out 槽不动（和 76），unicode 哨兵 -1。

## 读数

全量 **545 passed; 1 failed; 0 skipped**（538 基线 + 7 新
探针全 ok），唯一 FAIL `tls server asm 1302 mtls openssl`
预存 flaky，无新失败名。本段无实现改动，探针即钉现状。

## 扩面排序建议（报 muse 裁定）

按「镜像成本低、族覆盖全、无新链接依赖」排序，每段含
探针差分 + 镜像 + 全量回归：

1. **DER 族 9 名**（1 段）：纯解析，估 C 600–800 行，
   一次清掉 B 类四成名字与 x509/spki 全部面。
2. **AES-GCM 2 名**（1 小段）：估 300–400 行，独立无共享。
3. **域核心 + Ed25519 3 名**（1 段）：域运算 + SHA512 +
   ed，估 600–800 行，为 ECDSA 铺路。
4. **ECDSA 3 名**（1 段）：复用域核心 + SHA256/HMAC，
   边际估 400–600 行。
5. **RSA PKCS1 2 名**（1 段）：大数 modexp，估 500–700 行。
6. **bcrypt 2 名**（1 段）：镜像估 600–800 行 + pi 表；
   或 -lcrypt 直连（裁定项，见上）。
7. **unicode_normalize 1 名**（1–2 段）：表生成 + 逻辑，
   源体积最大、panic 语义特殊，放最后。

合计 7–8 段清 B 类 22 名。频次面 prog 和 25/calls 59，
单名最高 ecdsa_verify 2 prog/5 calls，价值在族完整与
验签哨兵风险，不在热度。

## 残差

- B 类扩面未做，排序与 -lcrypt 口径待 muse 裁定。
- bcrypt_hash 非确定性（urandom salt），扩面探针只能钉
  格式/verify 回环，不能逐字节差分。
- RSA sign 解释器无盲化/CRT，镜像照抄与否待裁定。
- weak stub 哨兵、abort-vs-sentinel、AGENTS.md deferred、
  emit_asm 分叉等前段残差未变。

代推请求：请 muse 代推分支 `ruili-c` 本头并 ls-remote 回读
（fine token ref API 不能上传对象，未自行推送）。
