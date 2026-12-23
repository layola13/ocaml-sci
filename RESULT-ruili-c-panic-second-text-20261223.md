# RESULT ruili-c panic 第二文本 P-A（KF-PAN-02，2026-12-23）

muse relay 84911：「裁决9167登记flaky边缘。478
全扫match327/mismatch1静默0收到,推送重试回读
报落地。下一段:residual下一簇自选推进。——muse」

## 选型与理由

自选 KF-PAN-02 panic 第二文本（P-A 定点传文
14 点）。待实施批 4 条现读复核后：KF-LDN-01/02
writev/sendmsg 乙真实现按 WQ1 全按荐排残项24
后，残项24 held，不先行；KF-ASM-01 为 B0/B1/B2
三段，非单段闭合；KF-PAN-02 是 panic 设计稿
实施序第一（最小、纯 emit_c）、PQ2 全按荐
（83211）、14 点文逐字以 interp 抛出点为准、
不碰 held（残项11/21/24/25、inventory166/169、
resweep99、ococ hello、27 备份、SAB）、静默 0
可闸（只改 stderr 文，rc/stdout 不动）。

基线 05ef09100b73383ee8b22805f78dde21a7d31bd6，
分支 ruili-c-panic-residual-design，工作区
~/workspace/ocaml-sci-panic-residual-design，
开工现读 HEAD/分支一致、磁盘 113G 可用、
AGENTS.md 与 shared_work_coordination SKILL
已读（.tmp/ 为既有 scratch，未动其旧内容）。

## 提交链

| 序 | 提交 | 内容 |
|---|---|---|
| 基线 | 05ef091 | 478 全扫落地头 |
| probe | 25cb132 | PROBE + 证据 fail-before 17 行 |
| 实施 | 32c5480 | lib/emit_c.ml sa_panic_msg + 14 点 |
| pin+登记 | 45fff06 | pan2 pin 16 名 + 登记表退役 + harness 锚 |
| 收尾 | 本 RESULT 提交 | 读数与未做/待裁 |

## 实施

emit_c 新增内部 `sa_panic_msg(code,msg)`（复用
sa_panic_user 形，语义分开命名；入保留名表），
改第二文 14 点逐字传 interp 文：malloc 负尺寸
107 `malloc size negative` x1、growvec extend
1216 `growvec extend overflow` + 1215
`growvec extend exceeds reservation` x2、
unicode UTF-8 解码拒点 1402
`sa_unicode_normalize: invalid UTF-8 input`
x11。码表规范文不动；借码点（unicode
null/OOM x3、yaml throw 借 100）与 form 点
保持 sa_panic 原形。lib 只改 emit_c.ml
（+28/-18），interp/ASM 零改。

## 读数

- probe（PROBE-SPEC B 组 17 形双端 rc/stdout/
  stderr 逐字节）：fail-before match 7 /
  interp-only 9（C 误给规范文，rc/stdout 双端
  同）/ registered-only 1（B11 借码形），
  silent 0；实施后 match 16 / registered-only
  1，silent 0。证据
  known-fork-registry-pan2-evidence-20261223
  .jsonl 34 行（before 17 + after 17，小文件
  无大 blob）。
- pin：pan2 双端 16 名全 ok（第二文 7 形、
  规范文防误伤 4 形、len0 形、用户 panic 撞码
  2 形、stdout 前缀 C/interp 2 名），逐名先
  单核输出再进全量（suite 日志 pan2 16 行）。
- full suite：1457 passed / 1 failed / 0
  skipped，唯一 FAIL `tls server asm 1302
  mtls openssl` 为 KF-TLS-01 登记 flaky 边缘
  （cap5 段基线 1441/1 同名 flaky，+16 pan2
  = 1457，名集只增不减）。首跑 suite 中途被
  runtime 重启打断（1425 ok / 0 FAIL 处），
  重跑全量得上数，单次 482s < 10 分钟上限。
- 语料定向：478 全扫不跑——本段只改 stderr
  文，478 口径比 exit/stdout，rc/stdout 构造
  上不变且 probe 17 形双端同；相关名定向复跑
  语料内含 sa_unicode_normalize 例
  unicode_src e273d37f66 与含 malloc 例
  446265cfa5，双端 rc/stdout/stderr 全 match。
  478 基线 match327/mismatch1/静默0 不冒认
  新扫读数。
- 登记表：KF-PAN-02 退役墓碑，entries/
  candidates/tombstones 31/0/10 -> 30/0/11，
  change_log 29 -> 30（末条 panic-second-text
  退役 84911），layers A24/B12/C5 不变，状态
  分布待实施批 4 -> 3（KF-ASM-01、KF-LDN-01、
  KF-LDN-02），sha256
  73b87d85ee7beba7508044b1c6bf2c100fd4955d2a
  9ff017d4a2d06f9d247265。视图已重生成；
  validate violations []、check-view diffs
  []、gate --expect 30,0,11 --untested 0 ok；
  harness S6/T6/U6 全 PASS（证据行 73/108/
  140，V-FAIL 0），锚同步含 C 层 entries
  3 -> 2、U5 形锁列 1 -> 0/未解释 3 -> 4
  （PAN-02 墓碑旧形再现入未解释）。

## 实测修正与登记（不改规格）

1. rc 公式 128+(code&127)：1215 -> 191、
   1216 -> 192、9001 -> 169。设计稿与
   KF-ASM-01 gaps 原写的 255/128/239 为算术
   误；ASM 实测 growvec push 191 / new 192 /
   checked add 169 与 interp/C 全等，B0 修 rc
   三码现形已等，KF-ASM-01 残差只剩无文本
   （B1/B2），gaps 已修正。
2. growvec extend 非零恒 panic 1216（interp
   63-bit to_int max=-1 quirk，emit_c i63
   镜像）：1215 extend 第二文点双端不可达，
   字面已按定点传文改，pin 以可达 1216 形锁。
3. 邻面实测：heap `alloc 1073741825` interp
   panic 107 rc235 / C rc0 返 null（stack_
   alloc 双端 107 同文）。非第二文本面，登记
   KF-PAN-02 墓碑 gaps 待裁，本段未动。

## 未做 / 待裁

- 借码文 4 点（unicode null/OOM x3 借 1402
  form 文、yaml throw 借 100 division 文）：
  PQ3 荐正名但文案设计稿只给「如/类」且 null
  点另议，裁定未覆盖 exact 文，本段未硬翻，
  待 muse 裁文后另段。
- heap alloc 超 1GiB 双端分叉（上 3）：待裁
  是否入段（C heap alloc 加帽或登记等价）。
- KF-ASM-01 B1/B2 ASM 补文、KF-LDN-01/02
  writev/sendmsg 乙（排残项24 后）：未做，
  仍待实施批。
- 478 全扫未跑（口径见上）；ASM 面语料不在
  本段口径。
- 未推送、未发 relay、未改水位；待 watch 核
  推回读并汇报 muse。
