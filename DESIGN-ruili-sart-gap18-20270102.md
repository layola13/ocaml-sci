# DESIGN ruili-sart 移植段18：登记臂缺口43名整批清零

承 gap17（e8e1f66e，覆盖1198、登记臂缺口43）。
余43名整批：growvec3 + js3 + term3 + assert2 +
crypto2 + hexdec2 + mfind2 + npm_ns2 + regex2 +
test2，及 ee_emit/ee_on/fd_close/fd_open/fd_read/
hash_update/npm_isabs/npm_iseq/npm_parallelism/
npm_totalmem/pthread_spawn_detached/sa_b64dec/
sa_esc_html/sa_global_u64_add/sa_host_is_bun/
sa_math_random/sa_signal_pending/sa_sigprocmask/
sa_std_close/sa_std_compress_supported 单名。
脚本/产物在 ~/workspace/rattle-refactor/gap18-out/。

做法同前段：43 名探针（guard 参、全零参）OCaml
版（只读头 b0c908d）生成 C 抽臂行与 helper 闭包，
逐字移植进 ec_body_ac + 新 shard ec_helpers_ar
（p02.rt 接线 aq 后）。适配口径沿用：sa_cx_fs_i63
->sa_cx_i63、SA_CX_DATA_MAX->1073741824LL、
stage/out_ok/reg/shadow/glock 去除登记、prelude
按需。无 sa_ 前缀名（ee_*/fd_*/hash_*/npm_*/
pthread_*）与既有 sart 定义冲突逐名核对改名登记。

门禁：臂行逐字对照、cc 两版、全零参对照、真
harness（growvec/js/term/crypto/hexdec/b64/esc/
regex/mfind/npm/signal/global 等坏形与真值）、
hello/fib/vtable 不回归、逃逸 byte-identical
登记、census 缺口 43->0。478/541 不冒认。
