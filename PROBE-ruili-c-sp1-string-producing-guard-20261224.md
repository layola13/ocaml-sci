# PROBE ruili-c KF-NBR-01 sa_string_* 产出型子簇守卫（2026-12-24）

依据 muse relay 88086「第九段入账 ec7a57e
suite1615/0。第十段自选继续。」基线
ec7a57edd00b1af624b52c3d6ec0441fa7990ad5
（第九段 KF-NBR-01 gaps null-OOB sa_string_*
检索九名头，已推 layola13/ocaml-sci 回读一致，
suite1615/0/0，登记 23/0/18 change_log49，
478 match328/mismatch0/timeout10/静默0），分支
ruili-c-panic-residual-design，工作区
~/workspace/ocaml-sci-panic-residual-design。
开工现读 HEAD/分支与基线一致、tracked 干净
（既有 untracked scratch 不入仓不删）、磁盘
112G 可用；登记表现读 23/0/18。不推送、不发
relay、不改水位（完工后 watch 核推回读汇报
muse）；不碰 held 项（residual11/21/24/25、
inventory166/169、resweep99、ococ hello、SAB）；
残差挂账不动（len 极大 i63、40M arena、超帽
fork2、calloc、一般 null-OOB/产出型邻簇中
本段排除项不自决规格）。

选型：KF-NBR-01 gaps[2] null-OOB 面子簇
sa_string_* 产出型十名（concat / from_bytes /
from_char_code / from_code_point / to_lower_ascii /
to_upper_ascii / repeat / pad_start / pad_end /
replace，同一 ASM 块；检索九名第九段已修、
index_stat 恒 0 不在内）。第八/九段排除产出型
因分配面与帽面交织；本段只取负 len/null/
count/target/code 守卫面，方向已锁且两端同值：
interp bytes_of_ptr len<=0 作空串（ptr 不查）、
null 正 len 抛后各名 catch 返 0 句柄；emit_c
sa_cx_st_in i63 归一、bad=(len>MAX 或 len>0
且 null) 返 0、n=len>0?len:0。repeat count<=0
或 len 归一 0 返空句柄（null 正 len 先 bad 返
0）；pad target<=s 归一长或 plen 归一 0 返 s
克隆（len 负 s 空、target 正 plen 正则纯填充）；
replace nlen 负作空针（all 逐字插入）、rlen 负
作空替换、hlen 负 hay 空；from_char_code 低
8 位；from_code_point 负/代理/>0x10FFFF 返
U+FFFD。帽面（正数极大 len/count/target 分配
失败/超帽）不在本段，维持登记。ASM 现形：
十名无负 len/null 守卫，负 len 入
.Lsa_str_alloc 绕帽后 rep movsb/循环越界
SIGSEGV、null 正 len 解引用 SIGSEGV；pad
plen 负无符号 tile 读越界静默错值；replace
nlen 负走 general 路径返 hay 原样静默错值；
from_code_point movsxd edi 截断 32 位，
code=2^32+65 静默返 "A" 而非 U+FFFD。

probe 56 形×三端同源码（期望内容+长度编码
ok/rc42，句柄 0 编码 zero，脚本
.tmp/sp1/probe.py 不入仓，静默=同 rc 异
stdout）：before match16/fork40/静默6。
interp/emit_c 56 形全 ok（方向已锁证据）；
match16 为正常形与 from_char_code 负、
from_code_point 负/代理/超界、replace
nlen+rlen 双负（巧合 hay 原样）；fork40 中
静默6（p29/p36 pad plen 负、p41/p42 replace
nlen 负、p55 fcp 2^32+65、p56 i63 残差），
余 34 为 ASM SIGSEGV（rc -11）对两端 ok。
段内静默 5（p56 除外，见残差）。

残差（probe p56）：concat alen=2^62 时
interp Int64.to_int 截断负、emit_c i63 归一
负，作空串返 "def"；ASM 正数极大 alloc
超帽返 0 句柄（静默形）。同类 len/count/
target 极大正数与 i63 截断形属 len 极大/
i63 待裁登记，本段不自决，形已探登记，
不阻塞段内闸（after 预期 match55/fork1
段内静默0）。

实施方向（镜像两端，不发明新表面）：ASM
十名入口负 len 归一 0、任一归一正长且 ptr
null 返 0 句柄；repeat count 负作 0（bad
先于 count 判定）；pad len/plen 归一、
target 有符号比较（target 负返 s 克隆）、
plen 归一 0 返 s；replace 三 len 归一后走
既有空针/general 路径；from_code_point
去 movsxd edi 改全宽有符号判。正常形路径
不加逐字节检查。

证据 known-fork-registry-sp1-evidence-
20261224.jsonl 本提交 56 行（before），
实施后补 after 56 行共 112 行。
