# DESIGN ruili-sart 移植段16：bytes/thr/thread/json/pty 33名

承 gap15（98413dc9），OCaml 对照只读头 b0c908d。
起点覆盖 1131、登记臂缺口 110（census.py 复核，
脚本/产物 ~/workspace/rattle-refactor/gap16-out/）。

## 本段 33 名（census 顺序）

sa_bytes 7：buffer_append/append_byte/clear/data/
free/len/new（st_bbuf_* helper）。
sa_thr 7：cond_broadcast/cond_wait/join/
mutex_lock/mutex_unlock/tls_get/tls_set。
sa_thread 7：as_pthread_t/into_pthread_t
（tk_pthread_t）、current_id、local_slot、
local_supported、raw_pthread_join、yield_now
（无 helper）。
sa_json 6：as_bool/as_f64/as_i64、object_key_at、
writer_finish_buffer、writer_write_node。
sa_pty 6：kill/pid/read/resize/winsize/write。
全 value 臂（guard 0..4），32 helper。

真 type 对齐登记：sa_thread_as/into_pthread_t
i32 vs u64（4 处真对齐之一），按 OCaml 口径
逐字移植登记，不擅自改语义。

## 闭包与适配口径

新 shard ec_helpers_ap 逐字移植 OCaml 生成 C
helper 闭包（闭包抽取，预处理合并块手工补入、
块按 C 声明序重排；sart 既有定义不重复，冲突
改名登记）。适配沿前段：sa_cx_fs_i63->
sa_cx_i63、SA_CX_DATA_MAX->1073741824LL、
stage 去除、out_ok/reg_* 按既有口径处理并
逐处登记。不改语义。

## 验证

33 名探针逐名 build-c，臂行与 OCaml 生成 C
对照；cc+运行全零参两版对照；真 harness：
bytes buffer 往返、thr mutex/tls、thread
current_id/yield、json writer/as_*、pty 坏句柄
（真 pty 环境允许则 spawn shell 读写）；
hello/fib/vtable 不回归；逃逸两路 md5 登记。
478/541 未随附不冒认（541 整合时 BEAR 跑）。
预期覆盖 1131->1164，登记臂缺口 110->77，
五族清零。
