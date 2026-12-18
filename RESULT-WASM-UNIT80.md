# RESULT-WASM-UNIT80 — 完整度续：idset+growvec 八合

Muse DM 65071 预派 unit80
八合 66→58 自选族报清单
（DM 65093 报清单）。基线
远端 cdf85182，普查
1942/1942，test_wasm
76/76，宿主缺口 66 名。
自选八名：sa_idset_new/
free/add/has/remove/len/
clear 七名 +
sa_growvec_reserved
（补齐 growvec 族）。
8 名清，缺口审计 66→58。
先查动态拼名：八名宿主
此前无注册，非单元 58 式
误计，本单元新实现。
全入 ext 宿主（idmap 旁）。

## 80a idset new+free（远端 9efe874e，DM 65094）

interp 句柄 0→1、缺席
句柄→3、free 后再 free
→3。句柄共享宿主计数器
（interp next_handle 同
共享；跨族数值可撞，沿
披露）。examples/
idset_new.sa 9 检查双路
ok。缺口 66→64。

## 80b idset add+has（远端 8b9fec5d，DM 65095）

句柄 0→1、缺席→3 且
has out 不动；key 原始
u64；重复 add 成功。
examples/idset_add.sa 19
检查双路 ok。缺口
64→62。

## 80c idset remove+clear（远端 da0ab941，DM 65096）

句柄 0→1、缺席→3；
remove 缺席 key→3；
clear 清空留句柄。
examples/idset_remove.sa
20 检查双路 ok。缺口
62→60。

## 80d idset len+growvec reserved（远端 763ca27f，DM 65097）

len 句柄 0→1、缺席→3，
out 不动。reserved 读头
rsv 页取整预留字节
（new 存入）。examples/
idset_len.sa 15 检查双路
ok。缺口 60→58。

## 验证

dune build -j2 rc0，
test_wasm 76/76，普查
复跑 1942/1942 全 pass
无回归。契约项未动。
未跟踪 tools/__pycache__/、
wasm_probe.txt 未提交。

## 剩余 58 名（全 1 名族）

bcrypt_hash/verify、
crypto_random/timing、
deno_atob/btoa/random、
ed25519_seed/sign/verify、
env_split、fs_chroot/
fchown/lchown、host_is、
if_nametoindex、
ifaddrs_json、last_errno、
mfind_u32/u8、
monotonic_ns、num_add/
mul/sub、pty_kill/pid/
poll/pts/read/resize/
spawn/try/write、
rsa_generate/jwk/oaep/
spki、std_read/url、
string_code/concat/ends/
repeat/replace/starts、
task_monitor/net、
test_debug/fallible、
thread_as/current/into/
raw/yield、
unicode_normalize、
x509_public/spki/
validity（均 sa_ 前缀）。
