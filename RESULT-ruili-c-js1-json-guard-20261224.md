# RESULT ruili-c KF-NBR-01 sa_json 核心守卫（2026-12-24）

依据 muse relay 90161「第二十九段7be8327e
登记。第三十段自选同构面，probe先行静默0门。
——muse」兼 90152 例行催报，基线
7be8327e8dc69b2f9bda0a6736f32b072190b22b
（第二十九段头，suite1815/0/0，登记
23/0/18 change_log69，478 match328/
mismatch0/timeout10 静默0），分支
ruili-c-panic-residual-design，工作区
~/workspace/ocaml-sci-panic-residual-design。
开工现读 HEAD/分支与基线一致、tracked 干净
（既有 untracked scratch 不入仓不删）。
不推送、不发 relay、不改水位/memory（完工后
watch 核推回读汇报 muse）；不碰 held 项
（residual11/21/24/25、inventory166/169、
resweep99、ococ hello、27、SAB）；残差挂账
不动，不扩大到 sa_json 核心以外新面。

**结论：自选最弱面第三十段实施闭合，段内
静默错值 0，闸过。** 选 KF-NBR-01 gaps[2]
null-OOB 邻簇 sa_json 核心 33 名
（parse/kind/object_get/array_get/
object_key_at/object_get_string/
object_get_bool/as_bool/object_get_i64/
as_i64/object_get_f64/as_f64/
object_set_string/object_set_i64/
object_set_f64/object_set_bool/
object_set_null/object_set_node/
object_remove/array_push_string/
array_push_i64/array_push_f64/
array_push_bool/array_push_null/
array_push_node/string_ptr/string_len/
value_count/free/stringify/buffer_data/
buffer_len/buffer_free；writer 20 名与
scanner/stream 10 名为独立子簇，本段未覆盖，
登记残差）。方向以 interp 为准：
len/klen/vlen/index i63 归一（Int64.to_int
截断，huge62 归负、bit63 归 0），负
klen/vlen 为空 key/value，klen 0 或超
DATA_MAX（1073741824）或 null 正 len 返
家族码（object_get/get_string/set/remove
返 1，get_bool/i64/f64 返 3），parse 负/
超帽 len 返 0，句柄/kind 判定序不变。
唯一反向修 interp 并披露：get_bool/i64/f64
空 key/不可读 key 旧 interp 未捕获
Not_found 崩（Fatal rc2），ASM/emit_c 已返
3，修 interp 对齐返 3。旧分叉：ASM
len/klen/vlen/index 无符号且 unwrap/free/
buffer 野句柄直接解引用（parse 负 len、
set/push 负 vlen、负/bit63 句柄 SIGSEGV，
负 klen 错过空 key）；emit_c 核心
len/klen/vlen/index 未 i63 归一（huge62/
bit63 分叉）。probe 140 形 before
match91/fork49/静默24 → after match140/
fork0/段内静默0；pin 10 名；full suite
1825/0/0；登记 23/0/18 不变、
change_log70；478 全扫 match328/
mismatch0/timeout10 未解释0。

选型：登记表 gaps[2] 已覆盖 sa_yaml/
sa_toml/sa_regex 等同构文档簇，sa_json
核心 DOM 与 yaml/toml 同构（parse+key
访问+set/push+stringify）且未覆盖，
probe 实测 fork49/静默24 为可真推进最弱
面，故取之；writer/scanner/stream 与核心
判定序/句柄形不同，留作后续子簇不混段。

## 提交链

| 序 | 提交 | 内容 |
|---|---|---|
| 基线 | 7be8327 | 第二十九段头 |
| probe | 0c83f38 | 证据 before，140 形 match91/fork49/静默24 |
| 实施 | d7ee94e | ASM i63+家族码+堆区守卫，emit_c 核心 i63，interp 空 key 返 3，after 140/140 段内静默0 |
| pin | 0e3709c | js1 pin 10 名，抽块单跑 10/10 |
| 登记+语料 | 9cf5f6e | gaps 核正、change_log70、harness 锚、478 证据 gz、probe after 证据 |
| 收尾 | 本 RESULT 提交 | 只加本文件 |

## 实施面

- lib/emit_asm.ml：.Ljson_unwrap 加堆区
  范围守卫（sa_heap..sa_heap+1090519040，
  野/负/bit63 句柄不再解引用）；parse len
  i63，<=0 或超 DATA_MAX 返 0；object_get/
  get_string/get_bool/get_i64/get_f64/
  set_node/set_string/remove 共 8 处 klen
  i63 守卫（负归空 key、0/超帽/null 正 len
  返家族码，判定序与 interp 同）；array_get/
  object_key_at index i63；set_i64/f64/bool/
  null 入口 klen i63 守卫，.Ljson_set_common
  接受 len0 空 key；set_string 先判 klen、
  再判句柄/kind、后判 vlen（负归空 value、
  超帽/null 正 len 返 1、未知句柄返 2）；
  array_push_string 先判句柄/kind 后判 vlen
  同形；sa_json_free/buffer_data/len/free
  堆区守卫后才读 magic。
- lib/emit_c.ml：新增 sa_cx_json_i63（json
  单独声明时 toml/yaml 的 i63 不发射，故
  自备；保留名表同步）；parse/object_get/
  array_get/object_key_at/obj_child（get_
  string/bool/i64/f64 共用）/make_child
  （set/push string vlen）/object_set/
  object_remove 共 8 处 len/klen/vlen/index
  入口 i63 归一。writer/scanner/stream
  入口未动。
- lib/interp.ml：get_bool/i64/f64 三臂
  klen=0 与 key 不可读由 raise Not_found
  （未捕获崩）改 None，落既有 miss 返 3；
  其余方向真值未动。

## 读数

- probe（140 形×三端同源码，期望 rc+
  ok/bad+slot/内容打印，脚本 .tmp/js1/
  probe.py 不入仓，静默=同 rc 异 stdout，
  单形 8s 上限、stdout 8192 字节限流
  捕获）：before match91/fork49/静默24
  ——fork 含 parse 负 len、kind/free 负与
  bit63 句柄、set/push 负 vlen ASM
  SIGSEGV，obj_get/get_string/get_bool/
  get_i64/get_f64/remove klen neg/huge62/
  bit63/over，arr_get/key_at idx bit63，
  get_bool/i64/f64 klen bit63/over interp
  Not_found 崩，set_string vlen huge62/
  bit63/over、klen bit63/over，push_string
  vlen huge62/over。期望修正 3 形
  （p059 get_string unknown klen neg 实为
  2 非 1、p066/p067 as_bool slot 预置，
  before 均为三端同 bad 的 match，计数
  不变，证据行保留原文）。after
  match140/fork0/段内静默0，140 形全 ok。
  证据 known-fork-registry-js1-evidence-
  20261224.jsonl 280 行（before140+
  after140，stdout/stderr 截 512）md5
  d1a80a5e5a5cf71e66fa5db2341ff904。
- pin：js1 10 名（parse len neg5、kind neg
  句柄、obj_get klen huge62、arr_get idx
  bit63、get_i64 klen bit63、set_string
  vlen bit63、set_string klen neg、remove
  klen neg、push_string vlen over、ASM
  守卫文本锁），抽块单独编译跑 10/10
  （.tmp/js1/pin_only），suite 日志内 10 名
  全 ok。净增 10 名。
- full suite：首跑即定版，日志
  .tmp/js1/suite.log 2006 行 md5
  ff0dcc0e18add9510f5265d07ac49691，尾行
  原文 `1825 passed; 0 failed; 0 skipped`，
  rc0，565s <10 分钟，FAIL 逐名 0。
  基线 1815+净增 10=1825 逐名合。TMPDIR
  落 .tmp/js1/tmp、stdin /dev/null。无
  flaky、无首跑失败。
- 登记表：KF-NBR-01 gaps[2] 核正+
  last_seen 更新，entries/candidates/
  tombstones 23/0/18 不变（不退役：
  null-OOB/累积帽仍在），change_log
  69→70（末条 js1-json-guard，90161，
  type 改），layers A24/B12/C5 不变，
  registry_sha256（视图登记）
  3972885436546b460421c3408d837572228af53
  2964835d747a95b50d91bf3e6。
  validate（--probes known-fork-registry-
  negative-probes.json）violations []、
  check-view diffs []、gate --expect
  23,0,18 --untested 0 ok；harness
  S6/T6/U6 全 PASS（证据行 73/96/138；
  锚同步 change_log70/末条 90161；
  segment1/2/3 证据文件已还原未入仓）。
- 478 全扫**已跑**：同 ya1 口径
  corpus.json 475（md5 41a2200a…）+
  examples 3，interp run 对 build-c+cc，
  单例 5s、4 并发。首跑即定版 90.6s
  match328/mismatch0/emit_reject115/
  match_stub18/stub_surface7/timeout10，
  静默0；consumer 判定 mismatch 面全 0、
  timeout 面登记等价10/未解释0。与 ya1
  全扫 cat/rc/stdout/interp_stderr 逐名
  diff 0（c_stderr diff 3 为 weak-stub
  重复文时序形）。证据 known-fork-registry-
  corpus478-js1-evidence-20261224.jsonl.gz
  入仓（11 行，gz 828,690 字节 md5
  3eadcbc4619176a223c1421bc8d9d552，解压
  md5 ffe1e202a4b80bf708150555f8fc45c8）；
  原始 sweep.jsonl 在 .tmp/js1/corpus478/
  （scratch 保留未清）。
- 性能：守卫常数次比较，无锁无分配；
  suite 565s 对 ya1 563s，同量级
  （净增 10 pin，机器负载差异内）。

## 未验/残差/待裁明列

- sa_json writer 20 名与 scanner/stream
  10 名子簇未覆盖（len/klen/句柄守卫形
  待后续段），登记残差；probe 未含此形。
- live 句柄 bit63 形：interp i63 截断命中
  活句柄，ASM 堆区守卫/emit_c 全宽 miss，
  登记残差（同 yaml/toml/regex 句柄
  bit63 类）；probe 未含此形。ASM 堆区内
  野指针巧合 magic 形同登记类。
- len/klen/vlen 在 DATA_MAX 内但超实际
  buffer 的 sub-cap over-read（interp
  界检被 try 捕获返家族码、emit_c/ASM
  越界读）属登记类，未动；probe 未含此形。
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
