# RESULT ruili-c KF-NBR-01 sa_yaml 守卫（2026-12-24）

依据 muse relay 90036「第二十八段 b2507f95
登记 suite1805/0。下一段 sa_yaml 同构面批准
自选实施。——muse」基线
b2507f95fcd625e2ce66006cc1536f9b036b9018
（第二十八段头，suite1805/0/0，sa_toml
全29名真修复，probe93 match93/fork0），分支
ruili-c-panic-residual-design，工作区
~/workspace/ocaml-sci-panic-residual-design。
开工现读 HEAD/分支与基线一致、tracked 干净
（既有 untracked scratch 不入仓不删）。
不推送、不发 relay、不改水位/memory（完工后
watch 核推回读汇报 muse）；不碰 held 项
（residual11/21/24/25、inventory166/169、
resweep99、ococ hello、27、SAB）；残差挂账
不动，不扩大到 sa_yaml 以外新面。

**结论：自选最弱面第二十九段实施闭合，段内
静默错值 0，闸过。** 选 KF-NBR-01 gaps[2]
null-OOB 邻簇 sa_yaml 全 31 名
（parse/parse_at/count_documents/new/free/
last_error/kind/get_string/get_i64/get_f64/
get_bool/array_len/table_len/
array_get_string/array_get_i64/table_key_at/
set_string/set_i64/set_f64/set_bool/set_null/
set_table/array_push_string/array_push_i64/
array_push_f64/array_push_bool/
array_push_null/array_push_table/remove/
stringify/to_json）。
方向以 interp 为准：len/plen/vlen/index i63
归一（Int64.to_int 截断，huge62 归负、bit63
归 0），负 plen/vlen 返 1（异于 toml 归一
空 path/value），parse 负 len err 返 0，
parse_at 负 index 空流 null root、非空返 0
err 空，超 DATA_MAX（1073741824）parse
返 0 err 空、其余返 1，doc 判定先于
plen/vlen、slot 预清序不变，idx 全宽有符号
不变。旧分叉：ASM len/plen/vlen/index 无符号
（parse/count 负 len SIGSEGV、getter 负 plen
miss、write check doc 前 1e6 帽、free(0)
命中空槽返 0、stringify/to_json 浮点 1.5
印 .5@）；emit_c len/plen/vlen/index 未 i63
归一且 snapshot 超 DATA_MAX panic101。
probe 127 形 before match85/fork42/静默24
→ after match127/fork0/段内静默0；pin
10 名；full suite 1815/0/0；登记 23/0/18
不变、change_log69；478 全扫 match328/
mismatch0/timeout10 未解释0。

选型：muse 90036 直接批准 sa_yaml 同构面，
登记表 gaps[2] 与第二十八段 RESULT 明列
sa_yaml 31 名未覆盖（emit_c snapshot 同
panic101 形、ASM plen 无符号），故取之，
不另选。

## 提交链

| 序 | 提交 | 内容 |
|---|---|---|
| 基线 | b2507f9 | 第二十八段头 |
| probe | f912bd1 | 证据 before，127 形 match85/fork42/静默24 |
| 实施 | 1d0a464 | ASM i63+doc 先判+free(0)+浮点 r10，emit_c i63+snapshot 哨兵，after 127/127 段内静默0 |
| pin | a29b270 | ya1 pin 10 名，抽块单跑 10/10 |
| 登记+语料 | 1a9a8c2 | gaps 核正、change_log69、harness 锚、478 证据 gz、probe after 证据 |
| 收尾 | 本 RESULT 提交 | 只加本文件 |

## 实施面

- lib/emit_asm.ml：.Ly_parse_common len/index
  i63 归一，负 len err 文返 0、超 DATA_MAX
  返 0 err 空、负 index 空流 null root 非空
  返 0 err 空；count_documents len i63 负/超帽
  返 1；.Ly_accessor_node plen i63 负/超帽
  返 1（doc 先判）；.Lyw_check 改 doc 先判、
  plen 有符号（<=0 返 1）、帽 1e6→DATA_MAX；
  stub 入口 plen/vlen i63，vlen 负/超帽返 1；
  .Lyw_do plen i63（remove 路径）；
  .Ly_find_doc 句柄 0 不命中空槽；
  .Lyw_out_f64 改读 shortest core 返回 r10
  （同 toml/json 调用形，旧读固定 rsp+16
  印 .5@），帧 88→160。
- lib/emit_c.ml：新增 sa_cx_yaml_i63（yaml
  单独声明时 toml 的 sa_cx_to_i63 不发射，
  故自备；保留名表同步）；parse/count/kind/
  get_string/get_scalar/array_get_string/
  array_get_i64/set_text/set_scalar/remove
  共 9 处 len/plen/vlen/index 入口 i63 归一；
  sa_cx_yaml_snapshot 内再归一，超 DATA_MAX
  不再 panic101，改 out_len=-1 哨兵，getter/
  setter/remove 释放拷贝返 1，parse 超帽
  返 0 err 空、count 超帽返 1。句柄不归一
  （live 句柄 bit63 形登记残差）。
- lib/interp.ml：方向真值，未动。

## 读数

- probe（127 形×三端同源码，期望 rc+
  ok/bad+slot/内容打印，脚本 .tmp/ya1/
  probe.py 不入仓，静默=同 rc 异 stdout，
  单形 8s 上限、stdout 8192 字节限流
  捕获）：before match85/fork42/静默24
  ——fork 含 parse/parse_at/count 负 len 与
  huge62 ASM SIGSEGV、count/kind/get_i64/
  set_string/push plen/vlen huge62/over
  emit_c panic101、parse_at neg/huge62/
  bit63、kind/get_string/table_len/
  table_key_at plen neg/bit63、free(0)、
  set_string vlen bit63、unknown plen neg
  doc 序、stringify/to_json 浮点 .5@。
  after match127/fork0/段内静默0，127 形
  全 ok。证据 known-fork-registry-ya1-
  evidence-20261224.jsonl 254 行（before127+
  after127，stdout/stderr 截 512）md5
  ace05a8e7a3ef0650b71db5886702e7a。
- pin：ya1 10 名（parse len bit63、parse_at
  index huge62、count len over、kind plen
  neg、kind plen bit63、free unknown 零、
  set_string vlen bit63、set_string unknown
  plen neg、stringify 浮点、ASM 守卫文本锁），
  抽块单独编译跑 10/10（.tmp/ya1/pin_only），
  suite 日志内 10 名全 ok。净增 10 名。
- full suite：首跑即定版，日志
  .tmp/ya1/suite.log 1996 行 md5
  5f1ec67d5c7e87f8ecab28fe3bb4dfe3，尾行
  原文 `1815 passed; 0 failed; 0 skipped`，
  rc0，563s <10 分钟，FAIL 逐名 0。
  基线 1805+净增 10=1815 逐名合。TMPDIR
  落 .tmp/ya1/tmp、stdin /dev/null。无
  flaky、无首跑失败。
- 登记表：KF-NBR-01 gaps[2] 核正+
  last_seen 更新，entries/candidates/
  tombstones 23/0/18 不变（不退役：
  null-OOB/累积帽仍在），change_log
  68→69（末条 ya1-yaml-guard，90036，
  type 改），layers A24/B12/C5 不变，
  registry_sha256（视图登记）
  5924cbd738e2cc0e633c54c568d8b0751bda172
  fa066072f5895ffd50ff21a8b。
  validate（--probes known-fork-registry-
  negative-probes.json）violations []、
  check-view diffs []、gate --expect
  23,0,18 --untested 0 ok；harness
  S6/T6/U6 全 PASS（证据行 73/96/138；
  锚同步 change_log69/末条 90036；
  segment1/2/3 证据文件已还原未入仓）。
- 478 全扫**已跑**：同 to1 口径
  corpus.json 475（md5 41a2200a…）+
  examples 3，interp run 对 build-c+cc，
  单例 5s、4 并发。首跑即定版 93.9s
  match328/mismatch0/emit_reject115/
  match_stub18/stub_surface7/timeout10，
  静默0；consumer 判定 mismatch 面全 0、
  timeout 面登记等价10/未解释0。与 to1
  全扫 cat/rc/stdout/interp_stderr 逐名
  diff 0（c_stderr diff 2 为 weak-stub
  重复文时序形）。证据 known-fork-registry-
  corpus478-ya1-evidence-20261224.jsonl.gz
  入仓（11 行，gz 823,865 字节 md5
  54e37835d2491dc0cdbc8cea60a994be，解压
  md5 12024a594ac648e7b972807a31126f07）；
  原始 sweep.jsonl 在 .tmp/ya1/corpus478/
  （scratch 保留未清）。
- 性能：守卫常数次比较，无锁无分配；
  suite 563s 对 to1 555.1s，同量级
  （净增 10 pin，机器负载差异内）。

## 未验/残差/待裁明列

- live 句柄 bit63 形：interp i63 截断命中
  活句柄，ASM/emit_c 全宽 miss，登记残差
  （同 toml/regex 句柄 bit63 类）；probe
  未含此形。
- len/plen/vlen 在 DATA_MAX 内但超实际
  buffer 的 sub-cap over-read（interp
  panic101 界被 try 捕获返 1/0、emit_c/ASM
  越界读）属登记类，未动；probe 未含此形。
  ASM write plen/vlen 帽由 1e6 放至
  DATA_MAX 与 interp/emit_c 同界，真实
  >1e6 path/value 现三端同行。
- ASM 活表 64 doc 帽（sa_yaml_tab 64 槽，
  满返 0 句柄；interp/emit_c 无帽）登记
  残差，未动；probe 未含此形。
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
