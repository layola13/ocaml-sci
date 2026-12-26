# RESULT ruili-c KF-NBR-01 sa_std_tls client/server session IO 守卫面 10 名（2026-12-26）

依据 muse relay 96344「入账段70头12401249
suite2225/0分段。段71自选下一面继续推后报。」
面界已由 watch 定（将报 muse）：段70 RESULT
明留残差 sa_std_tls client/server session IO
守卫面 10 名（client_connect/
connect_config/start_tls/client_read/
client_write/client_close/
client_peer_cert_json/server_read/
server_write/server_close），无收缩，
10 名全真修复。基线
12401249b7d321181fe0a427c5988e566ac460df
（第七十段头，suite2225/0/0 分段定版，
登记 23/0/18 change_log110，478 match329/
mismatch0/timeout10 静默0 未解释0），分支
ruili-c-panic-residual-design，工作区
~/workspace/ocaml-sci-panic-residual-design。
开工现读 HEAD/分支/tracked 干净与基线一致；
untracked 为既有 scratch，未删未入仓。
不推送、不发 relay、不改水位/memory（完工
后 watch 核推回读汇报 muse）；不碰 held 项
（residual11/21/24/25、inventory166/169、
resweep99、ococ hello、27、SAB）；残差
挂账不动，不扩大到本簇以外新面（活路形
明列于下，未动）。

**结论：自选最弱面第七十一段实施闭合，段内
静默错值 0，闸过。** 选段70 明留残差
sa_std_tls session IO 10 名：emit_c 十名
旧 weak stub 哨兵全形 fork、interp host
len/cfg/port Int64.to_int 截断 bit63 别名
6 形、ASM start_tls 坏 fd 握手尝试返 -5
（interp -22）8 形，probe before158 形
match0/fork158/静默158 → after158 形
match158/fork0/段内静默0；pin 10 名+
asm guard text 净增 11；suite 2236/0/0
分段定版；登记 23/0/18 不变、
change_log111；478 全扫 match329/
mismatch0/timeout10 静默0，mismatch
未解释0、timeout 未解释0（与段70 定版
逐项同，stub_surface 6 不变）。

选型：段70 闭合 server ctx 后，session IO
为同簇明留残差且 emit_c 全 stub，interp/
ASM 守卫面有实测别名与坏 fd fork，故取
整簇收口。本段只收守卫形：无效/别名
句柄、fd/len/port 全64域、null/neg/huge、
错型句柄、close 后再用等三端一致；
connect 守卫通过形以 loopback port9
refused -5 为界（emit_c 守卫后返 -5，
同段70 accept 活 ctx 口径），start_tls
活 socket、read/write/close 活 session、
peer 活形为活路残差，未动。

## 提交链

| 序 | 提交 | 内容 |
|---|---|---|
| 基线 | 1240124 | 第七十段头 |
| probe | 0a7739e | 证据 before 158 形 match0/fork158/静默158，interp 期望未达6 |
| 实施+证据 after | e13531c | interp i63 全比+host len255 帽、ASM start fd 域+getsockopt、emit_c 镜像 10 名；after158 match158/fork0/静默0 |
| pin | 9302567 | oe1 pin 10 名+asm guard text |
| pin 核正 | 158cc8d | hybrid stub exit 例名 connect 已镜像改 shaped_connect |
| 登记+语料 | b14779c | gaps 核正、change_log111、harness 锚、478 证据 gz |
| 收尾 | 本 RESULT 提交 | 只加本文件 |

## 实施面

- lib/interp.ml：connect/connect_config/
  start_tls host len 全 i64 比+255 帽（同
  ASM 既有帽，旧无帽且 bit63 len 别名小
  len、len256 拨号返 -5）；config 句柄
  i63 全比（旧 bit63 单独别名 0=无配置、
  bit63 翻转活 cfg 别名误收）；port 全
  i64 域 [1,65535]（旧 bit63 port 别名）；
  start_tls fd 全 i64 域 [0,2147483647]
  （旧截断别名）；client/server read/
  write 句柄 i63 全比、len/cap i64 符号
  （shaped read/write 共路同修）；client/
  server close 句柄 i63 全比（shaped
  close 共路同修）。peer_cert_json 旧形
  已守卫（h=0 返 -22、余 -1 清 slot，
  与 ASM 一致），未改。interp 期望未达
  before6 形即 host len bit63/256、
  port bit63、cfg bit63/翻转、connc
  len bit63。
- lib/emit_asm.ml：.Lt_cc_starttls fd
  全64 域 [0,2147483647]+getsockopt
  SO_TYPE 校验，坏/非 socket fd 返 -22
  且不关 fd（旧直接握手：未知 fd/stdin/
  stdout/huge/plus32/intmax 返 -5，
  stdout 形还关 fd1 吞输出，共 8 形；
  mode4 shaped start_tls 共此守卫）。
- lib/emit_c.ml：镜像 10 名（旧 weak
  stub 哨兵全形静默 bad），connect/
  connect_config/start_tls 按 interp 序
  校验 out/host（255 帽）/config（oc1
  cfg 侧表 live 校验）/port 或 fd 域，
  start_tls 另 getsockopt 校验坏 fd
  -22（Windows 路径返 -22，未验）；
  守卫通过返 -5（无拨号/握手，活路
  残差）。read/write 清 out slot 返
  -22（本侧无活 session）；close 仅
  h=0 返 0 余 -22；peer_cert_json 清
  slot，h=0 返 -22 余 -1。weak stub
  名单 189→179。
- test/test_sci.ml：oe1 pin 10 名+asm
  guard text 净增 11；hybrid stub exit
  例名核正（connect 已镜像，改 shaped_
  connect 仍 weak stub 哨兵）；residual7
  stub 计数注释 189→179；tls server
  emit_c weak-stub 注释核正（read/
  write/close 已镜像守卫，err rc1
  不变，B 段实测过）。

## 读数

- probe（158 形×三端同源码，期望 rc+ok/
  bad，脚本 .tmp/oe1/probe.py 不入仓，
  静默=同 rc 异 stdout）：before match0/
  fork158/静默158，after match158/fork0/
  段内静默0，interp 期望未达 before6/
  after0。证据
  known-fork-registry-oe1-evidence-
  20261226.jsonl 316 行（before158+
  after158）md5
  9519b11da52e077060c5207394d863a9。
  形构成：connect20、connect_config18、
  start_tls24、client/server read/write
  各16 共64、client/server close 各10
  共20、peer12。interp≠ASM before14 形
  （interp 别名/无帽6、ASM start 坏 fd
  8），余 fork 皆 emit_c stub。host len
  帽 255 由 ASM 实测阈值定（255 拨号
  -5、256 返 -22），probe len 形据此
  定版后重跑 before。
- pin：oe1 10 名（conn_len_bit63plus9、
  connc_cfg_bit63flip、start_fd_stdout、
  cr_cross_cfg、cw_bad_bit63、
  cclose_cross_ctx、peer_cross_buf、
  sr_cross_cfg、sw_len_huge62、
  sclose_cross_buf）+asm guard text，
  pin-only gate 1681-1691 先跑 11 ok，
  suite A4 段日志内 11 名全 ok。净增
  11 名。
- suite：**分段定版** 2236/0/0，非 full
  一次定版，如实披露。分段口径同第70段
  （A=main 首段 33 个调用、B=31 个、
  尾=3 个，67 个 main 调用恰覆盖一次；
  stdin </dev/null），A 段临时计数门控
  （.tmp/oc1/gate.py 不入仓）四段
  1-450/451-900/901-1350/1351-末：
  450/0/0+450/0/0+450/0/0+447/0/0=
  A 1797/0/0（suite-a1of4..a4of4.log
  631/631/631/628 行 md5 9d453a81/
  1ffaca1d/234c347d/6e6c7821，A1-A3
  与 od1 逐字节同，A4 含 oe1 pin
  11 名全 ok；A1 首跑 449/1 hybrid
  stub exit 例名旧，158cc8d 核正后
  定版 450/0）；B 426/0/0（suite-b.log
  428 行 md5 c6cf2b7d，与 od1 逐字节
  同）；尾段 13/0/0（suite-tail.log
  15 行 md5 e8e34230，与 od1 同）。
  合计 2236/0/0，各段定版 FAIL 行 0。
  基线 2225+净增 11=2236 逐名合。
  full 未跑（10 分钟单次上限内分段
  定版，不冒充 full；门控补丁为临时
  分段手段，未入仓，test_sci.ml 已
  还原 tracked 干净）。
- 登记表：KF-NBR-01 gaps[2] 核正+
  last_seen 更新，entries/candidates/
  tombstones 23/0/18 不变（不退役：
  null-OOB/累积帽仍在），change_log
  110→111（末条 oe1-std-tls-session-
  io-guard，96344，type 改），layers
  A24/B12/C5 不变，registry_sha256
  6e13dc7b28653599973a8aa11f178807
  297d81ff1f7a665b7654388763bf690e。
  validate（--probes known-fork-
  registry-negative-probes.json）
  violations []、check-view diffs []、
  gate --expect 23,0,18 --untested 0
  ok；harness S6/T6/U6 全 PASS（证据
  行 73/104/138；锚同步 change_log111/
  末条 96344；segment1/2/3 证据文件
  已还原未入仓）。
- 478 全扫**已跑**：同 od1 口径
  corpus.json 475 + examples 3，interp
  run 对 build-c+cc，单例 5s、4 并发，
  91.5s match329/mismatch0/
  emit_reject115/match_stub18/
  stub_surface6/timeout10，静默0；
  consumer 判定 mismatch 面全 0、
  timeout 面登记等价10/未解释0。与
  od1 定版逐项同（首跑 match328/
  timeout11/未解释1，单例 29755ec96b
  interp 超时抖动，次跑定版未解释0）。
  证据 known-fork-registry-corpus478-
  oe1-evidence-20261226.jsonl.gz 入仓
  （478 行，gz 797,899 字节 md5
  77af7b53043ca77874bfd77e23378cba，
  解压 201,191,464 字节 md5
  9e36d9d63309f70abc865ff9317b3ce3）；
  原始 sweep.jsonl 在 .tmp/oe1/
  corpus478/（scratch 保留未清）。
- 性能：守卫常数次比较+i63/帽/live
  校验，正常路径零额外分配（emit_c
  无新侧表，复用 oc1 cfg 表）；ASM
  start_tls 多一次 getsockopt syscall，
  仅建连路径。无新锁。

## 未验/残差/待裁明列

- 活握手/session 真路形未动：connect/
  connect_config 活路（emit_c 守卫通过
  返 -5，interp/ASM 真拨号握手）、
  start_tls 活 socket（emit_c 返 -5）、
  client/server read/write/close 活
  session、peer_cert_json 活形（interp
  恒 -1、ASM 同，活证书 JSON 未做）、
  shaped 面整簇（connect/start/read/
  write/close/negotiated/peer/hello/
  session_blob）为下一段候选。
- emit_c P-384 key parse-fail -5
  （段70 登记残差）未动。Windows
  emit_c start_tls 路径返 -22 未验。
  suite full 未跑（分段定版如上披露）。
  wild 非 null 指针属一般 null-OOB
  登记类，未动。abort 面未动。
  bcrypt/rsa sign-verify-oaep/
  ed25519-ecdsa sign-verify 规格面
  维持登记。
