# RESULT ruili-c KF-NBR-01 sa_std_ssh client/session/channel/sftp/buffer 守卫面 17 名（2026-12-26）

依据 muse relay 96597「入账段72头f78c8ba0
suite2247。段73自选下一真缺口簇继续，残差
挂账。」面界已由 watch 定（将报 muse）：
sa_std_ssh client/session/channel/sftp/
buffer 守卫面。盘上 dispatch 核正：清单
实为 17 名（supported/client_connect/
auth_password/auth_keyfile/exec/
hostkey_fingerprint/session_close/
channel_read/channel_write/channel_close/
channel_send_exit/sftp_read/sftp_write/
sftp_stat/buffer_data/buffer_free/
buffer_len），watch 清单称 16 名，面界按
盘上 17 名；server 10 名（listen/accept/
auth_next/auth_accept/auth_deny/bind_close/
channel_accept/channel_exec/
server_session_close 及 server 面其余）
留下一段，不扩大。其中 buffer 三名
27 形 probe before 已三端一致，收缩未动；
余 14 名真修复。基线
f78c8ba0e24b1a5ac2f8f7e7bb790ac57de98eb4
（第七十二段头，suite2247/0/0 分段定版，
登记 23/0/18 change_log112，478 match330/
mismatch0/timeout10 静默0 未解释0），分支
ruili-c-panic-residual-design，工作区
~/workspace/ocaml-sci-panic-residual-design。
开工现读 HEAD/分支/tracked 干净与基线一致；
untracked 为既有 scratch，未删未入仓。
不推送、不发 relay、不改水位/memory（完工
后 watch 核推回读汇报 muse）；不碰 held 项
（residual11/21/24/25、inventory166/169、
resweep99、ococ hello、27、SAB）；残差
挂账不动，不扩大到 ssh client 簇以外新面
（活路形明列于下，未动；ASM 共享校验
helper 的连带见实施面披露）。

**结论：自选最弱面第七十三段实施闭合，段内
静默错值 0，闸过。** 选 ssh client 簇：
emit_c 十四名旧 weak stub 哨兵全形 fork、
ASM 非零无效 session/channel 句柄在 magic
比较前野指针解引用 segfault 113 形、interp
connect host len 帽/port 域与 ASM 分叉
5 形，probe before203 形 match27/fork176/
静默63 → after203 形 match203/fork0/
段内静默0；pin 10 名+asm guard text
净增 11；suite 2258/0/0 分段定版；登记
23/0/18 不变、change_log113；478 全扫
match341/mismatch0/timeout10 静默0，
mismatch 未解释0、timeout 未解释0
（match_stub 17→6，ssh 语料例 11 例转
match，stub_surface 6 不变）。

选型：段72 闭合 tls shaped 后，ssh client
为同类协议守卫面且实测有 segfault 级真
缺口，故取整簇收口。本段只收守卫形：
无效/别名/错型句柄、host len 帽、port
u32 域、null/neg/huge len、cap、close
后再用、cross-family 句柄等三端一致；
connect 守卫通过形以 loopback/localhost
port9 refused 7 为界（emit_c 守卫后返 7，
同历段口径），活拨号/握手、auth/exec/
sftp/channel 活 session 真 IO 为活路
残差，未动。

## 提交链

| 序 | 提交 | 内容 |
|---|---|---|
| 基线 | f78c8ba | 第七十二段头 |
| probe | ebc6734 | 证据 before 203 形 match27/fork176/静默63，interp 期望未达5，ASM segfault113 |
| 实施+证据 after | fbebcc3 | ASM heap-range 守卫10处、interp 帽/port/句柄、emit_c 镜像 14 名；after203 match203/fork0/静默0 |
| pin | bdcb4bb | og1 pin 10 名+asm guard text |
| pin 核正 | 58e2dc5 | residual7 stub 计数注释 168→154 |
| 登记+语料 | 594b937 | gaps 核正、TMO-06/07 前缀核正、change_log113、harness 锚、478 证据 gz |
| 收尾 | 本 RESULT 提交 | 只加本文件 |

## 实施面

- lib/emit_asm.ml：ssh session/channel
  句柄为 heap struct 指针（8192B），旧
  入口 `test/jz; cmp qword [reg],magic`
  对非零野句柄（neg/huge62/bit63/unk/
  plus32/cross bit63flip/plus32）直接
  解引用 segfault（113 形，含 channel
  四名经 .Lssh_chan_valid→.Lssh_srv_valid
  同路）。10 处 magic cmp 前加 heap-range
  守卫 [sa_heap, sa_heap+cap-8192]
  （lea/cmp/jb/ja 跳原 handle 标签，
  rax/rcx 草稿寄存器，入口参数已存
  rbx/r12-15/栈，核毕无活值被覆），
  野句柄返 2 不解引用。共享
  .Lssh_srv_valid 与 server_session_close
  两处同守卫连带覆盖 server 入口的
  同一缺陷（server 面形状未探未认领，
  留下一段）。supported/connect/buffer
  ASM 守卫实测已一致（host len 255 帽、
  port edx u32 截断、buffer fam7），未改。
- lib/interp.ml：client_connect host len
  非空+255 帽（同 ASM，旧 65536 帽且
  len0 拨号、len256/65536 拨号返 7）；
  port 按声明面 u32 截断后域 [1,65535]
  （ASM mov r14d/emit_c C 原型同截断，
  旧全64域拒 plus32/bit63plus9 别名
  port9）；session 八名与 channel 四名
  句柄 i63 全比（neg/bit63→-1 查无，
  旧 Int64.to_int 截断 bit63 别名活
  句柄）。supported（null 返1/flags3）、
  buffer 三名（free miss 含 0 返2）已
  守卫，未改。interp 期望未达 before
  5 形即 conn len0/256/65536、
  port plus32/bit63plus9。
- lib/emit_c.ml：镜像 14 名（旧 weak
  stub 哨兵全形静默 bad），supported
  null out 返1 余写 flags3 返0；
  connect 按 interp 序校验 out（清
  slot）/host（非空 255 帽）/port
  （u32 域），守卫通过返 7（无拨号/
  握手，活路残差）；session 八名+
  channel 四名返 2 且不清任何 out
  slot（interp/ASM 句柄先查、本侧无
  活 session，probe 期望据实测定版
  777/888 保留）。weak stub 名单
  168→154。
- test/test_sci.ml：og1 pin 10 名+asm
  guard text 净增 11；residual7 stub
  计数注释 168→154（hybrid stub exit
  例名 http2_supported 仍 weak stub，
  无需换名）。

## 读数

- probe（203 形×三端同源码，期望 rc+ok/
  bad，脚本 .tmp/og1/probe.py 不入仓，
  静默=同 rc 异 stdout）：before match27/
  fork176/静默63，after match203/fork0/
  段内静默0，interp 期望未达 before5/
  after0。证据
  known-fork-registry-og1-evidence-
  20261226.jsonl 406 行（before203+
  after203）md5
  03049fcbf2bc1159e5f5462ce4d62715。
  形构成：supported4、connect23、
  fingerprint13、auth_password13、
  auth_keyfile12、exec13、sftp_read12、
  sftp_write12、sftp_stat12、
  session_close11、channel_write14、
  channel_read13、channel_send_exit13、
  channel_close11、buffer27。
  interp≠ASM before 118 形（113 ASM
  segfault+5 connect 帽/域），余 fork
  皆 emit_c stub；buffer 27 形 before
  已 match。首版 probe 含 badip
  （256.256.256.256）形：interp DNS
  解析超时对 ASM 数值解析速拒 7，
  网络相关已撤形登记残差（见下），
  定版 before 为撤形后重跑读数。
- pin：og1 10 名（sup_live、conn_len_256、
  conn_port_plus32、fp_bad_unk、
  authpw_cross_cfg、exec_bad_neg、
  sftpr_nulls_bad、sftpst_cross_buf、
  chw_nulls_bad、chclose_cross_bit63flip）
  +asm guard text（heap-range lea 计数
  10），pin-only gate 1703-1713 先跑
  11 ok exact，suite A4 段日志内 11 名
  全 ok。净增 11 名。
- suite：**分段定版** 2258/0/0，非 full
  一次定版，如实披露。分段口径同第72段
  （A=main 首段 33 个调用、B=31 个、
  尾=3 个，67 个 main 调用恰覆盖一次；
  stdin </dev/null），A 段临时计数门控
  （.tmp/oc1/gate.py 不入仓）四段
  1-450/451-900/901-1350/1351-末：
  450/0/0+450/0/0+450/0/0+469/0/0=
  A 1819/0/0（suite-a1of4..a4of4.log
  631/631/631/650 行 md5 9d453a81/
  1ffaca1d/234c347d/bba8d242，A1-A3
  与 of1 逐字节同，A4 含 og1 pin
  11 名全 ok）；B 426/0/0（suite-b.log
  428 行 md5 c6cf2b7d，与 of1 逐字节
  同）；尾段 13/0/0（suite-tail.log
  15 行 md5 e8e34230，与 of1 同）。
  合计 2258/0/0，各段定版 FAIL 行 0。
  基线 2247+净增 11=2258 逐名合。
  full 未跑（10 分钟单次上限内分段
  定版，不冒充 full；门控补丁为临时
  分段手段，未入仓，test_sci.ml 已
  还原 tracked 干净）。
- 登记表：KF-NBR-01 gaps[2] 核正+
  last_seen 更新，KF-TMO-06/07
  timeout 形 emit_c stderr 前缀核正
  （ssh_supported 镜像后去 weak-stub
  诊断行，timeout 形本身不变：双端
  timeout/stdout 空），entries/
  candidates/tombstones 23/0/18 不变
  （不退役：null-OOB/累积帽仍在），
  change_log 112→113（末条
  og1-std-ssh-client-guard，96597，
  type 改），layers A24/B12/C5 不变，
  registry_sha256
  cf8de8e6c4669dac0176ba4004ef90335d
  3ba9eac4f0a709186afc3d2dc70bac。
  validate（--probes known-fork-
  registry-negative-probes.json）
  violations []、check-view diffs []、
  gate --expect 23,0,18 --untested 0
  ok；harness S6/T6/U6 全 PASS（证据
  行 73/96/138；锚同步 change_log113/
  末条 96597；segment1/2/3 证据文件
  已还原未入仓）。
- 478 全扫**已跑**：同 of1 口径
  corpus.json 475 + examples 3，interp
  run 对 build-c+cc，单例 5s、4 并发，
  92.4s match341/mismatch0/
  emit_reject115/match_stub6/
  stub_surface6/timeout10，静默0；
  consumer 判定 mismatch 面全 0、
  timeout 面登记等价10/未解释0
  （TMO-06/07 前缀核正后复判；核正前
  未解释2 即此二例形变）。与 of1
  定版差 match+11/match_stub-11
  （ssh 语料例 stub 转 match），余
  逐项同（首跑 match340/timeout11/
  未解释3、次跑 match341/timeout10/
  未解释2，三跑定版同次跑）。
  证据 known-fork-registry-corpus478-
  og1-evidence-20261226.jsonl.gz 入仓
  （478 行，gz 762,162 字节 md5
  a84fbb0f717f7b78e9a83c14d0a37664，
  解压 192,042,308 字节 md5
  44242fc77dbeb997f69626ff88f89a93）；
  原始 sweep 在 .tmp/og1/corpus478/
  （scratch 保留未清）。
- 性能：守卫常数次比较（ASM 每入口
  +6 条 range 指令，正常路径零额外
  分配；emit_c 无新侧表）。无新锁。

## 未验/残差/待裁明列

- 活路真形未动：client_connect 活拨号/
  握手（emit_c 守卫通过返 7）、
  hostkey_fingerprint/auth_password/
  auth_keyfile/exec/sftp_read/write/stat/
  session_close 活 session、
  channel_read/write/send_exit/close
  活 channel（emit_c 恒返 2）。
- ssh server 10 名面留下一段（listen/
  accept/auth_next/auth_accept/auth_deny/
  bind_close/channel_accept/channel_exec/
  server_session_close 等）：本段仅
  ASM 共享 .Lssh_srv_valid/
  server_session_close heap-range 守卫
  连带修同一野句柄缺陷，server 守卫形
  未探、emit_c 仍 weak stub。
- host 名解析差登记：interp 对坏数值
  IP 名走 DNS 解析可超时（首版 probe
  badip 形实测 timeout），ASM 数值
  解析速拒 7，emit_c 守卫通过返 7；
  网络相关未归一。stream（u32）/
  exit_code（i32）活路截断形因坏句柄
  先查不可观测，随活路残差。
- suite full 未跑（分段定版如上披露）。
  wild 非 null 指针/heap 内伪造 magic
  属一般 null-OOB 登记类，未动。
  abort 面未动。bcrypt/rsa
  sign-verify-oaep/ed25519-ecdsa
  sign-verify 规格面维持登记。
