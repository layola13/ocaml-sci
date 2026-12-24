# RESULT ruili-c KF-NBR-01 sa_std_ws 帧面守卫（2026-12-24）

依据 muse relay 90878「35段64f21c4登记suite1875。
36段自选续。」，基线
64f21c4ab403b070810ab86d763c46c80dd374cb
（第三十五段头，suite1875/0/0，登记
23/0/18 change_log75，478 match328/
mismatch0/timeout10 静默0），分支
ruili-c-panic-residual-design，工作区
~/workspace/ocaml-sci-panic-residual-design。
开工现读 HEAD/分支与基线一致、tracked 干净
（既有 untracked scratch 不入仓不删）。
不推送、不发 relay、不改水位/memory（完工后
watch 核推回读汇报 muse）；不碰 held 项
（residual11/21/24/25、inventory166/169、
resweep99、ococ hello、27、SAB）；残差挂账
不动（含 cookie jar14 名、multipart/
compress panic101 明细文 fork、fmt bytes
null 正 len 等已列残差），不扩大到
sa_std_ws 帧面 5 名以外新面（ws client/
server 网络面未动）。

**结论：自选最弱面第三十六段实施闭合，段内
静默错值 0，闸过。** 选 KF-NBR-01 gaps[2]
null-OOB 邻簇 sa_std_ws 纯帧面全 5 名
（accept_key、frame_parse、unmask、
frame_build、frame_build_unmasked）。
方向以 interp 为准：len/cap i63 归一
（Int64.to_int 截断，huge62 归负、bit63
归 0），负 len 作空串/返家族码，超
DATA_MAX（1073741824）返家族码
（accept/build/unmask 1、parse 9），cap
负/huge62/bit63 截断返 9，olen 先清零且
null olen 响亮 store to non-pointer
（mem_store 在 try 外），cap 判定先于
key/payload 读取，null out 跳拷贝仍报
olen（mem_copy_in no-op），null mask 在
build 作 unmasked，parse null 槽先行
store 后返 9、null mask 槽跳过，alias
按快照读（mask 栈快照、payload/key
快照）。旧分叉：emit_c accept_key 与
frame_build 双名弱 stub 返 -1 带 stderr
注（正常形即静默错），parse/unmask
len 未 i63（bit63 unmask 返 1）、parse
null mask 槽返 9；ASM frame_parse
fin/opcode 槽互换（rcx/rdx 写反，fin=
opcode 时不可见）且 dlen 无符号（负/
huge62/bit63/超帽越界解析静默错槽、
null data 返 1、null 槽静默跳过返 0），
unmask/build/accept len/cap 无符号（负
len SIGSEGV、负 cap 写穿、null olen
返 1、mask/payload 别名 dest 时读已
覆盖字节）。probe 108 形 before
match25/fork83/静默75 → after
match108/fork0/段内静默0；pin 10 名；
full suite 1885/0/0；登记 23/0/18 不变、
change_log76；478 全扫复跑定版
match328/mismatch0/timeout10 静默0，
mismatch 未解释0、timeout 未解释0（首跑
时序边缘 2 例，见读数）。

选型：登记表 gaps[2] 已闭合面为
url_parse/compress/multipart/cookie 值层/
json/yaml/toml/regex/deno/io/buffer/
modstate/sync/chan/growvec/idmap/env/
bytes_buffer/global/fmt/net-addr/DER/
crypto/string/str/mem 等簇；任务明列
残差子簇均不碰。sa_std_ws 帧面为尚未
覆盖的 len/cap/null 槽/alias 同构邻簇
（纯帧编解码+accept 哈希，无网络/文件
副作用），且 emit_c 三名弱 stub、ASM
fin/op 槽互换为正常形即错的最弱面，
probe 实测 fork83/静默75，故取整簇
收口。

## 提交链

| 序 | 提交 | 内容 |
|---|---|---|
| 基线 | 64f21c4 | 第三十五段头 |
| probe | 657e1d4 | 证据 before，108 形 match25/fork83/静默75 |
| 实施 | 3a72ef1 | emit_c 真实现+ASM 守卫，after 108/108 段内静默0 |
| pin | fad9e56 | ws1 pin 10 名 |
| 登记+语料 | ac91160 | gaps 核正、change_log76、harness 锚、478 证据 gz |
| 收尾 | 本 RESULT 提交 | 只加本文件 |

## 实施面

- lib/emit_c.ml：新增 sa_cx_ws_accept_key
  （流式 SHA1+base64，olen 响亮/先清零、
  cap<28 返 9 先于 key 读、klen i63、
  null out 跳拷贝报 28）与
  sa_cx_ws_frame_build（双名共用，plen/
  cap i63、null mask 作 unmasked、null
  out 跳拷贝报 olen、payload/mask 快照
  后组帧）；三名入 core/core2 名单与
  dispatch；parse dlen i63、null mask 槽
  跳过；unmask plen i63、mask 栈快照。
- lib/emit_asm.ml：parse fin/opcode 槽序
  修正、dlen i63 非正/超帽/null data
  返 9 槽不动、len127 raw>100000000
  返 9、null fin..consumed 槽先行 store
  后返 9、null mask 跳过；unmask plen
  i63（负/超帽返 1、bit63 为 0）、null
  mask 返 1、mask 栈快照；build 双名
  null olen 响亮、plen/cap i63、null out
  跳拷贝报 olen、mask 栈快照、out 与
  payload 重叠时 heap 快照 payload；
  accept null olen 响亮、cap i63 判定
  先于 key、klen i63 非正作空 key、null
  out 跳拷贝报 28；共享 .Lws_loud_store。
- lib/interp.ml：未动（方向真值全在
  interp）。

## 读数

- probe（108 形×三端同源码，期望 rc+
  ok/bad+槽/字节打印，脚本 .tmp/ws1/
  probe.py 不入仓，静默=同 rc 异 stdout，
  单形 8s 上限、stdout 8192 字节限流
  捕获）：before match25/fork83/静默75
  ——accept 22 形全 fork（emit_c 弱 stub，
  ASM cap/klen 无符号、null key/out/olen
  序错，klen 负 SIGSEGV），parse 34 形
  fork 19（ASM fin/op 槽互换 7 形、dlen
  无符号/null data/null 槽 11 形、emit_c
  null mask 槽 1 形），unmask 17 形 fork
  8（ASM plen 无符号 SIGSEGV 3 形、null
  payload len0、alias mask 2 形，emit_c
  bit63/alias mask），build 双名 35 形
  全 fork（emit_c 弱 stub，ASM cap/plen
  无符号、null out/olen、alias out/mask）。
  interp 105 形 ok、3 形 null olen 响亮
  rc1。期望修正：alias olen=payload 时
  olen 清零先覆盖 payload 头 8 字节，
  修正后重跑 before 定版。after
  match108/fork0/段内静默0。证据
  known-fork-registry-ws1-evidence-
  20261224.jsonl 216 行（before108+
  after108，stdout/stderr 截 512）md5
  3be322de286f9d727328fe6dee8535d4。
- pin：ws1 10 名（acc klen neg、acc cap
  neg、parse fin0 op swap、parse dlen
  neg、parse null fin、unmask len bit63、
  unmask alias mask、build cap neg、build
  alias out payload、ASM 守卫文本锁），
  suite 日志内 10 名全 ok。净增 10 名。
- full suite：1885/0/0，复跑定版
  9m50.7s（10 分钟单次上限内），日志
  .tmp/ws1/suite4.log 2066 行 md5
  562ab4bb46f5314df791c08696004456，尾行
  原文 `1885 passed; 0 failed;
  0 skipped`，rc0，FAIL 逐名 0，ws1 10
  名全 ok。基线 1875+净增 10=1885 逐名
  合。如实披露：首跑 590s 超时于 tls
  server sigalg（2030 行、FAIL0、ws1
  10/10 已 ok），二跑被 runtime 重启
  中断（1256 行、FAIL0），三跑 590s
  超时于 tls01 倒数第二名（2055 行、
  FAIL0），四跑定版。TMPDIR 落
  .tmp/ws1/tmp、stdin /dev/null。
- 登记表：KF-NBR-01 gaps[2] 核正+
  last_seen 更新，entries/candidates/
  tombstones 23/0/18 不变（不退役：
  null-OOB/累积帽仍在），change_log
  75→76（末条 ws1-ws-frame-guard，
  90878，type 改），layers A24/B12/C5
  不变，registry_sha256（视图登记）
  4e2e025697a395fbcf913366c27f6419fbcd84d
  91489869fa4753d4529a335a9。validate
  （--probes known-fork-registry-
  negative-probes.json）violations []、
  check-view diffs []、gate --expect
  23,0,18 --untested 0 ok；harness
  S6/T6/U6 全 PASS（证据行 73/104/138；
  锚同步 change_log76/末条 90878；
  segment1/2/3 证据文件已还原未入仓）。
- 478 全扫**已跑**：同 ur1 口径
  corpus.json 475（md5 41a2200a…）+
  examples 3，interp run 对 build-c+cc，
  单例 5s、4 并发。首跑 99.9s match326/
  mismatch0/emit_reject115/match_stub18/
  stub_surface7/timeout12，静默0，timeout
  未解释2 为 29755ec96b 与 f764a0222b
  interp 超时（ur1 定版两例均 match），
  时序边缘非本段面；复跑定版 91.7s
  match328/mismatch0/emit_reject115/
  match_stub18/stub_surface7/timeout10，
  静默0；consumer 判定 mismatch 面全 0、
  timeout 面登记等价10/未解释0，如实
  披露首跑 flaky。与 ur1 全扫 cat/
  interp_rc/interp_out/c_rc/c_out/
  interp_err diff 各 0，c_err diff 3 为
  server_src 弱 stub 文时序形。证据
  known-fork-registry-corpus478-ws1-
  evidence-20261224.jsonl.gz 入仓（11 行，
  gz 760,484 字节 md5
  60b6cce9ec82f236cc277c3dfd33d9ec，解压
  md5 a82452e134e8ff446a3353ed86b08a6c）；
  原始 sweep.jsonl 在 .tmp/ws1/corpus478/
  （scratch 保留未清）。
- 性能：守卫常数次比较；accept 流式
  SHA1 无整串拷贝，build 组帧一次
  malloc，ASM 仅 out 重叠 payload 时多
  一次 plen 字节快照拷贝，无锁。

## 未验/残差/待裁明列

- len 在 DATA_MAX 内但超实际 buffer 的
  sub-cap over-read（interp 界检捕获返
  家族码、ASM/emit_c 越界读）属登记类，
  未动；probe 未含此形。
- wild key/payload/data/out/olen 指针
  （interp present 判定/响亮 store、
  ASM/emit_c 解引用）属一般 null-OOB
  登记类，未动；probe 未含此形。
- ASM heap 累积帽（build alias 快照
  分配超 heap_cap 返 1、accept key 拷贝
  分配失败返 5，interp/emit_c 无帽）
  登记残差类（同累积帽类）；probe 未含
  此形。
- emit_c build 组帧 malloc 失败返 1
  （interp 无此形），仅 total 接近
  DATA_MAX 且内存不足时可达，未验。
- ws client/server 网络面（connect/
  send/recv/accept 等）未覆盖，维持
  现形；本段只收纯帧面 5 名。
- KF-NBR-01 其余邻面维持：一般
  null/OOB SIGSEGV、bcrypt/rsa
  sign-verify-oaep/ed25519-ecdsa
  sign-verify 规格面、heap 累积超帽
  panic107、unicode 40M arena 残差、
  4096 活表帽（modstate/env/idmap/
  chan/sync）、cookie jar14 名子簇、
  RLIMIT_AS 代价，未动。超帽正数
  malloc/realloc fork2 维持登记待裁。
- 待裁维持：40M arena 扩容、calloc
  ASM 面、RSA>2048 客户端
  CertificateVerify ASM 响亮拒、
  KF-TLS-01 连绿销登记阈值 N，未动。
- KF-NBR-04/05 shapes 陈旧、KF-SIG-01
  SIGPIPE 继承分叉维持登记未动。
