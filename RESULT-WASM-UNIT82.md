# RESULT-WASM-UNIT82 — 完整度续：ed25519+crypto+deno 八合

Muse DM 65134 预派 unit82
八合 50→42 自选族报清单
（DM 65148 报清单）。基线
远端 60acfbf0，普查
1942/1942，test_wasm
76/76，宿主缺口 50 名。
自选八名：ed25519 三名
（seed_from_pkcs8/sign/
verify）+ crypto 两名
（random_bytes/
timing_safe_equal）+ deno
三名（atob/btoa/
random_uuid）。8 名清，
缺口审计 50→42。先查
动态拼名：八名宿主此前
无注册，非单元 58 式
误计，本单元新实现。
ed25519/crypto 入 pure，
deno 三名 fmt 句柄入 ext。

## 82a sign+verify（远端 bd65f0dc，DM 65153）

sign node RFC 8032 确定性
签名字节等 interp
ed_sign。verify BigInt
全镜像 interp ed_verify：
cofactorless 方程、pk/R
解码 None→1、S>=L→
valid 0/status 0、valid
先置零后查参。node/
OpenSSL 对小阶/非规范
编码会分叉，故不用。
examples/
ed25519_sign_verify.sa
159 检查双路 ok（RFC
向量 1/2、篡改、S=L、
坏 pk/R、null/负参）。
缺口 50→48。

## 82b seed+random（远端 b2513b2a，DM 65155）

seed_from_pkcs8 镜像
interp der reader：尾随
子/alg 参数/version 值
忽略，坏 OID/内层长/
oct tag/尾垃圾→1。
random_bytes len0
null→0、null→1、负长
→6；interp 读
/dev/urandom，宿主
node CSPRNG。examples/
ed25519_seed_random.sa
146 检查双路 ok。
缺口 48→46。

## 82c btoa+atob（远端 e0af609c，DM 65156）

ext fmt 句柄。btoa 标准
带填充 base64。atob
镜像 interp
base64_decode_exn：长须
4 倍数、'=' 仅组位
2/3 且任意组（AB=C、
中段填充 quirk 照
镜像），无效回 0。
len<=0 读空；null/bad
len>0 双路崩溃镜像
（探针实证 rc1）。
examples/
deno_btoa_atob.sa
74 检查双路 ok。
缺口 46→44。

## 82d uuid+timing（远端 715fed58，DM 65168）

random_uuid ext fmt
句柄 v4 形，失败回 0。
timing_safe_equal pure：
out 先置零、双负长空读
算等、null len>0 回 1。
examples/
deno_uuid_timing.sa
99 检查双路 ok。
缺口 44→42，八名清零。

## 验证

dune build -j2 rc0，
test_wasm 76/76，普查
复跑 1942/1942 全 pass
无回归。契约项未动。
未跟踪 tools/__pycache__/、
wasm_probe.txt 未提交。

## 剩余 42 名（全 1 名族）

bcrypt_hash/verify、
fs_chroot/fchown/lchown、
host_is_bun、
if_nametoindex、
ifaddrs_json、mfind_u32/
u8、monotonic_ns、
num_add/mul/sub_checked、
pty_kill/pid/poll/
pts_number/read/resize/
spawn/try_wait/write、
rsa_generate_keypair/
jwk_to_spki/
oaep_sha256_decrypt/
spki_to_jwk、std_read、
std_url_parse、
task_monitor/net_wait、
test_debug_i64/
fallible_i32_value、
thread_as_pthread_t/
current_id/
into_pthread_t/
raw_pthread_join/
yield_now、
unicode_normalize、
x509_public_key/spki/
validity（均 sa_ 前缀）。
