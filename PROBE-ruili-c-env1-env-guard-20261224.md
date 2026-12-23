# PROBE ruili-c KF-NBR-01 sa_env 守卫（2026-12-24）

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
磁盘 111G。

选型：登记表 23/0/18 change_log57 现读后，
KF-NBR-01 gaps[2] null-OOB 邻簇前段已覆盖
mem_copy/null helpers/unicode/malloc/
sa_str/sa_string 检索+产出/crypto hash+
余簇/DER/net 地址/sa_fmt/sa_global/
sa_bytes_buffer；剩余 bcrypt/rsa
sign-verify-oaep、ed25519/ecdsa
sign-verify 为规格面残差挂账不动，一般
null/OOB、heap 超帽 panic107、40M arena、
超帽 fork2、calloc、i63 一般形不动。
sa_env 七名（sa_env_get / _has / _set_var /
_remove_var / _buffer_data / _buffer_len /
_buffer_free）为未覆盖的 key/value
ptr+len 与 descriptor 句柄邻簇，可真推进。

方向：emit_c sa_cx_env_in/key_bad 已钉——
key 空/含 NUL/含 '='、klen 负归一空、
null key 正 len、klen 超 DATA_MAX
（1073741824）皆坏 key：get 返 0、has 返 1、
set/remove 返 1 且不入表/不删；value 负
len 归一空、null value 负/0 len 存空值、
null value 正 len 与 vlen 超 DATA_MAX
set 返 1 内容不变；set 拷贝 key/value
（改原 buf 不影响），get 返 descriptor
（len 在 +0、bytes 在 +16，buffer_len/data
同读，free 恒返 0 且 descriptor 不朽
free 后仍可读，两次 get 句柄相异）；
buffer unknown/null/huge 句柄 data 返
null、len 返 0、free 返 0。interp 坏 key
语义同 emit_c，但 null 正 len 抛
error[Runtime]: expected pointer、len 超界
panic101 越界（响亮分叉，本段镜像 emit_c
守卫）；ASM 分叉：has 坏 key（空/=/NUL/
负/null0/null 负）返 3 静默，null 正 len
key/value 解引用 SIGSEGV，set 负/null 负
vlen rep movsb SIGSEGV，buffer_data
unknown/null/huge 返 h+16 非 null 静默、
buffer_len unknown/huge 解引用 SIGSEGV，
override 表固定 32 槽第 33 个 distinct
key 起 set 返 5 静默。表容量方向未锁
（interp/emit_c 无帽），本段扩 ASM 表至
4096 槽，超帽形登记残差（probe p63）；
klen 极大 i63 形（2^62）emit_c i63 归一
负作坏 key、interp to_int 截断负作空、
ASM 有符号超 DATA_MAX 判坏，三端同归
坏 key 不登记残差（probe p64）。

probe 64 形（正常/覆盖/删除/拷贝/大值 18
+ 坏 key get/has 14 + set 坏 13 + remove
坏 7 + buffer 句柄 9 + 残差 2，三端同
源码，期望 rc+len/data 字节，脚本
.tmp/env1/probe.py 不入仓，静默=同 rc 异
stdout，单形 8s 上限）：before
match37/fork27/静默11。段内静默10：
ASM has 坏 key 返 3 共 6、buffer_data
非 null 3、klen huge62 返 3 共 1；残差
p63 静默1（计入静默11）。fork 非静默16：
interp null 正 len Runtime 与 ASM
SIGSEGV 共 7、interp len 超界 panic101
共 5（ASM has/get/set/remove 坏值或
SIGSEGV 族）、ASM set 负/null 负 vlen
SIGSEGV 2、buffer_len unknown/huge
SIGSEGV 2。emit_c 全形 ok；interp 除
null 正 len/超界响亮 12 形外全 ok。

证据 known-fork-registry-env1-evidence-
20261224.jsonl（before 64 行，after 追加）。
