# RESULT ruili-c KF-NBR-01 sa_global 守卫（2026-12-24）

依据 muse relay 88607「第十五段入账2cb872be
suite1675/0。第十六段自选继续。」基线
2cb872be806f1e48175e4241befa5894a277d5a0
（第十五段头，suite1675/0/0，登记 23/0/18
change_log55，478 match328/mismatch0/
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

**结论：自选最弱面第十六段实施闭合，段内
静默错值 0，闸过。** 选 KF-NBR-01 gaps[2]
null-OOB 邻簇 sa_global 六名
（sa_global_u64_add / sa_global_u64_set /
sa_global_u64_set_once / sa_global_u64_get /
sa_global_bytes_set / sa_global_bytes_get）。
方向：负 klen/vlen 归一空串；null key/value
正 len 与超 DATA_MAX 返 1 不入表、slot 不动
（emit_c sa_cx_st_in bad 为准，interp 原响亮
rc1 expected pointer 本段镜像）；null out
slot/olen 三端同为响亮 rc1
error[Runtime]: store to non-pointer；
key/value 拷贝入表；bytes cap 负返 9、olen
先写、不拷贝，null out buf 跳拷贝。
唯 ASM 分叉：负 klen 存 unmatched len 空
get miss、u64 key 只存指针改 buffer 后
hit/miss 反转、null key 存 null 返 0/miss 3、
bytes null/负 len 与 null buf/slot 解引用
SIGSEGV、cap 负无符号放行全写返 0。
probe 59 形 before match20/fork39/静默14
→ after match57/fork2/段内静默0（fork2 为
klen/cap=2^62 i63 截断残差，方向未锁
登记）；pin 10 名；full suite 1685/0/0；
登记 23/0/18 不变、change_log56；478 全扫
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
DER/net 地址/sa_fmt；sa_global 六名为
未覆盖的 key/value ptr/len、cap、slot
邻簇，方向已锁（null 正 len 以 emit_c
守卫为准）可真推进；一般 null-OOB 与
累积超帽维持登记。既有 global_null_forks
与 asm global null/empty pin 已把 ASM
分叉钉为现状，本段归一后同步核正。

## 提交链

| 序 | 提交 | 内容 |
|---|---|---|
| 基线 | 2cb872b | 第十五段头 |
| probe | aeec0ae | PROBE+证据 before，match20/fork39/静默14（59 形） |
| 实施 | d628abe | ASM 守卫/key 拷贝/loud 同文 + interp null 返1，after 段内静默0，证据补 59 行 |
| pin | 7203254 | gl1 pin 10 名+旧 global 期望核正，抽块单跑 10/10 后提交 |
| 登记+语料 | 1f99f0b | gaps 核正、change_log56、harness 锚、478 证据 gz |
| 收尾 | 本 RESULT 提交 | 只加本文件 |

## 实施面

- lib/emit_asm.ml：六名入口 key 守卫（负
  len 钳 0、超 1073741824 或 null 正 len
  返 1，.Lsa_*_kbad 各 6）；bytes_set value
  同守卫；add/set_once/u64_get/bytes_get
  null slot/olen 跳 .Lsa_glob_loud 同文
  stderr+exit1；u64 add/set/set_once 新条目
  key 拷贝入 sa_glob_bytes_arena
  （_keycopy 各 3，旧只存指针）；bytes_get
  拷贝界与 trunc 判改有符号（jge/jl）、
  null out buf 跳拷贝。
- lib/interp.ml：六名 null key（bytes_set
  含 null value）正 len 返 1，镜像 emit_c
  sa_cx_st_in bad；负 len 空串既有。
- emit_c 与正常形路径未动。旧测试期望
  核正：interp global null loud 八名改
  rc1 返（nullout 响亮不变）、asm global
  null crash/store miss 改归一码、empty
  shapes 负 klen 空 get 改 hit。

## 读数

- probe（59 形×三端同源码，期望 rc+slot/
  内容字节，哨兵 170 验不写、slot 预置
  777 验不动，脚本 .tmp/gl1/probe.py 不
  入仓，静默=同 rc 异 stdout，单形 8s
  上限）：before match20/fork39/静默14
  ——段内静默12 全为 ASM（负 klen 空 get
  miss 6、u64 key 指针 mutate 反转 3、
  bytes cap 负放行 1、bytes 负 klen get
  1、once key mutate 1），fork27 为 null
  正 len interp 响亮/ASM 存 null 或 miss
  或 SIGSEGV、null slot/olen ASM SIGSEGV
  7、bytes null buf/负 len ASM SIGSEGV 6；
  残差 p58/p59 静默2。after match57/
  fork2/段内静默0，fork2 即残差 p58/p59。
  证据 known-fork-registry-gl1-evidence-
  20261224.jsonl 118 行（before59+after59）
  md5 af0c927bfbd9077ec2fa69223122cb5e。
- pin：gl1 10 名（u64 negk 空/miss、null
  正 len rc1、once、key 拷贝 mutate、
  bytes cap 负、bytes negk/negv、bytes
  null 正 len、bytes null buf/val mutate、
  add/once negk mutate、ASM 守卫文本锁），
  抽块单独编译跑 10/10（.tmp/gl1/pin_only）
  后 checkpoint，suite 日志内 10 名全 ok
  （1131-1140 行）。净增 10 名。
- full suite：日志 .tmp/gl1/suite.log
  1866 行 md5 4063ef80efc33a9715127bac7e
  8686cc，尾行原文 `1685 passed;
  0 failed; 0 skipped`，rc0，528.0s
  <10 分钟，FAIL 逐名 0。基线 1675+净增
  10=1685 逐名合。TMPDIR 落 .tmp/gl1/tmp
  一跑全绿。
- 登记表：KF-NBR-01 gaps[2] 核正+
  last_seen 更新，entries/candidates/
  tombstones 23/0/18 不变（不退役：
  null-OOB/累积帽仍在），change_log
  55→56（末条 gl1-global-guard，88607，
  type 改），layers A24/B12/C5 不变，
  registry_sha256
  f35ab3caa1c20e96ef6c923f2cc20f4343cc595
  8da1b1f4d7e2811ea75cd7bcf。
  validate（--probes negative-probes）
  violations []、check-view diffs []、
  gate --expect 23,0,18 --untested 0 ok；
  harness S6/T6/U6 全 PASS（证据行 73/
  104/138；锚同步 change_log56/末条
  88607；segment2/3 证据文件已还原未入仓）。
- 478 全扫**已跑**：同 fm1 口径
  corpus.json 475（md5 41a2200a…）+
  examples 3，interp run 对
  build-c+cc，单例 5s、4 并发。
  第一跑 94.4s match327/timeout11
  （29755ec96b interp 单端 timeout
  flaky，KF-TMO-11 登记名），第二跑
  89.8s match328/mismatch0/
  emit_reject115/match_stub18/
  stub_surface7/timeout10，静默0；
  consumer 判定 mismatch 面全 0、
  timeout 面登记等价10/未解释0。
  逐名对照 fm1 全扫：cat/rc/stdout 差
  0 例；interp stderr 差 9 例为本段
  global null 正 len 由响亮 expected
  pointer 改返 1（rc/stdout/cat 不变），
  c stderr 差 2 例 timeout server_src
  stub 刷屏量。
  证据 known-fork-registry-corpus478-
  gl1-evidence-20261224.jsonl.gz 入仓
  （11 行，gz 777,760 字节 md5
  e7438e4da60772d708d83605886474ba，
  解压 md5 a3ea24614bf3dea8dc5b9317002
  94049）；原始 sweep.jsonl 在
  .tmp/gl1/corpus478/（scratch 保留
  未清）。

## 未验/残差/待裁明列

- klen/cap 极大与 i63 截断形（2^62）：
  interp/emit_c 截断负作空 key/cap 返 9，
  ASM klen 超 DATA_MAX 返 1、cap 原值
  全写返 0，方向未锁维持登记（probe
  p58/p59 fork2），待裁后归一。len 极大
  非 null（2^40）interp panic101/emit_c
  返 1/ASM 返 1 维持。
- ASM 表容量 64 条与 bytes arena 64KiB
  固定（u64 key 拷贝共用 arena），超限
  静默丢弃/越界未探未动；interp/emit_c
  无此帽。容量面待裁登记。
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
