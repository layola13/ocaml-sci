# DESIGN ruili-sart 段29：timeout6件分类 + 478收尾 2027-01-02

基线 764eed1c（段28 match356/both_reject115/mismatch1
http2settings口径差/silent0/cc_fail0/ocaml_reject0，
timeout_both4 + timeout_ocaml2）。

## timeout6件清单（diff28-out亲核）

| hash | name | cat | 初判 |
|---|---|---|---|
| 856b063763 | m | timeout_both | 源码 jmp L_E 自环，设计内死循环 |
| aa9be8cd9b | server_src | timeout_both | ssh server listen/accept 等客户端，harness无客户端 |
| 561a74df1f | server_src | timeout_both | 同上 |
| ca81c6fbd7 | server_src | timeout_both | 同上 |
| b379df7654 | httpasync_src | timeout_ocaml | http://127.0.0.1:9 闭端口，sart ok rc0，OCaml >5s |
| 45cf214bd6 | httpfetch_src | timeout_ocaml | 同上闭端口 fetch，sart ok rc0 |

## 核实法

6件两版二进制（diff28-out/sweep/<hash>/）单跑加长
超时30s计时：真hang（sart侧）定位修；两版同hang
（设计/等客户端）登记环境/语料性质；OCaml侧独hang
登记 oracle 时序，不改 sart 语义凑 oracle。

## 收尾

重跑478同口径（diff29.py三段）+ hello/fib/vtable
不回归，RESULT 给差分全程收尾表（段20->29）与
余项清单（mismatch1口径差、timeout分类结论）。
