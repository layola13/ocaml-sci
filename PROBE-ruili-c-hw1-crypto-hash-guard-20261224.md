# PROBE ruili-c KF-NBR-01 crypto hash/hmac 簇守卫（2026-12-24）

依据 muse relay 88144「第十段入账83ef3eda
suite1625/0。第十一段自选继续。」基线
83ef3eda3d2c20365b02e1cc60a87f711d5910a1
（第十段 KF-NBR-01 gaps null-OOB sa_string_*
产出型十名头，已推 layola13/ocaml-sci 回读
一致，suite1625/0/0，登记 23/0/18
change_log50，478 match329/mismatch0/
timeout9/静默0），分支
ruili-c-panic-residual-design，工作区
~/workspace/ocaml-sci-panic-residual-design。
开工现读 HEAD/分支与基线一致、tracked 干净
（既有 untracked scratch 不入仓不删）、磁盘
112G 可用；登记表现读 23/0/18。不推送、不发
relay、不改水位（完工后 watch 核推回读汇报
muse）；不碰 held 项（residual11/21/24/25、
inventory166/169、resweep99、ococ hello、27、
SAB）；残差挂账不动（len 极大 i63、40M
arena、超帽 fork2、calloc、一般 null-OOB
待裁面不自决规格）。

选型：KF-NBR-01 gaps[2] null-OOB 面子簇
crypto hash/hmac 十名（sa_md5 / sa_sha1 /
sa_sha256 / sa_sha384 / sa_sha512 /
sa_hmac_sha1 / sa_hmac_sha256 / sa_hmac_sha512 /
sa_hmac_sha1_hex / sa_hmac_sha256_hex，ASM
.Lhw_* wrapper 同段）。登记表其余条目现读
排除：KF-DIR-05 held 随166；KF-LDN-01/02
writev/sendmsg 待实施批；KF-SIG-01 SIGPIPE
翻向无裁定；KF-NBR-04/05 shapes 陈旧纯证据；
PAN/TMO 登记等价与 flaky 无真推进面；
KF-TLS-01 残差待裁。hash/hmac 方向已锁且
两端同值：interp len 经 Int64.to_int 后
bytes_of_ptr len<=0 作空串、null 正 len 与
null out 返 1、hmac_hex 先写 out_len=need
（40/64）再 cap<need 返 9、cap 判定先于
null out 返 1；emit_c sa_cx_cr_hash/
hmac_entry/hmac_hex 同值（digest/hmac 内
len<0 归一 0、cap 有符号比）。唯 ASM wrapper
只判 len 零：负 len 入 digest/hmac_gen 按
无符号巨大长度越界读 SIGSEGV；null+负 len
误判 bad 返 1（两端作空串返 0，静默错值）；
hmac_hex cap 无符号 jb，cap 负被当巨大
容量放行返 0 并写 hex（两端返 9 不写，
静默错值）。邻簇 pbkdf2/hkdf/random/
timing_safe_equal/pem/x509 等规格面不入段，
维持一般 null-OOB 登记；帽面（正数极大
len，emit_c SA_CX_DATA_MAX=1GiB 返 1 对
interp 界检查/i63 截断）不在本段。

probe 47 形×三端同源码（期望 rc+摘要前
8 字节/hex 前 8 字符+out_len 编码 ok/
rc42，哨兵 170 验不写，脚本
.tmp/hw1/probe.py 不入仓，静默=同 rc 异
stdout）：before match22/fork25/静默10。
interp 47 形全 ok；emit_c 除 p47 残差外
全 ok（方向已锁证据）。fork25 中静默10
全在段内（null+负 len 返 1×7：p03/p06/
p09/p12/p15/p29/p42；hmac_hex cap 负
放行×3：p35/p41/p43）；非静默 fork14 为
负 len ASM SIGSEGV（rc -11）对两端 ok；
match22 为正常形与 null 正 len/null out/
null out_len/cap 小/cap 精确/len0 形。

残差（probe p47）：sa_sha256 len=2^62 时
interp Int64.to_int 截断负作空串返空摘要
rc0，emit_c len>SA_CX_DATA_MAX 返 1，ASM
正数极大越界读 SIGSEGV，三端三形。同类
len 极大正数与 i63 截断形属 len 极大/i63
待裁登记，本段不自决，形已探登记，不阻塞
段内闸（after 预期 match46/fork1 段内
静默0）。

实施方向（镜像两端，不发明新表面）：ASM
hash 五名 len<=0 归一 0 跳 null 判、len>0
且 data null 返 1、out null 先返 1；hmac
klen/mlen 各自 <=0 归一 0 跳对应 null 判；
hmac_hex cap 改有符号 jl 判 trunc、klen/
mlen <=0 归一 0 写回栈槽跳 null 判，判定
序（out_len null→写 need→cap→null 面）
不变。正常形路径不加逐字节检查。

证据 known-fork-registry-hw1-evidence-
20261224.jsonl 本提交 47 行（before），
实施后补 after 47 行共 94 行。
