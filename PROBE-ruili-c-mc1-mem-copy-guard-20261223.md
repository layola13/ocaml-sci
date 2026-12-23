# PROBE ruili-c KF-NBR-01 mem_copy 簇守卫（2026-12-23）

依据 muse relay 87691「第七段自选续开,probe先行
silent0门,残差挂账不动」。
基线 5d9f2ca021078a3c6729de47935b461cd281b6b0
（第六段 KF-NBR-01 gaps null 面 peer helpers 头，
已推 layola13/ocaml-sci 回读一致，suite1585/0/0，
登记 23/0/18 change_log46，478 match328/
mismatch0/timeout10/静默0 未解释0），分支
ruili-c-panic-residual-design。开工现读 HEAD/分支
一致、tracked 干净（既有 untracked scratch 不入仓
不删）、磁盘 112G 可用。登记表现读 23/0/18。

选型：KF-NBR-01 gaps[2] null-OOB 面子簇
sa_mem_copy / sa_mem_copy_nonoverlapping /
sa_mem_set（同一 ASM 块，emit_asm growvec 邻块）。
排除：KF-DIR-05 held 随 166；KF-LDN-01/02
writev/sendmsg 待实施批（residual24/25 held 邻）；
KF-SIG-01 SIGPIPE 翻向无裁定；KF-NBR-04/05
shapes 陈旧纯证据；PAN/TMO 登记等价与 flaky
无真推进面；KF-TLS-01 残差待裁（RSA>2048、
销登记阈值 N）；libc memcpy/memmove/memset/
memcmp 负 count 属 UB 邻面、方向未锁，不选。
mem_copy 簇方向已锁：interp count>0 才动、
null dst mem_copy_in no-op；emit_c
sa_cx_mem_copy_impl i63 归一后 n<=0/!dst/!src
no-op、n>DATA_MAX panic101，注释明示
memmove-shaped（临时拷贝）；core_mem_copy 既有
pin 只测 interp/emit_c 双端（负 count/null dst/
重叠 dst>src 期望临时拷贝语义），ASM 端未测。
ASM 现形：sa_mem_copy/nonoverlapping 只
test rdx/jz，负 count rep movsb 越界；
null dst/src 直接解引用；重叠 dst>src 前向
rep movsb 涂抹（静默错值）；sa_mem_set 同形
且仅 ASM 有名，interp unknown extern 响亮
rc1、emit_c weak stub 响亮 rc1（未镜像名）；
interp null src count>0 抛 Runtime
「expected pointer」（emit_c no-op，同 mf1
b64dec null in 形）。

probe 19 形×三端同源码（期望值编码 ok/rc42、
哨兵 99 验不写，脚本 .tmp/mc1/probe.py 不入仓，
静默=同 rc 异 stdout）：before match5/fork14/
静默1。
- match5：p01 正常拷贝、p08 zero+nulls、
  p10 重叠 dst<src、p11 nonoverlap 正常、
  p12 同指针。
- 静默1：p09 重叠 dst=src+8 count24 ASM
  前向涂抹 bad，interp/emit_c ok，同 rc42。
- 非静默 fork13：p02/p03 copy 负 count、
  p04 nonoverlap 负、p05 null dst、p18
  nonoverlap null dst ASM SIGSEGV（rc-11）
  对两端 ok；p06/p07/p17 null src interp
  rc1 Runtime + ASM SIGSEGV 对 emit_c ok；
  p13/p19 mem_set 正常/zero interp+emit_c
  响亮 rc1 对 ASM ok；p14/p15 mem_set
  负/null ASM SIGSEGV 对两端响亮 rc1；
  p16 i63 残差（见下）ASM SIGSEGV 对两端 ok。

残差挂账不动：p16 count=2^62 interp i63 截断
负 no-op、emit_c i63 归一负 no-op、ASM 正数
大 count 越界 SIGSEGV。属 len/cnt 极大/i63
待裁登记，本段不自决 i63 归一规格，响亮形
已探登记，不阻塞段内闸。超帽正数、40M arena、
calloc ASM 面、len/cnt 极大文案维持待裁。

实施方向（镜像既有两端守卫值）：ASM
sa_mem_copy/nonoverlapping count 有符号
<=0 或 dst/src null no-op，重叠按 memmove
方向（dst>src 且重叠后向拷贝）；sa_mem_set
count<=0/null no-op；interp null src no-op
同 emit_c 与 null dst 既有形；sa_mem_set
补 interp/emit_c 镜像（ASM 既有名形
dst/byte/count，守卫同簇 n<=0/null no-op、
超帽 panic101 同 mem_copy 面）。

证据 known-fork-registry-mc1-evidence-
20261223.jsonl before 19 行 md5
07263a26043e9d527da161fb710b25e0。
