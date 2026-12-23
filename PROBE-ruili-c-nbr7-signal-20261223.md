# PROBE ruili-c KF-NBR-07 signal() 真实现（2026-12-23）

依据 muse relay 86837「下一段自选最弱面
开工,落地报」（兼 86840 催报）。基线
6aa97a2d12a41f05d9b54c8b6a6a6dbebfac325c
（上一自选段 KF-NBR-08/06 头，已推回读，
suite1549/0/0，登记 24/0/17、change_log41），
分支 ruili-c-panic-residual-design，工作区
~/workspace/ocaml-sci-panic-residual-design。
开工现读 HEAD/分支一致、tracked 干净
（既有 untracked scratch 不入仓不删）；已读
仓内 AGENTS.md 与上一段 RESULT，并现读
known-fork 登记表全部现行 24 条。不推送、
不发 relay、不改水位；不碰 held 项（残项11
strerror、inventory166 opendir、169 recvfrom、
residual21/24/25、resweep99、ococ hello、
27 备份、SAB 封存）。

## 选型（自选最弱面第二段）

现行 24 条：登记等价 13（PAN-01/SIG-01/
TLS-01/TMO-01..10）、登记邻面 4（NBR-01/04/
05/07）、待实施批 2（LDN-01/02）、flaky
边缘 4（TMO-11..14）、held 随166 1（DIR-05）。

- **KF-NBR-07 signal() 无 handler：选。**
  interp（lib/interp.ml canned 返 signum）与
  ASM（emit_asm canned mov rax,rdi 返 signum）
  双端静默错值：旧 handler 不返（返 signum）、
  无效 signum 不返 -1、SIG_IGN/SIG_DFL/自定义
  handler 处置全不装（kill 自发 SIGTERM/
  SIGABRT 照死、自定义 handler 永不跑）；
  emit_c 已真 libc signal，且 suite
  core_mem_copy pin 已锁真形（signal(2,0)=0、
  signal(0/-1/999,·)=-1）——方向不是新规格，
  是 emit_c 已裁形向 interp/ASM 镜像，上一段
  「需 handler 模型裁定」之虑由 libc 既有语义
  + emit_c pin 消解：handler 身份即传入值
  本身（0=DFL、1=IGN、其余原样存返），不发明
  新模型。单段可真闭合：interp 处置表+宿主
  Sys.signal 装处置、ASM rt_sigaction 真
  syscall（sa_signal_pending 已有 restorer
  先例）、emit_c 只修声明冲突（见下）。
- KF-LDN-01/02 writev/sendmsg 待实施批排
  residual24/25（held）后：排除。
- KF-DIR-05 held 随166：排除。
- KF-NBR-01 heap 邻面残差为累积超帽/动态
  扩容设计面，非单段可闭。
- KF-NBR-04 fortify 文、KF-NBR-05 panic(134)
  文：shapes 陈旧占位，无三端统一真修复
  方向，只能刷新登记（纯证据，弱于真修复）。
- KF-SIG-01 SIGPIPE 继承：翻向（emit_c 忽略
  vs interp 恢复默认）无裁定，不硬翻规格。
- KF-TLS-01 残差 SNI>768 垃圾面：真静默面，
  但 probe/pin 须 mtls openssl 长 SNI 握手，
  flaky 族内加 pin 风险高，且帧布局改动面
  大于本段；留残差明列。
- KF-PAN-01/TMO 族登记等价/flaky：无真
  推进面（TMO 连绿销登记 N 未裁）。

## probe（fail-before）

16 形三端 rc/wait/stdout/stderr 逐字节
（脚本 .tmp/nbr7/probe.py 不入仓；检查编码
fails→ok/0 或 rc7，死形 print before 后
信号死；静默定义同上一段：同 rc 异
stdout/stderr）：

- a1 旧值链 DFL→IGN→DFL（0/0/1）；
- a2 无效 signum 0/-1/999→-1；
- a3 SIGKILL/SIGSTOP 拒装→-1；
- a4 保留/实时 mask：64 可装、65/32/33
  拒（emit_c mask=14 实测 glibc 形）；
- a5 SIG_IGN SIGTERM 后 kill 自存活；
- a6 SIG_IGN SIGABRT 后 kill 自存活；
- a7 IGN 后恢复 DFL kill 自 -15（对照）；
- a8 自定义 handler（vtable fn 经 alloc
  中转过 extern）kill 自发 SIGUSR1 handler
  打印 H、旧值身份 eq fn；
- a9 errno：kill 不存在置 ESRCH3、signal
  成功不动、signal 失败 -1 且 errno=EINVAL22
  （sa_last_errno 读）；
- a10 signum i32 截断（2^32+15→15）；
- a11 handler=-1（SIG_ERR）glibc 拒装 -1、
  旧处置不变；
- a12 handler=alloc ptr 身份链；
- a13 自定义 SIGABRT handler 后 abort()：
  handler 跑 H 后仍 -6 死；
- a14 SIG_IGN SIGABRT 后 abort() 仍 -6 死
  （glibc abort 形，对照）；
- a15 用户自定 signal 不覆盖（对照）；
- a16 SIGPIPE 初始旧值 DFL=0。

读数 before：**match3 / fork13 / 静默1**。
match 仅 a7/a14/a15 对照形；fork13 全
interp=ASM canned 返 signum（a5/a6/a8 照
信号死、a1/a2/a3/a10/a11/a12/a16 rc7
错值、a4 mask0 vs emit_c14）；静默1=a13
同 rc-6 而 interp/ASM 缺 handler 的 H 行。
另发现 emit_c 真缺陷：signal 与
sa_last_errno 同现时两处 signal 声明形
冲突（void* 形 vs ISO fn-ptr 形）cc 编译
失败（a9 emit_c -999），本段一并真修
（统一 void* 形，thr chunk 内 cast）。

证据 known-fork-registry-nbr7-evidence-
20261223.jsonl 本 checkpoint 先入 before
16 行，实施后追加 after 16 行。

## 实施计划

1. interp：per-interp 处置表（初始全 DFL，
   新进程形）+ Sys.set_signal 装宿主处置
   （DFL/IGN/自定义 VFn 回调 SA handler；
   其余自定义值存身份、宿主装占位 handler
   不静默装 DFL）；无效 signum（<1、>64、
   9/19、32/33）或 handler=-1→-1+errno22
   处置不变；成功返旧值身份、errno 不动；
   signum i32 截断。abort() 前自定义
   SIGABRT VFn handler 先跑（glibc 形）。
2. ASM：signal 改 rt_sigaction(13) 真
   syscall（handler 原样、flags
   SA_RESTORER|SA_RESTART、restorer、
   oldact 返旧 handler）；失败 -errno 归一
   -1+errno 槽（同 proc 族）；handler=-1
   内核不拒（glibc 层拒），ASM 显式拒
   -1+errno22。abort 死形补 glibc 步：
   unblock SIGABRT→kill 自（handler 跑）→
   重置 DFL→再 kill 自→exit131 兜底，
   使 IGN/自定义 handler 后仍 -6 死。
3. emit_c：thr chunk signal 声明统一
   void* 形消冲突，sa_signal_pending 内
   cast handler。
4. probe after 16 形全 match 为闸，静默0；
   pin 入套件单跑后 full suite；登记表
   KF-NBR-07 退役墓碑、change_log+1，
   validate/check-view/gate/harness 既有
   口径；478 是否跑在 RESULT 明列。
