# RESULT-WASM-UNIT48 — 完整度续：ts_node 族

Muse 派单 unit48 ts_node 族（DM 63270，完整度优先续）。
基线头 de5a7578，普查 1942/1942，test_wasm 76/76，
宿主缺口 503 名。sa_ts_node 14 名 + 相邻 ts 全族
（core parse/tree 8 + query 10 + incremental 2）
共 34 名全清，缺口 503→469。

## 前提：缺库语义

interp 的 sa_ts_* 是 lib/ts.ml + ts_stubs.c dlopen
libtree-sitter 与 grammar .so 的薄皮；本机无该库
（ldconfig 无、SA_TREE_SITTER_DIR 未设），node 宿主
亦无 dlopen/FFI 路径。故 wasm 宿主实现的是 interp
在无核心库时的确切行为，与 quic/http3 缺库面同类：
available=0；parser/query/cursor 创建与 parse 路径在
sci 序参数校验 + out 槽清零后回 ERR_UNSUPPORTED
(8)；一切句柄面回 ERR_HANDLE (2)，因注册表恒空、
无句柄可铸。校验序逐项镜像 interp.ml：语言名
1..64 [a-z0-9_] 先于核心探针、src 长度帽
0xFFFFFFFF、field 长度 1..64 在清槽后查、
sexp/type/text/capture_name 句柄先查且 out_len
不动、parse_incremental 的 old_tree=0 在清槽前
拒绝、query_new 的 out 空时 err 槽不动。

## 48a core parse/node 22 名（远端 ea3b4403，DM 63289）

available/parser_new/free/set_language/parse/
tree_free/root/sexp + node 14 名入 pure 宿主
（PURE_NAME 路由扩 sa_ts_，只用 ts 面不起
bridge）。examples/ts_node.sa 74 检查 interp/wasm
双路 ok（码与 out 槽清零/不动逐项对）。缺口
503→481。

## 48b query + incremental 12 名（远端 02847f36，DM 63294）

query_new/free/pattern_count/capture_count/
capture_name/cursor_new/free/exec/next_match/
match_capture + tree_edit/parse_incremental 入
pure 宿主，同缺库语义。examples/ts_query.sa 47
检查双路 ok。缺口 481→469，ts 全族清。

## 验证

dune build -j2 rc0，test_wasm 76/76，普查复跑
1942/1942 全 pass（3m40s）无回归。契约项未动。

## 披露

- 这是缺库面，不是真 tree-sitter：若运行机装有
  libtree-sitter + grammar，interp 会真解析而 wasm
  仍报 available=0 / 8 / 2，两路分叉。真实现需
  node FFI 或 bridge 子进程 dlopen，本机无库可验，
  未做不可验代码。
- SA_TREE_SITTER_DIR 指向真库时同上分叉，宿主不
  探该变量。

剩余缺口 469 名（json_object 13 / dtls 11 /
mysql_result 9 / std_tls 9 等）。建议下一单元续
完整度 sa_json_object 13 名。
