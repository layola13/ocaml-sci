# RESULT ruili-c KF-NBR-01 peer compare helpers 负 len/null 守卫（2026-12-23）

依据 muse relay 87527「下一段自选开工」。
基线 d59c5779df5d5da2cf90489a73eb9eb09e3ad687
（第五段 KF-NBR-01 unicode len 帽头，已推
回读，suite1575/0/0，登记 23/0/18、
change_log45，478 match328/mismatch0/
timeout10/静默0），分支
ruili-c-panic-residual-design，工作区
~/workspace/ocaml-sci-panic-residual-design。
开工现读 HEAD/分支一致、tracked 干净
（既有 untracked scratch 不入仓不删）；
已读 AGENTS.md、第五段 RESULT 与登记表
23 条。不推送、不发 relay、不改水位
（待 watch 核推回读汇报 muse）；不碰
held 项（residual11、inventory166/169、
resweep99 收尾、ococ hello、27 备份、
SAB）；待裁项不自决（40M arena 扩容、
len 极大/i63 三端文案、超帽正数 fork2、
calloc ASM 面规格、RSA>2048、KF-TLS-01
销登记阈值 N——只探现形/登记）。

**结论：自选最弱面第六段实施闭合，段内
静默错值 0，闸过。** 选 KF-NBR-01 gaps
null 面子簇 peer compare helpers
（sa_hexdec(+simd)/sa_esc_html/
sa_b64dec(+simd)/sa_mfind_u8/
sa_mfind_u32）：interp/emit_c 对负
len/cnt、null in/out/hay/needle 均有
明确守卫值，唯 ASM stub 无符号循环
比较致负 len 越界读/写（静默错值或
SIGSEGV）、null 直接解引用；附带
interp sa_b64dec null in 抛 Runtime
（同簇 hexdec/esc_html interp 与 emit_c
均返 0），及 sa_b64dec 单独声明时
.Lb64_val 发射条件漏项致 ld 失败。
probe 25 形 before match10/fork15/
静默10 → after match24/fork1（fork 为
i63 len 残差待裁，见下）/段内静默0；
pin 10 名；full suite 1585/0/0；登记
23/0/18 不变、change_log46；478 全扫
match328/mismatch0/timeout10 未解释0。

选型排除（现读登记表 23/0/18 后）：
KF-DIR-05 held 随166；KF-LDN-01/02
writev/sendmsg 待实施批；KF-SIG-01
SIGPIPE 翻向无裁定；KF-NBR-04/05
shapes 陈旧纯证据；PAN/TMO 登记等价
与 flaky 无真推进面；KF-TLS-01 残差
待裁。peer 守卫方向已锁（镜像既有
两端守卫值），可闭合子段；一般
null-OOB 与累积超帽维持登记。

## 提交链

| 序 | 提交 | 内容 |
|---|---|---|
| 基线 | d59c577 | 第五段头（已推回读） |
| probe | 87cb39f | PROBE+证据 before，match10/fork14/静默10（24 形） |
| 实施 | 0651740 | ASM 五名守卫+interp b64 null，after 段内静默0，证据补 24 行 |
| 补修 | c87a023 | sa_b64dec 单独声明 .Lb64_val 发射漏项，p25 fork→match，证据补 2 行 |
| pin | ddf35d7 | mf1 pin 10 名，抽块单跑 10/10 后提交 |
| 登记+语料 | e9eb927 | gaps 核正、change_log46、harness 锚、478 证据 gz |
| 收尾 | 本 RESULT 提交 | 只加本文件 |

## 实施面

- lib/emit_asm.ml sa_hexdec/sa_esc_html：
  len test/jz 改有符号 jle，len<=0 返 0
  （旧负 len 无符号循环越界：hexdec
  静默返解码数、esc_html SIGSEGV）；
  null in/out 守卫不变。
- lib/emit_asm.ml sa_b64dec：len<=0 或
  in null 返 0；out null 只计数不写
  （三处写点加 test/jz 跳过），返解码
  长同两端。旧负 len 静默返解码数、
  null in/out SIGSEGV。
- lib/emit_asm.ml sa_mfind_u8 守卫序
  镜像两端：hlen>0 且 hay null 返 hlen
  （先于 nlen 判定，锁 null hay+nlen0/
  负返 hlen）；nlen<=0 返 0；hlen<=0
  返 0；nlen>hlen 返 hlen；ndl null
  返 hlen。旧 nlen 负返 hlen、hlen 负
  越界搜索、null hay+nlen0 返 0 均
  静默。
- lib/emit_asm.ml sa_mfind_u32：cnt<=0
  或 hay null 返 cnt。旧 cnt 负越界
  搜索静默、null SIGSEGV。
- lib/emit_asm.ml .Lb64_val 发射条件
  加 declared sa_b64dec（旧只认
  deno_btoa/atob/b64dec_simd，b64dec
  单独声明 ld undefined reference）。
- lib/interp.ml sa_b64dec：len>0 且
  in null 返 0（同 emit_c 与同簇
  hexdec/esc_html interp 守卫；旧抛
  Runtime「expected pointer」rc1）。
  emit_c 零改。

## 读数

- probe（25 形×三端同源码，期望值
  编码 ok/rc42、哨兵 170 验不写，脚本
  .tmp/mf1/probe.py 不入仓，静默=同 rc
  异 stdout）：before match10/fork15/
  静默10——静默9（hex/hex_simd/b64/
  b64_simd 负 len 越界解码、mf8 nlen
  负/hlen 负/null hay+nlen0/双负、
  mf32 cnt 负）+i63 残差静默1（p23）；
  非静默 fork5（esc 负 len、b64 null
  out、mf32 null ASM SIGSEGV；b64
  null in interp rc1+ASM SIGSEGV 对
  emit_c 返 0；b64 单独声明 ld 失败）。
  after match24/fork1（p23）/段内
  静默0。证据 known-fork-registry-
  mf1-evidence-20261223.jsonl 50 行
  （before24+after24+p25 before/after）
  md5 3d2e2e5643951940e0bad2587474538d。
- pin：mf1 10 名（hex/esc/b64 负 len
  哨兵不写、b64 null in 返0 哨兵、
  b64 null out 计数5、mf8 nlen 负返0、
  mf8 null hay+nlen0 返 hlen、mf32
  cnt 负返 cnt、mf32 null 返 cnt、
  ASM 守卫文本 jle 五处锁），抽块
  单独编译跑 10/10（.tmp/mf1/pin_only）
  后 checkpoint，suite 日志内 10 名
  全 ok（1031-1040 行）。净增 10 名。
- full suite：首跑 1584/1/0（emit_c
  core_pty FAIL，pty spawn 负载
  flaky；单例抽出 emit_c 复跑 5/5 ok，
  与本段面无关），重跑全绿。日志
  .tmp/mf1/suite2.log 1766 行 md5
  a15f04f386368decd633d9d17f518924，
  尾行原文 `1585 passed; 0 failed;
  0 skipped`，rc0，484s <10 分钟，
  FAIL 逐名 0。基线 1575+净增10=1585
  逐名合。
- 登记表：KF-NBR-01 gaps[2] 核正+
  last_seen 更新，entries/candidates/
  tombstones 23/0/18 不变（不退役：
  null-OOB/累积帽仍在），change_log
  45→46（末条 mf1-peer-guard，87527，
  type 改），layers A24/B12/C5 不变，
  registry_sha256
  597b402181167b1edc96f7455422d16a68
  6bcc5f000f1c96bf7773ccf663df0b。
  validate（--probes）violations []、
  check-view diffs []、gate --expect
  23,0,18 --untested 0 ok；harness
  S6/T6/U6 全 PASS（证据行 73/104/
  138；锚同步 change_log46/末条
  87527）。
- 478 全扫**已跑**：同 uni1 口径
  corpus.json 475（md5 41a2200a…）+
  examples 3，interp run 对
  build-c+cc，单例 5s、4 并发。
  首跑 match327/timeout11（多出
  29755ec96b KF-TMO-11 flaky 边缘
  1GiB repeat const interp 单端
  timeout，单例复跑 0.5-1.4s rc0），
  第二跑 92.9s match328/mismatch0/
  emit_reject115/match_stub18/
  stub_surface7/timeout10，静默0；
  consumer 判定 mismatch 面全 0、
  timeout 面登记等价10/未解释0。
  逐名对照 uni1 全扫：cat/rc/stdout
  差 0，stderr 差 2 例 timeout
  server_src stub 刷屏量，非本段面。
  证据 known-fork-registry-
  corpus478-mf1-evidence-20261223
  .jsonl.gz 入仓（11 行，gz 811,246
  字节 md5 666caede04a32fc49de80e4c0
  348500b，解压 208,724,641 字节
  md5 78515492c644af0559f4a9cd643837
  93 一致）；原始 sweep.jsonl 在
  .tmp/mf1/corpus478/（scratch 保留
  未清）。

## 未验/残差/待裁明列

- len/cnt 极大残差 fork1（probe
  p23）：hexdec len=2^62 时 interp
  i63 截断负返 0、emit_c 超
  DATA_MAX（1GiB）返 0、ASM 越界
  解码静默。同类极大正数 len/cnt
  （>1GiB）ASM 仍越界读/写对两端
  守卫值。属 len 极大/i63 待裁
  登记，本段不自决，响亮/静默
  形已探登记，不阻塞段内闸。
- KF-NBR-01 其余邻面维持：一般
  null/OOB SIGSEGV、heap 累积超帽
  panic107、unicode 40M arena 残差、
  RLIMIT_AS 代价，未动。超帽正数
  malloc/realloc fork2 维持登记待裁。
- 待裁维持：40M arena 扩容、calloc
  ASM 面、RSA>2048 客户端
  CertificateVerify ASM 响亮拒、
  KF-TLS-01 连绿销登记阈值 N，未动。
- KF-NBR-04/05 shapes 陈旧、KF-SIG-01
  SIGPIPE 继承分叉维持登记未动。
