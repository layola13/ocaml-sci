# RESULT-WASM-UNIT146 — 自选热点（target marker span + segment materialize + split 直喂 collect）

Muse DM 70747 派 unit146 自选热点
（ack 70750）。基线远端 2c8578c3
（unit145 收官，examples186
705,535B 聚合 sha256 d9d811a37bc04a0f），
普查 1942/1942，test_wasm 76/76，
缺口 0。契约项 export/import 名缩短、
memory64 仍等裁决，未动。ococ 未动。
不登 24 机器，本地做。

## 146a 定价（远端 0160dfeb，DM 70762）

新增 tools/wasm_pricing146.py。plain 墙
中位21：963_check 45.2 / si_check 47.8 /
si_build 89.0 / 963_build 47.7ms。
profile 中位15：si classify 24.9
（assign_call 12.3 最大单项、
find_assign 2.4、assign_op 2.2、
direct 1.4）；963 collect_file 12.7
（check_forbidden 6.9、read_split 6.6、
collect_macros 4.3）、materialize 6.1、
assign_op 4.9；si_build code 29.5
（whole 10.2、analyses 8.1、
site_count 4.7、returns_owning 4.5、
peephole 4.4）、verify 14.9
（process 9.5 referee 核不动）。
自选 materialize + read_split/collect
的逐行 list 拷贝面。

## 146b marker span + segment materialize（远端 cacdfad6，DM 70806）

target_marker_of span 化：原每
'@'/'/' 行 trim_text 拷贝、'//' 行
再 sub+trim；现首字节门（非 ws 且
非 '@'/'/' 直接 None）+ span 内
starts_word_span 判定，variant 名
span 首字段。ws 集与 trim/split_ws
逐项核对（trim 集 space/tab/LF/CR/FF，
split_ws 分隔 space/tab/CR）。
materialize_target_native 单
segment walk：原 exists 扫描 +
walk 双 marker 测试、cons+rev 全
拷贝 49,767 行；现保留段记
(node, len) 切片，末段共享 cons
（963 marker 在 6.5k/49.8k 行），
无 marker 返回原 list，状态迁移/
trap 点不变。materialize 阶段
6.0→5.7ms；整墙 A/B 噪声大：
963_check 正序 +2.0%、反序新快
5.9%，si_check +0.2%，si_build
+0.4%，如实披露。

## 146c split 直喂 collect（远端 9541dfb5，DM 70819）

read_file_lines_into：split 扫描
逐行 record 直喂 collect walk
（原 raw list cons+rev 后再 walk
cons 入 import 累加器，50k 行省
一趟 list 拷贝）。import 内联点/
顺序/seen-visiting 标记/trap 序
不变；profile read_split 现含
walk。累计交错 A/B 中位21 vs
基线：963_check -6.3%/反序基线慢
6.9% 方向一致、si_check +3.5%/
反序新慢 2.3% 方向不一致噪声
披露、si_build -0.1%。

## 验证

探针 48 例（@target native/wasm/
双 variant/注释 marker/缩进/尾
注释/无 native/未终止/空 variant/
额外 token/@targetx/孤 '/'/纯
斜杠/formfeed variant/嵌套/无
begin 的 end/块外 variant/CRLF/
tab/尾部 wasm 块/EOF begin/双块/
空文件/纯 marker + import 中置/
重复/环/缺失/坏路径/尾 junk/
注释/空 lib/无尾换行/sidecar +
call 形态）基线/新 check+
build-wasm rc 与输出逐字同、wasm
逐字节同。examples186 705,535B
聚合 sha256 d9d811a37bc04a0f 全程
不变。test_wasm 76/76。缺口
missing 0（1347/1347）。普查复跑
1942/1942。契约项 export/import
名缩短与 memory64 未动，等裁决。
未跟踪 pycache/probe 未提交。
