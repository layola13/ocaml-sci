# PROBE ruili-c KF-NBR-01 DER/x509 cap 守卫（2026-12-24）

依据 muse relay 88313「第十二段入账5d195fb8
suite1645/0。第十三段自选继续。」基线
5d195fb8dc5e344ee5b267501829f3ddd935dc93，
分支 ruili-c-panic-residual-design。开工现读
HEAD/分支一致、tracked 干净（既有 untracked
scratch 不入仓不删）、磁盘 112G 可用；登记
23/0/18。

选型：KF-NBR-01 gaps[2] null-OOB 邻簇
（第十二段 RESULT 明列 x509/rsa/ecdsa/
ed25519/bcrypt 等规格面）中 DER 产出型
十二名：sa_x509_spki / sa_x509_subject /
sa_x509_subject_cn / sa_x509_public_key /
sa_x509_validity / sa_ecdsa_signature_
der_to_raw / sa_ecdsa_signature_raw_to_der /
sa_rsa_jwk_to_spki / sa_rsa_spki_to_jwk /
sa_ecdsa_p256_public_key_from_spki /
sa_ed25519_public_key_from_spki /
sa_ed25519_seed_from_pkcs8。方向已锁：
interp/emit_c 负 len 返 1（null 负同）、
cap 有符号判（cap 负返 9、olen 先写、
不写 out）、null out 返 1（olen 已写）、
null olen 返 1 不写、public_key algo 先
于 write_out 写、validity/抽取型 null
槽返 1 不写。排除：held 项、40M arena、
超帽 fork2、calloc、i63 极大 len 待裁
（p53 形已探三端同返 1，无 fork）、
bcrypt/rsa sign/verify/oaep/ed25519/
ecdsa sign-verify 规格面留邻簇。

probe 78 形×三端同源码（期望 rc+内容首
字节/slot，哨兵 170 验不写，脚本
.tmp/x1/probe.py 不入仓，静默=同 rc 异
stdout，单形 8s 上限）：before
match69/fork9/静默9。静默9 全为 ASM
cap 负无符号放行写 out 返 0（p05/p08
spki、p14 subject、p20 cn、p26
public_key、p47/p52 raw_to_der、p58
jwk_to_spki、p64 spki_to_jwk），interp/
emit_c 78 形全 ok。负 len/null 面 ASM
已守卫三端同。证据
known-fork-registry-x1-evidence-20261224
.jsonl before 78 行 md5
8d306dbf06413871ff9a54a1cc38abc8。

实施方向：ASM DER write_out 共享 cap 判
无符号改有符号（镜像 interp
x509_write_out / emit_c sa_cx_der_
write_out 的 len>cap 有符号），段内静默
清零为门。
