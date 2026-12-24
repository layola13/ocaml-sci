# RESULT ruili-c KF-NBR-01 sa_cookie 值层守卫（2026-12-24）

依据 muse relay 90380「第三十一段b40f588
入账。第三十二段自选最弱面probe先行静默0门。
——muse」，基线
b40f5882bfada940aec5d0bc64d29025903e8554
（第三十一段头，suite1835/0/0，登记
23/0/18 change_log71，478 match328/
mismatch0/timeout10 静默0），分支
ruili-c-panic-residual-design，工作区
~/workspace/ocaml-sci-panic-residual-design。
开工现读 HEAD/分支与基线一致、tracked 干净
（既有 untracked scratch 不入仓不删）。
不推送、不发 relay、不改水位/memory（完工后
watch 核推回读汇报 muse）；不碰 held 项
（residual11/21/24/25、inventory166/169、
resweep99、ococ hello、27、SAB）；残差挂账
不动，不扩大到 sa_cookie 值层以外新面。

**结论：自选最弱面第三十二段实施闭合，段内
静默错值 0，闸过。** 选 KF-NBR-01 gaps[2]
null-OOB 邻簇 sa_cookie 值层 29 名
（last_error/parse_set_cookie/new/free/
name/value/domain/path/serialize/
serialize_pair/expires/max_age/flags/
same_site/is_host_only/set_domain/set_path/
set_expires/set_max_age/clear_expiry/
set_secure/set_http_only/set_partitioned/
set_same_site/is_expired/domain_match/
path_match/header_pair_count/
header_pair_at；jar 14 名为残差子簇，
现读 interp 分发为 29+14=43 名）。
方向以 interp 为准：len i63 归一
（Int64.to_int 截断，huge62 归负、bit63
归 0），负 len 为空串，超 DATA_MAX
（1073741824）或 null 正 len 返家族码
（parse/new/header_pair_at 返 0，
domain_match/path_match/header_pair_count
返 1），unknown 句柄返 2，判定序不变
（out 槽 null 先于 len、句柄先于 len），
set_secure/http_only/partitioned 的 on
全宽判非零。旧分叉：ASM parse/new/match/
pair len 无符号（负/huge62/bit63 parse
SIGSEGV，负 value/match/pair len 错过
空串，pair_at 超帽越界读，null 负 len
错 null-bytes err 文），set_flag 把 on
截 i32（bit63 作 off）；emit_c ck_bytes
未 i63 归一（huge62 超帽失败、new value
huge62 SIGSEGV），parse 超帽错
null-bytes err 文。probe 89 形 before
match62/fork27/静默21 → after match89/
fork0/段内静默0；pin 10 名；full suite
1845/0/0（首跑定版）；登记 23/0/18 不变、
change_log72；478 全扫 match328/
mismatch0/timeout10 静默0，mismatch
未解释0，timeout 未解释1（rsakeygen
时序边缘，见读数）。

选型：登记表 gaps[2] 已闭合面为
json/yaml/toml/regex/deno/io/buffer/
modstate/sync/chan/growvec/idmap/env/
bytes_buffer/global/fmt/net-addr/DER/
crypto/string/str/mem 等簇；sa_cookie
43 名为尚未覆盖的句柄+len 同构邻簇，
值层 29 名与 json 核心同形（句柄判定+
len 守卫+err 文），probe 实测
fork27/静默21 为可真推进最弱面，故取
值层整簇收口，jar 14 名明列残差。

## 提交链

| 序 | 提交 | 内容 |
|---|---|---|
| 基线 | b40f588 | 第三十一段头 |
| probe | f9336f1 | 证据 before，89 形 match62/fork27/静默21 |
| 实施 | c43c874 | ASM 六入口 i63+钳0+超帽、set_flag 全宽，emit_c ck_bytes i63+parse err 文，after 89/89 段内静默0 |
| pin | 95c4eb2 | ck1 pin 10 名，抽块单跑 10/10 |
| 登记+语料 | 5e77f3d | gaps 核正、change_log72、harness 锚、478 证据 gz |
| 收尾 | 本 RESULT 提交 | 只加本文件 |

## 实施面

- lib/emit_asm.ml：parse/new/domain_match/
  path_match/header_pair_count/
  header_pair_at 六入口 len shl/sar i63
  归一，负钳 0（空串），超 DATA_MAX 返
  家族码（parse 归 invalid err 文、
  new/pair_at 返 0、match/pair_count
  返 1），null 正 len 判定序不变；
  .Lck_set_flag on 改全宽 mov/test
  （旧 mov r12d, esi 截 i32）。
- lib/emit_c.ml：sa_cx_ck_bytes 入口
  i63 归一（其全部调用方 interp 均
  i63，含 set_domain/set_path）；
  parse 超帽 err 文归 invalid，
  仅 null 正 len 取 null-bytes 文。
- lib/interp.ml：未动（方向真值全在
  interp，无反向修）。

## 读数

- probe（89 形×三端同源码，期望 rc+
  ok/bad+内容打印，脚本 .tmp/ck1/probe.py
  不入仓，静默=同 rc 异 stdout，单形 8s
  上限、stdout 8192 字节限流捕获）：
  before match62/fork27/静默21——fork 含
  new value 负/huge62/bit63/null 负、
  parse 负/huge62/bit63 ASM SIGSEGV 与
  超帽/null 负 err 文、set_flag on
  bit63、domain/path match
  huge62/bit63/超帽/null、pair_count
  负/huge62/bit63/null、pair_at
  负/huge62/bit63/超帽。期望修正 3 形
  （new null name err 未置返 3、
  path_match 空 request flag0、
  pair_at move 形改写，修正后重跑
  before 定版，interp 89 形全 ok）。
  after match89/fork0/段内静默0，
  89 形全 ok。证据
  known-fork-registry-ck1-evidence-
  20261224.jsonl 178 行（before89+
  after89，stdout/stderr 截 512）md5
  e2cfdede5192e98fa0bab23534f250b6。
- pin：ck1 10 名（new value len
  huge62、parse len neg、parse len over
  err 文、set flag on bit63、domain
  match len huge62、path match req len
  neg、pair count len neg、pair at len
  neg、pair at len over、ASM 守卫文本
  锁），抽块单独核 10/10，suite 日志
  内 10 名全 ok。净增 10 名。
- full suite：首跑定版 1845/0/0
  （580.6s <10 分钟），日志
  .tmp/ck1/suite.log 2026 行 md5
  bd9e4352f30a5a81ca4b8817772c5a0b，
  尾行原文 `1845 passed; 0 failed;
  0 skipped`，rc0，FAIL 逐名 0，ck1
  10 名全 ok。基线 1835+净增 10=1845
  逐名合。无 flaky。TMPDIR 落
  .tmp/ck1/tmp、stdin /dev/null。
- 登记表：KF-NBR-01 gaps[2] 核正+
  last_seen 更新，entries/candidates/
  tombstones 23/0/18 不变（不退役：
  null-OOB/累积帽仍在），change_log
  71→72（末条 ck1-cookie-value-guard，
  90380，type 改），layers A24/B12/C5
  不变，registry_sha256（视图登记）
  ebd075a1bb000a137ebb23801dafbcb974d5
  956482c0a4ebe84c9c11f4db18a3。
  validate（--probes known-fork-registry-
  negative-probes.json）violations []、
  check-view diffs []、gate --expect
  23,0,18 --untested 0 ok；harness
  S6/T6/U6 全 PASS（证据行 73/96/138；
  锚同步 change_log72/末条 90380；
  segment1/2/3 证据文件已还原未入仓）。
- 478 全扫**已跑**：同 jw1 口径
  corpus.json 475（md5 41a2200a…）+
  examples 3，interp run 对 build-c+cc，
  单例 5s、4 并发。首跑定版 93.2s
  match328/mismatch0/emit_reject115/
  match_stub18/stub_surface7/timeout10，
  静默0；consumer 判定 mismatch 面全 0、
  timeout 面登记等价9/未解释1——未解释
  1 为 e4bc24474d rsakeygen_src interp
  完成而 c 端超时（jw1 该例 interp 超时
  c 完成，js1 两端超时登记等价），时序
  边缘非本段面，如实披露。与 jw1 全扫
  cat diff 0，interp_rc/interp_out/
  c_rc/c_out diff 各 1（即 rsakeygen），
  interp_stderr diff 0，c_stderr diff
  2 为 server_src 弱 stub 文时序形。
  证据 known-fork-registry-corpus478-
  ck1-evidence-20261224.jsonl.gz 入仓
  （11 行，gz 803,994 字节 md5
  1635cafa526e5bfa4591d7ff7baf1457，
  解压 md5
  b7484c7838384f3588e7ba3217a3b1da）；
  原始 sweep.jsonl 在 .tmp/ck1/corpus478/
  （scratch 保留未清）。
- 性能：守卫常数次比较，无锁无分配；
  suite 首跑 580.6s 对 jw1 定版 579.9s，
  同量级（净增 10 pin，机器负载差异内）。

## 未验/残差/待裁明列

- sa_cookie jar 14 名子簇（jar_new/
  jar_free/jar_set_policy/jar_policy/
  jar_store/jar_header/jar_count/jar_at/
  jar_clear/jar_evict_expired/jar_save/
  jar_load/jar_request_header/
  jar_store_response）未覆盖，登记残差
  待后续段（emit_c ck_bytes i63 已惠及
  set_domain/set_path，jar 入口 len
  守卫未验）。
- live 句柄 bit63 形：interp i63 截断
  命中活句柄，ASM 表查/emit_c 全宽
  miss，登记残差（同 json/yaml/toml/
  regex 句柄 bit63 类）；probe 未含此形。
- len 在 DATA_MAX 内但超实际 buffer 的
  sub-cap over-read（interp 界检被 try
  捕获返家族码、emit_c/ASM 越界读）属
  登记类，未动；probe 未含此形。
- ASM 值层 64 槽活表帽（第 65 个活
  cookie slot_new 返 0，interp/emit_c
  无帽）登记残差类（同 modstate/env/
  idmap/chan/sync 4096 活表帽类）；
  probe 未含此形。
- KF-NBR-01 其余邻面维持：一般
  null/OOB SIGSEGV、bcrypt/rsa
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
