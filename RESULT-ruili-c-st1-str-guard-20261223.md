# RESULT ruili-c KF-NBR-01 sa_str_* 簇守卫（2026-12-23）

依据 muse relay 87825「第七段入账后第八段自选
继续，probe 先行、静默0为门、残差挂账不碰」。
基线 0ef1a757c5b40997ff999462e35c4bf68212934b
（第七段 KF-NBR-01 gaps null 面 mem_copy/
nonoverlapping/sa_mem_set 头，已推
layola13/ocaml-sci 远端回读一致，suite1595/0/0，
登记 23/0/18 change_log47，478 match328/
mismatch0/timeout10/静默0），分支
ruili-c-panic-residual-design，工作区
~/workspace/ocaml-sci-panic-residual-design。
开工现读 HEAD/分支一致、tracked 干净（既有
untracked scratch 不入仓不删）、磁盘 112G 可用；
登记表现读 23/0/18。不推送、不发 relay、不改
水位（完工后 watch 核推回读汇报 muse）；不碰
held 项（residual11、inventory166/169、resweep99
收尾、ococ hello、27 机器事项、SAB）；残差挂账
不动（len/count 极大 i63、40M arena、超帽
fork2、calloc、一般 null-OOB 待裁面不自决）。

**结论：自选最弱面第八段实施闭合，段内静默
错值 0，闸过。** 选 KF-NBR-01 gaps[2] null-OOB
面子簇 sa_str_* 十名（is_ascii /
eq_ignore_ascii_case / utf8_validate /
utf8_char_count / utf8_char_at /
utf8_char_at_byte / utf8_lossy_next /
utf8_char_range_at / trim_ascii_start_index /
trim_ascii_end_len，同一 ASM 块）：interp
bytes_of_ptr len<=0 作空串、null 正 len 各名
catch 守卫值，emit_c sa_cx_st_in i63 归一、
bad=(len>MAX 或 len>0 且 null)、n=len>0?len:0
同值；唯 ASM 无符号循环，负 len 越界读静默
错值、null 正 len 解引用 SIGSEGV、eq 双负
不等长误判不等。probe 34 形 before
match12/fork22/静默11 → after match33/fork1
（fork 为 i63 len 残差待裁，见下）/段内静默0；
pin 10 名；full suite 1605/0/0；登记 23/0/18
不变、change_log48；478 全扫 match328/
mismatch0/timeout10 未解释0。

选型排除（现读登记表 23/0/18 后）：
KF-DIR-05 held 随166；KF-LDN-01/02
writev/sendmsg 待实施批；KF-SIG-01 SIGPIPE
翻向无裁定；KF-NBR-04/05 shapes 陈旧纯证据；
PAN/TMO 登记等价与 flaky 无真推进面；
KF-TLS-01 残差待裁；sa_string_* 产出型邻簇
（concat/repeat/pad/replace 分配面）与帽面
交织不在本段。sa_str_* 方向已锁（镜像既有
两端守卫值），可闭合子段；一般 null-OOB 与
累积超帽维持登记。

## 提交链

| 序 | 提交 | 内容 |
|---|---|---|
| 基线 | 0ef1a75 | 第七段头（已推回读） |
| probe | 1491fac | PROBE+证据 before，match12/fork22/静默11（34 形） |
| 实施 | 82d6c71 | ASM 十名守卫，after 段内静默0，证据补 34 行 |
| pin | d2faed8 | st1 pin 10 名，抽块单跑 10/10 后提交 |
| 登记+语料 | 50bcb55 | gaps 核正、change_log48、harness 锚、478 证据 gz |
| 收尾 | 本 RESULT 提交 | 只加本文件 |

## 实施面

- lib/emit_asm.ml sa_str_is_ascii：len<=0
  返 1（空串）、null 正 len 返 0。
- sa_str_eq_ignore_ascii_case：双 len 负归一
  0 后比长（双负不等长双空相等返 1、一空
  一正返 0），归一后正长且任一 null 返 0。
- sa_str_utf8_validate：len<=0 返 0、null
  正 len 返 1。sa_str_utf8_char_count：len<=0
  或 null 返 0。
- sa_str_utf8_char_at / char_at_byte /
  lossy_next / char_range_at：slot 清零形
  不变，len<=0 或 null 正 len 分别返 3/3/1/3
  （同两端）。
- sa_str_trim_ascii_start_index /
  trim_ascii_end_len：len<=0 或 null 返 0。
- 仅 ASM 入口常数判，正常形逐字节路径不加
  检查；interp/emit_c 未动（方向已锁端）。

## 读数

- probe（34 形×三端同源码，期望值编码
  ok/rc42、slot 哨兵 99 验清零，脚本
  .tmp/st1/probe.py 不入仓，静默=同 rc 异
  stdout）：before match12/fork22/静默11——
  段内静默10（ascii/eq双负/eq null双负/
  validate/char_at/char_at_byte/lossy/range/
  trim双名负 len ASM bad 对两端 ok）；非静默
  fork11（十名 null 正 len 等 ASM SIGSEGV）；
  match12 含正常形、eq 一负一正、count 负
  （ASM 越界 decode 失败恰返 0，值合读越界）、
  负 idx 对照 p33/p34。after match33/fork1
  （p32）/段内静默0。证据
  known-fork-registry-st1-evidence-
  20261223.jsonl 68 行（before34+after34）
  md5 c36cf71208c6ff62eb55375bfa6fd132。
- pin：st1 10 名（ascii 负/null、eq 双负
  不等长、validate 负0 null1、count 负/null、
  char_at 负 rc3 slot0、char_at_byte null
  rc3 slots0、lossy/range 负与 null、trim
  负/null、ASM 守卫文本十标签锁），抽块
  单独编译跑 10/10（.tmp/st1/pin_only）后
  checkpoint，suite 日志内 10 名全 ok
  （1051-1060 行）。净增 10 名。
- full suite：日志 .tmp/st1/suite.log 1786 行
  md5 407b673eff02600e90dfcf41a89941c5，
  尾行原文 `1605 passed; 0 failed;
  0 skipped`，rc0，486s <10 分钟，FAIL
  逐名 0。基线 1595+净增10=1605 逐名合。
- 登记表：KF-NBR-01 gaps[2] 核正+
  last_seen 更新，entries/candidates/
  tombstones 23/0/18 不变（不退役：
  null-OOB/累积帽仍在），change_log
  47→48（末条 st1-str-guard，87825，
  type 改），layers A24/B12/C5 不变，
  registry_sha256
  acb75ab3ebec82481a88273aded8768088
  dba6f87ed6eca5850e35145841b568。
  validate（--probes）violations []、
  check-view diffs []、gate --expect
  23,0,18 --untested 0 ok；harness
  S6/T6/U6 全 PASS（证据行 73/104/
  138；锚同步 change_log48/末条
  87825）。
- 478 全扫**已跑**：同 mc1 口径
  corpus.json 475（md5 41a2200a…）+
  examples 3，interp run 对
  build-c+cc，单例 5s、4 并发。
  首跑即 99.7s match328/mismatch0/
  emit_reject115/match_stub18/
  stub_surface7/timeout10，静默0；
  consumer 判定 mismatch 面全 0、
  timeout 面登记等价10/未解释0。
  逐名对照 mc1 全扫：cat/rc/stdout
  差 0，stderr 差 3 例 timeout
  server_src stub 刷屏量，非本段面。
  证据 known-fork-registry-
  corpus478-st1-evidence-20261223
  .jsonl.gz 入仓（11 行，gz 685,069
  字节 md5 3648ab62d92260b03c1aac1
  ef8daf930，解压 176,133,883 字节
  md5 3bcc859fac4933648bfac0417a30
  1186 一致）；原始 sweep.jsonl 在
  .tmp/st1/corpus478/（scratch 保留
  未清）。

## 未验/残差/待裁明列

- len 极大残差 fork1（probe p32）：
  sa_str_is_ascii len=2^62 时 interp i63
  截断负作空串返 1、emit_c i63 归一负
  n=0 返 1、ASM 正数大 len 越界扫返 0
  （静默形）。同类极大正数 len ASM 仍
  越界读对两端守卫值。属 len/cnt 极大/
  i63 待裁登记，本段不自决，形已探
  登记，不阻塞段内闸。
- KF-NBR-01 其余邻面维持：一般
  null/OOB SIGSEGV（含 null out slot、
  wild 非 null ptr、sa_string_* 产出型
  邻簇）、heap 累积超帽 panic107、
  unicode 40M arena 残差、RLIMIT_AS
  代价，未动。超帽正数 malloc/realloc
  fork2 维持登记待裁。
- 待裁维持：40M arena 扩容、calloc
  ASM 面、RSA>2048 客户端
  CertificateVerify ASM 响亮拒、
  KF-TLS-01 连绿销登记阈值 N，未动。
- KF-NBR-04/05 shapes 陈旧、KF-SIG-01
  SIGPIPE 继承分叉维持登记未动。
