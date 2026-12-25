# RESULT ruili-c KF-NBR-01 plain sa_net_udp opt/join/close 11 名守卫（2026-12-25）

依据 muse relay 94632「段60入账，段61自选
最弱面。」，基线
1ab488c4d5d2ab8b609b1ea54de6214dd611bd3c
（第六十段头，suite2125/0/0 分段定版，登记
23/0/18 change_log100，478 match328/
mismatch0/timeout10 静默0），分支
ruili-c-panic-residual-design，工作区
~/workspace/ocaml-sci-panic-residual-design。
开工现读 HEAD/分支/tracked 干净与基线一致；
untracked 为既有 scratch，未删未入仓。不推送、
不发 relay、不改水位/memory（完工后 watch 核推
回读汇报 muse）；不碰 held 项
（residual11/21/24/25、inventory166/169、
resweep99、ococ hello、27、SAB）；残差挂账
不动，不扩大到 plain udp opt/join/close
11 名以外新面（unix 面、plain udp 数据面、
plain tcp opt 面明列于下，未动）。

**结论：自选最弱面第六十一段实施闭合，段内
静默错值 0，闸过。** 选 KF-NBR-01 gaps[2]
null-OOB 邻簇 plain sa_net_udp opt/join/close
11 名（set_read_timeout/set_write_timeout/
set_broadcast/set_ttl/set_multicast_loop_v4/
set_multicast_ttl_v4/join_multicast_v4/
leave_multicast_v4/join_multicast_v6/
leave_multicast_v6/close，第60段 RESULT 明列
残差 plain sa_net_udp opt/join/close 面）。
setter 核正零改；ASM join/leave kind2 校验、
close kind2+墓碑；emit_c/interp 零改。
probe before132 形 match86/fork46/静默46
→ after132 形 match132/fork0/段内静默0；
pin 10 名；suite 2135/0/0 分段定版；
登记 23/0/18 不变、change_log101；478 全扫
match328/mismatch0/timeout10 静默0，
mismatch 未解释0、timeout 未解释0。

选型：第60段闭合 std udp 余面后，plain udp
opt/join/close 为 gaps[2] 明列残差且规模适中；
ASM join/leave 恒0、close 走 .Lsa_net_fd
raw-fd 启发式关 stdio/任意 fd 且 close 后
句柄仍命中，probe 实测 fork46/静默46，
故取整簇收口。unix 句柄面留后续段。

## 提交链

| 序 | 提交 | 内容 |
|---|---|---|
| 基线 | 1ab488c | 第六十段头 |
| probe | 567154f | 证据 before 132 形 match86/fork46/静默46 checkpoint |
| 实施 | 74a0293 | ASM join/leave kind2、close kind2+墓碑+忽略 close 错、helper 触发补 join 四名 |
| 证据 after | 7f449ad | after 132 形 match132/fork0/段内静默0 |
| pin | 7d28656 | nu4 pin 10 名 |
| 登记+语料 | ee7fe87 | gaps 核正、change_log101、harness 锚、478 证据 gz |
| 收尾 | 本 RESULT 提交 | 只加本文件 |

## 实施面

- lib/emit_asm.ml：plain join/leave 四名
  kind2 blk 校验 .Lnu1_udp（伪造/小/fdalias/
  listener/stream/close 后句柄 miss2，旧恒0；
  额外参数忽略同 interp，std join/leave
  仍恒0）；close kind2 校验 miss2，live
  墓碑清 blk magic（[blk+160]=0）后 close
  fd、syscall 错忽略 rc0（interp 移除句柄
  后 try-close，from_raw 无效 fd 亦 rc0；
  旧 .Lsa_net_fd raw-fd 启发式关 stdio/
  任意 fd、cross listener/stream 误关、
  close 后 std/plain ops 仍命中）；helper
  触发名单补 plain join/leave 四名（仅
  join 声明时 .Lnu1_udp 亦发射）。
- setter 六名核正零改：前四名 live kind2
  校验 miss2 不存（nu2 check 臂），后两名
  任意句柄侧表存（同 interp 共享臂），
  std getter 交叉回读全宽 i64，close 后
  前四名 miss2 且侧表值保留、后两名仍存。
- lib/emit_c.ml、lib/interp.ml：零改
  （期望口径以 interp 为准，emit_c 本已
  同形：plain setter kind3/共享臂、join
  kind3 查、close 移除条目）。
- test/test_sci.ml：nu4 pin 10 名净增。

## 读数

- probe（132 形×三端同源码，期望 rc+ok/
  bad，脚本 .tmp/nu4/probe.py 不入仓，
  静默=同 rc 异 stdout）：before match86/
  fork46/静默46，after match132/fork0/
  段内静默0。证据
  known-fork-registry-nu4-evidence-
  20261225.jsonl 264 行（before132+
  after132）md5
  182cca03fa157e0606339b4545f0096c。
  形构成：rt/wt/bc/ttl 各12、ml4/mt4
  各8、jv4/lv4/jv6/lv6 各12、close20。
  fork46 构成：join/leave 未知/cross/
  badargs/close 后误收 32 形、close
  huge/fdalias/stdio/cross/close 后 ops/
  alias/from_raw 10 形、setter close 后
  仍命中 4 形，全 ASM 偏离，emit_c
  分叉0。
- pin：nu4 10 名（rt_after_close、
  ml4_unk_small5、mt4_after_close、
  jv4_unk_small5、lv6_cross_listener、
  jv6_live_badargs、cl_unk_fdalias1、
  cl_cross_stream、cl_fromraw_invalid、
  ASM 文本锁），suite A 段日志内 10 名
  全 ok。净增 10 名。
- suite：**分段定版** 2135/0/0，非 full
  一次定版，如实披露。分段口径同第60段
  （A=main 首段 emit_c 至 dtls sigalg512
  33 个调用、B=types 至 mtls 31 个、尾=
  tls01_pins+mlkem+tls_shaped 3 个，67 个
  main 调用恰覆盖一次）：A 1696/0/0
  （.tmp/nu4/suite-a.log 1877 行 md5
  71b39a9fa3fdbb52ac9955921e4b0cfa；
  首两跑 stdin 未重定向卡 tu1 poll
  timeout 形 570s 超时，stdin</dev/null
  复跑 531.9s 定版，日志含 nu4 pin
  10 名）；B 426/0/0（suite-b.log 428 行
  md5 c6cf2b7d02eca91bd683cda623a3e3d2，
  与 nu3 逐字节同）；尾段 13/0/0
  （suite-tail.log 15 行 md5
  e8e342306cadafd7dacf95317498c98f，
  与 nu3 同）。合计 2135/0/0，三段 FAIL
  行 0。基线 2125+净增 10=2135 逐名合。
  full 未跑（10 分钟单次上限内分段
  定版，不冒充 full）。
- 登记表：KF-NBR-01 gaps[2] 核正+
  last_seen 更新，entries/candidates/
  tombstones 23/0/18 不变（不退役：
  null-OOB/累积帽仍在），change_log
  100→101（末条 nu4-plain-net-udp-opt-
  join-close-guard，94632，type 改），
  layers A24/B12/C5 不变，registry_sha256
  14e7e0fd7108897599a55b5828bebcb83003651f
  2a92ba6de3ab3b6c5787c123。validate
  （--probes known-fork-registry-negative-
  probes.json）violations []、check-view
  diffs []、gate --expect 23,0,18
  --untested 0 ok；harness S6/T6/U6 全
  PASS（证据行 73/104/138；锚同步
  change_log101/末条 94632；segment1/2/3
  证据文件已还原未入仓）。
- 478 全扫**已跑**：同 nu3 口径
  corpus.json 475（md5 41a2200a…）+
  examples 3，interp run 对 build-c+cc，
  单例 5s、4 并发。首跑 match325/
  timeout13/cc_fail1/emit_reject114
  （时序 flaky，未解释 timeout3），
  复跑定版 90.7s match328/mismatch0/
  emit_reject115/match_stub18/
  stub_surface7/timeout10，静默0；
  consumer 判定 mismatch 面全 0、timeout
  面登记等价10/未解释0。counts 与 nu3
  定版逐项同。证据
  known-fork-registry-corpus478-nu4-
  evidence-20261225.jsonl.gz 入仓（478 行，
  gz 791,655 字节 md5
  d51080237b31d4e1d609b7204595ae80，解压
  199,591,368 字节 md5
  80b30263a3d976cdeb7c8d6b060cbbc7）；
  原始 sweep.jsonl 在 .tmp/nu4/corpus478/
  （scratch 保留未清）。
- 性能：守卫常数次比较+blk magic 校验
  （同 nu1），正常路径零额外分配；无新
  锁/表/BSS。

## 未验/残差/待裁明列

- unix 句柄面未动（kind0 blk 跨类）。
  plain 面残差：sa_net_udp 数据面
  （bind/connect/send/recv/peek/send_to/
  recv_from/peek_from/local_addr 仍走
  .Lsa_net_fd raw-fd 面）、plain
  tcp_stream opt setter 共享键（blk 偏移，
  plain→std getter 交叉未核）、plain tcp
  timeout getter blk 偏移、plain tcp
  close/shutdown/flush 面。abort 面未动。
  wild 非 null out/ptr 指针属一般
  null-OOB 登记类，未动。bcrypt/rsa
  sign-verify-oaep/ed25519-ecdsa
  sign-verify 规格面维持登记。
- setsockopt 真生效值（内核回读）三端均
  以侧表/interp 口径为准，未验内核态。
  opt 侧表 4096 槽探查 64 覆槽口径同
  ns1（超量句柄互覆未逐形核）。close
  墓碑后 blk 不复用（堆 bump 分配），
  fd 复用形未逐形核。
