# RESULT ruili-c writev/sendmsg 独立设计段（2026-12-23）

muse relay 83112 派单原文：「残项25挂起不反复要放行。
改派独立设计段：writev/sendmsg双端语义与守卫设计稿
加探针规格，隔离分支推回读。——muse」
基线 a19e6c0bf589c099642f79898808b1b5418812e4
（readv/recvmsg 设计段头，Q1-Q10 muse 83106 裁定
全按荐、Q9 writev/sendmsg 续响亮），新目录
~/workspace/ocaml-sci-writev-sendmsg-design、分支
ruili-c-writev-sendmsg-design，开工现读 HEAD/分支/
工作树干净/磁盘 113G 可用核对一致，AGENTS.md 已读。
纯静态设计段：只读既有 DESIGN/PROBE-SPEC/RESULT
（残项24 设计、残项23 RESULT）与源码现形，未构建、
未跑 suite/语料、未运行任何探针/脚本/二进制；
lib/test 零改动、零 pin 改动。未推送、未发 relay、
未改水位；挂起 residual24/residual25 树、残项11/
inventory166/169/resweep99/ococ hello 与主树/远程
ruili-c 未碰。本段不推翻 Q9、不自行定版实施。

## 提交链

| 序 | 提交 | 内容 |
|---|---|---|
| 设计 | b06d118 checkpoint | DESIGN writev/sendmsg 双端语义与守卫（596 行） |
| 探针规格 | 54ffc61 checkpoint | PROBE-SPEC 逐形探针表（158 行） |
| 收尾 | 本 RESULT 提交 | 要点与待裁清单登记 |

文件：DESIGN-ruili-c-writev-sendmsg-20261223.md
596 行 md5 6106375c3580d0859dbe3e46c80f0a4a；
PROBE-SPEC-ruili-c-writev-sendmsg-20261223.md
158 行 md5 a74da3a4054dd9c84f556b059aa777fe。

## 设计要点

- 现形：双端均无实现——interp 无两名臂落 unknown
  extern（lib/interp.ml:42923）、emit_c 两名不在
  libc_externs（2657 read/write、2691-2699 net 段
  在列而 writev/sendmsg 不在）落 weak stub
  （7946）；test 无两名 pin（连 loud pin 都未锁，
  与 r23 readv/recvmsg loud pin 136385-136410
  不同，真实现无旧 pin 要翻）。兄弟口径：interp
  write 截余界/null 响亮/fd1/2 捕获（22413）、
  send/sendto stub 真调用/null 直通/flags 直通
  （25574/25684、pty_stubs.c:1022/1087）、emit_c
  cap 出站 stated 响亮+fd 会传输才触发（2810）、
  守卫懒发射 G2 名单/chunk/调用点三处同步
  （2735/2782/4280/50380）。
- 总口径推荐双端同响亮（新面无既有语义，同 Q1）：
  任一段 stated len>base 余界双端 rc1 同文
  `<名>: length past buffer bound`，stated 判定
  非 cap_in2 条件形；零长段 base 不验、null/wild/
  derived 段响亮、iov 数组与 msghdr 本体余界守、
  重叠段合法逐段判、unknown-foreign 直通继承
  cap 登记洞。出站差异明示：入站防写穿破坏，
  出站防越界读泄露（相邻内存被送出 fd 对端），
  且实际短传输不豁免 stated 越界（内核可能已
  拷贝全段、条件形探针本身即泄露）。
- errno 形放行双端同值：iovcnt=0/总长 0 零长形
  （writev 验 fd、sendmsg dgram 空报文/stream
  返 0）、iovcnt<0/>1024 与总长超 SSIZE_MAX
  -1/EINVAL 不 walk、fd/flags 内核形、部分写/
  短写原样上浮禁补写、成功不动 errno。单次
  系统调用硬要求（pipe PIPE_BUF 原子、dgram
  报文原子、逐段循环三破不取）。
- sendmsg 特有面：msghdr 只读无回写（与 recvmsg
  相反）；msg_name/control stated 越界响亮、
  control 推荐原始直通（SCM_RIGHTS 真 fd 与
  interp 裸 fd 模型自洽，同 Q3；stated 越界下
  垃圾 fd 号传递是能力面风险，守卫必先行）；
  name stated 形与 sendto addrlen>128 放行形
  差异登记；flags 直通同 send 口径逐形复核。
- EPIPE/SIGPIPE：writev 无 flags、sendmsg 无
  NOSIGNAL 时 C 默认处置死（141）/interp
  -1/EPIPE 存活，write/send 既有登记分叉继承；
  MSG_NOSIGNAL 与忽略处置形双端同 -1/e32 可
  pin；段越界先响亮不触发信号。
- 静默错值 0：读面全枚举（段/name/control/
  iov 数组/msghdr 本体）、写面为零，传输前
  全 walk、任一不合界整调用响亮零送出，errno
  形与响亮形不重叠（SIGPIPE 默认形除外登记）。
- 落点：interp 两臂邻 write/sendto+共用 iov/
  msghdr 解析（与残项24 共建）+pty_stubs 新
  sa_writev/sa_sendmsg 单次真调用（errno 预置
  仿 sa_send，writev fd1/2 捕获镜像 write）；
  emit_c 两名入 libc_externs+自声明仿 send、
  新 chunk cap_out_iov（依赖 base、需 registry，
  与拟 cap_in3 分入/出站）、名单三处同步
  r18_guard_externs +2（基数以实施时盘上为准），
  fortify chk 面探针先查预留包装分支。
- pin：无旧 pin 翻；新增拟表 11 组双端
  （writev fit/over/zero/einval/partial、
  sendmsg fit/over/dgram/name/control/nosignal）
  +结构计数断言 +2。续响亮路线则建议补 loud
  pin 4 名锁形。

## 路线对比与推荐（Q9 衔接）

甲续响亮（Q9 现行）：零成本零风险，代价合法
程序 rc1、入/出站不对称、响亮形无 pin 回归网。
乙真实现（本稿规格）：成本两臂+两 stub+守卫
chunk+pin，与残项24 共用 walk 边际成本低；
风险面皆既有登记形或 Q3 同向裁定覆盖。
推荐乙终局、甲现行：维持 Q9 直到 muse 另派
实施段，建议排残项24 实施后或同段四名共建
walk。Q1-Q8/Q10 裁定形全部可平移出站
（DESIGN 3.8 衔接表），Q9 是排期裁定非语义
裁定，本段不推翻。

## 探针规格要点

P0 前置核 3 形（布局 offsetof、fortify chk、
IOV_MAX/PIPE_BUF/MSG 位值）+ A writev 合法/
部分写 10 形、B writev 守卫/errno/SIGPIPE
20 形、C sendmsg 合法/flags/部分写 15 形、
D sendmsg 守卫/name/control 19 形，共 67 形
（B19/C9 默认处置 SIGPIPE 为登记分叉形不进
同值表）。fail-before 全形双端 rc1 响亮现形
（无既有实测，实施段先落实测），pass-after
判据逐形含返值/回读字节/errno/零送出验证
（只 rc1 不算过）。数据源汇全本地确定形
（tmpfile/pipe/socketpair），不用外网。

## 待 muse 裁（DESIGN 7 节 WQ1-WQ7，推荐在案）

WQ1 路线与实施序（荐乙终局甲现行、残项24 后
或同段共建；续响亮则补 loud pin）；WQ2 双端
同响亮 vs interp 截余界分叉（荐同响亮）；
WQ3 null/wild 响亮化（荐响亮）；WQ4 越界+
不会传输 fd 校验序（荐 errno 形双端同）；
WQ5 control 直通 vs 响亮拒（荐直通）附 name
stated 形（荐 stated）；WQ6 stub 单次真调用
含 fd1/2 捕获（荐是）；WQ7 Windows 登记
no-op（荐登记）。

## 工作树

除本 RESULT 与 DESIGN/PROBE-SPEC 外干净，
lib/test 零改动。实施待 muse 裁 WQ1 后另派：
探针先行->interp 两臂+stub->emit_c 名单/守卫
->pin 新增->suite 名集 diff->语料复扫对照
->checkpoint+RESULT 推回读。待 watch 核后
推回读并汇报 muse。
