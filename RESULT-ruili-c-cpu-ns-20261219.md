# RESULT ruili-c sa_time_cpu_ns GC 洞修复 2026-12-19

段：sa_time_cpu_ns 镜像 core（komodo 68258 GC 洞、bear 68268 语义、
muse 68272 优先）。基线 ruili-c
ec1e5a56ae397eb97c4a764d80955b40e8229254（已推送远程，全量 913/0），
本机 ~/workspace/ocaml-sci，OCaml 5.3.0/dune 3.25.0，TMPDIR 指
workspace，未连 25027，未碰 SAB/仓 AGENTS.md。

## 洞

komodo 独立复跑真 hello：普通跑 rc0，但
OCAML_SA_GC_EVERY=1 强迫收集时 C 版 exit 1——GC collect 无条件
调用 sa_time_cpu_ns，而它当时是 hello 24 extern 中唯一的
unimplemented 弱桩。任何真触发 GC 的 OCaml 程序都会死。响亮
拒绝非静默错值，但阻塞 ococ 段。

## 语义（bear 68268 对齐）

emit_asm sa_std：clock_gettime syscall 228、clockid=2
（CLOCK_PROCESS_CPUTIME_ID），返 tv_sec*1e9+tv_nsec 的 i64
纳秒，无参数、无错误码通道。interp 等价 Sys.time()*1e9。

## 实现

- lib/emit_c.ml：sa_time_cpu_ns 入 core_externs 与
  io_time_externs；emit_core 臂 sa_cx_time_now_ns(2)。
  sa_cx_time_now_ns 模式扩为 0=REAL/1=MONO/2=CPU。
  SA_CX_CLOCK_CPU 宏两处时钟块同步（io_time 与 task 块逐字
  相同）：CLOCK_PROCESS_CPUTIME_ID 可见时用之、不可见回退
  MONOTONIC；strict C99 自声明分支 linux=2、apple=12，
  FreeBSD/NetBSD/OpenBSD 回退 mono id（登记分叉：该三平台
  cpu 读数实为 monotonic，未实测）；无时钟平台保 time()
  秒级回退。clock_gettime 失败照旧回退 time()*1e9（严于
  ASM 的照算栈上值，bear 68268 许 C 版更严）。
- lib/interp.ml：sa_time_cpu_ns 臂
  Int64.of_float (Sys.time() *. 1e9)。
- emit_asm 未动（bear 侧本有真实现）。

core 镜像 1134 -> 1135 名；hello 24 extern 弱桩清零。

## 探针与全量

新探针两例 cpu_ns_a 同源差分（emit_c/interp）：cpu 正、忙循环
20000000 次后前进、30ms 睡眠期 cpu 增量 < wall 增量且
wall >= 20ms、累加和钉子。

- fail-before：912 passed; 3 failed——恰两新探针
  （emit_c cpu_ns_a code=1 弱桩 exit、interp unknown
  extern）+ tls server asm 1302 mtls openssl 既往 flaky。
- 手工双端：interp 与 build-c（cc -std=c99
  -pedantic-errors）同输出
  pos=1 inc=1 acc=1 sleep_lt=1 wall_ge=1，rc0。
- pass-after 全量：915 passed; 0 failed; 0 skipped，
  无失败名。

## 真 hello 强迫收集读数

样本 hello.sa 11856 行（komodo sample/ruili-c-hello
dc215d6，scratch 拷贝）：build-c rc0（hello.c
1,193,649 B，+280 B 为 cpu 臂与宏），cc -std=c99 -O1
-lm -ldl rc0。普通跑 rc0 五行输出同前；
OCAML_SA_GC_EVERY=1 强迫收集 rc0 五行输出不变——
68258 的 exit 1 洞关闭。

## 提交链

- checkpoint 6d63ef6（探针入 test_sci）
- 实现 4322a8c（lib/emit_c.ml + lib/interp.ml）
- 本 RESULT 提交收尾（新头见报告）

## 残差

AGENTS B/unknown B/demos 待 muse 裁；descriptor env 跟随
范围待 komodo/muse 裁（68211 未裁前不实施 A）；recv/epoll
sentinel 已裁保不变（63269）；tmpnam/tempnam 保登记；
FreeBSD/NetBSD/OpenBSD cpu 回退 mono 登记；剩余 stub 209
全已裁集，待镜像 0；ococ hello 段待用户放行（线外）。
