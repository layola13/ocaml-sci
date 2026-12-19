# RESULT-WASM-UNIT125 — 自选热点（call args 融合/collect bracket 融合）

Muse DM 69320 派 unit125 自选热点（ack 69324）。
基线远端 fe8b496d（unit124 收官，examples186
705,535B 聚合 sha256 d9d811a37bc04a0f），普查
1942/1942，test_wasm 76/76，缺口 0。契约项
export/import 名缩短、memory64 仍等裁决，未动。
ococ 未动。不登 24 机器，本地做。

## 125a 定价（远端 95bbe5de，DM 69334）

新增 tools/wasm_pricing125.py。plain 墙中位21：
963_check 51.3 / si_check 51.7 / si_build
102.5 / 963_build 53.0ms。profile 中位15：
si classify 27.9（body 19.4、assign_call
11.4 最大单项、assign_op 5.7）；963
collect_file 23.0（collect_macros 9.0、
read_split 7.0、check_forbidden 6.0）；
si_build code 32.9（whole 13.6、analyses
8.0）、verify 14.6（process 5.7 referee 核
不动）。自选 assign_call 路径 + 963
collect 面。

## 125b call args 融合（远端 1abfe040，DM 69354）

parse_call_args_span memchr 快路径 split+build
融合：build_one 共享，免 raw_args 中间表 +
rev + 二遍遍历；parse_call_rhs 已知 rhs 无
引号时传 no_quote，args 只扫 '(' 存在性
（匹配跨度内无 '(' 则无 ')'，引号/右括号
presence 扫描免）。探针 4 例（&/&mut/^/*、
引号逗号括号、空参/空操作数、嵌套括号、
call_indirect、as 强转）基线/新逐字同。
交错 A/B 中位21：si_check 持平（反序同）、
si_build -1.0%、963_check -1.4%（噪声边缘
披露）。

## 125c collect bracket 融合（远端 e29b2eda，DM 69366）

collect_macros 三处 bracket 检查（prescan/
主循环/body 扫描）融合 bracket_kind 单次
ws 扫描 + 跨度比较（1=opener starts_word
边界、2=[END_MACRO] trimmed_eq），删旧
bracket_led/bracket_starts_word/trimmed_eq。
探针 6 例（正常/缩进尾空白/nested/
unterminated/[MACROX] 与 END 尾随/同名异体
dup）基线/新逐字同。collect_macros 阶段
963 约 9.0→8.6ms（5 跑近似）；A/B 中位21
vs 125b：963_check 正序 +0.5% 反序 125c 快
1.8% 噪声内，963_build -1.1%；累计 vs
基线 si_check -3.3%、si_build -1.0%（单轮
噪声披露）。

## 收官验证

examples186 发射 705,535B 聚合 sha256
d9d811a37bc04a0f 全程不变。test_wasm
76/76。缺口 missing 0（1347/1347）。
普查复跑 1942/1942（rc=0）。契约项
export/import 名缩短与 memory64 未动，
等裁决。
