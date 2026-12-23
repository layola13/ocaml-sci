# PROBE ruili-c KF-NBR-01 sa_growvec 守卫（2026-12-24）

依据 muse relay 89059「第十九段入账
f864de56 suite1715/0。下一段自选。」基线
f864de56d1718d6e8a117273eb638bb8cef87fac
（第十九段头，suite1715/0/0，登记 23/0/18
change_log59，478 match328/mismatch0/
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
sa_bytes_buffer/sa_env/sa_idmap/sa_idset。
sa_growvec 九名（new/len/reserved/capacity/
is_empty/data_ptr/push/extend_from_slice/
free）为未覆盖的句柄头 + elem 切片邻簇：
PQ7 只修了 new 负/超帽与 push 满、extend
溢出三点，elem_size=1 的 new 在 interp/
emit_c 被 i63 溢出判误杀 panic1216（ASM
正常）、null gv 与 free 后访问 ASM/emit_c
SIGSEGV 或静默读旧头、push 写越 reservation
三端三形，可真推进。一般 null-OOB 与累积
超帽维持登记。

方向（interp 真值；分歧处循前段先例）：
new elem1 正常（cap/rsv 公式不变，负
elem/max 与真溢出仍 panic1216，零 elem/
零 max 合法）；null gv：len/reserved/
capacity/is_empty/push 响亮
error[Runtime]: sa_growvec_<名>: bad
pointer argument rc1，data_ptr 响亮
load from non-pointer，free 空操作，
extend 空 slice 返 null、null slice 响亮
bad pointer argument；free 后（头毒化
rsv=-1 标记）：访问/push/data_ptr/二次
free panic105 null or invalid pointer
dereference，extend 空 slice 仍返 gv；
push 写界：offset=len*elem（elem i63 归一）
须 0<=offset 且 offset+写宽<=rsv，否则
panic1215 growvec push exceeds
reservation（写宽 1/2/4/其余 8，elem0/3/5
在界内旧形保留，满 cap 仍 1215 先判）；
extend 非空/负长 panic1216 extend
overflow 旧形保留。

probe 64 形三端同源码（期望 rc+slot/buf
字节，脚本 .tmp/gv1/probe.py 不入仓，静默
=同 rc 异 stdout，单形 8s 上限）：before
match31/fork33/静默3——静默3 全为 elem1
new panic1216 掩盖 extend 文案差
（p21/p22/p63，interp/emit_c reservation
overflow 对 ASM extend overflow，修 elem1
后 extend 本体文案三端同）；fork 非静默30
（elem1 new 误杀 p08/p20/p35/p49-p53/
p58-p60 共 11、null gv ASM/emit_c
SIGSEGV p27-p33/p36 共 8、free 后/二次
free ASM/emit_c 读旧头或 SIGSEGV/UAF
p37-p43 共 7、push 越界 interp panic101
对 ASM SIGSEGV 对 emit_c 静默写或 SIGSEGV
p46/p48/p62 共 3、残差 p64 new elem
2^40 max1 interp/emit_c calloc panic1217
对 ASM mmap 懒分配 ok，超帽/heap 残差
登记不硬修）。正常面 p01-p07/p09-p19/
p23-p26/p34/p44-p45/p47/p54-p57 before
三端 ok（含 elem0/3/5 写宽、伪造头
len、extend 空返 null/返已 free gv）。

证据 known-fork-registry-gv1-evidence-
20261224.jsonl 64 行（before）md5
82319bf3222a29342d9f0fc309bce501；实施后
补 after 64 行。
