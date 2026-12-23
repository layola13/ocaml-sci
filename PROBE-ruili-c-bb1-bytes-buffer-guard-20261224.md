# PROBE ruili-c KF-NBR-01 sa_bytes_buffer 守卫（2026-12-24）

依据 muse relay 88672「第十六段入账9a555918
suite1685/0/0。第十七段自选未覆盖邻簇继续,
残差不动。」基线
9a555918d7f8071e966982990a7e882ff45d465f
（第十六段头，suite1685/0/0，登记 23/0/18
change_log56，478 match328/mismatch0/
timeout10/静默0），分支
ruili-c-panic-residual-design。开工现读
HEAD/分支与基线一致、tracked 干净（既有
untracked scratch 不入仓不删），磁盘 111G。

选型：登记表 23/0/18 change_log56 现读后，
KF-NBR-01 gaps[2] null-OOB 邻簇前段已覆盖
mem_copy/null helpers/unicode/malloc/
sa_str/sa_string 检索+产出/crypto hash+
余簇/DER/net 地址/sa_fmt/sa_global；剩余
bcrypt/rsa sign-verify-oaep、ed25519/ecdsa
sign-verify 为规格面残差挂账不动，一般
null/OOB、heap 超帽 panic107、40M arena、
超帽 fork2、calloc、i63 一般形不动。
sa_bytes_buffer 七名
（sa_bytes_buffer_new / _append /
_append_byte / _data / _len / _clear /
_free）为未覆盖的 handle/ptr/len/cap 邻簇，
可真推进。既有 core_string_state 已把
interp/emit_c 表语义钉死（负 len append
返 0、double free/append-after-free/
unknown 999 返 2、len 0、data null），
ASM 面未同步。

方向：interp 与 emit_c 一致为表语义——
句柄查表，未知/已 free 句柄 append/
append_byte/clear/free 返 2、len 返 0、
data 返 null（句柄判定先于 len/null
判定）；append 负 len 归一空返 0，null
ptr 负/0 len 返 0，null ptr 正 len 与
len 超 DATA_MAX（1073741824）返 1 且
内容不变；append 拷贝入表（改原 src
不影响），data 指针指向表内存储（改
data 后 append 再读可见，emit_c/ASM 同，
interp intern 缓存别名分叉本段同步）；
容量无固定帽（interp string/emit_c
malloc 增长），ASM 现为 65536 固定块
cap 65528。ASM 分叉：句柄是裸指针，
unknown 999/huge62 解引用 SIGSEGV，
free 为 no-op（double free/after-free
全返 0 且内容仍在，静默），负 len 入
无符号 cap 判与 rep movsb（空表返 5、
有内容 SIGSEGV），超 cap append 返 5/
data null 后探针读 SIGSEGV、append_byte
返 5，len 超 DATA_MAX 返 5。len 极大
i63 截断形（2^62，interp/emit_c 截断
负作空返 0、ASM 原值）与 ASM 表活句柄
容量帽方向/容量未锁，登记残差不混本段
（probe p57/p58）。

probe 58 形（正常/增长/别名 24 + 负/null
append 10 + null 句柄 6 + unknown 句柄 7
+ free 后 8 + big byte 1 + 残差 2，三端
同源码，期望 rc+len/data 字节，脚本
.tmp/bb1/probe.py 不入仓，静默=同 rc 异
stdout，单形 8s 上限）：
before match29/fork29/静默19。
段内静默18：ASM free no-op 家族 8
（double free/append/byte/len-data/
clear/neg/nullpos after free、free 后
new 旧句柄仍活）、负/null-neg len 返 5
2、超 cap 返 5 族 4（exact-cap byte/
big-then-small/byte-after-big/unknown
free 返 0）、len 超界返 5 2、interp
data mutate 别名 2（mutate-append、
from-other-data-copy）。fork 非静默10：
ASM unknown 句柄 SIGSEGV 6、超 cap
append 后 data null 读 SIGSEGV 3、负 len
有内容 rep movsb SIGSEGV 1；残差 p57
静默1（计入静默19，段内静默18）。emit_c 全形 ok；
interp 除 data 别名 2 形外全 ok；null
句柄六形三端同。

证据 known-fork-registry-bb1-evidence-
20261224.jsonl（before 58 行，after 追加）。
