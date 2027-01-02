# DESIGN ruili-sart 段23：silent5修复+mismatch39分类首批 2027-01-02

基线 a4fffc96（段22：match310/both_reject96/cc_fail_sart7/
mismatch39/silent5/ocaml_reject_sart_run17/timeout_both4/
timeout_ocaml3/ocaml_reject_sart_cc_fail2）。

## silent5根因（亲核生成C）

1. sin/cos/tan/pow _src（ab570596e1/d524b109f6/899bb8f063/
   cd3f0729c7）：两版同形直达libm。OCaml侧inf/pole时
   errno=33 EDOM/34 ERANGE，sart侧errno保持42。实测
   glibc sin(inf)/pow(0,-1)本身不设errno（bits构造inf
   小探针两宏形均42）；OCaml生成C中p为字面bits常量，
   cc -fmath-errno常量折叠带errno store，sart侧
   p=sa_bits(INFINITY)经函数形不折叠。修法不靠折叠：
   裸math extern调用点改走errno wrapper
   sa_cx_math_{sin,cos,tan,pow}（helper shard新块，
   定义级shrink按token保留）：sin/cos/tan入参inf
   设EDOM(33)；pow pole(±0,负奇/负)设ERANGE(34)、
   域错(负底非整指数)设EDOM(33，libm已设亦同值)、
   溢出/下溢ERANGE(34，libm已设)。NaN入参不动errno
   （enan=42两版同）。仅extern无body且名在
   {sin,cos,tan,pow}时改写，参形f64。
2. bca931cadb fmt族：非pad。sart sa_fmt_f64_into/
   shortest_into臂对已是double的sa_p0再sa_f64((uint64_t))
   双重转换（1.5→1→5e-324，打印0.00/5e-32）；
   sa_fmt_bytes_into委托sa_cx2_fmt_bytes_into，
   cap/len负值语义异于OCaml臂（len=-1应出0长、
   cap=-1应不写）。修：f64两臂去sa_f64直传sa_p0；
   bytes臂改OCaml形sa_fmt_into(data,len>0?len:0,...)。

## mismatch39分类（段22逐件）

- silent5：上， 本段修。
- sart崩溃-6×5：readlink/read/gethostname/recv/0222a233a8
  （guard abort误杀或真崩，首批查readlink/read/
  gethostname三_src）。
- sart rc233×3：descriptor/descriptor_env_paths/asm_mirror
  （OCaml rc0，sart响亮233误杀）。
- sart rc235×1 calloc_src（OCaml rc0）；OCaml rc235×4
  sart rc0（f5e6/dc0e/e9d1/1139，guard放行）。
- OCaml rc1 sart rc0×13：guard/前端校验放行类
  （含loud_cap、gasm_store_codes）。
- rc编码差：http2settings 233/0、0f8cea4ae4 229/0、
  thr_gaps 0/7、f0f1/5d14 1/3、0cede/c27d 0/1。
- sart -11×1：9c916a3e5b。

首批：silent5全修 + 崩溃/233误杀类能定位者同段修，
余类登记RESULT下一段。478同口径重跑报迁移。
