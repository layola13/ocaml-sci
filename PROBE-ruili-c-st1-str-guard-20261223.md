# PROBE ruili-c KF-NBR-01 sa_str_* 簇守卫（2026-12-23）

依据 muse relay 87825「第七段入账后第八段自选
继续，probe 先行、静默0为门、残差挂账不碰」。
基线 0ef1a757c5b40997ff999462e35c4bf68212934b
（第七段 KF-NBR-01 gaps null 面 mem_copy/
nonoverlapping/sa_mem_set 头，已推
layola13/ocaml-sci 远端回读一致，suite1595/0/0，
登记 23/0/18 change_log47，478 match328/
mismatch0/timeout10/静默0），分支
ruili-c-panic-residual-design，工作区
~/workspace/ocaml-sci-panic-residual-design。
开工现读 HEAD/分支一致、tracked 干净（既有
untracked scratch 不入仓不删）、磁盘 112G 可用。
登记表现读 23/0/18。不推送、不发 relay、不改
水位（完工后 watch 核推回读汇报 muse）；不碰
held 项（residual11、inventory166/169、resweep99
收尾、ococ hello、27 机器事项、SAB）；残差挂账
不动（count/len 极大 i63、40M arena、超帽 fork2、
calloc、一般 null-OOB 待裁面不自决规格）。

选型：KF-NBR-01 gaps[2] null-OOB 面子簇
sa_str_* 十名（is_ascii / eq_ignore_ascii_case /
utf8_validate / utf8_char_count / utf8_char_at /
utf8_char_at_byte / utf8_lossy_next /
utf8_char_range_at / trim_ascii_start_index /
trim_ascii_end_len，同一 ASM 块）。排除：
KF-DIR-05 held 随 166；KF-LDN-01/02
writev/sendmsg 待实施批（residual24/25 held 邻）；
KF-SIG-01 SIGPIPE 翻向无裁定；KF-NBR-04/05
shapes 陈旧纯证据；PAN/TMO 登记等价与 flaky
无真推进面；KF-TLS-01 残差待裁（RSA>2048、
销登记阈值 N）；sa_string_* 产出型邻簇（concat/
repeat/pad/replace 等分配面）方向与帽面交织，
不在本段。sa_str_* 方向已锁：interp
bytes_of_ptr len<=0 作空串（ptr 不查）、null
正 len 抛后各名 catch 守卫值（is_ascii0/eq0/
validate1/count0/char_at3/char_at_byte3/
lossy1/range3/trim0）；emit_c sa_cx_st_in
i63 归一、bad=(len>MAX 或 len>0 且 null)、
n=len>0?len:0，同值。既有 core pin 只测
interp/emit_c 双端（neg/null 形已在），ASM
端未测。ASM 现形：十名全无符号 jae/jz 循环，
负 len 作极大无符号越界读（多形静默错值：
扫到非 ascii/非法 utf8/非空白即错返），null
正 len 直接解引用 SIGSEGV；eq 双负不等长
cmp jne 误判不等（双端双空串相等）。

probe 34 形×三端同源码（期望值编码 ok/rc42、
slot 哨兵 99 验清零，脚本 .tmp/st1/probe.py
不入仓，静默=同 rc 异 stdout）：before
match12/fork22/静默11。
- match12：p01/p05/p10/p13/p16/p19/p30/p31
  正常形、p07 eq 一负一正（ASM cmp 不等恰合）、
  p14 count 负（ASM 越界 decode 失败恰返 0，
  值合但读越界，仍须守卫）、p33/p34 负 idx
  （三端同守卫值，面界对照）。
- 静默10（段内）：p02 ascii 负、p06 eq 双负
  不等长、p09 eq null 双负、p11 validate 负、
  p17 char_at 负、p20 char_at_byte 负、p22
  lossy 负、p24 range 负、p26 trim_start 负、
  p28 trim_end 负，ASM bad 对两端 ok，同 rc42。
- 非静默 fork11：p03/p04 ascii null、p08 eq
  null 正、p12 validate null、p15 count null、
  p18 char_at null、p21 char_at_byte null、
  p23 lossy null、p25 range null、p27/p29
  trim null，ASM SIGSEGV（rc-11）对两端 ok。
- 残差 fork1：p32 i63（见下），静默形。

残差挂账不动：p32 sa_str_is_ascii len=2^62
interp i63 截断负作空串返 1、emit_c i63 归一
负 n=0 返 1、ASM 正数大 len 越界扫返 0
（静默形）。属 len/cnt 极大/i63 待裁登记，
本段不自决 i63 归一规格，响亮/静默形已探
登记，不阻塞段内闸（段内静默口径除 p32）。
null out slot、wild 非 null ptr、超帽正数
len、40M arena、calloc ASM 面维持待裁/
一般 null-OOB 登记。

实施方向（镜像既有两端守卫值，仅 ASM）：
十名入口有符号 len 判：len<=0 作空串语义
（is_ascii1/eq 双空1 一空0/validate0/count0/
char_at3/char_at_byte3/lossy1/range3/trim0，
slot 清零形不变）；len>0 且 ptr null 作 bad
语义（is_ascii0/eq0/validate1/count0/char_at3/
char_at_byte3/lossy1/range3/trim0）。正常形
路径不加逐字节检查，只入口常数判。

证据 known-fork-registry-st1-evidence-
20261223.jsonl before 34 行 md5
9c1cda2138851a5f26d7655addea2c16。
