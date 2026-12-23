# PROBE ruili-c KF-NBR-01 sa_idmap/sa_idset 守卫（2026-12-24）

依据 muse relay 88842「第十八段入账
d658b59b suite1705/0/0。第十九段自选
继续。」基线
d658b59b6532b5a8014818fbca2afc273cdeec23
（第十八段头，suite1705/0/0，登记 23/0/18
change_log58，478 match328/mismatch0/
timeout10/静默0），分支
ruili-c-panic-residual-design。开工现读
HEAD/分支与基线一致、tracked 干净（既有
untracked scratch 不入仓不删）。不推送、
不发 relay、不改水位；不碰 held 项
（residual11/21/24/25、inventory166/169、
resweep99、ococ hello、27、SAB）；残差
挂账不动。

选型：现读登记表 KF-NBR-01 gaps[2] 后，
前段已覆盖 mem_copy/null helpers/unicode/
malloc/sa_str/sa_string 检索+产出/crypto
hash+余簇/DER/net 地址/sa_fmt/sa_global/
sa_bytes_buffer/sa_env。sa_idmap/sa_idset
十七名（new/free/set/set_u64/get/get_u64/
has/remove/len/clear + new/free/add/has/
remove/len/clear）为未覆盖的句柄表 +
value ptr/len + cap/out 槽邻簇：interp/
emit_c 句柄共享 next_handle（base 100000）
且 set 走 sa_cx_st_in 守卫方向，ASM 句柄
自 1 分表计数、colls 16/entries 1024 帽、
value 走 64K glob arena 无界、null 槽
解引用，可真推进。一般 null-OOB 与累积
超帽维持登记。

方向（interp=emit_c 真值；分歧处循
gl1/env 先例）：句柄 0 返 1、unknown/dead/
跨表返 3；new 返 0 且句柄精确共享计数
（首 100000、次 100001，map/set 同池）；
set 负 vlen 归一空、null 负/0 存空、null
正 len 与 vlen 超 DATA_MAX 返 1 不存/保旧
（unknown 句柄先返 3）；value 拷贝（改源
不影响、大值 70000、覆写累积不溢 arena）；
get cap 小/0/负返 9 且 olen 先写、cap 负
不拷贝、null out buf 跳拷贝、miss olen
写 0 返 3、unknown olen 不动返 3；null
out 槽/olen 在写点响亮
error[Runtime]: store to non-pointer rc1
三端同文（unknown/miss-get_u64 不写点返
3/1 不响亮）；free 后 dead 返 3、新建句柄
递增且空表；多表 20 活、多条目 2000
不触帽。

probe 64 形三端同源码（期望 rc+slot/buf
字节，脚本 .tmp/id1/probe.py 不入仓，静默
=同 rc 异 stdout，单形 8s 上限）：before
match39/fork25/静默10——段内静默9（ASM
句柄自 1 精确值 p01/p02/p03/p21、get cap
负无符号拷贝返 0 p45、colls16 帽 p59/p60、
entries1024 帽 p61/p62），fork 非静默14
（ASM set 负/null 负 vlen rep 拷贝
SIGSEGV p33/p37、interp null 正 len
Runtime 与 ASM SIGSEGV 对 emit_c 返 1
p34/p35、interp 超界 panic101 p38、ASM
arena 累积溢出 SIGSEGV p41、ASM get null
out buf SIGSEGV p47、null 槽 interp 响亮
rc1/ASM SIGSEGV/emit_c 跳过返 0 p49-p55）；
残差 2 形：p63 句柄 bit63（i63 截断命中
对 ASM 全宽 miss，静默1）、p64 set vlen
2^62（i63 截断负作空对 ASM SIGSEGV），
len/句柄极大/i63 待裁登记不硬修。
p40 大值 70000 before 三端 ok（ASM arena
溢出写进相邻 BSS 未被本形读出，仍按
无界写修 heap bump）。

证据 known-fork-registry-id1-evidence-
20261224.jsonl 64 行（before）md5
7fda1fa9955f81157381de4f6a56755d；实施后
补 after 64 行。
