# RESULT-WASM-UNIT106 — wasm 编译速度定价优化（第三轮）

Muse DM 67632 派 unit106（ack 67640）。基线远端
49641d73（unit105 收官），普查 1942/1942，
test_wasm 76/76，缺口 0。契约项 export/import
名缩短与 memory64 仍等裁决，未动。全程
examples 186 发射哈希不变（697,738B；183 非
探针口径 683,512B + 3 探针 14,226B）。

## 106a 定价（远端 7daaaa92，DM 67665）

新增 tools/wasm_compile_pricing106.py。交错墙钟
中位21 全量→瘦身 ms：help 17.2→2.7、
hello_check 16.9→3.2、si_check 75.7→59.8、
963_check 97.0→82.1、si_build 156.2→141.5、
963_build 98.2→85.6。启动已非地板：429 输入
聚合 startup 1.8ms/进程（unit101 时 14.5）。
聚合 in-process 分阶段 ms：classify 264
（body 130、assign_call 70、assign_op 33、
find_assign 23）、collect_file 145、verify-body
102（process 仅 32）、collect_read 73
（read_io 48）、check_forbidden 76。大例
si_build 瘦身 141.5：load 49.2（classify 30.5/
assign_call 11.9）、verify 17.4（process 6.4）、
wasm code 60.3（analyses 21.0、whole 15.1、
peephole 9.2、expand 8.6、owning 子项 12.0）、
site_count 10.4、returns_owning 3.3。963_check
瘦身 82.1：collect_file 33.0、forbidden 25.8、
macros 12.3、collect_read 11.5（51 文件
2.18MB、49,794 行多遍扫描）。

## 106b reg 表预尺寸（远端 1b5715fb，DM 67676）

细分计时新增 PROFILE sub2：owning_scan 10.0、
owning_fix 0.4、escaped 2.9、fresh 5.7ms
（si_build）。根因：per-function reg 表
64 桶起步，数千 reg 函数反复 rehash。
infer_prims/collect/owning/escaped/fresh/
use_counts/local_index/defined_regs 按 inst
数预尺寸（reg_tbl_size，上限 8192）。注：
owning 候选序随桶数可变，owning 集为最小
不动点（16 遍 cap 绑定时除外），哈希+普查
验证无字节变化。owning_ms 10.5→5.2、
site_count 12.4→7.5。交错 A/B：si_build
142.9→127.8（-10.6%），963 持平。

## 106c referee 预尺寸（远端 9ef2831b，DM 67683）

verify-body 差额细分（新增 verify-sub）：
collect_reg_names 5.0 + pre 扫描 4.8 +
process 6.4 + precheck 1.0 ≈ total 17.4ms
（string_index）。collect seen/ids、labels/
leaders/max_back 按体长预尺寸；const_index
改模块级缓存（原每函数重建 list+array+hash）。
verify 17.4→13.9ms，si_check A/B 59.7→57.9。

## 106d 加载扫描（远端 603752ac，DM 67695）

collect_file 改反向累加器贯穿 import 遍历
（原每层 rev_append 拷贝导入行 + append
sidecar；顺序、seen/visiting 时点不变）；
read_file_lines 行尾改 String.index_from_opt
memchr 扫描；check_forbidden 改 while +
本地 ident 谓词（双引号状态机逐项转写，
18 例探针与基线二进制输出逐字同）。顺带修
verify-sub 打印未受 SA_PROFILE 门控。
collect_file 33→~27、check_forbidden
25.5→22.7ms。A/B 累计：963_build
85.4→73.8（-13.6%）、si_build -11.5%、
si_check -6.2%。

## 106e find_assignment 快路径（远端 e77bdefd，DM 67707）

首个 '=' 且前缀无引号/反斜杠/括号即全扫描
候选（depth 0、引号外），校验不变，免扫
赋值 rhs；parse_call_args 引号检查改
index_opt。find_assign 4.3→2.5ms，10 例探针
dump-ir 与基线逐字同。

## 收官验证

交错 A/B 中位21 累计（基线 unit105 头）：
si_build 143.2→122.4（-14.5%）、963_build
85.4→73.0（-14.5%）、si_check 59.8→56.7
（-5.1%）。examples 186 发射哈希全同
697,738B。普查复跑 1942/1942，test_wasm
76/76，缺口审计 missing 0（1347/1347）。
剩余热点（下轮候选）：classify assign_call
~12ms（parse_call_rhs/args 分配）、wasm code
whole 15.1 + peephole 9.2 + expand 8.6、
collect_macros 12.3（963）、check_forbidden
22.7（963，49,794 行）。契约项 export/import
名缩短（约 3200B）与 memory64 仍等裁决，
未动。
