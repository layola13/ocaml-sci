# PROBE ruili-c KF-NBR-08/06 ASM proc 族（2026-12-23）

依据 muse relay 86688「下一段自选最弱面
开工,落地报」。基线
7bad789df0eb5a88abe7a1f859a21335503a35de
（PQ8 头，已推回读），分支
ruili-c-panic-residual-design。开工现读
HEAD/分支一致、tracked 干净（既有
untracked scratch 不入仓不删）；已读仓内
AGENTS.md 与 shared_work_coordination
skill。不推送、不发 relay、不改水位；
不碰 SAB/残项11/166/169/resweep99/
ococ hello/27 备份/DIR held/KF-LDN-01/02
（排残项24 held 后）。

## 选型（自选最弱面）

现读登记表 26/0/15、change_log40 与
PQ8 RESULT 后剩余面评估：

- KF-DIR-05 held 随166、KF-LDN-01/02
  待实施批排残项24（held）后：排除。
- KF-NBR-01 heap 邻面：PQ7 已实施，
  残差为累积超帽/动态扩容设计面，非
  单段可闭。
- KF-NBR-04 fortify 文、KF-NBR-05
  panic(134) 文：shapes 陈旧占位，
  但无真修复方向（glibc 内部文不可
  三端统一），只能刷新登记。
- KF-NBR-07 signal() 无 handler：
  interp/ASM canned 返 signum、emit_c
  真 libc 返旧 handler 并装处置，
  静默分叉；但 canned 形是 sci runtime
  compat 既有形，真 signal 化需 handler
  模型裁定（fn ptr 身份/SIG_IGN/
  SIG_DFL 语义），无既有裁定方向，
  不硬翻规格，留残差明列待裁。
- **KF-NBR-08 fork 子 wait 形 +
  KF-NBR-06 kill 自发 SIGABRT：选。**
  PQ8 唯一 fork2 即 ASM fork stub99；
  fork/waitpid/kill/getpid 四名
  interp（inventory111/112/115/118）
  与 emit_c 全真 libc，ASM 全 stub99
  响亮死。方向已裁无争议（真 syscall
  镜像），单段可真闭合：ASM 发
  fork(57)/wait4(61)/kill(62)/
  getpid(39) syscall，失败 -errno
  归一 -1 并写既有 sa_thr_errno_slot
  （sa_last_errno 可读；__errno_location
  不扩，其它名不写槽、扩之静默陈旧，
  留残差）。用户自定同名函数不覆盖
  （declared && not defined 形）。

## probe（fail-before）

17 形三端 rc/wait/stdout/stderr 逐字节
（脚本 .tmp/nbr8/probe.py 不入仓；形避
printf/exit——ASM 同为 stub99 邻面，
不在本段面内，检查编码 fails→ok/7）：

- f1 fork 子 return42（st=10752、
  w=p、p>0）、f2 fork 子 abort
  （st=6+PANIC 整行）、f3 fork 子
  proc_abort、f4 子 return43
  （st=11008）、f5 子写 slot=99 父
  var=7 内存拷贝；
- w1 waitpid 无子 -1/st 不动、
  w2 waitpid 坏 options -1/st 不动、
  w3 waitpid NULL status w=p；
- k1 kill(自,0)=0、k2 kill(不存在,0)
  =-1、k3 kill(自,SIGABRT) -6 无文、
  k4 kill(自,SIGTERM) -15、k5
  kill(自,999)=-1 存活；
- g1 getpid>0 且两次同；
- d1 自定 fork=42、d2 自定 kill=43、
  e1 early 先行 rc1（对照组）。

读数 before：**match3 / fork14 /
静默0**。fork14 全 ASM stub99
（rc99、stdout 仅前缀），interp 与
emit_c 17 形全逐字节同。静默定义：
同 rc 异 stdout/stderr；stub99 为
响亮分叉不计静默。

证据 known-fork-registry-nbr8-evidence-
20261223.jsonl 本 checkpoint 先入
before 17 行，实施后追加 after 17 行。

## 实施计划

1. lib/emit_asm.ml：builtin_externs 加
   fork/waitpid/kill/getpid；abort 块
   邻处发四名真 syscall 形（失败归一
   -1+errno 槽写，成功不动槽；
   waitpid 第4参 rusage=NULL；
   参数 i32 截断由 syscall 寄存器
   低32位天然形，pid/sig 符号扩展
   需 movsxd——interp/emit_c 均 i32
   截断语义）。
2. probe after 17 形全 match 为闸，
   静默0。
3. pin：ASM proc 族 pin 名入套件
   （fork 子 abort st=6、waitpid 无子、
   kill 自 SIGABRT 信号死、getpid
   正值形），单跑后 full suite。
4. 登记表：KF-NBR-08/KF-NBR-06
   退役墓碑（实测形），change_log+1，
   validate/check-view/gate/harness
   按既有口径；478 全扫是否跑在
   RESULT 明列（本段只动 ASM 发射，
   478 口径为 interp 对 emit_c，
   预计不跑并明列理由）。
