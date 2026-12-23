# PROBE ruili-c PQ9 Try 非 fallible + early_return 实施段（2026-12-23）

依据 muse relay 85701「PQ9裁决:emit_c对齐
interp/ASM返status,early_return一并定」与第四簇
RESULT §4.1 荐案（A：emit_c 对齐返 status；
early_return 随 PQ9-A 一并定：fallible status1、
非 fallible 返 1）。荐案与裁决一致，不冲突。
基线 9ee9b9424c9a8becaacd6ae56d2da61cf844b3f2
（第五簇头，已推回读），分支
ruili-c-panic-residual-design，工作区
~/workspace/ocaml-sci-panic-residual-design，
开工现读 HEAD/分支与基线一致，工作树仅既有
.tmp/ 与 sa_c_*.txt scratch（未动）；仓内
AGENTS.md 与 shared_work_coordination SKILL
已读，磁盘 113G。不推送、不发 relay、不改水位；
不碰 held（残项11/21/24/25、inventory166/169、
resweep99、ococ hello、27 备份、SAB、LDN）。
禁用 --run-file；ASM 面 native build-asm→as→ld。

## probe 方法

复用 try4 12 形扩至 21 形（+t13 非 fallible
helper 算术形、+e1..e8 early_return 形），三端
rc/stdout/stderr 逐字节：interp `run`、emit_c
`build-c`+cc -std=c99 -O1 -lm、ASM native。
status 源 sa_fs_read_file 缺失 status=3。
证据 known-fork-registry-pq9-evidence-20261223.jsonl
（before 21 行，实施后追加 after 21 行）。

## fail-before 读数

match 15/21、fork 6、silent 0。

- t1/t2/t7/t8/t9 非 fallible 包裹 status3：
  interp=ASM rc3 无文（t7 stdout 前缀保留），
  emit_c rc131 `PANIC: code=3 panic`。
- t13 非 fallible helper + 调用方算术
  （w=add r,41）：interp rc41、ASM rc44、
  emit_c rc131。interp 非 fallible Try 以
  VFallible(status,payload) 泄漏出函数，
  算术取 payload（0）而非 status；ASM rax=
  status。只改 emit_c 返 status 会留下
  interp 41 vs C/ASM 44 的值分叉，故实施须
  同修 interp 泄漏：非 fallible 包裹返 plain
  status 值（fallible 包裹不变）。
- t10/e1..e5/e7/e8 early_return：三端同拒
  ForbiddenSyntax `unrecognized line
  'early_return '`（fold_defs 尾空格）。
  e6 `early_return 5` 同拒（启用后仍须拒，
  不扩形）。
- 其余 match：fallible 包裹、成功形、
  ? 非 fallible 值拒绝（t11）。

## 实施计划

1. flattener：classify_direct early_return
   精确匹配改 trim 后匹配（`early_return 5`
   仍拒），启用源形。
2. emit_c：Try_op/Try_bare 非 fallible 分支
   sa_panic(status) 改 frame_pop 后
   `return status;`；Early_return 非 fallible
   `return 0;` 改 `return 1;`（fallible
   {1,0} 不变）。
3. interp：Try_op/Try_bare/Early_return 在
   非 fallible 包裹时 finished  plain
   VInt status / VInt 1（fallible 不变
   VFallible）；消 t13 泄漏分叉。
4. emit_asm：Early_return 裸跳改 rax=1、
   rdx=0 后跳 ret（fallible status1/payload0
   与非 fallible 返 1 同形）；Try 已返 status
   不动。
5. pin：try4 现形锁改目标形（fork 5 名改
   match、early_return 死形拒改启用形），
   新增 t13/e 形 pin；登记表 KF-NBR-03
   退役墓碑 + change_log；harness/gate；
   full suite 单次 <10 分钟；478 口径受
   emit_c/interp Try 语义影响，跑全扫或
   定向并明列；RESULT 收尾。
