# cold38a–e 逐刀清单与现头一致性复核（2026-12-28 01:0x CST，muse101306，未构建）

复核对象：RUNBOOK-cold38.md、cold38-checklist-100090-20261227.md、
仓内 tools/cold38/cold38-exec.sh、docs/cold38-gate-fix-20261227.md、
docs/cold38-rollback-md5-table-20261227.md（+ tools/cold38/rollback-md5-table.json）。
现头口径：layola13/ocaml-sci xiaomao-sla = b6942755（远端 ref 现读，
epoch 47，slabob r7 merge GHA fix）；htch-runtime MemAvailable 约 0.77GB
< 4GB 门，未构建、未编辑源码。

## 差异（清单已过期，须按本件修正后开建）

1. 基线过期：清单基线 cold37 1cde4536、汇总头 7e23d572（epoch31、
   test_sla 1389/0/0）。现头 b6942755 领先 7e23d572 共 40 提交
   （compare 现读 ahead 40 / behind 0），epoch 31→47，
   lib/emit_asm.ml +896/-24、lib/inline_asm.ml +8/0、
   test/test_sla.ml +1522/-45。开建前必须以当时现头重定 baseline
   （存档 baseline 二进制 + 探针 md5），不得从 1cde4536 起步；
   test_sla 预期读数 1389 作废，以重定 baseline 当轮全量读数为准。
2. 38a 入口未变：lib/inline_asm.ml:103 `let recursive_funcs m =`
   （现头 blob 现读，行号与 RUNBOOK 一致）。
3. 38b 入口行号移位：RUNBOOK 记 lib/emit_asm.ml:143398-143449
   pure_callees；现头（144868 行）定义在 144262
   `let pure_callees : (string, unit) Hashtbl.t`、填充 144313，
   编辑点按符号定位，不按旧行号。
4. 38c getenv 处数变化：清单记 30 处；现头 emit_asm.ml
   Sys.getenv/getenv_opt 行数 38。开建前按现头重列清单再上提，
   三档 env md5 门（默认 / SA_SLOT_SHARE=1 / SA_NO_REGALLOC=1，
   38d 顺带 SA_COMDAT_HELPERS=1）不变。
5. 38e 入口行号移位：RUNBOOK 记 lib/emit_asm.ml:2350-2395
   loop_bonus_at；现头定义在 2383，调用点 2435/2564/3208/3568 等，
   前置证明（label 唯一 + 无绕 Referee.verify 直达点）按现头重核。

## 未变（核对一致）

- 执行命令：tools/cold38/cold38-exec.sh `preflight`（MemAvailable
  >= 4194304kB + ocaml/dune 现核）与
  `gate <38a|38b|38c|38e> <baseline_exe> <candidate_exe>`
  （双臂子集二分 + md5gate，env 档 md5-only 1 轮），与
  docs/cold38-gate-fix-20261227.md 一致。
- 预期读数口径：.o md5 预期 = 同轮 baseline 臂实测（非预置常数），
  subset8 8/8（r1/r6/r12）+ 探针 md5 全等；计时 12 轮交错中位，
  > baseline+1% 整刀回退，38a/38b/38c 中性保留记中性、38e 中性回退。
- 回退判据：docs/cold38-rollback-md5-table-20261227.md 逐刀表不变，
  一刀只改一刀面、diff 越界整刀回退、不连坐已过门刀；
  输出字节不变 epoch 不升；AO-AV 不碰；--run-file 禁用；
  38b 为 BEAR 后端文件，落地后同步 BEAR 说明。
- 余项仍在：dup_wide 探针二选一写死、38d 长度守卫、38e 重复 label
  策略，内存门前轻活可补。

## 结论

清单框架（顺序/命令/门/回退）仍可用，但基线、epoch、test 预期与
38b/38c/38e 入口定位已过期，按上表修正后才可开建；真正开建仍差
MemAvailable >= 4GB + 以当时现头重定 baseline。无构建证据，
不宣称收益。
