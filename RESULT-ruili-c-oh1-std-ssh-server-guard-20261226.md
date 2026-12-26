# RESULT ruili-c KF-NBR-01 sa_std_ssh server 守卫面 9 名（2026-12-26）

依据 muse relay 96743「入账段73 f24fc975
suite2258分段。段74自选下一守卫面真修复
继续，held不动。」面界已定并报 muse
96846：段73 RESULT 明留残差 sa_std_ssh
server 守卫面。盘上 dispatch 核正实为
9 名（server_listen/server_accept/
server_auth_next/server_auth_accept/
server_auth_deny/server_bind_close/
server_channel_accept/server_channel_exec/
server_session_close，均 sa_std_ssh_
前缀），段73 RESULT 称 10 名为计数误，
面界按盘上 9 名，不扩大。基线
f24fc975160593b8ff1ef90fdc2082362ae24a64
（第七十三段头，suite2258/0/0 分段定版，
登记 23/0/18 change_log113，478 match341/
mismatch0/timeout10 静默0 未解释0），分支
ruili-c-panic-residual-design，工作区
~/workspace/ocaml-sci-panic-residual-design。
开工现读 HEAD/分支/tracked 与基线一致；
untracked 为既有 scratch，未删未入仓。
不推送、不发 relay、不改水位/memory（完工
后 watch 核推回读汇报 muse）；不碰 held 项
（residual11/21/24/25、inventory166/169、
resweep99、ococ hello、27、SAB）；残差
挂账不动，不扩大到 ssh server 簇以外新面
（活 server 路形明列于下，未动）。

**结论：自选最弱面第七十四段实施闭合，段内
静默错值 0，闸过。** 选 ssh server 簇：
emit_c 九名旧 weak stub 哨兵全形 fork、
ASM accept/bind_close 非零无效句柄在
magic 比较前野指针解引用 segfault
15 形、interp listen port 全64域与
ASM/C u32 截断分叉 3 形，probe
before116 形 match0/fork116/静默101 →
after116 形 match116/fork0/段内静默0；
pin 10 名+asm guard text 净增 11；
suite 2269/0/0 分段定版；登记 23/0/18
不变、change_log114；478 全扫
match343/mismatch0/timeout10 静默0，
mismatch 未解释0、timeout 未解释0
（match_stub 6→5、stub_surface 6→5，
ssh server 语料例各 1 例转 match）。

选型：段73 闭合 ssh client 簇后，server
9 名为其明留残差且实测有 segfault 级
真缺口，故取整簇收口。本段只收守卫形：
无效/别名/错型句柄、listen addr/hostkey
len 65536 帽、port u32 域、null out、
null addr/hostkey、close 后再用、
cross-family 句柄等三端一致；listen
守卫通过形以返 6（hostkey 不可读形）
为界（emit_c 守卫后返 6，同历段口径），
活绑定/accept/握手/auth/channel 真 IO
为活路残差，未动。

## 提交链

| 序 | 提交 | 内容 |
|---|---|---|
| 基线 | f24fc97 | 第七十三段头 |
| probe | 0f5b154 | 证据 before 116 形 match0/fork116/静默101，interp 期望未达3，ASM segfault15 |
| 实施+证据 after | ee49717 | ASM heap-range 守卫2处、interp port/句柄、emit_c 镜像 9 名；after116 match116/fork0/静默0 |
| pin | 77e149a | oh1 pin 10 名+asm guard text |
| pin 核正 | 759b3d8 | og1 asm guard text lea 计数 10→12（accept/bind_close 守卫连带） |
| 登记+语料 | 10c7a06 | gaps 核正、TMO-06/07/08 前缀核正、change_log114、harness 锚、478 证据 gz |
| 收尾 | 本 RESULT 提交 | 只加本文件 |

## 实施面

- lib/emit_asm.ml：server accept/bind_close
  句柄为 heap struct 指针，旧入口
  `test/jz; cmp qword [reg],magic` 对非零
  野句柄（neg/huge62/bit63/unk/plus32/
  cross bit63flip/plus32、bind_close
  double-unk）直接解引用 segfault
  （15 形）。2 处 magic cmp 前加
  heap-range 守卫 [sa_heap,
  sa_heap+1090500848]（lea/cmp/jb/ja
  跳原 handle 标签，rax/rcx 草稿寄存器，
  核毕无活值被覆），野句柄返 2 不解
  引用。余七名 ASM 守卫实测已一致
  （auth_next 组经段73 共享
  .Lssh_srv_valid heap-range 守卫、
  listen addr/hostkey len 65536 帽与
  port u32 域、channel_accept out
  先查清 slot），未改。
- lib/interp.ml：server_listen port 按
  声明面 u32 截断后域 [0,65535]（ASM/
  emit_c C 原型同截断，旧全64域拒
  plus32/bit63/huge62 别名形，期望
  未达 before 3 形即此）；server 句柄
  i63 全比 4 处（accept/channel_accept/
  bind_close/auth_next 组，neg/bit63
  →-1 查无，旧 Int64.to_int 截断
  bit63 别名活句柄）。listen 其余
  守卫序（out 先清 slot、hostkey
  null、addr/hostkey len 65536 帽、
  null addr len>0）已一致，未改。
- lib/emit_c.ml：镜像 9 名（旧 weak
  stub 哨兵全形静默 bad），listen 按
  interp 序校验 out（清 slot）/
  hostkey/addr+hostkey len 65536 帽/
  port（u32 域）/null addr，守卫
  通过返 6（无活绑定，活路残差）；
  accept/channel_accept out 先查
  （null 返1，余清 slot）后句柄返 2；
  余六名返 2 且不清任何 out slot
  （interp/ASM 句柄先查、本侧无活
  session，probe 期望据实测定版
  777/888 保留）。weak stub 名单
  154→145。
- test/test_sci.ml：oh1 pin 10 名+asm
  guard text 净增 11；og1 asm guard
  text lea 计数 10→12 核正（本段
  accept/bind_close 两处守卫连带，
  og1 程序发码 12 处/oh1 程序 11 处）。

## 读数

- probe（116 形×三端同源码，期望 rc+ok/
  bad，脚本 .tmp/oh1/probe.py 不入仓，
  静默=同 rc 异 stdout）：before match0/
  fork116/静默101，after match116/fork0/
  段内静默0，interp 期望未达 before3/
  after0。证据
  known-fork-registry-oh1-evidence-
  20261226.jsonl 232 行（before116+
  after116）md5
  ce1815fc0ce7b34a65debf48745a36dd。
  形构成：listen27、accept12、
  channel_accept12、auth_next12、
  bind_close11、channel_exec11、
  session_close11、auth_accept10、
  auth_deny10。interp≠ASM before
  18 形（15 ASM segfault+3 listen
  port 域），余 fork 皆 emit_c stub。
- pin：oh1 10 名（lis_port_plus32、
  lis_null_addr_len0、acc_bad_unk、
  acc_nullout_bad、chacc_cross_cfg、
  bclose_bad_neg、anext_nulls_bad、
  aacc_cross_bit63flip、chexec_nulls_bad、
  ssclose_double_unk）+asm guard text
  （heap-range lea 计数 oh1 程序 11），
  pin-only 先跑 10 ok+guard text 计数
  未核正 1 FAIL，759b3d8 核正后 suite
  A4 段日志内 11 名全 ok。净增 11 名。
- suite：**分段定版** 2269/0/0，非 full
  一次定版，如实披露。分段口径同第73段
  （A=main 首段 33 个调用、B=31 个、
  尾=3 个，67 个 main 调用恰覆盖一次；
  stdin </dev/null），A 段临时计数门控
  （.tmp/oc1/gate.py 不入仓）四段
  1-450/451-900/901-1350/1351-末：
  450/0/0+450/0/0+450/0/0+480/0/0=
  A 1830/0/0（suite-a1of4..a4of4.log
  631/631/631/661 行 md5 9d453a81/
  1ffaca1d/234c347d/1f592d63，A1-A3
  与 og1 逐字节同，A4 含 oh1 pin
  11 名全 ok）；B 426/0/0（suite-b.log
  428 行 md5 c6cf2b7d，与 og1 逐字节
  同）；尾段 13/0/0（suite-tail.log
  15 行 md5 e8e34230，与 og1 同）。
  合计 2269/0/0，各段定版 FAIL 行 0。
  基线 2258+净增 11=2269 逐名合。
  full 未跑（10 分钟单次上限内分段
  定版，不冒充 full；门控补丁为临时
  分段手段，未入仓，test_sci.ml 已
  还原 tracked 干净）。
- 登记表：KF-NBR-01 gaps[2] 核正+
  last_seen 更新，KF-TMO-06/07/08
  timeout 形 emit_c stderr 前缀核正
  （server 九名镜像后去 weak-stub
  诊断行、stderr 空，timeout 形本身
  不变：双端 timeout/stdout 空），
  entries/candidates/tombstones
  23/0/18 不变（不退役：null-OOB/
  累积帽仍在），change_log 113→114
  （末条 oh1-std-ssh-server-guard，
  96743，type 改），layers A24/B12/C5
  不变，registry_sha256
  6697347c52c74b483763789f2f826472c
  ff1e5f5a8e7229ce1eba74a0277dc4e。
  validate（--probes known-fork-
  registry-negative-probes.json）
  violations []、check-view diffs []、
  gate --expect 23,0,18 --untested 0
  ok；harness S6/T6/U6 全 PASS（证据
  行 73/104/138；锚同步 change_log114/
  末条 96743；segment1/2/3 证据文件
  已还原未入仓）。
- 478 全扫**已跑**：同 og1 口径
  corpus.json 475 + examples 3，interp
  run 对 build-c+cc，单例 5s、4 并发，
  94.2s match343/mismatch0/
  emit_reject115/match_stub5/
  stub_surface5/timeout10，静默0；
  consumer 判定 mismatch 面全 0、
  timeout 面登记等价10/未解释0
  （TMO-06/07/08 前缀核正后复判；
  核正前未解释3 即此三例形变）。
  与 og1 定版差 match+2/match_stub-1/
  stub_surface-1（server 语料例
  d5811000a8 match_stub→match、
  probe4_src 6179d734a5 stub_surface
  →match），余逐项同（首跑 match342/
  timeout11/未解释4，含 29755ec96b
  interp 超时抖动；二跑 match343/
  timeout10/未解释3，三跑定版同
  二跑）。证据 known-fork-registry-
  corpus478-oh1-evidence-20261226.
  jsonl.gz 入仓（478 行，gz 15,849
  字节 md5 eb71098eb3d042f35afce2e88
  2bf6e2c，解压 154,225 字节 md5
  8841fa9f82b4d9ffd13671ce50b55e70；
  较 og1 证据大减因三例 server
  timeout 的 weak-stub 诊断刷屏
  stderr 随镜像消失）；原始 sweep 在
  .tmp/oh1/corpus478/（scratch 保留
  未清）。
- 性能：守卫常数次比较（ASM 每入口
  +6 条 range 指令，正常路径零额外
  分配；emit_c 无新侧表）。无新锁。

## 未验/残差/待裁明列

- 活路真形未动：server_listen 活绑定
  （emit_c 守卫通过返 6）、server_accept/
  channel_accept 活连接、auth_next/
  auth_accept/auth_deny/channel_exec/
  session_close 活 session、
  bind_close 活 bind（emit_c 恒返 2）。
  ssh client/server 两簇守卫面至此
  收口，余活路形随活路残差登记。
- suite full 未跑（分段定版如上披露）。
  wild 非 null 指针/heap 内伪造 magic
  属一般 null-OOB 登记类，未动。
  abort 面未动。bcrypt/rsa
  sign-verify-oaep/ed25519-ecdsa
  sign-verify 规格面维持登记。
