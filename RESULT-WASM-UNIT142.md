# RESULT-WASM-UNIT142 — 自选热点（util 分割扫描去 ref/闭包）

Muse DM 70422 派 unit142 自选热点立即开工
（ack 70425）。基线远端 026bbabc（unit141
收官，examples186 705,535B 聚合 sha256
d9d811a37bc04a0f），普查 1942/1942，
test_wasm 76/76，缺口 0。契约项
export/import 名缩短、memory64 仍等裁决，
未动。ococ 未动。不登 24 机器，本地做。

## 142a 定价（远端 68c26951，DM 70429）

新增 tools/wasm_pricing142.py。plain 墙中位21：
963_check 45.1 / si_check 50.9 / si_build
93.4 / 963_build 48.8ms。profile 中位15：
si classify 26.1（assign_op 8.8、
assign_call 7.1、find_assign 2.2、
direct 1.3）；963 collect_file 21.0
（check_forbidden 7.1、read_split 6.4、
collect_macros 3.9、import_scan 2.6）；
si_build code 29.2（whole 10.2、
analyses 7.9、site_count 4.7、
returns_owning 4.5、peephole 4.3）、
verify 14.5（process 9.2 referee 核不动）。
自选 util 分割扫描去 ref/闭包。

## 142b split 扫描状态传递（远端 ebad5841，DM 70433）

split_ws 改状态传递 sw_loop（复用
fw_skip_ws/fw_scan，原每调用 2 ref + 嵌套
while）；split_on_char 改 soc_loop（原
2 ref）；split_top_level 改 stl_loop 状态
传递（原 5 ref，分支序/状态迁移逐字
等价）。探针 28 例（load/store ty、params
nominal/variadic、call 字符串逗号/转义/
嵌套、宏参、lhs 逗号、注释、@test、op
as/to、尾逗号、不平衡括号等）基线/新
check+build-wasm rc 与输出逐字同、wasm
逐字节同。交错 A/B 中位21：si_check
-1.6%/反序基线快 0.9%、963_check +0.8%、
si_build +1.8%（方向不一致，噪声披露，
ref 消除为结构性收益）。

## 142c quote/comment/contains + list 遍历（远端 7e7c66f0，DM 70468）

split_once_outside_quotes 改 soq_loop、
strip_comment 改 sc_loop（原每调用 2 ref +
go 闭包，分支序逐字等价）；contains 改
ct_go/ct_eq 顶层（原嵌套闭包）；
Util.mapi/filter/filter_map/concat_map/
map2/drop/take 遍历提升顶层 *_loop（原每
调用 go 闭包捕获 f/p）。探针 28 例逐字同、
wasm 逐字节同。累计 A/B 中位21 vs 基线：
si_check -2.1%/反序基线快 1.3%、963_check
+1.2%、si_build +0.1%、963_build +1.7%
（方向不一致，噪声披露）。中途机器重启、
dune/ocaml 消失，apt 缓存 deb 解包到
workspace 恢复 3.14.0/4.14.1，绝对值上漂。

## 验证

examples186 705,535B 聚合 sha256
d9d811a37bc04a0f 全程不变。test_wasm
76/76。缺口 missing 0（1347/1347）。
普查复跑 1942/1942（rc=0）。契约项
export/import 名缩短与 memory64 未动，
等裁决。未跟踪 pycache/probe 未提交。
