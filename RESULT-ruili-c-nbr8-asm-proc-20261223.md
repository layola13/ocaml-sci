# RESULT ruili-c KF-NBR-08/06 ASM proc 族实施（2026-12-23）

依据 muse relay 86688「下一段自选最弱面
开工,落地报」。基线
7bad789df0eb5a88abe7a1f859a21335503a35de
（PQ8 头，已推回读），分支
ruili-c-panic-residual-design，工作区
~/workspace/ocaml-sci-panic-residual-design。
开工现读 HEAD/分支一致、tracked 干净
（既有 untracked scratch 不入仓不删）；
已读仓内 AGENTS.md 与
shared_work_coordination skill。不推送、
不发 relay、不改水位（待 watch 核推
回读汇报 muse）；不碰 SAB/残项11/166/
169/resweep99/ococ hello/27 备份/
DIR held/KF-LDN-01/02。

**结论：自选最弱面实施闭合，静默错值
0，闸过。** 选 KF-NBR-08 fork 子 wait
形 + KF-NBR-06 kill 自发 SIGABRT：
PQ8 唯一 fork2 即 ASM fork stub99；
fork/waitpid/kill/getpid 四名 interp
（inventory111/112/115/118）与 emit_c
全真 libc、ASM 全 stub99 响亮死，方向
已裁无争议、单段可真闭。ASM 改真
syscall fork57/wait4 61/kill62/
getpid39。probe 17 形 before
match3/fork14/静默0 → after
match17/17/静默0；pin 5 名；full
suite 1549/0；KF-NBR-08/KF-NBR-06
退役墓碑，登记 24/0/17、change_log41。

选型排除（现读登记表 26/0/15 后）：
KF-DIR-05 held 随166、KF-LDN-01/02
排残项24 held 后；KF-NBR-01 残差为
累积超帽/动态扩容设计面；KF-NBR-04/05
shapes 陈旧但无三端统一方向；
KF-NBR-07 signal canned 静默分叉
（interp/ASM 返 signum、emit_c 真
libc 返旧 handler 并装处置）无 handler
模型裁定，不硬翻规格，留残差待裁。

## 提交链

| 序 | 提交 | 内容 |
|---|---|---|
| 基线 | 7bad789 | PQ8 头（已推回读） |
| probe | 4500e89 | PROBE+证据 before 17 行，match3/fork14/静默0 |
| 实施 | 5a07eb4 | emit_asm 四名真 syscall、证据 after 17 行 |
| pin | 1be1c56 | nbr8 pin 5 名，单跑 5/5 后提交 |
| 登记 | 7df1e80 | NBR-08/06 退役 24/0/17、change_log41、harness 锚 |
| 收尾 | 本 RESULT 提交 | 只加本文件 |

## 实施面

- lib/emit_asm.ml：builtin_externs 加
  fork/waitpid/kill/getpid；abort 块
  邻处发四名（declared && not defined，
  用户自定同名不覆盖，probe d1/d2 证）。
  pid/sig/options i32 截断后 movsxd
  符号扩展（interp/emit_c 同形）；
  waitpid 第4参 rusage=NULL。失败 raw
  -errno∈[-4095,-1] 归一返 -1（glibc
  形）并写既有 sa_thr_errno_slot
  （sa_last_errno 可读），成功不动槽。
  fork 子为本进程拷贝（heap arena COW，
  C 形），仅调用线程存活（POSIX）。
- interp/emit_c 零改（已真 libc）。
- __errno_location 不扩：ASM 仍
  stub99，其它名不写 errno 槽，扩之
  会静默读陈旧值，留残差。

## 读数

- probe（17 形三端 rc/wait/stdout/
  stderr 逐字节，脚本 .tmp/nbr8/
  probe.py 不入仓；形避 printf/exit
  ASM stub99 邻面，检查编码 fails→
  ok/7）：before match3（d1/d2 自定、
  e1 early）/fork14（全 ASM stub99，
  interp=emit_c 17 形全同）/静默0；
  after match17/fork0/静默0。含 fork
  子 return42/43、abort/proc_abort
  st=6、内存拷贝、waitpid 无子/坏
  options -1 且 status 不动、NULL
  status、kill 自 0/SIGABRT -6/
  SIGTERM -15/999 -1、kill 不存在
  -1、getpid 正值稳定。证据
  known-fork-registry-nbr8-evidence-
  20261223.jsonl 34 行（before17+
  after17）md5
  a699ef393f3235291497f0b2859d1d87。
- pin：nbr8 5 名（asm fork 子 abort
  waitpid st6、waitpid 无子/坏 options
  -1、kill 自 SIGABRT 信号死、getpid
  稳定+kill sig0、proc 族 no stub），
  抽块单独编译跑 5/5（.tmp/nbr8/
  pin_only）后 checkpoint，suite 日志
  内 5 名全 ok。净增 5 名。
- full suite：首跑死于 /tmp tmpfs
  512M 满（Sys_error No space left，
  日志 .tmp/nbr8/suite.log 1600 行、
  FAIL 逐名 0、nbr8 5 名已 ok；清
  自有 /tmp/ocaml_sci_* 缓存后
  TMPDIR 指工作区重跑）。重跑日志
  .tmp/nbr8/suite2.log 1730 行 md5
  e2e50a8e8d6091503e919317d20fbf77，
  尾行原文 `1549 passed; 0 failed;
  0 skipped`，rc0，480s <10 分钟，
  FAIL 逐名 0。基线 1544+净增5=1549
  逐名合（tls flaky 族本跑未现红，
  不冒认修复）。
- 登记表：KF-NBR-08/KF-NBR-06 退役
  墓碑（status 已消除、closure_relay
  86688、shapes 实测三端同形、gaps
  记旧 stub99 形再现入未解释），
  entries/candidates/tombstones
  26/0/15→24/0/17，change_log
  40→41（末条 nbr8-asm-proc，
  86688），layers A24/B12/C5 不变
  （B entries10→8、tombstones B+2），
  registry_sha256
  bd07332b3286f2d62b1ce40072c229d392
  07c182b634ed240bb1156cf7835370。
  状态分布：登记等价13/登记邻面4
  （NBR-01/04/05/07）/待实施批2/
  flaky 边缘4/held 随166 1。
  validate（--probes）violations []、
  check-view diffs []、gate --expect
  24,0,17 --untested 0 ok；harness
  S6/T6/U6 全 PASS（证据行
  73/105/139；锚同步计数/AQ 条3/
  B entries8/tombstones17/
  change_log41）。
- 478 全扫**未跑**：本段只动 ASM
  发射（emit_asm），478 口径为 interp
  对 emit_c 双端判定，两端零改；
  PQ8 全扫读数 match328/mismatch0/
  静默0 不受本段影响。ASM 面由
  probe17+pin5+suite asm e2e 覆盖。

## 未验/残差明列

- KF-NBR-07 signal() canned 静默面
  （interp/ASM 返 signum 不装处置、
  emit_c 真 libc）：无 handler 模型
  裁定，本段未动，待 muse 裁方向
  （真 signal 化或登记等价）。
- KF-NBR-04/05 shapes 仍陈旧占位
  （fortify 文/panic(134) 文），
  本段未刷新登记。
- __errno_location/printf/exit 等
  ASM stub99 邻面未动；fork/waitpid/
  kill 失败 errno 只写 sa_thr_errno_
  slot，__errno_location 读面仍响亮
  stub99（非静默）。
- fork 失败形（EAGAIN/ENOMEM）未实测
  （需资源耗尽构造）；失败归一路径
  由 waitpid/kill 失败形同代码路径
  覆盖（.Lsa_proc_fail 共用）。
- 线程内 fork（sa_task/pthread 入口）
  未探；ASM 子进程仅调用线程存活，
  与 C 同形，interp 同步模型差异
  登记面不变。
- Windows/非 Linux 形未验（无
  fork/waitpid/kill，登记面不变）。
