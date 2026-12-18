# RESULT-WASM-UNIT84 — 完整度续：rsa+x509+unicode 八合

Muse DM 65224 派 unit84
八合 34→26 自选族报清单
（DM 65232 报清单）。基线
远端 0a3fd24a，普查
1942/1942，test_wasm
76/76，宿主缺口 34 名。
自选八名：rsa 四名
（generate_keypair/
jwk_to_spki/
oaep_sha256_decrypt/
spki_to_jwk）+ x509 三名
（public_key/spki/
validity）+ unicode_
normalize。8 名清，缺口
审计 34→26。先查动态
拼名：八名宿主此前无
注册，非单元 58 式误计，
本单元新实现。全入 pure
宿主（rsa_pkcs1/x509_
subject 旁，cert parts
泛化 validity/subject/
spki 三件）。

## 84a jwk/spki 双名（远端 a1d2e60f，DM 65239）

无填充 base64url（'=' 无
效、len%4=1 无效），
der_int 幅值规则（去前导
零、最高位符号垫），
SPKI/裸 PKCS#1 双入，
JSON kty/n/e。坏输入回 1
且 out_len 不动；成功先
存长，cap 回 9，out
null 回 1。examples/
rsa_jwk_spki.sa 38 检查
双路 ok。缺口 34→32。

## 84b oaep/generate 双名（远端 fd9a9ce3，DM 65260）

OAEP 手工 MGF1-SHA256 +
BigInt modexp 字节镜像：
out_len 先清零，负长/
null 指针/钥解析失败回
1，解析后失败全回 4
（clen≠k、k<66、k>512、
c≥n、em[0]≠0、label
hash、PS 扫描），成功存
长后 cap 回 9、out null
回 1。generate even
1024..4096、e=65537，
node keygen SPKI+PKCS#8，
双 len 先清零后存长，
任一超 cap 回 9、任一
out null 回 1、失败回 5。
examples/rsa_oaep_
generate.sa 44 检查双路
ok（生成对 pkcs1 sign/
verify 交叉验；interp
keygen 纯 OCaml 4m29s，
wasm 0.67s）。缺口
32→30。

## 84c spki/public_key 双名（远端 66e68375，DM 65262/65263）

spki 写 SPKI 元素全
TLV，序同 subject。
public_key algo rsa/ec/
ed25519/rsa-pss =
1/2/3/4，未知 oid 回 1；
bits 须 BITSTRING 且
unused=0；algo u32 先存
后写出，cap 回 9 保留
algo。subject 既有形
回归双路 ok。examples/
x509_spki_public.sa 35
检查双路 ok。缺口
30→28。

## 84d validity/normalize 双名（远端 8b92c7ae，DM 65267）

validity UTCTime
yy<50→20yy、GenTime
全年份，Z 形精确长，
字段域 mo 1..12、dy
1..31、hh≤23、mi≤59、
ss≤60，Hinnant 日数
i64 unix 秒。normalize
len≤0 回 0 先于 form
校验；form 0..3 =
NFC/NFD/NFKC/NFKD；
严格 UTF-8（过长/代理/
超 U+10FFFF 拒）；两遍
needed 长，cap 足且 out
非 null 才写。坏 form/
UTF-8 Panic 1402 镜像：
stderr 逐字等 rc250。
披露：node Unicode 数据
版本与 interp 表在新
码点可能分叉。
examples/x509_validity_
unicode.sa 40 检查双路
ok + 四组 panic 探针
双路等。缺口 28→26，
八名清零。

## 验证

dune build -j2 rc0，
test_wasm 76/76，普查
复跑 1942/1942 全 pass
无回归。契约项未动。
未跟踪 tools/__pycache__/、
wasm_probe.txt 未提交。

## 剩余 26 名（全 1 名族）

bcrypt_hash/verify、
fs_chroot/fchown/lchown、
host_is_bun、
if_nametoindex、
ifaddrs_json、mfind_u32/
u8、monotonic_ns、
pty_kill/pid/poll/
pts_number/read/resize/
spawn/try_wait/write、
std_read、std_url_parse、
task_monitor/net_wait、
test_debug_i64/
fallible_i32_value
（均 sa_ 前缀）。
