# RESULT ruili-c KF-NBR-07 signal() 真实现（2026-12-23）

依据 muse relay 86837「下一段自选最弱面
开工,落地报」（兼 86840 例行催报）。基线
6aa97a2d12a41f05d9b54c8b6a6a6dbebfac325c
（上一自选段 KF-NBR-08/06 头，已推回读，
suite1549/0/0，登记 24/0/17、change_log41），
分支 ruili-c-panic-residual-design，工作区
~/workspace/ocaml-sci-panic-residual-design。
开工现读 HEAD/分支一致、tracked 干净
（既有 untracked scratch 不入仓不删）；已读
仓内 AGENTS.md 与上一段 RESULT，并现读
known-fork 登记表全部现行 24 条。不推送、
不发 relay、不改水位（待 watch 核推回读
汇报 muse）；不碰 held 项（残项11 strerror、
inventory166 opendir、169 recvfrom、
residual21/24/25、resweep99、ococ hello、
27 备份、SAB 封存）。

**结论：自选最弱面第二段实施闭合，静默
错值 0，闸过。** 选 KF-NBR-07 signal()
无 handler：interp/ASM canned 返 signum、
处置全不装（静默错值+SIG_IGN/自定义
handler 不生效），emit_c 已真 libc 且
core_mem_copy pin 已锁真形，方向为既有
libc 语义镜像而非新规格。probe 16 形
before match3/fork13/静默1 → after
match16/16/静默0；pin 6 名；full suite
1555/0/0；KF-NBR-07 退役墓碑，登记
23/0/18、change_log42；478 全扫已跑
match327/mismatch0/timeout11（未解释1
为 KF-TMO-11 flaky，见读数）。

选型排除（现读登记表 24/0/17 后）：
KF-DIR-05 held 随166、KF-LDN-01/02 排
residual24/25 held 后；KF-NBR-01 残差
累积超帽/动态扩容设计面；KF-NBR-04/05
shapes 陈旧无三端统一方向（纯证据弱于
真修复）；KF-SIG-01 SIGPIPE 翻向无裁定
不硬翻；KF-TLS-01 SNI>768 垃圾面真静默
但 mtls 长 SNI probe/pin flaky 风险高、
帧改动面大，留残差；PAN/TMO 登记等价
与 flaky 无真推进面。

## 提交链

| 序 | 提交 | 内容 |
|---|---|---|
| 基线 | 6aa97a2 | 上一自选段头（已推回读） |
| probe | 75fd77c | PROBE+证据 before 16 行，match3/fork13/静默1 |
| 实施 | f62e2c2 | interp/ASM/emit_c 三端真 signal，证据 after 16 行 |
| pin | 461b147 | nbr7 pin 6 名，单跑 6/6 后提交 |
| 登记+语料 | 3d6b28e | NBR-07 退役 23/0/18、change_log42、harness 锚、478 证据 gz |
| 收尾 | 本 RESULT 提交 | 只加本文件 |

## 实施面

- lib/interp.ml：per-interp 处置表（初始
  全 SIG_DFL 新进程形）+ Sys.set_signal
  装宿主处置（DFL/IGN 直接映射，VFn
  handler 回调 SA 函数带 signum，其余
  自定义值存身份、宿主装响亮占位不静默
  吞投递）。signum i32 截断；有效 1..64
  除 SIGKILL9/SIGSTOP19/保留32/33，
  handler=-1（SIG_ERR）同拒：失败 -1+
  errno EINVAL22 处置不变，成功返旧
  handler 身份（0/1/VFn/VPtr/VInt 原样）
  且 errno 不动。abort/sa_std_process_
  abort 前自定义 SIGABRT VFn handler
  先跑（glibc 形），IGN/返回后仍死。
- lib/emit_asm.ml：signal 改 rt_sigaction
  (13) 真 syscall，handler 原样、flags
  SA_RESTORER|SA_RESTART、restorer、
  oldact 返旧 handler；32/33 与 handler
  -1 glibc 层拒故显式拒（内核接受
  32/33，probe a4 实测修正）；失败
  -errno 归一 -1+sa_thr_errno_slot，
  成功不动槽；signum i32 截断符号扩展；
  用户自定同名不覆盖。abort 死形补
  glibc 步：unblock SIGABRT→kill 自
  （handler 跑）→重置 DFL→再 kill 自→
  exit131 兜底，IGN/自定义 handler 后
  仍信号死 6。
- lib/emit_c.ml：thr chunk signal 声明
  ISO fn-ptr 形与 mem_direct void* 形
  冲突（signal+sa_last_errno 同现 cc
  编译失败，probe a9 现形），统一 void*
  形，sa_signal_pending 内 uintptr_t
  中转 cast 过 pedantic。emit_c 语义
  本已真 libc，零行为改。

## 读数

- probe（16 形三端 rc/wait/stdout/stderr
  逐字节，脚本 .tmp/nbr7/probe.py 不
  入仓；检查编码 fails→ok/0 或 rc7，
  死形 before 后信号死；静默=同 rc 异
  stdout/stderr）：before match3（a7/a14/
  a15 对照）/fork13（interp=ASM canned
  返 signum，a5/a6/a8 照信号死、旧值/
  无效/截断/身份链 rc7 错值，a9 emit_c
  声明冲突编译失败）/静默1（a13 同
  rc-6 缺 handler H 行）；after match16/
  fork0/静默0。含旧值链、无效/KILL/
  STOP/保留32/33/实时64/65 mask14、
  IGN TERM/ABRT 投递、DFL 恢复死、
  自定义 handler H+身份、errno 成功
  不动/失败22、i32 截断、handler-1 拒、
  alloc ptr 身份、自定义/IGN 后 abort
  -6、自定不覆盖、SIGPIPE 初始 DFL。
  证据 known-fork-registry-nbr7-
  evidence-20261223.jsonl 32 行
  （before16+after16）md5
  2bbd22ebf6a66137fef27b49d87697a4。
- pin：nbr7 6 名（interp 旧值链无效、
  interp IGN+自定义投递、asm 链无效
  保留、asm IGN+自定义投递、asm IGN
  下 abort 信号死、emit_c signal+
  sa_last_errno pedantic 编译运行），
  抽块单独编译跑 6/6（.tmp/nbr7/
  pin_only）后 checkpoint，suite 日志
  内 6 名全 ok。净增 6 名。
- full suite：日志 .tmp/nbr7/suite.log
  1736 行 md5
  884be43da25b0ea0e1d769f7d8b4b063，
  尾行原文 `1555 passed; 0 failed;
  0 skipped`，rc0，462s <10 分钟，
  FAIL 逐名 0。基线 1549+净增6=1555
  逐名合（tls flaky 族本跑未现红，
  不冒认修复）。
- 登记表：KF-NBR-07 退役墓碑（status
  已消除、closure_relay 86837、shapes
  实测三端同形 H/ok、gaps 记旧 canned
  形再现入未解释+残差），entries/
  candidates/tombstones 24/0/17→
  23/0/18，change_log 41→42（末条
  nbr7-signal，86837），layers
  A24/B12/C5 不变（B entries8→7、
  tombstones B+1），registry_sha256
  f67a29b6aa0018630442732b7ef1303cd
  63e4380a183ae6867706c1814aa766d。
  状态分布：登记等价13/登记邻面3
  （NBR-01/04/05）/待实施批2/flaky
  边缘4/held 随166 1。validate
  （--probes）violations []、check-view
  diffs []、gate --expect 23,0,18
  --untested 0 ok；harness S6/T6/U6
  全 PASS（证据行 73/104/138；锚同步
  计数/AQ 条2/B entries7/tombstones18/
  change_log42）。
- 478 全扫**已跑**：同 PQ8 口径
  corpus.json 475（md5 41a2200a…）+
  examples 3，interp run 对 build-c+cc，
  单例 5s、4 并发，96.0s。match327/
  mismatch0/emit_reject115/match_stub18/
  stub_surface7/timeout11，静默0；
  consumer 判定 mismatch 面全 0、
  timeout 面登记等价10/未解释1。
  未解释1=29755ec96b（KF-TMO-11
  flaky 边缘）：interp 单端 timeout/
  C 端 rc0，登记形双端 timeout 故
  V-NONORM；例为 repeat:1073741824
  const，单例复跑 interp rc0
  532–840ms，4 并发下超 5s，非
  signal 面。逐名对照 PQ8 全扫：
  cat/rc 差仅该例，stdout 差 0，
  stderr 差 3 例 timeout server_src
  stub 刷屏量，非本段面。证据
  known-fork-registry-corpus478-nbr7-
  evidence-20261223.jsonl.gz 入仓
  （12 行，gz 818,839 字节 md5
  c148106e803538c07c3156ed4afd751a，
  解压 210,524,064 字节 md5
  5956646803ba8594207e0c7e4f4f1843
  一致）；原始 sweep.jsonl 在
  .tmp/nbr7/corpus478/（scratch 保留
  未清）。

## 未验/残差明列

- interp 初始处置全 DFL：exec 继承的
  IGN 处置、嵌入宿主残留处置不镜像
  （emit_c/ASM 继承形为旧值 1）；
  同宿主多 interp 实例间宿主处置残留
  同类登记。
- interp VFn handler 身份 eq 同但
  old!=0 不成立（fn-ptr 模型
  to_int64=0），非 VFn 自定义 handler
  投递为响亮占位（C/ASM 跳该地址，
  bogus 地址崩溃形不镜像）。
- sa_signal_pending 懒装 handler 与
  signal() 处置互覆未探（两名同现时
  后装者胜，C/ASM 同形预期，未实测）。
- handler 内再入（handler 调 signal/
  abort/alloc）、SA_NODEFER 等 flag 面
  （signal 无 flag 参）、线程内 signal
  （处置进程级、投递线程选择）未探。
- Windows/非 Linux 形未验（无
  rt_sigaction，登记面不变）。
- KF-TLS-01 SNI>768 借缓冲垃圾面、
  KF-NBR-04/05 shapes 陈旧、KF-SIG-01
  SIGPIPE 继承分叉维持登记未动。
