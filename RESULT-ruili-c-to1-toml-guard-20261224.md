# RESULT ruili-c KF-NBR-01 sa_toml 守卫（2026-12-24）

依据 muse relay 89951「第二十七段入账。
二十八自选。——muse」基线
2fd7dc22cee85654d924a2343d74e0eab0eda787
（第二十七段头，suite1795/0/0，登记
23/0/18 change_log67，478 match328/
mismatch0/timeout10/静默0），分支
ruili-c-panic-residual-design，工作区
~/workspace/ocaml-sci-panic-residual-design。
开工现读 HEAD/分支与基线一致、tracked 干净
（既有 untracked scratch 不入仓不删）。
不推送、不发 relay、不改水位（完工后 watch
核推回读汇报 muse）；不碰 held 项
（residual11/21/24/25、inventory166/169、
resweep99、ococ hello、27、SAB）；残差挂账
不动（live 句柄 bit63、replace 超 65528
截断、sub-cap over-read、bcrypt/rsa 规格面、
heap 超帽 panic107、unicode 40M arena、
4096 活表帽、超帽 malloc/realloc fork2、
40M arena 扩容、calloc ASM 面、RSA>2048、
KF-TLS-01 阈值、KF-NBR-04/05、KF-SIG-01）。

**结论：自选最弱面第二十八段实施闭合，段内
静默错值 0，闸过。** 选 KF-NBR-01 gaps[2]
null-OOB 邻簇 sa_toml 全 29 名
（parse/new/free/last_error/kind/
get_string/get_datetime/get_i64/get_f64/
get_bool/array_len/table_len/
array_get_string/array_get_i64/table_key_at/
set_string/set_datetime/set_i64/set_f64/
set_bool/set_table/remove/
array_push_string/array_push_datetime/
array_push_i64/array_push_f64/
array_push_bool/array_push_table/stringify）。
方向以 interp 为准：len/plen/vlen i63 归一
（Int64.to_int 截断，huge62 归负、bit63
归 0），负 plen/vlen 归一空 path/value，
parse 负 len err 返 0，超 DATA_MAX
（1073741824）parse 返 0、其余返 1，
slot 预清与 doc 判定序不变。旧分叉：ASM
plen/vlen 无符号（setter 负 plen/vlen
SIGSEGV 7 形、getter 负 plen 错 root/miss、
parse bit63 len 返 0）；emit_c len/plen/vlen
未 i63 归一且 snapshot 超 DATA_MAX
panic101（huge62/over plen/vlen 6 形）。
probe 93 形 before match72/fork21/静默8
→ after match93/fork0/段内静默0；pin
10 名；full suite 1805/0/0；登记 23/0/18
不变、change_log68；478 全扫 match328/
mismatch0/timeout10 未解释0。

选型排除（现读登记表 23/0/18 后）：
KF-DIR-05 held 随166；KF-LDN-01/02
writev/sendmsg 待实施批；KF-SIG-01 SIGPIPE
翻向无裁定；KF-NBR-04/05 shapes 陈旧纯证据；
PAN/TMO 登记等价与 flaky 无真推进面；
KF-TLS-01 残差待裁；bcrypt/rsa
sign-verify-oaep/ed25519-ecdsa sign-verify
规格面残差挂账。前段已覆盖 mem_copy/null
helpers/unicode/malloc/sa_str/sa_string
检索+产出/crypto hash+余簇/DER/net 地址/
sa_fmt/sa_global/sa_bytes_buffer/sa_env/
sa_idmap/sa_idset/sa_growvec/sa_chan/
sa_sync/sa_modstate/buffer 句柄/sa_io/
sa_deno/sa_regex。sa_time 确定性簇侦查
（.tmp/tm1 旧 scratch）90 形 match88/
fork2/静默0 已强；sa_math 特殊值面、
sa_keyring 外部 OS 面、sa_num_checked
三端已同形、sa_json 64 名过大、sa_cookie
jar 文件面，不取。sa_toml 全 29 名确定性
纯面、与 sa_yaml 同构但先取 toml，probe
93 形 fork21/静默8 为未覆盖邻簇最弱，
故取 sa_toml。

## 提交链

| 序 | 提交 | 内容 |
|---|---|---|
| 基线 | 2fd7dc2 | 第二十七段头 |
| probe | 05dd1f0 | 证据 before，93 形 match72/fork21/静默8 |
| 实施 | e7e00d5 | ASM plen/vlen i63 钳0/超帽返1、parse len i63，emit_c i63+snapshot 哨兵，after 93/93 段内静默0 |
| pin | 1c88bf8 | to1 pin 10 名，抽块单跑 10/10 |
| 登记+语料 | 861bda8 | gaps 核正、change_log68、harness 锚、478 证据 gz、probe after 证据 |
| 收尾 | 本 RESULT 提交 | 只加本文件 |

## 实施面

- lib/emit_asm.ml：24 名 plen 入口 i63 归一
  （shl1/sar1）负钳 0，path_ok/go 处超
  DATA_MAX 返 invalid 1（doc 判定后）；
  set/push text 四名 vlen 同形（val_ok 处
  超帽返 1）；parse len i63 归一，负走
  invalid err 文、null 正 len 同文、超
  DATA_MAX 返 0 且 err 空（interp 捕获形）。
- lib/emit_c.ml：新增 sa_cx_to_i63（同
  sa_cx_rx_i63 形）；parse/kind/get_text/
  get_scalar/array_get_string/array_get_i64/
  table_key_at/set_text/set_scalar/set_table/
  push_table/remove 共 11 处 plen（+set_text
  vlen）入口 i63 归一；sa_cx_toml_snapshot
  内再归一，超 DATA_MAX 不再 panic101，
  改 out_len=-1 哨兵，getter 在 doc/null
  判定后返 1、setter 释放拷贝返 1，parse
  超帽返 0 err 空。句柄不归一（live 句柄
  bit63 形登记残差）。
- lib/interp.ml：方向真值，未动。

## 读数

- probe（93 形×三端同源码，期望 rc+
  ok/bad+slot/内容打印，脚本 .tmp/to1/
  probe.py 不入仓，静默=同 rc 异 stdout，
  单形 8s 上限、stdout 8192 字节限流
  捕获）：before match72/fork21/静默8
  ——静默含 parse len bit63、kind plen
  neg/bit63、kind null path neg、table_len
  plen neg、table_key_at plen neg、
  set_string vlen bit63、set_string null
  val neg；fork 其余为 kind/get_i64 plen
  huge62/over emit_c panic101、set_string
  vlen neg/plen neg 与 set_i64/set_table/
  remove/push plen/vlen neg ASM SIGSEGV、
  set_string vlen huge62/over。after
  match93/fork0/段内静默0，93 形全 ok。
  证据 known-fork-registry-to1-evidence-
  20261224.jsonl 186 行（before93+after93，
  stdout/stderr 截 512）md5
  6b14448e60411c41e0951f6ecaac1fe2。
- pin：to1 10 名（parse len bit63、kind
  plen neg、kind plen huge62、kind plen
  over、table_len plen neg、table_key_at
  plen neg、set_string vlen neg、set_string
  vlen bit63、set_string plen neg、ASM
  守卫文本锁），抽块单独编译跑 10/10
  （.tmp/to1/pin_only），suite 日志内 10 名
  全 ok。净增 10 名。
- full suite：首跑即定版，日志
  .tmp/to1/suite.log 1987 行 md5
  664ad0cab241b3e7626791da85010511，尾行
  原文 `1805 passed; 0 failed; 0 skipped`，
  rc0，555.1s <10 分钟，FAIL 逐名 0。
  基线 1795+净增 10=1805 逐名合。TMPDIR
  落 .tmp/to1/tmp、stdin /dev/null。无
  flaky、无首跑失败。
- 登记表：KF-NBR-01 gaps[2] 核正+
  last_seen 更新，entries/candidates/
  tombstones 23/0/18 不变（不退役：
  null-OOB/累积帽仍在），change_log
  67→68（末条 to1-toml-guard，89951，
  type 改），layers A24/B12/C5 不变，
  registry_sha256（视图登记）
  945edb91950947947466c91f43b84c9d8c23daa2
  b8352c82e08bb1a7c890a0e8。
  validate（--probes known-fork-registry-
  negative-probes.json）violations []、
  check-view diffs []、gate --expect
  23,0,18 --untested 0 ok；harness
  S6/T6/U6 全 PASS（证据行 73/96/138；
  锚同步 change_log68/末条 89951；
  segment1/2/3 证据文件已还原未入仓）。
- 478 全扫**已跑**：同 rx1 口径
  corpus.json 475（md5 41a2200a…）+
  examples 3，interp run 对 build-c+cc，
  单例 5s、4 并发。首跑即定版 93.5s
  match328/mismatch0/emit_reject115/
  match_stub18/stub_surface7/timeout10，
  静默0；consumer 判定 mismatch 面全 0、
  timeout 面登记等价10/未解释0。与 rx1
  全扫 cat/rc/stdout/interp_stderr 逐名
  diff 0（c_stderr diff 2 为 weak-stub
  重复文时序形）。证据 known-fork-registry-
  corpus478-to1-evidence-20261224.jsonl.gz
  入仓（11 行，gz 831,076 字节 md5
  0917a309270e12c7647deb17753a5a29，解压
  md5 5d842e1c8e40a354f35ced79b4036522）；
  原始 sweep.jsonl 在 .tmp/to1/corpus478/
  （scratch 保留未清）。
- 性能：守卫常数次比较，无锁无分配；
  suite 555.1s 对 rx1 558.6s，同量级
  （净增 10 pin，机器负载差异内）。

## 未验/残差/待裁明列

- live 句柄 bit63 形：interp i63 截断命中
  活句柄，ASM/emit_c 全宽 miss，登记残差
  （同 idmap/regex 句柄 bit63 类）；probe
  未含此形。
- len/plen/vlen 在 DATA_MAX 内但超实际
  buffer 的 sub-cap over-read（interp
  panic101 界被 try 捕获返 1/0、emit_c/ASM
  越界读）属登记类，未动；probe 未含此形。
- sa_yaml 同构面（31 名，emit_c snapshot
  同 panic101 形、ASM plen 无符号）未动，
  为后续自选候选；本段只做 sa_toml。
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
