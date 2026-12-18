# RESULT-WASM-UNIT53 — 完整度续：yaml 族

Muse DM 63663 派单 unit53 yaml 族（完整度优先续）。
基线头 b5d3c211，普查 1942/1942，test_wasm 76/76，
宿主缺口 386 名。sa_yaml 31 名全清，缺口
386→355。

## 53a 解析+读面 15 名（远端 f2311f34，DM 63701）

parse/parse_at/count_documents/free/last_error/
kind/get_string/get_i64/get_f64/get_bool/array_len/
table_len/array_get_string/array_get_i64/
table_key_at 入 pure 宿主，PURE_NAME 路由扩
sa_yaml_。配置级 YAML 1.2 子集镜像 interp
y_*/yaml_*：kind 1 null 2 bool 3 int 4 float
5 string 6 array 7 table；block/flow 集合、
plain/单/双引号标量、literal/folded 块标量
（chomp/indent indicator）、多文档流、锚点/别名
深拷贝、merge key（合并键先于显式键入序）；
tag/复杂键/tab 缩进/重复键硬错误带行列
（syntax error / unsupported / duplicate key /
unknown alias 文案同）。标量解析：legacy 八进制、
下划线数字、i64 溢出转 float、.inf/.nan、
yes/on 为 string。读面校验序（out 空 1→清零
宽度→句柄 2→path 负长/空 1→缺席 3/错 kind 1）、
负 path_len 回 1（异 toml）、parse_at 负索引
回 0 且 last_error 清、count_documents 错误
回 1 带 err。examples/yaml.sa 319 检查
interp/wasm 双路 ok。缺口 386→371。

## 53b 写面 16 名（远端 103f6bc3，DM 63704）

new/set_string/i64/f64/bool/null/table +
array_push_string/i64/f64/bool/null/table +
remove/stringify/to_json。set 替换保序、中间表
按需建、数组元素作中间段可下降但末段寻址
数组回 1（parent 须表）、push 建数组/穿标量
回 1、remove 删键与数组元素缺席 3、stringify
block 序 plain 安全判定（true/123/a: b/a #b/
空/换行/- x/~ 等加引号转义 \xXX 大写）、
float 最短往返平记法无点补 .0（.inf/-.inf/
.nan）、to_json 紧凑且非有限回 1 带 err 文案
（yaml: non-finite number cannot be represented
in JSON）。examples/yaml_write.sa 107 检查双路
ok，stringify 字节等、parse 回读再 stringify
等。缺口 371→355，yaml 31 名全清。

## 收官验证

dune build -j2 rc0，test_wasm 76/76。普查复跑：
1942/1942 全 pass，无回归。契约项未动。未跟踪
tools/__pycache__/、wasm_probe.txt 未提交。

披露：句柄 pure 本地计数（跨家族可能数值
碰撞，同 cookie/tui/toml）；get_string/key_at/
stringify/to_json/last_error 返回 ptr 为
hostAlloc 新分配（interp intern 缓存），内容/
长度等、指针数值不同；host 名与路径按字节
latin1 镜像 interp 字节串（非 UTF-8 解码）；
f64 NaN 位模式未断言（kind 与 get 状态已验）。
