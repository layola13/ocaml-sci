# RESULT ruili-sart 段29：timeout6件分类+478差分收尾 2027-01-02

基线 764eed1c（段28 match356/both_reject115/mismatch1
http2settings口径差/silent0/cc_fail0/ocaml_reject0，
timeout_both4+timeout_ocaml2）。DESIGN 640a2109先行。
本段无代码改动：6件逐件加长超时实证后均非 sart 真
hang，不改语义凑 oracle。

## timeout6件分类（单跑30s计时亲核）

| hash | name | 结论 |
|---|---|---|
| 856b063763 | m | 设计内死循环：源码 jmp L_E 自环，两版30s均不退 |
| aa9be8cd9b | server_src | 语料性质：ssh auth stub返错后 L_AUTH 无出口循环，两版均不退 |
| 561a74df1f | server_src | 同上 |
| ca81c6fbd7 | server_src | 同上（accept/auth_next两版同形返2，循环在程序侧） |
| b379df7654 | httpasync_src | oracle时序：闭端口127.0.0.1:9，sart即时ok rc0，OCaml 30s仍阻塞（RSS恒定，非忙等） |
| 45cf214bd6 | httpfetch_src | 同上，sart即时ok rc0，OCaml 30s仍阻塞 |

ssh三件附带读数：两版同为 alloc 泄漏循环，OCaml
RSS约350MB/s、14-24s被OOM杀（rc-9），sart约
3.5MB/s、30s仍跑；差异在 alloc 形状，不改变
不终止结论。http两件 sart 行为正是用例 chk 期望
的错误码路径（ok），OCaml 侧 connect 无超时阻塞
属 oracle/环境时序，登记不修 sart。

## 478重跑（同口径三段，diff29.py）

冷编17/17 rc0 3.516s，bin 11,663,888B与段28同字节。
hello/fib/vtable生成C 10077/11896/12473B与段28逐一
相同cc运行rc0；逃逸hello两路md5同475c4feb…890,773B。

| cat | 段28 | 段29 |
|---|---|---|
| match | 356 | 355 |
| both_reject | 115 | 115 |
| cc_fail_sart | 0 | 0 |
| mismatch | 1 | 1 |
| ocaml_reject_sart_run | 0 | 0 |
| timeout_both | 4 | 4 |
| timeout_ocaml | 2 | 3 |
| silent | 0 | 0 |

match-1为 rsakeygen_src e4bc24474d 时序 flaky：
并行负载下 OCaml 超5s窗，单跑两版各两次均 ok
rc0（OCaml 3.05/4.33s，sart 0.88/1.94s），非回归。

## 478差分收尾（段20->29）

match 115->355（有效峰值356）、both_reject 96->115、
cc_fail_sart 209->0、mismatch 34->1（余 http2settings
口径差：sart 真实现 rc0、OCaml weak stub rc233）、
silent 2->0、ocaml_reject 17->0。余项仅三类且均
已分类登记：mismatch1口径差、timeout_both4设计/
语料不终止、timeout_ocaml2 oracle时序（+1 flaky
时序件）。478口径下 sart 无未分类差分。

证据：~/workspace/rattle-refactor/diff29.py、
diff29-out/（仓外）。
未推，等主会话推回读。未发relay/BEAR，未改memory，
未碰held/SAB/OCaml树（只读）。
