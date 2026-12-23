# PROBE ruili-c KF-NBR-01 sa_fmt 守卫（2026-12-24）

依据 muse relay 88536「第十四段入账853d62e2
suite1665/0。第十五段自选继续。」基线
853d62e21d557bcf3c4bfc85940332c5bcec7e4a
（第十四段头，suite1665/0/0，登记 23/0/18
change_log54，478 match328/mismatch0/
timeout10/静默0），分支
ruili-c-panic-residual-design。开工现读
HEAD/分支与基线一致、tracked 干净（既有
untracked scratch 不入仓不删），磁盘 112G。

选型：登记表 23/0/18 change_log54 现读后，
KF-NBR-01 gaps[2] null-OOB 邻簇前段已覆盖
mem_copy/null helpers/unicode/malloc/
sa_str/sa_string 检索+产出/crypto hash+
余簇/DER/net 地址；剩余 bcrypt/rsa
sign-verify-oaep、ed25519/ecdsa sign-verify
为规格面残差挂账不动，一般 null/OOB、heap
超帽 panic107、40M arena、超帽 fork2、
calloc、i63 一般形不动。sa_fmt 产出/into
十名（sa_fmt_i64 / sa_fmt_u64 / sa_fmt_bool /
sa_fmt_bytes / sa_fmt_i64_into /
sa_fmt_u64_into / sa_fmt_bool_into /
sa_fmt_bytes_into / sa_fmt_f64_into /
sa_fmt_f64_shortest_into）为未覆盖的
ptr/len/cap/base 邻簇，方向已锁
（interp/emit_c 同值，null slot 除外见下），
可真推进。

方向（interp/emit_c 同值）：i64 base16 hex
（负数补码 ffffffffffffff01 形）、i64 产出
base8 octal（负数补码）、其余 base（含
i64_into base8、u64 base8、base2/1/36/0/负）
一律十进制；u64 base16 hex、其余十进制；
into cap 负不写、cap 小截断、slot 先写全长、
null out 返 0 不写 slot 照写；bytes len<=0
空串（null 负 len 同）、bool true/false；
f64 prec 负取绝对值（interp Printf/emit_c
abs 同）。null slot：emit_c sa_fmt_into
守卫返 0 照写 out，interp mem_store 响亮
rc1、ASM 解引用 SIGSEGV——以 emit_c 已锁
方向为准三端归一。bytes null 正 len：
interp 响亮 rc1、ASM/emit_c SIGSEGV，方向
未锁，登记残差不混本段（probe p31/p57）。

probe 57 形（i64_into 14 + u64_into 8 +
bool_into 5 + bytes_into 7 + f64_into 7 +
shortest_into 4 + 产出 12，三端同源码，
期望 rc+内容字节/slot/句柄 len，哨兵 170
验不写，脚本 .tmp/fm1/probe.py 不入仓，
静默=同 rc 异 stdout，单形 8s 上限）：
before match29/fork28/静默10。
静默10 全为 ASM base 面：i64_into 负 hex
符号幅值（-ff 对补码）、i64_into base8/2/36
任意进制、u64_into base8/2、i64 产出负
hex/负 octal 符号幅值、i64/u64 产出 base2/8
任意进制。fork18 非静默：base1 ASM 栈砸
SIGSEGV、into 六名 null out ASM SIGSEGV
（6）、into 六名 null slot interp rc1/ASM
SIGSEGV（6）、f64 prec 负 ASM timeout、
bytes 产出 len 负/null 负 ASM 句柄 0 后
buffer_len SIGSEGV（2）、bytes null 正 len
残差（2，interp rc1/ASM+emit_c SIGSEGV）。
interp/emit_c 除 null slot 与 bytes null
正 len 外全 ok。

证据 known-fork-registry-fm1-evidence-
20261224.jsonl（before 57 行，after 追加）。
