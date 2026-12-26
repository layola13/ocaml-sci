# RESULT ruili-c KF-NBR-01 sa_std_ws client 8 名 + sa_std_tls add_ca 1 名守卫面（2026-12-26）

依据 muse relay 97341「入账段74 a44be7a0
suite2269。段75自选最弱面继续。」面界：
sa_std_ws client 8 名（ws_client_supported/
connect/add_ca_file/send_text/send_binary/
ping/recv/close）+ sa_std_tls_client_
add_ca_file 1 名共 9 名（ws client 弱名单
整簇 + tls 弱名单唯一残名同形 add_ca）。
基线 a44be7a09bcf2e49b39c906025906a29b0c5bdba
（第七十四段头，suite2269/0/0 分段定版，
登记 23/0/18 change_log114，478 match343/
mismatch0/timeout10 静默0 未解释0），分支
ruili-c-panic-residual-design，工作区
~/workspace/ocaml-sci-panic-residual-design。
原 worker 超时未收口，本轮续跑收尾：开工
现读 HEAD 19193e9（叠基线 4 提交）、
lib/emit_c.ml 未提交改动 +12/-1、untracked
既有 scratch 未删未入仓。不推送、不发
relay、不改水位/memory（完工后 watch 核推
回读汇报 muse）；不碰 held 项
（residual11/21/24/25、inventory166/169、
resweep99、ococ hello、SAB）；残差挂账
不动，不扩大到 ws client/tls add_ca
以外新面（活 ws 路形明列于下，未动）。

**结论：自选最弱面第七十五段实施闭合，段内
静默错值 0，闸过。** probe before107 形
match0/fork107/静默105 → after107 形
match107/fork0/段内静默0；pin 10 名+asm
guard text 净增 11；suite 2280/0/0 分段
定版；登记 23/0/18 不变、change_log115；
478 全扫 match345/mismatch0/timeout10
静默0，mismatch 未解释0、timeout 未解释0
（stub_surface 5→3，match 343→345）。

emit_c 未提交 diff 处置：属本段实施，非
残留。478 首跑（原 worker）wsclient_src
cc_fail 实证：oi1 helper 在 probe 块内，
9 名未入 probe_externs 时纯 ws 程序不发
helper 块，undefined reference
sa_cx_oi1_*。补 9 名入 probe_externs
（f7bb3a4）后 probe after 复跑 107/107、
478 cc_fail 消失。原 worker suite 读数在
该 diff 前取得，本轮全分段复跑定版。

## 提交链

| 序 | 提交 | 内容 |
|---|---|---|
| 基线 | a44be7a | 第七十四段头 |
| probe | eb0ea66 | 证据 before 107 形 match0/fork107/静默105，interp 期望未达3 |
| 实施+证据 after | f264c27 | ASM slot 活检/connect 帽/https 拒/tls PEM 扫描、interp len 帽/句柄 i63、emit_c 镜像 9 名；after107 match107/fork0/静默0 |
| 核正 | cdf2427 | send slot 检草稿 rcx 覆 opcode 致 wss asm 挂，改 r8；after 复跑证据不变 |
| pin | 19193e9 | oi1 pin 10 名+asm guard text |
| 核正 | f7bb3a4 | emit_c probe_externs 补 9 名，修 478 wsclient_src cc_fail |
| 登记+语料 | 8cb8ad7 | gaps 核正、change_log115、harness 锚、478 证据 gz |
| 收尾 | 本 RESULT 提交 | 只加本文件 |

## 实施面

- lib/emit_asm.ml：ws 句柄 slot 活检
  3 处（send/recv/close 未知/neg/huge/
  cross 句柄返 -22，旧 send/recv -5、
  close 0）；connect url len 65536 帽
  （旧 neg/huge/bit63 走拨号 -5）+ https
  scheme 拒（旧走拨号）；tls add_ca
  PEM BEGIN/END CERTIFICATE 扫描
  （旧可读非 PEM 返 0，现 -5 同 interp）。
  send slot 检草稿寄存器 rcx 覆 opcode
  核正改 r8（cdf2427）。
- lib/interp.ml：len 全 i64 帽 connect
  65536/wsca 500/tlsca 180（旧 plus32
  bytes_of_ptr PANIC OOB 2 形、tlsca
  len181 无帽，期望未达 before 3 形
  即此）；句柄 i63 全比；send len
  16MiB 帽。
- lib/emit_c.ml：镜像 9 名（旧 weak stub
  哨兵全形 fork），connect 守卫后返 -5
  （无活握手，活路残差）；add_ca 真
  文件检（ws 存在 0/-22，tls 绝对路径
  +PEM 0/-5）；recv 清双 slot 返 -22，
  余句柄 op -22。weak stub 名单
  145→136。probe_externs 补 9 名
  （f7bb3a4，见上 cc_fail 实证）。
- test/test_sci.ml：oi1 pin 10 名+asm
  guard text 净增 11。

## 读数

- probe（107 形×三端同源码，期望 rc+ok/
  bad，脚本 .tmp/oi1/probe.py 不入仓，
  静默=同 rc 异 stdout）：before match0/
  fork107/静默105，after match107/fork0/
  段内静默0，interp 期望未达 before3/
  after0；f7bb3a4 后 after 复跑同读数。
  证据 known-fork-registry-oi1-evidence-
  20261226.jsonl 214 行（before107+
  after107）md5
  8d307a8b6e6fbeace682c028738e1d37。
  形构成：conn15、ping15、stext14、
  sbin13、close13、tlsca12、wsca11、
  recv11、sup3。
- pin：oi1 10 名（sup_ok/conn_https_
  scheme/conn_len_plus32/wsca_hosts_ok/
  tlsca_hosts_nonpem/tlsca_cacrt_ok/
  stext_cross_cfg/ping_len126_bad/
  recv_null_op/close_double_unk）+asm
  guard text，suite A4 段日志内 11 名
  全 ok。净增 11 名。
- suite：**分段定版** 2280/0/0，非 full
  一次定版，如实披露。分段口径同第74段
  （A=main 首段 33 个调用、B=31 个、
  尾=3 个，67 个 main 调用恰覆盖一次；
  stdin </dev/null），A 段临时计数门控
  （.tmp/oc1/gate.py 不入仓）四段
  1-450/451-900/901-1350/1351-末：
  450/0/0+450/0/0+450/0/0+491/0/0=
  A 1841/0/0（suite-a1of4..a4of4.log
  631/631/631/672 行 md5 9d453a81/
  1ffaca1d/234c347d/9e73accb，A1-A3
  与 oh1 逐字节同，A4 含 oi1 pin
  11 名全 ok）；B 426/0/0（suite-b.log
  428 行 md5 c6cf2b7d，与 oh1 同）；
  尾段 13/0/0（suite-tail.log 15 行
  md5 e8e34230，与 oh1 同）。合计
  2280/0/0，各段定版 FAIL 行 0。
  基线 2269+净增 11=2280 逐名合。
  抖动如实披露：A2 首跑 449/1
  （emit_c core_http_client code=1
  out=[err]），复跑 450/0 定版；
  A2 首跑前 /tmp tmpfs 512M 曾满
  （suite scratch 累积，A2 一跑
  Sys_error No space），清自有
  /tmp/ocaml_sci_* scratch 后分段间
  清理复跑。full 未跑（10 分钟单次
  上限内分段定版，不冒充 full；门控
  补丁为临时分段手段，未入仓，
  test_sci.ml 已还原 tracked 干净）。
- 登记表：KF-NBR-01 gaps[2] 核正+
  last_seen 更新，entries/candidates/
  tombstones 23/0/18 不变（不退役：
  null-OOB/累积帽仍在），change_log
  114→115（末条 oi1-std-ws-client-
  guard，97341，type 改），layers
  A24/B12/C5 不变，registry_sha256
  d1c8292e38555957cf865a1bd5d6b9500
  932eeb7165e050e96612075eb028fcd。
  validate（--probes known-fork-
  registry-negative-probes.json）
  violations []、check-view diffs []、
  gate --expect 23,0,18 --untested 0
  ok；harness S6/T6/U6 全 PASS（证据
  行 73/104/138；锚同步 change_log115/
  末条 97341；segment1/2/3 证据文件
  已还原未入仓）。
- 478 全扫**已跑**：同 oh1 口径
  corpus.json 475 + examples 3，interp
  run 对 build-c+cc，单例 5s、4 并发，
  93.0s match345/mismatch0/
  emit_reject115/match_stub5/
  stub_surface3/timeout10，静默0；
  consumer 判定 mismatch 面全 0、
  timeout 面登记等价10/未解释0。
  与 oh1 定版差 match+2/stub_surface-2
  （ws client/tls add_ca 语料例转
  match），余逐项同。抖动如实披露：
  原 worker 首跑 match344/cc_fail1
  （wsclient_src，probe_externs 漏名，
  f7bb3a4 核正）；核正后首跑
  match344/timeout11/未解释1
  （29755ec96b interp 超时抖动，
  oh1 同例披露过），二跑定版
  match345/timeout10/未解释0。
  证据 known-fork-registry-
  corpus478-oi1-evidence-20261226.
  jsonl.gz 入仓（478 行，gz 15,777
  字节 md5 c8554e146e0181d9c087d08f
  caa47c77，解压 153,200 字节 md5
  ee954c4e2250e1d5f79f8b62fba3ff05）；
  原始 sweep 在 .tmp/oi1/corpus478/
  （scratch 保留未清）。
- 性能：守卫常数次比较，正常路径零
  额外分配；emit_c 无新侧表。无新锁。

## 未验/残差/待裁明列

- 活路真形未动：ws connect 活握手
  （emit_c 守卫通过返 -5）、send_text/
  send_binary/ping/recv/close 活
  session（emit_c 恒 -22）。ws client
  守卫面至此收口，余活路形随活路
  残差登记。
- tls add_ca ASM PEM 扫描首 8192
  字节界（超界 PEM 形未验），登记。
- suite full 未跑（分段定版如上披露）。
  wild 非 null 指针属一般 null-OOB
  登记类，未动。abort 面未动。bcrypt/
  rsa sign-verify-oaep/ed25519-ecdsa
  sign-verify 规格面维持登记。
