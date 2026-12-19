# RESULT-WASM-UNIT115 — read_split span

Muse DM 68462 派 unit115（ack 68467）。基线远端
e72f4325（unit114 收官，examples186 705,535B
聚合 sha256 d9d811a37bc04a0f），普查 1942/1942，
test_wasm 76/76，缺口 0。契约项 export/import
名缩短、memory64 仍等裁决，未动。ococ 未动。

## 115a 定价（远端 1a0c589d，DM 68469）

新增 tools/wasm_pricing115.py（中位15/墙中位21）。
963_check 墙 52.2ms：collect_file 26.0、
collect_read 17.3、read_split 14.5（49,794 行/
51 文件/2.18MB，约 291ns/行，墙 28%）、
import_scan 3.4、read_io 2.7、collect_macros
8.9、check_forbidden 7.5。si_check 墙 60.7：
collect_file 5.4、read_split 2.1（15,892 行
单文件 441KB）、import_scan 1.1，classify
30.4 主导。examples186 聚合 read_io 698.8ms
为 186 进程首触 sa_std IO，非代码；
read_split 聚合仅 10.8ms。

## 115b span 化（远端 0394ff77，DM 68524）

line 改 {src; off; len; file; lineno} span，
read_split 免每行 String.sub（963 profile
read_split 14.5→6.7ms，余为行记录+list
分配地板）。消费方原地扫描：check_forbidden
（基址偏移）、collect_macros（宏体存 span
行列，重名宏才物化比对）、collect_defs、
is_import_line、target_marker_of 均只在
候选行物化；emit 的 t = trimmed_text 一次
sub（有界尾递归扫描转写 strip_comment
引号/转义语义 + trim 界）。instruction
raw 文本改 raw_src/raw_off/raw_len 平字段，
dump-ir/trace 按需 raw_text_string 物化；
folded 行 raw 仍为 folded 文本，label/native
raw 仍为原行，逐字不变。parse_string 同
span 扫描（行切分/CR 语义不变）。

试形披露：trimmed_text 用 String.index_from_opt
找 '/' 的无界 memchr 会扫过行尾进文件余部，
963_check 637ms、si_check 3337ms，已撤回改
有界扫描。宏体初版物化字符串（32,608 行
sub 抵消 read_split 收益，墙无改善），改
span 行列后才见收益。

## 交错 A/B（基线二进制 vs 新，中位31）

963_check 52.9→51.1、963_build 53.5→52.0、
si_check 52.6→52.2、si_build 111.9→111.1ms。
收益小于 read_split 阶段降幅：行记录变宽
（3→5 字段）、文件内容被 span 引用保活、
emit t 一次 sub 等抵消，如实披露。

## 收官验证

探针 16 例（brace/kw/chain 报错、宏未闭合/
嵌套、宏+#def+引号注释、CRLF、未闭合引号
注释、import 坏行、target 未闭合，及
dump-ir macro/CRLF/string_index/963）基线
vs 新 stdout/stderr/rc 逐字同。examples186
发射 705,535B，聚合 sha256 d9d811a37bc04a0f
与基线同，0 diff。test_wasm 76/76，缺口
审计 missing 0（1347/1347）。普查复跑
1942/1942 全 pass。契约项 export/import
名缩短、memory64 仍等裁决，未动。
