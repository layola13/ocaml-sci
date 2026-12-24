# RESULT ruili-c KF-NBR-01 sa_io 守卫（2026-12-24）

依据 muse relay 89639「第二十四段c50a4329
入账。第二十五段自选最弱面即开工。」
基线 c50a4329df97ecc26755d12c97180f6dc00fa9d3
（第二十四段头，suite1765/0/0，登记
23/0/18 change_log64，478 match328/
mismatch0/timeout10/静默0），分支
ruili-c-panic-residual-design，工作区
~/workspace/ocaml-sci-panic-residual-design。
开工现读 HEAD/分支与基线一致、tracked 干净
（既有 untracked scratch 不入仓不删）。
不推送、不发 relay、不改水位（完工后 watch
核推回读汇报 muse）；不碰 held 项
（residual11/21/24/25、inventory166/169、
resweep99、ococ hello、27、SAB；io writev
两名随 writev 设计挂账未动）；残差挂账
不动（一般 null/OOB、bcrypt/rsa
sign-verify-oaep、ed25519/ecdsa
sign-verify 规格面、heap 超帽 panic107、
40M arena、超帽 fork2、calloc、i63 一般形、
4096 活表帽）。

**结论：自选最弱面第二十五段实施闭合，段内
静默错值 0，闸过。** 选 KF-NBR-01 gaps[2]
null-OOB 邻簇 sa_io 十名
（sa_io_stdin/stdout/stderr/flush/close/
write/write_all/read/read_exact/read_line；
buffer trio 第二十四段已修、writev 两名
挂账不碰）。方向以 interp 为准：句柄
1/2/3 i63 归一，write/write_all len i63
归一（len<=0 不写 slot=len，null 正 len
响亮 expected pointer 先于坏句柄，坏句柄
返 2 slot 不动，h3 写 stderr 其余写
stdout，null slot 写后响亮 store to
non-pointer），read 坏句柄返 2 slot 不动、
cap<=0 slot0 返 0、cap 超 DATA_MAX slot0
返 6，read_exact 坏句柄返 2、len<=0 返 0、
len 超 DATA_MAX/null buf 正 len/EOF 返 6，
read_line 坏句柄返 2 slot 不动、maxb<=0
空 buffer、maxb 界内读行。旧分叉：ASM
read/read_exact/read_line 用 recvfrom
syscall45（pipe/file stdin 全坏，read cap0
亦返 2），write_all/read_exact 坏句柄返 6，
write h1 写 fd0，write 负 len 无符号巨写，
read_line 界为 saved-r14 无界（超 maxb
溢出 alloc），emit_c/ASM 句柄全宽（bit63
形拒），null data 静默返 0、null slot
emit_c 跳过/ASM SIGSEGV，interp read 负
cap Bytes.create 崩、read 超帽真分配。
probe 83 形 before match43/fork40/静默29
→ after match81/fork2（panic101 明细残差）
/段内静默0；pin 10 名；full suite
1775/0/0（首跑崩溃回归修正披露见下）；
登记 23/0/18 不变、change_log65；478
全扫 match328/mismatch0/timeout10
未解释0。

选型排除（现读登记表 23/0/18 后）：
KF-DIR-05 held 随166；KF-LDN-01/02
writev/sendmsg 待实施批（io writev 两名
随之不碰）；KF-SIG-01 SIGPIPE 翻向无裁定；
KF-NBR-04/05 shapes 陈旧纯证据；PAN/TMO
登记等价与 flaky 无真推进面；KF-TLS-01
残差待裁；bcrypt/rsa sign-verify-oaep/
ed25519-ecdsa sign-verify 规格面残差挂账。
前段已覆盖 mem_copy/null helpers/unicode/
malloc/sa_str/sa_string 检索+产出/crypto
hash+余簇/DER/net 地址/sa_fmt/sa_global/
sa_bytes_buffer/sa_env/sa_idmap/sa_idset/
sa_growvec/sa_chan/sa_sync/sa_modstate/
buffer 句柄；sa_io 十名为未覆盖邻簇
（core_io_write/read 只钉 interp 形，
ASM read 路径 recvfrom 号为真缺陷），
方向已锁可真推进；一般 null-OOB 与累积
超帽维持登记。sa_deno atob/btoa null 正
len 方向未锁、sa_keyring 外部 OS 面、
sa_num_checked 三端已同形，本段不取。

## 提交链

| 序 | 提交 | 内容 |
|---|---|---|
| 基线 | c50a432 | 第二十四段头 |
| probe | a2dc382 | 证据 before，83 形 match43/fork40/静默29 |
| 实施 | bbc6699 | 三端 i63/null 响亮/超帽守卫+ASM syscall0/fd 映射/界修正，after 81/83 段内静默0 |
| pin | fb12bf3 | io1 pin 10 名，抽块单跑 10/10 |
| 修正 | 72712ae | .Lio_panic101 条件发射（suite 首跑崩回归），复验 bf1 形 ok |
| 登记+语料 | db1b3b2 | gaps 核正、change_log65、harness 锚、478 证据 gz |
| 收尾 | 本 RESULT 提交 | 只加本文件 |

## 实施面

- lib/emit_asm.ml：io 块加 .Lio_loud_ptr/
  .Lio_loud_store（interp Runtime 文逐字，
  stderr+exit1）与 .Lio_panic101（仅
  write/write_all stub 时发射，跳
  .Lsa_panic_dyn code101 canonical 文，
  panic 助手发射条件加两名）；close/write/
  write_all/read/read_exact/read_line 句柄
  与 len/cap/maxb i63 归一（shl1/sar1）；
  write/write_all null 正 len 响亮、超
  DATA_MAX panic101、坏句柄返 2、len<=0
  不写、fd 映射 h3->2 其余 1、null slot
  写后响亮；read 改 syscall0、坏句柄 2、
  超帽 slot0 返 6、cap<=0/null buf slot0
  返 0、读错作 EOF slot0 返 0、null slot
  响亮；read_exact 坏句柄 2、len<=0 返 0、
  超帽/null buf 返 6、read_loop syscall
  45->0；read_line syscall45->0、界为
  min(maxb,16MiB) 上栈（旧 [rsp+40] 为
  saved-r14 无界）、null slot 响亮。
- lib/emit_c.ml：sa_cx_io_write/read/
  read_exact/read_line 句柄 i63 归一，
  write null 正 len 响亮 expected pointer
  （先于坏句柄）、null slot 写后响亮，
  read/read_line null slot 响亮（io 块自带
  sa_cx_io_loud，guard chunk 不在依赖集），
  close 调用点 i63 归一，必需名表同步。
- lib/interp.ml：sa_io_read cap 超
  DATA_MAX slot0 返 6、cap<=0 slot0 返 0
  （旧负 cap Bytes.create 崩、超帽真分配），
  read_exact len 超 DATA_MAX 返 6、
  Buffer.create 负长钳 0；其余为方向真值
  未动。

## 读数

- probe（83 形×三端同源码，期望 rc+
  ok/bad，脚本 .tmp/io1/probe.py 不入仓，
  stdin 固定 DEVNULL EOF，静默=同 rc 异
  stdout，单形 8s 上限、stdout 8192 字节
  限流捕获）：before match43/fork40/
  静默29——静默含 write_all/read_exact
  坏句柄 6、write h1 无输出、bit63 句柄
  拒、负 len 巨写、read EOF/cap0 返 2；
  fork 其余为 null 响亮三形、null slot
  SIGSEGV/跳过、read 负 cap interp 崩、
  超帽 panic 明细。after match81/fork2/
  段内静默0，唯一 fork p82/p83 write/
  write_all len 超 DATA_MAX panic101
  明细残差（rc229 三端同，interp block
  明细对 ASM/emit_c canonical 文）。
  证据 known-fork-registry-io1-evidence-
  20261224.jsonl 166 行（before83+after83，
  stdout/stderr 截 512）md5
  9241da2b6ea0cb23675bcfa590b16074。
  stdin 真数据另验（.tmp/io1/data.sa
  不入仓）：read_line max4+read3+
  read_exact2 管道输入 abcdefghij 三端
  均 ok rc42。
- pin：io1 10 名（wall bad999、write
  stdin1、write len neg、write null pos
  loud、write null slot loud、close
  bit63、read cap neg、read cap over、
  readx bad+line neg、ASM 守卫文本锁），
  抽块单独编译跑 10/10（.tmp/io1/
  pin_only；loud 两名为 interp 异常 check，
  c/asm 响亮形由 probe 覆盖），suite
  日志内 10 名全 ok。净增 10 名。
- full suite：首跑崩溃（rc2，1211 行，
  ms1 后 bf1 首 pin try4 abin 缺失）——
  真回归：.Lio_panic101 无条件发射引用
  未发出的 .Lsa_panic_dyn（buffer-only
  程序 ld 未定义）；修正条件发射后 bf1
  形复验 ok、probe 残差形复跑不变。
  定版跑日志 .tmp/io1/suite2.log 1956 行
  md5 56ebfbb39b36e14815595eafcfae52f6，
  尾行原文 `1775 passed; 0 failed; 0
  skipped`，rc0，538.6s <10 分钟，FAIL
  逐名 0。基线 1765+净增 10=1775 逐名
  合。TMPDIR 落 .tmp/io1/tmp、stdin
  /dev/null。无 flaky FAIL（首跑崩溃为
  本段回归已修，非 flaky）。
- 登记表：KF-NBR-01 gaps[2] 核正+
  last_seen 更新，entries/candidates/
  tombstones 23/0/18 不变（不退役：
  null-OOB/累积帽仍在），change_log
  64→65（末条 io1-io-guard，89639，
  type 改），layers A24/B12/C5 不变，
  registry_sha256（视图登记）
  e1f1e41a77cb6bb293f9cd88a9311cc70bc96d
  48d8250f2040256bc4c8d9f536。
  validate（--probes known-fork-registry-
  negative-probes.json）violations []、
  check-view diffs []、gate --expect
  23,0,18 --untested 0 ok；harness
  S6/T6/U6 全 PASS（证据行 73/104/138；
  锚同步 change_log65/末条 89639；
  segment1/2/3 证据文件已还原未入仓）。
- 478 全扫**已跑**：同 bf1 口径
  corpus.json 475（md5 41a2200a…）+
  examples 3，interp run 对 build-c+cc，
  单例 5s、4 并发。首跑即定版 90.6s
  match328/mismatch0/emit_reject115/
  match_stub18/stub_surface7/timeout10，
  静默0；consumer 判定 mismatch 面全 0、
  timeout 面登记等价10/未解释0。与 bf1
  全扫 cat/rc/stdout/interp_stderr 逐名
  diff 0（c_stderr diff 2 为 server_src
  weak-stub 重复文时序形）。无 flaky。
  证据 known-fork-registry-corpus478-
  io1-evidence-20261224.jsonl.gz 入仓
  （11 行，gz 835,740 字节 md5
  338c40cfc7d5232667067f7298086852，
  解压 md5 ea17c6561b4f8ab4cdac702f16c
  78257）；原始 sweep.jsonl 在
  .tmp/io1/corpus478/（scratch 保留
  未清）。
- 性能：守卫常数次比较，无锁无分配
  （read_line alloc 由 maxb 界钳 16MiB）；
  suite 538.6s 对 bf1 540.2s，同量级无
  回退读数（净增 10 pin）。

## 未验/残差/待裁明列

- write/write_all len 超 DATA_MAX：
  panic101 明细文 interp block 明细对
  ASM/emit_c canonical（p82/p83，rc229
  同），登记残差。
- read_line maxb 超 16MiB：ASM 界钳
  16MiB 截断（interp/emit_c 无界），
  alloc 失败返 2 形保留，登记残差。
- read null buf 且 stdin 有数据：interp
  读后拷贝响亮、emit_c/ASM 不读返 0
  （EOF 形三端同，probe p54），登记残差。
  read cap 超 buf 注册大小 emit_c 返 6
  守卫形（out_ok）ASM/interp 无，属
  sub-cap over-read 登记类，未动。
- io writev_all/writev_pairs 随 writev
  设计挂账未动（held 邻面）。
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
