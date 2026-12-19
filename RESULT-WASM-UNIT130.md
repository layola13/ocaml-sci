# RESULT-WASM-UNIT130 — 自选热点（call 实参 span/collect 首字符门）

Muse DM 69689 派 unit130 自选热点。
基线远端 d7164847（unit129 收官，examples186
705,535B 聚合 sha256 d9d811a37bc04a0f），普查
1942/1942，test_wasm 76/76，缺口 0。契约项
export/import 名缩短、memory64 仍等裁决，未动。
ococ 未动。不登 24 机器，本地做。

## 130a 定价（远端 87d8d5a2，DM 69704）

新增 tools/wasm_pricing130.py。plain 墙中位21：
963_check 46.8 / si_check 48.3 / si_build
96.2 / 963_build 48.1ms。profile 中位15：
si classify 28.2（body 19.6、assign_call
12.8、direct 4.3、assign_op 2.5、
find_assign 2.1）；963 collect_file 23.4
（collect_macros 7.7、read_split 7.1、
check_forbidden 6.2、import_scan 3.3）；
si_build code 32.1（whole 10.6、analyses
7.6、rewrite_copies 7.1、peephole 4.3）、
verify 13.0（process 5.5 referee 核不动）。
自选 assign_call 实参路径 + collect 面。

## 130b call 实参 span（远端 bf2a3dfb，DM 69712）

parse_call_args 实参改 span 构建
（build_one_span）：免 ca_part 每参拷贝 +
&/^/* rest 二次 trim 拷贝，仅操作数名
（ident）或 parse_value rest 一次拷贝；
trim 界/cap 分发/ident 测试全在 span 上，
&mut 边界在 trimmed span 上与 starts_word
等价（all-ws-rest 塌缩为 a+4>=b）。探针
18 例（&MSG/& MSG/&mut MSG/plain/字面量/
as cast/^/* /&/&mutx/空参/字符串逗号
括号/嵌套括号/&mut/& 单独）基线/新 rc
与输出逐字同、ok wasm 逐字节同。交错
A/B 中位21：si_check +1.2%/反序新快
4.3%、si_build -1.3%（噪声披露）。

## 130c collect 首字符门（远端 648f724c，DM 69725）

collect_file_into 改尾递归 walk + import
首字符门（首字节非 ws/@ 必非 import，
免 List.iter 闭包 + is_import_line 逐行
调用；profile import_scan 计时仅 gated
行，披露）；collect_macros 首字符门
maybe_bracket（免 bracket_kind 逐行调用，
exists/walk/body scan 三处）。探针：宏
ok/ws 前缀/嵌套/未终止/无名/同体重复/
异体重复、import/ws import/@const/空行，
基线/新 rc 与输出逐字同、ok wasm 逐
字节同。交错 A/B 中位21 累计 vs 基线：
963_check +1.0%/反序新快 0.4%、si_check
+2.5%（噪声披露，收益在噪声内；拷贝/
调用消除为结构性收益）。

## 收官验证

examples186 发射 705,535B 聚合 sha256
d9d811a37bc04a0f 全程不变。test_wasm
76/76。缺口 missing 0（1347/1347）。
普查复跑 1942/1942（rc=0）。契约项
export/import 名缩短与 memory64 未动，
等裁决。
