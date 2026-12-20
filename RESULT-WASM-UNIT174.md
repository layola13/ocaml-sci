# RESULT-WASM-UNIT174 — 自选热点（op/load rest span 化）

Muse 派 unit174 自选热点定价
（DM 72703，ack 72713）。基线远端
3c49e9bc（unit173 收官，examples186
705,535B 聚合 sha256 d9d811a37bc04a0f），
普查 1942/1942，test_wasm 76/76，
缺口 0。契约项 export/import 名缩短、
memory64 仍等裁决，未动。ococ 未动。
不登 24 机器，本地做。工具链
dune 3.14.0 / ocamlc 4.14.1。

## 174a 定价（远端 680ff99a，DM 72738）

新增 tools/wasm_pricing174.py。
plain 墙中位21：963_check 42.0 /
si_check 48.6 / si_build 89.0 /
963_build 44.7ms。profile 中位15：
963 collect_file 12.5、collect_macros
11.4、check_forbidden 6.4；si
classify 25.3（assign_call 13.0
profile 膨胀、process 10.3 referee）；
si_build whole 10.7、analyses 7.7、
returns_owning 6.6、peephole 4.6、
owning_scan 3.4、site_count 2.9、
verify 15.4。自选 classify_assignment
op 路径 rest span 化 + load/take
rest span 化。

## 174b op rest span（远端 e35dd2cb，DM 72754）

op 路径 rest 保持 rhs span [lo,hi)
（tss_lo/tss_hi 界，ws_tab 集逐字同），
op_rest_clean/op_rskip span 化 +
unsafe 读，ca_scan 直扫 rhs arg span，
免 rest + arg_text 双拷贝；非 clean
回退物化 rest 一次（同旧串）。空
rest / as-only / kw 判定逐字同。

A/B 交错中位21：si_check -3.8% /
反序基线慢 0.2%、si_build -0.4% /
反序基线慢 2.0% 方向一致，
963_check/build 漂移不一致披露。

## 174c load/take rest span（远端 473ee94f，DM 72757）

load/take rest 保持 rhs span，btext
唯一拷贝，非 clean 回退物化 rest
一次；空 / as-only / 坏 base 判定
逐字同。

累计 A/B vs 基线漂移如实披露
（963_build -3.6% / 反序基线慢
0.5% 方向一致，si_check -0.2% /
反序基线快 1.2%、si_build +0.6% /
反序基线慢 2.7%、963_check +0.8% /
反序基线快 0.9%），结构性消除。

## 验证

探针 352 例（unit173 的 332 +
op/load 形，含 as/to、空 rest、
as-only、双空格、tab、引号、坏 ty、
坏 base、负 offset）基线/新
check+build-wasm rc 与输出逐字同、
wasm 逐字节同。examples186 705,535B
聚合 sha256 d9d811a37bc04a0f 全程不变。
test_wasm 76/76；缺口 missing 0
（1347/1347）；普查复跑 1942/1942
（rc=0）。

契约项 export/import 名缩短与
memory64 未动等裁决；ococ 未动；
未登 24。未跟踪 pycache/probe
未提交。基线二进制与探针在
~/workspace/u174/。
