# RESULT-WASM-UNIT122 — 自选热点（fold/collect_macros/call-args 门控）

Muse DM 69176 派 unit122 自选热点（ack 69177）。
基线远端 07b6db84（unit121 收官，examples186
705,535B 聚合 sha256 d9d811a37bc04a0f），普查
1942/1942，test_wasm 76/76，缺口 0。契约项
export/import 名缩短、memory64 仍等裁决，未动。
ococ 未动。不登 24 机器（用户+Muse 69111 令），
本地做。本机速度已恢复（si_check plain 约
50-68ms 随负载）。

## 122a 定价（远端 cac7be5c，DM 69193）

新增 tools/wasm_pricing122.py。plain 墙中位21：
963_check 53.0 / si_check 68.3 / si_build
107.9 / 963_build 55.9ms。profile 中位15：
si classify 31.0（body 22.6、assign_call
13.4、direct 5.7）；963 collect_file 24.0
（collect_macros 10.3、read_split 7.4、
check_forbidden 6.0）；si_build code 33.8
（whole 14.1、analyses 8.4、peephole 4.3）、
verify 14.7（process 5.8 referee 核不动）。
自选 classify assign_call + 963
collect_macros/fold 分配与扫描门控。

## 122b fold/collect_macros（远端 1946a5ef，DM 69203）

fold_defs 首字符门：ctx.def_first 布尔表，
register_def 置位；token 首字符不启任何 def
名时跳过 substring+hash 查找，span+分隔符
发射与 miss 路径逐字同（含尾点规则）。
collect_macros walk 先 bracket_led 门再
bracket_starts_word；dup 宏正文 span 逐字
比较（原 Util.map line_text 两边分配）。

交错 A/B 中位21 vs 基线：963_check
50.3→49.2ms（-2.2%）；si_check 两轮方向
翻转（-1.6%/+0.8%），噪声披露。def 折叠
探针基线/新逐字同 rc0。

## 122c call args（远端 9c11681e，DM 69205）

parse_call_args 无引号/括号时逗号 memchr
分割（ca_scan depth/in_q 恒定，parts 逐字
同，ca_part 同 trim 集）；参数 &/^/* 前缀
首字符分发（原三次 starts_with）。

累计交错 A/B 中位21 vs 基线：si_check
50.8→49.5ms（-2.6%）、963_check
51.2→49.5ms（-3.3%）。引号逗号探针
基线/新错误文本逐字同。

## 收官验证

examples186 发射 705,535B 聚合 sha256
d9d811a37bc04a0f 全程不变。test_wasm
76/76。缺口 missing 0（1347/1347）。
普查复跑 1942/1942（rc=0）。契约项
export/import 名缩短与 memory64 未动，
等裁决。
