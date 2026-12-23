# PROBE ruili-c KF-NBR-01 sa_global 守卫（2026-12-24）

依据 muse relay 88607「第十五段入账2cb872be
suite1675/0。第十六段自选继续。」基线
2cb872be806f1e48175e4241befa5894a277d5a0
（第十五段头，suite1675/0/0，登记 23/0/18
change_log55，478 match328/mismatch0/
timeout10/静默0），分支
ruili-c-panic-residual-design。开工现读
HEAD/分支与基线一致、tracked 干净（既有
untracked scratch 不入仓不删），磁盘 111G。

选型：登记表 23/0/18 change_log55 现读后，
KF-NBR-01 gaps[2] null-OOB 邻簇前段已覆盖
mem_copy/null helpers/unicode/malloc/
sa_str/sa_string 检索+产出/crypto hash+
余簇/DER/net 地址/sa_fmt；剩余 bcrypt/rsa
sign-verify-oaep、ed25519/ecdsa sign-verify
为规格面残差挂账不动，一般 null/OOB、heap
超帽 panic107、40M arena、超帽 fork2、
calloc、i63 一般形不动。sa_global 六名
（sa_global_u64_add / sa_global_u64_set /
sa_global_u64_set_once / sa_global_u64_get /
sa_global_bytes_set / sa_global_bytes_get）
为未覆盖的 key ptr/len、value ptr/len、
cap、out slot 邻簇，可真推进。既有测试
global_null_forks（emit_c）与 asm global
null crash/store miss/empty shapes 已把
ASM 分叉钉为现状，本段归一后同步核正。

方向：负 klen/vlen 归一空串（interp
bytes_of_ptr len<=0 与 emit_c sa_cx_st_in
同）；bytes_get cap 负返 9、olen 先写、
不拷贝，null out buf 跳拷贝返 cap 判定
（interp/emit_c 同）；miss 返 3 slot/olen
写 0，hit 返 0；key/value 拷贝入表
（改原 buffer 不影响，interp/emit_c 同，
bytes 面 ASM 已拷贝、u64 面 ASM 只存指针）。
null key/value 正 len：emit_c sa_cx_st_in
bad 返 1 不入表、slot 不动，interp 现为
响亮 rc1 expected pointer——以 emit_c 已锁
守卫方向为准三端归一（fm1 null slot 先例，
interp 镜像 emit_c）。null out slot/olen：
interp/emit_c 同为响亮 rc1
error[Runtime]: store to non-pointer，
ASM 镜像同文同 rc。len/cap 极大与 i63
截断形（klen/cap=2^62，interp/emit_c
截断负作空/9、ASM 原值）方向未锁，
登记残差不混本段（probe p58/p59）。

probe 59 形（u64 set/get 15 + add 7 +
set_once/get slot 7 + bytes 27 + huge
null 2 + key mutate once 1 + 残差 2，
三端同源码，期望 rc+slot/内容字节，
哨兵 170 验不写、slot 预置 777 验不动，
脚本 .tmp/gl1/probe.py 不入仓，静默=同
rc 异 stdout，单形 8s 上限）：
before match20/fork39/静默14。
静默12（段内）全为 ASM：负 klen 存
unmatched len 空 get miss（set/add/
set_once/bytes_get 等 6）、u64 key 只存
指针改 buffer 后 hit/miss 反转（3）、
bytes cap 负无符号放行全写返 0。
fork27 非静默：null key/value 正 len
interp 响亮 rc1/ASM 存 null 返 0 或
miss 3 或解引用 SIGSEGV（bytes 面）、
null slot/olen ASM SIGSEGV（7）、
bytes null buf/负 klen/负 vlen ASM
SIGSEGV（6）。残差 p58/p59 静默2。
emit_c 全形 ok；interp 除 null 正 len
响亮外全 ok。

证据 known-fork-registry-gl1-evidence-
20261224.jsonl（before 59 行，after 追加）。
