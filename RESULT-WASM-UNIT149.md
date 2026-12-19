# RESULT-WASM-UNIT149 — 自选热点（宏 body 懒反转 + paren 扫描 plain-run）

Muse DM 71022 派 unit149 自选热点
定价（ack 71023）。基线远端 06991193
（unit148 收官，examples186
705,535B 聚合 sha256 d9d811a37bc04a0f），
普查 1942/1942，test_wasm 76/76，
缺口 0。契约项 export/import 名缩短、
memory64 仍等裁决，未动。ococ 未动。
不登 24 机器，本地做。

## 149a 定价（远端 5ce91f5e，DM 71034）

新增 tools/wasm_pricing149.py。plain 墙
中位21（本机仍偏慢，约为 unit146
两倍）：963_check 74.5 / si_check
90.6 / si_build 176.2 / 963_build
79.0ms。profile 中位15：si classify
42.6（assign_call 21.8 最大单项、
find_assign 4.3、assign_op 4.1、
direct 2.7）；963 collect_file 20.3
（collect_macros 18.6、
check_forbidden 13.9、materialize
2.8）；si_build code 59.8（whole
21.3、analyses 16.6、site_count
9.6、returns_owning 9.3、
owning_scan 8.7、peephole 8.1）、
verify 31.3（process 19.6 referee
核不动）。自选 collect_macros 宏
body 懒反转 + fmp_scan/pcr_scan
plain-run 跳过。

## 149b 宏 body 懒反转 + 首字节门（远端 b2177e1a，DM 71049）

宏 body 改 rev 存储（cm_scan_body
原 cons+rev 全 body 拷贝），展开时
macro_body memo 反转，未展开宏不付
反转；dup 比较 rev 对 rev，等价。
cm_find_first/cm_scan_body/cm_walk
三扫描点加首字节内联门（非 '['/ws
行 kind 必 0，免 cm_bracket_kind
调用）。A/B 交错中位21：963_check
-0.6%/反序平坦；collect_macros
阶段中位15 19.8→19.9 /
20.2→19.9ms——平坦如实披露
（rev 拷贝非主成本，结构性消除）。

## 149c fmp_scan/pcr_scan plain-run（远端 e14b668f，DM 71053）

fmp_scan（函数头括号匹配）串外
plain 段（非引号/反斜杠/括号）与
串内段（非引号；此机串内反斜杠
不转义）整段跳过；pcr_scan（引号
call 路径）串外 plain 段（非引号/
括号，反斜杠 plain）与串内段
（ca_skip_qrun）整段跳过。状态
末态与逐字节等价。累计 A/B 交错
中位21 vs 基线：si_check +1.4%/
反序基线慢 0.2%、963_check
+0.6%、si_build -2.8%——本机漂移
盖过收益，方向不一致如实披露。

## 验证

探针 31 例（宏展开/二次展开/未
展开/dup 同/dup 异 body/异
params/异长/嵌套/未终止/无名/
缩进/体括号行/空 body/CRLF/大
body 200 行/百宏未用/游离
END_MACRO/MACROX/开 junk/尾 junk
+ 函数头参数/无参/不平衡/引号
test 名/转义引号 + call 嵌套/串
参/不平衡/多余右括号/长 plain
参）基线/新 check+build-wasm rc
与输出逐字同、wasm 逐字节同。
examples186 705,535B 聚合 sha256
d9d811a37bc04a0f 全程不变。
test_wasm 76/76。缺口 missing 0
（1347/1347）。普查复跑 1942/1942
（rc=0）。契约项 export/import
名缩短与 memory64 未动，等裁决。
未跟踪 pycache/probe 未提交。
