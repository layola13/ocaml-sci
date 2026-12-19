# RESULT ruili-c modstate plain 名同名修复段 2026-12-19

基线：ruili-c 头 1fa3b9f4adbfa2bcd3dddd803e0565611c17327a
（已推送远程，全量 905/0），本机 ~/workspace/ocaml-sci，
工作树干净，OCaml 5.3.0/dune 3.25.0，TMPDIR 指
workspace，未连 25027，未碰 SAB/仓 AGENTS.md（已读，
C deferred 与派工冲突按派工走）。探针 scratch
~/workspace/ocaml-sci-tmp/modstate-plain/。

## 裁决与样本位

komodo 裁决 relay 67800：modstate emit_c 侧改，plain
语义镜像 _u64 extern；真 hello 文件本就是 _u64 形，
plain 名系替身假设。真样本 layola13/ocaml-sa 分支
sample/ruili-c-hello 头
dc215d61849a9fd0e50bc4a840efe0a4cb208eba，
samples/ruili-c-interface-2026-12-19/ 四件
（hello.sa 11856 行 24 extern、hello-externs.txt、
INTERFACE.md、SHA256SUMS），已拉样本 sha256sum -c
三件全 OK。接口口径：SA 文本交换、--clang 为构建
变体选择器非运行时自编译、pin54d 快照。

## 实现

最小安全形双改：emit_c 内部 helper
sa_modstate_get/set 改名 sa_cx_modstate_get/set
（sa_cx_ 前缀惯例，定义/调用点/符号表三处），plain
名永久释放；plain sa_modstate_get/set 镜像为 core
别名（core_externs + emit_core 分支 + interp 分支），
与 _u64 对共用同一表，双端语义一致（缺键读 0、
set 返 0）。lib/emit_c.ml、lib/interp.ml 共 +11/-10。
登记分叉：emit_asm plain 名未镜像（stub exit 99，
_u64 形已有）；plain 名 arity 不符走 core 弱 stub
响亮形同 _u64。

## 探针与全量

新探针两例：emit_c/interp modstate_plain_a 同源差分
（plain set→_u64 get、_u64 set→plain get 共表、
缺键 0）。
- fail-before 全量 905 passed; 2 failed; 0 skipped，
  恰两新探针（emit_c 符号同名响亮拒绝、interp
  unknown extern sa_modstate_set），无 flaky。
- 手工 pass-after：probe.sa 解释器与 build-c
  （cc -std=c99 -pedantic-errors）逐字节 diff 一致
  rc0（a=42 b=9 c=0）。
- 真 hello 试跑：build-c rc0（hello.c 1185253 B），
  cc -std=c99 -O1 -lm -ldl rc0（仅 warning），运行
  rc1 死于弱 stub sa_thr_tls_set（先于三缺口）。
- pass-after 全量两跑：906/1（emit_c
  core_http_client 既往 flaky）、907 passed;
  0 failed; 0 skipped（907 = 基线 905 + 两新探针）。

## 三缺口登记定价（真样本 24 extern）

sa_fd_write(fd: i32, &buf: ptr, len: i64) -> i64、
sa_last_errno() -> i64、sa_signal_pending() -> i64
三名 lib/ 全缺席：解释器 unknown extern、emit_c
弱 stub 响亮 exit 1（非静默）。定价：sa_fd_write
write(2) 直写约 15 行 + 探针；sa_last_errno 读
errno 槽约 10 行（与 __errno_location 槽同源）；
sa_signal_pending locked exchange 信号掩码，须
handler 安装语义对齐 bear asm，约 60-100 行，
语义待 komodo/bear 定。另实测首死 sa_thr_tls_set
同属 thr 家族缺口，hello 跑通需 thr TLS/mutex/cond
整族定价另段。

## 残差

AGENTS B 归属、unknown B 支持面、demos 语料落点待
muse 裁；tmpnam/tempnam 保登记；recv sentinel 已裁
保不变（63269）；剩余 stub 209 名全已裁集，待镜像
0。ococ hello 阻塞转 thr 家族 + 三缺口，待派工。
