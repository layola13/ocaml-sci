# RESULT ruili-c KF-NBR-01 sa_string_* 检索子簇守卫（2026-12-23）

依据 muse relay 87921「第八段入账 1f655836
suite1605/0。第九段自选继续，probe 先行静默0
为门。」基线
1f65583606bcd955de549d47967935d53de54d17
（第八段 KF-NBR-01 gaps null-OOB sa_str_* 十名
头，已推 layola13/ocaml-sci 回读，suite1605/0/0，
登记 23/0/18 change_log48，478 match328/
mismatch0/timeout10/静默0未解释0），分支
ruili-c-panic-residual-design，工作区
~/workspace/ocaml-sci-panic-residual-design。
开工现读 HEAD/分支一致、tracked 干净（既有
untracked scratch 不入仓不删）、磁盘 112G 可用；
登记表现读 23/0/18。不推送、不发 relay、不改
水位（完工后 watch 核推回读汇报 muse）；不碰
held 项（residual11/21/24/25、inventory166/169、
resweep99 收尾、ococ hello、27 机器事项、SAB）；
残差挂账不动（len/from 极大 i63、40M arena、
超帽 fork2、calloc、一般 null-OOB 待裁面不自决）。

**结论：自选最弱面第九段实施闭合，段内静默
错值 0，闸过。** 选 KF-NBR-01 gaps[2] null-OOB
面子簇 sa_string_* 只读检索九名（index_of /
index_of_fold / index_rel / last_index_of /
last_byte / index_byte / starts_with / ends_with /
code_point_at，同一 ASM 块；index_stat 恒 0
三端同值不在内，产出型 concat/repeat/pad/
replace/case/from_* 分配面与帽面交织不在本段）：
interp bytes_of_ptr len<=0 作空串、null 正 len
各名 catch 守卫值，emit_c sa_cx_st_in i63 归一、
bad=(len>MAX 或 len>0 且 null)、n=len>0?len:0
同值，from 语义两端同（空针返 min(from,hlen
归一)、rel/index_byte 原始 from>hlen 有符号
预判先于 bad）；唯 ASM 无符号比较，负 len/from
越界读静默错值、null 正 len 解引用 SIGSEGV，
另 code_point_at 失败 mov eax,-1 零扩展返
4294967295。probe 52 形 before match15/fork37/
静默25 → after match51/fork1（fork 为 i63 from
残差待裁，见下）/段内静默0；pin 10 名；full
suite 1615/0/0；登记 23/0/18 不变、
change_log49；478 全扫 match328/mismatch0/
timeout10 未解释0。

选型排除（现读登记表 23/0/18 后）：
KF-DIR-05 held 随166；KF-LDN-01/02
writev/sendmsg 待实施批；KF-SIG-01 SIGPIPE
翻向无裁定；KF-NBR-04/05 shapes 陈旧纯证据；
PAN/TMO 登记等价与 flaky 无真推进面；
KF-TLS-01 残差待裁；sa_string_* 产出型邻簇
与帽面交织不在本段。检索九名方向已锁（镜像
既有两端守卫值），可闭合子段；一般 null-OOB
与累积超帽维持登记。

## 提交链

| 序 | 提交 | 内容 |
|---|---|---|
| 基线 | 1f65583 | 第八段头（已推回读） |
| probe | 47d8868 | PROBE+证据 before，match15/fork37/静默25（52 形） |
| 实施 | df518b1 | ASM 九名守卫，after 段内静默0，证据补 52 行 |
| pin | 575109f | sg1 pin 10 名，抽块单跑 10/10 后提交 |
| 登记+语料 | 1a4b287 | gaps 核正、change_log49、harness 锚、478 证据 gz |
| 收尾 | 本 RESULT 提交 | 只加本文件 |

## 实施面

- lib/emit_asm.ml .Lsa_str_indexof 共享核
  （index_of/fold/rel 共用）：入口 hlen/nlen
  <=0 归一 0、任一归一正长且 ptr null 返 -1、
  start 有符号 min(from, hlen 归一)、空针返
  start（from 负返 from 本身）、start 负非空
  返 -1。
- sa_string_index_rel：预判 cmp r8,rsi 改
  有符号 jg（原始 lens，先于核归一/bad）。
- sa_string_last_index_of：同归一/bad、start
  有符号 min、空针返 start、start 负非空返 -1。
- sa_string_last_byte：hlen 归一/bad、endpos
  有符号 min(from, hlen)、循环下界改有符号
  jl（旧 cmp -1/je 在 endpos<-1 时越界读）。
- sa_string_index_byte：预判改有符号 jg
  （原始 lens 先于 bad），后 hlen 归一/null
  bad/from 负返 -1。
- sa_string_starts_with / ends_with：双 len
  归一、任一 bad 返 0（双负不等长双空返 1、
  一空一正按空针/空 hay 语义）。
- sa_string_code_point_at：len<=0 或 null
  返 -1，失败返全宽 rax -1（旧 mov eax,-1
  零扩展）。
- 仅 ASM 入口常数判，正常形逐字节路径不加
  检查；interp/emit_c 未动（方向已锁端）。

## 读数

- probe（52 形×三端同源码，期望值编码
  ok/rc42，脚本 .tmp/sg1/probe.py 不入仓，
  静默=同 rc 异 stdout）：before match15/
  fork37/静默25——段内静默24（index/fold/rel/
  last/last_byte/index_byte/starts/ends 负 len
  与负 from、code_point len 负与 idx 负/越界
  ASM bad 对两端 ok）；非静默 fork12（九名
  null 正 len 等 ASM SIGSEGV）；match15 含
  正常形、rel from 负空针与 from>hlen null
  预判、ends hlen 负（ASM 越界读恰误判 0，
  值合读越界）。after match51/fork1
  （p52）/段内静默0。证据
  known-fork-registry-sg1-evidence-
  20261223.jsonl 104 行（before52+after52）
  md5 1a993a76a65368bcc5bd9cfc5493d6cc。
- pin：sg1 10 名（index hlen/nlen 负、双负
  null、fold/rel 负 len、last nlen 负/from
  负、双负 null、last_byte/index_byte 负
  null、starts/ends 负 len、starts/ends null、
  code_point len 负/idx 越界全宽 -1、ASM
  守卫文本八标签锁），抽块单独编译跑
  10/10（.tmp/sg1/pin_only）后 checkpoint，
  suite 日志内 10 名全 ok（1061-1070 行）。
  净增 10 名。
- full suite：日志 .tmp/sg1/suite.log 1796 行
  md5 a983a899db70cd3febeb99d59298b116，
  尾行原文 `1615 passed; 0 failed;
  0 skipped`，rc0，482s <10 分钟，FAIL
  逐名 0。基线 1605+净增10=1615 逐名合。
  环境注：首跑 /tmp tmpfs 512M 被历次 suite
  残留 ocaml_sci_c/asm 目录占满致 fs 形
  FAIL，清残留后重跑又遇 runtime restart
  中断一次（部分日志 FAIL 0），最终全跑
  rc0；失败日志留 .tmp/sg1/suite-*.log。
- 登记表：KF-NBR-01 gaps[2] 核正+
  last_seen 更新，entries/candidates/
  tombstones 23/0/18 不变（不退役：
  null-OOB/累积帽仍在），change_log
  48→49（末条 sg1-string-search-guard，
  87921，type 改），layers A24/B12/C5 不变，
  registry_sha256
  50ca0b6792d8edc84009a452a2d83c1a3
  01571ab6b8d65408bbbb80851d1201c。
  validate（--probes）violations []、
  check-view diffs []、gate --expect
  23,0,18 --untested 0 ok；harness
  S6/T6/U6 全 PASS（证据行 73/104/
  138；锚同步 change_log49/末条
  87921）。
- 478 全扫**已跑**：同 st1 口径
  corpus.json 475（md5 41a2200a…）+
  examples 3，interp run 对
  build-c+cc，单例 5s、4 并发。
  首跑 match326/timeout12（flaky 边缘
  KF-TMO-11/12 两例 interp 超时、consumer
  未解释2），重跑 93.3s match328/
  mismatch0/emit_reject115/match_stub18/
  stub_surface7/timeout10，静默0；
  consumer 判定 mismatch 面全 0、
  timeout 面登记等价10/未解释0。
  逐名对照 st1 全扫：cat/rc/stdout
  差 0，stderr 差 3 例 timeout
  server_src stub 刷屏量，非本段面。
  证据 known-fork-registry-
  corpus478-sg1-evidence-20261223
  .jsonl.gz 入仓（11 行，gz 838,665
  字节 md5 ebba67a79fbed1f4abc7712
  2b5ef5a2f，解压 215,714,074 字节
  md5 8337b7d55d33efd8f707b31d6f9c
  39aa 一致）；原始 sweep.jsonl 在
  .tmp/sg1/corpus478/（scratch 保留
  未清）。

## 未验/残差/待裁明列

- from 极大残差 fork1（probe p52）：
  sa_string_index_of 空针 from=2^62 时
  interp Int64.to_int 截断负、emit_c i63
  归一负，start 返 -2^62；ASM 正数大 from
  start 钳 hlen 返 6（静默形）。同类极大
  正数 len/from ASM 仍钳位/越界对两端
  守卫值。属 len/from 极大/i63 待裁登记，
  本段不自决，形已探登记，不阻塞段内闸。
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
