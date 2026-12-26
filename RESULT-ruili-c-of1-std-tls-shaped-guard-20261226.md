# RESULT ruili-c KF-NBR-01 sa_std_tls shaped 守卫面 15 名（2026-12-26）

依据 muse relay 96457「入账段71头e49bfa42
suite2236/0分段。段72自选下一面继续推后报。」
面界已由 watch 定（将报 muse）：段71 RESULT
明留残差 sa_std_tls shaped 整簇守卫面。
盘上 dispatch 核正：shaped 实为 15 名
（buffer_data/buffer_free/buffer_len/close/
connect/hello_ja3/hello_ja3_string/hello_ja4/
negotiated_json/peer_cert_chain_json/read/
session_blob/start_tls/supported/write），
watch 清单 hello_ja 一名实为 ja3/ja3_string/
ja4 三名，面界按盘上 15 名。其中 buffer
三名+supported 31 形 probe before 已三端
一致，收缩未动；余 11 名真修复。基线
e49bfa42b0df99f9bd0fd6141fbce3836dddc415
（第七十一段头，suite2236/0/0 分段定版，
登记 23/0/18 change_log111，478 match329/
mismatch0/timeout10 静默0 未解释0），分支
ruili-c-panic-residual-design，工作区
~/workspace/ocaml-sci-panic-residual-design。
开工现读 HEAD/分支/tracked 干净与基线一致；
untracked 为既有 scratch，未删未入仓。
不推送、不发 relay、不改水位/memory（完工
后 watch 核推回读汇报 muse）；不碰 held 项
（residual11/21/24/25、inventory166/169、
resweep99、ococ hello、27、SAB）；残差
挂账不动，不扩大到 shaped 簇以外新面
（活路形明列于下，未动）。

**结论：自选最弱面第七十二段实施闭合，段内
静默错值 0，闸过。** 选段71 明留残差
sa_std_tls shaped 15 名：emit_c 十一名
旧 weak stub 哨兵全形 fork、interp connect
host/profile len 与 port Int64.to_int 截断
bit63/plus32 别名 6 形，probe before204 形
match31/fork173/静默173 → after204 形
match204/fork0/段内静默0；pin 10 名+
asm guard text 净增 11；suite 2247/0/0
分段定版；登记 23/0/18 不变、
change_log112；478 全扫 match330/
mismatch0/timeout10 静默0，mismatch
未解释0、timeout 未解释0（match_stub
18→17，shaped 语料例转 match，stub_surface
6 不变）。

选型：段71 闭合 session IO 后，shaped 为
同簇明留残差且 emit_c 十一名全 stub，interp
守卫面有实测别名 fork，故取整簇收口。本段
只收守卫形：无效/别名句柄、fd/host/profile
len/port 全64域、null/neg/huge、错型句柄、
close 后再用等三端一致；connect 守卫通过形
以 loopback port9 refused -5 为界（emit_c
守卫后返 -5，同段70/71 口径），start_tls
活 socket、read/write/close 活 session、
negotiated/peer/hello/session_blob 活形为
活路残差，未动。

## 提交链

| 序 | 提交 | 内容 |
|---|---|---|
| 基线 | e49bfa4 | 第七十一段头 |
| probe | 8d223e8 | 证据 before 204 形 match31/fork173/静默173，interp 期望未达6 |
| 实施+证据 after | a9dfa8b | interp i63 全比+host 255/profile 1MiB 帽、emit_c 镜像 11 名；after204 match204/fork0/静默0 |
| pin | d2dc6a8 | of1 pin 10 名+asm guard text |
| pin 核正 | 42d5c66 | hybrid stub exit 例名 shaped_connect 已镜像改 http2_supported |
| 登记+语料 | 5725956 | gaps 核正、change_log112、harness 锚、478 证据 gz |
| 收尾 | 本 RESULT 提交 | 只加本文件 |

## 实施面

- lib/interp.ml：shaped connect/start_tls
  host len 全 i64 比+255 帽（同 oe1/ASM，
  旧无帽且 bit63 len 别名小 len、len256
  拨号返 -5）；profile len 全 i64 比+
  1MiB 帽（oc1 帽口径，旧 bit63 别名 0=
  空 profile、bit63+19/plus32 别名 19）；
  port 全 i64 域 [1,65535]（旧 bit63
  port 别名）；start_tls fd 全 i64 域
  [0,2147483647]（旧截断别名）；
  negotiated/peer_cert_chain/session_blob
  句柄 i63 全比；hello ja3/ja3_string/ja4
  句柄 i63 全比、cap i64 符号（正 huge
  钳 max_int）。read/write/close 段71
  共路已 i63，未改。buffer 三名+supported
  已守卫（probe 31 形三端一致），未改。
  interp 期望未达 before6 形即 connect
  host len bit63/256、port bit63、
  profile len bit63/bit63+19/plus32。
- lib/emit_asm.ml：未改。ASM shaped 守卫
  实测已一致（host 255 帽、profile len
  全域、start fd 域+getsockopt 段71
  mode4 共守卫、hello 坏句柄不清 slot）。
- lib/emit_c.ml：镜像 11 名（旧 weak
  stub 哨兵全形静默 bad），connect/
  start_tls 按 interp 序校验 out/host
  （255 帽）/profile（1MiB 帽，空或
  JSON 对象形校验，深层描述符故障为
  残差）/port 或 fd 域，start_tls 另
  getsockopt 校验坏 fd -22 不关 fd
  （Windows 路径返 -22，未验）；守卫
  通过返 -5（无拨号/握手，活路残差）。
  read/write 清 out slot 返 -22（本侧
  无活 session）；close 仅 h=0 返 0
  余 -22；negotiated/peer/session_blob
  清 slot 返 -22；hello 返 -22 且不清
  out slot（interp/ASM 一致旧义，probe
  期望据实测定版 777/-1 保留）。weak
  stub 名单 179→168。
- test/test_sci.ml：of1 pin 10 名+asm
  guard text 净增 11；hybrid stub exit
  例名核正（shaped_connect 已镜像，改
  http2_supported 仍 weak stub 哨兵）；
  residual7 stub 计数注释 179→168。

## 读数

- probe（204 形×三端同源码，期望 rc+ok/
  bad，脚本 .tmp/of1/probe.py 不入仓，
  静默=同 rc 异 stdout）：before match31/
  fork173/静默173，after match204/fork0/
  段内静默0，interp 期望未达 before6/
  after0。证据
  known-fork-registry-of1-evidence-
  20261226.jsonl 408 行（before204+
  after204）md5
  b346cffb60999ba4a34cd86a99e1aa28。
  形构成：connect29、start21、read/
  write 各16 共32、close11、negotiated/
  peer/session 各13 共39、hello 三名
  各14 共42、buffer26、supported4。
  interp≠ASM before6 形（皆 connect
  别名/无帽），余 fork 皆 emit_c stub；
  buffer+supported 31 形 before 已 match。
- pin：of1 10 名（conn_len_bit63plus9、
  conn_prof_len_plus32、start_fd_stdout、
  sr_cross_cfg、sw_bad_bit63、
  sclose_cross_buf、neg_cross_buf、
  peer_bad_bit63、blob_cross_cfg、
  ja3_preset）+asm guard text，pin-only
  gate 1692-1702 先跑 11 ok，suite A4
  段日志内 11 名全 ok。净增 11 名。
- suite：**分段定版** 2247/0/0，非 full
  一次定版，如实披露。分段口径同第71段
  （A=main 首段 33 个调用、B=31 个、
  尾=3 个，67 个 main 调用恰覆盖一次；
  stdin </dev/null），A 段临时计数门控
  （.tmp/oc1/gate.py 不入仓）四段
  1-450/451-900/901-1350/1351-末：
  450/0/0+450/0/0+450/0/0+458/0/0=
  A 1808/0/0（suite-a1of4..a4of4.log
  631/631/631/639 行 md5 9d453a81/
  1ffaca1d/234c347d/581fc4de，A1-A3
  与 oe1 逐字节同，A4 含 of1 pin
  11 名全 ok；A1 首跑 449/1 hybrid
  stub exit 例名旧，42d5c66 核正后
  定版 450/0；首跑 /tmp 满清自己
  scratch 后重跑）；B 426/0/0（suite-b.log
  428 行 md5 c6cf2b7d，与 oe1 逐字节
  同）；尾段 13/0/0（suite-tail.log
  15 行 md5 e8e34230，与 oe1 同）。
  合计 2247/0/0，各段定版 FAIL 行 0。
  基线 2236+净增 11=2247 逐名合。
  full 未跑（10 分钟单次上限内分段
  定版，不冒充 full；门控补丁为临时
  分段手段，未入仓，test_sci.ml 已
  还原 tracked 干净）。
- 登记表：KF-NBR-01 gaps[2] 核正+
  last_seen 更新，entries/candidates/
  tombstones 23/0/18 不变（不退役：
  null-OOB/累积帽仍在），change_log
  111→112（末条 of1-std-tls-shaped-
  guard，96457，type 改），layers
  A24/B12/C5 不变，registry_sha256
  ca50718a89a28bb6c634fea36427c9c7e
  b711268caeee4d537e522c244b1ad34。
  validate（--probes known-fork-
  registry-negative-probes.json）
  violations []、check-view diffs []、
  gate --expect 23,0,18 --untested 0
  ok；harness S6/T6/U6 全 PASS（证据
  行 73/96/138；锚同步 change_log112/
  末条 96457；segment1/2/3 证据文件
  已还原未入仓）。
- 478 全扫**已跑**：同 oe1 口径
  corpus.json 475 + examples 3，interp
  run 对 build-c+cc，单例 5s、4 并发，
  90.9s match330/mismatch0/
  emit_reject115/match_stub17/
  stub_surface6/timeout10，静默0；
  consumer 判定 mismatch 面全 0、
  timeout 面登记等价10/未解释0。与
  oe1 定版差 match+1/match_stub-1
  （shaped 语料例 stub 转 match），余
  逐项同（首跑 match329/timeout14/
  未解释4、次跑 match330/timeout10/
  未解释1 rsakeygen 抖动，三跑定版
  未解释0）。
  证据 known-fork-registry-corpus478-
  of1-evidence-20261226.jsonl.gz 入仓
  （478 行，gz 848,032 字节 md5
  591607172a36a047d92faa2992cee957，
  解压 214,094,227 字节 md5
  4f4deaee337eb4e47f254caf2952dab7）；
  原始 sweep.jsonl 在 .tmp/of1/
  corpus478/（scratch 保留未清）。
- 性能：守卫常数次比较+i63/帽/对象形
  首尾字节校验，正常路径零额外分配
  （emit_c 无新侧表）；ASM 未改。无新锁。

## 未验/残差/待裁明列

- 活握手/session 真路形未动：connect/
  start_tls 活路（emit_c 守卫通过返
  -5，interp/ASM 真拨号握手）、read/
  write/close 活 session、negotiated/
  peer_cert_chain 活形、hello ja3/
  ja3_string/ja4 活形、session_blob
  活形（interp 恒 -1，emit_c 守卫形
  -22）。
- emit_c profile 深层描述符故障未做：
  空或 JSON 对象形以外校验（未知
  preset、grease、版本界、ca/cert
  组合等）emit_c 守卫通过返 -5，
  interp/ASM 返 -22/-1，登记残差。
- emit_c P-384 key parse-fail -5
  （段70 登记残差）未动。Windows
  emit_c start_tls 路径返 -22 未验。
  suite full 未跑（分段定版如上披露）。
  wild 非 null 指针属一般 null-OOB
  登记类，未动。abort 面未动。
  bcrypt/rsa sign-verify-oaep/
  ed25519-ecdsa sign-verify 规格面
  维持登记。
