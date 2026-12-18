# RESULT-WASM-UNIT65 — 完整度续：2 名小族四合并

Muse DM 64265 派单 unit65
aes_gcm 2 名 + assert_eq 2 名 +
ecdsa_signature 2 名 +
ed25519_public 2 名（完整度优先续）。
基线头 3dc34ac3，普查 1942/1942，
test_wasm 76/76，宿主缺口 190 名。
四族 8 名清，缺口审计 190→182。
先查动态拼名：四族宿主此前无任何
注册（aes_gcm 与既有 crypto 族、
ecdsa_signature 与单元 62
ecdsa_p256、ed25519_public 与 ssh
族均无部分注册，非单元 58 式
误计），本单元新实现。

## 65a aes_gcm（远端 fa7419f5，DM 64294）

sa_aes_gcm_encrypt/decrypt 入 pure
宿主（PURE_NAME 扩 sa_aes_gcm_）：
node crypto AES-128/256-GCM，
tag 16 尾随、nonce 恒 12 字节。
检查序镜像 interp：null/负参→1
（klen<0 不预检，落 out_len 存后
klen 16/32 检）、decrypt dlen<16→1
且 out_len 不动、out_len 先存后
cap→9、out null→1、klen 非
16/32→1、tag/AAD 不符→4 且 out
不动；坏 out_len ptr 抛错崩溃
镜像（interp mem_store 未捕获）。
examples/aes_gcm.sa 112 检查双路
ok（NIST 零钥向量 ct+tag 全字节、
空明文 tag、key32+AAD 往返、
篡改 tag/AAD→4、cap 9/恰满、
边参全形）。

## 65b assert_eq（远端 95b647ab，DM 64297）

sa_assert_eq_i64/_at 入 core 宿主
（免 lazy 加载）：相等静默 void；
不等镜像 interp Panic_exn(code,
"assert_eq") 全形——stderr 同步写
"PANIC: code=%d assert_eq"、退出
128+(code&0x7f)（bin/main.ml
口径），code 按 OCaml int 63 位
截断打印/计算；_at 的 file/line/
col 照 interp 忽略。
examples/assert_eq.sa 7 条通过断言
双路 ok（负数/i64 极值/_at）；
assert_eq_fail.sa 失败形双路
stdout/stderr/退出码逐字等
（code 109→237）；临时负 code -5
双路亦等（251，未入仓）。

## 65c ecdsa_signature（远端 b02f2c74，DM 64302）

sa_ecdsa_signature_der_to_raw/
raw_to_der 入 pure 宿主
（PURE_NAME 扩 sa_ecdsa_signature_，
复用单元 62 derRead/derChildren）：
der_to_raw 镜像 interp der_top/
ecdsa_der_int——SEQ 恰两 INTEGER、
负数/非最小前导零/量级>32/多子
元素/尾随→1，零 INTEGER→32 零
字节，长形长度接受；raw_to_der
零分量→1、最小 INTEGER+0x00
符号垫、x509_write_out 序
（out_len 存、cap→9、out null→1，
坏 ptr→1）。
examples/ecdsa_signature.sa 500
检查双路 ok（RFC6979 签名 DER
往返全字节、小/高位分量、边形
全组）。

## 65d ed25519_public（远端 7b708850，DM 64306）

sa_ed25519_public_key/from_spki
入 pure 宿主（PURE_NAME 扩
sa_ed25519_public_，不吞 seed/
sign/verify 三个 1 名族）：
seed→pk 经 node PKCS8 包裹+SPKI
导出派生（RFC8032 字节等）；
from_spki 镜像 interp der reader
（OID 1.3.101.112、BIT STRING
33B 00||pk、尾随子元素/alg 参数
忽略、长形长度接受，错 OID/
长度/unused-bits→1）。
examples/ed25519_public.sa 209
检查双路 ok（RFC8032 双向量 pk
全字节、SPKI 变体全组）。

## 收官验证

dune build -j2 rc0，test_wasm
76/76，普查复跑 1942/1942 全
pass（3m48s）无回归。契约项
未动。未跟踪 tools/__pycache__/、
wasm_probe.txt 未提交。

## 缺口剩余（182 名）

2 名族 26 个：env_current、
fmt_f64、fs_create、fs_make、
fs_read、fs_set、hmac_sha1、
hmac_sha256、idmap_get、idmap_set、
io_write、io_writev、
keyring_available/get/remove/set
（实为四族各 2）、mem_copy、
pty_ioctl、rsa_pkcs1、str_trim、
string_last、string_pad、
string_to、term_raw、thread_local、
x509_subject。其余 130 名为
1 名族（growvec 9、pty 10、
idmap/idset 余部、env 余部、
fs 余部、hash 族等）。
建议下一单元继续四合并：
hmac_sha1 2 + hmac_sha256 2 +
rsa_pkcs1 2 + x509_subject 2
（182→174，crypto/x509 线），
或 env_current + fmt_f64 +
str_trim + string_last。
