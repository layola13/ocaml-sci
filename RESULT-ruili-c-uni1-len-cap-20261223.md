# RESULT ruili-c KF-NBR-01 unicode len 帽（2026-12-23）

依据 muse relay 87387「下一段自选开工」。
基线 d50384fe17d133799ac293d28d303957cddd2428
（第四段 KF-NBR-01 malloc 负守卫头，已推
回读，suite1567/0/0，登记 23/0/18、
change_log44，478 match328/mismatch0/
timeout10/静默0），分支
ruili-c-panic-residual-design，工作区
~/workspace/ocaml-sci-panic-residual-design。
开工现读 HEAD/分支一致、tracked 干净
（既有 untracked scratch 不入仓不删）；
已读 AGENTS.md、第四段 RESULT 与登记表
23 条。不推送、不发 relay、不改水位
（待 watch 核推回读汇报 muse）；不碰
held 项（残项11/21/24/25、inventory
166/169、resweep99、ococ hello、27备份、
SAB）；待裁项不自决（超帽正数 fork2、
calloc ASM 面、RSA>2048、KF-TLS-01
销登记阈值 N）。

**结论：自选最弱面第五段实施闭合，静默
错值 0，闸过。** 选 KF-NBR-01 gaps
「unicode len帽」：interp/emit_c
len<=0 返 0 且大输入可 normalize，唯
ASM stub 硬编码 len>200000 panic1402
「out of memory」、负 len 不返 0、且
out_cap 无符号比较致 cap=-1 误写
（静默类）。probe 17 形 before
match4/fork13/静默1 → after match16/
fork1/静默0（fork1 为 40M arena 残差，
见下）；pin 8 名；full suite
1575/0/0；登记 23/0/18 不变、
change_log45；478 全扫 match328/
mismatch0/timeout10 未解释0。

选型排除（现读登记表 23/0/18 后）：
KF-DIR-05 held 随166；KF-LDN-01/02
writev/sendmsg 待实施批；KF-SIG-01
SIGPIPE 翻向无裁定；KF-NBR-04/05
shapes 陈旧纯证据；PAN/TMO 登记等价
与 flaky 无真推进面；KF-TLS-01 残差
待裁。unicode len 帽方向已锁（镜像
既有两端），可闭合子段；null-OOB 与
累积超帽维持登记。

## 提交链

| 序 | 提交 | 内容 |
|---|---|---|
| 基线 | d50384f | 第四段头（已推回读） |
| probe | 941fb4c | PROBE+证据 before，match4/fork13/静默1（17 形） |
| 实施 | f291d4d | ASM len 帽/负 len/cap 比三修，after 静默0，证据补 34 行 |
| pin | 7b0710e | uni1 pin 8 名，抽块单跑 8/8 后提交 |
| 登记+语料 | 04e46fd | gaps 核正、change_log45、harness 锚、478 证据 gz |
| 收尾 | 本 RESULT 提交 | 只加本文件 |

## 实施面（lib/emit_asm.ml）

- sa_unicode_normalize 入口：rsi
  有符号 <=0 返 0，在 form 校验前
  （同 interp/emit_c；旧负 len 落
  无符号帽 panic1402，form99 时先报
  form 错）。
- 200000 硬帽改为 rsi>heap_cap
  （1090519040）panic1402 OOM 预界
  （防 scratch 乘法溢出），既有
  cursor+scratch<=heap_cap 检查为
  最终闸。
- scratch 系数 80→32：表
  （lib/unicode_data.ml 全展开）现读
  最坏展开 compat U+FDFA 18cp/3B
  =6cp/输入字节，canon 最坏 1.5，
  Hangul 1，故 count<=6*len、u32
  scratch 需 <=24*len 字节，32*len
  +256 留 33% 余量。arena 内可达
  len 约 13.6M→34M，scratch 占用
  降 60%（性能/内存读数：probe
  u13 20M ASM 0.734s 对 emit_c
  1.448s、interp 12.583s）。
- out_cap 比较 jb→jl 有符号：cap
  负不写（旧无符号把 cap=-1 当巨大
  cap 误写 out，静默）。
- interp/emit_c 零改。

## 读数

- probe（17 形×三端同源码，memset
  填充、needed+首尾字节校验 ok/rc42，
  脚本 .tmp/uni1/probe.py 不入仓，
  静默=同 rc 异 stdout）：before
  match4（u01 len200000/u09 len0
  form99/u10 小 EDEC/u14 200001
  form99 panic exact）/fork13/静默1
  ——u02 200001、u03 1M、u04 4M、
  u05 NFD、u06 cap0、u11 尾 EDEC、
  u12 12M、u13 20M、u15 FDFA×70000
  NFKD cap0 ASM panic1402 OOM 对
  两端 ok；u07 len-1、u08 len-100
  form99 ASM panic 对两端返 0；u16
  cap=-1 ASM 误写（静默1）；u17 40M
  arena 残差。after match16/fork1
  （u17）/静默0。证据
  known-fork-registry-uni1-evidence-
  20261223.jsonl 34 行（before17+
  after17）md5
  394ad9ee9ebff313192d2bc3faf596cf。
- pin：uni1 8 名（len200001 ok、
  len1M cap0 needed、负 len 返0、
  负 len form99 返0、cap 负不写、
  FDFA×70000 NFKD needed2310000
  exact、len200001 form99 panic1402
  exact、ASM 帽文本 cmp rsi,
  1090519040/imul 32 锁），抽块单独
  编译跑 8/8（.tmp/uni1/pin_only）
  后 checkpoint，suite 日志内 8 名
  全 ok（1023-1030 行）。净增 8 名。
- full suite：日志 .tmp/uni1/
  suite.log 1756 行 md5
  87cc77a068b027bdd45d66d0e6d3dd26，
  尾行原文 `1575 passed; 0 failed;
  0 skipped`，rc0，490s <10 分钟，
  FAIL 逐名 0。基线 1567+净增8=1575
  逐名合。注：首跑因 /tmp tmpfs
  512M 满（旧 suite 临时文件占用）
  Sys_error 中止，清自有
  /tmp/ocaml_sci_* 缓存并以
  TMPDIR=.tmp/uni1/tmp 重跑全绿；
  中间一次 runtime 重启杀掉在跑
  suite（日志 537 行），重跑取全量。
- 登记表：KF-NBR-01 gaps[2] 核正+
  last_seen 更新，entries/candidates/
  tombstones 23/0/18 不变（不退役：
  null-OOB/累积帽仍在），change_log
  44→45（末条 uni1-len-cap，87387，
  type 改），layers A24/B12/C5 不变，
  registry_sha256
  8c4da080db9f39c9eafd5148dc36c11cc
  36b9a13a4494c2d23a817bca2c18124。
  validate（--probes）violations []、
  check-view diffs []、gate --expect
  23,0,18 --untested 0 ok；harness
  S6/T6/U6 全 PASS（证据行 73/104/
  138；锚同步 change_log45/末条
  87387）。
- 478 全扫**已跑**：同 nbr1neg 口径
  corpus.json 475（md5 41a2200a…）+
  examples 3，interp run 对
  build-c+cc，单例 5s、4 并发，
  92.5s。match328/mismatch0/
  emit_reject115/match_stub18/
  stub_surface7/timeout10，静默0；
  consumer 判定 mismatch 面全 0、
  timeout 面登记等价10/未解释0。
  逐名对照 nbr1neg 全扫：cat/rc/
  stdout 差 0，stderr 差 3 例 timeout
  server_src stub 刷屏量，非本段面
  （本段只改 emit_asm，interp/emit_c
  零改）。证据 known-fork-registry-
  corpus478-uni1-evidence-20261223
  .jsonl.gz 入仓（11 行，gz 835,281
  字节 md5 21364cbc76c87e1d7f93df31
  d041ad4e，解压 214,848,759 字节
  md5 ee691c74c330274706a390cfa9f77
  962 一致）；原始 sweep.jsonl 在
  .tmp/uni1/corpus478/（scratch
  保留未清）。

## 未验/残差/待裁明列

- arena 残差 fork1（probe u17）：
  len40M 使 cursor+32*len 超
  heap_cap，ASM panic1402 OOM 对
  interp/emit_c ok。属 heap 累积帽
  登记类（动态扩容设计面未做），
  响亮非静默，不阻塞本段闸；是否
  开扩容段待 muse 裁。
- KF-NBR-01 其余邻面维持：null/OOB
  SIGSEGV、heap 累积超帽 panic107、
  RLIMIT_AS 代价，未动。超帽正数
  malloc/realloc fork2 维持登记待裁。
- len 极大形（>1GiB、i63 截断形）
  未探：emit_c len>1GiB panic101、
  interp Int64.to_int 截断、ASM
  heap_cap 预界 panic1402，三端
  文案/码未裁，本段不自决，登记
  邻面可另段探。
- 待裁维持：calloc ASM 面、RSA>2048
  客户端 CertificateVerify ASM 响亮
  拒、KF-TLS-01 连绿销登记阈值 N，
  未动。
- KF-NBR-04/05 shapes 陈旧、KF-SIG-01
  SIGPIPE 继承分叉维持登记未动。
