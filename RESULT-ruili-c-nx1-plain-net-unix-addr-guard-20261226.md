# RESULT ruili-c KF-NBR-01 plain sa_net_unix_addr 7 名守卫（2026-12-26）

依据 muse relay 95211「段63 98fcd211入账待审。
立即开段64：自选下一真gaps簇真实现带测试，
推后报号，不等段63审核。回段64簇名。」簇名
已回 muse（95221）：plain sa_net_unix_addr
7 名守卫（kind/is_unnamed/path_len/path_ptr/
abstract_len/abstract_ptr/free），系段63
RESULT 明列残差 unix 句柄面。基线
98fcd211945ee9834ba17b7c176f3da56a8d0e23
（第六十三段头，suite2155/0/0 分段定版，
登记 23/0/18 change_log103，478 match328/
mismatch0/timeout10 静默0），分支
ruili-c-panic-residual-design，工作区
~/workspace/ocaml-sci-panic-residual-design。
开工现读 HEAD/分支与基线一致、tracked 干净
（untracked 为既有 scratch，未删未入仓）。
不推送、不发 relay、不改水位/memory（完工后
watch 核推回读汇报 muse）；不碰 held 项
（residual11/21/24/25、inventory166/169、
resweep99、ococ hello、27、SAB）；残差挂账
不动，不扩大到 plain unix_addr 本簇 7 名
以外新面（unix stream/listener/datagram
句柄面、from_* 生产面 len 形、abort 面明列
于下，未动）。

**结论：自选最弱面第六十四段实施闭合，段内
静默错值 0，闸过。** 选 KF-NBR-01 gaps[2]
null-OOB 邻簇 plain sa_net_unix_addr 7 名
（段63 RESULT 明列残差 unix 句柄面之 addr
子面，一簇收口）。interp/emit_c 核正零改
（句柄表 miss 形 kind0/is_unnamed1/ptr null/
len0/free status2 本已同形）；ASM addr blk
加 magic+墓碑、.Lnua_blk 校验、pathname
len0 生产面改 unnamed kind0、blk 4096
bytes 帽 4000。probe before101 形 match38/
fork63/静默24 → after101 形 match101/fork0/
段内静默0；pin 10 名；suite 2165/0/0 分段
定版；登记 23/0/18 不变、change_log104；
478 全扫 match328/mismatch0/timeout10
静默0，mismatch 未解释0、timeout 未解释0。

选型：段63 闭合 plain tcp opt/close 面后，
unix 句柄面为 gaps[2] 明列残差；其中 addr
7 名 ASM 走裸 [rdi] 解引用（伪造/小/neg/
huge62/alias 句柄 SIGSEGV、跨类 sock/
net_addr blk 读外国 kind/len 静默、free
任意非 null 返 0 且不墓碑、free 后仍读活
值），probe 实测 fork63/静默24 且全 ASM
偏离，故取整簇收口。unix stream/listener/
datagram 句柄面（kind0 blk 跨类）留后续段。

## 提交链

| 序 | 提交 | 内容 |
|---|---|---|
| 基线 | 98fcd21 | 第六十三段头 |
| probe | d41b2dd | 证据 before 101 形 match38/fork63/静默24 checkpoint |
| 实施 | cfe5c1c | ASM 7 名守卫+magic 墓碑+len0 unnamed |
| 证据 after | bc8726c | after 101 形 match101/fork0/段内静默0 |
| pin | 30150a2 | nx1 pin 10 名 |
| pin 修正 | 6bceb65 | bb1/ne1 文本锁计数+1、nx1 ptr/len 标签计数 |
| 登记+语料 | 364209a | gaps 核正、change_log104、harness 锚、478 证据 gz |
| 收尾 | 本 RESULT 提交 | 只加本文件 |

## 实施面

- lib/emit_asm.ml：.Lsa_net_unix_new_addr
  blk 256→4096、bytes 拷贝帽 200→4000
  （旧 path_ptr/abstract_ptr 201 字节后截断
  静默，len 仍报全长）、magic dword
  1145130581 盖 +4080；.Lnua_blk 校验
  （i63 截断、heap 区间、剩余≥4096、magic、
  kind≤2），miss 形同 interp/emit_c；
  kind/is_unnamed/path_ptr/path_len/
  abstract_ptr/abstract_len 全走校验（旧裸
  [rdi]/[rdi+8]/lea [rdi+16]，伪造句柄
  SIGSEGV、跨类 blk 静默、alias bit63
  SIGSEGV）；free 校验 miss fallible status2、
  命中清 magic 墓碑（旧任意非 null 返 0、
  double free 返 0、free 后读活值）；
  sa_std_net_unix_addr_from_pathname len0
  改 kind0 unnamed（旧 kind1 len0，kind/
  is_unnamed/path_ptr 三名静默分叉）。
- lib/interp.ml、lib/emit_c.ml：核正零改
  （net_unix_addrs/uaddr 表 miss 形、i63
  截断 alias、free status2 本已同形）。
- test/test_sci.ml：nx1 pin 10 名净增；
  bb1/ne1 asm 文本锁计数各 +1（.Lnua_blk
  新增 cmp rcx,4096/shl rdi,1 各一处）。

## 读数

- probe（101 形×三端同源码，期望 rc+ok/
  bad，free 形 fallible `?` 传播 rc0/2，
  脚本 .tmp/nx1/probe.py 不入仓，静默=
  同 rc 异 stdout）：before match38/fork63/
  静默24，after match101/fork0/段内静默0。
  证据 known-fork-registry-nx1-evidence-
  20261226.jsonl 202 行（before101+after101）
  md5 aede3ab382a2ebe29b1fa29e09dc1b41。
  形构成：kd21、iu12、pl13、pp13、al12、
  ap13、fr17（含 long300 两形归 pl/pp）。
  fork63 构成：kd16/fr14/iu9/pp7/al6/ap6/
  pl5，ASM 偏离63、emit_c 偏离0、interp
  期望未达0（期望口径同 interp/emit_c
  句柄表 miss 形镜像）。
- pin：nx1 10 名（kd_cross_netaddr、
  kd_live_unn、pp_long300、fr_double、
  fr_cross_listener、kd_alias_bit63、
  ap_empty_abs、iu_after_free、pl_live_nul、
  ASM 文本锁），suite A 段日志内 10 名全
  ok。净增 10 名。A 首跑 1723/3（bb1/ne1/
  nx1 文本锁计数），修正后重跑定版。
- suite：**分段定版** 2165/0/0，非 full
  一次定版，如实披露。分段口径同第63段
  （A=main 首段 emit_c 至 dtls sigalg512
  33 个调用、B=types 至 mtls 31 个、尾=
  tls01_pins+mlkem+tls_shaped 3 个，67 个
  main 调用恰覆盖一次；stdin </dev/null）：
  A 1726/0/0（.tmp/nx1/suite-a.log 1907 行
  md5 9e88d955c963765a3447b9878500035b，
  含 nx1 pin 10 名）；B 426/0/0（suite-b.log
  428 行 md5 c6cf2b7d02eca91bd683cda623a3e3d2，
  与 np1 逐字节同）；尾段 13/0/0
  （suite-tail.log 15 行 md5
  e8e342306cadafd7dacf95317498c98f，与 np1
  同）。合计 2165/0/0，三段 FAIL 行 0。
  基线 2155+净增 10=2165 逐名合。full 未跑
  （10 分钟单次上限内分段定版，不冒充
  full）。
- 登记表：KF-NBR-01 gaps[2] 核正+
  last_seen 更新，entries/candidates/
  tombstones 23/0/18 不变（不退役：
  null-OOB/累积帽仍在），change_log
  103→104（末条 nx1-plain-net-unix-addr-
  guard，95211，type 改），layers
  A24/B12/C5 不变，registry_sha256
  3efd816aee89bd7ffb6e2a37072dd2da0a352b706
  0094c6fdb4099ad9c29aa28。validate
  （--probes known-fork-registry-negative-
  probes.json）violations []、check-view
  diffs []、gate --expect 23,0,18
  --untested 0 ok；harness S6/T6/U6 全
  PASS（证据行 73/96/138；锚同步
  change_log104/末条 95211；segment2/3
  证据文件已还原未入仓）。
- 478 全扫**已跑**：同 np1 口径
  corpus.json 475 + examples 3，interp run
  对 build-c+cc，单例 5s、4 并发，91.1s
  match328/mismatch0/emit_reject115/
  match_stub18/stub_surface7/timeout10，
  静默0；consumer 判定 mismatch 面全 0、
  timeout 面登记等价10/未解释0。counts 与
  np1 定版逐项同（首跑 match326/timeout12
  两例超时抖动，重跑定版 328/10）。证据
  known-fork-registry-corpus478-nx1-
  evidence-20261226.jsonl.gz 入仓（478 行，
  gz 848,275 字节 md5
  5bfbb474216330445da0a11cf451d079，解压
  214,085,236 字节 md5
  760aa3386c452d101827aa2445ce743e）；
  原始 sweep.jsonl 在 .tmp/nx1/corpus478/
  （scratch 保留未清）。
- 性能：守卫常数次比较+blk magic 校验
  （同 nt1/nu1），正常路径零额外分配；
  addr blk 4096 bump（旧 256），无新锁/
  表/BSS。

## 未验/残差/待裁明列

- unix stream/listener/datagram 句柄面未动
  （kind0 blk 跨类：unix stream blk 与 tcp
  stream 同 kind0，plain tcp/unix ops 跨类
  形未逐形核）。abort 面未动。wild 非 null
  out/ptr 指针属一般 null-OOB 登记类，
  未动。bcrypt/rsa sign-verify-oaep/
  ed25519-ecdsa sign-verify 规格面维持登记。
- from_pathname/from_abstract_name 生产面
  len neg/huge/null ptr 形未动（三端生产
  语义分叉，非本簇 7 名面）；len>4000 时
  ASM ptr 内容 4000 帽截断（len 报全长，
  同旧 200 帽形态外推），未逐形核。
  sockaddr 生产面 abstract 地址 kind 形
  （interp kind1 前导 NUL 对 ASM/emit_c
  kind 形）为既有登记镜像差，未动。
  free 墓碑后 std listen_addr/connect_addr
  等生产面消费 blk 形未逐形核（build_sa
  不查 magic）。blk 不复用（堆 bump
  分配），fd 复用形未逐形核。
