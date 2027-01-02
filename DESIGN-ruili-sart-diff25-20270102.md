# DESIGN ruili-sart 段25：mismatch余13逐件 2027-01-02

基线 523ab277（段24 match336/mismatch13/silent0）。

## 逐件分类（最小复现已核）

1. http2settings 233/0：OCaml weak stub响亮、sart真实现，
   口径差登记，不修。
2. 0f8cea 229/0：sa_print_bytes len声明i32、实参
   4294967299，sart ec_to_c窄化cast截断为3放行；
   OCaml读全u64槽忽略声明宽度（emit_c注释明示），
   guard panic101。真缺陷：ec_to_c整数型改(uint64_t)
   全槽传递（libc真原型处C转换自行截断，弱桩helper
   原型uint64与OCaml同形）。
3. thr_gaps 0/7：位掩码/逐k探针定位k16，
   sa_fd_write(1,MSG,-1)后last_errno sart=14
   (EFAULT，write大size) vs OCaml=22(EINVAL，
   len<0显式守卫)。真缺陷：fd_write/fd_read臂加
   len<0守卫，sa_cx2_errno=22 return -1。
4. global族9件（ed9e/594c/279f/b92e/gasm_store
   1/0、f0f1/5d14 1/3、9c916a 1/-11崩溃、
   0cede/gasm_empty 0/1）：sart臂指旧
   sa_cx_global_*(uint64 len、无bad检查、dup空指针
   崩溃、bytes_get空buf返1、负klen当大uint64)；
   OCaml指sa_cx_st_global_*(st_in slice：
   len>DATA_MAX或len>0&&!p为bad返1、len<=0空键、
   bytes_get空out只报olen返0、cap<n返9仍拷cap)。
   真缺陷：ec_helpers_ar shard补st版
   set/set_once/get/bytes_set/bytes_get+bytes表，
   ec_body_a五臂改指st版（add已是st版）。

预期：mismatch 13->1（http2口径差），match+12。
风险：ec_to_c全槽传递影响全部extern调用，
478重跑同口径核迁移；hello/fib逃逸登记。
