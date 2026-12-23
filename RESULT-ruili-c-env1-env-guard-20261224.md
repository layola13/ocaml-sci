# RESULT ruili-c KF-NBR-01 sa_env 守卫（2026-12-24）

依据 muse relay 88739「第十七段入账
01fbb3ef suite1695/0/0。第十八段自选
继续。」基线
01fbb3efac54dd07d91eed285e28ba3c6d3b10cc
（第十七段头，suite1695/0/0，登记 23/0/18
change_log57，478 match328/mismatch0/
timeout10/静默0），分支
ruili-c-panic-residual-design，工作区
~/workspace/ocaml-sci-panic-residual-design。
开工现读 HEAD/分支与基线一致、tracked 干净
（既有 untracked scratch 不入仓不删），
磁盘 111G。不推送、不发 relay、不改水位
（完工后 watch 核推回读汇报 muse）；不碰
held 项（residual11/21/24/25、
inventory166/169、resweep99、ococ hello、
27、SAB）；残差挂账不动（一般 null/OOB、
bcrypt/rsa sign-verify-oaep、ed25519/ecdsa
sign-verify 规格面、heap 超帽 panic107、
40M arena、超帽 fork2、calloc、i63 一般形）。

**结论：自选最弱面第十八段实施闭合，段内
静默错值 0，闸过。** 选 KF-NBR-01 gaps[2]
null-OOB 邻簇 sa_env 七名（sa_env_get /
_has / _set_var / _remove_var /
_buffer_data / _buffer_len / _buffer_free）。
方向：坏 key（空/含 NUL/含 '='、klen 负
归一空、null key 正 len、klen 超
DATA_MAX）get 返 0、has 返 1、set/remove
返 1 不入表不删；value 负 len 归一空、
null value 负/0 存空值、null value 正 len
与 vlen 超 DATA_MAX set 返 1 内容不变；
set 拷贝 key/value，get 返 descriptor
（len +0、bytes +16），buffer free 恒 0
且 descriptor 不朽，buffer unknown/null/
huge 句柄 data null、len 0。ASM 分叉：
has 坏 key 返 3 静默、null 切片解引用
SIGSEGV、buffer_data 返 h+16 静默、
buffer_len unknown 解引用、override 表
32 槽超帽返 5；interp null 正 len 抛
Runtime、超界 panic101。probe 64 形
before match37/fork27/静默11 → after
match63/fork1/段内静默0（fork1 为 ASM
override 活表 4096 帽残差，登记）；
pin 10 名；full suite 1705/0/0；
登记 23/0/18 不变、change_log58；478 全扫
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
sa_bytes_buffer；sa_env 七名为未覆盖的
key/value ptr+len 与 descriptor 句柄邻簇，
方向已锁（emit_c sa_cx_env_in/key_bad）
可真推进；一般 null-OOB 与累积超帽
维持登记。

## 提交链

| 序 | 提交 | 内容 |
|---|---|---|
| 基线 | 01fbb3e | 第十七段头 |
| probe | 3e009cc | PROBE+证据 before，match37/fork27/静默11（64 形） |
| 实施 | cf09613 | ASM 守卫/表扩容 + interp 镜像，after 段内静默0，证据补 64 行 |
| pin | d8c4d68 | env1 pin 10 名，抽块单跑 10/10 后提交 |
| 登记+语料 | 82dfdb7 | gaps 核正、change_log58、harness 锚、478 证据 gz |
| 收尾 | 本 RESULT 提交 | 只加本文件 |

## 实施面

- lib/emit_asm.ml：新增 .Lenv_key_bad
  （klen<=0、klen>1073741824、null key、
  key 含 NUL/'=' 判坏），get/has/set_var/
  remove_var 四入口先判（get 返 0、has
  返 1、set/remove 返 1）；set value 切片
  守卫（vlen>DATA_MAX 或 null 正 vlen
  返 1，vlen<=0 归一空存）；buffer 三名
  新增 .Lenv_buf_valid（句柄 heap+8 mod16、
  len<=DATA_MAX、bytes 在 heap cursor 内，
  descriptor 与 fmt 句柄同布局），unknown/
  null/huge data null、len 0，free 恒 0
  不变；override 表 32→4096 槽（lookup/
  set/remove/vars_json 四循环界 +
  sa_env_tab .skip 1536→196608）。
  emit_c 未动（本为守卫方向）。
- lib/interp.ml：get/has/set_var/
  remove_var 切片守卫镜像 emit_c
  sa_cx_env_in（plen>DATA_MAX 或 null 正
  len 判坏，负 len 归一空），旧 null 正 len
  Runtime 抛与超界 panic101 退役。

## 读数

- probe（64 形×三端同源码，期望 rc+len/
  data 字节，脚本 .tmp/env1/probe.py 不
  入仓，静默=同 rc 异 stdout，单形 8s
  上限）：before match37/fork27/静默11
  ——段内静默10（ASM has 坏 key 返 3 共 6、
  buffer_data 非 null 3、klen huge62
  返 3 共 1），fork 非静默16（interp
  null 正 len Runtime 与 ASM SIGSEGV 7、
  interp 超界 panic101 5、ASM set 负/
  null 负 vlen SIGSEGV 2、buffer_len
  unknown/huge SIGSEGV 2）；残差 p63
  静默1。after match63/fork1/段内静默0，
  fork1 即残差 p63（4200 distinct key
  ASM 4096 帽）。证据 known-fork-registry-
  env1-evidence-20261224.jsonl 128 行
  （before64+after64）md5
  b04228a1d7ea31e4e4ad0cfd7bc0c260。
- pin：env1 10 名（set/get/has 形、
  empty/overwrite/remove、坏 key has/get、
  set 守卫、负/null 空值、remove 保值、
  buffer unknown、descriptor 直读不朽、
  key/value 拷贝大值、ASM 守卫文本锁），
  抽块单独编译跑 10/10（.tmp/env1/pin_only）
  后 checkpoint，suite 日志内 10 名全 ok
  （1151-1160 行）。净增 10 名。
- full suite：一跑日志 .tmp/env1/suite.log
  1886 行 md5 39cb50a197c44376c3c3f7b1a3
  b3ab86，尾行原文 `1705 passed;
  0 failed; 0 skipped`，rc0，521.3s
  <10 分钟，FAIL 逐名 0。基线 1695+净增
  10=1705 逐名合。TMPDIR 落 .tmp/env1/tmp。
- 登记表：KF-NBR-01 gaps[2] 核正+
  last_seen 更新，entries/candidates/
  tombstones 23/0/18 不变（不退役：
  null-OOB/累积帽仍在），change_log
  57→58（末条 env1-env-guard，88739，
  type 改），layers A24/B12/C5 不变，
  registry_sha256
  6fb834b430e460d86f3f9017578b2a5e0953d92
  4243e60982da4d79d69931eaf。
  validate（--probes negative-probes）
  violations []、check-view diffs []、
  gate --expect 23,0,18 --untested 0 ok；
  harness S6/T6/U6 全 PASS（证据行 73/
  104/138；锚同步 change_log58/末条
  88739；segment2/3 证据文件已还原未入仓）。
- 478 全扫**已跑**：同 bb1 口径
  corpus.json 475（md5 41a2200a…）+
  examples 3，interp run 对 build-c+cc，
  单例 5s、4 并发。一跑 91.6s
  match328/mismatch0/emit_reject115/
  match_stub18/stub_surface7/timeout10，
  静默0；consumer 判定 mismatch 面全 0、
  timeout 面登记等价10/未解释0。
  逐名对照 bb1 全扫：cat/rc/stdout/
  interp stderr 差 0 例；c stderr 差
  3 例 timeout server_src stub 刷屏量。
  语料 sa_env 文本 1 处，守卫不触正常面。
  证据 known-fork-registry-corpus478-
  env1-evidence-20261224.jsonl.gz 入仓
  （11 行，gz 827,994 字节 md5
  a07458789869688e20e670f70f0ef6fc，
  解压 md5 cda4a2d8c22611066a24e7593e365
  878）；原始 sweep.jsonl 在
  .tmp/env1/corpus478/（scratch 保留未清）。

## 未验/残差/待裁明列

- ASM override 活表 4096 帽：第 4097 个
  distinct key（set/remove 占用槽位）
  set 返 5（interp/emit_c 无帽），probe
  p63 fork；表扫描 O(槽位) 每 op，
  vars_json 全表扫未测性能。容量面待裁
  登记。key/value 拷贝走 heap bump 不回收，
  累积超 heap 帽 set 返 5。
- buffer 句柄校验为布局校验（heap 范围+
  对齐+len 界+cursor 界），伪造 heap 内
  指针仍可读出 len/data，一般 null-OOB/
  wild ptr 维持登记；descriptor free 后
  不朽三端同（借用语义）。
- KF-NBR-01 其余邻面维持：一般
  null/OOB SIGSEGV（含 wild 非 null ptr）、
  bcrypt/rsa sign-verify-oaep/
  ed25519-ecdsa sign-verify 规格面、heap
  累积超帽 panic107、unicode 40M arena
  残差、RLIMIT_AS 代价，未动。超帽正数
  malloc/realloc fork2 维持登记待裁。
- 待裁维持：40M arena 扩容、calloc
  ASM 面、RSA>2048 客户端
  CertificateVerify ASM 响亮拒、
  KF-TLS-01 连绿销登记阈值 N，未动。
- KF-NBR-04/05 shapes 陈旧、KF-SIG-01
  SIGPIPE 继承分叉维持登记未动。
