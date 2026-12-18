# RESULT-WASM-UNIT51 — 完整度续：mysql 族

Muse DM 63472 派单 unit51 mysql 族（完整度优先续）。
基线头 b1994ced，普查 1942/1942，test_wasm 76/76，
宿主缺口 445 名。sa_mysql 30 名全清，缺口
445→415。无真 MySQL 服务，假服务
examples/mysql_fake_server.mjs 按 interp 语义 speaks
wire v10（确定性 salt/version/conn-id，auth token
逐字节验，execute 绑定逐项验），双路同假服务。

## 51a conn 9 名（远端 e7dcaa79，DM 63502）

supported/connect/close/ping/errno/sqlstate/
error_message/server_version/connection_id 入 net
宿主，NET_NAME 路由扩 sa_mysql_。HandshakeV10
解析序/caps 合成/charset 45/native+caching_sha2
token/auth switch/fast-auth 0x01+0x03 镜像
interp；full-auth -103、bad plugin -104、
handshake ERR -101 且 dead、auth ERR -101 不
dead（ping 仍通，interp quirk 同）；失败 connect
仍注册句柄，errno/version/connection_id 可读；
seq 校验错 -102，interp 10s socket 超时作
bridge 读 cap 10s。mysql_conn 67 检查双路 ok
（native/caching/switch/fullauth/badplugin/hserr/
bad-user/refused）。

## 51b query+result 12 名（远端 189d61d8，DM 63515）

query/result_free/has_result_set/column_count/
column_name/column_type/row_count/next/value/
affected_rows/last_insert_id/warnings。校验序
（out 清零→conn→dead→sql 空/NUL）、lenenc/
column-def/OK/EOF 解析、text 行 NULL 0xFB、
multi-result drain 丢弃后续结果、local-infile
0xFB 回 -1 且 dead、ERR -101 记录且不 dead、
未知句柄访问器回 0、column_type 未知/OOB 回
0xFFFFFFFF、next 游标语义均镜像 interp。
mysql_query 74 检查双路 ok。

## 51c prepare+stmt 9 名（远端 10f5d80b，DM 63521）

prepare/stmt_bind_null/i64/u64/f64/bytes/
param_count/execute/close。prepare 参数/列定义
drain 序、bind 校验序（句柄→idx→slice）、
execute 包字节（null bitmap/类型对/LE 值/
lenenc bytes，假服务验 i64+bytes+类型）、
binary 行解码：int 符号扩展、unsigned u64
溢出按 Int64 回绕 -1、double %.17g
（0.1→0.10000000000000001）、datetime/time/date
微秒修剪、全 null 行。mysql_stmt 59 检查双路
ok。施工中假服务 binary row null bitmap 少一
字节被 interp -102 抓出，已修。

## 收官验证

dune build -j2 rc0，test_wasm 76/76。普查复跑
（用户确认后补跑）：1942/1942 全 pass（3m49s），
无回归。
契约项未动。未跟踪 tools/__pycache__/、
wasm_probe.txt 未提交。

披露：无真 MySQL/MariaDB 服务验证，假服务按
interp 代码路径构造（未验面：真服务 caps 变体、
auth switch 到 caching、>16MiB 包分片、列数
4096 帽、prepare ERR、execute OK 型结果）；
host 读 cap 10s（interp SO_RCVTIMEO 10s 同）、
写无 cap（interp SNDTIMEO 10s，bridge 写阻塞
cap 120s）；result_value/column_name 返回 ptr
为 hostAlloc 新分配（interp intern 缓存），
内容/长度等、指针数值不同；host 名 UTF-8
解码（interp 字节串）。
