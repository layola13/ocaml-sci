# RESULT ruili-c KF-NBR-01 sa_growvec 守卫（2026-12-24）

依据 muse relay 89059「第十九段入账
f864de56 suite1715/0。下一段自选。」基线
f864de56d1718d6e8a117273eb638bb8cef87fac
（第十九段头，suite1715/0/0，登记 23/0/18
change_log59，478 match328/mismatch0/
timeout10/静默0），分支
ruili-c-panic-residual-design，工作区
~/workspace/ocaml-sci-panic-residual-design。
开工现读 HEAD/分支与基线一致、tracked 干净
（既有 untracked scratch 不入仓不删），
磁盘 111G。不推送、不发 relay、不改水位
（完工后 watch 核推回读汇报 muse）；不碰
held 项（residual11/21/24/25、
inventory166/169、resweep99、ococ hello、
27、SAB）；残差挂账不动（一般 null/OOB、
bcrypt/rsa sign-verify-oaep、ed25519/ecdsa
sign-verify 规格面、heap 超帽 panic107、
40M arena、超帽 fork2、calloc、i63 一般形）。
原 worker 超时中断于 pin 提交后，收尾
worker 续跑 pin 单跑/suite/登记/478/RESULT，
未重做 probe/实施/pin。

**结论：自选最弱面第二十段实施闭合，段内
静默错值 0，闸过。** 选 KF-NBR-01 gaps[2]
null-OOB 邻簇 sa_growvec 九名
（new/len/reserved/capacity/is_empty/
data_ptr/push/extend_from_slice/free）。
方向：elem1 new 正常（cap/rsv 公式不变，
负 elem/max 与真溢出仍 panic1216，零
elem/零 max 合法）；null gv len/reserved/
capacity/is_empty/push 响亮
error[Runtime]: sa_growvec_<名>: bad
pointer argument rc1，data_ptr 响亮
load from non-pointer，free 空操作，
extend 空 slice 返 null、null slice 响亮
bad pointer argument；free 后头毒化
rsv=-1：访问/push/data_ptr/二次 free
panic105 null or invalid pointer
dereference，extend 空 slice 仍返 gv；
push 写界 offset=len*elem（elem i63 归一）
须 0<=offset 且 offset+写宽<=rsv，否则
panic1215 growvec push exceeds
reservation（写宽 1/2/4/其余 8，elem0/3/5
界内旧形保留，满 cap 仍 1215 先判）；
extend 非空/负长 panic1216 extend
overflow 旧形保留。旧分叉：elem1 new 在
interp/emit_c 被 i63 溢出判误杀 panic1216
而 ASM 正常、null gv 与 free 后访问
ASM/emit_c SIGSEGV 或静默读旧头、push
写越 reservation interp panic101 对 ASM
SIGSEGV 对 emit_c 静默写。probe 64 形
before match31/fork33/静默3 → after
match63/fork1/段内静默0（fork1 为超帽
残差 p64，登记）；pin 10 名；full suite
1725/0/0；登记 23/0/18 不变、
change_log60；478 全扫 match328/
mismatch0/timeout10 未解释0（flaky
披露见下）。

选型排除（现读登记表 23/0/18 后）：
KF-DIR-05 held 随166；KF-LDN-01/02
writev/sendmsg 待实施批；KF-SIG-01 SIGPIPE
翻向无裁定；KF-NBR-04/05 shapes 陈旧纯证据；
PAN/TMO 登记等价与 flaky 无真推进面；
KF-TLS-01 残差待裁；bcrypt/rsa
sign-verify-oaep/ed25519-ecdsa sign-verify
规格面残差挂账。前段已覆盖 mem_copy/
null helpers/unicode/malloc/sa_str/
sa_string 检索+产出/crypto hash+余簇/
DER/net 地址/sa_fmt/sa_global/
sa_bytes_buffer/sa_env/sa_idmap/sa_idset；
sa_growvec 九名为未覆盖的句柄头 + elem
切片邻簇（PQ7 只修 new 负/超帽、push
满、extend 溢出三点），方向已锁可真
推进；一般 null-OOB 与累积超帽维持登记。

## 提交链

| 序 | 提交 | 内容 |
|---|---|---|
| 基线 | f864de5 | 第十九段头 |
| probe | 2d90c35 | PROBE+证据 before，match31/fork33/静默3（64 形） |
| 实施 | 639bad8 | elem1 误杀修/null 响亮/free 毒化 panic105/push 写界 1215，after 段内静默0，证据补 64 行 |
| pin | 85a7ff0 | gv1 pin 10 名，suite 待跑（原 worker 中断点） |
| 登记+语料 | b982801 | gaps 核正、change_log60、harness 锚、478 证据 gz |
| 收尾 | 本 RESULT 提交 | 只加本文件 |

## 实施面

- lib/interp.ml：new 溢出判改 Int64 比较
  （Int64.max_int/1 的 i63 截断使 elem1
  恒 panic1216）；push 写界守卫（写宽
  1/2/4/其余 8，offset 越 rsv panic1215
  替代 panic101 明细）。
- lib/emit_c.ml：同 elem1 溢出判修、null
  gv 响亮 bad pointer、free 毒化头、
  push 写界 panic1215（旧静默 heap 写）。
- lib/emit_asm.ml：新增 .Lgv_loud/
  .Lgv_panic105 与七条响亮文案，九名
  入口 null 判（jz 响亮）+ rsv=-1 毒化判
  （je panic105），free 写毒化标记，
  push 写界判。

## 读数

- probe（64 形×三端同源码，期望 rc+slot/
  buf 字节，脚本 .tmp/gv1/probe.py 不入仓，
  静默=同 rc 异 stdout，单形 8s 上限）：
  before match31/fork33/静默3——静默3 全为
  elem1 new panic1216 掩盖 extend 文案差
  （p21/p22/p63，修 elem1 后 extend 本体
  文案三端同）；fork 非静默30（elem1 new
  误杀 11、null gv ASM/emit_c SIGSEGV 8、
  free 后/二次 free 读旧头或 SIGSEGV/UAF
  7、push 越界三端三形 3、残差 p64 1）。
  after match63/fork1/段内静默0，fork1 即
  残差 p64（new elem 2^40 max1
  interp/emit_c calloc panic1217 对 ASM
  mmap 懒分配 ok）。证据 known-fork-
  registry-gv1-evidence-20261224.jsonl
  128 行（before64+after64）md5
  896c534a7b439187baad1016a0fa242b。
- pin：gv1 10 名（elem1 new push 截断、
  null free 空操作、elem1 capacity、null
  extend 空返 null、push8 两值 data、push
  elem0 写宽8、extend 空 elem1、free 后
  new、free 后 extend 空、ASM 守卫文本
  锁），收尾抽块单独编译跑 10/10
  （.tmp/gv1/pin_only），suite 日志内
  10 名全 ok（1171-1180 行）。净增 10 名。
  panic/null 响亮形由 probe 三端同文覆盖
  （try4_all 不收 Trap/Runtime 形，循
  前段先例不入 pin）。
- full suite：收尾现跑一跑，日志
  .tmp/gv1/suite-rerun.log 1906 行 md5
  3de7f68f1d5f046cff2f9d7fa79ddbe2，尾行
  原文 `1725 passed; 0 failed; 0 skipped`，
  rc0，587.9s <10 分钟，FAIL 逐名 0。
  基线 1715+净增 10=1725 逐名合。
  TMPDIR 落 .tmp/gv1/tmp。原 worker
  suite.log 同为 1725/0（1906 行），两跑
  一致。
- 登记表：KF-NBR-01 gaps[2] 核正+
  last_seen 更新，entries/candidates/
  tombstones 23/0/18 不变（不退役：
  null-OOB/累积帽仍在），change_log
  59→60（末条 gv1-growvec-guard，
  89059，type 改），layers A24/B12/C5
  不变，registry_sha256（视图登记）
  707729753a7be06f8d1157bd0dcdb19ca6bfc8a0
  91813690865158b90c875951。
  validate（--probes negative-probes）
  violations []、check-view diffs []、
  gate --expect 23,0,18 --untested 0 ok；
  harness S6/T6/U6 全 PASS（证据行 73/
  96/138；锚同步 change_log60/末条
  89059；segment2/3 证据文件已还原未入仓）。
- 478 全扫**已跑**：同 id1 口径
  corpus.json 475（md5 41a2200a…）+
  examples 3，interp run 对 build-c+cc，
  单例 5s、4 并发。定版跑 110.2s
  match328/mismatch0/emit_reject115/
  match_stub18/stub_surface7/timeout10，
  静默0；consumer 判定 mismatch 面全 0、
  timeout 面登记等价10/未解释0。
  timeout 集与 id1 全扫逐名同（10 哈希
  全等）。语料 sa_growvec 文本 0 处，守卫
  不触正常面。flaky 披露：原 worker 一跑
  match326/timeout12，收尾前四跑
  match327/timeout11（多出 9127ab8fd9
  rsaoaep_src 与 29755ec96b 轮换 interp
  timeout，单例复测 1.65s/1.77s rc0，
  5s 上限下并发负载形），第五跑 328/10；
  mismatch/静默各跑恒 0。证据 known-fork-
  registry-corpus478-gv1-evidence-
  20261224.jsonl.gz 入仓（11 行，gz
  390,828 字节 md5
  f20e52ae5b45efae64e75115dd85ec4c，解压
  md5 65aff5869e163e1cf4febe08d3d521bd）；
  原始 sweep.jsonl 在 .tmp/gv1/corpus478/
  （scratch 保留未清）。

## 未验/残差/待裁明列

- 超帽形：new elem 2^40 max1（p64）
  interp/emit_c calloc panic1217 rc193、
  ASM mmap 懒分配 ok rc42，超帽/heap
  残差登记未硬修，待裁。
- null gv wild 非 null 指针：守卫仅 null
  判 + rsv=-1 毒化判，wild 头三端未齐，
  一般 null-OOB/wild ptr 维持登记。
  free 后头被复用/覆写时毒化标记可被
  抹除，未验。
- KF-NBR-01 其余邻面维持：一般
  null/OOB SIGSEGV（含 wild 非 null ptr）、
  bcrypt/rsa sign-verify-oaep/
  ed25519-ecdsa sign-verify 规格面、heap
  累积超帽 panic107、unicode 40M arena
  残差、RLIMIT_AS 代价，未动。超帽正数
  malloc/realloc fork2 维持登记待裁。
- 待裁维持：40M arena 扩容、calloc
  ASM 面、RSA>2048 客户端
  CertificateVerify ASM 响亮拒、
  KF-TLS-01 连绿销登记阈值 N，未动。
- KF-NBR-04/05 shapes 陈旧、KF-SIG-01
  SIGPIPE 继承分叉维持登记未动。
- 478 flaky：timeout 多出 1-2 例轮换
  （见读数），单例正常，未修（非本段面）。
