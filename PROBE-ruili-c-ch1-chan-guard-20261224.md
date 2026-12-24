# PROBE ruili-c KF-NBR-01 sa_chan 守卫（2026-12-24）

依据 muse relay 89183「第二十段入账
e421c837 suite1725/0。下一段自选最弱面
即开工。」基线
e421c8371a236384378d19b461198582230fa25e
（第二十段头，suite1725/0/0，登记 23/0/18
change_log60，478 match328/mismatch0/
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
sa_bytes_buffer/sa_env/sa_idmap/sa_idset/
sa_growvec。sa_chan 八名（make/send/recv/
len/cap/destroy/close/select）为未覆盖的
句柄表邻簇：interp/emit_c 为共享
next_handle（基 100000）+ 哈希/链表真表
（send/recv/select 对 unknown 句柄
chan_of 自创队列、cap 只记不执法、close
后 send panic109、select send 不查
closed），ASM 为 64 槽别名表
（slot=(h-1)&63、每槽 64 消息环覆盖、
句柄自 1 起、len/cap/destroy/close 只认
alive 槽），null 指针面 emit_c 静默跳过、
ASM SIGSEGV、interp 响亮，可真推进。
一般 null-OOB 与累积超帽维持登记。

方向（interp 为准对齐 emit_c/ASM）：
句柄基 100000 顺序分配（跨族共享计数
ASM 残差明列）；cap i63 归一只记不执法，
send 无界队列 FIFO 双字消息；unknown/
0/负/2^62/bit63 句柄 i63 归一后
send/recv/select 自创队列（len 随后可读、
cap 仍 3），len/cap unknown 返 3 不写槽，
destroy/close unknown 返 3、0 返 1；
destroy 后 send/recv 自创新队列，close
后 send panic109、recv 排空、select send
不查 closed；select count i63 归一
（负/2^62 归一负走 default/blocked），
op=0 recv、其余 send，default 时
out_index=-1 且 out_closed 不动，blocked
返 1073741824 两槽不动；null 指针响亮
同 interp 文：make/recv/len/cap/select
out 槽 error[Runtime]: store to
non-pointer rc1，send null value 与
select null cases/ops/slots
error[Runtime]: sa_chan_<名>: bad pointer
argument rc1（closed send 先 panic109），
len/cap unknown 时 null 槽仍返 3。

probe 66 形三端同源码（期望 rc+slot
字节，脚本 .tmp/ch1/probe.py 不入仓，静默
=同 rc 异 stdout，单形 8s 上限）：before
match33/fork33/静默20——静默20 全为 ASM
槽别名/环覆盖/句柄基差（句柄精确值
p01/p13、cap 2^62 未归一 p04、65/70/200
消息环覆盖 p09/p11/p66、65/130 chan
别名覆盖 p12/p65、unknown/0/负/2^62/
bit63 自创队列 len 返 3 p19/p20/p22/
p24/p25/p27/p28、destroy 后自创 p30、
select count 负/2^62 无符号扫 p50/p51/
p63、select unknown 自创 p52）；fork
非静默13（null 槽/value/cases/ops/slots
interp 响亮对 ASM SIGSEGV 对 emit_c
静默跳过 p06/p36/p38-p42/p57-p62 共 13）。
正常面 before 三端 ok 含 FIFO、recv 空
closed=1、64 消息、unknown len/cap/
destroy/close 返 3、close panic109 与
排空、select recv/send/default/blocked/
op2/第二就绪/closed send。

证据 known-fork-registry-ch1-evidence-
20261224.jsonl 66 行（before）md5
125c2d999616a5a7a161bcd80d91f1fd；实施后
补 after 66 行。
