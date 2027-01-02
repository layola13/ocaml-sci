# RESULT ruili-sart 段23：silent5修复+mismatch首批 2027-01-02

基线 a4fffc96（段22 match310/mismatch39/silent5）。
DESIGN 0f344aab先行。

## 实现

1. math errno wrapper（ec_call_expr改写+ec_helpers_at
   新块）：裸sin/cos/tan/pow extern走sa_cx_math_*，
   inf设EDOM33、pow pole设ERANGE34、域错EDOM33，
   NaN不动。根因：glibc libm本身不设，OCaml形靠
   cc -fmath-errno常量折叠带errno store，sart形
   sa_bits(INFINITY)不折叠（小探针实测）。
2. fmt族（bca931cadb）：sa_fmt_f64_into/shortest_into
   臂去sa_f64双重转换直传double sa_p0；
   sa_fmt_bytes_into改OCaml形sa_fmt_into
   (len>0?len:0,cap原样)，负len/cap语义对齐。
3. mismatch首批两修：
   - prelude前置#undef _FORTIFY_SOURCE/define 0：
     sart定义_GNU_SOURCE触发Ubuntu fortify chk，
     readlink/gethostname/recv大size调用abort(-6)，
     OCaml生成C无此宏不fortify。关后readlink/
     gethostname逐字match，recv由-6变rc0（OCaml
     rc1，仍mismatch归guard放行类）。
   - calloc调用点wrapper sa_cx_libc_calloc_checked：
     溢出/负参返NULL+ENOMEM12（同直达libc），
     不再panic107。calloc_src转match。

冷编17/17 rc0 3.446s，bin 11,614,720B。
hello/fib/vtable生成C 8810/10587/10949B
（段22为8761/10538/10900，+49B），cc运行rc0。
逃逸新基线：hello --shrink=0与SA_EMIT_C_SHRINK=0
两路md5同b729c860…，885,475B。

## 478重跑（同口径三段，diff23.py）

| cat | 段22 | 段23 |
|---|---|---|
| match | 310 | 318 |
| both_reject | 96 | 96 |
| cc_fail_sart | 7 | 7 |
| mismatch | 39 | 30 |
| ocaml_reject_sart_run | 17 | 17 |
| timeout_both | 4 | 4 |
| timeout_ocaml | 3 | 4 |
| ocaml_reject_sart_cc_fail | 2 | 2 |
| silent | 5 | 0 |

silent清零。mismatch 39中9转match（silent5+
readlink/gethostname/calloc/read_src），recv由
-6变rc0仍mismatch；1件match转timeout_ocaml
（时序件，同段22形态）。

## mismatch余30分类（下一段）

- OCaml rc1 sart rc0放行类约14件（含loud_cap、
  gasm_store_codes、recv）：registry真实现/
  前端校验口径。
- descriptor形233×3：sa_env_get等返回descriptor
  {len,..,data@+16}，sart env臂句柄形不合，
  panic105。需descriptor形对齐段。
- OCaml rc235 sart rc0×4、http2settings 233/0、
  0f8cea 229/0：rc编码/guard类。
- thr_gaps 0/7、f0f1/5d14 1/3、0cede/c27d 0/1、
  0222a233a8 1/-6、9c916a3e5b 1/-11。

证据：~/workspace/rattle-refactor/diff23.py、
diff23-out/sweep-{0-160,160-320,320-478}.jsonl（仓外）。
未推，等主会话推回读。未发relay/BEAR，未改memory，
未碰held/SAB/OCaml树（只读）。
