# PROBE ruili-c KF-NBR-01 net 地址守卫（2026-12-24）

依据 muse relay 88421「第十三段入账
83a4a7d6 suite1655/0。第十四段自选继续。」
基线 83a4a7d68c27e672ae3134a887abcb28ee1061ad，
分支 ruili-c-panic-residual-design。开工现读
HEAD/分支与基线一致、tracked 干净（既有
untracked scratch 不入仓不删）。

选型：登记表 23/0/18 change_log53 现读后，
KF-NBR-01 gaps[2] null-OOB 邻簇剩余面中
bcrypt/rsa sign-verify-oaep、ed25519/ecdsa
sign-verify 为规格面残差挂账不动；一般
null/OOB、heap 超帽、40M arena、超帽 fork2、
calloc、i63 一般形不动。net 地址八名
（sa_net_ipv4_parse_ascii /
sa_net_ipv6_parse_ascii /
sa_net_socket_addr_v4_parse_ascii /
sa_net_socket_addr_v6_parse_ascii /
sa_net_ipv4_format_ascii /
sa_net_ipv6_format_ascii /
sa_net_socket_addr_v4_format_ascii /
sa_net_socket_addr_v6_format_ascii）为
ptr/len/cap 产出型邻簇，方向已锁且两端同值，
可真推进。

方向（interp/emit_c 同值）：parse 负 len
归一空串返 0、out 先清零（4/16/8/32 字节）、
null text 正 len 返 0、null out 返 0 不写、
len>SA_CX_DATA_MAX(1073741824) emit_c 返 0
（interp bytes_of_ptr 界外返 0）；format
cap 负作无穷大全写返 1、cap 小截断写 cap
字节返 0 且 olen=0、null addr/out 返 0
olen=0、null olen 返 0 不写。

probe 60 形（parse 四名各 6 形 + format
四名各 8 形 + parse 四名 len=2^62 各 1 形，
三端同源码，期望 rc+内容字节/slot，哨兵
170 验不写/清零，脚本 .tmp/na1/probe.py
不入仓，静默=同 rc 异 stdout，单形 8s
上限）：before match55/fork5/静默3。
静默 3 全为 ASM parse len 面：p02 v4 负 len、
p14 s4 负 len、p57 v4 len=2^62 均放行解析
返 1 写 out（.Lsa_net_parse4 只以 len 等值
判尾、s4 找冒号自 len-1 下扫）；fork 2 为
p59 s4 / p60 s6 len=2^62 ASM SIGSEGV(-11)。
v6 负 len/i63 与 format cap 负/截断/null
面 ASM 既有守卫三端同。interp/emit_c
60 形全 ok。证据
known-fork-registry-na1-evidence-20261224.jsonl
before 60 行。

实施计划：ASM 四 parse 入口
（sa_net_ipv4_parse_ascii /
sa_net_ipv6_parse_ascii /
sa_net_socket_addr_v4_parse_ascii /
sa_net_socket_addr_v6_parse_ascii）out 清零
后加 tlen 有符号守卫，tlen<0 或
tlen>1073741824 返 0，镜像 emit_c
sa_cx_net_*_parse 的 DATA_MAX 判与负 len
归一空串；format 面与 interp/emit_c 不动。
