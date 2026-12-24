# RESULT ruili-c KF-NBR-01 sa_deno 守卫（2026-12-24）

依据 muse relay 89755「第二十五段完工入账。
第二十六段自选最弱面。——muse」基线
615feca4db1f3afd749aae4bba065e0431acf12e
（第二十五段头，suite1775/0/0，登记
23/0/18 change_log65，478 match328/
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

**结论：自选最弱面第二十六段实施闭合，段内
静默错值 0，闸过。** 选 KF-NBR-01 gaps[2]
null-OOB 邻簇 sa_deno 两名
（sa_deno_atob/sa_deno_btoa；random_uuid
仅结构形入 probe）。方向以 interp 为准：
len i63 归一（Int64.to_int 截断），len<=0
空句柄，null 正 len 响亮
error[Runtime]: expected pointer rc1 且先于
超帽判定，len 超 DATA_MAX（1073741824）
panic101，atob pad 宽容（'=' 槽位值 0 只抑
本字节，描述符 len/cap 为实写字节数）。
旧分叉：ASM len 无符号（负 len alloc 回绕
SIGSEGV 或 0 句柄、huge62/bit63 同），null
正 len SIGSEGV，超帽返 0，atob pad 严格
（中段 pad 拒、描述符 len 为尾 pad 估算）；
emit_c null 正 len 返 0 且超帽 panic 先于
null。probe 52 形 before match33/fork19/
静默9 → after match50/fork2（panic101 明细
残差）/段内静默0；pin 10 名；full suite
1785/0/0；登记 23/0/18 不变、change_log66；
478 全扫 match328/mismatch0/timeout10
未解释0。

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
sa_sync/sa_modstate/buffer 句柄/sa_io。
本段侦查 sa_time 确定性簇（90 形仅
parse_iso 超帽/huge62 两 fork，已强）与
sa_regex 核心九名（unknown 句柄三端已同，
仅 compile null 负 len/double_free/
len huge62 三 fork），均弱于 sa_deno
（52 形 fork19/静默9，null 方向 interp 已锁
响亮），故取 sa_deno。sa_keyring 外部 OS
面、sa_num_checked 三端已同形，不取。

## 提交链

| 序 | 提交 | 内容 |
|---|---|---|
| 基线 | 615feca | 第二十五段头 |
| probe | 1550c7d | 证据 before，52 形 match33/fork19/静默9 |
| 实施 | 5fad5e0 | ASM i63/钳0/null 响亮/超帽 panic101/atob 宽容 pad，emit_c null 响亮，after 50/52 段内静默0 |
| pin | e781aab | dn1 pin 10 名，抽块单跑 10/10 |
| 登记+语料 | a161a2d | gaps 核正、change_log66、harness 锚、478 证据 gz |
| 收尾 | 本 RESULT 提交 | 只加本文件 |

## 实施面

- lib/emit_asm.ml：.Lb64_val 块内加
  .Ldn_loud_ptr（interp Runtime 文逐字，
  stderr+exit1）与 .Ldn_panic101（跳
  .Lsa_panic_dyn code101 canonical 文，
  panic 助手发射条件加 sa_deno_btoa/atob
  两名）；btoa/atob 入口 len i63 归一
  （shl1/sar1），len<=0 钳 0 走既有空句柄
  alloc，null 正 len 响亮，len 超 DATA_MAX
  panic101；atob validate 改 pad 宽容
  （槽2/3 '=' 放行，其余非法字符仍拒），
  decode 槽2 pad 时 v2=0 且只抑第二字节、
  第三字节照常，done 时描述符 len/cap
  写实写字节数。
- lib/emit_c.ml：sa_cx_js_btoa/atob null 正
  len 改响亮 expected pointer（fprintf+
  exit1）且判定先于 DATA_MAX panic101；
  i63/空句柄/pad 宽容既有未动。
- lib/interp.ml：方向真值，未动。

## 读数

- probe（52 形×三端同源码，期望 rc+
  ok/bad+句柄内容打印，脚本 .tmp/dn1/
  probe.py 不入仓，静默=同 rc 异 stdout，
  单形 8s 上限、stdout 8192 字节限流
  捕获）：before match33/fork19/静默9——
  静默含 btoa len neg5/huge62/bit63 返 0
  句柄、atob pad1/pad4/pad5 严格拒、
  atob len neg/neg4/null 负返 0；fork 其余
  为 btoa len neg/null 负 SIGSEGV、null 正
  len 三形（interp 响亮/ASM SIGSEGV/
  emit_c 返 0）、超帽两形+null 超帽两形、
  atob huge62/bit63 SIGSEGV。after
  match50/fork2/段内静默0，唯一 fork
  p15/p47 btoa/atob len 超 DATA_MAX
  panic101 明细残差（rc229 三端同，interp
  block 明细对 ASM/emit_c canonical 文）。
  证据 known-fork-registry-dn1-evidence-
  20261224.jsonl 104 行（before52+after52，
  stdout/stderr 截 512）md5
  fc870cf0681ffe4cd19bec8efdd3bf4a。
- pin：dn1 10 名（btoa len neg、btoa len
  huge62、atob pad1、atob pad4、atob len
  neg4、btoa null pos loud、atob null pos
  loud、roundtrip、atob invalid+btoa null
  neg、ASM 守卫文本锁），抽块单独编译跑
  10/10（.tmp/dn1/pin_only；loud 两名为
  interp 异常 check，c/asm 响亮形由 probe
  覆盖），suite 日志内 10 名全 ok。净增
  10 名。
- full suite：首跑即定版，日志
  .tmp/dn1/suite.log 1966 行 md5
  3ae4f43f6987fe3a83b74ca4f62c3ce9，尾行
  原文 `1785 passed; 0 failed; 0 skipped`，
  rc0，541.3s <10 分钟，FAIL 逐名 0。
  基线 1775+净增 10=1785 逐名合。TMPDIR
  落 .tmp/dn1/tmp、stdin /dev/null。无
  flaky、无首跑失败。
- 登记表：KF-NBR-01 gaps[2] 核正+
  last_seen 更新，entries/candidates/
  tombstones 23/0/18 不变（不退役：
  null-OOB/累积帽仍在），change_log
  65→66（末条 dn1-deno-guard，89755，
  type 改），layers A24/B12/C5 不变，
  registry_sha256（视图登记）
  26916e309f6642afa9c2abc22892ce35e4a55a
  8b9265a00ac28b8c3992bd800d。
  validate（--probes known-fork-registry-
  negative-probes.json）violations []、
  check-view diffs []、gate --expect
  23,0,18 --untested 0 ok；harness
  S6/T6/U6 全 PASS（证据行 73/96/138；
  锚同步 change_log66/末条 89755；
  segment1/2/3 证据文件已还原未入仓）。
- 478 全扫**已跑**：同 io1 口径
  corpus.json 475（md5 41a2200a…）+
  examples 3，interp run 对 build-c+cc，
  单例 5s、4 并发。首跑即定版 91.8s
  match328/mismatch0/emit_reject115/
  match_stub18/stub_surface7/timeout10，
  静默0；consumer 判定 mismatch 面全 0、
  timeout 面登记等价10/未解释0。与 io1
  全扫 cat/rc/stdout/interp_stderr 逐名
  diff 0（c_stderr diff 3 为 server_src
  weak-stub 重复文时序形）。无 flaky。
  证据 known-fork-registry-corpus478-
  dn1-evidence-20261224.jsonl.gz 入仓
  （11 行，gz 799,287 字节 md5
  2467dffa3c41b771215471721095d78b，
  解压 md5 3d5c6b03b1507a0cca7dc00b492a
  8696）；原始 sweep.jsonl 在
  .tmp/dn1/corpus478/（scratch 保留
  未清）。
- 性能：守卫常数次比较，无锁无分配；
  suite 541.3s 对 io1 538.6s，同量级无
  回退读数（净增 10 pin）。

## 未验/残差/待裁明列

- btoa/atob len 超 DATA_MAX：panic101
  明细文 interp block 明细对 ASM/emit_c
  canonical（p15/p47，rc229 同），登记
  残差。
- len 在 DATA_MAX 内但超实际 buffer 的
  sub-cap over-read（interp panic101 block
  界、emit_c/ASM 越界读）属登记类，未动；
  probe 未含此形。
- random_uuid 仅结构形（len36/连字符/
  version 位），内容随机未验分布；uuid
  失败形（/dev/urandom 不可读）未验。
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
