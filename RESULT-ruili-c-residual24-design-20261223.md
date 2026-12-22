# RESULT ruili-c 残项24 独立设计段（2026-12-23）

muse relay 83065 派单：「残项24树挂起不反复要放行。
改派独立设计段：readv/recvmsg双端语义与iovec守卫
设计稿加探针规格，隔离分支推回读；实施待树恢复。
——muse」原派单 muse 83049（readv/recvmsg 双端
真实现、iovec 逐段 cap 同形响亮拒、静默错值 0
硬门、探针先行 pin 双端）实施树
~/workspace/ocaml-sci-residual24 挂起等用户放行，
本段未碰。基线 fb4eceef2c6641ad4dd27964df74296
ab0fb41bf（残项23头，suite 1428/0/0、语料 478
mismatch 9、静默错值 0），新目录
~/workspace/ocaml-sci-residual24-design、分支
ruili-c-residual24-design，开工现读 HEAD/工作树
干净/磁盘 113G 可用核对一致。纯静态设计段：
只读既有 RESULT/PROBE 与源码现形，未构建、未跑
suite/语料、未运行探针；lib/test 零代码改动、
零 pin 改动。未推送、未发 relay、未改水位；
残项11/inventory166/169/resweep99/ococ hello 与
挂起 residual24 树未碰，recvfrom 未动。

## 提交链

| 序 | 提交 | 内容 |
|---|---|---|
| 设计 | e50bd01 checkpoint | DESIGN readv/recvmsg 双端语义与 iovec 守卫（458 行） |
| 探针规格 | cf12c12 checkpoint | PROBE-SPEC 逐形探针表（139 行） |
| 收尾 | 本 RESULT 提交 | 要点与待裁清单登记 |

文件：DESIGN-ruili-c-residual24-readv-recvmsg-
20261223.md 458 行 md5 21aa283f9082fe25e0b2acf2
930526a3；PROBE-SPEC-ruili-c-residual24-readv-
recvmsg-20261223.md 139 行 md5 0267edf761187e74
9ef440d2cf4e8a04。

## 设计要点

- 现形：双端均无实现——interp unknown extern
  （lib/interp.ml:42923）、emit_c weak stub
  （lib/emit_c.ml:7946，两名不在 libc_externs
  net 段 2691-2703），残项23 探针实测+r23
  loud pin 4 名锁形。兄弟口径：interp read
  截余界/null 响亮（22326）、recv 经 sa_recv
  stub 真调用（25473、pty_stubs.c:962）、
  emit_c cap_in stated 响亮+errno 形放行
  （2877）、cap_in2 条件形（2973）、守卫懒
  发射 G2 名单/chunk/调用点三处同步
  （2735/2782/4279/50566）。
- 总口径推荐双端同响亮（新面无既有语义，
  fread/fgets 先例，不新增 mismatch 类）：
  任一段 stated len>base 余界双端 rc1 同文
  `<名>: length past buffer bound`，stated
  判定非 cap_in2 条件形（iov_len 同 read
  count）；零长段 base 不验、null/wild/
  derived 段响亮、iov 数组与 msghdr 本体
  余界守（poll 先例）、重叠段合法逐段判、
  unknown-foreign 直通继承 cap 登记洞。
- errno 形放行双端同值：iovcnt=0 零长形
  （fd 校验、recvmsg dgram 消费/stream 不
  消费）、iovcnt<0/>1024 与总长超 SSIZE_MAX
  -1/EINVAL 不 walk、fd/flags 内核形、短读/
  EOF 哨兵不写、成功不动 errno。阻塞语义
  须单次系统调用形（逐段循环第二段阻塞
  分叉，不取）。
- recvmsg 特有面：msghdr 56B 布局表（探针
  offsetof 复核）；msg_name/control stated
  越界响亮、回写 namelen/controllen/flags
  双端同；control 推荐原始直通（SCM_RIGHTS
  真 fd 与 interp 裸 fd 模型自洽）；flags
  直通内核同 recv 口径逐形复核。边界明示：
  recvmsg 能力覆盖 recvfrom、只建名字面，
  169 held 不动；writev/sendmsg 继续响亮
  登记不对称。
- 静默错值 0：写面全枚举（段/name/control/
  msg 回写三字段），传输前全 walk、任一
  不合界整调用响亮零写不消费，errno 形与
  响亮形不重叠。
- 落点：interp 两臂邻 read/recv+共用 iov/
  msghdr 解析 helper+pty_stubs 新 sa_readv/
  sa_recvmsg 单次真调用（errno 预置形仿
  sa_recv）；emit_c 两名入 libc_externs+
  自声明仿 recv、新 chunk cap_in3（依赖
  base、需 registry）共用 walk、名单三处
  同步 r18_guard_externs 86->88，fortify
  chk 面探针先查预留包装分支。
- pin：翻 r23 loud 4 名（旧源形失效须换源，
  名集 -4+新增明示）；新增拟表 9 组双端
  （readv fit/over/zero/einval、recvmsg
  fit/over/name/trunc/control）+结构计数
  断言 86->88。

## 探针规格要点

P0 前置核（布局 offsetof、fortify chk、
IOV_MAX/MSG 位值）+ A readv 合法 8 形、
B readv 守卫/errno 17 形、C recvmsg 合法/
flags 13 形、D recvmsg 守卫/name/control
18 形。fail-before 全形引残项23 双端 rc1
响亮读数，pass-after 判据逐形含返值/字节/
errno/哨兵/不消费验证（只 rc1 形须验文与
零写，不以 rc1 为通过）。数据源全本地确定
形（tmpfile/pipe/socketpair），不用外网。

## 待 muse 裁（DESIGN 7 节 Q1-Q10，推荐在案）

Q1 双端同响亮 vs interp 截余界分叉（荐同
响亮）；Q2 null/wild 段与 iov/msg 本体响亮
化（荐响亮）；Q3 msg_control 直通 vs 响亮
拒（荐直通）；Q4 name/control stated 越界
响亮（荐 stated）；Q5 interp stub 单次真
调用（荐是）；Q6 recvmsg 能力覆盖 recvfrom
名面不越 169 确认（荐确认）；Q7 越界+坏 fd
校验序（荐 errno 形双端同，cap_in 镜像）；
Q8 Windows 形登记（荐登记 no-op）；Q9
writev/sendmsg 继续响亮（荐是）；Q10 EINVAL
形真调用自产不合成（荐是，依 Q5）。

## 工作树

除本 RESULT 与 DESIGN/PROBE-SPEC 外干净。
实施待残项24 树恢复后按原序：探针先行->
interp 两臂+stub->emit_c 名单/守卫->pin
翻 4+新增->suite 名集 diff->语料 478 对照
mismatch 9->checkpoint+RESULT 推回读。
待 watch 核后推回读并汇报 muse。
