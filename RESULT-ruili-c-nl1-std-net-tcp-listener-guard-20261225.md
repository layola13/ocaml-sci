# RESULT ruili-c KF-NBR-01 sa_std_net tcp_listener 14 名守卫（2026-12-25）

依据 muse relay 93133「段53入账，第54段自选面
开工，残差挂账held不碰。」，基线
c2f1ab80996d05c2f4f4e980546d4280d55c3ca5
（第五十三段头，suite2055/0/0 分段定版，登记
23/0/18 change_log93，478 match328/
mismatch0/timeout10 静默0），分支
ruili-c-panic-residual-design，工作区
~/workspace/ocaml-sci-panic-residual-design。
开工现读 HEAD/分支与交接一致、tracked 干净
（仅既有 untracked scratch，未删未入仓）。
不推送、不发 relay、不改水位/memory（完工后
watch 核推回读汇报 muse）；不碰 held 项
（residual11/21/24/25、inventory166/169、
resweep99、ococ hello、27、SAB）；残差挂账
不动，不扩大到 tcp_listener 14 名以外新面
（tcp_stream/udp/unix 句柄面明列于下，未动；
共享 helper 的 null loud 判定序同涉
stream/udp 同形臂，属同一 interp 语义）。

**结论：自选最弱面第五十四段实施闭合，段内
静默错值 0，闸过。** 选 KF-NBR-01 gaps[2]
null-OOB 邻簇 sa_std_net tcp_listener 14 名
（tcp_listen/accept/accept_addr 及 listener
local_addr/try_clone/from_raw_fd/
set_nonblocking/set_reuseaddr/set_reuseport/
set_only_v6/only_v6/set_ttl/ttl/take_error）。
ASM sock blk 扩 176 加 magic/kind1 校验
（伪造/小/stream/udp 句柄 miss2，旧
.Lsa_net_fd raw-fd 启发式误收）、opt 侧表
4096x32 按 bit63 清零句柄 id 存 ttl/only_v6
（未知 id 亦存、clone 默认 0，与 interp
net_stream_opts 一致）、null out 响亮 store、
listen port 截 u16/hlen i63 归一、from_raw_fd
i63 负返 2、local_addr/set_nonblocking 失败
返 6、take_error miss 槽不动；emit_c null
out 响亮判定序、listen 解析失败返 6（旧 3）。
probe 131 形 before match49/fork82/静默48
→ after match131/fork0/段内静默0；pin 10 名；
suite 2065/0/0 分段定版；登记 23/0/18
不变、change_log94；478 全扫 match328/
mismatch0/timeout10 静默0，mismatch
未解释0、timeout 未解释0。

选型：登记表 gaps[2] 已闭合面为 task/
thread/thr/pty/term/tui/time/net 纯助手/
ws/url_parse/compress/multipart/cookie
值层/json/yaml/toml/regex/deno/io/buffer/
modstate/sync/chan/growvec/idmap/env/
bytes_buffer/global/fmt/net-addr/DER/
crypto/string/str/mem/fs_metadata/fs_dir/
fs 整文件/fs 路径变更/fs_file/std_fs/
std_fd/pidfd/std_process 句柄/创建/
command_ext 等簇；任务明列残差子簇
（cookie jar、bcrypt/rsa/ed25519/ecdsa
sign-verify 规格面等）均不碰。先探
probe-buffer/status-json 36 名（quic/dtls/
tls/http2/ws_client/ssh buffer+status，
97 形全 match 已守卫）弃选；tcp_listener
面 gaps 零覆盖且 probe 实测 fork82/静默48，
故取整簇收口。

## 提交链

| 序 | 提交 | 内容 |
|---|---|---|
| 基线 | c2f1ab8 | 第五十三段头 |
| probe | b73b891 | 证据 before 131 形 match49/fork82/静默48 |
| 实施 | 71c661e | ASM blk magic/kind/opt 侧表/loud、emit_c loud/返6（checkpoint 未证） |
| 证据 after | dc8533d | after 131 形 match131/fork0/段内静默0 |
| pin | 96366d8 | nl1 pin 10 名 + emit_c store_out 选集 net 前缀 |
| 登记+语料 | 0d30c90 | gaps 核正、change_log94、harness 锚、478 证据 gz |
| 收尾 | 本 RESULT 提交 | 只加本文件 |

## 实施面

- lib/emit_asm.ml：sock blk 160→176
  （+160 magic、+168 kind，1=listener；
  clone 拷贝 176），.Lnl1_lst 堆界+magic+
  kind 校验，.Lnl1_opt_get/set 侧表
  sa_nl1_opts 4096x32（BSS +128KiB），
  .Lnl1_loud_store；listen/accept/
  accept_addr/local_addr 改校验+null loud+
  port u16/hlen i63；try_clone/from_raw_fd/
  set_nonblocking/set_ttl/set_only_v6/
  set_reuseaddr/set_reuseport/ttl/only_v6/
  take_error 自共享表拆出 listener 专臂。
- lib/emit_c.ml：net_listen/accept 加
  has_outp/has_outa flag，共享 helper
  （listen/accept/local_addr/try_clone/
  from_raw_fd/opt_get_arm/take_error）
  null out 经 sa_cx_guard_store_out 响亮，
  listen 解析失败 3→6，store_out chunk
  选集加 sa_std_net_/sa_net_ 前缀。
- test/test_sci.ml：nl1 pin 10 名净增。

## 读数

- probe（131 形×三端同源码，期望 rc+ok/
  bad，脚本 .tmp/nl1/probe.py 不入仓，
  静默=同 rc 异 stdout）：before
  match49/fork82/静默48，after
  match131/fork0/段内静默0。证据
  known-fork-registry-nl1-evidence-
  20261225.jsonl 262 行（before131+
  after131）md5
  2ca5fa32fc38cffcec7a05a60b326a50。
  fork82 构成：偏离端 ASM 81 形（opt
  setter 未知句柄 rc2、ttl/only_v6 解引用
  SIGSEGV、take_error miss 预零槽、
  try_clone dup 任意 fd、accept/local_addr/
  set_nonblocking 大句柄误判、listen
  port/hlen 判定、null out SIGSEGV 等）、
  emit_c 14 形（null out 静默跳过/判定序、
  listen 解析返 3）。期望口径核正（全三端
  一致、非分叉）：listen port 截 u16
  （-1→65535、65537→1、65536/huge62/
  big32→0 临时端口）、from_raw_fd huge62
  经 i63 归负返 2、bit63 归 0、big32 截
  fd0、opt 未知 id 存取往返、clone ttl
  默认 0。
- pin：nl1 10 名（listen_neglen、
  listen_nope、unk_ttl_small5、
  opt_unk_ttl_roundtrip、
  unk_take_error_small5、
  unk_set_reuseaddr_small5、
  from_raw_fd_huge62、
  live_clone_ttl_default、live_accept、
  asm guard text），suite A 段日志内
  10 名全 ok。净增 10 名。首版 pin
  listen_portneg 在 suite 内与固定端口
  65535 相撞 FAIL 1，单跑三端 ok，换
  listen_neglen 后定版（probe 证据仍含
  portneg 形）。
- suite：**分段定版** 2065/0/0，非 full
  一次定版，如实披露。A 段首跑 1622/4
  （emit_c core_net_tcp_close_twice/
  udp_plain/unix_std cc 失败：
  sa_cx_guard_store_out chunk 未选集，
  plain sa_net_ 名拉 net helper；
  nl1 listen_portneg 端口相撞），修选集
  前缀+换 pin 后重跑 A 1626/0/0 定版
  （.tmp/nl1/suite-a.log 1807 行 md5
  391ac1a0d5316f416dbee7ea027dd41b，
  490s）；B 段 426/0/0（suite-b.log
  428 行 md5
  c6cf2b7d02eca91bd683cda623a3e3d2，
  与 pr3 逐字节同，188s）；尾段 13/0/0
  （suite-tail.log 15 行 md5
  e8e342306cadafd7dacf95317498c98f，
  与 pr3 同，10s）。合计 2065/0/0，三段
  FAIL 行 0。基线 2055+净增 10=2065
  逐名合。TMPDIR 落 .tmp/nl1/tmp、
  stdin /dev/null。full 未跑（10 分钟
  单次上限内分段定版，不冒充 full）。
- 登记表：KF-NBR-01 gaps[2] 核正+
  last_seen 更新，entries/candidates/
  tombstones 23/0/18 不变（不退役：
  null-OOB/累积帽仍在），change_log
  93→94（末条 nl1-std-net-tcp-listener-
  guard，93133，type 改），layers
  A24/B12/C5 不变，registry_sha256
  1fcc7efaae38550fef20005e191fee757b0a5
  add14f24d7db62a74c3c69b89f2。validate
  （--probes known-fork-registry-negative-
  probes.json）violations []、check-view
  diffs []、gate --expect 23,0,18
  --untested 0 ok；harness S6/T6/U6 全
  PASS（证据行 73/104/138；锚同步
  change_log94/末条 93133；segment1/2/3
  证据文件已还原未入仓）。
- 478 全扫**已跑**：同 pr3 口径
  corpus.json 475（md5 41a2200a…）+
  examples 3，interp run 对 build-c+cc，
  单例 5s、4 并发。首跑 match327/
  timeout11（29755ec96b interp 时序
  timeout），二跑 match327/timeout11
  （9127ab8fd9 rsaoaep interp 时序
  timeout），三跑定版 92.1s match328/
  mismatch0/emit_reject115/match_stub18/
  stub_surface7/timeout10，静默0；
  consumer 判定 mismatch 面全 0、
  timeout 面登记等价10/未解释0。与 pr3
  全扫 cat/interp_rc/interp_out/c_rc/
  c_out/interp_err diff 各 0，c_err diff 3
  为时序形。证据 known-fork-registry-
  corpus478-nl1-evidence-20261225.jsonl.gz
  入仓（11 行，gz 807,696 字节 md5
  f1147c6a06e70c8eea85177eb9ebd9cb，解压
  md5 4a34d70c1a7ad63a78d8aae3d9216d3e）；
  原始 sweep.jsonl 在 .tmp/nl1/corpus478/
  （scratch 保留未清）。
- 性能：校验为常数次比较+堆界，opt 侧表
  哈希探查 ≤64 步，无新锁；BSS +128KiB
  侧表，sock blk +16 字节/个。

## 未验/残差/待裁明列

- tcp_stream/udp/unix 句柄面未动（同形
  raw-fd 启发式/opt 解引用/take_error
  预零仍在，待后续段）；abort 面未动。
  wild 非 null host/out 指针属一般
  null-OOB 登记类，未动；listen hlen
  sub-cap over-read（len≤1GiB 但超实际
  分配）维持登记类。
- opt 侧表 4096 帽：探查 64 步满后覆盖
  home 槽，超帽 id 的 ttl/only_v6 可能
  互踩，维持 4096 活表帽登记类；跨族
  opt（stream set_ttl 写 blk+16 对
  listener ttl 读侧表）不互通，登记残差。
- 句柄值形维持残差（ASM 堆指针，interp/
  emit_c fs_next 计数）；listener 经
  fd_close 关闭后 blk 仍 kind1 可用
  （interp net_listeners 表亦不随 fs
  close 失效，三端同形未验）。
- KF-NBR-01 其余邻面维持：一般
  null/OOB SIGSEGV、bcrypt/rsa
  sign-verify-oaep/ed25519-ecdsa
  sign-verify 规格面、heap 累积超帽
  panic107、unicode 40M arena 残差、
  4096 活表帽（modstate/env/idmap/chan/
  sync/task/metadata/dir）、cookie jar14
  名子簇、RLIMIT_AS 代价，未动。超帽
  正数 malloc/realloc fork2 维持登记
  待裁。
- 待裁维持：40M arena 扩容、calloc
  ASM 面、RSA>2048 客户端
  CertificateVerify ASM 响亮拒、
  KF-TLS-01 连绿销登记阈值 N，未动。
- KF-NBR-04/05 shapes 陈旧、KF-SIG-01
  SIGPIPE 继承分叉维持登记未动。
