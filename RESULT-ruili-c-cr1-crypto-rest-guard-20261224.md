# RESULT ruili-c KF-NBR-01 crypto 余簇守卫（2026-12-24）

依据 muse relay 88205「第十一段入账d8a8a508
suite1635/0。第十二段自选继续。」基线
d8a8a5084e95559c2c35ee61b994e4146100b981
（第十一段 KF-NBR-01 gaps crypto hash/hmac
十名头，已推 layola13/ocaml-sci 回读一致，
suite1635/0/0，登记 23/0/18 change_log51，
478 match328/mismatch0/timeout10/静默0），
分支 ruili-c-panic-residual-design，工作区
~/workspace/ocaml-sci-panic-residual-design。
开工现读 HEAD/分支与基线一致、tracked 干净
（既有 untracked scratch 不入仓不删）；登记
表现读 23/0/18。不推送、不发 relay、不改
水位（完工后 watch 核推回读汇报 muse）；
不碰 held 项（residual11/21/24/25、
inventory166/169、resweep99、ococ hello、
27、SAB）；残差挂账不动（len 极大 i63、
40M arena、超帽 fork2、calloc、一般
null-OOB 待裁面不自决）。

**结论：自选最弱面第十二段实施闭合，段内静默
错值 0，闸过。** 选 KF-NBR-01 gaps[2]
null-OOB 面子簇 crypto 余簇九名
（sa_pbkdf2_hmac_sha256 / sa_hkdf_sha256 /
sa_crypto_random_bytes /
sa_crypto_timing_safe_equal / sa_pem_decode /
sa_base64url_encode / sa_base64url_decode /
sa_aes_gcm_encrypt / sa_aes_gcm_decrypt），
即第十一段明列未入段邻簇加 base64url/
aes_gcm 同形面。方向已锁且两端同值：
interp/emit_c 负 input len 归一空串（null
负放行）、pbkdf2 iter<1/out_len<0 返 1
先于 null 面且 out_len=0 仍查 null 正 len、
hkdf 三 len 归一（salt 空 zeros32）且
out_len=0 同查、random 负 len 返 6、
timing 双负等长判等、pem slot bad1 不动
cap 有符号、base64url dlen 负返 1 slot
不动 cap 无符号（cap 负放行）、aes cap
有符号 klen<=0 跳 key null 判（slot=olen
先写）decrypt tag 不符不写。唯 ASM 分叉：
负 len/iter/out_len 无符号放行入 hmac/
查找/循环 timeout 或 SIGSEGV、null 负误
返 1、out_len=0 跳 null 查、random 负 len
入 getrandom 非 6、pem slot 预写 0 与 cap
无符号放行、base64url 负 len 写 slot 返
9、aes cap 无符号放行/klen 负 null slot
不动/decrypt tag 不符已写明文。probe 62
形 before match35/fork27/静默18 → after
match61/fork1（fork 为 i63 len 残差待裁，
见下）/段内静默0；pin 10 名；full suite
1645/0/0；登记 23/0/18 不变、
change_log52；478 全扫 match328/
mismatch0/timeout10 未解释0。

选型排除（现读登记表 23/0/18 后）：
KF-DIR-05 held 随166；KF-LDN-01/02
writev/sendmsg 待实施批；KF-SIG-01 SIGPIPE
翻向无裁定；KF-NBR-04/05 shapes 陈旧纯证据；
PAN/TMO 登记等价与 flaky 无真推进面；
KF-TLS-01 残差待裁。crypto 余簇九名方向
已锁（镜像既有两端守卫值），邻簇 x509/
rsa/ecdsa/ed25519/bcrypt 等规格面与帽面
（正数极大 len）不入段；一般 null-OOB 与
累积超帽维持登记。

## 提交链

| 序 | 提交 | 内容 |
|---|---|---|
| 基线 | d8a8a50 | 第十一段头（已推回读） |
| probe | 97cedc6 | PROBE+证据 before，match35/fork27/静默18（62 形） |
| 实施 | 2afb558 | ASM 九名守卫，after 段内静默0，证据补 62 行 |
| pin | 2bcb8a9 | cr1 pin 10 名，抽块单跑 10/10 后提交 |
| 登记+语料 | c55810c | gaps 核正、change_log52、harness 锚、478 证据 gz |
| 收尾 | 本 RESULT 提交 | 只加本文件 |

## 实施面

- lib/emit_asm.ml pbkdf2：iter<1/out_len<0
  有符号（jl）返 1；out_len=0 跳 out null
  判但仍查 pw/salt null 正 len；pwlen/slen
  <=0 归一 0 写回栈槽跳 null 判。
- hkdf：out_len=0 同理；salt/ikm/info <=0
  归一 0 跳 null 判，salt 0 走既有 zeros32
  extract。
- random：len=0 返 0、null 返 1 后显式
  负 len 返 6（.Lcr_bad6），不靠 getrandom
  巨大 count 行为。
- timing：alen/blen <=0 跳 null 判；等长
  且 <=0 直接判等 1（.Ltse_eq1），循环只
  走正长。
- pem：去 slot 预写 0（未找到 .Lpem_
  notfound 写 0）；pem/label <=0 归一 0 跳
  null 判；cap ja 改 jg 有符号判 trunc。
- base64url enc/dec：dlen<0 先返 1 slot
  不动；cap 无符号判不变（cap 负放行写，
  两端同值）。
- aes enc/dec：klen<=0 跳 key null 判
  （slot=olen 先写、klen 终判返 1 不变）；
  cap ja 改 jg 有符号判 trunc；decrypt
  内联 heap bump 临时缓冲（heap cap 查）
  解密、验 tag 后才拷贝 out，tag 不符
  不写（兼修 data/out 别名）。
- 仅 ASM wrapper 入口常数判与 decrypt
  临时缓冲，正常形路径不加逐字节检查；
  interp/emit_c 未动（方向已锁端）。

## 读数

- probe（62 形×三端同源码，期望 rc+内容
  前 8 字节/slot 编码 ok/rc42、哨兵 170
  验不写，脚本 .tmp/cr1/probe.py 不入仓，
  静默=同 rc 异 stdout，单形 8s 上限）：
  before match35/fork27/静默18——静默18
  全在段内（pbkdf2 p04/p07、hkdf p14/
  p17、random p20、timing p27、pem p32/
  p34/p35/p36/p38、base64url p42/p49、
  aes p55/p56/p59/p60/p61）；非静默 fork8
  为负 len/iter/out_len ASM timeout 或
  SIGSEGV；match35 为正常形与既有守卫形。
  interp 62 形全 ok、emit_c 除 p62 外全
  ok。after match61/fork1（p62）/段内
  静默0。证据 known-fork-registry-cr1-
  evidence-20261224.jsonl 124 行
  （before62+after62）md5
  79259057a3dae9ceacd2c72d070cbdd1。
- pin：cr1 10 名（pbkdf2 pwlen 负/nulls
  负、iter 负/outlen0 nullpw/正常、hkdf
  三 len 负、nulls 负/outlen0 nullsalt、
  random 负6/null 负/tse 双负判等、tse
  null 负/负对0/null 正、pem len 负 rc3/
  cap 负 rc9/null 正 slot777、b64url len
  负 slot777/cap 负放行、aes cap 负/klen
  负 null slot32/badtag rc4 不写/正常、
  ASM 守卫文本锁九标签+jl/jg 判与无
  jb/ja trunc），抽块单独编译跑 10/10
  （.tmp/cr1/pin_only）后 checkpoint，
  suite 日志内 10 名全 ok（1091-1100
  行）。净增 10 名。
- full suite：日志 .tmp/cr1/suite.log
  1826 行 md5 416d2c9e031fc42ffe7c1ecce6
  168879，尾行原文 `1645 passed;
  0 failed; 0 skipped`，rc0，501s
  <10 分钟，FAIL 逐名 0。基线 1635+净增
  10=1645 逐名合。注：首跑因 /tmp tmpfs
  512M 满（suite 临时文件）中途
  No space left 失败，清理自有
  /tmp/ocaml_sci_* 残留并设
  TMPDIR=.tmp/cr1/tmp 后重跑全绿，
  失败跑不计读数。
- 登记表：KF-NBR-01 gaps[2] 核正+
  last_seen 更新，entries/candidates/
  tombstones 23/0/18 不变（不退役：
  null-OOB/累积帽仍在），change_log
  51→52（末条 cr1-crypto-rest-guard，
  88205，type 改），layers A24/B12/C5
  不变，registry_sha256
  75535d71b7fb8e55e056ab7108b4d60a632ca
  0406ab0e8e0f02b3fe87118c337。
  validate（--probes）violations []、
  check-view diffs []、gate --expect
  23,0,18 --untested 0 ok；harness
  S6/T6/U6 全 PASS（证据行 73/104/
  138；锚同步 change_log52/末条
  88205）。
- 478 全扫**已跑**：同 hw1 口径
  corpus.json 475（md5 41a2200a…）+
  examples 3，interp run 对
  build-c+cc，单例 5s、4 并发。
  单跑 92.7s match328/mismatch0/
  emit_reject115/match_stub18/
  stub_surface7/timeout10，静默0；
  consumer 判定 mismatch 面全 0、
  timeout 面登记等价10/未解释0。
  逐名对照 hw1 全扫：cat/rc/stdout 差
  0 例，stderr 差 3 例 timeout
  server_src stub 刷屏量，非本段面。
  证据 known-fork-registry-corpus478-
  cr1-evidence-20261224.jsonl.gz 入仓
  （11 行，gz 778,433 字节 md5
  d704c4db3fe838a82fffc669f9916e3d，
  解压 200,206,642 字节 md5
  1cc53f0d5e5f1152f2ef8543f4e74004
  一致）；原始 sweep.jsonl 在
  .tmp/cr1/corpus478/（scratch 保留
  未清）。

## 未验/残差/待裁明列

- len 极大残差 fork1（probe p62）：
  sa_pbkdf2 pwlen=2^62 时 interp
  Int64.to_int 截断负作空 pw 返 0，
  emit_c pwlen>SA_CX_DATA_MAX（1GiB）
  返 1，ASM 正数极大入 hmac timeout，
  三端三形。同类极大正数 len/iter/
  out_len/cap ASM 仍越界/无符号面。
  属 len 极大/i63 待裁登记，本段不
  自决，形已探登记，不阻塞段内闸。
- KF-NBR-01 其余邻面维持：一般
  null/OOB SIGSEGV（含 null out slot、
  wild 非 null ptr、crypto 邻簇 x509/
  rsa/ecdsa/ed25519/bcrypt 等规格面）、
  heap 累积超帽 panic107、unicode 40M
  arena 残差、RLIMIT_AS 代价，未动。
  超帽正数 malloc/realloc fork2 维持
  登记待裁。aes decrypt 临时缓冲 heap
  cap 满返 1（累积帽面同登记）。
- 待裁维持：40M arena 扩容、calloc
  ASM 面、RSA>2048 客户端
  CertificateVerify ASM 响亮拒、
  KF-TLS-01 连绿销登记阈值 N，未动。
- KF-NBR-04/05 shapes 陈旧、KF-SIG-01
  SIGPIPE 继承分叉维持登记未动。
