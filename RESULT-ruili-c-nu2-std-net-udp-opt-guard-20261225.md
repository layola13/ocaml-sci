# RESULT ruili-c KF-NBR-01 sa_std_net udp opt 31 名守卫（2026-12-25）

依据 muse relay 94342「段58入账，段59自选
最弱面。」，基线
2656564efbcb3f70b19b034283ac3b0c4d6e28dc
（第五十八段头，suite2105/0/0 分段定版，登记
23/0/18 change_log98，478 match328/
mismatch0/timeout10 静默0），分支
ruili-c-panic-residual-design，工作区
~/workspace/ocaml-sci-panic-residual-design。
开工现读 HEAD/分支/tracked 干净与基线一致；
untracked 为既有 scratch，未删未入仓。不推送、
不发 relay、不改水位/memory（完工后 watch 核推
回读汇报 muse）；不碰 held 项
（residual11/21/24/25、inventory166/169、
resweep99、ococ hello、27、SAB）；残差挂账
不动，不扩大到 udp opt 31 名以外新面
（udp vectored/recv_msg 等与 unix 面明列于下，
未动；plain sa_net_udp setter 仅共享键核正，
见下）。

**结论：自选最弱面第五十九段实施闭合，段内
静默错值 0，闸过。** 选 KF-NBR-01 gaps[2]
null-OOB 邻簇 sa_std_net udp opt 31 名
（13 对 set/get：read/write_timeout、
broadcast、ttl、recv/send_buffer_size、
multicast_loop/ttl_v4、multicast_loop/hops_v6、
only_v6、multicast_if_v4/v6；take_error；
join/leave_multicast_v4/v6，第58段 RESULT
明列残差 udp opt 面）。ASM opt 侧表扩
4096x192 共 22 键、setter 任意句柄侧表存
全宽+live kind2 镜像/setsockopt、getter
侧表读+null 响亮、mif4/mif6/take_error
核正；emit_c mif6 null out 响亮；interp
零改。probe before116 形 match21/fork95/
静默13 → after116 形 match116/fork0/段内
静默0；pin 10 名；suite 2115/0/0 分段定版；
登记 23/0/18 不变、change_log99；478 全扫
match328/mismatch0/timeout10 静默0，
mismatch 未解释0、timeout 未解释0。

选型：第58段闭合 udp 数据面后，udp opt 面
为 gaps[2] 明列残差；与第55段 tcp_stream
opt 同形（interp 侧表存储、未知句柄存取），
ASM 仍走 blk 偏移读/堆区间 rc2/esi 截断，
未知/小/负句柄 getter/setter 解引用
SIGSEGV、take_error 任意句柄静默存 0，
probe 实测 fork95/静默13，故取整簇收口。
udp vectored/recv_msg 面与 unix 面留后续段。

## 提交链

| 序 | 提交 | 内容 |
|---|---|---|
| 基线 | 2656564 | 第五十八段头 |
| probe | d9ba89d | 证据 before 116 形 match21/fork95/静默13 checkpoint |
| 实施 | 2e3f292 | ASM 侧表扩22键/udp opt setter-getter/mif4-mif6/take_error kind2，emit_c mif6 nullout 响亮 |
| 证据 after | c57f349 | after 116 形 match116/fork0/段内静默0 |
| pin | 611af4e | nu2 pin 10 名 |
| 实施补 | 71c9047 | plain sa_net_udp setter 共享键核正（suite B netlegacy FAIL 修复） |
| 登记+语料 | c82136f | gaps 核正、change_log99、harness 锚、478 证据 gz |
| 收尾 | 本 RESULT 提交 | 只加本文件 |

## 实施面

- lib/emit_asm.ml：opt 侧表 sa_nl1_opts
  4096x144→4096x192（key+22 值+valid@184，
  BSS 576KiB→768KiB），新增键 bcast15/
  mloop4 16/mttl4 17/mloop6 18/mhops6 19/
  mif4 20/mif6 21（ttl0/onlyv6 1/rtime2/
  wtime3/rcvbuf5/sndbuf6 共享键不变），键
  i63 归一、覆槽清零 22 值；udp opt setter
  侧表存全宽 i64（任意句柄 id，未知含）+
  live kind2 blk 镜像偏移+setsockopt
  （timeout 无 sockopt），getter 侧表读+
  null out 响亮 store；mif4 set null ptr
  归6、打包 4 字节侧表存+镜像 blk+40/
  setsockopt，get null out rc0（interp
  mem_copy_in null 无操作）否则 dword 存；
  mif6 set 侧表存全宽+镜像 blk+48/
  setsockopt，get U32 存+null out 响亮；
  take_error kind2 校验（miss2 槽不动，
  hit null out 响亮存 0，旧任意句柄存 0）；
  join/leave std 恒 0 不变；plain
  sa_net_udp setter 共享键核正（mloop4/
  mttl4 任意句柄侧表，rtime/wtime/bcast/
  ttl kind2 miss2 先于存，plain→std getter
  交叉读侧表而非 blk 偏移）；helper 触发
  名单补 udp multicast/only_v6 名。
- lib/emit_c.ml：mif6 getter
  sa_cx_net_opt_get_u32_arm null out 响亮
  （interp mem_store U32，旧静默 rc0；
  该 arm 仅 mif6 使用）。
- lib/interp.ml：零改（期望口径以 interp
  为准）。
- test/test_sci.ml：nu2 pin 10 名净增。

## 读数

- probe（116 形×三端同源码，期望 rc+ok/
  bad 或 loud rc1+stderr，脚本
  .tmp/nu2/probe.py 不入仓，静默=同 rc 异
  stdout）：before match21/fork95/静默13，
  after match116/fork0/段内静默0（plain
  核正后复跑 after 仍 116/116，证据行
  逐字同）。证据
  known-fork-registry-nu2-evidence-
  20261225.jsonl 232 行（before116+
  after116）md5
  cf7e2ceecfdaa72ffdc031fd1bd1e965。
  fork95 构成：ASM 偏离 94 形（未知/小/负
  句柄 blk 偏移解引用 SIGSEGV、getter
  null out 解引用、take_error 任意句柄
  静默存 0、mif4 null ptr 静默 rc0、
  cross ttl/onlyv6 与 clone ttl blk 偏移
  静默错值），emit_c 分叉 1 形（mif6
  null out 静默 rc0，interp 响亮）。
  期望口径核正：未知句柄 opt 存取往返
  全宽（neg/huge62 值）、bit63/负句柄
  i63 别名、ttl/onlyv6 跨族同键互通、
  clone opt 默认 0、mif4 打包 4 字节、
  mif6 U32 截断存、take_error 已知 udp
  存 0/未知与跨 listener/stream miss2
  槽不动、join/leave std 任意参数 rc0、
  getter null out 响亮（mif4 get 除外
  rc0）。plain 交叉形（plain mloop4 未知
  句柄→std getter、plain bcast/rtime
  未知 miss2、plain bcast live→std
  getter）三端手工形 ok，未入 probe
  计数。
- pin：nu2 10 名（unk_bcast_negval、
  unk_mloop4_hugeval、unk_onlyv6_roundtrip、
  unk_mif4_roundtrip、unk_mif6_negval、
  unk_take_error_small5、
  cross_listener_take_error、
  cross_onlyv6_udp_to_listener、
  live_clone_ttl_default、ASM 文本锁），
  suite A 段日志内 10 名全 ok。净增 10 名。
- suite：**分段定版** 2115/0/0，非 full
  一次定版，如实披露。分段口径同第58段
  （A=main 首段 emit_c 至 dtls sigalg512
  33 个调用、B=types 至 mtls 31 个、尾=
  tls01_pins+mlkem+tls_shaped 3 个，67 个
  main 调用恰覆盖一次）：A 1676/0/0
  （.tmp/nu2/suite-a.log 1857 行 md5
  c7eb36ffc21819b77125468a49f3f244）；
  B 426/0/0（suite-b.log 428 行 md5
  c6cf2b7d02eca91bd683cda623a3e3d2，
  与 nu1 逐字节同；plain 核正前 B 首跑
  与复跑均 425/1 FAIL asm e2e netlegacy
  ——plain mloop4 setter 写 blk 偏移而
  std getter 改读侧表，交叉断裂，核正
  后定版，未计入定版读数）；尾段 13/0/0
  （suite-tail.log 15 行 md5
  e8e342306cadafd7dacf95317498c98f，
  与 nu1 同）。合计 2115/0/0，三段 FAIL
  行 0。基线 2105+净增 10=2115 逐名合。
  TMPDIR 落 .tmp/nu2/tmp、stdin
  /dev/null。full 未跑（10 分钟单次上限
  内分段定版，不冒充 full）。
- 登记表：KF-NBR-01 gaps[2] 核正+
  last_seen 更新，entries/candidates/
  tombstones 23/0/18 不变（不退役：
  null-OOB/累积帽仍在），change_log
  98→99（末条 nu2-std-net-udp-opt-guard，
  94342，type 改），layers A24/B12/C5
  不变，registry_sha256
  4c7d874caab32e8a881ebdcc96fdbd62f68ce095
  c58ffda69b85771eb519cb17。validate
  （--probes known-fork-registry-negative-
  probes.json）violations []、check-view
  diffs []、gate --expect 23,0,18
  --untested 0 ok；harness S6/T6/U6 全
  PASS（证据行 73/96/138；锚同步
  change_log99/末条 94342；segment1/2/3
  证据文件已还原未入仓）。
- 478 全扫**已跑**：同 nu1 口径
  corpus.json 475（md5 41a2200a…）+
  examples 3，interp run 对 build-c+cc，
  单例 5s、4 并发。首跑 match326/
  timeout12/未解释2（timing edge），复跑
  定版 92.8s match328/mismatch0/
  emit_reject115/match_stub18/
  stub_surface7/timeout10，静默0；
  consumer 判定 mismatch 面全 0、timeout
  面登记等价10/未解释0。counts 与 nu1
  定版逐项同。证据
  known-fork-registry-corpus478-nu2-
  evidence-20261225.jsonl.gz 入仓（11 行，
  gz 824,756 字节 md5
  a9a70dca10f7cdc0a8a6a1a762cf86e0，解压
  212,150,608 字节 md5
  945c6014ec0c4f9180be9754f7e74761）；原始
  sweep.jsonl 在 .tmp/nu2/corpus478/
  （scratch 保留未清）。
- 性能：守卫常数次比较+侧表探查（同
  ns1），正常路径零额外分配；BSS 侧表
  +192KiB。无新锁/表。

## 未验/残差/待裁明列

- udp 其余面未动：vectored 三名、
  recv_msg/recv_multi、try_clone（clone
  拷贝 kind2 blk 可用、opt 默认 0 已验，
  miss 形未守卫）、from_raw_fd（仅 kind2
  戳，fd i63/null out 未守卫）、
  set_nonblocking。unix 句柄面未动
  （kind0 blk 跨类）。abort 面未动。wild
  非 null out/ptr 指针属一般 null-OOB
  登记类，未动。
- plain 面残差：sa_net_udp join/leave
  （interp 查 udp mem miss2、ASM 恒 0、
  emit_c join 臂）、plain tcp_stream opt
  setter 共享键（blk 偏移，plain→std
  getter 交叉未核）、plain tcp timeout
  getter blk 偏移。opt 侧表 4096 槽探查
  64 覆槽口径同 ns1（超量句柄互覆未逐形
  核）。setsockopt 真生效值（内核回读）
  三端均以侧表为准，未验内核态。
