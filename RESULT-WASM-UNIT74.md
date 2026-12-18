# RESULT-WASM-UNIT74 — 完整度续：env 八合一

Muse DM 64853 预派 unit74
env 八合一。基线头
b8a1a922，普查 1942/1942，
test_wasm 76/76，宿主缺口
114 名。env 族缺口九名
（argc/args_json/get/
home_dir/join_paths_json/
set_current_dir/
split_paths_json/temp_dir/
vars_json），取八名留
split_paths_json。8 名清，
缺口审计 114→106。先查
动态拼名：九名宿主此前
无注册（非单元 58 式
误计），本单元新实现。
全入 core 宿主
（tools/wasm_run.mjs），
process.env 与既有
set_var/remove_var 同状态，
镜像 interp env_overrides
+ Unix.getenv 可观察形。

## 74a env_get+env_home_dir（远端 fd760943，DM 64873）

sa_env_get：空/NUL/'=' 键
或缺席回 0，空值回
len-0 fmt 句柄，klen<=0
读空键回 0。sa_env_home_dir：
HOME 缺席回 0，空 HOME
回 len-0 句柄，余 verbatim。
examples/env_get.sa 28 检查
双路 ok。缺口 114→112。

## 74b env_temp_dir+env_set_current_dir（远端 a33ce972，DM 64874/64875）

temp_dir 镜像 interp pick 链
TMPDIR>TMP>TEMP>/tmp，
空值跳过。set_current_dir
镜像 Unix.chdir，失败回 3，
plen<=0 读空路径回 3。
examples/env_temp.sa 42 检查
双路 ok（双路同设同清 env、
同 chdir /tmp 后
current_dir 文本等）。
缺口 112→110。

## 74c env_argc+env_args_json（远端 7ed6c7c4，DM 64877）

宿主同 interp 读
/proc/self/cmdline、NUL
切分丢空；JSON 转义逐字节
镜像 json_escape_str。
argv 文本指宿主映像
（node+wasm_run.mjs+prog
vs interp 二进制+run+file）
形同值异，探针只验形
（argc>=3、JSON 数组
引号形）。examples/
env_args.sa 7 检查双路 ok。
缺口 110→108。

## 74d env_vars_json+env_join_paths_json（远端 f567d8d0，DM 64883）

vars_json 为 process.env
的 JSON kv 数组
（{"key":..,"value":..}，
顺序宿主定义，探针以
包含检查验 set/remove
可见性）。join_paths_json
移植 interp
parse_json_string_array：
\u/代理对解码、无效或
NUL 分量回 0、']' 后
尾随文本忽略、尾逗号
["a",] 被接受回 "a"
（interp quirk，双路同形
实证后改期望）。
examples/env_vars.sa 42 检查
双路 ok。缺口 108→106，
八名清零。

## 验证与披露

dune build -j2 rc0，
test_wasm 76/76，普查复跑
1942/1942 全 pass 无回归。
契约项未动。披露：env
值经 JS 字符串，非 UTF-8
env 字节不往返（同
env_xdg 既有口径）；
join 输入经 memStr UTF-8
解码，非法字节形与
interp 逐字节解析可能
分叉；vars 顺序 interp 为
environment 序+overrides
哈希序，宿主为插入序；
argc/args 文本指宿主映像。
句柄宿主本地计数、buffer
data hostAlloc 新分配
既有口径延续。未跟踪
tools/__pycache__/、
wasm_probe.txt 未提交。

## 剩余缺口 106 名（全 1 名族）

见 docs/WASM.md 尾清单；
建议下一单元继续八合
（如 fs 八合或 fmt/growvec
八合），或 env 余名
split_paths_json + 七名。
