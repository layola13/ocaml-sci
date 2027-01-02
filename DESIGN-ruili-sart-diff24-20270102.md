# DESIGN ruili-sart 段24：mismatch余30首批 2027-01-02

基线 39c36193（段23 match318/mismatch30/silent0）。

## 逐件分类（diff23 jsonl亲核）

放行类（OCaml rc1 sart rc0）主量是同一根因：
r18 guard调用点段22已移植，但guard_cap/cap_in/
guard_dest依赖sa_reg_lookup，sart侧是stub恒-1
（unknown-foreign放行）。受影响：write/send/
sendto/recv length past bound、snprintf buffer
too small、sscanf destination too small、
loud_cap、gasm_store_codes等约14件。

descriptor形233x3（descriptor_src/
descriptor_env_paths_src/asm_mirror_src）：
sa_env_get/sa_env_buffer_*无ec_body臂，走既有
cx2弱桩（sa_cx2_env_get_desc），与段14移植的
an shard env override表不互通：set_var写an表、
get读cx2（仅getenv），返回0后load panic105。
an shard已有desc_new/current_dir/home_dir等
descriptor形，缺env_get/desc_is/buffer三件套。

## 方案

1. registry最小实现（替at shard stub）：线性表
   {base,size}，sa_reg_add登记、sa_reg_lookup
   返回内含余量（base<=p<base+size -> size-(p-base)，
   p==base+size -> 0），sa_derived_find判p落在
   已登记块内（含one-past）供out-of-bounds形。
   登记点：@const数组（main入口sa_reg_init式
   逐个add，尺寸=声明字节数）、Alloc指令
   （stack/heap，尺寸=请求size）、descriptor
   （desc_new内add len+16）。
   风险：登记后guard对合法大len真缓冲误杀——
   缓冲来自malloc extern返回值未登记则lookup-1
   放行不变；alloc/const缓冲len<=size合法不杀。
2. descriptor对齐：an shard补sa_cx_env_get/
   desc_is/env_buffer_data/len/free（OCaml逐字，
   去stage/reg改走新registry），ec_body_ac加
   sa_env_get/sa_env_buffer_*三臂（+get共4臂），
   覆盖cx2弱桩。
3. alloc size guard：Alloc size>1GiB或负形
   panic107（235x4件，OCaml reg_stack_check形），
   stack/heap同。
4. 其余（ioctl/closedir/readdir/gasm/thr等）
   逐件最小复现后能修则修，登记余量。

验证：hello/fib不回归、逃逸登记、478重跑同口径。
