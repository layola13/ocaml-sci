# PROBE ruili-c KF-NBR-01 malloc/realloc 负守卫（2026-12-23）

依据 muse relay 87279「下一段自选最弱面
开工,落地报」。基线
d435bdb128fff2a833d5107584edad0b16a6fa0c
（第三段 KF-TLS-01 头，suite1560/0/0，
登记 23/0/18、change_log43），分支
ruili-c-panic-residual-design。开工现读
HEAD/分支一致、tracked 干净（既有
untracked scratch 不入仓不删）；已读
AGENTS.md、第三段 RESULT 与登记表 23 条。
不碰 held 项与待裁两项（RSA>2048 客户端
CertificateVerify 响亮面、KF-TLS-01 销
登记阈值 N）。

## 选型

登记表 23/0/18 现读后排序：KF-DIR-05
held 随166；KF-LDN-01/02 writev/sendmsg
待实施批设计面；KF-SIG-01 SIGPIPE 翻向
无裁定；KF-NBR-04/05 shapes 陈旧纯证据；
PAN/TMO 登记等价与 flaky 无真推进面；
KF-TLS-01 残差两项待裁（上）。KF-NBR-01
gaps 明记「unicode len帽/null-OOB
SIGSEGV/malloc负守卫面维持登记未动」，
其中 malloc 负守卫方向已锁：interp
malloc 负 panic107「malloc size
negative」、realloc/sa_mem_realloc 负
panic1704「realloc size negative」，
emit_c sa_cx_libc_malloc/realloc 与
sa_cx_mem_realloc 同形（含 i63 截断），
唯 ASM malloc/realloc stub 无负守卫，
算术回绕后返非空指针（静默错值类）。
单段可闭合，选之。unicode len 帽与
null-OOB 维持登记，本段不动。

## probe（fail-before）

脚本 .tmp/nbr1neg/probe.py（不入仓），
15 形 × interp/ASM/emit_c 三端同源码，
nz/null 打印 + return 字节值编码，
静默=同 rc 异 stdout。before：
match4/fork11/静默1。

- match4：m04 malloc(0) nz、m05
  malloc(16) 写读 65、r04 realloc(p,0)
  nz、r05 realloc grow 69。
- fork 静默类（ASM 返 nz，interp/emit_c
  panic）：m01 malloc(-1)、m02
  malloc(-8)、m07 malloc(-1) 带 pre
  （interp/emit_c rc235 PANIC107 exact，
  ASM rc0 nz）；r01 realloc(p,-1)、
  r02 realloc(null,-1)、r03
  sa_mem_realloc(p,-1)（interp/emit_c
  rc168 PANIC1704 exact，ASM rc0 nz）。
- i63 形：m03 malloc(2^62) interp/emit_c
  i63 截断负 panic107，ASM rc0 null
  （无符号超帽）；r06 realloc(p,2^62)
  interp/emit_c panic1704，ASM rc40
  （realloc_fail exit40）；m08
  malloc(2^63) interp/emit_c i63 截断 0
  返 nz，ASM rc0 null——同 rc 异
  stdout，静默1。
- 超帽正数残差（本段不翻）：m06
  malloc(2^40) interp Fatal Out of
  memory rc2 / ASM null / emit_c null；
  r07 realloc(p,2^40) interp Fatal rc2 /
  ASM rc40 / emit_c null。interp 未捕获
  异常与 ASM realloc exit40 语义未裁，
  登记明列，不在本段自决。

证据 before 15 行 md5
e1e48cca0a121da3d7e71267ab463576，
入仓 known-fork-registry-nbr1neg-
evidence-20261223.jsonl（before 段，
after 补同文件）。

## 实施口径（镜像既有两端，不翻规格）

ASM malloc：rdi 先 i63 归一（shl1/sar1，
同 .Lsa_panic_dyn 与 emit_c
sa_cx_mem_i63），负 → panic107
「malloc size negative」exact；非负走
既有 arena 路径（2^63 归一 0 返 nz，
超帽返 null 不变）。
ASM realloc/sa_mem_realloc 共用
.Lsa_realloc_impl：rsi 同归一，负 →
panic1704「realloc size negative」
exact（守卫在读 [rdi-8] 前，null 形
同 panic）；非负路径不变（超帽
exit40 维持登记残差）。
panic helper 发射条件补 malloc/realloc/
sa_mem_realloc 声明面，rodata 补两文案。
interp/emit_c 零改。
