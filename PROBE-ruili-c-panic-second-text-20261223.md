# PROBE ruili-c panic 第二文本 P-A（KF-PAN-02，2026-12-23）

muse relay 84911「下一段:residual下一簇自选推进」。
自选 KF-PAN-02 panic 第二文本（P-B/P-A 定点传文
14 点）：DESIGN-ruili-c-panic-residual-closure
实施序第一（最小、纯 emit_c）、PQ2 全按荐
（83211）、文逐字以 interp 抛出点为准、不碰
held（残项11/21/24/25、inventory166/169、
resweep99、ococ hello、27 备份、SAB）；writev/
sendmsg 乙真实现按 WQ1 排残项24 后（held），
KF-ASM-01 为 B0/B1/B2 三段非单段闭合，故本段
取 KF-PAN-02。基线
05ef09100b73383ee8b22805f78dde21a7d31bd6，
分支 ruili-c-panic-residual-design。

## 探针口径

PROBE-SPEC B 组 B1-B12 + D3 两形，共 17 形，
同源 SA 双端实测（interp `sa run` / emit_c
`build-c`+cc -std=c99 -O1），rc/stdout/stderr
逐字节比目标形。证据
known-fork-registry-pan2-evidence-20261223.jsonl
（17 行，逐形 want/interp/emit_c/verdict/
silent）。silent 口径：rc 或 stdout 与目标不等
记 1；stderr 文分叉为响亮文叉不记静默。

## fail-before 读数（实施前实测）

match 7 / interp-only 9 / registered-only 1，
silent 0。

- match 7：B1 stack_alloc 107 规范文、B3
  growvec push 1215 规范文、B5 growvec new
  1216 规范文、B7 unicode form 1402 规范文、
  B10 len0 form99 rc0、D3a/D3b 用户 panic
  (1402)/(1215) 文 "panic"（防分流误伤基线）。
- interp-only 9（C 端误给规范文，rc/stdout
  双端同、仅 stderr 文叉）：B2 malloc(-1)
  107 第二文、B4/B6/B6b growvec extend 1216
  第二文、B8/B9a/B9b/B9c/B12 unicode UTF-8
  1402 第二文（B12 stdout=`pre\n` 双端同）。
- registered-only 1：B11 unicode text=null
  借码形，interp rc1 `error[Runtime]: expected
  pointer` / C rc250 1402 form 文。PQ3 荐正名
  但文案设计稿只给「如/类」且 null 点另议，
  属裁定未覆盖新面，本段不硬翻、登记待裁
  （借码 4 点：unicode null/OOMx2、yaml throw
  借 100）。

## 与设计稿的两处实测修正（登记，不改规格）

1. rc 公式 128+(code&127)：1215→191、1216→
   192、9001→169。DESIGN/PROBE-SPEC B3-B6 与
   KF-ASM-01 gaps 写的 255/128/239 为算术误；
   ASM 实测 growvec push rc191、new rc192、
   checked add rc169，与 interp/C 全等——
   B0「修 rc」三码现形已等，ASM 残差只剩
   无文本（B1/B2）。登记表 gaps 随本段修正。
2. growvec extend 非零恒 panic 1216：interp
   `len > Int64.to_int Int64.max_int - add_len`
   中 to_int max = -1（63-bit），add_len>0 恒
   真；emit_c 以 i63(INT64_MAX)=-1 镜像
   （emit_c 注释明记 quirk 镜像）。故 1215
   extend 第二文点双端不可达，B4 实测形为
   1216 extend overflow；14 点中该点仍按定点
   传文改字面（quirk 若日后修，文已对），
   pin 以可达形锁之并注明不可达。

另实测邻面（不入本段、登记待裁）：heap
`alloc 1073741825` interp panic 107 rc235 /
C rc0 返 null（stack_alloc 同形双端 107
同文，B1 以 stack 形锁规范文）。C heap alloc
无 1GiB 帽与 interp 分叉，非第二文本面。
