# PROBE ruili-c panic 第三簇（2026-12-23）

muse relay 84911「residual下一簇自选推进」、
85088「裁决:借码文exact照oracle原文,heap>1GiB
双端统一panic107响亮拒。续下一簇。」第三簇三件：
(1) KF-ASM-01 B2 固定码残差（DESIGN 实施序
P-B2：100/107/109/1215 push-extend/1216
reservation-extend/1402 form-UTF8 拆标签/9001）；
(2) 借码文 4 点 exact 照 oracle 原文（unicode
null/OOMx2、yaml throw）；(3) heap alloc>1GiB
双端统一 panic107。基线
96197196bf41a35462917fe16ee54077c1f1670f，
分支 ruili-c-panic-residual-design，开工现读
HEAD/分支一致、工作树仅既有 .tmp/ 与 sa_c_*.txt
scratch、AGENTS.md 与 shared_work_coordination
SKILL 已读。不碰 held（残项11/21/24/25、
inventory166/169、resweep99、ococ hello、
27 备份、SAB、KF-LDN-01/02）。

## 探针口径

22 形 + 3 体积形，同源 SA 三端实测（interp
`sa run` / emit_c `build-c`+cc -std=c99 -O1 /
emit_asm `build-asm`+as+ld），rc/stdout/stderr
逐字节比目标形。目标形 = interp 规格形
`PANIC: code=<n> <msg>\n`、rc 128+(code&127)；
unicode null 目标为 interp oracle 原形
rc1 `error[Runtime]: expected pointer\n`
（85088 exact 照 oracle）。证据
known-fork-registry-panb2-evidence-20261223
.jsonl（before 25 行，stderr 只存长度+sha+
首 200 字节转义）。silent 口径：任一端正常
退出（rc>=0）但 rc/stdout 与目标不等记 1
（登记形 ASM heap 16MiB arena 帽除外）；
信号死/构建失败响亮，stderr 文叉响亮。

## fail-before 读数（实施前实测）

match 3 / interp+emit_c-only 15 /
interp+emit_c-only+登记 heap 帽 1 /
interp-only 2 / interp-only+ASM 守卫面 1，
silent 5（均为本簇目标面，实施后须归零；
登记 heap 帽形不计）。

- match 3：gv extend 0 元 ok、heap 小 alloc ok、
  uni null len0 ok。
- interp+emit_c-only 15（ASM 无文，rc/stdout
  三端同）：div0/rem0 100、stack>1GiB 107、
  chan closed 109、checked add/sub/mul 9001、
  gv push 1215、gv new 1216、uni form/UTF-8
  1402、stdout 前缀 div0。另 gv extend 三形
  （neg/small/over-cap）interp+C 同 1216
  extend overflow，ASM 分别 rc191（full 标签
  1215）/SIGILL/rc191——ASM 未镜像 interp/C
  i63 extend quirk（非零 add_len 恒 1216），
  B2 须同段镜像，否则三端 rc 不等、KF-ASM-01
  不能退役。extend neg/over 两形计 silent
  （rc 正常退出但不等），small 形 SIGILL
  响亮不计。
- interp-only 2（heap 107 面）：alloc
  1073741825 interp panic107 rc235 / C rc0
  返 null（silent）/ ASM rc235 无文；alloc
  -1 interp 107 / C rc0 返 null / ASM rc0
  （cursor 算术绕过 16MiB 帽，silent）。
  85088 裁统一 panic107：C sa_reg_alloc 加
  [0,1GiB] 守卫、ASM heap 先验 size 上界
  （unsigned ja 1GiB 同时拒负数）再走 arena 帽。
- uni null len1：interp rc1 oracle 原文 /
  C rc250 借 1402 form 文（silent，rc 不等）/
  ASM SIGSEGV（守卫面 PQ7 登记，不入本簇）。
  借码其余 3 点（uni OOMx2、yaml throw 无
  jmp）常形不可达：文案照 DESIGN oracle 原文
  `sa_unicode_normalize: out of memory` /
  `yaml: throw without handler` 定点传文，
  pin 以生成 C 文本锁之。
- heap 17MiB 形：interp/C rc0、ASM rc235
  （16MiB arena 帽，PQ7 登记面差，本簇不改
  帽界，只补文）。
- 体积形：无 panic 程序 ASM 无 helper
  （25238 字节）；div-only / alloc-only 现亦
  无 helper（25696/25655），B2 后须恰一
  helper、无触发形保持零增。helper 发射条件
  须扩至 B2 触发面（div/rem/alloc 指令 +
  uni/chan/checked/growvec stub 在场），漏判
  后果为链接未定义标签响亮失败，非静默。
