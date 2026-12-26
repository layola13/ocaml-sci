# RESULT ruili-c KF-NBR-01 sa_std_tls 守卫面 18 名（2026-12-26）

依据 muse relay 95964「段68入账2205。段69
自选下一面继续。」面界已报 muse（96007）：
sa_std_tls 守卫面 18 名（config7+supported3+
status2+buffer6）；probe 实证 status2+buffer6
共 8 名 44 形全 match 已守卫同形，面界收缩
为 config7+supported3 共 10 名真修复
（buffer cross_cfg 2 形 fork 随 config 面
闭合），不重复施工。基线
a792d5897c2e008bad079f3f889f8f0d15892dc5
（第六十八段头，suite2205/0/0 分段定版，
登记 23/0/18 change_log108，478 match328/
mismatch0/timeout10 静默0 未解释0），分支
ruili-c-panic-residual-design，工作区
~/workspace/ocaml-sci-panic-residual-design。
原 worker 结束未完工，主体 5 提交已落盘
（HEAD 203a3c6）；收尾现读 HEAD/分支/tracked
干净与交接一致后实跑定版，未照抄未验数字。
untracked 为既有 scratch，未删未入仓。
不推送、不发 relay、不改水位/memory（完工
后 watch 核推回读汇报 muse）；不碰 held 项
（residual11/21/24/25、inventory166/169、
resweep99、ococ hello、27、SAB）；残差
挂账不动，不扩大到本簇以外新面（活路形
明列于下，未动）。

**结论：自选最弱面第六十九段实施闭合，段内
静默错值 0，闸过。** 选 KF-NBR-01 gaps[2]
null-OOB 邻簇 sa_std_tls 守卫面 18 名，
收缩 8 名已守卫，余 10 名
（client_config_new/free/set_server_name/
add_ca_file/add_ca_memory/
set_insecure_no_verification/
set_verify_self_signed/client_supported/
server_supported/shaped_supported）真修复：
interp handle i63 全比+len 1MiB 帽、ASM
config_free 清 magic+len 帽 unsigned、
emit_c 镜像 config7+supported3 含 PEM
校验移植。probe before144 形 match44/
fork100/静默91 → after144 形 match144/
fork0/段内静默0；pin 10 名；suite 2215/0/0
分段定版；登记 23/0/18 不变、change_log109；
478 全扫 match328/mismatch0/timeout10
静默0，mismatch 未解释0、timeout 未解释0。

选型：段68 闭合 sa_std_net 顶层杂面后，
sa_std_tls config/supported 为 emit_c 旧
weak stub 哨兵面（C 端全形 unimplemented
extern 静默 bad）、interp handle Int64.to_int
截断 bit63 翻转活句柄别名、sname len 无帽、
cafile over1m 静默、ASM free 后 setter 仍活+
neg len SIGSEGV，probe 实测 fork100/静默91，
故取整簇收口。status2 名
（client/server_status_json）+buffer6 名
（client/server_buffer_len/data/free）44 形
（status6+buf38）probe 全 match 已同形，
面界收缩不施工，只留证据；buf cross_cfg
2 形（p118/p141）before fork/静默，随
config 镜像闭合，pin 锁 client 一形。

## 提交链

| 序 | 提交 | 内容 |
|---|---|---|
| 基线 | a792d58 | 第六十八段头 |
| probe | fe191b9 | 证据 before 144 形 match44/fork100/静默91，status/buffer 44 形全 match |
| 实施 | 9233cfc | interp handle i63+len1MiB 帽、ASM config_free 清 magic+len 帽 unsigned、emit_c 镜像 config7+supported3 含 PEM 校验移植 |
| 证据 after | 7e666ad | after 144 形 match144/fork0/段内静默0 |
| pin | 19cde16 | oc1 pin 10 名 |
| pin 核正 | 203a3c6 | hybrid 哨兵和 72->-3、hybrid stub exit 换仍 stub 名 tls_client_connect、weak stub 注释 209->199 |
| 登记+语料 | b1468c9 | gaps 核正、change_log109、harness 锚、478 证据 gz |
| 收尾 | 本 RESULT 提交 | 只加本文件 |

## 实施面

- lib/interp.ml：config free/setter 五名
  handle i63 全比（旧 Int64.to_int 截断，
  bit63 翻转活句柄别名误伤/误收）；sname/
  cafile/camem len 1MiB 帽（neg/huge62/
  bit63/over1m 返 -22，旧 sname len 无帽、
  cafile over1m 静默收；interp 期望未达
  before6 形即此三类）。
- lib/emit_asm.ml：config_free 活 cfg 清
  magic 失效（旧 free 后 setter 仍活，
  .Ltl_cfg_valid 校验后清 dword）；sname/
  cafile/camem len unsigned 1MiB 帽
  cmp r14,1048576 ja bad22（旧 neg len
  SIGSEGV）。
- lib/emit_c.ml：镜像 config7+supported3
  （旧 weak stub 哨兵全形静默 bad），cfg
  侧表 sa_oc1_cfgs live 校验/free 失效、
  sname/cafile/camem len 帽、PEM 校验
  移植、supported 三名活答（client a=0
  slot=1、余 -1 哨兵口径同 interp/ASM）；
  weak stub 名单 209->199。
- test/test_sci.ml：oc1 pin 10 名净增；
  hybrid 哨兵和 72->-3（tls_client_
  supported 已镜像 a=0 slot=1 余 -1x4）、
  hybrid stub exit 换仍 stub 名
  tls_client_connect（203a3c6 核正）。

## 读数

- probe（144 形×三端同源码，期望 rc+ok/
  bad，脚本 .tmp/oc1/probe.py 不入仓，
  静默=同 rc 异 stdout）：before match44/
  fork100/静默91，after match144/fork0/
  段内静默0，interp 期望未达 before6/
  after0。证据
  known-fork-registry-oc1-evidence-
  20261226.jsonl 288 行（before144+
  after144）md5
  ccd26994ea4eab8e05fa345b65fabcb5。
  形构成：cfg13、sname18、cafile17、
  camem16、flag28、sup6、status6、buf40。
  fork100 构成：cfg13/sname18/cafile17/
  camem16/flag28/sup6/buf2（cross_cfg），
  status6+buf38 共 44 形全 match 为面界
  收缩证据。
- pin：oc1 10 名（cfg_free_live_then_set、
  sname_h_bit63flip、sname_len_neg、
  cafile_len_over1m、camem_live、
  camem_len_huge62、flag_vss_h_plus32、
  sup_client_live、buf_client_cross_cfg、
  asm guard text），suite A4 段日志内
  10 名全 ok。净增 10 名。
- suite：**分段定版** 2215/0/0，非 full
  一次定版，如实披露。分段口径同第68段
  （A=main 首段 emit_c 至 dtls sigalg512
  33 个调用、B=types 至 mtls 31 个、尾=
  tls01_pins+mlkem+tls_shaped 3 个，67 个
  main 调用恰覆盖一次；stdin </dev/null），
  A 段再细粒度四分：原 worker A0（仅
  test_emit_c）540s 超时 rc124 尾 mp1、
  A/a1 亦超时（a1 另 core_http_client/
  _ws 抖动 FAIL，同名 A/a0/ob1 全 ok）；
  收尾 A 整段速率判定必超时后停跑，改
  临时计数门控（.tmp/oc1/gate.py 不入仓：
  report 全局计数 OC1_LO/HI 分区，
  run_case/try4_all/panb1/r22 范围外跳过
  重活只计数，check 参数与 calls2-33
  工作每段仍跑、只在所属分区计数）四段
  1-450/451-900/901-1350/1351-末：
  450/0/0+450/0/0+450/0/0+426/0/0=
  A 1776/0/0（suite-a1of4..a4of4.log
  631/631/631/607 行 md5 9d453a81/
  1ffaca1d/234c347d/8d3d635b，含 oc1 pin
  10 名全 ok；A2 首跑 449/1
  core_http_client_sse 抖动 FAIL、次跑
  定版 450/0 三名 http_client 全 ok，
  首跑日志 suite-a2of4-first.log 保留；
  分区对账：A ok 名多重集=ob1 A 名+
  oc1 10 名，removed 0）；B 426/0/0
  （suite-b.log 428 行 md5
  c6cf2b7d02eca91bd683cda623a3e3d2，与
  ob1 逐字节同）；尾段 13/0/0
  （suite-tail.log 15 行 md5
  e8e342306cadafd7dacf95317498c98f，与
  ob1 同）。合计 2215/0/0，各段定版
  FAIL 行 0。基线 2205+净增 10=2215
  逐名合。full 未跑（10 分钟单次上限内
  分段定版，不冒充 full；门控补丁为
  临时分段手段，未入仓，test_sci.ml
  已还原 tracked 干净）。
- 登记表：KF-NBR-01 gaps[2] 核正+
  last_seen 更新，entries/candidates/
  tombstones 23/0/18 不变（不退役：
  null-OOB/累积帽仍在），change_log
  108→109（末条 oc1-std-tls-guard，
  95964，type 改），layers A24/B12/C5
  不变，registry_sha256
  d2080183a876528cad76e54b9ec95e563667
  1656273f703809f502861b3a7ded。validate
  （--probes known-fork-registry-negative-
  probes.json）violations []、check-view
  diffs []、gate --expect 23,0,18
  --untested 0 ok；harness S6/T6/U6 全
  PASS（证据行 73/104/138；锚同步
  change_log109/末条 95964；segment1/2/3
  证据文件已还原未入仓）。
- 478 全扫**已跑**：同 ob1 口径
  corpus.json 475 + examples 3，interp run
  对 build-c+cc，单例 5s、4 并发，89.6s
  match328/mismatch0/emit_reject115/
  match_stub18/stub_surface7/timeout10，
  静默0；consumer 判定 mismatch 面全 0、
  timeout 面登记等价10/未解释0。counts 与
  ob1 定版逐项同（首跑 match327/timeout11/
  未解释1 抖动，次跑定版未解释0）。证据
  known-fork-registry-corpus478-oc1-
  evidence-20261226.jsonl.gz 入仓（478 行，
  gz 825,460 字节 md5
  a91cf740953e74ae7afe08911553435d，解压
  208,204,650 字节 md5
  207953644234efb923fb2ec691366d8c）；
  原始 sweep.jsonl 在 .tmp/oc1/corpus478/
  （scratch 保留未清）。
- 性能：守卫常数次比较+i63/帽/live
  校验，正常路径零额外分配（emit_c cfg
  侧表按需增长）；无新锁。

## 未验/残差/待裁明列

- shaped buffer3/peer_cert/connect/read/
  write/close/server ctx/accept/shaped
  hello 等活路形未动（fe191b9 留后明列）；
  wild 非 null 指针属一般 null-OOB 登记
  类，未动。abort 面未动。bcrypt/rsa
  sign-verify-oaep/ed25519-ecdsa
  sign-verify 规格面维持登记。
- status/buffer 收缩 8 名仅 probe 44 形
  证据，未加 pin（buf cross_cfg pin 1 名
  除外）。Windows emit_c 路径未验。
  suite full 未跑（分段定版如上披露）；
  core_http_client 三名抖动（a1 client/
  ws、A2 首跑 sse FAIL，定版全 ok）
  属既有 http 抖动面，未在本段修。
