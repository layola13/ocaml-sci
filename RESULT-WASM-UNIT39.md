# RESULT-WASM-UNIT39 — 完整度优先：缺口清单逐项补

Muse DM 62597 派单（完整度优先、wasm 缺口清单逐项补、小步推）。
基线头 402f8c5f，普查 1942/1942，test_wasm 74/74。

## 39a 缺口清单 + ctsel/ctsel_mask（远端 1885a119，DM 62649）

对 interp oracle 盘点发射器缺口：真缺口 = ctsel/ctsel_mask、
rdtsc、@sys_exit（interp 均支持、wasm 响亮拒）；va_*/v128
interp 同样响亮拒，已对齐非缺口；非空 native asm 无翻译；
宿主残项 raw_socket 权限码 / from_raw_fd 无真 socket /
send_file 恒 2 / QUIC 缺库语义 / 阻塞 120s 上限。

ctsel/ctsel_mask 降级 select：interp 语义 ctsel a b c =
a<>0 ? c : b；ctsel_mask = (c & mask) | (b & ~mask)，mask
全一 iff a<>0，两者等价 select b c (a==0)。examples/ctsel.sa
interp/wasm 双 ok，test_wasm 75/75。

## 39b rdtsc + sys_exit（远端 54ce60cf，DM 62656）

- rdtsc：可达函数用 rdtsc 且模块未声明时合成
  sa_time_unix_ns 导入（宿主已有），ns/1000 对齐 interp
  墙钟微秒。
- sys_exit：撤 UnsupportedSysExit 响亮拒，走宿主
  env.sys_exit/sa_sys_exit 哨兵展开设退出码，stdout 先 flush。
- examples/exit_rdtsc.sa interp/wasm 双 ok 且 rc=42 双一致，
  test_wasm 76/76。

## 39c 缺口审计工具（远端 310906f6，DM 62668）

tools/wasm_gap_audit.py：interp extern 名 1347，宿主提供
521，缺 826（字面名差集上界，动态构造名未计）。大族：
sa_std_tls 53、sa_std_process 50、sa_fs_metadata 40、
sa_std_fs 27、sa_std_ssh 26、sa_json_writer 21、
sa_std_ws 17、sa_std_tui 15、sa_cookie_jar 14、
sa_fs_dir 14、sa_fs_file 12。

## 39d fs 文件面 + 真 send_file（远端 c90bcdc5，DM 62681）

sa_std_fs_* 27 + sa_fs_file_* 12 全补：open/read/write/seek/
at/exact/dir entries+JSON/metadata+JSON/canonicalize（含
SA_FS_ROOT 根检查）/read_link/remove/exists/len；错误码
（1 inval / 2 bad handle / 3 not found / 4 permission /
5 nomem / 6 other）与 out 清零镜像 interp；文件位置
per-handle 跟踪（node 无 lseek，读写显式 position）。
core 持有 fsFiles 注册表，ext 与 net 共用；
sa_std_net_tcp_stream_send_file 改真发送（原恒 2）。
缺口 826→787。examples/fs_file.sa interp/wasm 双 ok。

## 收官验证

- dune build -j2 rc0，test_wasm 76/76。
- 普查复跑 1942/1942 全 pass（五类失败全 0），无回归。
- 契约项（export/import 名、memory64）未动。

## 剩余缺口（787 名，逐单元推进）

sa_std_tls 53、sa_std_process 50、sa_fs_metadata 40、
sa_std_ssh 26、sa_json_writer 21、sa_std_ws 17、
sa_std_tui 15、sa_cookie_jar 14、sa_fs_dir 14、
sa_ts_node 14、sa_json_object 13、sa_std_dtls 11 等；
宿主残项 raw_socket 权限码、from_raw_fd 无真 socket、
QUIC 缺库语义、阻塞 120s 上限仍在。
