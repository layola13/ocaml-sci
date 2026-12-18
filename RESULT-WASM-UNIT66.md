# RESULT-WASM-UNIT66 — 完整度续：crypto 四合

Muse DM 64367 派单 unit66
hmac_sha1 2 名 + hmac_sha256 2 名 +
rsa_pkcs1 2 名 + x509_subject 2 名
（完整度优先续）。
基线头 e270039f，普查 1942/1942，
test_wasm 76/76，宿主缺口 182 名。
四族 8 名清，缺口审计 182→174。
先查动态拼名：四族宿主此前无任何
注册（hmac/rsa/x509 与既有
crypto/tls/ssh 族均无部分注册，
非单元 58 式误计），本单元新实现。

## 66a hmac_sha1（远端 01daca10，DM 64381）

sa_hmac_sha1/sa_hmac_sha1_hex 入
pure 宿主（PURE_NAME 扩
sa_hmac_sha1，不吞 sha512）：
node createHmac，raw 20B /
hex 40B 小写。镜像 interp：
len<=0 读空（bytes_of_ptr）、
out/out_len null→1、hex 先存
out_len 后 cap→9 且 cap 检在
null 参检之前、坏 out_len ptr
抛错崩溃镜像（mem_store 未捕获）、
坏 key/msg/out ptr→1。
examples/hmac_sha1.sa 221 检查
双路 ok（RFC2202 四向量全字节+
hex+空/负长+null/cap 边参）。
缺口 182→180。

## 66b hmac_sha256（远端 b1ec369a，DM 64384/64385）

sa_hmac_sha256/sa_hmac_sha256_hex
入 pure 宿主（PURE_NAME 扩
sa_hmac_sha256）：raw 32B /
hex 64B 小写，检查序同 66a。
examples/hmac_sha256.sa 341 检查
双路 ok（RFC4231 五向量含 131B
大钥全字节+hex+空/负长+
null/cap 边参）。缺口 180→178。

## 66c rsa_pkcs1（远端 0175bc22，DM 64392）

sa_rsa_pkcs1_verify/sign 入 pure
宿主（PURE_NAME 扩
sa_rsa_pkcs1_）：hash_alg 0/1/2=
sha256/384/512 DigestInfo 前缀、
精确 digest 长；SPKI/裸 PKCS#1
公钥、PKCS#8/裸 PKCS#1 私钥
自动识别镜像 interp der reader
（尾随子元素忽略、INTEGER 量级
剥前导零、负拒）；k=模数量级长，
k<前缀+digest+11 或 k>512→1；
verify 先清 out_valid（坏 ptr
崩溃镜像）、slen!=k 或 s>=n→
状态 0 valid 0、EMSA 全比；
sign out_len 存后 cap→9、
out null→1。BigInt modexp。
examples/rsa_pkcs1.sa 328 检查
双路 ok（2048 位钥 sha256 签名
全字节+sha384/512 往返+512 位
钥 sha512 过大→1+伪造 513 字节
模数→1+篡改/错 digest/slen/
s=n/坏钥/EC SPKI/null/cap 边参）。
缺口 178→176。

## 66d x509_subject（远端 01ac3abe，DM 64395）

sa_x509_subject/subject_cn 入
pure 宿主（PURE_NAME 扩
sa_x509_subject，不吞 spki/
public_key/validity）：subject 写
Name 元素全 TLV，cn 写 CN 值
内容；证书部件镜像
x509_cert_parts（外层 SEQ 精确、
tbs 子元素、可选 [0] 版本剥、
subject 第五）；CN 扫描镜像
x509_subject_cn（RDN 须 SET、
ATV SEQ(oid,值)、CN 值 tag
UTF8/Printable/IA5/Teletex
否则→1、无 CN→存 out_len 0
回 3、首 CN 胜）；写出序
x509_write_out（out_len null→1、
存长、超 cap→9、out null→1）；
clen<0/null 证书→1 且 out_len
不动。derRead 增 start 偏移供
de_full 重构（既有调用方无感）。
examples/x509_subject.sa 185 检查
双路 ok（openssl 自签真证书
subject 全字节+CN、合成证书
四种 CN tag/BMP 拒/无 CN→3/
多值 RDN/无版本/坏 RDN/尾随/
截断/cap/null 边参）。
缺口 176→174，四族清零。

## 验证

dune build -j2 rc0，test_wasm
76/76，普查复跑 1942/1942 全
pass（3m35s）无回归。契约项
未动。披露：句柄/ptr 既有口径
延续；hmac/rsa/x509 坏 out_len
或 out_valid ptr 崩溃镜像同
interp。剩余缺口 174 名：
2 名族 22 个（env_current/
fmt_f64/fs_create/fs_make/
fs_read/fs_set/idmap_get/
idmap_set/io_write/io_writev/
keyring_available/keyring_get/
keyring_remove/keyring_set/
mem_copy/pty_ioctl/str_trim/
string_last/string_pad/string_to/
term_raw/thread_local）+
1 名族 130。未跟踪
tools/__pycache__/、wasm_probe.txt
未提交。
