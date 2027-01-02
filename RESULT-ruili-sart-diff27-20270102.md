# RESULT ruili-sart 段27：fallible响亮panic wrapper + _getpid 2027-01-02

基线 bd331914（段26 match348/mismatch1/silent0，
cc_fail7）。DESIGN 3f9ab93a先行。
BEAR裁决：不许静默吞，wrapper非fallible时
错误显式panic，不返回垃圾uint64。

## 实现

1. sa_ec_d p01 ec_extern_def：raw-fallible臂
   （sa_fs_metadata/_free）在wrapper非fallible时
   改写为取struct、status非零 sa_panic(105)、
   返value。panic码105=null or invalid pointer，
   与既有码表对齐；status原值不入panic码登记。
   OCaml版静默取.value丢status，本段不照抄。
   return_fallible形不变。
2. metadata臂改走 ag sa_cx_fs_meta_fallible
   kind0（lstat口径与OCaml meta_fill同，注册
   cx2表供field臂）：cx2原臂stat口径悬空软链
   失败、is_symlink恒0偏差（段7登记）一并修。
   _free臂仍cx2（坏句柄status=2）。
3. _getpid：sigs含无body _getpid时发POSIX shim
   `static int _getpid(void){return getpid();}`
   （OCaml prelude同形），_WIN32不发。

冷编17/17 rc0 3.543s，bin 11,631,104B。
探针：坏路径metadata panic105 rc233 stderr
PANIC、真路径h非零free rc0、坏句柄free
panic105 rc233。hello/fib/vtable生成C
10077/11896/12473B与段26逐一相同cc运行rc0；
逃逸hello两路md5同475c4feb…890,773B同段26。

## 478重跑（同口径三段，diff27.py）

| cat | 段26 | 段27 |
|---|---|---|
| match | 348 | 354 |
| both_reject | 110 | 110 |
| cc_fail_sart | 7 | 0 |
| mismatch | 1 | 2 |
| ocaml_reject_sart_run | 5 | 5 |
| timeout_both | 4 | 4 |
| timeout_ocaml | 3 | 3 |
| silent | 0 | 1 |

cc_fail7全清（fallible6转match、_getpid转match，
link_src悬空软链经lstat对齐转match）。
mismatch2：http2settings口径差（旧）、
bind_src silent1为端口复用flaky，单跑两版
输出逐字同fails=0 e=42,22,9,88,14,22,22,42,98。
余项：tracked types 5（ocaml_reject）、
timeout7、http2settings1。

证据：~/workspace/rattle-refactor/diff27.py、
diff27-out/、diff27-probe/（仓外）。
未推，等主会话推回读。未发relay/BEAR，未改memory，
未碰held/SAB/OCaml树（只读）。
