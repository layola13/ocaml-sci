# RESULT-WASM-UNIT83 — 完整度续：thread+num_checked 八合

Muse DM 65174 预派 unit83
八合 42→34 自选族报清单
（DM 65186 报清单）。基线
远端 1ef63191，普查
1942/1942，test_wasm
76/76，宿主缺口 42 名。
自选八名：thread 五名
（as_pthread_t/
current_id/
into_pthread_t/
raw_pthread_join/
yield_now）+ num_checked
三名（add/sub/
mul_checked）。8 名清，
缺口审计 42→34。先查
动态拼名：八名宿主此前
无注册，非单元 58 式
误计，本单元新实现。
thread 入 ext（pthread
旁），num_checked 入
core（assert_eq 旁）。

## 83a current_id+yield_now（远端 edbc6876，DM 65189）

current_id interp 为
getpid，宿主 process.pid
（值进程定义、形同：
正、跨调用稳定）。
yield_now 恒 0。
examples/
thread_current_yield.sa
5 检查双路 ok。
缺口 42→40。

## 83b as+into（远端 5cbb14b1，DM 65193）

存句柄本身 u64；0 存 0
回 2；null out 双路
崩溃 rc1（interp
mem_store Runtime_error，
宿主 throw 镜像，
stderr 形异披露）。
examples/
thread_as_into.sa
12 检查双路 ok。
缺口 40→38。

## 83c raw_join（远端 624d7a01，DM 65195）

out 先存 u32 0；raw 0/
未知句柄回 2；已知存
u32 结果并消费回 0；
句柄键 63 位截断照
interp；null out 双路
崩溃 rc1。同族接线：
ext pthread_spawn 现
记录 entry 结果供 join
消费（interp
thread_results 形，
非函数 entry 记 0），
sa_pthread_join 既有形
不动。examples/
thread_raw_join.sa
14 检查双路 ok（含
结果 -1/超 u32 截断、
二次 join 回 2）。
缺口 38→37。

## 83d num_checked（远端 a083143f，DM 65197）

精确 BigInt 结果 i64
范围校验，判定与
interp 分支检查一致。
溢出镜像 Panic_exn
9001：stderr 逐字等，
exit 169。examples/
num_checked.sa 17 检查
双路 ok；六组溢出探针
（add/sub/mul 双向边界
含 -1*min）双路 rc169
stderr 逐字等。
缺口 37→34，八名清零。

## 验证

dune build -j2 rc0，
test_wasm 76/76，普查
复跑 1942/1942 全 pass
无回归。契约项未动。
未跟踪 tools/__pycache__/、
wasm_probe.txt 未提交。

## 剩余 34 名（全 1 名族）

bcrypt_hash/verify、
fs_chroot/fchown/lchown、
host_is_bun、
if_nametoindex、
ifaddrs_json、mfind_u32/
u8、monotonic_ns、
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
unicode_normalize、
x509_public_key/spki/
validity（均 sa_ 前缀）。
