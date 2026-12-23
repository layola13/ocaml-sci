# RESULT ruili-c KF-NBR-01 sa_fmt 守卫（2026-12-24）

依据 muse relay 88536「第十四段入账853d62e2
suite1665/0。第十五段自选继续。」基线
853d62e21d557bcf3c4bfc85940332c5bcec7e4a
（第十四段头，suite1665/0/0，登记 23/0/18
change_log54，478 match328/mismatch0/
timeout10/静默0），分支
ruili-c-panic-residual-design，工作区
~/workspace/ocaml-sci-panic-residual-design。
开工现读 HEAD/分支与基线一致、tracked 干净
（既有 untracked scratch 不入仓不删），
磁盘 112G。不推送、不发 relay、不改水位
（完工后 watch 核推回读汇报 muse）；不碰
held 项（residual11/21/24/25、
inventory166/169、resweep99、ococ hello、
27、SAB）；残差挂账不动（一般 null/OOB、
bcrypt/rsa sign-verify-oaep、ed25519/ecdsa
sign-verify 规格面、heap 超帽 panic107、
40M arena、超帽 fork2、calloc、i63 一般形）。

**结论：自选最弱面第十五段实施闭合，段内
静默错值 0，闸过。** 选 KF-NBR-01 gaps[2]
null-OOB 邻簇 sa_fmt 十名（sa_fmt_i64 /
sa_fmt_u64 / sa_fmt_bool / sa_fmt_bytes /
sa_fmt_i64_into / sa_fmt_u64_into /
sa_fmt_bool_into / sa_fmt_bytes_into /
sa_fmt_f64_into / sa_fmt_f64_shortest_into）。
方向已锁：base16 hex 与 i64 产出 base8
octal 按补码原位（负数 ffffffffffffff01
形）、其余 base 一律十进制；into cap 负
不写、cap 小截断、slot 先写全长、null out
返 0 不写、null slot 返 0 照写 out
（emit_c sa_fmt_into 守卫为准，interp 原
响亮 rc1 本段镜像）；bytes len<=0 空串；
f64 prec 负取绝对值。唯 ASM 分叉：任意
base 真进制（base8/2/36 静默、base1 栈砸
SIGSEGV）、负 hex/octal 符号幅值静默、
into 六名 null out/slot 解引用 SIGSEGV、
bytes 产出 len 负句柄 0、f64 prec 负
timeout。probe 57 形 before match29/
fork28/静默10 → after match55/fork2/
段内静默0（fork2 为 bytes null 正 len
残差，方向未锁登记）；pin 10 名；full
suite 1675/0/0；登记 23/0/18 不变、
change_log55；478 全扫 match328/
mismatch0/timeout10 未解释0。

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
DER/net 地址；sa_fmt 十名为未覆盖的
ptr/len/cap/base 邻簇，方向已锁可真推进；
一般 null-OOB 与累积超帽维持登记。

## 提交链

| 序 | 提交 | 内容 |
|---|---|---|
| 基线 | 853d62e | 第十四段头 |
| probe | 0ad8f22 | PROBE+证据 before，match29/fork28/静默10（57 形） |
| 实施 | be8d9d6 | ASM base 归一/null 守卫/bytes 空/prec abs + interp null slot，after 静默0，证据补 57 行 |
| pin | 4a7f159 | fm1 pin 10 名，抽块单跑 10/10 后提交 |
| 登记+语料 | fbb0c68 | gaps 核正、change_log55、harness 锚、478 证据 gz |
| 收尾 | 本 RESULT 提交 | 只加本文件 |

## 实施面

- lib/emit_asm.ml：sa_fmt_i64 入口 base
  16/8 保留原位无符号、其余 esi=10 后才
  符号幅值；sa_fmt_u64 / sa_fmt_u64_into /
  sa_fmt_i64_into base16 保留、其余十进制
  （i64_into 符号仅十进制）；sa_fmt_bytes
  len<=0 钳 0 空句柄；into 六名 slot 写前
  test null 跳过、拷贝前 out null 钳
  rcx=0（.Lfmt_*_noslot/_outok 各 6）；
  .Lsa_fmt_f64_core prec 负 neg 取 abs。
- lib/interp.ml：_into 六名 null out_len
  slot（VPtr(0,_)/VInt 0）no-op 返 0，
  镜像 emit_c sa_fmt_into 守卫。
- emit_c 与正常形路径未动。

## 读数

- probe（57 形×三端同源码，期望 rc+内容
  字节/slot/句柄 len，哨兵 170 验不写，
  脚本 .tmp/fm1/probe.py 不入仓，静默=同
  rc 异 stdout，单形 8s 上限）：before
  match29/fork28/静默10——静默10 全为 ASM
  base 面（i64_into 负 hex/base8/2/36、
  u64_into base8/2、i64 产出负 hex/负
  octal/base2、u64 产出 base8），fork18
  为 base1 栈砸、into null out 6、null
  slot 6（interp rc1/ASM SIGSEGV）、f64
  prec 负 timeout、bytes 产出 len 负/null
  负句柄 0 后 SIGSEGV 2、bytes null 正
  len 残差 2。after match55/fork2/段内
  静默0，fork2 即残差 p31/p57。证据
  known-fork-registry-fm1-evidence-
  20261224.jsonl 114 行（before57+after57）
  md5 8ef5b19efe9f2fb7c5a0082496dae838。
- pin：fm1 10 名（i64_into base/null-cap、
  u64_into、bool_into、bytes_into、
  f64_into prec 负、shortest_into、产出
  base、产出 len 负、ASM 守卫文本锁），
  抽块单独编译跑 10/10（.tmp/fm1/pin_only）
  后 checkpoint，suite 日志内 10 名全 ok
  （1121-1130 行）。净增 10 名。
- full suite：日志 .tmp/fm1/suite.log
  1856 行 md5 64dd4d3c322b25ca70fba73c7c
  3bb665，尾行原文 `1675 passed;
  0 failed; 0 skipped`，rc0，517.6s
  <10 分钟，FAIL 逐名 0。基线 1665+净增
  10=1675 逐名合。首跑如实记：/tmp tmpfs
  512M 满 No space left 中止（1699 行，
  suite1-nospace.log，清自有
  ocaml_sci_c_*/ocaml_sci_asm_* 测试
  scratch 并 TMPDIR 落 .tmp/fm1/tmp 后
  第二跑全绿）。
- 登记表：KF-NBR-01 gaps[2] 核正+
  last_seen 更新，entries/candidates/
  tombstones 23/0/18 不变（不退役：
  null-OOB/累积帽仍在），change_log
  54→55（末条 fm1-fmt-guard，88536，
  type 改），layers A24/B12/C5 不变，
  registry_sha256
  e09996733423cce44d694ad4e154acb8329aa55
  011b09cd3692135d47410bffc。
  validate（--probes negative-probes）
  violations []、check-view diffs []、
  gate --expect 23,0,18 --untested 0 ok；
  harness S6/T6/U6 全 PASS（证据行 73/
  104/138；锚同步 change_log55/末条
  88536；segment2/3 证据文件已还原未入仓）。
- 478 全扫**已跑**：同 na1 口径
  corpus.json 475（md5 41a2200a…）+
  examples 3，interp run 对
  build-c+cc，单例 5s、4 并发。
  第一跑 100.3s match327/timeout11
  （29755ec96b interp 单端 timeout
  flaky，KF-TMO-11 登记名），第二跑
  94.1s match328/mismatch0/
  emit_reject115/match_stub18/
  stub_surface7/timeout10，静默0；
  consumer 判定 mismatch 面全 0、
  timeout 面登记等价10/未解释0。
  逐名对照 na1 全扫：cat/rc/stdout 差
  0 例，stderr 差 3 例 timeout
  server_src stub 刷屏量，非本段面。
  证据 known-fork-registry-corpus478-
  fm1-evidence-20261224.jsonl.gz 入仓
  （11 行，gz 810,477 字节 md5
  18129fee42207dd8567243429a0b0ef6，
  解压 md5 98577f892033c1720ee32b3ce2
  18f7ce）；原始 sweep.jsonl 在
  .tmp/fm1/corpus478/（scratch 保留
  未清）。

## 未验/残差/待裁明列

- bytes null 正 len（sa_fmt_bytes /
  sa_fmt_bytes_into）：interp 响亮 rc1、
  ASM/emit_c SIGSEGV，方向未锁维持登记
  （probe p31/p57 fork2），待裁后归一。
- f64 prec 极大（文本超 ASM 栈缓冲）与
  prec=INT64_MIN 未探未动；prec 负 abs
  已修。len 极大/i63 一般形待裁维持。
- KF-NBR-01 其余邻面维持：一般
  null/OOB SIGSEGV（含 null out slot
  以外 wild 非 null ptr）、bcrypt/rsa
  sign-verify-oaep/ed25519-ecdsa
  sign-verify 规格面、heap 累积超帽
  panic107、unicode 40M arena 残差、
  RLIMIT_AS 代价，未动。超帽正数
  malloc/realloc fork2 维持登记待裁。
- 待裁维持：40M arena 扩容、calloc
  ASM 面、RSA>2048 客户端
  CertificateVerify ASM 响亮拒、
  KF-TLS-01 连绿销登记阈值 N，未动。
- KF-NBR-04/05 shapes 陈旧、KF-SIG-01
  SIGPIPE 继承分叉维持登记未动。
