# RESULT-WASM-UNIT145 — 自选热点（ca_scan 融合 + int span 快路径）

Muse DM 70682 派 unit145 自选热点
（ack 70685）。基线远端 426d4c4a
（unit144 收官，examples186
705,535B 聚合 sha256 d9d811a37bc04a0f），
普查 1942/1942，test_wasm 76/76，
缺口 0。契约项 export/import 名缩短、
memory64 仍等裁决，未动。ococ 未动。
不登 24 机器，本地做。

## 145a 定价（远端 39ab3e21，DM 70712）

新增 tools/wasm_pricing145.py。plain 墙
中位21：963_check 47.0 / si_check 47.5 /
si_build 91.4 / 963_build 51.2ms。
profile 中位15：si classify 28.4
（assign_call 15.5 最大单项、
assign_op 2.3、find_assign 2.2、
direct 1.4）；963 collect_file 14.4
（read_split 7.6、check_forbidden 7.0、
collect_macros 4.5、read_io 2.9）、
materialize 6.5、assign_op 5.5；
si_build code 30.9（whole 10.5、
analyses 8.3、site_count 6.3、
returns_owning 4.8、peephole 4.5）、
verify 17.0（process 10.6 referee
核不动）。自选 ca_scan+build 融合 +
int 操作数 span 快路径（原拟
materialize 标记扫描，145b 定价例
未 exercised 后转 int 路径）。

## 145b ca_scan+build 融合（远端 701d133b，DM 70730）

ca_scan_build：扫描状态机与 ca_scan
逐字相同（depth-0 逗号、引号/转义），
但每 part 在逗号处原地 span build
（原物化 trimmed part 串 + cons + rev
+ ca_build_one_span re-trim）；ca_part
与 ca_build_one_span trim 同一 span，
空 part 亦同；扫描本身不 trap，args
仍左至右 build，trap 序不变。
探针 31 例（嵌套/引号/转义/cap/空参/
尾逗号/trap 序/@target 形态等）基线/
新 check+build-wasm rc 与输出逐字同、
wasm 逐字节同。交错 A/B 中位21：
si_check +0.2%/反序基线慢 1.2%、
si_build -0.1%、963_check -0.2%——
si/963 定价例无嵌套/引号 call 参，
此路径未被 exercised，收益在嵌套/
引号语料，定价例平坦如实披露。

## 145c int 操作数 span 快路径（远端 ba14af6f，DM 70733，更正 70734）

int_span_value：纯整数 span 原地
build Imm。call 参免 substring 拷贝
+ parse_value 全程（trim/is_ident/
cast 后缀扫描/atom 复检）；parse_value
内同理覆盖 op/assign 路径。pattern-
true 但 '_' 首字符（0x_1/-_1）trap
与原路径逐字同；cast 后缀（0 as i64）、
float、text atom、无数字 pattern
（0x/0x_/-）全部 fallthrough 原路径。
探针扩至 47 例（hex/下划线/符号/
0x_1/-_1/0x/5_/5a/1.5/cast/i64
边界/op 路径等）逐字同、wasm 逐
字节同。累计交错 A/B 中位21 vs
基线：si_check -3.0%/反序基线慢
3.2% 方向一致、si_build -2.6%、
963_check -2.0%。

## 验证

examples186 705,535B 聚合 sha256
d9d811a37bc04a0f 全程不变。test_wasm
76/76。缺口 missing 0（1347/1347）。
普查复跑 1942/1942（rc=0）。契约项
export/import 名缩短与 memory64 未动，
等裁决。未跟踪 pycache/probe 未提交。
