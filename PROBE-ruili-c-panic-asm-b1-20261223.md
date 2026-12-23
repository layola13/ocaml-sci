# PROBE ruili-c panic ASM 动态文 B1（KF-ASM-01，2026-12-23）

muse relay 84911「下一段:residual下一簇自选推进」，
第二簇自选 KF-ASM-01 的 B1 子段（ASM 动态文
helper：Panic/Panic_msg/assert_eq 全形）。
待实施批剩余 3 条现读复核：KF-LDN-01/02
writev/sendmsg 乙真实现按 WQ1 全按荐排残项24
后，残项24 held，不先行；KF-ASM-01 残差经上一
簇实测修正只剩无文本（B0 三码 rc 现形已等，
gaps 已修正），B1 为 DESIGN 实施序 P-B1、
PQ4/PQ6 全按荐（83211）、可单段闭合（helper
条件发射 + 三调用面 + PQ6 len 守卫），B2 内部
固定码 rodata 留下一簇。不碰 held（残项
11/21/24/25、inventory166/169、resweep99、
ococ hello、27 备份、SAB）；借码文 4 点文案与
heap alloc 分叉待 muse 裁，不自创。基线
fa116d67d478408ee89a75c87affeae45c6181c8，
分支 ruili-c-panic-residual-design，工作区
~/workspace/ocaml-sci-panic-residual-design，
开工现读 HEAD/分支一致、工作树仅既有 .tmp/
scratch、磁盘 113G 可用、AGENTS.md 与
shared_work_coordination SKILL 已读。

## 探针口径

PROBE-SPEC C 组 C1-C15/C22/C23 + D1/D2/D3，
共 27 形 + 3 形体积检查，同源 SA 三端实测
（interp `sa run` / emit_c `build-c`+cc
-std=c99 -O1 / emit_asm `build-asm`+as+ld），
rc/stdout/stderr 逐字节比目标形。目标形 =
interp 规格形：`PANIC: code=<n> <msg>\n`、
rc 128+(code&127)、码按 interp `Int64.to_int`
63 位截断打印、msg 在 len<=0 / len 过 1GiB
帽 / null 指针时为空文（bytes_of_ptr 失败
兜底）、恒补一换行。证据
known-fork-registry-panb1-evidence-20261223
.jsonl（before 30 行，stderr 只存长度+sha+
首 160 字节转义，无大 blob）。silent 口径：
任一端正常退出（rc>=0）但 rc/stdout 与目标
不等记 1；信号死/构建失败为响亮，stderr
文叉为响亮文叉，均不记静默。

## fail-before 读数（实施前实测）

match 1 / interp+emit_c-only 22 / interp-only
4，silent 0。

- match 1：C15 assert_eq 相等不触发 rc0。
- interp+emit_c-only 22：ASM 无文（panic/
  assert_eq）或仅用户文裸写无前缀/换行
  （panic_msg），rc/stdout 三端同、仅 stderr
  文叉。含 C11 100000 字节文 ASM 单次 write
  全量 100000 字节（无前缀 15 字节差）、
  C12 len=-1 与 C13b null 指针 emit_c 现形
  恰与空文目标同（glibc fwrite 容忍，守卫
  后成确定形）。
- interp-only 4（emit_c/ASM 同叉或各叉）：
  C5a panic(INT64_MIN) interp 打印 code=0
  （63 位截断）、emit_c 打印全 i64；C5b
  panic(2^62) interp 打印 -4611686018427387904、
  emit_c 打印正值（assert_eq 端 emit_c 已有
  sa_cx_js_i63 镜像，C14c 双端同，唯
  Panic/Panic_msg 未镜像）；C12b len 顶位
  置位低 63 位为 5，interp 打印 5 字节文、
  emit_c/ASM 空文；C13 len=2^40 interp 空文、
  emit_c 过读 8207 字节、ASM 过读 19644416
  字节至 EFAULT（rc/stdout 仍同，响亮）。
- C23 体积形：无 panic 程序 ASM 产物无
  helper/前缀串（25238 字节）；panic 程序
  现亦无（25306），实施后须恰一 helper 定义、
  无 panic 程序保持零增。

## 与设计稿的实测修正（登记，不改规格）

1. 码打印宽：DESIGN B1 helper 规格写「code
   有符号 64 位十进制转换含 INT64_MIN」、
   PROBE-SPEC C5 期望打印 -9223372036854775808，
   与 interp 规格端实测不符——interp 码为
   OCaml 63 位 int，Panic/Panic_msg/assert_eq
   三处均 `Int64.to_int` 截断（INT64_MIN->0、
   2^62->-4611686018427387904）。三端逐字节等
   目标下 helper 与 emit_c 均按 i63 归一打印
   （emit_c assert_eq 已有 i63 镜像先例），
   rc 低 7 位不受影响。
2. len 同理先 i63 归一再守卫（C12b）：len
   顶位置位时 interp 取低 63 位，守卫口径
   len<=0 或 >1GiB（max_block_bytes 帽）或
   null 指针 -> 空文，与 PQ6 对齐 interp
   空文形裁定一致；子帽过读（len 在帽内但
   超实际缓冲，interp 零增长补 NUL）仍为
   守卫面登记（PQ7），本段不收。
3. B0 rc 三码现形已等（上一簇修正）本段
   复核无变：probe 各形 ASM rc 与 interp/C
   全同。
