# RESULT ruili-c strerror A（2026-12-19）

strerror 子集完工 PASS。基线
`15b673ba57c51576f99e4beef11d489178c14395`（已推送远程，
全量 891/0），本机 `~/workspace/ocaml-sci`，OCaml
5.3.0/dune 3.25.0，TMPDIR 指 workspace，未连 25027，
未碰 SAB/仓 AGENTS.md（已读，C deferred 与派工冲突
按派工走）。先读 strerror 评估 RESULT，执行选项 A。

## 实现

- 解释器 `interp_strerror` 分支 + 内嵌 glibc 码表 44 码
  （0–42 常用面 + 61/95/98/99/104/110/111/122，串逐字
  取自本机 glibc 探针），未知码 "Unknown error N"。
- 按码缓存静态块（新状态 `strerror_cache`，块模型
  id<<40）：同码同指针，异已知码异指针，内容不被后续
  调用覆写。strerror 不改 modelled errno（perror 形
  不变）。
- emit_c 直连集补 strerror（string.h 已含，解弱 stub
  conflicting types）。
- 登记分叉：未知码各得一块（glibc 共用静态缓冲）；
  表外码读作未知（glibc 知道更多，如 15/25/27）；
  缓存块可写（glibc 已知串只读）；__errno_location
  保登记（选项 B 数值模型）。

## 探针与全量

新探针两例（interp strerror a、emit_c strerror a 同源
差分），stderr 分开捕获。scratch
`~/workspace/ocaml-sci-tmp/strerror-a/`。

- 手工 fail-before：解释器 unknown extern、build-c
  弱 stub 冲突（评估实测）。
- fail-before 全量 **891 passed; 2 failed; 0 skipped**，
  恰两新探针，无 flaky（首跑中途服务重启打断于
  824 ok，重跑取数）。
- 手工 pass-after：probe.sa 解释器与 build-c
  （cc -std=c99 -pedantic-errors）stdout/stderr 逐字节
  diff 一致 rc0（0/2/9/13/22/39/110/9999/-1 串、
  same=1 diff=1、fopen 缺失后 perror 仍 ENOENT）。
- pass-after 全量 **893 passed; 0 failed; 0 skipped**，
  无失败名（893 = 基线 891 + 两新探针）。

## 残差

AGENTS B 归属、unknown B 支持面、demos 语料落点待
muse 裁；__errno_location（strerror-eval B）、tmpnam
保登记按需另段；recv sentinel 已裁保不变（63269）；
剩余 stub 209 名全已裁集，待镜像 0。
