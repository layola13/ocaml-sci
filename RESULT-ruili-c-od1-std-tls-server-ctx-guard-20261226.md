# RESULT ruili-c KF-NBR-01 sa_std_tls server ctx 守卫面 10 名（2026-12-26）

依据 muse relay 96235「入账段69头0c80e664
suite2215/0。段70自选下一面继续推后报。」
面界已由 watch 定（将报 muse）：段69 RESULT
明留残差 sa_std_tls server ctx 面 10 名守卫
（ctx_create/create_memory/free/
require_client_cert/set_alpn/
set_version_bounds/accept/negotiated_json/
peer_cert_chain_json/session_verify_result），
无收缩，10 名全真修复。基线
0c80e6647f332937ee54894f9bce788c410455ff
（第六十九段头，suite2215/0/0 分段定版，
登记 23/0/18 change_log109，478 match328/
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

**结论：自选最弱面第七十段实施闭合，段内
静默错值 0，闸过。** 选段69 明留残差
sa_std_tls server ctx 10 名：emit_c 十名
旧 weak stub 哨兵全形 fork、interp handle/
len/fd/bounds Int64.to_int 截断 bit63 别名
11 形、ASM version_bounds u32 截断别名
4 形+accept fd i32 截断别名 1 形，probe
before172 形 match0/fork172/静默169 →
after172 形 match172/fork0/段内静默0；
pin 10 名；suite 2225/0/0 分段定版；
登记 23/0/18 不变、change_log110；
478 全扫 match329/mismatch0/timeout10
静默0，mismatch 未解释0、timeout 未解释0
（tlssrvctx_src stub_surface→match，
match 328→329、stub_surface 7→6）。

选型：段69 闭合 tls config/supported 后，
server ctx 为同簇明留残差且 emit_c 全 stub，
interp/ASM 守卫面有实测别名 fork，故取
整簇收口。活 session 握手形（accept 成功
路径、negotiated/peer/verify 活 session、
read/write/close）为活路残差，未动；
本段 accept 只守卫到活 ctx+坏 fd（-5），
session 三名只守卫坏/跨类句柄（清 slot
返 -22），与 emit_c 无 session 面一致。

## 提交链

| 序 | 提交 | 内容 |
|---|---|---|
| 基线 | 0c80e66 | 第六十九段头 |
| probe | 58d78cc | 证据 before 172 形 match0/fork172/静默169，interp 期望未达11 |
| 实施+证据 after | ccbfe73 | interp i63 全比、ASM vb/accept fd 全64、emit_c 镜像 10 名含 PEM/DER/key-match；after172 match172/fork0/静默0 |
| pin | eb8cd28 | od1 pin 10 名 |
| pin 核正 | 01b081f | tls server emit_c weak-stub 期望改 accept 已镜像无诊断+err rc1 |
| 登记+语料 | 31615f4 | gaps 核正、change_log110、harness 锚、478 证据 gz |
| 收尾 | 本 RESULT 提交 | 只加本文件 |

## 实施面

- lib/interp.ml：10 名 handle i63 全比
  （旧 Int64.to_int 截断，bit63 翻转活句柄
  别名 setter/free/accept/session 误收）；
  create path len 4096 帽、create_memory
  PEM len 1MiB 帽、set_alpn len 1MiB 帽、
  require ca path len 4096 帽（全 i64 比，
  旧 bit63 len 别名小 len）；accept fd
  全 i64 域 [0,2147483647]（旧 bit63 fd
  别名）；version_bounds 值域 {0,2,3} 全
  i64 比（旧 bit63 min 别名 0，min 先
  应用 sci 序保留）。interp 期望未达
  before11 形即此别名类（alpn len0+null
  期望修正 -22 与 interp/ASM 一致，非 bug）。
- lib/emit_asm.ml：version_bounds 全64
  比较（旧 mov r12d/r13d u32 截断，
  huge62/plus32/bit63 别名 0/2/3 共 4 形）；
  accept fd 存全64+unsigned 上限
  2147483647（旧 movsxd esi i32 截断，
  plus32 别名 raw fd 9999 返 -5；stream
  block 句柄 <34M 不受影响）。
- lib/emit_c.ml：镜像 10 名（旧 weak stub
  哨兵全形静默 bad），ctx 侧表
  sa_od1_ctxs live 校验/free 失效/double
  free -22/h=0 ok；create_memory PEM
  blocks+base64 严格解码、DER cert 守卫
  形解析、key 解析（PKCS#8/RSA/EC SEC1，
  标签序 PRIVATE/RSA/EC）与 key-match
  （RSA n/e+pss 标志、EC P-256 标量派生
  点、Ed25519 seed 派生 pub），pem_error
  -22/chain 全解析/check_key 开；
  create_files 读文件（内嵌 NUL 拒、
  16MiB 帽）、pem_error -5/只首 cert/
  check_key 关（同 interp create_gen）；
  set_alpn CSV trim/空片/>255 拒、len0
  清除、null 拒；require len0 读 OS
  default bundle 四路径、ca 文件锚点
  cert 解析校验；version_bounds min 先
  应用；accept 活 ctx 坏 fd 域外 -22、
  域内 -5（无握手）；negotiated/peer
  清 u64 slot 返 -22、verify 清 u32
  slot 返 -22。weak stub 名单 199→189。
- test/test_sci.ml：od1 pin 10 名净增；
  tls server emit_c weak-stub 期望核正
  （accept 已镜像无诊断，read/write/
  close 仍 stub，err rc1 不变）。

## 读数

- probe（172 形×三端同源码，期望 rc+ok/
  bad，脚本 .tmp/od1/probe.py 不入仓，
  静默=同 rc 异 stdout）：before match0/
  fork172/静默169，after match172/fork0/
  段内静默0，interp 期望未达 before11/
  after0。证据
  known-fork-registry-od1-evidence-
  20261226.jsonl 344 行（before172+
  after172）md5
  63898a4af2ea5d98b7a5ac5359318540。
  形构成：create_memory28、create_files
  18、ctx_free13、set_alpn22、require21、
  version_bounds26、accept16、session
  三名各9 共27。interp≠ASM before13 形
  （interp bit63 别名9、ASM vb 截断4），
  余 fork 皆 emit_c stub。
- pin：od1 10 名（cm_live_ec、
  cm_mismatch_ec2、cf_certlen_bit63、
  free_live_then_setters、alpn_bit63flip、
  req_hosts、vb_bad_plus32min、
  acc_live_fd_plus32、neg_cross_ctx、
  asm guard text），pin-only gate
  1671-1680 先跑 9 ok+asm text 计数
  核正（cmp r13,3=4），suite A4 段日志
  内 10 名全 ok。净增 10 名。
- suite：**分段定版** 2225/0/0，非 full
  一次定版，如实披露。分段口径同第69段
  （A=main 首段 33 个调用、B=31 个、
  尾=3 个，67 个 main 调用恰覆盖一次；
  stdin </dev/null），A 段临时计数门控
  （.tmp/oc1/gate.py 不入仓）四段
  1-450/451-900/901-1350/1351-末：
  450/0/0+450/0/0+450/0/0+436/0/0=
  A 1786/0/0（suite-a1of4..a4of4.log
  631/631/631/617 行 md5 9d453a81/
  1ffaca1d/234c347d/21283707，A1-A3
  与 oc1 逐字节同，A4 含 od1 pin 10 名
  全 ok；分区对账：A ok 名多重集=oc1
  A 名+od1 10 名，removed 0）；B 426/0/0
  （suite-b.log 428 行 md5
  c6cf2b7d02eca91bd683cda623a3e3d2，
  与 oc1 逐字节同；首跑 425/1
  tls server emit_c weak-stub 期望旧，
  01b081f 核正后定版 426/0）；尾段
  13/0/0（suite-tail.log 15 行 md5
  e8e342306cadafd7dacf95317498c98f，
  与 oc1 同）。合计 2225/0/0，各段定版
  FAIL 行 0。基线 2215+净增 10=2225
  逐名合。full 未跑（10 分钟单次上限内
  分段定版，不冒充 full；门控补丁为
  临时分段手段，未入仓，test_sci.ml
  已还原 tracked 干净）。中途 /tmp
  tmpfs 512M 被测试临时文件填满致 dune
  configurator ENOSPC，清测试残留后
  恢复，非代码问题。
- 登记表：KF-NBR-01 gaps[2] 核正+
  last_seen 更新，entries/candidates/
  tombstones 23/0/18 不变（不退役：
  null-OOB/累积帽仍在），change_log
  109→110（末条 od1-std-tls-server-
  ctx-guard，96235，type 改），layers
  A24/B12/C5 不变，registry_sha256
  f9fa3c2910d51102e39c6f05e97a4a92d3c
  7441d189d0c13786c9eaf5bf03cbd。validate
  （--probes known-fork-registry-negative-
  probes.json）violations []、check-view
  diffs []、gate --expect 23,0,18
  --untested 0 ok；harness S6/T6/U6 全
  PASS（证据行 73/104/138；锚同步
  change_log110/末条 96235；segment1/2/3
  证据文件已还原未入仓）。
- 478 全扫**已跑**：同 oc1 口径
  corpus.json 475 + examples 3，interp run
  对 build-c+cc，单例 5s、4 并发，91.9s
  match329/mismatch0/emit_reject115/
  match_stub18/stub_surface6/timeout10，
  静默0；consumer 判定 mismatch 面全 0、
  timeout 面登记等价10/未解释0。与 oc1
  定版差：tlssrvctx_src stub_surface→
  match（server ctx 镜像生效），余逐项
  同（首跑 match326/timeout13/未解释3
  抖动，次跑定版未解释0）。证据
  known-fork-registry-corpus478-od1-
  evidence-20261226.jsonl.gz 入仓（478 行，
  gz 825,507 字节 md5
  b40b8502beb2e4ed12468267acab4bff，解压
  208,249,178 字节 md5
  d5e0d216a2abee7ffdb557e49b0d6ff7）；
  原始 sweep.jsonl 在 .tmp/od1/corpus478/
  （scratch 保留未清）。
- 性能：守卫常数次比较+i63/帽/live
  校验，正常路径零额外分配（emit_c ctx
  侧表按需增长，create 时 PEM 拷贝）；
  无新锁。EC/Ed 派生只在 create 时。

## 未验/残差/待裁明列

- 活 session 握手形未动：accept 成功
  路径（emit_c 活 ctx+活 fd 返 -5，
  interp/ASM 真握手）、negotiated/peer/
  verify 活 session、server read/write/
  close、shaped buffer3/peer_cert/connect/
  read/write/close/shaped hello 等活路形
  （段69 留后明列，本段只收 ctx 守卫面）。
- emit_c P-384 key parse-fail -5
  （interp/ASM 接受 P-384 live ctx；
  C 端 ec 块只有 P-256），live P-384
  形三端 fork，登记残差未在本段修。
  emit_c cert 解析为守卫形（validity
  时间形、SPKI 结构），非全 X.509
  语义；create_files 文件 16MiB 帽
  （interp 无帽）。
- peer_cert_chain_json/verify 未加 pin
  （negotiated pin 1 名，余 probe 证据）。
  Windows emit_c 路径未验。suite full
  未跑（分段定版如上披露）。wild 非
  null 指针属一般 null-OOB 登记类，
  未动。abort 面未动。bcrypt/rsa
  sign-verify-oaep/ed25519-ecdsa
  sign-verify 规格面维持登记。
