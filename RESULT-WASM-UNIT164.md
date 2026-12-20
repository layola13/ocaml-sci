# RESULT-WASM-UNIT164 — 自选热点（flattener 剩余 ws/sep/ident 逐字节扫描面）

Muse DM 72167 派 unit164 自选热点
定价（ack 72171）。基线远端 2943be17
（unit163 收官，examples186
705,535B 聚合 sha256 d9d811a37bc04a0f），
普查 1942/1942，test_wasm 76/76，
缺口 0。契约项 export/import 名缩短、
memory64 仍等裁决，未动。ococ 未动。
不登 24 机器，本地做。工具链
dune 3.14.0 / ocamlc 4.14.1。

## 164a 定价（远端 2b25f3a8，DM 72186）

新增 tools/wasm_pricing164.py。
plain 墙中位21：963_check 45.4 /
si_check 45.4 / si_build 85.9 /
963_build 46.2ms。profile 中位15：
963 collect_macros 12.5、
collect_file 11.7、check_forbidden
6.8；si classify 17.6（assign_call
5.4、process 9.5 referee 核不动）；
si_build whole 10.0、analyses 9.1、
peephole 4.7、returns_owning 4.2、
verify 14.6。自选 flattener 剩余
逐字节 match 面（unit162/163 只
表化了 tt/bk/ca/fa/cm 面）：
sw_skip/sw_rest_ws/fnw_scan/pmo_*/
tss_lo/tss_hi 仍 5 臂 ws match，
pv_skip_sep/pv_take_tok sep 三比，
ident 跨模块 Util.is_ident_*
残留扫描。

## 164b ws/sep 表化（远端 7f3f40e4，DM 72194）

sw_skip/sw_rest_ws/fnw_scan/
pmo_skip_ws/pmo_trim_end/pmo_fwd/
pmo_back/tss_lo/tss_hi 改 ws_tab +
unsafe 读（原 5 臂 match + 界检
逐 ws 字节，集逐字同；pmo_is_ws
退役）；pmo_skip_sep/pmo_tok_end
改 pmo_sep 表（' '/tab/CR/comma，
pmo_is_sep 集逐字同）；pv_skip_sep/
pv_take_tok 改 pv_sep 表（' '/tab/CR，
集逐字同）。A/B 交错中位21 vs
基线：963_check -5.3%/反序基线慢
2.2%、963_build -1.7%/反序基线慢
1.8% 方向一致，si_check -1.2%/
反序新慢 1.1%、si_build +1.2%/平
——漂移如实披露。

## 164c ident 表化（远端 6951b3f7，DM 72206）

is_ident_fast（fb 表：fb_class=1
ident_start + fb_ident_end 全长，
Util.is_ident 集逐字同）替换 19 处
Util.is_ident；eval_def_expr 守卫/
双 token 扫描、fd_scan ident 首字、
pbo_ident_end/首字、parse_call
callee 首字、is_label_line 首字、
op 首字、subst_params_sorted %名、
rename 两路边界/词扫描改
fb_class=1/fb_ident/fb_ident_end
（原跨模块 Util.is_ident_* 逐字节
调用 + ref 循环）。累计 A/B vs
基线：963_build -5.8%/反序基线慢
5.7%、963_check -3.7%/反序基线慢
1.5%、si_build -1.8%/反序基线慢
0.8% 方向一致，si_check 平——
漂移披露。

## 验证

探针 119 例（unit163 的 94 例 +
ws/sep 形 17：starts_word FF/词尾/
alloc FF、first_non_ws FF #def/空行、
宏 opener 逗号参/FF 参/尾逗号/无名/
纯 %、trim_span alloc/star/amp FF、
cast 后缀 ws/tab/双后缀/FF +
ident 形 8：#def 运算/括号/未定义/
数字名、field、fold 点 token、
宏 %数字名/%前缀参）基线/新
check+build-wasm rc 与输出逐字同、
wasm 逐字节同；examples186
705,535B 聚合 sha256
d9d811a37bc04a0f 全程不变；
test_wasm 76/76；缺口 missing 0
（1347/1347）；普查复跑 1942/1942
（rc=0）。契约项 export/import 名
缩短与 memory64 未动等裁决；ococ
未动；未登 24。未跟踪 pycache/
probe 未提交。基线二进制与探针在
~/workspace/u164/。
