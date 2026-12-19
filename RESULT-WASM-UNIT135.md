# RESULT-WASM-UNIT135 — 自选热点（forbidden/parse_call_args 闭包消除）

Muse DM 70010 派 unit135 自选热点。
基线远端 aa5d0bee（unit134 收官，examples186
705,535B 聚合 sha256 d9d811a37bc04a0f），普查
1942/1942，test_wasm 76/76，缺口 0。契约项
export/import 名缩短、memory64 仍等裁决，未动。
ococ 未动。不登 24 机器，本地做。工具链
dune/ocaml 消失，apt 缓存 deb 恢复
（dune 3.14.0 / ocaml 4.14.1）。

## 135a 定价（远端 e9324059，DM 70015）

新增 tools/wasm_pricing135.py。plain 墙中位21：
963_check 49.0 / si_check 51.1 / si_build
97.2 / 963_build 49.4ms。profile 中位15：
si classify 28.1（assign_call 10.9、
find_assign 6.3、assign_op 2.7、direct
1.7）；963 collect_file 21.2
（collect_macros 8.0、read_split 6.6、
check_forbidden 6.1、import_scan 2.4）；
si_build code 33.3（whole 13.5、analyses
7.9、site_count 5.4、peephole 4.6）、
verify 14.3（process 8.7 referee 核不动）。
自选 check_forbidden 每行闭包/ref +
parse_call_args_span 每 call 闭包。

## 135b forbidden 闭包/ref（远端 234730a9，DM 70018）

check_forbidden 去每行 is_ws/ident_start/
ident_char 三闭包 + ident run 的 j/k ref，
改顶层 fb_is_ws/fb_ident_end + fb_class/
fb_ident 表（class=1 即 ident_start，
fb_ident 即 ident_char，逐字等价；134 只
去了状态 ref）。探针 42 例（forbidden
brace/kw/chain/引号/注释/转义/$/@const/
近似词 + call 实参形）基线/新
check+build-wasm rc 与输出逐字同、wasm
逐字节同。交错 A/B 中位21：963_check
+2.6%/反序 -2.9%（机器漂移噪声披露，
分配消除为结构性收益）、si_check
-1.1%。examples186 哈希不变。

## 135c parse_call_args 闭包提升（远端 7fc69b2b，DM 70027）

parse_call_args_span 的 build_one_span/
build_one/present/split/build 闭包 + 每参
trim_span/go 提升顶层 ca_build_one_span/
ca_present/ca_split_build/ca_build_list/
ca_trim_span/ca_ident_rest，语义逐字转写
（units 124/125/130 形状不变）。探针
42 例逐字同、wasm 逐字节同。累计交错
A/B 中位21 vs 基线：si_check
+2.7%/反序 -3.1%（漂移噪声披露）、
si_build -1.6%。examples186 哈希不变。

## 收官验证

examples186 发射 705,535B 聚合 sha256
d9d811a37bc04a0f 全程不变。test_wasm
76/76。缺口 missing 0（1347/1347）。普查
复跑 1942/1942（rc=0）。契约项
export/import 名缩短与 memory64 未动，
等裁决。
