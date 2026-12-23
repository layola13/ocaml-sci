# RESULT ruili-c KF-NBR-01 malloc/realloc 负守卫（2026-12-23）

依据 muse relay 87279「下一段自选最弱面
开工,落地报」。基线
d435bdb128fff2a833d5107584edad0b16a6fa0c
（第三段 KF-TLS-01 头，已推回读，
suite1560/0/0，登记 23/0/18、
change_log43，478 match328/mismatch0/
timeout10/静默0未解释0），分支
ruili-c-panic-residual-design，工作区
~/workspace/ocaml-sci-panic-residual-design。
开工现读 HEAD/分支一致、tracked 干净
（既有 untracked scratch 不入仓不删）；
已读仓内 AGENTS.md、第三段 RESULT 与
known-fork 登记表全部现行 23 条。不推送、
不发 relay、不改水位（待 watch 核推回读
汇报 muse）；不碰 held 项（residual11、
inventory166/169、resweep99、ococ hello、
27 备份、SAB）；待裁两项不自决（RSA>2048
客户端 CertificateVerify ASM 响亮面、
KF-TLS-01 销登记阈值 N）。

**结论：自选最弱面第四段实施闭合，静默
错值 0，闸过。** 选 KF-NBR-01 gaps 明记
「malloc负守卫面」：interp/emit_c 对
malloc 负 panic107「malloc size
negative」、realloc/sa_mem_realloc 负
panic1704「realloc size negative」（含
i63 截断），唯 ASM stub 无守卫、算术
回绕返非空指针（静默类；登记 shapes
旧记「malloc负返null」核正为返 nz）。
probe 15 形 before match4/fork11/静默1
→ after match13/fork2/静默0（fork2 为
超帽正数残差，见下）；pin 7 名；full
suite 1567/0/0；登记 23/0/18 不变、
change_log44；478 全扫 match328/
mismatch0/timeout10 未解释0。

选型排除（现读登记表 23/0/18 后）：
KF-DIR-05 held 随166；KF-LDN-01/02
writev/sendmsg 待实施批设计面；
KF-SIG-01 SIGPIPE 翻向无裁定不硬翻；
KF-NBR-04/05 shapes 陈旧纯证据面；
KF-NBR-01 累积超帽动态扩容设计面、
unicode len 帽/null-OOB 本段不动；
PAN/TMO 登记等价与 flaky 无真推进面；
KF-TLS-01 残差两项待裁。malloc 负守卫
方向已锁（镜像既有两端），可闭合子段。

## 提交链

| 序 | 提交 | 内容 |
|---|---|---|
| 基线 | d435bdb | 第三段头（已推回读） |
| probe | 2c198f7 | PROBE+证据 before，match4/fork11/静默1（15 形） |
| 实施 | ea53798 | ASM 负守卫 i63 归一，after 静默0，证据补 30 行 |
| pin | 24ab63a | nbr1neg pin 7 名，抽块单跑 7/7 后提交 |
| 登记+语料 | ff761d6 | gaps/shapes 核正、change_log44、harness 锚、478 证据 gz |
| 收尾 | 本 RESULT 提交 | 只加本文件 |

## 实施面（lib/emit_asm.ml）

- malloc stub：rdi 先 i63 归一
  （shl1/sar1，同 .Lsa_panic_dyn 与
  emit_c sa_cx_mem_i63），负 → panic107
  「malloc size negative」exact（20 字节）；
  非负走既有 arena（2^63 归一 0 返 nz，
  超帽返 null 不变）。
- .Lsa_realloc_impl（realloc/
  sa_mem_realloc 共用）：rsi 同归一，负
  → panic1704「realloc size negative」
  exact（21 字节），守卫在 [rdi-8] 头
  读取前，realloc(null,-1) 同 panic；
  非负路径不变（超帽 exit40 维持）。
- panic helper 发射条件补 malloc/
  realloc/sa_mem_realloc 声明面，rodata
  补两文案。interp/emit_c 零改。

## 读数

- probe（15 形×三端同源码，nz/null
  打印+return 字节编码，脚本
  .tmp/nbr1neg/probe.py 不入仓，静默=
  同 rc 异 stdout）：before match4
  （m04 malloc0/m05 malloc16 写读65/
  r04 realloc0/r05 grow69）/fork11/
  静默1——m01/m02/m07 malloc 负、r01/
  r02/r03 realloc 系负 ASM rc0 nz 对
  interp/emit_c rc235/168 panic exact；
  m03 malloc2^62 ASM null、r06
  realloc2^62 ASM rc40 对 i63 截断负
  panic；m08 malloc2^63 ASM null 对
  归一 0 nz（静默1）；m06/r07 超帽
  fork（下）。after match13/fork2/
  静默0，负/i63/2^63 形全 exact match。
  证据 known-fork-registry-nbr1neg-
  evidence-20261223.jsonl 30 行
  （before15+after15）md5
  7896bf6e2efbfd0fff9f15284e99176a。
- pin：nbr1neg 7 名（malloc 负/负带
  pre/i63 panic107 exact、malloc2^63
  nz、realloc 负/null 负/sa_mem_
  realloc 负 panic1704 exact），抽块
  单独编译跑 7/7（.tmp/nbr1neg/
  pin_only）后 checkpoint，suite 日志
  内 7 名全 ok。净增 7 名。
- full suite：日志 .tmp/nbr1neg/
  suite.log 1748 行 md5
  85593afa99a5da1db46c822211a308e7，
  尾行原文 `1567 passed; 0 failed;
  0 skipped`，rc0，468s <10 分钟，
  FAIL 逐名 0。基线 1560+净增7=1567
  逐名合（tls flaky 族本跑未现红，
  不冒认修复）。
- 登记表：KF-NBR-01 gaps[2] 核正+
  shapes stderr 去 malloc 负+last_seen
  更新，entries/candidates/tombstones
  23/0/18 不变（不退役：邻面其余点
  unicode len 帽/null-OOB/累积帽仍
  在），change_log 43→44（末条
  nbr1-malloc-neg，87279，type 改），
  layers A24/B12/C5 不变，
  registry_sha256
  22e7fd6a29ce5d5ac6dfc276f518c36fa3
  ad7a8a58676d41c6aee2b15a79ff9b。
  validate（--probes）violations []、
  check-view diffs []、gate --expect
  23,0,18 --untested 0 ok；harness
  S6/T6/U6 全 PASS（证据行 73/104/
  138；锚同步 change_log44/末条
  87279）。
- 478 全扫**已跑**：同 tls01 口径
  corpus.json 475（md5 41a2200a…）+
  examples 3，interp run 对 build-c+cc，
  单例 5s、4 并发，93.3s。match328/
  mismatch0/emit_reject115/match_stub18/
  stub_surface7/timeout10，静默0；
  consumer 判定 mismatch 面全 0、
  timeout 面登记等价10/未解释0。
  逐名对照 tls01 全扫：cat/rc/stdout
  差 0，stderr 差 3 例 timeout
  server_src stub 刷屏量，非本段面
  （本段只改 emit_asm，interp/emit_c
  零改）。证据 known-fork-registry-
  corpus478-nbr1neg-evidence-20261223
  .jsonl.gz 入仓（11 行，gz 789,610
  字节 md5 5406037256fb90722299cad78
  ae0c640，解压 203,085,048 字节 md5
  20a67e6ca718f676cb85fd34a4470cac
  一致）；原始 sweep.jsonl 在
  .tmp/nbr1neg/corpus478/（scratch
  保留未清）。

## 未验/残差/待裁明列

- 超帽正数 fork2（probe m06/r07）：
  malloc(2^40) interp Fatal Out of
  memory rc2（未捕获异常）/ASM null/
  emit_c null；realloc(p,2^40) interp
  Fatal rc2/ASM exit40/emit_c null。
  interp OOM 形与 ASM realloc exit40
  语义未裁，本段不自决，登记 gaps
  明列待 muse 裁是否开段。响亮非
  静默，不阻塞本段闸。
- KF-NBR-01 其余邻面维持：unicode
  len 帽、null/OOB SIGSEGV、heap
  累积超帽 panic107、动态扩容设计
  面、RLIMIT_AS 代价，未动。
- calloc ASM 面未探（emit_asm 无
  calloc stub，interp/emit_c 形另面）；
  malloc 累积恰填帽界、realloc shrink
  后负序等组合形未探（守卫在入口，
  代码同路）。
- 待裁两项维持：RSA>2048 客户端
  CertificateVerify ASM 响亮拒、
  KF-TLS-01 连绿销登记阈值 N，未动。
- KF-NBR-04/05 shapes 陈旧、KF-SIG-01
  SIGPIPE 继承分叉维持登记未动。
