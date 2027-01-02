# DESIGN ruili-sart 移植段13：缺口208 census + http 29名整批

承 net6（7206f9d6，net 清零），OCaml 对照只读头
b0c908d。起点覆盖 1033、登记臂缺口 208
（census.py 复核：arms 1098、covered 1033、
gap 208；脚本与 census.json 在
~/workspace/rattle-refactor/gap13-out/）。

## census（208名按族计数）

| 族 | 名数 | 族 | 名数 |
|---|---|---|---|
| sa_http | 29 | sa_std_ws | 4 |
| sa_net | 21 | sa_coop | 3 |
| sa_env | 17 | sa_growvec | 3 |
| sa_io | 14 | sa_js | 3 |
| sa_str | 9 | sa_term | 3 |
| sa_std_tui | 8 | npm_ns | 2 |
| sa_bytes | 7 | sa_assert | 2 |
| sa_thr | 7 | sa_crypto | 2 |
| sa_thread | 7 | sa_hexdec | 2 |
| sa_json | 6 | sa_mfind | 2 |
| sa_pty | 6 | sa_regex | 2 |
| sa_std_fd | 6 | sa_test | 2 |
| sa_std_pidfd | 6 | 单名族 | 20 |
| sa_string | 6 | | |
| sa_fmt | 5 | 合计 | 208 |
| sa_mem | 4 | | |

单名族 20：ee_emit、ee_on、fd_close、fd_open、
fd_read、hash_update、npm_isabs、npm_iseq、
npm_parallelism、npm_totalmem、pthread_spawn、
sa_b64dec、sa_esc、sa_global、sa_host、sa_math、
sa_signal、sa_sigprocmask、sa_std_close、
sa_std_compress（census.json byfam 合计 208）。

注：sa_net 21 是 sa_net_* fallible/unix_addr 形，
与已清零的 sa_std_net_* 不同族；sa_std_ws 4
为 ws 余部。

## 本段：最大族 sa_http 29名整批

client 11：body_reader_free、free、
req_add_header、req_free、req_send、
req_set_body、resp_body_ptr、
resp_body_reader、resp_free、resp_get_header、
resp_read_chunk。
server 18：accept、free、new、req_free、
req_get_body/method/path、req_get_header、
resp_free、resp_new、resp_send、
resp_set_content_type、resp_stream_end/flush/
free/new/write、start。
全 value 臂单 helper（guard 1..5），helper
sa_cx_hc_* 11 + sa_cx_hs_* 14（resp_free/
resp_new 各服务 2 名，req_text 服务 3 名）。

## 闭包与适配口径

新 shard ec_helpers_am 逐字移植 OCaml 生成 C
helper 闭包（闭包抽取，预处理合并块手工补入、
块按 C 声明序重排；http 闭包预计带 tls/net
既有表，sart 既有定义不重复，冲突改名登记）。
适配沿前段：sa_cx_fs_i63->sa_cx_i63、
SA_CX_DATA_MAX->1073741824LL、sa_cx_stage
去除、sa_cx_out_ok/sa_reg_* 按既有口径处理
并逐处登记。不改语义。

## 验证

29 名探针逐名 build-c，臂行与 OCaml 生成 C
对照；cc+运行全零参两版对照；真 harness：
server new/start/accept 需真连接，环境允许则
loopback client-server 往返（req method/path/
body/header、resp send、client req_send/
resp header/body），环境拦则两版同形登记；
hello/fib/vtable 不回归；逃逸两路 md5 登记。
478/541 未随附不冒认（541 整合时 BEAR 跑）。
预期覆盖 1033->1062，登记臂缺口 208->179，
http 缺口 29->0。
