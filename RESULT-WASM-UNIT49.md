# RESULT-WASM-UNIT49 — 完整度续：json_object 族

Muse 派单 unit49 json_object 族（DM 63312，完整度优先续）。
基线头 ebc2c361，普查 1942/1942，test_wasm 76/76，
宿主缺口 469 名。sa_json_object 13 名全清（节点源
sa_json_parse/free 与注册表 unit44 已落地），
缺口 469→456。

## 49a object 读面 6 名（远端 0eac4914，DM 63336）

get/key_at/get_string/get_bool/get_i64/get_f64 入
ext 宿主。码 0 ok / 1 invalid·type / 2 坏句柄·非
object / 3 缺席·越界；校验序逐名镜像 interp：
get 空键 1 在句柄/类型查后、get_string 空键 1 在
句柄查前、out 空 1 且不清槽、其余失败先清槽
（bool 只清 u8、i64 清 u64、f64 清 f64 位）。
get 的子句柄别名共享同一 jval（改动父可见，
49b 实证）。负 key_len 读作空键（bytes_of_ptr
len<=0 回 ""），空键条目可被负长命中。get_i64
转换镜像：f64 须有限整值，界字面量
9223372036854775807.0 舍入为 2^63，故 2^63 本身
通过并经 Int64.of_float 落 i64 最小，双路实证。

发现并镜像 interp 崩溃：typed getter
（get_bool/i64/f64）在 object 根上遇空键或不可读
键时，其 try 把 Not_found 重抛穿过 match，interp
以 Fatal error 中止（rc2）。宿主同抛 Error 中止
（rc1），不自创错误码；崩溃探针双路 stdout 字节
等、均在同一调用点中止。非 object 根/坏句柄仍
回 2，不崩。

examples/json_object.sa 87 检查 interp/wasm 双路
ok 字节等。缺口 469→463。

## 49b object 写面 7 名（远端 0f437441，DM 63339）

set_string/set_i64/set_f64/set_bool/set_null/
set_node + remove 入 ext 宿主。空键 1 先于句柄
查；替换保序、新键追加；set_node 深克隆（源后
改不可见、自嵌套为快照无环）、坏子句柄 2 且根
不变；非有限 f64 可存、typed getter 拒（1）；
负 key_len 设/删空键、负 value_len 存空串；
remove 在场 0、缺席 3。example 扩至 130 检查
双路 ok 字节等（writer dump 四行等，含克隆/
自嵌套/删除后形态）。缺口 463→456，
json_object 全清。

## 验证

dune build -j2 rc0，test_wasm 76/76，普查复跑
1942/1942 全 pass（3m41s）无回归。契约项未动。

## 披露

- typed getter 空键崩溃为 interp 既有行为，宿主
  镜像中止而非回码；stderr 文案与 rc（1 vs 2）
  不同，stdout 与中止点一致。若 Muse 裁定应回
  码而非崩，改 objGetTyped 一处即可。
- kind 4（raw）节点 interp 当前无构造路径
  （new_jval 4 无调用点），get_string/get_i64/
  get_f64 的 kind4 分支按 interp 代码镜像但不可
  达未验（Int64.of_string/float_of_string 的
  下划线/十六进制等边角未逐项对）。
- key_at/get_string 返回的 ptr 为 hostAlloc 新
  分配（interp intern_text 缓存），指针数值两路
  不同，内容与长度等；勿跨调用比指针相等。

剩余缺口 456 名（std_dtls 11 / mysql_result 9 /
std_tls 9 / toml_array 9 / yaml_array 9 等）。
建议下一单元续完整度 sa_std_dtls 11 名。
