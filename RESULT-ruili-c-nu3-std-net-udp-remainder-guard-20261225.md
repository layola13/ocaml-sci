# RESULT ruili-c KF-NBR-01 sa_std_net udp 余面 8 名守卫（2026-12-25）

依据 muse relay 94474「段59入账，段60自选
最弱面。」，基线
391a2d0986e08be429143d74378228a79372e429
（第五十九段头，suite2115/0/0 分段定版，登记
23/0/18 change_log99，478 match328/
mismatch0/timeout10 静默0），分支
ruili-c-panic-residual-design，工作区
~/workspace/ocaml-sci-panic-residual-design。
开工现读 HEAD/分支/tracked 干净与基线一致；
untracked 为既有 scratch，未删未入仓。不推送、
不发 relay、不改水位/memory（完工后 watch 核推
回读汇报 muse）；不碰 held 项
（residual11/21/24/25、inventory166/169、
resweep99、ococ hello、27、SAB）；残差挂账
不动，不扩大到 udp 余面 8 名以外新面
（unix 面与 plain sa_net_udp opt/join/close
明列于下，未动）。

**结论：自选最弱面第六十段实施闭合，段内
静默错值 0，闸过。** 选 KF-NBR-01 gaps[2]
null-OOB 邻簇 sa_std_net udp 余面 8 名
（send_vectored/send_to_vectored/
recv_from_vectored/recv_msg/recv_multi/
try_clone/from_raw_fd/set_nonblocking，
含 plain set_nonblocking，第59段 RESULT
明列残差 udp vectored/recv_msg 等面）。
ASM kind2 blk 校验/vectored/recv_msg/
recv_multi 核正；emit_c count0 响亮/
negcount/null-out 核正；interp 零改。
probe before133 形 match49/fork84/静默48
→ after133 形 match133/fork0/段内静默0；
pin 10 名；suite 2125/0/0 分段定版；
登记 23/0/18 不变、change_log100；478 全扫
match328/mismatch0/timeout10 静默0，
mismatch 未解释0、timeout 未解释0。

选型：第59段闭合 udp opt 后，udp 余面为
gaps[2] 明列残差；ASM 仍走 .Lsa_net_fd
raw-fd 启发式，伪造/小/listener/stream
句柄误收 stdio/任意 fd、clone dup 任意
fd、null out 解引用 SIGSEGV，probe 实测
fork84/静默48，故取整簇收口。unix 句柄
面留后续段。

## 提交链

| 序 | 提交 | 内容 |
|---|---|---|
| 基线 | 391a2d0 | 第五十九段头 |
| probe | b14fb28 | 证据 before 133 形 match49/fork84/静默48 checkpoint |
| 实施 | c3cf264 | ASM kind2/vectored/recv_msg/recv_multi，emit_c count0 响亮/negcount/null-out |
| 证据 after | d282c87 | after 133 形 match133/fork0/段内静默0 |
| pin | 609d947 | nu3 pin 10 名 |
| pin 修正 | 54ade78 | loud 形 try4 interp 异常换 tc_cross_listener/sv_unk_hugecount，nu2 文本锁 nu1 计数14→15 |
| 登记+语料 | a97fe72 | gaps 核正、change_log100、harness 锚、478 证据 gz |
| 收尾 | 本 RESULT 提交 | 只加本文件 |

## 实施面

- lib/emit_asm.ml：全 8 名 kind2 blk 校验
  .Lnu1_udp（伪造/小/listener/stream 句柄
  miss2 槽不动，旧 .Lsa_net_fd raw-fd
  启发式误收 stdio/任意 fd、clone dup
  任意 fd、null out 解引用 SIGSEGV）；
  count/blen/hlen/cap/slot/max i63，
  count0 响亮预存 rc1 先于句柄/主机，
  negcount 总0 rc0（send_to 先解析），
  count>DATA_MAX/16 归6，null iovs 归6；
  send blen<=0 空段跳过/>1GiB/null buf
  归6，send_to blen 负归6/主机 null、
  hlen<=0、超限归6/port 16 位 wrap；
  recv_from blen 负/超限归6、null buf
  消费后归6、null out 成功6（out 先于
  outa）；recv_msg cap 负/超限归6 槽
  清零包保留、null buf 丢弃 rc0、cap0
  仅 peek 包保留 flags8；recv_multi
  interp 环形（首包阻塞后 poll0，arg
  归1 槽清零，slot>1GiB 归6，null buf
  消费后归6 lens 不动）；try_clone
  null out 响亮/槽0/miss2/dup 错6；
  from_raw_fd i63 负归2/null out 响亮/
  fd 低32 位截断同 interp stub；
  set_nonblocking miss2/io6（含 plain）。
- lib/emit_c.ml：vectored count0 null out
  响亮/negcount/null out、outa 成功6/
  recv null buf 消费后6，recv_msg null
  buf 丢弃 rc0，recv_multi null buf
  消费后6（sa_cx_guard_store_out/
  sa_cx_out_ok/sa_cx_slot64 守卫）。
- lib/interp.ml：零改（期望口径以 interp
  为准）。
- test/test_sci.ml：nu3 pin 10 名净增。

## 读数

- probe（133 形×三端同源码，期望 rc+ok/
  bad 或 loud rc1+stderr，脚本
  .tmp/nu3/probe.py 不入仓，静默=同 rc 异
  stdout）：before match49/fork84/静默48，
  after match133/fork0/段内静默0。证据
  known-fork-registry-nu3-evidence-
  20261225.jsonl 266 行（before133+
  after133）md5
  8429bb8290296bed3669486ccdb416ad。
  形构成：tc14/fr11/nb12/sv20/stv20/
  rfv19/rm15/rmu22。fork84 构成：ASM
  偏离 84 形（raw-fd 启发式误收、clone
  dup 任意 fd、null out 解引用、count/
  blen/cap i63 未归一静默错值），emit_c
  分叉 9 形（count0/negcount/null-out/
  null buf 口径）。收尾 worker 自核盘上
  证据行逐项复算 before/after 计数与
  静默，与提交信息一致。
- pin：nu3 10 名（tc_unk_small5、
  tc_cross_listener、fr_neg_big32、
  nb_unk_fdalias、sv_unk_hugecount、
  sv_negcount_unk、stv_unk_badhost、
  rfv_count0_unk、rm_unk、ASM 文本锁），
  suite A 段日志内 10 名全 ok。净增 10 名。
- suite：**分段定版** 2125/0/0，非 full
  一次定版，如实披露。分段口径同第59段
  （A=main 首段 emit_c 至 dtls sigalg512
  33 个调用、B=types 至 mtls 31 个、尾=
  tls01_pins+mlkem+tls_shaped 3 个，67 个
  main 调用恰覆盖一次）：A 1686/0/0
  （.tmp/nu3/suite-a.log 1867 行 md5
  5a9c1387eebd57b2964756e8444f372f，
  pin 修正后复跑，日志含修正后 pin 名）；
  B 426/0/0（suite-b.log 428 行 md5
  c6cf2b7d02eca91bd683cda623a3e3d2，
  与 nu2 逐字节同）；尾段 13/0/0
  （suite-tail.log 15 行 md5
  e8e342306cadafd7dacf95317498c98f，
  与 nu2 同）。合计 2125/0/0，三段 FAIL
  行 0。基线 2115+净增 10=2125 逐名合。
  收尾 worker 自核三日志尾行/FAIL 行/
  md5 与时点（均在 pin 修正 54ade78
  之后），dune build 无-op 确认二进制
  与现头源码一致。full 未跑（10 分钟
  单次上限内分段定版，不冒充 full）。
- 登记表：KF-NBR-01 gaps[2] 核正+
  last_seen 更新，entries/candidates/
  tombstones 23/0/18 不变（不退役：
  null-OOB/累积帽仍在），change_log
  99→100（末条 nu3-std-net-udp-
  remainder-guard，94474，type 改），
  layers A24/B12/C5 不变，registry_sha256
  e0218bbfe00ae2d8c0090efb9d2134e57607b9
  a0eb84215b24f6e4d0a6bd2f50。validate
  （--probes known-fork-registry-negative-
  probes.json）violations []、check-view
  diffs []、gate --expect 23,0,18
  --untested 0 ok；harness S6/T6/U6 全
  PASS（证据行 73/104/138；锚同步
  change_log100/末条 94474；segment1/2/3
  证据文件已还原未入仓）。
- 478 全扫**已跑**（收尾 worker 复跑）：
  同 nu2 口径 corpus.json 475（md5
  41a2200a…）+ examples 3，interp run 对
  build-c+cc，单例 5s、4 并发。首跑
  match328/timeout10/未解释1（rsakeygen
  KF-TMO-03 timing edge），复跑定版
  93.9s match328/mismatch0/
  emit_reject115/match_stub18/
  stub_surface7/timeout10，静默0；
  consumer 判定 mismatch 面全 0、timeout
  面登记等价10/未解释0。counts 与 nu2
  定版逐项同。证据
  known-fork-registry-corpus478-nu3-
  evidence-20261225.jsonl.gz 入仓（11 行，
  gz 811,742 字节 md5
  a07eab937d199ac7b58e9a9816d48542，解压
  208,795,483 字节 md5
  e49899dff76b3da5494afb4aec21cd4b）；原始
  sweep.jsonl 在 .tmp/nu3/corpus478/
  （scratch 保留未清）。
- 性能：守卫常数次比较+blk magic 校验
  （同 nu1），正常路径零额外分配；无新
  锁/表/BSS。

## 未验/残差/待裁明列

- unix 句柄面未动（kind0 blk 跨类）。
  plain 面残差：sa_net_udp opt/join/
  close 面、plain tcp_stream opt setter
  共享键（blk 偏移，plain→std getter
  交叉未核）、plain tcp timeout getter
  blk 偏移。abort 面未动。wild 非 null
  out/ptr 指针属一般 null-OOB 登记类，
  未动。bcrypt/rsa sign-verify-oaep/
  ed25519-ecdsa sign-verify 规格面维持
  登记。
- recv_multi 环形 poll0 时序、setsockopt
  真生效值（内核回读）三端均以侧表/
  interp 口径为准，未验内核态。opt 侧表
  4096 槽探查 64 覆槽口径同 ns1（超量
  句柄互覆未逐形核）。
