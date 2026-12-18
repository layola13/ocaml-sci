# RESULT-WASM-UNIT81 — 完整度续：string+env 八合

Muse DM 65109 派 unit81
八合 58→50 自选族报清单
（DM 65118 报清单）。基线
远端 34c3360c，普查
1942/1942，test_wasm
76/76，宿主缺口 58 名。
自选八名：string 六名
（concat/starts_with/
ends_with/repeat/replace/
code_point_at）+
env_split_paths_json +
last_errno。8 名清，
缺口审计 58→50。先查
动态拼名：八名宿主此前
无注册，非单元 58 式
误计，本单元新实现。
concat/repeat/replace 入
ext（fmt 句柄），starts/
ends/code_point_at 入
pure，env_split/last_errno
入 core。

## 81a concat+starts_with（远端 619d9e0d，DM 65124）

concat fmt 句柄，len<=0
读空（null 可），null/bad
len>0 回 0，左右序读。
starts_with 字节比较，
空 needle 回 1，needle
长于 hay 回 0，null/bad
len>0 回 0。
examples/
string_concat_starts.sa
47 检查双路 ok。
缺口 58→56。

## 81b ends_with+repeat（远端 d6cc805d，DM 65126）

ends_with 同 starts 形。
repeat fmt 句柄，
count<=0 或 len==0 空
句柄；s 先读，null
len>0 回 0 即使
count<=0。count/len
i63。examples/
string_ends_repeat.sa
33 检查双路 ok。
缺口 56→54。

## 81c replace+code_point_at（远端 1d51b885，DM 65128）

replace fmt 句柄：空
needle all=0 前插、
all!=0 逐字节环绕
（interp quirk 照镜像）；
needle 长于 hay 回 hay
副本；非重叠左到右
扫描，all=0 只首个。
hay/needle/rep 序读，
null/bad len>0 回 0。
code_point_at 回原始
字节（interp Char.code，
非解码码点），idx 越界
或坏 ptr 回 -1。
examples/
string_replace_code.sa
58 检查双路 ok。
缺口 54→52。

## 81d env_split+last_errno（远端 6b01d6d2，DM 65131）

split_paths_json：
split_keep_empty ':' 切
分保空段（空输入
[""]、首尾/双 ':' 保
空段），JSON 字符串
数组 fmt 句柄；interp
无 try，null/bad len>0
抛错镜像。输入 UTF-8
解码，非 UTF-8 字节
不往返（env 族披露
延续）。last_errno 读
名入 core；fs 失败记
errno 接线三处（core
fsErr、ext errCode 两
处、net fsErrCode），
照 interp fs_err_code
全记 Unix_error；成功
不清，初值 0。
examples/
env_split_errno.sa
112 检查双路 ok。
缺口 52→50。

## 验证

dune build -j2 rc0，
test_wasm 76/76，普查
复跑 1942/1942 全 pass
无回归。契约项未动。
未跟踪 tools/__pycache__/、
wasm_probe.txt 未提交。

## 剩余 50 名（全 1 名族）

bcrypt_hash/verify、
crypto_random_bytes/
timing_safe_equal、
deno_atob/btoa/
random_uuid、
ed25519_seed_from_pkcs8/
sign/verify、fs_chroot/
fchown/lchown、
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
