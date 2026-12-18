# RESULT-WASM-UNIT52 — 完整度续：toml 族

Muse DM 63570 派单 unit52 toml 族（完整度优先续）。
基线头 9393f310，普查 1942/1942，test_wasm 76/76，
宿主缺口 415 名。sa_toml 29 名全清，缺口
415→386。

## 52a 解析+读面 15 名（远端 97ac6dd2，DM 63605）

parse/new/free/last_error/kind/get_string/
get_datetime/get_i64/get_f64/get_bool/array_len/
table_len/array_get_string/array_get_i64/
table_key_at 入 pure 宿主，PURE_NAME 路由扩
sa_toml_。TOML v1.0 文档模型镜像 interp
toml_parse_document：kind 1-7、插入序表、created
0 implicit/1 dotted/2 header/3 inline；严格标量
校验（前导零、下划线只在数字间、带符号进制拒、
日期/时间/偏移范围、>128 数值 token 拒、i64
溢出拒）；重复键与表重定义硬错误带行列
（duplicate key / syntax error 文案同）；inline
表不可扩展、aot 下降至末表、空格 datetime 未
校验拼接 quirk（2024-13-45 25:99:99 读回
2024-13-45T25:99:99）、多行字符串引号溢出与
行尾反斜杠修剪、\e 与 \u 下划线 hex。读面校验
序（out 空 1→清零宽度→句柄 2→path 空 1→
缺席 3/错 kind 1）、负 path_len 读作空路径
（kind 回根表 7、table_len 回根）、引号路径段。
examples/toml.sa 249 检查 interp/wasm 双路 ok。

## 52b 写面 14 名（远端 fe2c8e13，DM 63617）

set_string/datetime/i64/f64/bool/table +
array_push_string/datetime/i64/f64/bool/table +
remove + stringify。set 替换保序、中间表按需
建（created 1）、inline 表可下降、数组只认
数字段寻址、穿标量/非表元素/越界回 1；
push 创建数组、标量进 aot 回 1、push_table
进普通数组可且 aot 不变；set_table 已有表
回 0、已有标量回 1；remove 删键/数组元素、
缺席 3、空路径 1；stringify 标量先行、后
[table]、后 [[aot]]，inline 表 { k = v }，
float 最短往返平记法无点补 .0（1e21 全展开、
-0.0、inf/nan），转义 \u00XX 大写 hex。
examples/toml_write.sa 93 检查双路 ok，
stringify 字节等、parse 回读再 stringify 等。

## 收官验证

dune build -j2 rc0（dune/ocaml 中途消失，
apt 缓存 deb 恢复 3.14.0/4.14.1），test_wasm
76/76。普查复跑：1942/1942 全 pass，无回归。
契约项未动。未跟踪 tools/__pycache__/、
wasm_probe.txt 未提交。

披露：句柄 pure 本地计数（跨家族可能数值
碰撞，同 cookie/tui）；get_string/key_at/
stringify/last_error 返回 ptr 为 hostAlloc 新
分配（interp intern 缓存），内容/长度等、指针
数值不同；host 名与路径按字节 latin1 镜像
interp 字节串（非 UTF-8 解码）；f64 NaN 位
模式未断言（kind 与 get 状态已验）。
