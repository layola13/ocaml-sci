# RESULT-WASM-UNIT163 — 自选热点（flattener 字节表扫描面：call 参数 / collect 首字节门 / find_assignment）

Muse DM 72109 派 unit163 自选热点
定价（ack 72110）。基线远端 43108094
（unit162 收官，examples186
705,535B 聚合 sha256 d9d811a37bc04a0f），
普查 1942/1942，test_wasm 76/76，
缺口 0。契约项 export/import 名缩短、
memory64 仍等裁决，未动。ococ 未动。
不登 24 机器，本地做。工具链
dune 3.14.0 / ocamlc 4.14.1。

## 163a 定价（远端 35c4d47b，DM 72127）

新增 tools/wasm_pricing163.py。
plain 墙中位21：963_check 42.0 /
si_check 45.3 / si_build 87.6 /
963_build 44.1ms。profile 中位15：
963 collect_macros 11.9、
collect_file 11.6、check_forbidden
7.1；si classify 18.6（assign_call
6.0、process 9.5 referee 核不动）；
si_build whole 9.9、analyses 9.2、
peephole 4.7、returns_owning 4.2、
verify 15.2。自选 flattener 剩余
逐字节 match/跨模块谓词扫描面
（unit162 只表化了 tt_lo/tt_hi/
bk_skip/bk_rest_ws）。

## 163b collect/call 字节表（远端 1197df48，DM 72135）

ca_skip_ws/ca_skip_ws_rev 改
ws_tab + unsafe 读（原 5 臂 match +
界检逐 ws 字节，call 参数 span
修剪每参跑）；ca_ident_rest 改
fb_ident 表（= Util.is_ident_char
集逐字同，原跨模块调用逐 ident
字节）；cm_maybe 与 walk_line
首字节 6 臂 match 改 cm_tab /
imp_tab（'['|ws、'@'|ws 集合逐字
同）；cm_bracket_kind 首字节与
check_forbidden 缩进跳过改
ws_tab，fb_is_ws 退役。A/B 交错
中位21 vs 基线：si_build -3.2%/
反序基线慢 1.8%、963_build
-2.0%/反序基线慢 0.6%、si_check
-0.1%/反序基线慢 1.6% 方向一致，
963_check +0.7%/反序基线平——
漂移如实披露。

## 163c find_assignment 字节表（远端 744984fc，DM 72142）

fa_skip_ws/rev 改 ws_tab
（fa_is_ws 退役）、fa_ident_rest
改 fb_ident、fa_span_ident 首字节
改 fb_class=1（= is_ident_start
集逐字同）、fa_find_comma/
fa_second_comma/fa_clean/fa_scan
改 unsafe 读（索引均有界守卫：
j<lb≤i<n、i<n）。累计 A/B vs
基线：si_check -4.8%/反序基线慢
3.6%、si_build -1.5%/反序基线慢
1.5%、963_check +0.2%/反序基线
慢 2.7% 方向一致，963_build
+0.4%/反序基线快 0.2% 平——
漂移披露。

## 验证

探针 94 例（unit162 的 72 例 +
call 参数 ws/cap/ident 形 5 +
cm/imp 首字节门形 4 +
check_forbidden 缩进形 2 +
find_assignment 形 11：无空格/
宽空格/pair lhs/三元 lhs/数字
lhs/连字符 lhs/空 lhs/空 rhs/
串内等号/括号内等号/下划线
lhs）基线/新 check+build-wasm
rc 与输出逐字同、wasm 逐字节同；
examples186 705,535B 聚合
sha256 d9d811a37bc04a0f 全程不变；
test_wasm 76/76；缺口 missing 0
（1347/1347）；普查复跑 1942/1942
（rc=0）。契约项 export/import 名
缩短与 memory64 未动等裁决；ococ
未动；未登 24。未跟踪 pycache/
probe 未提交。基线二进制与探针在
~/workspace/u163/。
