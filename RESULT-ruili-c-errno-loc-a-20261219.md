# RESULT ruili-c errno-location A（2026-12-19）

errno-loc-eval 选项 A 数值全改完工 PASS。基线
`a37a952d116e968cfdecce1923f9f5cec5cae169`（已推送远程，
全量 896/1 tls flaky），本机 `~/workspace/ocaml-sci`，
OCaml 5.3.0/dune 3.25.0，TMPDIR 指 workspace，未连
25027，未碰 SAB/仓 AGENTS.md（已读，C deferred 与
派工冲突按派工走）。探针 scratch
`~/workspace/ocaml-sci-tmp/errno-loc-a/`。

## 提交链

- checkpoint `1e081fa6b65ce80fa93bbe305f484dbed44fc278`
  （探针入 test_sci，+161 行）
- 实现 `fb43e27fe08c188868cff9ab78f63abdec483a1b`
  （lib/interp.ml 数值模型、lib/emit_c.ml 直连+原型，
  探针内 strerror/perror 顺序微调 1 处，见下）
- 本 RESULT 提交（新头）

## 实现

- 解释器：消息串单槽 `file_errno` 退役，改 8 字节槽块
  （i32 码 + 零 pad）为权威源，`errno_block` 懒分配；
  `__errno_location` 恒返同址（VPtr，初值 0），程序
  i32 load/store 槽即读写 errno 本体。
- 26 置位点全改码：Unix 变体经 `unix_errno_code`
  映射表（全变体，Linux 号，EUNKNOWNERR 透传原号）、
  固定串直改码（EINVAL 22/EISDIR 21/EEXIST 17/
  EBADF 9/EIO 5）、msg 透传点上游改传码
  （fopen/tmpfile/freopen/remove/rename/mkstemp）。
- perror 读槽码经 strerror 表印串；strerror 表扩展
  26 码（25/27/35/37/75/88–94/96/97/100–103/105–109/
  112–115，串逐字取自本机 glibc），覆盖映射表全部
  可达码，perror 串面不退化。
- emit_c：直连集补 `__errno_location`，自声明原型
  `extern int *__errno_location(void);`（!_WIN32 守卫，
  fileno 先例形）。
- 登记分叉：槽 pad 字节定义零/陈旧（glibc 邻字节
  未定）、free 槽后下次使用重置 0（glibc 未定义）、
  单槽 vs glibc TLS（单线程不可区分，任务模型同步）、
  windows `_errno` 名未镜像、glibc 进程首个 perror
  实测把 errno 覆写为 EINVAL（locale 初始化副作用，
  后续 perror 保值；解释器 perror 恒保值，探针避开
  首 perror 后读槽）。

## 探针与全量

新探针两例（interp errno location a、emit_c errno
location a 同源差分：初值 0、同址、fopen 缺失置 2、
写槽 13 后 strerror/perror 随动、成功 fopen 不改槽、
fdopen 坏 fd 置 9、写 -5 后 Unknown error -5；
stderr 分开捕获）。

- fail-before 全量 **896 passed; 3 failed; 0 skipped**，
  失败名恰两新探针 + `tls server asm 1302 mtls
  openssl` 既往 flaky（首跑中途运行时重启打断，
  重跑取数）。
- 手工 pass-after：probe.sa 解释器与 build-c
  （cc -std=c99 -pedantic-errors）stdout/stderr
  逐字节 diff 一致 rc0（init=0 same=1 / null=1 e=2 /
  s=Permission denied / ok=1 e2=0 / bad=1 e3=9 /
  neg=Unknown error -5；w13/neg 两行一致），
  /tmp 无残留。
- pass-after 全量两遍皆 **898 passed; 1 failed;
  0 skipped**，失败名 `tls server asm 1302 mtls
  openssl` 既往 flaky（898 = 基线 897 例 + 两新探针
  − tls flaky；两新探针 ok）。

## 残差

AGENTS B 归属、unknown B 支持面、demos 语料落点待
muse 裁；tmpnam/tempnam 保登记；recv sentinel 已裁
保不变（63269）；剩余 stub 209 名全已裁集，待镜像 0。
errno 数值面关闭（strerror B/C 余面清零）。
