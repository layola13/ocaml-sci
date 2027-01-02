# DESIGN ruili-sart 移植段17：fd/pidfd/string/fmt/mem/ws/coop 34名

承 gap16（3d1f053f，覆盖1164、登记臂缺口77）。
census 顺序下一批整族：sa_std_fd6 + sa_std_pidfd6 +
sa_string6 + sa_fmt5 + sa_mem4 + sa_std_ws4 +
sa_coop3 = 34 名，全 value 臂。脚本/产物在
~/workspace/rattle-refactor/gap17-out/。

做法同前段：34 名探针（guard 参、全零参）OCaml
版（只读头 b0c908d）生成 C 抽臂行与 helper 闭包，
逐字移植进 ec_body_ac + 新 shard ec_helpers_aq
（p02.rt 接线 ap 后）。适配口径沿用：sa_cx_fs_i63
->sa_cx_i63、SA_CX_DATA_MAX->1073741824LL、
stage/out_ok/reg/shadow/glock 去除登记、SA_INLINE
等 prelude。pidfd 臂复用 proc helper（段6 已移植
侧表口径核对），mem 臂与既有 sa_mem_* 冲突名核对
改名登记。

门禁：臂行逐字对照、cc 两版、全零参对照、真
harness（fd dup/isatty、pidfd 坏句柄、string
concat/code_point、fmt into、mem copy/set、ws
accept_key/unmask、coop 坏形）、hello/fib/vtable
不回归、逃逸 byte-identical 登记。478/541 不冒认。
