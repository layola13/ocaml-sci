# RESULT ruili-c KF-NBR-01 plain sa_net_udp 数据面 9 名守卫（2026-12-25）

依据 muse relay 94777「段61入账，段62自选
最弱面。」，基线
67e867ff52735533912bdddc31002305c336698f
（第六十一段头，suite2135/0/0 分段定版，登记
23/0/18 change_log101，478 match328/
mismatch0/timeout10 静默0），分支
ruili-c-panic-residual-design，工作区
~/workspace/ocaml-sci-panic-residual-design。
原 worker interrupted 无 final，主体四提交已在
盘上（probe before/实施/probe after/pin），
续跑先现读 HEAD
abc52cfbf37d511e3f4d13d46428fc1ae1365485
与提交链一致、tracked 干净（untracked 为
既有 scratch，未删未入仓）后完成收尾。
不推送、不发 relay、不改水位/memory（完工后
watch 核推回读汇报 muse）；不碰 held 项
（residual11/21/24/25、inventory166/169、
resweep99、ococ hello、27、SAB）；残差挂账
不动，不扩大到 plain udp 数据面 9 名以外
新面（unix 面、plain tcp opt 面明列于下，
未动）。

**结论：自选最弱面第六十二段实施闭合，段内
静默错值 0，闸过。** 选 KF-NBR-01 gaps[2]
null-OOB 邻簇 plain sa_net_udp 数据面 9 名
（bind/connect/send/recv/peek/send_to/
recv_from/peek_from/local_addr，第61段
RESULT 明列残差 plain sa_net_udp 数据面）。
bind 核正零改；ASM 其余 8 名 kind2 校验、
len/cap/hlen i63、io -6/6、recv_from out
不动；emit_c/interp 零改。probe before128 形
match62/fork66/静默52 → after128 形
match128/fork0/段内静默0；pin 10 名；
suite 2145/0/0 分段定版；登记 23/0/18
不变、change_log102；478 全扫 match328/
mismatch0/timeout10 静默0，mismatch
未解释0、timeout 未解释0。

选型：第61段闭合 plain udp opt/join/close
后，plain udp 数据面为 gaps[2] 明列残差且
规模适中；ASM 数据面走 .Lsa_net_fd raw-fd
启发式，误收 stdio/任意 fd 与 listener/
stream/close 后句柄，probe 实测 fork66/
静默52，故取整簇收口。unix 句柄面留后续段。

## 提交链

| 序 | 提交 | 内容 |
|---|---|---|
| 基线 | 67e867f | 第六十一段头 |
| probe | 1cf62f7 | 证据 before 128 形 match62/fork66/静默52 checkpoint |
| 实施 | 21210c9 | ASM 8 名 kind2、len/cap/hlen i63、io -6/6、recv_from out 不动；bind 核正零改 |
| 证据 after | 51aa2d9 | after 128 形 match128/fork0/段内静默0 |
| pin | abc52cf | nu5 pin 10 名 |
| 登记+语料 | 916e7d3 | gaps 核正、change_log102、harness 锚、478 证据 gz |
| 收尾 | 本 RESULT 提交 | 只加本文件 |

## 实施面

- lib/emit_asm.ml：plain connect/send/recv/
  peek/send_to/recv_from/peek_from/
  local_addr kind2 blk 校验 .Lnu1_udp，
  miss 返 -2/2（旧 .Lsa_net_fd raw-fd
  启发式误收 stdio/任意 fd、listener/
  stream/close 后句柄）；len/cap/hlen i63
  截断，负/>1GiB/null buf/host 返 -6/6，
  len0 空数据报，cap0 recv 消费/peek
  保留，null buf 临时缓冲丢弃，port
  16 位 wrap，io 错 -6/6（interp
  catch-all，旧 errno 映射），recv_from
  out 在 miss/错时不动（旧预清零）。
- bind 核正零改（nu1 已修，probe bd 14 形
  before 全 match）。
- lib/emit_c.ml、lib/interp.ml：零改
  （期望口径以 interp 为准，emit_c 本已
  同形）。
- test/test_sci.ml：nu5 pin 10 名净增。

## 读数

- probe（128 形×三端同源码，期望 rc+ok/
  bad，脚本 .tmp/nu5/probe.py 不入仓，
  静默=同 rc 异 stdout）：before match62/
  fork66/静默52，after match128/fork0/
  段内静默0。证据
  known-fork-registry-nu5-evidence-
  20261225.jsonl 256 行（before128+
  after128）md5
  c5652afb7eb916ffd3a8a9ee98acd0c0。
  形构成：bd14/cn15/sd16/rv17/pk10/
  st18/rf16/pf10/la12。fork66 构成：
  rf12/st11/rv9/cn8/pf8/sd7/la6/pk5，
  bd0，全 ASM 偏离。
- pin：nu5 10 名（bd_port_wrap、
  cn_cross_stream、sd_cross_listener、
  rv_cap_neg、pk_nullbuf、st_live、
  rf_unk_small5、pf_cap_neg_out_kept、
  la_cross_stream、ASM 文本锁），suite A
  段日志内 10 名全 ok。净增 10 名。
- suite：**分段定版** 2145/0/0，非 full
  一次定版，如实披露。分段口径同第61段
  （A=main 首段 emit_c 至 dtls sigalg512
  33 个调用、B=types 至 mtls 31 个、尾=
  tls01_pins+mlkem+tls_shaped 3 个，67 个
  main 调用恰覆盖一次）：A 1706/0/0
  （.tmp/nu5/suite-a.log 1887 行 md5
  5635ad06576bd9dab075389c70f2ddae，
  含 nu5 pin 10 名）；B 426/0/0
  （suite-b.log 428 行 md5
  c6cf2b7d02eca91bd683cda623a3e3d2，
  与 nu4 逐字节同）；尾段 13/0/0
  （suite-tail.log 15 行 md5
  e8e342306cadafd7dacf95317498c98f，
  与 nu4 同）。合计 2145/0/0，三段 FAIL
  行 0。基线 2135+净增 10=2145 逐名合。
  full 未跑（10 分钟单次上限内分段
  定版，不冒充 full）。
- 登记表：KF-NBR-01 gaps[2] 核正+
  last_seen 更新，entries/candidates/
  tombstones 23/0/18 不变（不退役：
  null-OOB/累积帽仍在），change_log
  101→102（末条 nu5-plain-net-udp-data-
  guard，94777，type 改），layers
  A24/B12/C5 不变，registry_sha256
  5ec4e66c59a15942748a9dda12e48c09931ec815
  9e79ad40f3bb3c02a0f9a444。validate
  （--probes known-fork-registry-negative-
  probes.json）violations []、check-view
  diffs []、gate --expect 23,0,18
  --untested 0 ok；harness S6/T6/U6 全
  PASS（证据行 73/104/138；锚同步
  change_log102/末条 94777；segment1/2/3
  证据文件已还原未入仓）。
- 478 全扫**已跑**：同 nu4 口径
  corpus.json 475（md5 41a2200a…）+
  examples 3，interp run 对 build-c+cc，
  单例 5s、4 并发。首跑被服务重启打断
  无产物，后台重跑定版 92.3s match328/
  mismatch0/emit_reject115/match_stub18/
  stub_surface7/timeout10，静默0；
  consumer 判定 mismatch 面全 0、timeout
  面登记等价10/未解释0。counts 与 nu4
  定版逐项同。证据
  known-fork-registry-corpus478-nu5-
  evidence-20261225.jsonl.gz 入仓（478 行，
  gz 808,837 字节 md5
  138af3958d1559869e74f9286829b37f，解压
  204,020,936 字节 md5
  3d27e064944db92739e3c56f7ac0b6b7）；
  原始 sweep.jsonl 在 .tmp/nu5/corpus478/
  （scratch 保留未清）。
- 性能：守卫常数次比较+blk magic 校验
  （同 nu1），正常路径零额外分配
  （null buf 临时缓冲仅异常形）；无新
  锁/表/BSS。

## 未验/残差/待裁明列

- unix 句柄面未动（kind0 blk 跨类）。
  plain 面残差：plain tcp_stream opt
  setter 共享键（blk 偏移，plain→std
  getter 交叉未核）、plain tcp timeout
  getter blk 偏移、plain tcp close/
  shutdown/flush 面。abort 面未动。
  wild 非 null out/ptr 指针属一般
  null-OOB 登记类，未动。bcrypt/rsa
  sign-verify-oaep/ed25519-ecdsa
  sign-verify 规格面维持登记。
- 真网络跨机/IPv6 数据面未逐形核
  （probe 为 loopback 形）；setsockopt
  真生效值（内核回读）三端均以侧表/
  interp 口径为准，未验内核态。close
  墓碑后 blk 不复用（堆 bump 分配），
  fd 复用形未逐形核。
