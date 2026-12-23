# RESULT ruili-c panic ASM 动态文 B1（KF-ASM-01，2026-12-23）

muse relay 84911「下一段:residual下一簇自选推进」，
第二簇自选 KF-ASM-01 的 B1 子段（ASM 动态文
helper）。本文件为收尾 worker 补写：前一 worker
三提交已落盘、suite 已跑完，停在写 RESULT 前；
收尾只核读数、写本文件并提交，不扩面。

## 选型与理由

待实施批剩余 3 条现读复核：KF-LDN-01/02
writev/sendmsg 乙真实现按 WQ1 全按荐排残项24
后，残项24 held，不先行；KF-ASM-01 残差经上一
簇实测修正只剩无文本（B0 三码 rc 现形已等），
B1 为 DESIGN 实施序 P-B1、PQ4/PQ6 全按荐
（83211）、可单段闭合（helper 条件发射 + 三
调用面 + PQ6 len 守卫），B2 内部固定码 rodata
留下一簇。不碰 held（残项11/21/24/25、
inventory166/169、resweep99、ococ hello、
27 备份、SAB）。

基线 fa116d67d478408ee89a75c87affeae45c6181c8，
分支 ruili-c-panic-residual-design，工作区
~/workspace/ocaml-sci-panic-residual-design。
收尾现读 HEAD/分支与派单一致，工作树仅既有
.tmp/ 与 sa_c_*.txt 等 scratch（未入仓、未删），
仓内 AGENTS.md 与 shared_work_coordination
SKILL 已读。

## 提交链

| 序 | 提交 | 内容 |
|---|---|---|
| 基线 | fa116d6 | panic 第二文本 P-A closure |
| probe | fce0700bf04ec01db6c95d791f58b28bca607eed | PROBE + 证据 fail-before 30 行 |
| 实施 | 6e898695e00d39f8eb8fa62281f901faa533a359 | lib/emit_asm.ml + lib/emit_c.ml |
| pin+登记 | 06b24009a6290586d995c3d54784fc58fef58665 | panb1 20 名 + 登记表收窄 |
| 收尾 | 本 RESULT 提交 | 只加本文件 |

## 实施

ASM 新增条件发射 helper `.Lsa_panic_dyn`：
Panic/Panic_msg/assert_eq 全形同入口，码与 len
先 i63 归一（interp `Int64.to_int` 63 位截断
规格形），PQ6 守卫（len<=0 / 过 1GiB 帽 /
null 指针 -> 空文），write-all 写
`PANIC: code=<n> <msg>\n` 至 stderr，退出
128+(code&127)。emit_c `sa_panic_user` 同归一
（码/len i63 + 同守卫），三端逐字节等目标形。
无 panic 程序不发射 helper（体积零增，pin 锁）。

## 读数

- probe（PROBE-SPEC C 组 27 形 + 3 体积形，
  interp/emit_c/emit_asm 三端 rc/stdout/stderr
  逐字节）：fail-before match 1 /
  interp+emit_c-only 22 / interp-only 4，
  silent 0；实施后 27 match，silent 0。证据
  known-fork-registry-panb1-evidence-20261223
  .jsonl 60 行（before 30 + after 30）。
  详见 PROBE-ruili-c-panic-asm-b1-20261223.md
  （含码宽 i63、len i63+守卫两实测修正登记）。
- pin：panb1 三端 20 名全 ok（suite 日志 panb1
  20 行 ok：panic 码形 5、msg 形 5、守卫形 4、
  assert_eq 3、stdout 前缀 1、helper 体积 2）。
- full suite：前一 worker 落盘日志
  .tmp/panb1/suite.log（1659 行，md5
  e205153041f9447198be53e5ad610db5）尾行原文
  `1477 passed; 1 failed; 0 skipped`，收尾
  引用原文未重跑。唯一 FAIL 原文
  `FAIL asm panic masks code to 7 bits
  (condition false)`——非 tls flaky 族，不冒充
  全绿。根因现读核实：该旧 pin 在 test_sci.ml
  以字面量 `and eax, 127` 查 panic(200) 的 ASM
  文本，B1 后掩码移入 helper 为 `and edi, 127`
  （lib/emit_asm.ml 现读），字面量过期致确定性
  FAIL；掩码语义本身由 panb1 三端 pin 的
  rc/stderr 逐字节读数覆盖（panic7/105/neg1
  等全 ok），非静默错值。本收尾按派单只加
  RESULT、不改 pin，该 FAIL 留待 watch 裁定
  随下一簇或单独小修更新 pin 字面量。上一段
  基线 1457/1（tls flaky 同名）+20 panb1
  = 1477，tls 族本跑全 ok。
- 登记表：KF-ASM-01 不退役，残差收窄为 B2
  固定码文，entries/candidates/tombstones
  30/0/11 不变，change_log 30 -> 31（末条
  panic-asm-b1，84911），registry_sha256
  28d712c60ca1efa8baa40be9bc8db2a3a309fba348
  87ac36c3133d5cf98555cd。gate PASS、
  harness S6/T6/U6 全 PASS（06b2400 提交
  记录口径，收尾未重跑 gate）。
- 478 全扫未跑：本段改 ASM/emit_c panic 文与
  守卫，478 口径（exit/stdout）构造上不变且
  probe 27 形三端 rc/stdout 全同；478 基线
  match327/mismatch1/静默0 不冒认新扫读数。

## 残差 / 未做

- KF-ASM-01 B2 内部固定码 rodata 整行文
  （100/107/109/1215/1216/1402/9001 等）：
  留下一簇，helper 入口可复用。
- muse 85088 裁决（借码文 exact 照 oracle +
  heap>1GiB 双端 panic107）：并入下一簇，
  本段未做。
- 子帽过读/守卫面（PQ7）仍登记未收。
- suite 唯一 FAIL 旧 pin 字面量（上）：未修，
  待 watch 裁定。
- 478 全扫未跑（口径见上）。
- 未推送、未发 relay、未改水位；待 watch
  核推回读并汇报 muse。
