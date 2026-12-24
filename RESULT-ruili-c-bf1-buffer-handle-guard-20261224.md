# RESULT ruili-c KF-NBR-01 buffer 句柄守卫（2026-12-24）

依据 muse relay 89550「第二十三段aabe64ac
入账。第二十四段自选最弱面即开工。」
基线 aabe64acee861fe17ea6779fb7b72d02ada638f1
（第二十三段头，suite1755/0/0，登记
23/0/18 change_log63，478 match328/
mismatch0/timeout10/静默0），分支
ruili-c-panic-residual-design，工作区
~/workspace/ocaml-sci-panic-residual-design。
开工现读 HEAD/分支与基线一致、tracked 干净
（既有 untracked scratch 不入仓不删）。
不推送、不发 relay、不改水位（完工后 watch
核推回读汇报 muse）；不碰 held 项
（residual11/21/24/25、inventory166/169、
resweep99、ococ hello、27、SAB）；残差挂账
不动（一般 null/OOB、bcrypt/rsa
sign-verify-oaep、ed25519/ecdsa
sign-verify 规格面、heap 超帽 panic107、
40M arena、超帽 fork2、calloc、i63 一般形、
4096 活表帽）。

**结论：自选最弱面第二十四段实施闭合，段内
静默错值 0，闸过。** 选 KF-NBR-01 gaps[2]
null-OOB 邻簇 buffer 句柄十名
（sa_fmt_buffer_data/len/free/write_to、
sa_io_buffer_data/len/free、
sa_time_buffer_data/len/free）。方向以
interp 为准：三 trio 共享 fmt_buffers 表，
unknown data null/len0、fmt/io free 返 0、
time free 返 2，live 跨族同读（fmt/string/
time 生产者句柄任一 trio 可读），free 后
全族 dead（data null/len0、time 二 free
返 2、fmt/io 返 0），write_to live wh1 写
内容、wh0/unknown/dead 返 2。旧分叉：ASM
fmt/io trio 无校验（unknown len SIGSEGV、
data 返 h+16、free no-op dead 仍读），time
trio magic 独占（fmt/string 句柄被拒、data
null 后解引用 SIGSEGV），write_to 读
[h+8]（time 句柄 len=magic 巨量写）。
probe 75 形 before match38/fork37/静默20
→ after match74/fork1（p74 wh3 残差）/段内
静默0；pin 10 名；full suite 1765/0/0
（首跑 1764/1 回归修正披露见下）；登记
23/0/18 不变、change_log64；478 全扫
match328/mismatch0/timeout10 未解释0。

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
sa_bytes_buffer/sa_env/sa_idmap/sa_idset/
sa_growvec/sa_chan/sa_sync/sa_modstate；
buffer 句柄十名为未覆盖邻簇（fm1 只覆
sa_fmt 产出/into，未覆 buffer trio；
time trio 旧 magic 校验与共享表语义
冲突），方向已锁可真推进；一般 null-OOB
与累积超帽维持登记。sa_deno atob/btoa
null 正 len 方向未锁、sa_keyring 外部 OS
面、sa_num_checked 三端已同形，本段不取。

## 提交链

| 序 | 提交 | 内容 |
|---|---|---|
| 基线 | aabe64a | 第二十三段头 |
| probe | 39c3e6d | 证据 before，75 形 match38/fork37/静默20 |
| 实施 | da07947 | ASM 统一描述符校验+free 毒化，after 74/75 段内静默0 |
| pin | 9ec592b | bf1 pin 10 名，抽块单跑 10/10 |
| 修正 | ddd3d64 | 校验器收 cap>=len 形（sp1 replace 回归），证据 after 定版 |
| 登记+语料 | 023123c | gaps 核正、change_log64、harness 锚、478 证据 gz |
| 收尾 | 本 RESULT 提交 | 只加本文件 |

## 实施面

- lib/emit_asm.ml：共享描述符校验器
  .Ltime_buf_valid 扩为十名共用——heap
  偏移 <=heap_cap-24 且 8 mod 16、
  [h]=len（0<=len<=heap_cap）、
  [h+8]=cap>=len（fmt/string/io 形，
  replace patch len 于估算 cap 下）或
  [h+8]=magic 1179992660（time 形）；
  fmt/io/time 三 trio data/len 走校验
  （bad 返 null/0），free 校验后毒化
  [h]=-1/[h+8]=0（fmt/io 恒返 0、time
  bad 返 2 并置 last_error 旧形保留）；
  write_to 先校验、len 取 [h]（旧 [h+8]）；
  io read_line 生产者盖 [h+8]=len。
  校验器界由旧 16MiB 改 heap_cap
  （1090519040，PQ7 扩帽后描述符可超
  16MiB 偏移）。
- lib/interp.ml、lib/emit_c.ml：未动
  （方向真值，共享表本就同形）。

## 读数

- probe（75 形×三端同源码，期望 rc+
  ok/bad，脚本 .tmp/bf1/probe.py 不入仓，
  静默=同 rc 异 stdout，单形 8s 上限、
  stdout 8192 字节限流捕获防巨量写）：
  before match38/fork37/静默20——静默20
  为 unknown data 返 h+16、free 后 dead
  仍读、write dead 仍写、wh3 残差；
  fork 其余为 unknown len SIGSEGV、
  fmt/string 句柄经 time trio data null
  解引用 SIGSEGV、write time 句柄巨量
  写被限流杀（rc-9）、write unknown
  SIGSEGV。after match74/fork1/段内
  静默0，唯一 fork p74 write_live_wh3
  为 wh3 残差（interp net 句柄查无返 2，
  ASM raw fd3 写失败返 6）。证据
  known-fork-registry-bf1-evidence-
  20261224.jsonl 150 行（before75+
  after75）md5 9ce717391d08b4d407b7d81
  13d018a69。
- pin：bf1 10 名（unknown fmt len999、
  unknown time free999、live fmt via
  time、live time via fmt、free fmt via
  time dead、free time via fmt dead、
  empty fmt_bytes、write time live、
  write dead、ASM 守卫文本锁），抽块
  单独编译跑 10/10（.tmp/bf1/pin_only），
  suite 日志内 10 名全 ok。净增 10 名。
- full suite：首跑 1764/1/0，FAIL 逐名
  sp1 replace nlen rlen neg——真回归：
  replace 描述符 [h]=实际 len、
  [h+8]=估算 cap，初版校验器要求
  [h+8]==len 误拒；修正收 cap>=len 形，
  sp1 抽块复跑 ok、bf1 pin 复跑 10/10、
  probe after 复跑 74/75。定版跑日志
  .tmp/bf1/suite2.log 1946 行 md5
  1420c6bf4cb23ef1f29c10234bb72c12，
  尾行原文 `1765 passed; 0 failed; 0
  skipped`，rc0，540.2s <10 分钟，FAIL
  逐名 0。基线 1755+净增 10=1765 逐名
  合。TMPDIR 落 .tmp/bf1/tmp。无 flaky
  FAIL（首跑 1 FAIL 为本段回归已修，
  非 flaky）。
- 登记表：KF-NBR-01 gaps[2] 核正+
  last_seen 更新，entries/candidates/
  tombstones 23/0/18 不变（不退役：
  null-OOB/累积帽仍在），change_log
  63→64（末条 bf1-buffer-handle-guard，
  89550，type 改），layers A24/B12/C5
  不变，registry_sha256（视图登记）
  12ec67ce46b91703c41a6676179f9b7e9a7c
  c34a499fbdb3017631cd78111c33。
  validate（--probes known-fork-registry-
  negative-probes.json）violations []、
  check-view diffs []、gate --expect
  23,0,18 --untested 0 ok；harness
  S6/T6/U6 全 PASS（证据行 73/104/138；
  锚同步 change_log64/末条 89550；
  segment1/2/3 证据文件已还原未入仓）。
- 478 全扫**已跑**：同 ms1 口径
  corpus.json 475（md5 41a2200a…）+
  examples 3，interp run 对 build-c+cc，
  单例 5s、4 并发。首跑即定版 94.4s
  match328/mismatch0/emit_reject115/
  match_stub18/stub_surface7/timeout10，
  静默0；consumer 判定 mismatch 面全 0、
  timeout 面登记等价10/未解释0。与 ms1
  全扫 cat/rc/stdout 逐名 diff 0
  （c_stderr diff 3 为 server_src
  weak-stub 重复文时序形）。无 flaky。
  证据 known-fork-registry-corpus478-
  bf1-evidence-20261224.jsonl.gz 入仓
  （11 行，gz 811,724 字节 md5
  81411612a5a16bdfce9cda7dda93ee33，
  解压 md5 6776c1e2ffca5413bdf5296bbc
  6f403e）；原始 sweep.jsonl 在
  .tmp/bf1/corpus478/（scratch 保留
  未清）。
- 性能：校验器常数次内存读，无锁无分配；
  suite 540.2s 对 ms1 536.1s，同量级无
  回退读数（净增 10 pin）。

## 未验/残差/待裁明列

- write_to wh 形：wh3（及一般 wh>2 非
  net 句柄）interp 查 net 表无返 2、ASM
  raw fd 写失败返 6（p74 实测静默），
  net 句柄真写面未动，残差登记待裁。
- wild heap 描述符：heap 内 8 mod 16
  偏移且 [h]/[h+8] 巧合 cap>=len 形
  仍被认活（同旧 time magic 校验级），
  一般 null-OOB/wild ptr 维持登记。
- KF-NBR-01 其余邻面维持：一般
  null/OOB SIGSEGV（含 sa_deno atob/btoa
  null 方向未锁）、bcrypt/rsa
  sign-verify-oaep/ed25519-ecdsa
  sign-verify 规格面、heap 累积超帽
  panic107、unicode 40M arena 残差、
  4096 活表帽（modstate/env/idmap/
  chan/sync）、RLIMIT_AS 代价，未动。
  超帽正数 malloc/realloc fork2 维持
  登记待裁。
- 待裁维持：40M arena 扩容、calloc
  ASM 面、RSA>2048 客户端
  CertificateVerify ASM 响亮拒、
  KF-TLS-01 连绿销登记阈值 N，未动。
- KF-NBR-04/05 shapes 陈旧、KF-SIG-01
  SIGPIPE 继承分叉维持登记未动。
