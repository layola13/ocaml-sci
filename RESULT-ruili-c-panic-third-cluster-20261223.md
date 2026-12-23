# RESULT ruili-c panic 第三簇（2026-12-23）

muse relay 84911「residual下一簇自选推进」、
85088「裁决:借码文exact照oracle原文,heap>1GiB
双端统一panic107响亮拒。续下一簇。」第三簇三件
全闭合：(1) KF-ASM-01 B2 固定码残差；
(2) 借码文 4 点 exact 照 oracle 原文；
(3) heap alloc>1GiB 双端统一 panic107。

基线 96197196bf41a35462917fe16ee54077c1f1670f，
分支 ruili-c-panic-residual-design，工作区
~/workspace/ocaml-sci-panic-residual-design，
开工现读 HEAD/分支一致、工作树仅既有 .tmp/ 与
sa_c_*.txt scratch（未入仓、未删），仓内
AGENTS.md 与 shared_work_coordination SKILL
已读。不碰 held（残项11/21/24/25、
inventory166/169、resweep99、ococ hello、
27 备份、SAB、KF-LDN-01/02）。

## 提交链

| 序 | 提交 | 内容 |
|---|---|---|
| 基线 | 9619719 | B1 收尾小修（suite1477/1） |
| probe | 4ae04863fd129c32c1f0edfbc72822963e85bb5f | PROBE + 证据 fail-before 25 行 |
| 实施 | a02389bd44a3df291694b8e8521fc99d8d2e1c5f | lib/emit_asm.ml + lib/emit_c.ml |
| pin+登记 | 359c4af12b947ef9799d7eb3daa427ea9a54da9c | panb2 23 名 + KF-ASM-01 退役 |
| 收尾 | 本 RESULT 提交 | 只加本文件 |

## 实施

1. B2 固定码文（emit_asm）：div/rem 100、heap/
   stack alloc 107、chan closed 109、growvec
   push 1215 / new 1216、unicode 1402 form 与
   UTF-8 拆标签（cap/arena 点走 OOM 文标签）、
   checked add/sub/mul 9001，各标签以 rodata
   msg 跳 B1 helper `.Lsa_panic_dyn`，三端
   `PANIC: code=<n> <msg>\n` 逐字节等。helper
   发射条件扩至 div/rem/alloc 指令与 B2 stub
   在场，无触发程序仍零增（pin 锁 div-only/
   alloc-only 恰一 helper、nopanic 零增沿
   panb1）。ASM growvec extend 同段镜像
   interp/C i63 quirk（add_len i63、非零恒
   1216 extend overflow，1215 extend 标签为
   不可达镜像点）；emit_c extend add_len 补
   i63 归一与 interp 对齐。
2. 借码文 4 点（emit_c）：unicode null 对齐
   interp oracle 原形 rc1
   `error[Runtime]: expected pointer`（不再借
   1402 form 文）；OOM 两点定点传
   `sa_unicode_normalize: out of memory`；
   yaml throw 无 jmp 定点传
   `yaml: throw without handler`（码/rc 不变）。
   OOM/yaml 常形不可达，pin 以生成 C 文本
   exact 串计数锁之。
3. heap alloc 107（emit_c+emit_asm）：C
   `sa_reg_alloc` 加 [0,1GiB] 守卫
   `sa_panic(107)`（此前 calloc 失败返 null
   rc0）；ASM heap 先 unsigned 验 size 上界
   1GiB（负数一并拒，此前 cursor 算术绕过
   帽返指针 rc0）再走 16MiB arena 帽。
   interp/C/ASM 超界与负数同 panic107 同文。

## 读数

- probe（22 形 + 3 体积形三端 rc/stdout/
  stderr 逐字节）：fail-before match 3 /
  interp+emit_c-only 15 / +登记 heap 帽 1 /
  interp-only 2（heap 107 面）/ +ASM 守卫面
  1（uni null），silent 5（heap 超界 C rc0、
  heap 负 C+ASM rc0、gv extend neg/over-cap
  ASM rc191、uni null C rc250，均为本簇
  目标面）；实施后 match 20 / 登记形 2
  （ASM heap 17MiB arena 帽 rc235 带 107 文、
  uni null ASM SIGSEGV 守卫面），silent 0。
  证据 known-fork-registry-panb2-evidence
  -20261223.jsonl 50 行（before 25 + after
  25）。详见 PROBE-ruili-c-panic-third
  -cluster-20261223.md。
- pin：panb2 23 名全 ok（B2 三端 17、uni
  null oracle/len0 双端 2、OOM/yaml 生成文
  2、helper 体积 2）。
- full suite：日志 .tmp/panb2/suite.log
  （1683 行，md5
  c779662c0b10e3d409ecc1ece94d63b2）尾行
  原文 `1500 passed; 1 failed; 0 skipped`，
  唯一 FAIL 为登记 tls flaky 同名
  `tls server asm 1302 mtls openssl`，不冒充
  全绿。基线 1477/1 +23 panb2 = 1500。
  首跑 suite 在 panb2 uni null pin 处因
  interp Runtime_error 未捕获中断（pin 形
  问题，非 lib），pin 改镜像 bin/main 的
  rc1 边界后重跑；次跑因 /tmp 满（512M
  tmpfs，ocaml_sci_* scratch 堆积）中途
  Sys_error No space left 终止，清理自有
  scratch 后重跑得上读数。单次均 <10 分钟。
- 登记表：KF-ASM-01 退役墓碑，entries/
  candidates/tombstones 30/0/11 -> 29/0/12，
  change_log 31 -> 32（末条 panic-third
  -cluster 退役，85088），layers A24/B12/C5，
  状态分布待实施批 3 -> 2（KF-LDN-01/02，
  排残项24 后），registry_sha256
  d215b7f175689f38352bee2782e18bb64c0b52005
  cc31379e7e1a6eaa25792b8。KF-PAN-02 墓碑
  借码/heap gaps 闭合更新。validate
  violations []、check-view diffs []、gate
  --expect 29,0,12 --untested 0 ok；harness
  S6/T6/U6 全 PASS（证据行 73/108/140，
  V-FAIL 0；T4 形锁代表随 C 层批全退役改取
  待实施批条，锚同步 29/0/12）。
- 478 全扫未跑：本段改 panic stderr 文、
  heap 超界 rc（107 响亮拒为裁定目标形）、
  uni null rc（对齐 oracle）；478 口径
  （exit/stdout）构造上只在上述裁定形变，
  probe 22 形三端 rc/stdout 已逐形核；
  478 基线 match327/mismatch1/静默0 不冒认
  新扫读数。

## 残差 / 未做

- ASM 守卫面（PQ7）仍登记：heap 16MiB
  arena 帽（>16MiB 且 <=1GiB ASM panic107 /
  interp+C ok）、unicode len>200000/arena
  帽 1402 OOM 文、growvec new OOM 1217
  无文、null/OOB SIGSEGV、malloc 负返 null。
  记于 KF-ASM-01 墓碑 gaps，不随退役消失。
- 101 细节等价类（PQ1 1A）未动，KF-PAN-01
  登记等价留存。
- 待实施批剩 KF-LDN-01/02 writev/sendmsg
  乙（排残项24 后，held），本段未碰。
- 478 全扫未跑（口径见上）。
- 未推送、未发 relay、未改水位；待 watch
  核推回读并汇报 muse。
