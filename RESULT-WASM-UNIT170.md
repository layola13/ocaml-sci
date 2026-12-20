# RESULT-WASM-UNIT170 — 自选热点（ca 存在性单趟扫描 + check_forbidden unsafe 读）

Muse 派 unit170 自选热点定价
（DM 72477，ack 72479）。基线远端
52749a71（unit169 收官，examples186
705,535B 聚合 sha256 d9d811a37bc04a0f），
普查 1942/1942，test_wasm 76/76，
缺口 0。契约项 export/import 名缩短、
memory64 仍等裁决，未动。ococ 未动。
不登 24 机器，本地做。工具链
dune 3.14.0 / ocamlc 4.14.1。

## 170a 定价（远端 8ec4ca68，DM 72484）

新增 tools/wasm_pricing170.py。
plain 墙中位21：963_check 40.7 /
si_check 41.5 / si_build 80.0 /
963_build 41.8ms。profile 中位15：
963 collect_macros 11.1、
collect_file 10.6、check_forbidden
6.5；si classify 22.6（assign_call
10.7 profile 膨胀、process 9.1
referee）；si_build whole 10.0、
analyses 8.8、peephole 4.7、
returns_owning 4.2、verify 14.6。
自选 assign_call 剩余逐字扫描面 +
check_forbidden 全机面。

## 170b ca 存在性单趟扫描（远端 d3151641，DM 72498）

parse_call_args_span 存在性判定
（原至多三趟 index_from_opt 重扫
args span）改单趟字节扫描
ca_present_scan（want/got 位掩码：
quote/'('/)，全命中早退；no_quote/
no_paren 决定 want 集，判定逐字同）。
ca_scan/ca_scan_build/fmp_scan/
pcr_scan 主读改 unsafe（i<n 守卫）。

A/B 交错中位21：si_build -1.2%/
963_build -0.8%（反序基线慢，
方向一致）；963_check +0.3%、
si_check 漂移不一致如实披露。

## 170c check_forbidden unsafe（远端 c27b7a9f，DM 72502）

check_forbidden skip 门 + 全机
29 处 raw.[] 改 String.unsafe_get
（索引均由 fb_i<n / ident span /
lookahead 检查守卫；clean 环
unit108 起已 unsafe）。

累计 A/B vs 基线中位21 漂移盖过
收益如实披露（963_check +1.7%/
反序基线快 3.6%、si_check +2.4%/
反序基线快 2.7%、si_build -0.9%/
反序平、963_build -1.7%/反序
基线慢 1.8%），结构性消除。

## 验证

探针 280 例（unit169 的 264 +
args quote/嵌套/rparen/多参/空/
ws/borrow-move/坏 rparen 8 +
forbidden brace/kw/chain/引号内/
注释/转义引号/单引号/$ 8）基线/新
check+build-wasm rc 与输出逐字同、
wasm 逐字节同。examples186
705,535B 聚合 sha256
d9d811a37bc04a0f 全程不变。
test_wasm 76/76；缺口 missing 0
（1347/1347）；普查复跑
1942/1942（rc=0）。

契约项 export/import 名缩短与
memory64 未动等裁决；ococ 未动；
未登 24。未跟踪 pycache/probe
未提交。基线二进制与探针在
~/workspace/u170/。
