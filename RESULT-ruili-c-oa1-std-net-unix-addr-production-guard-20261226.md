# RESULT ruili-c KF-NBR-01 sa_std_net unix addr 生产 2 名 + sockaddr abstract kind 守卫（2026-12-26）

依据 muse relay 95552「段66入账。段67自选
开工，先报面界。」面界已报 muse（95556）：
sa_std_net unix addr 生产面 + stream cred/
mark 6 名；probe 实证 stream passcred/mark/
peer_cred 4 名 50 形全 match 已守卫同形，
面界收缩为 addr 生产 2 名 + sockaddr
abstract kind，不重复施工。基线
2c35f43994c526d39e490e32b36f2ece00155ff1
（第六十六段头，suite2185/0/0 分段定版，
登记 23/0/18 change_log106，478 match328/
mismatch0/timeout10 静默0 未解释0），分支
ruili-c-panic-residual-design，工作区
~/workspace/ocaml-sci-panic-residual-design。
原 worker 中途被取消，主体 6 提交已落盘；
收尾现读 HEAD aa570e0/分支/未提交 diff
（登记草稿 2 文件）与交接一致后实跑定版，
未照抄未验数字。untracked 为既有 scratch，
未删未入仓。不推送、不发 relay、不改水位/
memory（完工后 watch 核推回读汇报 muse）；
不碰 held 项（residual11/21/24/25、
inventory166/169、resweep99、ococ hello、
27、SAB）；残差挂账不动，不扩大到本簇
以外新面（abort 面等明列于下，未动）。

**结论：自选最弱面第六十七段实施闭合，段内
静默错值 0，闸过。** 选 KF-NBR-01 gaps[2]
null-OOB 邻簇 sa_std_net unix addr 生产面
2 名（addr_from_pathname/
addr_from_abstract_name）+ sockaddr 生产
abstract kind。ASM plen i63、null ptr/out
形、1MiB 帽、变长 addr blk + .Lnua_blk
变长 magic；emit_c null out 响亮 + 1MiB
帽 + stage + 空 abstract kind1；interp
核正零改。probe before139 形 match94/
fork45/静默18 → after139 形 match139/
fork0/段内静默0；pin 10 名；suite 2195/0/0
分段定版；登记 23/0/18 不变、change_log107；
478 全扫 match328/mismatch0/timeout10
静默0，mismatch 未解释0、timeout 未解释0。

选型：段64 闭合 plain addr 读面 7 名时明留
残差 from_* 生产面 len neg/huge/null 形，
段65/66 闭合 listener/stream/datagram
句柄面后该残差为 unix 簇最后明列面；ASM
旧 raw len 存 blk、4000 字节拷贝帽截断
（len 报全长、path_ptr 截断静默）、null
ptr/null out 裸解引用 SIGSEGV，emit_c 旧
null out 静默、无界 memcpy（maxint len
SIGSEGV）、sockaddr 空 abstract 归 kind0
（path_ptr null、reuse 挂），probe 实测
fork45/静默18，故取整簇收口。stream
passcred/mark/peer_cred 50 形 probe 全
match（段65 侧表 + peer_cred 进程 ids
已同形），面界收缩不施工，只留证据。

## 提交链

| 序 | 提交 | 内容 |
|---|---|---|
| 基线 | 2c35f43 | 第六十六段头 |
| probe | 1a14753 | 证据 before 139 形 match94/fork45/静默18，stream 50 形全 match |
| 实施 | 74f4494 | ASM/emit_c addr 生产 2 名 + sockaddr abstract kind：i63 plen、null ptr/out、1MiB 帽、变长 blk、空 abstract kind1 |
| 实施修正 | b97a7a7 | .Lnua_blk remaining 按变长 magic 偏移校验（len4001 blk 4048，非平 4096） |
| 证据 after | 15caed3 | after 139 形 match139/fork0/段内静默0 |
| pin | cc535a3 | oa1 pin 10 名 + ny1/nz1 loud、bb1/nx1 asm 文本锁计数 |
| pin 修正 | aa570e0 | pin 空 abstract bind 换生产 pin（singleton 跨 try4 三端存续） |
| 登记+语料 | 4b99f20 | gaps 核正、change_log107、harness 锚、478 证据 gz |
| 收尾 | 本 RESULT 提交 | 只加本文件 |

## 实施面

- lib/emit_asm.ml：addr_from_pathname/
  addr_from_abstract_name plen i63（neg/
  huge62 归空、bit63 空，旧 raw len 存 blk
  +4000 拷贝截断）、null ptr 正 len 返 6
  （旧 SIGSEGV）、null out 响亮 store（旧
  裸 [rdx] SIGSEGV）、len>1MiB 帽；addr
  blk 变长（len>4000 时 align16(len+32)、
  magic 在尾 + 全拷贝，旧 4000 帽截断 len
  报全长）；.Lnua_blk 变长 magic 校验
  （len 界 1MiB + magic 在剩余 heap 内，
  remaining 按 magic 偏移非平 4096，
  b97a7a7 修正 len4001 blk 4048 形）、
  free 变长墓碑。
- lib/emit_c.ml：null out 响亮（旧 if(out)
  静默）、1MiB 帽（旧无界 memcpy、maxint
  len SIGSEGV）、stage slack 零填充；
  sockaddr 生产空 abstract（plen1 仅前导
  NUL）改 kind1 len1（同 interp ADDR_UNIX
  前导 NUL/ASM，旧 kind0、path_ptr null、
  reuse 挂）。
- lib/interp.ml：核正零改（i63 plen、null
  ptr/out 形、空 abstract kind1 本已同形，
  期望口径镜像之）。
- test/test_sci.ml：oa1 pin 10 名净增；
  ny1/nz1 asm 文本锁 loud 计数 24→26/
  20→22、bb1 cmp rcx,4096 计数 3→2、nx1
  magic 常量计数 2→3（cc535a3）；pin 空
  abstract bind 首跑跨 try4 三端存续
  （singleton 不释放、后两端 EADDRINUSE），
  换生产 pin（aa570e0）。

## 读数

- probe（139 形×三端同源码，期望 rc+ok/
  bad，null out 响亮形 rc1+store 错误行，
  脚本 .tmp/oa1/probe.py 不入仓，静默=
  同 rc 异 stdout）：before match94/fork45/
  静默18，after match139/fork0/段内静默0，
  interp 期望未达0（before/after 皆0）。
  证据 known-fork-registry-oa1-evidence-
  20261226.jsonl 278 行（before139+
  after139）md5
  069c16d7cf4e5e94adf376e8f8f4aa75。
  形构成：pc22、mark12、cred16（stream
  50 形全 match，面界收缩证据）、path31、
  abs30、sa28。fork45 构成：path19/
  abs19/sa7，ASM 偏离38、emit_c 偏离17、
  interp 期望未达0。
- pin：oa1 10 名（path_neg、abs_huge62、
  path_nullptr_len5、path_maxint_len、
  abs_len4001、path_len5000、
  path_len1048576、abs_trailing_nul、
  pc_shared_datagram、asm guard text），
  suite A 段日志内 10 名全 ok。净增 10 名。
- suite：**分段定版** 2195/0/0，非 full
  一次定版，如实披露。分段口径同第66段
  （A=main 首段 emit_c 至 dtls sigalg512
  33 个调用、B=types 至 mtls 31 个、尾=
  tls01_pins+mlkem+tls_shaped 3 个，67 个
  main 调用恰覆盖一次；stdin </dev/null）：
  A 1756/0/0（.tmp/oa1/suite-a.log 1937 行
  md5 1974141d5e9997891a12db3e1e47692b，
  含 oa1 pin 10 名；A 首跑因 /tmp tmpfs
  512M 被历段 test scratch 占满 ENOSPC
  中断，清理旧 ocaml_sci_c_*/asm_ scratch
  后重跑定版，非守卫面）；B 426/0/0
  （suite-b.log 428 行 md5
  c6cf2b7d02eca91bd683cda623a3e3d2，与
  nz1 逐字节同）；尾段 13/0/0
  （suite-tail.log 15 行 md5
  e8e342306cadafd7dacf95317498c98f，与
  nz1 同）。合计 2195/0/0，三段定版 FAIL
  行 0。基线 2185+净增 10=2195 逐名合。
  full 未跑（10 分钟单次上限内分段定版，
  不冒充 full）。
- 登记表：KF-NBR-01 gaps[2] 核正+
  last_seen 更新，entries/candidates/
  tombstones 23/0/18 不变（不退役：
  null-OOB/累积帽仍在），change_log
  106→107（末条 oa1-std-net-unix-addr-
  production-guard，95552，type 改），
  layers A24/B12/C5 不变，registry_sha256
  131e71635d8d387588a6afb93a5e5950b9b1f690
  930f9e60a47031662d4c186f。validate
  （--probes known-fork-registry-negative-
  probes.json）violations []、check-view
  diffs []、gate --expect 23,0,18
  --untested 0 ok；harness S6/T6/U6 全
  PASS（证据行 73/104/138；锚同步
  change_log107/末条 95552；segment1/2/3
  证据文件已还原未入仓）。
- 478 全扫**已跑**：同 nz1 口径
  corpus.json 475 + examples 3，interp run
  对 build-c+cc，单例 5s、4 并发，92.1s
  match328/mismatch0/emit_reject115/
  match_stub18/stub_surface7/timeout10，
  静默0；consumer 判定 mismatch 面全 0、
  timeout 面登记等价10/未解释0。counts 与
  nz1 定版逐项同（前 worker 首跑
  match326/timeout12/未解释3、收尾次跑
  327/11/未解释1、三跑 counts 同但
  rsakeygen timeout 判未解释1 抖动，
  第四跑定版未解释0）。
  证据 known-fork-registry-corpus478-oa1-
  evidence-20261226.jsonl.gz 入仓（478 行，
  gz 819,583 字节 md5
  17e2bb87d91f363da8f807067c3ffc7e，解压
  206,686,040 字节 md5
  cd16aacdec19d1e948e68ef2fe736597）；
  原始 sweep.jsonl 在 .tmp/oa1/corpus478/
  （scratch 保留未清）。
- 性能：守卫常数次比较+i63/帽校验，
  正常路径（len≤4000）blk 尺寸不变、零
  额外分配；len>4000 变长 blk 一次分配
  全拷贝（旧截断拷贝），无新锁、无新 BSS。

## 未验/残差/待裁明列

- addr len>1MiB 帽回声差（累积帽）、
  over-alloc slack ASM 邻块读、wild 非
  null out/ptr 指针属一般 null-OOB 登记
  类，未动。abort 面未动。bcrypt/rsa
  sign-verify-oaep/ed25519-ecdsa
  sign-verify 规格面维持登记。
- 变长 blk free 后 heap 复用形、len 恰
  1MiB 邻块 magic 边界形未逐形核（probe
  取 len1048576 活形与超帽形）。Windows
  emit_c 路径未验。sockaddr abstract
  尾随/内嵌 NUL 全形已 probe（sa28 形），
  非 unix family sockaddr 生产面沿段66
  family 校验未再逐形核。
