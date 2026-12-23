# PROBE ruili-c KF-NBR-01 crypto 余簇守卫（2026-12-24）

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
null-OOB 待裁面不自决规格）。

选型：KF-NBR-01 gaps[2] null-OOB 面子簇
crypto 余簇九名（sa_pbkdf2_hmac_sha256 /
sa_hkdf_sha256 / sa_crypto_random_bytes /
sa_crypto_timing_safe_equal / sa_pem_decode /
sa_base64url_encode / sa_base64url_decode /
sa_aes_gcm_encrypt / sa_aes_gcm_decrypt），
即第十一段明列未入段的 pbkdf2/hkdf/random/
timing/pem 邻簇加 base64url/aes_gcm 同形面。
登记表其余条目现读排除同前段（DIR held、
LDN 待实施批、SIG 无裁定、NBR-04/05 陈旧、
PAN/TMO 等价 flaky、TLS 残差待裁）。
方向已锁且两端同值（interp/emit_c
sa_cx_cr_pbkdf2/hkdf/random/timing_equal/
pem_decode、sa_cx_base64url_encode/decode、
sa_cx_aes_gcm 逐名现读）：pbkdf2 iter<1 或
out_len<0 返 1 先于 null 面、pwlen/slen 负
归一空串（null 负放行）、out_len=0 仍查
null 正 len 返 1；hkdf out_len<0 或 >8160
返 1、salt/ikm/info 负归一（salt 空走
zeros32 extract）、out_len=0 同查 null 正
len；random len=0 返 0、null 返 1、负 len
返 6 不写；timing out null 返 1、slot 先写
0、alen/blen 负归一空（双负等长判等 1、
负对 0 判不等 0）、null 负放行；pem
out_len null 返 1、pem/label 负归一空、
未找到 slot=0 返 3、cap 有符号 dlen>cap
返 9、null 正 len 返 1 且 slot 不动；
base64url dlen 负返 1 slot 不动、slot=need
后 cap 无符号判 trunc（cap 负放行写）、
out null 在 cap 后返 1、decode len%4=1
返 1 slot 不动；aes_gcm alen/dlen 负返 1
slot 不动、klen 负不查 null（null 负亦然）
先写 slot=olen、cap 有符号 olen>cap 返 9、
out null/klen 非 16/32 在其后返 1、decrypt
tag 不符返 4 不写 out。唯 ASM wrapper 分叉：
pbkdf2 iter/out_len 无符号判（负放行入
hmac/写出循环 timeout）、pwlen/slen 负入
hmac_gen/alloc 越界、null 负误返 1、
out_len=0 先返 0 跳 null 查；hkdf
salt/ikm/info 负同类、null 负误返 1、
out_len=0 跳 null 查；random 负 len 入
getrandom 巨大 count 实测非 6 错值；
timing 双负等长无符号循环越界 SIGSEGV、
null 负误返 1；pem slot 预写 0（null 正
len 返 1 时 slot 被改，静默）、pem 负 len
查找错值、null 负误返 1、cap 无符号 ja
cap 负放行写；base64url dlen 负按无符号
巨大 need 写 slot 返 9（两端返 1 slot
不动，静默）；aes cap 无符号 ja cap 负
放行写、klen 负 null 先返 1 slot 不动
（两端 slot=olen，静默）、decrypt tag
不符已写明文入 out（两端不写，静默）。
x509/rsa/ecdsa/ed25519/bcrypt 等规格面
不入段，维持一般 null-OOB 登记；帽面
（正数极大 len）不在本段。

probe 62 形×三端同源码（期望 rc+内容前
8 字节/slot 编码 ok/rc42，哨兵 170 验
不写，脚本 .tmp/cr1/probe.py 不入仓，
静默=同 rc 异 stdout，单形 8s 上限）：
before match35/fork27/静默18。interp
62 形全 ok；emit_c 除 p62 残差外全 ok
（方向已锁证据）。fork27 中静默18 全在
段内（pbkdf2 p04/p07、hkdf p14/p17、
random p20、timing p27、pem p32/p34/
p35/p36/p38、base64url p42/p49、aes
p55/p56/p59/p60/p61）；非静默 fork8 为
负 len/iter/out_len ASM timeout 或
SIGSEGV（p02/p03/p05/p06/p11/p12/p13/
p26）；match35 为正常形与既有守卫形
（hkdf out_len 负/超、random null 面、
timing 正常与负对 0、pem label 负/
cap 小/null out/null olen、base64url
cap 负放行/cap 小/null 面、aes alen/
dlen 负等）。p62 为残差形（见下）。

残差（probe p62）：sa_pbkdf2 pwlen=2^62
时 interp Int64.to_int 截断负作空 pw
返 0，emit_c pwlen>SA_CX_DATA_MAX 返 1，
ASM 正数极大入 hmac timeout，三端三形。
同类 len 极大正数与 i63 截断形属 len
极大/i63 待裁登记，本段不自决，形已探
登记，不阻塞段内闸（after 预期
match61/fork1 段内静默0）。

实施方向（镜像两端，不发明新表面）：
ASM 九名入口常数判归一——pbkdf2 iter<1
或 out_len<0 有符号返 1、pwlen/slen
<=0 归一 0 跳 null 判、out_len=0 不跳
null 查；hkdf 同理三 len 归一、salt
归一 0 走 zeros32、out_len=0 不跳 null
查；random 负 len 显式返 6（null 判序
不变）；timing alen/blen <=0 跳 null 判、
等长且 <=0 直接判等、循环只走正长；
pem 去 slot 预写 0（未找到路径本就写
0）、pem/label <=0 归一 0 跳 null 判、
cap 改有符号 jg 判 trunc；base64url
dlen<0 先返 1（slot 不动，cap 无符号
判不变）；aes cap 改有符号 jg、klen
null 判只在 klen>0 时、decrypt 先解到
栈临时再验 tag 后拷贝（tag 不符不写）。
正常形路径不加逐字节检查。

证据 known-fork-registry-cr1-evidence-
20261224.jsonl 本提交 62 行（before，
md5 5ea6a0549750c7c355e83389876027de），
实施后补 after 62 行共 124 行。
