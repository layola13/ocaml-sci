# PROBE ruili-c KF-NBR-01 sa_string_* 检索子簇守卫（2026-12-23）

依据 muse relay 87921「第八段入账 1f655836
suite1605/0。第九段自选继续，probe 先行静默0
为门。」基线
1f65583606bcd955de549d47967935d53de54d17
（第八段 KF-NBR-01 gaps null-OOB sa_str_* 十名
头，已推 layola13/ocaml-sci 回读，suite1605/0/0，
登记 23/0/18 change_log48，478 match328/
mismatch0/timeout10/静默0未解释0），分支
ruili-c-panic-residual-design，工作区
~/workspace/ocaml-sci-panic-residual-design。
开工现读 HEAD/分支一致、tracked 干净（既有
untracked scratch 不入仓不删）、磁盘 112G 可用；
登记表现读 23/0/18。不推送、不发 relay、不改
水位（完工后 watch 核推回读汇报 muse）；不碰
held 项（residual11/21/24/25、inventory166/169、
resweep99 收尾、ococ hello、27 机器事项、SAB）；
残差挂账不动（len/from 极大 i63、40M arena、
超帽 fork2、calloc、一般 null-OOB 待裁面不自决
规格）。

选型：KF-NBR-01 gaps[2] null-OOB 面子簇
sa_string_* 检索九名（index_of / index_of_fold /
index_rel / last_index_of / last_byte / index_byte /
starts_with / ends_with / code_point_at，同一
ASM 块；index_stat 恒 0 三端同值不在内）。
第八段排除 sa_string_* 时指产出型邻簇
（concat/repeat/pad/replace/case/from_* 分配面
与帽面交织），本段只取只读检索子簇，方向已锁：
interp bytes_of_ptr len<=0 作空串（ptr 不查）、
null 正 len 抛后各名 catch 守卫值（index 系 -1、
starts/ends 0、code_point_at -1）；emit_c
sa_cx_st_in i63 归一、bad=(len>MAX 或 len>0 且
null)、n=len>0?len:0，同值。from 语义两端亦同：
index/last 空针返 start=min(from,hlen 归一)
（from 负返 from 本身）、非空针 from 负返 -1；
index_rel/index_byte 先判 from>hlen 原始有符号
返 -1（先于 bad），rel 结果负返 -1；last_byte
from 负返 -1。既有 core_string_text pin 只测
interp/emit_c 双端（neg/null 形已在），ASM 端
未测。ASM 现形：九名全无符号 ja/jae/jbe 比较，
负 len 作极大无符号越界读或误判、null 正 len
直接解引用 SIGSEGV；另 code_point_at 失败
mov eax,-1 零扩展，i64 返 4294967295 而非 -1
（idx 负/越界静默错值）。

probe 52 形×三端同源码（期望值编码 ok/rc42，
脚本 .tmp/sg1/probe.py 不入仓，静默=同 rc 异
stdout）：before match15/fork37/静默25。
- match15：p01/p10/p13/p19/p26/p31/p36/p42/p47
  正常形、p07 index from 负非空针、p14 rel
  from 负空针（两端 r=-1 返 -1，ASM 无符号
  预判恰 -1）、p18 rel from>hlen null 预判、
  p29 last_byte hlen 负、p34 index_byte from
  负、p44 ends hlen 负（ASM 越界读恰误判 0，
  值合读越界，仍须守卫）。
- 静默24（段内）：p02 index hlen 负、p03
  nlen 负、p04 双负不等长、p08 from 负空针、
  p11 fold nlen 负、p15 rel hlen 负、p16 rel
  nlen 负、p20 last nlen 负、p21 hlen 负、p22
  双负、p23/p24 last from 负（空针/非空）、
  p27 last_byte from 负、p30 from 负5 hlen
  负、p32 index_byte hlen 负、p35 from 负5
  hlen 负、p37 starts nlen 负、p38 hlen 负、
  p39 双负、p43 ends nlen 负、p45 双负、p48
  code_point len 负、p50 idx 负、p51 idx 越界
  （后二为 eax -1 零扩展），ASM bad 对两端 ok，
  同 rc42。
- 非静默 fork12：p05/p06 index null hay/ndl、
  p09 双 null 双负、p12 fold null、p17 rel
  null、p25 last null、p28 last_byte null、
  p33 index_byte null、p40/p41 starts null
  hay/ndl、p46 ends null、p49 code_point null，
  ASM SIGSEGV（rc-11）对两端 ok。
- 残差 fork1：p52 i63（见下），静默形。

残差挂账不动：p52 sa_string_index_of 空针
from=2^62 interp Int64.to_int 截断负、emit_c
i63 归一负，start 返 -2^62；ASM 正数大 from
start 钳 hlen 返 6（静默形）。属 len/from 极大/
i63 待裁登记，本段不自决 i63 归一规格，形已探
登记，不阻塞段内闸（段内静默口径除 p52）。
null out slot、wild 非 null ptr、超帽正数 len、
产出型 sa_string_* 邻簇、40M arena、calloc
ASM 面维持待裁/一般 null-OOB 登记。

实施方向（镜像既有两端守卫值，仅 ASM）：
indexof 共享核入口归一 hlen/nlen<=0 为 0、
任一归一正长且 ptr null 返 -1、start 有符号
min(from, hlen 归一)、空针返 start、from 负
非空返 -1；index_rel 预判改有符号 from>hlen
原始值；last_index_of 同归一/bad、start 有符号
min、空针返 start、start 负非空返 -1；
last_byte 归一/bad、endpos 有符号 min、循环
有符号下界；index_byte 预判有符号 from>hlen
原始值先于归一/bad、from 负返 -1；starts/ends
双归一、任一 bad 返 0；code_point_at len<=0
或 null 返 -1 且失败返全宽 rax -1。正常形
路径不加逐字节检查，只入口常数判。

证据 known-fork-registry-sg1-evidence-
20261223.jsonl before 52 行 md5
835514633aa6ee6859a7a322767a2234。
