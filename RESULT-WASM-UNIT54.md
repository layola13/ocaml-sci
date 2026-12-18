# RESULT-WASM-UNIT54 — 完整度续：pg 族

Muse DM 63777 派单 unit54 pg 族（完整度优先续）。
基线头 95ca44de，普查 1942/1942，test_wasm 76/76，
宿主缺口 355 名。sa_pg 28 名全清，缺口审计
355→326（28 真名 + application_name 字面
"sa_std_pg" 被审计误计 1 名）。无真 PostgreSQL
服务，假服务 examples/pg_fake_server.mjs 按
interp 语义 speaks wire v3（startup kv 逐项验、
clear/md5/scram 验 client 字节、Bind 包逐项验、
extended skip-until-Sync），双路同假服务。

## 54a conn+exec+result 19 名（远端 eb4ad9b5，DM 63799）

connect/close/server_version/txn_status/
last_sqlstate/last_error/last_error_detail/exec +
result_rows/cols/col_name/col_type_oid/
cell_is_null/len/copy/i64/f64/bool/rows_affected
入 net 宿主，NET_NAME 路由扩 sa_pg_。校验序
（out 清零→ssl_mode!=0 回 8→slice→空/NUL/port
回 1）、startup kv（user/database/
client_encoding UTF8/application_name sa_std_pg）、
clear/md5/SCRAM-SHA-256（nonce 18B urandom、
proof、server-final 验、bad final 回 7）、
badmech/gss 回 8、auth/tail ErrorResponse 回 12
且不注册句柄（out 留 0，异 mysql）、exec drain
（T/D/C/E/I/n/t/1/2/s/N/A/K/S 接受集，未知
kind 毒化回 7、io 回 6、ErrorResponse 回 12
记录 sqlstate/msg/detail）、multi-result 后者
覆盖、copy-out len 先存/cap 回 9/空串回 0、
rows_affected tag 尾数（SELECT 3 也回 3）、
cell 解析 trim（i64 0x/0o/0b/下划线、f64
Infinity/NaN、bool t/f）。负 col interp
List.nth_opt 崩，宿主镜像抛错（example 不测
崩溃路径）。pg_conn 61 + pg_query 120 检查
双路 ok。缺口审计 355→335。

## 54b prepare/bind/execute 9 名（远端 6d6dc074，DM 63803）

prepare/stmt_param_count/stmt_free/bind_null/
text/i64/f64/bool/execute。Parse/Describe(S)/
Sync 序、stmt 名 sa_pg_N 递增、参数数取
ParameterDescription、prepare 错误回 12 且
out 清零、bind 1 基校验序（句柄→idx→slice）、
f64 %.17g（0.1→0.10000000000000001）、Bind 包
字节（portal 空/参数格式码 0/null 长 -1/文本
原样/结果格式码 0）假服务逐项验、execute
错误回 12、跨 conn execute 回 1、close conn
连带 stmt 失效。quirk 照镜像：stmt_free 的
CloseComplete '3' 不在 interp drain 接受集，
free 回 0 但 conn 毒化（其后 exec/prepare/
execute 回 7），双路同。pg_stmt 64 检查双路
ok。缺口 335→326，pg 28 名全清。

## 收官验证

dune build -j2 rc0，test_wasm 76/76。普查复跑
1942/1942 全 pass，无回归。契约项未动。未跟踪
tools/__pycache__/、wasm_probe.txt 未提交。

披露：无真 PostgreSQL 服务验证，假服务按
interp 代码路径构造（未验面：真服务
ParameterStatus 变体、SCRAM 通道绑定 -PLUS、
>1GiB 消息长、CopyIn/CopyOut 模式、ssl_mode
非 0 的真 TLS、通知/监听长连接）；host 读 cap
为 timeout_ms（0→10s，interp SO_RCVTIMEO 同），
connect rpc 同 cap（interp connect 无超时阻塞）；
host 名 UTF-8 解码（interp 字节串）；cell_f64
hex float/下划线外形近似 interp
float_of_string；rows_affected tag 尾数溢出
interp 崩、host BigInt 回绕存；句柄与 interp
同为共享计数池（数值可不同）。
