# RESULT ruili-c scanf-pushback A 段 2026-12-19

基线：ruili-c 头 ce74268361dbfa5fed1d19b97bfebf1f080ab9ce
（已推送远程，全量 900/0），本机 ~/workspace/ocaml-sci，
工作树干净，OCaml 5.3.0/dune 3.25.0，TMPDIR 指
workspace，未连 25027，未碰 SAB/仓 AGENTS.md（已读，
C deferred 与派工冲突按派工走）。先读 scanf-pushback
评估 RESULT，执行选项 A。探针 scratch
~/workspace/ocaml-sci-tmp/scanf-pushback-a/。

## 实现

emit_c main 包装内 externs 含 scanf/getchar 时 emit
setvbuf(stdin, NULL, _IONBF, 0)（lib/emit_c.ml +10 行，
含注释）。stdio.h 恒含，无新依赖。双端统一为
pushback 丢失形：scanf/getchar 与 raw sa_io_read 混用
只丢分隔 pushback 一字节（解释器现行形，同 glibc
ungetc+read 契约），不再丢整段 libc 缓冲窗，合法程序
静默分叉关闭。登记分叉：无 main 库形不覆盖（调用方
自理）、程序自调 setvbuf 后以其为准、声明二名程序
scanf/getchar 逐字节 syscall 代价、fdopen(0) 独立
句柄分裂（glibc 亦然）不变。

## 探针与全量

新探针五检查：emit_c/interp scanf_pushback_a 与
getchar_pushback_a 同源差分（stdin 双端喂入；
run_case 加 ?stdin、新增 expect_run_stdin dup2 形），
加 emit_c stdin ionbf gating 文本检查（声明二名有
setvbuf、未声明无）。
- fail-before 全量 902 passed; 3 failed; 0 skipped，
  恰三新 emit_c 检查（mix 双例 n=0 整段被缓冲吞、
  gating 缺失），interp 两例 pass，无 flaky。
- 手工 pass-after：mix1/mix3 解释器与 build-c
  （cc -std=c99 -pedantic-errors）逐字节 diff 一致
  rc0（a=42 n=6 s=[hello] / g=X n=6 s=[hello]，
  含尾换行）。
- pass-after 全量三跑：903/2（ssh openssh interop +
  asm e2e pty）、902/3（core_http_client + sse +
  core_pty）、905 passed; 0 failed; 0 skipped
  （905 = 基线 900 + 五新检查；前两跑失败名全既往
  负载 flaky 轮换，新探针三跑全 ok）。

## 残差

AGENTS B 归属、unknown B 支持面、demos 语料落点待
muse 裁；tmpnam/tempnam 保登记；recv sentinel 已裁
保不变（63269）；剩余 stub 209 名全已裁集，待镜像
0。scanf stdin pushback 跨界关闭（无 main 库形登记）。
