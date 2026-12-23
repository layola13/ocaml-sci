# RESULT ruili-c cap5 路线B B5 五名同翻实施（2026-12-23）

muse relay 84756 原派：「AB2完工收到。cap5裁定:B5
五名同翻按设计实施,probe先跑P-B1..13再翻规格,
静默0为闸。——muse」工作区
~/workspace/ocaml-sci-panic-residual-design、分支
ruili-c-panic-residual-design、基线
c41273f369e1b20e0fb0a86f541d5082b2898715（开工现读
HEAD/分支一致、工作树除 .tmp/ 外干净、磁盘 113G；
已读 AGENTS.md、DESIGN/PROBE-SPEC cap5-route-b、
RESULT ab2-cap5-route-b）。BQ 按 DESIGN 荐走：
BQ1=B5、BQ2=直接翻+pin 审计、BQ3=镜像 emit_c
守卫探针、BQ4=cap 先于 addr、BQ5=例5 核源、
BQ6=补 stderr 文锁。不推送、不发 relay、不改水位
（watch 核推回读汇报）；不碰残项11/inventory166/
169/resweep99/ococ hello/SAB/27 备份。

**结论先行：B5 五名同翻完工，静默错值 0。**
interp send/sendto/write/read/recv 超界改响亮
`error[Runtime]: <名>: length past buffer bound`
rc1，与 emit_c 逐字同；probe 43 形翻后双端全
match；KF-CAP-01..05 退役墓碑，登记表
35/0/5→30/0/10；suite 1441/1/0（红名 tls
flaky 族，与本段改动面无交叉，不冒充全绿）。

## 1. probe（提交 a99e665，PROBE 文件）

P-B1..P-B13 翻转前双端 43 形（interp run 对
build-c+cc -std=c99 -O1 -lm，rc/stdout/stderr
逐字）：P-B1..P-B4 与登记形逐字合；P-B5 语料
副本源码本树未定位（478 冻结语料 corpus.json
不在本树、.tmp/m9 已清、tools 无抽取器），按
BQ5 以 r20 cap recv neg 同形源替代并明记，
fork 观察形锁队列未消费；P-B6 不翻形（恰界/
零长/负 count/null/wild）双端逐字同；P-B7 fd
集 errno 形双端同、会传输形为翻转面（inet
send 超界 interp 现形 SIGPIPE -13）；P-B8
dgram/MSG_TRUNC/MSG_WAITALL/MSG_OOB 超界 +
fork 零传输观察；P-B9 sendto dest wild+超界
与 buf wild+dest wild 文分叉（cap/buf 判定须
先于 dest 解码），null buf+dest wild 双端同；
P-B10 审计七名与 DESIGN 合；P-B13 回退以提交
链可 revert 登记未实演。静默 0、恰界误拒 0、
errno 误响亮 0，闸过。证据
known-fork-registry-capb-evidence-20261223.jsonl
86 行（翻前 43+翻后 43）。

## 2. 实施（提交 8bb0010，lib/interp.ml +78/-2）

- 五臂超界判定：已登记 buffer、超界
  （send/sendto/recv len<0 或 len>rem；
  write/read count>rem）、fd 会传输 →
  Runtime_error cap 文，传输前零字节。emit_c
  零改动。
- fd 探针镜像 emit_c 守卫：getsockopt SO_TYPE
  （socket 三名，经既有 getsockopt_bytes_c）、
  /proc/self/fdinfo accmode（write acc≠0、
  read acc≠1，file_fd_flags 先例）+ fstat
  目录（read）、write fd1/2 capture 视为会
  传输。不会传输 fd 走现行截断后真 syscall
  errno 形逐字不变。
- sendto 判定序：buf 解码+cap 先于 dest 解码
  （BQ4），null buf 保持 dest 先行形。
- fork 子进程 Runtime_error 文解包（原
  Printexc 包装形与 C 子进程文分叉，probe
  fork 形实测后修）。
- 翻后 probe 43/43 双端逐字 match，静默 0。

## 3. pin 与登记表（提交 d2c733e）

- 翻预期七名：interp write short、interp send
  cap、interp sendto cap、interp loud cap
  forks、r19 cap const over interp、r19 cap
  inbound interp、r20 cap recv neg interp，
  改 Runtime_error 文逐字锁。
- 新 pin +7：cap_b_send/sendto/write/read/
  recv_interp 文锁五名（P-B11，C 端既有
  loud_cap_forks/r18/r20 cap C pin 锁同文）、
  cap_b_errno_shapes_c/_interp（恰界/零长/
  负 count/不会传输 fd 超界双端同形）。
- 登记表：KF-CAP-01..05 status 已消除退役
  墓碑（原形保留），entries 35→30、tombstones
  5→10、change_log 27→28（末条 ruling 84756）、
  layers A23/B12/C5 全区不变，sha256
  00bebcb61dd070a06565da8d7a0e6c2b336d73aa4259
  1e04af4fe8cdcdba791a；validate ok violations
  []、check-view ok diffs []。
- harness 当前态同步（终点 30/0/10、cap 例
  退役、墓碑旧形入未解释、change_log28）：
  S6/T6/U6 全 PASS（证据 73/108/140 行随重跑
  刷新），gate --expect 30,0,10 --untested 0
  ok 七项全 true。旧 cap 分叉形再现命中墓碑
  入未解释（harness N-D4/N-D5/N-E2 实测）。

## 4. suite 与语料读数

- suite 全量一跑（TMPDIR 指 .tmp/capb/tmpdir，
  8m01s 在 10 分钟上限内）：**1441 passed /
  1 failed / 0 skipped**，名集 1442=1435+新
  pin7，七翻名+cap_b 七名均 ok；唯一红名
  `tls server asm 1302 mtls openssl`（既往
  flaky 族，AB2 段 suite 四跑同名轮换红，
  与本段改动面 interp 五臂+pin+登记表无
  交叉），如实登记不冒充 1442/0。suite.log
  1624 行 md5 cd44b63b69a67bcc1b02af7be980f0b4
  （.tmp/capb 已清理，读数落本文件）。
- 语料定向子集：cap5 五名双端 rc1、stdout
  空、stderr cap 文逐字同（match）；abort
  interp 134/C 信号死 shell 134、stdout
  `before`、stderr PANIC 整行逐字同（登记
  等价形不变）。静默 0。
- 478 全扫未跑：冻结语料副本不在本树且无
  抽取器（§1 P-B5），不冒充全扫读数；预期
  口径 match 322→327/mismatch 6→1 待语料
  副本回归时复核。known-fork 判定以 harness
  墓碑形+定向子集为准：cap 旧形未解释、
  abort 登记等价留存。

## 5. 提交链与工作树

a99e665 probe 段、8bb0010 B5 实施、d2c733e
pin+登记表、本 RESULT 收尾。自有 scratch
.tmp/capb/ 已清理（探针源/二进制/suite 日志，
关键读数落本文件与证据 jsonl）；.tmp/ab2/
为既有 scratch 未动。除 .tmp/ 外工作树干净。
未推送、未发 relay、未改水位；待 watch 核推
回读汇报 muse。held 项（残项11/166/169/
resweep99/ococ hello）未碰。未验项：478 全扫
（理由 §4）、suite 全绿单跑（tls flaky 红名
§4）、P-B13 回退实演（只登记可 revert 性）、
write at-end buf 文形（interp oob 文对 C cap
文，DESIGN 不翻形登记维持）。
